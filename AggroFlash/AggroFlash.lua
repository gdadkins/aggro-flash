-- Aggro Flash: the edge of the screen flashes on the side of a mob that is
-- about to attack you. This file decides
-- when a mob flashes; Memory.lua is for the mobs you cannot see, Flash.lua what a
-- flash looks like, Sound.lua what it sounds like, Kit.lua, Arena.lua and Window.lua
-- the options, Eye.lua the minimap button.
--
-- Forever hides where a nameplate is on the screen, so no place is read: each
-- edge is a frame that clips what it holds, and a texture anchored to the mob's
-- nameplate reaches into the left edge only while the plate is in the left 40% of
-- the screen, into the right edge only in the right 40%, into the top edge while it
-- is in the middle fifth, and into the bottom edge while it is low on the screen, as
-- for a mob between you and the camera. The distance comes from range checks (items of
-- known range, your spells, the follow distance): "within N yards" or not.

local addonName, ns = ...
ns.VERSION = "0.1.18"
local TAG = "|cffffd100[Aggro Flash]|r "

ns.DEFAULTS = {
	on = true,
	amount = "every",   -- how much it flashes: "every" mob you come close to, once for each "group", or only "attacks"
	from = "green",     -- the lowest level color that flashes
	fight = true,       -- mobs that join your fight
	behind = true,      -- the bottom edge, for a mob you cannot see
	calm = true,        -- easy mobs stay quiet while you ride, are in a group or have them targeted
	dungeons = true,    -- also in dungeons and raids (off up to 0.1.5)
	inside = true,      -- there only attacks, whatever `amount` says
	far = 20,           -- yards of the first flash: 20, 25 or 30
	minimap = true,
	minimapAngle = 215,
	gaze = "cursor",    -- where the eye looks: "cursor", "around" or "ahead"
	-- What a flash looks and sounds like (Flash.lua).
	look = "glow", eliteLook = "same", rhythm = "double", size = 90, strength = 80, speed = 100,
	palette = "classic", colors = {}, sound = "toast.flag.boss",   -- soft, clear, fierce (Sound.lua)
	tint = "still", blend = "solid", shuffle = false,
	soundTarget = false, -- the sound also for the mob you have targeted: mostly the ones you attack yourself
}
local COLORS = { grey = 0, green = 1, yellow = 2, orange = 3, red = 4 }
ns.COLOR_ORDER = { "grey", "green", "yellow", "orange", "red" }
-- cfg.amount: what each one means, in the window and in chat.
ns.AMOUNTS = {
	every = "Each mob you come close to, again when nearer, and attackers.",
	group = "Once for each group you come close to, and surprise attacks.",
	attacks = "Dark until a mob attacks you. No warning before that.",
}
-- Does a mob of this level color flash at all?
function ns.Loud(level) return COLORS[level] >= COLORS[ns.config.from] end
local EASY = { grey = true, green = true, yellow = true }

local TICK = 0.2           -- seconds between checks
local AGAIN = 30           -- seconds before a mob that left its range can flash again
local NEAR = 10            -- yards of the second flash. The first is cfg.far: 504 of 527 saved pulls were within 20
local NEAR_CHECK = 15      -- yards: only a range check this short says a mob is near
local EARLY = 10           -- yards: a check this far past the wanted distance is still used first
local PULL_GAP = 0.7       -- seconds between two pull flashes, so one's pulses end first
local PATROL_GAP = 1.5     -- seconds a patrol pulse waits after any flash
local GROUP = 5            -- seconds after a flash in which other mobs belong to the same group
local STILL = 0.5          -- seconds you must have stood still before a mob that gets nearer is the one that moves
local FIGHT_START = 1      -- seconds into a fight in which a mob turning on you counts as a pull
local WARNING = 0.5        -- seconds a flash must come before the attack to count as a warning
local BEHIND_WINDOW, BEHIND_HOLD = 2, 0.3
local SAW_FIRST = 0.5      -- seconds: a mob can have you a check or two before the game calls it a fight
local SAME_MOB = 5         -- seconds in which the first mob you see on you is the one you just heard behind you
local RETURNED = 1        -- seconds after its nameplate comes into view in which an attacker counts as one you did not see coming
local MISSES = 10          -- kept in AggroFlashDB.misses
local QUIET = 5            -- kept in AggroFlashDB.quiet
local ERRORS = 5

-- Items whose use has a range, and the game says whether a hostile unit is within it; you need not own them. Yards and
-- numbers from the client's own tables (their spells have the ranges of Mind Control and of a wand's Shoot).
local RANGE_ITEMS = { { 20, 10645 }, { 30, 835 } }   -- Gnomish Death Ray, Large Rope Net
local FOLLOW = 28          -- yards: CheckInteractDistance(unit, 4)
-- Totems and wards whose creature type may not read as Totem.
local TOTEM_NPCS = { [2630] = true, [3560] = true, [3844] = true, [3902] = true, [3903] = true, [3904] = true,
	[5913] = true, [5919] = true, [5929] = true, [6066] = true, [6386] = true, [7464] = true }

local db, cfg
local state = { mobs = {}, away = {}, onYou = 0, armedBehind = true, count = 0 }
ns.state = state
-- How much it flashes where you are. In dungeons 88 mobs flashed as a healer came close, and 2 of them attacked.
local function amount() return cfg.inside and state.dungeon and "attacks" or cfg.amount end

------------------------------------------------------------------------
-- Safe reads: Forever hides many values, and a hidden one raises on use
------------------------------------------------------------------------

