-- Gold Forever: Auction House (a concept), what the game's auction house gives the window: its own window
-- put out of sight and back (still open, so its searches, posts and purchases work), money on hand, an
-- item's icon, quality and class name, a post's deposit, the player's own scans, and closing the auction
-- house. Every global and every function is checked before it is called.

local _, ns = ...

local Client = {}
ns.AuctionHouseClient = Client

-- The game's own auction house window, nil without one.
function Client.host()
	return AuctionHouseFrame
end

local hidden -- the game's window while ours shows: { frame, scale, alpha }

-- Out of sight but open, as Gold Forever: Professions puts the profession window.
function Client.conceal()
	local host = Client.host()
	if not host or hidden then
		return
	end
	hidden = { frame = host, scale = host:GetScale(), alpha = host:GetAlpha() }
	host:SetAlpha(0)
	host:SetScale(0.001)
end

function Client.reveal()
	if not hidden then
		return
	end
	hidden.frame:SetScale(hidden.scale)
	hidden.frame:SetAlpha(hidden.alpha)
	hidden = nil
end

function Client.money()
	return GetMoney and GetMoney() or 0
end

function Client.itemIcon(id)
	return id and C_Item and C_Item.GetItemIconByID and C_Item.GetItemIconByID(id) or nil
end

function Client.quality(id)
	local q = id and ns.price.itemInfo(id)
	return q
end

function Client.class(id)
	local _, _, class = ns.price.itemInfo(id)
	return class
end

-- An item class's name as the client gives it; nil without one.
function Client.className(class)
	local get = C_Item and C_Item.GetItemClassInfo or GetItemClassInfo
	return get and class and get(class) or nil
end

-- What posting `quantity` of a Sell row for `duration` (1, 2, 3) costs up front; nil where the client
-- cannot say.
function Client.deposit(row, duration, quantity)
	local api = C_AuctionHouse
	if not (api and row and row.locations and row.locations[1]) then
		return nil
	end
	if row.commodity and api.CalculateCommodityDeposit then
		return api.CalculateCommodityDeposit(row.id, duration, quantity)
	elseif not row.commodity and api.CalculateItemDeposit then
		return api.CalculateItemDeposit(row.locations[1], duration, quantity)
	end
end

-- The player's own scans as the save keeps them (Recording/Market.lua), for an item's price line.
function Client.scans()
	return ns.db().scans
end

function Client.close()
	if C_AuctionHouse and C_AuctionHouse.CloseAuctionHouse then
		C_AuctionHouse.CloseAuctionHouse()
	elseif CloseAuctionHouse then
		CloseAuctionHouse()
	end
end
