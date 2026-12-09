-- Gold Forever: Professions' client (ProfessionsClient.lua): the game's profession window put out of sight
-- while ours shows and given back exactly as it was (gold-forever/addon#104), on the preview's stand-in
-- frames (tools/preview/widgets.lua).

-- run.js runs the tests from tests/.
PREVIEW_DIR, REPO_DIR = "../tools/preview", ".."
local W = dofile(PREVIEW_DIR .. "/widgets.lua")
UIParent = W.UIParent

local ns = {}
assert(load(SOURCES["ProfessionsClient.lua"], "@ProfessionsClient.lua"))("GoldForever_Professions", ns)
local Client = ns.ProfessionsClient

-- The game's window as the game left it: two points, its own scale and alpha, taking clicks.
ProfessionsFrame = W.CreateFrame("Frame", "ProfessionsFrame", UIParent)
local host = ProfessionsFrame
host:SetSize(942, 658)
host:SetPoint("TOPLEFT", UIParent, "TOPLEFT", 16, -116)
host:SetPoint("BOTTOMRIGHT", UIParent, "TOPLEFT", 958, -774)
host:SetScale(0.9)
host:SetAlpha(0.95)
host:EnableMouse(true)

local function look()
	local out = { scale = host:GetScale(), alpha = host:GetAlpha(), mouse = host:IsMouseEnabled(), points = {} }
	for i = 1, host:GetNumPoints() do
		local point, rel, relPoint, x, y = host:GetPoint(i)
		out.points[i] = table.concat({ point, tostring(rel == UIParent), relPoint, x, y }, " ")
	end
	return out
end
local function same(a, b, what)
	eq(a.scale, b.scale, what .. ": scale")
	eq(a.alpha, b.alpha, what .. ": alpha")
	eq(a.mouse, b.mouse, what .. ": mouse")
	eq(table.concat(a.points, "; "), table.concat(b.points, "; "), what .. ": points")
end

local redrawn = 0
function TradeSkillFrame_Update() redrawn = redrawn + 1 end

local before = look()
Client.conceal()
local out = look()
eq(out.scale, 0.9, "out of sight: its scale untouched (a layout at a tiny scale does not come back)")
eq(out.alpha, 0, "out of sight: see-through")
eq(out.mouse, false, "out of sight: takes no click")
eq(host:IsShown(), true, "out of sight but open: crafting still works")
local r = W.rect(W.state[host])
eq(r and r.right <= 0, true, "out of sight: moved off the screen")

Client.conceal()
Client.reveal()
same(look(), before, "back after concealing twice")
eq(redrawn, 1, "back: the game asked to redraw its list")

-- Ours, the game's, ours, the game's again: as it was.
for _ = 1, 2 do
	Client.conceal()
	Client.reveal()
end
same(look(), before, "back after switching twice more")
Client.reveal()
same(look(), before, "back once too often changes nothing")
eq(redrawn, 3, "redrawn on each return only")
return checks()