local function readable(v)
	if v == nil then return nil end
	if type(issecretvalue) == "function" then
		local ok, secret = pcall(issecretvalue, v)
		if ok and secret == true then return nil end
	end
	return v
end
-- Every question to the game goes through get or get2, so a test recorder
-- (a separate addon, not part of this one) can hear the answers: ns.tap is nil without it.
local function tell(fn, ok, raw, v, w, ...)
	local how = not ok and "e" or v ~= nil and "v" or type(issecretvalue) == "function" and issecretvalue(raw) and "s" or "n"
	if not pcall(ns.tap, fn, how, v, w, ...) then ns.tap = nil end
end
local function get(fn, ...)
	if type(fn) ~= "function" then return nil end
	local ok, raw = pcall(fn, ...)
	local v = nil
	if ok then v = readable(raw) end
	if ns.tap then tell(fn, ok, raw, v, nil, ...) end
	return v
end
-- The first two answers of a function that gives more than one.
local function get2(fn, ...)
	if type(fn) ~= "function" then return nil end
	local ok, raw, second = pcall(fn, ...)
	local v, w = nil, nil
	if ok then v, w = readable(raw), readable(second) end
	if ns.tap then tell(fn, ok, raw, v, w, ...) end
	return v, w
end
local function yes(fn, ...) return get(fn, ...) == true end
local function clock() return get(GetTime) or 0 end
ns.get, ns.get2, ns.readable, ns.yes = get, get2, readable, yes

local function say(text) print(TAG .. text) end

-- Runs fn; an error is kept for /aggroflash status and never shown as a popup.
local function guard(fn, ...)
	local ok, err = pcall(fn, ...)
	if ok then return true end
	if type(db) == "table" then
		if type(db.errors) ~= "table" then db.errors = {} end
		err = tostring(err):sub(1, 200)
		for _, e in ipairs(db.errors) do
			if e.text == err then e.n = (tonumber(e.n) or 1) + 1; return false end
		end
		table.insert(db.errors, { text = err, n = 1, version = ns.VERSION })
		while #db.errors > ERRORS do table.remove(db.errors, 1) end
	end
	return false
end
ns.guard = guard
ns.say = say
-- The only ways the addon hands the game a function to call later.
function ns.script(obj, name, fn)
	obj:SetScript(name, fn and function(...) guard(fn, ...) end or nil)
end
function ns.after(secs, fn) C_Timer.After(secs, function() guard(fn) end) end

local function bump(key)
	if type(db.counts) ~= "table" then db.counts = {} end
	db.counts[key] = (tonumber(db.counts[key]) or 0) + 1
	return db.counts[key]
end
ns.bump = bump

local function counted(kind)
	state.count = state.count + 1
	state.lastAny = clock()
	bump(kind)
end

------------------------------------------------------------------------
-- What a mob is
------------------------------------------------------------------------

-- The game's level colors. Grey starts where Classic's formula puts it.
function ns.LevelColor(level, mine)
	if level == -1 then return "red" end
	if type(level) ~= "number" or type(mine) ~= "number" then return nil end
	local d = level - mine
	if d >= 5 then return "red" end
	if d >= 3 then return "orange" end
	if d >= -2 then return "yellow" end
	local grey
	if mine <= 5 then grey = 0
	elseif mine <= 39 then grey = mine - math.floor(mine / 10) - 5
	elseif mine <= 59 then grey = mine - math.floor(mine / 5) - 1
	else grey = mine - 9 end
	return level <= grey and "grey" or "green"
end

-- Red for an elite or a boss, which hits harder than its level says; and whether it is one.
local function edgeColor(level, mine, class)
	if class == "elite" or class == "rareelite" or class == "worldboss" then return "red", true end
	return ns.LevelColor(level, mine), false
end

local function isTotem(unit)
	local kind, id = get2(UnitCreatureType, unit)
	if id == 11 or kind == "Totem" then return true end
	local guid = get(UnitGUID, unit)
	local npc = type(guid) == "string" and guid:match("^Creature%-%d+%-%d+%-%d+%-%d+%-(%d+)")
	return npc ~= nil and TOTEM_NPCS[tonumber(npc)] == true
end

-- Can this unit ever attack you as a mob? Players, pets, friends and totems never do.
local function isMob(unit)
	return yes(UnitExists, unit) and yes(UnitCanAttack, "player", unit)
		and not yes(UnitIsPlayer, unit) and not yes(UnitPlayerControlled, unit) and not isTotem(unit)
end

local function hasYou(unit)
	local t = get(UnitThreatSituation, "player", unit)
	return type(t) == "number" and t >= 2
end

local function instanceKind()
	local _, kind = get2(IsInInstance)
	return kind
end
local function inMatch()
	local kind = instanceKind()
	if kind == "pvp" or kind == "arena" then return true end
	return type(C_PvP) == "table" and yes(C_PvP.IsBattleground)
end

-- Graveward has the same flash. While its own is on, this one stays quiet, so a
-- mob does not flash twice. Nothing in Graveward is changed.
function ns.GravewardFlashes()
	local loaded = C_AddOns and C_AddOns.IsAddOnLoaded or IsAddOnLoaded
	if not yes(loaded, "Graveward") then return false end
	local g = GravewardDB
	-- Its Quiet level for the open world keeps its flash off too.
	return type(g) == "table" and type(g.config) == "table" and g.config.aggroFlash == true and g.config.loudWorld ~= "quiet"
end

