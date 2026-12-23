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

-- Standing still is fine as long as there are signs of life in between
local function isAttentive(t)
	return t.longestGap < 120 and t.unmoved > 0 and t.twitches / t.unmoved >= 0.05
end

local function scoreMovement(p, t, add)
	local c, alive = t.count, t.alive
	local idle = (c.S + c.I) / alive
	local guarding = c.G / alive
	local attentive = isAttentive(t)
	p.idlePct = math.floor(idle * 100 + 0.5)

	if t.inactive > 0 then
		add(t.inactive / alive > 0.1 and 40 or 15, L["The game marked them as inactive"])
	end
	if t.afk / alive > 0.1 then add(30, L["Was flagged <AFK>"]) end

	if t.longestGap >= 600 then
		add(55, L["No sign of life for %s"]:format(ns.Clock(t.longestGap)))
	elseif t.longestGap >= 300 then
		add(35, L["No sign of life for %s"]:format(ns.Clock(t.longestGap)))
	elseif t.longestGap >= 180 then
		add(20, L["No sign of life for %s"]:format(ns.Clock(t.longestGap)))
	elseif t.longestGap >= 120 then
		add(10, L["No sign of life for %s"]:format(ns.Clock(t.longestGap)))
	end
	if t.noReaction >= 15 then
		add(15, L["Attacked for %s without reacting"]:format(ns.Clock(t.noReaction)))
	end

	if t.maxDist and t.maxDist < CFG.baseYards then
		add(attentive and 10 or 25, L["Never left the starting area"])
	end
	if idle > 0.8 then
		add(25, L["Idle %d%% of the time"]:format(p.idlePct))
	elseif idle > 0.6 then
		add(12, L["Idle %d%% of the time"]:format(p.idlePct))
	end

	if guarding >= 0.2 and t.guardName then
		local held = ns.Clock(t.guardSeconds)
		if t.longestGuardGap < 120 then
			p.defender = true
			add(-35, L["Guarded %s for %s and stayed alert"]:format(t.guardName, held))
		else
			add(0, L["Stood at %s for %s, but without any reaction"]:format(t.guardName, held))
		end
	elseif attentive and idle > 0.5 then
		p.defender = true
		add(-30, L["Stood still, but kept shifting or casting"])
	end

	if (c.M + c.F) / alive > 0.5 then add(-20, L["Moved around a lot"]) end
	if c.F / alive > 0.15 then add(-15, L["Fought regularly"]) end
end

-- match: players, duration, ticks, live (no scoreboard yet)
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
		p.defender, p.late, p.offline, p.idlePct = nil, nil, nil, nil
		local tracked = t and t.hasPosition and t.alive >= CFG.minSamples

		if not match.live then
			match.topDamage = math.max(match.topDamage, p.damage)
			match.topHealing = math.max(match.topHealing, p.healing)
			-- the scoreboard weighs more when it is all there is
			if medOutput > 0 then
				local share = p.output / medOutput
				if p.output == 0 then
					add(tracked and 30 or 50, L["No damage and no healing"])
				elseif share < 0.10 then
					add(tracked and 25 or 40, L["Under 10% of the usual output"])
				elseif share < 0.25 then
					add(tracked and 12 or 20, L["Under 25% of the usual output"])
				end
			end
			if medKills > 0 then
				if p.hks == 0 then
					add(tracked and 10 or 15, L["No honorable kills"])
				elseif p.hks / medKills < 0.15 then
					add(tracked and 5 or 10, L["Hardly any honorable kills"])
				end
			end
			if p.objectives > 0 then
				add(-30, L["Played objectives (bases, flags and so on)"])
			end
		end

		if tracked then scoreMovement(p, t, add) end

		if t and t.seen > 0 and t.count.O / t.seen > 0.3 then p.offline = true end
		if t and match.ticks >= CFG.minSamples and t.seen / match.ticks < CFG.lateJoinRatio then p.late = true end
		local short = not match.live and match.duration > 0 and match.duration < CFG.minMatchSeconds

		p.score = math.max(0, math.min(100, score))
		p.reasons = reasons
		p.confidence = tracked and (t.seen / math.max(1, match.ticks) > 0.8 and 3 or 2) or 1
		if p.late or p.offline or short then p.score = 0 end

		if p.late then
			p.verdict = "late"
		elseif p.offline then
			p.verdict = "offline"
		elseif short or (match.live and not tracked) then
			p.verdict = "nodata"
		elseif p.score >= 80 then
			p.verdict = "afk"
		elseif p.score >= PeonPatrolDB.threshold then
			p.verdict = "suspect"
		elseif p.defender then
			p.verdict = "defender"
		elseif p.score >= 35 then
			p.verdict = "unsure"
		else
			p.verdict = "active"
		end
	end
end

ns.VERDICTS = {
	afk      = { L["AFK"],          0.86, 0.27, 0.23 },
	suspect  = { L["Suspicious"],   0.93, 0.53, 0.18 },
	unsure   = { L["Unclear"],      0.86, 0.74, 0.30 },
	defender = { L["Defender"],     0.33, 0.60, 0.88 },
	active   = { L["Active"],       0.38, 0.72, 0.45 },
	late     = { L["Joined late"],  0.55, 0.57, 0.60 },
	offline  = { L["Disconnected"], 0.55, 0.57, 0.60 },
	nodata   = { L["No data"],      0.55, 0.57, 0.60 },
	trusted  = { L["Trusted"],      0.55, 0.57, 0.60 },
}

function ns.VerdictOf(p)
	if p.guid and PeonPatrolDB.trusted[p.guid] then return "trusted" end
	return p.verdict
end

function ns.IsSuspect(p)
	local v = ns.VerdictOf(p)
	return not p.isPlayer and (v == "afk" or v == "suspect")
end

-- One plain sentence for the detail panel
function ns.Explain(p)
	local v, t = ns.VerdictOf(p), p.track
	if v == "trusted" then return L["You marked this player as fine."] end
	if v == "late" then return L["Joined too late to be judged."] end
	if v == "offline" then return L["Lost connection for a good part of the match."] end
	if v == "nodata" then return L["Not enough data yet."] end
	if v == "defender" then
		if t.guardName and t.count.G / t.alive >= 0.2 then
			return L["Held %s and stayed alert. Looks like a defender."]:format(t.guardName)
		end
		return L["Stood still but stayed alert. Probably guarding something."]
	end
	if v == "active" then return L["Took part in the match."] end
	if p.confidence == 1 then return L["Judged by the scoreboard alone, so be careful."] end
	if t.longestGap >= 180 then
		if t.guardName and t.longestGuardGap >= 180 then
			return L["Stood at %s, but did nothing for %s. Defenders move."]:format(t.guardName, ns.Clock(t.longestGuardGap))
		end
		return L["Did nothing at all for %s in a row."]:format(ns.Clock(t.longestGap))
	end
	return L["Contributed little. Look at the reasons before you report."]
end
