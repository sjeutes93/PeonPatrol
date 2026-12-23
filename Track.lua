-- Watches the own team while a battleground is running
local _, ns = ...

ns.CONFIG = {
	threshold = 60,        -- points needed to count as suspicious
	sampleInterval = 3,    -- seconds between samples
	moveYards = 4,         -- travelled this far since the last sample: moving
	twitchYards = 0.3,     -- even a small step is a sign of life
	baseYards = 60,        -- radius of the starting area
	guardYards = 40,       -- this close to an objective counts as guarding it
	reactSeconds = 10,     -- under attack this long without a sign of life: did not react
	minSamples = 20,       -- fewer samples say nothing about movement
	minMatchSeconds = 120, -- shorter matches are not scored
	lateJoinRatio = 0.4,   -- present for less than this share: joined late
	historySize = 10,      -- matches to keep
	storedSamples = 240,   -- samples kept per player once a match is saved
}
local CFG = ns.CONFIG

-- One letter per sample:
-- M moving, F fighting, G at an objective, S starting area, I idle elsewhere, D dead, O offline
local tracker

-- Some values are secret while a match is running. Comparing or doing maths
-- with them throws an error, so check first.
local function readable(...)
	if not issecretvalue then return true end
	for i = 1, select("#", ...) do
		if issecretvalue((select(i, ...))) then return false end
	end
	return true
end
ns.readable = readable

-- true only for a readable, truthy answer
local function yes(value)
	return readable(value) and value and true or false
end

function ns.InBattleground()
	local _, instanceType = IsInInstance()
	return instanceType == "pvp"
end

function ns.ResetTracker()
	tracker = { players = {}, units = {}, ticks = 0, pois = {}, poiNames = {} }
	ns.tracker = tracker
	ns.scanned, ns.remembered = false, false
end
ns.ResetTracker()

local function distance(ax, ay, bx, by)
	local dx, dy = ax - bx, ay - by
	return math.sqrt(dx * dx + dy * dy)
end

local function setupMap()
	if tracker.mapID then return true end
	local mapID = C_Map.GetBestMapForUnit("player")
	if not mapID or not readable(mapID) then return false end
	local width, height = C_Map.GetMapWorldSize(mapID)
	if not width or width == 0 then return false end
	tracker.mapID, tracker.width, tracker.height = mapID, width, height
	return true
end

