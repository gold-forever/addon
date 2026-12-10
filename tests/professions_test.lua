-- Gold Forever: Professions' read models (design 018, phase 1): a recipe's colour and its odds of a point,
-- a craft's profit by route (the auction house after its cut, or a vendor), the recipe list's groups and
-- order in each mode and tab, the skill bar, and the shopping list's materials across its crafts, minus
-- what the character holds.

local ns = {}
assert(load(SOURCES["Crafting.lua"], "@Crafting.lua"))("GoldForever", ns)
assert(load(SOURCES["ProfessionsView.lua"], "@ProfessionsView.lua"))("GoldForever_Professions", ns)
assert(load(SOURCES["ProfessionsShopping.lua"], "@ProfessionsShopping.lua"))("GoldForever_Professions", ns)
local PV, PS = ns.ProfessionsView, ns.ProfessionsShopping

-- Colour -------------------------------------------------------------------------------------------------

-- The client's own difficulty (Enum.TradeskillRelativeDifficulty: optimal, medium, easy, trivial).
eq(PV.colour(150, nil, 0), "orange", "the client's optimal is orange")
eq(PV.colour(150, nil, 1), "yellow", "medium is yellow")
eq(PV.colour(150, nil, 2), "green", "easy is green")
eq(PV.colour(150, nil, 3), "grey", "trivial is grey")
eq(PV.colour(150, nil, nil), nil, "no difficulty, no colour")
-- A recipe's ranks, where known, win over the client's word.
local ranks = { orange = 140, yellow = 155, green = 175, grey = 195 }
eq(PV.colour(139, ranks, 3), "none", "under the orange rank: not yet")
eq(PV.colour(140, ranks, 3), "orange", "from the orange rank")
eq(PV.colour(155, ranks), "yellow", "from the yellow rank")
eq(PV.colour(174, ranks), "yellow", "up to the green rank")
eq(PV.colour(175, ranks), "green", "from the green rank")
eq(PV.colour(195, ranks), "grey", "from the grey rank")

-- Odds of a point ---------------------------------------------------------------------------------------------

eq(PV.chance("orange", 150), 1, "orange always gives a point")
eq(PV.chance("grey", 150), 0, "grey never does")
eq(PV.chance("none", 150), 0, "nor one under its rank")
eq(PV.chance("yellow", 150), nil, "yellow without ranks: unknown")
near(PV.chance("yellow", 165, ranks), 0.75, "yellow: (grey - skill) / (grey - yellow)")
near(PV.chance("green", 185, ranks), 0.25, "green the same")
eq(PV.chance("green", 200, ranks), 0, "never under nothing")
eq(PV.chance("yellow", 150, ranks), 1, "never over certain")
eq(PV.chance(nil, 150, ranks), nil, "no colour, no odds")

eq(PV.odds("orange", 1), "always a point", "orange's odds")
eq(PV.odds("yellow", 0.75), "75% a point", "known odds in whole percent")
eq(PV.odds("yellow", nil), "likely a point", "yellow without ranks")
eq(PV.odds("green", nil), "sometimes a point", "green without ranks")
eq(PV.odds("grey", 0), "no more points", "grey's")
eq(PV.odds("none", 0), "skill too low", "under its rank")
eq(PV.odds(nil, nil), nil, "unknown colour: nothing")

-- Profit by route ----------------------------------------------------------------------------------------------

