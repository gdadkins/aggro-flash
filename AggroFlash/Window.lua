-- The options window: the arena and the looks at the left, six pages at the right.
-- Sizes, colors and states: docs/aggro-flash-design.md.

local _, ns = ...
local Window, UI = {}, ns.UI
ns.Window = Window
local Flash, Arena = ns.Flash, ns.Arena

local W, H, PAD, RIGHT, RW = 860, 660, 16, 480, 364
local f
local pages, refresh = {}, {}
Window.tab = "styles"

-- A value changed: save it, show it everywhere, play it.
local function set(key, value, quiet)
	ns.config[key] = value
	ns.Changed()
	if not quiet then Arena.Show() end
end
Window.Set = set
local function onRefresh(fn) refresh[#refresh + 1] = fn end

------------------------------------------------------------------------
-- The left side
------------------------------------------------------------------------

-- The set of sounds you have, by name.
function Window.SoundName(sound)
	for _, s in ipairs(Flash.SETS) do if s[4] == (sound or ns.config.sound) then return s[2] end end
	return "Your own"
end
-- The look you have in a few words.
function Window.Describe()
	local c = ns.config
	local pal = Flash.Find(Flash.PALETTES, c.palette)
	local t = { c.shuffle and "Every look in turn" or Flash.Find(Flash.LOOKS, c.look)[2], Flash.Find(Flash.RHYTHMS, c.rhythm)[2],
		c.palette == "random" and "random colors" or (pal and pal[2] or "Your own") .. " colors" }
	if c.tint ~= "still" then t[#t + 1] = Flash.Find(Flash.TINTS, c.tint)[2]:lower() end
	local s = Window.SoundName()
	if s ~= "Silent" then t[#t + 1] = "sound: " .. s:lower() end
	return table.concat(t, ", ")
end
-- Before something changes many options at once.
local function remember() Window.before = Flash.Code() end

local function buildButtons()
	local list = {
		{ "Ambush!", "Five creatures come at you from different sides, in your own look.", function()
			if Arena.InAmbush() then Arena.EndAmbush() else Arena.Ambush() end
		end, function() return Arena.InAmbush() and "Call it off" or "Ambush!" end },
		{ "Reflex test", "Eight real flashes on your screen edges. How fast do you see which side?", function()
			if Arena.Reflex() then Arena.StopReflex() else Arena.StartReflex() end
		end, function() return Arena.Reflex() and "Stop the test" or "Reflex test" end },
		{ "Surprise me", "A random look, rhythm, size and colors. Keep pressing. Undo brings the last one back, under Styles.", function()
			remember()
			Flash.Surprise()
			ns.Changed()
			Arena.Show()
			Flash.Show()
			UI.Say(Window.Describe() .. ". Again?")
		end },
		{ "All four edges", "Plays left, top, right and bottom on your real screen.", function() Flash.Test() end },
	}
	local w = (Arena.W - 3 * 8) / 4
	for i, b in ipairs(list) do
		local x = UI.Button(f, b[1], w, 26, b[3], b[2])
		x:SetPoint("TOPLEFT", f, "TOPLEFT", PAD + (i - 1) * (w + 8), -324)
		if b[4] then onRefresh(function() x:SetText(b[4]()) end) end
	end
end

-- The glow behind a picture, as on the screen: two more textures under the pair in `art`.
local function backing(view, w)
	local back = {}
	for s = 1, 2 do
		local t = view:CreateTexture(nil, "BORDER")
		t:SetPoint(s == 1 and "TOPLEFT" or "TOPRIGHT")
		t:SetPoint(s == 1 and "BOTTOMLEFT" or "BOTTOMRIGHT")
		t:SetWidth(w)
		t:SetTexture(ns.MEDIA .. "edge-vignette-h.tga")
		t:SetTexCoord(s == 1 and 0 or 1, s == 1 and 1 or 0, 0.2, 0.8)
		back[s] = t
	end
	return back
end
local function pale(v) return v + (1 - v) * Flash.PALE end

-- A look's tile: the picture itself, on a small dark screen edge, moving while you point at it.
local function buildLooks()
	local w, h = 84, 78
	Window.tiles = {}
	for i, look in ipairs(Flash.LOOKS) do
		local b = UI.Card(f, w, h, function()
			ns.config.shuffle = false
			set("look", look[1], true)
			Arena.Show()
			Flash.Show()
			UI.Say(look[2] .. ". " .. look[3])
		end, look[3])
		b:SetPoint("TOPLEFT", f, "TOPLEFT", PAD + ((i - 1) % 5) * (w + 7), -(362 + math.floor((i - 1) / 5) * (h + 7)))
		local view = CreateFrame("Frame", nil, b)
		view:SetPoint("TOPLEFT", b, "TOPLEFT", 1, -1)
		view:SetPoint("BOTTOMRIGHT", b, "BOTTOMRIGHT", -1, 18)
		pcall(view.SetClipsChildren, view, true)
		view:EnableMouse(false)
		local art = {}
		for s = 1, 2 do
			local t = view:CreateTexture(nil, "ARTWORK")
			t:SetPoint(s == 1 and "TOPLEFT" or "TOPRIGHT")
			t:SetPoint(s == 1 and "BOTTOMLEFT" or "BOTTOMRIGHT")
			t:SetWidth(look[1] == "glow" and 26 or 36)
			if look[1] == "glow" then t:SetTexture(ns.MEDIA .. "edge-vignette-h.tga")
			else t:SetTexture(ns.MEDIA .. "Looks\\" .. look[1] .. ".tga", "CLAMP", "REPEAT") end
			art[s] = t
		end
		local back = look[1] ~= "glow" and backing(view, 26) or {}
		local function draw(v0, a)
			local v1 = look[1] == "glow" and 0.8 or v0 + 59 / (36 * 4)
			if look[1] == "glow" then v0 = 0.2 end
			art[1]:SetTexCoord(0, 1, v0, v1)
			art[2]:SetTexCoord(1, 0, v0, v1)
			local r, g, bl = Flash.Color("red")
			if ns.config.palette == "random" then r, g, bl = Flash.Hsv(i / #Flash.LOOKS, 0.85, 1) end
			for _, t in ipairs(back) do t:SetVertexColor(r, g, bl, a * 0.8) end
			if back[1] then r, g, bl = pale(r), pale(g), pale(bl) end
			for _, t in ipairs(art) do t:SetVertexColor(r, g, bl, a) end
		end
		b.label = UI.Text(b, 11)
		b.label:SetPoint("BOTTOM", b, "BOTTOM", 0, 4)
		b.label:SetText(look[2])
		local t = 0
		UI.Hover(b, function()
			t = 0
			ns.script(b, "OnUpdate", function(_, e)
				t = t + e
				draw(t * 0.22, 0.65 + 0.35 * math.cos(t * 7))
			end)
			Arena.Show(look[1])
		end, function()
			ns.script(b, "OnUpdate", nil)
			draw(0, 0.85)
		end)
		onRefresh(function() b:Chosen(ns.config.shuffle or ns.config.look == look[1]); draw(0, 0.85) end)
		Window.tiles[look[1]] = b
	end
end

------------------------------------------------------------------------
-- The pages
------------------------------------------------------------------------

local function heading(p, text, y)
	local t = UI.Text(p, 12)
	t:SetPoint("TOPLEFT", p, "TOPLEFT", 0, -y)
	t:SetText(text)
	return t
end
-- A row of choices, one lit. items: { key, label, hint }.
local function choices(p, y, h, items, current, pick)
	local gap = 4
	local w = (RW - gap * (#items - 1)) / #items
	local out = {}
	for i, it in ipairs(items) do
		local b = UI.Button(p, it[2], w, h, function() pick(it[1]) end, it[3])
		b:SetPoint("TOPLEFT", p, "TOPLEFT", (i - 1) * (w + gap), -y)
		onRefresh(function() b:Chosen(current() == it[1]) end)
		out[it[1]] = b
	end
	return out
end
-- A label with "<" name ">" at the right.
local function cycler(p, y, label, hintText, list, key, after)
	heading(p, label, y + 5)
	local name = UI.Text(p, 12, "amber")
	local function go(step) set(key, Flash.Next(list, ns.config[key], step)); if after then after() end end
	local nextB = UI.Button(p, ">", 26, 24, function() go(1) end, hintText)
	nextB:SetPoint("TOPRIGHT", p, "TOPRIGHT", 0, -y)
	name:SetWidth(120)
	name:SetPoint("RIGHT", nextB, "LEFT", -4, 0)
	local prev = UI.Button(p, "<", 26, 24, function() go(-1) end, hintText)
	prev:SetPoint("RIGHT", name, "LEFT", -4, 0)
	onRefresh(function() name:SetText(Flash.Find(list, ns.config[key])[2]) end)
	return prev, nextB
end

-- A small picture of a look: its left and right edge, cut to the card.
local function miniature(parent, w)
	local view = CreateFrame("Frame", nil, parent)
	pcall(view.SetClipsChildren, view, true)
	view:EnableMouse(false)
	local art = {}
	for s = 1, 2 do
		local t = view:CreateTexture(nil, "ARTWORK")
		t:SetPoint(s == 1 and "TOPLEFT" or "TOPRIGHT")
		t:SetPoint(s == 1 and "BOTTOMLEFT" or "BOTTOMRIGHT")
		t:SetWidth(w)
		art[s] = t
	end
	local back = backing(view, w * 0.75)
	-- `c`: the options of a look code; h: the view's height.
	function view.Draw(c, h)
		for s, t in ipairs(art) do
			local v0, v1 = 0, h / (w * 4)
			if c.look == "glow" then
				t:SetTexture(ns.MEDIA .. "edge-vignette-h.tga"); v0, v1 = 0.2, 0.8
			else t:SetTexture(ns.MEDIA .. "Looks\\" .. c.look .. ".tga", "CLAMP", "REPEAT") end
			t:SetTexCoord(s == 1 and 0 or 1, s == 1 and 1 or 0, v0, v1)
			local r, g, b = Flash.Hex(c.colors[s == 1 and "red" or "orange"])
			if c.palette == "random" then r, g, b = Flash.Hsv(s * 0.37, 0.8, 1) end
			back[s]:SetVertexColor(r, g, b, c.look == "glow" and 0 or 0.8)
			if c.look ~= "glow" then r, g, b = pale(r), pale(g), pale(b) end
			t:SetVertexColor(r, g, b, 0.95)
		end
	end
	return view
end

local function useCode(code, name, note)
	remember()
	Flash.UseCode(code)
	ns.Changed(); Arena.Show(); Flash.Show()
	Flash.Hear()
	UI.Say(name .. ". " .. (note or Window.Describe() .. "."))
end

function pages.styles(p)
	heading(p, "Whole looks, one click", 0)
	local w, h = (RW - 8) / 2, 50
	for i, st in ipairs(Flash.STYLES) do
		local c = Flash.ReadCode(st[3])
		local b = UI.Card(p, w, h, function() useCode(st[3], st[1], st[2]) end, st[2])
		b:SetPoint("TOPLEFT", p, "TOPLEFT", ((i - 1) % 2) * (w + 8), -(20 + math.floor((i - 1) / 2) * (h + 6)))
		local v = miniature(b, 44)
		v:SetPoint("TOPLEFT", b, "TOPLEFT", 1, -1); v:SetPoint("BOTTOMRIGHT", b, "BOTTOMRIGHT", -1, 1)
		v.Draw(c, h - 2)
		b.label = UI.Text(b, 12)
		b.label:SetPoint("CENTER", b, "CENTER", 0, 6)
		b.label:SetText(st[1])
		for k, l in ipairs(Flash.LEVELS) do
			local dot = b:CreateTexture(nil, "ARTWORK")
			dot:SetSize(10, 4)
			dot:SetPoint("CENTER", b, "CENTER", (k - 3) * 12, -11)
			if c.palette == "random" then dot:SetColorTexture(Flash.Hsv(k / 5, 0.85, 1)) else dot:SetColorTexture(Flash.Hex(c.colors[l])) end
		end
		onRefresh(function() b:Chosen(Flash.Code() == st[3]) end)
	end
	heading(p, "Yours", 312)
	local hintLine = UI.Text(p, 11, "muted")
	hintLine:SetPoint("TOPRIGHT", p, "TOPRIGHT", 0, -313)
	hintLine:SetText("Right-click empties a place")
	Window.mine = {}
	local mw = (RW - 3 * 6) / 4
	for i = 1, Flash.PLACES do
		local b
		b = UI.Card(p, mw, h, function(button)
			local code = Flash.Mine(i)
			if button == "RightButton" then
				if not code then return end
				Window.before = code
				Flash.Keep(i, nil)
				UI.Say("Place " .. i .. " is empty. Undo gives you that look back.")
			elseif code then
				useCode(code, "Your look " .. i)
				return
			else
				Flash.Keep(i, Flash.Code())
				UI.Say("Kept in place " .. i .. ". Click it to come back to this look.")
			end
			Window.Refresh()
		end, "Empty: a click keeps the look you have now. Full: a click brings that look back.")
		b:RegisterForClicks("LeftButtonUp", "RightButtonUp")
		b:SetPoint("TOPLEFT", p, "TOPLEFT", (i - 1) * (mw + 6), -332)
		local v = miniature(b, 26)
		v:SetPoint("TOPLEFT", b, "TOPLEFT", 1, -1); v:SetPoint("BOTTOMRIGHT", b, "BOTTOMRIGHT", -1, 1)
		b.label = UI.Text(b, 12)
		b.label:SetPoint("CENTER")
		onRefresh(function()
			local code = Flash.Mine(i)
			v:SetShown(code ~= nil)
			if code then v.Draw(Flash.ReadCode(code), h - 2) end
			b.label:SetText(code and tostring(i) or "Keep")
			b:Chosen(code ~= nil and Flash.Code() == code)
		end)
		Window.mine[i] = b
	end
	heading(p, "Look code", 398)
	local note = UI.Text(p, 11, "muted")
	note:SetPoint("TOPRIGHT", p, "TOPRIGHT", 0, -399)
	note:SetText("Copy yours, or paste a friend's")
	local box = UI.Input(p, RW - 70, 26)
	box:SetPoint("TOPLEFT", p, "TOPLEFT", 0, -418)
	local function use()
		local text = box:GetText()
		if Flash.ReadCode(text) then useCode(text, "That look is yours now")
		else
			box:SetText(Flash.Code())
			UI.Say("That is no whole look code. It starts with AF1.")
		end
		box:ClearFocus()
	end
	ns.script(box, "OnEnterPressed", use)
	local b = UI.Button(p, "Use it", 62, 26, use, "Takes the look in the box.")
	b:SetPoint("TOPRIGHT", p, "TOPRIGHT", 0, -418)
	onRefresh(function() if not box:HasFocus() then box:SetText(Flash.Code()); box:SetCursorPosition(0) end end)
	Window.box, Window.useCode = box, use
	local undo = UI.Button(p, "Undo", 110, 26, function()
		local code = Window.before
		if not code then return UI.Say("Nothing to undo yet.") end
		useCode(code, "Back to the look before")
	end, "The look you had before the last style, code or surprise. Press it again to go forward.")
	undo:SetPoint("BOTTOMLEFT", p, "BOTTOMLEFT", 0, 0)
end

function pages.feel(p)
	heading(p, "Rhythm", 0)
	choices(p, 20, 26, Flash.RHYTHMS, function() return ns.config.rhythm end, function(k)
		set("rhythm", k)
	end)
	local y = 66
	for _, s in ipairs({ { "size", "Size", "How far the flash reaches into your screen.", "" },
		{ "strength", "Strength", "How bright it gets.", "%" }, { "speed", "Speed", "Faster, or slower, than the rhythm was made.", "%" } }) do
		local l = Flash.LIMITS[s[1]]
		local sl = UI.Slider(p, s[2], RW, l[1], l[2], l[3], s[4], function() return ns.config[s[1]] end, function(v) set(s[1], v, true) end,
			function() Arena.Show() end, s[3])
		sl:SetPoint("TOPLEFT", p, "TOPLEFT", 0, -y)
		onRefresh(sl.Refresh)
		y = y + 44
	end
	heading(p, "How the color moves", 208)
	choices(p, 228, 26, Flash.TINTS, function() return ns.config.tint end, function(k) set("tint", k) end)
	heading(p, "How it is painted", 272)
	choices(p, 292, 26, Flash.BLENDS, function() return ns.config.blend end, function(k) set("blend", k) end)
	local elite = { { "same", "Same look" } }
	for _, l in ipairs(Flash.LOOKS) do elite[#elite + 1] = l end
	cycler(p, 338, "Elites and bosses", "A look of their own for elites. In the arena that is Hogger.", elite, "eliteLook", function()
		if ns.config.eliteLook ~= "same" then Arena.Show(ns.config.eliteLook) end
	end)
	local t = UI.Toggle(p, "Another look every time", "Each flash picks one of the " .. #Flash.LOOKS .. " looks for itself.", RW, function() return ns.config.shuffle end,
		function(v) set("shuffle", v) end)
	t:SetPoint("TOPLEFT", p, "TOPLEFT", 0, -382)
	onRefresh(t.Refresh)
end

local DANGER = { { "Grey and green mobs", "green", "Easy ones. A soft sound." }, { "Yellow mobs", "yellow", "Your own level. A real fight." },
	{ "Orange, red and elites", "red", "These can kill you." } }
function pages.sounds(p)
	heading(p, "Ready made", 0)
	local w = (RW - 8) / 2
	for i, s in ipairs(Flash.SETS) do
		local b = UI.Button(p, s[2], w, 30, function()
			set("sound", s[4], true)
			Flash.Hear()
			UI.Say(s[2] .. ". " .. s[3])
		end, s[3])
		b:SetPoint("TOPLEFT", p, "TOPLEFT", ((i - 1) % 2) * (w + 8), -(20 + math.floor((i - 1) / 2) * 36))
		onRefresh(function() b:Chosen(ns.config.sound == s[4]) end)
	end
	heading(p, "Or one for each danger", 146)
	Window.sounds = {}
	for i, d in ipairs(DANGER) do
		local y = 172 + (i - 1) * 62
		local dot = p:CreateTexture(nil, "ARTWORK")
		dot:SetSize(4, 44)
		dot:SetPoint("TOPLEFT", p, "TOPLEFT", 0, -y)
		local t, h = UI.Text(p, 12), UI.Text(p, 11, "muted")
		t:SetPoint("TOPLEFT", p, "TOPLEFT", 12, -(y + 6))
		t:SetText(d[1])
		h:SetPoint("TOPLEFT", p, "TOPLEFT", 12, -(y + 24))
		h:SetWidth(150); h:SetJustifyH("LEFT")
		h:SetText(d[3])
		local name = UI.Text(p, 12, "amber")
		local function key() return (Flash.SoundParts(ns.config.sound) or { "none", "none", "none" })[i] end
		local function hear() return Flash.Sound(d[2], Arena.Speaker(), true) end
		local function go(step)
			Flash.SetSound(i, Flash.Next(Flash.SOUNDS, key(), step))
			ns.Changed()
			hear()
		end
		local nextB = UI.Button(p, ">", 24, 24, function() go(1) end, "The next sound.")
		nextB:SetPoint("TOPRIGHT", p, "TOPRIGHT", 0, -(y + 9))
		name:SetWidth(96)
		name:SetPoint("RIGHT", nextB, "LEFT", -3, 0)
		local prev = UI.Button(p, "<", 24, 24, function() go(-1) end, "The sound before.")
		prev:SetPoint("RIGHT", name, "LEFT", -3, 0)
		local play = UI.Button(p, "Play", 42, 24, function()
			if not hear() then UI.Say(key() == "none" and "Silent. Pick a sound with the arrows." or "The game did not play that sound.") end
		end, "Hear it.")
		play:SetPoint("RIGHT", prev, "LEFT", -6, 0)
		onRefresh(function()
			name:SetText(Flash.Find(Flash.SOUNDS, key())[2])
			dot:SetColorTexture(Flash.Color(d[2]))
		end)
		Window.sounds[i] = { next = nextB, prev = prev, play = play, name = name }
	end
	local note = UI.Text(p, 11, "muted")
	note:SetPoint("TOPLEFT", p, "TOPLEFT", 0, -368)
	note:SetWidth(RW); note:SetJustifyH("LEFT"); note:SetSpacing(3)
	note:SetText("You hear a sound when a mob surprises you, not when you come close: for that there is the flash. Once for each mob, with a second and a half between two unless a more dangerous one comes. They are the game's own recordings, at the game's master volume.")
	local t = UI.Toggle(p, "Also for the mob you have targeted", "Off: only the ones that surprise you make a sound.", RW, function() return ns.config.soundTarget end,
		function(v) set("soundTarget", v) end)
	t:SetPoint("TOPLEFT", p, "TOPLEFT", 0, -446)
	onRefresh(t.Refresh)
	Window.soundTarget = t
end

-- The game's color picker for one level color.
function Window.Pick(level)
	local p = ColorPickerFrame
	if type(p) ~= "table" or type(p.SetupColorPickerAndShow) ~= "function" then return UI.Say("This game version has no color picker.") end
	local r, g, b = Flash.Color(level)
	local pal, old = ns.config.palette, ns.config.colors
	local function changed()
		local ok, nr, ng, nb = pcall(p.GetColorRGB, p)
		if not ok or type(nr) ~= "number" then return end
		Flash.SetColor(level, Flash.ToHex(nr, ng, nb))
		ns.Changed()
	end
	p:SetupColorPickerAndShow({ r = r, g = g, b = b, hasOpacity = false,
		swatchFunc = function() ns.guard(changed) end,
		cancelFunc = function() ns.guard(function() ns.config.palette, ns.config.colors = pal, old; ns.Changed() end) end })
end

function pages.colors(p)
	heading(p, "Click a color to make it yours", 0)
	local w = (RW - 4 * 8) / 5
	Window.swatches = {}
	for i, level in ipairs(Flash.LEVELS) do
		local b = UI.Card(p, w, 54, function() Window.Pick(level) end, "The color of " .. level .. " mobs. Click to change it.")
		b:SetPoint("TOPLEFT", p, "TOPLEFT", (i - 1) * (w + 8), -20)
		local t = b:CreateTexture(nil, "ARTWORK")
		t:SetPoint("TOPLEFT", 3, -3); t:SetPoint("BOTTOMRIGHT", -3, 3)
		local n = UI.Text(p, 11, "muted")
		n:SetPoint("TOP", b, "BOTTOM", 0, -4)
		n:SetText(level:sub(1, 1):upper() .. level:sub(2))
		onRefresh(function()
			local r, g, bl = Flash.Color(level)
			if ns.config.palette == "random" then r, g, bl = Flash.Hsv(i / 5, 0.85, 1) end
			t:SetColorTexture(r, g, bl, 1)
		end)
		Window.swatches[level] = b
	end
	local gap = UI.Text(p, 11, "muted")
	gap:SetPoint("TOPLEFT", p, "TOPLEFT", 0, -98)
	gap:SetWidth(RW); gap:SetJustifyH("LEFT")
	gap:SetText("Grey is far below you, yellow is your level, red is 5 above, an elite or a boss.")
	heading(p, "Sets", 136)
	for i, pal in ipairs(Flash.PALETTES) do
		local b = UI.Button(p, "", RW, 27, function() set("palette", pal[1]) end, pal[3])
		b:SetPoint("TOPLEFT", p, "TOPLEFT", 0, -(156 + (i - 1) * 31))
		local n = UI.Text(b, 12)
		n:SetPoint("LEFT", b, "LEFT", 10, 0)
		n:SetText(pal[2])
		for k, hex in ipairs(pal[4]) do
			local dot = b:CreateTexture(nil, "ARTWORK")
			dot:SetSize(34, 13)
			dot:SetPoint("RIGHT", b, "RIGHT", -8 - (5 - k) * 37, 0)
			dot:SetColorTexture(Flash.Hex(hex))
		end
		onRefresh(function() b:Chosen(ns.config.palette == pal[1]) end)
	end
	local half = (RW - 8) / 2
	local roll = UI.Button(p, "Roll five new colors", half, 27, function()
		remember()
		Flash.Roll()
		ns.Changed(); Arena.Show(); Flash.Show()
		UI.Say("Yours now. Click one color to change it, or roll again.")
	end, "Five colors that go together, brighter for more dangerous mobs. They stay until you roll again.")
	roll:SetPoint("TOPLEFT", p, "TOPLEFT", 0, -311)
	local any = UI.Button(p, "Random every flash", half, 27, function()
		set("palette", "random")
		Flash.Show()
		UI.Say("Every flash has its own color now. The color no longer tells you how dangerous the mob is.")
	end, "A new color for every flash. It no longer tells you how dangerous the mob is.")
	any:SetPoint("TOPRIGHT", p, "TOPRIGHT", 0, -311)
	onRefresh(function() any:Chosen(ns.config.palette == "random") end)
	heading(p, "Lowest color that flashes", 356)
	local items = {}
	for i, l in ipairs(Flash.LEVELS) do items[i] = { l, l:sub(1, 1):upper() .. l:sub(2), "Mobs of this color and above flash. Lower ones never do." } end
	choices(p, 376, 26, items, function() return ns.config.from end, function(k) set("from", k) end)
	local note = UI.Text(p, 11, "muted")
	note:SetPoint("TOPLEFT", p, "TOPLEFT", 0, -410)
	note:SetWidth(RW); note:SetJustifyH("LEFT")
	note:SetText("Green is a good start: in recorded play more than half of the surprise attacks came from below yellow.")
end

function pages.when(p)
	heading(p, "How much it flashes", 0)
	choices(p, 20, 26, { { "every", "Every mob", "The most warning: it helps you keep your distance." }, { "group", "Each group", "One flash for mobs that stand together. A more dangerous one among them still gets its own." },
		{ "attacks", "Only attacks", "For when you only want to know that something has you." } }, function() return ns.config.amount end, function(k) set("amount", k, true) end)
	local means = UI.Text(p, 11, "muted")
	means:SetPoint("TOPLEFT", p, "TOPLEFT", 0, -52)
	means:SetWidth(RW); means:SetJustifyH("LEFT")
	heading(p, "First flash at about", 78)
	local far = choices(p, 98, 26, { { 20, "20 yards", "When it matters. Nearly every recorded attack started within 20 yards." }, { 25, "25 yards", "A little more time, a few more flashes for nothing." },
		{ 30, "30 yards", "The earliest. It also flashes for mobs you will never meet." } }, function() return ns.config.far end, function(k) set("far", k, true) end)
	onRefresh(function()
		means:SetText(ns.AMOUNTS[ns.config.amount])
		for _, b in pairs(far) do b:SetAlpha(ns.config.amount == "attacks" and 0.4 or 1) end
	end)
	heading(p, "In dungeons and raids", 132)
	choices(p, 152, 26, { { "off", "Off", "Nothing flashes there." }, { "attacks", "Only attacks", "A flash for each mob that turns on you, and none for the ones you walk up to with your group." },
		{ "same", "Same as outside", "Also the mobs you walk up to, as you chose at the top." } },
		function() return not ns.config.dungeons and "off" or ns.config.inside and "attacks" or "same" end,
		function(k)
			if k ~= "off" then ns.config.inside = k == "attacks" end
			set("dungeons", k ~= "off", true)
		end)
	local rows = {
		{ "fight", "Mobs that join your fight", "One beat for each new attacker, an orange one for a mob that comes nearer." },
		{ "behind", "Mobs you cannot see", "When you back into one you saw before, or something behind you attacks." },
		{ "calm", "Leave me alone with easy mobs", "Grey, green and yellow mobs stay dark while you ride, group up or target them." },
		{ "minimap", "The eye on the minimap", "Without it, /af opens this window." },
	}
	for i, r in ipairs(rows) do
		local t = UI.Toggle(p, r[2], r[3], RW, function() return ns.config[r[1]] end, function(v) set(r[1], v, true) end)
		t:SetPoint("TOPLEFT", p, "TOPLEFT", 0, -(188 + (i - 1) * 50))
		onRefresh(t.Refresh)
	end
	heading(p, "The eye looks", 392)
	choices(p, 412, 26, { { "cursor", "At your cursor", "It follows your cursor, and glances around when that rests." }, { "around", "Around", "It looks here and there by itself." },
		{ "ahead", "Straight ahead", "It only blinks." } }, function() return ns.config.gaze end, function(k) set("gaze", k, true) end)
	local note = UI.Text(p, 11, "muted")
	note:SetPoint("TOPLEFT", p, "TOPLEFT", 0, -448)
	note:SetWidth(RW); note:SetJustifyH("LEFT")
	note:SetText("The second flash comes at about 10 yards, if the game can measure that. A mob you never saw cannot flash before it attacks.")
end

function pages.record(p)
	local big = UI.Text(p, 32, "amber")
	big:SetPoint("TOPLEFT", p, "TOPLEFT", 0, 0)
	local say = UI.Text(p, 12)
	say:SetPoint("TOPLEFT", p, "TOPLEFT", 0, -38)
	say:SetWidth(RW); say:SetJustifyH("LEFT")
	local track = p:CreateTexture(nil, "BACKGROUND")
	track:SetSize(RW, 6); track:SetPoint("TOPLEFT", p, "TOPLEFT", 0, -60)
	track:SetColorTexture(UI.Color("line"))
	local fill = p:CreateTexture(nil, "ARTWORK")
	fill:SetPoint("TOPLEFT", track, "TOPLEFT"); fill:SetHeight(6)
	fill:SetColorTexture(UI.Color("amber"))
	local cells = {}
	for i, c in ipairs({ { "first", "first" }, { "second", "nearer" }, { "joined", "attacks" }, { "patrol", "closing in" }, { "behind", "unseen" } }) do
		local x = (i - 1) * RW / 5
		local n, l = UI.Text(p, 16), UI.Text(p, 10, "muted")
		n:SetPoint("TOPLEFT", p, "TOPLEFT", x, -80)
		l:SetPoint("TOPLEFT", p, "TOPLEFT", x, -100)
		l:SetText(c[2])
		cells[c[1]] = n
	end
	heading(p, "The last ones it missed", 130)
	local misses = UI.Text(p, 11, "muted")
	misses:SetPoint("TOPLEFT", p, "TOPLEFT", 0, -150)
	misses:SetWidth(RW); misses:SetJustifyH("LEFT"); misses:SetSpacing(4)
	heading(p, "Close by, and left dark by your options", 250)
	local quiet = UI.Text(p, 11, "muted")
	quiet:SetPoint("TOPLEFT", p, "TOPLEFT", 0, -270)
	quiet:SetWidth(RW); quiet:SetJustifyH("LEFT"); quiet:SetSpacing(4)
	heading(p, "Your reflexes, by look", 344)
	local bars = {}
	for i = 1, 4 do
		local n, bar, v = UI.Text(p, 11), p:CreateTexture(nil, "ARTWORK"), UI.Text(p, 11, "muted")
		n:SetPoint("TOPLEFT", p, "TOPLEFT", 0, -(344 + i * 20))
		bar:SetPoint("TOPLEFT", p, "TOPLEFT", 66, -(344 + i * 20 + 2)); bar:SetHeight(8)
		v:SetPoint("LEFT", bar, "RIGHT", 8, 0)
		bars[i] = { n, bar, v }
	end
	local none = UI.Text(p, 11, "muted")
	none:SetPoint("TOPLEFT", p, "TOPLEFT", 0, -364)
	none:SetWidth(RW); none:SetJustifyH("LEFT")
	none:SetText("Take the reflex test with two or three looks. The one you see fastest is the one to keep.")
	local clear, sure
	clear = UI.Button(p, "Start the counts again", 170, 26, function()
		if not sure then
			sure = true
			clear:SetText("Sure? Click again")
			ns.after(4, function() sure = nil; clear:SetText("Start the counts again") end)
			return
		end
		sure = nil
		clear:SetText("Start the counts again")
		ns.ClearRecord(); ns.Changed(); UI.Say("Counting from zero. Your reflex times stay.")
	end, "Forgets the counts and the misses, after a second click. Your reflex times stay.")
	clear:SetPoint("BOTTOMLEFT", p, "BOTTOMLEFT", 0, 0)
	onRefresh(function()
		local c = type(ns.db.counts) == "table" and ns.db.counts or {}
		local function n(k) return tonumber(c[k]) or 0 end
		local pulls, warned = n("pulls"), n("warned")
		big:SetText(pulls == 0 and "No surprises yet" or warned .. " of " .. pulls)
		say:SetText(pulls == 0 and "This counts mobs that attack you first while you are alone."
			or "surprise attacks flashed first" .. (n("streak") > 1 and ". " .. n("streak") .. " in a row now, " .. n("best") .. " at best." or "."))
		fill:SetWidth(math.max(1, RW * (pulls > 0 and warned / pulls or 0)))
		for k, t in pairs(cells) do t:SetText(tostring(n(k) + (k == "behind" and n("recalled") or 0))) end
		local list, lines = type(ns.db.misses) == "table" and ns.db.misses or {}, {}
		for i = #list, math.max(1, #list - 2), -1 do lines[#lines + 1] = ns.MissLine(list[i]) end
		misses:SetText(#lines > 0 and table.concat(lines, "\n") or "None.")
		local dark, dl = type(ns.db.quiet) == "table" and ns.db.quiet or {}, {}
		for i = #dark, math.max(1, #dark - 2), -1 do dl[#dl + 1] = ns.QuietLine(dark[i]) end
		quiet:SetText(#dl > 0 and table.concat(dl, "\n") or "None yet. Mobs within 10 yards that your options keep dark show up here.")
		local best = {}
		for _, l in ipairs(Flash.LOOKS) do
			local ms = tonumber(type(ns.db.reflex) == "table" and ns.db.reflex[l[1]])
			if ms then best[#best + 1] = { l[2], ms } end
		end
		table.sort(best, function(a, b) return a[2] < b[2] end)
		none:SetShown(#best == 0)
		for i, b in ipairs(bars) do
			local e = best[i]
			for _, x in ipairs(b) do x:SetShown(e ~= nil) end
			if e then
				b[1]:SetText(e[1])
				b[2]:SetWidth(math.max(6, math.min(1, e[2] / 1200) * 110))
				b[2]:SetColorTexture(UI.Color(i == 1 and "amber" or "muted"))
				b[3]:SetText(e[2] .. " ms" .. (i == 1 and "  " .. Arena.Rank(e[2]) or ""))
			end
		end
	end)
end

------------------------------------------------------------------------
-- The window
------------------------------------------------------------------------

local TABS = { { "styles", "Styles" }, { "feel", "Feel" }, { "colors", "Colors" }, { "sounds", "Sounds" }, { "when", "When" }, { "record", "Record" } }

function Window.ShowTab(key)
	Window.tab = key
	for k, p in pairs(Window.pages) do p:SetShown(k == key) end
	Window.Refresh()
end

local function build()
	f = CreateFrame("Frame", "AggroFlashWindow", UIParent)
	f:SetSize(W, H)
	f:SetFrameStrata("HIGH")
	pcall(f.SetToplevel, f, true)
	pcall(f.SetClampedToScreen, f, true)
	f:EnableMouse(true)
	f:SetMovable(true)
	f:Hide()
	local pos = ns.config.windowPos
	if type(pos) == "table" and type(pos.x) == "number" and type(pos.y) == "number" then f:SetPoint("CENTER", UIParent, "CENTER", pos.x, pos.y)
	else f:SetPoint("CENTER", UIParent, "CENTER", 0, 0) end
	UI.Panel(f, "ground", 1)   -- names in the world shine through anything less
	local head = CreateFrame("Frame", nil, f)
	head:SetPoint("TOPLEFT"); head:SetPoint("TOPRIGHT")
	head:SetHeight(56)
	head:EnableMouse(true)
	head:RegisterForDrag("LeftButton")
	ns.script(head, "OnDragStart", function() f:StartMoving() end)
	ns.script(head, "OnDragStop", function()
		f:StopMovingOrSizing()
		local ok, x, y = pcall(f.GetCenter, f)
		local ok2, ux, uy = pcall(UIParent.GetCenter, UIParent)
		if ok and ok2 and type(x) == "number" and type(ux) == "number" then ns.config.windowPos = { x = x - ux, y = y - uy } end
	end)
	-- A warm light behind the eye, and a line under the header that fades out.
	local warm = head:CreateTexture(nil, "BORDER")
	warm:SetTexture(ns.MEDIA .. "spot.tga")
	warm:SetSize(150, 84)
	warm:SetPoint("CENTER", head, "LEFT", 35, -2)
	warm:SetVertexColor(1, 0.55, 0.1, 0.22)
	for i = 1, 8 do
		local l = head:CreateTexture(nil, "BORDER")
		l:SetSize((W - 2) / 8, 1)
		l:SetPoint("BOTTOMLEFT", head, "BOTTOMLEFT", 1 + (i - 1) * (W - 2) / 8, 0)
		local r, g, b = UI.Color("amber")
		l:SetColorTexture(r, g, b, 0.5 * (1 - (i - 1) / 8) ^ 1.6)
	end
	UI.Eye = ns.Eye.New(head, 44)
	UI.Eye:SetPoint("LEFT", head, "LEFT", 14, -2)
	local title = UI.Text(head, 24, nil, "Fonts\\MORPHEUS.TTF")
	title:SetPoint("TOPLEFT", head, "TOPLEFT", 66, -9)
	title:SetText("Aggro Flash")
	local state = UI.Text(head, 11, "muted")
	state:SetPoint("TOPLEFT", head, "TOPLEFT", 67, -36)
	state:SetWidth(560); state:SetJustifyH("LEFT")
	local close = UI.Button(head, "X", 26, 26, function() f:Hide() end, "Close.")
	close:SetPoint("RIGHT", head, "RIGHT", -PAD, -2)
	local power = UI.Button(head, "On", 96, 26, function()
		ns.config.on = not ns.config.on
		ns.Changed()
		UI.Say(ns.config.on and "The eye is open." or "The eye is shut. Nothing flashes until you wake it.")
	end, "Turns every flash on or off. A right-click on the minimap eye does the same.")
	power:SetPoint("RIGHT", close, "LEFT", -8, 0)
	onRefresh(function()
		state:SetText((ns.State()))
		power:SetText(ns.config.on and "Awake" or "Asleep")
		power:Chosen(ns.config.on)
		UI.Eye:SetOpen(ns.Eye.Awake())
	end)

	local frame = CreateFrame("Frame", nil, f)
	frame:SetPoint("TOPLEFT", f, "TOPLEFT", PAD - 1, -63)
	frame:SetSize(Arena.W + 2, Arena.H + 2)
	frame:SetFrameLevel(f:GetFrameLevel() + 1)
	UI.Panel(frame, "ground", 1)
	Arena.Build(f):SetPoint("TOPLEFT", f, "TOPLEFT", PAD, -64)
	buildButtons()
	buildLooks()

	local tw = (RW - (#TABS - 1) * 4) / #TABS
	for i, t in ipairs(TABS) do
		local b = UI.Button(f, t[2], tw, 30, function() Window.ShowTab(t[1]) end)
		b:SetPoint("TOPLEFT", f, "TOPLEFT", RIGHT + (i - 1) * (tw + 4), -63)
		onRefresh(function() b:Chosen(Window.tab == t[1]) end)
	end
	Window.pages = {}
	for _, t in ipairs(TABS) do
		local p = CreateFrame("Frame", nil, f)
		p:SetPoint("TOPLEFT", f, "TOPLEFT", RIGHT, -108)
		p:SetSize(RW, 498)
		pages[t[1]](p)
		p:Hide()
		Window.pages[t[1]] = p
	end
	local foot = f:CreateTexture(nil, "BORDER")
	foot:SetPoint("BOTTOMLEFT", 1, 34); foot:SetPoint("BOTTOMRIGHT", -1, 34)
	foot:SetHeight(1)
	foot:SetColorTexture(UI.Color("line"))
	UI.SayText = UI.Text(f, 12, "muted")
	UI.SayText:SetPoint("BOTTOMLEFT", f, "BOTTOMLEFT", PAD, 12)
	UI.SayText:SetWidth(W - 2 * PAD); UI.SayText:SetJustifyH("LEFT")
	pcall(UI.SayText.SetMaxLines, UI.SayText, 1)
	ns.script(f, "OnShow", function() Window.ShowTab(Window.tab); Arena.Open() end)
	ns.script(f, "OnHide", function() Arena.Close(); if Window.box then Window.box:ClearFocus() end end)
	Window.frame = f
end

function Window.Refresh()
	if not f or not f:IsShown() then return end
	for _, fn in ipairs(refresh) do fn() end
	Arena.Refresh()
end
UI.Refresh = Window.Refresh

function Window.Open()
	if not f then build() end
	f:Show()
	Window.Refresh()
	UI.Say("Watch the creature. Then drag it yourself.")
end
function Window.Toggle()
	if f and f:IsShown() then f:Hide() else Window.Open() end
end
