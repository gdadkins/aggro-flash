-- The eye: the minimap button, and the entry in the game's addon menu. It is open
-- while the flash is on, shut while it is off or asleep, and blinks when
-- something flashes.

local addonName, ns = ...
local Eye = {}
ns.Eye = Eye
local get = ns.get
local Flash = ns.Flash

local btn, blinkT, blinkR, blinkG, blinkB = nil, 99, 1, 1, 1
local BLINK = 0.9   -- seconds the ring takes to fade

-- An eye of `size`: the open one with its pupil, and the shut lid.
function Eye.New(parent, size)
	local e = CreateFrame("Frame", nil, parent)
	e:SetSize(size, size)
	e:EnableMouse(false)
	e.open = e:CreateTexture(nil, "ARTWORK", nil, 1)
	e.open:SetAllPoints(e)
	e.open:SetTexture(ns.MEDIA .. "eye-open.tga")
	e.pupil = e:CreateTexture(nil, "ARTWORK", nil, 2)
	e.pupil:SetTexture(ns.MEDIA .. "eye-pupil.tga")
	e.shut = e:CreateTexture(nil, "ARTWORK", nil, 3)
	e.shut:SetAllPoints(e)
	e.shut:SetTexture(ns.MEDIA .. "eye-shut.tga")
	e.isOpen, e.onStep, e.guideX, e.guideY = false, false, false, false
	e.x, e.y, e.tx, e.ty, e.wide = 0, 0, 0, 0, 1
	e.still, e.glance, e.lid, e.scare, e.lastX, e.lastY = 0, 0, 0, 0, false, false
	e.nextBlink = 3 + math.random() * 4
	-- x, y from -1 to 1, y down: where it looks. `wide`: the pupil's size, 1 is normal.
	function e:Look(x, y, wide)
		self.x, self.y, self.wide = math.max(-1, math.min(1, x)), math.max(-1, math.min(1, y)), wide or self.wide
		self.pupil:SetSize(size * 0.5 * self.wide, size * 0.5 * (0.6 + 0.4 * self.wide))
		self.pupil:ClearAllPoints()
		-- The eye is an almond: the farther to the side, the less room up and down.
		self.pupil:SetPoint("CENTER", self, "CENTER", self.x * size * 0.2, -self.y * size * 0.09 * (1 - 0.45 * math.abs(self.x)))
	end
	function e:SetOpen(open)
		if self.isOpen == open and self.drawn then return end
		self.isOpen, self.drawn = open, true
		self.open:SetShown(open)
		self.pupil:SetShown(open)
		self.shut:SetShown(not open)
	end
	e.drawn = false
	e:Look(0, 0, 1)
	e:SetOpen(true)
	ns.script(e, "OnUpdate", Eye.Live)
	return e
end

-- Where the cursor is from the eye: x and y in units, y down; nil when the game does not say.
function Eye.Cursor(e)
	local okC, ex, ey = pcall(e.GetCenter, e)
	local okP, px, py = pcall(GetCursorPosition)
	local scale = get(e.GetEffectiveScale, e)
	if not (okC and okP) then return nil end
	ex, ey, px, py = ns.readable(ex), ns.readable(ey), ns.readable(px), ns.readable(py)
	if type(ex) ~= "number" or type(ey) ~= "number" or type(px) ~= "number" or type(py) ~= "number" or type(scale) ~= "number" or scale <= 0 then return nil end
	return px / scale - ex, ey - py / scale
end

