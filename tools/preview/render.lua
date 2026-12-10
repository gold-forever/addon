-- The preview's output: what the addon drew (widgets.lua), laid out (layout.lua), as JSON (every region with
-- what it was given and where it lands) and as a self-contained HTML page that draws it with CSS.
--
-- What the page approximates, and how:
--   * icons (Interface\Icons\<name>, or a file ID this file knows) come from wow.zamimg.com, as the site's do;
--   * the addon's own textures (GoldForever\Media\*.tga) are decoded and embedded, tinted by the vertex colour;
--   * the addon's fonts (Roboto, Exo 2) are embedded; the client's Friz Quadrata is drawn in a serif;
--   * any other Blizzard texture or atlas is a flat stand-in of its colour (listed as "approximated").

local Layout = dofile(PREVIEW_DIR .. "/layout.lua")
local PNG = dofile(PREVIEW_DIR .. "/png.lua")

local R = {}

local MARGIN = 24
local ZAMIMG = "https://wow.zamimg.com/images/wow/icons/large/%s.jpg"
-- File IDs the client gives for icons (GetProfessionInfo's, a texture's), by icon name.
local FILE_IDS = { [136240] = "trade_alchemy", [136249] = "trade_tailoring", [136244] = "trade_engraving", [136248] = "trade_mining", [134400] = "inv_misc_questionmark" }
local COINS = { goldicon = "#f2c94c", silvericon = "#c0c0c8", coppericon = "#c87533" }

local function read(path)
	local f = io.open(path, "rb")
	if not f then
		return nil
	end
	local s = f:read("*a")
	f:close()
	return s
end

-- Colours ---------------------------------------------------------------------------------------------

local function clamp(v)
	return math.max(0, math.min(1, tonumber(v) or 1))
end
local function css(c, alpha)
	c = c or { 1, 1, 1, 1 }
	return string.format("rgba(%d,%d,%d,%.3f)", clamp(c[1]) * 255 + 0.5, clamp(c[2]) * 255 + 0.5, clamp(c[3]) * 255 + 0.5, clamp(c[4] or 1) * (alpha or 1))
end
local function hex(c)
	return string.format("#%02x%02x%02x", clamp(c[1]) * 255 + 0.5, clamp(c[2]) * 255 + 0.5, clamp(c[3]) * 255 + 0.5)
end

local function esc(s)
	return (tostring(s):gsub("&", "&amp;"):gsub("<", "&lt;"):gsub(">", "&gt;"):gsub('"', "&quot;"))
end

-- Textures ---------------------------------------------------------------------------------------------

