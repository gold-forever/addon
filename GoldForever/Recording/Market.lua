-- Gold Forever: auction house scans and vendor prices (design 002, Stream: auction scans; State:
-- catalogue vendor).
--
-- A scan replicates the whole auction house, at most once per 15 minutes per account, and stores
-- one row per (item key, unit price). Owner and bidder fields are never read.

local _, ns = ...
local L = ns.L
local Encode = ns.Encode

local COOLDOWN = 15 * 60
local BATCH = 500 -- auctions read a frame where the client has no profiling timer (ns.frameSpent)
local KEEP_RECENT = 2 -- the newest full scans kept per market (design 002)
local KEEP_MAX = 10 -- with one more a day before them, up to this many: a week or so of history
local NEUTRAL_MAPS = { [1434] = true, [1446] = true, [1452] = true } -- Stranglethorn, Tanaris, Winterspring

local scan -- the scan in progress
local late -- the last request given up on unanswered, while its list may still come

-- Whether the map, or a map it lies in, is a zone with a neutral auction house.
local function inNeutralZone(map)
	while map do
		if NEUTRAL_MAPS[map] then
			return true
		end
		local info = C_Map.GetMapInfo(map)
		map = info and info.parentMapID ~= 0 and info.parentMapID or nil
	end
	return false
end

-- Side of the auction house: the auctioneer's own faction (goblins have none), else by map.
local function side()
	local faction = UnitExists("npc") and UnitFactionGroup("npc")
	if faction == "Alliance" or faction == "Horde" then
		return string.lower(faction)
	elseif UnitExists("npc") then
		return "neutral"
	end
	if inNeutralZone(C_Map.GetBestMapForUnit("player")) then
		return "neutral"
	end
	local me = ns.me()
	return string.lower(me and me.faction or "?")
end

-- Whether the player is in a zone with a neutral auction house (Booty Bay, Gadgetzan, Everlook), for the
-- tooltip's neutral line (design 009 decision 9). Read on zone changes, not per tooltip.
local neutralHere = false
local function readNeutral()
	neutralHere = inNeutralZone(C_Map and C_Map.GetBestMapForUnit and C_Map.GetBestMapForUnit("player"))
end
ns.on("ZONE_CHANGED_NEW_AREA", "neutral zone", readNeutral)
function ns.atNeutralZone()
	return neutralHere
end

-- Keeps, per market, the newest KEEP_RECENT full scans and the newest of each earlier UTC day, up to
-- KEEP_MAX; throttled markers from the last day. The web app keeps every scan it was sent, so the
-- file needs only enough for the in-game prices and for a save that misses an upload or two.
-- A full scan is about 90 KB on the beta: ten a market for three markets made a save of 2.7 MB, of
-- which these rules keep about a third.
local function prune()
	-- Retail: one auction house per connected realm group whichever side's auctioneer opened it, and a
	-- full scan of ~300,000 auctions is ~2 MB of the save: only the newest per group is kept, so the save
	-- stays under the server's upload limit (10 MiB). The server keeps every scan it was sent.
	local retail = ns.retail
	local keepRecent, keepMax = retail and 1 or KEEP_RECENT, retail and 1 or KEEP_MAX
	local function group(market)
		return retail and ns.Scans.marketGroup(market) or market
	end
	local scans = {}
	for i, s in ipairs(ns.db().scans) do
		scans[i] = s
	end
	table.sort(scans, function(a, b)
		return (a.t or 0) < (b.t or 0)
	end)
	local full, days, kept = {}, {}, {}
	for i = #scans, 1, -1 do
		local s = scans[i]
		if s.kind == "full" then
			local g = group(s.market)
			local n = full[g] or 0
			local day = g .. "@" .. Encode.day(s.t or 0)
			if n < keepRecent or (n < keepMax and not days[day]) then
				full[g] = n + 1
				days[day] = true
				table.insert(kept, 1, s)
			end
		elseif ns.now() - (s.t or 0) < 86400 then
			table.insert(kept, 1, s)
		end
	end
	ns.db().scans = kept
end

