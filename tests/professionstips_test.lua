-- Gold Forever: Professions' icons (ProfessionsKit.Icon, gold-forever/addon#114): hovering one shows the game's
-- tooltip beside it, the item's or, for a recipe that makes none (an enchant), its spell's; shift compares, a
-- shift-click links it in chat and a ctrl-click tries it on, as the game's own window does. On the preview's
-- stand-in frames (tools/preview/widgets.lua).

-- run.js runs the tests from tests/.
PREVIEW_DIR, REPO_DIR = "../tools/preview", ".."
local W = dofile(PREVIEW_DIR .. "/widgets.lua")
UIParent, CreateFrame = W.UIParent, W.CreateFrame

-- The game's tooltip, its modifiers and its chat links, as calls recorded.
local calls, held = {}, {}
local function record(what)
	calls[#calls + 1] = what
end
local owner
GameTooltip = {
	SetOwner = function(_, o, anchor)
		owner = o
		record("owner " .. anchor)
	end,
	GetOwner = function() return owner end,
	SetItemByID = function(_, id) record("item " .. id) end,
	SetSpellByID = function(_, id) record("spell " .. id) end,
	AddLine = function() end,
	Show = function() record("show") end,
	Hide = function()
		owner = nil
		record("hide")
	end,
}
function IsModifiedClick(name) return held[name] == true end
function GameTooltip_ShowCompareItem() record("compare") end
function GameTooltip_HideShoppingTooltips() end
function GetItemInfo(id) return "Item " .. id, "|Hitem:" .. id .. "|h[Item " .. id .. "]|h" end
function GetSpellLink(id) return "|Hspell:" .. id .. "|h[Spell " .. id .. "]|h" end
function HandleModifiedItemClick(link)
	if held.CHATLINK or held.DRESSUP then
		record((held.CHATLINK and "link " or "dress ") .. link)
		return true
	end
	return false
end
function ChatEdit_InsertLink(link)
	record("link " .. link)
	return true
end

local ns = { L = setmetatable({}, { __index = function(_, k) return k end }) }
ns.Theme = { color = {}, icon = function(name) return name end }
ns.UI = { solid = function(f, layer) return f:CreateTexture(nil, layer) end }
assert(load(SOURCES["UIData.lua"], "@UIData.lua"))("GoldForever", ns)
assert(load(SOURCES["ProfessionsEnchant.lua"], "@ProfessionsEnchant.lua"))("GoldForever_Professions", ns)
assert(load(SOURCES["ProfessionsClient.lua"], "@ProfessionsClient.lua"))("GoldForever_Professions", ns)
assert(load(SOURCES["ProfessionsKit.lua"], "@ProfessionsKit.lua"))("GoldForever_Professions", ns)
local Kit = ns.ProfessionsKit

local function hover(icon)
	calls = {}
	W.state[icon].scripts.OnEnter(icon)
	return table.concat(calls, ", ")
end
local function leave(icon)
	calls = {}
	W.state[icon].scripts.OnLeave(icon)
	return table.concat(calls, ", ")
end
local function click(icon, button)
	calls = {}
	W.state[icon].scripts.OnMouseUp(icon, button or "LeftButton")
	return table.concat(calls, ", ")
end

local ELIXIR, LIFEROOT, BOOTS = 2454, 3357, 7863
local row = W.CreateFrame("Button", nil, UIParent)
local chosen = 0
row:SetScript("OnClick", function() chosen = chosen + 1 end)
local icon = Kit.Icon(row, 18)

-- A recipe's made item, a reagent, an enchant.
icon:SetIcon("elixir", ELIXIR, 2334)
eq(icon:IsMouseEnabled(), true, "an icon with an item takes the pointer")
eq(hover(icon), "owner ANCHOR_RIGHT, item 2454, show", "a made item: its tooltip beside the icon")
eq(leave(icon), "hide", "hidden on leave")
icon:SetIcon("root", LIFEROOT)
eq(hover(icon), "owner ANCHOR_RIGHT, item 3357, show", "a reagent: its item's tooltip")
icon:SetIcon("boots", nil, BOOTS)
eq(hover(icon), "owner ANCHOR_RIGHT, spell 7863, show", "an enchant, which makes no item: the recipe's spell")
icon:SetIcon(nil)
eq(icon:IsMouseEnabled(), false, "an empty icon takes no pointer")
icon:SetIcon("blank")
eq(icon:IsMouseEnabled(), false, "an icon standing for nothing takes no pointer")

-- Shift compares, as the game's tooltips do; pressed or let go while hovering, the tooltip follows.
icon:SetIcon("elixir", ELIXIR, 2334)
held.COMPAREITEMS = true
eq(hover(icon), "owner ANCHOR_RIGHT, item 2454, show, compare", "shift-hover: compared with what is worn")
calls = {}
held.COMPAREITEMS = nil
W.fire("MODIFIER_STATE_CHANGED", "LSHIFT", 0)
eq(table.concat(calls, ", "), "owner ANCHOR_RIGHT, item 2454, show", "shift let go while hovering: the comparison goes")
icon:SetIcon("boots", nil, BOOTS)
held.COMPAREITEMS = true
eq(hover(icon), "owner ANCHOR_RIGHT, spell 7863, show", "a spell is never compared")
held.COMPAREITEMS = nil
leave(icon)
calls = {}
W.fire("MODIFIER_STATE_CHANGED", "LSHIFT", 1)
eq(table.concat(calls, ", "), "", "not hovering: nothing redrawn")

-- Shift-click links it in chat, ctrl-click tries it on; a plain click is the row's.
icon:SetIcon("elixir", ELIXIR, 2334)
held.CHATLINK = true
eq(click(icon), "link |Hitem:2454|h[Item 2454]|h", "shift-click: the item linked in chat")
held.CHATLINK = nil
held.DRESSUP = true
eq(click(icon), "dress |Hitem:2454|h[Item 2454]|h", "ctrl-click: the dressing room")
held.DRESSUP = nil
icon:SetIcon("boots", nil, BOOTS)
held.CHATLINK = true
eq(click(icon), "link |Hspell:7863|h[Spell 7863]|h", "shift-click on an enchant: its spell linked")
held.CHATLINK = nil
eq(chosen, 0, "a modified click is not the row's")
click(icon)
eq(chosen, 1, "a plain click on the icon chooses the row, as before")

return checks()
