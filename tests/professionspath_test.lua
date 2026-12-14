-- Gold Forever: Professions' levelling path (design 018 decisions 4, 9–11, gf#435): this character's own
-- plan out of the companion's data file, placed at the character's skill on the chosen route.

local ns = {}
assert(load(SOURCES["DataFormat.lua"], "@DataFormat.lua"))("GoldForever", ns)
assert(load(SOURCES["ProfessionsPath.lua"], "@ProfessionsPath.lua"))("GoldForever_Professions", ns)
local P = ns.ProfessionsPath

-- A plan as the companion writes it (its testdata/plans.lua, shortened): Alchemy from 150, three steps on
-- the auction route with Artisan at 225, one on the vendor route that stops at 280.
local function alchemy()
	return {
		skill = 150, computedAt = 1796811300,
		auction = { to = 300, cost = 494112, back = 588230, crafts = 230, training = 50000,
			ranks = { { rank = "Artisan", at = 225, cost = 50000, level = 35 } },
			trainers = { { npcId = 3347, map = 1454, x = 55.6, y = 36.8 } },
			steps = {
				{ from = 150, to = 164, recipeId = 7837, itemId = 6371, crafts = 23, buyCrafts = 27, reagents = {}, cost = 2341, back = 3446, sold = "none", learn = true, trainingCost = 900 },
				{ from = 164, to = 225, recipeId = 6624, itemId = 5634, crafts = 60, buyCrafts = 80, reagents = {}, cost = 10000, back = 12000, sold = "week",
					buy = { itemId = 5642, price = 1800, vendor = true },
					madeWith = { { itemId = 2840, count = 61, recipeId = 2657, skillLine = 186, learn = true }, { itemId = 3576, count = 10, recipeId = 3304, skillLine = 186, on = "Alt" },
						{ itemId = 1, count = "x" } } },
				{ from = 225, to = 300, recipeId = 11449, itemId = 8949, crafts = 100, buyCrafts = 120, reagents = {}, back = 50000, sold = "part",
					tool = true, buyTools = { { itemId = 6219, price = 144, vendor = true } },
					madeWith = { { itemId = 3577, count = 40, recipeId = 3308, skillLine = 186 } } },
			} },
		vendor = { to = 280, cost = 320363, back = 102000, crafts = 210, training = 50000, gaps = { { from = 280, to = 300 } },
			steps = { { from = 150, to = 280, recipeId = 7837, itemId = 6371, crafts = 210, buyCrafts = 240, reagents = {}, cost = 320363, back = 102000, sold = "none" } } },
	}
end

local function data(realm, name, line, plan)
	return { v = 1, at = 1, markets = {}, plans = { [realm] = { [name] = { market = "forever-EU-normal-horde", professions = { [line] = plan } } } } }
end

-- Finding --------------------------------------------------------------------------------------------------

local file = data("", "Goldsmith", 171, alchemy())
local plan, why = P.find(file, "", "Goldsmith", 171)
eq(plan and plan.skill, 150, "Forever's plan by realm \"\", name and skill line")
eq(why, nil, "found: no reason")
eq(select(2, P.find(file, "", "Goldsmith", 333)), "none", "another profession: no plan for it")
eq(select(2, P.find(file, "", "Alt", 171)), "none", "another character: none")
eq(select(2, P.find(file, "Firemaw", "Goldsmith", 171)), "none", "another realm: none")
eq(select(2, P.find({ v = 1, markets = {} }, "", "Goldsmith", 171)), "absent", "a file without plans: absent")
eq(select(2, P.find(nil, "", "Goldsmith", 171)), "absent", "no file: absent")
eq(select(2, P.find({ plans = "x" }, "", "Goldsmith", 171)), "absent", "plans out of shape: absent")
eq(select(2, P.find({ plans = { [""] = { Goldsmith = { professions = { [171] = "x" } } } } }, "", "Goldsmith", 171)), "none",
	"a profession's plan out of shape: none")
-- Retail's realm as the save spells it, matched in any case and without spaces.
local retail = data("Zul'jin", "\195\134rendil", 333, alchemy())
eq(P.find(retail, "Zul'jin", "\195\134rendil", 333) ~= nil, true, "a retail realm by its name")
eq(P.find(retail, "zul'jin", "\195\134rendil", 333) ~= nil, true, "in any case")
eq(P.find(data("Argent Dawn", "Bob", 333, alchemy()), "ArgentDawn", "Bob", 333) ~= nil, true, "without spaces")

