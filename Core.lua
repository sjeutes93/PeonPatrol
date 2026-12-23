-- Collects battleground data and scores it
local ADDON, ns = ...
local L = ns.L

-- Tuning (points run from 0 to 100)
ns.CONFIG = {
	threshold = 60,        -- points needed to count as suspicious
	sampleInterval = 5,    -- seconds between position samples
	moveYards = 5,         -- moving less than this per sample counts as idle
	baseYards = 60,        -- never got further than this from the start
	minSamples = 12,       -- ignore movement below this many samples
	minMatchSeconds = 120, -- shorter matches are not scored
	lateJoinRatio = 0.4,   -- present for less than this share = joined late
}
local CFG = ns.CONFIG

local tracker = { players = {}, ticks = 0 }
ns.tracker = tracker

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

local function num(v)
	return type(v) == "number" and v or 0
end

function ns.InBattleground()
	local _, instanceType = IsInInstance()
	return instanceType == "pvp"
end

---------------------------------------------------------------------------
-- During the match: sample how the own team moves
---------------------------------------------------------------------------
function ns.ResetTracker()
	tracker.players = {}
	tracker.ticks = 0
	ns.scanned = false
end

local function samplePosition(p, unit, mapID, width, height)
	local pos = C_Map.GetPlayerMapPosition(mapID, unit)
	if not pos or not readable(pos) then return end
	local x, y = pos:GetXY()
	if not readable(x, y) or not x or not y or (x == 0 and y == 0) then return end
	x, y = x * width, y * height

	if not p.startX then
		p.startX, p.startY, p.maxDist = x, y, 0
	end
	local dx, dy = x - p.startX, y - p.startY
	p.maxDist = math.max(p.maxDist, math.sqrt(dx * dx + dy * dy))

	if p.lastX and p.lastMap == mapID then
		local mx, my = x - p.lastX, y - p.lastY
		p.moveSamples = p.moveSamples + 1
		if math.sqrt(mx * mx + my * my) < CFG.moveYards then
			p.still = p.still + 1
		end
	end
	p.lastX, p.lastY, p.lastMap = x, y, mapID
end

function ns.Sample()
	if not ns.InBattleground() or C_PvP.IsMatchComplete() then return end
	-- Everyone stands around before the gates open.
	if C_PvP.GetActiveMatchState() ~= Enum.PvPMatchState.Engaged then return end

	local mapID = C_Map.GetBestMapForUnit("player")
	local width, height
	if mapID and readable(mapID) then
		width, height = C_Map.GetMapWorldSize(mapID)
	end
	tracker.ticks = tracker.ticks + 1

	for i = 1, GetNumGroupMembers() do
		local unit = "raid" .. i
		local guid = UnitGUID(unit)
		if guid and readable(guid) then
			local p = tracker.players[guid]
			if not p then
				p = { seen = 0, still = 0, moveSamples = 0, afk = 0, offline = 0 }
				tracker.players[guid] = p
			end
			p.seen = p.seen + 1

			local connected = UnitIsConnected(unit)
			local dead = UnitIsDeadOrGhost(unit)
			local afk = UnitIsAFK(unit)
			if readable(afk) and afk then p.afk = p.afk + 1 end
			if readable(connected) and not connected then
				p.offline = p.offline + 1
			elseif readable(dead) and dead then
				p.lastX = nil -- the dead are excused
			elseif width and width > 0 then
				samplePosition(p, unit, mapID, width, height)
			end
		end
	end
end