-- Bases, towers, graveyards: whatever the battleground shows on its map.
-- Icons change with their owner but stay in place, so one entry per name is enough.
local function refreshObjectives()
	for _, id in ipairs(C_AreaPoiInfo.GetAreaPOIForMap(tracker.mapID) or {}) do
		local info = C_AreaPoiInfo.GetAreaPOIInfo(tracker.mapID, id)
		if info and readable(info.name, info.position) and info.name and info.name ~= "" and info.position
			and not tracker.poiNames[info.name] then
			local x, y = info.position:GetXY()
			if readable(x, y) then
				tracker.poiNames[info.name] = true
				tracker.pois[#tracker.pois + 1] = { name = info.name, x = x, y = y }
			end
		end
	end
end

local function mapPosition(unit)
	local pos = C_Map.GetPlayerMapPosition(tracker.mapID, unit)
	if not pos or not readable(pos) then return end
	local x, y = pos:GetXY()
	if not readable(x, y) or not x or not y or (x == 0 and y == 0) then return end
	return x, y
end

-- Everyone waits in the same place before the gates open. Without having seen
-- that (after a reload, or when joining late) there is no starting area to judge by.
local function findStart()
	local xs, ys = {}, {}
	for i = 1, GetNumGroupMembers() do
		local x, y = mapPosition("raid" .. i)
		if x then xs[#xs + 1], ys[#ys + 1] = x, y end
	end
	if #xs == 0 then return end
	table.sort(xs)
	table.sort(ys)
	local mid = math.ceil(#xs / 2)
	tracker.startX, tracker.startY = xs[mid], ys[mid]
end

local function nearestObjective(x, y)
	local best, name
	for _, poi in ipairs(tracker.pois) do
		local d = distance(x * tracker.width, y * tracker.height, poi.x * tracker.width, poi.y * tracker.height)
		if d <= CFG.guardYards and (not best or d < best) then best, name = d, poi.name end
	end
	return name
end

local function newPlayer(unit)
	local name, class = GetUnitName(unit, true), nil
	if not readable(name) then name = nil end
	local _, token = UnitClass(unit)
	if readable(token) then class = token end
	return {
		name = name, class = class, first = tracker.ticks,
		states = {}, xs = {}, ys = {},
		alive = 0, twitches = 0, casts = 0, guard = {},
		gap = 0, longestGap = 0, guardGap = 0, longestGuardGap = 0,
		unmoved = 0, afk = 0, inactive = 0, noReaction = 0, maxDist = 0,
	}
end

local function samplePlayer(p, unit)
	local n = #p.states + 1
	local state, x, y

	if not yes(UnitIsConnected(unit)) then
		state = "O"
	elseif yes(UnitIsDeadOrGhost(unit)) then
		state = "D"
	end
	if state then
		-- neither the dead nor the disconnected can show signs of life
		p.lastX, p.gap, p.guardGap, p.castSeen = nil, 0, 0, nil
		p.states[n], p.xs[n], p.ys[n] = state, false, false
		return
	end

	p.alive = p.alive + 1
	if yes(UnitIsAFK(unit)) then p.afk = p.afk + 1 end
	if PlayerIsPVPInactive and yes(PlayerIsPVPInactive(unit)) then p.inactive = p.inactive + 1 end

	local moved = 0
	x, y = mapPosition(unit)
	if x then
		p.hasPosition = true
		local yx, yy = x * tracker.width, y * tracker.height
		if p.lastX then moved = distance(yx, yy, p.lastX, p.lastY) end
		p.lastX, p.lastY = yx, yy
	end

	local lifeSign = moved > CFG.twitchYards or p.castSeen
	if lifeSign then
		p.gap = 0
		if moved <= CFG.moveYards then p.twitches = p.twitches + 1 end
	else
		p.gap = p.gap + CFG.sampleInterval
		p.longestGap = math.max(p.longestGap, p.gap)
	end
	if moved <= CFG.moveYards then p.unmoved = p.unmoved + 1 end
	p.castSeen = nil

	local objective, atStart
	if x then
		if tracker.startX then
			local d = distance(x * tracker.width, y * tracker.height,
				tracker.startX * tracker.width, tracker.startY * tracker.height)
			p.maxDist = math.max(p.maxDist, d)
			atStart = d <= CFG.baseYards
		end
		objective = not atStart and nearestObjective(x, y) or nil
	end

	local inCombat = yes(UnitAffectingCombat(unit))
	if inCombat and p.gap >= CFG.reactSeconds and yes(UnitIsVisible(unit)) then
		p.noReaction = p.noReaction + 1
	end

	if inCombat and p.gap < CFG.reactSeconds then
		state = "F"
	elseif moved > CFG.moveYards then
		state = "M"
	elseif objective then
		state = "G"
	elseif atStart then
		state = "S"
	else
		state = "I"
	end

	if objective and moved <= CFG.moveYards then
		p.guard[objective] = (p.guard[objective] or 0) + 1
		p.guardGap = lifeSign and 0 or p.guardGap + CFG.sampleInterval
		p.longestGuardGap = math.max(p.longestGuardGap, p.guardGap)
	else
		p.guardGap = 0
	end
	p.states[n], p.xs[n], p.ys[n] = state, x or false, y or false
end

function ns.Sample()
	if not ns.InBattleground() or C_PvP.IsMatchComplete() or not setupMap() then return end
	local matchState = C_PvP.GetActiveMatchState()
	if matchState ~= Enum.PvPMatchState.Engaged then
		-- Everyone stands around before the gates open.
		if matchState == Enum.PvPMatchState.Waiting or matchState == Enum.PvPMatchState.StartUp then findStart() end
		return
	end

	if tracker.ticks % 10 == 0 then refreshObjectives() end
	tracker.ticks = tracker.ticks + 1
	wipe(tracker.units)
	for i = 1, GetNumGroupMembers() do
		local unit = "raid" .. i
		local guid = UnitGUID(unit)
		if guid and readable(guid) then
			local p = tracker.players[guid]
			if not p then
				p = newPlayer(unit)
				p.guid = guid
				tracker.players[guid] = p
			end
			tracker.units[unit] = p
			samplePlayer(p, unit)
		end
	end
	if ns.OnSample then ns.OnSample() end
end

-- Casts are only announced for players nearby, so they can clear someone
-- but a lack of them never counts against anybody.
function ns.OnCast(unit)
	if not readable(unit) then return end
	local p = tracker.units[unit]
	if p then
		p.casts = p.casts + 1
		p.castSeen = true
	end
end

---------------------------------------------------------------------------
-- Compact form for the match history: letters for states, four characters
-- per position
---------------------------------------------------------------------------
local BASE, FIRST = 80, 40

local function encode(v)
	local n = math.max(0, math.min(BASE * BASE - 1, math.floor(v * BASE * BASE)))
	return string.char(FIRST + math.floor(n / BASE), FIRST + n % BASE)
end

function ns.DecodePosition(path, i)
	local a, b, c, d = path:byte((i - 1) * 4 + 1, i * 4)
	if not d or a == 32 then return end
	return ((a - FIRST) * BASE + b - FIRST) / (BASE * BASE), ((c - FIRST) * BASE + d - FIRST) / (BASE * BASE)
end

-- Turns the raw samples into what scoring and the window need
function ns.Summarize(p, hasStart)
	local count = { M = 0, F = 0, G = 0, S = 0, I = 0, D = 0, O = 0 }
	for _, s in ipairs(p.states) do count[s] = count[s] + 1 end

	local step = math.max(1, #p.states / CFG.storedSamples)
	local states, path, i = {}, {}, 1
	while i <= #p.states do
		local k = math.floor(i)
		states[#states + 1] = p.states[k]
		path[#path + 1] = p.xs[k] and (encode(p.xs[k]) .. encode(p.ys[k])) or "    "
		i = i + step
	end

	local guardName, guardSamples = nil, 0
	for name, samples in pairs(p.guard) do
		if samples > guardSamples then guardName, guardSamples = name, samples end
	end
	return {
		states = table.concat(states), path = table.concat(path), count = count,
		first = p.first, seen = #p.states, alive = p.alive, hasPosition = p.hasPosition,
		twitches = p.twitches, unmoved = p.unmoved, casts = p.casts,
		longestGap = p.longestGap, longestGuardGap = p.longestGuardGap,
		guardName = guardName, guardSeconds = guardSamples * CFG.sampleInterval,
		afk = p.afk, inactive = p.inactive, noReaction = p.noReaction * CFG.sampleInterval,
		maxDist = hasStart and p.maxDist or nil,
	}
end
