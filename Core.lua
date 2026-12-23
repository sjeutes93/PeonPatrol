-- Scoreboard, match history, reporting and events
local ADDON, ns = ...
local L, CFG, readable = ns.L, ns.CONFIG, ns.readable

local function num(v)
	return type(v) == "number" and v or 0
end

function ns.Print(msg)
	print("|cffdd9a2bPeon Patrol:|r " .. msg)
end

---------------------------------------------------------------------------
-- End of match: read the scoreboard
---------------------------------------------------------------------------
-- Returns the match, or nil and a reason while values are still locked
function ns.ReadScoreboard()
	if SetBattlefieldScoreFaction then SetBattlefieldScoreFaction(-1) end -- both teams
	local count = GetNumBattlefieldScores()
	if not readable(count) or not count or count == 0 then return nil, "empty" end

	local tracker = ns.tracker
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
			local tracked = info.guid and tracker.players[info.guid]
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
				track = tracked and ns.Summarize(tracked, tracker.startX ~= nil) or nil,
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

	local duration, winner = C_PvP.GetActiveMatchDuration(), C_PvP.GetActiveMatchWinner()
	local match = {
		map = GetInstanceInfo() or L["Battleground"],
		time = date("%d.%m. %H:%M"),
		duration = readable(duration) and num(duration) or 0,
		won = readable(winner) and winner == ownFaction or false,
		ticks = tracker.ticks, players = players,
		mapID = tracker.mapID, pois = tracker.pois,
		startX = tracker.startX, startY = tracker.startY,
	}
	ns.Evaluate(match)
	return match
end

-- What is known so far, without the scoreboard
function ns.LiveMatch()
	local tracker, players = ns.tracker, {}
	for guid, p in pairs(tracker.players) do
		players[#players + 1] = {
			guid = guid, name = p.name or "?", class = p.class, ally = true,
			isPlayer = guid == UnitGUID("player"),
			damage = 0, healing = 0, output = 0, kbs = 0, hks = 0, deaths = 0, objectives = 0,
			stats = {}, track = ns.Summarize(p, tracker.startX ~= nil),
		}
	end
	local match = {
		live = true, map = GetInstanceInfo() or L["Battleground"], time = L["Live"],
		duration = tracker.ticks * CFG.sampleInterval, ticks = tracker.ticks, players = players,
		mapID = tracker.mapID, pois = tracker.pois, startX = tracker.startX, startY = tracker.startY,
	}
	ns.Evaluate(match)
	return match
end

function ns.CountSuspects(match)
	local n = 0
	for _, p in ipairs(match.players) do
		if p.ally and ns.IsSuspect(p) then n = n + 1 end
	end
	return n
end

-- Counts how often somebody stood out, only ever for the own team
local function remember(match)
	if ns.remembered then return end
	ns.remembered = true
	local known = PeonPatrolDB.known
	for _, p in ipairs(match.players) do
		if p.guid and p.ally and ns.IsSuspect(p) then
			local entry = known[p.guid] or { n = 0 }
			entry.n, entry.name, entry.last = entry.n + 1, p.name, time()
			known[p.guid] = entry
		end
	end
	-- forget people not seen for 60 days
	for guid, entry in pairs(known) do
		if time() - (entry.last or 0) > 60 * 86400 then known[guid] = nil end
	end
end

function ns.TimesSeen(p)
	local entry = p.guid and PeonPatrolDB.known[p.guid]
	return entry and entry.n or 0
end

local function finish(match)
	local db = PeonPatrolDB
	table.insert(db.history, 1, match)
	while #db.history > CFG.historySize do table.remove(db.history) end
	remember(match)

	local suspects = ns.CountSuspects(match)
	ns.Print(L["Suspects on your team: %d"]:format(suspects))
	if db.autoShow and (suspects > 0 or not db.onlySuspects) then
		ns.ShowWindow(match)
	else
		ns.RefreshWindow()
	end
end

function ns.Scan(try)
	try = try or 1
	if ns.scanned or not ns.InBattleground() then return end
	local match, why = ns.ReadScoreboard()
	if match then
		ns.scanned = true
		finish(match)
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
	if not p then return end
	if not p.guid then
		ns.Print(L["This is a test entry and cannot be reported."])
		return
	end
	local location = PlayerLocation:CreateFromGUID(p.guid)
	if not location:IsValid() or not C_ReportSystem.CanReportPlayer(location) then
		ns.Print(L["%s cannot be reported right now."]:format(p.name))
		return
	end
	local info = ReportInfo:CreateReportInfoFromType(Enum.ReportType.PvPScoreboard)
	ns.pendingReport = p
	ReportFrame:InitiateReport(info, p.name, location, false)
end

