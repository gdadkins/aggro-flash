-- The arena in the options window: a night scene seen from where you stand, with
-- a creature you can drag, rings at the flash distances, an ambush and a reflex
-- test. Its edges are drawn by Flash.lua exactly as the screen's own are.
-- Nothing here clips the whole arena: 0.1.1 did, and in the game all of it stayed
-- empty. The creatures are placed so that they stay inside.
-- The disc in its corner is the same place from above: you in the middle, looking
-- up. There the creature can also stand behind you, where the scene cannot show it.
-- The view (the ground, the rings) is drawn by scripts/build-aggroflash-media.py
-- with the same numbers: change them in both.

local _, ns = ...
local Arena = {}
ns.Arena = Arena
local get, guard = ns.get, ns.guard
local Flash = ns.Flash

local W, H, HORIZON, CAM, FX, FY = 448, 252, 106, 14, 308, 1848
Arena.W, Arena.H = W, H
local NEAREST, FARTHEST = 2.5, 44   -- yards
local NEAR = 10
local BITE = 5                      -- yards: here it has you, and you hear it
local DISC, SCALE = 100, 1.08   -- the disc from above, and its units for a yard

-- One creature for each level color; the yellow one is the yeti in the cave.
local KINDS = {
	{ "grey", "Mangy Nightsaber", 2032 },
	{ "green", "Kobold Worker", 257 },
	{ "yellow", "Wendigo", 1135 },
	{ "orange", "Murloc Forager", 46 },
	{ "red", "Hogger", 448, elite = true },
}
local RANKS = { { 350, "Rogue's eyes" }, { 450, "Hunter's instinct" }, { 600, "Wide awake" }, { 850, "Half asleep" }, { math.huge, "Hogger's lunch" } }
local ROUNDS, TOO_LATE, WRONG = 8, 2.5, 0.5   -- seconds

local f, stage, main
local all = {}      -- every creature frame, the main one first
local reflex        -- the running test
local ambush        -- the creatures still to come

function Arena.Project(x, z) return W / 2 + FX * x / (z + CAM), HORIZON + FY / (z + CAM) end
function Arena.Unproject(px, py)
	local z = math.max(NEAREST, math.min(FARTHEST, FY / math.max(1, py - HORIZON) - CAM))
	return (px - W / 2) * (z + CAM) / FX, z
end

------------------------------------------------------------------------
-- Creatures
------------------------------------------------------------------------

local function kindOf(level)
	for _, k in ipairs(KINDS) do if k[1] == level then return k end end
	return KINDS[3]
end

local function modelShown(m)
	if type(m.GetModelFileID) ~= "function" then return true end
	local id = get(m.GetModelFileID, m)
	return type(id) == "number" and id > 0
end

local function dress(c, level)
	local k = kindOf(level)
	c.tier, c.who = level, k
	c.beast:SetShown(not c.out)   -- until the model is there
	if c.model then
		pcall(c.model.ClearModel, c.model)
		if pcall(c.model.SetCreature, c.model, k[3]) then
			-- Showing a model loads it again, and the game says so from inside that call (OnModelLoaded): without
			-- `settling` it went round until the client ran out of stack (0.1.2, General.log).
			local settling = false
			local function settle()
				if c.who ~= k or settling then return end
				settling = true
				local ok = modelShown(c.model)
				c.hasModel = ok
				c.beast:SetShown(not ok and not c.out)
				c.model:SetShown(ok and not c.out)
				if ok then pcall(c.model.SetRotation, c.model, 0) end
				settling = false
			end
			c.settle = settle
			settle()
			ns.after(0.4, settle)
		else
			c.hasModel = false
			c.model:Hide()
		end
	end
	c.name:SetText(k[2] .. (k.elite and " (elite)" or ""))
	Arena.Paint(c)
end

-- The name, the light under its feet and whether it would flash at all.
function Arena.Paint(c)
	local r, g, b = Flash.Color(c.tier)
	c.spot:SetVertexColor(r, g, b, 0.5)
	c.beast:SetVertexColor(r, g, b, 1)
	c.name:SetTextColor(r, g, b)
	c.bar:SetColorTexture(r, g, b, 1)
	c.dot:SetVertexColor(r, g, b, 1)
