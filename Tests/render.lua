-- Draws the real window as HTML: lua5.1 Tests/render.lua deDE [player|settings] > window.html
local stub = dofile("Tests/stub.lua")
C_Map.GetMapArtLayers = function() end
C_Map.GetMapArtLayerTextures = function() end
C_ChatInfo = { RegisterAddonMessagePrefix = function() end }
local ns = {}
stub.load(ns)
PeonPatrolDB.share = true
ns.ShowWindow(ns.TestMatch())
if arg[2] == "settings" then
	for _, f in ipairs(stub.frames) do
		if f.scripts.OnShow and f.level and f.level > 50 then f:Show() end
	end
elseif arg[2] and arg[2]:match("^step") then
	ns.StartTutorial()
	for _ = 2, tonumber(arg[2]:match("%d")) do
		for _, f in ipairs(stub.frames) do if f.label and (f.label.text == "Next" or f.label.text == "Weiter") then f.scripts.OnClick(f) break end end
	end
elseif arg[2] then
	for _, f in ipairs(stub.frames) do -- the team tab, then the player
		for _, c in ipairs(f.children) do
			if c.text and c.text:match("^M[ye][ i][tn]") and f.scripts.OnClick then f.scripts.OnClick(f) end
		end
	end
	for _, f in ipairs(stub.frames) do if f.player and f.player.name == arg[2] then f.scripts.OnClick(f) break end end
end

local X = { LEFT = 0, CENTER = 0.5, RIGHT = 1 }
local function part(point)
	local h = point:match("LEFT") or point:match("RIGHT") or "CENTER"
	local v = point:match("TOP") or point:match("BOTTOM") or "CENTER"
	return X[h], v == "TOP" and 0 or v == "BOTTOM" and 1 or 0.5
end
local rect
function rect(r)
	if r == UIParent then return 0, 0, r.w, r.h end
	if r.rect then return unpack(r.rect) end
	local xs, ys = {}, {}
	for _, p in ipairs(r.points) do
		local rx, ry, rw, rh = rect(p[2])
		local ax, ay = part(p[1])
		local bx, by = part(p[3])
		xs[#xs + 1], ys[#ys + 1] = { ax, rx + bx * rw + p[4] }, { ay, ry + by * rh - p[5] }
	end
	local function solve(list, size)
		size = size or 0
		for i = 2, #list do
			if list[i][1] ~= list[1][1] then
				size = (list[i][2] - list[1][2]) / (list[i][1] - list[1][1])
			end
		end
		return list[1][2] - list[1][1] * size, size
	end
	assert(#r.points > 0, "a shown " .. r.kind .. " has no anchor: " .. tostring(r.text))
	local x, w = solve(xs, r.w)
	local y, h = solve(ys, r.h)
	r.rect = { x, y, w, h }
	return x, y, w, h
end
local out = {}
local function color(c) return ("rgba(%d,%d,%d,%.2f)"):format(c[1] * 255, c[2] * 255, c[3] * 255, c[4] or 1) end
local function draw(r, level, alpha)
	if not r.shown then return end
	alpha = alpha * (r.alpha or 1)
	level = r.kind == "frame" and (r.level or level + 1) or level
	if r.kind ~= "frame" and r.layer ~= 9 and r.kind ~= "mask" then
		local x, y, w, h = rect(r)
		local z = level * 20 + (r.layer or 0) * 2 + (r.sub or 0)
		if r.kind == "text" and r.text and r.text ~= "" then
			local ax, ay = part(r.points[1][1])
			local t = r.text:gsub("<", "&lt;"):gsub("|cff(%x%x%x%x%x%x)", "<span style='color:#%1'>"):gsub("|r", "</span>"):gsub("\n", "<br>")
			local place = r.w and ("width:%.1fpx;text-align:%s;"):format(w, (r.justify or "center"):lower()) or "white-space:nowrap;"
			if tostring(r.font):match("Title") then place = place .. "font-family:Alfa;font-weight:400;" end
			if r.shadow == 0 then place = place .. "text-shadow:none;" end
			if r.nowrap then place = place .. "white-space:nowrap;overflow:hidden;" end
			out[#out + 1] = ("<div style='left:%.1fpx;top:%.1fpx;%sz-index:%d;opacity:%.2f;font-size:%dpx;color:%s;line-height:%.2f;transform:translate(%d%%,%d%%)'>%s</div>"):format(
				r.w and x or x, r.h and y or y, place, z, alpha, r.size, color(r.color), 1.2 + (r.spacing or 0) / r.size, r.w and 0 or -ax * 100, r.h and 0 or -ay * 100, t)
		elseif r.kind == "texture" then
			local style = r.color and "background:" .. color(r.color) or ""
			local inner = ""
			local shape = tostring(r.texture):match("Media\\(%a+)$")
			if shape == "Round" then style = style .. ";border-radius:6px"
			elseif shape == "Dot" then style = style .. ";border-radius:50%"
			elseif shape == "Icon" then style = "background:url(ICON) center/cover"
			elseif r.atlas then
				local c = RAID_CLASS_COLORS[r.atlas:match("%-(.*)"):upper()]
				style = "border-radius:50%;background:" .. color({ c.r, c.g, c.b })
			end
			out[#out + 1] = ("<div style='left:%.2fpx;top:%.2fpx;width:%.2fpx;height:%.2fpx;z-index:%d;opacity:%.2f;%s'>%s</div>"):format(x, y, w, h, z, alpha, style, inner)
		end
	end
	for _, c in ipairs(r.children) do draw(c, level, alpha) end
end
for _, c in ipairs(UIParent.children) do draw(c, 1, 1) end
print("<!doctype html><meta charset=utf-8><style>FONT body{margin:0;background:#000}div{position:absolute;font-family:Bar,sans-serif;font-weight:500;text-shadow:1px 1px 0 rgba(0,0,0,.7)}</style>" .. table.concat(out, "\n"))
