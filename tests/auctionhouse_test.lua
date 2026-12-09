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
