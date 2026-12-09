-- Gold Forever: Professions, how the levelling planner prices a craft (design 018, decision 12): a Lua port of the
-- site's pricing.ts (quoteBuy, quoteRecipe) and skillPlan.ts (saleOdds, planPricer), held to the site's plans by
-- shared fixtures (tests/plannerfixture_test.lua). Its names and order of operations are the site's, so the two
-- give the same numbers; where the site writes null this writes nil.
--
-- Shapes, as the site's: a recipe { id, outputItemId, yield, reagents = { { itemId, count, options } }, source,
-- trainingCost, requiredSkill, teachingItem, cooldownSeconds, random, skillLine }; materials[id] = { cost, pricedBy,
-- recipeId, depth = { prices, units, cut } }; prices[id] = { market, soldPerDay, units }; items[id] = { vendorBuy,
-- vendorSell }. Pure Lua with no game API.

local _, ns = ...

local Pricing = {}
ns.ProfessionsPlanPricing = Pricing

local function round(x)
	return math.floor(x + 0.5)
end
Pricing.round = round

local EMPTY = {}

-- Buying `units` of `material` after `from` of them are bought already: off its listings cheapest first, any past
-- them at its unit price, or past a cut depth at no less than its last price. { cost, highest, beyond, rest }.
function Pricing.quoteBuy(material, units, from)
	from = from or 0
	local depth = material.depth
	local prices = depth and depth.prices or EMPTY
	local upTo = depth and depth.units or EMPTY
	local left, cost, highest = units, 0, nil
	for i = 1, #prices do
		if not (left > 0) then
			break
		end
		local take = math.min(left, math.max(0, upTo[i] - math.max(from, upTo[i - 1] or 0)))
		if take ~= 0 then
			cost = cost + take * prices[i]
			highest = prices[i]
			left = left - take
		end
	end
	if not depth or left == 0 then
		return { cost = cost + left * material.cost, highest = highest }
	end
	local cut = depth.cut == true
	local rest = cut and math.max(prices[#prices] or 0, material.cost) or material.cost
	return { cost = cost + left * rest, highest = highest, beyond = cut and "shown" or "listed", rest = rest }
end

local function choicesOf(reagent)
	return reagent.options or { reagent.itemId }
end
Pricing.choicesOf = choicesOf

-- Of `choices` the market prices, the one whose `units` cost least past what is `bought` already; the first listed
-- on a tie or when none is priced.
local function cheapestChoice(choices, units, materials, bought)
	local best, bestCost
	for _, id in ipairs(choices) do
		local material = materials[id]
		if material then
			local cost = Pricing.quoteBuy(material, units, bought[id] or 0).cost
			if not best or cost < bestCost then
				best, bestCost = id, cost
			end
		end
	end
	return best or choices[1]
end

local function stockOf(reagent, stock)
	local n = 0
	for _, id in ipairs(choicesOf(reagent)) do
		n = n + (stock[id] or 0)
	end
	return n
end

local function costOf(count, quote)
	if count == 0 then
		return 0
	end
	return quote and round(quote.cost) or nil
end

local function minKnown(a, b)
	if a == nil then
		return b
	end
	if b == nil then
		return a
	end
	return math.min(a, b)
end

-- A recipe's quote: { lines = { { itemId, options, needed, owned, toBuy, buy, unitOwnedValue } }, revenue (one craft's
-- output after the cut; nil without a price), cashCost (buying what stock does not cover; nil when unpriced) }.
function Pricing.quoteRecipe(recipe, materials, prices, stock, cut, bought)
	bought = bought or EMPTY
	local lines, cash = {}, 0
	for i, r in ipairs(recipe.reagents) do
		local itemId = cheapestChoice(choicesOf(r), r.count, materials, bought)
		local material = materials[itemId]
		local from = bought[itemId] or 0
		local price = prices[itemId]
		local unitSell = price and price.market * (1 - cut) or nil
		local owned = math.min(r.count, stockOf(r, stock))
		local toBuy = r.count - owned
		local buy = material and Pricing.quoteBuy(material, toBuy, from) or nil
		lines[i] = { itemId = itemId, options = r.options, needed = r.count, owned = owned, toBuy = toBuy, buy = buy,
			unitOwnedValue = minKnown(material and material.cost or nil, unitSell) }
		local c = costOf(toBuy, buy)
		cash = cash and c and cash + c or nil
	end
	local output = not (recipe.random or recipe.outputItemId == nil) and prices[recipe.outputItemId] or nil
	return { lines = lines, revenue = output and round(output.market * recipe.yield * (1 - cut)) or nil, cashCost = cash }
