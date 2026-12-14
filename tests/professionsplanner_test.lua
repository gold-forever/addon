-- Gold Forever: Professions' own levelling planner (design 018, decisions 12–13; gf#436): what the shared fixture
-- (plannerfixture_test.lua) does not reach. The site's tool cases (skillPlan.tools.test.ts) and crafts to buy
-- (skillPlan.test.ts), ported with their numbers; the server's material pricing and listing depth; the shipped
-- catalogue read and a character's plan worked out on a price source, in the shape the path strip reads.

local ns = {}
assert(load(SOURCES["DataFormat.lua"], "@DataFormat.lua"))("GoldForever", ns)
for _, file in ipairs({ "ProfessionsPath.lua", "ProfessionsPlanPricing.lua", "ProfessionsPlanner.lua", "ProfessionsGuidePlan.lua", "ProfessionsOwnPlan.lua" }) do
	assert(load(SOURCES[file], "@" .. file))("GoldForever_Professions", ns)
end
local Planner, Guide, Own, Path = ns.ProfessionsPlanner, ns.ProfessionsGuidePlan, ns.ProfessionsOwnPlan, ns.ProfessionsPath

-- Crafts to buy for --------------------------------------------------------------------------------------------

eq(Planner.craftsToBuy({ 1, 1, 1 }), 3, "one a point while each craft is sure")
eq(Planner.craftsToBuy({ 0.5 }), 3, "the 85th percentile of the geometric crafts: P(<= 3) = 0.875")
eq(Planner.craftsToBuy({ 0.5, 0.5 }), 6, "two: P(<= 5) = 0.8125, P(<= 6) = 0.890625")
eq(Planner.craftsToBuy({ 1, 0.5, 0.5 }), 7, "a sure point on top")
local many = {}
for i = 1, 30 do
	many[i] = 0.1
end
local buy = Planner.craftsToBuy(many)
eq(buy >= math.floor(300 + 1.036 * 52) and buy < 370, true, "many unlikely points: a little past the normal estimate (" .. buy .. ")")

