-- The window's parts: text, buttons, cards, switches, sliders and the line at the
-- bottom that says what you point at. Colors are the tokens of
-- docs/aggro-flash-design.md and are read only from here.

local _, ns = ...
local UI = {}
ns.UI = UI

local TOKENS = { ground = { 0.043, 0.059, 0.078 }, panel = { 0.071, 0.098, 0.133 }, line = { 0.141, 0.192, 0.251 }, text = { 0.902, 0.929, 0.953 },
	muted = { 0.533, 0.600, 0.659 }, amber = { 1, 0.690, 0.125 } }
function UI.Color(token) local c = TOKENS[token] or TOKENS.text; return c[1], c[2], c[3] end

-- A client that has no such font keeps the normal one, never an empty text.
function UI.Font(t, size, file)
	local normal = type(STANDARD_TEXT_FONT) == "string" and STANDARD_TEXT_FONT or "Fonts\\FRIZQT__.TTF"
	if file then
		local ok, set = pcall(t.SetFont, t, file, size, "")
		if ok and set ~= false then return end
	end
	t:SetFont(normal, size, "")
end
function UI.Text(parent, size, token, file)
	local t = parent:CreateFontString(nil, "OVERLAY")
	UI.Font(t, size, file)
	t:SetTextColor(UI.Color(token or "text"))
	return t
end

-- A flat ground and a one-pixel border. f:Border(token) colors the border.
function UI.Panel(f, token, alpha)
	local bg = f:CreateTexture(nil, "BACKGROUND")
	bg:SetAllPoints(f)
	local r, g, b = UI.Color(token or "panel")
	bg:SetColorTexture(r, g, b, alpha or 1)
	f.bg, f.edges = bg, {}
	for i, e in ipairs({ { "TOPLEFT", "TOPRIGHT" }, { "BOTTOMLEFT", "BOTTOMRIGHT" }, { "TOPLEFT", "BOTTOMLEFT" }, { "TOPRIGHT", "BOTTOMRIGHT" } }) do
		local t = f:CreateTexture(nil, "BORDER")
		t:SetPoint(e[1], f, e[1], 0, 0); t:SetPoint(e[2], f, e[2], 0, 0)
		if i <= 2 then t:SetHeight(1) else t:SetWidth(1) end
		f.edges[i] = t
	end
	function f:Border(tok) for _, t in ipairs(self.edges) do t:SetColorTexture(UI.Color(tok)) end end
	f:Border("line")
end

-- What the bottom line says. A hint shows while you point at something; then the
-- last thing said comes back.
local said = ""
function UI.Say(text)
	said = text or ""
	if UI.SayText then UI.SayText:SetText(said) end
end
function UI.Hint(text) if UI.SayText then UI.SayText:SetText(text or said) end end
-- Where the header's eye looks instead of at your cursor; nil: at your cursor again.
function UI.Gaze(x, y) if UI.Eye then UI.Eye.guideX, UI.Eye.guideY = x or false, y or false end end

-- Pointing at something: `enter` and `leave`, and its hint in the bottom line.
function UI.Hover(b, enter, leave)
	b.enter, b.leave = enter, leave
end
local function clickable(b, onClick, hint)
	UI.Panel(b, "panel", 1)
	b.chosen, b.over, b.enter, b.leave = false, false, false, false
	local r, g, bl = UI.Color("line")
	function b:Paint()
		self:Border((self.chosen and "amber") or (self.over and "muted") or "line")
		if self.chosen or self.over then self.bg:SetColorTexture(r, g, bl, self.chosen and 0.75 or 1)
		else self.bg:SetColorTexture(UI.Color("panel")) end
		if self.label then self.label:SetTextColor(UI.Color(self.chosen and "amber" or "text")) end
	end
	function b:Chosen(on) self.chosen = on and true or false; self:Paint() end
	ns.script(b, "OnEnter", function()
		b.over = true; b:Paint()
		if hint then UI.Hint(hint) end
		if b.enter then b.enter() end
	end)
	ns.script(b, "OnLeave", function()
		b.over = false; b:Paint()
		if hint then UI.Hint() end
		if b.leave then b.leave() end
	end)
	ns.script(b, "OnClick", function(_, button)
		pcall(PlaySound, SOUNDKIT and SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_ON or 856, "SFX")
		onClick(button)
	end)
	b:Paint()
end

function UI.Card(parent, w, h, onClick, hint)
	local b = CreateFrame("Button", nil, parent)
	b:SetSize(w, h)
	b.label = false
	clickable(b, onClick, hint)
	return b
end
function UI.Button(parent, text, w, h, onClick, hint)
	local b = CreateFrame("Button", nil, parent)
	b:SetSize(w, h)
	b.label = UI.Text(b, 12)
	b.label:SetPoint("CENTER")
	b.label:SetText(text)
	function b:SetText(t) self.label:SetText(t) end
	clickable(b, onClick, hint)
	return b
end

