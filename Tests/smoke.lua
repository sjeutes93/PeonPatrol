-- Plays one simulated battleground against stubbed game functions.
-- Run from the addon folder: lua5.1 Tests/smoke.lua
local frames={}
local function F(k,n,p,t) local f={s={},ev={},shown=true,tpl=t}
 return setmetatable(f,{__index=function(_,m)
  if m=="SetScript" then return function(s,e,h) s.s[e]=h end end
  if m=="RegisterEvent" then return function(s,e) s.ev[e]=1 end end
  if m=="Show" then return function(s) s.shown=true end end
  if m=="Hide" then return function(s) s.shown=false end end
  if m=="SetShown" then return function(s,v) s.shown=v end end
  if m=="IsShown" then return function(s) return s.shown end end
  if m=="SetText" then return function(s,v) s.text=v end end
  if m=="GetChecked" then return function() return true end end
  if m=="CreateFontString" or m=="CreateTexture" then return function() return F() end end
  if m:match("^[A-Z]") then return function() end end end}) end
function CreateFrame(...) local f=F(...) frames[#frames+1]=f return f end
UIParent=F() GameTooltip=F() UISpecialFrames={} tinsert=table.insert date=os.date RAID_CLASS_COLORS={} SlashCmdList={}
SECRET={} local secret=true
function issecretvalue(v) return v==SECRET end
local q={} C_Timer={After=function(_,f) q[#q+1]=f end,NewTicker=function() return {Cancel=function() end} end}
local complete,state=false,2
Enum={PvPMatchState={Engaged=3},ReportType={PvPScoreboard=14},SendReportResult={Success=0}}
function IsInInstance() return true,"pvp" end
function GetInstanceInfo() return "Alteractal" end
function GetNumGroupMembers() return 4 end
function UnitGUID(u) return u=="player" and "G1" or "G"..u:match("%d+") end
function UnitIsConnected() return true end function UnitIsDeadOrGhost() return false end function UnitIsAFK() return SECRET end
local tick=0
C_Map={GetBestMapForUnit=function() return 1 end,GetMapWorldSize=function() return 1000,1000 end,
 GetPlayerMapPosition=function(_,u) local x=.5 if u~="raid2" then x=.1+(tick%50)*.015 end return {GetXY=function() return x,.5 end} end}
local function row(i,d,h,hk,o,f) return {guid="G"..i,name="S"..i,classToken="MAGE",faction=f or 1,damageDone=d,healingDone=h,honorableKills=hk,killingBlows=0,deaths=1,stats={{name="Tuerme",pvpStatValue=o}}} end
local R={row(1,5000,0,20,0),row(2,0,0,0,0),row(3,0,9000,22,0),row(4,100,0,3,2),row(5,7000,0,9,0,0),row(6,0,0,0,0,0)}
function GetNumBattlefieldScores() return #R end
C_PvP={IsMatchComplete=function() return complete end,GetActiveMatchState=function() return state end,GetActiveMatchDuration=function() return 900 end,
 GetScoreInfo=function(i) if secret then local r=row(i,SECRET,SECRET,SECRET,SECRET) return r end return R[i] end}
local rep PlayerLocation={CreateFromGUID=function(_,g) return {g=g,IsValid=function() return true end} end}
C_ReportSystem={CanReportPlayer=function() return true end}
ReportInfo={CreateReportInfoFromType=function(_,t) return {t=t} end} ReportFrame={InitiateReport=function(_,i,n,l) rep={i.t,n,l.g} end}
function GetLocale() return arg[1] or 'enUS' end
local ns={} for _,f in ipairs{"Locale.lua","Core.lua","UI.lua"} do assert(loadfile(f))("PeonPatrol",ns) end
local ev for _,f in ipairs(frames) do if f.s.OnEvent then ev=f.s.OnEvent end end
ev(nil,"ADDON_LOADED","PeonPatrol") ev(nil,"PLAYER_ENTERING_WORLD")
ns.Sample() assert(ns.tracker.ticks==0,"prep must not count") state=3
for i=1,60 do tick=i ns.Sample() end
complete=true ev(nil,"PVP_MATCH_COMPLETE",1,900)
for i=1,3 do table.remove(q,1)() end assert(not PeonPatrolDB.last,"secret must wait")
secret=false table.remove(q,1)() local r=assert(PeonPatrolDB.last)
local by={} for _,p in ipairs(r.players) do by[p.name]=p print(p.name,p.score,p.ally,p.stillPct) end
assert(by.S2.score==100 and by.S1.score==0 and by.S3.score==0 and by.S4.score<60 and by.S6.score==65 and not by.S6.ally)
assert(ns.CountSuspects(r)==1)
ns.Report(by.S2) assert(rep[1]==14 and rep[2]=="S2" and rep[3]=="G2") ev(nil,"REPORT_PLAYER_RESULT",0,14) assert(by.S2.reported)
PeonPatrolDB.showAll=true PeonPatrolDB.showEnemies=true ns.RefreshWindow()
for _,f in ipairs(frames) do if f.s.OnEnter then f.s.OnEnter(f) end end
for _,c in ipairs{"","","test","scan","auto","threshold 50","x"} do SlashCmdList.PEONPATROL(c) end
for _,p in ipairs(ns.TestResult().players) do print(p.name,p.score,p.late) end print"OK"
