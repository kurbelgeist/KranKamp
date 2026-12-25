-- art.lua: drawing the campsite at night. The ground is black with a few
-- twinkling stars at the edges; trees are white pines; a tent is a white
-- A-frame with a black door, tied to its tree by a guy-line, swung round the
-- tree by the crank. Tent counts sit in a gutter row and column. Board
-- geometry lives in Art.layout and nowhere else.

local pd <const> = playdate
local gfx <const> = pd.graphics

Art = {}

local W <const>, B <const> = gfx.kColorWhite, gfx.kColorBlack
-- 1 bits are white
local GREY <const> = { 0xAA, 0x55, 0xAA, 0x55, 0xAA, 0x55, 0xAA, 0x55 }
local DARK <const> = { 0x88, 0x00, 0x22, 0x00, 0x88, 0x00, 0x22, 0x00 }
local HATCH <const> = { 0x88, 0x44, 0x22, 0x11, 0x88, 0x44, 0x22, 0x11 }
local GROUND <const> = { 0x00, 0x00, 0x00, 0x04, 0x00, 0x00, 0x00, 0x40 }
Art.GREY, Art.DARK, Art.HATCH = GREY, DARK, HATCH

Art.fonts = {}
function Art.init()
	Art.fonts.big = gfx.font.new("fonts/Roobert-24-Medium")
	Art.fonts.mid = gfx.font.new("fonts/Roobert-20-Medium")
	Art.fonts.bold = gfx.font.new("fonts/Roobert-11-Bold")
	Art.fonts.small = gfx.font.new("fonts/Roobert-10-Bold")
	Art.fonts.tiny = gfx.font.new("fonts/Nontendo-Bold")
	Art.titleImg = gfx.image.new("images/title")
end

-- white text, left/center/right aligned (black = true for black)
function Art.text(s, x, y, font, align, black)
	font = font or Art.fonts.bold
	gfx.setImageDrawMode(black and gfx.kDrawModeFillBlack or gfx.kDrawModeFillWhite)
	local w = font:getTextWidth(s)
	if align == "center" then x = x - w // 2 elseif align == "right" then x = x - w end
	font:drawText(s, x, y)
	gfx.setImageDrawMode(gfx.kDrawModeCopy)
	return w
end