-- A recipe of 2 herbs (10s at a vendor, 30s at the auction house) and a vial (1s at a vendor), making 2
-- potions: the auction house values one at 1g, a vendor pays 25s for one.
local VENDOR_BUY, AH_BUY, MARKET, VENDOR_SELL = { [2] = 100 }, { [1] = 3000 }, { [1] = 3500, [9] = 10000 }, { [9] = 2500 }
local price = {
	market = function(id) return MARKET[id] end,
	buy = function(id) return AH_BUY[id] end,
	vendorBuy = function(id) return VENDOR_BUY[id] end,
	vendor = function(id) return VENDOR_SELL[id] end,
}
local recipe = { output = 9, yield = 2, reagents = { { id = 1, count = 2 }, { id = 2, count = 1 } } }
local none = function() return 0 end
local q = PV.quote(recipe, price, none, 0.05, "auction")
eq(q.revenue, 19000, "the auction house: 2 at 1g, after its 5% cut")
eq(q.cost, 6100, "reagents at the cheaper of vendor and auction house")
eq(q.profit, 12900, "auction profit")
q = PV.quote(recipe, price, none, 0.05, "vendor")
eq(q.revenue, 5000, "a vendor: 2 at 25s, no cut")
eq(q.profit, -1100, "vendor profit")
VENDOR_SELL[9] = nil
q = PV.quote(recipe, price, none, 0.05, "vendor")
eq(q.revenue, nil, "no vendor price: no revenue")
eq(q.profit, nil, "nor profit")
VENDOR_SELL[9] = 2500
q = PV.quote(recipe, price, none, 0.05, "auction", true)
eq(q.revenue, nil, "a random result has no sale")
eq(q.profit, nil, "nor profit")
eq(q.cost, 6100, "but its reagents still cost")

-- The list's groups and order -------------------------------------------------------------------------------

local function r(id, name, colour, profit, learned, category)
	return { id = id, name = name, colour = colour, profit = profit, learned = learned ~= false, category = category or "Potions" }