local FAR, NEAR = 170, 45   -- units: looks all the way to the side, and widens
-- One frame of a living eye: it follows the cursor, glances around when that rests, and blinks.
function Eye.Live(e, elapsed)
	elapsed = math.min(0.1, elapsed)
	local mode, wide = ns.config.gaze, 1
	if e.guideX then
		e.tx, e.ty, e.still = e.guideX, e.guideY, 0
	elseif mode == "ahead" then
		e.tx, e.ty = 0, 0
	else
		local dx, dy
		if mode == "cursor" then dx, dy = Eye.Cursor(e) end
		if dx and e.lastX and math.abs(dx - e.lastX) + math.abs(dy - e.lastY) < 1 then e.still = e.still + elapsed elseif dx then e.still = 0 end
		e.lastX, e.lastY = dx or false, dy or false
		if dx and e.still < 4 then
			local d = math.sqrt(dx * dx + dy * dy)
			local k = 1 / math.max(FAR, d)
			e.tx, e.ty = dx * k, dy * k
			if d < NEAR then wide = 1.35 end
		else
			e.glance = e.glance - elapsed
			if e.glance <= 0 then
				-- Mostly to a side, now and then straight ahead.
				e.glance = 0.5 + math.random() * 2
				if math.random() < 0.25 then e.tx, e.ty = 0, 0 else e.tx, e.ty = math.random() * 2 - 1, (math.random() * 2 - 1) * 0.8 end
			end
		end
	end
	if e.scare > 0 then e.scare = e.scare - elapsed; wide = 0.6 end
	local k = 1 - math.exp(-elapsed * 13)
	if math.abs(e.tx - e.x) + math.abs(e.ty - e.y) + math.abs(wide - e.wide) > 0.004 then
		e:Look(e.x + (e.tx - e.x) * k, e.y + (e.ty - e.y) * k, e.wide + (wide - e.wide) * k)
	end
	e.nextBlink = e.nextBlink - elapsed
	if e.nextBlink <= 0 then e.lid, e.nextBlink = 0.11, math.random() < 0.15 and 0.28 or 2.5 + math.random() * 6 end
	if e.lid > 0 then e.lid = e.lid - elapsed end
	e:SetOpen(e.lid <= 0 and Eye.Awake())
	if e.onStep then e.onStep(elapsed) end
end

-- Awake: on, and not asleep because of Graveward.
function Eye.Awake() return ns.config.on and not ns.GravewardFlashes() end

function Eye.Place()
	if not btn or not Minimap then return end
	local a = math.rad(ns.config.minimapAngle)
	local r = (get(Minimap.GetWidth, Minimap) or 140) / 2 + 5
	btn:ClearAllPoints()
	btn:SetPoint("CENTER", Minimap, "CENTER", math.cos(a) * r, math.sin(a) * r)
end
-- The angle from the minimap's center to the cursor.
function Eye.AngleTo(cx, cy, px, py)
	local atan2 = math.atan2 or function(y, x) return math.atan(y, x) end
	return math.floor(math.deg(atan2(py - cy, px - cx)) % 360 + 0.5)
end

local function drag()
	local okC, mx, my = pcall(Minimap.GetCenter, Minimap)
	local okP, px, py = pcall(GetCursorPosition)
	local scale = get(Minimap.GetEffectiveScale, Minimap) or 1
	if not (okC and okP and type(mx) == "number" and type(px) == "number") then return end
	ns.config.minimapAngle = Eye.AngleTo(mx, my, px / scale, py / scale)
	Eye.Place()
end

function Eye.Tooltip(owner)
	if not GameTooltip then return end
	local c = type(ns.db.counts) == "table" and ns.db.counts or {}
	GameTooltip:SetOwner(owner, "ANCHOR_LEFT")
	GameTooltip:SetText("Aggro Flash", 1, 0.69, 0.13)
	GameTooltip:AddLine((ns.State()), 1, 1, 1, true)
	if (tonumber(c.pulls) or 0) > 0 then
		GameTooltip:AddLine("Warned of " .. (tonumber(c.warned) or 0) .. " of " .. c.pulls .. " surprise attacks", 0.8, 0.85, 0.9)
	end
	GameTooltip:AddLine("Look: " .. Flash.Find(Flash.LOOKS, ns.config.look)[2], 0.8, 0.85, 0.9)
	GameTooltip:AddLine(" ")
	GameTooltip:AddLine("Click: open the window", 0.25, 1, 0.25)
	GameTooltip:AddLine("Right-click: " .. (ns.config.on and "close the eye (off)" or "wake the eye (on)"), 0.25, 1, 0.25)
	GameTooltip:AddLine("Mouse wheel: another look", 0.25, 1, 0.25)
	GameTooltip:AddLine("Shift-click: see all four edges", 0.25, 1, 0.25)
	GameTooltip:Show()
