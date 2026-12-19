-- model/pilot.lua: a bot that plays a campsite through the real input path.
-- Plain Lua. It walks the cursor cell by cell to the tree of the next hint
-- action and turns the crank the shorter way round to that tent's side, a
-- detent at a time, like a person. Used by the probe (every shipped map
-- solvable through Game.tick) and by the poser builds.

Pilot = {}

function Pilot.new(speed, pause, think)
	return { speed = speed or 30, pause = pause or 0.1, think = think or 0, wait = 0, frames = 0 }
end

-- how many stops from tree k's side to d going `step` round
local function stops(B, k, d, step)
	local save = B.dir[k]
	local n = 0
	while B.dir[k] ~= d and n < 6 do
		local nd = Board.nextDir(B, k, step)
		if not nd then n = 99 break end
		Board.setDir(B, k, nd)
		n = n + 1
	end
	if B.dir[k] ~= d then n = 99 end
	Board.setDir(B, k, save)
	return n
end

function Pilot.input(P, G, dt)
	local inp = { crank = 0 }
	P.frames = P.frames + 1
	if G.state ~= "play" then return inp end
	local S = G.play
	local B = S.B
	-- keep the goal while its tent swings through the sides in between
	local h = P.goal
	if not h or h.repair or (h.k and B.dir[h.k] == h.d) or S ~= P.play then
		h = Board.hint(B)
		P.goal, P.play = h, S
	end
	if not h then return inp end
	if h.repair or h.d == 0 then inp.hint = true; return inp end
	P.wait = P.wait - dt
	local key = h.k * 10 + h.d
	if key ~= P.want then P.want = key; P.wait = math.max(P.wait, P.think) end
	local T = B.trees[h.k]
	if S.r ~= T.r or S.c ~= T.c then
		if P.wait > 0 then return inp end
		P.wait = P.pause
		if S.r < T.r then inp.downP = true elseif S.r > T.r then inp.upP = true
		elseif S.c < T.c then inp.rightP = true else inp.leftP = true end
		return inp
	end
	local f, b = stops(B, h.k, h.d, 1), stops(B, h.k, h.d, -1)
	if f >= 99 and b >= 99 then inp.hint = true; return inp end
	inp.crank = (f <= b) and P.speed or -P.speed
	return inp
end
