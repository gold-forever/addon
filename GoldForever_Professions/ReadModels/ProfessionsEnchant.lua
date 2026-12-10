-- Gold Forever: Professions, an enchant's target (gold-forever/addon#111), as the game's own window has it
-- ("Optional Target: Select Item to Enchant"): the slot an enchant goes on, the bag items it can go on, the
-- one suggested, and the target kept or let go. A bag item: { key, equip (its INVTYPE_), enchanted, bag, slot }.

local _, ns = ...

local Enchant = {}
ns.ProfessionsEnchant = Enchant

-- The slot in an enchant's name as the game gives it in English, "Enchant 2H Weapon" before "Enchant Weapon".
-- ASSUMED: Forever names its enchants as Classic does; another locale's names give no slot (Create as before).
local NAMES = {
	{ "^Enchant 2H Weapon", "twohand" },
	{ "^Enchant Weapon", "weapon" },
	{ "^Enchant Chest", "chest" },
	{ "^Enchant Boots", "boots" },
	{ "^Enchant Bracer", "bracer" },
	{ "^Enchant Cloak", "cloak" },
	{ "^Enchant Gloves", "gloves" },
	{ "^Enchant Shield", "shield" },
}

-- Where each slot's items are worn: a weapon enchant goes on a two-hander too, a two-handed one only on that.
local WORN = {
	chest = { INVTYPE_CHEST = true, INVTYPE_ROBE = true },
	boots = { INVTYPE_FEET = true },
	bracer = { INVTYPE_WRIST = true },
	cloak = { INVTYPE_CLOAK = true },
	gloves = { INVTYPE_HAND = true },
	shield = { INVTYPE_SHIELD = true },
	weapon = { INVTYPE_WEAPON = true, INVTYPE_WEAPONMAINHAND = true, INVTYPE_WEAPONOFFHAND = true, INVTYPE_2HWEAPON = true },
	twohand = { INVTYPE_2HWEAPON = true },
}

-- The slot an enchant goes on; nil for a recipe that is no enchant on gear.
function Enchant.slot(name)
	if type(name) ~= "string" then
		return nil
	end
	for _, n in ipairs(NAMES) do
		if name:find(n[1]) then
			return n[2]
		end
	end
	return nil
end

function Enchant.fits(slot, equip)
	local worn = slot and WORN[slot]
	return worn ~= nil and equip ~= nil and worn[equip] == true
end

-- Whether an item's link carries an enchant: its second field, after the item's ID.
function Enchant.enchanted(link)
	local id = type(link) == "string" and link:match("item:%-?%d+:(%d*)") or ""
	return id ~= "" and id ~= "0"
end

-- The bag items an enchant of `slot` can go on, in bag order.
function Enchant.candidates(slot, items)
	local out = {}
	for _, i in ipairs(items) do
		if Enchant.fits(slot, i.equip) then
			out[#out + 1] = i
		end
	end
	return out
end

-- The item suggested: the first that fits with no enchant of its own (one only the player may choose).
function Enchant.suggest(slot, items)
	for _, i in ipairs(Enchant.candidates(slot, items)) do
		if not i.enchanted then
			return i
		end
	end
	return nil
end

-- Whether a bag item is the target: by its key, else (a key from its link, which an enchant changes) the
-- same item in the same place.
local function same(i, target)
	return i.key == target.key or (target.id ~= nil and i.id == target.id and i.bag == target.bag and i.slot == target.slot)
end

-- The target as it now is in the bags, for an enchant of `slot`; nil once it has left them or does not fit.
function Enchant.keep(target, slot, items)
	if not target then
		return nil
	end
	for _, i in ipairs(items) do
		if same(i, target) then
			return Enchant.fits(slot, i.equip) and i or nil
		end
	end
	return nil
end

-- Whether casting on the target replaces an enchant it has.
function Enchant.replaces(target)
	return target ~= nil and target.enchanted == true
end