-- The size guard (gf#404). At logout it runs last, and a listener the client stops for running too long
-- takes the rest with it, unseen (the owner's 10.0 MiB save kept its 11 scans through two /reloads). So it
-- runs at login and after each scan too, where chat is seen, and db.sizeGuard says how far the last
-- logout's got: "waiting" (never reached), "started" (stopped in it) or "ran".
local function dropped(n)
	if n > 0 then
		ns.Scans.dropped = ns.Scans.dropped + n
		ns.say(ns.plural(n, L["kept the save under 8 MiB by dropping %d old scan"], L["kept the save under 8 MiB by dropping %d old scans"]))
	end
end

local function guardNow()
	dropped(ns.Scans.keepUnder(ns.db(), ns.Scans.MOST))
end

-- Chat at a logout goes unseen, so the next load says it.
local function guardAtLogout()
	local db = ns.db()
	db.sizeGuard = "started"
	local n = ns.Scans.keepUnder(db, ns.Scans.MOST)
	db.scansDropped = n > 0 and n or nil
	db.sizeGuard = "ran"
end

local function guardAtLogin()
	local db = ns.db()
	ns.Scans.lastLogout = db.sizeGuard
	db.sizeGuard = "waiting"
	ns.Scans.dropped = 0
	local before = db.scansDropped or 0
	db.scansDropped = nil
	dropped(before + ns.Scans.keepUnder(db, ns.Scans.MOST))
end

-- A file saved by an older version with more scans shrinks at the next login, not the next scan. The guard
-- listens from the login, after every file's own logout listener.
ns.module("Market", {
	requires = { "Store" },
	enable = function()
		ns.safely("scans", prune)
		ns.safely("save size", guardAtLogin)
		ns.on("PLAYER_LOGOUT", "save size", guardAtLogout)
	end,
	-- Whether the zone is neutral changes with the zone.
	world = function()
		readNeutral()
	end,
})

-- Rows written per frame when a scan is saved: like reading, spread so no frame stalls (design 009,
-- Performance budget). A retail scan has ~110,000 rows; written at once they took a frame of their own.
local ENCODE = 2000

-- A scan read only in part (the auction house closed while it read: the client stops giving the listings,
-- though the count stays) is no market: manual test run 001, leaving mid-read stored a few odd listings as
-- a full scan, and the shared price of Leafy Appendage became 145g against 7.92g on the auction house.
local COMPLETE = 0.9 -- the share of the listings a full scan must have read
ns.Market = ns.Market or {}
local Market = ns.Market
function Market.partial(n, read, cutShort)
	return n > 0 and (cutShort or (read or 0) < n * COMPLETE) or false
end

-- Retail's distinct items as chunks of rows, by item ID.
local function itemChunks(items)
	local ids = {}
	for id in pairs(items) do
		ids[#ids + 1] = id
	end
	table.sort(ids)
	local rows = {}
	for k, id in ipairs(ids) do
		rows[k] = items[id]
	end
	return Encode.chunks(rows)
end

local function scanRecord(s, n, partial, rows)
	return {
		t = s.t,
		market = s.market,
		-- A partial scan is stored as "throttled" (the server reads no rows of one), marked partial.
		kind = (n > 0 and not partial) and "full" or "throttled",
		partial = partial or nil,
		bands = 0,
		auctions = n,
		map = s.map,
		zone = s.zone,
		npc = s.npc,
		npcFaction = s.npcFaction,
		rows = Encode.chunks(rows),
	}
end

local function store(s, n, partial, rows, prices)
	local record = scanRecord(s, n, partial, rows)
	-- Retail's distinct items (sorted and joined, a frame's work of its own on a full scan) go into the
	-- record the next frame; the save is written at logout, long after.
	if s.items then
		ns.after(0, "scan", function()
			record.items = itemChunks(s.items)
		end)
	end
	local scans = ns.db().scans
	scans[#scans + 1] = record
	s.record = record
	prune()
	-- In a frame of its own (through ns.safely): it measures the whole save.
	ns.after(0, "save size", guardNow)
	-- Prices built from the scans (Pricing.lua) are stale now; the count of scans may not change.
	ns.scanVersion = (ns.scanVersion or 0) + 1
	ns.lastScan = { t = s.t, kind = partial and "partial" or record.kind, auctions = n, prices = prices, seconds = ns.now() - s.t, market = s.market }
	-- The new prices are read (over frames for a big scan); the deals line follows when they are in. A
	-- partial scan gives no prices and no deals line.
	if n > 0 and not partial then
		ns.emit("scanSaved")
	end
	-- Where the scan ended, for the line on the auction house (AuctionScanTab.lua): a scan read whole is
	-- scanned; a part, or no answer from the server, failed and says which.
	if n > 0 and not partial then
		ns.emit("scanState", "scanned")
	else
		ns.emit("scanState", "failed", partial and "cut short" or "throttled")
	end
	if partial then
		ns.say(string.format(L["scan cut short: %d of %d listings read, so it is not used for prices. Stay at the auction house until reading ends."], s.read or 0, n))
	else
		ns.say(string.format(L["scanned %d auctions into %d prices (%s)."], n, prices, s.market))
	end
	scan = nil
end

-- A step of scan s whose error ends the scan, so it cannot stay in hand and hold the next one back. The
-- client did answer it, so the cooldown stands.
local function guarded(s, fn)
	return function()
		if not ns.safely("scan", fn) and scan == s then
			scan = nil
			ns.emit("scanState", "failed", "error")
		end
	end
end

local function finish(s, buckets, n)
	local partial = Market.partial(n, s.read, s.cutShort)
	if partial then
		buckets = {} -- none of it is kept: a part is not the market
	end
	-- Rows in no particular order: nothing reads them by position, and sorting ~110,000 keys took a frame.
	local keys = {}
	for key in pairs(buckets) do
		keys[#keys + 1] = key
	end
	local rows, i = {}, 0
	local function encode()
		local started, done = ns.frameStart(), 0
		local stop = #keys
		for k = i + 1, #keys do
			local b = buckets[keys[k]]
			rows[k] = Encode.row(b.item, b.unit, b.qty, b.auctions, b.left)
			done = done + 1
			if ns.frameSpent(started, done, ENCODE) then
				stop = k
				break
			end
		end
		i = stop
		if i < #keys then
			ns.after(0, "scan", guarded(s, encode))
		else
			store(s, n, partial, rows, #keys)
		end
	end
	guarded(s, encode)()
end

-- The client's item functions, for Encode.itemRow.
local function itemApis()
	local instant = C_Item and C_Item.GetItemInfoInstant or GetItemInfoInstant
	return instant, C_Item and C_Item.GetItemMaxStackSizeByID
end

local READ_MS = 6 -- a full scan's reading, per frame

local function read()
	local s = scan
	if not s or s.reading then
		return
	end
	s.reading = true
	local n = C_AuctionHouse.GetNumReplicateItems()
	s.total = n
	local buckets, i = {}, 0
	-- On retail, each distinct item's class and stack size, read now: the catalogue loads in the
	-- background and a /reload can come first.
	local instant, stack = itemApis()
	local timeLeft = C_AuctionHouse.GetReplicateItemTimeLeft
	local named = {} -- the items named to the catalogue, each once a scan (gf#392)
	if ns.retail then
		s.items = {}
	end
	local function batch()
		local started, done = ns.frameStart(), 0
		local stop = n
		for index = i, n - 1 do
			local _, _, count, _, _, _, _, _, _, buyout, _, _, _, _, _, _, itemID =
				C_AuctionHouse.GetReplicateItemInfo(index)
			-- Read: a listing with its count. Once the auction house is closed the client still gives the item
			-- but not that (manual test run 001: "322407 of 322407 read" on a cut scan). A bid-only listing is
			-- read too, though it has no buyout to price.
			if itemID and count and count > 0 then
				s.read = (s.read or 0) + 1
				-- Every item seen, a bid-only one too: the catalogue reads it from the game at its own pace.
				if not named[itemID] then
					named[itemID] = true
					ns.catalogueItem(itemID)
				end
				if buyout and buyout > 0 then
					local key = Encode.itemKey(C_AuctionHouse.GetReplicateItemLink(index)) or tostring(itemID)
					local unit = math.floor(buyout / count + 0.5)
					local left = timeLeft and Encode.band(timeLeft(index))
					local bucket = key .. "|" .. unit .. "|" .. tostring(left)
					local b = buckets[bucket]
					if not b then
						b = { item = key, unit = unit, qty = 0, auctions = 0, left = left }
						buckets[bucket] = b
					end
					b.qty = b.qty + count
					b.auctions = b.auctions + 1
				end
				if s.items and not s.items[itemID] then
					s.items[itemID] = Encode.itemRow(itemID, instant, stack)
				end
			end
			done = done + 1
			-- 6 ms a frame (owner, 2026-10-24: 60-70 fps reading at 3 ms, 50 is fine), about half the wait.
			if ns.frameSpent(started, done, BATCH, READ_MS) then
				stop = index + 1
				break
			end
		end
		i = stop
		s.done = i
		if i < n then
			ns.after(0, "scan", guarded(s, batch))
		else
			finish(s, buckets, n)
		end
	end
	guarded(s, batch)()
end

-- A scan still in hand after this long is dead (an error ends it at once; this is for one the client
-- stopped feeding): a real one is read and saved within two minutes, so the next may start.
local ABANDONED = 600

-- Where a scan is read, now: its time, market, map, zone and auctioneer; the fields of a scan's record
-- (Searches.lua writes its own with them).
function Market.place()
	return {
		t = ns.now(),
		market = ns.market(side()),
		map = C_Map.GetBestMapForUnit("player"),
		zone = GetSubZoneText(),
		npc = Encode.source(ns.readable(UnitGUID("npc"))),
		npcFaction = UnitExists("npc") and (UnitFactionGroup("npc") or "none") or nil,
	}
end

-- Whether a full scan is in hand (asked for, read or being saved), for the searches it shuts out.
function Market.scanning()
	return scan ~= nil and ns.now() - scan.t < ABANDONED
end

local function minutes(seconds)
	return math.floor(seconds / 60), seconds % 60
end

-- A request the client never answered spends no cooldown: the client's own limit counts from a replication
-- it gave (owner, 2026-12-04: an automatic scan the client ignored held the Scan button back 15 minutes).
local function unanswered(s)
	ns.db().lastReplicate = s.before
end

-- Starts a full scan; one the player asked for (`manual`) says in chat why when it cannot.
local function start(manual)
	local db = ns.db()
	local function tell(text)
		if manual then
			ns.say(text)
		end
	end
	if Market.scanning() then
		tell(string.format(L["a scan is already running, started %d:%02d ago."], minutes(ns.now() - scan.t)))
		return
	end
	scan = nil
	local wait = (db.lastReplicate or 0) + COOLDOWN - ns.now()
	if wait > 0 then
		tell(string.format(L["next scan possible in %d:%02d."], minutes(wait)))
		return
	end
	if not C_AuctionHouse or not C_AuctionHouse.ReplicateItems then
		tell(L["this game client offers no full auction house scan."])
		return
	end
	late = nil
	local mine = Market.place()
	mine.before = db.lastReplicate
	db.lastReplicate = ns.now()
	scan = mine
	ns.say(L["scanning the auction house..."])
	C_AuctionHouse.ReplicateItems()
	ns.emit("scanState", "scanning")
	-- No update within a minute: the client is throttling; record that instead of waiting forever. The list
	-- may still come (a big auction house on a slow client): it is read then, in place of the marker.
	ns.after(60, "scan", function()
		if scan == mine and not mine.reading then
			unanswered(mine)
			late = mine
			guarded(mine, function()
				finish(mine, {}, 0)
			end)()
		end
	end)
end

local auctionOpen = false

-- A scan starts by itself at the auction house unless the player switched that off (the Scan tab; on by
-- default, gf#394).
local function auctionOpened()
	if auctionOpen then
		return
	end
	auctionOpen = true
	if not ns.settings("scan").auto then
		return
	end
	ns.after(1, "scan", function()
		-- Closed again within the second: no scan, and the cooldown is not spent.
		if auctionOpen then
			start()
		end
	end)
end
local function auctionClosed()
	auctionOpen = false
	late = nil
	-- Closed while reading: the rest of the listings never come; the scan is partial. Closed while asking:
	-- no list comes, and the next visit may ask again.
	if scan and scan.reading then
		scan.cutShort = true
	elseif scan then
		unanswered(scan)
		scan = nil
	end
end
ns.on("AUCTION_HOUSE_SHOW", "scan", auctionOpened)
ns.on("AUCTION_HOUSE_CLOSED", "scan", auctionClosed)
-- The answer to the request given up on: read after all, its marker taken out of the save.
local function answeredLate()
	local s = late
	late = nil
	local scans = ns.db().scans
	for i = #scans, 1, -1 do
		if scans[i] == s.record then
			table.remove(scans, i)
		end
	end
	s.record = nil
	ns.db().lastReplicate = s.t
	scan = s
	ns.emit("scanState", "scanning")
end

-- Read a moment after the list arrives so more item links have loaded.
ns.on("REPLICATE_ITEM_LIST_UPDATE", "scan", function()
	if not scan and late and auctionOpen then
		answeredLate()
	end
	ns.after(1, "scan", function()
		if scan then
			guarded(scan, read)()
		end
	end)
end)

-- Where the scan stands, for the auction panel: "asking" (the server has not answered), "reading"
-- (done of total), or "idle"; the seconds until the next full scan may start (0 when it may now).
function ns.scanState()
	local wait = math.max(0, ((ns.db() and ns.db().lastReplicate) or 0) + COOLDOWN - ns.now())
	if Market.scanning() then
		return { phase = scan.reading and "reading" or "asking", done = scan.done or 0, total = scan.total or 0, wait = wait }
	end
	return { phase = "idle", wait = wait, last = ns.lastScan }
end

-- A scan the player asked for (the panel's button, /gf scan).
function ns.startScan()
	start(true)
end

ns.commands.scan = function()
	if not auctionOpen then
		ns.say(L["open the auction house first."])
		return
	end
	start(true)
end

-- Vendors ----------------------------------------------------------------------------------------

-- The visitor's side, as KnowledgeTrainers.lua writes it for a trainer: empty for a neutral visitor.
local SIDES = { Horde = "H", Alliance = "A" }

-- The game's reactions, 1 Hated … 8 Exalted: FACTION_STANDING_LABEL1..8 (and _FEMALE, where a locale has one).
local STANDINGS = 8
local HONORED = 6

-- The visitor's standing with the vendor (gf#393): its reaction to the player, which for a vendor of a
-- reputation faction is the player's standing with it. Recorded from Honored up only: a vendor of no
-- reputation faction reads Friendly as well, and the server would undo a 5% discount it never gave. Nil
-- (unknown) below that, where the client has no answer, or for one that is no standing; the price is
-- recorded either way.
local function visitorStanding()
	if not UnitReaction then
		return nil
	end
	local ok, reaction = pcall(UnitReaction, "npc", "player")
	if ok and type(reaction) == "number" and reaction >= HONORED and reaction <= STANDINGS and reaction % 1 == 0 then
		return reaction
	end
	return nil
end

-- A standing by its label, as the client's own strings spell it.
local function standingNamed(label)
	for i = 1, STANDINGS do
		if label == _G["FACTION_STANDING_LABEL" .. i] or label == _G["FACTION_STANDING_LABEL" .. i .. "_FEMALE"] then
			return i
		end
	end
	return nil
end

-- ITEM_REQ_REPUTATION ("Requires %s - %s") as a pattern capturing the faction and the standing, made from
-- the client's string at the first read; nil without it.
local requiresPattern
local function requires()
	local text = ITEM_REQ_REPUTATION
	if not requiresPattern and type(text) == "string" then
		local escaped = string.gsub(text, "([%^%$%(%)%.%[%]%*%+%-%?])", "%%%1")
		requiresPattern = "^" .. string.gsub(escaped, "%%s", "(.-)") .. "$"
	end
	return requiresPattern
end

-- A faction's ID by its name, from the factions the character's reputation list named (Character.lua).
local function factionNamed(name)
	local encoded = Encode.name(name)
	for id, known in pairs(ns.db().catalogue.factions or {}) do
		if known == encoded then
			return id
		end
	end
	return nil
end

-- A hidden tooltip of the addon's own, for a client without C_TooltipInfo (Forever); made at the first read.
local TIP = "GoldForeverMerchantTip"
local tip
local function merchantLines(i)
	if C_TooltipInfo and C_TooltipInfo.GetMerchantItem then
		local data = C_TooltipInfo.GetMerchantItem(i)
		local lines = {}
		for n, line in ipairs(data and data.lines or {}) do
			lines[n] = line.leftText
		end
		return lines
	end
	tip = tip or CreateFrame("GameTooltip", TIP, nil, "GameTooltipTemplate")
	tip:SetOwner(WorldFrame, "ANCHOR_NONE")
	tip:ClearLines()
	tip:SetMerchantItem(i)
	local lines = {}
	for n = 1, tip:NumLines() do
		local left = _G[TIP .. "TextLeft" .. n]
		lines[n] = left and left:GetText()
	end
	return lines
end

-- The standing ware i needs, "standing:faction" (the faction empty when not catalogued); nil when its tooltip
-- names none, or cannot be read.
local function readRequirement(i)
	local pattern = requires()
	if not pattern then
		return nil
	end
	for _, text in ipairs(merchantLines(i)) do
		local name, label = string.match(text or "", pattern)
		local standing = label and standingNamed(label)
		if standing then
			return standing .. ":" .. (factionNamed(name) or "")
		end
	end
	return nil
end

local function requirement(i)
	local ok, needs = pcall(readRequirement, i)
	return ok and needs or nil
end

-- What ware i costs besides gold, "<kind><id>*<amount>" for each cost joined by ";" (kind c for a currency, i
-- for an item); nil when the client has no answer. A cost not loaded yet (no link or no amount) is left out.
local COST_KINDS = { c = "currency:(%d+)", i = "item:(%d+)" }
local function costOf(amount, link)
	if type(link) ~= "string" or not tonumber(amount) then
		return nil
	end
	for kind, pattern in pairs(COST_KINDS) do
		local id = string.match(link, pattern)
		if id then
			return kind .. id .. "*" .. amount
		end
	end
	return nil
end

local function readCosts(i)
	local parts = {}
	for n = 1, GetMerchantItemCostInfo(i) or 0 do
		local _, amount, link = GetMerchantItemCostItem(i, n)
		parts[#parts + 1] = costOf(amount, link)
	end
	return parts[1] and table.concat(parts, ";") or nil
end

-- A client without the calls, or one that raises, records no cost.
local function costs(i)
	local ok, cost = pcall(readCosts, i)
	return ok and cost or nil
end

local function readMerchant()
	local vendor = ns.db().catalogue.vendor
	local sold = {} -- every item this vendor sells, for "where to buy" (recipes in particular)
	local needs = {} -- "item:standing:faction" for each ware that needs a standing
	local priced = {} -- "item=cost" for each ware with an extended cost (currency or items)
	local standing = visitorStanding()
	for i = 1, GetMerchantNumItems() do
		local id = GetMerchantItemID(i)
		local price, quantity, available, extended
		if C_MerchantFrame and C_MerchantFrame.GetItemInfo then
			local info = C_MerchantFrame.GetItemInfo(i)
			if info then
				price, quantity, available, extended = info.price, info.stackCount, info.numAvailable, info.hasExtendedCost
			end
		else
			local _
			_, _, price, quantity, available, _, _, extended = GetMerchantItemInfo(i)
		end
		if id then
			sold[#sold + 1] = id
			ns.catalogueItem(id) -- whatever its cost: an item sold for currency is named too
			local need = requirement(i)
			if need then
				needs[#needs + 1] = id .. ":" .. need
			end
			local cost = costs(i)
			if cost then
				priced[#priced + 1] = id .. "=" .. cost
			end
		end
		if id and price and price > 0 and not extended then
			vendor[id] = Encode.row(price, available and available >= 0 or nil, ns.now(), quantity, standing)
		end
	end
	local npc = Encode.npcId(ns.readable(UnitGUID("npc")))
	if npc and #sold > 0 then
		local map, x, y = ns.position()
		ns.db().catalogue.merchants[npc] = Encode.row(map, x, y, table.concat(sold, "+"), SIDES[UnitFactionGroup("player")],
			table.concat(needs, "+"), table.concat(priced, "+"))
	end
end

local merchantSoon = ns.throttle("vendor", 1, readMerchant)
local function merchantOpened()
	ns.after(0.5, "vendor", readMerchant)
end
ns.on("MERCHANT_SHOW", "vendor", merchantOpened)
ns.on("MERCHANT_UPDATE", "vendor", merchantSoon)

-- Newer clients open the auction house and vendors through the interaction manager.
local INTERACTION = Enum and Enum.PlayerInteractionType or {}
ns.on("PLAYER_INTERACTION_MANAGER_FRAME_SHOW", "scan", function(kind)
	if kind == INTERACTION.Auctioneer then
		auctionOpened()
	elseif kind == INTERACTION.Merchant then
		merchantOpened()
	end
end)
ns.on("PLAYER_INTERACTION_MANAGER_FRAME_HIDE", "scan", function(kind)
	if kind == INTERACTION.Auctioneer then
		auctionClosed()
	end
end)
