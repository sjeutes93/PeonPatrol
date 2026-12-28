-- Turns a match into verdicts
local _, ns = ...
local L, CFG = ns.L, ns.CONFIG

local function median(list)
	if #list == 0 then return 0 end
	table.sort(list)
	local mid = math.floor(#list / 2)
	if #list % 2 == 1 then return list[mid + 1] end
	return (list[mid] + list[mid + 1]) / 2
end

function ns.Clock(seconds)
	return ("%d:%02d"):format(math.floor(seconds / 60), seconds % 60)
end

-- One hit is enough to not have zero damage, so everything is measured against
-- what the others did. Teammates who joined later are compared for their time.
local function scoreScoreboard(p, medOutput, medKills, presence, add)
	if medOutput > 0 then
		local share = p.output / (medOutput * presence)
		p.share = share
		if p.output == 0 then
			add(50, L["No damage and no healing"])
		elseif share < 0.03 then
			add(50, L["Under %d%% of the usual output"]:format(3))
		elseif share < 0.08 then
			add(45, L["Under %d%% of the usual output"]:format(8))
		elseif share < 0.15 then
			add(30, L["Under %d%% of the usual output"]:format(15))
		elseif share < 0.30 then
			add(15, L["Under %d%% of the usual output"]:format(30))
		end
		p.lowOutput = share < 0.30
	end
	if medKills > 0 then
		local share = p.hks / (medKills * presence)
		if p.hks == 0 then
			add(20, L["No honorable kills"])
		elseif share < 0.10 then
			add(15, L["Hardly any honorable kills"])
		elseif share < 0.25 then
			add(8, L["Few honorable kills"])
		end
	end
	if p.deaths == 0 and p.share and p.share < 0.15 then add(5, L["Never died"]) end
	if p.objectives > 0 then add(-30, L["Played objectives (bases, flags and so on)"]) end
end

local function scoreTracking(p, t, live, add)
	local c, seconds = t.count, t.inactive * CFG.sampleInterval
	-- live there is nothing else to go by, so the strong signs weigh more
	if t.inactive > 0 then
		local strong = t.inactive / t.alive > 0.1 or seconds >= 30
		add(live and (strong and 85 or 65) or strong and 40 or 20, L["Marked inactive by the game for %s"]:format(ns.Clock(seconds)))
	end
	if t.afk / t.alive > 0.1 then add(live and 65 or 30, L["Was flagged <AFK>"]) end

	-- a quiet base looks like this too, so on its own it is never enough
	local idle = t.longestIdle
	if idle >= 60 then
		local points = idle >= 300 and 30 or idle >= 180 and 20 or 10
		add(live and points + 20 or points, L["Stood still in plain sight for %s"]:format(ns.Clock(idle)))
	end

	-- being hit also counts as combat, so it only helps those who did something
	local fights = c.F / t.alive
	local didSomething = live or not p.share or p.share >= 0.03
	if didSomething and fights >= 0.04 then
		add(fights >= 0.15 and -25 or -10, L["Seen fighting for %s"]:format(ns.Clock(c.F * CFG.sampleInterval)))
	end
	if didSomething and t.casts >= 5 then add(-5, L["Seen casting %d times"]:format(t.casts)) end
	if t.longestQuiet >= 300 and not live then
		add(t.longestQuiet >= 480 and 15 or 10, L["No activity seen for %s"]:format(ns.Clock(t.longestQuiet)))
	end
	p.alert = didSomething and (fights >= 0.04 or t.casts >= 5)
end

-- match: players, duration, ticks, live (no readable scoreboard yet)
function ns.Evaluate(match)
	local outputs, kills = {}, {}
	if not match.live then
		for _, p in ipairs(match.players) do
			p.output = p.damage + p.healing
			if p.output > 0 then outputs[#outputs + 1] = p.output end
			if p.hks > 0 then kills[#kills + 1] = p.hks end
		end
	end
	local medOutput, medKills = median(outputs), median(kills)
	match.topDamage, match.topHealing = 1, 1

	for _, p in ipairs(match.players) do
		local score, reasons, t = 0, {}, p.track
		local function add(points, text)
			score = score + points
			reasons[#reasons + 1] = { points = points, text = text }
		end
		p.alert, p.lowOutput, p.share = nil, nil, nil
		local tracked = t and t.alive >= CFG.minSamples

		if not match.live then
			match.topDamage = math.max(match.topDamage, p.damage)
			match.topHealing = math.max(match.topHealing, p.healing)
			local presence = tracked and match.ticks > 0 and math.max(0.25, math.min(1, t.seen / match.ticks)) or 1
			scoreScoreboard(p, medOutput, medKills, presence, add)
		end
		if tracked then scoreTracking(p, t, match.live, add) end

		-- nobody can tell when an enemy joined, so they are never called AFK for sure
		p.score = math.max(0, math.min(not match.live and not p.ally and 79 or 100, score))
		p.reasons = reasons
		local offline = t and t.seen > 0 and t.count.O / t.seen > 0.3
		local late = t and match.ticks >= CFG.minSamples * 2 and t.seen / match.ticks < CFG.lateJoinRatio
		local short = not match.live and match.duration > 0 and match.duration < CFG.minMatchSeconds
		if offline or short or (late and not match.live) then p.score = 0 end

		if offline then
			p.verdict = "offline"
		elseif late and not match.live then
			p.verdict = "late"
		elseif short or (match.live and not tracked) then
			p.verdict = "nodata"
		elseif p.score >= 80 then
			p.verdict = "afk"
		elseif p.score >= PeonPatrolDB.threshold then
			p.verdict = "suspect"
		elseif match.live and t.quiet >= CFG.watchSeconds then
			p.verdict = "watch"
		elseif p.lowOutput and p.alert and t.place then
			p.verdict = "defender"
		elseif p.score >= 30 then
			p.verdict = "unsure"
		else
			p.verdict = "active"
		end
	end
end

ns.VERDICTS = {
	afk      = { L["AFK"],          0.86, 0.27, 0.23 },
	suspect  = { L["Suspicious"],   0.93, 0.53, 0.18 },
	watch    = { L["Take a look"],  0.86, 0.74, 0.30 },
	unsure   = { L["Unclear"],      0.86, 0.74, 0.30 },
	defender = { L["Defender"],     0.33, 0.60, 0.88 },
	active   = { L["Active"],       0.38, 0.72, 0.45 },
	late     = { L["Joined late"],  0.55, 0.57, 0.60 },
	offline  = { L["Disconnected"], 0.55, 0.57, 0.60 },
	nodata   = { L["No data"],      0.55, 0.57, 0.60 },
}

function ns.IsSuspect(p)
	return not p.isPlayer and (p.verdict == "afk" or p.verdict == "suspect")
end

-- The suspects tab also holds close calls, and during a match everybody
-- nobody has seen doing anything
function ns.IsListed(p)
	return ns.IsSuspect(p) or (not p.isPlayer and (p.verdict == "watch" or p.verdict == "unsure" and p.score >= 40))
end

-- One plain sentence for the detail panel
function ns.Explain(p, live)
	local v, t = p.verdict, p.track
	if v == "late" then return L["Joined too late to be judged."] end
	if v == "offline" then return L["Lost connection for a good part of the match."] end
	if v == "nodata" then return L["Not enough data yet."] end
	if v == "watch" then return L["No activity seen for %s. Check damage and map."]:format(ns.Clock(t.quiet)) end
	if v == "defender" then return L["Little damage, but alert at %s. Looks like a defender."]:format(t.place) end
	if v == "active" then return live and L["Has been seen doing something."] or L["Took part in the match."] end
	if v == "unsure" then
		return p.alert and L["Little output, but seen in action. May have been defending."] or L["Not enough evidence. Better not report."]
	end
	if t and t.inactive > 0 then return L["The game itself marks this player as inactive."] end
	if t and t.longestIdle >= 120 then return L["Stood around for %s without doing anything."]:format(ns.Clock(t.longestIdle)) end
	if t and t.afk > 0 then return L["Was flagged <AFK>"] .. "." end
	if t and p.alert then return L["Contributed little. Look at the reasons before you report."] end
	return p.output == 0 and L["Did nothing that shows on the scoreboard."] or L["Did next to nothing compared to everybody else."]
end
