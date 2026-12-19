-- constants.lua: every tuning number. Plain Lua.
Const = {
	FPS = 30,
	BPM = 96,

	-- crank degrees per stop round a tree. A: 72, so one full turn of the crank
	-- walks the tent once round its tree (none, N, E, S, W). System menu "crank".
	PRESETS = { A = 72, B = 90, C = 120 },
	PRESET_DEFAULT = "A",
	SELECT_STEP = 36,      -- degrees per lot on the select screen

	-- d-pad auto-repeat
	REPEAT_DELAY = 0.28,
	REPEAT_EVERY = 0.11,

	-- the campsite (plus a clue gutter row and column) sits left of the panel;
	-- cell px by map size
	CELL = { [6] = 32, [7] = 29, [8] = 26, [10] = 21, [12] = 18 },
	PANEL_X = 306,         -- the panel starts here

	-- solved ceremony beats (seconds from solve)
	BEAT_PLANK = 0.12,     -- per tent lighting its lantern, in proof order
	BEAT_FLAGS = 0.7,      -- the campfire catches
	BEAT_STAMP = 0.9,      -- then the name, time and flags
	CEREMONY_MIN = 1.2,    -- A before this only skips ahead

	-- one tier table: shake and note count move together (SKILL §8)
	TIERS = {
		{ shake = 0, notes = 1 }, -- a tent
		{ shake = 1, notes = 2 }, -- a row or column met
		{ shake = 3, notes = 5 }, -- the whole campsite
	},

	UNLOCK_AHEAD = 3,      -- maps open past the number solved in a sea
}

-- feats; id, title, how. Mapped to Playdate Achievements ids of the same name.
Const.FEATS = {
	{ id = "first_camp", name = "First Night", how = "Fill any campsite" },
	{ id = "meadow", name = "Meadow Pitcher", how = "Every Meadow map" },
	{ id = "orchard", name = "Orchard Guest", how = "Every Orchard map" },
	{ id = "forest", name = "Forest Ranger", how = "Every Forest map" },
	{ id = "valley", name = "Valley Warden", how = "Every Valley map" },
	{ id = "highlands", name = "Summit Camper", how = "Every Highlands map" },
	{ id = "first_high", name = "Thin Air", how = "Fill a Highlands map" },
	{ id = "no_hint_high", name = "Trailblazer", how = "Highlands, no hint" },
	{ id = "fast_forest", name = "Quick Pegs", how = "A Forest map in 2:00" },
	{ id = "flags_10", name = "Ten Pennants", how = "3 pennants on 10 maps" },
	{ id = "daily", name = "Dawn Chorus", how = "Fill a daily campsite" },
	{ id = "streak_7", name = "Full Week", how = "Dailies 7 days running" },
	{ id = "pitched", name = "Tentmaker", how = "Pitch 1000 tents" },
	{ id = "maps_100", name = "Hundred Nights", how = "100 campsites filled" },
}