end

local function newCreature(parent)
	local c = CreateFrame("Button", nil, parent)
	c:SetSize(10, 10)
	c.tier, c.who, c.walk, c.settle, c.model, c.yards = false, false, false, false, false, false
	c.out, c.hasModel = false, false
	c.spot = c:CreateTexture(nil, "BACKGROUND")
	c.spot:SetTexture(ns.MEDIA .. "spot.tga")
	c.beast = c:CreateTexture(nil, "ARTWORK")
	c.beast:SetTexture(ns.MEDIA .. "beast.tga")
	c.beast:SetAllPoints(c)
	local ok, m = pcall(CreateFrame, "PlayerModel", nil, c)
	if ok and m then
		m:SetPoint("BOTTOM", c, "BOTTOM", 0, 0)
		m:EnableMouse(false)
		pcall(ns.script, m, "OnModelLoaded", function() if c.settle then c.settle() end end)
		c.model = m
	end
	-- Its nameplate: the arena's edges follow this, as the real ones follow a real one.
	local p = CreateFrame("Frame", nil, c)
	p:SetSize(74, 6)
	p:SetPoint("BOTTOM", c, "TOP", 0, 2)
	p.back = p:CreateTexture(nil, "BACKGROUND")
	p.back:SetPoint("TOPLEFT", -1, 1); p.back:SetPoint("BOTTOMRIGHT", 1, -1)
	p.back:SetColorTexture(0, 0, 0, 0.8)
	c.bar = p:CreateTexture(nil, "ARTWORK")
	c.bar:SetAllPoints(p)
	c.name = ns.UI.Text(p, 10)
	c.name:SetPoint("BOTTOM", p, "TOP", 0, 2)
	c.plate = p
	c.dot = f.disc:CreateTexture(nil, "OVERLAY")
	c.dot:SetTexture(ns.MEDIA .. "knob.tga")
	c.dot:SetSize(13, 13)
	c.dot:Hide()
	c.armed, c.second, c.bitten = true, false, false
	ns.script(c, "OnShow", function() c.dot:Show() end)
	ns.script(c, "OnHide", function() c.dot:Hide() end)
	c:Hide()
	all[#all + 1] = c
	return c
end

local function sizeAt(z) return 1700 / (z + CAM) end   -- 100 at 3 yards, 31 at 40
-- Keeps a creature and its name inside the arena.
local function inside(px, z)
	local half = math.max(44, sizeAt(z) * 0.75)
	return math.max(half, math.min(W - half, px))
end
-- In the scene or out of it: beside the picture, or behind you.
local function setOut(c, out)
	if c.out == out then return end
	c.out = out
	c.plate:SetShown(not out)
	c.spot:SetShown(not out)
	c.beast:SetShown(not out and not c.hasModel)
	if c.model then c.model:SetShown(not out and c.hasModel) end
	c:EnableMouse(not out and c == main)
end
local function place(c, x, z)
	c.x, c.z = x, z
	c.dot:ClearAllPoints()
	c.dot:SetPoint("CENTER", f.disc, "CENTER", x * SCALE, z * SCALE)
	local px, py = 0, 0
	if z >= NEAREST then px, py = Arena.Project(x, z) end
	setOut(c, z < NEAREST or px < -20 or px > W + 20)
	if c.out then
		c.px, c.py = math.max(0, math.min(W, W / 2 + x * 9)), H
		return
	end
	px = inside(px, z)
	local size = sizeAt(z)
	c:SetSize(size, size)
	c:ClearAllPoints()
	c:SetPoint("BOTTOM", f, "TOPLEFT", px, -py)
	c:SetFrameLevel(f:GetFrameLevel() + 2 + math.floor((FARTHEST - z) / 2) * 3)
	c.spot:SetSize(size * 1.25, size * 0.4)
	c.spot:ClearAllPoints()
	c.spot:SetPoint("CENTER", c, "BOTTOM", 0, size * 0.03)
	if c.model then c.model:SetSize(size * 1.5, size * 1.25) end
	c.px, c.py = px, py - size / 2
end
Arena.Place = function(x, z) place(main, x, z) end

-- Where its flash goes: its nameplate, or an edge when it has none on the screen.
local function targetOf(c) return c.out and ns.Memory.Side(c.z, -c.x) or c.plate end

-- The two flashes, or fewer, by the same rule as in the game.
local group         -- the last flash, for one flash a group
local function warn(c)
	local color, now = c.who.elite and "red" or c.tier, get(GetTime) or 0
	if ns.SameGroup(group, color, now) then c.dark = true; return end
	group, c.dark = { at = now, color = color }, false
	Arena.Flash(c)
end
local function watch(c)
	local d = math.sqrt(c.x * c.x + c.z * c.z)
	c.yards = d
	local far = ns.config.far
	local amount = ns.config.amount
	local quiet = not ns.Loud(c.tier) or amount == "attacks"
	if d > NEAR then c.bitten = false
	elseif d <= BITE and not c.bitten then
		c.bitten = true
		if ns.Speaks(c.tier) then Flash.Sound(c.tier, Arena.Speaker(c)) end
		if c.tier ~= "grey" and (amount == "attacks" or amount == "group" and c.dark) then
			c.armed, c.second = false, false
			Arena.Flash(c)
			return "attack"
		end
	end
	if c.armed and d <= far then
		c.armed, c.second = false, d > NEAR
		if not quiet then warn(c); return "first" end
	elseif c.second and d <= NEAR then
		c.second = false
		if not quiet and amount == "every" then Arena.Flash(c); return "second" end
	elseif d > far + 1.5 then
		c.armed = true
	elseif not c.armed and d > NEAR + 1.5 then
		c.second = true
	end
end
function Arena.Flash(c)
	local fx = stage:Play(targetOf(c), c.tier, { elite = c.who.elite })
	ns.Eye.Blink(fx.r, fx.g, fx.b)
end
-- Whose voice it is, for Flash.Sound.
function Arena.Speaker(c)
	c = c or main
	return c and { model = c.model or nil, elite = c.who.elite } or nil
end

-- Plays the look you have, or `look`, on the side the creature is on.
function Arena.Show(look)
	if not f or not f:IsShown() or reflex then return end
	local c = main
	stage:Play(targetOf(c), c.tier, { look = look, elite = not look and c.who.elite })
end

------------------------------------------------------------------------
-- Walking, dragging, clicking
------------------------------------------------------------------------

local function cursor()
	local ok, cx, cy = pcall(GetCursorPosition)
	local scale, left, top = get(f.GetEffectiveScale, f), get(f.GetLeft, f), get(f.GetTop, f)
	if not ok or type(cx) ~= "number" or type(scale) ~= "number" or type(left) ~= "number" or type(top) ~= "number" then return nil end
	return cx / scale - left, top - cy / scale
end
Arena.Cursor = cursor

local hint = ns.UI.Say

local function describe(c)
	local d = math.floor(c.yards + 0.5)
	if ns.config.amount == "attacks" then
		return d .. " yards. " .. (d > BITE and "Dark until it attacks: you chose that under When." or "It has you: now it flashes" .. (ns.Speaks(c.tier) and ", and you hear it." or "."))
	end
	if not ns.Loud(c.tier) then
		return c.who[2] .. " is " .. c.tier .. ", below your lowest color, so it never flashes. Change that under Colors."
	end
	if c.out then
		local side = ns.Memory.Side(c.z, -c.x)
		return d .. (side == "bottom" and " yards behind you: the bottom edge." or " yards to your " .. side .. ", out of the picture.") .. " In the game it flashes if you saw it before you turned."
	end
	local where = d > ns.config.far and "Too far to notice you." or d > NEAR and "Inside the first ring: one flash." or d > BITE and (ns.config.amount == "every" and "The second flash." or "One flash is all you asked for.") or "It has you: now you hear it."
	return d .. " yards. " .. where
end

local function moveTo(x, z)
	place(main, x, z)
	watch(main)
	hint(describe(main))
end
-- Below the arena is behind you.
local function dragTo(px, py)
	if py > H + 8 then return moveTo((px - W / 2) * 0.05, -math.min(FARTHEST, NEAREST + (py - H) * 0.25)) end
	local x, z = Arena.Unproject(px, math.max(HORIZON + 30, math.min(H - 4, py)))
	moveTo((inside(px, z) - W / 2) * (z + CAM) / FX, z)
end
-- A spot on the disc, from its middle.
function Arena.DragDisc(dx, dy)
	local x, z = dx / SCALE, dy / SCALE
	local d = math.sqrt(x * x + z * z)
	if d < 0.5 then x, z, d = 0, 1, 1 end
	local k = math.max(NEAREST, math.min(FARTHEST, d)) / d
	moveTo(x * k, z * k)
end
Arena.DragTo = dragTo

function Arena.NextKind()
	dress(main, Flash.LEVELS[(select(2, Flash.Find(KINDS, main.tier)) % #KINDS) + 1])
	main.armed, main.bitten = true, false
	watch(main)
	hint(main.who[2] .. ": " .. main.tier .. (main.who.elite and ", an elite. Elites are always red." or ".") .. " Click again for the next one.")
end

-- Sends the main creature to a spot over `secs`.
local function walk(c, x, z, secs, done)
	c.walk = { x0 = c.x, z0 = c.z, x = x, z = z, t = 0, secs = secs, done = done }
end

-- Five creatures, one after another, each from another side.
function Arena.Ambush()
	Arena.StopReflex()
	Arena.EndAmbush()
	ambush = { left = 5, wait = 0, count = 0 }
	main:Hide()
	hint("Ambush! Five sides, and the last one comes from behind. Watch the edges, not the beasts.")
	ns.UI.Refresh()
end
function Arena.EndAmbush()
	if not ambush then return end
	ambush = nil
	for i = 2, #all do all[i].walk = false; all[i]:Hide() end
	if main then main:Show() end
	ns.UI.Refresh()
end
local FROM = { { -26, 30 }, { 27, 33 }, { 0, 42 }, { -22, 40 }, { 8, -36 } }
local function ambushStep(elapsed)
	ambush.wait = ambush.wait - elapsed
	if ambush.left > 0 and ambush.wait <= 0 then
		ambush.left, ambush.wait, ambush.count = ambush.left - 1, 1.25, ambush.count + 1
		local i = ambush.count
		local c = all[i + 1] or newCreature(f)
		dress(c, Flash.LEVELS[({ 3, 4, 2, 3, 5 })[i]])
		place(c, FROM[i][1], FROM[i][2])
		c.armed, c.second, c.bitten = true, false, false
		c:EnableMouse(false)
		c:Show()
		walk(c, FROM[i][1] * 0.12, FROM[i][2] > 0 and 3 or -3, 3.4, function()
			c:Hide()
			if ambush and ambush.left == 0 then
				for j = 2, #all do if all[j]:IsShown() then return end end
				Arena.EndAmbush()
				hint(ns.config.amount == "attacks" and "They got you. You asked to see it only when they do."
					or "They got you. In the game you would have had about " .. ns.config.far .. " yards of warning.")
			end
		end)
	end
end

------------------------------------------------------------------------
-- The reflex test
------------------------------------------------------------------------

local function now() return get(GetTimePreciseSec) or get(GetTime) or 0 end
Arena.Now = now

function Arena.Rank(ms)
	for _, r in ipairs(RANKS) do if ms < r[1] then return r[2] end end
end

local function pads(show)
	for _, p in pairs(f.pads) do p:SetShown(show) end
	f.big:SetShown(show)
	f.small:SetShown(show)
end

function Arena.StartReflex()
	Arena.EndAmbush()
	reflex = { round = 0, sum = 0, wrong = 0, missed = 0, row = 0, look = ns.config.look }
	main:Hide()
	pads(true)
	f.big:SetText("Get ready")
	f.small:SetText("The edge of your screen will flash. Click that side here, fast.")
	reflex.wait = 1.8
	hint("Eight flashes, one side each. A wrong side costs half a second.")
	ns.UI.Refresh()
end
function Arena.StopReflex(quiet)
	if not reflex then return end
	reflex = nil
	if not f then return end
	pads(false)
	main:Show()
	if not quiet then hint("Stopped.") end
	ns.UI.Refresh()
end
function Arena.Reflex() return reflex end
function Arena.InAmbush() return ambush ~= nil end

local function nextRound(text)
	local r = reflex
	r.side, r.at = nil, nil
	if r.row >= 3 then
		Arena.StopReflex(true)
		return hint("Three in a row with no click, so the test stopped. Click the side here in the arena, not at the screen edge.")
	end
	if r.round >= ROUNDS then
		local ms = math.floor(r.sum / ROUNDS * 1000 + 0.5)
		local db = ns.db
		if type(db.reflex) ~= "table" then db.reflex = {} end
		local old = tonumber(db.reflex[r.look])
		if r.missed > 1 then
			Arena.StopReflex(true)
			return hint("You missed " .. r.missed .. " of " .. ROUNDS .. ", so this one does not count. Again?")
		end
		if not old or ms < old then db.reflex[r.look] = ms end
		local look = Flash.Find(Flash.LOOKS, r.look)[2]
		Arena.StopReflex(true)
		Arena.lastScore = ms
		hint(ms .. " ms with " .. look .. ": " .. Arena.Rank(ms) .. "." .. (old and (ms < old and " Your best with this look." or " Your best with it is " .. old .. " ms.") or " Try another look and compare under Record."))
		return
	end
	r.wait = 0.9 + math.random() * 1.6
	f.big:SetText(text or "")
	f.small:SetText((r.round + 1) .. " of " .. ROUNDS)
end

function Arena.Press(side)
	local r = reflex
	if not r then return end
	if not r.side then
		f.big:SetText("Too soon")
		r.wait = 1.2 + math.random()
		return
	end
	local t = now() - r.at
	local good = side == r.side
	r.row = 0
	if not good then t = t + WRONG; r.wrong = r.wrong + 1 end
	r.round, r.sum = r.round + 1, r.sum + math.min(TOO_LATE, t)
	nextRound(good and (math.floor(t * 1000 + 0.5) .. " ms") or ("It was " .. r.side))
end

local function reflexStep(elapsed)
	local r = reflex
	if r.side then
		if now() - r.at >= TOO_LATE then
			r.round, r.sum, r.missed, r.row = r.round + 1, r.sum + TOO_LATE, r.missed + 1, r.row + 1
			nextRound("Missed it")
		end
		return
	end
	r.wait = r.wait - elapsed
	if r.wait <= 0 then
		local side
		repeat side = Flash.SIDES[math.random(4)] until side ~= r.last or math.random() < 0.3
		r.side, r.last, r.at = side, side, now()
		f.big:SetText("")
		Flash.Side(side, "red")
	end
end

-- A real fight comes first.
function Arena.FightStarted()
	if reflex then Arena.StopReflex(true); hint("The reflex test stopped: you are in a fight.") end
end

------------------------------------------------------------------------
-- The frame
------------------------------------------------------------------------

local function step(_, elapsed)
	if reflex then return reflexStep(elapsed) end
	if ambush then ambushStep(elapsed) end
	for _, c in ipairs(all) do
		local w = c.walk
		if w and c:IsShown() then
			w.t = w.t + elapsed
			local t = math.min(1, w.t / w.secs)
			place(c, w.x0 + (w.x - w.x0) * t, w.z0 + (w.z - w.z0) * t)
			watch(c)
			if t >= 1 then
				c.walk = false
				if w.done then w.done() end
			end
		end
	end
	if f.dragging then
		local px, py = cursor()
		if px and f.onDisc then
			Arena.DragDisc(px - f.discX, f.discY - py)
		elseif px then
			if not f.moved and math.abs(px - f.fromX) + math.abs(py - f.fromY) > 4 then f.moved = true end
			if f.moved then dragTo(px - f.offX, py - f.offY) end
		end
	end
	-- The eye in the header watches whatever walks up; otherwise it watches your cursor.
	local best
	for _, c in ipairs(all) do if c:IsShown() and (not best or (c.yards or 99) < (best.yards or 99)) then best = c end end
	if best and best.px and best.walk then ns.UI.Gaze((best.px / W - 0.35) * 1.4, 0.8) else ns.UI.Gaze() end
	local far = ns.config.far
	for yards, ring in pairs(f.rings) do
		if yards == NEAR or yards == far then
			ring:Show()
			ring:SetAlpha(best and best.yards and best.yards <= yards and 0.85 or 0.3)
		else
			ring:Hide()
		end
		f.discRings[yards]:SetShown(ring:IsShown())
		f.discRings[yards]:SetAlpha(best and best.yards and best.yards <= yards and 0.95 or 0.4)
	end
end
Arena.Step = step

-- The disc: the same place from above.
function Arena.BuildDisc()
	local d = CreateFrame("Button", nil, f)
	d:SetSize(DISC, DISC)
	d:SetPoint("TOPLEFT", f, "TOPLEFT", 6, -6)
	d:SetFrameLevel(f:GetFrameLevel() + 70)
	local bg = d:CreateTexture(nil, "BACKGROUND")
	bg:SetAllPoints(d)
	bg:SetTexture(ns.MEDIA .. "disc.tga")
	f.discRings = {}
	for _, y in ipairs({ 10, 20, 25, 30 }) do
		local t = d:CreateTexture(nil, "ARTWORK")
		t:SetTexture(ns.MEDIA .. "disc-ring.tga")
		t:SetSize(y * 2 * SCALE * 1.04, y * 2 * SCALE * 1.04)
		t:SetPoint("CENTER")
		t:SetVertexColor(1, 1, 1, 1)
		f.discRings[y] = t
	end
	f.disc, f.discX, f.discY = d, 6 + DISC / 2, 6 + DISC / 2
	ns.script(d, "OnMouseDown", function()
		if reflex or ambush then return end
		main.walk, f.dragging, f.moved, f.onDisc = false, true, true, true
	end)
	ns.script(d, "OnMouseUp", function() f.dragging = false end)
	ns.script(d, "OnEnter", function() ns.UI.Hint("You from above, looking up. Drag the creature anywhere, also behind you.") end)
	ns.script(d, "OnLeave", function() ns.UI.Hint() end)
end

function Arena.Build(parent)
	f = CreateFrame("Frame", nil, parent)
	f:SetSize(W, H)
	f.dragging, f.moved, f.onDisc = false, false, false
	f:SetFrameLevel(parent:GetFrameLevel() + 4)
	local bg = f:CreateTexture(nil, "BACKGROUND")
	bg:SetAllPoints(f)
	bg:SetTexture(ns.MEDIA .. "arena.tga")
	f.rings = {}
	for _, y in ipairs({ 10, 20, 25, 30 }) do
		local t = f:CreateTexture(nil, "BORDER")
		t:SetAllPoints(f)
		t:SetTexture(ns.MEDIA .. "yards-" .. y .. ".tga")
		t:SetAlpha(0.3)
		if y ~= 10 and y ~= 20 then t:Hide() end
		f.rings[y] = t
	end
	Arena.BuildDisc()
	main = newCreature(f)
	main:SetPoint("BOTTOM", f, "TOPLEFT", 0, 0)
	ns.script(main, "OnMouseDown", function()
		local px, py = cursor()
		if not px then return end
		local footX, footY = Arena.Project(main.x, main.z)
		main.walk, f.dragging, f.moved, f.onDisc = false, true, false, false
		f.fromX, f.fromY, f.offX, f.offY = px, py, px - footX, py - footY
	end)
	ns.script(main, "OnMouseUp", function()
		if f.dragging and not f.moved then Arena.NextKind() end
		f.dragging = false
	end)
	ns.script(main, "OnEnter", function() ns.UI.Hint("Drag it toward you, or out below the picture to put it behind you. Click it for another creature.") end)
	ns.script(main, "OnLeave", function() ns.UI.Hint() end)
	-- The edges lie over the creatures.
	local over = CreateFrame("Frame", nil, f)
	over:SetAllPoints(f)
	over:SetFrameLevel(f:GetFrameLevel() + 80)
	over:EnableMouse(false)
	stage = Flash.NewStage(over, W, H, 0.42)
	-- The reflex test's four sides.
	f.pads = {}
	for side, p in pairs({ left = { "LEFT", 96, H }, right = { "RIGHT", 96, H }, top = { "TOP", W - 200, 74 }, bottom = { "BOTTOM", W - 200, 74 } }) do
		local b = CreateFrame("Button", nil, f)
		b:SetSize(p[2], p[3])
		b:SetPoint(p[1], f, p[1], 0, 0)
		b:SetFrameLevel(f:GetFrameLevel() + 90)
		b.fill = b:CreateTexture(nil, "BACKGROUND")
		b.fill:SetPoint("TOPLEFT", 3, -3); b.fill:SetPoint("BOTTOMRIGHT", -3, 3)
		b.fill:SetColorTexture(1, 1, 1, 0.1)
		b.text = ns.UI.Text(b, 12)
		b.text:SetPoint("CENTER")
		b.text:SetText(side:sub(1, 1):upper() .. side:sub(2))
		ns.script(b, "OnEnter", function() b.fill:SetColorTexture(1, 1, 1, 0.22) end)
		ns.script(b, "OnLeave", function() b.fill:SetColorTexture(1, 1, 1, 0.1) end)
		-- On the press, not the release: this is a race.
		ns.script(b, "OnMouseDown", function() Arena.Press(side) end)
		b:Hide()
		f.pads[side] = b
	end
	local text = CreateFrame("Frame", nil, f)
	text:SetAllPoints(f)
	text:SetFrameLevel(f:GetFrameLevel() + 91)
	text:EnableMouse(false)
	f.big = ns.UI.Text(text, 22)
	f.big:SetPoint("CENTER", f, "CENTER", 0, 10)
	f.small = ns.UI.Text(text, 11, "muted")
	f.small:SetPoint("CENTER", f, "CENTER", 0, -14)
	f.small:SetWidth(230)
	f.big:Hide(); f.small:Hide()
	dress(main, "yellow")
	place(main, -13, 34)
	main:Show()
	ns.script(f, "OnUpdate", step)
	Arena.frame, Arena.main, Arena.stage, Arena.all = f, main, stage, all
	return f
end

-- What the game says about the arena, kept in the saved file: 0.1.1 drew nothing in
-- the game and raised no error, and only the client can say why.
function Arena.Look()
	local function v(o, name, ...)
		local x = type(o[name]) == "function" and get(o[name], o, ...)
		if type(x) == "number" then return tostring(math.floor(x * 100 + 0.5) / 100) end
		return tostring(x)
	end
	local out = {}
	for _, p in ipairs({ { "arena", f }, { "creature", main }, { "model", main.model or nil }, { "edges", stage.frame } }) do
		local o = p[2]
		if o then
			out[#out + 1] = p[1] .. " visible=" .. v(o, "IsVisible") .. " valid=" .. v(o, "IsRectValid") .. " at=" .. v(o, "GetLeft") .. "," .. v(o, "GetBottom")
				.. " size=" .. v(o, "GetWidth") .. "x" .. v(o, "GetHeight") .. " level=" .. v(o, "GetFrameLevel") .. " alpha=" .. v(o, "GetEffectiveAlpha")
		end
	end
	out[#out + 1] = "file=" .. (main.model and v(main.model, "GetModelFileID") or "none") .. " window level=" .. v(f:GetParent(), "GetFrameLevel")
	ns.db.arena = ns.VERSION .. ": " .. table.concat(out, "; ")
end

-- The window opens: the creature walks up to you once, so the first thing you see is a flash.
function Arena.Open()
	Arena.StopReflex(true)
	Arena.EndAmbush()
	main.armed, main.second, main.bitten = true, false, false
	place(main, -13, 34)
	watch(main)
	walk(main, -7, 7, 4.5, function() hint("Your turn: drag it, or click it for another creature.") end)
	ns.after(1, function() if f:IsShown() then Arena.Look() end end)
end
function Arena.Close()
	ns.UI.Gaze()
	Arena.StopReflex(true)
	Arena.EndAmbush()
	stage:Stop()
	f.dragging = false
end
function Arena.Refresh()
	for _, c in ipairs(all) do if c.tier then Arena.Paint(c) end end
end
