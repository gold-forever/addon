-- Gold Forever: Auction House (a concept): what the window reads out of the player's own scans. An item's
-- cheapest unit and market value in a scan, a listing's verdict against the market value, the Browse
-- groups and filters, the deals of the latest scan, and an item's candles (the site's, else the scans').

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

-- A scan read once (addon#116: a draw read the whole scan again for each deal), its listings ready.
local r = V.read(s)
eq(V.read(s), r, "read again: the same, not read twice")
eq(r.count, 3, "its items counted")
local ready, searched = V.listings(s, 2589), V.listings({ rows = s.rows }, 2589)
eq(ready, r.listings[2589], "the scan read last: its listings ready")
local function prices(list)
	local out = {}
	for i, x in ipairs(list) do
		out[i] = x.unit .. "x" .. x.units
	end
	return table.concat(out, " ")
end
eq(prices(ready), prices(searched), "ready or searched for: the same listings")
eq(prices(ready), "100x5 120x10 300x40", "cheapest first")
eq(prices(V.listings({ rows = s.rows }, 10221)), "50000x1", "searched for: gear by its item ID before its \":\"")
eq(#V.listings(scan(1, "m", { "2447,2589,3,1,4", "12589,5,1,1,4", "25890,4,1,1,4", "258,9,1,1,4" }), 2589), 0,
	"searched for: an ID that is another's price, or within another ID, is not the item")
eq(prices(V.listings({ rows = { "2589,7,1,1,4;2447,1,1,1,4", "2589,7,2,1,4" } }, 2589)), "7x3", "searched for: across chunks, a chunk's first row too")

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

-- Candles in the item detail: the site's when the companion wrote them, else the player's own scans -------------

local DAY = 86400
local TODAY = 20000 * DAY -- a UTC day's start
local function day(n) return TODAY - n * DAY end -- n days ago

-- The site's: GoldForever_Prices.candles[market][item] = { from, d = { {o,h,l,c,listed,sold} or false, ... } }.
local function siteData(from, d) return { candles = { ["eu-m"] = { [13468] = { from = from, d = d } } } } end
local site = V.siteCandles(siteData(day(2), { { 100, 130, 90, 120, 40, 12 }, false, { 120, 125, 80, 85, 30 } }), { "eu-m" }, 13468, TODAY)
eq(site.source, "site", "the site's")
eq(#site.days, 14, "fourteen days")
eq(site.have, 2, "two days with data, one missing")
eq(site.from, day(13), "ending at the last day with data, today")
local first, gap, last = site.days[12], site.days[13], site.days[14]
eq(first.t .. ":" .. first.o .. "," .. first.h .. "," .. first.l .. "," .. first.c, day(2) .. ":100,130,90,120", "a day: open, high, low, close")
eq(first.amount .. ":" .. first.amountKind, "12:sold", "its amount: sold")
eq(gap, false, "a missing day: false")
eq(last.amount .. ":" .. last.amountKind, "30:listed", "no sold: listed instead")
eq(site.days[1], false, "days before `from`: missing")
eq(site.lo .. ":" .. site.hi .. ":" .. site.top, "80:130:30", "the scale: lowest low, highest high, biggest amount")
-- The companion's own file (companion internal/addondata/testdata/candles.lua, v1.0.2): five a day, no sold.
local companion = { v = 1, candles = { ["forever-EU-normal-horde"] = {
	[2589] = { from = day(13), d = { { 120, 150, 110, 140, 340 }, false, false, false, false, false, false, false, false, false, false, false, { 135, 160, 130, 155, 290 }, { 155, 155, 140, 150, 310 } } },
} } }
local real = V.siteCandles(companion, { "forever-EU-normal-horde" }, 2589, TODAY)
eq(real and real.source, "site", "the companion's file: the site's candles")
eq(real.have, 3, "its three days with data")
eq(real.days[14].c .. ":" .. real.days[14].amount .. ":" .. real.days[14].amountKind, "150:310:listed", "today: close and units listed")
-- A zero sold is a sold of zero, not a missing one.
eq(V.siteCandles(siteData(TODAY, { { 1, 1, 1, 1, 5, 0 } }), { "eu-m" }, 13468, TODAY).days[14].amount, 0, "sold 0 stays 0")
-- Old data: the window ends at its last day, not today.
local old = V.siteCandles(siteData(day(20), { { 5, 6, 4, 5, 1, 1 }, { 5, 7, 5, 6, 1, 1 } }), { "eu-m" }, 13468, TODAY)
eq(old.from .. ":" .. old.days[14].t, day(32) .. ":" .. day(19), "data that stops 19 days ago: the window ends then")
-- Days after today (a clock ahead) are left out.
local ahead = V.siteCandles(siteData(TODAY, { { 5, 6, 4, 5, 1, 1 }, { 9, 9, 9, 9, 1, 1 } }), { "eu-m" }, 13468, TODAY)
eq(ahead.days[14].t .. ":" .. ahead.have, TODAY .. ":1", "tomorrow's day: left out")
-- The second market key when the first has none.
eq(V.siteCandles(siteData(TODAY, { { 1, 2, 1, 2, 3, 4 } }), { "us-x", "eu-m" }, 13468, TODAY).have, 1, "the first market that has the item")
-- Read defensively: the table is not produced yet (gold-forever#444).
eq(V.siteCandles(nil, { "eu-m" }, 13468, TODAY), nil, "no data file: none")
eq(V.siteCandles({}, { "eu-m" }, 13468, TODAY), nil, "no candles table: none")
eq(V.siteCandles("junk", { "eu-m" }, 13468, TODAY), nil, "not a table: none")
eq(V.siteCandles({ candles = { ["eu-m"] = { [13468] = { from = "x", d = {} } } } }, { "eu-m" }, 13468, TODAY), nil, "no start day: none")
eq(V.siteCandles({ candles = { ["eu-m"] = { [13468] = { from = TODAY } } } }, { "eu-m" }, 13468, TODAY), nil, "no days: none")
eq(V.siteCandles(siteData(TODAY, { { 1, 2, 1, 2 } }), nil, 13468, TODAY), nil, "no market keys: none")
eq(V.siteCandles(siteData(TODAY, { false }), { "eu-m" }, 13468, TODAY), nil, "only missing days: none")
local bad = V.siteCandles(siteData(day(3), { { 100, 90, 80, 95, 1, 1 }, { "a", 1, 1, 1 }, { -5, 1, 1, 1 }, { 10, 12, 9, 11, 1, 1 } }), { "eu-m" }, 13468, TODAY)
eq(bad.have .. ":" .. tostring(bad.days[11]) .. ":" .. tostring(bad.days[12]) .. ":" .. tostring(bad.days[13]), "1:false:false:false",
	"a high under the open, text, a negative price: each a missing day")
local unbounded = V.siteCandles(siteData(day(2), { { -5, 1, -6, 1, 1, 1 }, { 1, 1e15, 1, 1, 1, 1 }, { 10, 12, 9, 11, 1, 1 } }), { "eu-m" }, 13468, TODAY)
eq(unbounded.have .. ":" .. tostring(unbounded.days[12]) .. ":" .. tostring(unbounded.days[13]), "1:false:false",
	"a price under zero or past a million gold, even with its high and low in order: a missing day")
eq(V.siteCandles(siteData(TODAY + 3600, { { 1, 2, 1, 2, 3, 4 } }), { "eu-m" }, 13468, TODAY).days[14].t, TODAY, "a start inside a day: that day")

-- The player's own scans: each day's scans of the market, oldest first; the item's lowest buyout in each.
local own = {
	scan(day(1) + 100, "m", { "13468,200,5,1,4" }),
	scan(day(1) + 900, "m", { "13468,150,3,1,4", "13468,170,9,1,4" }),
	scan(day(1) + 500, "m", { "13468,260,4,1,4" }),
	scan(day(1) + 700, "other", { "13468,1,99,1,4" }),
	{ t = TODAY + 50, kind = "targeted", market = "m", rows = { "13468,180,6,1,4" } },
	scan(TODAY + 10, "m", { "2589,5,5,1,4" }),
	scan(day(4) + 1, "m", { "13468,300,2,1,4" }),
}
local mine = V.scanCandles(own, function(x) return x.market == "m" end, 13468, TODAY)
eq(mine.source .. ":" .. mine.have, "scans:3", "three days of the player's scans list it")
local d1 = mine.days[13]
eq(d1.o .. "," .. d1.h .. "," .. d1.l .. "," .. d1.c, "200,260,150,150", "a day of three scans: first, highest, lowest, last")
eq(d1.amount .. ":" .. d1.amountKind, "12:listed", "its amount: the units listed in its last scan")
eq(mine.days[14].o .. "," .. mine.days[14].c, "180,180", "a targeted scan counts: one scan, open and close the same")
eq(mine.days[12], false, "a day without a scan of it: missing")
eq(mine.days[10].c, 300, "four days ago")
eq(mine.days[11], false, "and the day between")
eq(V.scanCandles({}, function() return true end, 13468, TODAY), nil, "no scans: none")
eq(V.scanCandles(own, function(x) return x.market == "m" end, 999, TODAY), nil, "an item never scanned: none")

-- Which to show: the site's when it has two days or more, else the scans' when they have, else the one with more.
local one = V.siteCandles(siteData(TODAY, { { 1, 2, 1, 2, 3, 4 } }), { "eu-m" }, 13468, TODAY)
eq(V.pickCandles(site, mine).source, "site", "the site's first")
eq(V.pickCandles(nil, mine).source, "scans", "no site candles: the scans'")
eq(V.pickCandles(one, mine).source, "scans", "a single site day: the scans' three instead")
local oneScan = V.scanCandles({ own[5] }, function() return true end, 13468, TODAY)
eq(V.pickCandles(one, oneScan).source, "site", "both a single day: the site's")
eq(V.pickCandles(nil, oneScan).have, 1, "one day only: still given, the window says there is not enough")
eq(V.pickCandles(nil, nil), nil, "neither: none")

-- Shopping: the player's lists down the left, as the hub's Shopping lists page has them, and the materials --------

local own1 = { name = "Raid", entries = { { itemId = 13468 }, { itemId = 8846, maxUnit = 900 } } }
local own2 = { name = "Empty", entries = {} }
local queue = { name = "Craft queue", entries = { { itemId = 2447, upTo = 6 } }, profile = true, queue = true }
local prof = { name = "Profile: Herbs", entries = { { itemId = 3820, maxUnit = 50, upTo = 20 } }, profile = true }
local shown = { own1, own2, queue, prof }

local ls, chosen = V.shopLists(shown, 1, nil, 3)
eq(#ls, 5, "the four lists and the materials")
eq(ls[1].name .. "|" .. ls[2].name .. "|" .. ls[3].name .. "|" .. ls[4].name .. "|" .. ls[5].name, "Raid|Empty|Craft queue|Profile: Herbs|Professions materials",
	"in the hub's order (own, the craft queue's, the profile's), the materials last as one entry")
eq(ls[1].kind .. "|" .. ls[3].kind .. "|" .. ls[4].kind .. "|" .. ls[5].kind, "own|queue|profile|materials", "each its kind")
eq(ls[1].n .. "|" .. ls[2].n .. "|" .. ls[5].n, "2|0|3", "each with its number of items")
eq(chosen, ls[1], "the hub's chosen list is chosen here")
eq(ls[1].chosen and not ls[2].chosen and not ls[5].chosen, true, "only it marked")
eq(ls[3].key, 3, "a list's key: its index among those shown (the hub's s.list)")
_, chosen = V.shopLists(shown, 4, nil, 3)
eq(chosen.name, "Profile: Herbs", "another index: that list")
_, chosen = V.shopLists(shown, 9, nil, 3)
eq(chosen.name, "Profile: Herbs", "an index past the end: the last list")
_, chosen = V.shopLists(shown, 2, "materials", 3)
eq(chosen.kind, "materials", "the materials chosen: they, whatever the list index")
ls, chosen = V.shopLists(shown, 2, "materials", nil)
eq(ls[5].n, nil, "Professions not loaded: the entry stays, with no count")
eq(chosen.kind, "materials", "and can still be chosen (the page says to open a profession)")
ls, chosen = V.shopLists({}, 1, nil, 0)
eq(#ls .. ":" .. chosen.kind, "1:materials", "no lists: the materials alone, chosen")

-- Choosing: a list sets the hub's index (so Buy and Edit lists open on it), the materials a key of their own.
eq(V.shopChoose(ls[1]).list, nil, "the materials: no list index")
eq(V.shopChoose(ls[1]).key, "materials", "the materials: their key")
local picked = V.shopChoose(V.shopLists(shown, 1, nil, 3)[3])
eq(tostring(picked.list) .. ":" .. tostring(picked.key), "3:nil", "a list: its index, the materials' key let go")

-- A list's rows: its max price, have, the cheapest in the last scan, and whether that is at or under the price.
local look = {
	have = function(id) return ({ [3820] = 20, [2447] = 2 })[id] or 0 end,
	cheapest = function(id) return ({ [13468] = 90000, [8846] = 800, [2447] = 30, [3820] = 60 })[id] end,
	market = function(id) return ({ [13468] = 100000, [8846] = 1000, [2447] = 40 })[id] end,
	limit = function(e, m)
		if e.maxUnit then return e.maxUnit end
		local share = e.pct or e.lowest
		if share then return m and math.floor(m * share / 100) or nil end
		return m and m - 1 or nil
	end,
}
local rows = V.shopRows({ { itemId = 13468 }, { itemId = 8846, maxUnit = 700 }, { itemId = 2447, upTo = 6, pct = 80 }, { itemId = 3820, maxUnit = 50, upTo = 20 },
	{ itemId = 999, lowest = 120 }, { itemId = 13468, maxUnit = 95000 } }, look)
eq(#rows, 6, "a row an entry, in the list's order")
eq(rows[1].price.kind .. ":" .. rows[1].limit, "market:99999", "no price: under market, a copper under it")
eq(rows[1].state, "under", "the cheapest under it: at your price")
eq(rows[2].price.kind .. ":" .. rows[2].price.value .. ":" .. rows[2].state, "fixed:700:over", "a fixed price under the cheapest: over")
eq(rows[3].price.kind .. ":" .. rows[3].price.value .. ":" .. rows[3].limit, "pct:80:32", "a share of market: its share, the limit worked out")
eq(rows[3].have .. "/" .. rows[3].upTo .. " short " .. rows[3].short, "2/6 short 4", "with How many: have and what is short")
eq(rows[3].state, "under", "30 at a limit of 32: under")
eq(rows[4].state .. ":" .. rows[4].short, "done:0", "held up to How many: done, whatever the price")
eq(rows[5].price.kind .. ":" .. rows[5].state, "lowest:unlisted", "not in the scan: unlisted")
eq(rows[5].limit, nil, "a share of an unknown market value: no limit")
eq(rows[1].have .. ":" .. tostring(rows[1].short), "0:nil", "without How many: have, nothing short")
eq(rows[6].state, "under", "the same item twice: each by its own price")
local unpriced = V.shopRows({ { itemId = 7 } }, { have = look.have, cheapest = function() return 10 end, market = function() end, limit = look.limit })
eq(unpriced[1].state, "unpriced", "listed, but no market value for an under-market entry: unpriced")
eq(#V.shopRows({}, look), 0, "an empty list: no rows")
local edge = V.shopRows({ { itemId = 8846, maxUnit = 800 }, { itemId = 3820, maxUnit = 50, upTo = 12 } }, look)
eq(edge[1].state, "under", "the cheapest at the limit exactly: at your price")
eq(edge[2].short .. ":" .. edge[2].state, "0:done", "holding more than How many: nothing short, done")
eq(rows[1].entry.itemId, 13468, "each row keeps its entry, for Buy")

-- Sell: the chosen row's listings, searched now (addon#117) ----------------------------------------------

-- An item's book is an auction a level ({ unitPrice, quantity (its stack), own (its units if the player's) });
-- the panel a price a line, cheapest first.
local gear = V.sellListings({ { unitPrice = 500, quantity = 1, own = 0 }, { unitPrice = 300, quantity = 5, own = 0 },
	{ unitPrice = 300, quantity = 5, own = 5 }, { unitPrice = 300, quantity = 2, own = 0 }, { unitPrice = 400, quantity = 1, own = 0 } }, false)
local function lines(list)
	local out = {}
	for i, x in ipairs(list) do
		out[i] = table.concat({ x.unit, x.units, tostring(x.auctions), tostring(x.stack), x.own }, "/")
	end
	return table.concat(out, " ")
end
eq(lines(gear), "300/12/3/nil/5 400/1/1/1/0 500/1/1/1/0", "a price a line, cheapest first: its units, auctions, own units; mixed stacks no one stack size")
eq(gear[1].stacks, "2-5", "mixed stacks as a range")
eq(V.sellListings({ { unitPrice = 70, quantity = 20, own = 0 }, { unitPrice = 70, quantity = 20, own = 0 } }, false)[1].stack, 20,
	"one stack size at a price: that size")
local goods = V.sellListings({ { unitPrice = 90, quantity = 200, own = 0 }, { unitPrice = 80, quantity = 40, own = 15 } }, true)
eq(lines(goods), "80/40/nil/nil/15 90/200/nil/nil/0", "a commodity: units a price, no auctions or stacks to count, own units marked")
eq(#V.sellListings(nil, true), 0, "no book: no lines")

-- The panel: its lines (at most `max`, how many more), market value, floor, and how long ago it was searched.
local book = { at = 100, levels = { { unitPrice = 300, quantity = 5, own = 0 }, { unitPrice = 310, quantity = 1, own = 0 },
	{ unitPrice = 320, quantity = 1, own = 0 } }, commodity = false }
local p = V.sellPanel(book, { now = 112.6, max = 2, market = 350, floor = 280 })
eq(#p.lines .. ":" .. p.more, "2:1", "the cheapest `max` prices, and how many more")
eq(p.ago .. ":" .. p.market .. ":" .. p.floor, "12:350:280", "searched 12 s ago; the market value and the floor")
eq(V.sellPanel(nil, { now = 1 }), nil, "not searched yet: no panel")
eq(V.sellPanel({ at = 5, levels = {} }, { now = 5 }).empty, true, "searched, nothing listed: empty")
eq(V.sellPanel({ at = 9, levels = {} }, { now = 5 }).ago, 0, "a clock behind the search: 0 s ago")

-- Post anyway: a held row with another seller's listing from the search just made, at the rule's price
-- without its floor (Post.advise's second answer, `anyway`).
local held = { suggestion = { reason = "hold", floorBy = "market" }, anyway = 250, cheapestFrom = "live" }
eq(V.anyway(held), 250, "held under the floor, another's listing searched now: Post anyway at it")
eq(V.anyway({ suggestion = { reason = "hold", floorBy = "vendor" }, anyway = 90, cheapestFrom = "live" }), 90, "held under the vendor price: the same")
eq(V.anyway({ suggestion = { reason = "hold" }, cheapestFrom = "live" }), nil, "held with no other listing: nothing to match, no button")
eq(V.anyway({ suggestion = { reason = "hold" }, anyway = 250, cheapestFrom = "scan" }), nil,
	"held on the last scan's price (yours may be in it): no button until searched")
eq(V.anyway({ suggestion = { reason = "match", unit = 300 }, anyway = 250, cheapestFrom = "live" }), nil, "a row that posts: no Post anyway")
eq(V.anyway(nil), nil, "no row: none")

-- Space posts the chosen row at its price, never a held one.
eq(V.spacePosts({ suggestion = { reason = "match", unit = 300 } }), true, "a row with a price: Space posts it")
eq(V.spacePosts(held), false, "a held row, even with Post anyway: Space does not post it")
eq(V.spacePosts({}), false, "a row not priced yet: not posted")
eq(V.spacePosts(nil), false, "no row chosen: nothing")

-- The Sell list's first row in view: within the rows, the chosen one kept in view (Space moves it down).
eq(V.sellOffset(0, 20, 9, 1), 0, "the chosen in view: as it was")
eq(V.sellOffset(0, 20, 9, 10), 1, "the chosen just below: one down")
eq(V.sellOffset(5, 20, 9, 2), 1, "the chosen above: up to it")
eq(V.sellOffset(30, 20, 9, nil), 11, "past the end: the last rows")
eq(V.sellOffset(-3, 5, 9, nil), 0, "fewer rows than room: from the first")

-- The WHY column: a price from the search just made says so.
eq(V.searchedNow("At the lowest (live)"), "At the lowest (searched now)", "live: searched now")
eq(V.searchedNow("Undercut 1s (live) (item rule)"), "Undercut 1s (searched now) (item rule)", "with the rule's origin after it")
eq(V.searchedNow("At the lowest (last scan)"), "At the lowest (last scan)", "the last scan's: as it was")
eq(V.searchedNow(nil), nil, "no label: none")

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

-- Asking the client for the items it has not loaded: a batch a frame (addon#116: a filter over a whole
-- scan asked for thousands at once) -------------------------------------------------------------------------

do
	local frames, asked = {}, {}
	C_Timer = { After = function(_, fn) frames[#frames + 1] = fn end }
	C_Item = { GetItemInfo = function() return nil end, RequestLoadItemDataByID = function(id) asked[#asked + 1] = id end }
	local c = { on = function() end, emit = function() end, price = { itemInfo = function() end } }
	assert(load(SOURCES["AuctionHouseClient.lua"], "@AuctionHouseClient.lua"))("GoldForever_AuctionHouse", c)
	local function frame()
		local due = frames
		frames = {}
		for _, fn in ipairs(due) do
			fn()
		end
	end
	for id = 1, 100 do
		c.AuctionHouseClient.info(id)
	end
	eq(#asked, 0, "none asked in the draw that wanted them")
	frame()
	eq(#asked, 40, "the first frame: a batch")
	frame()
	eq(#asked, 80, "the next: another")
	frame()
	eq(#asked .. ":" .. #frames, "100:0", "the rest, and no frame more")
	c.AuctionHouseClient.info(7)
	eq(#frames, 0, "one asked for already: not again")
	c.AuctionHouseClient.info(101)
	frame()
	eq(asked[101], 101, "one asked for later: the next frame")
	C_Timer, C_Item = nil, nil
end

-- Sell's chosen row searched at most once a gap, the row chosen last at its end: moving through the rows
-- quickly is no search storm (addon#117) -----------------------------------------------------------------------

do
	local timers, searched, clock = {}, {}, 0
	GetTime = function() return clock end
	C_Timer = { After = function(seconds, fn) timers[#timers + 1] = { at = clock + seconds, fn = fn } end }
	local c = { on = function() end, emit = function() end, price = { itemInfo = function() end } }
	c.safely = function(_, fn, ...) return fn(...) end
	assert(load(SOURCES["Scheduling.lua"], "@Scheduling.lua"))("GoldForever", c)
	local chosen
	c.AuctionPanel = { state = function() return {}, chosen end }
	c.AuctionBooks = { search = function(r, open) searched[#searched + 1] = r.key .. (open and ":open" or "") end }
	assert(load(SOURCES["AuctionHouseKit.lua"], "@AuctionHouseKit.lua"))("GoldForever_AuctionHouse", c)
	local Kit = c.AuctionHouseKit
	local function wait(seconds)
		clock = clock + seconds
		local due = timers
		timers = {}
		for _, t in ipairs(due) do
			if t.at <= clock then t.fn() else timers[#timers + 1] = t end
		end
	end
	clock = 100
	for i = 1, 8 do
		chosen = { key = "row" .. i }
		Kit.searchChosen()
		wait(0.05)
	end
	eq(table.concat(searched, " "), "row1", "eight rows chosen in 0.4 s: the first searched at once")
	wait(1)
	eq(table.concat(searched, " "), "row1 row8", "then one search, of the row chosen last")
	wait(5)
	eq(#searched, 2, "no more after")
	chosen = nil
	Kit.searchChosen()
	eq(#searched, 2, "no row chosen: no search")
	GetTime, C_Timer = nil, nil
end

return checks()
