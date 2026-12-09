-- The preview's frames: a stand-in for the client's widgets that records what the addon draws, per region:
-- its type, parent, shown, strata and level, size, anchors, alpha, scale; a texture's file, atlas, colour,
-- texture coordinates, vertex colour, gradient and layer; a font string's text, font, size, flags, colour,
-- justification and wrap; a backdrop; a scroll frame's child. A method WoW: Forever's client does not
-- document (tests/widget_methods.lua) fails as it would fail in game.
--
-- Each widget's state lives beside it (W.state[widget]), as a layout node (layout.lua): the addon keeps its
-- own fields on the widget table itself.

local Layout = dofile(PREVIEW_DIR .. "/layout.lua")

local W = {}
W.state = {} -- widget -> its state
W.all = {} -- every state, in creation order
W.unhandled = {} -- documented methods the stand-in does nothing for, with how often they were called

local METHODS = assert(loadfile(REPO_DIR .. "/tests/widget_methods.lua"))().forever
-- Methods Blizzard's templates and mixins add (not in the widget docs), as the smoke run allows them.
local MIXIN = { SetBackdrop = true, SetBackdropColor = true, SetBackdropBorderColor = true, GetBackdrop = true,
	GetBackdropColor = true, GetBackdropBorderColor = true, ApplyBackdrop = true, AddLine = true, AddDoubleLine = true, SetOwner = true }

-- The screen: UIParent's size in UI units, one unit a CSS pixel.
W.SCREEN_W, W.SCREEN_H = 1920, 1080
W.layout = Layout.new(W.SCREEN_W, W.SCREEN_H)
local dirty = true
local function changed()
	dirty = true
end
function W.rect(st)
	if dirty then
		W.layout:reset()
		dirty = false
	end
	return W.layout:rect(st)
end

local STRATA = { "BACKGROUND", "LOW", "MEDIUM", "HIGH", "DIALOG", "FULLSCREEN", "FULLSCREEN_DIALOG", "TOOLTIP" }
W.STRATA_ORDER = {}
for i, s in ipairs(STRATA) do
	W.STRATA_ORDER[s] = i
end
W.LAYER_ORDER = { BACKGROUND = 1, BORDER = 2, ARTWORK = 3, OVERLAY = 4, HIGHLIGHT = 5 }

-- Text width: an estimate per character, as a share of the font's size (Roboto's proportions; the HTML
-- draws the real font, so only the layout of what is sized by its text is approximate).
local NARROW, WIDE = "[%.,:;'|!iIjl1%(%)%[%]f t]", "[mwMW@%%]"
local function stripCodes(text)
	text = text:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""):gsub("|T.-|t", "WW"):gsub("|A.-|a", "WW"):gsub("|n", "\n"):gsub("||", "|")
	return text
end
W.stripCodes = stripCodes
function W.textWidth(text, size)
	local widest = 0
	for line in (stripCodes(text) .. "\n"):gmatch("(.-)\n") do
		local w = 0
		for ch in line:gmatch("[%z\1-\127\194-\244][\128-\191]*") do
			if #ch > 1 then
				w = w + 0.9 -- CJK and accented letters: a wide guess
			elseif ch:match(NARROW) then
				w = w + 0.3
			elseif ch:match(WIDE) then
				w = w + 0.85
			elseif ch:match("%u") then
				w = w + 0.66
			elseif ch:match("%d") then
				w = w + 0.56
			else
				w = w + 0.52
			end
		end
		widest = math.max(widest, w)
	end
	return widest * size
end
local LINE = 1.2 -- a line's height as a share of the font's size

local function lines(text)
	local n = 1
	for _ in stripCodes(text):gmatch("\n") do
		n = n + 1
	end
	return n
end

-- A font string's (or a text button's) size from its text, where no size is given.
local function measure(st)
	local text = st.text or ""
	local size = st.font and st.font.size or 12
	local w = W.textWidth(text, size)
	local n = lines(text)
	if st.wrap ~= false and st.width and st.width > 0 and w > st.width then
		n = n + math.floor(w / st.width) -- a rough count of the lines wrapping makes
		w = st.width
	end
	st.natural = { w, text == "" and 0 or n * size * LINE }
	changed()
end

-- Font objects (CreateFont, GameFontNormal and the like): a font, a size, flags and a colour.
local fontObjects = {}
local Font = {}
Font.__index = Font
function Font:SetFont(file, size, flags)
	self.file, self.size, self.flags = file, size, flags
end
function Font:GetFont()
	return self.file, self.size, self.flags
end
function Font:SetTextColor(r, g, b, a)
	self.color = { r, g, b, a or 1 }