end

function Eye.Click(button)
	if button == "RightButton" then
		ns.config.on = not ns.config.on
		ns.Changed()
	elseif get(IsShiftKeyDown) == true then
		Flash.Test()
	else
		ns.Window.Toggle()
	end
end
function Eye.Wheel(delta)
	ns.config.look = Flash.Next(Flash.LOOKS, ns.config.look, delta > 0 and -1 or 1)
	Flash.Show()
	ns.Changed()
end

local function build()
	btn = CreateFrame("Button", "AggroFlashMinimapButton", Minimap)
	btn:SetSize(33, 33)
	btn:SetFrameStrata("MEDIUM")
	btn:SetFrameLevel(8)
	btn:RegisterForClicks("LeftButtonUp", "RightButtonUp")
	btn:RegisterForDrag("LeftButton")
	btn:EnableMouseWheel(true)
	btn.eye = Eye.New(btn, 25)
	btn.eye:SetPoint("CENTER")
	local over = CreateFrame("Frame", nil, btn)
	over:SetAllPoints(btn)
	over:EnableMouse(false)
	btn.border = over:CreateTexture(nil, "OVERLAY")
	btn.border:SetSize(54, 54)
	btn.border:SetTexture("Interface\\Minimap\\MiniMap-TrackingBorder")
	btn.border:SetPoint("TOPLEFT", btn, "TOPLEFT", 0, 0)
	btn.ring = over:CreateTexture(nil, "OVERLAY", nil, 2)
	btn.ring:SetSize(52, 52)
	btn.ring:SetPoint("CENTER")
	btn.ring:SetTexture(ns.MEDIA .. "ring.tga")
	btn.ring:SetVertexColor(1, 1, 1, 0)
	ns.script(btn, "OnClick", function(_, button) Eye.Click(button) end)
	ns.script(btn, "OnMouseWheel", function(self, delta) Eye.Wheel(delta); Eye.Tooltip(self) end)
	ns.script(btn, "OnEnter", Eye.Tooltip)
	ns.script(btn, "OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)
	ns.script(btn, "OnDragStart", function(self)
		if GameTooltip then GameTooltip:Hide() end
		self.dragging = true
		ns.script(self, "OnUpdate", drag)
	end)
	ns.script(btn, "OnDragStop", function(self) self.dragging = false; ns.script(self, "OnUpdate", nil) end)
	btn.eye.onStep = Eye.Step
	Eye.button = btn
end

-- The ring round the minimap eye fades after a flash.
local function ringStep(elapsed)
	if blinkT >= BLINK then return end
	blinkT = blinkT + elapsed
	btn.ring:SetVertexColor(blinkR, blinkG, blinkB, math.max(0, 1 - blinkT / BLINK))
end

-- Something flashed in this color: it blinks, and its pupil narrows.
function Eye.Blink(r, g, b)
	for _, e in ipairs({ btn and btn.eye or false, ns.UI.Eye or false }) do
		if e then
			e.lid, e.scare = 0.09, 0.7
			e:SetOpen(false)
		end
	end
	if not btn or not btn:IsShown() then return end
	blinkT, blinkR, blinkG, blinkB = 0, r, g, b
	ringStep(0)
end
Eye.Step = ringStep

function Eye.Update()
	if not Minimap then return end
	if ns.config.minimap then
		if not btn then build() end
		btn.eye:SetOpen(Eye.Awake())
		Eye.Place()
		btn:Show()
	elseif btn then
		btn:Hide()
	end
end

-- The game's addon menu (AddonCompartmentFunc in the TOC): next frame, outside the menu's code.
function AggroFlash_OnAddonCompartmentClick(_, button)
	ns.after(0, function() Eye.Click(button) end)
end
Eye.addon = addonName
