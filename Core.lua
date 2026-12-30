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
				track = tracked and ns.Summarize(tracked) or nil,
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
	}
	ns.Evaluate(match)
	return match
end

-- What is known so far. Damage, healing and kills are secret until the match
-- is over: they can be shown, but not compared, sorted or scored.
function ns.LiveMatch()
	local tracker, players, scores = ns.tracker, {}, {}
	if RequestBattlefieldScoreData then RequestBattlefieldScoreData() end
	for i = 1, 80 do
		local info = C_PvP.GetScoreInfo(i)
		if not info then break end
		if readable(info.name) and info.name then scores[info.name] = info end
	end
	local ownGUID = UnitGUID("player")
	for guid, p in pairs(tracker.players) do
		local name = p.name or "?"
		players[#players + 1] = {
			guid = guid, name = name, class = p.class, ally = true, unit = p.unit,
			isPlayer = readable(ownGUID) and guid == ownGUID,
			damage = 0, healing = 0, output = 0, kbs = 0, hks = 0, deaths = p.deaths, objectives = 0,
			stats = {}, track = ns.Summarize(p), shown = scores[name], reported = ns.ownReports[guid],
		}
	end
	local match = {
		live = true, map = GetInstanceInfo() or L["Battleground"], time = L["Live"],
		duration = tracker.ticks * CFG.sampleInterval, ticks = tracker.ticks, players = players,
	}
	ns.Evaluate(match)
	return match
end

-- Tells only the player, and only once per suspect
local function warn(match)
	local warned = ns.tracker.warned
	for _, p in ipairs(match.players) do
		if ns.IsSuspect(p) and not warned[p.guid] then
			warned[p.guid] = true
			ns.Print(L["%s looks AFK. %s"]:format(p.name, ns.Explain(p, true)))
		end
	end
end

function ns.OnSample()
	-- every 15 seconds is plenty, unless the live view is open
	local open = ns.IsLiveShown()
	if not open and ns.tracker.ticks % 5 ~= 0 then return end
	local match = ns.LiveMatch()
	if PeonPatrolDB.warn then warn(match) end
	if open then ns.UpdateLive(match) end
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

	match.id = ns.matchID
	for _, p in ipairs(match.players) do
		if p.guid and ns.ownReports[p.guid] then
			p.reported = true
			ns.ShareReport(p)
		end
	end
	ns.ApplyReports(match)
	local suspects, listed = ns.CountSuspects(match), 0
	for _, p in ipairs(match.players) do
		if p.ally and ns.IsListed(p) then listed = listed + 1 end
	end
	ns.Print(L["Suspects on your team: %d, close calls: %d"]:format(suspects, listed - suspects))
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

---------------------------------------------------------------------------
-- Tells other Peon Patrol users on the team who has been reported already.
-- Only after the match, only if the player agreed, and it never changes a score.
---------------------------------------------------------------------------
local PREFIX = "PeonPatrol"
local session = tostring(math.random(100000, 999999))

function ns.ShareReport(p)
	if not PeonPatrolDB.share or not p.guid or not ns.InBattleground() then return end
	if C_ChatInfo.InChatMessagingLockdown() then return end
	C_ChatInfo.SendAddonMessage(PREFIX, "R1:" .. session .. ":" .. p.guid, "INSTANCE_CHAT")
end

function ns.OnMessage(prefix, message, channel, sender)
	if not readable(prefix, message, channel, sender) then return end
	if prefix ~= PREFIX or channel ~= "INSTANCE_CHAT" or not PeonPatrolDB.share then return end
	local from, guid = message:match("^R1:(%d+):(Player%-[%x%-]+)$")
	if not guid or from == session then return end
	local reports = ns.reports[guid] or {}
	ns.reports[guid] = reports
	reports[sender] = true -- one voice per player
	ns.ApplyReports(PeonPatrolDB.history[1])
	ns.RefreshWindow()
end

-- The live view is rebuilt all the time, so reports are kept by player.
-- Sharing has to wait until the match is over.
function ns.MarkReported(p)
	p.reported = true
	if p.guid then ns.ownReports[p.guid] = true end
	if C_PvP.IsMatchComplete() then ns.ShareReport(p) end
end

-- Puts a line into the chat box. The player reads it and presses Enter, or
-- doesn't. It names nobody: a verdict can be wrong, and shaming breaks the rules.
function ns.CountOwnReports()
	local n = 0
	for _ in pairs(ns.ownReports) do n = n + 1 end
	return n
end

function ns.CanTell()
	return ns.InBattleground() and ns.CountOwnReports() > ns.told
end

