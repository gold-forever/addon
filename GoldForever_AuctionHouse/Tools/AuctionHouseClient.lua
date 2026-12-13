-- Gold Forever: Auction House (a concept), what the game's auction house gives the window: its own window
-- put out of sight and back (still open, so its searches, posts and purchases work), money on hand, an
-- item's icon, quality, class and subclass names and what Browse's filters read of it, the character's level
-- and class, a post's deposit, the player's own scans, and closing the auction house.
-- Every global and every function is checked before it is called.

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

-- An item's name and class, kept once the client knows them: Browse reads them for every item of a scan
-- each time its lines are worked out again (addon#116).
local basics = {}
local function basic(id)
	local b = basics[id]
	if not b then
		local _, _, class, _, name = ns.price.itemInfo(id)
		if not name then
			return nil, class
		end
		b = { name = name, class = class }
		basics[id] = b
	end
	return b, b.class
end

function Client.class(id)
	local _, class = basic(id)
	return class
end

-- An item's name: the client's, else "item <id>" (ns.itemName) until it knows it.
function Client.name(id)
	local b = basic(id)
	return b and b.name or ns.itemName(id)
end

-- An item class's name as the client gives it; nil without one.
function Client.className(class)
	local get = C_Item and C_Item.GetItemClassInfo or GetItemClassInfo
	return get and class and get(class) or nil
end

-- An item's subclass's name as the client gives it; nil without one.
function Client.subclassName(class, sub)
	local get = C_Item and C_Item.GetItemSubClassInfo or GetItemSubClassInfo
	return get and class and sub and get(class, sub) or nil
end

-- A slot's name as the client gives it (its global string, INVTYPE_HEAD "Head"); nil without one.
function Client.slotName(slot)
	local name = slot and _G[slot]
	return type(name) == "string" and name or nil
end

-- What the character is to Browse's "usable": its level and class token.
function Client.player()
	local _, class = UnitClass and UnitClass("player")
	return { level = UnitLevel and UnitLevel("player") or 0, class = class }
end

-- What the character holds of an item, as the Buy tab counts it: bags, bank, mailbox and bought since.
function Client.have(id)
	local inBags = C_Item and C_Item.GetItemCount and C_Item.GetItemCount(id) or 0
	return ns.Holdings.heldHere(id, inBags)
end

-- What Browse's filters read of an item (AuctionHouseView.match): { quality, level, class, sub, slot }.
-- Kept once the client knows it all; until then class, subclass and slot from the instant info, and the
-- client asked for the rest, which GET_ITEM_INFO_RECEIVED brings.
local known, asked = {}, {}
Client.infoVersion = 0

-- The client asked for items a batch a frame (addon#116): a filter over a whole scan asked for thousands in
-- one, and their answers flooded back.
local PER_FRAME = 40
local queue, head, tail = {}, 1, 0
local function pump()
	local load = C_Item and C_Item.RequestLoadItemDataByID
	for _ = 1, PER_FRAME do
		if head > tail then
			break
		end
		local id = queue[head]
		queue[head], head = nil, head + 1
		if load then
			load(id)
		end
	end
	if head <= tail then
		C_Timer.After(0, pump)
	else
		queue, head, tail = {}, 1, 0
	end
end
local function ask(id)
	tail = tail + 1
	queue[tail] = id
	if tail == head then
		C_Timer.After(0, pump)
	end
end
function Client.info(id)
	local i = known[id]
	if i then
		return i
	end
	local get = C_Item and C_Item.GetItemInfo or GetItemInfo
	local name, _, quality, _, level, _, _, _, slot, _, _, class, sub
	if get then
		name, _, quality, _, level, _, _, _, slot, _, _, class, sub = get(id)
	end
	if name then
		i = { quality = quality, level = level or 0, class = class, sub = sub, slot = slot or "" }
		known[id] = i
		return i
	end
	if not asked[id] then
		asked[id] = true
		ask(id)
	end
	local instant = C_Item and C_Item.GetItemInfoInstant or GetItemInfoInstant
	if instant then
		local _, _, _, equip, _, c, s = instant(id)
		return { class = c, sub = s, slot = c and (equip or "") or nil }
	end
	return nil
end

-- The client's answers come in bursts: Browse is told once a burst, a moment after its last.
local soon
ns.on("GET_ITEM_INFO_RECEIVED", "auction house items", function(id)
	id = tonumber(id)
	if not (id and asked[id]) then
		return
	end
	asked[id] = nil
	Client.infoVersion = Client.infoVersion + 1
	if not soon then
		soon = true
		C_Timer.After(0.3, function()
			soon = nil
			ns.emit("auctionHouseItemInfo")
		end)
	end
end)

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

-- The companion's data file (GoldForever_Prices, its one global: DataFormat.GLOBAL), whose `candles` are the
-- site's (gold-forever#444, companion v1.0.2): whatever it holds, read defensively by
-- AuctionHouseView.siteCandles; nil without it.
function Client.siteData()
	return GoldForever_Prices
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
