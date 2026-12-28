-- Made-up match for /bgcheck test. It runs through the same scoring as a real one.
local _, ns = ...
local L, CFG = ns.L, ns.CONFIG
local TICKS = 300

-- a script is a list of state letters and how many samples they last
local function play(script, options)
	local states = {}
	for state, samples in script:gmatch("(%a)(%d+)") do
		for _ = 1, tonumber(samples) do states[#states + 1] = state end
	end
	local p = {
		states = states, alive = 0, casts = options.casts or 0, quiet = 0,
		longestQuiet = options.quiet or 60, longestIdle = options.idle or 0,
		afk = options.afk or 0, inactive = 0, deaths = 0, places = {},
	}
	for _, s in ipairs(states) do
		if s ~= "D" and s ~= "O" then p.alive = p.alive + 1 end
		if s == "A" then p.inactive = p.inactive + 1 end
	end
	if options.place then p.places[options.place] = 9 end
	local track = ns.Summarize(p)
	track.first = TICKS - #states + 1
	return track
end

function ns.TestMatch()
	local players = {}
	local function add(name, class, ally, damage, healing, kbs, hks, deaths, assaulted, defended, track)
		players[#players + 1] = {
			name = name, class = class, ally = ally, faction = ally and 1 or 0,
			damage = damage, healing = healing, kbs = kbs, hks = hks, deaths = deaths, objectives = assaulted + defended,
			stats = { { name = L["Bases assaulted"], value = assaulted }, { name = L["Bases defended"], value = defended } },
			track = track,
		}
	end
	add("Grumbald", "WARRIOR", true, 48210, 0, 9, 41, 5, 2, 1, play("U20M10F35D8U15F40M12U20F45D9U26M10F50", { casts = 80 }))
	add("Lightmilla", "PRIEST", true, 2140, 52300, 0, 38, 4, 0, 1, play("M25F50D8M12F40U30F35I6M14F30D10U15F25", { casts = 140, idle = 18 }))
	add("Frostina", "MAGE", true, 61450, 0, 12, 44, 6, 1, 0, play("U25F40D8U20M10F55U22F45D9U18F48", { casts = 95 }))
	add("Totemgard", "SHAMAN", true, 33900, 11800, 6, 36, 5, 1, 1, play("M20F30U25F45D9U21M10F40U30F35D8U27", { casts = 70 }))
	add("Snorebert", "ROGUE", true, 0, 0, 0, 0, 0, 0, 0, play("I20U45A60U40A135", { quiet = 900, idle = 60, afk = 90 }))
	add("Napstalker", "HUNTER", true, 870, 0, 0, 3, 3, 0, 0, play("M12U40F2D10U30I70U136", { quiet = 420, idle = 210 }))
	add("Guardolin", "PALADIN", true, 3050, 1240, 0, 5, 1, 0, 0, play("U30M8I20M6F12I24M5U80F16D8U40M8I18F10U15", { casts = 26, idle = 72, place = L["Stables"] }))
	add("Idlemar", "WARLOCK", true, 9900, 0, 1, 9, 4, 0, 0, play("U40F12D10U88M8U30F9D9U94", { casts = 4, quiet = 260 }))
	add("Latecomer", "DRUID", true, 1900, 0, 0, 2, 0, 0, 0, play("U25M10F20", { casts = 6 }))
	add("Dozgar", "WARRIOR", false, 0, 0, 0, 0, 0, 0, 0)
	add("Hexbeth", "SHAMAN", false, 29800, 21000, 5, 33, 7, 1, 1)
	add("Foemar", "MAGE", false, 57200, 0, 11, 37, 6, 1, 0)
	add("Backstabbo", "ROGUE", false, 41000, 0, 14, 35, 5, 3, 0)
	for _, p in ipairs(players) do
		if p.name == "Snorebert" then p.others = 2 end
	end
	local match = {
		map = L["Arathi Basin (test)"], time = date("%d.%m. %H:%M"), duration = TICKS * CFG.sampleInterval, won = true,
		ticks = TICKS, players = players, test = true,
	}
	ns.Evaluate(match)
	return match
end
