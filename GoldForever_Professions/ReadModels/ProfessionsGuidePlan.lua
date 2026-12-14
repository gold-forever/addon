-- Gold Forever: Professions, a character's path to 300 worked out in the addon (design 018, decision 12): a Lua port
-- of the site's guidePlan.ts (guidePlan, newCharacter) and of the server's material pricing (MaterialPricing.kt,
-- listingDepths), and the plan written in the shape the companion writes (DataFormat.lua's professionPlan), so the
-- path strip, the bar's marks and the Path tab read it as they read the companion's.
-- Pure Lua with no game API.

local _, ns = ...

local Pricing, Planner = ns.ProfessionsPlanPricing, ns.ProfessionsPlanner
local F = ns.DataFormat.field
local round = Pricing.round

local Guide = {}
ns.ProfessionsGuidePlan = Guide

Guide.TARGET = 300 -- the skill a plan reaches
Guide.ROUTES = { "auction", "vendor" }
local APPRENTICE_CAP = 75
local FIRST_RECIPES_YELLOW = 40 -- a new character's recipes: none teaches or sells them, yellow by this skill

local EMPTY = {}

-- A new character's start: skill 1, apprentice trained, the recipes no one teaches or sells that it begins with.
function Guide.newCharacter(data, line)
	local known = {}
	for _, r in ipairs(data.recipes) do
		local ranks = data.ranks[r.id]
		if r.skillLine == line and r.source == "unknown" and not r.teachingItem and ranks and ranks.yellow <= FIRST_RECIPES_YELLOW then
			known[r.id] = true
		end
	end
	return { from = 1, known = known, cap = APPRENTICE_CAP }
end

local function soldOf(sale)
	local perWeek = (sale and sale.soldPerDay and sale.soldPerDay ~= 0) and sale.soldPerDay * Pricing.SOLD_DAYS or nil
	if not sale or perWeek == nil then
		return "none", perWeek
	end
	return (sale.toVendor or 0) > 1e-9 and "part" or "week", perWeek
end

local function backOn(costs, route)
	if not costs or costs.none == nil or costs[route] == nil then
		return 0
	end
	return round(costs.none - costs[route])
end

-- The profession's path from `start` ({ from, known (set), cap, stock }) to 300 on `data`'s market, each step chosen
-- by its cost after selling on `route` ("auction" or "vendor"), as the site's guidePlan. data: recipes (ordered),
-- ranks, items, materials, prices, rankServices[line], trainers[line] ({ npcId, map, x, y, side }), crowd, cut,
-- faction. pause: as the planner's.
function Guide.plan(data, line, start, route, pause)
	start = start or Guide.newCharacter(data, line)
	route = route or "auction"
	local own = {}
	for _, r in ipairs(data.recipes) do
		if r.skillLine == line then
			own[#own + 1] = r
		end
	end
	local prices, materials, cut = data.prices, data.materials, data.cut
	local pricer = Pricing.planPricer({ materials = materials, prices = prices, stock = start.stock or {}, cut = cut, credit = route, items = data.items,
		recipes = own, known = start.known })
	local function marketPrice(id)
		return prices[id] and prices[id].market or nil
	end
	local plan = Planner.planSkill({
		recipes = own, ranks = data.ranks, known = start.known, from = start.from, to = Guide.TARGET,
		craftCost = pricer.craftCost, spend = pricer.spend, materialCost = pricer.materialCost, craftCosts = pricer.craftCosts,
		saleOdds = pricer.saleOdds, unusedIntermediates = pricer.unusedIntermediates, unusedCredit = pricer.unusedCredit,
		rankTraining = Planner.ranksToTrain(start.cap, Guide.TARGET, (data.rankServices or EMPTY)[line] or EMPTY),
		marketPrice = marketPrice, crowd = data.crowd, faction = data.faction,
		toolPrice = Planner.toolPurchase(data.items, marketPrice), pause = pause,
	})
	local function takes(r)
		local out = {}
		for i, l in ipairs(Pricing.quoteRecipe(r, materials, prices, EMPTY, cut).lines) do
			out[i] = { itemId = l.itemId, count = l.needed }
		end
		return out
	end
	local steps, back, unpricedSteps, toBuy = {}, 0, 0, {}
	for i, s in ipairs(plan.steps) do
		local sold, perWeek = soldOf(s.sale)
		local step = {
			from = s.from, to = s.to, recipeId = s.recipe.id, itemId = s.recipe.outputItemId, crafts = s.crafts, buyCrafts = s.buyCrafts,
			reagents = takes(s.recipe), cost = (s.costs and s.costs.none ~= nil) and round(s.costs.none) or nil, back = backOn(s.costs, route),
			sold = sold, perWeek = perWeek, learn = s.learn,
			trainingCost = s.learn and s.recipe.trainingCost or nil, buy = s.buy, tool = s.tool, buyTools = s.buyTools,
			madeWith = s.madeWith,
		}
		steps[i] = step
		back = back + step.back
		unpricedSteps = unpricedSteps + (step.cost == nil and 1 or 0)
		if s.buy then
			toBuy[#toBuy + 1] = { recipeId = s.recipe.id, at = s.from, itemId = s.buy.itemId, price = s.buy.price, vendor = s.buy.vendor }
		end
	end
	local training = 0
	for _, t in ipairs(plan.rankTraining) do
		training = training + (t.cost or 0)
	end
	local trainers = {}
	for _, t in ipairs((data.trainers or EMPTY)[line] or EMPTY) do
		if not t.side or not data.faction or t.side == data.faction then
			trainers[#trainers + 1] = t
		end
	end
	return {
		route = route, from = start.from, to = #steps > 0 and steps[#steps].to or start.from, gaps = plan.gaps,
		cost = round(plan.costs and plan.costs.none or plan.cost), back = back, crafts = plan.crafts, training = training,
		unpriced = plan.unpriced, unpricedSteps = unpricedSteps, steps = steps, ranks = plan.rankTraining, recipesToBuy = toBuy,
		trainers = trainers,
	}
end

-- A purchase as the data file writes it: { itemId, price, vendor = true when a vendor sells it }.
local function purchase(p)
	return p and { [F.itemId] = p.itemId, [F.price] = round(p.price), [F.vendor] = p.vendor and true or nil } or nil
end

local function some(list)
	return #list > 0 and list or nil
end

-- A guide plan as the companion writes a route (DataFormat.lua's route): IDs, whole copper, a flag only when true.
function Guide.route(g)
	local steps = {}
	for i, s in ipairs(g.steps) do
		local reagents = {}
		for j, r in ipairs(s.reagents) do
			reagents[j] = { [F.itemId] = r.itemId, [F.count] = r.count }
		end
		local tools = {}
		for j, t in ipairs(s.buyTools or EMPTY) do
			tools[j] = purchase(t)
		end
		local made = {}
		for j, m in ipairs(s.madeWith or EMPTY) do
			made[j] = { [F.itemId] = m.itemId, [F.count] = m.count, [F.recipeId] = m.recipeId, [F.skillLine] = m.skillLine, [F.learn] = m.learn or nil,
				[F.on] = m.on }
		end
		steps[i] = {
			[F.from] = s.from, [F.to] = s.to, [F.recipeId] = s.recipeId, [F.itemId] = s.itemId, [F.crafts] = s.crafts, [F.buyCrafts] = s.buyCrafts,
			[F.reagents] = reagents, [F.cost] = s.cost, [F.back] = s.back, [F.sold] = s.sold, [F.perWeek] = s.perWeek and round(s.perWeek) or nil,
			[F.learn] = s.learn or nil, [F.trainingCost] = s.trainingCost, [F.buy] = purchase(s.buy), [F.tool] = s.tool or nil, [F.buyTools] = some(tools),
			[F.madeWith] = some(made),
		}
	end
	local ranks, toBuy, trainers = {}, {}, {}
	for i, r in ipairs(g.ranks) do
		ranks[i] = { [F.rank] = r.rank, [F.at] = r.at, [F.cost] = r.cost, [F.level] = r.level }
	end
	for i, b in ipairs(g.recipesToBuy) do
		toBuy[i] = { [F.recipeId] = b.recipeId, [F.at] = b.at, [F.itemId] = b.itemId, [F.price] = round(b.price), [F.vendor] = b.vendor and true or nil }
	end
	for i, t in ipairs(g.trainers) do
		trainers[i] = { [F.npcId] = t.npcId, [F.map] = t.map, [F.x] = t.x and t.x / 10 or nil, [F.y] = t.y and t.y / 10 or nil }
	end
	return {
		[F.to] = g.to, [F.cost] = g.cost, [F.back] = g.back, [F.crafts] = g.crafts, [F.training] = g.training,
		[F.unpricedSteps] = g.unpricedSteps > 0 and g.unpricedSteps or nil, [F.gaps] = some(g.gaps), [F.ranks] = some(ranks),
		[F.recipesToBuy] = some(toBuy), [F.trainers] = some(trainers), [F.steps] = steps,
	}
end

-- Material pricing (the server's MaterialPricing): every material at the cheapest of a vendor, the auction house
-- and the cheapest recipe making it, down the chain in MAX_CRAFT_DEPTH rounds, an item crafted only when strictly
-- cheaper; a recipe whose cooldown makes under SOLD_PER_DAY_CAP a day is not crafted for it.
local MAX_CRAFT_DEPTH = 8
local SOLD_PER_DAY_CAP = 10
local DAY_SECONDS = 86400

-- materials[id] = { cost, pricedBy ("vendor", "auction", "craft"), recipeId } for every reagent of `recipes` priced.
-- vendorBuy(id) and market(id) give a unit's price at a vendor and on the auction house, nil without one.
function Guide.materials(recipes, vendorBuy, market)
	local best = {}
	local function bought(id)
		local v = vendorBuy(id)
		local vendor = (v and v > 0) and { cost = v, pricedBy = "vendor" } or nil
		local m = market(id)
		local auction = m and { cost = m, pricedBy = "auction" } or nil
		if vendor and auction then
			return auction.cost < vendor.cost and auction or vendor
		end
		return vendor or auction
	end
	local function unit(id)
		return best[id] or bought(id)
	end
	local function crafted(recipe)
		if recipe.yield <= 0 or #recipe.reagents == 0 or recipe.random then
			return nil
		end
		local cd = recipe.cooldownSeconds
		if cd and cd > 0 and recipe.yield * DAY_SECONDS / cd < SOLD_PER_DAY_CAP then
			return nil
		end
		local sum = 0
		for _, g in ipairs(recipe.reagents) do
			local low
			for _, id in ipairs(Pricing.choicesOf(g)) do
				local u = unit(id)
				if u and (not low or u.cost < low) then
					low = u.cost
				end
			end
			if not low then
				return nil
			end
			sum = sum + low * g.count
		end
		return { cost = round(sum / recipe.yield), pricedBy = "craft", recipeId = recipe.id }
	end
	for _ = 1, MAX_CRAFT_DEPTH do
		local cheaper, any = {}, false
		for _, recipe in ipairs(recipes) do
			local output = recipe.outputItemId
			local c = output and crafted(recipe)
			if c then
				local current = cheaper[output] or unit(output)
				if not current or c.cost < current.cost then
					cheaper[output] = c
					any = true
				end
			end
		end
		if not any then
			break
		end
		for id, c in pairs(cheaper) do
			best[id] = c
		end
	end
	local out = {}
	for _, recipe in ipairs(recipes) do
		for _, g in ipairs(recipe.reagents) do
			for _, id in ipairs(Pricing.choicesOf(g)) do
				out[id] = out[id] or unit(id)
			end
		end
	end
	return out
end

local DEPTH_UNITS = 1000
local DEPTH_MARKET_TIMES = 3

-- A material bought on the auction house, its listings ({ unit, units, … } sorted by unit price) as a depth: at each
-- price, cheapest first, the units listed at it and below, cut at DEPTH_UNITS units or DEPTH_MARKET_TIMES its price.
function Guide.depth(material, listings)
	local ceiling = material.cost * DEPTH_MARKET_TIMES
	local prices, units = {}, {}
	local n = 0
	for i = 1, #listings, 2 do
		local unitPrice, qty = listings[i], listings[i + 1]
		if unitPrice > ceiling or (units[#units] or 0) >= DEPTH_UNITS then
			break
		end
		prices[#prices + 1] = unitPrice
		units[#units + 1] = (units[#units] or 0) + qty
		n = n + 1
	end
	if n == 0 then
		return nil
	end
	return { prices = prices, units = units, cut = n < #listings / 2 }
end
