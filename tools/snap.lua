-- tools/snap.lua: headless frames of the real game. Runs main.lua's update
-- loop under a recording stub, steers it into poses, and writes each frame's
-- draw calls as JSON for tools/snap_render.py, which rasterises them with the
-- real Playdate fonts and baked images. For when the simulator cannot be
-- captured (a locked screen).   lua tools/snap.lua <outdir> && python3 tools/snap_render.py <outdir>
local OUT = arg[1] or "snaps"
os.execute("mkdir -p '" .. OUT .. "'")
local held, taps, crank, ms = {}, {}, 0, 0
local ops = {}
local function q(v)
	if type(v) == "string" then return string.format("%q", v) end
	if type(v) == "table" then local t = {} for i, x in ipairs(v) do t[i] = tostring(x) end return "[" .. table.concat(t, ",") .. "]" end
	if v == nil then return "null" end
	if type(v) == "boolean" then return tostring(v) end
	return tostring(v)
end
local function push(name, ...)
	local p = {}
	for i = 1, select("#", ...) do p[i] = q((select(i, ...))) end
	ops[#ops + 1] = '["' .. name .. '"' .. (#p > 0 and "," or "") .. table.concat(p, ",") .. "]"
end
local function rec(name) return function(...) push(name, ...) end end
-- real glyph widths from the .fnt files
local function loadFont(path)
	local widths, tracking, started = {}, 0, false
	for line in io.lines("source/" .. path .. ".fnt") do
		local tr = line:match("^tracking=(%-?%d+)")
		if tr then tracking = tonumber(tr) end
		local ch, w = line:match("^(%S+)\t+(%-?%d+)$")
		if ch then
			if ch == "space" then ch = " " end
			widths[ch] = tonumber(w)
		end
	end
	return {
		getTextWidth = function(_, s)
			local w, n = 0, 0
			for ch in s:gmatch(utf8.charpattern) do w = w + (widths[ch] or 8) + tracking; n = n + 1 end
			return math.max(0, w - tracking)
		end,
		getHeight = function()
			local h = tonumber(path:match("table%-%d+%-(%d+)")) or 0
			return ({ ["fonts/Roobert-24-Medium"] = 28, ["fonts/Roobert-20-Medium"] = 24, ["fonts/Roobert-11-Bold"] = 15, ["fonts/Roobert-10-Bold"] = 13, ["fonts/Nontendo-Bold"] = 11 })[path] or 14
		end,
		drawText = function(_, s, x, y) push("text", path, s, x, y) end,
	}
end
local function image(path)
	return { draw = function(_, x, y) push("img", path, x, y) end, getSize = function() return 400, 240 end }
end
local gfx = setmetatable({
	kColorBlack = 0, kColorWhite = 1, kColorClear = 2, kDrawModeFillWhite = "fillWhite", kDrawModeCopy = "copy", kDrawModeFillBlack = "fillBlack",
	image = { new = image }, font = { new = loadFont },
	clear = function(c) ops = {}; push("clear", c) end,
}, { __index = function(_, k) return rec(k) end })
local function soundObj() return setmetatable({}, { __index = function() return function() end end }) end
local menu = {}
local saved = nil
playdate = {
	graphics = gfx,
	sound = { kWaveSquare = 1, kWaveTriangle = 2, kWaveNoise = 3, kWaveSine = 4,
		synth = { new = soundObj }, instrument = { new = soundObj }, track = { new = soundObj },
		sequence = { new = soundObj }, getCurrentTime = function() return ms / 1000 end },
	display = { setRefreshRate = function() end, setOffset = function() end },
	datastore = { read = function() return saved end, write = function(t) saved = t end },
	getSystemMenu = function()
		return { addOptionsMenuItem = function(_, t, _, _, cb) menu[t] = cb; return t end,
			addCheckmarkMenuItem = function(_, t, _, cb) menu[t] = cb; return t end,
			addMenuItem = function(_, t, cb) menu[t] = cb; return t end,
			removeMenuItem = function(_, t) menu[t] = nil end }
	end,
	getTime = function() return { year = 2026, month = 12, day = 19, weekday = 6, hour = 10, minute = 0, second = 0, millisecond = 0 } end,
	kButtonUp = "up", kButtonDown = "down", kButtonLeft = "left", kButtonRight = "right", kButtonA = "a", kButtonB = "b",
	buttonIsPressed = function(b) return held[b] == true end,
	buttonJustPressed = function(b) return taps[b] == true end,
	getCrankPosition = function() return crank end,
	isCrankDocked = function() return false end,
	getCurrentTimeMilliseconds = function() return ms end,
}
function import(name) if not name:find("CoreLibs") then dofile("source/" .. name .. ".lua") end end
dofile("source/main.lua")

local function frames(n, step)
	for _ = 1, n do
		crank = (crank + (step or 0)) % 360
		ms = ms + 33
		playdate.update()
		taps = {}
	end
end
local function snap(name)
	local f = io.open(OUT .. "/" .. name .. ".json", "w")
	f:write("[" .. table.concat(ops, ",\n") .. "]")
	f:close()
end
local function seed()
	local s = game.save
	for i = 1, 20 do s.solved["1:" .. i] = { t = 40 + i * 3, s = 1 + (i % 3) } end
	for i = 1, 11 do s.solved["2:" .. i] = { t = 70 + i * 5, s = 2 + (i % 2) } end
	for i = 1, 4 do s.solved["3:" .. i] = { t = 120 + i * 9, s = 1 + (i % 3) } end
	s.feats.first_camp = true; s.feats.meadow = true; s.feats.daily = true
	s.tents = 412; s.daily.streak = 3; s.daily.last = game.day - 1; s.daily.best = 141
end
-- pitch part of the answer, in proof order, the way a person would have
local function partial(frac)
	local B = game.play.B
	local n = math.floor(#B.order * frac)
	for j = 1, n do
		local k = Game.treeFor(B, B.order[j])
		if k then Board.setDir(B, k, B.pair[k]) end
	end
	game.play.S = Board.states(B)
	game.play.time = 83
	return B
end
local function cursorOnNext(B)
	for j = 1, #B.order do
		local k = Game.treeFor(B, B.order[j])
		if k and B.dir[k] == 0 then game.play.r, game.play.c = B.trees[k].r, B.trees[k].c; return k end
	end
end

seed()
frames(30 * 5)
snap("01_title")
frames(30 * 3 + 10)
snap("02_title_b")
taps.a = true; frames(2)
game.tab, game.focus = 3, "lots"; game.lots[2] = 12; frames(20)
snap("03_select_orchard")
game.tab, game.focus = 1, "tabs"; frames(20)
snap("04_select_daily")
game.tab, game.focus, game.featCursor = 7, "lots", 3; frames(20)
snap("05_feats")
-- Forest 12, half pitched, the crank half way round the next tree
Game.start(game, {}, 3, 12); game.play.coach = nil
local B = partial(0.45)
local P = game.play
cursorOnNext(B)
P.settle = 9
frames(1)
P.acc = Const.PRESETS[game.preset] * 0.55
frames(1, 0)
snap("06_play_forest")
-- Valley 3: a mistake a person makes: a tree left with no room
Game.start(game, {}, 4, 3); game.play.coach = nil
B = partial(0.35)
for k = 1, #B.trees do
	if B.dir[k] == 0 then
		local free = 0
		for d = 1, 4 do if Board.canPlace(B, k, d) then free = free + 1 end end
		if free == 1 then
			for d = 1, 4 do local c = Board.cellOf(B, k, d); if c and Board.canPlace(B, k, d) then B.grass[c] = true end end
			game.play.r, game.play.c = B.trees[k].r, B.trees[k].c
			break
		end
	end
end
game.play.S = Board.states(B); game.play.settle = 9
frames(4)
snap("07_play_mistake")
-- Highlands 1, early, with grass marks
Game.start(game, {}, 5, 1); game.play.coach = nil
B = partial(0.25)
local marked = 0
for c = 1, B.w * B.h do
	if marked < 14 and not B.treeAt[c] and not B.tentAt[c] and not B.sol[c] and c % 3 == 0 then B.grass[c] = true; marked = marked + 1 end
end
cursorOnNext(B)
frames(3, 4)
snap("08_play_highlands")
-- Meadow 1 with the coach
Game.start(game, {}, 1, 1)
frames(20)
snap("09_coach")
-- the ceremony: finish Forest 12 with no hint, then shoot its beats
Game.start(game, {}, 3, 12); game.play.coach = nil
B = game.play.B
local last = B.order[#B.order]
local kl = Game.treeFor(B, last)
for k = 1, #B.trees do if k ~= kl then Board.setDir(B, k, B.pair[k]) end end
P = game.play
P.r, P.c = B.trees[kl].r, B.trees[kl].c; P.time = 140
for _ = 1, 5 do frames(1, Const.PRESETS[game.preset]); if game.state == "solved" then break end end
frames(10)
snap("10_solved_ring")
frames(math.floor(#B.order * Const.BEAT_PLANK * 30))
snap("11_solved_flags")
frames(60)
snap("12_solved_stamp")
print("snaps ->", OUT)
