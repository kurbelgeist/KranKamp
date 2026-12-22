-- test_model.lua: the rules of a campsite. No stub.   lua tests/test_model.lua
dofile("tests/load.lua")
local passes, fails = 0, 0
local function ok(c, m) if c then passes = passes + 1 else fails = fails + 1; print("FAIL: " .. m) end end

-- a hand map: 4x4, trees at (1,2) and (3,3); tents at (1,1) W of tree 1 and (3,4)? keep it legal
-- . T . .      tents: (1,1) [tree1 W], (4,3) [tree2 S]
-- . . . .
-- . . T .
-- . . . .
local p = { w = 4, h = 4, grade = 101, par = 30, cells = "", rows = "1001", cols = "1010", pair = "43", order = { 1, 15 } }
p.cells = ".T........T....."
local B = Board.new(p)
ok(#B.trees == 2 and B.trees[1].r == 1 and B.trees[1].c == 2 and B.trees[2].r == 3 and B.trees[2].c == 3, "trees in reading order")
ok(Board.cellOf(B, 1, 4) == 1 and Board.cellOf(B, 1, 1) == nil and Board.cellOf(B, 2, 3) == 15, "cellOf: W of (1,2) is cell 1, N is off the map, S of (3,3) is 15")
ok(B.sol[1] and B.sol[15], "the answer's cells")
ok(Board.canPlace(B, 1, 4), "a free side is allowed")
ok(select(2, Board.canPlace(B, 1, 1)) == "off", "off the map is refused")
Board.setDir(B, 1, 4)
ok(B.tentAt[1] == 1 and Board.tents(B) == 1, "a pitched tent stands on its cell")
local okR, why = Board.canPlace(B, 2, 1)
ok(not okR and why == "row", "tree 2 north (2,3) is refused: row 2 holds no tents")
-- row 1 count is 1: tree 1 east (1,3) would be its own move, allowed (it leaves (1,1))
ok(Board.canPlace(B, 1, 2), "a tent moving within its full row is allowed")
-- touching: put tree 2's tent at (2,3)? that is N of tree 2; (2,3) vs (1,1) not touching. make it touch:
Board.setDir(B, 1, 3) -- (2,2)
local ok2, why2, who2 = Board.canPlace(B, 2, 1) -- (2,3) touches (2,2)
ok(not ok2 and why2 == "touch" and who2[1] == 1, "a tent beside another is refused, naming it")
local ok3, why3, who3 = Board.canPlace(B, 2, 4) -- (3,2) touches (2,2) diagonally
ok(not ok3 and why3 == "touch", "diagonal touching is refused")
Board.setDir(B, 1, 4)
-- row count: row 3 holds 0 tents; tree 2 W (3,2) would make 1 > 0
local ok4, why4 = Board.canPlace(B, 2, 4)
ok(not ok4 and why4 == "row", "a row past its count is refused")
local ok5, why5 = Board.canPlace(B, 2, 2) -- (3,4): row 3 count 0
ok(not ok5 and why5 == "row", "east is also in the empty row")
-- grass
B.grass[15] = true
local ok6, why6 = Board.canPlace(B, 2, 3)
ok(not ok6 and why6 == "grass", "a grass mark is refused")
ok(Board.toggleGrass(B, 15) == false and not B.grass[15], "grass toggles off")
ok(Board.toggleGrass(B, 1) == nil, "no grass under a tent")
ok(Board.toggleGrass(B, 2) == nil, "no grass on a tree")
-- nextDir: tree 2 from 0 clockwise: N (2,3) col 3 count 1 ok -> 1
ok(Board.nextDir(B, 2, 1) == 3, "clockwise from none: north and east are refused (rows), so south")
ok(Board.nextDir(B, 2, -1) == 3, "back from none: west and east are refused, so south")
Board.setDir(B, 2, 3)
ok(Board.solved(B), "both tents on the answer: solved")
Board.setDir(B, 2, 1)
ok(not Board.solved(B), "a tent on the wrong side is not solved")
local h = Board.hint(B)
ok(h and h.k == 2 and h.d == 0, "the hint strikes a wrong tent first")
Board.applyHint(B, h)
h = Board.hint(B)
ok(h and h.k == 2 and h.d == 3, "then pitches the proof's next tent")
Board.applyHint(B, h)
ok(Board.solved(B) and Board.hint(B) == nil, "hints finish the campsite")
Board.reset(B)
ok(Board.tents(B) == 0 and next(B.tentAt) == nil, "reset strikes every tent")

-- states: a stuck tree and a short line
Board.setDir(B, 1, 3) -- (2,2): blocks tree 2's N (2,3) and W (3,2) by touch
B.grass[15] = true     -- and S marked grass; E (3,4) is in row 3 (count 0)
local S = Board.states(B)
ok(S.stuck[2], "a tree with nowhere left is stuck")
ok(S.shortRow[4] or S.shortCol[3], "a line that can no longer reach its count is short")

-- every shipped map: the answer pairing is legal and solves it
local bad = 0
for d, D in ipairs(Camps) do
	for i, mp in ipairs(D.maps) do
		local Bd = Board.new(mp)
		if Board.solved(Bd) then bad = bad + 1 end
		for k = 1, #Bd.trees do
			if not Board.canPlace(Bd, k, Bd.pair[k]) then bad = bad + 1 end
			Board.setDir(Bd, k, Bd.pair[k])
		end
		if not Board.solved(Bd) then bad = bad + 1 end
		if #mp.order ~= #Bd.trees then bad = bad + 1 end
	end
end
ok(bad == 0, "every map starts open and its answer goes up legally, tent by tent (" .. bad .. " bad)")

-- tents on right ground but tied to the wrong trees: a hint re-ties them, and
-- adds none (it once solved the whole map)
do
	local repaired = 0
	for d = 1, #Camps do
		for _, p in ipairs(Camps[d].maps) do
			local B = Board.new(p)
			-- pitch from every tree onto any answer cell that is not its own
			for k = 1, #B.trees do
				for s = 1, 4 do
					local cell = Board.cellOf(B, k, s)
					if cell and s ~= B.pair[k] and B.sol[cell] and not B.tentAt[cell] and B.dir[k] == 0 then Board.setDir(B, k, s) end
				end
			end
			for _ = 1, 60 do
				local h = Board.hint(B)
				if not h then break end
				local n = Board.tents(B)
				Board.applyHint(B, h)
				if h.repair then
					repaired = repaired + 1
					if Board.tents(B) ~= n then ok(false, "a repair changed the number of tents: " .. n .. " -> " .. Board.tents(B)) end
				end
			end
			if not Board.solved(B) then ok(false, "hints did not finish a badly tied map") end
		end
	end
	ok(repaired > 0, "badly tied maps came up (" .. repaired .. ")")
end

print(passes .. " passed, " .. fails .. " failed")
os.exit(fails == 0 and 0 or 1)
