-- Auction house searches saved as targeted scans (addon#101): every search the game answers, whoever sent it,
-- goes into the save as kind "targeted" with only the searched items, in the full scan's row shape, the
-- searcher's own listings left out; never while a full scan runs.

local LINEN, SILK, GLOVES = 2589, 4306, 19000

-- The stand-in auction house: each item's results, and whether the client holds all of them.
local commodities, items, full = {}, {}, {}
local replicate = 0
C_AuctionHouse = {
	ReplicateItems = function() end,
	GetNumReplicateItems = function() return replicate end,
	GetReplicateItemInfo = function() return nil end,
	GetReplicateItemLink = function() return nil end,
	GetNumCommoditySearchResults = function(id) return #(commodities[id] or {}) end,
	GetCommoditySearchResultInfo = function(id, i) return (commodities[id] or {})[i] end,
	HasFullCommoditySearchResults = function(id) return full[id] ~= false end,
	GetNumItemSearchResults = function(key) return #(items[key.itemID] or {}) end,
	GetItemSearchResultInfo = function(key, i) return (items[key.itemID] or {})[i] end,
	HasFullItemSearchResults = function(key) return full[key.itemID] ~= false end,
}
C_Map = { GetBestMapForUnit = function() return 1453 end, GetMapInfo = function() return nil end }
function UnitExists() return true end
function UnitFactionGroup() return "Alliance" end
function UnitGUID() return "Creature-0-1-0-0-8719-0000000001" end
function GetSubZoneText() return "Trade District" end

local clock = 1792517535
local save = { scans = {}, catalogue = {} }
local handlers, timers = {}, {}
local ns = {
	on = function(event, _, fn)
		local before = handlers[event]
		handlers[event] = function(...)
			if before then
				before(...)
			end
			fn(...)
		end
	end,
	after = function(seconds, _, fn) timers[#timers + 1] = { at = clock + seconds, fn = fn } end,
	emit = function() end,
	throttle = function(_, _, fn) return fn end,
	module = function() end,
	commands = {},
	db = function() return save end,
	now = function() return clock end,
	readable = function(v) return v end,
	say = function() end,
	settings = function() return { auto = false } end,
	market = function(side) return "EU-Realm-" .. side end,
	frameStart = function() return nil end,
	frameSpent = function() return false end,
	safely = function(_, fn, ...) return (pcall(fn, ...)) end,
	catalogueItem = function() end,
}
loadEncode(ns)
ns.me = function() return { faction = "Alliance", realm = "Realm", region = "EU" } end
for _, file in ipairs({ "Scans.lua", "Diagnostics.lua", "Market.lua", "Searches.lua", "Post.lua" }) do
	assert(load(SOURCES[file], "@" .. file))("GoldForever", ns)
end

local function wait(seconds)
	local stop = clock + seconds
	while true do
		table.sort(timers, function(a, b) return a.at < b.at end)
		local t = timers[1]
		if not t or t.at > stop then
			break
		end
		table.remove(timers, 1)
		clock = math.max(clock, t.at)
		t.fn()
	end
	clock = stop
end

local function targeted()
	local out = {}
	for _, s in ipairs(save.scans) do
		if s.kind == "targeted" then
			out[#out + 1] = s
		end
	end
	return out
end

-- A scan's rows, sorted, as "item,unit,qty,auctions,left" joined by " ".
local function rows(scan)
	local out = {}
	for _, chunk in ipairs(scan.rows) do
		for row in string.gmatch(chunk, "[^;]+") do
			out[#out + 1] = row
		end
	end
	table.sort(out)
	return table.concat(out, " ")
end

local function reset()
	save.scans, timers = {}, {}
	commodities, items, full = {}, {}, {}
end

-- A commodity search: one targeted scan of that item; the player's own units at a price are taken off it, a
-- price of only their own is left out. Time left from the seconds, in the full scan's bands.
reset()
commodities[LINEN] = {
	{ unitPrice = 3000, quantity = 5, numOwnerItems = 5, timeLeftSeconds = 40000 },
	{ unitPrice = 4250, quantity = 20, numOwnerItems = 0, timeLeftSeconds = 7000 },
	{ unitPrice = 4250, quantity = 8, numOwnerItems = 3, timeLeftSeconds = 100 },
	{ unitPrice = 5000, quantity = 4, timeLeftSeconds = 50000 },
}
handlers.COMMODITY_SEARCH_RESULTS_UPDATED(LINEN)
eq(#targeted(), 0, "not written while answers may still come")
wait(10)
local t = targeted()
eq(#t, 1, "one search: one targeted scan")
eq(rows(t[1]), "2589,4250,20,1,1 2589,4250,5,1,0 2589,5000,4,1,3", "only the searched item, own units left out")
eq(t[1].market, "EU-Realm-alliance", "the market of the auction house, as a full scan's")
eq(t[1].auctions, 3, "the listings it holds")
eq(t[1].bands, 0, "time left in bands from 0, as a full scan's")
eq(t[1].t, 1792517535, "when the search was answered")
eq(t[1].npc, "n8719", "the auctioneer, as a full scan's")
eq(t[1].map, 1453, "the map, as a full scan's")
wait(60)
eq(#targeted(), 1, "written once")

-- Gear: a listing that holds one of the player's own (or their account's) items is left out; buyout per item.
reset()
items[GLOVES] = {
	{ buyoutAmount = 90000, quantity = 1, timeLeft = 3, itemLink = "|Hitem:19000::::::1234::60:::::|h[Gloves]|h" },
	{ buyoutAmount = 80000, quantity = 1, timeLeft = 2, containsOwnerItem = true, itemLink = "|Hitem:19000::::::1234::60:::::|h[Gloves]|h" },
	{ buyoutAmount = 85000, quantity = 1, timeLeft = 1, containsAccountItem = true, itemLink = "|Hitem:19000::::::1234::60:::::|h[Gloves]|h" },
	{ buyoutAmount = 3000, quantity = 5, timeLeft = 0, itemKey = { itemID = GLOVES, itemSuffix = 0 } },
	{ bidAmount = 100, quantity = 1, timeLeft = 3 }, -- bid only: no buyout to price, as in a full scan
}
handlers.ITEM_SEARCH_RESULTS_UPDATED({ itemID = GLOVES, itemLevel = 60 })
wait(10)
t = targeted()
eq(#t, 1, "an item search: one targeted scan")
eq(rows(t[1]), "19000,3000,5,1,0 19000:1234,90000,1,1,3", "own and account listings left out; the suffix kept, as a full scan's key")

-- A listing only the account's other characters own counts as the player's own too, as on Sell (gf#375).
reset()
save.characters = { ["Player-1-ALT"] = { name = "Altie", realm = "Realm", region = "EU" } }
items[GLOVES] = {
	{ buyoutAmount = 50000, quantity = 1, timeLeft = 3, owners = { "Altie" } },
	{ buyoutAmount = 60000, quantity = 1, timeLeft = 3, owners = { "Altie", "Stranger" } },
	{ buyoutAmount = 70000, quantity = 1, timeLeft = 3, owners = { "Stranger" } },
}
handlers.ITEM_SEARCH_RESULTS_UPDATED({ itemID = GLOVES, itemLevel = 60 })
wait(10)
t = targeted()
eq(#t == 1 and rows(t[1]), "19000,60000,1,1,3 19000,70000,1,1,3", "an alt's own listing left out; one shared with a stranger kept")
save.characters = nil

-- A burst of searches is one scan; an item answered again in it counts once, as last answered.
reset()
commodities[LINEN] = { { unitPrice = 4000, quantity = 10, timeLeftSeconds = 50000 } }
commodities[SILK] = { { unitPrice = 900, quantity = 2, timeLeftSeconds = 50000 } }
handlers.COMMODITY_SEARCH_RESULTS_UPDATED(LINEN)
wait(2)
handlers.COMMODITY_SEARCH_RESULTS_UPDATED(SILK)
wait(2) -- past the first answer's quiet, within the last's
commodities[LINEN] = { { unitPrice = 4000, quantity = 7, timeLeftSeconds = 50000 } } -- 3 bought
handlers.COMMODITY_SEARCH_RESULTS_UPDATED(LINEN)
wait(10)
t = targeted()
eq(#t, 1, "a burst: one scan")
eq(rows(t[1]), "2589,4000,7,1,3 4306,900,2,1,3", "each item once, as last answered")

-- Results the client holds only part of are not the item's market: left out until they are whole.
reset()
commodities[LINEN] = { { unitPrice = 4000, quantity = 10, timeLeftSeconds = 50000 } }
full[LINEN] = false
handlers.COMMODITY_SEARCH_RESULTS_UPDATED(LINEN)
wait(10)
eq(#targeted(), 0, "part of the results: nothing")
full[LINEN] = true
handlers.COMMODITY_SEARCH_RESULTS_UPDATED(LINEN)
wait(10)
eq(#targeted(), 1, "the whole of them: written")

-- An item with nothing listed but the player's own: no rows, no scan.
reset()
commodities[LINEN] = { { unitPrice = 4000, quantity = 10, numOwnerItems = 10, timeLeftSeconds = 50000 } }
handlers.COMMODITY_SEARCH_RESULTS_UPDATED(LINEN)
wait(10)
eq(#targeted(), 0, "only own listings: no scan")

-- Leaving the auction house writes what was searched at once.
reset()
commodities[LINEN] = { { unitPrice = 4000, quantity = 10, timeLeftSeconds = 50000 } }
handlers.COMMODITY_SEARCH_RESULTS_UPDATED(LINEN)
handlers.AUCTION_HOUSE_CLOSED()
eq(#targeted(), 1, "closed: written at once")
wait(10)
eq(#targeted(), 1, "and not again")

-- A full scan in progress: no search is saved, neither one answered during it nor one waiting when it began.
reset()
commodities[LINEN] = { { unitPrice = 4000, quantity = 10, timeLeftSeconds = 50000 } }
commodities[SILK] = { { unitPrice = 900, quantity = 2, timeLeftSeconds = 50000 } }
handlers.COMMODITY_SEARCH_RESULTS_UPDATED(LINEN) -- waiting when the scan starts
save.lastReplicate = nil
ns.startScan()
eq(ns.scanState().phase, "asking", "a full scan runs")
wait(10)
eq(#targeted(), 0, "the search waiting when it began: not written")
handlers.COMMODITY_SEARCH_RESULTS_UPDATED(SILK)
wait(10)
eq(#targeted(), 0, "nothing written while a full scan runs")
wait(38)
handlers.COMMODITY_SEARCH_RESULTS_UPDATED(SILK) -- answered during it, its burst ending after it
wait(120) -- no answer: the scan ends, throttled, at a minute
eq(ns.scanState().phase, "idle", "the full scan ended")
eq(#targeted(), 0, "and nothing from during it afterwards")
handlers.COMMODITY_SEARCH_RESULTS_UPDATED(SILK)
wait(10)
t = targeted()
eq(#t == 1 and rows(t[1]), "4306,900,2,1,3", "after it, searches are saved again")

return checks()