function ns.ToggleTrust(p)
	if not p then return end
	if not p.guid then
		ns.Print(L["This is a test entry."])
		return
	end
	local trusted = PeonPatrolDB.trusted
	if trusted[p.guid] then
		trusted[p.guid] = nil
	else
		trusted[p.guid] = p.name
		PeonPatrolDB.known[p.guid] = nil
	end
	ns.RefreshWindow()
end

---------------------------------------------------------------------------
-- Events
---------------------------------------------------------------------------
local function loadSettings()
	PeonPatrolDB = PeonPatrolDB or {}
	local db = PeonPatrolDB
	local defaults = {
		autoShow = true, onlySuspects = false, minimap = true, minimapAngle = 215,
		threshold = CFG.threshold, scale = 1,
	}
	for key, value in pairs(defaults) do
		if db[key] == nil then db[key] = value end
	end
	db.history, db.known, db.trusted = db.history or {}, db.known or {}, db.trusted or {}
	db.last, db.showAll, db.showEnemies = nil, nil, nil -- from version 1
end

local function stopTracking()
	if ns.ticker then
		ns.ticker:Cancel()
		ns.ticker = nil
	end
end

local events = CreateFrame("Frame")
events:RegisterEvent("ADDON_LOADED")
events:RegisterEvent("PLAYER_ENTERING_WORLD")
events:RegisterEvent("PVP_MATCH_COMPLETE")
events:RegisterEvent("REPORT_PLAYER_RESULT")
events:SetScript("OnEvent", function(self, event, arg1, arg2)
	if event == "UNIT_SPELLCAST_SUCCEEDED" then
		ns.OnCast(arg1)
	elseif event == "ADDON_LOADED" and arg1 == ADDON then
		loadSettings()
		ns.CreateMinimapButton()
	elseif event == "PLAYER_ENTERING_WORLD" then
		stopTracking()
		self:UnregisterEvent("UNIT_SPELLCAST_SUCCEEDED")
		if ns.InBattleground() then
			ns.ResetTracker()
			ns.ticker = C_Timer.NewTicker(CFG.sampleInterval, ns.Sample)
			self:RegisterEvent("UNIT_SPELLCAST_SUCCEEDED")
			if C_PvP.IsMatchComplete() then ns.Scan() end
		end
	elseif event == "PVP_MATCH_COMPLETE" then
		stopTracking()
		self:UnregisterEvent("UNIT_SPELLCAST_SUCCEEDED")
		C_Timer.After(0.5, function() ns.Scan() end)
	elseif event == "REPORT_PLAYER_RESULT" then
		if ns.pendingReport and arg2 == Enum.ReportType.PvPScoreboard then
			if arg1 == Enum.SendReportResult.Success then ns.pendingReport.reported = true end
			ns.pendingReport = nil
			ns.RefreshWindow()
		end
	end
end)

---------------------------------------------------------------------------
-- Slash command
---------------------------------------------------------------------------
SLASH_PEONPATROL1 = "/bgcheck"
SlashCmdList.PEONPATROL = function(msg)
	local cmd, arg = (msg or ""):lower():match("^(%S*)%s*(.-)$")
	local db = PeonPatrolDB
	if cmd == "" then
		ns.ToggleWindow()
	elseif cmd == "test" then
		ns.ShowWindow(ns.TestMatch())
	elseif cmd == "live" then
		if ns.ticker then ns.ShowWindow("live") else ns.Print(L["The live view only works during a battleground."]) end
	elseif cmd == "scan" then
		if ns.InBattleground() and C_PvP.IsMatchComplete() then
			-- replace the entry of this match instead of adding a second one
			if ns.scanned and db.history[1] then table.remove(db.history, 1) end
			ns.scanned = false
			ns.Scan()
		else
			ns.Print(L["This only works once the battleground is over."])
		end
	elseif cmd == "auto" then
		db.autoShow = not db.autoShow
		ns.Print(db.autoShow and L["The window opens after every battleground."] or L["The window only opens with /bgcheck."])
		ns.RefreshWindow()
	elseif (cmd == "threshold" or cmd == "schwelle") and tonumber(arg) then
		ns.SetThreshold(tonumber(arg))
		ns.Print(L["Suspicious from %d points."]:format(db.threshold))
	elseif cmd == "reset" then
		db.pos, db.scale = nil, 1
		ns.ResetPosition()
	else
		ns.Print(L["/bgcheck (window), live, test, scan, auto, threshold <1-100>, reset"])
	end
end

function ns.SetThreshold(value)
	PeonPatrolDB.threshold = math.max(10, math.min(80, math.floor(value + 0.5)))
	for _, match in ipairs(PeonPatrolDB.history) do ns.Evaluate(match) end
	ns.RefreshWindow()
end

function PeonPatrol_Toggle() ns.ToggleWindow() end