-- A name, one line on what it does, and a switch at the right. The whole row clicks.
function UI.Toggle(parent, title, note, w, value, change)
	local b = CreateFrame("Button", nil, parent)
	b:SetSize(w, 46)
	b.over = false
	local t, n = UI.Text(b, 12), UI.Text(b, 11, "muted")
	t:SetPoint("TOPLEFT", b, "TOPLEFT", 0, -2)
	t:SetText(title)
	n:SetPoint("TOPLEFT", b, "TOPLEFT", 0, -18)
	n:SetWidth(w - 56); n:SetJustifyH("LEFT")
	n:SetText(note)
	local track = CreateFrame("Frame", nil, b)
	track:SetSize(38, 18)
	track:SetPoint("TOPRIGHT", b, "TOPRIGHT", 0, -2)
	track:EnableMouse(false)
	UI.Panel(track, "panel", 1)
	local knob = track:CreateTexture(nil, "ARTWORK")
	knob:SetSize(16, 16)
	knob:SetTexture(ns.MEDIA .. "knob.tga")
	function b.Refresh()
		local on = value()
		knob:ClearAllPoints()
		knob:SetPoint(on and "RIGHT" or "LEFT", track, on and "RIGHT" or "LEFT", on and -1 or 1, 0)
		knob:SetVertexColor(UI.Color(on and "amber" or "muted"))
		track:Border(on and "amber" or b.over and "muted" or "line")
	end
	ns.script(b, "OnEnter", function() b.over = true; b.Refresh() end)
	ns.script(b, "OnLeave", function() b.over = false; b.Refresh() end)
	ns.script(b, "OnClick", function()
		pcall(PlaySound, SOUNDKIT and SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_ON or 856, "SFX")
		change(not value())
	end)
	return b
end

-- A name, its value, and a track to drag. `change` runs as it moves, `done` when you
-- let go; the mouse wheel moves it one step.
function UI.Slider(parent, title, w, lo, hi, step, unit, value, change, done, hint)
	local s = CreateFrame("Slider", nil, parent)
	s:SetSize(w, 34)
	s.over = false
	s:EnableMouse(true)
	pcall(s.SetOrientation, s, "HORIZONTAL")
	pcall(s.SetHitRectInsets, s, 0, 0, 14, 0)
	local t, v = UI.Text(s, 12), UI.Text(s, 12, "amber")
	t:SetPoint("TOPLEFT"); t:SetText(title)
	v:SetPoint("TOPRIGHT")
	local track = s:CreateTexture(nil, "BACKGROUND")
	track:SetHeight(4)
	track:SetPoint("LEFT", s, "LEFT", 0, -8); track:SetPoint("RIGHT", s, "RIGHT", 0, -8)
	track:SetColorTexture(UI.Color("line"))
	-- The slider's own thumb is not seen: it sits at the frame's middle, the track lower.
	local thumb = s:CreateTexture(nil, "OVERLAY")
	thumb:SetSize(16, 16)
	thumb:SetColorTexture(0, 0, 0, 0)
	s:SetThumbTexture(thumb)
	local knob = s:CreateTexture(nil, "OVERLAY")
	knob:SetSize(16, 16)
	knob:SetTexture(ns.MEDIA .. "knob.tga")
	local fill = s:CreateTexture(nil, "ARTWORK")
	fill:SetHeight(4)
	fill:SetPoint("LEFT", track, "LEFT")
	fill:SetColorTexture(UI.Color("amber"))
	s:SetMinMaxValues(lo, hi)
	pcall(s.SetValueStep, s, step)
	pcall(s.SetObeyStepOnDrag, s, true)
	local setting = false
	local function show(x)
		v:SetText(x .. unit)
		local at = (x - lo) / (hi - lo) * (w - 16)
		fill:SetWidth(math.max(1, at + 8))
		knob:ClearAllPoints()
		knob:SetPoint("CENTER", track, "LEFT", at + 8, 0)
		knob:SetVertexColor(UI.Color(s.over and "text" or "amber"))
	end
	local function snap(x) return math.max(lo, math.min(hi, lo + math.floor((x - lo) / step + 0.5) * step)) end
	function s.Refresh()
		setting = true
		s:SetValue(value())
		setting = false
		show(value())
	end
	ns.script(s, "OnValueChanged", function(_, x)
		x = snap(x)
		if setting or x == value() then return end
		change(x)
		show(x)
	end)
	ns.script(s, "OnMouseUp", function() done() end)
	s:EnableMouseWheel(true)
	ns.script(s, "OnMouseWheel", function(_, d)
		local x = snap(value() + d * step)
		if x ~= value() then change(x); s.Refresh(); done() end
	end)
	ns.script(s, "OnEnter", function() s.over = true; show(value()); UI.Hint(hint) end)
	ns.script(s, "OnLeave", function() s.over = false; show(value()); UI.Hint() end)
	return s
end

function UI.Input(parent, w, h)
	local e = CreateFrame("EditBox", nil, parent)
	e:SetSize(w, h)
	UI.Panel(e, "panel", 1)
	UI.Font(e, 11)
	e:SetTextColor(UI.Color("text"))
	e:SetAutoFocus(false)
	pcall(e.SetTextInsets, e, 8, 8, 0, 0)
	ns.script(e, "OnEscapePressed", function() e:ClearFocus() end)
	ns.script(e, "OnEditFocusGained", function() e:HighlightText(); e:Border("amber") end)
	ns.script(e, "OnEditFocusLost", function() e:HighlightText(0, 0); e:Border("line"); UI.Refresh() end)
	return e
end
