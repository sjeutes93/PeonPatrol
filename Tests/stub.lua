-- Just enough of the game to run the addon outside of it. Frames remember their
-- size, anchors and colours, so Tests/render.lua can draw them.
local M = { frames = {}, timers = {} }
local LAYER = { BACKGROUND = 0, BORDER = 1, ARTWORK = 2, OVERLAY = 3, HIGHLIGHT = 9 }
local Region = {}
Region.__index = Region
local function new(kind, parent)
	local r = setmetatable({ kind = kind, parent = parent, points = {}, shown = true, scripts = {}, events = {}, children = {} }, Region)
	if parent and parent.children then table.insert(parent.children, r) end
	return r
end
function Region:SetPoint(point, a, b, c, d)
	local rel, relPoint, x, y = self.parent, point, 0, 0
	if type(a) == "number" then x, y = a, b
	elseif type(a) == "table" then
		rel = a
		if type(b) == "string" then relPoint, x, y = b, c or 0, d or 0 else x, y = b or 0, c or 0 end
	end
	self.points[#self.points + 1] = { point, rel, relPoint, x, y }
end
function Region:SetAllPoints(rel) self:SetPoint("TOPLEFT", rel or self.parent, "TOPLEFT", 0, 0) self:SetPoint("BOTTOMRIGHT", rel or self.parent, "BOTTOMRIGHT", 0, 0) end
function Region:ClearAllPoints() self.points = {} end
function Region:GetPoint() return "CENTER", nil, "CENTER", 0, 0 end
function Region:GetCenter() return 0, 0 end
function Region:SetSize(w, h) self.w, self.h = w, h end
function Region:SetWidth(w) assert(w) self.w = w end
function Region:SetHeight(h) assert(h) self.h = h end
function Region:GetWidth() return self.w or 140 end
function Region:GetEffectiveScale() return 1 end
function Region:Show() local was = self.shown self.shown = true if not was and self.scripts.OnShow then self.scripts.OnShow(self) end end
function Region:Hide() self.shown = false end
function Region:SetShown(v) assert(type(v) == "boolean", "SetShown needs a boolean") if v then self:Show() else self:Hide() end end
function Region:IsShown() return self.shown end
function Region:SetText(t) assert(t ~= nil) self.text = tostring(t) end
function Region:SetFont(font, size) self.font, self.size = font, size end
function Region:SetVertexColor(r, g, b, a) assert(r and g and b) self.color = { r, g, b, a or 1 } end
function Region:SetTextureSliceMargins() end
function Region:SetShadowColor(_, _, _, a) self.shadow = a end
function Region:SetTextColor(r, g, b) assert(r and g and b) self.color = { r, g, b, 1 } end
function Region:SetColorTexture(r, g, b, a) assert(r and g and b) self.color = { r, g, b, a or 1 } end
function Region:SetAtlas(a) assert(a) self.atlas = a end
function Region:SetTexture(t) self.texture = t end
function Region:SetJustifyH(j) self.justify = j end
function Region:SetJustifyV(j) self.justifyV = j end
function Region:SetWordWrap(v) self.nowrap = not v end
function Region:SetSpacing(v) self.spacing = v end
function Region:SetAlpha(a) self.alpha = a end
function Region:SetFrameLevel(l) self.level = l end
function Region:GetFrameLevel() return self.level or 1 end
function Region:SetScript(e, f) self.scripts[e] = f end
function Region:HookScript(e, f) local old = self.scripts[e] self.scripts[e] = function(...) if old then old(...) end f(...) end end
function Region:RegisterEvent(e) self.events[e] = true end
function Region:UnregisterEvent(e) self.events[e] = nil end
function Region:CreateTexture(_, layer, _, sub) local r = new("texture", self) r.layer, r.sub = LAYER[layer or "ARTWORK"], sub return r end
function Region:CreateFontString(_, layer) local r = new("text", self) r.layer = LAYER[layer or "ARTWORK"] return r end
function Region:CreateMaskTexture() return new("mask", self) end
for _, name in ipairs({ "SetShadowOffset", "SetEnabled", "EnableMouse", "EnableMouseWheel", "SetFrameStrata",
	"SetToplevel", "SetClampedToScreen", "SetMovable", "RegisterForDrag", "StartMoving", "StopMovingOrSizing", "SetScale", "SetClipsChildren",
	"ClearUnits", "FinalizeUnits", "SetUiMapID", "AddUnit", "SetHighlightTexture", "AddMaskTexture", "SetOwner", "AddLine", "AddDoubleLine" }) do
	Region[name] = function() end
end

function CreateFrame(kind, _, parent) local f = new("frame", parent) f.frameType = kind M.frames[#M.frames + 1] = f return f end
UIParent, Minimap, GameTooltip = CreateFrame("Frame"), CreateFrame("Frame"), CreateFrame("Frame")
UIParent.w, UIParent.h = 980, 640
UISpecialFrames, SlashCmdList, STANDARD_TEXT_FONT = {}, {}, "font"
tinsert, date, time = table.insert, os.date, os.time
function wipe(t) for k in pairs(t) do t[k] = nil end return t end
unpack = unpack or table.unpack
local function rgb(r, g, b) return { r = r, g = g, b = b } end
RAID_CLASS_COLORS = { WARRIOR = rgb(.78, .61, .43), PRIEST = rgb(1, 1, 1), MAGE = rgb(.25, .78, .92), ROGUE = rgb(1, .96, .41), HUNTER = rgb(.67, .83, .45),
	DRUID = rgb(1, .49, .04), PALADIN = rgb(.96, .55, .73), SHAMAN = rgb(0, .44, .87), WARLOCK = rgb(.53, .53, .93) }
function GetClassAtlas(c) return "classicon-" .. c:lower() end
function GetLocale() return arg[1] or "enUS" end
function AbbreviateNumbers(n) return n end
function UnitExists() return true end
function GetCursorPosition() return 0, 0 end
C_Timer = { After = function(_, f) M.timers[#M.timers + 1] = f end, NewTicker = function() return { Cancel = function() end } end }
Enum = { PvPMatchState = { Waiting = 1, StartUp = 2, Engaged = 3, Complete = 5 }, ReportType = { PvPScoreboard = 14 }, SendReportResult = { Success = 0 } }
MenuUtil = { CreateContextMenu = function(owner, generator)
	M.menu = {}
	generator(owner, { CreateTitle = function() end, CreateButton = function(_, label, f) table.insert(M.menu, { label, f }) end })
end }
C_Map = { GetBestMapForUnit = function() return 1 end, GetMapArtLayers = function() return { { layerWidth = 1002, layerHeight = 668, tileWidth = 256, tileHeight = 256 } } end,
	GetMapArtLayerTextures = function() return { 1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12 } end }

function M.load(ns)
	for line in io.lines("PeonPatrol.toc") do
		if line:match("%.lua%s*$") then assert(loadfile((line:gsub("%s+$", ""))))("PeonPatrol", ns) end
	end
	for _, f in ipairs(M.frames) do
		if f.events.ADDON_LOADED then M.fire = function(...) f.scripts.OnEvent(f, ...) end end
	end
	M.fire("ADDON_LOADED", "PeonPatrol")
end
return M
