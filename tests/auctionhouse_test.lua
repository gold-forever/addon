-- Gold Forever: Auction House (a concept): what the window reads out of the player's own scans. An item's
-- cheapest unit and market value in a scan, a listing's verdict against the market value, the Browse
-- groups, the deals of the latest scan, and an item's price line over the scans.

local ns = {}
loadEncode(ns)
assert(load(SOURCES["AuctionHouseView.lua"], "@AuctionHouseView.lua"))("GoldForever_AuctionHouse", ns)
local V = ns.AuctionHouseView

-- A scan's rows as Market.lua saves them ("item,unit,qty,auctions,left", ";" between, in chunks).
local function scan(t, market, rows)
	return { t = t, kind = "full", market = market, rows = { table.concat(rows, ";") } }
end

-- Reading a scan ----------------------------------------------------------------------------------------

local s = scan(100, "m", { "2589,120,10,1,4", "2589,100,5,1,4", "2589,300,40,2,4", "10221:612,50000,1,1,4", "2447,25,20,1,4" })
local items = V.items(s)
eq(items[2589].cheapest, 100, "an item's cheapest unit across its rows")
eq(items[2589].units, 55, "its units summed")
eq(items[2589].auctions, 4, "its auctions summed")
eq(items[2589].market, 108, "its market value: the scan's own, over the cheapest 15% of its units")
eq(items[10221].cheapest, 50000, "gear by its item ID, whatever its item level")
eq(items[2447].units, 20, "a commodity of one row")
eq(V.items(nil), nil, "no scan: nothing")
eq(next(V.items({ rows = {} })), nil, "an empty scan: no items")