local function inDungeon()
	local kind = instanceKind()
	return kind == "party" or kind == "raid"
end

-- Nothing can flash here: off, a battleground, a dungeon, or Graveward does it.
local function resting()
	return not cfg.on or inMatch() or ns.GravewardFlashes() or not cfg.dungeons and inDungeon()
end

-- Does this mob get a pull flash? Returns true and its color, or false and why
-- not. The first three are no mob to warn of; the rest leave its state alone.
local function wants(unit, level, mine)
	if yes(UnitIsDeadOrGhost, unit) or yes(UnitIsDead, unit) then return false, "dead" end
	if yes(UnitIsTapDenied, unit) then return false, "tapped" end
	local r = get(UnitReaction, "player", unit)
	if type(r) ~= "number" then r = get(UnitReaction, unit, "player") end
	if type(r) == "number" and r >= 4 or type(r) ~= "number" and get(UnitIsEnemy, "player", unit) == false then
		return false, "neutral"
	end
	if yes(UnitOnTaxi, "player") or yes(UnitIsDeadOrGhost, "player") then return false, "quiet" end
	if yes(UnitAffectingCombat, unit) then return false, "busy" end
	local color = ns.LevelColor(level, mine)
	if not color then return false, "level" end
	local edge, elite = edgeColor(level, mine, get(UnitClassification, unit))
	if COLORS[color] < COLORS[cfg.from] then return false, "color" end
	if cfg.calm and EASY[edge] and (yes(IsMounted) or yes(IsInGroup) or yes(UnitIsUnit, unit, "target")) then
		return false, "calm"
	end
	return true, edge, elite
end

------------------------------------------------------------------------
-- How far it is
------------------------------------------------------------------------

-- Classic's estimate of a mob's aggro radius: 20 yards at your level, a yard
-- more or less for each level, 5 to 45.
function ns.FlashAt(diff) return math.max(cfg.far, math.min(45, 20 + diff)) end