local media = {} -- the addon's own textures, by lower-cased path: a data URI, or false
local function mediaUri(path)
	if media[path] ~= nil then
		return media[path] or nil
	end
	local rel = path:match("^interface/addons/(.*)$")
	local file = rel and (REPO_DIR .. "/" .. rel)
	local bytes = file and (read(file) or read(file .. ".tga"))
	local png = bytes and PNG.fromTga(bytes)
	if png then
		-- Each image once in the page, as a CSS variable the regions name.
		media.n = (media.n or 0) + 1
		media.list = media.list or {}
		local var = "--m" .. media.n
		media.list[#media.list + 1] = var .. ":url(data:image/png;base64," .. PNG.base64(png) .. ")"
		media[path] = "var(" .. var .. ")"
	else
		media[path] = false
	end
	return media[path] or nil
end

local function iconName(file)
	if type(file) == "number" then
		return FILE_IDS[file]
	end
	local p = file:lower():gsub("\\", "/")
	return p:match("^interface/icons/([^/%.]+)")
end

-- What a texture file is: { kind = "solid" | "image" | "media" | "approx", url }.
local function source(file)
	if type(file) == "number" then
		local name = FILE_IDS[file]
		return name and { kind = "image", url = ZAMIMG:format(name) } or { kind = "approx", what = "file ID " .. file }
	end
	local p = file:lower():gsub("\\", "/"):gsub("%.blp$", "")
	if p:match("white8x8$") or p:match("^interface/buttons/white") then
		return { kind = "solid" }
	end
	local icon = iconName(file)
	if icon then
		return { kind = "image", url = ZAMIMG:format(icon) }
	end
	if p:match("^interface/addons/") then
		local uri = mediaUri(p)
		if uri then
			return { kind = "media", url = uri }
		end
	end
	return { kind = "approx", what = file }
end

-- Text: the client's markup as HTML ------------------------------------------------------------------

local function inlineTexture(spec, size)
	local path, h, w = spec:match("^([^:]+):?(%-?%d*):?(%-?%d*)")
	h = tonumber(h) or 0
	w = tonumber(w) or 0
	h = h > 0 and h or size
	w = w > 0 and w or h
	local p = path:lower():gsub("\\", "/")
	local coin = p:match("ui%-(%a+icon)$")
	if COINS[coin or ""] then
		return string.format('<i class="coin" style="width:%.1fpx;height:%.1fpx;background:%s"></i>', w * 0.8, h * 0.8, COINS[coin])
	end
	local s = source(path)
	if s.kind == "image" then
		return string.format('<img src="%s" style="width:%dpx;height:%dpx;vertical-align:middle">', s.url, w, h)
	end
	return string.format('<i class="approx" style="width:%dpx;height:%dpx"></i>', w, h)
end

function R.markup(text, size)
	local out, open = {}, 0
	local i = 1
	while i <= #text do
		local c = text:sub(i, i)
		if c == "|" then
			local nxt = text:sub(i + 1, i + 1)
			if nxt == "c" and text:sub(i + 2, i + 9):match("^%x%x%x%x%x%x%x%x$") then
				out[#out + 1] = '<span style="color:#' .. text:sub(i + 4, i + 9) .. '">'
				open = open + 1
				i = i + 10
			elseif nxt == "r" then
				if open > 0 then
					out[#out + 1] = "</span>"
					open = open - 1
				end
				i = i + 2
			elseif nxt == "T" then
				local close = text:find("|t", i + 2, true)
				out[#out + 1] = inlineTexture(text:sub(i + 2, (close or #text + 1) - 1), size)
				i = (close or #text) + 2
			elseif nxt == "A" then
				local close = text:find("|a", i + 2, true)
				out[#out + 1] = string.format('<i class="approx" style="width:%dpx;height:%dpx"></i>', size, size)
				i = (close or #text) + 2
			elseif nxt == "n" then
				out[#out + 1] = "<br>"
				i = i + 2
			elseif nxt == "|" then
				out[#out + 1] = "|"
				i = i + 2
			elseif nxt == "H" then
				local close = text:find("|h", i + 2, true)
				i = (close or #text) + 2 -- a link's target; its text follows, ended by |h
			elseif nxt == "h" then
				i = i + 2
			else
				out[#out + 1] = "|"
				i = i + 1
			end
		elseif c == "\n" then
			out[#out + 1] = "<br>"
			i = i + 1
		else
			local j = text:find("[|\n]", i) or (#text + 1)
			out[#out + 1] = esc(text:sub(i, j - 1))
			i = j
		end
	end
	out[#out + 1] = string.rep("</span>", open)
	return table.concat(out)
end

local FONTS = {
	["roboto-regular"] = { "GF Roboto", 400, "Roboto-Regular.ttf" },
	["roboto-medium"] = { "GF Roboto", 500, "Roboto-Medium.ttf" },
	["exo2-regular"] = { "GF Exo2", 400, "Exo2-Regular.ttf" },
	["exo2-semibold"] = { "GF Exo2", 600, "Exo2-SemiBold.ttf" },
}
local function fontOf(file)
	local base = file and tostring(file):lower():gsub("\\", "/"):match("([^/]+)%.ttf$")
	local f = base and FONTS[base]
	if f then
		return string.format("font-family:'%s';font-weight:%d", f[1], f[2]), f
	end
	return "font-family:'Friz Quadrata TT','Palatino Linotype',Georgia,serif;font-weight:400", nil
end

-- Collecting what is drawn ------------------------------------------------------------------------------

local function ancestors(st)
	local list = {}
	local p = st.parent
	while p do
		list[#list + 1] = p
		p = p.parent
	end
	return list
end

local function alphaOf(st)
	local a = 1
	while st do
		a = a * (st.alpha or 1)
		st = st.parent
	end
	return a
end

-- The frame a region belongs to (itself for a frame) and its window: the ancestor right under UIParent.
local function owner(st)
	if st.kind == "Texture" or st.kind == "FontString" or st.kind == "MaskTexture" or st.kind == "Line" then
		return st.parent
	end
	return st
end
local function windowOf(st)
	local w = owner(st)
	while w and w.parent and not w.parent.screen do
		w = w.parent
	end
	return w
end

local function intersect(a, b)
	return { left = math.max(a.left, b.left), top = math.max(a.top, b.top), right = math.min(a.right, b.right), bottom = math.min(a.bottom, b.bottom) }
end

local function round(v)
	return v and math.floor(v * 100 + 0.5) / 100
end

local function anchorsOf(st)
	local out = {}
	for _, p in ipairs(st.points) do
		local rel = p.rel and (p.rel.name or (p.rel.screen and "screen") or ("#" .. tostring(p.rel.n)))
		out[#out + 1] = { point = p.point, relativeTo = rel, relativePoint = p.relPoint, x = p.x, y = p.y }
	end
	return out
end

-- Whether a region of a button shows: its normal texture unless disabled (then its disabled one), never its
-- pushed or highlight textures (no mouse in a picture).
local function buttonPartShown(st)
	local part = st.buttonPart
	if not part or part == "barTexture" or part == "thumbTexture" or part == "checkedTexture" and st.parent.checked then
		return true
	end
	local b = st.parent
	if part == "normalTexture" then
		return not (b.disabled and b.disabledTexture and b.disabledTexture.file)
	end
	if part == "disabledTexture" then
		return b.disabled == true
	end
	return false
end

local function ref(st)
	return st and (st.name or (st.screen and "UIParent") or ("#" .. st.n))
end

local lineRegion

-- What a widget was given, and where it lands (rect, nil where it is not placed).
local function record(W, st)
	local frame = owner(st)
	local rect = W.rect(st)
	local r = {
		n = st.n, kind = st.kind, name = st.name, parent = ref(st.parent), shown = st.shown, visible = W.visible(st),
		strata = frame and W.strata(frame), level = frame and W.frameLevel(frame), layer = st.layer, sublevel = st.sublevel,
		rect = rect and { left = round(rect.left), top = round(rect.top), width = round(rect.right - rect.left), height = round(rect.bottom - rect.top) },
		size = (st.width or st.height) and { width = st.width, height = st.height }, anchors = anchorsOf(st), alpha = round(alphaOf(st)), ownAlpha = st.alpha, scale = st.scale,
		clips = st.clips, scrollChild = ref(st.scrollChild), disabled = st.disabled,
	}
	if st.kind == "Texture" then
		r.texture = st.file
		r.atlas = st.atlas
		r.color = st.colorTexture
		r.vertex = st.vertex
		r.texCoord = st.texCoord
		r.gradient = st.gradient
		r.blend = st.blend
		r.desaturated = st.desaturated
	elseif st.kind == "FontString" or st.kind == "EditBox" then
		r.text = st.text
		r.font = st.font
		r.color = st.color
		r.justifyH, r.justifyV = st.justifyH, st.justifyV
		r.wrap = st.wrap ~= false and st.kind == "FontString"
		r.shadow = st.shadowColor and { color = st.shadowColor, offset = st.shadowOffset }
		r.constrained = st.width ~= nil or #st.points > 1
		r.insets = st.insets
	end
	if st.backdrop then
		r.backdrop = { bgFile = st.backdrop.bgFile, edgeFile = st.backdrop.edgeFile, edgeSize = st.backdrop.edgeSize, insets = st.backdrop.insets,
			color = st.backdropColor, borderColor = st.backdropBorderColor }
	end
	return r
end

-- A line's ends on the screen: a point of its parent's rectangle and an offset, y up.
local POINT_X = { LEFT = 0, TOPLEFT = 0, BOTTOMLEFT = 0, CENTER = 0.5, TOP = 0.5, BOTTOM = 0.5, RIGHT = 1, TOPRIGHT = 1, BOTTOMRIGHT = 1 }
local POINT_Y = { TOP = 0, TOPLEFT = 0, TOPRIGHT = 0, CENTER = 0.5, LEFT = 0.5, RIGHT = 0.5, BOTTOM = 1, BOTTOMLEFT = 1, BOTTOMRIGHT = 1 }
local function lineEnd(pr, e)
	return pr.left + (pr.right - pr.left) * (POINT_X[e.point] or 0) + e.x, pr.top + (pr.bottom - pr.top) * (POINT_Y[e.point] or 0) - e.y
end

-- A shown line (the client's Line, a sparkline's segment) as a region, its rectangle the ends' box.
lineRegion = function(W, st)
	local parent = st.parent
	if not (st.lineStart and st.lineEnd and W.visible(st) and parent and W.visible(parent)) then
		return nil
	end
	local pr = W.rect(parent)
	if not pr or alphaOf(st) <= 0.001 then
		return nil
	end
	local x1, y1 = lineEnd(pr, st.lineStart)
	local x2, y2 = lineEnd(pr, st.lineEnd)
	local r = record(W, st)
	r.rect = { left = round(math.min(x1, x2)), top = round(math.min(y1, y2)), width = round(math.abs(x2 - x1)), height = round(math.abs(y2 - y1)) }
	r.line = { x1 = round(x1), y1 = round(y1), x2 = round(x2), y2 = round(y2), thickness = st.thickness or 1 }
	r.color, r.vertex = st.colorTexture, st.vertex
	return r
end

-- The drawing: `frames`, every widget of the windows shown (the frame tree, shown or not), and `regions`,
-- what is drawn, back to front, each clipped by the scroll frames around it.
function R.collect(G, name, title)
	local W = G.W
	local regions, windows, approximated, seenWindow = {}, {}, {}, {}
	-- The game's window is drawn as its stand-in only while it shows (the addon makes it see-through otherwise).
	local hidden = { [G.host and G.host:GetAlpha() == 0 and W.state[G.host] or false] = true }
	for _, st in ipairs(W.all) do
		local frame = owner(st)
		if st.kind == "Line" then
			local r = lineRegion(W, st)
			if r then
				local top = W.state[windowOf(st).widget]
				r.window, r.raised = ref(top), top.raised or 0
				regions[#regions + 1] = r
			end
		end
		local drawable = st.kind == "Texture" or st.kind == "FontString" or st.kind == "EditBox" or st.backdrop
		local rect = drawable and W.visible(st) and frame and W.visible(frame) and W.rect(st)
		local alpha = rect and alphaOf(st) or 0
		local win = rect and windowOf(st)
		if rect and alpha > 0.001 and win and not hidden[win] and st.layer ~= "HIGHLIGHT" and buttonPartShown(st)
			and rect.right - rect.left > 0.01 and rect.bottom - rect.top > 0.01 then
			local clip
			for _, a in ipairs(ancestors(st)) do
				if a.clips then
					local cr = W.rect(a)
					if cr then
						clip = clip and intersect(clip, cr) or cr
					end
				end
			end
			local top = W.state[win.widget]
			local r = record(W, st)
			r.window, r.raised = ref(top), top.raised or 0
			r.clip = clip and { left = round(clip.left), top = round(clip.top), right = round(clip.right), bottom = round(clip.bottom) }
			if st.atlas then
				approximated["atlas " .. st.atlas] = true
			elseif st.kind == "Texture" and st.file and source(st.file).kind == "approx" then
				approximated[tostring(st.file)] = true
			end
			if r.text == nil or r.text ~= "" or r.backdrop then
				regions[#regions + 1] = r
			end
			if not seenWindow[top] then
				seenWindow[top] = true
				local wr = W.rect(top)
				if wr then
					windows[#windows + 1] = { name = top.name, n = top.n, rect = { left = wr.left, top = wr.top, right = wr.right, bottom = wr.bottom } }
				end
			end
		end
	end
	local frames = {}
	for _, st in ipairs(W.all) do
		local win = windowOf(st)
		if win and seenWindow[win] then
			frames[#frames + 1] = record(W, st)
		end
	end
	local strata = W.STRATA_ORDER
	local layer = W.LAYER_ORDER
	table.sort(regions, function(a, b)
		if a.strata ~= b.strata then return strata[a.strata] < strata[b.strata] end
		if a.raised ~= b.raised then return a.raised < b.raised end
		if a.level ~= b.level then return a.level < b.level end
		local la, lb = a.backdrop and 0 or layer[a.layer] or 3, b.backdrop and 0 or layer[b.layer] or 3
		if la ~= lb then return la < lb end
		if (a.sublevel or 0) ~= (b.sublevel or 0) then return (a.sublevel or 0) < (b.sublevel or 0) end
		return a.n < b.n
	end)
	local list = {}
	for k in pairs(approximated) do
		list[#list + 1] = k
	end
	table.sort(list)
	local missing = {}
	for k in pairs(G.missing) do
		missing[#missing + 1] = k
	end
	table.sort(missing)
	local unhandled = {}
	for k, n in pairs(W.unhandled) do
		unhandled[#unhandled + 1] = k .. " ×" .. n
	end
	table.sort(unhandled)
	return { scenario = name, title = title, screen = { width = W.SCREEN_W, height = W.SCREEN_H }, windows = windows, frames = frames, regions = regions,
		approximated = list, globalsMissing = missing, methodsIgnored = unhandled }
end

-- JSON ---------------------------------------------------------------------------------------------------

local function json(v, indent)
	indent = indent or ""
	local t = type(v)
	if t == "nil" then
		return "null"
	elseif t == "boolean" then
		return tostring(v)
	elseif t == "number" then
		if v ~= v or v == math.huge or v == -math.huge then return "null" end
		if v == math.floor(v) and math.abs(v) < 1e15 then return string.format("%d", v) end
		return string.format("%.4g", v)
	elseif t == "string" then
		return '"' .. v:gsub('[%c"\\]', function(c)
			local map = { ['"'] = '\\"', ["\\"] = "\\\\", ["\n"] = "\\n", ["\t"] = "\\t", ["\r"] = "\\r" }
			return map[c] or string.format("\\u%04x", c:byte())
		end) .. '"'
	elseif t == "table" then
		local inner = indent .. "  "
		if #v > 0 or next(v) == nil then
			local parts = {}
			for _, x in ipairs(v) do parts[#parts + 1] = json(x, inner) end
			if #parts == 0 then return "[]" end
			return "[\n" .. inner .. table.concat(parts, ",\n" .. inner) .. "\n" .. indent .. "]"
		end
		local keys = {}
		for k in pairs(v) do keys[#keys + 1] = tostring(k) end
		table.sort(keys)
		local parts = {}
		for _, k in ipairs(keys) do
			local x = v[k]
			if x == nil then x = v[tonumber(k)] end
			parts[#parts + 1] = json(k) .. ": " .. json(x, inner)
		end
		return "{\n" .. inner .. table.concat(parts, ",\n" .. inner) .. "\n" .. indent .. "}"
	end
	return "null"
end
R.json = json

-- HTML -----------------------------------------------------------------------------------------------------

local function box(r, ox, oy)
	local s = string.format("left:%.2fpx;top:%.2fpx;width:%.2fpx;height:%.2fpx;", r.rect.left - ox, r.rect.top - oy, r.rect.width, r.rect.height)
	if r.alpha < 1 then
		s = s .. string.format("opacity:%.3f;", r.alpha)
	end
	if r.clip then
		local c = r.clip
		local inset = { c.top - r.rect.top, r.rect.left + r.rect.width - c.right, r.rect.top + r.rect.height - c.bottom, c.left - r.rect.left }
		if inset[1] > 0 or inset[2] > 0 or inset[3] > 0 or inset[4] > 0 then
			for i = 1, 4 do inset[i] = math.max(0, inset[i]) end
			s = s .. string.format("clip-path:inset(%.2fpx %.2fpx %.2fpx %.2fpx);", inset[1], inset[2], inset[3], inset[4])
		end
	end
	return s
end

-- Where the part of the image texCoord picks lands: the image scaled so that part fills the region.
local function coords(r)
	local c = r.texCoord
	if not c then
		return "background-size:100% 100%;"
	end
	local left, right, top, bottom = c[1], c[2], c[3], c[4]
	local w, h = r.rect.width, r.rect.height
	local bw, bh = w / math.max(1e-6, right - left), h / math.max(1e-6, bottom - top)
	return string.format("background-size:%.2fpx %.2fpx;background-position:%.2fpx %.2fpx;", bw, bh, -left * bw, -top * bh)
end

local function textureHtml(r, ox, oy)
	local style = box(r, ox, oy)
	local vertex = r.vertex or { 1, 1, 1, 1 }
	if r.blend == "ADD" then
		style = style .. "mix-blend-mode:plus-lighter;"
	end
	if r.gradient then
		local g = r.gradient
		local dir = g.orientation == "VERTICAL" and "to top" or "to right"
		style = style .. string.format("background:linear-gradient(%s,%s,%s);", dir, css(g.from), css(g.to))
		local s = r.texture and source(r.texture)
		if s and s.kind == "media" then
			style = style .. string.format("-webkit-mask-image:%s;mask-image:%s;-webkit-mask-size:100%% 100%%;mask-size:100%% 100%%;", s.url, s.url)
		end
		return '<div class="t" style="' .. style .. '"></div>'
	end
	if r.color then
		local c = r.color
		return '<div class="t" style="' .. style .. "background:" .. css({ c[1] * vertex[1], c[2] * vertex[2], c[3] * vertex[3], (c[4] or 1) * (vertex[4] or 1) }) .. '"></div>'
	end
	if r.atlas then
		return '<div class="t approx" title="atlas ' .. esc(r.atlas) .. '" style="' .. style .. "background:" .. css(vertex, 0.35) .. '"></div>'
	end
	if not r.texture then
		return ""
	end
	local s = source(r.texture)
	if s.kind == "solid" then
		return '<div class="t" style="' .. style .. "background:" .. css(vertex) .. '"></div>'
	end
	if s.kind == "image" then
		local tint = (vertex[1] < 0.99 or vertex[2] < 0.99 or vertex[3] < 0.99) and string.format("background-color:%s;background-blend-mode:multiply;", hex(vertex)) or ""
		local filter = r.desaturated and "filter:grayscale(1);" or ""
		local a = (vertex[4] or 1) < 1 and string.format("opacity:%.3f;", (vertex[4] or 1) * r.alpha) or ""
		return '<div class="t" style="' .. style .. a .. filter .. string.format("background-image:url(%s);", s.url) .. coords(r) .. tint .. '"></div>'
	end
	if s.kind == "media" then
		-- White art tinted by the vertex colour: the colour, cut out by the art's alpha, times the art.
		local size = coords(r):gsub("background%-", "-webkit-mask-")
		return '<div class="t" style="' .. style .. string.format("background-color:%s;background-image:%s;background-blend-mode:multiply;", css({ vertex[1], vertex[2], vertex[3], 1 }), s.url)
			.. coords(r) .. string.format("-webkit-mask-image:%s;", s.url) .. size .. string.format("opacity:%.3f;", (vertex[4] or 1) * r.alpha) .. '"></div>'
	end
	return '<div class="t approx" title="' .. esc(tostring(r.texture)) .. '" style="' .. style .. "background:" .. css(vertex, 0.5) .. '"></div>'
end

-- A line: a bar its thickness high, from its start, turned to its end.
local function lineHtml(r, ox, oy)
	local l, c = r.line, r.color or { 1, 1, 1, 1 }
	local dx, dy = l.x2 - l.x1, l.y2 - l.y1
	return string.format('<div class="t" style="left:%.2fpx;top:%.2fpx;width:%.2fpx;height:%.2fpx;transform-origin:0 50%%;transform:rotate(%.4frad);background:%s;opacity:%.3f"></div>',
		l.x1 - ox, l.y1 - oy - l.thickness / 2, math.sqrt(dx * dx + dy * dy), l.thickness, math.atan2(dy, dx), css(c), r.alpha)
end

local JUSTIFY = { LEFT = "flex-start", CENTER = "center", RIGHT = "flex-end", TOP = "flex-start", MIDDLE = "center", BOTTOM = "flex-end" }
local function textHtml(r, ox, oy)
	local size = r.font and r.font.size or 12
	local family = fontOf(r.font and r.font.file)
	local color = r.color or (r.kind == "EditBox" and { 1, 1, 1, 1 }) or { 1, 0.82, 0, 1 }
	local style = box(r, ox, oy) .. family .. string.format(";font-size:%.2fpx;line-height:%.2fpx;color:%s;", size, size * 1.2, css(color))
	style = style .. "justify-content:" .. (JUSTIFY[r.justifyH or "CENTER"] or "center") .. ";align-items:" .. (JUSTIFY[r.justifyV or "MIDDLE"] or "center") .. ";"
	local flags = r.font and r.font.flags or ""
	local shadows = {}
	if flags:find("OUTLINE") then
		local w = flags:find("THICK") and 2 or 1
		shadows[#shadows + 1] = string.format("%dpx 0 0 #000,-%dpx 0 0 #000,0 %dpx 0 #000,0 -%dpx 0 #000", w, w, w, w)
	end
	if r.shadow and r.shadow.offset and (r.shadow.offset[1] ~= 0 or r.shadow.offset[2] ~= 0) then
		shadows[#shadows + 1] = string.format("%.1fpx %.1fpx 0 %s", r.shadow.offset[1], -r.shadow.offset[2], css(r.shadow.color))
	end
	if #shadows > 0 then
		style = style .. "text-shadow:" .. table.concat(shadows, ",") .. ";"
	end
	if r.insets then
		style = style .. string.format("padding:%dpx %dpx %dpx %dpx;box-sizing:border-box;", r.insets[3] or 0, r.insets[2] or 0, r.insets[4] or 0, r.insets[1] or 0)
	end
	local inner
	if r.wrap and r.constrained then
		inner = '<span class="w" style="text-align:' .. (r.justifyH or "CENTER"):lower() .. '">' .. R.markup(r.text or "", size) .. "</span>"
	elseif r.constrained then
		style = style .. "overflow:hidden;"
		inner = '<span class="n clipped">' .. R.markup(r.text or "", size) .. "</span>"
	else
		inner = '<span class="n">' .. R.markup(r.text or "", size) .. "</span>"
	end
	return '<div class="s" style="' .. style .. '">' .. inner .. "</div>"
end

local function backdropHtml(r, ox, oy)
	local b = r.backdrop
	local style = box(r, ox, oy)
	local edge = b.edgeFile and (b.edgeSize or 1) or 0
	local solidEdge = b.edgeFile and source(b.edgeFile).kind == "solid"
	if b.bgFile then
		local inset = b.insets and (b.insets.left or 0) or 0
		style = style .. string.format("background:%s;background-clip:padding-box;", css(b.color or { 0, 0, 0, 1 }))
		if inset > 0 and not solidEdge then
			style = style .. string.format("box-shadow:inset 0 0 0 %dpx transparent;", inset)
		end
	end
	if b.edgeFile then
		local w = solidEdge and edge or math.max(1, math.floor(edge / 4))
		style = style .. string.format("border:%dpx solid %s;box-sizing:border-box;%s", w, css(b.borderColor or { 1, 1, 1, 1 }), solidEdge and "" or "border-radius:4px;")
	end
	return '<div class="t" style="' .. style .. '"></div>'
end

local function fontFaces()
	local out = {}
	local seen = {}
	for _, f in pairs(FONTS) do
		if not seen[f[3]] then
			seen[f[3]] = true
			local bytes = read(REPO_DIR .. "/GoldForever/Media/" .. f[3])
			if bytes then
				out[#out + 1] = string.format("@font-face{font-family:'%s';font-weight:%d;src:url(data:font/ttf;base64,%s) format('truetype')}", f[1], f[2], PNG.base64(bytes))
			end
		end
	end
	return table.concat(out, "\n")
end

function R.html(d)
	local left, top, right, bottom = math.huge, math.huge, -math.huge, -math.huge
	for _, w in ipairs(d.windows) do
		left, top = math.min(left, w.rect.left), math.min(top, w.rect.top)
		right, bottom = math.max(right, w.rect.right), math.max(bottom, w.rect.bottom)
	end
	if left == math.huge then
		left, top, right, bottom = 0, 0, 400, 300
	end
	local ox, oy = math.floor(left) - MARGIN, math.floor(top) - MARGIN
	local width, height = math.ceil(right - ox) + MARGIN, math.ceil(bottom - oy) + MARGIN + 22
	local body = {}
	for _, r in ipairs(d.regions) do
		if r.backdrop then
			body[#body + 1] = backdropHtml(r, ox, oy)
		end
		if r.kind == "Line" then
			body[#body + 1] = lineHtml(r, ox, oy)
		elseif r.kind == "Texture" then
			body[#body + 1] = textureHtml(r, ox, oy)
		elseif r.kind == "FontString" or r.kind == "EditBox" then
			body[#body + 1] = textHtml(r, ox, oy)
		end
	end
	local note = string.format("preview · %s · %d regions%s", d.title or d.scenario, #d.regions,
		#d.approximated > 0 and (" · approximated: " .. #d.approximated) or "")
	return string.format([[<!doctype html>
<html><head><meta charset="utf-8"><title>Gold Forever preview: %s</title>
<style>
%s
:root{%s}
html,body{margin:0;padding:0}
body{width:%dpx;height:%dpx;position:relative;overflow:hidden;background:#20262c radial-gradient(circle at 30%% 20%%,#3a4a3f 0,#1d2226 70%%)}
.t,.s{position:absolute}
.s{display:flex;white-space:nowrap}
.s .w{white-space:normal;width:100%%;overflow-wrap:anywhere}
.s .clipped{overflow:hidden;text-overflow:ellipsis}
.coin{display:inline-block;border-radius:50%%;vertical-align:middle;margin:0 1px;box-shadow:inset -1px -1px 0 rgba(0,0,0,.35)}
i.approx{display:inline-block;background:rgba(255,255,255,.25);vertical-align:middle}
.t.approx{outline:1px dashed rgba(255,0,255,.6);outline-offset:-1px}
#note{position:absolute;left:%dpx;bottom:4px;font:11px/14px system-ui,sans-serif;color:rgba(255,255,255,.45)}
</style></head>
<body>
%s
<div id="note">%s</div>
</body></html>
]], esc(d.scenario), fontFaces(), table.concat(media.list or {}, ";"), width, height, MARGIN, table.concat(body, "\n"), esc(note)), width, height
end

function R.write(d, dir)
	os.execute("mkdir -p '" .. dir .. "'")
	local html, width, height = R.html(d)
	d.page = { width = width, height = height }
	local f = assert(io.open(dir .. "/" .. d.scenario .. ".json", "w"))
	f:write(json(d), "\n")
	f:close()
	f = assert(io.open(dir .. "/" .. d.scenario .. ".html", "w"))
	f:write(html)
	f:close()
	f = assert(io.open(dir .. "/" .. d.scenario .. ".size", "w"))
	f:write(width, "x", height)
	f:close()
end

return R
