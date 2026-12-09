-- The preview's layout pass: a region's anchors resolved to a rectangle on the screen, as the client
-- resolves them. Pure Lua (5.1 to 5.3), no game API: tests/preview_layout_test.lua runs it on fengari.
--
-- A node is a table: points ({ point, rel, relPoint, x, y }, rel another node or the screen), width and
-- height (as SetSize gave them, nil where none), natural ({ w, h }: what it shows, a font string's text,
-- used where no size is given), scale (its own, 1 by default) and parent (for the scale it inherits).
-- Rectangles are { left, top, right, bottom } in screen pixels, y down; the client's offsets are y up.

local Layout = {}
Layout.__index = Layout

-- Where on a rectangle each point is: a fraction across (x) and down (y).
local POINT = {
	TOPLEFT = { 0, 0 }, TOP = { 0.5, 0 }, TOPRIGHT = { 1, 0 },
	LEFT = { 0, 0.5 }, CENTER = { 0.5, 0.5 }, RIGHT = { 1, 0.5 },
	BOTTOMLEFT = { 0, 1 }, BOTTOM = { 0.5, 1 }, BOTTOMRIGHT = { 1, 1 },
}
Layout.POINT = POINT

function Layout.new(width, height)
	local screen = { screen = true }
	local self = setmetatable({ screen = screen, cache = {}, busy = {} }, Layout)
	self.cache[screen] = { left = 0, top = 0, right = width, bottom = height }
	return self
end

-- The scale a node is drawn at: its own times its parents'.
function Layout.effectiveScale(node)
	local s = 1
	while node do
		s = s * (node.scale or 1)
		node = node.parent
	end
	return s
end

-- One axis from its constraints ({ fraction, position }) and the size given: start and end, or nil. Both
-- edges stretch it; an edge with a size given places it, its centre then ignored (a row at its top left and
-- its parent's right keeps its height); a centre stretches it with an edge only where no size is given.
local function axis(constraints, size, given)
	local first = constraints[1]
	if not first then
		return nil
	end
	local edges = {}
	for _, c in ipairs(constraints) do
		if c[1] ~= 0.5 then
			edges[#edges + 1] = c
		end
	end
	if given and edges[1] then
		constraints = edges
		first = edges[1]
	end
	for i = 2, #constraints do
		local other = constraints[i]
		if other[1] ~= first[1] then
			local span = (other[2] - first[2]) / (other[1] - first[1])
			local start = first[2] - first[1] * span
			return start, start + span
		end
	end
	size = size or 0
	local start = first[2] - first[1] * size
	return start, start + size
end

-- Where `point` of the rectangle `r` is.
local function locate(r, point)
	local f = POINT[point]
	return r.left + f[1] * (r.right - r.left), r.top + f[2] * (r.bottom - r.top)
end

-- The node's rectangle, nil where it is not placed (no anchor, an anchor on an unplaced node, a loop).
function Layout:rect(node)
	local cached = self.cache[node]
	if cached ~= nil then
		return cached or nil
	end
	if self.busy[node] or not node.points or #node.points == 0 then
		return nil
	end
	self.busy[node] = true
	local scale = Layout.effectiveScale(node)
	local xs, ys = {}, {}
	local placed = true
	for _, a in ipairs(node.points) do
		local f = POINT[a.point]
		local rel = a.rel and self:rect(a.rel)
		if not f or not POINT[a.relPoint] or not rel then
			placed = false
			break
		end
		local x, y = locate(rel, a.relPoint)
		xs[#xs + 1] = { f[1], x + (a.x or 0) * scale }
		ys[#ys + 1] = { f[2], y - (a.y or 0) * scale }
	end
	self.busy[node] = nil
	if not placed then
		self.cache[node] = false
		return nil
	end
	local natural = node.natural or {}
	local w, h = node.width or natural[1], node.height or natural[2]
	local left, right = axis(xs, w and w * scale, w ~= nil)
	local top, bottom = axis(ys, h and h * scale, h ~= nil)
	local r = { left = left, top = top, right = right, bottom = bottom }
	self.cache[node] = r
	return r
end

-- Forget every rectangle: sizes or anchors changed.
function Layout:reset()
	local screen = self.cache[self.screen]
	self.cache = { [self.screen] = screen }
end

return Layout