-- Your spells with a range, one for each distance: one that harms, when you have it, because the game does not say
-- how far a mob is for a blessing or a heal.
local function rangeSpells()
	local list, seen = {}, {}
	local SB, S = C_SpellBook, C_Spell
	if type(SB) ~= "table" or type(S) ~= "table" or type(S.IsSpellInRange) ~= "function" then return list end
	local bank = Enum and Enum.SpellBookSpellBank and Enum.SpellBookSpellBank.Player or 0
	for l = 1, get(SB.GetNumSpellBookSkillLines) or 0 do
		local info = get(SB.GetSpellBookSkillLineInfo, l)
		local first = type(info) == "table" and readable(info.itemIndexOffset)
		local n = type(info) == "table" and readable(info.numSpellBookItems)
		if type(first) == "number" and type(n) == "number" then
			for i = first + 1, first + n do
				local item = get(SB.GetSpellBookItemInfo, i, bank)
				local id = type(item) == "table" and not readable(item.isPassive) and readable(item.spellID)
				local sp = id and get(S.GetSpellInfo, id)
				local range = type(sp) == "table" and readable(sp.maxRange)
				local old = type(range) == "number" and seen[range]
				if type(range) == "number" and range >= 5 and not (old and old.harms) then
					local harms = yes(S.IsSpellHarmful, id)
					if not old then
						old = { yards = range, id = id, harms = harms }
						seen[range], list[#list + 1] = old, old
					elseif harms then old.id, old.harms = id, true end
				end
			end
		end
	end
	return list
end

-- { [yards] = within }: the table is used again by the next call. In combat
-- only spells are asked: the client restricts the other checks there, and
-- calling them can get an addon blocked.
local ranges = {}
local function note(yards, v)
	if v ~= true and v ~= false then return end
	if ranges[yards] == nil then ranges[yards] = v else ranges[yards] = ranges[yards] and v end
end
function ns.Ranges(unit)
	for k in pairs(ranges) do ranges[k] = nil end
	local fighting = yes(InCombatLockdown)
	local inRange = C_Item and C_Item.IsItemInRange or IsItemInRange
	if type(inRange) == "function" and not fighting then
		if not state.asked then
			state.asked = true
			local load = C_Item and C_Item.RequestLoadItemDataByID
			if type(load) == "function" then for _, it in ipairs(RANGE_ITEMS) do pcall(load, it[2]) end end
		end
		for _, it in ipairs(RANGE_ITEMS) do note(it[1], get(inRange, it[2], unit)) end
	end
	state.spells = state.spells or rangeSpells()
	for _, sp in ipairs(state.spells) do note(sp.yards, get(C_Spell.IsSpellInRange, sp.id, unit)) end
	if not fighting then note(FOLLOW, get(CheckInteractDistance, unit, 4)) end
	return ranges
end

-- Is it within `want` yards? By the nearest check at or a little past `want`,
-- else the farthest one short of it, else the nearest beyond. nil: no answer.
function ns.Within(r, want)
	local pick, below, beyond
	for y in pairs(r) do
		if y >= want and y <= want + EARLY then
			if not pick or y < pick then pick = y end
		elseif y < want then
			if not below or y > below then below = y end
		elseif not beyond or y < beyond then
			beyond = y
		end
	end
	pick = pick or below or beyond
	if not pick then return nil end
	return r[pick], pick
end

-- "10-20" (not within 10, within 20), "under 10", "over 30", or nil; the nearest
-- distance it is within; and the farthest it is not.
local function band(r)
	local near, over
	for y, v in pairs(r) do
		if v and (not near or y < near) then near = y end
		if not v and (not over or y > over) then over = y end
	end
	if near and over and over < near then return over .. "-" .. near, near, over end
	if near then return "under " .. near, near, nil end
	return over and ("over " .. over) or nil, nil, over
end

------------------------------------------------------------------------
-- The check of every nameplate
------------------------------------------------------------------------

-- How the flash did: a mob you had not targeted turned on you at the start of a
-- fight. db.counts.pulls and .warned count them; db.misses says what was known
-- of the last ones that had not flashed.
local WHY = { color = "below your lowest color", calm = "quiet: mounted, in a group or your target",
	quiet = "quiet: on a flight or dead", far = "still too far by the last check", new = "no nameplate before it attacked",
	group = "it came with others that had just flashed", neutral = "it was neutral", busy = "it was in a fight already", late = "it flashed only as it attacked", held = "another flash was playing" }
ns.WHY = WHY
local function notePull(m, now, isNew, own)
	if amount() == "attacks" then return end   -- it was asked not to warn
	if yes(IsInGroup) or own then return end
	local start = state.fightStart
	if state.fighting and not (start and now >= start and now - start <= FIGHT_START) then return end
	bump("pulls")
	local ago = m.at and (not m.armed or now - m.at <= AGAIN) and now - m.at
	local c = db.counts
	if ago and ago >= WARNING then
		bump("warned")
		c.best = math.max(tonumber(c.best) or 0, bump("streak"))
		return
	end
	c.streak = 0
	if type(db.misses) ~= "table" then db.misses = {} end
	table.insert(db.misses, { name = m.name, diff = m.diff, band = m.band,
		why = isNew and "new" or ago and "late" or m.grouped and now - m.grouped <= AGAIN and "group" or m.why or "far", at = get(GetServerTime) })
	while #db.misses > MISSES do table.remove(db.misses, 1) end
end

-- With one flash for each group: did another mob flash just before this one? A more dangerous one still gets its own.
-- `last` is { at, color } of that flash; the arena asks the same.
function ns.SameGroup(last, color, now)
	return cfg.amount == "group" and last ~= nil and now >= last.at and now - last.at < GROUP and COLORS[color] <= COLORS[last.color]
end

-- Is there a sound for a mob of this color? Not for a grey one, unless grey mobs flash too.
function ns.Speaks(color) return color ~= "grey" or cfg.from == "grey" end

-- The sound: this mob has turned on you. Only then, never for one that is merely close.
-- Once per mob, also when it goes to your pet and back.
local function alarm(m, unit, color, elite, now, own)
	local before = m.heard
	if before and now >= before and now - before < AGAIN or not ns.Speaks(color) then return end
	if yes(UnitIsDeadOrGhost, "player") or yes(UnitOnTaxi, "player") then return end
	if not cfg.soundTarget and own then return end
	local unseen = state.unseen
	state.unseen = nil
	if unseen and now >= unseen and now - unseen < SAME_MOB then return end
	ns.Flash.Sound(color, { unit = unit, elite = elite })
end

-- A mob close by that stays dark because of an option: db.quiet says which, so
-- "why did that one not flash" has an answer.
local QUIET_WHY = { color = true, calm = true }
local function noteQuiet(m, unit, why)
	if m.quiet or not QUIET_WHY[why] or yes(UnitAffectingCombat, "player") then return end
	local near, yards = ns.Within(ns.Ranges(unit), NEAR)
	if not near or yards > NEAR_CHECK then return end
	m.quiet = true
	if type(db.quiet) ~= "table" then db.quiet = {} end
	table.insert(db.quiet, { name = m.name, diff = m.diff, why = why, at = get(GetServerTime) })
	while #db.quiet > QUIET do table.remove(db.quiet, 1) end
end

-- Does the game say that this mob is behind the camera? Its nameplate is then
-- nowhere on the screen, so nothing can hang on it.
local function behindCamera(unit)
	return type(C_NamePlateManager) == "table" and yes(C_NamePlateManager.IsNamePlateUnitBehindCamera, unit)
end

-- Did your target come together with the fight? Then the game chose it: something that hits you from behind becomes your
-- target by itself, and is not a pull of your own.
local function given(now)
	local at, start = state.targetAt, state.fightStart
	if not at or now < at then return false end
	return start ~= nil and math.abs(at - start) <= SAW_FIRST or not state.fighting and now - at <= SAW_FIRST
end

local function lookAt(m, isNew, unit, plate, now, you)
	local level, mine = get(UnitLevel, unit), get(UnitLevel, "player")
	m.diff = type(level) == "number" and level > 0 and type(mine) == "number" and level - mine or nil
	local name = get(UnitName, unit)
	if type(name) == "string" then m.name = name end   -- a name can hide in combat
	local back = behindCamera(unit)
	if back and not m.back then bump("backPlates") end
	m.back = back
	if back then plate = "bottom" end
	local onYou = hasYou(unit)
	if onYou and yes(UnitIsDead, unit) then
		-- Killed before a check saw it alive on you: it began this fight, nothing behind you did (the owner's crab, Dec 30).
		onYou, state.sawAt = false, now
	end
	if onYou then
		ns.Memory.Forget(m)
		if not m.onYou then
			m.onYou = true
			-- Another fight: that it had you in the last one (and ran home) is no news of this one.
			if m.heard and not state.fighting then m.heard = nil end
			-- It flashed as you came close, or had you a moment ago and went to your pet and back. A flash from before you
			-- turned your back is no warning: two mobs came from behind like that, and nothing lit.
			local unseen = isNew or m.back or m.returned and now - m.returned <= RETURNED and not (m.at and m.at >= m.returned)
			local own = yes(UnitIsUnit, unit, "target") and not (unseen and given(now))
			local warned = m.at and now - m.at <= AGAIN and not unseen or m.heard and now - m.heard < AGAIN
			if state.unseen and now >= state.unseen and now - state.unseen < SAME_MOB then warned = true end   -- the bottom edge has just lit for it
			notePull(m, now, isNew, own)
			m.at = nil
			local color, elite = edgeColor(level, mine, get(UnitClassification, unit))
			color = color or "red"
			alarm(m, unit, color, elite, now, own)
			-- Another mob had you at the last check: this one joins the fight. The first one flashes too, unless you have it
			-- targeted, in a dungeon, where the fight is the group's, and when it had not flashed as you came close. Up to
			-- 0.1.8 that last one had only its sound, unless you had asked for fewer flashes.
			local joining = state.onYou >= 1
			local dark = amount() == "attacks" or not warned
			local first = (state.dungeon or dark) and not own
			-- The first one does not wait for the game to call you in combat: that came a check later than four mobs did
			-- (Scholomance), and none of them flashed.
			if (cfg.fight or dark and not joining) and (first or joining and yes(UnitAffectingCombat, "player")) and not yes(UnitIsDeadOrGhost, "player") and color ~= "grey" then
				counted("joined")
				ns.Flash.Mob(plate, color, { once = true, elite = elite, unit = unit })
			end
		end
		m.heard = now
		m.armed, m.left, m.near = false, now, nil
		return true
	end
	m.onYou = nil
	if amount() == "attacks" then
		m.near = nil
		ns.Memory.Forget(m)
		return false
	end
	local ok, color, elite = wants(unit, level, mine)
	if not ok then
		m.near = nil
		ns.Memory.Forget(m)
		noteQuiet(m, unit, color)
		if color ~= "busy" or not m.why then m.why = color end
		-- A mob that becomes yours to pull later must not flash at once where it stands.
		if color == "neutral" or color == "dead" or color == "tapped" or color == "color" then m.armed, m.left = false, now end
		return false
	end
	local r = ns.Ranges(unit)
	local within = ns.Within(r, ns.FlashAt(m.diff or 25))
	local near, yards = ns.Within(r, NEAR)
	if near ~= nil and yards > NEAR_CHECK then near = nil end
	local nearest, beyond
	m.band, nearest, beyond = band(r)
	m.color, m.elite = color, elite
	if not back then ns.Memory.See(m, you, beyond, nearest) end
	m.why = "far"
	-- The first flash; when no check answers, once as its nameplate shows.
	local first = false
	if within == nil then first = m.armed and not m.blind
	elseif within then first = m.armed
	elseif not m.armed and now - (m.left or 0) >= AGAIN then m.armed = true end
	-- The second, at NEAR yards, when the first came from farther out.
	if near == false and not m.armed and not m.second and now - (m.left or 0) >= AGAIN then m.second = true end
	local second = not first and near == true and m.second == true and not m.armed and cfg.amount == "every"
	if first and ns.SameGroup(state.group, color, now) then
		m.armed, m.left, m.second, m.grouped = false, now, false, now
		if within == nil then m.blind = true end
		return false
	end
	if first or second then
		if state.lastPull and now > state.lastPull and now - state.lastPull < PULL_GAP then
			m.why = "held"   -- it waits, still armed
			return false
		end
		if first then m.at = now end
		m.armed, m.left = false, now
		if first then m.second, m.nearer = near ~= true, nil else m.second = false end
		if within == nil then m.blind = true end
		state.lastPull, state.group = now, { at = now, color = color }
		counted(first and "first" or "second")
		ns.Flash.Mob(plate, color, { elite = elite, unit = unit })
	elseif cfg.fight and cfg.amount == "every" and state.still and nearest and m.near and nearest < m.near and nearest <= 30 and yes(UnitAffectingCombat, "player")
		and not (m.patrol and now - m.patrol < AGAIN) and not (state.lastAny and now - state.lastAny < PATROL_GAP) then
		-- It comes nearer while you fight something else and stand still: a patrol or a runner.
		m.patrol = now
		counted("patrol")
		ns.Flash.Mob(plate, "orange", { once = true })
	end
	m.near = nearest
	return false
end

-- A mob whose nameplate is gone, and you come near the place where it stood.
local function recall(m, you, now)
	if not cfg.behind or cfg.amount == "attacks" or not m.guid or yes(UnitIsDeadOrGhost, "player") or yes(UnitOnTaxi, "player") then return end
	if cfg.calm and EASY[m.color] and (yes(IsMounted) or yes(IsInGroup)) then return end
	if state.lastPull and now >= state.lastPull and now - state.lastPull < PULL_GAP then return end
	local which, side, yards = ns.Memory.Check(m, you, math.min(ns.FlashAt(m.diff or 0), 25), NEAR + 2)
	if not which or which ~= "first" and cfg.amount ~= "every" then return end
	if ns.SameGroup(state.group, m.color, now) then m.armed, m.left, m.grouped = false, now, now; return end
	-- No second flash when the first one came as near as that already.
	if which == "first" then m.at, m.second, m.nearer = now, yards > NEAR + 2, true else m.second = false end
	m.armed, m.left, state.lastPull, state.group = false, now, now, { at = now, color = m.color }
	counted("recalled")
	ns.Flash.Side(side, m.color, { elite = m.elite })
end

-- The bottom edge: in the first BEHIND_WINDOW seconds of a fight something has
-- you, and no mob on a nameplate or in your target does. Once a fight, and never when a
-- mob you saw began it: the game says that something has you for a moment after you
-- killed the only one, and that lit most of the bottom edges in 0.1.8.
local function lookBehind(onYou, now)
	local start = state.fightStart
	if not cfg.behind or not state.armedBehind or not start or now - start > BEHIND_WINDOW then
		state.behindSince = nil
		return false
	end
	local status = get(UnitThreatSituation, "player")
	local seen = onYou > 0 or not given(now) and (hasYou("target") or yes(UnitIsDeadOrGhost, "target")
		or (yes(UnitCanAttack, "player", "target") and yes(UnitAffectingCombat, "target")))
	if seen then state.sawAt = now end
	local began = state.sawAt and state.sawAt >= start - SAW_FIRST and state.sawAt <= now
	if type(status) ~= "number" or status < 2 or began or yes(UnitIsDeadOrGhost, "player") or yes(UnitOnTaxi, "player") then
		state.behindSince = nil
	elseif not state.behindSince then
		state.behindSince = now
	elseif now - state.behindSince >= BEHIND_HOLD then
		state.armedBehind, state.behindSince, state.unseen = false, nil, now
		counted("behind")
		ns.Flash.Side("bottom", "red", { sound = true })
	end
	return true
end

-- In a dungeon the game hides which mob a nameplate belongs to, and gives its number to the next one. So what is
-- known of a mob without a GUID waits here when its nameplate goes, and the next one of the same level and rank
-- gets it: it does not flash or sound again each time you look away. It can be another mob of the same kind.
local function kindOf(unit) return tostring(get(UnitLevel, unit)) .. " " .. tostring(get(UnitClassification, unit)) end
local function goesAway(m)
	if m.why ~= "dead" and m.why ~= "tapped" and (not m.armed or m.blind or m.heard) then state.away[#state.away + 1] = m end
end
local function comesBack(unit, now)
	local kind, onYou, found = kindOf(unit), hasYou(unit), nil
	for i = #state.away, 1, -1 do
		local m = state.away[i]
		if now - m.seen > AGAIN or now < m.seen then table.remove(state.away, i); found = found and found - 1
		elseif m.kind == kind and (not found or (m.onYou == true) == onYou) then found = i end
	end
	if found then return table.remove(state.away, found) end
	return { armed = true, kind = kind }, true
end

-- Have you stood still long enough? Only then is a mob that gets nearer the one that moves. In a dungeon your place is
-- hidden, so the game is asked both ways; when neither answers, you may be walking.
local function standing(you, now)
	local moving, was = get(IsPlayerMoving), state.place
	if moving == true or moving == nil and not you or you and was and (you.n ~= was.n or you.w ~= was.w) then state.stepped = now end
	state.place = you
	return not state.stepped or now < state.stepped or now - state.stepped >= STILL
end

function ns.Stop()
	if state.ticker then state.ticker:Cancel(); state.ticker = nil end
	state.onYou = 0
end

local tick = 0
function ns.Tick()
	if resting() then return ns.Stop() end
	local now, mobs, onYou = clock(), 0, 0
	local you, remembers = ns.Memory.You(), false
	tick = tick + 1
	state.dungeon, state.still = inDungeon(), standing(you, now)
	local plates = get(C_NamePlate.GetNamePlates)
	for _, plate in ipairs(type(plates) == "table" and plates or {}) do
		local unit = readable(plate.namePlateUnitToken)
		if type(unit) ~= "string" and type(plate.UnitFrame) == "table" then unit = readable(plate.UnitFrame.unit) end
		if type(unit) == "string" and isMob(unit) then
			mobs = mobs + 1
			local guid = get(UnitGUID, unit)
			local key = guid or unit   -- the GUID can hide in dungeons
			local m, isNew = state.mobs[key], false
			if not m then
				if guid then m, isNew = { armed = true }, true else m, isNew = comesBack(unit, now) end
				state.mobs[key] = m
			end
			if m.tick ~= tick - 1 then m.near, m.returned = nil, now end
			m.tick, m.seen, m.guid = tick, now, guid ~= nil
			if lookAt(m, isNew, unit, plate, now, you) then onYou = onYou + 1 end
		end
	end
	-- A nameplate goes when you turn the camera away. The mob is remembered for
	-- AGAIN seconds, so it does not flash again each time you look back at it.
	for key, m in pairs(state.mobs) do
		if m.tick ~= tick then
			if not m.guid then goesAway(m); state.mobs[key] = nil
			elseif now - m.seen > AGAIN or now < m.seen then state.mobs[key] = nil
			elseif m.trail then remembers = true; recall(m, you, now) end
		end
	end
	state.onYou = onYou
	if onYou > 0 then state.sawAt = now end
	local watching = lookBehind(onYou, now)
	state.fighting = yes(UnitAffectingCombat, "player")
	if mobs == 0 and not watching and not remembers then ns.Stop() end
end

function ns.Start()
	if state.ticker or not cfg or resting() then return end
	state.fighting = yes(UnitAffectingCombat, "player")
	state.ticker = C_Timer.NewTicker(TICK, function() guard(ns.Tick) end)
	guard(ns.Tick)
end

------------------------------------------------------------------------
-- Options, commands and events
------------------------------------------------------------------------

-- An option changed: the checks, the eye and an open window follow.
function ns.Changed()
	if resting() then ns.Stop() else ns.Start() end
	if ns.Eye then ns.Eye.Update() end
	if ns.Window then ns.Window.Refresh() end
end

local function platesOff()
	local v = get(C_CVar and C_CVar.GetCVar, "nameplateShowEnemies")
	if v == nil then v = get(GetCVar, "nameplateShowEnemies") end
	return v == "0" or v == 0 or v == false
end

-- One line on what the flash does now, and whether it is watching.
function ns.State()
	if not cfg.on then return "Off. Nothing flashes.", false end
	if ns.GravewardFlashes() then return "Asleep, because Graveward's own edge flash is on. Turn that off in /gw options.", false end
	if platesOff() then return "Enemy nameplates are off, so no mob can flash. Turn them on in the game's options.", false end
	if inMatch() then return "On, and quiet in battlegrounds and arenas.", false end
	if resting() then return "On, but dungeons are switched off: see When.", false end
	if cfg.amount == "attacks" or cfg.inside and inDungeon() then return "Flashes only when a mob attacks you.", true end
	return "Watching for " .. cfg.from .. " mobs and above" .. (cfg.amount == "group" and ", once for each group." or "."), true
end

-- "Kobold Tunneler (-4 levels)"
local function who(m)
	return (m.name or "A mob") .. (m.diff and (m.diff == 0 and " (your level)" or " (" .. (m.diff > 0 and "+" or "") .. m.diff .. (math.abs(m.diff) == 1 and " level)" or " levels)")) or "")
end
-- "Kobold Tunneler (-4 levels), 10-20 yards: no nameplate before it attacked."
function ns.MissLine(m)
	return who(m) .. (m.band and (", " .. m.band .. " yards") or "") .. ": " .. (WHY[m.why] or tostring(m.why)) .. "."
end

function ns.QuietLine(m) return who(m) .. ": " .. (WHY[m.why] or tostring(m.why)) .. "." end

function ns.StatusLines()
	local c = type(db.counts) == "table" and db.counts or {}
	local function n(k) return tonumber(c[k]) or 0 end
	local lines = { (ns.State()) }
	lines[2] = "Flashes: " .. n("first") .. " first, " .. n("second") .. " nearer, " .. n("joined") .. " as a mob attacked, " .. n("patrol")
		.. " coming nearer in a fight, " .. (n("behind") + n("recalled")) .. " you could not see."
	lines[3] = "Of " .. n("pulls") .. " mobs that attacked you first while you were alone, " .. n("warned") .. " had flashed."
	local misses = type(db.misses) == "table" and db.misses or {}
	for i = #misses, math.max(1, #misses - 2), -1 do
		local m = misses[i]
		lines[#lines + 1] = "Missed: " .. ns.MissLine(m)
	end
	local quiet = type(db.quiet) == "table" and db.quiet or {}
	for i = #quiet, math.max(1, #quiet - 2), -1 do lines[#lines + 1] = "Close by and left dark: " .. ns.QuietLine(quiet[i]) end
	for _, e in ipairs(type(db.errors) == "table" and db.errors or {}) do lines[#lines + 1] = "Error (" .. tostring(e.n) .. "x): " .. tostring(e.text) end
	return lines
end

-- Switches that also have a word in chat.
ns.SWITCHES = { fight = "Mobs that join your fight", behind = "Mobs you cannot see", calm = "Fewer flashes for easy mobs",
	dungeons = "Flash in dungeons and raids", inside = "Only attacks in dungeons and raids", minimap = "The eye on the minimap" }

local function command(msg)
	msg = (type(msg) == "string" and msg or ""):gsub("^%s+", ""):gsub("%s+$", "")
	local word = msg:lower()
	if word == "" then
		-- Next frame: this one runs inside the chat box's own code.
		ns.after(0, ns.Window.Toggle)
	elseif word == "on" or word == "off" then
		cfg.on = word == "on"
		ns.Changed()
		say(cfg.on and "on." or "off.")
	elseif COLORS[word] then
		cfg.from = word
		ns.Changed()
		say("mobs flash from " .. word .. " up.")
	elseif ns.AMOUNTS[word] then
		cfg.amount = word
		ns.Changed()
		say(ns.AMOUNTS[word])
	elseif word == "test" then
		ns.Flash.Test()
	elseif word == "status" then
		for _, l in ipairs(ns.StatusLines()) do say(l) end
	elseif word == "clear" then
		ns.ClearRecord()
		say("the counts start again.")
	elseif ns.SWITCHES[word] then
		cfg[word] = not cfg[word]
		ns.Changed()
		say(ns.SWITCHES[word] .. ": " .. (cfg[word] and "on." or "off."))
	elseif word:find("^af1:") then
		say(ns.Flash.UseCode(msg) and "that look is yours now. /af test shows it." or "that look code is not whole.")
		ns.Changed()
	else
		say("version " .. ns.VERSION .. ". /aggroflash or /af opens the window. Also:")
		say("/af on, off: turn the flash on or off")
		say("/af test: see the four edges flash")
		say("/af status: how many attacks it warned of, and what it missed")
		say("/af grey, green, yellow, orange, red: the lowest color that flashes")
		say("/af every, group, attacks: flash for every mob you come close to, once for each group, or only when one attacks you")
		say("/af fight, behind, calm, dungeons, inside, minimap: switch one option")
		say("/af clear: start the counts again")
	end
end
-- The errors stay: they say what went wrong, whatever you count.
function ns.ClearRecord() db.counts, db.misses, db.quiet = {}, {}, {} end

-- The page in the game's own options: one button that opens the window.
local function buildPage()
	if type(Settings) ~= "table" or type(Settings.RegisterCanvasLayoutCategory) ~= "function" then return end
	local f = CreateFrame("Frame")
	f:Hide()   -- the game's panel shows it
	local text = f:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
	text:SetPoint("TOPLEFT", f, "TOPLEFT", 16, -16)
	text:SetText("Aggro Flash " .. ns.VERSION .. " has its own window. The eye on the minimap and /af open it too.")
	local b = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
	b:SetSize(200, 26)
	b:SetPoint("TOPLEFT", text, "BOTTOMLEFT", 0, -14)
	b:SetText("Open Aggro Flash")
	ns.script(b, "OnClick", function()
		if SettingsPanel and HideUIPanel then pcall(HideUIPanel, SettingsPanel) end
		ns.after(0, ns.Window.Open)
	end)
	f.button = b
	Settings.RegisterAddOnCategory(Settings.RegisterCanvasLayoutCategory(f, "Aggro Flash"))
	ns.page = f
end

local handlers = {}
function handlers.ADDON_LOADED(name)
	if name ~= addonName then return end
	if type(AggroFlashDB) ~= "table" then AggroFlashDB, state.fresh = {}, true end
	db = AggroFlashDB
	if type(db.config) ~= "table" then db.config = {} end
	cfg = db.config
	for k, v in pairs(ns.DEFAULTS) do
		if type(cfg[k]) ~= type(v) then if type(v) == "table" then cfg[k] = {} else cfg[k] = v end end
	end
	if not COLORS[cfg.from] then cfg.from = ns.DEFAULTS.from end
	if not ns.AMOUNTS[cfg.amount] then cfg.amount = ns.DEFAULTS.amount end
	if cfg.far ~= 25 and cfg.far ~= 30 then cfg.far = 20 end
	-- 0.1.0's gentle pulse is a rhythm now.
	if cfg.gentle == true then cfg.rhythm, cfg.strength = "breathe", 50 end
	cfg.gentle = nil
	if cfg.gaze ~= "around" and cfg.gaze ~= "ahead" then cfg.gaze = "cursor" end
	-- 0.1.1 kept a reflex test nobody answered as 2500 ms.
	if type(db.reflex) == "table" then
		for k, ms in pairs(db.reflex) do if type(ms) ~= "number" or ms >= 2500 then db.reflex[k] = nil end end
	end
	-- Up to 0.1.2 the sound was off unless you looked for it, and it was not good.
	if cfg.sound == "none" then cfg.sound = ns.DEFAULTS.sound end
	-- Up to 0.1.5 dungeons were off, and nobody had chosen that.
	if type(db.moved) ~= "table" then db.moved = {} end
	if not db.moved.dungeons then db.moved.dungeons, cfg.dungeons = true, true end
	ns.Flash.Repair(cfg, ns.DEFAULTS)
	ns.db, ns.config = db, cfg
	SLASH_AGGROFLASH1, SLASH_AGGROFLASH2 = "/aggroflash", "/af"
	SlashCmdList.AGGROFLASH = function(msg) guard(command, msg) end
	guard(buildPage)
end
function handlers.PLAYER_LOGIN()
	if type(AggroFlashLab) == "function" then guard(AggroFlashLab, ns) end
	guard(ns.Eye.Update)
	if cfg.on and ns.GravewardFlashes() then
		if not db.toldGraveward then
			db.toldGraveward = true
			say("Graveward already has this flash and it is on, so Aggro Flash stays quiet. Turn Graveward's off in /gw options to use this one.")
		end
		return
	end
	-- The first login ever: how to find the window.
	if state.fresh then state.fresh = nil; say("is on. Click the eye on the minimap, or type /af, to choose how it looks and when it flashes.") end
	if cfg.on and platesOff() then
		say("Enemy nameplates are off, so no mob can flash. Turn them on in the game's options.")
	end
end
function handlers.PLAYER_ENTERING_WORLD() ns.Changed() end
function handlers.NAME_PLATE_UNIT_ADDED(unit) if not state.ticker and type(unit) == "string" and isMob(unit) then ns.Start() end end
-- A mob kept by its nameplate's number, because its GUID is hidden: another mob can have that number before the next
-- check. The game still says here that it died.
function handlers.NAME_PLATE_UNIT_REMOVED(unit)
	local m = type(unit) == "string" and state.mobs[unit]
	if not m then return end
	if not yes(UnitIsDead, unit) then goesAway(m) end
	state.mobs[unit] = nil
end
-- A quest giver that turns hostile keeps its nameplate.
function handlers.UNIT_FACTION(unit) if type(unit) == "string" and unit:find("^nameplate%d") then handlers.NAME_PLATE_UNIT_ADDED(unit) end end
function handlers.PLAYER_REGEN_DISABLED()
	state.fightStart, state.armedBehind, state.behindSince = clock(), true, nil
	ns.Start()   -- also with no nameplate in view: the mob may be behind you
	guard(ns.Arena.FightStarted)
end
function handlers.PLAYER_TARGET_CHANGED() state.targetAt = clock() end
function handlers.SPELLS_CHANGED() state.spells = nil end

local frame = CreateFrame("Frame")
for event in pairs(handlers) do pcall(frame.RegisterEvent, frame, event) end
frame:SetScript("OnEvent", function(_, event, ...)
	if event ~= "ADDON_LOADED" and not cfg then return end
	guard(handlers[event], ...)
end)