-- An item's listings in a scan: its prices, cheapest first, the units at each summed.
local l = V.listings(s, 2589)
eq(#l, 3, "three prices of Linen Cloth")
eq(l[1].unit .. "x" .. l[1].units, "100x5", "cheapest first, with its units")
eq(l[3].unit .. "x" .. l[3].units, "300x40", "dearest last")
local twice = V.listings(scan(1, "m", { "2589,100,5,1,4", "2589,100,7,1,4" }), 2589)
eq(#twice .. ":" .. twice[1].units, "1:12", "one price twice: its units summed")
eq(#V.listings(s, 999), 0, "an item not listed: none")
eq(#V.listings(nil, 2589), 0, "no scan: none")

-- Verdicts ----------------------------------------------------------------------------------------------

eq(V.verdict(80, 100), "cheap", "a fifth under market value: cheap")
eq(V.verdict(85, 100), "cheap", "15% under: cheap")
eq(V.verdict(86, 100), "fair", "just over 15% under: fair")
eq(V.verdict(114, 100), "fair", "14% over: fair")
eq(V.verdict(115, 100), "dear", "15% over: dear")
eq(V.verdict(230, 200), "dear", "15% over exactly, whatever the market value")
eq(V.verdict(170, 200), "cheap", "15% under exactly: cheap")
eq(V.verdict(100, nil), nil, "no market value: no verdict")
eq(V.verdict(nil, 100), nil, "no listing: no verdict")

-- Browse: groups by item class, names searched -----------------------------------------------------------

local NAMES = { [2589] = "Linen Cloth", [10221] = "Arcane Sash", [2447] = "Peacebloom" }
local CLASS = { [2589] = 7, [10221] = 4, [2447] = 7 }
local function browse(query)
	return V.groups(items, { query = query, name = function(id) return NAMES[id] end, class = function(id) return CLASS[id] end,
		className = function(c) return c == 7 and "Trade Goods" or c == 4 and "Armor" or nil end })
end
local g = browse("")
eq(#g, 2, "two classes, two groups")
eq(g[1].name, "Armor", "groups by their class's name")
eq(g[2].name, "Trade Goods", "then the next")
eq(g[2].items[1].id, 2589, "items by name in a group: Linen Cloth")
eq(g[2].items[2].id, 2447, "then Peacebloom")
g = browse("PEACE")
eq(#g, 1, "a search keeps the groups that match")
eq(g[1].items[1].id, 2447, "by name, whatever the case")
eq(#browse("nothing like it"), 0, "no match: no groups")
local other = V.groups(items, { name = function(id) return NAMES[id] end, class = function() return nil end, className = function() return nil end })
eq(other[1].name, nil, "an item of no known class: a group without a name")
local mixed = V.groups(items, { name = function(id) return NAMES[id] end, class = function(id) return id ~= 2447 and CLASS[id] or nil end,
	className = function(c) return c == 7 and "Trade Goods" or c == 4 and "Armor" or nil end })
eq(#mixed .. ":" .. tostring(mixed[3].name), "3:nil", "the group of no known class comes last")

-- Deals: under the vendor's price, or well under market value ---------------------------------------------

local VENDOR = { [2589] = 110, [2447] = 5 }
local MARKET = { [2589] = 300, [2447] = 100, [10221] = 60000 }
local deals = V.deals(items, function(id) return VENDOR[id] end, function(id) return MARKET[id] end, s)
eq(#deals, 2, "two deals")
eq(deals[1].id, 2447, "the biggest gain first: Peacebloom at a quarter of market")
eq(deals[1].kind, "market", "well under market")
eq(deals[1].gain, 75, "gain: market less the price")
eq(deals[2].id, 2589, "Linen under the vendor's price")
eq(deals[2].kind, "vendor", "a vendor deal: sure money")
eq(deals[2].gain, 10, "gain: the vendor's price less the price")
eq(deals[2].units, 5, "the units at that price only")
local ordered = V.deals({ [1] = { cheapest = 50 }, [2] = { cheapest = 10 }, [3] = { cheapest = 100 } },
	function(id) return ({ 60, 40, 300 })[id] end, function() return nil end)
eq(ordered[1].id .. "," .. ordered[2].id .. "," .. ordered[3].id, "3,2,1", "by gain a unit, not by item")
local none = V.deals(items, function() return nil end, function(id) return id == 10221 and 60000 or nil end)
eq(#none, 0, "Arcane Sash at 5/6 of market is no deal")

-- The price line: an item's cheapest unit in each full scan of the market, oldest first --------------------

local scans = {
	scan(300, "m", { "2589,90,5,1,4" }),
	scan(100, "m", { "2589,120,5,1,4" }),
	scan(200, "other", { "2589,1,5,1,4" }),
	{ t = 250, kind = "targeted", market = "m", rows = { "2589,5,5,1,4" } },
	scan(150, "m", { "2447,5,5,1,4" }),
	scan(400, "m", { "2589,100,5,1,4" }),
}
local line = V.priceLine(scans, function(x) return x.market == "m" end, 2589)
eq(#line, 3, "three full scans of the market list it")
eq(table.concat(line, ","), "120,90,100", "oldest first, the cheapest unit in each")
eq(#V.priceLine(scans, function(x) return x.market == "m" end, 999), 0, "an item never listed: no line")

-- Browse's filters, as the classic Browse has them: name, level range, rarity, usable items, the category tree -----

-- An item as the client knows it: quality, required level, class, subclass and slot ("" for none); a field
-- nil while the client has not said yet.
local CLOTH_CHEST = { quality = 3, level = 52, class = 4, sub = 1, slot = "INVTYPE_ROBE" }
local PLATE_HEAD = { quality = 4, level = 60, class = 4, sub = 4, slot = "INVTYPE_HEAD" }
local WAND = { quality = 2, level = 40, class = 2, sub = 19, slot = "INVTYPE_RANGEDRIGHT" }
local HERB = { quality = 1, level = 0, class = 7, sub = 9, slot = "" }
local RING = { quality = 2, level = 30, class = 4, sub = 0, slot = "INVTYPE_FINGER" }
local PRIEST40 = { level = 40, class = "PRIEST" }
local WARRIOR60 = { level = 60, class = "WARRIOR" }
local M = function(info, f, player) return V.match(info, f, player or PRIEST40) end

eq(M(CLOTH_CHEST, {}), true, "no filter: everything")
-- Level range: the required level, both ends kept.
eq(M(CLOTH_CHEST, { minLevel = 52 }), true, "at the least level: kept")
eq(M(CLOTH_CHEST, { minLevel = 53 }), false, "under it: not")
eq(M(CLOTH_CHEST, { maxLevel = 52 }), true, "at the most level: kept")
eq(M(CLOTH_CHEST, { maxLevel = 51 }), false, "over it: not")
eq(M(CLOTH_CHEST, { minLevel = 60, maxLevel = 50 }), true, "the ends the wrong way round: read as 50 to 60")
eq(M(HERB, { maxLevel = 10 }), true, "no required level counts as 0")
-- Rarity: that quality or better, as the classic one is.
eq(M(CLOTH_CHEST, { rarity = 3 }), true, "rare at rare: kept")
eq(M(PLATE_HEAD, { rarity = 3 }), true, "epic at rare: kept, better")
eq(M(WAND, { rarity = 3 }), false, "uncommon at rare: not")
eq(M(HERB, { rarity = 0 }), true, "poor: everything")
-- Category: the class, the subclass, the slot; a chest takes robes too.
eq(M(CLOTH_CHEST, { category = { class = 4 } }), true, "armor in Armor")
eq(M(WAND, { category = { class = 4 } }), false, "a weapon not in Armor")
eq(M(CLOTH_CHEST, { category = { class = 4, sub = 1 } }), true, "cloth in Cloth")
eq(M(PLATE_HEAD, { category = { class = 4, sub = 1 } }), false, "plate not in Cloth")
eq(M(CLOTH_CHEST, { category = { class = 4, sub = 1, slot = "INVTYPE_CHEST" } }), true, "a robe in Chest")
eq(M(CLOTH_CHEST, { category = { class = 4, sub = 1, slot = "INVTYPE_HEAD" } }), false, "a robe not in Head")
eq(M(HERB, { category = { class = 4, sub = 0, slot = "INVTYPE_FINGER" } }), false, "an item of no slot in no slot")
-- Usable: the level, and for armor and weapons the class's proficiency.
eq(M(CLOTH_CHEST, { usable = true }), false, "level 52 for a level 40: not usable")
eq(M(CLOTH_CHEST, { usable = true }, { level = 60, class = "PRIEST" }), true, "cloth for a priest of 60: usable")
eq(M(PLATE_HEAD, { usable = true }, { level = 60, class = "PRIEST" }), false, "plate for a priest: not")
eq(M(PLATE_HEAD, { usable = true }, WARRIOR60), true, "plate for a warrior: usable")
eq(M(WAND, { usable = true }), true, "a wand for a priest of 40: usable")
eq(M(WAND, { usable = true }, WARRIOR60), false, "a wand for a warrior: not")
eq(M(RING, { usable = true }, WARRIOR60), true, "a ring (armor, miscellaneous) for anyone")
eq(M(HERB, { usable = true }), true, "a trade good, no level: usable")
eq(M(PLATE_HEAD, { usable = true }, { level = 60, class = "DEATHKNIGHT" }), true, "a class the table has not: the level only")
-- Not known yet: nil, while a filter needs what is missing; known parts still rule an item out.
local SHELL = { class = 4, sub = 1, slot = "INVTYPE_CHEST" } -- class and slot instant, quality and level not
eq(M(SHELL, { category = { class = 4, sub = 1 } }), true, "the category needs no more than the instant info")
eq(M(SHELL, { rarity = 2 }), nil, "rarity of an item not loaded yet: not known")
eq(M(SHELL, { minLevel = 10 }), nil, "level of one not loaded: not known")
eq(M(SHELL, { usable = true }), nil, "usable of one not loaded: not known")
eq(M(SHELL, { category = { class = 2 }, rarity = 2 }), false, "but not a weapon, whatever its rarity")
eq(M(nil, { category = { class = 2 } }), nil, "nothing known: not known")
eq(M(nil, {}), true, "nothing known, no filter: kept")
-- Combined: every filter at once.
local ALL = { category = { class = 4, sub = 1 }, minLevel = 50, maxLevel = 55, rarity = 3, usable = true }
eq(M(CLOTH_CHEST, ALL, { level = 60, class = "MAGE" }), true, "cloth, 52, rare, usable by a mage of 60: kept")
eq(M(CLOTH_CHEST, ALL, { level = 60, class = "WARRIOR" }), true, "a warrior wears cloth too")
eq(M(CLOTH_CHEST, ALL, { level = 51, class = "MAGE" }), false, "a mage of 51: not usable yet")
local up = { category = ALL.category, minLevel = 53, maxLevel = 55, rarity = 3, usable = true }
eq(M(CLOTH_CHEST, up, { level = 60, class = "MAGE" }), false, "one filter off (level): out")

-- Level boxes: a whole level of 1 or more, else no bound.
eq(V.level("42"), 42, "a level")
eq(V.level(" 7 "), 7, "spaces round it")
eq(V.level(""), nil, "empty: no bound")
eq(V.level("abc"), nil, "not a number: no bound")
eq(V.level("0"), nil, "0: no bound")
eq(V.level("4.5"), 4, "a fraction: its whole part")

-- Any filter set: Reset has something to clear.
eq(V.active({ query = "" }), false, "nothing set")
eq(V.active({ query = "lotus" }), true, "a name")
eq(V.active({ usable = false, rarity = nil }), false, "usable off")
eq(V.active({ category = { class = 2 } }), true, "a category")

-- Browse with the filters: what matches, and how many are still loading.
local INFO = { [2589] = HERB, [2447] = HERB, [10221] = CLOTH_CHEST }
local function filtered(filter, info, player)
	return V.groups(items, { name = function(id) return NAMES[id] end, class = function(id) return CLASS[id] end,
		className = function(c) return c == 7 and "Trade Goods" or c == 4 and "Armor" or nil end,
		filter = filter, info = function(id) return (info or INFO)[id] end, player = player or PRIEST40 })
end
local fg, pending = filtered({ category = { class = 4 } })
eq(#fg .. ":" .. fg[1].items[1].id .. ":" .. pending, "1:10221:0", "Armor: the sash alone, none loading")
fg, pending = filtered({ rarity = 1 }, { [2589] = HERB, [10221] = CLOTH_CHEST })
eq(#fg[1].items + #fg[2].items .. ":" .. pending, "2:1", "rarity: Peacebloom not loaded yet, counted as loading")
fg = filtered({ query = "linen", category = { class = 7 }, usable = true })
eq(#fg .. ":" .. fg[1].items[1].id, "1:2589", "name, category and usable together")
fg, pending = filtered({ query = "sash", usable = true })
eq(#fg .. ":" .. pending, "0:0", "the sash by name, not usable at 40: none")
eq(filtered({})[1].name, "Armor", "no filter: as before")

-- The category tree, as the classic Browse has it.
local TOP = {}
for _, c in ipairs(V.CATEGORIES) do
	TOP[#TOP + 1] = c.name
end
eq(table.concat(TOP, ", "), "Weapon, Armor, Container, Consumable, Trade Goods, Projectile, Quiver, Recipe, Reagent, Miscellaneous",
	"its ten categories, in the classic order")
local function names(lines)
	local out = {}
	for _, l in ipairs(lines) do
		out[#out + 1] = string.rep(">", l.depth) .. l.name .. (l.chosen and "*" or "")
	end
	return table.concat(out, ",")
end
local closed = V.tree(nil)
eq(#closed .. ":" .. closed[1].name .. ":" .. tostring(closed[1].chosen), "11:All:true", "closed: All, chosen, and the ten")
local armor = V.tree({ class = 4 })
eq(names(armor):match("Armor%*,[^W]*Container") ~= nil, true, "Armor chosen: its subclasses under it")
eq(names(armor):find(">Cloth,", 1, true) ~= nil and names(armor):find(">>", 1, true) == nil, true, "Cloth shown, no slots yet")
local cloth = V.tree({ class = 4, sub = 1 })
eq(names(cloth):find(">Cloth*,>>Head,", 1, true) ~= nil, true, "Cloth chosen: its slots under it")
eq(names(cloth):find(">>Back,", 1, true) ~= nil, true, "cloth has Back, a cloak")
eq(names(V.tree({ class = 4, sub = 4 })):find(">>Back,", 1, true), nil, "plate has none")
local chest = V.tree({ class = 4, sub = 1, slot = "INVTYPE_CHEST" })
eq(names(chest):find(">>Chest*", 1, true) ~= nil, true, "a slot chosen")
eq(names(V.tree({ class = 2 })):find(">Wands,", 1, true) ~= nil, true, "Weapon's subclasses: Wands among them")
eq(names(V.tree({ class = 5 })):find(">", 1, true), nil, "Reagent has none")
eq(#V.tree({ class = 4, sub = 1 }) <= 29, true, "the longest tree fits the column: 29 lines at most")
for _, c in ipairs(V.CATEGORIES) do
	eq(#V.tree({ class = c.class, sub = c.subs and c.subs[1] and c.subs[1].sub }) <= 29, true, c.name .. "'s tree fits too")
end
-- Picking: a node chosen; the chosen one again closes it, back to its parent.
local function same(a, b)
	return (a and a.class) == (b and b.class) and (a and a.sub) == (b and b.sub) and (a and a.slot) == (b and b.slot)
end
eq(same(V.pick(nil, { class = 4 }), { class = 4 }), true, "Armor picked")
eq(same(V.pick({ class = 4 }, { class = 4 }), nil), true, "Armor again: back to All")
eq(same(V.pick({ class = 4, sub = 1 }, { class = 4, sub = 1 }), { class = 4 }), true, "Cloth again: back to Armor")
eq(same(V.pick({ class = 4, sub = 1, slot = "INVTYPE_HEAD" }, { class = 4, sub = 1, slot = "INVTYPE_HEAD" }), { class = 4, sub = 1 }), true, "Head again: back to Cloth")
eq(same(V.pick({ class = 4, sub = 1 }, { class = 4 }), { class = 4 }), true, "Armor from under it: Armor, closed down to it")
eq(same(V.pick({ class = 4 }, nil), nil), true, "All picked")

-- The core loads it (Tools/AuctionState.lua): at the auction house after the panel, only while turned on -------

local function core(settings)
	local handlers, loaded, said, emitted = {}, {}, {}, {}
	local c = { commands = {}, ah = nil }
	c.on = function(event, _, fn) handlers[event] = fn end
	c.listen = function() end
	c.loadOnDemand = function(addon) loaded[#loaded + 1] = addon end
	c.db = function() return { settings = settings } end
	c.settings = function(name, defaults)
		settings[name] = settings[name] or defaults
		return settings[name]
	end
	c.say = function(text) said[#said + 1] = text end
	c.emit = function(name, value) emitted[#emitted + 1] = name .. "=" .. tostring(value) end
	assert(load(SOURCES["AuctionState.lua"], "@AuctionState.lua"))("GoldForever", c)
	return c, handlers, loaded, said, emitted
end

local _, on, loaded = core({})
on.AUCTION_HOUSE_SHOW()
eq(table.concat(loaded, ", "), "GoldForever_Auctions", "off by default: only the panel loads at the auction house")

_, on, loaded = core({ auctionHouse = { on = false } })
on.AUCTION_HOUSE_SHOW()
eq(table.concat(loaded, ", "), "GoldForever_Auctions", "turned off: only the panel")

_, on, loaded = core({ auctionHouse = { on = true } })
on.AUCTION_HOUSE_SHOW()
eq(table.concat(loaded, ", "), "GoldForever_Auctions, GoldForever_AuctionHouse", "turned on: the window too, after the panel whose tools it drives")

local saved = {}
local c, _, loadedNow, said, emitted = core(saved)
c.commands.ahwindow()
eq(saved.auctionHouse.on, true, "/gf ahwindow turns it on")
eq(#said, 1, "and says so")
eq(emitted[1], "auctionHouseSwitched=true", "the window hears it")
eq(#loadedNow, 0, "away from the auction house nothing loads")
AuctionHouseFrame = { IsShown = function() return true end }
c.commands.ahwindow()
eq(saved.auctionHouse.on, false, "again: off")
eq(emitted[2], "auctionHouseSwitched=false", "the window hears that too")
c.commands.ahwindow()
eq(table.concat(loadedNow, ", "), "GoldForever_AuctionHouse", "turned on at the auction house: loaded at once")
AuctionHouseFrame = nil

return checks()
