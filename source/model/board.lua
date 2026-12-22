-- model/board.lua: the rules of one campsite. Plain Lua, no playdate.
--
-- Cells are row-major, 1-based: cell = (r - 1) * w + c. Trees stand on some
-- cells; every tree gets its own tent on one of its four neighbours (dir 1 N,
-- 2 E, 3 S, 4 W; 0 = not pitched). Tents never touch, not even diagonally,
-- and each row and column holds exactly its count of tents.
--
-- The crank swings a tree's tent round the tree, stopping only where it may
-- stand: never on another tent, never touching one, never on ground the player
-- marked as grass, never past a row's or column's count. Those are
-- bookkeeping. Which side of the tree the tent goes is the puzzle.

Board = {}

Board.DIRS = { { -1, 0 }, { 0, 1 }, { 1, 0 }, { 0, -1 } } -- N E S W

function Board.new(p)
	local w, h = p.w, p.h
	local B = { w = w, h = h, p = p, trees = {}, treeAt = {}, dir = {}, tentAt = {}, grass = {},
		rowc = {}, colc = {}, sol = {}, pair = {}, order = {} }
	for i = 1, w * h do
		if p.cells:sub(i, i) == "T" then
			local k = #B.trees + 1
			B.trees[k] = { cell = i, r = (i - 1) // w + 1, c = (i - 1) % w + 1 }
			B.treeAt[i] = k
			B.dir[k] = 0
		end
	end
	for r = 1, h do B.rowc[r] = tonumber(p.rows:sub(r, r)) end
	for c = 1, w do B.colc[c] = tonumber(p.cols:sub(c, c)) end
	for k = 1, #B.trees do
		B.pair[k] = tonumber(p.pair:sub(k, k))
		B.sol[Board.cellOf(B, k, B.pair[k])] = true
	end
	for j, cell in ipairs(p.order) do B.order[j] = cell end
	return B
end

function Board.rc(B, cell) return (cell - 1) // B.w + 1, (cell - 1) % B.w + 1 end

-- the cell tree k's tent stands on when it faces d (nil off the map / d = 0)
function Board.cellOf(B, k, d)
	if not d or d == 0 then return nil end
	local T = B.trees[k]
	local r, c = T.r + Board.DIRS[d][1], T.c + Board.DIRS[d][2]
	if r < 1 or r > B.h or c < 1 or c > B.w then return nil end
	return (r - 1) * B.w + c
end

function Board.tentCell(B, k) return Board.cellOf(B, k, B.dir[k]) end

function Board.count(B, idx, horiz)
	local n = 0
	for k = 1, #B.trees do
		local cell = Board.tentCell(B, k)
		if cell then
			local r, c = Board.rc(B, cell)
			if (horiz and r == idx) or (not horiz and c == idx) then n = n + 1 end
		end
	end
	return n
end

function Board.tents(B)
	local n = 0
	for k = 1, #B.trees do if B.dir[k] > 0 then n = n + 1 end end
	return n
end

-- may tree k's tent stand facing d? ok, why ("off", "tree", "taken", "grass",
-- "touch", "row", "col"), and who is in the way (tree indices)
function Board.canPlace(B, k, d)
	if d == 0 then return true end
	local cell = Board.cellOf(B, k, d)
	if not cell then return false, "off", {} end
	if B.treeAt[cell] then return false, "tree", {} end
	local o = B.tentAt[cell]
	if o and o ~= k then return false, "taken", { o } end
	if B.grass[cell] then return false, "grass", {} end
	local r, c = Board.rc(B, cell)
	local touch = {}
	for dr = -1, 1 do
		for dc = -1, 1 do
			if dr ~= 0 or dc ~= 0 then
				local rr, cc = r + dr, c + dc
				if rr >= 1 and rr <= B.h and cc >= 1 and cc <= B.w then
					local j = B.tentAt[(rr - 1) * B.w + cc]
					if j and j ~= k then touch[#touch + 1] = j end
				end
			end
		end
	end
	if #touch > 0 then return false, "touch", touch end
	local mine = Board.tentCell(B, k)
	local mr, mc = 0, 0
	if mine then mr, mc = Board.rc(B, mine) end
	if Board.count(B, r, true) - (mr == r and 1 or 0) + 1 > B.rowc[r] then return false, "row", { r } end
	if Board.count(B, c, false) - (mc == c and 1 or 0) + 1 > B.colc[c] then return false, "col", { c } end
	return true
end

function Board.setDir(B, k, d)
	local old = Board.tentCell(B, k)
	if old then B.tentAt[old] = nil end
	B.dir[k] = d
	local cell = Board.cellOf(B, k, d)
	if cell then
		B.tentAt[cell] = k
		B.grass[cell] = nil
	end
end

-- the next stop round the tree from its current side, clockwise (step 1) or
-- back (step -1); 0 (no tent) is always a stop. nil when nothing else is legal;
-- also the first refusal met on the way, to say why the dial will not move.
function Board.nextDir(B, k, step)
	local d = B.dir[k]
	local firstWhy, firstWho
	for _ = 1, 4 do
		d = (d + step) % 5
		if d == B.dir[k] then break end
		local ok, why, who = Board.canPlace(B, k, d)
		if ok then return d end
		if why ~= "off" and why ~= "tree" and not firstWhy then firstWhy, firstWho = why, who end
	end
	return nil, firstWhy or "none", firstWho or {}
end

function Board.toggleGrass(B, cell)
	if B.treeAt[cell] or B.tentAt[cell] then return nil end
	B.grass[cell] = not B.grass[cell] or nil
	return B.grass[cell] == true
end

function Board.reset(B)
	for k = 1, #B.trees do B.dir[k] = 0 end
	B.tentAt, B.grass = {}, {}
end

-- line and tree states, and what is wrong once the board rests:
-- "stuck" a tree with no tent and nowhere left to pitch one;
-- "short" a row or column that can no longer reach its count
function Board.states(B)
	local S = { row = {}, col = {}, tree = {}, stuck = {}, shortRow = {}, shortCol = {}, bad = {} }
	local can = {}
	for k = 1, #B.trees do
		if B.dir[k] > 0 then
			S.tree[k] = "ok"
		else
			S.tree[k] = "open"
			local any = false
			for d = 1, 4 do
				if Board.canPlace(B, k, d) then any = true; can[Board.cellOf(B, k, d)] = true end
			end
			if not any then S.stuck[k] = true; S.bad["t" .. k] = true end
		end
	end
	for r = 1, B.h do
		local n = Board.count(B, r, true)
		S.row[r] = (n == B.rowc[r]) and "ok" or "open"
		if n < B.rowc[r] then
			local m = n
			for c = 1, B.w do if can[(r - 1) * B.w + c] then m = m + 1 end end
			if m < B.rowc[r] then S.shortRow[r] = true; S.bad["r" .. r] = true end
		end
	end
	for c = 1, B.w do
		local n = Board.count(B, c, false)
		S.col[c] = (n == B.colc[c]) and "ok" or "open"
		if n < B.colc[c] then
			local m = n
			for r = 1, B.h do if can[(r - 1) * B.w + c] then m = m + 1 end end
			if m < B.colc[c] then S.shortCol[c] = true; S.bad["c" .. c] = true end
		end
	end
	return S
end

function Board.solved(B)
	for k = 1, #B.trees do
		local cell = Board.tentCell(B, k)
		if not cell or not B.sol[cell] then return false end
	end
	return true
end

-- the next hint as an action {k, d}: a tent on wrong ground comes down (or
-- moves to its answer side) first; then the proof's next tent, pitched by a
-- free tree beside it; failing that, the trees swap to the answer's pairing
function Board.hint(B)
	for k = 1, #B.trees do
		local cell = Board.tentCell(B, k)
		if cell and not B.sol[cell] then return { k = k, d = 0 } end
	end
	for _, cell in ipairs(B.order) do
		if not B.tentAt[cell] then
			-- the answer's own tree first, so no other tree is left stranded
			for k = 1, #B.trees do
				if B.dir[k] == 0 and Board.cellOf(B, k, B.pair[k]) == cell then return { k = k, d = B.pair[k] } end
			end
			local r, c = Board.rc(B, cell)
			for d = 1, 4 do
				local tr, tc = r - Board.DIRS[d][1], c - Board.DIRS[d][2]
				if tr >= 1 and tr <= B.h and tc >= 1 and tc <= B.w then
					local k = B.treeAt[(tr - 1) * B.w + tc]
					if k and B.dir[k] == 0 then return { k = k, d = d } end
				end
			end
			return { repair = true }
		end
	end
	return nil
end

function Board.applyHint(B, h)
	if h.repair then
		-- the same tents, tied to the answer's trees: no tent more
		local had = {}
		for k = 1, #B.trees do had[k] = B.tentAt[Board.cellOf(B, k, B.pair[k])] ~= nil end
		for k = 1, #B.trees do Board.setDir(B, k, 0) end
		for k = 1, #B.trees do if had[k] then Board.setDir(B, k, B.pair[k]) end end
		return
	end
	local cell = Board.cellOf(B, h.k, h.d)
	if cell then
		B.grass[cell] = nil
		-- a wrong neighbour in the way comes down with it
		local o = B.tentAt[cell]
		if o and o ~= h.k then Board.setDir(B, o, 0) end
	end
	Board.setDir(B, h.k, h.d)
end

-- the tree whose tent the cursor's cell acts on: the tree itself, or the tree
-- whose tent stands here
function Board.treeUnder(B, cell)
	return B.treeAt[cell] or B.tentAt[cell]
end

-- the cell nearest the middle: where the cursor starts
function Board.centreTree(B)
	local best, score = 1, 1e9
	for k, T in ipairs(B.trees) do
		local s = math.abs(T.r - (B.h + 1) / 2) + math.abs(T.c - (B.w + 1) / 2)
		if s < score then best, score = k, s end
	end
	return best
end
