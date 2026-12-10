-- Gold Forever: Professions, an enchant's target (ProfessionsEnchant.lua, gold-forever/addon#111): the slot an
-- enchant goes on, the bag items it can go on, the one suggested, and the target kept or let go.

local ns = {}
assert(load(SOURCES["ProfessionsEnchant.lua"], "@ProfessionsEnchant.lua"))("GoldForever_Professions", ns)
local E = ns.ProfessionsEnchant

-- The slot, from the enchant's name as the game gives it --------------------------------------------------

eq(E.slot("Enchant Chest - Superior Stamina"), "chest", "a chest enchant")
eq(E.slot("Enchant Boots - Stamina"), "boots", "boots")
eq(E.slot("Enchant Bracer - Minor Health"), "bracer", "a bracer")
eq(E.slot("Enchant Cloak - Minor Resistance"), "cloak", "a cloak")
eq(E.slot("Enchant Gloves - Mining"), "gloves", "gloves")
eq(E.slot("Enchant Weapon - Minor Beastslayer"), "weapon", "a weapon")
eq(E.slot("Enchant 2H Weapon - Lesser Intellect"), "twohand", "a two-handed weapon, not any weapon")
eq(E.slot("Enchant Shield - Lesser Protection"), "shield", "a shield")
eq(E.slot("Runed Copper Rod"), nil, "not an enchant: no slot")
eq(E.slot("Lesser Eternal Wand"), nil, "a wand Enchanting makes: no slot")
eq(E.slot(nil), nil, "no name: no slot")

-- Which items fit, by where they are worn ------------------------------------------------------------------

eq(E.fits("chest", "INVTYPE_CHEST"), true, "a chest piece")
eq(E.fits("chest", "INVTYPE_ROBE"), true, "a robe is a chest piece")
eq(E.fits("chest", "INVTYPE_LEGS"), false, "legs are not")
eq(E.fits("boots", "INVTYPE_FEET"), true, "boots on feet")
eq(E.fits("bracer", "INVTYPE_WRIST"), true, "a bracer on the wrist")
eq(E.fits("cloak", "INVTYPE_CLOAK"), true, "a cloak")
eq(E.fits("gloves", "INVTYPE_HAND"), true, "gloves on the hands")
eq(E.fits("shield", "INVTYPE_SHIELD"), true, "a shield")
eq(E.fits("shield", "INVTYPE_HOLDABLE"), false, "an off-hand that is no shield")
eq(E.fits("weapon", "INVTYPE_WEAPON"), true, "a one-hander")
eq(E.fits("weapon", "INVTYPE_WEAPONMAINHAND"), true, "a main hand")
eq(E.fits("weapon", "INVTYPE_WEAPONOFFHAND"), true, "an off hand weapon")
eq(E.fits("weapon", "INVTYPE_2HWEAPON"), true, "a weapon enchant goes on a two-hander too")
eq(E.fits("weapon", "INVTYPE_RANGED"), false, "a bow is not a weapon here")
eq(E.fits("twohand", "INVTYPE_2HWEAPON"), true, "a two-hander")
eq(E.fits("twohand", "INVTYPE_WEAPON"), false, "a two-handed enchant not on a one-hander")
eq(E.fits(nil, "INVTYPE_CHEST"), false, "no slot: nothing fits")
eq(E.fits("chest", nil), false, "nothing worn: does not fit")

-- An enchant already on an item, from its link -------------------------------------------------------------

eq(E.enchanted("|cff1eff00|Hitem:2470:1883:0:0:0:0:0:0:30|h[Reinforced Leather Vest]|h|r"), true, "an enchant ID in the link")
eq(E.enchanted("|cff1eff00|Hitem:2470::::::::30|h[Reinforced Leather Vest]|h|r"), false, "none: empty")
eq(E.enchanted("|cff1eff00|Hitem:2470:0:0:0|h[Reinforced Leather Vest]|h|r"), false, "none: 0")
eq(E.enchanted(nil), false, "no link: none known")

-- The bag items it can go on, and the one suggested ----------------------------------------------------------

local function item(key, equip, enchanted)
	return { key = key, equip = equip, enchanted = enchanted }
end
local BAGS = {
	item("legs", "INVTYPE_LEGS"),
	item("old vest", "INVTYPE_CHEST", true),
	item("robe", "INVTYPE_ROBE"),
	item("vest", "INVTYPE_CHEST"),
}
local function keys(list)
	local out = {}
	for _, i in ipairs(list) do
		out[#out + 1] = i.key
	end
	return table.concat(out, ", ")
end
eq(keys(E.candidates("chest", BAGS)), "old vest, robe, vest", "the chest pieces, an enchanted one too: the player may choose it")
eq(keys(E.candidates("boots", BAGS)), "", "no boots in the bags")
eq(E.suggest("chest", BAGS).key, "robe", "the first chest piece with no enchant")
eq(E.suggest("chest", { BAGS[2] }), nil, "never an item with an enchant")
eq(E.suggest("boots", BAGS), nil, "nothing fits: nothing suggested")
eq(E.suggest(nil, BAGS), nil, "not an enchant: nothing suggested")

-- The target kept, moved with its item, or let go ------------------------------------------------------------

local target = item("vest", "INVTYPE_CHEST")
eq(E.keep(target, "chest", BAGS).key, "vest", "kept for another chest enchant")
eq(E.keep(target, "boots", BAGS), nil, "let go for an enchant of another slot")
eq(E.keep(target, "chest", { BAGS[1], BAGS[3] }), nil, "let go once it leaves the bags")
local moved = { item("vest", "INVTYPE_CHEST") }
moved[1].bag, moved[1].slot = 2, 7
eq(E.keep(target, "chest", moved).bag, 2, "the item where it now is in the bags")
local axe = item("axe", "INVTYPE_2HWEAPON")
eq(E.keep(axe, "weapon", { axe }).key, "axe", "a two-hander kept from a two-handed enchant to a weapon one")
local placed = { key = "link 1", id = 2470, bag = 0, slot = 3, equip = "INVTYPE_CHEST" }
local cast = { key = "link 2", id = 2470, bag = 0, slot = 3, equip = "INVTYPE_CHEST", enchanted = true }
eq(E.keep(placed, "chest", { cast }).key, "link 2", "known by its link, enchanted by the cast: the same item where it was")
cast.id = 4314
eq(E.keep(placed, "chest", { cast }), nil, "another item in its place: let go")
eq(E.keep(nil, "chest", BAGS), nil, "no target: none")
eq(E.replaces(BAGS[2]), true, "an enchanted target: the cast replaces its enchant")
eq(E.replaces(BAGS[4]), false, "an item with none: nothing replaced")
eq(E.replaces(nil), false, "no target: nothing replaced")

return checks()
