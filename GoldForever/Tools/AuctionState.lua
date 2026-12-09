-- Gold Forever: the auction panel's place in the core. The panel and its tabs are an addon of their own,
-- GoldForever_Auctions, loaded when the auction house first opens; until then the core holds what its
-- tabs share (ns.ah), which the hub's pages and /gf uidebug read too, and stands in for what it offers.

local _, ns = ...

-- The panel's state, one table the tabs reach: the panel built for the look in use (`panel`, `panels` by
-- Theme.key, `built` the key it was drawn under); Sell's `rows` and `chosen` row; `live`, item key ->
-- { cheapest, at }: the last live search's cheapest other listing (AuctionBooks.lua); `waits`, an action
-- sent, by kind ("post", "shop", "cancel"), waiting for its answer: { key, at }; Sell's `armed` (a post
-- that needs a second press: the row's key) and `confirm` (the client warned about a commodity or item
-- price: the next press confirms { key, args }); Buy's `shopChosen` (the entry in view: { itemId,
-- maxUnit }), `buying` ({ id, n }: the purchase sent, recorded when it succeeds), `overArmed` (the item
-- whose dearer units, past a lowest entry's share, Buy next named; the next press buys) and `purchase`
-- (a commodity purchase in progress: { itemId, quantity, expected, quoted, moved }); Auctions' `owned`
-- ({ auctionID, itemID, key, name, quality, quantity, unit, commodity, cheapest, under }) and `checking`
-- (the index of the auction being searched, while a check runs; 0: reading the auctions). `refresh`
-- draws the tab in view again (AuctionPanel.lua sets it).
local ah = { panels = {}, rows = {}, live = {}, waits = {}, owned = {} }
ns.ah = ah

-- For the waits (AuctionWaits.lua), and the files that refresh the panel.
ns.auctionRefresh = function()
	if ah.refresh then
		ah.refresh()
	end
end
-- The craft queue shows in the Buy tab as a list (CraftPlanner.lua).
ns.listen("queueChanged", "auction panel", ns.auctionRefresh)

local AUCTIONS = "GoldForever_Auctions"
-- A concept on its own branch: GoldForever_AuctionHouse, a window of its own in place of the game's, driving
-- the panel's tools, so loaded after them; off unless /gf ahwindow turns it on (read, not created, here).
local AUCTION_HOUSE = "GoldForever_AuctionHouse"
local function auctionHouseOn()
	local s = ns.db() and ns.db().settings.auctionHouse
	return s ~= nil and s.on == true
end
ns.on("AUCTION_HOUSE_SHOW", "auction tools", function()
	ns.loadOnDemand(AUCTIONS)
	if auctionHouseOn() then
		ns.loadOnDemand(AUCTION_HOUSE)
	end
end)
-- English only while it is a concept.
ns.commands.ahwindow = function()
	local s = ns.settings("auctionHouse", { on = false })
	s.on = not s.on
	ns.say(s.on and "the Auction House window (concept) opens at the auction house." or "the Auction House window (concept) is off.")
	if s.on and AuctionHouseFrame and AuctionHouseFrame:IsShown() then
		ns.loadOnDemand(AUCTION_HOUSE)
	end
	ns.emit("auctionHouseSwitched", s.on)
end

-- Until the panel is loaded, /gf ah loads it to answer.
local function loadThenAh(...)
	ns.loadOnDemand(AUCTIONS)
	if ns.commands.ah ~= loadThenAh then
		ns.commands.ah(...)
	end
end
ns.commands.ah = loadThenAh
