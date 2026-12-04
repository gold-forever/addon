-- Pressing Scan at the auction house (owner, 2026-12-04: "the scan sometimes fails", it would not start): every
-- press starts a full scan or says in chat why not, and a scan that died (an error, the auction house closed
-- before the client answered, an answer that never came) does not hold the next one back.

-- Market.lua on a stand-in auction house of three listings.
local listings, broken, replicate = 3, false, true
local asked = 0
C_AuctionHouse = {
	ReplicateItems = function() asked = asked + 1 end,
	GetNumReplicateItems = function() return listings end,
	GetReplicateItemInfo = function(index)
		if broken then
			error("a listing the client cannot give")
		end
		return "Linen Cloth", nil, 5, nil, nil, nil, nil, nil, nil, 500, nil, nil, nil, nil, nil, nil, 2589
	end,
	GetReplicateItemLink = function() return "|Hitem:2589::::::::1:::::::|h[Linen Cloth]|h" end,
}
C_Map = { GetBestMapForUnit = function() return 1453 end, GetMapInfo = function() return nil end }
function UnitExists() return false end
function UnitGUID() return nil end
function GetSubZoneText() return "" end

local clock = 1792517535
local save = { scans = {}, catalogue = {} }
local handlers, timers, said, states = {}, {}, {}, {}
local auto = true
local ns = {
	on = function(event, _, fn) handlers[event] = fn end,
	after = function(seconds, _, fn) timers[#timers + 1] = { at = clock + seconds, fn = fn } end,
	emit = function(event, ...)
		if event == "scanState" then
			states[#states + 1] = table.concat({ ... }, " ")
		end
	end,
	safely = function(_, fn, ...) return (pcall(fn, ...)) end,
	throttle = function(_, _, fn) return fn end,
	module = function() end,
	commands = {},
	db = function() return save end,
	now = function() return clock end,
	readable = function(v) return v end,
	say = function(text) said[#said + 1] = text end,
	settings = function() return { auto = auto } end,
	market = function(side) return "eu-Realm-" .. side end,
	me = function() return { faction = "Alliance" } end,
	frameStart = function() return nil end,
	frameSpent = function() return false end,
	catalogueItem = function() end,
}
loadEncode(ns)
for _, file in ipairs({ "Scans.lua", "Diagnostics.lua", "Market.lua" }) do
	assert(load(SOURCES[file], "@" .. file))("GoldForever", ns)
end

-- Moves the clock on by `seconds`, running each timer due on the way.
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

local function fresh()
	timers, said, states, asked = {}, {}, {}, 0
	save.scans, save.lastReplicate = {}, nil
	listings, broken, replicate = 3, false, true
	handlers.AUCTION_HOUSE_CLOSED()
	wait(1)
	said = {}
end

-- The chat line a press gave, or nil.
local function press()
	said = {}
	ns.startScan()
	return said[#said]
end

local function fullScans()
	local n = 0
	for _, s in ipairs(save.scans) do
		if s.kind == "full" then
			n = n + 1
		end
	end
	return n
end

-- A press while a scan is asking says so, with how long ago it started.
fresh()
handlers.AUCTION_HOUSE_SHOW()
wait(1) -- the automatic scan asks
eq(asked, 1, "the visit's automatic scan asked the client")
wait(30)
eq(press(), "a scan is already running, started 0:30 ago.", "a press while it asks: says so, with its age")

-- An error while reading ends the scan: the next press is not held back by a scan that is not there.
fresh()
handlers.AUCTION_HOUSE_SHOW()
wait(1)
broken = true
handlers.REPLICATE_ITEM_LIST_UPDATE()
wait(2) -- read: the client raises
broken = false
eq(ns.Market.scanning(), false, "an error while reading: no scan in hand")
eq(states[#states], "failed error", "an error while reading: the line says the scan failed")
save.lastReplicate = nil -- the cooldown aside: only the stuck scan is under test here
eq(press(), "scanning the auction house...", "a press after the error: a new scan starts")

-- An error before the first listing (the count itself) ends the scan too.
fresh()
handlers.AUCTION_HOUSE_SHOW()
wait(1)
local count = C_AuctionHouse.GetNumReplicateItems
C_AuctionHouse.GetNumReplicateItems = function() error("no count") end
handlers.REPLICATE_ITEM_LIST_UPDATE()
wait(2)
C_AuctionHouse.GetNumReplicateItems = count
eq(ns.Market.scanning(), false, "an error reading the count: no scan in hand")

-- The auction house closed before the client answered: the scan is dead at once, and the request was not
-- answered, so the cooldown is not spent.
fresh()
handlers.AUCTION_HOUSE_SHOW()
wait(1)
handlers.AUCTION_HOUSE_CLOSED()
eq(ns.Market.scanning(), false, "closed while asking: no scan in hand")
handlers.AUCTION_HOUSE_SHOW()
eq(press(), "scanning the auction house...", "the next visit's press starts a scan")

-- No answer within a minute (the client ignored the request: another addon or the game had just used it):
-- a throttled marker is kept, but the cooldown counts only from an answered request, so a press may ask again.
fresh()
handlers.AUCTION_HOUSE_SHOW()
wait(1)
wait(61)
eq(states[#states], "failed throttled", "unanswered: the line says it failed")
eq(press(), "scanning the auction house...", "a press after an unanswered automatic scan: asks again, no 15-minute wait")
-- An answered scan does spend it.
handlers.REPLICATE_ITEM_LIST_UPDATE()
wait(5)
eq(fullScans(), 1, "the second request answered: a full scan")
local cooldown = press()
eq(cooldown ~= nil and cooldown:find("^next scan possible in 1[45]:%d%d%.$") ~= nil, true, "after an answered scan: the cooldown, said (" .. tostring(cooldown) .. ")")

-- The list arrives after the minute's fallback (a big auction house, a slow client): it is read, and the
-- throttled marker is replaced by the full scan.
fresh()
handlers.AUCTION_HOUSE_SHOW()
wait(1)
wait(61)
eq(#save.scans, 1, "the fallback kept a throttled marker")
handlers.REPLICATE_ITEM_LIST_UPDATE()
wait(5)
eq(fullScans(), 1, "the late list is read into a full scan")
eq(#save.scans, 1, "and the marker is gone: one record for the one request")
eq(save.lastReplicate ~= nil and save.lastReplicate <= clock, true, "the late answer spends the cooldown")
eq(states[#states], "scanned", "the line ends scanned")

-- A list nobody here asked for (another addon's request) starts nothing.
fresh()
auto = false
handlers.AUCTION_HOUSE_SHOW()
handlers.REPLICATE_ITEM_LIST_UPDATE()
wait(5)
eq(#save.scans, 0, "a list we did not ask for: nothing recorded")
auto = true

-- A client without ReplicateItems: the press says so.
fresh()
handlers.AUCTION_HOUSE_SHOW()
local replicateItems = C_AuctionHouse.ReplicateItems
C_AuctionHouse.ReplicateItems = nil
eq(press(), "this game client offers no full auction house scan.", "no ReplicateItems: said")
C_AuctionHouse.ReplicateItems = replicateItems

-- The Scan tab's button can always be pressed: disabled, a press did nothing and said nothing.
local enabled
local function widget()
	return setmetatable({}, { __index = function() return function() end end })
end
ns.Theme = { color = {} }
ns.UI = setmetatable({
	Button = function()
		local b = widget()
		b.SetEnabled = function(_, on) enabled = on end
		return b
	end,
}, { __index = function() return widget end })
ns.ah = { WIDTH = 420 }
ns.listen = function() end
ns.price = { latestScan = function() return nil end }
ns.Views = { ago = function() return "" end }
local on = ns.on
ns.on = function() end -- the tab's own listeners are not under test, and would replace Market.lua's here
assert(load(SOURCES["AuctionScanTab.lua"], "@AuctionScanTab.lua"))("GoldForever_Auctions", ns)
ns.on = on
local page = widget()
ns.AuctionScanTab.build(page)
fresh()
save.lastReplicate = clock
page:Refresh()
eq(enabled, true, "in the cooldown: the button can be pressed, and says why not")
handlers.AUCTION_HOUSE_SHOW()
save.lastReplicate = nil
wait(1)
page:Refresh()
eq(enabled, true, "while a scan asks: the button can be pressed, and says so")

return checks()