function Art.clock(secs)
	secs = math.floor(secs)
	return string.format("%d:%02d", secs // 60, secs % 60)
end

-- ------------------------------------------------------------------ layout

-- the grid's cell size and origin inside a box; the gutter (counts) takes one
-- cell above and one to the left unless bare
function Art.layout(Bd, cs, left, top, width, height, bare)
	width, height = width or Const.PANEL_X, height or 240
	local g = bare and 0 or 1
	cs = cs or Const.CELL[Bd.w] or math.min(width // (Bd.w + g), height // (Bd.h + g))
	local x0 = (left or 0) + (width - (Bd.w + g) * cs) // 2 + g * cs
	local y0 = (top or 0) + (height - (Bd.h + g) * cs) // 2 + g * cs
	return { cs = cs, x0 = x0, y0 = y0, w = Bd.w * cs, h = Bd.h * cs }
end

function Art.centre(L, r, c) return L.x0 + (c - 1) * L.cs + L.cs // 2, L.y0 + (r - 1) * L.cs + L.cs // 2 end

-- ------------------------------------------------------------------ sky

local STARS = {}
for i = 1, 60 do STARS[i] = { (i * 97) % 400, (i * 53 + i * i) % 240, i % 7 } end

function Art.stars(x0, y0, x1, y1, t, count)
	gfx.setColor(W)
	for i = 1, count or 40 do
		local s = STARS[i]
		local x, y = s[1], s[2]
		if x >= x0 and x < x1 and y >= y0 and y < y1 then
			local tw = math.floor(t * 2 + s[3]) % 7
			if tw ~= 0 then gfx.drawPixel(x, y) end
			if s[3] == 3 and tw > 3 then gfx.drawPixel(x - 1, y); gfx.drawPixel(x + 1, y); gfx.drawPixel(x, y - 1); gfx.drawPixel(x, y + 1) end
		end
	end
end

-- ------------------------------------------------------------------ actors

-- a tree: a round white crown on a trunk, two black leaf marks; round, so it
-- never reads as a tent (identity by silhouette, SKILL §9)
function Art.tree(cx, cy, cs, lit)
	local s = cs // 2 - 1
	local R = math.max(4, s * 2 // 3)
	local ccy = cy - s + R + 1
	gfx.setColor(W)
	gfx.fillRect(cx - 1, ccy + R - 2, 3, cy + s - (ccy + R - 2) + 1)
	gfx.fillRect(cx - 3, cy + s - 1, 7, 2)
	gfx.fillCircleAtPoint(cx, ccy, R)
	if R >= 6 then
		gfx.setColor(B)
		gfx.drawLine(cx - R // 2, ccy - 1, cx - R // 2 + 2, ccy + 1)
		gfx.drawLine(cx + 1, ccy - R // 2, cx + 3, ccy - R // 2 + 2)
		gfx.drawLine(cx + R // 3, ccy + R // 3, cx + R // 3 + 2, ccy + R // 3 + 2)
	end
end

-- a tent: an A-frame with a black door, a pennant when raised. ghost: an
-- outline only (still being swung round)
function Art.tent(cx, cy, cs, ghost, pennant, glow)
	local s = cs // 2 - 2
	local top, base = cy - s + 1, cy + s - 1
	gfx.setColor(W)
	if glow then
		gfx.setPattern(DARK)
		gfx.fillCircleAtPoint(cx, cy, cs // 2 + 3)
		gfx.setColor(W)
	end
	if ghost then
		gfx.setLineWidth(2)
		gfx.drawLine(cx, top, cx - s, base); gfx.drawLine(cx, top, cx + s, base)
		gfx.drawLine(cx - s, base, cx + s, base)
		gfx.setLineWidth(1)
		return
	end
	gfx.fillTriangle(cx, top, cx - s - 1, base, cx + s + 1, base)
	gfx.setColor(B)
	gfx.fillTriangle(cx, top + s // 2 + 1, cx - s // 3, base, cx + s // 3, base)
	gfx.drawLine(cx, top + 2, cx, top + s // 2)
	if pennant then
		gfx.setColor(W)
		gfx.drawLine(cx, top, cx, top - 5)
		gfx.fillTriangle(cx + 1, top - 5, cx + 1, top - 2, cx + 5, top - 3)
	end
end

-- the player's grass mark: a little tuft
function Art.tuft(cx, cy)
	gfx.setColor(W)
	gfx.drawLine(cx - 3, cy + 2, cx - 4, cy - 1)
	gfx.drawLine(cx, cy + 2, cx, cy - 3)
	gfx.drawLine(cx + 3, cy + 2, cx + 4, cy - 1)
end

-- the tent's position at angle a (degrees, 0 = north, clockwise) round its tree
local function orbit(L, T, a)
	local cx, cy = Art.centre(L, T.r, T.c)
	local rad = math.rad(a)
	return cx + math.floor(math.sin(rad) * L.cs + 0.5), cy - math.floor(math.cos(rad) * L.cs + 0.5)
end
local ANG <const> = { 0, 90, 180, 270 }

-- ------------------------------------------------------------------ board

function Art.board(P, t, frac)
	local Bd = P.B
	local L = P.coach and Art.layout(Bd, 22, 0, 0, Const.PANEL_X, 166) or Art.layout(Bd)
	P.L = L
	local cs = L.cs
	local S = P.S
	local quiet = not Game.settled(P)
	-- the ground: a faint pattern and the corner dots of the grid
	gfx.setPattern(GROUND)
	gfx.fillRect(L.x0, L.y0, L.w, L.h)
	gfx.setColor(W)
	for r = 0, Bd.h do
		for c = 0, Bd.w do gfx.drawPixel(L.x0 + c * cs, L.y0 + r * cs) end
	end
	gfx.drawRect(L.x0 - 2, L.y0 - 2, L.w + 4, L.h + 4)
	Art.stars(0, 0, Const.PANEL_X - 2, L.y0 - cs - 2, t, 30)
	-- counts: a ring when met, hatched when the line can no longer be met
	local f = cs >= 24 and Art.fonts.bold or Art.fonts.small
	local function count(n, cx, cy, st, short, blocked)
		local R = cs // 2 - 2
		if short and not quiet and (t * 4) % 2 < 1.3 then
			gfx.setPattern(HATCH); gfx.fillCircleAtPoint(cx, cy, R)
			gfx.setColor(B); gfx.fillCircleAtPoint(cx, cy, R - 3)
			Art.text(tostring(n), cx, cy - f:getHeight() // 2, f, "center")
		elseif st == "ok" then
			-- a thin ring on small cells: a 2 px one swallows the top and
			-- bottom of a "0" and leaves it reading as "11"
			gfx.setColor(W); gfx.setLineWidth(cs >= 24 and 2 or 1); gfx.drawCircleAtPoint(cx, cy, R); gfx.setLineWidth(1)
			Art.text(tostring(n), cx, cy - f:getHeight() // 2, f, "center")
		else
			gfx.setColor(W); gfx.fillCircleAtPoint(cx, cy, R)
			Art.text(tostring(n), cx, cy - f:getHeight() // 2 + 1, f, "center", true)
		end
		if blocked and (t * 8) % 2 < 1 then
			gfx.setColor(W); gfx.setLineWidth(2); gfx.drawCircleAtPoint(cx, cy, R + 3); gfx.setLineWidth(1)
		end
	end
	local cr, cc = P.r, P.c
	for r = 1, Bd.h do
		local cx, cy = L.x0 - cs // 2 - 2, L.y0 + (r - 1) * cs + cs // 2
		count(Bd.rowc[r], cx, cy, S.row[r], S.shortRow[r], P.blockLine.row and r == P.blockR)
		if r == cr then gfx.setColor(W); gfx.fillTriangle(L.x0 - 3, cy, L.x0 - 6, cy - 3, L.x0 - 6, cy + 3) end
	end
	for c = 1, Bd.w do
		local cx, cy = L.x0 + (c - 1) * cs + cs // 2, L.y0 - cs // 2 - 2
		count(Bd.colc[c], cx, cy, S.col[c], S.shortCol[c], P.blockLine.col and c == P.blockC)
		if c == cc then gfx.setColor(W); gfx.fillTriangle(cx, L.y0 - 3, cx - 3, L.y0 - 6, cx + 3, L.y0 - 6) end
	end
	-- grass marks
	for cell in pairs(Bd.grass) do
		local r, c = Board.rc(Bd, cell)
		Art.tuft(Art.centre(L, r, c))
	end
	-- the orbit of the cursor's tree: a dotted ring, a dot on every stop the
	-- tent may take next
	local k = P.k
	if k and not P.confirm then
		local T = Bd.trees[k]
		local cx, cy = Art.centre(L, T.r, T.c)
		gfx.setColor(W)
		local ph = math.floor(t * 20) % 12
		for a = ph, 359, 12 do
			local x, y = orbit(L, T, a)
			gfx.drawPixel(x, y)
		end
		for d = 1, 4 do
			if d ~= Bd.dir[k] and Board.canPlace(Bd, k, d) then
				local x, y = orbit(L, T, ANG[d])
				gfx.fillCircleAtPoint(x, y, 2)
			end
		end
	end
	-- trees, guy-lines, tents
	for j, T in ipairs(Bd.trees) do
		local cx, cy = Art.centre(L, T.r, T.c)
		local blink = P.block[j] and (t * 8) % 2 < 1
		local stuck = S.stuck[j] and not quiet and (t * 4) % 2 < 1.3
		if stuck then
			gfx.setPattern(HATCH); gfx.fillCircleAtPoint(cx, cy, cs // 2)
		end
		if not blink then Art.tree(cx, cy, cs) end
		local d = Bd.dir[j]
		local swinging = (j == k) and frac ~= 0
		if d > 0 and not swinging then
			local x, y = orbit(L, T, ANG[d])
			gfx.setColor(W)
			gfx.drawLine(cx + (x - cx) // 3, cy + (y - cy) // 3, cx + (x - cx) * 2 // 3, cy + (y - cy) * 2 // 3)
			if not blink then Art.tent(x, y, cs, false, false, P.flash[j] ~= nil) end
		end
	end
	-- the tent being swung: drawn on the arc between its side and the next stop
	if k and frac ~= 0 then
		local dir = frac > 0 and 1 or -1
		local nd = Board.nextDir(Bd, k, dir)
		local T = Bd.trees[k]
		local d = Bd.dir[k]
		if nd then
			local a0 = d > 0 and ANG[d] or (dir > 0 and -45 or 315)
			local a1 = nd > 0 and ANG[nd] or (dir > 0 and 315 or -45)
			if dir > 0 and a1 < a0 then a1 = a1 + 360 end
			if dir < 0 and a1 > a0 then a1 = a1 - 360 end
			local a = a0 + (a1 - a0) * math.min(0.95, math.abs(frac))
			local x, y = orbit(L, T, a)
			Art.tent(x, y, cs, true)
			if d > 0 then
				local x0, y0 = orbit(L, T, ANG[d])
				Art.tent(x0, y0, cs, true)
			end
		elseif d > 0 then
			local x, y = orbit(L, T, ANG[d])
			Art.tent(x, y, cs)
		end
	end
	-- the cursor: a thick square that breathes
	local x, y = L.x0 + (cr - 1) * 0 + (cc - 1) * cs, L.y0 + (cr - 1) * cs
	local g = 1 + math.floor(math.sin(t * 6) + 1)
	gfx.setColor(W)
	gfx.setLineWidth(2)
	gfx.drawRoundRect(x - g, y - g, cs + 2 * g, cs + 2 * g, 4)
	gfx.setLineWidth(1)
	return L
end

-- ------------------------------------------------------------------ panel

-- the compass: a dial whose needle shows the tree's side, and turns with the crank
function Art.compass(x, y, r, angle, d)
	gfx.setColor(W)
	gfx.setLineWidth(2)
	gfx.drawCircleAtPoint(x, y, r)
	gfx.setLineWidth(1)
	for k = 0, 3 do
		local a = math.rad(k * 90)
		local on = d == k + 1
		local px, py = x + math.floor(math.sin(a) * (r - 5)), y - math.floor(math.cos(a) * (r - 5))
		if on then gfx.fillCircleAtPoint(px, py, 4) else gfx.fillRect(px - 1, py - 1, 3, 3) end
	end
	local a = math.rad(angle)
	local nx, ny = x + math.floor(math.sin(a) * (r - 9)), y - math.floor(math.cos(a) * (r - 9))
	gfx.setLineWidth(3)
	gfx.drawLine(x, y, nx, ny)
	gfx.setLineWidth(1)
	gfx.fillCircleAtPoint(x, y, 3)
end

-- a pennant on a pole: the rating (up = earned)
function Art.flag(x, y, up, size)
	size = size or 18
	gfx.setColor(W)
	gfx.fillRect(x, y - size, 2, size + 2)
	if up then
		gfx.fillTriangle(x + 2, y - size, x + 2, y - size + size // 2, x + 2 + size * 2 // 3, y - size + size // 4)
	else
		gfx.drawTriangle(x + 2, y - size, x + 2, y - size + size // 2, x + 2 + size * 2 // 3, y - size + size // 4)
	end
end

-- tab icons: a calendar, the five campsites, a medal
function Art.tabIcon(kind, x, y, on)
	gfx.setColor(W)
	if on then
		gfx.fillCircleAtPoint(x, y + 1, 13)
		gfx.setColor(B)
	end
	if kind == "daily" then
		gfx.drawRect(x - 8, y - 6, 16, 15)
		gfx.fillRect(x - 8, y - 6, 16, 4)
		gfx.fillRect(x - 3, y + 1, 6, 5)
		gfx.fillRect(x - 5, y - 9, 2, 4); gfx.fillRect(x + 3, y - 9, 2, 4)
	elseif kind == "feats" then
		gfx.drawCircleAtPoint(x, y + 2, 7)
		gfx.fillTriangle(x - 5, y - 9, x - 1, y - 9, x - 3, y - 3)
		gfx.fillTriangle(x + 1, y - 9, x + 5, y - 9, x + 3, y - 3)
		gfx.fillCircleAtPoint(x, y + 2, 3)
	elseif kind == 1 then
		-- Meadow: three tufts
		for _, dx in ipairs({ -7, 0, 7 }) do
			gfx.drawLine(x + dx - 2, y + 6, x + dx - 3, y); gfx.drawLine(x + dx, y + 6, x + dx, y - 3); gfx.drawLine(x + dx + 2, y + 6, x + dx + 3, y)
		end
	elseif kind == 2 then
		-- Orchard: a round tree
		gfx.fillCircleAtPoint(x, y - 2, 7)
		gfx.fillRect(x - 1, y + 3, 3, 7)
	elseif kind == 3 then
		-- Forest: two pines
		gfx.fillTriangle(x - 5, y - 9, x - 11, y + 7, x + 1, y + 7)
		gfx.fillTriangle(x + 5, y - 6, x - 1, y + 9, x + 11, y + 9)
	elseif kind == 4 then
		-- Valley: two hills and a river
		gfx.fillTriangle(x - 12, y + 8, x - 5, y - 4, x + 2, y + 8)
		gfx.fillTriangle(x - 2, y + 8, x + 5, y - 6, x + 12, y + 8)
	elseif kind == 5 then
		-- Highlands: a peak with snow
		gfx.fillTriangle(x - 11, y + 9, x, y - 10, x + 11, y + 9)
		if on then gfx.setColor(W) else gfx.setColor(B) end
		gfx.fillTriangle(x - 4, y - 3, x, y - 10, x + 4, y - 3)
	end
	gfx.setColor(W)
end

-- a campsite drawn small: trees as triangles, tents too when solved
function Art.miniMap(p, x0, y0, cs, solved)
	local Bd = Board.new(p)
	local L = { cs = cs, x0 = x0, y0 = y0, w = Bd.w * cs, h = Bd.h * cs }
	gfx.setColor(W)
	gfx.drawRect(x0 - 3, y0 - 3, L.w + 6, L.h + 6)
	for k, T in ipairs(Bd.trees) do
		local cx, cy = Art.centre(L, T.r, T.c)
		local s = math.max(2, cs // 2 - 1)
		gfx.fillCircleAtPoint(cx, cy, s)
		if solved then
			local cell = Board.cellOf(Bd, k, Bd.pair[k])
			local r, c = Board.rc(Bd, cell)
			local tx, ty = Art.centre(L, r, c)
			gfx.drawTriangle(tx, ty - s, tx - s, ty + s, tx + s, ty + s)
		end
	end
	return L
end

-- every campsite gets a name, the same one every time
local ADJ <const> = { "Owl", "Fern", "Birch", "Ember", "Lantern", "Moss", "Pine", "Heron", "Fox",
	"Thistle", "Willow", "Badger", "Cedar", "Juniper", "Hazel", "Larch", "Bramble" }
local NOUN <const> = { "Hollow", "Glade", "Clearing", "Ridge", "Brook", "Dell", "Copse", "Knoll",
	"Meadow", "Bend", "Hill", "Falls", "Tarn", "Ford" }
function Art.mapName(p, salt)
	local h = (p.grade * 31 + #p.order * 7 + (salt or 0) * 13 + p.w * 17)
	for k = 1, #p.cells, 5 do h = (h * 33 + p.cells:byte(k)) % 1000003 end
	return ADJ[h % #ADJ + 1] .. " " .. NOUN[(h // #ADJ) % #NOUN + 1]
end
