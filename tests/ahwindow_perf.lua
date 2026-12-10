-- The auction house window's cost on a busy market (addon#116): the addon's real Lua on the preview's
-- stand-in client (tools/preview/game.lua), a generated full scan of 8,000 items and 40,000 listings, and
-- the time of what the player waits on, each against its budget:
--
--   luajit tests/ahwindow_perf.lua
--
-- build: the first draw after a new scan, what is read from it once (under 250 ms); page: a draw of each
-- page on a real change (under 16 ms, a frame); tick: the once-a-second redraw (under 2 ms); info: a draw
-- after a burst of item info. CPU time (os.clock), the worst of several runs. Not a *_test.lua: fengari's
-- times say nothing of the game's.

local here = arg[0]:match("^(.*)/[^/]*$") or "."
REPO_DIR = io.popen("cd '" .. here .. "/..' && pwd"):read("*l")
PREVIEW_DIR = REPO_DIR .. "/tools/preview"

local ITEMS, PER_ITEM, UNKNOWN = 8000, 5, 1500 -- UNKNOWN: items the client has not loaded yet
local BUDGET = { build = 250, page = 16, tick = 2, info = 16 }
local RUNS = tonumber(os.getenv("GF_PERF_RUNS")) or 5

local G = dofile(PREVIEW_DIR .. "/game.lua")
local ns = G.login()
G.seed(ns)

