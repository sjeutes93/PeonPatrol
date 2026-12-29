-- Watches the own team while a battleground is running.
-- The game hides positions from addons in battlegrounds, so this works with
-- what is left: combat, movement and casts of players nearby, deaths, and the
-- game's own inactivity mark.
local _, ns = ...

ns.CONFIG = {
	threshold = 60,        -- points needed to count as suspicious
	sampleInterval = 3,    -- seconds between samples
	minSamples = 10,       -- fewer samples say nothing
	watchSeconds = 150,    -- no activity seen for this long: worth a look
	minMatchSeconds = 120, -- shorter matches are not scored
	lateJoinRatio = 0.4,   -- present for less than this share: joined late
	historySize = 10,      -- matches to keep
	storedSamples = 240,   -- samples kept per player once a match is saved
}
local CFG = ns.CONFIG

-- One letter per sample:
-- F fighting, M moving, I idle in plain sight, A marked inactive by the game,
-- U out of sight, D dead, O offline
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
	tracker = { players = {}, units = {}, ticks = 0, warned = {},
		debug = { speed = 0, speedHidden = 0, cast = 0, castHidden = 0, hidden = 0, visible = 0, samples = 0 } }
	ns.tracker = tracker
	ns.scanned, ns.remembered = false, false
	ns.ownReports, ns.told = {}, 0
	ns.reports, ns.matchID = {}, tostring(time()) .. math.random(1000)
end
ns.ResetTracker()

local function newPlayer(unit, guid)
	local name, class = GetUnitName(unit, true), nil
	local _, token = UnitClass(unit)
	if readable(token) then class = token end
	return {
		guid = guid, name = readable(name) and name or nil, class = class, unit = unit, states = {},
		alive = 0, casts = 0, quiet = 0, longestQuiet = 0, idle = 0, longestIdle = 0,
		afk = 0, inactive = 0, deaths = 0, places = {},
	}
end

-- Somebody close to the player is where the player is
local function currentPlace(unit)
	if InCombatLockdown() or not CheckInteractDistance(unit, 4) then return end
	local place = GetSubZoneText()
	if place and place ~= "" then return place end
end

local function samplePlayer(p, unit)
	local n, debug = #p.states + 1, tracker.debug
	p.unit = unit
	debug.samples = debug.samples + 1

	if not yes(UnitIsConnected(unit)) then
		p.states[n], p.idle, p.castSeen = "O", 0, nil
		return
	elseif yes(UnitIsDeadOrGhost(unit)) then
		if p.states[n - 1] ~= "D" then p.deaths = p.deaths + 1 end
		p.states[n], p.idle, p.castSeen = "D", 0, nil
		return
	end

	p.alive = p.alive + 1
	local inactive = yes(PlayerIsPVPInactive(unit))
	if inactive then p.inactive = p.inactive + 1 end
	if yes(UnitIsAFK(unit)) then p.afk = p.afk + 1 end

	-- speed is only known for players nearby, and the game may hide it
	local visible = yes(UnitIsVisible(unit))
	local speed = visible and GetUnitSpeed(unit)
	local moving, speedKnown = false, false
	if visible then
		debug.visible = debug.visible + 1
		if readable(speed) then
			speedKnown = true
			moving = speed > 0
			debug.speed = debug.speed + 1
		else
			debug.speedHidden = debug.speedHidden + 1
		end
	end

	local fighting = yes(UnitAffectingCombat(unit))
	local active = fighting or moving or p.castSeen
	p.castSeen = nil

	if active then
		p.quiet, p.idle = 0, 0
	else
		p.quiet = p.quiet + CFG.sampleInterval
		p.longestQuiet = math.max(p.longestQuiet, p.quiet)
		-- standing around only counts while it can be seen
		if speedKnown then
			p.idle = p.idle + CFG.sampleInterval
			p.longestIdle = math.max(p.longestIdle, p.idle)
		end
	end

	if visible then
		local place = currentPlace(unit)
		if place then p.places[place] = (p.places[place] or 0) + 1 end
	end

	p.states[n] = inactive and "A" or fighting and "F" or (moving or active) and "M" or speedKnown and "I" or "U"
end

function ns.Sample()
	if not ns.InBattleground() or C_PvP.IsMatchComplete() then return end
	-- Everyone stands around before the gates open.
	if C_PvP.GetActiveMatchState() ~= Enum.PvPMatchState.Engaged then return end

	tracker.ticks = tracker.ticks + 1
	wipe(tracker.units)
	for i = 1, GetNumGroupMembers() do
		local unit = "raid" .. i
		local guid = UnitGUID(unit)
		if guid and readable(guid) then
			local p = tracker.players[guid]
			if not p then
				p = newPlayer(unit, guid)
				tracker.players[guid] = p
			end
			tracker.units[unit] = p
			samplePlayer(p, unit)
		else
			tracker.debug.hidden = tracker.debug.hidden + 1
		end
	end
	ns.OnSample()
end

-- Casts are only announced for players nearby, so they can clear someone
-- but a lack of them never counts against anybody.
function ns.OnCast(unit)
	if not readable(unit) then
		tracker.debug.castHidden = tracker.debug.castHidden + 1
		return
	end
	local p = tracker.units[unit]
	if p then
		tracker.debug.cast = tracker.debug.cast + 1
		p.casts = p.casts + 1
		p.castSeen = true
	end
end

-- Turns the raw samples into what scoring and the window need
function ns.Summarize(p)
	local count = { F = 0, M = 0, I = 0, A = 0, U = 0, D = 0, O = 0 }
	for _, s in ipairs(p.states) do count[s] = count[s] + 1 end

	local step, states, i = math.max(1, #p.states / CFG.storedSamples), {}, 1
	while i <= #p.states do
		states[#states + 1] = p.states[math.floor(i)]
		i = i + step
	end
	local place, best = nil, 1 -- passing by once does not count
	for name, samples in pairs(p.places) do
		if samples > best then place, best = name, samples end
	end
	return {
		states = table.concat(states), count = count, first = tracker.ticks - #p.states + 1,
		seen = #p.states, alive = p.alive, casts = p.casts, afk = p.afk, inactive = p.inactive, deaths = p.deaths,
		quiet = p.quiet, longestQuiet = p.longestQuiet, longestIdle = p.longestIdle, place = place,
	}
end
