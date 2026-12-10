-- Gold Forever: the craft planner (ns.CraftPlanner). The recipes the character knows, quoted at the
-- latest prices (the same rules as the web app's Crafting view, "use what I have": Crafting.lua), and the
-- craft queue, for the hub's Home and Crafting pages, the crafting strip and the Buy tab's "Craft queue"
-- list. The floating "crafts to make" window at the auction house is gone (manual test run 001): the
-- Crafting page shows the same, and more. Not the shopping lists, which are Shopping.lua's.

local _, ns = ...
local L = ns.L

local Encode = ns.Encode
local itemList = Encode.parseItems

-- Columns by name from fields.<format>, so a row is read as the file declares it.
local function columns(format)
	return Encode.columns(ns.db().fields[format])
end

-- What the character holds: bags and bank, as last read.
local function stock()
	local me = ns.me()
	local held = itemList(me.bags and me.bags.items)
	for id, n in pairs(itemList(me.bank and me.bank.items)) do
		held[id] = (held[id] or 0) + n
	end
	return held
end

-- A recipe's catalogue row: its output nil for one that makes no item (an enchant on gear).
local function recipeRow(id, cols)
	local row = ns.db().catalogue.recipes[id]
	if not row then
		return nil
	end
	local values = { strsplit(",", row) }
	local min = tonumber(values[cols.min] or "") or 1
	local max = tonumber(values[cols.max] or "") or min
	return { id = id, output = tonumber(values[cols.output] or ""), yield = (min + max) / 2, reagents = Encode.parseReagents(values[cols.reagents]) }
end

-- A recipe that makes an item; nil for an enchant, which these quotes have nothing to sell for.
local function recipe(id, cols)
	local r = recipeRow(id, cols)
	return r and r.output and r or nil
end

-- Whether a recipe makes gear (a weapon or armor): its price is one for every quality and item level,
-- so its profit is not to be trusted (owner's answer, 2026-10-24: Tracker's Chitin Cuffs "sold for"
-- 1,425g at skill 4). Gear is marked, its profit greyed, and it is never "the best craft".
-- Anything worn counts, profession tools and gear too (class 19: Skinner's Cap at 6,760g, 39,665%).
local GEAR_CLASS = { [2] = true, [4] = true, [19] = true }
local function isGear(id)
	if C_Item and C_Item.IsEquippableItem and C_Item.IsEquippableItem(id) then
		return true
	end
	local _, _, class = ns.price.itemInfo(id)
	if not class and C_Item and C_Item.GetItemInfoInstant then
		class = select(6, C_Item.GetItemInfoInstant(id))
	end
	return GEAR_CLASS[class] == true
end
ns.isGear = isGear

-- Every known recipe that makes a profit, best first, each with its quote; gear left out.
local function profitable()
	local me = ns.me()
	if not me then
		return {}
	end
	local p, cols, held = ns.price, columns("recipe"), stock()
	local have = function(id)
		return held[id] or 0
	end
	local out = {}
	for _, prof in pairs(me.prof or {}) do
		for id in string.gmatch(prof.recipes or "", "%d+") do
			local r = recipe(tonumber(id), cols)
			if r then
				local q = ns.Crafting.quote(r, p, have, p.cut)
				if q.profit and q.profit > 0 and not isGear(r.output) then
					q.recipe = r
					local fromStock = math.huge
					for _, x in ipairs(r.reagents) do
						fromStock = math.min(fromStock, math.floor(have(x.id) / x.count))
					end
					q.fromStock = fromStock == math.huge and 0 or fromStock
					out[#out + 1] = q
				end
			end
		end
	end
	table.sort(out, function(a, b)
		return a.profit > b.profit
	end)
	return out
end

-- The craft queue (owner's answer, 2026-10-24): recipes and how many of each, kept in the settings;
-- the Shop lists the reagents still missing for all of it.
local function queue()
	local s = ns.settings("crafting")
	s.queue = s.queue or {}
	return s.queue
end
-- The auction panel's Buy tab, which shows the queue as a list, and the craft queue follow every change
-- (manual test run 001: a cleared queue's list stayed). `how` is "added", "crafted" or "cleared".
local function changed(how)
	ns.emit("queueChanged", how)
end
function ns.queueAdd(recipeId, n)
	local q = queue()
	for _, x in ipairs(q) do
		if x.recipe == recipeId then
			x.count = x.count + n
			changed("added")
			return
		end
	end
	q[#q + 1] = { recipe = recipeId, count = n }
	changed("added")
end
-- A queued recipe crafted: one fewer in the queue, and gone at none (manual test run 001: the window
-- stayed with everything in the bags). The cast's spell is the recipe's ID. The player's casts only, so
-- the client does not call it for every cast in a group.
ns.on("UNIT_SPELLCAST_SUCCEEDED", "craft queue", function(_, _, spell)
	if not spell then
		return
	end
	local q = queue()
	for i, x in ipairs(q) do
		if x.recipe == spell then
			x.count = x.count - 1
			if x.count <= 0 then
				table.remove(q, i)
			end
			changed("crafted")
			return
		end
	end
end, "player")

function ns.queueClear()
	local s = ns.settings("crafting")
	s.queue = {}
	changed("cleared")
end
function ns.queueList()
	return queue()
end
-- The queue's reagents in all: item ID -> units; a slot of choices as its cheapest choice, as quoted.
function ns.queueNeeds()
	local held = stock()
	local have = function(id)
		return held[id] or 0
	end
	-- An enchant's reagents too: it makes no item, but takes them (addon#109).
	return ns.Crafting.queueReagents(queue(), ns.catalogueRecipe, function(slot)
		return ns.Crafting.choice(slot, ns.price, have, ns.price.cut).id
	end)
end

-- A recipe from the catalogue (output, yield, reagents), for the craft queue.
function ns.recipeOf(id)
	return recipe(id, columns("recipe"))
end

-- A recipe from the catalogue, one that makes no item (an enchant) too, its output nil: for the profession
-- window, which shows every recipe's reagents (addon#109).
function ns.catalogueRecipe(id)
	return recipeRow(id, columns("recipe"))
end

-- For the hub's Home page: the best crafts now.
ns.profitableCrafts = profitable

-- For the hub's Crafting page: every known recipe that makes an item, each with its quote and name.
function ns.allCraftQuotes()
	local me = ns.me()
	if not me then
		return {}
	end
	local cols, held = columns("recipe"), stock()
	local have = function(id)
		return held[id] or 0
	end
	local out, seen = {}, {}
	for line, prof in pairs(me.prof or {}) do
		for id in string.gmatch(prof.recipes or "", "%d+") do
			id = tonumber(id)
			local r = not seen[id] and recipe(id, cols)
			seen[id] = true
			if r then
				local q = ns.Crafting.quote(r, ns.price, have, ns.price.cut)
				q.recipe = r
				q.prof = prof.name or string.format(L["Profession %s"], tostring(line)) -- for the page's profession filter
				q.gear = isGear(r.output)
				out[#out + 1] = q
			end
		end
	end
	return out
end

-- For the crafting strip: one recipe's quote from the catalogue, with what this character holds; nil
-- for a recipe the catalogue lacks or one that makes no item (an enchant). random: its result is random
-- or can fail, so it has no sale or profit.
function ns.quoteRecipe(id)
	if not ns.me() then
		return nil
	end
	local r = recipe(id, columns("recipe"))
	if not r then
		return nil
	end
	local held = stock()
	local q = ns.Crafting.quote(r, ns.price, function(x)
		return held[x] or 0
	end, ns.price.cut)
	q.recipe = r
	local _, _, class = ns.price.itemInfo(r.output)
	q.random = ns.Crafting.randomResult(class, ns.price.market(r.output))
	return q
end

-- The planner as one module; the names above stay, for the files that use them.
ns.CraftPlanner = {
	quoteRecipe = ns.quoteRecipe, allCraftQuotes = ns.allCraftQuotes, profitableCrafts = profitable, isGear = isGear, recipeOf = ns.recipeOf,
	queueAdd = ns.queueAdd, queueClear = ns.queueClear, queueList = ns.queueList, queueNeeds = ns.queueNeeds,
}