-- The items: names, classes, qualities and vendor prices spread as a classic market's are. The first
-- UNKNOWN the client loads only when asked, a moment later, in bursts.
local FIRST = 400000
local CLASSES = { 0, 2, 4, 4, 7, 7, 7, 9, 15 }
local WORDS = { "Iron", "Silk", "Rune", "Ember", "Frost", "Shadow", "Golden", "Ancient", "Savage", "Arcane", "Mystic", "Dark" }
local THINGS = { "Blade", "Robe", "Potion", "Dust", "Ore", "Leather", "Gem", "Ring", "Cloak", "Elixir", "Bolt", "Scale" }
local generated = {}
for n = 0, ITEMS - 1 do
	local id = FIRST + n
	generated[id] = { name = WORDS[n % #WORDS + 1] .. " " .. THINGS[math.floor(n / #WORDS) % #THINGS + 1] .. " " .. n,
		quality = n % 5, icon = "inv_misc_questionmark", sell = 10 + (n * 37) % 5000, class = CLASSES[n % #CLASSES + 1], ilvl = 5 + n % 60 }
	if n >= UNKNOWN then
		G.data.items[id] = generated[id]
	end
end
C_Item.RequestLoadItemDataByID = function(id)
	local i = generated[id]
	if i and not G.data.items[id] then
		C_Timer.After(0.05 + (id % 20) * 0.02, function()
			G.data.items[id] = i
			G.W.fire("GET_ITEM_INFO_RECEIVED", id, true)
		end)
	end
end

-- The scan: PER_ITEM listings an item around its price, a tenth of the items a deal (well under market).
local function scan(ago, settle)
	local rows = {}
	for n = 0, ITEMS - 1 do
		local id, base = FIRST + n, 1000 + (n * 7919) % 400000
		for k = 1, PER_ITEM do
			local unit = math.floor(base * (0.9 + k * 0.05))
			if k == 1 and n % 10 == 0 then
				unit = math.floor(base * 0.3)
			end
			rows[#rows + 1] = string.format("%d,%d,%d,1", id, unit, 1 + (n + k) % 20)
		end
	end
	local market = ns.market(string.lower(ns.me().faction or "?"))
	local s = { t = GetServerTime() - ago, kind = "full", market = market, rows = ns.Encode.chunks(rows) }
	table.insert(ns.db().scans, s)
	ns.scanVersion = (ns.scanVersion or 0) + 1
	ns.emit("scanSaved")
	if settle then
		G.wait(5) -- the prices read over frames, and the window drawn on them
	end
	return s
end

local function errors()
	local out = {}
	for key, e in pairs(GoldForeverDB and GoldForeverDB.errors or {}) do
		out[#out + 1] = key .. ": " .. tostring(e.msg)
	end
	return out
end

local function ms(fn)
	local t0 = os.clock()
	fn()
	return (os.clock() - t0) * 1000
end

local function worst(fn)
	local w = 0
	for _ = 1, RUNS do
		collectgarbage() -- each run its own garbage, not the setup's
		w = math.max(w, ms(fn))
	end
	return w
end

-- Each measure printed as it is taken: a slow one is the finding.
local failed = 0
local function record(name, kind, value)
	local over = value > BUDGET[kind]
	failed = failed + (over and 1 or 0)
	io.write(string.format("%s %-44s %10.2f ms  (budget %d)\n", over and "✗" or "✓", name, value, BUDGET[kind]))
	io.stdout:flush()
end

ns.settings("scan").auto = false
ns.settings("auctionHouse", {}).on = true
ns.settings("auctionHouse", {}).tab = "browse"
scan(86400, true)
G.openAuctionHouse()
local W = assert(ns.AuctionHouseWindow, "the auction house window did not load")
G.wait(3)

-- A new scan: the first draw reads it; then its prices come in and the deals are worked out on them.
local new = scan(60)
collectgarbage()
record("build: reading a scan (View.read)", "build", ms(function()
	ns.AuctionHouseView.read({ rows = new.rows })
end))
record("build: the first draw after a new scan", "build", ms(function()
	W.open("browse")
end))
G.wait(5)
record("build: a draw after its prices are in", "build", worst(function()
	ns.emit("pricesReady")
	W.open("browse")
end))

-- What was drawn is the scan's: the timings are of real work.
local f = W.frame()
local function check(what, ok)
	if not ok then
		io.write("✗ not drawn: " .. what .. "\n")
		failed = failed + 1
	end
end
check("the bar's item count", (f.bar.left:GetText() or ""):find(ITEMS .. " items", 1, true))
check("Browse's item count", (f.pages.browse.count:GetText() or ""):find(ITEMS .. " items", 1, true))
check("the deals' count", tonumber(f.nav[5].count:GetText()) and tonumber(f.nav[5].count:GetText()) >= ITEMS / 20) -- 442 of the tenth listed under 60%

-- Each page drawn on a real change, warm, and the once-a-second tick on it.
for _, tab in ipairs({ "browse", "sell", "auctions", "shopping", "deals" }) do
	W.open(tab)
	G.wait(2)
	record("page: " .. tab, "page", worst(function()
		W.open(tab)
	end))
	record("tick: " .. tab, "tick", worst(W.tick))
end

-- The tick draws the bar, the counts and the live answers, never Browse's list.
W.open("browse")
local list, drawn = f.pages.browse.table, 0
local draw = list.Draw
list.Draw = function(...)
	drawn = drawn + 1
	return draw(...)
end
W.tick()
list.Draw = draw
check("the tick left Browse's list alone", drawn == 0)

-- A draw on nothing new: Browse's lines as they were, not worked out again.
local V, worked = ns.AuctionHouseView, 0
local groups = V.groups
V.groups = function(...)
	worked = worked + 1
	return groups(...)
end
W.open("browse")
V.groups = groups
check("a draw on nothing new kept Browse's lines", worked == 0)

-- Browse's filters: a search typed and cleared, a category chosen and let go.
W.open("browse")
local function filtered(name, set, unset)
	local on, off = 0, 0
	for _ = 1, RUNS do
		collectgarbage()
		on = math.max(on, ms(function() W.filter(set) end))
		collectgarbage()
		off = math.max(off, ms(function() W.filter(unset) end))
	end
	record("page: browse, " .. name, "page", on)
	record("page: browse, " .. name .. " let go", "page", off)
end
filtered("a search typed", { query = "rune" }, { query = "" })
-- All, the tree's first line, clicked as the player does.
local all = f.pages.browse.tree.rows[1]
local function category(set)
	if set then
		W.filter({ category = set })
	else
		all:GetScript("OnClick")(all)
	end
end
local on, off = 0, 0
for _ = 1, RUNS do
	collectgarbage()
	on = math.max(on, ms(function() category({ class = 4 }) end))
	collectgarbage()
	off = math.max(off, ms(function() category(nil) end))
end
record("page: browse, a category chosen", "page", on)
record("page: browse, All chosen again", "page", off)

-- The client's answers: the draw once a burst (auctionHouseItemInfo), the lines worked out again.
W.filter({ category = { class = 4 } })
G.wait(3)
record("info: a draw after a burst of item info", "info", worst(function()
	ns.AuctionHouseClient.infoVersion = ns.AuctionHouseClient.infoVersion + 1
	ns.emit("auctionHouseItemInfo")
end))

for _, e in ipairs(errors()) do
	io.write("✗ addon error: " .. e .. "\n")
	failed = failed + 1
end
io.stdout:flush()
os.exit(failed == 0 and 0 or 1)
