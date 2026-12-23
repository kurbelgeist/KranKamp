-- test_game.lua: the real controller, driven through Game.tick. No stub.
--   lua tests/test_game.lua
dofile("tests/load.lua")
local passes, fails = 0, 0
local function ok(c, m) if c then passes = passes + 1 else fails = fails + 1; print("FAIL: " .. m) end end
local DT = 1 / 30
local function tick(G, inp) return Game.tick(G, inp or {}, DT) end
local function has(evs, kind) for _, e in ipairs(evs) do if e.kind == kind then return e end end end
local function playing(d, i, save)
	local G = Game.new({ save = save or {} })
	G.state = "select"
	Game.start(G, {}, d, i)
	G.play.coach = nil
	return G
end
local function onTree(G, k)
	local T = G.play.B.trees[k]
	G.play.r, G.play.c = T.r, T.c
end
-- lay the whole answer but the last tree's tent; returns that tree
local function almost(G)
	local B = G.play.B
	local last
	for _, cell in ipairs(B.order) do last = cell end
	local kl = Game.treeFor(B, last)
	for k = 1, #B.trees do if k ~= kl then Board.setDir(B, k, B.pair[k]) end end
	return kl
end
local STEP = Const.PRESETS.A

-- title -> select: a press, or a real turn of the crank
do
	local G = Game.new({})
	ok(G.state == "title", "boots to the title")
	for _ = 1, 30 * 20 do tick(G) end
	ok(G.demo and #G.demo.B.trees > 0, "the attract keeps pitching campsites")
	tick(G, { any = true, a = true })
	ok(G.state == "select", "any press opens the select screen")
	local H = Game.new({})
	for _ = 1, 4 do tick(H, { crank = 20 }) end
	ok(H.state == "select", "turning the crank leaves the title")
end

-- select: tabs and lots
do
	local G = Game.new({})
	tick(G, { any = true })
	G.focus = "tabs"
	local t0 = G.tab
	tick(G, { rightP = true, right = true })
	ok(G.tab == t0 + 1, "right moves a tab")
	tick(G, { crank = -Const.SELECT_STEP * 2 })
	ok(G.tab == t0, "a crank turn moves a tab back")
	tick(G, { downP = true, down = true })
	ok(G.focus == "lots", "down drops into the lots")
	local d = Game.TABS[G.tab]
	G.lots[d] = Const.UNLOCK_AHEAD + 1
	local evs = tick(G, { a = true })
	ok(G.state == "select" and has(evs, "locked"), "a lot past the window is locked")
	G.lots[d] = 1
	tick(G, { a = true })
	ok(G.state == "play" and G.play.d == d and G.play.i == 1, "A on an open lot starts it")
end

-- the crank swings the tent round its tree, stop by stop
do
	local G = playing(2, 3)
	local B = G.play.B
	local k = 1
	onTree(G, k)
	tick(G, { crank = STEP * 0.5 })
	ok(B.dir[k] == 0 and Game.dialFraction(G) > 0.4, "half a detent: the tent is on its way round")
	local want = Board.nextDir(B, k, 1)
	local evs = tick(G, { crank = STEP * 0.6 })
	ok(B.dir[k] == want and has(evs, "pitch"), "a full detent pitches it at the next legal side")
	local d1 = B.dir[k]
	tick(G, { crank = -STEP })
	ok(B.dir[k] == 0, "a detent back strikes it again")
	-- a full turn walks it round every legal side and back to none
	local seen, n = {}, 0
	for _ = 1, 5 do
		tick(G, { crank = STEP })
		seen[B.dir[k]] = true
		n = n + 1
		if B.dir[k] == 0 then break end
	end
	ok(B.dir[k] == 0 and seen[d1], "turning on comes back round to none")
	-- the cursor on the tent acts on its tree
	Board.setDir(B, k, d1)
	local cell = Board.tentCell(B, k)
	G.play.r, G.play.c = Board.rc(B, cell)
	tick(G, {})
	ok(G.play.k == k, "the cursor on a tent works that tent's tree")
	tick(G, { b = true })
	ok(B.dir[k] == 0, "B on a tent strikes it")
end

-- refusals: touching, a full row, a grass mark; the reason is shown
do
	local G = playing(3, 5)
	local B = G.play.B
	-- find two trees whose answer tents would both be beside a third cell...
	-- simpler: pitch every answer tent, then try to swing one elsewhere
	for k = 1, #B.trees do Board.setDir(B, k, B.pair[k]) end
	local found
	for k = 1, #B.trees do
		local d, why = Board.nextDir(B, k, 1)
		local d2, why2 = Board.nextDir(B, k, -1)
		if d == 0 or d2 == 0 then
			-- this tree can only go to none: fine, but look for one fully stuck
		end
		if not d then found = k break end
	end
	-- with every tent up, many trees cannot move anywhere but "none": test the
	-- explicit refusal paths through the dial instead
	Board.reset(B)
	local k1
	for k = 1, #B.trees do
		for d = 1, 4 do
			if Board.canPlace(B, k, d) then
				Board.setDir(B, k, d)
				-- a neighbouring tree whose stop touches this tent
				for j = 1, #B.trees do
					if j ~= k then
						for dj = 1, 4 do
							local o, why = Board.canPlace(B, j, dj)
							if not o and why == "touch" then k1 = { k = k, j = j } end
						end
					end
					if k1 then break end
				end
				if k1 then break end
				Board.setDir(B, k, 0)
			end
		end
		if k1 then break end
	end
	ok(k1 ~= nil, "found a tent that blocks a neighbour")
	ok(Game.recheck(G) == nil, "recheck runs")
	-- grass every free side of tree 1 so the dial refuses with a reason
	Board.reset(B)
	local T = B.trees[1]
	for d = 1, 4 do local c = Board.cellOf(B, 1, d); if c and not B.treeAt[c] then B.grass[c] = true end end
	onTree(G, 1)
	local evs = tick(G, { crank = STEP })
	local r = has(evs, "refuse")
	ok(B.dir[1] == 0 and r and r.why == "grass" and G.play.why == "grass", "every side grassed: the dial refuses and says why")
	for _ = 1, 45 do tick(G) end
	ok(G.play.why == nil, "the reason clears after a moment")
	-- B on open ground marks grass; A there pitches for a free tree beside it
	B.grass = {}
	local cell = Board.cellOf(B, 1, B.pair[1])
	G.play.r, G.play.c = Board.rc(B, cell)
	evs = tick(G, { b = true })
	ok(B.grass[cell] and has(evs, "grass"), "B marks grass on open ground")
	tick(G, { b = true })
	ok(not B.grass[cell], "B again clears it")
	evs = tick(G, { a = true })
	ok(B.tentAt[cell] ~= nil and has(evs, "pitch"), "A on open ground pitches a tent for a free tree beside it")
	-- off a tree, the crank refuses
	for c2 = 1, B.w * B.h do
		if not B.treeAt[c2] and not B.tentAt[c2] then G.play.r, G.play.c = Board.rc(B, c2) break end
	end
	evs = tick(G, { crank = 60 })
	r = has(evs, "refuse")
	ok(r and r.why == "notree", "the crank off a tree says: point at a tree")
end

-- moving the cursor spends a half-swung tent
do
	local G = playing(1, 3)
	onTree(G, 1)
	G.play.acc = 40
	tick(G, { downP = true, down = true })
	ok(G.play.acc == 0, "moving the cursor spends a half-swung tent (SKILL §10)")
end

-- the last tent finishes; flags; ceremony beats; next map
do
	local G = playing(1, 6)
	local kl = almost(G)
	local B = G.play.B
	onTree(G, kl)
	G.play.time = 10
	local evs
	for _ = 1, 5 do
		evs = tick(G, { crank = STEP })
		if G.state == "solved" then break end
	end
	ok(G.state == "solved" and has(evs, "solved") and has(evs, "feat"), "the last tent fills the campsite; a feat with the first")
	ok(G.play.flags == 3, "no hint and inside par: three pennants")
	ok(G.save.solved["1:6"] and G.save.solved["1:6"].s == 3, "the record keeps them")
	local rings, flags, stamp = 0, false, false
	for _ = 1, 30 * 8 do
		for _, x in ipairs(tick(G)) do
			if x.kind == "ring" then rings = rings + 1 end
			if x.kind == "flags" then flags = true end
			if x.kind == "stamp" then stamp = true end
		end
	end
	ok(rings >= 3 and flags and stamp, "ceremony: lanterns light, pennants rise, the stamp lands")
	tick(G, { a = true })
	ok(G.state == "play" and G.play.i == 7, "A after the ceremony goes to the next campsite")
	local K = playing(1, 8)
	local kk = almost(K)
	onTree(K, kk)
	for _ = 1, 5 do tick(K, { crank = STEP }); if K.state == "solved" then break end end
	local ev = tick(K, { b = true })
	ok(has(ev, "stamp") and has(ev, "flags"), "skipping the ceremony still lands the stamp and pennants")
end

-- the thousandth pitched tent earns Tentmaker
do
	local G = playing(2, 2)
	G.save.tents = 999
	onTree(G, 1)
	local evs = tick(G, { crank = STEP })
	local f = has(evs, "feat")
	ok(G.save.tents == 1000 and f and G.save.feats.pitched, "the thousandth tent earns Tentmaker")
end

-- hints cost a pennant; a slow solve costs the third
do
	local G = playing(1, 4)
	tick(G, { hint = true })
	ok(G.play.hints == 1, "a hint is counted")
	local guard = 0
	while G.state == "play" and guard < 200 do tick(G, { hint = true }); guard = guard + 1 end
	ok(G.state == "solved" and G.play.flags == 1, "filled with hints: one pennant")
	local H = playing(1, 5)
	local kl = almost(H)
	onTree(H, kl)
	H.play.time = H.play.B.p.par + 30
	for _ = 1, 5 do tick(H, { crank = STEP }); if H.state == "solved" then break end end
	ok(H.state == "solved" and H.play.flags == 2, "no hint, over par: two pennants")
end

-- a row met chimes once the board settles
do
	local G = playing(2, 4)
	local B = G.play.B
	-- pitch answer tents until some line is met
	local chimed = false
	for k = 1, #B.trees do
		Board.setDir(B, k, B.pair[k])
		Game.recheck(G)
		for _ = 1, 25 do if has(tick(G), "line_ok") then chimed = true end end
		if chimed then break end
	end
	ok(chimed, "a row or column reaching its count chimes once the board settles")
end

-- every unfinished campsite keeps its own slot
do
	local save = {}
	local G = playing(2, 3, save)
	local B = G.play.B
	Board.setDir(B, 1, B.pair[1])
	B.grass[Board.cellOf(B, 2, B.pair[2]) == 1 and 2 or 1] = not B.treeAt[1] and true or nil
	G.play.time = 40
	tick(G, { leave = true })
	ok(G.state == "select" and save.wip["2:3"] and save.wip["2:3"].dirs:find("[1-4]"), "leaving keeps the campsite")
	Game.start(G, {}, 2, 4)
	Board.setDir(G.play.B, 1, G.play.B.pair[1])
	tick(G, { leave = true })
	ok(save.wip["2:3"] and save.wip["2:4"], "another campsite does not wipe the first")
	Game.start(G, {}, 2, 3)
	ok(G.play.resumed and G.play.B.dir[1] == G.play.B.pair[1] and math.floor(G.play.time) == 40, "reopening resumes tents and clock")
	for i = 1, Game.WIP_MAX + 3 do
		Game.start(G, {}, 3, (i - 1) % #Camps[3].maps + 1)
		Board.setDir(G.play.B, 1, G.play.B.pair[1])
		tick(G, { leave = true })
	end
	local n = 0
	for _ in pairs(save.wip) do n = n + 1 end
	ok(n <= Game.WIP_MAX, "the save keeps at most " .. Game.WIP_MAX .. " campsites in progress")
end

-- restart asks first
do
	local G = playing(1, 3)
	local B = G.play.B
	Board.setDir(B, 1, B.pair[1])
	tick(G, { restart = true })
	tick(G, { crank = 300 })
	ok(G.play.confirm and Board.tents(B) == 1, "restart asks; the crank does nothing meanwhile")
	tick(G, { a = true })
	ok(not G.play.confirm and Board.tents(B) == 0, "A strikes every tent")
end

-- daily: the weekday walks the pool, a streak counts days in a row
do
	local seen = {}
	for day = 20000, 20000 + 27 do seen[Game.dailyIndex(day)] = true end
	local n = 0
	for _ in pairs(seen) do n = n + 1 end
	ok(n == 28, "four weeks of dailies never repeat a campsite")
	local save = {}
	for _, day in ipairs({ 100, 101, 102 }) do
		local G = Game.new({ save = save, day = day })
		G.state = "select"
		Game.start(G, {}, "daily", 0)
		local kl = almost(G)
		onTree(G, kl)
		for _ = 1, 5 do tick(G, { crank = STEP }); if G.state == "solved" then break end end
	end
	ok(save.daily.streak == 3 and save.daily.last == 102, "three days running: streak 3")
	local G = Game.new({ save = save, day = 110 })
	local cur = Game.featProgress(G, "streak_7")
	ok(cur == 0, "a lapsed streak shows 0 on the feats tab")
end

-- a hand that stops between two detents still gets its warnings
do
	local G = Game.new({ save = {}, day = 5 })
	G.state = "select"
	Game.start(G, {}, 1, 1)
	onTree(G, 1)
	G.play.settle = 0
	tick(G, { crank = 7 })
	for _ = 1, 40 do tick(G, { crank = 0 }) end
	ok(Game.settled(G.play), "the board settles with crank travel left over")
end

-- the cursor opens on the first unsolved puzzle; only an unaided first solve sets the daily best
do
	local GF = Game.new({ day = 500, save = { solved = { ["1:1"] = { s = 1, t = 9 }, ["1:2"] = { s = 1, t = 9 } } } })
	ok(GF.lots[1] == 3 and GF.lots[2] == 1, "the first unsolved puzzle is preselected")
	local function daily(best, last)
		local GD = Game.new({ day = 500 })
		GD.save.daily.best, GD.save.daily.last = best, last
		Game.start(GD, {}, "daily", 0)
		for _ = 1, 400 do
			if GD.state ~= "play" then break end
			Game.tick(GD, { crank = 0, hint = true }, 1 / 30)
		end
		return GD
	end
	local GD = daily(300, 499)
	ok(GD.state == "solved" and GD.save.daily.best == 300 and not GD.play.newBest, "a hinted daily keeps the old best")
	ok(GD.save.daily.last == 500, "but counts for the streak")
end

print(passes .. " passed, " .. fails .. " failed")
os.exit(fails == 0 and 0 or 1)
