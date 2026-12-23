-- Result window
local _, ns = ...
local L = ns.L

local ROW_HEIGHT, WIDTH, HEIGHT = 24, 720, 430
local COLUMNS = { -- key, title, x, width, alignment
	{ "name", L["Player"], 6, 170, "LEFT" },
	{ "score", L["Suspicion"], 180, 60, "RIGHT" },
	{ "damage", L["Damage"], 245, 70, "RIGHT" },
	{ "healing", L["Healing"], 320, 70, "RIGHT" },
	{ "hks", L["HKs"], 388, 42, "RIGHT" },
	{ "objectives", L["Objectives"], 432, 64, "RIGHT" },
	{ "still", L["Idle"], 500, 62, "RIGHT" },
}

local window, rows, current = nil, {}, nil

local function short(n)
	if n >= 1e6 then return ("%.1fM"):format(n / 1e6) end
	if n >= 1e4 then return ("%.1fk"):format(n / 1e3) end
	return tostring(n)
end

local function scoreColor(score)
	if score >= 80 then return 1, 0.2, 0.2 end
	if score >= PeonPatrolDB.threshold then return 1, 0.6, 0.1 end
	return 0.5, 0.9, 0.5
end

local function showTooltip(row)
	local p = row.player
	if not p then return end
	GameTooltip:SetOwner(row, "ANCHOR_RIGHT")
	GameTooltip:AddLine(p.name)
	GameTooltip:AddDoubleLine(L["Killing blows / deaths"], p.kbs .. " / " .. p.deaths, 1, 1, 1, 1, 1, 1)
	for _, s in ipairs(p.stats) do
		GameTooltip:AddDoubleLine(s.name, tostring(s.value), 1, 1, 1, 1, 1, 1)
	end
	GameTooltip:AddLine(" ")
	GameTooltip:AddLine((L["Score: %d / 100"]):format(p.score))
	for _, r in ipairs(p.reasons) do
		local sign = r.points > 0 and "+" or ""
		local red = r.points > 0
		GameTooltip:AddDoubleLine(r.text, r.points ~= 0 and (sign .. r.points) or "",
			1, 1, 1, red and 1 or 0.4, red and 0.4 or 1, 0.4)
	end
	if not p.track then
		GameTooltip:AddLine(L["No movement data."], 0.6, 0.6, 0.6)
	end
	GameTooltip:Show()
end

local function getRow(i)
	local row = rows[i]
	if row then return row end
	row = CreateFrame("Frame", nil, window.content)
	row:SetSize(WIDTH - 50, ROW_HEIGHT)
	row:SetPoint("TOPLEFT", 0, -(i - 1) * ROW_HEIGHT)
	row:EnableMouse(true)
	row:SetScript("OnEnter", showTooltip)
	row:SetScript("OnLeave", function() GameTooltip:Hide() end)

	row.bg = row:CreateTexture(nil, "BACKGROUND")
	row.bg:SetAllPoints()
	row.bg:SetColorTexture(1, 1, 1, i % 2 == 0 and 0.06 or 0.02)

	row.cells = {}
	for _, c in ipairs(COLUMNS) do
		local fs = row:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
		fs:SetPoint("LEFT", c[3], 0)
		fs:SetWidth(c[4])
		fs:SetJustifyH(c[5])
		fs:SetWordWrap(false)
		row.cells[c[1]] = fs
	end

	row.report = CreateFrame("Button", nil, row, "UIPanelButtonTemplate")
	row.report:SetSize(85, 20)
	row.report:SetPoint("RIGHT", -4, 0)
	row.report:SetScript("OnClick", function() ns.Report(row.player) end)
	rows[i] = row
	return row
end

local function makeCheck(label, key, x)
	local cb = CreateFrame("CheckButton", nil, window, "UICheckButtonTemplate")
	cb:SetSize(24, 24)
	cb:SetPoint("BOTTOMLEFT", x, 10)
	local text = cb:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
	text:SetPoint("LEFT", cb, "RIGHT", 2, 0)
	text:SetText(label)
	cb:SetScript("OnShow", function(self) self:SetChecked(PeonPatrolDB[key]) end)
	cb:SetScript("OnClick", function(self)
		PeonPatrolDB[key] = self:GetChecked() and true or false
		ns.RefreshWindow()
	end)
	cb:SetChecked(PeonPatrolDB[key])
end

