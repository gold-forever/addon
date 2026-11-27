-- Gold Forever: crafts, money changes and quests — the additive streams design 002 reserves for
-- the ledger (rule 4). Recorded from 0.3.0; no names of other players, ever.

local _, ns = ...
local Encode = ns.Encode

local function GetItemCount(id)
	return (C_Item and C_Item.GetItemCount or _G.GetItemCount)(id)
end

-- Crafts -----------------------------------------------------------------------------------------

local before = {} -- castGUID -> output count in the bags when the cast started

-- Output item and skill line of a catalogued recipe; recipes are catalogued when the profession
-- window opens, which crafting needs.
local function recipe(id)
	local row = ns.db().catalogue.recipes[id]
	if not row then
		return nil
	end
	local line, output = string.match(row, "^([^,]*),([^,]*)")
	return tonumber(output), tonumber(line)
end

ns.on("UNIT_SPELLCAST_START", "craft", function(unit, cast, spell)
	if unit ~= "player" then
		return
	end
	local output = recipe(spell)
	if output then
		before[cast] = GetItemCount(output)
	end
end, "player")

-- A cast that never finishes forgets its count.
for _, event in ipairs({ "UNIT_SPELLCAST_INTERRUPTED", "UNIT_SPELLCAST_FAILED" }) do
	ns.on(event, "craft", function(_, cast)
		before[cast] = nil
	end, "player")
end

-- What a craft made: the game's "You create: [Bolt of Linen Cloth]x2." says it exactly. Counting the
-- bags instead misses with "Create All", where the next cast starts before this one's items arrive.
-- A craft waits for its message a moment, then falls back to the bag count.
local nothing = function() end
local createdMultiple = LOOT_ITEM_CREATED_SELF_MULTIPLE and Encode.matcher(LOOT_ITEM_CREATED_SELF_MULTIPLE) or nothing
local created = LOOT_ITEM_CREATED_SELF and Encode.matcher(LOOT_ITEM_CREATED_SELF) or nothing
local MESSAGE_WAIT = 2 -- seconds
local crafting = {} -- casts done, oldest first: { t, spell, output, line, map, start, me }

local function writeCraft(c, qty)
	ns.record("craft", { t = c.t, char = c.me.ref, recipe = c.spell, item = c.output, qty = qty, skill = c.line and ns.skill(c.line), map = c.map })
end

