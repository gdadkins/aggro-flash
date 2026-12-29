-- What you hear when a mob turns on you. Never for one that is only close: the flash
-- does that. One sound for each danger: a soft one for grey and
-- green mobs, a clear one for yellow, a fierce one for orange, red and elites,
-- the mobs that can kill you. Every sound is the game's own recording, played by its number:
-- nothing is copied into the addon. Lengths and loudness were measured from the
-- client's files; scripts/build-aggroflash-voices.py reads them.

local _, ns = ...
local Flash = ns.Flash
local get, readable = ns.get, ns.readable
local find = Flash.Find

-- { key, name, the game's file numbers }: one of them at random.
Flash.SOUNDS = {
	{ "none", "Silent" },
	-- Soft.
	{ "toast", "Chime", 567402 }, { "low", "Low note", 567459 }, { "gong", "Tribal bell", 566027 }, { "bell", "Town bell", 566564 },
	-- Clear.
	{ "raid", "Raid warning", 567397 }, { "flag", "Flag taken", 569200 }, { "clock", "Alarm clock", 567458 }, { "call", "Call to battle", 568165 },
	-- Fierce.
	{ "boss", "Boss warning", 876098 }, { "invasion", "Invasion", 1067171 }, { "horn", "Dwarven horn", 566064 },
	{ "beware", "Algalon", 543587 }, { "wolf", "Big bad wolf", 552035 }, { "loath", "Loatheb", 554236 },
	-- Creatures.
	{ "growl", "Wolf", 564222 }, { "bear", "Bear", 544959 }, { "cat", "Lion", 562394, 562386, 562393 }, { "worgen", "Worgen", 564281 },
	{ "raptor", "Raptor", 558877 }, { "murloc", "Mrglgl", 556000 }, { "yeti", "Wendigo", 564113 }, { "ogre", "Ogre", 557656, 557677 },
	{ "banshee", "Banshee", 544832 }, { "dragon", "Dragon", 547606, 547694 },
	{ "voice", "Its own voice" },
}
-- { key, name, what it is, soft.clear.fierce }
Flash.SETS = {
	{ "alerts", "Alerts", "A chime, a warning, and the boss warning. Hard to miss.", "toast.flag.boss" },
	{ "bells", "Bells and horn", "Two bells, and a dwarven horn when it is serious.", "gong.bell.horn" },
	{ "beasts", "Beasts", "A wolf, a worgen, a bear.", "growl.worgen.bear" },
	{ "raid", "Raid night", "A low note, the raid warning, and Algalon.", "low.raid.beware" },
	{ "voice", "Its own voice", "Each mob makes the sound it attacks with.", "voice.voice.voice" },
	{ "none", "Silent", "Only the flash.", "none.none.none" },
}
Flash.DANGERS = { "soft", "clear", "fierce" }
-- What 0.1.2 and older saved: they had one sound for every mob.
local OLD = { none = "none.none.none", gurgle = "murloc.murloc.murloc", snarl = "growl.worgen.bear", bell = "gong.bell.horn", drum = "gong.bell.horn",
	heartbeat = "toast.flag.boss", twig = "toast.flag.boss", sonar = "toast.flag.boss" }

local TIER = { grey = 1, green = 1, yellow = 2, orange = 3, red = 3 }
function Flash.Tier(level) return TIER[level] or 3 end

-- "toast.flag.boss" as three keys, also from an older name; nil when it is neither.
function Flash.SoundParts(text)
	text = OLD[text] or text
	local a, b, c = tostring(text):match("^(%a+)%.(%a+)%.(%a+)$")
	if a and find(Flash.SOUNDS, a) and find(Flash.SOUNDS, b) and find(Flash.SOUNDS, c) then return { a, b, c } end
end
function Flash.SetSound(tier, key)
	local p = Flash.SoundParts(ns.config.sound) or { "none", "none", "none" }
	p[tier] = key
	ns.config.sound = table.concat(p, ".")
end

------------------------------------------------------------------------
-- A mob's own voice
------------------------------------------------------------------------

-- Voices.lua says which sound goes with a creature's model.
local function voiceOf(model)
	local id = type(model.GetModelFileID) == "function" and get(model.GetModelFileID, model)
	local file = type(id) == "number" and ns.VOICES[id]
	return file and { file } or nil
end

-- Kinds of beasts (UnitCreatureFamily's number) and creatures (UnitCreatureType's)
-- for a model that is not known or not there yet.
local FAMILY = { [1] = 564222, [2] = 562394, [3] = 561415, [4] = 544959, [5] = 545134, [6] = 544940, [7] = 545937, [9] = 550967, [11] = 558877,
	[12] = 561390, [15] = 548858, [20] = 560303, [21] = 559878, [24] = 555491, [25] = 552339, [27] = 564141 }
local TYPE = { [1] = 564222, [2] = 547606, [3] = 547765, [4] = 548071, [5] = 559715, [6] = 544832, [7] = 540808, [9] = 551618 }
local function kindOf(unit)
	local ok, _, family = pcall(UnitCreatureFamily, unit)
	local ok2, _, kind = pcall(UnitCreatureType, unit)
	family, kind = ok and readable(family), ok2 and readable(kind)
	return { type(family) == "number" and FAMILY[family] or type(kind) == "number" and TYPE[kind] or 564222 }
end

local WAIT = 0.25   -- seconds for the game to say which model a mob has
local ear, asked
local function askVoice(unit, play)
	local kind = kindOf(unit)
	if not ear then
		local ok, m = pcall(CreateFrame, "PlayerModel", nil, UIParent)
		if not ok or not m then return play(kind) end
		ear = m
		m:SetSize(1, 1)
		m:SetPoint("BOTTOMLEFT", UIParent, "BOTTOMLEFT", 0, 0)
		m:SetAlpha(0)
		m:EnableMouse(false)
	end
	local mine = {}
	asked = mine
	pcall(ear.ClearModel, ear)
	if not pcall(ear.SetUnit, ear, unit) then return play(kind) end
	local files = voiceOf(ear)
	if files then return play(files) end
	ns.after(WAIT, function() if asked == mine then play(voiceOf(ear) or kind) end end)
end

------------------------------------------------------------------------
-- Playing
------------------------------------------------------------------------

local LONGEST, FADE = 2.4, 500   -- seconds, and the milliseconds it takes to fade out after them
local function playFiles(files)
	local ok, will, handle = pcall(PlaySoundFile, files[math.random(#files)], "Master")
	if not ok or readable(will) == false or will == nil then ns.bump("soundRefused"); return false end
	handle = readable(handle)
	if type(handle) == "number" and type(StopSound) == "function" then
		ns.after(LONGEST, function() pcall(StopSound, handle, FADE) end)
	end
	return true
end

local soundAt, soundTier
-- Plays the sound for a mob of this level color. who: `unit` (a nameplate) or
-- `model` (the arena's creature), for the own voice; `elite`. Not twice within
-- 1.5 seconds, unless `now`, or a more dangerous mob comes. true when it plays.
function Flash.Sound(level, who, now)
	who = who or {}
	local tier = who.elite and 3 or Flash.Tier(level)
	local parts = Flash.SoundParts(ns.config.sound)
	local s = parts and find(Flash.SOUNDS, parts[tier])
	if not s or s[1] == "none" then return false end
	local t = get(GetTime) or 0
	if not now and soundAt and t >= soundAt and t - soundAt < 1.5 and tier <= soundTier then return false end
	soundAt, soundTier = t, tier
	if s[1] ~= "voice" then
		local files = {}
		for i = 3, #s do files[#files + 1] = s[i] end
		return playFiles(files)
	end
	if who.model then return playFiles(voiceOf(who.model) or who.kind or { 564222 }) end
	if who.unit then askVoice(who.unit, playFiles); return true end
	return playFiles({ 564222 })
end

-- The three, one after another: what a set sounds like.
local round = 0
function Flash.Hear()
	round = round + 1
	local mine = round
	for i, level in ipairs({ "green", "yellow", "red" }) do
		ns.after((i - 1) * 1.5, function() if mine == round then Flash.Sound(level, ns.Arena.Speaker and ns.Arena.Speaker(), true) end end)
	end
	return ns.config.sound ~= "none.none.none"
end
