-- The window: list on the left, one player in detail on the right
local _, ns = ...
local L = ns.L

local WIDTH, HEIGHT, DETAIL = 960, 560, 300
local HEADER, TOOLBAR, FOOTER, ROW = 36, 34, 26, 32
local LIST = WIDTH - DETAIL
local VISIBLE = math.floor((HEIGHT - HEADER - TOOLBAR - FOOTER - 22) / ROW)
local BINS, STRIP = 50, 150

local C = {
	bg = { 0.075, 0.08, 0.09, 0.97 }, panel = { 0.105, 0.112, 0.125, 1 }, bar = { 0.05, 0.054, 0.06, 1 },
	line = { 0.19, 0.2, 0.22, 1 }, hover = { 1, 1, 1, 0.05 }, select = { 0.867, 0.604, 0.169, 0.14 },
	text = { 0.9, 0.9, 0.88 }, dim = { 0.56, 0.58, 0.61 }, accent = { 0.867, 0.604, 0.169 },
}
local STATES = {
	{ "F", L["Fighting"],       0.90, 0.68, 0.24 },
	{ "M", L["Moving"],         0.36, 0.67, 0.43 },
	{ "I", L["Standing still"], 0.62, 0.36, 0.30 },
	{ "A", L["Inactive"],       0.88, 0.22, 0.20 },
	{ "U", L["Out of sight"],   0.21, 0.23, 0.27 },
	{ "D", L["Dead"],           0.40, 0.41, 0.45 },
	{ "O", L["Offline"],        0.12, 0.13, 0.15 },
}
local STATE = {}
for _, s in ipairs(STATES) do STATE[s[1]] = s end

local COLUMNS = { -- key, title, x, width, alignment
	{ "name", L["Player"], 10, 134, "LEFT" },
	{ "score", L["Verdict"], 150, 86, "LEFT" },
	{ "track", L["Course of the match"], 244, STRIP, "LEFT" },
	{ "damage", L["Damage"], 398, 60, "RIGHT" },
	{ "healing", L["Healing"], 460, 60, "RIGHT" },
	{ "hks", L["HKs"], 522, 34, "RIGHT" },
	{ "objectives", L["Obj."], 558, 40, "RIGHT" },
	{ "reports", L["Rep."], 600, 42, "RIGHT" },
}

local window, detail, options, rows = nil, nil, nil, {}
local current, selected, list = nil, nil, {}
local tab, offset = "suspects", 0
local sortKey, sortDown = "score", true

---------------------------------------------------------------------------
-- Building blocks
---------------------------------------------------------------------------
local function fill(parent, color, layer)
	local tex = parent:CreateTexture(nil, layer or "BACKGROUND")
	tex:SetColorTexture(color[1], color[2], color[3], color[4] or 1)
	return tex
end

local function border(frame, color)
	color = color or C.line
	local top, bottom = fill(frame, color, "BORDER"), fill(frame, color, "BORDER")
	local left, right = fill(frame, color, "BORDER"), fill(frame, color, "BORDER")
	top:SetPoint("TOPLEFT") top:SetPoint("TOPRIGHT") top:SetHeight(1)
	bottom:SetPoint("BOTTOMLEFT") bottom:SetPoint("BOTTOMRIGHT") bottom:SetHeight(1)
	left:SetPoint("TOPLEFT") left:SetPoint("BOTTOMLEFT") left:SetWidth(1)
	right:SetPoint("TOPRIGHT") right:SetPoint("BOTTOMRIGHT") right:SetWidth(1)
	return { top, bottom, left, right }
end

local function text(parent, size, color, align)
	local fs = parent:CreateFontString(nil, "OVERLAY")
	fs:SetFont(STANDARD_TEXT_FONT, size, "")
	fs:SetShadowOffset(1, -1)
	fs:SetShadowColor(0, 0, 0, 0.8)
	color = color or C.text
	fs:SetTextColor(color[1], color[2], color[3])
	fs:SetJustifyH(align or "LEFT")
	return fs
end

local function tooltip(owner, title, body)
	owner:HookScript("OnEnter", function(self)
		GameTooltip:SetOwner(self, "ANCHOR_TOP")
		GameTooltip:AddLine(title, 1, 1, 1)
		if body then GameTooltip:AddLine(body, 0.7, 0.7, 0.7, true) end
		GameTooltip:Show()
	end)
	owner:HookScript("OnLeave", function() GameTooltip:Hide() end)
end

local function button(parent, label, width, height, onClick, primary)
	local b = CreateFrame("Button", nil, parent)
	b:SetSize(width, height)
	b.bg = fill(b, primary and { 0.62, 0.2, 0.15, 1 } or { 0.16, 0.17, 0.19, 1 })
	b.bg:SetAllPoints()
	border(b, primary and { 0.78, 0.3, 0.22, 1 } or C.line)
	b.label = text(b, 12, C.text, "CENTER")
	b.label:SetPoint("CENTER")
	b.label:SetText(label)
	local glow = fill(b, { 1, 1, 1, 0.08 }, "HIGHLIGHT")
	glow:SetAllPoints()
	b:SetScript("OnClick", onClick)
	function b:SetActive(active)
		self:SetEnabled(active)
		self:SetAlpha(active and 1 or 0.4)
	end
	return b
end

local function iconButton(parent, glyph, onClick)
	local b = CreateFrame("Button", nil, parent)
	b:SetSize(26, 26)
	b.label = text(b, 16, C.dim, "CENTER")
	b.label:SetPoint("CENTER")
	b.label:SetText(glyph)
	b:SetScript("OnEnter", function(self) self.label:SetTextColor(1, 1, 1) end)
	b:SetScript("OnLeave", function(self) self.label:SetTextColor(C.dim[1], C.dim[2], C.dim[3]) end)
	b:SetScript("OnClick", onClick)
	return b
end

local function short(n)
	if n >= 1e6 then return ("%.1fM"):format(n / 1e6) end
	if n >= 1e4 then return ("%.1fk"):format(n / 1e3) end
	return tostring(n)
