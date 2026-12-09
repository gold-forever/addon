-- Gold Forever: Professions, the levelling planner (design 018, decision 12): a Lua port of the site's skillPlan.ts
-- (planSkill and what it rests on), held to the site's plans by shared fixtures (tests/plannerfixture_test.lua).
-- Its names, rules and order of operations are the site's, so the two choose the same steps; where the site
-- writes null this writes nil. The design behind each rule: gold-forever's design 016, decisions 20–23.
-- Pure Lua with no game API; `pause`, when given, is called once a skill point so a caller can spread the work
-- over frames (a coroutine's yield).

local _, ns = ...

local Pricing = ns.ProfessionsPlanPricing
local Planner = {}
ns.ProfessionsPlanner = Planner

local EMPTY = {}
local HUGE = 9007199254740991 -- the site's Number.MAX_SAFE_INTEGER: an unpriced option's cost, last

-- The chance one craft gives a skill point at `skill`: orange 1, yellow and green falling to grey, grey 0.
function Planner.skillUpChance(ranks, skill)
	if skill < ranks.orange or skill >= ranks.grey then
		return 0
	end
	if skill < ranks.yellow then
		return 1
	end
	return (ranks.grey - skill) / (ranks.grey - ranks.yellow)
end

local function colourAt(ranks, skill)
	if skill < ranks.orange or skill >= ranks.grey then
		return nil
	end
	if skill < ranks.yellow then
		return "orange"
	end
	return skill < ranks.green and "yellow" or "green"
end

-- The crowd's counts per skill ({ skill, crafts, rises }) summed per colour; below orange or at grey left out.
function Planner.crowdByColour(ranks, counts)
	local by = {}
	for _, c in ipairs(counts) do
		local colour = colourAt(ranks, c.skill)
		if colour then
			local sum = by[colour] or { crafts = 0, rises = 0 }
			by[colour] = { crafts = sum.crafts + c.crafts, rises = sum.rises + c.rises }
		end
	end
	return by
end

Planner.CROWD_MIN_CRAFTS = 50
Planner.FORMULA_WEIGHT_CRAFTS = 50

-- One craft's chance at a colour, the crowd's odds blended in from CROWD_MIN_CRAFTS crafts (yellow and green only).
function Planner.blendChance(formula, colour, crowd)
	if formula <= 0 or colour == nil or colour == "orange" or not crowd or crowd.crafts < Planner.CROWD_MIN_CRAFTS then
		return formula, false
	end
	return (crowd.rises + Planner.FORMULA_WEIGHT_CRAFTS * formula) / (crowd.crafts + Planner.FORMULA_WEIGHT_CRAFTS), true
end

-- The skill a recipe can first be learned at: the trainer's, else its pattern's, else its orange, else 10 under
-- yellow (Forever's client gives orange as 1 for most recipes).
function Planner.learnSkill(recipe, ranks)
	local known = recipe.requiredSkill
	if known == nil and recipe.teachingItem then
		known = recipe.teachingItem.requiredSkill
	end
	if known ~= nil then
		return known
	end
	return ranks.orange > 1 and ranks.orange or math.max(1, ranks.yellow - 10)
end

Planner.BUY_CONFIDENCE = 0.85

-- The crafts that give one point at each of `chances` at least `confidence` of the time: each point takes a
-- geometric number of crafts, and their sum is found exactly; `skillUps` points a success need that many times fewer.
function Planner.craftsToBuy(chances, skillUps, confidence)
	skillUps = skillUps or 1
	confidence = confidence or Planner.BUY_CONFIDENCE
	local certain, unsure = 0, {}
	for _, q in ipairs(chances) do
		if q >= 1 then
			certain = certain + 1
		else
			unsure[#unsure + 1] = q
		end
	end
	local mean, var = 0, 0
	for _, q in ipairs(unsure) do
		mean = mean + 1 / q
	end
	for _, q in ipairs(unsure) do
		var = var + (1 - q) / (q * q)
	end
	local size = math.ceil(mean + 10 * math.sqrt(var)) + 2
	-- dist[n + 1]: the chance the unsure points take exactly n crafts, built one point at a time.
	local dist = { 1 }
	for n = 2, size do
		dist[n] = 0
	end
	for _, q in ipairs(unsure) do
		local nextDist = { 0 }
		for n = 2, size do
			nextDist[n] = q * dist[n - 1] + (1 - q) * nextDist[n - 1]
		end
		dist = nextDist
	end
	local crafts, below = 0, dist[1]
	while below < confidence - 1e-12 and crafts < size - 1 do
		crafts = crafts + 1
		below = below + dist[crafts + 1]
	end
	return math.ceil((certain + crafts) / skillUps)
end

Planner.CRAFT_COST_COPPER = 100 -- a craft's time, in ranking only (decision 21)
Planner.UP_FRONT_CAP = 3 -- no option over this times the lowest up-front gold a point (decision 23)
local TOOL_DEPTH = 3

-- Where to buy a tool: the lower of a vendor's price and the AH's, a vendor on a tie; nil with neither.
function Planner.toolPurchase(items, marketPrice)
	return function(itemId)
		local vendor = items[itemId] and items[itemId].vendorBuy
		local market = marketPrice(itemId)
		if market == 0 then
			market = nil
		end
		if vendor == nil then
			return market and { itemId = itemId, price = market } or nil
		end
		if market ~= nil and market < vendor then
			return { itemId = itemId, price = market }
		end
		return { itemId = itemId, price = vendor, vendor = true }
	end
end

-- Where a recipe's pattern can be bought by a character of `faction`, at min(vendor, market); nil with neither. A
-- vendor recorded on the other side sells it none; the auction house does, to either.
local function purchaseOf(recipe, marketPrice, faction)
	local t = recipe.teachingItem
	if not t then
		return nil
	end
	local side = t.vendor and t.vendor.side
	local vendorPrice = t.vendorPrice
	if side and faction and side ~= faction then
		vendorPrice = nil
	end
	local market = marketPrice(t.itemId)
	if market == 0 then
		market = nil
	end
	if vendorPrice == nil then
		return market and { itemId = t.itemId, price = market } or nil
	end
	if market ~= nil and market < vendorPrice then
		return { itemId = t.itemId, price = market }
	end
	return { itemId = t.itemId, price = vendorPrice, vendor = t.vendor or nil }
end

-- Each rank's cap, and Classic's fixed fee and level where Forever's is not recorded.
Planner.RANKS = {
	{ name = "Apprentice", cap = 75 },
	{ name = "Journeyman", cap = 150, classic = { cost = 500, level = 10 } },
	{ name = "Expert", cap = 225, classic = { cost = 5000, level = 20 } },
	{ name = "Artisan", cap = 300, classic = { cost = 50000, level = 35 } },
}

-- The ranks a character capped at `cap` trains to reach `target`: { rank, at, cost, level, classic }. services: the
-- profession's trainer services teaching a rank, { rank = "journeyman", cost, level }; the cheapest recorded wins
-- over Classic's.
function Planner.ranksToTrain(cap, target, services)
	local out = {}
	for i, rank in ipairs(Planner.RANKS) do
		local before = Planner.RANKS[i - 1]
		local at = math.max(cap, before and before.cap or 0)
		if not (rank.cap <= cap or at >= target) then
			local low
			for _, s in ipairs(services) do
				if s.rank == string.lower(rank.name) and s.cost ~= nil and not (low and low.cost <= s.cost) then
					low = s
				end
			end
			if not low and rank.classic then
				out[#out + 1] = { rank = rank.name, at = at, cost = rank.classic.cost, level = rank.classic.level, classic = true }
			else
				local level = low and low.level
				out[#out + 1] = { rank = rank.name, at = at, cost = low and low.cost or nil, level = (level and level ~= 0) and level or nil }
			end
		end
	end
	return out
end

local function plus(a, b)
	if a == nil or b == nil then
		return nil
	end
	return a + b
end

local function addCosts(a, b)
	return { none = plus(a.none, b.none), auction = plus(a.auction, b.auction), vendor = plus(a.vendor, b.vendor) }
end

local function withVendored(sale, before)
	if sale.toVendor == nil then
		return sale
	end
	local out = {}
	for k, v in pairs(sale) do
		out[k] = v
	end
	out.toVendor = (before and before.toVendor or 0) + sale.toVendor
	return out
end

local function contains(list, x)
	for _, v in ipairs(list) do
		if v == x then
			return true
		end
	end
	return false
end

-- Each step's intermediates no later step uses, charged back: while the route was chosen they were credited at
-- what they save buying, but nothing buys them back.
local function chargeUnused(steps, byBasis, chosen)
	if not byBasis and not chosen then
		return
	end
	for i, s in ipairs(steps) do
		local output = Pricing.keptItem(s.recipe)
		if output ~= nil then
			local used = 0
			for j = i + 1, #steps do
				local later = steps[j]
				for _, g in ipairs(later.recipe.reagents) do
					if contains(g.options or { g.itemId }, output) then
						used = used + g.count * later.crafts
					end
				end
			end
			local unused = s.crafts * s.recipe.yield - used
			if unused > 1e-9 then
				local extra = byBasis and byBasis(s.recipe, unused)
				if extra and s.costs then
					s.costs = addCosts(s.costs, extra)
				end
				local charge = chosen and chosen(s.recipe, unused)
				if charge ~= nil and s.cost ~= nil then
					s.cost = s.cost + charge
				end
			end
		end
	end
end

local function setOf(list)
	local out = {}
	for k, v in pairs(list or EMPTY) do
		out[k] = v
	end
	return out
end

local function count(set)
	local n = 0
	for _ in pairs(set) do
		n = n + 1
	end
	return n
end

-- The way from skill `from` to `to`, point by point (skillPlan.ts planSkill): at each point, of the known recipes and
-- those learnable by then, the one with the lowest expected cost per point (a craft's net cost, never below nothing,
-- plus CRAFT_COST_COPPER for its time, over its chance; a fee or a pattern's price shared over the points it can still
-- give), or on the "fewest" route the fewest crafts a point. Among crafts free after selling, or costing the same, the
-- lowest up front wins; none may need over UP_FRONT_CAP times the lowest up front. A recipe needing a tool the plan
-- does not hold carries the cheapest way to have one, made in a step of its own or bought. Consecutive points on one
-- recipe become one step.
--
-- input: recipes (ordered), ranks[id], known (set), from, to, craftCost, spend, materialCost, craftCosts, saleOdds,
-- unusedIntermediates, unusedCredit, rankTraining, route ("cheapest" | "fewest"), marketPrice(id), crowd[id] (counts),
-- faction ("horde" | "alliance"), cooldowns, toolPrice(id), pause.
-- Returns { steps = { { recipe, from, to, crafts, buyCrafts, cost, learn, buy, crowd, costs, sale, tool, buyTools } },
-- rankTraining, cost, crafts, gaps = { { from, to } }, unpriced, costs }.
function Planner.planSkill(input)
	local recipes, ranks, from, to = input.recipes, input.ranks, input.from, input.to
	local craftCost, spend, materialCost, craftCosts = input.craftCost, input.spend, input.materialCost, input.craftCosts
	local rankTraining = input.rankTraining or {}
	local route = input.route or "cheapest"
	local marketPrice = input.marketPrice or function()
		return nil
	end
	local crowd = input.crowd or EMPTY
	local faction = input.faction
	local toolPrice = input.toolPrice or function()
		return nil
	end
	local pause = input.pause
	local learned = setOf(input.known)

	local colourCounts = {}
	local function chanceOf(recipe, r, skill)
		local counts = colourCounts[recipe.id]
		if not counts then
			counts = Planner.crowdByColour(r, crowd[recipe.id] or EMPTY)
			colourCounts[recipe.id] = counts
		end
		local colour = colourAt(r, skill)
		return Planner.blendChance(Planner.skillUpChance(r, skill), colour, colour and counts[colour] or nil)
	end

	local function better(a, b)
		if (a.cost == nil) ~= (b.cost == nil) then
			return b.cost == nil
		end
		if route == "fewest" and a.crafts ~= b.crafts then
			return a.crafts < b.crafts
		end
		return a.perPoint < b.perPoint or (a.perPoint == b.perPoint and a.crafts < b.crafts)
	end
	local function withinUpFrontCap(options)
		if route ~= "cheapest" or not materialCost then
			return options
		end
		local lowest = math.huge
		for _, o in ipairs(options) do
			lowest = math.min(lowest, o.upFront())
		end
		local out = {}
		for _, o in ipairs(options) do
			if o.upFront() <= Planner.UP_FRONT_CAP * lowest then
				out[#out + 1] = o
			end
		end
		return out
	end
	local function cheapestUpFront(best, options)
		if route ~= "cheapest" or not materialCost or best.cost == nil then
			return best
		end
		local pick = best
		for _, o in ipairs(options) do
			local tied
			if best.free then
				tied = o.free
			else
				tied = o.cost ~= nil and o.net == best.net
			end
			if tied and o.upFront() < pick.upFront() then
				pick = o
			end
		end
		return pick
	end

	local points = {} -- one a skill point; false where nothing gives one
	local usable = recipes
	if not input.cooldowns then
		usable = {}
		for _, r in ipairs(recipes) do
			if not r.cooldownSeconds or r.cooldownSeconds == 0 then
				usable[#usable + 1] = r
			end
		end
	end
	local held = {}
	local function heldAny(tool)
		for _, id in ipairs(tool) do
			if held[id] then
				return true
			end
		end
		return false
	end
	local function missingTools(r)
		local out = {}
		for _, tool in ipairs(r.tools or EMPTY) do
			if not heldAny(tool) then
				out[#out + 1] = tool
			end
		end
		return out
	end
	local function learning(recipe, r, skill)
		if learned[recipe.id] then
			return { learn = false, cost = 0 }
		end
		if Planner.learnSkill(recipe, r) > skill then
			return nil
		end
		local trainable = recipe.source == "trainer"
		local purchase = purchaseOf(recipe, marketPrice, faction)
		if not trainable and not purchase then
			return nil
		end
		if purchase and (not trainable or purchase.price < (recipe.trainingCost or 0)) then
			return { learn = false, buy = purchase, cost = purchase.price }
		end
		return { learn = true, cost = recipe.trainingCost or 0 }
	end
	local toolWay
	toolWay = function(tool, skill, depth)
		local best
		local function offer(way)
			if not best or way.cost < best.cost then
				best = way
			end
		end
		for _, id in ipairs(tool) do
			local bought = toolPrice(id)
			if bought then
				offer({ cost = bought.price, actions = { { purchase = bought } } })
			end
		end
		if depth >= TOOL_DEPTH then
			return best
		end
		for _, recipe in ipairs(recipes) do
			local r = ranks[recipe.id]
			if not recipe.random and recipe.outputItemId ~= nil and contains(tool, recipe.outputItemId) and r then
				local learn = learning(recipe, r, skill)
				local costs = craftCosts and craftCosts(recipe, 1)
				local craft
				if costs and costs.none ~= nil then
					craft = costs.none
				else
					craft = craftCost(recipe, 1)
				end
				if learn and craft ~= nil then
					local ways, missing = {}, false
					for _, t in ipairs(r.tools or EMPTY) do
						if not heldAny(t) then
							local w = toolWay(t, skill, depth + 1)
							if not w then
								missing = true
							end
							ways[#ways + 1] = w or false
						end
					end
					if not missing then
						local cost, actions = craft + learn.cost, {}
						for _, w in ipairs(ways) do
							cost = cost + w.cost
							for _, a in ipairs(w.actions) do
								actions[#actions + 1] = a
							end
						end
						actions[#actions + 1] = { craft = recipe, cost = craft, learn = learn.learn, buy = learn.buy }
						offer({ cost = cost, actions = actions })
					end
				end
			end
		end
		return best
	end

	local toolSteps = {} -- skill -> { step, … }: tools made off a point, each before the skill it was made at
	local toolBuys = {} -- { at, purchase }
	local function haveTools(actions, skill)
		for _, action in ipairs(actions) do
			if action.purchase then
				if not held[action.purchase.itemId] then
					held[action.purchase.itemId] = true
					toolBuys[#toolBuys + 1] = { at = skill, purchase = action.purchase }
				end
			else
				local recipe, cost = action.craft, action.cost
				if not held[recipe.outputItemId] then
					held[recipe.outputItemId] = true
					learned[recipe.id] = true
					if spend then
						spend(recipe, 1)
					end
					local costs = craftCosts and { none = cost, auction = cost, vendor = cost } or nil
					local sure = skill < to and Planner.skillUpChance(ranks[recipe.id], skill) >= 1
					if sure then
						points[#points + 1] = { recipe = recipe, chance = 1, crowd = false, crafts = 1, cost = cost, learn = action.learn, buy = action.buy, costs = costs, tool = true }
						skill = skill + 1
					else
						local list = toolSteps[skill] or {}
						list[#list + 1] = { recipe = recipe, from = skill, to = skill, crafts = 1, buyCrafts = 1, cost = cost, learn = action.learn, buy = action.buy, costs = costs, tool = true }
						toolSteps[skill] = list
					end
				end
			end
		end
		return skill
	end

	local effort = route == "cheapest" and Planner.CRAFT_COST_COPPER or 0
	local skill = from
	while skill < to do
		if pause then
			pause()
		end
		local options = {}
		local ways = {}
		for _, recipe in ipairs(usable) do
			local r = ranks[recipe.id]
			if r then
				local chance, byCrowd = chanceOf(recipe, r, skill)
				local learn = chance > 0 and learning(recipe, r, skill)
				if learn then
					local tools, missing, toolCost = {}, false, 0
					for _, tool in ipairs(missingTools(r)) do
						local key = table.concat(tool, ",")
						if ways[key] == nil then
							ways[key] = toolWay(tool, skill, 0) or false
						end
						local w = ways[key]
						if not w then
							missing = true
						else
							tools[#tools + 1] = w
							toolCost = toolCost + w.cost
						end
					end
					if not missing then
						local crafts = 1 / (chance * r.skillUps)
						local perCraft = craftCost(recipe, crafts)
						local training = (learn.cost + toolCost) / math.max(1, r.grey - skill)
						local net = perCraft == nil and HUGE or math.max(0, perCraft) * crafts + training
						local perPoint = perCraft == nil and HUGE or net + effort * crafts
						local upFrontValue
						local function upFront()
							if upFrontValue == nil then
								local materials = materialCost and materialCost(recipe, crafts) or nil
								upFrontValue = materials == nil and HUGE or (materials + effort) * crafts + training
							end
							return upFrontValue
						end
						local option = { recipe = recipe, chance = chance, crowd = byCrowd, perPoint = perPoint, net = net, free = perCraft ~= nil and perCraft <= 0,
							upFront = upFront, crafts = crafts, cost = perCraft and perCraft * crafts or nil, learn = learn.learn, buy = learn.buy }
						if #tools > 0 then
							local actions = {}
							for _, w in ipairs(tools) do
								for _, a in ipairs(w.actions) do
									actions[#actions + 1] = a
								end
							end
							option.tools = actions
						end
						options[#options + 1] = option
					end
				end
			end
		end
		local allowed = withinUpFrontCap(options)
		local best
		for _, o in ipairs(allowed) do
			if not best or better(o, best) then
				best = o
			end
		end
		if best then
			best = cheapestUpFront(best, allowed)
		end
		local moved = false
		if best and best.tools then
			-- Only on progress: a plan that held nothing new would choose the same again, for ever.
			local had = count(held)
			local after = haveTools(best.tools, skill)
			if count(held) > had then
				skill = after
				moved = true
			end
		end
		if not moved then
			if best and craftCosts then
				local each = craftCosts(best.recipe, best.crafts)
				local function times(c)
					return c ~= nil and c * best.crafts or nil
				end
				best.costs = { none = times(each and each.none), auction = times(each and each.auction), vendor = times(each and each.vendor) }
			end
			local sale = best and input.saleOdds and input.saleOdds(best.recipe, best.crafts)
			if best and sale then
				best.sale = sale
			end
			points[#points + 1] = best or false
			if best and (best.learn or best.buy) then
				learned[best.recipe.id] = true
			end
			if best and spend then
				spend(best.recipe, best.crafts)
			end
			local made = best and Pricing.keptItem(best.recipe)
			if made then
				held[made] = true
			end
			skill = skill + 1
		end
	end

	local steps, gaps, chances = {}, {}, {}
	local rankAt = {}
	for _, t in ipairs(rankTraining) do
		rankAt[t.at] = true
	end
	local function addStep(step, chance)
		local due
		for i, b in ipairs(toolBuys) do
			if b.at > step.from then
				due = i
				break
			end
		end
		local n = due and due - 1 or #toolBuys
		if n > 0 then
			step.buyTools = {}
			for i = 1, n do
				step.buyTools[i] = table.remove(toolBuys, 1).purchase
			end
		end
		steps[#steps + 1] = step
		chances[step] = chance
	end
	for i, p in ipairs(points) do
		local at = from + i - 1
		for _, step in ipairs(toolSteps[at] or EMPTY) do
			addStep(step, { 1 })
		end
		if not p then
			local gap = gaps[#gaps]
			if gap and gap.to == at then
				gap.to = at + 1
			else
				gaps[#gaps + 1] = { from = at, to = at + 1 }
			end
		else
			local last = steps[#steps]
			if last and last.recipe.id == p.recipe.id and last.to == at and not rankAt[at] and not last.tool and not p.tool then
				last.to = at + 1
				last.crafts = last.crafts + p.crafts
				last.cost = plus(last.cost, p.cost)
				local c = chances[last]
				c[#c + 1] = p.chance
				if p.crowd then
					last.crowd = true
				end
				if last.costs and p.costs then
					last.costs = addCosts(last.costs, p.costs)
				end
				if p.sale then
					last.sale = withVendored(p.sale, last.sale)
				end
			else
				addStep({ recipe = p.recipe, from = at, to = at + 1, crafts = p.crafts, buyCrafts = 0, cost = p.cost, learn = p.learn, buy = p.buy,
					crowd = p.crowd or nil, costs = p.costs, sale = p.sale, tool = p.tool }, { p.chance })
			end
		end
	end
	for _, step in ipairs(toolSteps[from + #points] or EMPTY) do
		addStep(step, { 1 })
	end
	local last = steps[#steps]
	if last and #toolBuys > 0 then
		last.buyTools = last.buyTools or {}
		for _, b in ipairs(toolBuys) do
			last.buyTools[#last.buyTools + 1] = b.purchase
		end
	end
	chargeUnused(steps, input.unusedIntermediates, input.unusedCredit)
	for _, s in ipairs(steps) do
		s.crafts = math.ceil(s.crafts - 1e-9)
		s.buyCrafts = math.max(s.crafts, Planner.craftsToBuy(chances[s], ranks[s.recipe.id].skillUps))
	end
	local training = 0
	for _, s in ipairs(steps) do
		training = training + (s.buy and s.buy.price or (s.learn and (s.recipe.trainingCost or 0) or 0))
		for _, b in ipairs(s.buyTools or EMPTY) do
			training = training + b.price
		end
	end
	local unpriced = false
	for _, t in ipairs(rankTraining) do
		training = training + (t.cost or 0)
		unpriced = unpriced or t.cost == nil
	end
	local function total(basis)
		local sum = 0
		for _, s in ipairs(steps) do
			sum = sum + (s.costs and s.costs[basis] or 0)
		end
		return sum + training
	end
	local cost, crafts = 0, 0
	for _, s in ipairs(steps) do
		cost = cost + (s.cost or 0)
		crafts = crafts + s.crafts
		unpriced = unpriced or s.cost == nil
	end
	return {
		steps = steps,
		rankTraining = rankTraining,
		costs = craftCosts and { none = total("none"), auction = total("auction"), vendor = total("vendor") } or nil,
		cost = cost + training,
		crafts = crafts,
		gaps = gaps,
		unpriced = unpriced,
	}
end
