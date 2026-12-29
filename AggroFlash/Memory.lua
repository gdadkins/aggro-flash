-- Mobs you cannot see. A nameplate goes when its mob leaves the picture, and with
-- it every check of how far the mob is. So this remembers where a mob stood: from
-- where you were and which way you looked at each range check, it works out a spot,
-- and the edge lights when you come near that spot without looking. It is a guess
-- of a few yards, and a mob that walked away since is not there any more, so it is
-- kept only as long as the mob itself is (30 seconds, AggroFlash.lua).

local _, ns = ...
local Memory = {}
ns.Memory = Memory
local get, get2 = ns.get, ns.get2

local SAMPLES = 10           -- checks kept per mob
local STEP = 3               -- yards you walk between two of them
local CAMERA = 12            -- yards the camera is behind you, about
local CLOSER = 4             -- yards you must have come nearer since you lost sight of it
local OPEN = 12              -- yards beyond a "not within" when no check says "within"

-- Where you stand (yards north, yards west) and which way you look (0 is north,
-- turning left). nil when the game does not say, as in dungeons.
function Memory.You()
	local n, w = get2(UnitPosition, "player")
	local f = get(GetPlayerFacing)
	if type(n) ~= "number" or type(w) ~= "number" or type(f) ~= "number" then return nil end
	return { n = n, w = w, cos = math.cos(f), sin = math.sin(f) }
end

-- A spot seen from `you`: yards ahead, yards to the left, yards away.
local function seenFrom(you, n, w)
	local dn, dw = n - you.n, w - you.w
	return dn * you.cos + dw * you.sin, dw * you.cos - dn * you.sin, math.sqrt(dn * dn + dw * dw)
end
Memory.SeenFrom = seenFrom

-- The edge for something you do not see: behind is the bottom one.
function Memory.Side(ahead, left)
	if ahead < 0 and math.abs(left) < -ahead * 1.2 then return "bottom" end
	return left > 0 and "left" or "right"
end

-- Its nameplate is there: more than `lo` yards away and within `hi`.
function Memory.See(m, you, lo, hi)
	if not you or not (lo or hi) then return end
	local t = m.trail
	if not t then t = {}; m.trail = t end
	m.spot = nil
	local last = t[#t]
	if last and last.lo == lo and last.hi == hi and math.abs(last.you.n - you.n) + math.abs(last.you.w - you.w) < STEP then
		last.you = you
		return
	end
	t[#t + 1] = { you = you, lo = lo, hi = hi }
	if #t > SAMPLES then table.remove(t, 1) end
end
function Memory.Forget(m) m.trail, m.spot = nil, nil end

-- The middle of every spot that fits the most checks: inside each one's distances,
-- and in the picture at that moment.
function Memory.Locate(trail)
	local last = trail[#trail]
	local lo = last.lo or 0
	local hi = last.hi or lo + OPEN
	local best, sn, sw, count = math.huge, 0, 0, 0
	for a = 0, 350, 10 do
		local ca, sa = math.cos(math.rad(a)), math.sin(math.rad(a))
		for i = 1, 4 do
			local r = lo + (hi - lo) * (i - 0.5) / 4
			local n, w = last.you.n + r * ca, last.you.w + r * sa
			local wrong = 0
			for _, s in ipairs(trail) do
				local ahead, left, d = seenFrom(s.you, n, w)
				if s.lo and d <= s.lo or s.hi and d > s.hi then wrong = wrong + 1 end
				if math.abs(left) > ahead + CAMERA then wrong = wrong + 1 end
			end
			if wrong < best then best, sn, sw, count = wrong, 0, 0, 0 end
			if wrong == best then sn, sw, count = sn + n, sw + w, count + 1 end
		end
	end
	return sn / count, sw / count
end

-- Its nameplate is gone. `first`: the yards of its first flash; `near`: of its
-- second. Returns "first" or "second", the edge and the yards when you are backing into it.
function Memory.Check(m, you, first, near)
	if not m.trail or not you then return nil end
	if not m.spot then
		local n, w = Memory.Locate(m.trail)
		local _, _, d = seenFrom(you, n, w)
		m.spot = { n = n, w = w, from = d }
	end
	local spot = m.spot
	local ahead, left, d = seenFrom(you, spot.n, spot.w)
	-- You look straight at the spot and nothing is there: it left, or the guess was wrong.
	if ahead > 6 and math.abs(left) < ahead * 0.6 then Memory.Forget(m); return nil end
	spot.from = math.max(spot.from, d)
	if d > spot.from - CLOSER then return nil end
	if m.armed and d <= first then return "first", Memory.Side(ahead, left), d end
	-- It flashed while you saw it. Behind your back that warns again as soon as you come nearer: at 12 yards most have you.
	local side = Memory.Side(ahead, left)
	if m.second and not m.armed and d <= (side == "bottom" and not m.nearer and first or near) then return "second", side, d end
end