end

local function classColor(class)
	local color = class and RAID_CLASS_COLORS[class]
	if color then return color.r, color.g, color.b end
	return C.text[1], C.text[2], C.text[3]
end

---------------------------------------------------------------------------
-- The coloured strip that shows what somebody did over the match
---------------------------------------------------------------------------
local function createStrip(parent, width, height)
	local strip = CreateFrame("Frame", nil, parent)
	strip:SetSize(width, height)
	strip.width, strip.parts = width, {}
	local bg = fill(strip, C.bar)
	bg:SetAllPoints()
	strip.empty = text(strip, 10, C.dim)
	strip.empty:SetPoint("LEFT", 6, 0)
	return strip
end

-- One letter per bin: whatever happened most during that time
local function bins(match, t)
	local result = {}
	local perSample = t.seen / #t.states
	for b = 1, BINS do
		local tally, best, bestCount = {}, nil, 0
		local from, to = (b - 1) / BINS * match.ticks, b / BINS * match.ticks
		local i = math.max(1, math.floor((from - t.first + 1) / perSample) + 1)
		local last = math.min(#t.states, math.ceil((to - t.first + 1) / perSample))
		while i <= last do
			local s = t.states:sub(i, i)
			tally[s] = (tally[s] or 0) + 1
			if tally[s] > bestCount then best, bestCount = s, tally[s] end
			i = i + 1
		end
		result[b] = best or false
	end
	return result
end

local function drawStrip(strip, match, t)
	local used = 0
	local hasData = t and #t.states > 0 and match.ticks > 0
	if hasData then
		local list = bins(match, t)
		local b = 1
		while b <= BINS do
			local state, from = list[b], b
			while b < BINS and list[b + 1] == state do b = b + 1 end
			if state then
				used = used + 1
				local part = strip.parts[used]
				if not part then
					part = strip:CreateTexture(nil, "ARTWORK")
					strip.parts[used] = part
				end
				local s, unit = STATE[state], strip.width / BINS
				part:SetColorTexture(s[3], s[4], s[5], 1)
				part:ClearAllPoints()
				part:SetPoint("TOPLEFT", (from - 1) * unit, 0)
				part:SetPoint("BOTTOMLEFT", (from - 1) * unit, 0)
				part:SetWidth((b - from + 1) * unit)
				part:Show()
			end
			b = b + 1
		end
	end
	for i = used + 1, #strip.parts do strip.parts[i]:Hide() end
	strip.empty:SetText(hasData and "" or L["Scoreboard only"])
end

---------------------------------------------------------------------------
-- List
---------------------------------------------------------------------------
local function createRow(i)
	local row = CreateFrame("Button", nil, window.list)
	row:SetSize(LIST - 14, ROW)
	row:SetPoint("TOPLEFT", 0, -(i - 1) * ROW)
	local line = fill(row, { 0.15, 0.16, 0.18, 1 })
	line:SetPoint("BOTTOMLEFT") line:SetPoint("BOTTOMRIGHT") line:SetHeight(1)
	row.select = fill(row, C.select)
	row.select:SetAllPoints()
	row.edge = fill(row, C.accent, "ARTWORK")
	row.edge:SetPoint("TOPLEFT") row.edge:SetPoint("BOTTOMLEFT") row.edge:SetWidth(2)
	local hover = fill(row, C.hover, "HIGHLIGHT")
	hover:SetAllPoints()

	row.icon = row:CreateTexture(nil, "ARTWORK")
	row.icon:SetSize(18, 18)
	row.icon:SetPoint("LEFT", 10, 0)
	row.name = text(row, 12)
	row.name:SetPoint("LEFT", 34, 0)
	row.name:SetWidth(92)
	row.name:SetWordWrap(false)
	row.times = text(row, 10, C.accent, "RIGHT")
	row.times:SetPoint("LEFT", 126, 0)
	row.times:SetWidth(18)

	row.pill = CreateFrame("Frame", nil, row)
	row.pill:SetSize(84, 18)
	row.pill:SetPoint("LEFT", 150, 0)
	row.pill.bg = row.pill:CreateTexture(nil, "BACKGROUND")
	row.pill.bg:SetAllPoints()
	row.pill.edge = row.pill:CreateTexture(nil, "ARTWORK")
	row.pill.edge:SetPoint("TOPLEFT") row.pill.edge:SetPoint("BOTTOMLEFT") row.pill.edge:SetWidth(3)
	row.pill.label = text(row.pill, 11)
	row.pill.label:SetPoint("LEFT", 9, 0)
	row.pill.label:SetWidth(74)
	row.pill.label:SetWordWrap(false)

	row.strip = createStrip(row, STRIP, 14)
	row.strip:SetPoint("LEFT", 244, 0)

	row.bars = {}
	for _, key in ipairs({ "damage", "healing" }) do
		local x = key == "damage" and 398 or 460
		local bar = fill(row, key == "damage" and { 0.62, 0.25, 0.2, 0.55 } or { 0.24, 0.5, 0.32, 0.55 }, "ARTWORK")
		bar:SetPoint("BOTTOMRIGHT", row, "BOTTOMLEFT", x + 60, 5)
		bar:SetHeight(2)
		row.bars[key] = bar
	end
	for c = 4, #COLUMNS do
		local col = COLUMNS[c]
		local fs = text(row, 12, C.text, col[5])
		fs:SetPoint("LEFT", col[3], 0)
		fs:SetWidth(col[4])
		row[col[1]] = fs
	end
	row:SetScript("OnClick", function(self)
		selected = self.player
		ns.RefreshWindow()
	end)
	rows[i] = row
	return row
end

local function drawRow(row, p)
	row.player = p
	local isSelected = p == selected
	row.select:SetShown(isSelected)
	row.edge:SetShown(isSelected)
	row.icon:SetShown(p.class ~= nil)
	if p.class then row.icon:SetAtlas(GetClassAtlas(p.class)) end
	row.name:SetText(p.name)
	row.name:SetTextColor(classColor(p.class))
	local times = ns.TimesSeen(p)
	row.times:SetText(times > 1 and times .. "x" or "")

	local v = ns.VERDICTS[p.verdict]
	row.pill.bg:SetColorTexture(v[2], v[3], v[4], 0.16)
	row.pill.edge:SetColorTexture(v[2], v[3], v[4], 1)
	row.pill.label:SetText(v[1])
	row.pill.label:SetTextColor(v[2], v[3], v[4])
	drawStrip(row.strip, current, p.track)

	for key, bar in pairs(row.bars) do
		local top = key == "damage" and current.topDamage or current.topHealing
		bar:SetWidth(math.max(0.1, p[key] / top * 58))
		bar:SetShown(p[key] > 0)
	end
	if current.live then
		-- secret values: hand them over as they are and never look at them
		local info = p.shown
		if info then
			row.damage:SetText(AbbreviateNumbers(info.damageDone))
			row.healing:SetText(AbbreviateNumbers(info.healingDone))
			row.hks:SetText(info.honorableKills)
		else
			row.damage:SetText("-")
			row.healing:SetText("-")
			row.hks:SetText("-")
		end
		row.objectives:SetText("-")
	else
		row.damage:SetText(short(p.damage))
		row.healing:SetText(short(p.healing))
		row.hks:SetText(p.hks)
		row.objectives:SetText(p.objectives)
	end
	row.reports:SetText(p.reports > 0 and p.reports or "-")
	for c = 4, #COLUMNS do
		local key = COLUMNS[c][1]
		row[key]:SetAlpha(key == "reports" and (p.reports > 0 and 1 or 0.4) or not current.live and p[key] == 0 and 0.4 or 1)
	end
	row:Show()
end

local function belongs(p)
	if tab == "suspects" then return p.ally and ns.IsListed(p) end
	if tab == "team" then return p.ally end
	return not p.ally
end

local function buildList()
	wipe(list)
	if not current then return end
	for _, p in ipairs(current.players) do
		p.reports = ns.CountReports(p)
		if belongs(p) then list[#list + 1] = p end
	end
	table.sort(list, function(a, b)
		local x, y = a[sortKey], b[sortKey]
		if x ~= y then
			if sortDown then return x > y end
			return x < y
		end
		if a.output ~= b.output then return a.output < b.output end
		return a.name < b.name
	end)
end

---------------------------------------------------------------------------
-- Team map, live only. The game places the dots itself and does not tell
-- addons where they are, but looking is allowed.
---------------------------------------------------------------------------
local MAP_W, MAP_H = DETAIL - 24, 184
local DOT = "WhiteCircle-RaidBlips"

local function createMap(parent)
	local map = CreateFrame("Frame", nil, parent)
	map:SetSize(MAP_W, MAP_H)
	map:SetClipsChildren(true)
	local bg = fill(map, C.bar)
	bg:SetAllPoints()
	map.tiles = {}
	map.pins = CreateFrame("UnitPositionFrame", nil, map)
	map.pins:SetAllPoints()
	map.hint = text(map.pins, 11, { 1, 1, 1 }, "CENTER")
	map.hint:SetPoint("BOTTOM", 0, 5)
	return map
end

local function drawTiles(map, mapID)
	if map.shownMap == mapID then return end
	map.shownMap = mapID
	for _, tile in ipairs(map.tiles) do tile:Hide() end
	local layers = C_Map.GetMapArtLayers(mapID)
	local textures = C_Map.GetMapArtLayerTextures(mapID, 1)
	local layer = layers and layers[1]
	if not layer or not textures then return end
	local sx, sy = MAP_W / layer.layerWidth, MAP_H / layer.layerHeight
	local columns = math.ceil(layer.layerWidth / layer.tileWidth)
	for i, file in ipairs(textures) do
		local tile = map.tiles[i] or map:CreateTexture(nil, "ARTWORK")
		map.tiles[i] = tile
		local col, line = (i - 1) % columns, math.floor((i - 1) / columns)
		tile:SetTexture(file)
		tile:SetSize(layer.tileWidth * sx, layer.tileHeight * sy)
		tile:ClearAllPoints()
		tile:SetPoint("TOPLEFT", col * layer.tileWidth * sx, -line * layer.tileHeight * sy)
		tile:SetVertexColor(0.6, 0.6, 0.6)
		tile:Show()
	end
end

local function drawMap(map, p)
	local mapID = C_Map.GetBestMapForUnit("player")
	local pins = map.pins
	pins:ClearUnits()
	if not mapID or not ns.readable(mapID) then
		map.hint:SetText(L["No map here"])
		pins:FinalizeUnits()
		return
	end
	drawTiles(map, mapID)
	pins:SetUiMapID(mapID)
	for _, other in ipairs(current.players) do
		if other ~= p and other.unit and UnitExists(other.unit) then
			pins:AddUnit(other.unit, DOT, 10, 10, 0.75, 0.78, 0.82, 0.7, 1, false)
		end
	end
	if p.unit and UnitExists(p.unit) then
		pins:AddUnit(p.unit, DOT, 30, 30, 1, 0.45, 0.1, 1, 7, false)
	end
	pins:FinalizeUnits()
	map.hint:SetText(L["Orange: %s"]:format(p.name))
end

-- After the match the same space holds the facts
local FACTS = 9

local function createFacts(parent)
	local facts = CreateFrame("Frame", nil, parent)
	facts:SetSize(MAP_W, MAP_H)
	local bg = fill(facts, C.bar)
	bg:SetAllPoints()
	facts.lines = {}
	for i = 1, FACTS do
		local y = 8 - i * 19.5
		local label, value = text(facts, 12, C.dim), text(facts, 12, C.text, "RIGHT")
		label:SetPoint("TOPLEFT", 10, y)
		label:SetWidth(176)
		label:SetWordWrap(false)
		value:SetPoint("TOPRIGHT", -10, y)
		facts.lines[i] = { label, value }
	end
	return facts
end

local function drawFacts(facts, p)
	local list, t = {}, p.track
	local function add(label, value) list[#list + 1] = { label, tostring(value) } end
	add(L["Damage"], short(p.damage))
	add(L["Healing"], short(p.healing))
	add(L["Killing blows / deaths"], p.kbs .. " / " .. p.deaths)
	if t then
		add(L["Seen in combat"], ns.Clock(t.count.F * ns.CONFIG.sampleInterval))
		add(L["Longest stand in sight"], ns.Clock(t.longestIdle))
		if t.place then add(L["Seen near you at"], t.place) end
	end
	for _, stat in ipairs(p.stats) do add(stat.name, stat.value) end
	for i, line in ipairs(facts.lines) do
		line[1]:SetText(list[i] and list[i][1] or "")
		line[2]:SetText(list[i] and list[i][2] or "")
	end
end

---------------------------------------------------------------------------
-- Detail panel
---------------------------------------------------------------------------
local function createDetail()
	detail = CreateFrame("Frame", nil, window)
	detail:SetPoint("TOPRIGHT", 0, -HEADER)
	detail:SetPoint("BOTTOMRIGHT", 0, 0)
	detail:SetWidth(DETAIL)
	local bg = fill(detail, C.panel)
	bg:SetAllPoints()
	local edge = fill(detail, C.line, "BORDER")
	edge:SetPoint("TOPLEFT") edge:SetPoint("BOTTOMLEFT") edge:SetWidth(1)

	detail.body = CreateFrame("Frame", nil, detail)
	detail.body:SetAllPoints()
	local body = detail.body
	body.name = text(body, 17)
	body.name:SetPoint("TOPLEFT", 12, -12)
	body.name:SetWidth(178)
	body.name:SetWordWrap(false)
	body.verdict = text(body, 13, C.text, "RIGHT")
	body.verdict:SetPoint("TOPRIGHT", -12, -14)
	body.summary = text(body, 12, C.text)
	body.summary:SetPoint("TOPLEFT", 12, -38)
	body.summary:SetWidth(MAP_W)
	body.summary:SetHeight(30)
	body.summary:SetJustifyV("TOP")

	body.map = createMap(body)
	body.map:SetPoint("TOPLEFT", 12, -74)
	body.facts = createFacts(body)
	body.facts:SetPoint("TOPLEFT", 12, -74)
	body.strip = createStrip(body, MAP_W, 12)
	body.strip:SetPoint("TOPLEFT", 12, -264)
	body.shares = text(body, 11, C.dim)
	body.shares:SetPoint("TOPLEFT", 12, -281)
	body.shares:SetWidth(MAP_W)
	body.shares:SetHeight(28)
	body.shares:SetJustifyV("TOP")

	body.score = text(body, 12, C.accent)
	body.score:SetPoint("TOPLEFT", 12, -314)
	body.data = text(body, 11, C.dim, "RIGHT")
	body.data:SetPoint("TOPRIGHT", -12, -315)
	body.reasons = {}
	for i = 1, 8 do
		local y = -316 - i * 17
		local reason, points = text(body, 11), text(body, 11, C.text, "RIGHT")
		reason:SetPoint("TOPLEFT", 12, y)
		reason:SetWidth(MAP_W - 34)
		reason:SetWordWrap(false)
		points:SetPoint("TOPRIGHT", -12, y)
		body.reasons[i] = { reason, points }
	end

	body.report = button(body, L["Report"], MAP_W, 28, function() ns.Report(selected) end, true)
	body.report:SetPoint("BOTTOMLEFT", 12, 12)
	tooltip(body.report, L["Report"], L["Opens Blizzard's report window. You choose the reason and send it."])
	body.tell = button(body, L["Tell the team"], 134, 28, function() ns.TellTeam() end)
	body.tell:SetPoint("BOTTOMRIGHT", -12, 12)
	tooltip(body.tell, L["Tell the team"], L["Puts a short line without names into the chat box. Press Enter to send it, Escape to leave it."])
	body.others = text(body, 11, C.accent, "CENTER")
	body.others:SetPoint("BOTTOMLEFT", 12, 46)
	body.others:SetWidth(MAP_W)

	detail.hint = text(detail, 12, C.dim, "CENTER")
	detail.hint:SetPoint("CENTER")
	detail.hint:SetWidth(200)
	detail.hint:SetText(L["Pick a player to see the details."])
end

local function shares(t)
	local parts = {}
	for _, s in ipairs(STATES) do
		local share = t.count[s[1]] / math.max(1, t.seen)
		if share >= 0.01 then
			parts[#parts + 1] = ("|cff%02x%02x%02x%s|r %d%%"):format(
				math.min(255, s[3] * 255 + 40), math.min(255, s[4] * 255 + 40), math.min(255, s[5] * 255 + 40), s[2], share * 100 + 0.5)
		end
	end
	return table.concat(parts, "   ")
end

local function drawDetail()
	local p, body = selected, detail.body
	body:SetShown(p ~= nil)
	detail.hint:SetShown(p == nil)
	if not p then return end
	local v = ns.VERDICTS[p.verdict]
	body.name:SetText(p.name)
	body.name:SetTextColor(classColor(p.class))
	body.verdict:SetText(v[1])
	body.verdict:SetTextColor(v[2], v[3], v[4])
	body.summary:SetText(ns.Explain(p, current.live))
	body.map:SetShown(current.live == true)
	body.facts:SetShown(not current.live)
	if current.live then drawMap(body.map, p) else drawFacts(body.facts, p) end
	drawStrip(body.strip, current, p.track)
	body.shares:SetText(p.track and shares(p.track) or "")
	body.score:SetText(L["Suspicion: %d / 100"]:format(p.score))
	body.data:SetText(current.live and L["The scoreboard counts later"] or not p.track and L["Scoreboard only"] or "")

	-- strongest evidence first, whichever way it points
	local reasons = {}
	for i, r in ipairs(p.reasons) do reasons[i] = r end
	table.sort(reasons, function(a, b)
		if math.abs(a.points) ~= math.abs(b.points) then return math.abs(a.points) > math.abs(b.points) end
		return a.text < b.text
	end)
	for i, line in ipairs(body.reasons) do
		local r = reasons[i]
		line[1]:SetText(r and r.text or "")
		line[2]:SetText(r and r.points ~= 0 and ("%+d"):format(r.points) or "")
		if r then
			if r.points > 0 then line[2]:SetTextColor(0.93, 0.45, 0.38) else line[2]:SetTextColor(0.45, 0.78, 0.52) end
		end
	end

	body.report.label:SetText(p.reported and L["Reported"] or L["Report"])
	body.report:SetActive(not p.isPlayer and not p.reported)
	local canTell = p.reported == true and ns.CanTell()
	body.tell:SetShown(canTell)
	body.report:SetWidth(canTell and 134 or MAP_W)
	local others = p.others or 0
	body.others:SetText(others == 1 and L["Already reported by 1 other player"]
		or others > 1 and L["Already reported by %d other players"]:format(others) or "")
end

---------------------------------------------------------------------------
-- Settings
---------------------------------------------------------------------------
local function checkbox(parent, label, key, y, onChange)
	local b = CreateFrame("Button", nil, parent)
	b:SetSize(380, 24)
	b:SetPoint("TOPLEFT", 24, y)
	local box = CreateFrame("Frame", nil, b)
	box:SetSize(16, 16)
	box:SetPoint("LEFT")
	local bg = fill(box, C.bar)
	bg:SetAllPoints()
	border(box)
	local mark = fill(box, C.accent, "ARTWORK")
	mark:SetPoint("TOPLEFT", 4, -4) mark:SetPoint("BOTTOMRIGHT", -4, 4)
	local fs = text(b, 13)
	fs:SetPoint("LEFT", 26, 0)
	fs:SetText(label)
	function b:Update() mark:SetShown(PeonPatrolDB[key]) end
	b:SetScript("OnClick", function(self)
		PeonPatrolDB[key] = not PeonPatrolDB[key]
		self:Update()
		if onChange then onChange() end
	end)
	parent.controls[#parent.controls + 1] = b
end

local function stepper(parent, label, y, get, change)
	local fs = text(parent, 13)
	fs:SetPoint("TOPLEFT", 24, y - 5)
	fs:SetText(label)
	local value = text(parent, 13, C.accent, "CENTER")
	value:SetPoint("TOPLEFT", 334, y - 5)
	value:SetWidth(60)
	local holder = { Update = function() value:SetText(get()) end }
	local function step(direction)
		return function()
			change(direction)
			holder:Update()
		end
	end
	local minus = button(parent, "-", 24, 24, step(-1))
	minus:SetPoint("TOPLEFT", 308, y)
	local plus = button(parent, "+", 24, 24, step(1))
	plus:SetPoint("TOPLEFT", 396, y)
	parent.controls[#parent.controls + 1] = holder
end

local function createOptions()
	options = CreateFrame("Frame", nil, window)
	options:SetPoint("TOPLEFT", 0, -HEADER)
	options:SetPoint("BOTTOMRIGHT")
	options:SetFrameLevel(window:GetFrameLevel() + 50)
	options:EnableMouse(true)
	options:EnableMouseWheel(true)
	options.controls = {}
	local bg = fill(options, C.panel)
	bg:SetAllPoints()
	local title = text(options, 17)
	title:SetPoint("TOPLEFT", 24, -20)
	title:SetText(L["Settings"])

	checkbox(options, L["Open after each battleground"], "autoShow", -60)
	checkbox(options, L["Only if somebody looks suspicious"], "onlySuspects", -90)
	checkbox(options, L["Tell me about suspects during the match"], "warn", -120)
	checkbox(options, L["Show minimap button"], "minimap", -150, function() ns.UpdateMinimapButton() end)
	checkbox(options, L["Share my reports with Peon Patrol users on my team"], "share", -180)
	stepper(options, L["Suspicious from this many points"], -220,
		function() return PeonPatrolDB.threshold end,
		function(d) ns.SetThreshold(PeonPatrolDB.threshold + d * 5) end)
	stepper(options, L["Window size"], -254,
		function() return ("%d%%"):format(PeonPatrolDB.scale * 100 + 0.5) end,
		function(d)
			PeonPatrolDB.scale = math.max(0.7, math.min(1.4, PeonPatrolDB.scale + d * 0.05))
			ns.ResetPosition()
		end)

	local help = text(options, 13)
	help:SetPoint("TOPLEFT", 490, -20)
	help:SetText(L["AFK or defending?"])
	local body = text(options, 12, C.dim)
	body:SetPoint("TOPLEFT", 490, -48)
	body:SetWidth(430)
	body:SetSpacing(4)
	body:SetText(L["HELP"])

	local clear = button(options, L["Clear history"], 160, 26, function()
		wipe(PeonPatrolDB.history)
		wipe(PeonPatrolDB.known)
		current, selected = nil, nil
		options:Hide()
		ns.RefreshWindow()
	end)
	clear:SetPoint("BOTTOMLEFT", 24, 20)
	local again = button(options, L["Show the introduction"], 190, 26, function()
		options:Hide()
		ns.StartTutorial()
	end)
	again:SetPoint("BOTTOMLEFT", 194, 20)
	local done = button(options, L["Done"], 110, 26, function() options:Hide() end)
	done:SetPoint("BOTTOMRIGHT", -24, 20)
	options:SetScript("OnShow", function(self)
		for _, control in ipairs(self.controls) do control:Update() end
	end)
	options:Hide()
end

---------------------------------------------------------------------------
-- Window
---------------------------------------------------------------------------
local function matchLabel(match)
	return ("%s, %s"):format(match.map, match.time)
end

local function pickMatch(match)
	current, selected, offset = match, nil, 0
	ns.RefreshWindow()
end

local function openMatchMenu(owner)
	MenuUtil.CreateContextMenu(owner, function(_, root)
		root:CreateTitle(L["Matches"])
		if ns.ticker then
			root:CreateButton(L["Live"], function() pickMatch(ns.LiveMatch()) end)
		end
		for _, match in ipairs(PeonPatrolDB.history) do
			local n = ns.CountSuspects(match)
			root:CreateButton(matchLabel(match) .. (n > 0 and ("  |cffee8730(%d)|r"):format(n) or ""), function() pickMatch(match) end)
		end
		if #PeonPatrolDB.history == 0 then
			root:CreateButton(L["Show example"], function() pickMatch(ns.TestMatch()) end)
		end
	end)
end

local function createTabs()
	window.tabs = {}
	local x = 10
	for _, t in ipairs({ { "suspects", L["Suspects"] }, { "team", L["My team"] }, { "enemies", L["Enemies"] } }) do
		local b = CreateFrame("Button", nil, window)
		b:SetSize(108, TOOLBAR)
		b:SetPoint("TOPLEFT", x, -HEADER)
		b.label = text(b, 13, C.dim, "CENTER")
		b.label:SetPoint("CENTER")
		b.line = fill(b, C.accent, "ARTWORK")
		b.line:SetPoint("BOTTOMLEFT", 10, 0) b.line:SetPoint("BOTTOMRIGHT", -10, 0) b.line:SetHeight(2)
		b.title = t[2]
		b:SetScript("OnClick", function()
			tab, offset, selected = t[1], 0, nil
			ns.RefreshWindow()
		end)
		window.tabs[t[1]] = b
		x = x + 110
	end
end

local function createHeadings()
	window.headings = {}
	for _, col in ipairs(COLUMNS) do
		local b = CreateFrame("Button", nil, window)
		b:SetSize(col[4], 20)
		b:SetPoint("TOPLEFT", col[3], -(HEADER + TOOLBAR + 1))
		b.label = text(b, 11, C.dim, col[5])
		b.label:SetPoint("LEFT")
		b.label:SetWidth(col[4])
		b.label:SetWordWrap(false)
		b.label:SetText(col[2])
		if col[1] == "reports" then
			tooltip(b, L["Reports"], L["How many Peon Patrol users on your team have reported this player, you included. Only counts people who share their reports."])
		end
		if col[1] ~= "track" then
			b:SetScript("OnClick", function()
				if sortKey == col[1] then
					sortDown = not sortDown
				else
					sortKey, sortDown = col[1], col[1] ~= "name"
				end
				offset = 0
				ns.RefreshWindow()
			end)
		end
		window.headings[col[1]] = b
	end
end

local function createLegend()
	local x = 12
	for _, s in ipairs(STATES) do
		if s[1] ~= "O" then
			local dot = fill(window, { s[3], s[4], s[5], 1 }, "ARTWORK")
			dot:SetSize(9, 9)
			dot:SetPoint("BOTTOMLEFT", x, 9)
			local fs = text(window, 11, C.dim)
			fs:SetPoint("BOTTOMLEFT", x + 14, 7)
			fs:SetText(s[2])
			x = x + 108
		end
	end
end

function ns.ResetPosition()
	if not window then return end
	local db = PeonPatrolDB
	window:SetScale(db.scale)
	window:ClearAllPoints()
	if db.pos then
		window:SetPoint(db.pos[1], UIParent, db.pos[2], db.pos[3], db.pos[4])
	else
		window:SetPoint("CENTER")
	end
end

local function createWindow()
	window = CreateFrame("Frame", "PeonPatrolFrame", UIParent)
	window:Hide()
	window:SetSize(WIDTH, HEIGHT)
	window:SetFrameStrata("HIGH") -- the report window sits above this
	window:SetToplevel(true)
	window:SetClampedToScreen(true)
	window:SetMovable(true)
	window:EnableMouse(true)
	local bg = fill(window, C.bg)
	bg:SetAllPoints()
	border(window, { 0.02, 0.02, 0.02, 1 })
	tinsert(UISpecialFrames, "PeonPatrolFrame") -- close with Escape

	local header = CreateFrame("Frame", nil, window)
	header:SetPoint("TOPLEFT") header:SetPoint("TOPRIGHT")
	header:SetHeight(HEADER)
	header:EnableMouse(true)
	header:RegisterForDrag("LeftButton")
	header:SetScript("OnDragStart", function() window:StartMoving() end)
	header:SetScript("OnDragStop", function()
		window:StopMovingOrSizing()
		local point, _, relPoint, x, y = window:GetPoint(1)
		PeonPatrolDB.pos = { point, relPoint, x, y }
	end)
	local headerBg = fill(header, C.bar)
	headerBg:SetAllPoints()
	local icon = header:CreateTexture(nil, "ARTWORK")
	icon:SetTexture("Interface\\AddOns\\PeonPatrol\\Media\\Icon")
	icon:SetSize(24, 24)
	icon:SetPoint("LEFT", 8, 0)
	local title = text(header, 15)
	title:SetPoint("LEFT", 40, 0)
	title:SetText("Peon Patrol")
	window.info = text(header, 12, C.dim)
	window.info:SetPoint("LEFT", 142, 0)

	local close = iconButton(header, "x", function() window:Hide() end)
	close:SetPoint("RIGHT", -6, 1)
	local settings = button(header, L["Settings"], 104, 22, function() options:SetShown(not options:IsShown()) end)
	settings:SetPoint("RIGHT", -38, 0)
	window.picker = button(header, L["Matches"], 104, 22, openMatchMenu)
	window.picker:SetPoint("RIGHT", -148, 0)

	createTabs()
	local line = fill(window, C.line, "BORDER")
	line:SetPoint("TOPLEFT", 0, -(HEADER + TOOLBAR))
	line:SetSize(LIST, 1)
	createHeadings()
	createLegend()

	window.list = CreateFrame("Frame", nil, window)
	window.list:SetPoint("TOPLEFT", 0, -(HEADER + TOOLBAR + 22))
	window.list:SetSize(LIST, VISIBLE * ROW)
	window.list:EnableMouseWheel(true)
	window.list:SetScript("OnMouseWheel", function(_, delta)
		offset = offset - delta * 3
		ns.RefreshWindow()
	end)
	window.empty = text(window.list, 13, C.dim, "CENTER")
	window.empty:SetPoint("CENTER")
	window.empty:SetWidth(420)
	window.thumb = fill(window.list, { 0.36, 0.38, 0.41, 1 }, "ARTWORK")
	window.thumb:SetWidth(4)

	createDetail()
	createOptions()
	ns.ResetPosition()
end

local function drawChrome()
	local counts = { suspects = 0, team = 0, enemies = 0 }
	for _, p in ipairs(current and current.players or {}) do
		if p.ally then
			counts.team = counts.team + 1
			if ns.IsListed(p) then counts.suspects = counts.suspects + 1 end
		else
			counts.enemies = counts.enemies + 1
		end
	end
	for key, b in pairs(window.tabs) do
		local active = key == tab
		b.label:SetText(counts[key] > 0 and ("%s (%d)"):format(b.title, counts[key]) or b.title)
		b.label:SetTextColor(unpack(active and C.text or C.dim))
		b.line:SetShown(active)
	end
	for key, b in pairs(window.headings) do
		b.label:SetTextColor(unpack(key == sortKey and C.accent or C.dim))
	end
	if current then
		local result = current.live and "" or (current.won and "|cff6fc080" .. L["Won"] .. "|r   " or "")
		window.info:SetText(("%s%s, %s min"):format(result, matchLabel(current), ns.Clock(current.duration)))
	else
		window.info:SetText("")
	end
end

function ns.RefreshWindow()
	if not window or not window:IsShown() then return end
	buildList()
	offset = math.max(0, math.min(offset, #list - VISIBLE))
	-- keep something useful in the detail panel
	local stillThere
	for _, p in ipairs(list) do stillThere = stillThere or p == selected end
	if not stillThere then selected = list[1] end

	drawChrome()
	for i = 1, VISIBLE do
		local p = list[i + offset]
		if p then
			drawRow(rows[i] or createRow(i), p)
		elseif rows[i] then
			rows[i]:Hide()
		end
	end
	local scrolls = #list > VISIBLE
	window.thumb:SetShown(scrolls)
	if scrolls then
		local track = VISIBLE * ROW
		local size = track * VISIBLE / #list
		window.thumb:SetHeight(size)
		window.thumb:ClearAllPoints()
		window.thumb:SetPoint("TOPRIGHT", -4, -(track - size) * offset / (#list - VISIBLE))
	end
	window.empty:SetShown(#list == 0)
	window.empty:SetText(not current and L["No battleground checked yet.\nTry /bgcheck test to look around."]
		or tab == "suspects" and L["Nobody looks suspicious."] or L["Nobody to show here."])
	drawDetail()
end

function ns.IsLiveShown()
	return window ~= nil and window:IsShown() and current ~= nil and current.live == true
end

function ns.UpdateLive(match)
	local guid = selected and selected.guid
	current, selected = match, nil
	for _, p in ipairs(current.players) do
		if p.guid == guid then selected = p end
	end
	ns.RefreshWindow()
end

function ns.ShowWindow(match, keepTutorial)
	if not window then createWindow() end
	if tutorial and not keepTutorial then tutorial:Hide() end
	if match == "live" then match = ns.LiveMatch() end
	current = match or current or PeonPatrolDB.history[1]
	if match then selected, offset = nil, 0 end
	if match then
		local listed = 0
		for _, p in ipairs(match.players) do
			if p.ally and ns.IsListed(p) then listed = listed + 1 end
		end
		tab = listed > 0 and "suspects" or "team"
	end
	window:Show()
	ns.RefreshWindow()
end

function ns.ToggleWindow()
	if window and window:IsShown() then
		window:Hide()
	elseif ns.ticker then
		ns.ShowWindow("live")
	elseif not PeonPatrolDB.tutorialDone then
		ns.StartTutorial()
	else
		ns.ShowWindow(PeonPatrolDB.history[1])
	end
end

---------------------------------------------------------------------------
-- Introduction: a few cards on top of the window, each pointing at one part
---------------------------------------------------------------------------
local tutorial
local STEPS = { -- title, text, highlighted area (x, y, width, height), card position
	{ L["Welcome to Peon Patrol"], L["TUTORIAL1"], nil, 300, -190 },
	{ L["The list"], L["TUTORIAL2"], { 4, 92, 236, 300 }, 270, -170 },
	{ L["The colour strip"], L["TUTORIAL3"], { 240, 92, 158, 300 }, 430, -170 },
	{ L["Look before you report"], L["TUTORIAL4"], { LIST, HEADER, DETAIL, HEIGHT - HEADER }, 230, -170 },
	{ L["During the match"], L["TUTORIAL5"], nil, 300, -190 },
	{ L["Share reports?"], L["TUTORIAL6"], { 598, 70, 50, 322 }, 200, -170 },
}

local function finishTutorial(share)
	PeonPatrolDB.share = share
	PeonPatrolDB.tutorialDone = true
	tutorial:Hide()
	window:Hide()
	ns.Print(L["All set. /bgcheck opens the window at any time."])
end

local function showStep(n)
	local step = STEPS[n]
	tutorial.step = n
	tutorial.title:SetText(step[1])
	tutorial.body:SetText(step[2])
	tutorial.count:SetText(n .. " / " .. #STEPS)
	tutorial.card:ClearAllPoints()
	tutorial.card:SetPoint("TOPLEFT", step[4], step[5])

	-- four dark areas around the highlighted one
	local area = step[3] or { 0, 0, 0, 0 }
	local x, y, w, h = area[1], area[2], area[3], area[4]
	local parts = { { 0, 0, WIDTH, y }, { 0, y + h, WIDTH, HEIGHT - y - h }, { 0, y, x, h }, { x + w, y, WIDTH - x - w, h } }
	for i, part in ipairs(parts) do
		local tex = tutorial.shade[i]
		tex:ClearAllPoints()
		tex:SetPoint("TOPLEFT", part[1], -part[2])
		tex:SetSize(math.max(0.1, part[3]), math.max(0.1, part[4]))
		tex:SetShown(part[3] > 0 and part[4] > 0)
	end
	local last = n == #STEPS
	tutorial.next:SetShown(not last)
	tutorial.back:SetShown(n > 1)
	tutorial.yes:SetShown(last)
	tutorial.no:SetShown(last)
end

local function createTutorial()
	tutorial = CreateFrame("Frame", nil, window)
	tutorial:SetAllPoints()
	tutorial:SetFrameLevel(window:GetFrameLevel() + 80)
	tutorial:EnableMouse(true)
	tutorial:EnableMouseWheel(true)
	tutorial.shade = {}
	for i = 1, 4 do tutorial.shade[i] = fill(tutorial, { 0, 0, 0, 0.72 }) end

	local card = CreateFrame("Frame", nil, tutorial)
	tutorial.card = card
	card:SetSize(370, 270)
	local bg = fill(card, { 0.13, 0.138, 0.155, 1 })
	bg:SetAllPoints()
	border(card, C.accent)
	tutorial.title = text(card, 17, C.accent)
	tutorial.title:SetPoint("TOPLEFT", 18, -16)
	tutorial.count = text(card, 11, C.dim, "RIGHT")
	tutorial.count:SetPoint("TOPRIGHT", -18, -20)
	tutorial.body = text(card, 13)
	tutorial.body:SetPoint("TOPLEFT", 18, -46)
	tutorial.body:SetWidth(334)
	tutorial.body:SetSpacing(3)
	tutorial.back = button(card, L["Back"], 90, 28, function() showStep(tutorial.step - 1) end)
	tutorial.back:SetPoint("BOTTOMLEFT", 18, 16)
	tutorial.next = button(card, L["Next"], 110, 28, function() showStep(tutorial.step + 1) end, true)
	tutorial.next:SetPoint("BOTTOMRIGHT", -18, 16)
	tutorial.no = button(card, L["Don't share"], 110, 28, function() finishTutorial(false) end)
	tutorial.no:SetPoint("BOTTOMRIGHT", -134, 16)
	tutorial.yes = button(card, L["Share"], 110, 28, function() finishTutorial(true) end, true)
	tutorial.yes:SetPoint("BOTTOMRIGHT", -18, 16)
end

function ns.StartTutorial()
	if ns.ticker then
		ns.Print(L["The introduction has to wait until the battleground is over."])
		return
	end
	ns.ShowWindow(ns.TestMatch(), true)
	tab, selected = "team", nil
	ns.RefreshWindow()
	if not tutorial then createTutorial() end
	tutorial:Show()
	showStep(1)
end

---------------------------------------------------------------------------
-- Minimap button
---------------------------------------------------------------------------
local minimapButton

function ns.UpdateMinimapButton()
	minimapButton:SetShown(PeonPatrolDB.minimap)
	local angle = math.rad(PeonPatrolDB.minimapAngle)
	local radius = Minimap:GetWidth() / 2 + 8
	minimapButton:ClearAllPoints()
	minimapButton:SetPoint("CENTER", Minimap, "CENTER", math.cos(angle) * radius, math.sin(angle) * radius)
end

function ns.CreateMinimapButton()
	local b = CreateFrame("Button", "PeonPatrolMinimapButton", Minimap)
	minimapButton = b
	b:SetSize(31, 31)
	b:SetFrameStrata("MEDIUM")
	b:SetFrameLevel(8)
	b:RegisterForDrag("LeftButton")
	b:SetHighlightTexture("Interface\\Minimap\\UI-Minimap-ZoomButton-Highlight")
	local icon = b:CreateTexture(nil, "BACKGROUND")
	icon:SetTexture("Interface\\AddOns\\PeonPatrol\\Media\\Icon")
	icon:SetSize(20, 20)
	icon:SetPoint("CENTER")
	local mask = b:CreateMaskTexture()
	mask:SetTexture("Interface\\CharacterFrame\\TempPortraitAlphaMask", "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
	mask:SetAllPoints(icon)
	icon:AddMaskTexture(mask)
	local ring = b:CreateTexture(nil, "OVERLAY")
	ring:SetTexture("Interface\\Minimap\\MiniMap-TrackingBorder")
	ring:SetSize(53, 53)
	ring:SetPoint("TOPLEFT")
	b:SetScript("OnClick", function() ns.ToggleWindow() end)
	b:SetScript("OnDragStart", function(self)
		self:SetScript("OnUpdate", function()
			local mx, my = Minimap:GetCenter()
			local x, y = GetCursorPosition()
			local scale = Minimap:GetEffectiveScale()
			PeonPatrolDB.minimapAngle = math.deg(math.atan2(y / scale - my, x / scale - mx))
			ns.UpdateMinimapButton()
		end)
	end)
	b:SetScript("OnDragStop", function(self) self:SetScript("OnUpdate", nil) end)
	b:SetScript("OnEnter", function(self)
		GameTooltip:SetOwner(self, "ANCHOR_LEFT")
		GameTooltip:AddLine("Peon Patrol", 1, 1, 1)
		local last = PeonPatrolDB.history[1]
		if last then GameTooltip:AddLine(L["Last match: %d suspects"]:format(ns.CountSuspects(last)), 0.7, 0.7, 0.7) end
		GameTooltip:Show()
	end)
	b:SetScript("OnLeave", function() GameTooltip:Hide() end)
	ns.UpdateMinimapButton()
end