function ns.TellTeam()
	if not ns.CanTell() then return end
	local n = ns.CountOwnReports()
	ns.told = n
	local message = n == 1 and L["Peon Patrol: 1 AFK player on our team spotted and reported."]
		or L["Peon Patrol: %d AFK players on our team spotted and reported."]:format(n)
	ChatFrameUtil.OpenChat((SLASH_INSTANCE_CHAT1 or "/i") .. " " .. message)
	ns.RefreshWindow()
end

function ns.ApplyReports(match)
	if not match or match.id ~= ns.matchID then return end
	for _, p in ipairs(match.players) do
		local n = 0
		for _ in pairs(p.guid and ns.reports[p.guid] or {}) do n = n + 1 end
		if n > 0 and not p.isPlayer then p.others = n end
	end
end

-- Reports known to this player: their own plus those of other users
function ns.CountReports(p)
	return (p.reported and 1 or 0) + (p.others or 0)
end

---------------------------------------------------------------------------
-- Events
---------------------------------------------------------------------------
local function loadSettings()
	PeonPatrolDB = PeonPatrolDB or {}
	local db = PeonPatrolDB
	local defaults = {
		autoShow = true, warn = true, onlySuspects = false, minimap = true, minimapAngle = 215,
		threshold = CFG.threshold, scale = 1,
	}
	for key, value in pairs(defaults) do
		if db[key] == nil then db[key] = value end
	end
	db.history, db.known, db.trusted = db.history or {}, db.known or {}, nil
	db.last, db.showAll, db.showEnemies = nil, nil, nil -- from version 1
	for _, match in ipairs(db.format == 2 and db.history or {}) do ns.Evaluate(match) end
	if db.format ~= 2 then -- matches saved by 2.0 were tracked differently
		db.history, db.format = {}, 2
	end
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
events:RegisterEvent("CHAT_MSG_ADDON")
events:SetScript("OnEvent", function(self, event, arg1, arg2, arg3, arg4)
	if event == "UNIT_SPELLCAST_SUCCEEDED" then
		ns.OnCast(arg1)
	elseif event == "CHAT_MSG_ADDON" then
		ns.OnMessage(arg1, arg2, arg3, arg4)
	elseif event == "ADDON_LOADED" and arg1 == ADDON then
		loadSettings()
		C_ChatInfo.RegisterAddonMessagePrefix(PREFIX)
		ns.CreateMinimapButton()
	elseif event == "PLAYER_ENTERING_WORLD" then
		stopTracking()
		self:UnregisterEvent("UNIT_SPELLCAST_SUCCEEDED")
		if ns.InBattleground() then
			ns.ResetTracker()
			ns.ticker = C_Timer.NewTicker(CFG.sampleInterval, ns.Sample)
			self:RegisterEvent("UNIT_SPELLCAST_SUCCEEDED")
			if C_PvP.IsMatchComplete() then ns.Scan() end
		elseif not PeonPatrolDB.tutorialDone and not IsInInstance() then
			C_Timer.After(4, function()
				if not InCombatLockdown() and not ns.InBattleground() then ns.StartTutorial() end
			end)
		end
	elseif event == "PVP_MATCH_COMPLETE" then
		stopTracking()
		self:UnregisterEvent("UNIT_SPELLCAST_SUCCEEDED")
		C_Timer.After(0.5, function() ns.Scan() end)
	elseif event == "REPORT_PLAYER_RESULT" then
		if ns.pendingReport and arg2 == Enum.ReportType.PvPScoreboard then
			if arg1 == Enum.SendReportResult.Success then
				ns.MarkReported(ns.pendingReport)
			end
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
	elseif cmd == "help" or cmd == "tutorial" then
		ns.StartTutorial()
	elseif cmd == "debug" then
		local t, d = ns.tracker, ns.tracker.debug
		local n = 0
		for _ in pairs(t.players) do n = n + 1 end
		ns.Print(("v2.4, ticks %d, players %d, samples %d, hidden units %d"):format(t.ticks, n, d.samples, d.hidden))
		ns.Print(("nearby %d, speed %d, speed hidden %d, casts %d, casts hidden %d"):format(d.visible, d.speed, d.speedHidden, d.cast, d.castHidden))
		for _, p in pairs(t.players) do
			if p.inactive > 0 or p.afk > 0 then ns.Print(("%s: inactive %d, afk %d"):format(p.name or "?", p.inactive, p.afk)) end
		end
	elseif cmd == "reset" then
		db.pos, db.scale = nil, 1
		ns.ResetPosition()
	else
		ns.Print(L["/bgcheck (window), live, test, scan, auto, threshold <10-80>, tutorial, reset"])
	end
end

function ns.SetThreshold(value)
	PeonPatrolDB.threshold = math.max(10, math.min(80, math.floor(value + 0.5)))
	for _, match in ipairs(PeonPatrolDB.history) do ns.Evaluate(match) end
	ns.RefreshWindow()
end

function PeonPatrol_Toggle() ns.ToggleWindow() end