---------------------------------------------------------------------------
-- Scoring
---------------------------------------------------------------------------
local function median(list)
	if #list == 0 then return 0 end
	table.sort(list)
	local mid = math.floor(#list / 2)
	if #list % 2 == 1 then return list[mid + 1] end
	return (list[mid] + list[mid + 1]) / 2
end

function ns.Evaluate(players, duration, ticks)
	local outputs, kills = {}, {}
	for _, p in ipairs(players) do
		p.output = p.damage + p.healing
		if p.output > 0 then outputs[#outputs + 1] = p.output end
		if p.hks > 0 then kills[#kills + 1] = p.hks end
	end
	local medOutput, medKills = median(outputs), median(kills)

	for _, p in ipairs(players) do
		local score, reasons = 0, {}
		local function add(points, text)
			score = score + points
			reasons[#reasons + 1] = { points = points, text = text }
		end

		if medOutput > 0 then
			local share = p.output / medOutput
			if p.output == 0 then
				add(50, L["No damage and no healing"])
			elseif share < 0.10 then
				add(40, L["Under 10% of the usual output"])
			elseif share < 0.25 then
				add(20, L["Under 25% of the usual output"])
			end
		end

		if medKills > 0 then
			if p.hks == 0 then
				add(15, L["No honorable kills"])
			elseif p.hks / medKills < 0.15 then
				add(10, L["Hardly any honorable kills"])
			end
		end

		if p.objectives > 0 then
			add(-40, L["Played objectives (bases, flags and so on)"])
		end

		local t = p.track
		if t then
			if t.moveSamples >= CFG.minSamples then
				local still = t.still / t.moveSamples
				p.stillPct = math.floor(still * 100 + 0.5)
				if t.maxDist and t.maxDist < CFG.baseYards then
					add(40, L["Never left the starting area"])
				end
				if still > 0.8 then
					add(30, (L["Stood still %d%% of the time"]):format(p.stillPct))
				elseif still > 0.6 then
					add(15, (L["Stood still %d%% of the time"]):format(p.stillPct))
				elseif still < 0.4 then
					add(-20, L["Moved around a lot"])
				end
			end
			if t.seen > 0 and t.afk / t.seen > 0.2 then
				add(30, L["Was flagged <AFK>"])
			end
			if t.seen > 0 and t.offline / t.seen > 0.2 then
				add(0, L["Was offline for a while (maybe a disconnect)"])
			end
			if ticks >= CFG.minSamples and t.seen / ticks < CFG.lateJoinRatio then
				p.late = true
			end
		end

		if p.late then
			score = 0
			reasons[#reasons + 1] = { points = 0, text = L["Joined late, not scored"] }
		elseif duration > 0 and duration < CFG.minMatchSeconds then
			score = 0
			reasons[#reasons + 1] = { points = 0, text = L["Match too short to score"] }
		end
		p.score = math.max(0, math.min(100, score))
		p.reasons = reasons
	end

	table.sort(players, function(a, b)
		if a.score ~= b.score then return a.score > b.score end
		if a.output ~= b.output then return a.output < b.output end
		return a.name < b.name
	end)
	return players
end

---------------------------------------------------------------------------
-- End of match: read the scoreboard
---------------------------------------------------------------------------
-- Returns the result, or nil and a reason while values are still locked
function ns.ReadScoreboard()
	if SetBattlefieldScoreFaction then SetBattlefieldScoreFaction(-1) end -- both teams
	local count = GetNumBattlefieldScores()
	if not readable(count) or not count or count == 0 then return nil, "empty" end

	local players, ownFaction = {}, nil
	local ownGUID = UnitGUID("player")
	if not readable(ownGUID) then ownGUID = nil end

	for i = 1, count do
		local info = C_PvP.GetScoreInfo(i)
		if info then
			if not readable(info) or not readable(info.guid, info.damageDone, info.healingDone,
				info.honorableKills, info.killingBlows, info.deaths) then
				return nil, "locked"
			end
			local p = {
				guid = info.guid,
				name = info.name or "?",
				class = info.classToken,
				faction = info.faction,
				damage = num(info.damageDone),
				healing = num(info.healingDone),
				kbs = num(info.killingBlows),
				hks = num(info.honorableKills),
				deaths = num(info.deaths),
				objectives = 0,
				stats = {},
				track = info.guid and tracker.players[info.guid] or nil,
				isPlayer = ownGUID ~= nil and info.guid == ownGUID,
			}
			-- bases, flags, towers, graveyards: depends on the battleground
			for _, stat in ipairs(info.stats or {}) do
				if not readable(stat.pvpStatValue) then return nil, "locked" end
				local value = num(stat.pvpStatValue)
				p.stats[#p.stats + 1] = { name = stat.name or "?", value = value }
				p.objectives = p.objectives + value
			end
			if p.isPlayer then ownFaction = p.faction end
			players[#players + 1] = p
		end
	end
	if #players == 0 then return nil, "empty" end

	ownFaction = ownFaction or GetBattlefieldArenaFaction()
	for _, p in ipairs(players) do p.ally = p.faction == ownFaction end

	local duration = C_PvP.GetActiveMatchDuration()
	duration = readable(duration) and num(duration) or 0
	ns.Evaluate(players, duration, tracker.ticks)
	return {
		map = GetInstanceInfo() or L["Battleground"],
		time = date("%d.%m.%Y %H:%M"),
		duration = duration,
		players = players,
	}
end

function ns.CountSuspects(result)
	local n = 0
	for _, p in ipairs(result.players) do
		if p.ally and not p.isPlayer and p.score >= PeonPatrolDB.threshold then n = n + 1 end
	end
	return n
end

function ns.Print(msg)
	print("|cff33bbffPeon Patrol:|r " .. msg)
end

function ns.Scan(try)
	try = try or 1
	if ns.scanned or not ns.InBattleground() then return end
	local result, why = ns.ReadScoreboard()
	if result then
		ns.scanned = true
		PeonPatrolDB.last = result
		ns.Print((L["Suspects on your team: %d"]):format(ns.CountSuspects(result)))
		if PeonPatrolDB.autoShow then ns.ShowWindow() end
	elseif try < 40 then
		C_Timer.After(0.5, function() ns.Scan(try + 1) end)
	elseif why == "locked" then
		ns.Print(L["The game does not let addons read the scoreboard here."])
	else
		ns.Print(L["The scoreboard was empty. Try /bgcheck scan."])
	end
end

---------------------------------------------------------------------------
-- Opens Blizzard's report window. Sending is always up to the player.
---------------------------------------------------------------------------
function ns.Report(p)
	if not p.guid then
		ns.Print(L["This is a test entry and cannot be reported."])
		return
	end
	local location = PlayerLocation:CreateFromGUID(p.guid)
	if not location:IsValid() or not C_ReportSystem.CanReportPlayer(location) then
		ns.Print((L["%s cannot be reported right now."]):format(p.name))
		return
	end
	local info = ReportInfo:CreateReportInfoFromType(Enum.ReportType.PvPScoreboard)
	ns.pendingReport = p
	ReportFrame:InitiateReport(info, p.name, location, false)
end

---------------------------------------------------------------------------
-- Events
---------------------------------------------------------------------------
local events = CreateFrame("Frame")
events:RegisterEvent("ADDON_LOADED")
events:RegisterEvent("PLAYER_ENTERING_WORLD")
events:RegisterEvent("PVP_MATCH_COMPLETE")
events:RegisterEvent("REPORT_PLAYER_RESULT")
events:SetScript("OnEvent", function(_, event, arg1, arg2)
	if event == "ADDON_LOADED" and arg1 == ADDON then
		PeonPatrolDB = PeonPatrolDB or {}
		local db = PeonPatrolDB
		if db.autoShow == nil then db.autoShow = true end
		if db.showEnemies == nil then db.showEnemies = false end
		if db.showAll == nil then db.showAll = false end
		db.threshold = db.threshold or CFG.threshold
	elseif event == "PLAYER_ENTERING_WORLD" then
		if ns.ticker then ns.ticker:Cancel(); ns.ticker = nil end
		if ns.InBattleground() then
			ns.ResetTracker()
			ns.ticker = C_Timer.NewTicker(CFG.sampleInterval, ns.Sample)
			if C_PvP.IsMatchComplete() then ns.Scan() end
		end
	elseif event == "PVP_MATCH_COMPLETE" then
		if ns.ticker then ns.ticker:Cancel(); ns.ticker = nil end
		C_Timer.After(0.5, function() ns.Scan() end)
	elseif event == "REPORT_PLAYER_RESULT" then
		if ns.pendingReport and arg2 == Enum.ReportType.PvPScoreboard then
			if arg1 == Enum.SendReportResult.Success then
				ns.pendingReport.reported = true
			end
			ns.pendingReport = nil
			ns.RefreshWindow()
		end
	end
end)

---------------------------------------------------------------------------
-- Test data and slash command
---------------------------------------------------------------------------
function ns.TestResult()
	local function mk(name, class, ally, dmg, heal, hks, obj, track)
		return {
			name = name, class = class, ally = ally, faction = ally and 1 or 0,
			damage = dmg, healing = heal, kbs = 0, hks = hks, deaths = 2,
			objectives = obj, stats = { { name = L["Bases assaulted"], value = obj } }, track = track,
		}
	end
	local function tr(still, dist, seen)
		return { seen = seen or 100, moveSamples = 90, still = still, maxDist = dist, afk = 0, offline = 0 }
	end
	local players = {
		mk("Grumbald", "WARRIOR", true, 48000, 0, 31, 1, tr(20, 600)),
		mk("Lightmilla", "PRIEST", true, 2000, 52000, 28, 0, tr(25, 500)),
		mk("Frostina", "MAGE", true, 61000, 0, 35, 0, tr(22, 550)),
		mk("Snorebert", "ROGUE", true, 0, 0, 0, 0, tr(90, 12)),
		mk("Napstalker", "HUNTER", true, 900, 0, 2, 0, tr(80, 180)),
		mk("Guardolin", "DRUID", true, 3000, 500, 4, 2, tr(75, 400)),
		mk("Latecomer", "WARLOCK", true, 0, 0, 0, 0, tr(10, 100, 15)),
		mk("Dozgar", "SHAMAN", false, 0, 0, 0, 0, nil),
		mk("Foemar", "WARRIOR", false, 45000, 0, 25, 1, nil),
	}
	ns.Evaluate(players, 900, 100)
	return { map = L["Arathi Basin (test)"], time = date("%d.%m.%Y %H:%M"), duration = 900, players = players }
end

SLASH_PEONPATROL1 = "/bgcheck"
SlashCmdList.PEONPATROL = function(msg)
	local cmd, arg = (msg or ""):lower():match("^(%S*)%s*(.-)$")
	if cmd == "" then
		ns.ToggleWindow()
	elseif cmd == "test" then
		ns.ShowWindow(ns.TestResult())
	elseif cmd == "scan" then
		if ns.InBattleground() and C_PvP.IsMatchComplete() then
			ns.scanned = false
			ns.Scan()
		else
			ns.Print(L["This only works once the battleground is over."])
		end
	elseif cmd == "auto" then
		PeonPatrolDB.autoShow = not PeonPatrolDB.autoShow
		ns.Print(PeonPatrolDB.autoShow and L["The window opens after every battleground."] or L["The window only opens with /bgcheck."])
	elseif (cmd == "threshold" or cmd == "schwelle") and tonumber(arg) then
		PeonPatrolDB.threshold = math.max(1, math.min(100, tonumber(arg)))
		ns.Print((L["Suspicious from %d points."]):format(PeonPatrolDB.threshold))
		ns.RefreshWindow()
	else
		ns.Print(L["/bgcheck (window), test, scan, auto, threshold <1-100>"])
	end
end

function PeonPatrol_Toggle() ns.ToggleWindow() end
