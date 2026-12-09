-- The preview's layout pass (tools/preview/layout.lua): anchors resolved to rectangles on the screen as the
-- client resolves them. Screen coordinates: x to the right, y down from the top; the client's offsets are
-- y up, so SetPoint's -10 is 10 pixels lower.

-- run.js runs the tests from tests/; from the repository's root the path is one shorter.
local Layout = assert(loadfile("../tools/preview/layout.lua") or loadfile("tools/preview/layout.lua"))()

local function node(t)
	t.points = t.points or {}
	return t
end

local function at(point, rel, relPoint, x, y)
	return { point = point, rel = rel, relPoint = relPoint or point, x = x or 0, y = y or 0 }
end

local function rect(layout, n, what, left, top, right, bottom)
	local r = layout:rect(n)
	eq(r ~= nil, true, what .. ": placed")
	near(r.left, left, what .. ": left")
	near(r.top, top, what .. ": top")
	near(r.right, right, what .. ": right")
	near(r.bottom, bottom, what .. ": bottom")
end

-- Every point of a 100 by 50 frame on the screen's same point.
local expected = {
	TOPLEFT = { 0, 0 }, TOP = { 450, 0 }, TOPRIGHT = { 900, 0 },
	LEFT = { 0, 375 }, CENTER = { 450, 375 }, RIGHT = { 900, 375 },
	BOTTOMLEFT = { 0, 750 }, BOTTOM = { 450, 750 }, BOTTOMRIGHT = { 900, 750 },
}
for point, xy in pairs(expected) do
	local l = Layout.new(1000, 800)
	local n = node({ width = 100, height = 50, points = { at(point, l.screen) } })
	rect(l, n, point, xy[1], xy[2], xy[1] + 100, xy[2] + 50)
end

-- Offsets: x to the right, y up.
do
	local l = Layout.new(1000, 800)
	local n = node({ width = 100, height = 50, points = { at("TOPLEFT", l.screen, "TOPLEFT", 10, -20) } })
	rect(l, n, "offset", 10, 20, 110, 70)
	local c = node({ width = 100, height = 50, points = { at("CENTER", l.screen, "CENTER", 0, 40) } })
	rect(l, c, "centre, raised", 450, 335, 550, 385)
end

-- Relative to another frame's point: below it, its left edges in line.
do
	local l = Layout.new(1000, 800)
	local a = node({ width = 200, height = 100, points = { at("TOPLEFT", l.screen, "TOPLEFT", 50, -50) } })
	local b = node({ width = 80, height = 20, points = { at("TOPLEFT", a, "BOTTOMLEFT", 0, -8) } })
	rect(l, b, "below another", 50, 158, 130, 178)
	local c = node({ width = 30, height = 10, points = { at("LEFT", b, "RIGHT", 4, 0) } })
	rect(l, c, "right of another, centred on it", 134, 163, 164, 173)
end

-- Two points stretch: the width and height come from the anchors, not the size given.
do
	local l = Layout.new(1000, 800)
	local parent = node({ width = 400, height = 300, points = { at("TOPLEFT", l.screen, "TOPLEFT", 100, -100) } })
	local bar = node({ parent = parent, width = 999, height = 18, points = { at("TOPLEFT", parent, "TOPLEFT", 14, -84), at("TOPRIGHT", parent, "TOPRIGHT", -14, -84) } })
	rect(l, bar, "two points across", 114, 184, 486, 202)
	local column = node({ parent = parent, width = 330, points = { at("TOPLEFT", parent, "TOPLEFT", 14, -114), at("BOTTOMLEFT", parent, "BOTTOMLEFT", 14, 14) } })
	rect(l, column, "two points down, the width given", 114, 214, 444, 386)
end

-- An edge and a centre on one axis, with a size given: the edge and the size place it, as a row anchored at
-- its top left and stretched to its parent's right keeps its height.
do
	local l = Layout.new(1000, 800)
	local parent = node({ width = 330, height = 400, points = { at("TOPLEFT", l.screen, "TOPLEFT", 0, 0) } })
	local row = node({ parent = parent, height = 22, points = { at("TOPLEFT", parent, "TOPLEFT", 0, -44), at("RIGHT", parent, "RIGHT") } })
	rect(l, row, "top left and right, its height kept", 0, 44, 330, 66)
	local label = node({ parent = parent, natural = { 50, 14 }, points = { at("LEFT", parent, "LEFT", 6, 0), at("RIGHT", parent, "RIGHT", -6, 0) } })
	rect(l, label, "left and right: centred on both", 6, 193, 324, 207)
end

-- An edge and a centre with no size given: the centre stretches it, the edge half its width from it.
do
	local l = Layout.new(1000, 800)
	local n = node({ height = 10, points = { at("TOPLEFT", l.screen, "TOPLEFT", 100, 0), at("TOP", l.screen, "TOPLEFT", 200, 0) } })
	rect(l, n, "edge and centre, no width", 100, 0, 300, 10)
end

-- SetAllPoints: both corners on the other frame's.
do
	local l = Layout.new(1000, 800)
	local parent = node({ width = 120, height = 40, points = { at("CENTER", l.screen) } })
	local fill = node({ parent = parent, points = { at("TOPLEFT", parent), at("BOTTOMRIGHT", parent) } })
	rect(l, fill, "all points", 440, 380, 560, 420)
end

-- A size from what it shows (a font string's text) where none is given; scale shrinks size and offsets.
do
	local l = Layout.new(1000, 800)
	local text = node({ natural = { 60, 14 }, points = { at("TOPLEFT", l.screen, "TOPLEFT", 10, -10) } })
	rect(l, text, "natural size", 10, 10, 70, 24)
	local small = node({ width = 100, height = 100, scale = 0.5, points = { at("TOPLEFT", l.screen, "TOPLEFT", 40, -40) } })
	rect(l, small, "scaled", 20, 20, 70, 70)
end

-- No anchor, or an anchor chain in a loop: not placed, as the client draws neither.
do
	local l = Layout.new(1000, 800)
	eq(l:rect(node({ width = 10, height = 10 })), nil, "no anchor: not placed")
	local a, b = node({ width = 10, height = 10 }), node({ width = 10, height = 10 })
	a.points = { at("LEFT", b, "RIGHT") }
	b.points = { at("LEFT", a, "RIGHT") }
	eq(l:rect(a), nil, "a loop: not placed")
end

return checks()
