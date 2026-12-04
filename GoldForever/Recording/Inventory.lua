-- Gold Forever: bags, bank and guild bank contents (design 002, State: characters, guild banks).
-- Items are aggregated per item key; slot positions are never recorded.

local _, ns = ...
local L = ns.L
local Encode = ns.Encode

-- Container IDs by name from Enum.BagIndex when the client has it, else the classic numbering.
local function containers(patterns, fallback)
	local ids = {}
	if Enum and Enum.BagIndex then
		for name, id in pairs(Enum.BagIndex) do
			for _, pattern in ipairs(patterns) do
				if string.find(name, pattern) then
					ids[#ids + 1] = id
				end
			end
		end
	end
	if #ids == 0 then
		ids = fallback
	end
	table.sort(ids)
	return ids
end

local BAGS = containers({ "^Backpack$", "^Bag_%d+$", "^ReagentBag$" }, { 0, 1, 2, 3, 4 })
local BANK = containers({ "^Bank$", "^BankBag_%d+$", "^CharacterBankTab_%d+$", "^Reagentbank$" }, { -1, 5, 6, 7, 8, 9, 10, 11 })

-- `bound`: the units of each that are soulbound (not for the auction house), for Inventory's worth.
local function read(ids)
	local counts, bound, used, total = {}, {}, 0, 0
	for _, bag in ipairs(ids) do
		local n = C_Container.GetContainerNumSlots(bag) or 0
		total = total + n
		for slot = 1, n do
			local info = C_Container.GetContainerItemInfo(bag, slot)
			if info then
				used = used + 1
				local key = Encode.itemKey(info.hyperlink) or (info.itemID and tostring(info.itemID))
				if key then
					counts[key] = (counts[key] or 0) + (info.stackCount or 1)
					if info.isBound then
						bound[key] = (bound[key] or 0) + (info.stackCount or 1)
					end
					ns.catalogueItem(key)
				end
			end
		end
	end
	return { used = used, total = total, items = Encode.items(counts), bound = next(bound) and Encode.items(bound) or nil, t = ns.now() }
end

local function readBags()
	local me = ns.me()
	if me and not ns.tornDown() then
		local bags = read(BAGS)
		if bags.total > 0 then
			me.bags = bags
			ns.emit("bagsRead")
		end
	end
end

local bankOpen = false

local function readBank()
	local me = ns.me()
	if me and bankOpen then
		local bank = read(BANK)
		if bank.total > 0 then -- 0 slots: the bank's contents are not loaded
			me.bank = bank
		end
	end
end

-- Mail: what waits in the mailbox as last seen, like the bags: items, gold, cash on delivery, how many
-- mails and when the first runs out. Never who sent them or what they say: senders are players.
local function readMail()
	local me = ns.me()
	if not me or not GetInboxNumItems or not GetInboxHeaderInfo then
		return
	end
	local shown, total = GetInboxNumItems()
	local counts, money, cod, expires = {}, 0, 0, nil
	for i = 1, shown or 0 do
		local _, _, _, _, gold, codAmount, daysLeft, itemCount = GetInboxHeaderInfo(i)
		money = money + (gold or 0)
		cod = cod + (codAmount or 0)
		if daysLeft then
			local at = ns.now() + math.floor(daysLeft * 86400)
			expires = expires and math.min(expires, at) or at
		end
		for slot = 1, (itemCount or 0) > 0 and (ATTACHMENTS_MAX_RECEIVE or 16) or 0 do
			local link = GetInboxItemLink and GetInboxItemLink(i, slot)
			local key = link and Encode.itemKey(link)
			if key then
				local count = select(4, GetInboxItem(i, slot))
				counts[key] = (counts[key] or 0) + (count or 1)
				ns.catalogueItem(key)
			end
		end
	end
	me.mail = { used = shown or 0, total = total or shown or 0, items = Encode.items(counts), money = money, cod = cod, expires = expires, t = ns.now() }
end

ns.on("MAIL_INBOX_UPDATE", "mail", ns.throttle("mail", 2, readMail))

local bagsSoon = ns.throttle("bags", 10, readBags)
local bankSoon = ns.throttle("bank", 2, readBank)

-- The bags are read again after every loading screen.
ns.module("Inventory", {
	requires = { "Store" },
	world = function()
		ns.after(3, "bags", readBags)
	end,
})
ns.on("BAG_UPDATE_DELAYED", "bags", function()
	bagsSoon()
	if bankOpen then
		bankSoon()
	end
end)
ns.on("PLAYER_LEAVING_WORLD", "bags", readBags)
ns.on("PLAYER_LOGOUT", "bags", readBags)

-- Items to take from the bank for the auction house, chosen on the auction panel's Bank tab (owner,
-- 2026-10-24: "chose items you want to pick from the bank, and they will be auto looted next time you
-- are there"): settings("fetch")[guid] = { [itemId] = true }, for the character online.
function ns.fetchList()
	local guid = UnitGUID and ns.readable(UnitGUID("player"))
	if not guid then
		return nil
	end
	local s = ns.settings("fetch")
	s[guid] = s[guid] or {}
	return s[guid]
end

local function freeBagSlots()
	local free = 0
	for _, bag in ipairs(BAGS) do
		local n, kind = C_Container.GetContainerNumFreeSlots(bag)
		if (kind or 0) == 0 then
			free = free + (n or 0)
		end
	end
	return free
end

-- The first empty slot in the bags (a general bag, for a split stack).
local function emptyBagSlot()
	for _, bag in ipairs(BAGS) do
		local _, kind = C_Container.GetContainerNumFreeSlots(bag)
		if (kind or 0) == 0 then
			for slot = 1, C_Container.GetContainerNumSlots(bag) or 0 do
				if not C_Container.GetContainerItemInfo(bag, slot) then
					return bag, slot
				end
			end
		end
	end
end

-- When the bank opens: each chosen item into the bags, a move every 0.15 s (the server takes one at a
-- time), while the bags have room and the bank stays open; never in combat. want[id] is true (all of it)
-- or a number of units: whole stacks move as they are, and the last part is split off into an empty bag
-- slot (owner, 2026-10-25: "take all, or take qty"). What is taken comes off the list.
local FETCH_GAP = 0.15

-- The bank's stacks of the chosen items, in the bank's order.
local function chosenStacks(want)
	local stacks = {}
	for _, bag in ipairs(BANK) do
		for slot = 1, C_Container.GetContainerNumSlots(bag) or 0 do
			local info = C_Container.GetContainerItemInfo(bag, slot)
			if info and info.itemID and want[info.itemID] then
				stacks[#stacks + 1] = { bag = bag, slot = slot, id = info.itemID, n = info.stackCount or 1 }
			end
		end
	end
	return stacks
end

-- The units still to take of each chosen item: math.huge for all of it.
local function unitsWanted(want)
	local left = {}
	for id, w in pairs(want) do
		left[id] = w == true and math.huge or tonumber(w) or 0
	end
	return left
end

local function stackAfter(stacks, at, id)
	for k = at + 1, #stacks do
		if stacks[k].id == id then
			return true
		end
	end
	return false
end

-- The list once the fetch stops with `moved` of the stacks taken: an item all taken, or with none left in
-- the bank, comes off; the rest stays chosen, all of it or how many.
local function settleFetch(want, left, stacks, moved, taken, full)
	for id, n in pairs(left) do
		if n <= 0 or not stackAfter(stacks, moved, id) then
			want[id] = nil
		else
			want[id] = n == math.huge or n
		end
	end
	if taken > 0 or full then
		ns.say(ns.plural(taken, L["took %d stack from the bank to sell%s."], L["took %d stacks from the bank to sell%s."],
			full and L["; your bags are full, the rest stays chosen"] or ""))
	end
end

-- A stack into the bags, whole, or the part still wanted split off into an empty bag slot; false when no
-- bag slot is empty for the part.
local function takeStack(stack, need, left)
	if need >= stack.n then
		C_Container.UseContainerItem(stack.bag, stack.slot)
		left[stack.id] = need - stack.n
		return true
	end
	local bag, slot = emptyBagSlot()
	if not bag then
		return false
	end
	C_Container.SplitContainerItem(stack.bag, stack.slot, need)
	C_Container.PickupContainerItem(bag, slot)
	left[stack.id] = 0
	return true
end

local function fetchFromBank()
	local want = ns.fetchList()
	if not want or not next(want) or ns.inCombat() then
		return
	end
	local stacks, left = chosenStacks(want), unitsWanted(want)
	local moved, taken = 0, 0
	local function step()
		local stack = stacks[moved + 1]
		-- The bank closed, or a fight began, mid-fetch: this stack was not taken, so it stays to look for.
		if not stack or not bankOpen or ns.inCombat() then
			settleFetch(want, left, stacks, moved, taken, false)
			return
		end
		local need = left[stack.id] or 0
		if need <= 0 then
			moved = moved + 1
			return step()
		end
		if freeBagSlots() == 0 or not takeStack(stack, need, left) then
			settleFetch(want, left, stacks, moved, taken, true)
			return
		end
		moved, taken = moved + 1, taken + 1
		C_Timer.After(FETCH_GAP, function()
			ns.safely("bank fetch", step)
		end)
	end
	step()
end

local function bankOpened()
	bankOpen = true
	ns.after(0.5, "bank", readBank)
	ns.after(0.6, "bank fetch", fetchFromBank)
end
local function bankClosed()
	readBank()
	bankOpen = false
end
ns.on("BANKFRAME_OPENED", "bank", bankOpened)
ns.on("BANKFRAME_CLOSED", "bank", bankClosed)
ns.on("PLAYERBANKSLOTS_CHANGED", "bank", bankSoon)

-- Guild bank -------------------------------------------------------------------------------------

local SLOTS_PER_TAB = MAX_GUILDBANK_SLOTS_PER_TAB or 98
-- The bank's gold and the gold the rank may still take today (-1 unlimited) read 0 until the server sends
-- them (GUILDBANK_UPDATE_MONEY, GUILDBANK_UPDATE_WITHDRAWMONEY): a 0 before is unknown.
local sent = {}

local function sentMoney(read, which)
	local value = read and read()
	if type(value) == "number" and (sent[which] or value ~= 0) then
		return value
	end
end

-- A tab's items, and whether any slot holds one.
local function readGuildBankTab(tab)
	local counts, any = {}, false
	for slot = 1, SLOTS_PER_TAB do
		local link = GetGuildBankItemLink(tab, slot)
		if link then
			any = true
			local _, count = GetGuildBankItemInfo(tab, slot)
			local itemKey = Encode.itemKey(link)
			if itemKey then
				-- A slot with an item holds one at least: a count not sent yet (nil or 0) is one.
				counts[itemKey] = (counts[itemKey] or 0) + math.max(tonumber(count) or 1, 1)
				ns.catalogueItem(itemKey)
			end
		end
	end
	return counts, any
end

local function recordGuildBankTab(bank, tab, current)
	local name, _, viewable, _, withdraw = GetGuildBankTabInfo(tab)
	if not viewable then
		return
	end
	local counts, any = readGuildBankTab(tab)
	-- A tab not yet sent by the server reads empty; keep what an earlier visit saw.
	if any or tab == current then
		bank.tabs[tab] = { name = name, items = Encode.items(counts), t = ns.now(), withdraw = bank.tabs[tab] and bank.tabs[tab].withdraw }
	end
	-- Items a day the rank may take: -1 unlimited, 0 none; a count not given keeps the last known.
	if bank.tabs[tab] and type(withdraw) == "number" then
		bank.tabs[tab].withdraw = withdraw
	end
end

local function readGuildBank()
	local me = ns.me()
	local guild = GetGuildInfo("player")
	if not me or not guild then
		return
	end
	local key = ns.market(string.lower(me.faction or "?")) .. ":" .. guild
	local banks = ns.db().guildBanks
	local bank = banks[key] or { tabs = {} }
	banks[key] = bank
	local current = GetCurrentGuildBankTab and GetCurrentGuildBankTab()
	for tab = 1, GetNumGuildBankTabs() do
		recordGuildBankTab(bank, tab, current)
	end
	bank.money = sentMoney(GetGuildBankMoney, "money") or bank.money
	bank.moneyWithdraw = sentMoney(GetGuildBankWithdrawMoney, "withdraw") or bank.moneyWithdraw
	bank.t = ns.now()
end

local guildBankSoon = ns.throttle("guildBank", 1, readGuildBank)

local function guildBankOpened()
	sent = {}
	for tab = 1, GetNumGuildBankTabs() do
		local _, _, viewable = GetGuildBankTabInfo(tab)
		if viewable then
			QueryGuildBankTab(tab)
		end
	end
	guildBankSoon()
end

ns.on("GUILDBANKFRAME_OPENED", "guildBank", guildBankOpened)
ns.on("GUILDBANKBAGSLOTS_CHANGED", "guildBank", guildBankSoon)
ns.on("GUILDBANK_UPDATE_MONEY", "guildBank", function()
	sent.money = true
	guildBankSoon()
end)
ns.on("GUILDBANK_UPDATE_WITHDRAWMONEY", "guildBank", function()
	sent.withdraw = true
	guildBankSoon()
end)

-- Newer clients open the bank and guild bank through the interaction manager.
local INTERACTION = Enum and Enum.PlayerInteractionType or {}
ns.on("PLAYER_INTERACTION_MANAGER_FRAME_SHOW", "bank", function(kind)
	if kind == INTERACTION.Banker and not bankOpen then
		bankOpened()
	elseif kind == INTERACTION.GuildBanker then
		guildBankOpened()
	end
end)
ns.on("PLAYER_INTERACTION_MANAGER_FRAME_HIDE", "bank", function(kind)
	if kind == INTERACTION.Banker and bankOpen then
		bankClosed()
	end
end)
