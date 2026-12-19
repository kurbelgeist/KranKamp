-- sfx.lua: every cue, in G major (the music's key), played at once (Kai's
-- CrankOrbit verdict: the player's own sounds never wait for the beat). A
-- tent's side is its note: north, east, south, west climb a G chord, so one
-- full turn of the crank round a tree plays an arpeggio.

local snd <const> = playdate.sound

Sfx = {}

local v = {}
local function voice(name, wave, a, d, s, r, vol)
	local syn = snd.synth.new(wave)
	syn:setADSR(a, d, s, r)
	syn:setVolume(vol)
	v[name] = syn
end

-- G major from G4
local LADDER <const> = { 67, 69, 71, 72, 74, 76, 78, 79, 81, 83, 84, 86 }
local SIDE <const> = { 67, 71, 74, 79 }
Sfx.LADDER = LADDER

function Sfx.init()
	voice("plank", snd.kWaveTriangle, 0, 0.12, 0.05, 0.12, 0.5)
	voice("knock", snd.kWaveNoise, 0, 0.03, 0, 0.02, 0.25)
	voice("down", snd.kWaveTriangle, 0, 0.06, 0, 0.05, 0.35)
	voice("tick", snd.kWaveSquare, 0, 0.015, 0, 0.01, 0.12)
	voice("buzz", snd.kWaveSquare, 0, 0.07, 0, 0.03, 0.22)
	voice("chime", snd.kWaveSine, 0, 0.3, 0.2, 0.3, 0.5)
	voice("bell", snd.kWaveTriangle, 0, 0.5, 0.1, 0.4, 0.5)
	voice("ring", snd.kWaveSine, 0, 0.2, 0.1, 0.25, 0.45)
	voice("thud", snd.kWaveNoise, 0, 0.12, 0, 0.05, 0.35)
	voice("pad", snd.kWaveSine, 0.2, 0.6, 0.3, 0.8, 0.3)
end

local function seq(name, notes, gap, len, vel)
	local now = snd.getCurrentTime()
	for i, n in ipairs(notes) do v[name]:playMIDINote(n, vel or 0.8, len or gap, now + (i - 1) * gap) end
end

local function rung(k) return LADDER[math.max(1, math.min(#LADDER, k))] end

function Sfx.play(e, G)
	local k = e.kind
	if k == "pitch" then
		if e.d == 0 then
			v.down:playMIDINote(55, 0.6, 0.07)
		else
			v.plank:playMIDINote(SIDE[e.d], 0.8, 0.12)
			if e.was == 0 then v.knock:playMIDINote(60, 0.5, 0.02, snd.getCurrentTime() + 0.05) end
		end
	elseif k == "refuse" then seq("buzz", { 43, 42 }, 0.05, 0.04)
	elseif k == "move" then v.tick:playMIDINote(86, 0.5, 0.015)
	elseif k == "aim" then v.tick:playMIDINote(81, 0.4, 0.015)
	elseif k == "edge" then v.thud:playMIDINote(40, 0.5, 0.04)
	elseif k == "grass" then v.tick:playMIDINote(e.on and 79 or 74, 0.6, 0.02)
	elseif k == "line_ok" then seq("chime", { 74, 79 }, 0.07, 0.12)
	elseif k == "unit_bad" then seq("buzz", { 47, 46 }, 0.09, 0.08)
	elseif k == "hint" then seq("chime", { 74, 79, 83 }, 0.05, 0.08, 0.5)
	elseif k == "restart" then seq("down", { 74, 67, 62 }, 0.06)
	elseif k == "solved" then seq("bell", { 67, 71, 74, 79 }, 0.08, 0.2)
	elseif k == "ring" then
		-- the campsite lights its lanterns, tent by tent, up the ladder
		v.ring:playMIDINote(rung((e.k - 1) % #LADDER + 1), 0.6, 0.12)
	elseif k == "flags" then seq("pad", { 55, 62, 67, 71 }, 0.02, 1.2, 0.5)
	elseif k == "stamp" then
		v.thud:playMIDINote(36, 1, 0.12)
		local notes = { 74, 79, 83 }
		local out = {}
		for s = 1, e.flags do out[s] = notes[s] end
		seq("bell", out, 0.18, 0.25)
	elseif k == "feat" then seq("chime", { 74, 79, 83, 86 }, 0.09, 0.2)
	elseif k == "tab" or k == "lot" or k == "focus" then v.tick:playMIDINote(k == "tab" and 79 or 86, 0.5, 0.02)
	elseif k == "locked" then seq("buzz", { 43, 42 }, 0.05, 0.04)
	elseif k == "start" then seq("plank", { 67, 71, 74 }, 0.07, 0.1, 0.6)
	elseif k == "ask" then seq("tick", { 86, 81 }, 0.05)
	end
end