end

-- About how long a market takes to absorb what a plan makes before more of it would not sell.
Pricing.SOLD_DAYS = 7

-- How likely `made` more of an item sell on the AH: high up to SOLD_DAYS of supply, medium up to twice that, low
-- beyond or when none are seen selling.
function Pricing.saleOdds(made, stat)
	local soldPerDay = stat and stat.soldPerDay or nil
	local listed = stat and stat.units or 0
	local days = (soldPerDay and soldPerDay ~= 0) and (made + listed) / soldPerDay or nil
	local likelihood = (days == nil or days > 2 * Pricing.SOLD_DAYS) and "low" or days > Pricing.SOLD_DAYS and "medium" or "high"
	return { likelihood = likelihood, soldPerDay = soldPerDay, made = made, listed = listed, days = days }
end

-- The item a craft keeps for later steps or sells: none for a random result or an enchant.
function Pricing.keptItem(recipe)
	if recipe.random then
		return nil
	end
	return recipe.outputItemId
end
local keptItem = Pricing.keptItem

-- Takes `need` units of `ids`, in their order, out of `from`; what it took of each, as { { id, n } }.
local function take(from, ids, need)
	local out = {}
	for _, id in ipairs(ids) do
		local n = math.min(need, from[id] or 0)
		need = need - n
		if n > 0 then
			out[#out + 1] = { id, n }
		end
	end
	return out
end

local function copy(t)
	local out = {}
	for k, v in pairs(t or EMPTY) do
		out[k] = v
	end
	return out
end

local function taken(list)
	local n = 0
	for _, x in ipairs(list) do
		n = n + x[2]
	end
	return n
end

-- Prices a plan's crafts as it is built (skillPlan.ts planPricer). p: materials, prices, stock, cut, credit ("none",
-- "auction" or "vendor"), items, recipes, known (set), disenchant(itemId). Its functions are the planner's
-- craftCost, materialCost, craftCosts, unusedIntermediates, unusedCredit, saleOdds and spend.
function Pricing.planPricer(p)
	local materials, prices, cut, credit, items = p.materials, p.prices, p.cut, p.credit, p.items
	local known = p.known or EMPTY
	local disenchant = p.disenchant or function()
		return nil
	end
	local left, held, kept = copy(p.stock), copy(p.stock), {}
	local function heldValue(id)
		local market = prices[id] and prices[id].market
		if market and market ~= 0 then
			return market * (1 - cut)
		end
		return items[id] and items[id].vendorSell or 0
	end
	local bought = {}
	local intermediates = {}
	for _, r in ipairs(p.recipes or EMPTY) do
		if known[r.id] or r.source == "trainer" or r.teachingItem then
			for _, g in ipairs(r.reagents) do
				for _, id in ipairs(choicesOf(g)) do
					intermediates[id] = true
				end
			end
		end
	end
	local sold, made = {}, {}

	local function quote(recipe, crafts)
		local reagents = {}
		for i, r in ipairs(recipe.reagents) do
			reagents[i] = { itemId = r.itemId, options = r.options, count = r.count * crafts }
		end
		return Pricing.quoteRecipe({ reagents = reagents, outputItemId = recipe.outputItemId, yield = recipe.yield, random = recipe.random },
			materials, prices, left, cut, bought)
	end

	local function isIntermediate(recipe)
		local output = keptItem(recipe)
		return output ~= nil and intermediates[output] == true
	end

	local function baseOdds(recipe, crafts)
		local output = keptItem(recipe)
		if output == nil or isIntermediate(recipe) then
			return nil
		end
		return Pricing.saleOdds((made[output] or 0) + crafts * recipe.yield, prices[output])
	end

	-- Of `units` more of `itemId`, those the market still takes: none of a low-likelihood item.
	local function takenOf(itemId, units)
		local sale = Pricing.saleOdds((made[itemId] or 0) + units, prices[itemId])
		if not sale.soldPerDay or sale.soldPerDay == 0 or sale.likelihood == "low" then
			return 0
		end
		return math.min(units, math.max(0, Pricing.SOLD_DAYS * sale.soldPerDay - (sold[itemId] or 0)))
	end

	local function sellable(recipe, crafts)
		local output = keptItem(recipe)
		if output ~= nil and baseOdds(recipe, crafts) then
			return takenOf(output, crafts * recipe.yield)
		end
		return 0
	end

	local function odds(recipe, crafts)
		local sale = baseOdds(recipe, crafts)
		if not sale then
			return nil
		end
		sale.toVendor = crafts * recipe.yield - sellable(recipe, crafts)
		return sale
	end

	local function madeValues(recipe, crafts, marketRevenue)
		local output = recipe.outputItemId
		if output == nil then
			return { none = 0, auction = 0, vendor = 0 }
		end
		local units = crafts * recipe.yield
		if isIntermediate(recipe) then
			local saved = units * (materials[output] and materials[output].cost or 0)
			return { none = saved, auction = saved, vendor = saved }
		end
		local unitMarket = marketRevenue == nil and 0 or marketRevenue / recipe.yield
		local vendor = items[output] and items[output].vendorSell or 0
		local onAh = sellable(recipe, crafts)
		return { none = 0, auction = onAh * unitMarket + (units - onAh) * vendor, vendor = units * math.max(vendor, disenchant(output) or 0) }
	end

	local function unusedIntermediates(recipe, units)
		local id = keptItem(recipe)
		if id == nil or not isIntermediate(recipe) or units <= 0 then
			return nil
		end
		local saved = units * (materials[id] and materials[id].cost or 0)
		local vendor = items[id] and items[id].vendorSell or 0
		local onAh = takenOf(id, units)
		local auction = onAh * (prices[id] and prices[id].market or 0) * (1 - cut) + (units - onAh) * vendor
		return { none = saved, auction = saved - auction, vendor = saved - units * math.max(vendor, disenchant(id) or 0) }
	end

	-- What the units a quote takes from stock are worth: what the plan kept first, then what is held.
	local function ownedValue(recipe, lines)
		local value = 0
		for i, line in ipairs(lines) do
			local ids = choicesOf(recipe.reagents[i])
			local fromKept = taken(take(kept, ids, line.owned))
			if fromKept > 0 and line.unitOwnedValue == nil then
				return nil
			end
			value = value + fromKept * (line.unitOwnedValue or 0)
			for _, x in ipairs(take(held, ids, line.owned - fromKept)) do
				value = value + x[2] * heldValue(x[1])
			end
		end
		return round(value)
	end

	local function materialCost(recipe, crafts)
		local q = quote(recipe, crafts)
		local owned = ownedValue(recipe, q.lines)
		if q.cashCost == nil or owned == nil then
			return nil
		end
		return (q.cashCost + owned) / crafts
	end

	local function craftCosts(recipe, crafts)
		local q = quote(recipe, crafts)
		local owned = ownedValue(recipe, q.lines)
		if q.cashCost == nil or owned == nil then
			return nil
		end
		local cost = q.cashCost + owned
		local m = madeValues(recipe, crafts, q.revenue)
		return { none = (cost - m.none) / crafts, auction = (cost - m.auction) / crafts, vendor = (cost - m.vendor) / crafts }
	end

	local function spend(recipe, crafts)
		for _, line in ipairs(quote(recipe, crafts).lines) do
			bought[line.itemId] = (bought[line.itemId] or 0) + line.toBuy
		end
		local output = keptItem(recipe)
		if output ~= nil then
			sold[output] = (sold[output] or 0) + sellable(recipe, crafts)
			if baseOdds(recipe, crafts) then
				made[output] = (made[output] or 0) + crafts * recipe.yield
			end
		end
		for _, reagent in ipairs(recipe.reagents) do
			local ids = choicesOf(reagent)
			local need = reagent.count * crafts
			local fromKept = take(kept, ids, need)
			local fromHeld = take(held, ids, need - taken(fromKept))
			for _, pair in ipairs({ { kept, fromKept }, { held, fromHeld } }) do
				for _, x in ipairs(pair[2]) do
					pair[1][x[1]] = (pair[1][x[1]] or 0) - x[2]
					left[x[1]] = (left[x[1]] or 0) - x[2]
				end
			end
		end
		if output ~= nil then
			kept[output] = (kept[output] or 0) + crafts * recipe.yield
			left[output] = (left[output] or 0) + crafts * recipe.yield
		end
	end

	return {
		materialCost = materialCost,
		craftCosts = craftCosts,
		unusedIntermediates = unusedIntermediates,
		unusedCredit = function(recipe, units)
			local c = unusedIntermediates(recipe, units)
			return c and c[credit] or nil
		end,
		saleOdds = odds,
		craftCost = function(recipe, crafts)
			local c = craftCosts(recipe, crafts)
			return c and c[credit] or nil
		end,
		spend = spend,
	}
end
