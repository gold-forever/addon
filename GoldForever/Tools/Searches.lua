-- Gold Forever: auction house searches saved as targeted scans (addon#101). Every search the game answers
-- while the addon is loaded counts, whoever sent it: Blizzard's window, the auction panel, another addon.
-- A burst of searches is one scan of kind "targeted", in the full scan's rows (Market.lua), with only the
-- searched items and without the player's own listings. The server prices each item in it as a full scan
-- with those listings would and leaves every other item alone.

local _, ns = ...
local Encode = ns.Encode
local Market = ns.Market

-- Seconds without a new answer that end a burst: Blizzard's window answers one search several times (each
-- page, each purchase) and the Sell tab searches item after item; each item is kept as last answered.
local QUIET = 3

-- The full scan's time-left bands (Schema.lua: 0 under 30 minutes, 1 under 2 hours, 2 under 12 hours, 3
-- longer), from the seconds a commodity's result gives.
local BAND_ENDS = { 30 * 60, 2 * 3600, 12 * 3600 }
local function band(seconds)
	if type(seconds) ~= "number" then
		return nil
	end
	for b, ends in ipairs(BAND_ENDS) do
		if seconds < ends then
			return b - 1
		end
	end
	return #BAND_ENDS
end

-- An item result's band, the Enum's 0 to 3 as it is (Enum.AuctionHouseTimeLeftBand); anything else empty.
local function itemBand(left)
	if type(left) == "number" and left >= 0 and left <= #BAND_ENDS and left == math.floor(left) then
		return left
	end
	return nil
end

local burst -- { place, items = { [book] = listings }, last }: last, the answer that ends it if none follows
local answers = 0

local function listing(item, unit, qty, left)
	return { item = item, unit = unit, qty = qty, left = left }
end

-- Rows grouped by item, unit price and band, as a full scan's.
local function encode(items)
	local buckets, keys = {}, {}
	for _, listings in pairs(items) do
		for _, l in ipairs(listings) do
			local key = l.item .. "|" .. l.unit .. "|" .. tostring(l.left)
			local b = buckets[key]
			if not b then
				b = { item = l.item, unit = l.unit, qty = 0, auctions = 0, left = l.left }
				buckets[key] = b
				keys[#keys + 1] = key
			end
			b.qty = b.qty + l.qty
			b.auctions = b.auctions + 1
		end
	end
	table.sort(keys)
	local rows, auctions = {}, 0
	for i, key in ipairs(keys) do
		local b = buckets[key]
		rows[i] = Encode.row(b.item, b.unit, b.qty, b.auctions, b.left)
		auctions = auctions + b.auctions
	end
	return rows, auctions
end

-- Writes the burst; none while a full scan is in hand: what is searched then is not also saved as searches.
local function write()
	local b = burst
	burst = nil
	if not b or Market.scanning() then
		return
	end
	local rows, auctions = encode(b.items)
	if #rows == 0 then
		return
	end
	local record = b.place
	record.kind = "targeted"
	record.bands = 0
	record.auctions = auctions
	record.rows = Encode.chunks(rows)
	local scans = ns.db().scans
	scans[#scans + 1] = record
end

-- An item's listings as last answered, into the burst; an item with only the player's own lists nothing.
local function heard(book, listings)
	if Market.scanning() then
		burst = nil
		return
	end
	burst = burst or { place = Market.place(), items = {} }
	burst.items[book] = #listings > 0 and listings or nil
	answers = answers + 1
	local mine = answers
	burst.last = mine
	ns.after(QUIET, "searches", function()
		if burst and burst.last == mine then
			write()
		end
	end)
end

-- Commodities: the player's own units at each price (numOwnerItems) taken off it.
ns.on("COMMODITY_SEARCH_RESULTS_UPDATED", "searches", function(itemID)
	local api = C_AuctionHouse
	if not (itemID and api.GetNumCommoditySearchResults and api.GetCommoditySearchResultInfo) then
		return
	end
	-- Part of the results is not the item's market: it waits for the answer that holds them all.
	if api.HasFullCommoditySearchResults and not api.HasFullCommoditySearchResults(itemID) then
		return
	end
	local listings = {}
	for i = 1, api.GetNumCommoditySearchResults(itemID) or 0 do
		local res = api.GetCommoditySearchResultInfo(itemID, i)
		local qty = res and (res.quantity or 0) - (res.numOwnerItems or 0) or 0
		if qty > 0 and res.unitPrice and res.unitPrice > 0 then
			listings[#listings + 1] = listing(tostring(itemID), res.unitPrice, qty, band(res.timeLeftSeconds))
		end
	end
	heard(tostring(itemID), listings)
end)

-- An item result's key as a full scan's: from its link, else from the item key.
local function itemKeyOf(res, itemKey)
	local key = Encode.itemKey(res.itemLink)
	if key then
		return key
	end
	local k = res.itemKey or itemKey
	local suffix = k.itemSuffix
	return (suffix and suffix ~= 0) and (k.itemID .. ":" .. suffix) or tostring(k.itemID)
end

-- Whether every owner of a listing is one of the account's characters (`names`, Post.accountNames), as Sell
-- counts an alt's listing its own (gf#375, Post.withAlts).
local function altsOnly(owners, names)
	if not owners or #owners == 0 then
		return false
	end
	for _, name in ipairs(owners) do
		if not names[name] then
			return false
		end
	end
	return true
end

-- Gear and other items: a listing holding one of the player's own items, or their account's, or owned only
-- by their other characters is left out; the buyout is per item (AuctionBooks.lua). Bid-only listings have
-- no price, as in a full scan.
ns.on("ITEM_SEARCH_RESULTS_UPDATED", "searches", function(itemKey)
	local api = C_AuctionHouse
	if not (itemKey and api.GetNumItemSearchResults and api.GetItemSearchResultInfo) then
		return
	end
	if api.HasFullItemSearchResults and not api.HasFullItemSearchResults(itemKey) then
		return
	end
	local listings, names = {}, ns.Post.accountNames()
	for i = 1, api.GetNumItemSearchResults(itemKey) or 0 do
		local res = api.GetItemSearchResultInfo(itemKey, i)
		local own = res and (res.containsOwnerItem or res.containsAccountItem or altsOnly(res.owners, names))
		if res and not own and res.buyoutAmount and res.buyoutAmount > 0 then
			listings[#listings + 1] = listing(itemKeyOf(res, itemKey), res.buyoutAmount, res.quantity or 1, itemBand(res.timeLeft))
		end
	end
	local book = itemKey.itemID .. ":" .. (itemKey.itemLevel or 0) .. ":" .. (itemKey.itemSuffix or 0) .. ":" .. (itemKey.battlePetSpeciesID or 0)
	heard(book, listings)
end)

-- Leaving the auction house ends the burst.
local function closed()
	write()
end
ns.on("AUCTION_HOUSE_CLOSED", "searches", closed)
local INTERACTION = Enum and Enum.PlayerInteractionType or {}
ns.on("PLAYER_INTERACTION_MANAGER_FRAME_HIDE", "searches", function(kind)
	if kind ~= nil and kind == INTERACTION.Auctioneer then
		closed()
	end
end)