local function createWindow()
	window = CreateFrame("Frame", "PeonPatrolFrame", UIParent, "BasicFrameTemplateWithInset")
	window:Hide()
	window:SetSize(WIDTH, HEIGHT)
	window:SetFrameStrata("HIGH") -- the report window sits above this
	window:SetToplevel(true)
	window:SetClampedToScreen(true)
	window:SetMovable(true)
	window:EnableMouse(true)
	window:RegisterForDrag("LeftButton")
	window:SetScript("OnDragStart", window.StartMoving)
	window:SetScript("OnDragStop", function(self)
		self:StopMovingOrSizing()
		local point, _, relPoint, x, y = self:GetPoint(1)
		PeonPatrolDB.pos = { point, relPoint, x, y }
	end)
	local pos = PeonPatrolDB.pos
	if pos then
		window:SetPoint(pos[1], UIParent, pos[2], pos[3], pos[4])
	else
		window:SetPoint("CENTER")
	end
	tinsert(UISpecialFrames, "PeonPatrolFrame") -- close with Escape

	local title = window:CreateFontString(nil, "OVERLAY", "GameFontNormal")
	title:SetPoint("TOP", 0, -5)
	title:SetText("Peon Patrol")

	window.info = window:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
	window.info:SetPoint("TOPLEFT", 14, -32)

	for _, c in ipairs(COLUMNS) do
		local fs = window:CreateFontString(nil, "ARTWORK", "GameFontNormalSmall")
		fs:SetPoint("TOPLEFT", 12 + c[3], -54)
		fs:SetWidth(c[4])
		fs:SetJustifyH(c[5])
		fs:SetText(c[2])
	end

	local scroll = CreateFrame("ScrollFrame", nil, window, "UIPanelScrollFrameTemplate")
	scroll:SetPoint("TOPLEFT", 12, -70)
	scroll:SetPoint("BOTTOMRIGHT", -34, 40)
	window.content = CreateFrame("Frame", nil, scroll)
	window.content:SetSize(WIDTH - 50, 1)
	scroll:SetScrollChild(window.content)

	window.empty = window:CreateFontString(nil, "ARTWORK", "GameFontDisable")
	window.empty:SetPoint("CENTER")

	makeCheck(L["Show everyone"], "showAll", 12)
	makeCheck(L["Include enemies"], "showEnemies", 190)
	makeCheck(L["Open after each battleground"], "autoShow", 370)
end

function ns.RefreshWindow()
	if not window or not window:IsShown() then return end
	local db, shown = PeonPatrolDB, 0
	if current then
		window.info:SetText((L["%s, %s, %d:%02d long"]):format(current.map, current.time,
			math.floor(current.duration / 60), current.duration % 60))
		for _, p in ipairs(current.players) do
			if (p.ally or db.showEnemies) and (db.showAll or (p.score >= db.threshold and not p.isPlayer)) then
				shown = shown + 1
				local row = getRow(shown)
				row.player = p
				local cells = row.cells
				local color = p.class and RAID_CLASS_COLORS[p.class]
				cells.name:SetText(p.name)
				cells.name:SetTextColor(color and color.r or 1, color and color.g or 1, color and color.b or 1)
				cells.score:SetText(p.late and L["late"] or p.score)
				cells.score:SetTextColor(scoreColor(p.score))
				cells.damage:SetText(short(p.damage))
				cells.healing:SetText(short(p.healing))
				cells.hks:SetText(p.hks)
				cells.objectives:SetText(p.objectives)
				cells.still:SetText(p.stillPct and (p.stillPct .. " %") or "-")
				row.report:SetShown(not p.isPlayer)
				row.report:SetText(p.reported and L["Reported"] or L["Report"])
				row.report:SetEnabled(not p.reported)
				row:Show()
			end
		end
	else
		window.info:SetText("")
	end
	for i = shown + 1, #rows do rows[i]:Hide() end
	window.content:SetHeight(math.max(1, shown * ROW_HEIGHT))
	window.empty:SetText(current and L["Nobody looks suspicious."] or L["No battleground checked yet."])
	window.empty:SetShown(shown == 0)
end

function ns.ShowWindow(result)
	if not window then createWindow() end
	current = result or PeonPatrolDB.last
	window:Show()
	ns.RefreshWindow()
end

function ns.ToggleWindow()
	if window and window:IsShown() then window:Hide() else ns.ShowWindow() end
end
