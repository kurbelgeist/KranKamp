"""test_build_puzzles.py: the validator's own tests, mostly rejections.  python3 test_build_puzzles.py"""
import build_puzzles as B
from tentsolve import Map, prove, matching

passes = fails = 0


def ok(c, m):
    global passes, fails
    if c:
        passes += 1
    else:
        fails += 1
        print("FAIL:", m)


def rejects(rows, size, grade=None, why=""):
    p = {"k": 1, "w": len(rows[0]), "h": len(rows), "grade": grade or 0, "rows": rows}
    try:
        B.check(p, "meadow #1", size)
    except B.BuildError as e:
        return why in str(e)
    return False


GOOD = B.parse(open("puzzles/meadow.txt").read(), "meadow")[0]["rows"]
# fix up the GOOD map's grade from the prover
S, t = prove(GOOD)
ok(t is not None, "the sample map is provable")
from tentsolve import grade
g = grade(S)
p = {"k": 1, "w": 6, "h": 6, "grade": g, "rows": GOOD}
try:
    B.check(p, "meadow #1", 6)
    ok(True, "")
except B.BuildError as e:
    ok(False, "a good map passes: %s" % e)
ok(rejects(GOOD, 6, g + 1, "grade is"), "a mislabelled grade is rejected")
ok(rejects(GOOD, 7, g, "must be"), "a map of the wrong size for its campsite is rejected")
ok(rejects(["AA....", "TT....", "......", "......", "......", "......"], 6, 0, "touch"), "touching tents are rejected")
ok(rejects(["A.....", "......", "T.....", "......", "......", "......"], 6, 0, "pairing"), "a tent with no tree beside it is rejected")
ok(rejects(["A.....", "T..T..", "......", "......", "......", "......"], 6, 0, "tents 1 != trees 2"), "a tree without a tent is rejected")
ok(rejects(["ATA...", "......", "......", "......", "......", "......"], 6, 0, ""), "two tents on one tree (touching or unpaired) are rejected")
# ambiguous: a 2x2 swap the counts cannot tell apart
AMB = ["AT....", "TA....", "......", "......", "......", "......"]
ok(rejects(AMB, 6, 0, ""), "an ambiguous map is rejected")
ok(rejects(["A.x...", "T.....", "......", "......", "......", "......"], 6, 0, "unknown"), "unknown marks are rejected")
# the shipped content builds and never repeats
try:
    n = B.build(write=False)
    ok(n == 263, "263 maps build (%d)" % n)
except B.BuildError as e:
    ok(False, "shipped content builds: %s" % e)
ok(matching([(0, 0)], [(0, 1)]) == {(0, 0): (0, 1)}, "pairing finds the neighbour")
ok(matching([(0, 0)], [(1, 1)]) is None, "pairing refuses a diagonal tent")
print("%d passed, %d failed" % (passes, fails))
raise SystemExit(1 if fails else 0)
