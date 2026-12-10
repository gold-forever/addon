-- Gold Forever: Auction House (a concept) in place of the game's auction house window, as Gold Forever:
-- Professions takes the profession window's place: the auction house opens ours and puts the game's out of
-- sight (still open, so its searches, posts and purchases work), the auction panel (GoldForever_Auctions)
-- with it; "Blizzard window" switches back to the game's and the panel, and a button over the game's window
-- switches to ours again; the choice is kept. Turned off (/gf ahwindow), nothing of it shows.

local _, ns = ...
local UI = ns.UI
local Client, Kit, Window = ns.AuctionHouseClient, ns.AuctionHouseKit, ns.AuctionHouseWindow

local back -- the button over the game's window that switches to ours

local function backButton()
	local host = Client.host()
	if not host then
		return nil
	end
	if not back then
		back = UI.Button(host, "Gold Forever window", function()
			ns.AuctionHouseTakeover.useBlizzard(false)
		end, { kind = "primary", height = 22 })
		back:SetPoint("BOTTOMRIGHT", host, "TOPRIGHT", 0, 2)
	end
	return back
end

local function ours()
	return Kit.on() and not Kit.settings().blizzard
end

-- The auction panel stays out of sight while ours shows: it opens itself at the auction house, and again a
-- frame later (AuctionPanel.lua's settle), so each panel is hidden as it shows.
local hooked = setmetatable({}, { __mode = "k" })
local function panelAway()
	local p = ns.AuctionPanel and ns.AuctionPanel.panel()
	if not p then
		return
	end
	if not hooked[p] then
		hooked[p] = true
		p:HookScript("OnShow", function(self)
			if Window.shown() then
				self:Hide()
			end
		end)
	end
	p:Hide()
end

-- The panel back beside the game's window, unless the player turned it off there (/gf ah).
local function panelBack()
	local p = ns.AuctionPanel and ns.AuctionPanel.panel()
	if p and not ns.auctionSettings().hidden then
		p:Show()
		ns.auctionAnchor()
	end
end

local function opened()
	local host = Client.host()
	if not Kit.on() or not (host and host:IsShown()) then
		return
	end
	if ours() then
		Client.conceal()
		Window.show()
		panelAway()
		if back then
			back:Hide()
		end
	else
		Client.reveal()
		Window.hide()
		local b = backButton()
		if b then
			b:Show()
		end
	end
end

local function closed()
	Client.reveal()
	Window.hide()
	Window.visit()
	if back then
		back:Hide()
	end
end

-- After the game's and the panel's own handlers have run.
local function soon()
	C_Timer.After(0, function()
		ns.safely("auction house window", opened)
	end)
end

ns.on("AUCTION_HOUSE_SHOW", "auction house window", soon)
ns.on("AUCTION_HOUSE_CLOSED", "auction house window", closed)
local refresh = ns.throttle("auction house window", 0.3, function()
	if Window.shown() then
		Window.refresh()
	end
end)
ns.on("BAG_UPDATE_DELAYED", "auction house window", refresh)
ns.on("PLAYER_MONEY", "auction house window", refresh)
ns.on("OWNED_AUCTIONS_UPDATED", "auction house window", refresh)
ns.listen("pricesReady", "auction house window", refresh)
ns.listen("scanState", "auction house window", refresh)
ns.listen("queueChanged", "auction house window", refresh)

-- The panel's answers (a live book, a quote, a post) draw it again (AuctionState.lua's ns.auctionRefresh);
-- ours follows them too.
local panelRefresh = ns.ah.refresh
ns.ah.refresh = function()
	if panelRefresh then
		panelRefresh()
	end
	refresh()
end

ns.AuctionHouseTakeover = {
	-- The panel out of sight while ours shows (the window built it itself: AuctionHouseKit.panel).
	panelAway = panelAway,
	-- The game's window chosen (true) or ours (false), kept.
	useBlizzard = function(on)
		Kit.settings().blizzard = on
		if on then
			Client.reveal()
			Window.hide()
			panelBack()
		end
		opened()
	end,
	-- Turned off or on with /gf ahwindow: off, the game's window and the panel come back at once.
	switched = function(on)
		if not on then
			closed()
			panelBack()
		else
			opened()
		end
	end,
}
ns.listen("auctionHouseSwitched", "auction house window", ns.AuctionHouseTakeover.switched)

-- Loaded by the auction house just opened (AuctionState.lua), after its AUCTION_HOUSE_SHOW: open it now.
soon()
