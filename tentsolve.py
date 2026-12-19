"""tentsolve.py: the KranKamp prover. A tents puzzle: trees on a grid, a tent
count per row and column. Every tree gets its own tent on an orthogonal
neighbour; tents never touch, not even diagonally.

The Solver uses only deductions a person makes, in tiers:
  1  basic: no tree beside it -> grass; beside a tent -> grass; a line's count
     met -> rest grass; a line's open cells exactly its count -> tents; a tree
     with one open neighbour -> that is a tent
  2  line logic: enumerate every legal tent pattern of a row/column (count,
     no two side by side); cells equal in all patterns are fixed, and cells in
     the neighbouring lines touched by a tent in every pattern are grass
  3  pairing: a tree with no tent yet: cells touching all its candidates are
     grass; tents with one tree pair up, and a cell whose trees are all paired
     to other tents is grass
Run to fixpoint. If every cell is decided, the answer is unique and needed no
guess; otherwise the map is rejected. `order` records tents as they were found.
"""
from itertools import combinations

TREE, TENT, GRASS, OPEN = "T", "A", "g", "?"
N4 = ((-1, 0), (0, 1), (1, 0), (0, -1))
N8 = tuple((dr, dc) for dr in (-1, 0, 1) for dc in (-1, 0, 1) if dr or dc)


class Map:
    def __init__(self, rows):
        self.h, self.w = len(rows), len(rows[0])
        self.rows = rows
        self.trees = [(r, c) for r in range(self.h) for c in range(self.w) if rows[r][c] == "T"]
        self.tents = [(r, c) for r in range(self.h) for c in range(self.w) if rows[r][c] == "A"]
        self.rowc = [sum(1 for c in range(self.w) if rows[r][c] == "A") for r in range(self.h)]
        self.colc = [sum(1 for r in range(self.h) if rows[r][c] == "A") for c in range(self.w)]

    def inside(self, r, c):
        return 0 <= r < self.h and 0 <= c < self.w

    def check(self):
        """the authored tents are a valid answer: counts, no touching, a matching"""
        if len(self.tents) != len(self.trees):
            return False, "tents %d != trees %d" % (len(self.tents), len(self.trees))
        ts = set(self.tents)
        for (r, c) in self.tents:
            for dr, dc in N8:
                if (r + dr, c + dc) in ts:
                    return False, "tents touch at %d,%d" % (r + 1, c + 1)
        if matching(self.trees, self.tents) is None:
            return False, "no tree-tent pairing"
        return True, ""


def matching(trees, tents):
    """a perfect pairing of trees with orthogonally adjacent tents, or None"""
    tset = set(tents)
    adj = {t: [(t[0] + dr, t[1] + dc) for dr, dc in N4 if (t[0] + dr, t[1] + dc) in tset] for t in trees}
    owner = {}

    def aug(t, seen):
        for a in adj[t]:
            if a in seen:
                continue
            seen.add(a)
            if a not in owner or aug(owner[a], seen):
                owner[a] = t
                return True
        return False
    for t in trees:
        if not aug(t, set()):
            return None
    return {v: k for k, v in owner.items()}


def blank(rows):
    return ["".join("T" if ch == "T" else "." for ch in r) for r in rows]