end
local RECIPES = {
	r(1, "Minor Healing Potion", "grey", 500),
	r(2, "Elixir of Lesser Defense", "orange", -200),
	r(3, "Lesser Healing Potion", "yellow", 900),
	r(4, "Elixir of Wisdom", "orange", 1500, true, "Elixirs"),
	r(5, "Swiftness Potion", "green", nil),
	r(6, "Rage Potion", "yellow", 300),
	r(7, "Elixir of Fortitude", "orange", 4000, false, "Elixirs"),
	r(8, "Strange Brew", nil, 100, true, "Other"),
}
local function shape(groups)
	local out = {}
	for _, g in ipairs(groups) do
		local ids = {}
		for _, x in ipairs(g.recipes) do
			ids[#ids + 1] = x.id
		end
		out[#out + 1] = g.key .. ":" .. table.concat(ids, ",")
	end
	return table.concat(out, " ")
end

eq(shape(PV.groups(RECIPES, { mode = "level", tab = "learned" })), "orange:4,2 yellow:3,6 green:5 grey:1 none:8",
	"levelling: orange to grey, then no colour; each most profitable first, unknown profit last")
eq(shape(PV.groups(RECIPES, { mode = "level", tab = "learned", path = { 1, 6 } })),
	"path:1,6 orange:4,2 yellow:3 green:5 none:8", "path recipes pinned on top, out of their colour")
eq(shape(PV.groups(RECIPES, { mode = "level", tab = "learned", path = { 6, 3 } })),
	"path:6,3 orange:4,2 green:5 grey:1 none:8", "in the path's order, not by profit")
eq(shape(PV.groups(RECIPES, { mode = "level", tab = "unlearned", path = { 7 } })), "orange:7",
	"no path group among the unlearned")
eq(shape(PV.groups(RECIPES, { mode = "level", tab = "all" })), "orange:7,4,2 yellow:3,6 green:5 grey:1 none:8", "All holds both")
eq(shape(PV.groups(RECIPES, { mode = "craft", tab = "learned" })), "Elixirs:4 Potions:3,1,6,2,5 Other:8",
	"crafting: by type, the most profitable type first, each most profitable first")
eq(shape(PV.groups(RECIPES, { mode = "craft", tab = "learned", query = "ELIXIR" })), "Elixirs:4 Potions:2",
	"a search keeps the names that hold it, in any case")
eq(shape(PV.groups(RECIPES, { mode = "craft", tab = "learned", query = "zzz" })), "", "nothing found: no groups")
eq(shape(PV.groups({ r(1, "B", "orange", 5), r(2, "A", "orange", 5) }, { mode = "level", tab = "all" })), "orange:2,1",
	"the same profit: by name")

local learned, unlearned = PV.counts(RECIPES)
eq(learned, 7, "learned recipes counted")
eq(unlearned, 1, "and unlearned")

-- The mode: levelling until the profession's maximum, then only crafting.
eq(PV.mode("level", 150, 300), "level", "levelling below the maximum")
eq(PV.mode("craft", 150, 300), "craft", "crafting when chosen")
eq(PV.mode(nil, 150, 300), "level", "levelling at first")
eq(PV.mode("level", 300, 300), "craft", "only crafting at the maximum")

-- A recipe's name: its skill-up colour while levelling, its item's quality while crafting (the colour
-- when the quality is unknown).
eq(select(1, PV.tint("level", "orange", 3)), "skill", "levelling: the skill-up colour")
eq(select(2, PV.tint("level", "orange", 3)), "orange", "the recipe's colour")
eq(select(1, PV.tint("craft", "orange", 3)), "quality", "crafting: the item's quality")
eq(select(2, PV.tint("craft", "orange", 3)), 3, "a rare")
eq(select(2, PV.tint("craft", "orange", 0)), 0, "poor is a quality too")
eq(select(1, PV.tint("craft", "grey", nil)), "skill", "quality unknown: the colour")

-- A profession's icon: the client's where it gives one, else the profession's own by its line.
eq(PV.professionIcon(171, 136240), 136240, "the client's icon")
eq(PV.professionIcon(171, nil), "Interface\\Icons\\Trade_Alchemy", "Alchemy's own")
eq(PV.professionIcon(129, 0), "Interface\\Icons\\Spell_Holy_SealOfSacrifice", "no icon from the client (0): First Aid's own")
eq(PV.professionIcon(99999, nil), nil, "an unknown profession: none")

-- The skill bar --------------------------------------------------------------------------------------------------

-- Filled to the rank's cap the game reports, not to the profession's maximum (gold-forever/addon#105).
local bar = PV.bar(150, 150, 300)
eq(bar.value, 150, "the skill")
eq(bar.max, 150, "out of the rank's cap: 150/150 is full")
eq(bar.cap, 150, "the rank's cap named")
eq(bar.atCap, true, "at the rank's cap: train the next rank")
eq(bar.maxed, false, "not maxed")
bar = PV.bar(150, 225, 300)
eq(bar.max, 225, "Artisan bought: out of 225, two thirds full")
eq(bar.atCap, false, "under the cap")
bar = PV.bar(120, 150, 300)
eq(bar.max, 150, "under the cap: out of the cap")
eq(bar.atCap, false, "under the cap")
bar = PV.bar(300, 300, 300)
eq(bar.max, 300, "the last rank: out of the maximum")
eq(bar.cap, nil, "no rank's cap named at the maximum")
eq(bar.maxed, true, "maxed")
eq(bar.atCap, false, "maxed is not at a cap")
eq(PV.bar(165, 150, 300).value, 150, "a skill past the cap (a racial bonus) fills the bar, no further")
bar = PV.bar(77, nil, 300)
eq(bar.max, 300, "no cap from the game: out of the maximum")
bar = PV.bar(nil, nil, 300)
eq(bar.value, 0, "an unknown skill is none")
-- The path's marks at their skill on that scale: none past the rank's cap.
bar = PV.bar(120, 150, 300)
eq(PV.markOnBar(135, bar), true, "a step's end ahead, under the cap")
eq(PV.markOnBar(150, bar), true, "one at the cap")
eq(PV.markOnBar(185, bar), false, "one past the cap: not drawn")
eq(PV.markOnBar(110, bar), false, "one behind the skill: not drawn")

-- The header through a craft (addon#107): a read the client gives while it updates leaves the last standing.
local alchemy = { line = 171, name = "Alchemy", skill = 151 }
eq(PV.steady(alchemy, nil), alchemy, "no read: the last")
eq(PV.steady(alchemy, { line = 171, skill = 0 }), alchemy, "the same profession without a name: the last")
eq(PV.steady(alchemy, { line = 171, name = "", skill = 0 }), alchemy, "nor with an empty one")
local up = { line = 171, name = "Alchemy", skill = 152 }
eq(PV.steady(alchemy, up), up, "a full read: the new one")
local other = { line = 197, skill = 80 }
eq(PV.steady(alchemy, other), other, "another profession: the new one, named or not")
eq(PV.steady(nil, other), other, "the first read: as read")

-- The batch bar (addon#108): a segment a craft, the count, and the time the whole batch has left.
local mid = PV.batchBar({ done = 23, total = 33 }, { start = 10000, finish = 13000 }, 11500)
eq(mid.done, 23, "23 crafted")
eq(mid.total, 33, "of 33: a segment each")
near(mid.value, 23.5, "the 24th half cast: the filled segments and half the current one")
eq(mid.dividers, 32, "a divider between each two segments")
eq(mid.left, 1.5 + 9 * 3, "the current cast's 1.5 s left and the 9 crafts after it at its 3 s")
local one = PV.batchBar({ done = 0, total = 1 }, { start = 0, finish = 2000 }, 500)
eq(one.total, 1, "a single craft: one segment")
eq(one.dividers, 0, "and no divider")
eq(one.left, 1.5, "the cast's time left alone")
eq(PV.batchBar({ done = 2, total = 5 }, { start = 0, finish = 1500 }, 0).left, 1.5 * 3, "a faster cast mid-batch: the crafts left at its time")
eq(PV.batchBar({ done = 2, total = 5 }, { start = 0, finish = 4000 }, 1000).left, 3 + 2 * 4, "a slower one: at its")
local between = PV.batchBar({ done = 3, total = 5, each = 2000 }, nil, 99999)
eq(between.value, 3, "between two crafts: the crafted filled, the next empty")
eq(between.left, 2 * 2, "the 2 crafts left at the last cast's time")
eq(PV.batchBar({ done = 0, total = 5 }, nil, 0).left, nil, "no cast yet: no time to tell")
near(PV.batchBar({ done = 1, total = 5 }, { start = 0, finish = 1000 }, 5000).value, 2, "the current cast never past its segment")
eq(PV.batchBar({ done = 7, total = 5 }, nil, 0).done, 5, "never past the batch")
eq(PV.batchBar({ done = 0, total = PV.MAX_DIVIDERS }, nil, 0).dividers, PV.MAX_DIVIDERS - 1, "dividers up to the threshold")
eq(PV.batchBar({ done = 0, total = PV.MAX_DIVIDERS + 1 }, nil, 0).dividers, 0, "past it: the bar alone, readable")
-- Its clock: mm:ss, h:mm:ss over an hour, counting down a second at a time.
eq(PV.clock(28.5), "00:29", "a part second shows as the next whole one")
eq(PV.clock(605), "10:05", "mm:ss")
eq(PV.clock(3600), "1:00:00", "an hour: h:mm:ss")
eq(PV.clock(3723), "1:02:03", "over an hour")
eq(PV.clock(nil), "", "no time: nothing")

-- Create all's count (addon#107): the client's when above 0, else what the bags make.
local fireOil = { { id = 3371, needed = 1 }, { id = 6359, needed = 2 } }
local bags = function(held) return function(id) return held[id] or 0 end end
eq(PV.craftable(3, fireOil, bags({})), 3, "the client's count when it gives one")
eq(PV.craftable(0, fireOil, bags({ [3371] = 1, [6359] = 2 })), 1, "the client says 0: 1/1 vial and 2/2 snapper make one")
eq(PV.craftable(nil, fireOil, bags({ [3371] = 5, [6359] = 7 })), 3, "the fewest crafts any reagent makes: floor(7 / 2)")
eq(PV.craftable(0, fireOil, bags({ [3371] = 5 })), 0, "a reagent missing: none")
eq(PV.craftable(0, nil, bags({})), 0, "no reagents known: none")
eq(PV.craftable(0, {}, bags({})), 0, "an empty list makes none either")

-- The list's tabs fitted to their row (addon#107): the padding each label gets.
eq(PV.fitTabs({ 60, 70, 20, 30 }, 400, 4, 28, 8), 28, "room enough: the full padding")
eq(PV.fitTabs({ 80, 90, 20, 30 }, 318, 4, 28, 8), 21, "too wide: the padding shrunk to fit (220 + 12 gaps, 86 left for 4)")
eq(PV.fitTabs({ 120, 130, 40, 40 }, 318, 4, 28, 8), 8, "never under the least")

-- HAVE (addon#112): what the bags hold over what a craft needs, not capped at the need; enough when it covers it.
eq(select(1, PV.have(20, 1)), "20/1", "20 in the bags, 1 needed: 20/1")
eq(select(2, PV.have(20, 1)), true, "enough")
eq(select(1, PV.have(1, 3)), "1/3", "short")
eq(select(2, PV.have(1, 3)), false, "not enough")
eq(select(1, PV.have(nil, 2)), "0/2", "none known: 0")

-- xN in the list (addon#112): what a learned recipe makes now, as Create all counts; none unlearned or waiting.
local function rec(t) t.quote = t.quote or { lines = fireOil } return t end
eq(PV.makeable(rec({ learned = true }), bags({ [3371] = 5, [6359] = 7 })), 3, "3 from the bags")
eq(PV.makeable(rec({ learned = true, available = 20 }), bags({})), 20, "the client's count")
eq(PV.makeable(rec({ learned = false, available = 20 }), bags({})), 0, "not learned: none")
eq(PV.makeable(rec({ learned = true, available = 20, cooldown = { ready = false, left = 60 } }), bags({})), 0, "on cooldown: none now")
eq(PV.makeable(rec({ learned = true, available = 2, cooldown = { ready = true } }), bags({})), 2, "a cooldown that is ready: as any")
eq(PV.makeable({ learned = true }, bags({})), 0, "no reagents known: none")
eq(PV.listCount(3), " x3", "the list's count")
eq(PV.listCount(0), "", "nothing shown at 0")

-- The best craft today: learned, with a profit, not gear.
local best = PV.best({ r(1, "A", "orange", 900), r(2, "B", "orange", 4000, false), r(3, "C", "grey", 1200), r(4, "D", "grey", 5000) }, function(x) return x.id == 4 end)
eq(best and best.id, 3, "the most profitable learned recipe that is not gear")
eq(PV.best({ r(1, "A", "orange", -5) }), nil, "nothing at a loss")

-- The shopping list ------------------------------------------------------------------------------------------------

local list = {}
PS.set(list, 3177, 24)
PS.set(list, 2334, 10)
eq(#list, 2, "two crafts")
PS.set(list, 3177, 12)
eq(list[1].count, 12, "an amount set, not added")
eq(#list, 2, "the same craft once")
PS.change(list, 2334, 1)
eq(list[2].count, 11, "+ adds one")
PS.change(list, 2334, -20)
eq(list[2].count, 1, "- never under one")
PS.set(list, 2334, 0)
eq(#list, 1, "none removes it")
eq(list[1].recipe, 3177, "the other stays")
PS.remove(list, 3177)
eq(#list, 0, "removed")
PS.set(list, 5, "7")
eq(list[1].count, 7, "a typed amount")
PS.set(list, 5, "x")
eq(list[1].count, 7, "a typed amount that is no number changes nothing")

-- Materials add up across the crafts, minus what the character holds; each at the cheaper of a vendor and
-- the auction house.
local RECIPES_BY_ID = {
	[10] = { output = 9, yield = 1, reagents = { { id = 1, count = 2 }, { id = 2, count = 1 } } },
	[11] = { output = 8, yield = 1, reagents = { { id = 1, count = 1 }, { id = 3, count = 4 } } },
}
local recipeOf = function(id) return RECIPES_BY_ID[id] end
local held = { [1] = 5, [3] = 10 }
local m = PS.materials({ { recipe = 10, count = 3 }, { recipe = 11, count = 2 }, { recipe = 99, count = 4 } }, recipeOf, price,
	function(id) return held[id] or 0 end, 0.05)
local function line(id)
	for _, x in ipairs(m.lines) do
		if x.id == id then
			return x
		end
	end
end
eq(#m.lines, 3, "a line an item; a craft the catalogue lacks adds none")
eq(line(1).need, 8, "2 x 3 + 1 x 2")
eq(line(1).held, 5, "held")
eq(line(1).toBuy, 3, "what is still to buy")
eq(line(1).from, "auction", "a herb from the auction house")
eq(line(1).cost, 9000, "3 at 30s")
eq(line(2).toBuy, 3, "a vial none held")
eq(line(2).from, "vendor", "from a vendor")
eq(line(2).cost, 300, "3 at 1s")
eq(line(3).toBuy, 0, "enough held")
eq(line(3).cost, 0, "costs nothing")
eq(line(3).unit, nil, "and has no price")
eq(m.total, 9300, "the total to buy")
eq(m.unpriced, 0, "every line to buy priced")
eq(m.lines[1].id, 1, "to buy first")
eq(m.lines[3].id, 3, "held last")
AH_BUY[1] = nil
m = PS.materials({ { recipe = 10, count = 3 } }, recipeOf, price, function() return 0 end, 0.05)
eq(m.total, 300, "what has a price")
eq(m.unpriced, 1, "and how many lines have none")
AH_BUY[1] = 3000
-- A slot of choices: the cheapest choice.
RECIPES_BY_ID[12] = { output = 9, yield = 1, reagents = { { options = { 1, 2 }, count = 2 } } }
m = PS.materials({ { recipe = 12, count = 1 } }, recipeOf, price, function() return 0 end, 0.05)
eq(m.lines[1].id, 2, "the cheaper choice")
-- The bar's path marks stay clear of its labels.
eq(PV.markClear(200, 800, 80, 120), true, "a mark between the labels is drawn")
eq(PV.markClear(60, 800, 80, 120), false, "a mark under the left label is not")
eq(PV.markClear(700, 800, 80, 120), false, "a mark under the right label is not")
eq(PV.markClear(669, 800, 80, 120), true, "a mark just left of the right label is drawn")
eq(PV.markClear(20, 800, 0, 0), true, "no labels: every mark is drawn")
-- Cooldowns (gold-forever/addon#105) ----------------------------------------------------------------------------

local NOW = 1796817600
-- One recipe: the client's seconds left (nil where it cannot tell) and the ready-at last recorded.
local cd = PV.cooldown(7200, nil, NOW)
eq(cd and cd.ready, false, "on cooldown: not ready")
eq(cd and cd.left, 7200, "with the client's time left")
eq(PV.cooldown(0, nil, NOW), nil, "never seen on cooldown: no cooldown shown")
eq(PV.cooldown(nil, nil, NOW), nil, "unknown to the client and to the save: none")
eq(PV.cooldown(0, NOW - 5, NOW).ready, true, "a cooldown recipe whose time has come: ready")
eq(PV.cooldown(0, NOW + 100, NOW).ready, true, "the client says ready (a reset): ready")
eq(PV.cooldown(nil, NOW + 3600, NOW).left, 3600, "no client call: the recorded ready-at")
eq(PV.cooldown(nil, NOW - 1, NOW).ready, true, "no client call, the recorded time passed: ready")

-- Across this account's characters on this realm, soonest first.
local MOON, TRANS, SALT = 18560, 17187, 19566
-- Each character's known recipes as Professions.lua records them: a comma list a skill line.
local ann = { name = "Ann", realm = "Firemaw", region = "eu", cooldowns = { [MOON] = NOW + 9 * 3600, [TRANS] = NOW - 10 },
	prof = { [197] = { recipes = "18560,2385" }, [171] = { recipes = "17187" } } }
local chars = {
	a = ann,
	b = { name = "Bob", realm = "Firemaw", region = "eu", cooldowns = { [SALT] = NOW + 60, [MOON] = NOW - 99999 },
		prof = { [197] = { recipes = "18560" }, [171] = { recipes = "19566" } } },
	c = { name = "Cid", realm = "Gehennas", region = "eu", cooldowns = { [MOON] = NOW + 30 }, prof = { [197] = { recipes = "18560" } } },
	d = { name = "Dan", realm = "Firemaw", region = "eu" },
	e = { name = "Eve", realm = "Firemaw", region = "us", cooldowns = { [MOON] = NOW + 30 }, prof = { [197] = { recipes = "18560" } } },
}
local rows = PV.cooldowns(chars, ann, NOW)
local seen = {}
for _, x in ipairs(rows) do
	seen[#seen + 1] = string.format("%s:%d:%s", x.character, x.recipe, x.ready and "ready" or tostring(x.left))
end
eq(table.concat(seen, " "), "Ann:17187:ready Bob:18560:ready Bob:19566:60 Ann:18560:32400",
	"ready first (by name), then soonest; another realm's or region's character and one without cooldowns left out")
eq(rows[4].readyAt, NOW + 9 * 3600, "each with its ready-at")
eq(#PV.cooldowns(chars, nil, NOW), 0, "no character yet: none")

-- Only recipes the character knows (addon#114): a transmute shares its cooldown with the unlearned ones, and the
-- catalogue says each has one; each character from what it knows.
local NIGHT = 17559
local known = { name = "Kim", realm = "Firemaw", region = "eu", cooldowns = { [TRANS] = NOW + 600, [NIGHT] = NOW + 600 },
	prof = { [171] = { recipes = "17187" } } }
local other = { name = "Lou", realm = "Firemaw", region = "eu", cooldowns = { [NIGHT] = NOW + 900, [TRANS] = NOW + 900 },
	prof = { [171] = { recipes = "17559" } } }
local blank = { name = "Max", realm = "Firemaw", region = "eu", cooldowns = { [TRANS] = NOW + 300 } }
seen = {}
for _, x in ipairs(PV.cooldowns({ k = known, l = other, m = blank }, known, NOW)) do
	seen[#seen + 1] = x.character .. ":" .. x.recipe
end
eq(table.concat(seen, " "), "Kim:17187 Lou:17559",
	"a learned recipe's cooldown shown, an unlearned one's never; another character's from what it knows; none known, none shown")

-- Only real cooldowns (addon#112): a recipe the catalogue knows with no cooldown is none, whatever a save
-- recorded for it (an older addon took the global cooldown after a craft for one: Brown Linen Vest).
local VEST = 2385
local DATA = { recipes = { [197] = { { MOON, 14342, nil, { 14256, 2 }, "v", nil, nil, nil, 342000 }, { VEST, 2568, nil, { 2320, 1 }, "t", 45, 10, nil, nil } } } }
eq(PV.hasCooldown(DATA, MOON), true, "Mooncloth's cooldown, from the catalogue")
eq(PV.hasCooldown(DATA, VEST), false, "Brown Linen Vest has none")
eq(PV.hasCooldown(DATA, SALT), true, "a recipe the catalogue lacks: as the client recorded it")
eq(PV.hasCooldown(nil, VEST), true, "no catalogue (retail): as the client recorded it")
ann.cooldowns[VEST] = NOW - 5
seen = {}
for _, x in ipairs(PV.cooldowns({ a = ann }, ann, NOW, DATA)) do
	seen[#seen + 1] = tostring(x.recipe)
end
eq(table.concat(seen, " "), "17187 18560", "Brown Linen Vest's record is no cooldown: left out")

-- Guides (addon#115): a profession has one where the shipped planner data has its recipes; Smelting, Skinning,
-- Herbalism and Fishing have none, so no path will come for them. Without the data (retail), as before.
local GUIDES = { recipes = { [171] = {}, [197] = {} } }
eq(PV.guided(GUIDES, 171), true, "Alchemy: guided")
eq(PV.guided(GUIDES, 186), false, "Mining (Smelting): no guide")
eq(PV.guided(GUIDES, 393), false, "Skinning: no guide")
eq(PV.guided(nil, 186), true, "no planner data (retail): treated as guided, the companion's path may come")

return checks()
