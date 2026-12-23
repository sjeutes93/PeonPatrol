-- Made-up match for /bgcheck test. It runs through the same scoring as a real one.
local _, ns = ...
local L, CFG = ns.L, ns.CONFIG

local POIS = {
	{ name = L["Stables"], x = 0.30, y = 0.33 }, { name = L["Blacksmith"], x = 0.50, y = 0.52 },
	{ name = L["Farm"], x = 0.70, y = 0.74 }, { name = L["Gold Mine"], x = 0.74, y = 0.30 },
	{ name = L["Lumber Mill"], x = 0.26, y = 0.72 },
}
local START = { 0.12, 0.14 }
local TICKS = 300

-- a script is a list of { state, samples, x, y }
local function play(script, options)
	local p = {
		first = 1, states = {}, xs = {}, ys = {}, alive = 0, twitches = 0, casts = options.casts or 0, guard = {},
		longestGap = options.gap or 9, longestGuardGap = options.guardGap or 0, unmoved = 0, hasPosition = true,
		afk = options.afk or 0, inactive = options.inactive or 0, noReaction = options.noReaction or 0, maxDist = options.dist or 700,
	}
	local fromX, fromY = START[1], START[2]
	for _, part in ipairs(script) do
		local state, samples, x, y = part[1], part[2], part[3] or fromX, part[4] or fromY
		for i = 1, samples do
			local n = #p.states + 1
			local f = state == "M" and i / samples or 1
			local wobble = state == "F" and 0.012 or 0
			p.states[n] = state
			p.xs[n] = fromX + (x - fromX) * f + math.sin(n * 1.7) * wobble
			p.ys[n] = fromY + (y - fromY) * f + math.cos(n * 2.3) * wobble
			if state ~= "D" and state ~= "O" then p.alive = p.alive + 1 end
			if state == "G" or state == "S" or state == "I" then p.unmoved = p.unmoved + 1 end
		end
		if state == "G" then p.guard[part[5]] = (p.guard[part[5]] or 0) + samples end
		fromX, fromY = x, y
	end
	p.twitches = math.floor(p.unmoved * (options.alert or 0))
	return p
end

function ns.TestMatch()
	local s, b, f, g, m = POIS[1], POIS[2], POIS[3], POIS[4], POIS[5]
	local players = {}
	local function add(name, class, ally, damage, healing, kbs, hks, deaths, assaulted, defended, track)
		players[#players + 1] = {
			name = name, class = class, ally = ally, faction = ally and 1 or 0,
			damage = damage, healing = healing, kbs = kbs, hks = hks, deaths = deaths, objectives = assaulted + defended,
			stats = { { name = L["Bases assaulted"], value = assaulted }, { name = L["Bases defended"], value = defended } },
			track = track and ns.Summarize(track, true) or nil,
		}
	end
	local function brawler(a, c, d)
		return play({ { "M", 25, a.x, a.y }, { "F", 40 }, { "D", 8 }, { "M", 20, c.x, c.y }, { "F", 55 }, { "G", 12, c.x, c.y, c.name },
			{ "M", 25, d.x, d.y }, { "F", 50 }, { "D", 9 }, { "M", 26, a.x, a.y }, { "F", 30 } }, { alert = 0.6, casts = 80 })
	end
	add("Grumbald", "WARRIOR", true, 48210, 0, 9, 41, 5, 2, 1, brawler(b, m, f))
	add("Lightmilla", "PRIEST", true, 2140, 52300, 0, 38, 4, 0, 1, brawler(m, b, s))
	add("Frostina", "MAGE", true, 61450, 0, 12, 44, 6, 1, 0, brawler(g, b, f))
	add("Totemgard", "SHAMAN", true, 33900, 11800, 6, 36, 5, 1, 1, brawler(b, g, m))
	add("Snorebert", "ROGUE", true, 0, 0, 0, 0, 0, 0, 0,
		play({ { "S", 300 } }, { gap = 900, dist = 9, afk = 210, inactive = 90 }))
	add("Napstalker", "HUNTER", true, 870, 0, 0, 3, 3, 0, 0,
		play({ { "M", 30, s.x, s.y }, { "G", 105, s.x, s.y, s.name }, { "D", 10 }, { "M", 8, s.x + 0.12, s.y - 0.12 }, { "I", 147 } },
			{ gap = 432, guardGap = 294, noReaction = 21, alert = 0.02 }))
	add("Guardolin", "PALADIN", true, 3050, 1240, 0, 5, 1, 0, 0,
		play({ { "M", 30, f.x, f.y }, { "G", 90, f.x, f.y, f.name }, { "F", 12 }, { "G", 120, f.x, f.y, f.name }, { "F", 10 }, { "G", 38, f.x, f.y, f.name } },
			{ gap = 45, guardGap = 45, alert = 0.4, casts = 26 }))
	add("Idlemar", "WARLOCK", true, 7900, 0, 1, 9, 4, 0, 0,
		play({ { "M", 30, g.x, g.y }, { "F", 20 }, { "D", 10 }, { "I", 95, 0.56, 0.14 }, { "M", 25, m.x, m.y }, { "F", 15 }, { "I", 105 } },
			{ gap = 190, alert = 0.05, casts = 9 }))
	add("Latecomer", "DRUID", true, 1900, 0, 0, 2, 0, 0, 0, play({ { "M", 30, s.x, s.y }, { "F", 25 } }, { alert = 0.5 }))
	add("Dozgar", "WARRIOR", false, 0, 0, 0, 0, 0, 0, 0)
	add("Hexbeth", "SHAMAN", false, 29800, 21000, 5, 33, 7, 1, 1)
	add("Foemar", "MAGE", false, 57200, 0, 11, 37, 6, 1, 0)
	add("Backstabbo", "ROGUE", false, 41000, 0, 14, 35, 5, 3, 0)
	local match = {
		map = L["Arathi Basin (test)"], time = date("%d.%m. %H:%M"), duration = TICKS * CFG.sampleInterval, won = true,
		ticks = TICKS, players = players, pois = POIS, startX = START[1], startY = START[2], test = true,
	}
	ns.Evaluate(match)
	return match
end
