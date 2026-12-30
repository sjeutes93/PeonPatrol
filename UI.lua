-- The window: list on the left, one player in detail on the right
local _, ns = ...
local L = ns.L

local WIDTH, HEIGHT, DETAIL = 980, 640, 308
local HEADER, TOOLBAR, FOOTER, ROW = 46, 44, 36, 40
local HEADINGS = 26
local LIST = WIDTH - DETAIL
local VISIBLE = math.floor((HEIGHT - HEADER - TOOLBAR - FOOTER - HEADINGS) / ROW)
local BINS, STRIP = 50, 150
local MEDIA = "Interface\\AddOns\\PeonPatrol\\Media\\"

local C = {
	bg = { 0.094, 0.082, 0.073, 0.98 }, panel = { 0.128, 0.112, 0.099, 1 }, bar = { 0.063, 0.054, 0.048, 1 },
	raised = { 0.19, 0.167, 0.148, 1 }, line = { 0.2, 0.178, 0.158, 1 }, hover = { 1, 0.95, 0.85, 0.05 },
	select = { 0.867, 0.604, 0.169, 0.13 }, text = { 0.94, 0.89, 0.8 }, dim = { 0.61, 0.56, 0.5 },
	accent = { 0.867, 0.604, 0.169 }, red = { 0.78, 0.25, 0.18, 1 },
}
-- Ordinary play stays calm, so trouble is what catches the eye
local STATES = {
	{ "F", L["Fighting"],       0.33, 0.60, 0.57 },
	{ "M", L["Moving"],         0.23, 0.39, 0.38 },
	{ "I", L["Standing still"], 0.93, 0.66, 0.22 },
	{ "A", L["Inactive"],       0.90, 0.27, 0.20 },
	{ "U", L["Out of sight"],   0.185, 0.165, 0.15 },
	{ "D", L["Dead"],           0.38, 0.35, 0.32 },
	{ "O", L["Offline"],        0.11, 0.1, 0.09 },
}
local STATE = {}
for _, s in ipairs(STATES) do STATE[s[1]] = s end

