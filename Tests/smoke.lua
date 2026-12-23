-- Plays one battleground from gates to report. Run from the addon folder: lua5.1 Tests/smoke.lua
local stub = dofile("Tests/stub.lua")
local SECRET = {}
function issecretvalue(v) return v == SECRET end

-- the team: what each player does at second t
local NODE = { 0.5, 0.5 }
local START = { 0.1, 0.1 }
local function wander(t) return 0.3 + 0.2 * math.sin(t / 20), 0.5 + 0.2 * math.cos(t / 27) end
local team = {
	{ "Fighter", dmg = 50000, hks = 30, act = function(t) local x, y = wander(t) return x, y, t % 60 < 30 end },
	{ "Cave", act = function() return START[1], START[2] end },
	{ "Guard", dmg = 900, hks = 2, act = function(t) return NODE[1] + (t % 30 < 3 and 0.002 or 0), NODE[2], t > 300 and t < 330 end },
	{ "Sleeper", act = function() return NODE[1] + 0.01, NODE[2] end },
	{ "FlagRoom", hks = 3, dmg = 1500, act = function(t) return START[1] + (t % 24 < 3 and 0.002 or 0), START[2] end },
	{ "Victim", dmg = 300, hks = 1, act = function(t) if t < 60 then return wander(t) end return 0.7, 0.7, t % 100 < 40 end },
	{ "Late", from = 600, act = wander },
	{ "Offline", off = 100, act = wander },
	{ "Caster", dmg = 100, casts = true, act = function() return 0.62, 0.2 end },
	{ "Healer", heal = 60000, hks = 28, act = wander },
}
local clock, gates, complete, locked = 0, false, false, true
local present = {}
local function who(unit) return unit == "player" and team[1] or present[tonumber(unit:match("%d+"))] end
local function id(p) for i, q in ipairs(team) do if p == q then return "G" .. i end end end
function IsInInstance() return true, "pvp" end
function GetInstanceInfo() return "Arathi Basin" end
function GetNumGroupMembers() return #present end
function UnitGUID(u) return id(who(u)) end
function GetUnitName(u) return who(u)[1] end
function UnitClass() return "Mage", "MAGE" end
function UnitIsConnected(u) local p = who(u) return not (p.off and clock > p.off) end
function UnitIsDeadOrGhost() return false end
function UnitIsAFK() return SECRET end
function UnitIsVisible() return true end
function PlayerIsPVPInactive() return false end
function UnitAffectingCombat(u) return select(3, who(u).act(clock)) or false end
C_Map.GetBestMapForUnit = function() return 1 end
C_Map.GetMapWorldSize = function() return 1500, 1000 end
C_Map.GetPlayerMapPosition = function(_, u)
	local x, y = START[1], START[2]
	if gates then x, y = who(u).act(clock) end
	return { GetXY = function() return x, y end }
end
C_AreaPoiInfo = { GetAreaPOIForMap = function() return { 7 } end,
	GetAreaPOIInfo = function() return { name = "Blacksmith", position = { GetXY = function() return NODE[1], NODE[2] end } } end }
C_PvP = { IsMatchComplete = function() return complete end, GetActiveMatchState = function() return gates and 3 or 2 end,
	GetActiveMatchDuration = function() return 900 end, GetActiveMatchWinner = function() return 1 end,
	GetScoreInfo = function(i)
		local p = team[i]
		local n = function(v) return locked and SECRET or v or 0 end
		if not p then return { guid = "E", name = "Enemy", classToken = "ROGUE", faction = 0, damageDone = n(0), healingDone = n(0), honorableKills = n(0), killingBlows = n(0), deaths = n(0), stats = {} } end
		return { guid = "G" .. i, name = p[1], classToken = "MAGE", faction = 1, damageDone = n(p.dmg), healingDone = n(p.heal), honorableKills = n(p.hks),
			killingBlows = n(0), deaths = n(1), stats = { { name = "Bases", pvpStatValue = n(0) } } }
	end }
function GetNumBattlefieldScores() return #team + 1 end
local sent
PlayerLocation = { CreateFromGUID = function(_, g) return { guid = g, IsValid = function() return true end } end }
C_ReportSystem = { CanReportPlayer = function() return true end }
ReportInfo = { CreateReportInfoFromType = function(_, t) return { type = t } end }
ReportFrame = { InitiateReport = function(_, info, name, location) sent = { info.type, name, location.guid } end }

local ns = {}
stub.load(ns)
stub.fire("PLAYER_ENTERING_WORLD")
for _, p in ipairs(team) do if not p.from then present[#present + 1] = p end end
for _ = 1, 5 do ns.Sample() end
assert(ns.tracker.ticks == 0 and ns.tracker.startX, "waiting time must not count")
gates = true
for t = 3, 900, 3 do
	clock = t
	if t == 600 then for _, p in ipairs(team) do if p.from then present[#present + 1] = p end end end
	ns.Sample()
	for i, p in ipairs(present) do if p.casts and t % 45 == 0 then stub.fire("UNIT_SPELLCAST_SUCCEEDED", "raid" .. i) end end
	stub.fire("UNIT_SPELLCAST_SUCCEEDED", SECRET)
	if t == 300 then ns.ShowWindow("live") end
end
complete = true
stub.fire("PVP_MATCH_COMPLETE", 1, 900)
for _ = 1, 3 do table.remove(stub.timers, 1)() end
assert(#PeonPatrolDB.history == 0, "locked values must wait")
locked = false
table.remove(stub.timers, 1)()

local match, by = assert(PeonPatrolDB.history[1]), {}
for _, p in ipairs(match.players) do
	by[p.name] = p
	print(("%-9s %-9s %3d  %s"):format(p.name, p.verdict, p.score, ns.Explain(p)))
end
for name, verdict in pairs({ Fighter = "active", Healer = "active", Cave = "afk", Sleeper = "afk", Victim = "afk", Guard = "defender",
	Late = "late", Offline = "offline" }) do
	assert(by[name].verdict == verdict, name .. " is " .. by[name].verdict)
end
assert(not ns.IsSuspect(by.FlagRoom) and not ns.IsSuspect(by.Caster), "alert players are no suspects")
local x, y = ns.DecodePosition(by.Sleeper.track.path, 5)
assert(math.abs(x - 0.51) < 0.001 and math.abs(y - 0.5) < 0.001, "position survives storage")

ns.Report(by.Cave)
assert(sent[1] == 14 and sent[2] == "Cave" and sent[3] == "G2")
stub.fire("REPORT_PLAYER_RESULT", 0, 14)
assert(by.Cave.reported and ns.TimesSeen(by.Cave) == 1)
ns.ToggleTrust(by.Cave)
assert(not ns.IsSuspect(by.Cave))
ns.ToggleTrust(by.Cave)

-- click everything once
for _, command in ipairs({ "", "", "test", "live", "scan", "auto", "threshold 50", "reset", "nonsense" }) do SlashCmdList.PEONPATROL(command) end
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
print("OK")