end
function Font:GetTextColor()
	local c = self.color or { 1, 1, 1, 1 }
	return c[1], c[2], c[3], c[4]
end
function Font:SetShadowColor(r, g, b, a)
	self.shadowColor = { r, g, b, a or 1 }
end
function Font:SetShadowOffset(x, y)
	self.shadowOffset = { x, y }
end
function Font:GetShadowOffset()
	local o = self.shadowOffset or { 0, 0 }
	return o[1], o[2]
end
function Font:SetJustifyH(j)
	self.justifyH = j
end
function Font:SetJustifyV(j)
	self.justifyV = j
end
function Font:SetSpacing(s)
	self.spacing = s
end
function Font:CopyFontObject(other)
	other = type(other) == "string" and _G[other] or other
	for _, k in ipairs({ "file", "size", "flags", "color", "shadowColor", "shadowOffset", "justifyH" }) do
		self[k] = other[k]
	end
end
function Font:SetFontObject(other)
	self:CopyFontObject(other)
end
function Font:GetName()
	return self.name
end
function Font:IsObjectType(t)
	return t == "Font"
end
function W.font(name, file, size, flags)
	local f = setmetatable({ name = name, file = file, size = size, flags = flags or "" }, Font)
	if name then
		fontObjects[name] = f
	end
	return f
end
function W.isFont(v)
	return getmetatable(v) == Font
end

local methods = {}
W.methods = methods

local function stateOf(w)
	return W.state[w]
end

