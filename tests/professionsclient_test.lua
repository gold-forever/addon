-- Gold Forever: Professions' client (ProfessionsClient.lua): the game's profession window put out of sight
-- while ours shows and given back exactly as it was (gold-forever/addon#104), on the preview's stand-in
-- frames (tools/preview/widgets.lua).

-- run.js runs the tests from tests/.
PREVIEW_DIR, REPO_DIR = "../tools/preview", ".."
local W = dofile(PREVIEW_DIR .. "/widgets.lua")
UIParent = W.UIParent

local ns = {}
assert(load(SOURCES["ProfessionsEnchant.lua"], "@ProfessionsEnchant.lua"))("GoldForever_Professions", ns)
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

-- A recipe's cooldown (gold-forever/addon#105): the core's reading where it loaded, else none and no error.
eq(Client.cooldown(18560), nil, "no reading: no cooldown")
ns.recipeCooldown = function(id) return id == 18560 and 32400 or 0 end
eq(Client.cooldown(18560), 32400, "the seconds left")
eq(Client.cooldown(2330), 0, "none on a recipe without one")
eq(Client.spellName(18560), nil, "no spell call: no name")
C_Spell = { GetSpellName = function(id) return id == 18560 and "Mooncloth" or nil end }
eq(Client.spellName(18560), "Mooncloth", "a recipe's name from its spell")

-- An enchant's target (addon#111): the equippable items in the bags, never the bank's or what is worn.
eq(#Client.bagItems(), 0, "no container call: no items")
local BAG = {
	[0] = { [1] = { itemID = 2470, hyperlink = "|cff1eff00|Hitem:2470::::::::30|h[Reinforced Leather Vest]|h|r" },
		[2] = { itemID = 2589, hyperlink = "|cffffffff|Hitem:2589::::::::30|h[Linen Cloth]|h|r" } },
	[3] = { [4] = { itemID = 4314, hyperlink = "|cff1eff00|Hitem:4314:1883::::::::30|h[Guardian Cloak]|h|r" } },
	[-1] = { [1] = { itemID = 2470, hyperlink = "|cff1eff00|Hitem:2470::::::::30|h[Reinforced Leather Vest]|h|r" } },
	[5] = { [1] = { itemID = 4314, hyperlink = "|cff1eff00|Hitem:4314::::::::30|h[Guardian Cloak]|h|r" } },
}
C_Container = {
	GetContainerNumSlots = function(bag) return BAG[bag] and 4 or 0 end,
	GetContainerItemInfo = function(bag, slot) return BAG[bag] and BAG[bag][slot] end,
}
local WORN = { [2470] = "INVTYPE_CHEST", [4314] = "INVTYPE_CLOAK", [2589] = "" }
C_Item = { GetItemInfoInstant = function(id) return id, "", "", WORN[id], 134581 end,
	GetItemGUID = function(at) return "Item-" .. at.bag .. "-" .. at.slot end }
ItemLocation = { CreateFromBagAndSlot = function(_, bag, slot) return { bag = bag, slot = slot } end }
local items = Client.bagItems()
eq(#items, 2, "the vest and the cloak; not the cloth, the bank's or the worn")
eq(items[1].key, "Item-0-1", "an item known by its GUID")
eq(items[1].equip, "INVTYPE_CHEST", "where it is worn")
eq(items[1].name, "Reinforced Leather Vest", "its name from its link")
eq(items[1].enchanted, false, "no enchant on the vest")
eq(items[2].bag .. ":" .. items[2].slot, "3:4", "the cloak in bag 3, slot 4")
eq(items[2].enchanted, true, "the cloak's enchant")
C_Item.GetItemGUID = nil
eq(Client.bagItems()[1].key, BAG[0][1].hyperlink, "no GUID call: known by its link")

-- Crafting: onto the target with the game's enchant call, else as before (the game asks for the item).
local calls = {}
C_TradeSkillUI = {
	CraftRecipe = function(id, n) calls[#calls + 1] = "recipe " .. id .. " x" .. n end,
	CraftEnchant = function(id, n, reagents, at) calls[#calls + 1] = "enchant " .. id .. " x" .. n .. " on " .. at.bag .. ":" .. at.slot .. " " .. type(reagents) end,
}
eq(Client.craft(20028, 3, items[2]), true, "crafted onto the cloak")
eq(calls[1], "enchant 20028 x3 on 3:4 table", "the enchant call with the cloak's place")
eq(Client.craft(20028, 1), true, "crafted with no target")
eq(calls[2], "recipe 20028 x1", "no target: the craft call, as before")
C_TradeSkillUI.CraftEnchant = nil
eq(Client.craft(20028, 2, items[2]), true, "no enchant call: crafted as before")
eq(calls[3], "recipe 20028 x2", "the game asks for the item")
C_TradeSkillUI = nil
eq(Client.craft(20028, 1, items[2]), false, "no craft call at all: not crafted")
return checks()