-- Tools (gf#433) --------------------------------------------------------------------------------------------------

local COPPER_ROD, SILVER_ROD, HAMMER, SPANNER = 6218, 6339, 5956, 6219
local function ranks(orange, yellow, grey, tools)
	return { orange = orange, yellow = yellow, green = math.floor((yellow + grey) / 2), grey = grey, skillUps = 1, tools = tools }
end
local function recipe(id, name, output, extra)
	local r = { id = id, name = name, skillLine = 333, outputItemId = output, yield = 1, reagents = {}, source = "trainer" }
	for k, v in pairs(extra or {}) do
		r[k] = v
	end
	return r
end
local copperRod = recipe(7421, "Runed Copper Rod", COPPER_ROD)
local silverRod = recipe(7795, "Runed Silver Rod", SILVER_ROD, { requiredSkill = 100, trainingCost = 100 })
local minorHealth = recipe(7418, "Enchant Bracer - Minor Health", nil)
local lesserStamina = recipe(13501, "Enchant Bracer - Lesser Stamina", nil, { requiredSkill = 100 })
local table_ = {
	[copperRod.id] = ranks(1, 5, 10),
	[silverRod.id] = ranks(1, 130, 170),
	[minorHealth.id] = ranks(1, 120, 130, { { COPPER_ROD, SILVER_ROD } }),
	[lesserStamina.id] = ranks(1, 140, 150, { { SILVER_ROD } }),
}
local COSTS = { [7421] = 300, [7795] = 100, [7418] = 10, [13501] = 1 }
local function cost(r)
	return COSTS[r.id]
end
local function set(...)
	local out = {}
	for _, id in ipairs({ ... }) do
		out[id] = true
	end
	return out
end
local function rows(plan)
	local out = {}
	for _, s in ipairs(plan.steps) do
		out[#out + 1] = string.format("%s %d-%d x%d%s", s.recipe.name, s.from, s.to, s.crafts, s.tool and " tool" or "")
	end
	return table.concat(out, ", ")
end

local plan = Planner.planSkill({ recipes = { copperRod, minorHealth }, ranks = table_, known = set(copperRod.id, minorHealth.id), from = 1, to = 50, craftCost = cost })
eq(rows(plan), "Runed Copper Rod 1-2 x1 tool, Enchant Bracer - Minor Health 2-50 x48", "the tool made once, in a step of its own before the first that needs it")
eq(plan.steps[1].cost, 300, "the rod's cost")
eq(plan.cost, 300 + 48 * 10, "and the plan's")

local cheapRods = function(r)
	return r.id == copperRod.id and 1 or cost(r)
end
eq(rows(Planner.planSkill({ recipes = { copperRod, minorHealth }, ranks = table_, known = set(copperRod.id, minorHealth.id), from = 1, to = 20, craftCost = cheapRods })),
	"Runed Copper Rod 1-6 x5, Enchant Bracer - Minor Health 6-20 x14", "no tool made that the plan holds: a rod it levelled on serves")

local plain = recipe(7443, "Enchant Chest - Minor Mana", nil)
local withPlain = {}
for k, v in pairs(table_) do
	withPlain[k] = v
end
withPlain[plain.id] = ranks(1, 120, 130)
local function names(p)
	local out = {}
	for _, s in ipairs(p.steps) do
		out[#out + 1] = s.recipe.name
	end
	return table.concat(out, ", ")
end
local function dear(rod)
	return function(r)
		return r.id == copperRod.id and rod or r.id == plain.id and 12 or cost(r)
	end
end
local function withRod(rod, to)
	return Planner.planSkill({ recipes = { copperRod, minorHealth, plain }, ranks = withPlain, known = set(copperRod.id, minorHealth.id, plain.id), from = 1, to = to or 50, craftCost = dear(rod) })
end
eq(names(withRod(50)), "Runed Copper Rod, Enchant Bracer - Minor Health", "a rod for 50c is worth making")
eq(names(withRod(50000)), "Enchant Chest - Minor Mana", "one for 5g is not: the tool's cost is in the comparison")
eq(names(withRod(100, 110)), "Runed Copper Rod, Enchant Bracer - Minor Health", "a held rod costs the enchants after it nothing")

local made = false
plan = Planner.planSkill({ recipes = { copperRod, minorHealth }, ranks = table_, known = set(copperRod.id, minorHealth.id), from = 1, to = 20,
	craftCost = function(r)
		return r.id == copperRod.id and (made and 1 or 300) or cost(r)
	end,
	spend = function(r)
		if r.id == copperRod.id then
			made = true
		end
	end })
eq(rows(plan), "Runed Copper Rod 1-2 x1 tool, Runed Copper Rod 2-6 x4, Enchant Bracer - Minor Health 6-20 x14", "the tool's craft a step of its own when its recipe then levels")

plan = Planner.planSkill({ recipes = { copperRod, silverRod, minorHealth, lesserStamina }, ranks = table_, known = set(copperRod.id, minorHealth.id), from = 1, to = 140, craftCost = cost })
eq(rows(plan), "Runed Copper Rod 1-2 x1 tool, Enchant Bracer - Minor Health 2-100 x98, Runed Silver Rod 100-101 x1 tool, Enchant Bracer - Lesser Stamina 101-140 x39",
	"each higher rod made before the first enchant needing it")
local learns = {}
for _, s in ipairs(plan.steps) do
	learns[#learns + 1] = tostring(s.learn)
end
eq(table.concat(learns, " "), "false false true true", "its recipe learned there")
eq(plan.cost, 300 + 98 * 10 + 100 + 100 + 39 * 1, "the rods, the training and the enchants")

eq(rows(Planner.planSkill({ recipes = { copperRod, minorHealth }, ranks = table_, known = set(copperRod.id, minorHealth.id), from = 20, to = 30, craftCost = cost })),
	"Runed Copper Rod 20-20 x1 tool, Enchant Bracer - Minor Health 20-30 x10", "a rod needed above its own grey: a step that takes no point")
plan = Planner.planSkill({ recipes = { lesserStamina }, ranks = table_, known = set(lesserStamina.id), from = 100, to = 110, craftCost = cost })
eq(#plan.steps, 0, "a recipe whose tool can be neither made nor bought: left out")
eq(plan.gaps[1].from .. "-" .. plan.gaps[1].to, "100-110", "a gap")

local bar = recipe(2659, "Rough Sharpening Stone", 2659, { skillLine = 164 })
local items = { [HAMMER] = { vendorBuy = 20 } }
plan = Planner.planSkill({ recipes = { bar }, ranks = { [bar.id] = ranks(1, 15, 35, { { HAMMER } }) }, known = set(bar.id), from = 1, to = 10,
	craftCost = function() return 5 end, toolPrice = Planner.toolPurchase(items, function() return nil end) })
eq(rows(plan), "Rough Sharpening Stone 1-10 x9", "a tool bought: no step of its own")
eq(plan.steps[1].buyTools[1].itemId .. "@" .. plan.steps[1].buyTools[1].price .. tostring(plan.steps[1].buyTools[1].vendor), HAMMER .. "@20true", "bought at its vendor before the first step needing it")
eq(plan.cost, 9 * 5 + 20, "and counted once")
local function bought(p)
	return p and (p.itemId .. "@" .. p.price .. (p.vendor and "v" or "")) or "none"
end
eq(bought(Planner.toolPurchase(items, function() return 15 end)(HAMMER)), HAMMER .. "@15", "the AH where cheaper")
eq(bought(Planner.toolPurchase(items, function() return 25 end)(HAMMER)), HAMMER .. "@20v", "else the vendor")
eq(bought(Planner.toolPurchase({}, function() return 25 end)(HAMMER)), HAMMER .. "@25", "the AH where no vendor sells it")
eq(bought(Planner.toolPurchase({}, function() return nil end)(HAMMER)), "none", "neither: none")

local spanner = recipe(7430, "Arclight Spanner", SPANNER, { skillLine = 202 })
local bolts = recipe(3922, "Handful of Copper Bolts", 4359, { skillLine = 202 })
plan = Planner.planSkill({ recipes = { spanner, bolts }, ranks = { [spanner.id] = ranks(50, 70, 90, { { HAMMER } }), [bolts.id] = ranks(30, 45, 60, { { SPANNER } }) },
	known = set(spanner.id, bolts.id), from = 40, to = 45, craftCost = function() return 5 end, toolPrice = Planner.toolPurchase(items, function() return nil end) })
eq(rows(plan), "Arclight Spanner 40-40 x1 tool, Handful of Copper Bolts 40-45 x5", "a tool's own tool first")
eq(bought(plan.steps[1].buyTools and plan.steps[1].buyTools[1]), HAMMER .. "@20v", "the hammer bought before the spanner")
eq(plan.cost, 20 + 5 + 5 * 5, "all of it once")

-- Ranks -----------------------------------------------------------------------------------------------------------

local function ranksText(list)
	local out = {}
	for _, r in ipairs(list) do
		out[#out + 1] = string.format("%s@%d:%s/%s%s", r.rank, r.at, tostring(r.cost), tostring(r.level), r.classic and "c" or "")
	end
	return table.concat(out, " ")
end
local services = { { rank = "journeyman", cost = 500, level = 10 }, { rank = "journeyman", cost = 450, level = 10 }, { rank = "expert", cost = 4500, level = 0 } }
eq(ranksText(Planner.ranksToTrain(75, 300, services)), "Journeyman@75:450/10 Expert@150:4500/nil Artisan@225:50000/35c",
	"the cheapest service recorded, a level of 0 unknown, Classic's fee where none is recorded")
eq(ranksText(Planner.ranksToTrain(150, 300, services)), "Expert@150:4500/nil Artisan@225:50000/35c", "the ranks already trained left out")
eq(ranksText(Planner.ranksToTrain(225, 200, services)), "", "none past the target")

-- Material prices (the server's MaterialPricing) ----------------------------------------------------------------------

local LINEN, BOLT, THREAD, BANDAGE = 2589, 2996, 2320, 1251
local recipes = {
	{ id = 1, outputItemId = BOLT, yield = 1, reagents = { { itemId = LINEN, count = 2 } } },
	{ id = 2, outputItemId = BANDAGE, yield = 1, reagents = { { itemId = BOLT, count = 1 }, { itemId = THREAD, count = 1 } } },
	{ id = 3, outputItemId = 9999, yield = 1, reagents = { { itemId = BANDAGE, count = 1 } }, cooldownSeconds = 86400 },
}
local market = { [LINEN] = 10, [BOLT] = 50, [THREAD] = 12, [BANDAGE] = 100 }
local vendor = { [THREAD] = 10 }
local m = Guide.materials(recipes, function(id) return vendor[id] end, function(id) return market[id] end)
eq(m[LINEN].cost .. m[LINEN].pricedBy, "10auction", "a material on the AH")
eq(m[THREAD].cost .. m[THREAD].pricedBy, "10vendor", "the vendor's when cheaper")
eq(m[BOLT].cost .. m[BOLT].pricedBy .. m[BOLT].recipeId, "20craft1", "crafted when cheaper: two linen")
eq(m[BANDAGE].cost .. m[BANDAGE].pricedBy, "30craft", "down the chain: a bolt crafted and a thread")
eq(m[9999], nil, "only what a recipe takes")
market[BOLT] = 20
eq(Guide.materials(recipes, function(id) return vendor[id] end, function(id) return market[id] end)[BOLT].pricedBy, "auction", "crafted only when strictly cheaper")

-- Listing depth (the server's listingDepths) ----------------------------------------------------------------------------

local depth = Guide.depth({ cost = 10 }, { 8, 5, 9, 600, 10, 500, 31, 2 })
eq(table.concat(depth.prices, " ") .. " / " .. table.concat(depth.units, " ") .. " / " .. tostring(depth.cut), "8 9 10 / 5 605 1105 / true",
	"cheapest first, units up to each price, cut past 1000 units")
depth = Guide.depth({ cost = 10 }, { 8, 5, 31, 2 })
eq(table.concat(depth.prices, " ") .. " / " .. tostring(depth.cut), "8 / true", "cut over 3 times the price")
eq(Guide.depth({ cost = 10 }, { 40, 1 }), nil, "no listing within: none")
eq(Guide.depth({ cost = 10 }, { 9, 5 }).cut, false, "every listing within: not cut")

-- The shipped catalogue and a plan worked out on a price source --------------------------------------------------------

-- First Aid, as tools/professions-data.mjs writes it: Linen Bandage known, Heavy Linen Bandage trained at 40, and
-- a pattern sold to the Alliance only.
local shipped = {
	recipes = { [129] = {
		{ 3275, 1251, nil, { 2589, 1 }, "u", nil, nil, nil, nil, 1, 30, 45, 60 },
		{ 3276, 2581, nil, { 2589, 2 }, "t", 90, 40, nil, nil, 1, 50, 75, 100 },
		{ 3277, 3530, nil, { 2592, 1 }, "t", 225, 80, nil, nil, 1, 80, 115, 150 },
		{ 7935, 6453, 3, { 1288, 1 }, "v", nil, nil, { 6454, 130, 900, "a" }, nil, 1, 130, 165, 200 },
	} },
	items = { [2589] = { nil, 13 }, [1251] = { nil, 10 }, [2581] = { nil, 50 }, [2592] = { nil, 25 } },
	ranks = { [129] = { { "journeyman", 500, 10 } } },
	trainers = { [129] = { { 2326, 1453, 431, 504, "a" }, { 3373, 1454, 340, 845, "h" } } },
}
local catalogue = Own.catalogue(shipped)
local byId = {}
for _, r in ipairs(catalogue.recipes) do
	byId[r.id] = r
end
eq(#catalogue.recipes, 4, "every recipe read")
eq(byId[7935].yield .. byId[7935].source .. byId[7935].teachingItem.vendor.side, "3vendoralliance", "its yield, source and pattern's vendor side")
eq(byId[3276].trainingCost .. "/" .. byId[3276].requiredSkill .. "/" .. byId[3276].reagents[1].itemId .. "x" .. byId[3276].reagents[1].count, "90/40/2589x2", "a trained recipe")
eq(catalogue.ranks[3276].grey .. "/" .. catalogue.ranks[3276].skillUps, "100/1", "its skill-up levels")
eq(catalogue.items[2589].vendorSell, 13, "an item's vendor price")
eq(catalogue.trainers[129][2].side, "horde", "a trainer's side")

local prices = { [2589] = 20, [2592] = 40, [1251] = 30, [2581] = 60, [3530] = 90 }
local asked = 0
local source = {
	market = function(id)
		asked = asked + 1
		return prices[id]
	end,
	soldPerDay = function() return nil end,
	listed = function() return 0 end,
	listings = function(id) return id == 2589 and { 15, 100, 20, 1000 } or nil end,
	cut = 0.05, faction = "horde",
}
local pauses = 0
local data = Own.data(catalogue, source, function() pauses = pauses + 1 end)
eq(data.materials[2589].depth.prices[1], 15, "the own scan's listings as the material's depth")
eq(data.prices[2589].market, 20, "a price read as asked")
eq(data.prices[6453], nil, "none without one")
local plan = Own.plan(catalogue, data, 129, { from = 1, cap = 75, known = { [3275] = true } }, 100, 90, function() pauses = pauses + 1 end)
eq(plan.own, true, "worked out here")
eq(plan.skill .. "/" .. plan.computedAt .. "/" .. plan.scannedAt, "1/100/90", "from the skill, when, on which scan")
eq(pauses > 200, true, "paused at each point of both routes: " .. pauses)
local route = Path.route(plan, "auction")
eq(route ~= nil, true, "a route the path strip reads")
eq(route.steps[1].recipeId, 3275, "Linen Bandage first, known")
eq(route.trainers[1].npcId, 3373, "the Horde's trainer, the Alliance's left out")
eq(route.trainers[1].x, 34, "its place in percent")
eq(route.ranks[1].rank .. route.ranks[1].at .. ":" .. route.ranks[1].cost, "Journeyman75:500", "the rank from the shipped services")
local placed = Path.place(route, 50)
eq(placed.step ~= nil, true, "placed at the character's skill")
eq(Path.route(plan, "vendor") ~= nil, true, "and the vendor route")
for _, s in ipairs(route.steps) do
	eq(s.recipeId ~= 7935, true, "an Alliance pattern never bought by the Horde")
end
eq(Own.plan(catalogue, data, 186, { from = 1, cap = 75, known = {} }), nil, "a profession not shipped: none")
eq(route.steps[1].madeWith, nil, "the own planner names no material made by another profession: no madeWith")

-- A guide plan's step that names materials another profession makes is written as the companion writes madeWith.
local function guideStep(madeWith)
	return { from = 1, to = 10, recipeId = 2657, itemId = 2840, crafts = 10, buyCrafts = 12, reagents = {}, back = 0, sold = "none", madeWith = madeWith }
end
local written = Guide.route({ to = 10, cost = 0, back = 0, crafts = 10, training = 0, unpricedSteps = 0, gaps = {}, ranks = {}, recipesToBuy = {}, trainers = {},
	steps = { guideStep({ { itemId = 2840, count = 356, recipeId = 2657, skillLine = 186, learn = true }, { itemId = 3576, count = 4, recipeId = 3304, skillLine = 186, learn = false, on = "Alt" } }),
		guideStep(nil) } })
local made = Path.madeWith(written.steps[1])
eq(#made .. " " .. made[1].itemId .. "x" .. made[1].count .. "@" .. made[1].recipeId .. "/" .. made[1].skillLine .. " " .. tostring(made[1].learn), "2 2840x356@2657/186 true",
	"madeWith written and read back")
eq(written.steps[1].madeWith[2].learn, nil, "learn written only when true")
eq(tostring(written.steps[1].madeWith[1].on) .. " " .. made[2].on, "nil Alt", "on written and read back, only for a material an alt makes")
eq(written.steps[2].madeWith, nil, "a step without: none written")

return checks()