local made = 0
local function new(kind, name, parent, extra)
	local w = {}
	made = made + 1
	local st = { kind = kind, name = name, widget = w, children = {}, regions = {}, shown = true, points = {}, alpha = 1, scale = 1,
		scripts = {}, events = {}, n = made }
	for k, v in pairs(extra or {}) do
		st[k] = v
	end
	W.state[w] = st
	W.all[#W.all + 1] = st
	setmetatable(w, { __index = function(_, k)
		local m = methods[k]
		if m and (METHODS[k] or MIXIN[k] or st.mixin and st.mixin[k]) then
			return m
		end
		if type(k) ~= "string" or not k:match("^%u") then
			return nil
		end
		if METHODS[k] or MIXIN[k] then
			return function(...)
				W.unhandled[k] = (W.unhandled[k] or 0) + 1
				return nil
			end
		end
		return nil -- not the client's: calling it fails as in game
	end })
	if parent and W.state[parent] then
		local p = W.state[parent]
		st.parent = p
		local list = (kind == "Texture" or kind == "FontString" or kind == "MaskTexture" or kind == "Line") and p.regions or p.children
		list[#list + 1] = st
	end
	if name then
		_G[name] = w
	end
	changed()
	return w, st
end
W.new = new

-- Frames ------------------------------------------------------------------------------------------

local function frameLevel(st)
	if st.level then
		return st.level
	end
	return st.parent and frameLevel(st.parent) + 1 or 0
end
W.frameLevel = frameLevel

local function strata(st)
	if st.strata then
		return st.strata
	end
	return st.parent and strata(st.parent) or "MEDIUM"
end
W.strata = strata

local function visible(st)
	while st do
		if not st.shown then
			return false
		end
		st = st.parent
	end
	return true
end
W.visible = visible

-- OnShow and OnHide on a frame and its shown children, as the client runs them when what is visible changes.
local function runScript(st, script, ...)
	local fn = st.scripts[script]
	if fn then
		fn(st.widget, ...)
	end
end
W.runScript = runScript
local function cascade(st, script)
	runScript(st, script)
	for _, c in ipairs(st.children) do
		if c.shown then
			cascade(c, script)
		end
	end
end

function methods:Show()
	local st = stateOf(self)
	if st.shown then
		return
	end
	local was = visible(st)
	st.shown = true
	changed()
	if not was and visible(st) then
		cascade(st, "OnShow")
	end
end
function methods:Hide()
	local st = stateOf(self)
	if not st.shown then
		return
	end
	local was = visible(st)
	st.shown = false
	changed()
	if was then
		cascade(st, "OnHide")
	end
end
function methods:SetShown(on)
	if on then
		self:Show()
	else
		self:Hide()
	end
end
function methods:IsShown()
	return stateOf(self).shown
end
function methods:IsVisible()
	return visible(stateOf(self))
end
function methods:GetName()
	return stateOf(self).name
end
function methods:GetObjectType()
	return stateOf(self).kind
end
function methods:IsObjectType(t)
	local kind = stateOf(self).kind
	return kind == t or t == "Frame" and kind ~= "Texture" and kind ~= "FontString" or t == "Region"
end
function methods:GetParent()
	local p = stateOf(self).parent
	return p and p.widget
end
function methods:SetParent(parent)
	local st = stateOf(self)
	local function drop(list)
		for i, c in ipairs(list) do
			if c == st then
				table.remove(list, i)
				return
			end
		end
	end
	if st.parent then
		drop(st.parent.children)
		drop(st.parent.regions)
	end
	local p = parent and stateOf(parent)
	st.parent = p
	if p then
		local list = (st.kind == "Texture" or st.kind == "FontString") and p.regions or p.children
		list[#list + 1] = st
	end
	changed()
end
function methods:GetChildren()
	local out = {}
	for _, c in ipairs(stateOf(self).children) do
		out[#out + 1] = c.widget
	end
	return unpack(out)
end
function methods:GetNumChildren()
	return #stateOf(self).children
end
function methods:GetRegions()
	local out = {}
	for _, c in ipairs(stateOf(self).regions) do
		out[#out + 1] = c.widget
	end
	return unpack(out)
end

-- Size and place.
function methods:SetSize(w, h)
	local st = stateOf(self)
	st.width, st.height = w, h
	if st.kind == "FontString" then
		measure(st)
	end
	changed()
end
function methods:SetWidth(w)
	local st = stateOf(self)
	st.width = w
	if st.kind == "FontString" then
		measure(st)
	end
	changed()
end
function methods:SetHeight(h)
	stateOf(self).height = h
	changed()
end
function methods:GetWidth()
	local st = stateOf(self)
	local r = W.rect(st)
	if r then
		return (r.right - r.left) / Layout.effectiveScale(st)
	end
	return st.width or (st.natural and st.natural[1]) or 0
end
function methods:GetHeight()
	local st = stateOf(self)
	local r = W.rect(st)
	if r then
		return (r.bottom - r.top) / Layout.effectiveScale(st)
	end
	return st.height or (st.natural and st.natural[2]) or 0
end
function methods:GetSize()
	return self:GetWidth(), self:GetHeight()
end
local function edge(which)
	return function(self)
		local st = stateOf(self)
		local r = W.rect(st)
		if not r then
			return nil
		end
		local s = Layout.effectiveScale(st)
		if which == "left" then
			return r.left / s
		elseif which == "right" then
			return r.right / s
		elseif which == "top" then
			return (W.SCREEN_H - r.top) / s
		end
		return (W.SCREEN_H - r.bottom) / s
	end
end
methods.GetLeft, methods.GetRight, methods.GetTop, methods.GetBottom = edge("left"), edge("right"), edge("top"), edge("bottom")
function methods:GetCenter()
	local l, r, t, b = self:GetLeft(), self:GetRight(), self:GetTop(), self:GetBottom()
	if not l then
		return nil
	end
	return (l + r) / 2, (t + b) / 2
end
function methods:GetRect()
	local l, b = self:GetLeft(), self:GetBottom()
	if not l then
		return nil
	end
	return l, b, self:GetWidth(), self:GetHeight()
end

-- SetPoint(point [, relativeTo [, relativePoint]] [, x, y]), as the client reads its arguments.
function methods:SetPoint(point, a, b, c, d)
	local st = stateOf(self)
	local rel, relPoint, x, y
	if type(a) == "number" then
		x, y = a, b
	elseif type(a) == "string" and not W.state[_G[a] or false] and W.isPoint(a) then
		relPoint, x, y = a, b, c -- SetPoint("TOPLEFT", "BOTTOMLEFT", x, y) is not the client's; kept as given
	else
		rel = a
		if type(b) == "number" then
			x, y = b, c
		else
			relPoint, x, y = b, c, d
		end
	end
	if type(rel) == "string" then
		rel = _G[rel]
	end
	if rel ~= nil and not W.state[rel] then
		error("SetPoint(): Wrong object type for function", 2)
	end
	local relSt = rel and W.state[rel] or st.parent
	point = point:upper()
	-- A point set again replaces the one before, as the client does.
	for i, p in ipairs(st.points) do
		if p.point == point then
			table.remove(st.points, i)
			break
		end
	end
	st.points[#st.points + 1] = { point = point, rel = relSt, relPoint = (relPoint or point):upper(), x = x or 0, y = y or 0 }
	changed()
end
function W.isPoint(p)
	return type(p) == "string" and Layout.POINT[p:upper()] ~= nil
end
function methods:ClearAllPoints()
	stateOf(self).points = {}
	changed()
end
function methods:SetAllPoints(rel)
	local st = stateOf(self)
	if type(rel) == "string" then
		rel = _G[rel]
	end
	local relSt = rel and W.state[rel] or st.parent
	st.points = { { point = "TOPLEFT", rel = relSt, relPoint = "TOPLEFT", x = 0, y = 0 }, { point = "BOTTOMRIGHT", rel = relSt, relPoint = "BOTTOMRIGHT", x = 0, y = 0 } }
	changed()
end
function methods:GetNumPoints()
	return #stateOf(self).points
end
function methods:GetPoint(i)
	local p = stateOf(self).points[i or 1]
	if p then
		return p.point, p.rel and p.rel.widget, p.relPoint, p.x, p.y
	end
end
function methods:AdjustPointsOffset(dx, dy)
	for _, p in ipairs(stateOf(self).points) do
		p.x, p.y = p.x + dx, p.y + dy
	end
	changed()
end

function methods:SetAlpha(a)
	stateOf(self).alpha = a
end
function methods:GetAlpha()
	return stateOf(self).alpha
end
function methods:GetEffectiveAlpha()
	local a, st = 1, stateOf(self)
	while st do
		a = a * st.alpha
		st = st.parent
	end
	return a
end
function methods:SetScale(s)
	stateOf(self).scale = s
	changed()
end
function methods:GetScale()
	return stateOf(self).scale
end
function methods:GetEffectiveScale()
	-- One UI unit is one physical pixel: the client's 768-high UI on a 1080-high screen.
	return Layout.effectiveScale(stateOf(self)) * 768 / W.SCREEN_H
end
function methods:SetFrameStrata(s)
	stateOf(self).strata = s
end
function methods:GetFrameStrata()
	return strata(stateOf(self))
end
function methods:SetFrameLevel(l)
	stateOf(self).level = l
end
function methods:GetFrameLevel()
	return frameLevel(stateOf(self))
end
local raises = 0
function methods:Raise()
	raises = raises + 1
	stateOf(self).raised = raises
end
function methods:Lower()
	stateOf(self).raised = nil
end
function methods:SetToplevel(on)
	stateOf(self).toplevel = on and true or nil
end
function methods:IsToplevel()
	return stateOf(self).toplevel == true
end
function methods:SetClipsChildren(on)
	stateOf(self).clips = on and true or nil
end
function methods:DoesClipChildren()
	return stateOf(self).clips == true
end
function methods:SetID(id)
	stateOf(self).id = id
end
function methods:GetID()
	return stateOf(self).id or 0
end
function methods:IsMouseOver()
	return false
end
function methods:IsMouseEnabled()
	return stateOf(self).mouse == true
end
function methods:EnableMouse(on)
	stateOf(self).mouse = on and true or nil
end
function methods:IsForbidden()
	return false
end
function methods:IsProtected()
	return false
end
function methods:GetDebugName()
	return stateOf(self).name or ("<" .. stateOf(self).kind .. ">")
end

-- Scripts and events.
function methods:SetScript(name, fn)
	local st = stateOf(self)
	if name == "OnEvent" then
		st.handler = fn
	end
	st.scripts[name] = fn
end
function methods:GetScript(name)
	return stateOf(self).scripts[name]
end
function methods:HasScript()
	return true
end
function methods:HookScript(name, fn)
	local st = stateOf(self)
	local old = st.scripts[name]
	st.scripts[name] = function(...)
		if old then
			old(...)
		end
		return fn(...)
	end
	if name == "OnEvent" then
		st.handler = st.scripts[name]
	end
end
function methods:RegisterEvent(e)
	stateOf(self).events[e] = true
	return true
end
function methods:RegisterUnitEvent(e, ...)
	local st = stateOf(self)
	st.events[e] = true
	st.units = st.units or {}
	st.units[e] = {}
	for _, u in ipairs({ ... }) do
		st.units[e][u] = true
	end
	return true
end
function methods:UnregisterEvent(e)
	stateOf(self).events[e] = nil
end
function methods:UnregisterAllEvents()
	stateOf(self).events = {}
end
function methods:IsEventRegistered(e)
	return stateOf(self).events[e] == true
end

-- Delivers an event to every frame registered for it (a unit event only for its units).
function W.fire(e, ...)
	for _, st in ipairs(W.all) do
		if st.events[e] and st.handler and not (st.units and st.units[e] and not st.units[e][(...)]) then
			st.handler(st.widget, e, ...)
		end
	end
end

-- Regions --------------------------------------------------------------------------------------------

function methods:CreateTexture(name, layer, template, sublevel)
	local t = new("Texture", name, self, { layer = layer or "ARTWORK", sublevel = sublevel or 0, vertex = { 1, 1, 1, 1 } })
	return t
end
function methods:CreateMaskTexture(name, layer)
	return new("MaskTexture", name, self, { layer = layer or "ARTWORK", sublevel = 0, vertex = { 1, 1, 1, 1 } })
end
function methods:CreateLine(name, layer)
	return new("Line", name, self, { layer = layer or "ARTWORK", sublevel = 0, vertex = { 1, 1, 1, 1 } })
end
local function fontFrom(template)
	local f = template and (type(template) == "string" and (fontObjects[template] or _G[template]) or template)
	if f and W.isFont(f) then
		return { file = f.file, size = f.size, flags = f.flags, object = f.name }, f
	end
	return nil
end
function methods:CreateFontString(name, layer, template)
	local font, object = fontFrom(template)
	local fs, st = new("FontString", name, self, { layer = layer or "ARTWORK", sublevel = 0, text = "", font = font or { size = 12 }, justifyH = object and object.justifyH or "CENTER", justifyV = "MIDDLE" })
	if object and object.color then
		st.color = { unpack(object.color) }
	end
	measure(st)
	return fs
end

-- Textures.
local function texture(st, file)
	st.file, st.atlas, st.colorTexture = file, nil, nil
end
function methods:SetTexture(file)
	texture(stateOf(self), file)
	return true
end
function methods:GetTexture()
	local st = stateOf(self)
	return st.file
end
function methods:GetTextureFileID()
	local f = stateOf(self).file
	return type(f) == "number" and f or nil
end
function methods:SetAtlas(atlas, useSize)
	local st = stateOf(self)
	st.file, st.atlas = nil, atlas
	return true
end
function methods:GetAtlas()
	return stateOf(self).atlas
end
-- A line's ends, each a point of its parent and an offset (y up, as the client has it), and its thickness.
function methods:SetStartPoint(point, a, b, c)
	local x, y = a, b
	if type(a) == "table" then
		x, y = b, c
	end
	stateOf(self).lineStart = { point = point, x = x or 0, y = y or 0 }
end
function methods:SetEndPoint(point, a, b, c)
	local x, y = a, b
	if type(a) == "table" then
		x, y = b, c
	end
	stateOf(self).lineEnd = { point = point, x = x or 0, y = y or 0 }
end
function methods:SetThickness(t)
	stateOf(self).thickness = t
end
function methods:SetColorTexture(r, g, b, a)
	local st = stateOf(self)
	st.file, st.atlas, st.colorTexture = nil, nil, { r, g, b, a or 1 }
end
function methods:SetTexCoord(...)
	local n = select("#", ...)
	local c = { ... }
	if n == 8 then
		c = { c[1], c[7], c[2], c[8] } -- the corners' left, right, top, bottom
	end
	stateOf(self).texCoord = c
end
function methods:GetTexCoord()
	local c = stateOf(self).texCoord or { 0, 1, 0, 1 }
	return c[1], c[3], c[1], c[4], c[2], c[3], c[2], c[4]
end
function methods:SetVertexColor(r, g, b, a)
	stateOf(self).vertex = { r, g, b, a or 1 }
end
function methods:GetVertexColor()
	local v = stateOf(self).vertex
	return v[1], v[2], v[3], v[4]
end
local function rgba(c)
	if type(c) ~= "table" then
		return { 1, 1, 1, 1 }
	end
	if c.GetRGBA then
		return { c:GetRGBA() }
	end
	return { c.r or 1, c.g or 1, c.b or 1, c.a or 1 }
end
function methods:SetGradient(orientation, from, to)
	stateOf(self).gradient = { orientation = orientation, from = rgba(from), to = rgba(to) }
end
function methods:SetDrawLayer(layer, sublevel)
	local st = stateOf(self)
	st.layer, st.sublevel = layer, sublevel or 0
end
function methods:GetDrawLayer()
	local st = stateOf(self)
	return st.layer, st.sublevel
end
function methods:SetBlendMode(mode)
	stateOf(self).blend = mode
end
function methods:GetBlendMode()
	return stateOf(self).blend or "BLEND"
end
function methods:SetDesaturated(on)
	stateOf(self).desaturated = on and true or nil
end
function methods:IsDesaturated()
	return stateOf(self).desaturated == true
end
function methods:SetRotation(r)
	stateOf(self).rotation = r
end
function methods:SetHorizTile(on)
	stateOf(self).horizTile = on
end
function methods:SetVertTile(on)
	stateOf(self).vertTile = on
end
function methods:AddMaskTexture(mask)
	stateOf(self).mask = stateOf(mask)
end
function methods:RemoveMaskTexture()
	stateOf(self).mask = nil
end

-- Font strings, edit boxes and text buttons.
local function fontState(st)
	if st.kind == "Button" or st.kind == "CheckButton" then
		st.label = st.label or W.state[methods.CreateFontString(st.widget, nil, "OVERLAY")]
		st.label.points = { { point = "CENTER", rel = st, relPoint = "CENTER", x = 0, y = 0 } }
		return st.label
	end
	return st
end
function methods:SetText(text)
	local st = fontState(stateOf(self))
	st.text = text == nil and "" or tostring(text)
	if st.kind == "FontString" then
		measure(st)
	end
end
function methods:GetText()
	local st = stateOf(self)
	if st.kind == "Button" or st.kind == "CheckButton" then
		return st.label and st.label.text or nil
	end
	if st.kind == "FontString" and st.text == "" then
		return nil
	end
	return st.text or ""
end
function methods:SetFormattedText(format, ...)
	self:SetText(string.format(format, ...))
end
function methods:GetNumber()
	return tonumber(stateOf(self).text) or 0
end
function methods:SetNumber(n)
	self:SetText(tostring(n))
end
function methods:SetFont(file, size, flags)
	local st = stateOf(self)
	st.font = { file = file, size = size, flags = flags or "" }
	if st.kind == "FontString" then
		measure(st)
	end
	return true
end
function methods:GetFont()
	local f = stateOf(self).font or {}
	return f.file, f.size, f.flags
end
function methods:SetFontObject(object)
	local st = fontState(stateOf(self))
	local font, f = fontFrom(object)
	if font then
		st.font = font
		if f.color then
			st.color = { unpack(f.color) }
		end
		if st.kind == "FontString" then
			measure(st)
		end
	end
end
function methods:GetFontObject()
	local f = stateOf(self).font
	return f and f.object and fontObjects[f.object] or nil
end
function methods:SetNormalFontObject(object)
	self:SetFontObject(object)
end
methods.SetHighlightFontObject = function() end
methods.SetDisabledFontObject = function() end
function methods:SetTextColor(r, g, b, a)
	stateOf(self).color = { r, g, b, a or 1 }
end
function methods:GetTextColor()
	local c = stateOf(self).color or { 1, 1, 1, 1 }
	return c[1], c[2], c[3], c[4]
end
function methods:SetShadowColor(r, g, b, a)
	stateOf(self).shadowColor = { r, g, b, a or 1 }
end
function methods:SetShadowOffset(x, y)
	stateOf(self).shadowOffset = { x, y }
end
function methods:GetShadowOffset()
	local o = stateOf(self).shadowOffset or { 0, 0 }
	return o[1], o[2]
end
function methods:SetJustifyH(j)
	stateOf(self).justifyH = j
end
function methods:GetJustifyH()
	return stateOf(self).justifyH or "CENTER"
end
function methods:SetJustifyV(j)
	stateOf(self).justifyV = j
end
function methods:SetWordWrap(on)
	local st = stateOf(self)
	st.wrap = on and true or false
	measure(st)
end
function methods:CanWordWrap()
	return stateOf(self).wrap ~= false
end
function methods:SetNonSpaceWrap(on)
	stateOf(self).nonSpaceWrap = on
end
function methods:SetMaxLines(n)
	stateOf(self).maxLines = n
end
function methods:SetSpacing(s)
	stateOf(self).spacing = s
end
function methods:GetStringWidth()
	local st = stateOf(self)
	return W.textWidth(st.text or "", st.font and st.font.size or 12)
end
methods.GetUnboundedStringWidth = methods.GetStringWidth
function methods:GetStringHeight()
	local st = stateOf(self)
	return st.natural and st.natural[2] or 0
end
function methods:GetLineHeight()
	local st = stateOf(self)
	return (st.font and st.font.size or 12) * LINE
end
function methods:GetNumLines()
	local st = stateOf(self)
	local size = st.font and st.font.size or 12
	return math.max(1, math.floor((st.natural and st.natural[2] or size * LINE) / (size * LINE) + 0.5))
end
function methods:IsTruncated()
	return false
end
function methods:SetTextInsets(l, r, t, b)
	stateOf(self).insets = { l, r, t, b }
end

-- Edit boxes: focus and input.
function methods:SetAutoFocus(on)
	stateOf(self).autoFocus = on
end
function methods:SetFocus()
	stateOf(self).focus = true
end
function methods:ClearFocus()
	stateOf(self).focus = nil
end
function methods:HasFocus()
	return stateOf(self).focus == true
end
function methods:SetNumeric(on)
	stateOf(self).numeric = on
end
function methods:SetMaxLetters(n)
	stateOf(self).maxLetters = n
end
function methods:SetMultiLine(on)
	stateOf(self).multiLine = on
end
function methods:IsMultiLine()
	return stateOf(self).multiLine == true
end
function methods:HighlightText() end
function methods:SetCursorPosition() end
function methods:GetCursorPosition()
	return 0
end

-- Buttons.
local function buttonTexture(self, key, layer, tex)
	local st = stateOf(self)
	if tex == nil then
		if st[key] then
			st[key].file = nil
		end
		return
	end
	local t = W.state[tex] and tex or nil
	if not t then
		t = st[key] and st[key].widget or methods.CreateTexture(self, nil, layer)
		methods.SetTexture(t, tex)
	end
	local ts = W.state[t]
	ts.layer = layer
	if not ts.points[1] then
		methods.SetAllPoints(t, self)
	end
	st[key] = ts
	ts.buttonPart = key
end
function methods:SetNormalTexture(tex)
	buttonTexture(self, "normalTexture", "ARTWORK", tex)
end
function methods:SetPushedTexture(tex)
	buttonTexture(self, "pushedTexture", "ARTWORK", tex)
end
function methods:SetDisabledTexture(tex)
	buttonTexture(self, "disabledTexture", "ARTWORK", tex)
end
function methods:SetHighlightTexture(tex)
	buttonTexture(self, "highlightTexture", "HIGHLIGHT", tex)
end
function methods:SetCheckedTexture(tex)
	buttonTexture(self, "checkedTexture", "OVERLAY", tex)
end
local function part(key)
	return function(self)
		local p = stateOf(self)[key]
		return p and p.widget
	end
end
methods.GetNormalTexture, methods.GetPushedTexture, methods.GetDisabledTexture = part("normalTexture"), part("pushedTexture"), part("disabledTexture")
methods.GetHighlightTexture, methods.GetCheckedTexture = part("highlightTexture"), part("checkedTexture")
function methods:GetFontString()
	local st = stateOf(self)
	return st.label and st.label.widget
end
function methods:SetFontString(fs)
	stateOf(self).label = stateOf(fs)
end
function methods:Enable()
	stateOf(self).disabled = nil
end
function methods:Disable()
	stateOf(self).disabled = true
end
function methods:SetEnabled(on)
	stateOf(self).disabled = not on or nil
end
function methods:IsEnabled()
	return not stateOf(self).disabled
end
function methods:SetChecked(on)
	stateOf(self).checked = on and true or nil
end
function methods:GetChecked()
	return stateOf(self).checked == true
end
function methods:Click(button)
	local fn = stateOf(self).scripts.OnClick
	if fn then
		fn(self, button or "LeftButton", false)
	end
end
function methods:LockHighlight() end
function methods:UnlockHighlight() end
function methods:SetButtonState(s)
	stateOf(self).buttonState = s
end
function methods:GetButtonState()
	return stateOf(self).buttonState or "NORMAL"
end

-- Status bars and sliders.
function methods:SetMinMaxValues(lo, hi)
	local st = stateOf(self)
	st.min, st.max = lo, hi
end
function methods:GetMinMaxValues()
	local st = stateOf(self)
	return st.min or 0, st.max or 1
end
function methods:SetValue(v)
	local st = stateOf(self)
	st.value = v
	local fn = st.scripts.OnValueChanged
	if fn then
		fn(self, v, false)
	end
end
function methods:GetValue()
	return stateOf(self).value or 0
end
function methods:SetStatusBarTexture(tex)
	buttonTexture(self, "barTexture", "ARTWORK", tex)
end
function methods:GetStatusBarTexture()
	local st = stateOf(self)
	if not st.barTexture then
		self:SetStatusBarTexture("Interface\\TargetingFrame\\UI-StatusBar")
	end
	return st.barTexture.widget
end
function methods:SetStatusBarColor(r, g, b, a)
	local t = self:GetStatusBarTexture()
	methods.SetVertexColor(t, r, g, b, a)
end
function methods:SetOrientation(o)
	stateOf(self).orientation = o
end
function methods:SetThumbTexture(tex)
	buttonTexture(self, "thumbTexture", "OVERLAY", tex)
end
methods.GetThumbTexture = part("thumbTexture")
function methods:SetValueStep(s)
	stateOf(self).step = s
end
function methods:SetObeyStepOnDrag() end

-- Scroll frames: the child placed at the frame's top left, less the scroll, clipped to the frame.
local function placeChild(st)
	local child = st.scrollChild
	if child then
		child.points = { { point = "TOPLEFT", rel = st, relPoint = "TOPLEFT", x = -(st.hscroll or 0), y = st.vscroll or 0 } }
		changed()
	end
end
function methods:SetScrollChild(child)
	local st = stateOf(self)
	st.scrollChild = stateOf(child)
	st.clips = true
	if st.scrollChild.parent ~= st then
		methods.SetParent(child, self)
	end
	placeChild(st)
end
function methods:GetScrollChild()
	local st = stateOf(self)
	return st.scrollChild and st.scrollChild.widget
end
function methods:SetVerticalScroll(v)
	local st = stateOf(self)
	st.vscroll = v
	placeChild(st)
end
function methods:GetVerticalScroll()
	return stateOf(self).vscroll or 0
end
function methods:SetHorizontalScroll(v)
	local st = stateOf(self)
	st.hscroll = v
	placeChild(st)
end
function methods:GetHorizontalScroll()
	return stateOf(self).hscroll or 0
end
function methods:GetVerticalScrollRange()
	local st = stateOf(self)
	local child = st.scrollChild
	if not child then
		return 0
	end
	return math.max(0, (child.height or 0) - self:GetHeight())
end
function methods:UpdateScrollChildRect() end

-- Backdrops (BackdropTemplate).
function methods:SetBackdrop(b)
	stateOf(self).backdrop = b and { bgFile = b.bgFile, edgeFile = b.edgeFile, edgeSize = b.edgeSize, tile = b.tile, tileSize = b.tileSize, insets = b.insets } or nil
end
function methods:GetBackdrop()
	return stateOf(self).backdrop
end
function methods:SetBackdropColor(r, g, b, a)
	stateOf(self).backdropColor = { r, g, b, a or 1 }
end
function methods:GetBackdropColor()
	local c = stateOf(self).backdropColor or { 1, 1, 1, 1 }
	return c[1], c[2], c[3], c[4]
end
function methods:SetBackdropBorderColor(r, g, b, a)
	stateOf(self).backdropBorderColor = { r, g, b, a or 1 }
end
function methods:GetBackdropBorderColor()
	local c = stateOf(self).backdropBorderColor or { 1, 1, 1, 1 }
	return c[1], c[2], c[3], c[4]
end
function methods:ApplyBackdrop() end

-- Movement and input: nothing moves in a still picture.
for _, name in ipairs({ "SetMovable", "SetResizable", "RegisterForDrag", "StartMoving", "StopMovingOrSizing", "SetUserPlaced", "SetClampedToScreen",
	"EnableKeyboard", "SetPropagateKeyboardInput", "EnableMouseWheel", "RegisterForClicks", "SetHitRectInsets", "SetMotionScriptsWhileDisabled",
	"SetDontSavePosition", "SetFixedFrameStrata", "SetFixedFrameLevel", "SetIgnoreParentAlpha", "SetIgnoreParentScale", "SetSnapToPixelGrid",
	"SetTexelSnappingBias", "SetResizeBounds", "SetMinResize", "SetMaxResize", "SetHyperlinksEnabled", "EnableMouseMotion", "SetMouseClickEnabled",
	"SetMouseMotionEnabled", "SetPassThroughButtons", "SetFlattensRenderLayers", "SetClampRectInsets", "SetAttribute", "SetHistoryLines",
	"SetCountInvisibleLetters", "SetAltArrowKeyMode", "SetBlinkSpeed", "SetEnabledState", "SetHighlightColor", "SetIsFrameBuffer" }) do
	methods[name] = methods[name] or function() end
end
function methods:IsMovable()
	return false
end
function methods:IsUserPlaced()
	return false
end
function methods:GetAttribute() end
function methods:IsDragging()
	return false
end

-- CreateFrame: a widget of `kind`, as the client makes one.
function W.CreateFrame(kind, name, parent, template)
	if type(parent) == "string" then
		parent = _G[parent]
	end
	local w, st = new(kind or "Frame", name, parent, { template = template })
	if kind == "Button" or kind == "CheckButton" then
		st.mouse = true
	end
	if kind == "EditBox" then
		st.text, st.font, st.justifyH, st.justifyV = "", { size = 12 }, "LEFT", "MIDDLE"
	end
	if type(template) == "string" and template:find("Backdrop") then
		st.mixin = MIXIN
	end
	return w
end

-- UIParent: the screen.
W.UIParent = W.CreateFrame("Frame", "UIParent")
do
	local st = W.state[W.UIParent]
	st.screen = true
	st.points = { { point = "TOPLEFT", rel = W.layout.screen, relPoint = "TOPLEFT", x = 0, y = 0 },
		{ point = "BOTTOMRIGHT", rel = W.layout.screen, relPoint = "BOTTOMRIGHT", x = 0, y = 0 } }
end

-- A frame's OnSizeChanged once it has its size: what lays itself out by its width (a bar's cap) does so
-- with the width the layout gives it, as the client calls it once a frame is sized.
function W.sized()
	for _, st in ipairs(W.all) do
		local fn = st.scripts.OnSizeChanged
		if fn and W.visible(st) then
			local w = st.widget
			fn(w, w:GetWidth(), w:GetHeight())
		end
	end
end

return W
