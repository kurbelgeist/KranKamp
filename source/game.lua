-- game.lua: the controller. Plain Lua: Game.tick(G, input, dt) -> events.
--
-- States: title (attract: a real campsite pitched tent by tent), select
-- (tabs: Daily, five campsites, Feats), play, solved (the lanterns ceremony).
-- input = { crank = degrees this frame, up/down/left/right = held,
--           upP/downP/leftP/rightP/a/b/any = pressed this frame,
--           hint/restart/leave = system-menu requests }
-- main.lua owns sound and motion: every event here has exactly one owner there.

Game = {}

local TABS <const> = { "daily", 1, 2, 3, 4, 5, "feats" }
Game.TABS = TABS
local CAMP_IDS <const> = { "meadow", "orchard", "forest", "valley", "highlands" }

local function ev(evs, kind, t)
	t = t or {}
	t.kind = kind
	-- a refusal in play says why for a moment, in the panel
	if kind == "refuse" and Game.current and Game.current.play and Game.current.state == "play" then
		Game.current.play.why, Game.current.play.whyT = t.why, 1.2
	end
	evs[#evs + 1] = t
	return t
end

local function key(d, i) return d .. ":" .. i end

function Game.new(opts)
	opts = opts or {}
	local save = opts.save or {}
	save.solved = save.solved or {}
	save.daily = save.daily or { last = -1, streak = 0, best = 0 }
	save.feats = save.feats or {}
	save.tents = save.tents or 0
	save.wip = save.wip or {}
	local G = {
		state = "title", t = 0, save = save, day = opts.day or 0,
		preset = Const.PRESETS[opts.preset] and opts.preset or Const.PRESET_DEFAULT,
		tab = 2, focus = "lots", lots = { 1, 1, 1, 1, 1 }, featCursor = 1, selAcc = 0,
		demoIdx = 0, rep = {},
	}
	for d, D in ipairs(Camps) do
		for i = 1, #D.maps do if not save.solved[key(d, i)] then G.lots[d] = i break end end
	end
	Game.newDemo(G)
	return G
end

function Game.setPreset(G, name) if Const.PRESETS[name] then G.preset = name end end
function Game.setDay(G, day) G.day = day end

-- ---------------------------------------------------------------- progress

function Game.record(G, d, i) return G.save.solved[key(d, i)] end

function Game.solvedIn(G, d)
	local k = 0
	for i = 1, #Camps[d].maps do if G.save.solved[key(d, i)] then k = k + 1 end end
	return k
end

function Game.isOpen(G, d, i) return i <= Game.solvedIn(G, d) + Const.UNLOCK_AHEAD end

function Game.totalSolved(G)
	local k = 0
	for _ in pairs(G.save.solved) do k = k + 1 end
	return k
end

-- the daily pool is sorted by grade; the weekday picks a band (Monday easiest,
-- Sunday hardest) and the week number walks through it. 1970-01-01 was a Thursday.
function Game.weekday(day) return (day + 3) % 7 end -- 0 = Monday
function Game.dailyIndex(day)
	local per = #Daily // 7
	return Game.weekday(day) * per + (day // 7) % per + 1
end
function Game.dailyMap(G) return Daily[Game.dailyIndex(G.day)] end

-- progress toward a feat, for the Feats tab: current, goal (nil if all-or-nothing)
function Game.featProgress(G, id)
	local s = G.save
	for d, name in ipairs(CAMP_IDS) do
		if id == name then return Game.solvedIn(G, d), #Camps[d].maps end
	end
	if id == "pitched" then return math.min(1000, s.tents), 1000 end
	if id == "maps_100" then return math.min(100, Game.totalSolved(G)), 100 end
	if id == "streak_7" then
		local live = (s.daily.last == G.day or s.daily.last == G.day - 1) and (s.daily.streak or 0) or 0
		return math.min(7, live), 7
	end
	if id == "flags_10" then
		local k = 0
		for _, r in pairs(s.solved) do if r.s >= 3 then k = k + 1 end end
		return math.min(10, k), 10
	end
	return nil
end

-- every unfinished map keeps its own slot in the save (save.wip), so a quit,
-- a sleep or a peek at another lot never costs a long Storm Isles map. At
-- most Game.WIP_MAX slots; the oldest goes first.
Game.WIP_MAX = 24

local function wipKey(d, i, day)
	if d == "daily" then return "daily:" .. tostring(day) end
	return tostring(d) .. ":" .. tostring(i)
end
Game.wipKey = wipKey

function Game.snapshot(G)
	local P = G.play
	if G.state ~= "play" or not P then return end
	local B = P.B
	local dirs, grass, any = {}, {}, false
	for k = 1, #B.trees do
		dirs[k] = tostring(B.dir[k])
		if B.dir[k] > 0 then any = true end
	end
	for i = 1, B.w * B.h do
		grass[i] = B.grass[i] and "1" or "0"
		if B.grass[i] then any = true end
	end
	local wip = G.save.wip
	local k = wipKey(P.d, P.i, P.day or G.day)
	if not any then wip[k] = nil return end
	G.save.wipSeq = (G.save.wipSeq or 0) + 1
	wip[k] = { dirs = table.concat(dirs), grass = table.concat(grass), time = P.time, hints = P.hints, seq = G.save.wipSeq }
	local keys = {}
	for kk in pairs(wip) do keys[#keys + 1] = kk end
	if #keys > Game.WIP_MAX then
		table.sort(keys, function(a, b) return (wip[a].seq or 0) < (wip[b].seq or 0) end)
		for j = 1, #keys - Game.WIP_MAX do wip[keys[j]] = nil end
	end
end

local function restore(G, P)
	local c = G.save.wip[wipKey(P.d, P.i, P.day or G.day)]
	if not c or type(c.dirs) ~= "string" then return false end
	local B = P.B
	if type(c.grass) == "string" then
		for i = 1, math.min(B.w * B.h, #c.grass) do
			if c.grass:sub(i, i) == "1" and not B.treeAt[i] then B.grass[i] = true end
		end
	end
	-- tents go up one by one; any the rules would refuse are not ours: dropped
	for k = 1, math.min(#B.trees, #c.dirs) do
		local d = tonumber(c.dirs:sub(k, k)) or 0
		if d >= 1 and d <= 4 and Board.canPlace(B, k, d) then Board.setDir(B, k, d) end
	end
	P.time = tonumber(c.time) or 0
	P.hints = tonumber(c.hints) or 0
	return true
end

function Game.inProgress(G, d, i)
	return G.save.wip[wipKey(d, i, G.day)] ~= nil
end
function Game.dailyDone(G) return G.save.daily.last == G.day end

-- ---------------------------------------------------------------- demo

-- the attract title pitches real campsites, tent by tent, in proof order;
-- each tent swings round its tree to its side like a crank would turn it
function Game.newDemo(G)
	G.demoIdx = G.demoIdx % 12 + 1
	local d = 1 + (G.demoIdx % 2)                 -- Meadow and Orchard
	local maps = Camps[d].maps
	local p = maps[(G.demoIdx * 7) % #maps + 1]
	G.demo = { B = Board.new(p), k = 0, t = -0.8, hold = 0, last = nil, lastT = 9 }
end

function Game.treeFor(B, cell)
	for k = 1, #B.trees do if Board.cellOf(B, k, B.pair[k]) == cell then return k end end
end

local function tickDemo(G, dt)
	local D = G.demo
	D.t = D.t + dt
	D.lastT = D.lastT + dt
	local B = D.B
	if D.k < #B.order then
		if D.t > 0.55 then
			D.t = 0
			D.k = D.k + 1
			local k = Game.treeFor(B, B.order[D.k])
			if k then
				Board.setDir(B, k, B.pair[k])
				D.last, D.lastT = k, 0
			end
		end
	else
		D.hold = D.hold + dt
		if D.hold > 4.5 then Game.newDemo(G) end
	end
end

-- ---------------------------------------------------------------- play

function Game.start(G, evs, d, i)
	local p
	if d == "daily" then p = Game.dailyMap(G) else p = Camps[d].maps[i] end
	local B = Board.new(p)
	G.play = {
		B = B, d = d, i = i, acc = 0, day = (d == "daily") and G.day or nil,
		time = 0, hints = 0, flash = {}, block = {}, blockLine = {}, tents = 0,
	}
	local P = G.play
	P.resumed = restore(G, P)
	-- the cursor starts on a tree near the middle, or on the first Meadow
	-- campsite on the tree of the proof's first tent (the easiest)
	local k0 = Board.centreTree(B)
	if d == 1 and i == 1 and not P.resumed then k0 = Game.treeFor(B, B.order[1]) or k0 end
	P.r, P.c = B.trees[k0].r, B.trees[k0].c
	if d == 1 and i <= 2 and not P.resumed then
		P.coach, P.coachT = (i == 1) and 1 or 3, 0
	end
	P.S = Board.states(B)
	G.state, G.t = "play", 0
	ev(evs, "state", { state = "play" })
	ev(evs, "start", { w = B.w })
end

local function dirs(G, inp, dt)
	-- pressed edges plus held auto-repeat, one move per frame at most
	local out = {}
	for _, d in ipairs({ "up", "down", "left", "right" }) do
		if inp[d .. "P"] then
			out[d] = true
			G.rep[d] = -Const.REPEAT_DELAY
		elseif inp[d] then
			G.rep[d] = (G.rep[d] or 0) + dt
			if G.rep[d] >= Const.REPEAT_EVERY then
				G.rep[d] = 0
				out[d] = true
			end
		else
			G.rep[d] = nil
		end
	end
	return out
end

Game.SETTLE = 0.6

function Game.settled(P) return (P.settle or 9) >= Game.SETTLE end

local function checkUnits(G)
	local P = G.play
	P.S = Board.states(P.B)
	P.settle = 0
	P.changes = (P.changes or 0) + 1
end

-- the board came to rest: chime for rows/columns newly met, buzz once if it
-- holds a problem it did not hold at the last rest
local function settleNow(G, evs)
	local P = G.play
	local B = P.B
	P.okAck = P.okAck or {}
	local met = 0
	for r = 1, B.h do
		local key = "r" .. r
		if P.S.row[r] == "ok" and B.rowc[r] > 0 then if not P.okAck[key] then P.okAck[key] = true; met = met + 1 end else P.okAck[key] = nil end
	end
	for c = 1, B.w do
		local key = "c" .. c
		if P.S.col[c] == "ok" and B.colc[c] > 0 then if not P.okAck[key] then P.okAck[key] = true; met = met + 1 end else P.okAck[key] = nil end
	end
	if met > 0 then ev(evs, "line_ok", { n = met, tier = 2 }) end
	local ack = P.badAck or {}
	for k in pairs(P.S.bad) do
		if not ack[k] then ev(evs, "unit_bad") break end
	end
	P.badAck = P.S.bad
end

function Game.recheck(G) checkUnits(G) end

local function award(G, evs, id)
	if G.save.feats[id] then return end
	G.save.feats[id] = true
	for _, f in ipairs(Const.FEATS) do
		if f.id == id then ev(evs, "feat", { id = id, name = f.name }) end
	end
end

-- every tent the player pitches counts toward the Tentmaker feat
function Game.countPitch(G, evs)
	G.play.tents = (G.play.tents or 0) + 1
	G.save.tents = G.save.tents + 1
	if G.save.tents >= 1000 then award(G, evs, "pitched") end
end


local function finish(G, evs)
	local P = G.play
	local flags = 1
	if P.hints == 0 then
		flags = 2
		if P.time <= P.B.p.par then flags = 3 end
	end
	P.flags = flags
	P.coach = nil
	local s = G.save
	s.wip[wipKey(P.d, P.i, P.day or G.day)] = nil
	local secs = math.floor(P.time + 0.5)
	P.secs = secs
	if P.d == "daily" then
		local D, day = s.daily, P.day or G.day
		-- only the first, unaided solve of a day can set the best
		local first = D.last ~= day
		if D.last < day or D.last > day + 1 then
			D.streak = (D.last == day - 1) and D.streak + 1 or 1
			D.last = day
		end
		P.newBest = first and P.hints == 0 and (D.best == 0 or secs < D.best)
		if P.newBest then D.best = secs end
		award(G, evs, "daily")
		if D.streak >= 7 then award(G, evs, "streak_7") end
	else
		local k = key(P.d, P.i)
		local old = s.solved[k]
		P.newBest = not old or secs < old.t
		s.solved[k] = { t = old and math.min(old.t, secs) or secs, s = math.max(old and old.s or 0, flags) }
		if Game.solvedIn(G, P.d) == #Camps[P.d].maps then award(G, evs, CAMP_IDS[P.d]) end
		if P.d == 5 then
			award(G, evs, "first_high")
			if P.hints == 0 then award(G, evs, "no_hint_high") end
		end
		if P.d == 3 and secs <= 120 and P.hints == 0 then award(G, evs, "fast_forest") end
		local three = 0
		for _, r in pairs(s.solved) do if r.s >= 3 then three = three + 1 end end
		if three >= 10 then award(G, evs, "flags_10") end
		if Game.totalSolved(G) >= 100 then award(G, evs, "maps_100") end
	end
	award(G, evs, "first_camp")
	G.state, G.t = "solved", 0
	P.grow = nil
	ev(evs, "solved", { tier = 3, flags = flags })
	ev(evs, "state", { state = "solved" })
	ev(evs, "save")
end

local function afterChange(G, evs)
	checkUnits(G)
	if Board.solved(G.play.B) then finish(G, evs) end
end

local function blinkTrees(P, list) for _, k in ipairs(list) do P.block[k] = 0.8 end end

-- swing tree k's tent one stop round (step 1 clockwise, -1 back);
-- refusals explain themselves
local function swing(G, evs, k, step)
	local P = G.play
	local B = P.B
	local d, why, who = Board.nextDir(B, k, step)
	if not d then
		if why == "taken" or why == "touch" then blinkTrees(P, who)
		elseif why == "row" then P.blockLine.row = 0.8; P.blockR = who[1]
		elseif why == "col" then P.blockLine.col = 0.8; P.blockC = who[1] end
		P.block[k] = 0.8
		ev(evs, "refuse", { why = why })
		return false
	end
	local was = B.dir[k]
	Board.setDir(B, k, d)
	local cell = Board.tentCell(B, k)
	P.r, P.c = B.trees[k].r, B.trees[k].c
	if cell then P.flash[k] = 0.35 end
	if was == 0 and d > 0 then Game.countPitch(G, evs) end
	ev(evs, "pitch", { k = k, d = d, was = was, tier = 1 })
	afterChange(G, evs)
	return true
end

local function cellAt(P) return (P.r - 1) * P.B.w + P.c end

local function tickPlay(G, inp, dt, evs)
	local P = G.play
	local B = P.B
	if P.whyT then P.whyT = P.whyT - dt; if P.whyT <= 0 then P.whyT, P.why = nil, nil end end
	for _, t in ipairs({ P.flash, P.block, P.blockLine }) do
		for k, v in pairs(t) do
			t[k] = v - dt
			if t[k] <= 0 then t[k] = nil end
		end
	end
	local was = P.settle or 9
	if math.abs(inp.crank or 0) < 1 then P.settle = was + dt end   -- (a hand rarely stops on a detent)
	if was < Game.SETTLE and (P.settle or 9) >= Game.SETTLE then settleNow(G, evs) end

	if inp.leave then
		Game.snapshot(G)
		G.state, G.focus, G.t = "select", "lots", 0
		ev(evs, "state", { state = "select" })
		ev(evs, "save")
		return
	end
	if inp.restart then
		P.confirm = true
		ev(evs, "ask")
		return
	end
	if P.confirm then
		if inp.a then
			Board.reset(B)
			P.S = Board.states(B)
			P.time, P.acc, P.confirm = 0, 0, nil
			P.badAck, P.settle, P.okAck = {}, nil, {}
			P.flash, P.block, P.blockLine = {}, {}, {}
			ev(evs, "restart")
		elseif inp.b then
			P.confirm = nil
			ev(evs, "keep")
		end
		return
	end
	if not P.coach or (P.changes or 0) > 0 then P.time = P.time + dt end
	if P.coach then
		P.coachT = P.coachT + dt
		P.coachChanges0 = P.coachChanges0 or (P.changes or 0)
		local did = (P.changes or 0) - P.coachChanges0
		if P.coach == 1 and P.coachT > 2 and (did >= 1 or P.coachT > 20) then P.coach, P.coachT = 2, 0; P.coachChanges0 = P.changes or 0
		elseif P.coach == 2 and P.coachT > 3 and (did >= 3 or P.coachT > 16) then P.coach, P.coachT = 3, 0; P.coachChanges0 = P.changes or 0
		elseif P.coach == 3 and P.coachT > 10 then P.coach = nil end
	end
	if inp.hint then
		local h = Board.hint(B)
		if h then
			Board.applyHint(B, h)
			P.hints = P.hints + 1
			if h.k then
				P.flash[h.k] = 1.2
				P.r, P.c = B.trees[h.k].r, B.trees[h.k].c
			end
			P.acc = 0
			ev(evs, "hint")
			afterChange(G, evs)
			if G.state ~= "play" then return end
		end
	end

	-- the d-pad walks the cursor cell by cell; any move spends a half-swung
	-- tent (SKILL §10)
	local mv = dirs(G, inp, dt)
	for _, d in ipairs({ { "up", -1, 0 }, { "down", 1, 0 }, { "left", 0, -1 }, { "right", 0, 1 } }) do
		if mv[d[1]] then
			local r, c = P.r + d[2], P.c + d[3]
			if r >= 1 and r <= B.h and c >= 1 and c <= B.w then
				P.r, P.c = r, c
				ev(evs, "move")
			else
				ev(evs, "edge")
			end
			P.acc = 0
			break
		end
	end
	local cell = cellAt(P)
	local k = Board.treeUnder(B, cell)
	P.k = k

	-- B: on open ground, mark grass (the crank skips it); on a tree or tent,
	-- strike the tent
	if inp.b then
		if k then
			if B.dir[k] > 0 then Board.setDir(B, k, 0); ev(evs, "pitch", { k = k, d = 0, was = 1, tier = 1 }); afterChange(G, evs)
			else ev(evs, "refuse", { why = "empty" }) end
		else
			local on = Board.toggleGrass(B, cell)
			ev(evs, "grass", { on = on })
			checkUnits(G)   -- grass can leave a tree without room
		end
	end
	-- A (docked play): on a tree, one stop clockwise; on open ground, pitch a
	-- tent here for a free tree beside it
	if inp.a then
		if k then
			swing(G, evs, k, 1)
		else
			local done, why = false, nil
			for d = 1, 4 do
				local tr, tc = P.r - Board.DIRS[d][1], P.c - Board.DIRS[d][2]
				local j = (tr >= 1 and tr <= B.h and tc >= 1 and tc <= B.w) and B.treeAt[(tr - 1) * B.w + tc]
				local free, no = false, nil
				if j and B.dir[j] == 0 then free, no = Board.canPlace(B, j, d); why = why or no end
				if free then
					local old = B.dir[j]
					Board.setDir(B, j, d)
					P.flash[j] = 0.35
					Game.countPitch(G, evs)
					ev(evs, "pitch", { k = j, d = d, was = old, tier = 1 })
					afterChange(G, evs)
					done = true
					break
				end
			end
			if not done then ev(evs, "refuse", { why = B.grass[cell] and "grass" or why or "notree" }) end
		end
		if G.state ~= "play" then return end
	end

	if not k then
		if math.abs(inp.crank or 0) > 30 then ev(evs, "refuse", { why = "notree" }) end
		P.acc = 0
		return
	end
	-- the crank swings the tent round its tree, one stop per detent
	local step = Const.PRESETS[G.preset]
	if (inp.crank or 0) * P.acc < 0 and math.abs(inp.crank) >= 1 then P.acc = 0 end
	P.rest = math.abs(inp.crank or 0) < 0.1 and (P.rest or 0) + dt or 0
	if P.rest > 0.6 and math.abs(P.acc) < Const.PRESETS[G.preset] * 0.25 then P.acc = 0 end
	P.acc = P.acc + (inp.crank or 0)
	local dir = P.acc > 0 and 1 or -1
	if P.acc ~= 0 and not Board.nextDir(B, k, dir) and math.abs(P.acc) >= step * 0.25 then
		P.acc = 0
		swing(G, evs, k, dir) -- refused: says why
	end
	while P.acc >= step or P.acc <= -step do
		dir = P.acc > 0 and 1 or -1
		P.acc = P.acc - dir * step
		if not swing(G, evs, k, dir) then P.acc = 0 break end
		if G.state ~= "play" then return end
	end
end

-- how far the next swing has gone, -1..1, for the drawing
function Game.dialFraction(G)
	local P = G.play
	if not P then return 0 end
	return P.acc / Const.PRESETS[G.preset]
end

-- ---------------------------------------------------------------- select

local function tickSelect(G, inp, dt, evs)
	local mv = dirs(G, inp, dt)
	local tab = TABS[G.tab]
	if G.focus == "tabs" then
		G.selAcc = G.selAcc + (inp.crank or 0)
		local turn = 0
		if mv.left or G.selAcc <= -Const.SELECT_STEP * 2 then turn = -1 end
		if mv.right or G.selAcc >= Const.SELECT_STEP * 2 then turn = 1 end
		if turn ~= 0 then
			G.selAcc = 0
			local t = G.tab + turn
			if t >= 1 and t <= #TABS then G.tab = t; ev(evs, "tab", { tab = t }) else ev(evs, "edge") end
		end
		if inp.a or mv.down then
			if TABS[G.tab] == "daily" and inp.a then
				Game.start(G, evs, "daily", 0)
			else
				G.focus = "lots"
				G.selAcc = 0
				ev(evs, "focus")
			end
		elseif inp.b then
			G.state = "title"
			ev(evs, "state", { state = "title" })
		end
		return
	end
	if inp.b or (mv.up and (tab == "daily" or (type(tab) == "number" and G.lots[tab] <= 6) or (tab == "feats" and G.featCursor <= 5))) then
		G.focus = "tabs"
		G.selAcc = 0
		ev(evs, "focus")
		return
	end
	if tab == "daily" then
		if inp.a then Game.start(G, evs, "daily", 0) end
		return
	end
	if tab == "feats" then
		local n = #Const.FEATS
		local f = G.featCursor
		G.selAcc = G.selAcc + (inp.crank or 0)
		if mv.right or G.selAcc >= Const.SELECT_STEP then f = f + 1; G.selAcc = 0 end
		if mv.left or G.selAcc <= -Const.SELECT_STEP then f = f - 1; G.selAcc = 0 end
		if mv.down then f = f + 5 end
		if mv.up then f = f - 5 end
		f = math.max(1, math.min(n, f))
		if f ~= G.featCursor then G.featCursor = f; ev(evs, "lot") end
		return
	end
	local d = tab
	local count = #Camps[d].maps
	local i = G.lots[d]
	G.selAcc = G.selAcc + (inp.crank or 0)
	if mv.right or G.selAcc >= Const.SELECT_STEP then i = i + 1; G.selAcc = 0 end
	if mv.left or G.selAcc <= -Const.SELECT_STEP then i = i - 1; G.selAcc = 0 end
	if mv.down then i = i + 6 end
	if mv.up then i = i - 6 end
	i = math.max(1, math.min(count, i))
	if i ~= G.lots[d] then G.lots[d] = i; ev(evs, "lot") end
	if inp.a then
		if Game.isOpen(G, d, i) then Game.start(G, evs, d, i) else ev(evs, "locked") end
	end
end

-- ---------------------------------------------------------------- solved

function Game.ceremonyEnd(G)
	return #G.play.B.order * Const.BEAT_PLANK + Const.BEAT_FLAGS + Const.BEAT_STAMP
end

local function tickSolved(G, inp, dt, evs)
	local endT = Game.ceremonyEnd(G)
	local k = #G.play.B.order
	local before = G.t - dt
	local lit = math.min(k, math.floor(G.t / Const.BEAT_PLANK) + 1)
	local was = math.min(k, math.max(0, math.floor(before / Const.BEAT_PLANK) + 1))
	if before <= 0 then was = 0 end
	if lit > was then ev(evs, "ring", { k = lit, of = k }) end
	local fl = k * Const.BEAT_PLANK + Const.BEAT_FLAGS * 0.2
	if before < fl and G.t >= fl then ev(evs, "flags") end
	local stamp = k * Const.BEAT_PLANK + Const.BEAT_FLAGS
	if before < stamp and G.t >= stamp then ev(evs, "stamp", { flags = G.play.flags }) end
	if inp.a or inp.b then
		if G.t < endT then
			if G.t > Const.CEREMONY_MIN or inp.b then
				-- a skip still raises the flags and lands the stamp, with their sounds
				if G.t < fl then ev(evs, "flags") end
				if G.t < stamp then ev(evs, "stamp", { flags = G.play.flags }) end
				G.t = endT
			end
			return
		end
		local P = G.play
		if inp.a and P.d ~= "daily" and P.i < #Camps[P.d].maps then
			G.lots[P.d] = P.i + 1
			Game.start(G, evs, P.d, P.i + 1)
		else
			G.state, G.focus = "select", "lots"
			if P.d ~= "daily" then G.lots[P.d] = math.min(#Camps[P.d].maps, P.i + 1) end
			ev(evs, "state", { state = "select" })
		end
	end
end

-- ---------------------------------------------------------------- tick

function Game.tick(G, inp, dt)
	Game.current = G
	local evs = {}
	G.t = G.t + dt
	if G.state == "title" then
		tickDemo(G, dt)
		G.titleCrank = (G.titleCrank or 0) + math.abs(inp.crank or 0)
		if inp.any or G.titleCrank > 60 then
			G.titleCrank = 0
			G.state, G.t, G.focus = "select", 0, "lots"
			local w = -Const.REPEAT_DELAY
			G.rep = { up = w, down = w, left = w, right = w } -- the start press is not a move
			ev(evs, "state", { state = "select" })
		end
	elseif G.state == "select" then
		tickSelect(G, inp, dt, evs)
	elseif G.state == "play" then
		tickPlay(G, inp, dt, evs)
	elseif G.state == "solved" then
		tickSolved(G, inp, dt, evs)
	end
	return evs
end