class Solver:
    def __init__(self, M, rowc, colc):
        self.M, self.rowc, self.colc = M, rowc, colc
        h, w = M.h, M.w
        self.g = [[TREE if M.rows[r][c] == "T" else OPEN for c in range(w)] for r in range(h)]
        self.order = []      # tents in the order the proof found them
        self.tiers = {1: 0, 2: 0, 3: 0}
        self.bad = False
        self.trees = M.trees
        self.tset = set(M.trees)

    # ---- helpers
    def at(self, r, c):
        return self.g[r][c] if self.M.inside(r, c) else None

    def set(self, r, c, v, tier):
        if self.g[r][c] == v:
            return False
        if self.g[r][c] != OPEN:
            self.bad = True
            return False
        self.g[r][c] = v
        self.tiers[tier] += 1
        if v == TENT:
            self.order.append((r, c))
            for dr, dc in N8:
                rr, cc = r + dr, c + dc
                if self.M.inside(rr, cc) and self.g[rr][cc] == TENT:
                    self.bad = True
        return True

    def line(self, k, horiz):
        M = self.M
        if horiz:
            return [(k, c) for c in range(M.w)], self.rowc[k]
        return [(r, k) for r in range(M.h)], self.colc[k]

    # ---- tier 1
    def t1(self):
        M, ch = self.M, False
        for r in range(M.h):
            for c in range(M.w):
                if self.g[r][c] != OPEN:
                    continue
                if not any((r + dr, c + dc) in self.tset for dr, dc in N4):
                    ch |= self.set(r, c, GRASS, 1)
                elif any(self.at(r + dr, c + dc) == TENT for dr, dc in N8):
                    ch |= self.set(r, c, GRASS, 1)
        for horiz in (True, False):
            for k in range(M.h if horiz else M.w):
                cells, n = self.line(k, horiz)
                tents = sum(1 for (r, c) in cells if self.g[r][c] == TENT)
                opens = [(r, c) for (r, c) in cells if self.g[r][c] == OPEN]
                if tents > n or tents + len(opens) < n:
                    self.bad = True
                    return False
                if tents == n:
                    for (r, c) in opens:
                        ch |= self.set(r, c, GRASS, 1)
                elif tents + len(opens) == n:
                    for (r, c) in opens:
                        ch |= self.set(r, c, TENT, 1)
        for (r, c) in self.trees:
            cand = [(r + dr, c + dc) for dr, dc in N4 if self.at(r + dr, c + dc) in (OPEN, TENT)]
            if not cand:
                self.bad = True
                return False
            if len(cand) == 1 and self.g[cand[0][0]][cand[0][1]] == OPEN:
                ch |= self.set(cand[0][0], cand[0][1], TENT, 1)
        return ch

    # ---- tier 2
    def patterns(self, cells, n):
        tents = [i for i, (r, c) in enumerate(cells) if self.g[r][c] == TENT]
        opens = [i for i, (r, c) in enumerate(cells) if self.g[r][c] == OPEN]
        need = n - len(tents)
        out = []
        if need < 0 or need > len(opens):
            return out
        for pick in combinations(opens, need):
            on = set(tents) | set(pick)
            if any(i in on and i + 1 in on for i in range(len(cells) - 1)):
                continue
            out.append(on)
            if len(out) > 4000:
                return None
        return out

    def t2(self):
        M, ch = self.M, False
        for horiz in (True, False):
            for k in range(M.h if horiz else M.w):
                cells, n = self.line(k, horiz)
                if all(self.g[r][c] != OPEN for (r, c) in cells):
                    continue
                pats = self.patterns(cells, n)
                if pats is None:
                    continue
                if not pats:
                    self.bad = True
                    return False
                for i, (r, c) in enumerate(cells):
                    if self.g[r][c] != OPEN:
                        continue
                    if all(i in p for p in pats):
                        ch |= self.set(r, c, TENT, 2)
                    elif not any(i in p for p in pats):
                        ch |= self.set(r, c, GRASS, 2)
                # neighbouring lines: touched by a tent in every pattern -> grass
                for side in (-1, 1):
                    common = None
                    for p in pats:
                        touched = set()
                        for i in p:
                            r, c = cells[i]
                            for d in (-1, 0, 1):
                                rr, cc = (r + side, c + d) if horiz else (r + d, c + side)
                                if M.inside(rr, cc):
                                    touched.add((rr, cc))
                        common = touched if common is None else common & touched
                    for (rr, cc) in (common or ()):
                        if self.g[rr][cc] == OPEN:
                            ch |= self.set(rr, cc, GRASS, 2)
        return ch

    # ---- tier 3
    def t3(self):
        M, ch = self.M, False
        for (r, c) in self.trees:
            cand = [(r + dr, c + dc) for dr, dc in N4 if self.at(r + dr, c + dc) in (OPEN, TENT)]
            if any(self.g[a][b] == TENT for (a, b) in cand) or len(cand) < 2:
                continue
            common = None
            for (a, b) in cand:
                nb = {(a + dr, b + dc) for dr, dc in N8 if M.inside(a + dr, b + dc)}
                common = nb if common is None else common & nb
            for (a, b) in common:
                if self.g[a][b] == OPEN:
                    ch |= self.set(a, b, GRASS, 3)
        # forced pairs
        paired_tree, paired_tent = {}, {}
        moved = True
        while moved:
            moved = False
            for r in range(M.h):
                for c in range(M.w):
                    if self.g[r][c] != TENT or (r, c) in paired_tent:
                        continue
                    trees = [(r + dr, c + dc) for dr, dc in N4 if (r + dr, c + dc) in self.tset and (r + dr, c + dc) not in paired_tree]
                    if not trees:
                        self.bad = True
                        return False
                    if len(trees) == 1:
                        paired_tent[(r, c)] = trees[0]
                        paired_tree[trees[0]] = (r, c)
                        moved = True
            for t in self.trees:
                if t in paired_tree:
                    continue
                r, c = t
                opens = [(r + dr, c + dc) for dr, dc in N4 if self.at(r + dr, c + dc) == OPEN]
                tents = [(r + dr, c + dc) for dr, dc in N4 if self.at(r + dr, c + dc) == TENT and (r + dr, c + dc) not in paired_tent]
                if not opens and len(tents) == 1:
                    paired_tree[t] = tents[0]
                    paired_tent[tents[0]] = t
                    moved = True
                elif not opens and not tents:
                    self.bad = True
                    return False
        for r in range(M.h):
            for c in range(M.w):
                if self.g[r][c] != OPEN:
                    continue
                trees = [(r + dr, c + dc) for dr, dc in N4 if (r + dr, c + dc) in self.tset]
                if trees and all(t in paired_tree for t in trees):
                    ch |= self.set(r, c, GRASS, 3)
        return ch

    def solve(self):
        while not self.bad:
            if self.t1():
                continue
            if self.bad:
                break
            if self.t2():
                continue
            if self.bad:
                break
            if self.t3():
                continue
            break
        if self.bad:
            return None
        if any(self.g[r][c] == OPEN for r in range(self.M.h) for c in range(self.M.w)):
            return None
        return sorted((r, c) for r in range(self.M.h) for c in range(self.M.w) if self.g[r][c] == TENT)


def grade(S):
    """tier * 100 + how much of the top tier was needed (capped at 99)"""
    top = 3 if S.tiers[3] else (2 if S.tiers[2] else 1)
    return top * 100 + min(99, S.tiers[top] if top > 1 else S.tiers[1] // 4)


def prove(rows):
    """(solver, tents) for an authored map, or (solver, None) when it stalls"""
    M = Map(rows)
    S = Solver(Map(blank(rows)), M.rowc, M.colc)
    return S, S.solve()