ns.on("UNIT_SPELLCAST_SUCCEEDED", "craft", function(unit, cast, spell)
	local me = ns.me()
	if unit ~= "player" or not me or not ns.db().catalogue.recipes[spell] then
		return
	end
	local output, line = recipe(spell)
	local c = {
		t = ns.now(), spell = spell, output = output, line = line, map = C_Map.GetBestMapForUnit("player"), me = me,
		start = output and (before[cast] or GetItemCount(output)),
	}
	before[cast] = nil
	crafting[#crafting + 1] = c
	ns.after(MESSAGE_WAIT, "craft", function()
		for i, waiting in ipairs(crafting) do
			if waiting == c then
				table.remove(crafting, i)
				writeCraft(c, c.output and math.max(0, GetItemCount(c.output) - c.start) or nil)
				break
			end
		end
	end)
end, "player")

ns.on("CHAT_MSG_LOOT", "craft", function(message)
	if #crafting == 0 then
		return
	end
	-- A message the client keeps from addons (in combat) cannot be read; the bag count stands in.
	local ok, link, count = pcall(createdMultiple, message)
	if not (ok and link) then
		ok, link = pcall(created, message)
		count = 1
	end
	if not (ok and link) then
		return
	end
	local item = Encode.itemId(Encode.itemKey(link))
	for i, c in ipairs(crafting) do
		if c.output == item then
			table.remove(crafting, i)
			writeCraft(c, tonumber(count))
			return
		end
	end
end)

-- Money ------------------------------------------------------------------------------------------

local money -- last known GetMoney()
local open = {} -- windows open now: merchant, auction, mail, trainer, taxi, ...

-- The interaction manager's names for windows the older events name too, as those name them, so one
-- window is one word in `ctx` on every client (retail wrote "auction+auctioneer").
local SAME = { auctioneer = "auction", mailinfo = "mail", tradepartner = "trade", taxinode = "taxi" }

-- Interaction types by number, so every window the interaction manager opens has a name.
local INTERACTION = {}
for name, id in pairs(Enum and Enum.PlayerInteractionType or {}) do
	local lower = string.lower(name)
	INTERACTION[id] = SAME[lower] or lower
end

-- The Blizzard frames behind window names. A close event does not always come (the mailbox, a
-- gossip window left by walking away), so a window whose frame is hidden is closed when money moves.
local FRAMES = {
	merchant = { "MerchantFrame" },
	auction = { "AuctionHouseFrame", "AuctionFrame" },
	mail = { "MailFrame" },
	trade = { "TradeFrame" },
	taxi = { "TaxiFrame", "FlightMapFrame" },
	trainer = { "ClassTrainerFrame" },
	gossip = { "GossipFrame" },
	banker = { "BankFrame" },
}

-- Whether a window still shows: unknown (no frame of that name) counts as showing.
local function showing(name)
	local known = false
	for _, frame in ipairs(FRAMES[name] or {}) do
		local f = _G[frame]
		if f and f.IsShown then
			known = true
			if f:IsShown() then
				return true
			end
		end
	end
	return not known
end

local function context(delta)
	if (ns.lootAt and GetTime() - ns.lootAt < 2) or (delta > 0 and ns.lootCoinDue and ns.lootCoinDue()) then
		return "loot"
	end
	if ns.questAt and GetTime() - ns.questAt < 3 then
		return "quest"
	end
	for name in pairs(open) do
		if not showing(name) then
			open[name] = nil
		end
	end
	local names = {}
	for name in pairs(open) do
		names[#names + 1] = name
	end
	table.sort(names)
	return table.concat(names, "+") -- "+" keeps several windows in one column
end

-- The money a change is measured from is taken again after every loading screen.
ns.module("Ledger", {
	requires = { "Store" },
	world = function()
		money = GetMoney()
	end,
})

-- Retail pays some gold with no window open: a delve's reward chests and a boss's personal loot put it
-- straight in the purse and tell it with a gold toast, before or after the money moves (the owner's delves,
-- 2026-10-28: two to four such payments at each end, every one ctx empty). A rise with no other context
-- waits a moment for a toast of its amount.
local TOAST_SECONDS = 2
local toasts = {} -- { amount, at }: gold told, its rise not seen yet
local untold = {} -- money rows waiting for their toast

-- Whether a toast told this amount a moment ago; it is used up, and toasts too old to match are dropped.
local function told(amount)
	for i = #toasts, 1, -1 do
		if GetTime() - toasts[i].at > TOAST_SECONDS then
			table.remove(toasts, i)
		end
	end
	for i, toast in ipairs(toasts) do
		if toast.amount == amount then
			table.remove(toasts, i)
			return true
		end
	end
	return false
end

local function waitForToast(row)
	untold[#untold + 1] = row
	ns.after(TOAST_SECONDS, "money", function()
		for i, waiting in ipairs(untold) do
			if waiting == row then
				table.remove(untold, i)
				ns.record("money", row)
				return
			end
		end
	end)
end

-- Gold moving by mail (Mail.lua): each amount, below 0 for gold sent, waits for the change that carries
-- it, which is then tagged with what it was: "transfer" between your own characters (not spending or
-- income), or the kind of mail its gold was taken from (sale, outbid, auction, npc, player). The postage
-- paid with gold sent is the rest of that change.
local TRANSFER_SECONDS = 10
local transfers = {} -- { amount, at, tag }

function ns.expectMailMoney(amount, tag)
	transfers[#transfers + 1] = { amount = amount, at = GetTime(), tag = tag }
end

function ns.expectTransfer(amount)
	ns.expectMailMoney(amount, "transfer")
end

function ns.forgetTransfer(amount)
	for i, transfer in ipairs(transfers) do
		if transfer.amount == amount then
			table.remove(transfers, i)
			return
		end
	end
end

-- The mail money a change of `delta` carries, used up: its amount and tag, an exact amount before one
-- the change holds with more; amounts too old to match are dropped.
local function transferIn(delta)
	for i = #transfers, 1, -1 do
		if GetTime() - transfers[i].at > TRANSFER_SECONDS then
			table.remove(transfers, i)
		end
	end
	local found
	for i, transfer in ipairs(transfers) do
		if transfer.amount == delta then
			found = i
			break
		end
		if not found and (delta < 0) == (transfer.amount < 0) and math.abs(delta) >= math.abs(transfer.amount) then
			found = i
		end
	end
	if found then
		local transfer = table.remove(transfers, found)
		return transfer.amount, transfer.tag
	end
end

-- Whether money spent now paid for a repair (Trade.lua); one repair tags one change.
local REPAIR_SECONDS = 2
local repairTagged -- the ns.repairAt a change was tagged for

local function repaid(delta)
	local at = ns.repairAt
	if delta >= 0 or not at or at == repairTagged or GetTime() - at > REPAIR_SECONDS then
		return false
	end
	repairTagged = at
	return true
end

local function recordChange(row)
	if row.ctx ~= "" or not ns.retail or row.delta < 0 then
		ns.record("money", row)
	elseif told(row.delta) then
		row.ctx = "loot"
		ns.record("money", row)
	else
		waitForToast(row)
	end
end

ns.on("PLAYER_MONEY", "money", function()
	local me = ns.me()
	if not me or ns.tornDown() then
		return
	end
	local now = GetMoney()
	if money and now ~= money then
		local delta = now - money
		local ctx = context(delta)
		-- Mails taken quickly can land in one change: each mail it holds is a row of its own.
		local transfer, tag = transferIn(delta)
		while transfer do
			ns.record("money", { t = ns.now(), char = me.ref, delta = transfer, ctx = ctx == "" and tag or ctx .. "+" .. tag })
			delta = delta - transfer
			transfer, tag = transferIn(delta)
		end
		if repaid(delta) then
			ctx = ctx == "" and "repair" or ctx .. "+repair"
		end
		if delta ~= 0 then
			recordChange({ t = ns.now(), char = me.ref, delta = delta, ctx = ctx })
		end
	end
	money = now
end)

if ns.retail then
	ns.on("SHOW_LOOT_TOAST", "money", function(kind, _, quantity)
		if kind ~= "money" then
			return
		end
		for i, row in ipairs(untold) do
			if row.delta == quantity then
				table.remove(untold, i)
				row.ctx = "loot"
				ns.record("money", row)
				return
			end
		end
		toasts[#toasts + 1] = { amount = quantity, at = GetTime() }
	end)
end

ns.on("PLAYER_INTERACTION_MANAGER_FRAME_SHOW", "money", function(kind)
	open[INTERACTION[kind] or tostring(kind)] = true
end)
ns.on("PLAYER_INTERACTION_MANAGER_FRAME_HIDE", "money", function(kind)
	open[INTERACTION[kind] or tostring(kind)] = nil
end)
-- Older clients, and windows the interaction manager does not cover.
for show, hide in pairs({
	MERCHANT_SHOW = "MERCHANT_CLOSED",
	AUCTION_HOUSE_SHOW = "AUCTION_HOUSE_CLOSED",
	MAIL_SHOW = "MAIL_CLOSED",
	TRADE_SHOW = "TRADE_CLOSED",
	TAXIMAP_OPENED = "TAXIMAP_CLOSED",
	TRAINER_SHOW = "TRAINER_CLOSED",
}) do
	local name = string.lower(string.match(show, "^([^_]+)"))
	ns.on(show, "money", function()
		open[name] = true
	end)
	ns.on(hide, "money", function()
		open[name] = nil
	end)
end

-- Quests -----------------------------------------------------------------------------------------

local function questName(id)
	local names = ns.db().catalogue.questNames
	if names[id] then
		return
	end
	local title = C_QuestLog and C_QuestLog.GetTitleForQuestID and C_QuestLog.GetTitleForQuestID(id)
	if title then
		names[id] = Encode.name(title)
	end
end

-- The NPC whose quest or gossip frame is open; nil without one, or on a client without UnitGUID.
local function questNpc()
	return UnitGUID and Encode.npcId(ns.readable(UnitGUID("npc")))
end

local function quest(id, kind, xp, reward, items, npc)
	local me = ns.me()
	if not me or not id then
		return
	end
	ns.record("quest", { t = ns.now(), char = me.ref, quest = id, kind = kind, xp = xp, money = reward, map = C_Map.GetBestMapForUnit("player"), items = items, npc = npc })
	questName(id)
end

-- The items of the reward window's quest, fixed and the one chosen, as Encode.items; read when the player
-- clicks Complete Quest, since the window may close before the turn-in's event; so is the NPC it was handed to.
local rewarded -- { quest, items, npc }

local function addReward(counts, kind, i)
	local _, _, n, _, _, id = GetQuestItemInfo(kind, i)
	local key = Encode.itemKey(GetQuestItemLink(kind, i)) or (id and tostring(id))
	if key then
		counts[key] = (counts[key] or 0) + (tonumber(n) or 1)
	end
end

local function chosen(choice)
	local counts = {}
	for i = 1, GetNumQuestRewards() do
		addReward(counts, "reward", i)
	end
	if choice and choice >= 1 and choice <= GetNumQuestChoices() then
		addReward(counts, "choice", choice)
	end
	rewarded = { quest = GetQuestID(), items = next(counts) and Encode.items(counts) or nil, npc = questNpc() }
end

if GetQuestReward and GetQuestID and GetQuestItemInfo and GetQuestItemLink then
	hooksecurefunc("GetQuestReward", function(choice)
		ns.safely("quest", chosen, choice)
	end)
end

ns.on("QUEST_ACCEPTED", "quest", function(a, b)
	-- Mainline passes the quest ID first; older clients pass the log index, then the ID.
	quest(b or a, "accept", nil, nil, nil, questNpc())
end)
-- ns.questAt: GetTime() of the last quest turned in, for money and XP from it (Levelling.lua).
ns.on("QUEST_TURNED_IN", "quest", function(id, xp, reward)
	ns.questAt = GetTime()
	local window = rewarded and rewarded.quest == id and rewarded or {}
	rewarded = nil
	quest(id, "done", xp, reward, window.items, window.npc or questNpc())
end)

-- Flights ----------------------------------------------------------------------------------------

local CURRENT = Enum and Enum.FlightPathState and Enum.FlightPathState.Current

-- Taxi node IDs by slot on the open flight map, and the node the player is at. Node names go
-- into the catalogue; without node IDs the names themselves are written.
local function taxiNodes()
	local bySlot, current = {}, nil
	local map = GetTaxiMapID and GetTaxiMapID()
	local nodes = map and C_TaxiMap and C_TaxiMap.GetAllTaxiNodes and C_TaxiMap.GetAllTaxiNodes(map) or {}
	local names = ns.db().catalogue.taxiNodes
	for _, node in ipairs(nodes) do
		if node.nodeID then
			if node.slotIndex then
				bySlot[node.slotIndex] = node.nodeID
			end
			if node.name then
				names[node.nodeID] = Encode.name(node.name)
			end
			if (CURRENT and node.state == CURRENT) or (node.slotIndex and TaxiNodeGetType(node.slotIndex) == "CURRENT") then
				current = node.nodeID
			end
		end
	end
	if not current then
		for slot = 1, NumTaxiNodes() do
			if TaxiNodeGetType(slot) == "CURRENT" then
				current = bySlot[slot] or Encode.name(TaxiNodeName(slot))
			end
		end
	end
	return bySlot, current
end

local function flight(slot)
	local me = ns.me()
	if not me then
		return
	end
	local bySlot, from = taxiNodes()
	local to = bySlot[slot] or Encode.name(TaxiNodeName(slot))
	local cost = TaxiNodeCost(slot) or 0
	ns.record("flight", { t = ns.now(), char = me.ref, from = from, to = to, cost = cost, map = C_Map.GetBestMapForUnit("player") })
	local total = me.flights or { n = 0, cost = 0 }
	me.flights = total
	total.n = total.n + 1
	total.cost = total.cost + cost
end

if TakeTaxiNode then
	hooksecurefunc("TakeTaxiNode", function(slot)
		ns.safely("flight", flight, slot)
	end)
end