local COLUMNS = { -- key, title, x, width, alignment
	{ "name", L["Player"], 16, 128, "LEFT" },
	{ "score", L["Verdict"], 150, 96, "LEFT" },
	{ "track", L["Course of the match"], 258, STRIP, "LEFT" },
	{ "damage", L["Damage"], 414, 58, "RIGHT" },
	{ "healing", L["Healing"], 476, 58, "RIGHT" },
	{ "hks", L["HKs"], 538, 32, "RIGHT" },
	{ "objectives", L["Obj."], 574, 36, "RIGHT" },
	{ "reports", L["Rep."], 614, 40, "RIGHT" },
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

-- Rounded shapes are white images that get their colour here
local function round(parent, color, layer, sublevel)
	local tex = parent:CreateTexture(nil, layer or "BACKGROUND", nil, sublevel)
	tex:SetTexture(MEDIA .. "Round")
	tex:SetTextureSliceMargins(8, 8, 8, 8)
	tex:SetVertexColor(color[1], color[2], color[3], color[4] or 1)
	return tex
end

local function dot(parent, size, color, layer)
	local tex = parent:CreateTexture(nil, layer or "ARTWORK")
	tex:SetTexture(MEDIA .. "Dot")
	tex:SetSize(size, size)
	if color then tex:SetVertexColor(color[1], color[2], color[3], 1) end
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

-- The poster font has Latin letters and digits only: name and numbers, no translations
local function display(parent, size, color, align)
	local fs = text(parent, size, color, align)
	fs:SetFont(MEDIA .. "Title.ttf", size, "")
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
	b.bg = round(b, primary and C.red or C.raised)
	b.bg:SetAllPoints()
	b.label = text(b, 13, primary and { 1, 0.95, 0.88 } or C.text, "CENTER")
	b.label:SetPoint("CENTER")
	b.label:SetText(label)
	local glow = round(b, { 1, 1, 1, 0.1 }, "HIGHLIGHT")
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
	row:SetSize(LIST - 16, ROW)
	row:SetPoint("TOPLEFT", 8, -(i - 1) * ROW)
	row.line = fill(row, C.line)
	row.line:SetPoint("BOTTOMLEFT", 8, 0) row.line:SetPoint("BOTTOMRIGHT", -8, 0) row.line:SetHeight(1)
	row.select = round(row, C.select)
	row.select:SetPoint("TOPLEFT", 0, -1) row.select:SetPoint("BOTTOMRIGHT", 0, 1)
	local hover = round(row, C.hover, "HIGHLIGHT")
	hover:SetPoint("TOPLEFT", 0, -1) hover:SetPoint("BOTTOMRIGHT", 0, 1)
	-- everything below is placed from the edge of the list, not of the row
	local X = -8

	row.icon = row:CreateTexture(nil, "ARTWORK")
	row.icon:SetSize(22, 22)
	row.icon:SetPoint("LEFT", 16 + X, 0)
	local mask = row:CreateMaskTexture()
	mask:SetTexture("Interface\\CharacterFrame\\TempPortraitAlphaMask", "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
	mask:SetAllPoints(row.icon)
	row.icon:AddMaskTexture(mask)
	row.name = text(row, 13)
	row.name:SetPoint("LEFT", 46 + X, 0)
	row.name:SetWidth(84)
	row.name:SetWordWrap(false)
	row.times = text(row, 10, C.accent, "RIGHT")
	row.times:SetPoint("LEFT", 126 + X, 0)
	row.times:SetWidth(18)

	row.pill = CreateFrame("Frame", nil, row)
	row.pill:SetSize(96, 22)
	row.pill:SetPoint("LEFT", 150 + X, 0)
	row.pill.bg = round(row.pill, C.raised)
	row.pill.bg:SetAllPoints()
	row.pill.label = text(row.pill, 12, nil, "CENTER")
	row.pill.label:SetPoint("CENTER")
	row.pill.label:SetWidth(90)
	row.pill.label:SetWordWrap(false)

	row.strip = createStrip(row, STRIP, 12)
	row.strip:SetPoint("LEFT", 258 + X, 0)

	row.bars = {}
	for _, key in ipairs({ "damage", "healing" }) do
		local right = key == "damage" and 472 or 534
		local bar = fill(row, key == "damage" and { 0.80, 0.44, 0.30, 0.8 } or { 0.45, 0.68, 0.42, 0.8 }, "ARTWORK")
		bar:SetPoint("BOTTOMRIGHT", row, "BOTTOMLEFT", right + X, 7)
		bar:SetHeight(2)
		row.bars[key] = bar
	end
	for c = 4, #COLUMNS do
		local col = COLUMNS[c]
		local fs = text(row, 13, C.text, col[5])
		fs:SetPoint("LEFT", col[3] + X, 0)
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

-- Strong verdicts are filled, all others only tinted
local function paintPill(bg, label, verdict)
	local v = ns.VERDICTS[verdict]
	local strong = verdict == "afk" or verdict == "suspect"
	bg:SetVertexColor(v[2], v[3], v[4], strong and 1 or 0.16)
	label:SetText(v[1])
	if strong then label:SetTextColor(0.1, 0.07, 0.05) else label:SetTextColor(v[2], v[3], v[4]) end
	label:SetShadowColor(0, 0, 0, strong and 0 or 0.8)
end

local function drawRow(row, p)
	row.player = p
	local isSelected = p == selected
	row.select:SetShown(isSelected)
	row.line:SetShown(not isSelected)
	row.icon:SetShown(p.class ~= nil)
	if p.class then row.icon:SetAtlas(GetClassAtlas(p.class)) end
	row.name:SetText(p.name)
	row.name:SetTextColor(classColor(p.class))
	local times = ns.TimesSeen(p)
	row.times:SetText(times > 1 and times .. "x" or "")

	paintPill(row.pill.bg, row.pill.label, p.verdict)
	drawStrip(row.strip, current, p.track)

	for key, bar in pairs(row.bars) do
		local top = key == "damage" and current.topDamage or current.topHealing
		bar:SetWidth(math.max(0.1, p[key] / top * 56))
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
		row[key]:SetAlpha(key == "reports" and (p.reports > 0 and 1 or 0.4) or not current.live and p[key] == 0 and 0.35 or 1)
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
local PAD = 16
local MAP_W, MAP_H = DETAIL - PAD * 2, 184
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

-- After the match the same space holds the numbers
local function createFacts(parent)
	local facts = CreateFrame("Frame", nil, parent)
	facts:SetSize(MAP_W, MAP_H)
	facts.tiles = {}
	local gap = 6
	local w, h = (MAP_W - gap * 2) / 3, (MAP_H - gap * 2) / 3
	for i = 1, 9 do
		local tile = CreateFrame("Frame", nil, facts)
		tile:SetSize(w, h)
		tile:SetPoint("TOPLEFT", (i - 1) % 3 * (w + gap), -math.floor((i - 1) / 3) * (h + gap))
		local bg = round(tile, C.bar)
		bg:SetAllPoints()
		tile.value = text(tile, 17, C.text, "CENTER")
		tile.value:SetPoint("TOP", 0, -9)
		tile.value:SetWidth(w - 6)
		tile.value:SetWordWrap(false)
		tile.label = text(tile, 10, C.dim, "CENTER")
		tile.label:SetPoint("BOTTOM", 0, 8)
		tile.label:SetWidth(w - 6)
		tile.label:SetWordWrap(false)
		tile:SetScript("OnLeave", function() GameTooltip:Hide() end)
		tile:SetScript("OnEnter", function(self)
			GameTooltip:SetOwner(self, "ANCHOR_TOP")
			GameTooltip:AddLine(self.label.full or "", 1, 1, 1)
			GameTooltip:Show()
		end)
		facts.tiles[i] = tile
	end
	return facts
end

local function drawFacts(facts, p)
	local list, t = {}, p.track
	local function add(label, value, full) list[#list + 1] = { label, tostring(value), full or label } end
	add(L["Damage"], short(p.damage))
	add(L["Healing"], short(p.healing))
	add(L["HKs"], p.hks, L["Honorable kills"])
	add(L["Kills / deaths"], p.kbs .. " / " .. p.deaths, L["Killing blows / deaths"])
	if t then
		add(L["In combat"], ns.Clock(t.count.F * ns.CONFIG.sampleInterval), L["Seen in combat"])
		add(L["Stood still"], ns.Clock(t.longestIdle), L["Longest stand in sight"])
	end
	for _, stat in ipairs(p.stats) do add(stat.name, stat.value) end
	for i, tile in ipairs(facts.tiles) do
		local entry = list[i]
		tile:SetShown(entry ~= nil)
		if entry then
			tile.label:SetText(entry[1])
			tile.label.full = entry[3]
			tile.value:SetText(entry[2])
			tile.value:SetAlpha((entry[2] == "0" or entry[2] == "0:00" or entry[2] == "0 / 0") and 0.45 or 1)
		end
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
	body.name = text(body, 20)
	body.name:SetPoint("TOPLEFT", PAD, -14)
	body.name:SetWidth(MAP_W - 76)
	body.name:SetWordWrap(false)
	local pill = CreateFrame("Frame", nil, body)
	pill:SetSize(104, 22)
	pill:SetPoint("TOPLEFT", PAD, -43)
	pill.bg = round(pill, C.raised)
	pill.bg:SetAllPoints()
	pill.label = text(pill, 12, nil, "CENTER")
	pill.label:SetPoint("CENTER")
	body.pill = pill
	body.score = display(body, 38, C.text, "RIGHT")
	body.score:SetPoint("TOPRIGHT", -PAD, -14)
	body.scoreLabel = text(body, 10, C.dim, "RIGHT")
	body.scoreLabel:SetPoint("TOPRIGHT", -PAD, -56)
	body.scoreLabel:SetText(L["Suspicion"])

	-- meter with a mark where suspicion begins
	local meter = CreateFrame("Frame", nil, body)
	meter:SetSize(MAP_W, 6)
	meter:SetPoint("TOPLEFT", PAD, -74)
	local meterBg = fill(meter, C.bar)
	meterBg:SetAllPoints()
	meter.fill = meter:CreateTexture(nil, "ARTWORK")
	meter.fill:SetPoint("TOPLEFT") meter.fill:SetPoint("BOTTOMLEFT")
	meter.mark = fill(meter, C.text, "OVERLAY")
	meter.mark:SetSize(2, 12)
	body.meter = meter

	body.summary = text(body, 13, C.text)
	body.summary:SetPoint("TOPLEFT", PAD, -90)
	body.summary:SetWidth(MAP_W)
	body.summary:SetHeight(34)
	body.summary:SetJustifyV("TOP")

	body.map = createMap(body)
	body.map:SetPoint("TOPLEFT", PAD, -130)
	body.facts = createFacts(body)
	body.facts:SetPoint("TOPLEFT", PAD, -130)
	body.strip = createStrip(body, MAP_W, 12)
	body.strip:SetPoint("TOPLEFT", PAD, -326)
	body.shares = text(body, 11, C.dim)
	body.shares:SetPoint("TOPLEFT", PAD, -343)
	body.shares:SetWidth(MAP_W)
	body.shares:SetHeight(28)
	body.shares:SetJustifyV("TOP")
	body.reasons = {}
	for i = 1, 8 do
		local y = -356 - i * 19
		local bar = fill(body, C.red, "BORDER")
		bar:SetPoint("TOPLEFT", PAD, y)
		bar:SetHeight(17)
		local reason, points = text(body, 12), text(body, 12, C.text, "RIGHT")
		reason:SetPoint("TOPLEFT", PAD + 6, y - 2)
		reason:SetWidth(MAP_W - 44)
		reason:SetWordWrap(false)
		points:SetPoint("TOPRIGHT", -PAD - 4, y - 2)
		body.reasons[i] = { reason, points, bar }
	end

	body.report = button(body, L["Report"], MAP_W, 32, function() ns.Report(selected) end, true)
	body.report:SetPoint("BOTTOMLEFT", PAD, 14)
	tooltip(body.report, L["Report"], L["Opens Blizzard's report window. You choose the reason and send it."])
	body.tell = button(body, L["Tell the team"], 134, 32, function() ns.TellTeam() end)
	body.tell:SetPoint("BOTTOMRIGHT", -PAD, 14)
	tooltip(body.tell, L["Tell the team"], L["Puts a short line without names into the chat box. Press Enter to send it, Escape to leave it."])
	body.others = text(body, 11, C.accent, "CENTER")
	body.others:SetPoint("BOTTOMLEFT", PAD, 50)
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
				math.max(120, math.min(255, s[3] * 255 + 30)), math.max(110, math.min(255, s[4] * 255 + 30)), math.max(100, math.min(255, s[5] * 255 + 30)), s[2], share * 100 + 0.5)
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
	paintPill(body.pill.bg, body.pill.label, p.verdict)
	body.score:SetText(p.score)
	body.score:SetTextColor(v[2], v[3], v[4])
	body.meter.fill:SetColorTexture(v[2], v[3], v[4], 1)
	body.meter.fill:SetWidth(math.max(0.1, p.score / 100 * MAP_W))
	body.meter.mark:ClearAllPoints()
	body.meter.mark:SetPoint("CENTER", body.meter, "LEFT", PeonPatrolDB.threshold / 100 * MAP_W, 0)
	body.summary:SetText(ns.Explain(p, current.live))
	body.map:SetShown(current.live == true)
	body.facts:SetShown(not current.live)
	if current.live then drawMap(body.map, p) else drawFacts(body.facts, p) end
	drawStrip(body.strip, current, p.track)
	body.shares:SetText(p.track and shares(p.track) or "")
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
			if r.points > 0 then
				line[2]:SetTextColor(0.96, 0.52, 0.42)
				line[3]:SetColorTexture(0.78, 0.25, 0.18, 0.28)
			else
				line[2]:SetTextColor(0.55, 0.80, 0.62)
				line[3]:SetColorTexture(0.33, 0.60, 0.50, 0.25)
			end
			line[3]:SetWidth(math.max(2, math.min(1, math.abs(r.points) / 50) * MAP_W))
		end
		line[3]:SetShown(r ~= nil)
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
	box:SetSize(20, 20)
	box:SetPoint("LEFT")
	local bg = round(box, C.raised)
	bg:SetAllPoints()
	local mark = dot(box, 12, C.accent)
	mark:SetPoint("CENTER")
	local fs = text(b, 13)
	fs:SetPoint("LEFT", 30, 0)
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
	help:SetPoint("TOPLEFT", 500, -22)
	help:SetText(L["AFK or defending?"])
	local body = text(options, 12, C.dim)
	body:SetPoint("TOPLEFT", 500, -52)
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
			root:CreateButton(matchLabel(match) .. (n > 0 and ("  |cfff29438(%d)|r"):format(n) or ""), function() pickMatch(match) end)
		end
		if #PeonPatrolDB.history == 0 then
			root:CreateButton(L["Show example"], function() pickMatch(ns.TestMatch()) end)
		end
	end)
end

local function createTabs()
	window.tabs = {}
	local x = 16
	for _, t in ipairs({ { "suspects", L["Suspects"] }, { "team", L["My team"] }, { "enemies", L["Enemies"] } }) do
		local b = CreateFrame("Button", nil, window)
		b:SetSize(112, 28)
		b:SetPoint("TOPLEFT", x, -(HEADER + 9))
		b.bg = round(b, C.raised)
		b.bg:SetAllPoints()
		b.label = text(b, 13, C.dim, "CENTER")
		b.label:SetPoint("CENTER")
		b.title = t[2]
		b:SetScript("OnClick", function()
			tab, offset, selected = t[1], 0, nil
			ns.RefreshWindow()
		end)
		window.tabs[t[1]] = b
		x = x + 116
	end
	window.dots = {}
end

-- One dot per teammate, worst first: the whole team at a glance
local function drawDots()
	local team = {}
	for _, p in ipairs(current and current.players or {}) do
		if p.ally then team[#team + 1] = p end
	end
	table.sort(team, function(a, b) return a.score == b.score and a.name < b.name or a.score > b.score end)
	local size = #team > 20 and 5 or 11
	local step = size + (#team > 20 and 2 or 5)
	for i, p in ipairs(team) do
		local d = window.dots[i] or dot(window, size)
		window.dots[i] = d
		local v = ns.VERDICTS[p.verdict]
		d:SetSize(size, size)
		d:SetVertexColor(v[2], v[3], v[4], 1)
		d:ClearAllPoints()
		d:SetPoint("CENTER", window, "TOPLEFT", LIST - 22 - (#team - i) * step, -(HEADER + 23))
		d:Show()
	end
	for i = #team + 1, #window.dots do window.dots[i]:Hide() end
end

local function createHeadings()
	window.headings = {}
	for _, col in ipairs(COLUMNS) do
		local b = CreateFrame("Button", nil, window)
		b:SetSize(col[4], HEADINGS)
		b:SetPoint("TOPLEFT", col[3], -(HEADER + TOOLBAR))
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
	local x = 18
	for _, s in ipairs(STATES) do
		if s[1] ~= "O" then
			local mark = dot(window, 9, { s[3], s[4], s[5] })
			mark:SetPoint("BOTTOMLEFT", x, 14)
			local fs = text(window, 11, C.dim)
			fs:SetPoint("BOTTOMLEFT", x + 15, 12)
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
	icon:SetSize(30, 30)
	icon:SetPoint("LEFT", 10, 0)
	local title = display(header, 18)
	title:SetPoint("LEFT", 50, 0)
	title:SetText("Peon Patrol")
	window.info = text(header, 12, C.dim)
	window.info:SetPoint("LEFT", 184, 0)

	local close = iconButton(header, "\195\151", function() window:Hide() end)
	close:SetPoint("RIGHT", -10, 0)
	local stripe = fill(header, C.accent, "ARTWORK")
	stripe:SetPoint("BOTTOMLEFT") stripe:SetPoint("BOTTOMRIGHT") stripe:SetHeight(2)
	local settings = button(header, L["Settings"], 104, 26, function() options:SetShown(not options:IsShown()) end)
	settings:SetPoint("RIGHT", -44, 0)
	window.picker = button(header, L["Matches"], 104, 26, openMatchMenu)
	window.picker:SetPoint("RIGHT", -154, 0)

	createTabs()
	createHeadings()
	createLegend()

	window.list = CreateFrame("Frame", nil, window)
	window.list:SetPoint("TOPLEFT", 0, -(HEADER + TOOLBAR + HEADINGS))
	window.list:SetSize(LIST, VISIBLE * ROW)
	window.list:EnableMouseWheel(true)
	window.list:SetScript("OnMouseWheel", function(_, delta)
		offset = offset - delta * 3
		ns.RefreshWindow()
	end)
	window.empty = text(window.list, 13, C.dim, "CENTER")
	window.empty:SetPoint("CENTER")
	window.empty:SetWidth(420)
	window.thumb = fill(window.list, { 0.42, 0.37, 0.32, 1 }, "ARTWORK")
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
		b.bg:SetShown(active)
	end
	drawDots()
	for key, b in pairs(window.headings) do
		b.label:SetTextColor(unpack(key == sortKey and C.accent or C.dim))
	end
	if current then
		local result = current.live and "" or (current.won and "|cff73b39e" .. L["Won"] .. "|r   " or "")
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
local LISTTOP = HEADER + TOOLBAR
local STEPS = { -- title, text, highlighted area (x, y, width, height), card position
	{ L["Welcome to Peon Patrol"], L["TUTORIAL1"], nil, 300, -190 },
	{ L["The list"], L["TUTORIAL2"], { 6, LISTTOP, 246, 392 }, 280, -190 },
	{ L["The colour strip"], L["TUTORIAL3"], { 250, LISTTOP, 166, 392 }, 440, -190 },
	{ L["Look before you report"], L["TUTORIAL4"], { LIST, HEADER, DETAIL, HEIGHT - HEADER }, 240, -190 },
	{ L["During the match"], L["TUTORIAL5"], nil, 300, -190 },
	{ L["Share reports?"], L["TUTORIAL6"], { 612, LISTTOP, 50, 392 }, 210, -190 },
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
	local edge = round(card, C.accent, "BACKGROUND", 0)
	edge:SetAllPoints()
	local bg = round(card, C.panel, "BACKGROUND", 1)
	bg:SetPoint("TOPLEFT", 2, -2) bg:SetPoint("BOTTOMRIGHT", -2, 2)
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
