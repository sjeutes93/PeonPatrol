-- Plays one battleground from gates to report. Run from the addon folder: lua5.1 Tests/smoke.lua
local stub = dofile("Tests/stub.lua")
-- Secret values blow up as soon as anybody looks at them, like in the game
local function boom() error("touched a secret value", 2) end
local SECRET = setmetatable({}, { __lt = boom, __le = boom, __add = boom, __sub = boom, __mul = boom, __div = boom, __concat = boom, __index = boom,
	__tostring = function() return "secret" end })
function issecretvalue(v) return rawequal(v, SECRET) end

-- what each player does at second t: combat, speed, near the player
local team = {
	{ "Fighter", dmg = 50000, hks = 30, act = function(t) return t % 60 < 30, 7, t % 90 < 40 end },
	{ "Marked", inactive = 120, act = function() return false, 0, false end },
	{ "Statue", act = function() return false, 0, true end },
	{ "Guard", dmg = 900, hks = 2, close = true, act = function(t) return t % 200 < 24, t % 40 < 4 and 7 or 0, true end },
	{ "FarGuard", dmg = 1500, hks = 3, act = function(t) return t % 150 < 15, 0, false end },
	{ "FarSleeper", act = function() return false, 0, false end },
	{ "Late", from = 600, act = function(t) return t % 60 < 20, 7, false end },
	{ "Offline", off = 100, act = function() return false, 7, true end },
	{ "OneHit", dmg = 400, hks = 3, act = function(t) return t > 60 and t < 70, 0, false end },
	{ "Lowbie", dmg = 7000, hks = 22, act = function(t) return t % 90 < 30, 7, false end },
	{ "Mage", dmg = 42000, hks = 27, act = function(t) return t % 70 < 30, 7, false end },
	{ "Healer", heal = 60000, hks = 28, casts = true, act = function(t) return t % 80 < 40, 5, true end },
}
local clock, gates, complete, locked = 0, false, false, true
local present = {}
local function who(unit) return unit == "player" and team[1] or present[tonumber(unit:match("%d+"))] end
local function id(p) for i, q in ipairs(team) do if p == q then return "G" .. i end end end
function IsInInstance() return true, "pvp" end
function GetInstanceInfo() return "Arathi Basin" end
function GetSubZoneText() return "Blacksmith" end
function InCombatLockdown() return false end
function CheckInteractDistance(u) return who(u).close or false end
function GetNumGroupMembers() return #present end
function UnitGUID(u) return id(who(u)) end
function GetUnitName(u) return who(u)[1] end
function UnitClass() return "Mage", "MAGE" end
function UnitIsConnected(u) local p = who(u) return not (p.off and clock > p.off) end
function UnitIsDeadOrGhost() return false end
function UnitIsAFK() return SECRET end
function UnitIsVisible(u) return (select(3, who(u).act(clock))) end
function PlayerIsPVPInactive(u) local p = who(u) return p.inactive ~= nil and clock > p.inactive end
function UnitAffectingCombat(u) return (who(u).act(clock)) end
local hideSpeed = false
function GetUnitSpeed(u) if hideSpeed then return SECRET end return (select(2, who(u).act(clock))) end
C_PvP = { IsMatchComplete = function() return complete end, GetActiveMatchState = function() return gates and 3 or 2 end,
	GetActiveMatchDuration = function() return 900 end, GetActiveMatchWinner = function() return 1 end,
	GetScoreInfo = function(i)
		local p = team[i]
		local n = function(v) if locked then return SECRET end return v or 0 end
		if i > #team + 1 then return end
		p = p or { "Enemy" }
		return { guid = locked and SECRET or (i <= #team and "G" .. i or "E"), name = p[1], classToken = "MAGE", faction = i <= #team and 1 or 0,
			damageDone = n(p.dmg), healingDone = n(p.heal), honorableKills = n(p.hks), killingBlows = n(0), deaths = n(1),
			stats = { { name = "Bases", pvpStatValue = n(0) } } }
	end }
function GetNumBattlefieldScores() return #team + 1 end
local sent
PlayerLocation = { CreateFromGUID = function(_, g) return { guid = g, IsValid = function() return true end } end }
C_ReportSystem = { CanReportPlayer = function() return true end }
ReportInfo = { CreateReportInfoFromType = function(_, t) return { type = t } end }
ReportFrame = { InitiateReport = function(_, info, name, location) sent = { info.type, name, location.guid } end }
local wire = {}
C_ChatInfo = { InChatMessagingLockdown = function() return locked end, RegisterAddonMessagePrefix = function() end,
	SendAddonMessage = function(_, message) wire[#wire + 1] = message end }
local typed = {}
ChatFrameUtil = { OpenChat = function(line) typed[#typed + 1] = line end }
local said, say = {}, print
function print(msg) said[#said + 1] = msg end

local ns = {}
stub.load(ns)
stub.fire("PLAYER_ENTERING_WORLD")
for _, p in ipairs(team) do if not p.from then present[#present + 1] = p end end
for _ = 1, 5 do ns.Sample() end
assert(ns.tracker.ticks == 0, "waiting time must not count")
gates = true
local live
local function liveVerdict(name)
	for _, p in ipairs(ns.LiveMatch().players) do if p.name == name then return p.verdict end end
end
for t = 3, 900, 3 do
	clock = t
	if t == 600 then for _, p in ipairs(team) do if p.from then present[#present + 1] = p end end end
	ns.Sample()
	for i, p in ipairs(present) do if p.casts and t % 45 == 0 then stub.fire("UNIT_SPELLCAST_SUCCEEDED", "raid" .. i) end end
	stub.fire("UNIT_SPELLCAST_SUCCEEDED", SECRET)
	if t == 180 then
		ns.ShowWindow("live")
		live = {}
		for _, p in ipairs(team) do live[p[1]] = liveVerdict(p[1]) end
		for name, verdict in pairs(live) do say("3:00", name, verdict) end
		-- report during the match
		for _, p in ipairs(ns.LiveMatch().players) do if p.name == "Statue" then ns.Report(p) end end
		stub.fire("REPORT_PLAYER_RESULT", 0, 14)
		assert(#wire == 0, "sharing waits for the end")
		assert(ns.CanTell())
		ns.TellTeam()
		ns.TellTeam()
		assert(#typed == 1 and not typed[1]:find("Statue"), "one line per report, no names")
	end
end
assert(live.Marked == "afk" and live.FarSleeper == "watch" and (live.Statue == "watch" or live.Statue == "suspect"), "suspects show up during the match")
assert(live.Fighter == "active" and live.Healer == "active" and live.Guard == "active" and live.FarGuard == "active")
local warnings = 0
for _, line in ipairs(said) do if line:find("Marked", 1, true) then warnings = warnings + 1 end end
assert(warnings == 1, "one warning per suspect, got " .. warnings)

complete = true
stub.fire("PVP_MATCH_COMPLETE", 1, 900)
for _ = 1, 3 do table.remove(stub.timers, 1)() end
assert(#PeonPatrolDB.history == 0, "locked values must wait")
locked = false
table.remove(stub.timers, 1)()

local match, by = assert(PeonPatrolDB.history[1]), {}
for _, p in ipairs(match.players) do
	by[p.name] = p
	say(("%-10s %-9s %3d  %s"):format(p.name, p.verdict, p.score, ns.Explain(p)))
end
for name, verdict in pairs({ Fighter = "active", Healer = "active", Marked = "afk", Statue = "afk", Guard = "defender", Late = "late", Offline = "offline" }) do
	assert(by[name].verdict == verdict, name .. " is " .. by[name].verdict)
end
assert(ns.IsSuspect(by.FarSleeper) and not ns.IsSuspect(by.FarGuard))
assert(ns.IsSuspect(by.OneHit), "one hit is no excuse")
assert(not ns.IsListed(by.Lowbie), "low level is not AFK")

assert(by.Statue.reported, "live reports survive the end of the match")
ns.Report(by.Marked)
assert(sent[1] == 14 and sent[2] == "Marked" and sent[3] == "G2")
stub.fire("REPORT_PLAYER_RESULT", 0, 14)
assert(by.Marked.reported and ns.TimesSeen(by.Marked) == 1)
assert(#wire == 0, "nothing is shared without consent")
ns.TellTeam()
assert(#typed == 2)

-- shared reports
PeonPatrolDB.share = true
ns.ShareReport(by.Marked)
assert(#wire == 1 and wire[1]:find("G2", 1, true))
local function receive(message, sender) stub.fire("CHAT_MSG_ADDON", "PeonPatrol", message, "INSTANCE_CHAT", sender) end
by.Statue.guid = "Player-1-0A"
receive("R1:111111:Player-1-0A", "Anna")
receive("R1:111111:Player-1-0A", "Anna")
receive("R1:222222:Player-1-0A", "Bert")
receive("garbage", "Carl")
receive(SECRET, SECRET)
assert(by.Statue.others == 2, "one voice per player")
local before = by.Statue.score
ns.Evaluate(match)
assert(by.Statue.score == before, "reports never change the score")

-- the game may hide speed as well: nothing may break, nobody gets blamed for it
complete, locked, hideSpeed = false, true, true
stub.fire("PLAYER_ENTERING_WORLD")
for t = 3, 240, 3 do clock = t ns.Sample() end
assert(liveVerdict("Statue") == "watch" and liveVerdict("Marked") == "afk")
complete, locked = true, false

-- click everything once
ns.scanned = true
for _, command in ipairs({ "", "", "test", "live", "scan", "auto", "threshold 50", "debug", "tutorial", "reset", "nonsense" }) do SlashCmdList.PEONPATROL(command) end
assert(#PeonPatrolDB.history == 1, "scan replaces the entry")
for round = 1, 2 do
	ns.ShowWindow(ns.TestMatch())
	for i = 1, #stub.frames do
		local f = stub.frames[i]
		for _, script in ipairs({ "OnEnter", "OnClick", "OnMouseWheel", "OnLeave", "OnDragStop" }) do
			if f.scripts[script] and not (script == "OnClick" and f.player == nil and round == 2) then f.scripts[script](f, -1) end
		end
	end
	for _, entry in ipairs(stub.menu or {}) do entry[2]() end
end
say("OK")