-- The route: the AH / vendor switch picks the plan's auction or vendor route.
eq(P.route(alchemy(), "auction").to, 300, "the auction route")
eq(P.route(alchemy(), "vendor").to, 280, "the vendor route")
eq(P.route(alchemy(), nil).to, 300, "the auction route unless the vendor is chosen")
eq(P.route({ skill = 150 }, "vendor"), nil, "a plan without that route: none")
eq(P.route({ vendor = { to = 300 } }, "vendor"), nil, "a route without steps: none")

-- Placing ----------------------------------------------------------------------------------------------------

local auction = P.route(alchemy(), "auction")
local at150 = P.place(auction, 150)
eq(at150.current, 1, "at the plan's skill: its first step is the current one")
eq(at150.next, 2, "and the one after it is next")
eq(at150.done, 0, "none done")
eq(at150.left, 23, "all of the current step's crafts left")
eq(at150.buyLeft, 27, "and its materials to buy")
eq(at150.cost, 2341, "its cost")
eq(at150.back, 3446, "and what it brings back")

-- A plan behind the character's skill (worked out at 150, the character since crafted to 194): the steps
-- below the skill count as done, and the current one is placed part way through.
local at194 = P.place(auction, 194)
eq(at194.current, 2, "the step the skill is in is current")
eq(at194.done, 1, "the step below the skill is done")
eq(at194.next, 3, "the next one")
eq(at194.left, 31, "crafts left in proportion: 60 x 31/61, up")
eq(at194.buyLeft, 41, "materials too: 80 x 31/61, up")
eq(at194.cost, 5082, "cost in proportion: 10000 x 31/61")
eq(at194.back, 6098, "back in proportion: 12000 x 31/61")
eq(P.place(auction, 164).current, 2, "a step ends at its to: at 164 the second is current")
local at300 = P.place(auction, 300)
eq(at300.current, nil, "at the path's end: no current step")
eq(at300.done, 3, "all done")
-- Under the plan's first step (a plan from a later skill): its first step is current, all of it left.
eq(P.place(auction, 120).left, 23, "under the first step: all of it left")
-- Each step's state for the Path tab.
local states = {}
for _, s in ipairs(at194.steps) do states[#states + 1] = s.state end
eq(table.concat(states, " "), "done current later", "each step: done, current, later")

-- The route switch places the same skill on the other route.
local vendor = P.place(P.route(alchemy(), "vendor"), 194)
eq(vendor.current, 1, "the vendor route's one step")
eq(vendor.next, nil, "nothing after it")
eq(P.place(P.route(alchemy(), "vendor"), 285).current, nil, "past the vendor route's end: none current")

-- What comes first ---------------------------------------------------------------------------------------------

local function kinds(list)
	local out = {}
	for _, x in ipairs(list) do out[#out + 1] = x.kind .. ":" .. tostring(x.recipeId or x.itemId or (x.rank and x.rank.rank)) end
	return table.concat(out, " ")
end
local none = function() return false end
local some = function() return 0 end
eq(kinds(P.first(auction, at150, { skill = 150, cap = 225, learned = none, held = some })), "learn:7837",
	"a recipe learned from the trainer, not yet learned: learn it first")
eq(P.first(auction, at150, { skill = 150, cap = 225, learned = none, held = some })[1].cost, 900, "at its training cost")
eq(kinds(P.first(auction, at150, { skill = 150, cap = 225, learned = function() return true end, held = some })), "",
	"learned already: nothing first")
eq(kinds(P.first(auction, at194, { skill = 194, cap = 225, learned = none, held = some })), "recipe:5642",
	"a recipe bought: buy its recipe item first")
local at225 = P.place(auction, 225)
eq(kinds(P.first(auction, at225, { skill = 225, cap = 225, learned = none, held = some })), "train:Artisan tool:6219",
	"at the rank's cap: train the rank first, then buy the tool")
eq(kinds(P.first(auction, at225, { skill = 225, cap = 300, learned = none, held = some })), "tool:6219",
	"the rank trained: only the tool")
eq(kinds(P.first(auction, at225, { skill = 225, cap = 300, learned = none, held = function() return 1 end })), "",
	"the tool held: nothing first")
eq(kinds(P.first(auction, at225, { skill = 225, learned = none, held = some })), "tool:6219", "no cap known: no training")
eq(kinds(P.first(auction, at300, { skill = 300, cap = 300, learned = none, held = some })), "", "the path's end: nothing")
-- Two ranks in the plan, the first trained long ago: at Expert's cap 225 the one to train is Artisan.
local twoRanks = { to = 300, ranks = { { rank = "Expert", at = 150 }, { rank = "Artisan", at = 225 } },
	steps = { { from = 200, to = 260, recipeId = 1, crafts = 10 } } }
eq(kinds(P.first(twoRanks, P.place(twoRanks, 225), { skill = 225, cap = 225, learned = none, held = some })), "train:Artisan",
	"the rank at this cap, not one trained before it")
-- At a cap the plan names no rank for: train the next rank, unnamed.
local first = P.first(auction, at150, { skill = 150, cap = 150, learned = function() return true end, held = some })
eq(kinds(first), "train:nil", "a cap without a rank in the plan: train, unnamed")

-- The shopping list's next step, the pinned recipes, the bar's marks ---------------------------------------------------

local add = P.nextCrafts(at194)
eq(add.recipe, 6624, "+ Next path step: the current step's recipe")
eq(add.count, 41, "with the materials of the crafts left")
eq(P.nextCrafts(at300), nil, "the path's end: nothing to add")
eq(table.concat(P.recipes(at194), " "), "6624 11449", "pinned: the current step's recipe, then those still to come")
eq(table.concat(P.recipes(at150), " "), "7837 6624 11449", "from the start, all of them")
local marks = P.marks(at194)
eq(marks.target, 225, "the bar's next stop: the current step's end")
eq(table.concat(marks.stops, " "), "164 225 300", "a mark at each step's end")
eq(P.marks(at300).target, nil, "the path's end: no next stop")

-- The Path tab ------------------------------------------------------------------------------------------------------

local function shape(lines)
	local out = {}
	for _, l in ipairs(lines) do
		out[#out + 1] = (l.made and ((l.learn and "learn" or "make") .. l.made.itemId .. "x" .. l.made.count .. "@" .. l.made.recipeId .. "/" .. l.made.skillLine)
			or l.step and ("step" .. l.step.from) or l.rank and ("rank" .. l.rank.at) or l.gap and ("gap" .. l.gap.from)) .. ":" .. l.state
	end
	return table.concat(out, " ")
end
eq(shape(P.lines(auction, at194, 225)), "step150:done step164:current make2840x31@2657/186:current learn2840x31@2657/186:current "
	.. "make3576x6@3304/186:current rank225:later step225:later make3577x40@3308/186:later",
	"the steps in order, the rank before the step it opens; under a step what another profession makes for it, left of the current "
	.. "one in proportion (61 and 10 x 31/61, up), a recipe to learn from its trainer first under its material, one out of shape left out")
eq(shape(P.lines(auction, P.place(auction, 230), 300)), "step150:done step164:done make2840x61@2657/186:done learn2840x61@2657/186:done "
	.. "make3576x10@3304/186:done rank225:done step225:current make3577x38@3308/186:current",
	"a rank trained is done; a done step's materials all of them")
eq(#P.madeWith(auction.steps[1]), 0, "a step without madeWith: no material made")
eq(P.madeWith(auction.steps[2])[2].learn, false, "learn only when true")
eq(tostring(P.madeWith(auction.steps[2])[1].on) .. " " .. P.madeWith(auction.steps[2])[2].on, "nil Alt",
	"a material the character makes: no alt; one an alt makes: the alt's name")
local odd = P.madeWith({ madeWith = { { itemId = 1, count = 1, recipeId = 1, skillLine = 186, on = 5 }, { itemId = 1, count = 1, recipeId = 1, skillLine = 186, on = "" } } })
eq(#odd .. " " .. tostring(odd[1].on) .. " " .. tostring(odd[2].on), "2 nil nil", "an alt's name not a name: the material kept, made by the character")
eq(P.madeWith({ madeWith = "x" })[1], nil, "madeWith out of shape: none")
local vendorRoute = P.route(alchemy(), "vendor")
eq(shape(P.lines(vendorRoute, P.place(vendorRoute, 194), 225)), "step150:current gap280:later", "a gap the route has no step for, last")

-- A rank past the last step's start, within the route, still listed after it.
local short = { to = 300, ranks = { { rank = "Artisan", at = 225 } }, steps = { { from = 150, to = 300, recipeId = 1, crafts = 100 } } }
eq(shape(P.lines(short, P.place(short, 160), 225)), "step150:current rank225:later", "a rank inside the last step, after it")

return checks()
