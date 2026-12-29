-- What a flash looks like: the looks, rhythms and colors, and the code that draws
-- them on the screen edges. Sound.lua has the sounds. docs/aggro-flash-design.md.
--
-- A stage is a rectangle with a left, right, top and bottom edge: the screen, or
-- the arena in the options window. An edge effect follows an anchor (a mob's
-- nameplate, or the arena's creature) whose place is never read. Two ways:
--   Glow: textures anchored to the anchor, seen through clip frames at the edge.
--   The other looks: a picture fixed to the edge, inside "gates": clipping frames
--   anchored to the anchor, so a gate covers the left edge only while the anchor is
--   in the left 40% of the stage. Six gates of falling height make the picture
--   brightest at the mob's height.

local _, ns = ...
local Flash = {}
ns.Flash = Flash
local get, guard = ns.get, ns.guard

local MEDIA = "Interface\\AddOns\\AggroFlash\\Media\\"
ns.MEDIA = MEDIA

-- motion: how the picture moves while it is lit.
Flash.LOOKS = {
	{ "glow", "Glow", "A soft light. The first look, and the calmest." },
	{ "blade", "Blade", "One hard bright line at the very edge." },
	{ "arrows", "Arrows", "Arrows that point at the mob.", motion = "lunge" },
	{ "claws", "Claws", "Something swipes at you from the side.", motion = "lunge" },
	{ "fangs", "Fangs", "The edge of the screen bites.", motion = "lunge" },
	{ "eyes", "Eyes", "You are being watched.", flat = true },
	{ "flames", "Flames", "The edge burns, and the fire climbs.", motion = "scroll" },
	{ "storm", "Storm", "Lightning that never strikes the same way twice.", motion = "jump" },
	{ "frost", "Frost", "Ice grows in from the edge.", motion = "grow" },
	{ "thorns", "Thorns", "A vine creeps in from the edge.", motion = "grow" },
	{ "web", "Web", "You walked into something sticky.", motion = "grow" },
	{ "runes", "Runes", "Old letters, turning past the edge.", motion = "drift" },
	{ "skulls", "Skulls", "Those who did not look at the edge.", flat = true, motion = "lunge" },
	{ "slime", "Slime", "It oozes in from the edge.", motion = "grow" },
	{ "stars", "Stars", "The pretty one. The mob is still coming.", motion = "drift" },
}
-- How the color moves while the flash is lit.
Flash.TINTS = {
	{ "still", "Still", "One color from start to end." },
	{ "hot", "White-hot", "Starts white and cools down to its color." },
	{ "shimmer", "Shimmer", "Drifts a little lighter and back." },
	{ "rainbow", "Rainbow", "Runs through every color. The level color is lost." },
}
Flash.BLENDS = {
	{ "solid", "Painted", "Covers what is behind it. Easy to see in daylight." },
	{ "light", "Light", "The picture adds light to what is behind it, like a real glow. Best in dark places." },
}
-- { seconds, brightness }: no more than two peaks in one flash.
Flash.RHYTHMS = {
	{ "double", "Double", "Two quick beats.", { 0, .5, .06, 1, .12, .6, .18, .15, .26, 0, .3, .5, .36, 1, .42, .6, .48, .15, .58, 0 } },
	{ "single", "Single", "One quick beat.", { 0, .5, .06, 1, .18, .75, .42, 0 } },
	{ "heartbeat", "Heart", "A strong beat and a weaker one, like your own when something growls.", { 0, .2, .07, 1, .22, .12, .3, .72, .46, .1, .66, 0 } },
	{ "breathe", "Breathe", "One slow swell. The gentlest.", { 0, 0, .42, 1, .6, 1, 1.3, 0 } },
	{ "hold", "Hold", "Stays lit for a second, so you cannot miss it.", { 0, .4, .08, 1, .95, 1, 1.25, 0 } },
}
-- grey, green, yellow, orange, red.
-- Strong ones only: a pale color disappears on snow or wheat, whatever the level (tests/aggroflash_visibility.py).
Flash.PALETTES = {
	{ "classic", "Classic", "The game's level colors.", { "9e9e9e", "40d940", "ffd900", "ff801a", "ff140a" } },
	{ "clear", "Color-blind", "Told apart by brightness and hue also when red and green look alike.", { "8c8c8c", "1f6bff", "00c2ff", "ffc800", "ff1fb4" } },
	{ "fel", "Fel", "Poison and bad decisions.", { "6f7a68", "00b84f", "6ce000", "d2f000", "c800ff" } },
	{ "arcane", "Arcane", "Violet, more so with every level.", { "7d7a92", "5a6dff", "9a5bff", "d94dff", "ff3d9e" } },
	{ "ember", "Ember", "One fire, from coals to red alert.", { "6e5b52", "c84200", "ff6a00", "ffb400", "ff0a28" } },
}
Flash.LEVELS = { "grey", "green", "yellow", "orange", "red" }
Flash.LIMITS = { size = { 40, 200, 5 }, strength = { 20, 100, 5 }, speed = { 50, 200, 10 } }
local SIDES = { "left", "right", "top", "bottom" }
Flash.SIDES = SIDES

local function find(list, key)
	for i, v in ipairs(list) do if v[1] == key then return v, i end end
end
Flash.Find = find
-- The entry `step` places on, past the end to the start.
function Flash.Next(list, key, step)
	local _, i = find(list, key)
	return list[((i or 1) - 1 + (step or 1)) % #list + 1][1]
end

------------------------------------------------------------------------
-- Colors
------------------------------------------------------------------------

function Flash.Hex(hex)
	local r, g, b = tostring(hex):match("^(%x%x)(%x%x)(%x%x)$")
	if not r then return nil end
	return tonumber(r, 16) / 255, tonumber(g, 16) / 255, tonumber(b, 16) / 255
end
function Flash.ToHex(r, g, b)
	local function c(v) return math.floor(math.max(0, math.min(1, v)) * 255 + 0.5) end
	return string.format("%02x%02x%02x", c(r), c(g), c(b))
end
-- Hue, saturation and value, each 0 to 1, as red, green and blue.
function Flash.Hsv(h, s, v)
	h = (h % 1) * 6
	local i, f = math.floor(h), h - math.floor(h)
	local p, q, t = v * (1 - s), v * (1 - s * f), v * (1 - s * (1 - f))
	if i == 0 then return v, t, p elseif i == 1 then return q, v, p elseif i == 2 then return p, v, t
	elseif i == 3 then return p, q, v elseif i == 4 then return t, p, v end
	return v, p, q
end
-- A strong color, never close to the one before.
local lastHue = 0
function Flash.RandomColor()
	lastHue = (lastHue + 0.17 + math.random() * 0.66) % 1
	return Flash.Hsv(lastHue, 0.72 + math.random() * 0.28, 1)
end
-- Five new colors that go together, brighter for more dangerous mobs. You keep them.
function Flash.Roll()
	local hue, turn = math.random(), (math.random() < 0.5 and -1 or 1) * (0.06 + math.random() * 0.17)
	local c = {}
	for i, l in ipairs(Flash.LEVELS) do
		if i == 1 then c[l] = Flash.ToHex(Flash.Hsv(hue, 0.14, 0.58))
		else c[l] = Flash.ToHex(Flash.Hsv(hue + turn * (i - 2), 0.62 + 0.09 * (i - 2) + math.random() * 0.1, 0.7 + 0.1 * (i - 2))) end
	end
	ns.config.colors, ns.config.palette = c, "custom"
end
function Flash.ColorHex(level)
	local cfg = ns.config
	if cfg.palette == "custom" and Flash.Hex(cfg.colors[level]) then return cfg.colors[level] end
	local p = find(Flash.PALETTES, cfg.palette) or Flash.PALETTES[1]
	for i, l in ipairs(Flash.LEVELS) do if l == level then return p[4][i] end end
	return p[4][5]
end
function Flash.Color(level) return Flash.Hex(Flash.ColorHex(level)) end
-- One color of your own: the others stay what they look like now.
function Flash.SetColor(level, hex)
	local cfg = ns.config
	if not Flash.Hex(hex) then return end
	local now = {}
	for _, l in ipairs(Flash.LEVELS) do now[l] = Flash.ColorHex(l) end
	now[level] = hex:lower()
	cfg.colors, cfg.palette = now, "custom"
end

------------------------------------------------------------------------
-- Stages
------------------------------------------------------------------------

-- Glow: faint strips of falling width on each side, the widest first; together they fade inwards. Each adds the same part of
-- the color, so there is no line where the glow ends. Up to 0.1.9 there were ten of one strength, and on dark ground you saw each
-- of them. As bright at the edge as those, and about as much light in all.
local STRIPS, SHARES, RISE, SLICE = {}, {}, {}, 0.03
-- The top edge lights over TOP of the stage's width, for a mob in about the middle fifth. It is one picture that stays at the
-- edge, seen through openings that hang on the nameplate. An opening is never lit wider than the way the mob can go before it is
-- dark, so there are TILES side by side: each hangs beside the nameplate by as much as its place is beside the middle, and
-- reaches TILE_HALF of the width to both sides. So all are lit together. For a mob a little off the middle each leaves a gap, and
-- LAYERS of them, cut at other places, make that an even fade. TOP_DEPTH and TOP_SHARE: as deep and as bright as a side.
local TOP, TILES, TILE_HALF, LAYERS = 0.56, 4, 0.115, 14
local TOP_DEPTH, TOP_SHARE = 1.6, 0.132
do
	local n, most, reach = 24, 0.89, 1.46
	for i = 1, n do
		STRIPS[i] = reach * (1 - ((i - 0.5) / n) ^ (1 / 1.35))
		SHARES[i] = most / n / (1 - most / n * (i - 1))
		RISE[i] = i == 1 and 1 or 1 - (i - 0.5) / n   -- the bottom fades more slowly: its bright part is behind the action bars
	end
end
-- The other looks: gates by share of the stage's height (at the top, how much of its width each covers), and
-- the brightness each adds.
local GATES = { { 1.9, 0.26 }, { 1.2, 0.26 }, { 0.85, 0.28 }, { 0.6, 0.3 }, { 0.4, 0.34 }, { 0.24, 0.4 } }
local TOP_GATES = { { 0.5, 0.14 }, { 0.455, 0.2 }, { 0.41, 0.28 }, { 0.36, 0.34 }, { 0.3, 0.4 }, { 0.225, 0.4 } }
-- The bottom edge lights for a nameplate in the lowest LOW of the screen, the top edge for one above that.
local LOW = 0.36
local BELOW = 0.5           -- a plate this high begins to light the bottom edge, faintly; all of it from about a quarter down
local BANDS = 6             -- a picture at the bottom is lit in this many height bands, all at the same plate height
local BOTTOM_GATES = { { 0.56, 0.2 }, { 0.48, 0.24 }, { 0.4, 0.28 }, { 0.32, 0.32 }, { 0.24, 0.36 }, { 0.16, 0.4 } }
-- The action bars lie over the bottom edge, about BARS high. So everything there reaches that much farther in: up to 0.1.12 the
-- glow ended behind the bars, where it was hardly noticed.
local BARS = 110
local ART_DEPTH = 1.35   -- a picture reaches farther in than the glow for the same size
-- Behind every picture lies the glow, and the picture is a paler shade of the same color. A picture alone changes
-- the screen a quarter to half as much as the glow does, which is too soft
-- (tests/aggroflash_visibility.py measures it).
local BACK, PALE = 1, 0.35
Flash.PALE, Flash.BARS = PALE, BARS

local Stage = {}
Stage.__index = Stage

local function clipFrame(parent)
	local c = CreateFrame("Frame", nil, parent)
	pcall(c.SetClipsChildren, c, true)
	c:EnableMouse(false)
	return c
end

-- `frame` is the stage, w x h; `k` scales the size option (1 on the screen).
function Flash.NewStage(frame, w, h, k)
	return setmetatable({ frame = frame, w = w, h = h, k = k or 1, glow = {}, art = {}, sets = setmetatable({}, { __mode = "k" }), whole = {} }, Stage)
end

local EDGE_POINTS = { left = { "TOPLEFT", "BOTTOMLEFT" }, right = { "TOPRIGHT", "BOTTOMRIGHT" }, top = { "TOP" }, bottom = { "BOTTOMLEFT", "BOTTOMRIGHT" } }

function Stage:NewClip(side)
	local c = clipFrame(self.frame)
	for _, p in ipairs(EDGE_POINTS[side]) do c:SetPoint(p, self.frame, p, 0, 0) end
	if side == "top" then c:SetWidth(self.w * TOP) end
	return c
end
-- The top's openings of layer i of n, over `spread` of the width; and how far each is from the middle.
function Stage:TopTiles(kind, i, n, spread)
	self.tops = self.tops or {}
	local list = self.tops[kind .. i]
	if list then return list end
	list = {}
	self.tops[kind .. i] = list
	local parent = kind == "art" and self:ArtClip("top") or self:GlowClips("top")[1]
	local wide, stop = self.w * TOP / TILES, self.w * spread / 2
	local from = -stop
	for k = -TILES, TILES do
		local to = math.min(stop, wide * (k + (i - 0.5) / n))
		if to > from then
			local c, x = clipFrame(parent), (from + to) / 2
			c:SetPoint("TOP", parent, "TOP", x, 0)
			c:SetPoint("BOTTOM", parent, "BOTTOM", x, 0)
			c:SetWidth(to - from)
			list[#list + 1], from = { clip = c, x = x }, to
		end
	end
	return list
end
function Stage:GlowClips(side)
	local list = self.glow[side]
	if not list then
		list = {}
		for i = 1, side == "top" and 1 or #STRIPS do list[i] = self:NewClip(side) end
		self.glow[side], self.size = list, nil
	end
	return list
end
function Stage:ArtClip(side)
	if not self.art[side] then
		local c = self:NewClip(side)
		c:SetFrameLevel(self.frame:GetFrameLevel() + 3)   -- over the glow; the gates in it follow
		self.art[side], self.size = c, nil
	end
	return self.art[side]
end
-- A picture at the bottom on a nameplate, cut into bands of height. One gate for all of it showed only its tips, with nothing under
-- them, while the plate was a little too high.
function Stage:ArtBands()
	if not self.bands then
		local clip = self:ArtClip("bottom")
		self.bands, self.size = {}, nil
		for i = 1, BANDS do
			local c = clipFrame(self.frame)
			c:SetFrameLevel(clip:GetFrameLevel())
			self.bands[i] = c
		end
	end
	return self.bands
end
local function setDepth(c, side, d)
	if side == "left" or side == "right" then c:SetWidth(d) else c:SetHeight(d) end
end
-- The clip frames' depth follows the size option.
function Stage:Layout()
	local size = ns.config.size * self.k
	if self.size == size then return end
	self.size, self.depth, self.low = size, size * ART_DEPTH, math.min(size * 1.9 + BARS * self.k, self.h * 0.3)
	for side, list in pairs(self.glow) do
		for i, c in ipairs(list) do setDepth(c, side, side == "bottom" and self.low * RISE[i] or side == "top" and size * TOP_DEPTH or size * STRIPS[i]) end
	end
	for side, c in pairs(self.art) do setDepth(c, side, side == "bottom" and self.low or self.depth) end
	for i, c in ipairs(self.bands or {}) do
		c:SetPoint("BOTTOMLEFT", self.frame, "BOTTOMLEFT", 0, self.low * (i - 1) / BANDS)
		c:SetSize(self.w, self.low / BANDS)
	end
end

local function glowTexture(clip, side, whole)
	local t = clip:CreateTexture(nil, "ARTWORK")
	if side == "top" then
		t:SetTexture(MEDIA .. "edge-vignette-v.tga"); t:SetTexCoord(0, 1, 0, 1)
	elseif whole then
		t:SetTexture(MEDIA .. "edge-vignette-v.tga"); t:SetTexCoord(0, 1, 1, 0)
	elseif side == "bottom" then
		t:SetTexture(MEDIA .. "edge-vignette-v.tga"); t:SetTexCoord(0, 1, 0, SLICE)
	else
		t:SetTexture(MEDIA .. "edge-vignette-h.tga"); t:SetTexCoord(0, SLICE, 0, 1)
	end
	t:SetVertexColor(1, 1, 1, 0)
	return t
end

-- The glow that follows `anchor`: a texture reaches into the left edge only
-- while the anchor is in the left 40% of the stage, and so on. The narrow strips reach in first (Stage:Reach), so a mob near
-- that limit lights the edge faintly and not a line some way inside it.
function Stage:AnchorGlow(anchor)
	local parts = {}
	local function add(side, point, x, w, h)
		for i, c in ipairs(self:GlowClips(side)) do
			local t = glowTexture(c, side)
			t:SetSize(w, h)
			if not pcall(t.SetPoint, t, point, anchor, "CENTER", x, 0) then
				pcall(t.ClearAllPoints, t)   -- the client refused the anchor: the whole strip lights
				t:SetAllPoints(c)
				x = nil
				ns.bump("anchorRefused")
			end
			parts[#parts + 1] = { tex = t, share = SHARES[i], side = side, x = x, strip = i, anchor = anchor }
		end
	end
	local W, H = self.w, self.h
	add("left", "LEFT", -W * 0.4, 10000, H * 1.6)
	add("right", "RIGHT", W * 0.4, 10000, H * 1.6)
	-- The bottom one hangs below the anchor; Stage:Reach says how far.
	add("bottom", "TOP", 0, W * 0.6, H * 0.2)
	local top = self:GlowClips("top")[1]
	for i = 1, LAYERS do
		for _, tile in ipairs(self:TopTiles("glow", i, LAYERS, TOP)) do
			local gate = clipFrame(tile.clip)
			gate:SetSize(W * TILE_HALF * 2, H * (1 - LOW))
			if not pcall(gate.SetPoint, gate, "BOTTOM", anchor, "CENTER", tile.x, 0) then
				pcall(gate.ClearAllPoints, gate)
				gate:SetAllPoints(tile.clip)
				ns.bump("anchorRefused")
			end
			local t = glowTexture(gate, "top")
			t:SetAllPoints(top)
			parts[#parts + 1] = { tex = t, share = TOP_SHARE, side = "top", hole = tile.clip, gate = gate, anchor = anchor }
		end
	end
	return parts
end

-- Each side strip starts to show at its own inner end at the same moment, whatever the size option. So do the bottom ones, each at
-- its upper end; a picture there shows whole once the plate is in the lowest LOW of the screen, band by band at the same moment.
function Stage:Reach(parts)
	if parts.size == self.size then return end
	parts.size = self.size
	for _, p in ipairs(parts) do
		if p.side == "bottom" then
			-- It begins a glow's height above the plate, or a plate at the very bottom would cut the glow off.
			local o = p.gate or p.x and p.tex
			if o then
				pcall(o.SetPoint, o, "TOP", p.anchor, "CENTER", 0, self.low)
				local reach = p.gate and self.h * LOW - self.low * (p.band - 1) / BANDS or self.h * BELOW - self.low * RISE[p.strip]
				o:SetHeight(reach + self.low)
			end
		elseif p.x then
			local ahead = self.size * (STRIPS[1] - STRIPS[p.strip])
			local left = p.side == "left"
			pcall(p.tex.SetPoint, p.tex, left and "LEFT" or "RIGHT", p.anchor, "CENTER", p.x + (left and -ahead or ahead), 0)
		end
	end
end

-- A picture on an edge that follows `anchor`; nil when the client refuses.
-- `only`: just that side.
function Stage:AnchorArt(anchor, only)
	local parts, W, H = {}, self.w, self.h
	local refused = false
	local function add(side, point, x, gates, size, holder, band)
		if only and only ~= side then return end
		local clip = self:ArtClip(side)
		for _, g in ipairs(gates) do
			local gate = clipFrame(holder or clip)
			gate:SetSize(size(g[1]))
			if not pcall(gate.SetPoint, gate, point, anchor, "CENTER", x, 0) then
				gate:Hide()
				refused = true
				return
			end
			parts[#parts + 1] = { tex = gate:CreateTexture(nil, "ARTWORK"), share = g[2], side = side, clip = clip, hole = holder or clip, gate = gate, anchor = anchor, band = band }
		end
	end
	add("left", "LEFT", -W * 0.4, GATES, function(v) return 10000, H * v end)
	add("right", "RIGHT", W * 0.4, GATES, function(v) return 10000, H * v end)
	for i, g in ipairs(TOP_GATES) do
		for _, tile in ipairs((not only or only == "top") and self:TopTiles("art", i, #TOP_GATES, g[1]) or {}) do
			add("top", "BOTTOM", tile.x, { g }, function() return W * TILE_HALF * 2, H * (1 - LOW) end, tile.clip)
		end
	end
	if not only then
		for i, c in ipairs(self:ArtBands()) do add("bottom", "TOP", 0, BOTTOM_GATES, function(v) return W * v, H * LOW end, c, i) end
	end
	if refused then ns.bump("anchorRefused"); return nil end
	return parts
end

-- What lights for `target`: a side's name (the whole edge) or an anchor.
function Stage:Parts(target, kind)
	local whole = type(target) == "string"
	local store = whole and self.whole or self.sets
	local fx = store[target]
	if not fx then fx = { stage = self }; store[target] = fx end
	if not fx[kind] then
		if whole and kind == "glow" then
			fx.glow = {}
			for i, c in ipairs((target == "bottom" or target == "top") and {} or self:GlowClips(target)) do
				local t = glowTexture(c, target)
				t:SetAllPoints(c)
				fx.glow[i] = { tex = t, share = SHARES[i], side = target }
			end
			for i = 1, target == "top" and LAYERS or 0 do
				local t = glowTexture(self:GlowClips("top")[1], "top")
				t:SetAllPoints(self:GlowClips("top")[1])
				fx.glow[i] = { tex = t, share = TOP_SHARE, side = "top" }
			end
			for i = 1, target == "bottom" and 3 or 0 do   -- three times: its fade is steep, and the bright part is behind the bars
				local c = self:GlowClips("bottom")[1]
				local t = glowTexture(c, "bottom", true)
				t:SetAllPoints(c)
				fx.glow[i] = { tex = t, share = 0.75, side = "bottom" }
			end
		elseif target == "top" then
			fx.art = self:AnchorArt(self:ArtClip("top"), "top")   -- its sides fade, as over a mob
		elseif whole then
			local c = self:ArtClip(target)
			fx.art = { { tex = c:CreateTexture(nil, "ARTWORK"), share = 0.95, side = target, clip = c } }
		elseif kind == "glow" then
			fx.glow = self:AnchorGlow(target)
		else
			fx.art = not fx.refused and self:AnchorArt(target) or nil
			if not fx.art then
				fx.refused = true
				if not fx.glow then fx.glow = self:AnchorGlow(target) end
			end
		end
	end
	return fx
end

------------------------------------------------------------------------
-- Drawing one moment of a flash
------------------------------------------------------------------------

-- Brightness of a rhythm `t` seconds in, and whether it is over.
function Flash.Env(rhythm, t)
	local k = (find(Flash.RHYTHMS, rhythm) or Flash.RHYTHMS[1])[4]
	if t <= 0 then return k[2], false end
	for i = 3, #k, 2 do
		if t < k[i] then
			local a, b = k[i - 1], k[i + 1]
			return a + (b - a) * (t - k[i - 2]) / (k[i] - k[i - 2]), false
		end
	end
	return 0, true
end
function Flash.Length(rhythm)
	local k = (find(Flash.RHYTHMS, rhythm) or Flash.RHYTHMS[1])[4]
	return k[#k - 1]
end

-- The strip's picture is drawn for the left edge, u from the edge inwards and v
-- along it; the other edges mirror and turn it. `along`: how often it repeats.
local function coords(t, side, look, v0, along)
	local v1 = v0 + along
	if look.flat and (side == "top" or side == "bottom") then
		t:SetTexCoord(v0, 0, v0, 1, v1, 0, v1, 1)
	elseif side == "left" then t:SetTexCoord(0, v0, 0, v1, 1, v0, 1, v1)
	elseif side == "right" then t:SetTexCoord(1, v0, 1, v1, 0, v0, 0, v1)
	elseif side == "top" then t:SetTexCoord(0, v0, 1, v0, 0, v1, 1, v1)
	else t:SetTexCoord(1, v0, 0, v0, 1, v1, 0, v1) end
end

-- Puts the picture `out` of its depth outside the edge (0: all of it shows).
local function slide(p, depth, out)
	local t, c, d = p.tex, p.clip, depth * out
	t:ClearAllPoints()
	local x = p.side == "left" and -d or p.side == "right" and d or 0
	local y = p.side == "top" and d or p.side == "bottom" and -d or 0
	t:SetPoint("TOPLEFT", c, "TOPLEFT", x, y)
	t:SetPoint("BOTTOMRIGHT", c, "BOTTOMRIGHT", x, y)
end

local function pale(v) return v + (1 - v) * PALE end

local function draw(fx, bright)
	local look, t = fx.look, fx.t
	local art = fx.kind == "art"
	local motion = art and look.motion
	local out, v0 = 0, 0
	local r, g, b = fx.r, fx.g, fx.b
	if fx.tint == "hot" then
		local k = math.max(0, 1 - t / (fx.length * 0.6))
		r, g, b = r + (1 - r) * k, g + (1 - g) * k, b + (1 - b) * k
	elseif fx.tint == "shimmer" then
		local k = 0.25 - 0.25 * math.cos(t * 13)
		r, g, b = r + (1 - r) * k, g + (1 - g) * k, b + (1 - b) * k
	elseif fx.tint == "rainbow" then
		r, g, b = Flash.Hsv(fx.seed + t * 1.1, 0.85, 1)
	end
	if motion == "lunge" then out = (1 - bright) * 0.35
	elseif motion == "grow" then
		-- All of it is there while the flash is still bright.
		local g = math.min(1, t / (fx.length * 0.22))
		out = (1 - g) * (1 - g) * 0.8
	elseif motion == "scroll" then v0 = fx.seed + t * 0.55
	elseif motion == "drift" then v0 = fx.seed + t * 0.09
	elseif motion == "jump" then
		if not fx.jumpAt or t >= fx.jumpAt then fx.jumpAt, fx.seed = t + 0.075, math.random() end
		v0 = fx.seed
	end
	local st = fx.stage
	local a = bright * ns.config.strength / 100
	if art then
		for _, p in ipairs(fx.glow) do p.tex:SetVertexColor(r, g, b, a * p.share * BACK) end
		r, g, b = pale(r), pale(g), pale(b)
	end
	for _, p in ipairs(fx[fx.kind]) do
		if art then
			local side = p.side
			local depth = side == "bottom" and st.low or st.depth
			local long = (side == "left" or side == "right") and st.h or side == "top" and st.w * TOP or st.w
			coords(p.tex, side, look, v0, long / (4 * depth))
			if motion == "lunge" or motion == "grow" or not fx.placed then slide(p, depth, out) end
		end
		p.tex:SetVertexColor(r, g, b, a * p.share)
	end
	fx.placed = true
end

-- One frame moves every flash that is lit, and is hidden while none is.
local driver
local lit = {}
Flash.lit = lit
local function step(_, elapsed)
	for i = #lit, 1, -1 do
		local fx = lit[i]
		fx.t = fx.t + elapsed * fx.speed
		local bright, over = Flash.Env(fx.rhythm, fx.t)
		draw(fx, bright)
		if over then table.remove(lit, i); fx.on = false end
	end
	if #lit == 0 then driver:Hide() end
end
Flash.Step = step

local function dark(parts)
	for _, p in ipairs(parts or {}) do p.tex:SetVertexColor(1, 1, 1, 0) end
end

-- Lights `target` (a side's name or an anchor) on a stage. o: `once` (one beat
-- where the rhythm has two quick ones), `elite`, `look`.
function Stage:Play(target, level, o)
	o = o or {}
	local cfg = ns.config
	local key = o.look or (o.elite and cfg.eliteLook ~= "same" and cfg.eliteLook) or cfg.look
	if cfg.shuffle and key == cfg.look and not o.look then key = Flash.LOOKS[math.random(#Flash.LOOKS)][1] end
	local look = find(Flash.LOOKS, key) or Flash.LOOKS[1]
	local kind = look[1] == "glow" and "glow" or "art"
	local fx = self:Parts(target, "glow")
	if kind == "art" then self:Parts(target, "art") end
	if not fx[kind] then kind = "glow" end   -- the picture's anchor was refused
	self:Layout()
	self:Reach(fx.glow)
	if fx.art then self:Reach(fx.art) end
	if kind == "glow" then dark(fx.art) end
	if kind == "art" and fx.file ~= look[1] then
		for _, p in ipairs(fx.art) do
			local flat = look.flat and (p.side == "top" or p.side == "bottom")
			-- It repeats along the edge only: across it, the far side would bleed into the near one.
			p.tex:SetTexture(MEDIA .. "Looks\\" .. look[1] .. (flat and "-flat" or "") .. ".tga", flat and "REPEAT" or "CLAMP", flat and "CLAMP" or "REPEAT")
		end
		fx.file = look[1]
	end
	fx.kind, fx.look, fx.t, fx.placed, fx.jumpAt = kind, look, 0, false, nil
	fx.seed = math.random()
	fx.rhythm = (o.once and cfg.rhythm == "double") and "single" or cfg.rhythm
	fx.length = Flash.Length(fx.rhythm)
	fx.speed = cfg.speed / 100
	fx.tint = cfg.tint
	-- The glow behind a picture is always painted: light alone does not show on snow.
	for part, mode in pairs({ glow = kind == "glow" and cfg.blend or "solid", art = cfg.blend }) do
		if fx[part] and fx[part].blend ~= mode then
			fx[part].blend = mode
			for _, p in ipairs(fx[part]) do pcall(p.tex.SetBlendMode, p.tex, mode == "light" and "ADD" or "BLEND") end
		end
	end
	if cfg.palette == "random" then fx.r, fx.g, fx.b = Flash.RandomColor() else fx.r, fx.g, fx.b = Flash.Color(level) end
	if not fx.on then fx.on = true; lit[#lit + 1] = fx end
	draw(fx, (Flash.Env(fx.rhythm, 0)))
	if not driver then
		driver = CreateFrame("Frame")
		ns.script(driver, "OnUpdate", step)
	end
	driver:Show()
	return fx
end
function Stage:Stop()
	for i = #lit, 1, -1 do
		local fx = lit[i]
		if fx.stage == self then dark(fx.glow); dark(fx.art); fx.on = false; table.remove(lit, i) end
	end
end

------------------------------------------------------------------------
-- The screen's own edges
------------------------------------------------------------------------

local screen
function Flash.Screen()
	local w, h = get(UIParent.GetWidth, UIParent), get(UIParent.GetHeight, UIParent)
	w = type(w) == "number" and w > 0 and w or 1920
	h = type(h) == "number" and h > 0 and h or 1080
	if screen and screen.w == w and screen.h == h then return screen end
	if screen then screen:Stop() end   -- another resolution or UI scale
	local f = CreateFrame("Frame", nil, UIParent)
	f:SetAllPoints(UIParent)
	f:SetFrameStrata("BACKGROUND")
	f:EnableMouse(false)
	screen = Flash.NewStage(f, w, h, 1)
	return screen
end

-- A flash for a mob on its nameplate, or on a whole side of the screen.
function Flash.Mob(plate, level, o)
	local fx = Flash.Screen():Play(plate, level, o)
	if o and o.sound then Flash.Sound(level, o) end
	if ns.Eye then ns.Eye.Blink(fx.r, fx.g, fx.b) end
end
Flash.Side = Flash.Mob

-- Left yellow, top orange, right red, then the bottom with the sound: something behind you attacks.
function Flash.Test()
	local gap = math.max(0.7, Flash.Length(ns.config.rhythm) / (ns.config.speed / 100) + 0.15)
	for i, s in ipairs({ { "left", "yellow" }, { "top", "orange" }, { "right", "red" }, { "bottom", "red" } }) do
		ns.after((i - 1) * gap, function() Flash.Side(s[1], s[2], { sound = i == 4 }) end)
	end
end
-- Both sides at once, for a look you are choosing.
function Flash.Show(look, level)
	Flash.Side("left", level or "red", { look = look })
	Flash.Screen():Play("right", level or "red", { look = look })
end

------------------------------------------------------------------------
-- A look as a line of text, to share
------------------------------------------------------------------------

function Flash.Code()
	local c, hex = ns.config, {}
	for i, l in ipairs(Flash.LEVELS) do hex[i] = Flash.ColorHex(l) end
	return table.concat({ "AF1", c.look, c.eliteLook, c.rhythm, c.size, c.strength, c.speed, c.sound, table.concat(hex, "."),
		c.tint, c.blend, (c.palette == "random" and "r" or "") .. (c.shuffle and "s" or "") .. "-" }, ":")
end

local function inRange(key, v)
	v = tonumber(v)
	local l = Flash.LIMITS[key]
	if not v or v ~= v then return nil end
	return math.max(l[1], math.min(l[2], math.floor(v + 0.5)))
end
-- The options a code holds, or nil when the text is no look code. The last three
-- parts came with 0.1.2; a code from 0.1.1 ends before them.
function Flash.ReadCode(text)
	local p = {}
	for part in (tostring(text or ""):gsub("%s", "") .. ":"):gmatch("(.-):") do p[#p + 1] = part end
	if p[1] ~= "AF1" or #p < 9 then return nil end
	local hex, n = {}, 0
	for h in (p[9] .. "."):gmatch("(.-)%.") do
		n = n + 1
		if Flash.LEVELS[n] and Flash.Hex(h) then hex[Flash.LEVELS[n]] = h:lower() end
	end
	local parts = Flash.SoundParts(p[8])
	local sound = parts and table.concat(parts, ".")
	local size, strength, speed = inRange("size", p[5]), inRange("strength", p[6]), inRange("speed", p[7])
	if n ~= 5 or not (hex.grey and hex.green and hex.yellow and hex.orange and hex.red) or not (size and strength and speed)
		or not find(Flash.LOOKS, p[2]) or not (p[3] == "same" or find(Flash.LOOKS, p[3])) or not find(Flash.RHYTHMS, p[4])
		or not sound then
		return nil
	end
	local flags = p[12] or ""
	local c = { look = p[2], eliteLook = p[3], rhythm = p[4], size = size, strength = strength, speed = speed, sound = sound, colors = hex, palette = "custom",
		tint = find(Flash.TINTS, p[10]) and p[10] or "still", blend = find(Flash.BLENDS, p[11]) and p[11] or "solid", shuffle = flags:find("s", 1, true) ~= nil }
	for _, pal in ipairs(Flash.PALETTES) do
		local same = true
		for i, l in ipairs(Flash.LEVELS) do if pal[4][i] ~= hex[l] then same = false end end
		if same then c.palette = pal[1] end
	end
	if flags:find("r", 1, true) then c.palette = "random" end
	return c
end
-- true, or false when the text is no look code (nothing changes then).
function Flash.UseCode(text)
	local c = Flash.ReadCode(text)
	if not c then return false end
	for k, v in pairs(c) do ns.config[k] = v end
	return true
end

-- Whole looks to start from, as codes.
Flash.STYLES = {
	{ "Classic", "The plain glow in the game's own colors.", "AF1:glow:same:double:90:80:100:toast.flag.boss:9e9e9e.40d940.ffd900.ff801a.ff140a:still:solid:-" },
	{ "Molten", "Fire that starts white. The dangerous ones roar.", "AF1:flames:same:heartbeat:110:90:90:low.flag.dragon:6e5b52.c84200.ff6a00.ffb400.ff0a28:hot:solid:-" },
	{ "Murloc", "Mrglgl. Wet, green and too close.", "AF1:slime:same:double:110:90:100:murloc.murloc.murloc:5f7f7a.00c8a0.00e07a.a4f000.ff2fc8:shimmer:solid:-" },
	{ "Winterspring", "Ice that snaps shut, and a wendigo behind it.", "AF1:frost:same:breathe:110:90:100:toast.yeti.yeti:8a97a6.2f7dff.00b0ff.00e5f0.6a3dff:hot:solid:-" },
	{ "Duskwood", "Something is looking at you. It is a worgen.", "AF1:eyes:same:hold:120:95:100:low.worgen.wolf:6b6b78.4fae3c.f0c800.ff8a1f.ff2a1a:still:solid:-" },
	{ "Stranglethorn", "Claws, and fangs for the big ones.", "AF1:claws:fangs:double:120:90:100:growl.cat.cat:7d8a63.2fc02f.d8e000.ff9a1f.ff3b14:still:solid:-" },
	{ "Naxxramas", "Webs, and wails. Elites are skulls.", "AF1:web:skulls:single:125:90:80:gong.banshee.loath:7a7f72.12b85a.8cf000.a45cff.e600ff:shimmer:solid:-" },
	{ "Dalaran", "Violet runes that glow, and a bell.", "AF1:runes:same:breathe:125:90:130:toast.bell.beware:7d7a92.5a6dff.9a5bff.d94dff.ff3d9e:shimmer:light:-" },
	{ "Scholomance", "Skulls, and a banshee who knew them.", "AF1:skulls:same:heartbeat:125:95:90:gong.banshee.boss:6f6a60.6fae2f.e8dc00.ff8f1f.ff2a14:still:solid:-" },
	{ "Darkmoon Faire", "Another look and color every time. Each mob has its own voice.", "AF1:stars:same:double:120:90:100:voice.voice.voice:9e9e9e.40d940.ffd900.ff801a.ff140a:hot:solid:rs-" },
}
-- Your own: four places, each one look code.
Flash.PLACES = 4
function Flash.Mine(i)
	local code = type(ns.db.mine) == "table" and ns.db.mine[i]
	return type(code) == "string" and Flash.ReadCode(code) and code or nil
end
function Flash.Keep(i, code)
	if type(ns.db.mine) ~= "table" then ns.db.mine = {} end
	-- "" and not nil: a list with a hole would lose its later places in the saved file.
	for k = 1, Flash.PLACES do ns.db.mine[k] = type(ns.db.mine[k]) == "string" and ns.db.mine[k] or "" end
	ns.db.mine[i] = code or ""
end

-- A random look: never the one you have.
function Flash.Surprise()
	local c = ns.config
	c.look = Flash.Next(Flash.LOOKS, c.look, math.random(1, #Flash.LOOKS - 1))
	c.rhythm = Flash.RHYTHMS[math.random(#Flash.RHYTHMS)][1]
	if math.random() < 0.4 then c.palette = Flash.PALETTES[math.random(#Flash.PALETTES)][1] else Flash.Roll() end
	c.tint = Flash.TINTS[math.random(#Flash.TINTS)][1]
	c.blend = Flash.BLENDS[math.random(#Flash.BLENDS)][1]
	c.shuffle = false
	c.size = 60 + 5 * math.random(0, 18)
	c.speed = 80 + 10 * math.random(0, 6)
	return c.look
end

-- Saved options that no longer fit go back to the first ones.
function Flash.Repair(c, defaults)
	if not find(Flash.LOOKS, c.look) then c.look = defaults.look end
	if c.eliteLook ~= "same" and not find(Flash.LOOKS, c.eliteLook) then c.eliteLook = "same" end
	if not find(Flash.RHYTHMS, c.rhythm) then c.rhythm = defaults.rhythm end
	if not find(Flash.TINTS, c.tint) then c.tint = defaults.tint end
	if not find(Flash.BLENDS, c.blend) then c.blend = defaults.blend end
	local parts = Flash.SoundParts(c.sound)
	c.sound = parts and table.concat(parts, ".") or defaults.sound
	if c.palette ~= "custom" and c.palette ~= "random" and not find(Flash.PALETTES, c.palette) then c.palette = defaults.palette end
	for key in pairs(Flash.LIMITS) do c[key] = inRange(key, c[key]) or defaults[key] end
end
