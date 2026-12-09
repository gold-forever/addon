-- The addon's Lua planner held to the site's (design 018, decision 12; gf#436): the same input, the site's audit
-- fixture (fixtures/skillPlan.audit.fixture.json, production's Tailoring, Blacksmithing, Leatherworking and Alchemy
-- on forever-EU-normal-horde, 2026-11-13), through ProfessionsGuidePlan.plan, against what the site's planner script
-- answered on it (fixtures/planner_answers.json, written by tools/planner-answers.mjs): every guide profession from a
-- new character on both routes, and characters part way up. Every field of every step, rank and recipe to buy.

local ns = {}
assert(load(SOURCES["DataFormat.lua"], "@DataFormat.lua"))("GoldForever", ns)
for _, file in ipairs({ "ProfessionsPlanPricing.lua", "ProfessionsPlanner.lua", "ProfessionsGuidePlan.lua" }) do
	assert(load(SOURCES[file], "@" .. file))("GoldForever_Professions", ns)
end
local Guide = ns.ProfessionsGuidePlan

local input = assert(load(FIXTURES["skillPlan.audit.fixture"]))()
local answers = assert(load(FIXTURES.planner_answers))()

local LINES = { alchemy = 171, blacksmithing = 164, cooking = 185, enchanting = 333, engineering = 202, ["first-aid"] = 129, leatherworking = 165, tailoring = 197 }
local NAMES = { [171] = "Alchemy", [164] = "Blacksmithing", [185] = "Cooking", [333] = "Enchanting", [202] = "Engineering", [129] = "First Aid", [165] = "Leatherworking", [197] = "Tailoring" }
local RANK_WORDS = { "Apprentice", "Journeyman", "Expert", "Artisan" }

-- The fixture as the planner reads it: plannerData (guidePlan.ts) with each map keyed by number.
local function byNumber(t)
	local out = {}
	for k, v in pairs(t) do
		out[tonumber(k)] = v
	end
	return out
end
local items = {}
for _, i in ipairs(input.items) do
	items[i.id] = i
end
local materials = {}
local depths = {}
for _, d in ipairs(input.depth) do
	depths[d.itemId] = d
end
for _, m in ipairs(input.materials) do
	m.depth = depths[m.itemId]
	materials[m.itemId] = m
end
local crowd = {}
for _, o in ipairs(input.odds) do
	crowd[o.recipeId] = crowd[o.recipeId] or {}
	table.insert(crowd[o.recipeId], o)
end
-- The trainers' rank services and places per profession, as tools/professions-data.mjs ships them (skillPlan.ts
-- teachesRank, teaches, professionTrainers).
local rankServices, trainers = {}, {}
for line, name in pairs(NAMES) do
	local services, places = {}, {}
	for _, t in ipairs(input.trainers) do
		local teaches = false
		for _, s in ipairs(t.services) do
			local ofLine
			if s.skillLine ~= nil then
				ofLine = s.skillLine == line
			else
				ofLine = s.skill == name
			end
			local rank = ofLine and s.teachesRank or nil
			if ofLine and not rank then
				for _, word in ipairs(RANK_WORDS) do
					if s.name:sub(1, #word + 1) == word .. " " then
						rank = string.lower(word)
					end
				end
			end
			if rank and s.cost ~= nil then
				services[#services + 1] = { rank = rank, cost = s.cost, level = s.level }
			end
			if s.skillLine ~= nil and s.skillLine == line or s.skillLine == nil and (s.skill == name or s.name:sub(-#name - 1) == " " .. name) then
				teaches = true
			end
		end
		if teaches and t.place then
			places[#places + 1] = { npcId = t.npcId, map = t.place.map, x = t.place.x, y = t.place.y, side = t.place.side }
		end
	end
	table.sort(places, function(a, b) return a.npcId < b.npcId end)
	rankServices[line], trainers[line] = services, places
end
local data = { recipes = input.recipes, ranks = byNumber(input.ranks), items = items, materials = materials, prices = byNumber(input.prices),
	crowd = crowd, rankServices = rankServices, trainers = trainers, cut = 0.05, faction = "horde" }

-- Where the Lua plan and the site's differ, each as "what: site / lua".
local diffs = {}
local function same(a, b)
	if type(a) == "number" and type(b) == "number" then
		return math.abs(a - b) <= 1e-6 * math.max(1, math.abs(a))
	end
	return a == b
end
local function check(what, site, mine)
	if not same(site, mine) then
		diffs[#diffs + 1] = string.format("%s: site %s / lua %s", what, tostring(site), tostring(mine))
	end
end
local function flag(x)
	return x == true or (type(x) == "table") or nil
end

local function compare(label, site, mine)
	for _, k in ipairs({ "from", "to", "cost", "back", "crafts", "training", "unpriced", "unpricedSteps" }) do
		check(label .. " " .. k, site[k], mine[k])
	end
	check(label .. " gaps", #site.gaps, #mine.gaps)
	for i, g in ipairs(site.gaps) do
		check(label .. " gap " .. i, g.from .. "-" .. g.to, mine.gaps[i] and (mine.gaps[i].from .. "-" .. mine.gaps[i].to))
	end
	check(label .. " steps", #site.steps, #mine.steps)
	for i, s in ipairs(site.steps) do
		local m = mine.steps[i] or {}
		local at = string.format("%s step %d (%s)", label, i, s.name)
		for _, k in ipairs({ "from", "to", "recipeId", "itemId", "crafts", "buyCrafts", "cost", "back", "sold", "perWeek", "trainingCost" }) do
			check(at .. " " .. k, s[k], m[k])
		end
		check(at .. " learn", s.learn == true, m.learn == true)
		check(at .. " tool", flag(s.tool), flag(m.tool))
		check(at .. " reagents", #s.reagents, #(m.reagents or {}))
		for j, r in ipairs(s.reagents) do
			local mr = (m.reagents or {})[j] or {}
			check(at .. " reagent " .. j, r.itemId .. "x" .. r.count, (mr.itemId or "?") .. "x" .. (mr.count or "?"))
		end
		check(at .. " buy", s.buy and (s.buy.itemId .. "@" .. s.buy.price .. (s.buy.vendor and "v" or "")),
			m.buy and (m.buy.itemId .. "@" .. m.buy.price .. (m.buy.vendor and "v" or "")))
		check(at .. " buyTools", #(s.buyTools or {}), #(m.buyTools or {}))
	end
	check(label .. " ranks", #site.ranks, #mine.ranks)
	for i, r in ipairs(site.ranks) do
		local m = mine.ranks[i] or {}
		for _, k in ipairs({ "rank", "at", "cost", "level" }) do
			check(label .. " rank " .. i .. " " .. k, r[k], m[k])
		end
		check(label .. " rank " .. i .. " classic", flag(r.classic), flag(m.classic))
	end
	check(label .. " recipesToBuy", #site.recipesToBuy, #mine.recipesToBuy)
	for i, b in ipairs(site.recipesToBuy) do
		local m = mine.recipesToBuy[i] or {}
		check(label .. " recipeToBuy " .. i, b.recipeId .. "@" .. b.at .. ":" .. b.itemId .. "@" .. b.price .. (b.vendor and "v" or ""),
			(m.recipeId or "?") .. "@" .. (m.at or "?") .. ":" .. (m.itemId or "?") .. "@" .. (m.price or "?") .. (m.vendor and "v" or ""))
	end
	local siteTrainers, myTrainers = {}, {}
	for _, t in ipairs(site.trainers) do
		siteTrainers[#siteTrainers + 1] = t.npcId
	end
	for _, t in ipairs(mine.trainers) do
		myTrainers[#myTrainers + 1] = t.npcId
	end
	check(label .. " trainers", table.concat(siteTrainers, ","), table.concat(myTrainers, ","))
end

local timings = {}
local planned = 0
for _, site in ipairs(answers.guides) do
	local line = LINES[site.profession]
	local t = os.clock()
	local mine = Guide.plan(data, line, nil, site.route)
	if #site.steps > 0 then
		timings[#timings + 1] = string.format("%s %s %.0f ms", site.profession, site.route, (os.clock() - t) * 1000)
	end
	compare(site.profession .. " " .. site.route, site, mine)
	planned = planned + 1
end
for i, start in ipairs(answers.starts) do
	local known = {}
	for _, id in ipairs(start.known) do
		known[id] = true
	end
	for _, site in ipairs(answers.characters[i].plans) do
		local mine = Guide.plan(data, start.skillLine, { from = start.from, cap = start.cap, known = known }, site.route)
		compare(start.key .. " " .. site.route, site, mine)
		planned = planned + 1
	end
end
eq(planned, 28, "every answer planned: 16 guides, 6 starts on 2 routes")
print("  planned on fengari: " .. table.concat(timings, ", "))
if #diffs > 0 then
	print("  " .. table.concat(diffs, "\n  ", 1, math.min(#diffs, 60)))
end
eq(#diffs, 0, "the Lua planner answers as the site's on every shared input")

-- The plan as the companion writes it: the shape ProfessionsPath reads.
local route = Guide.route(Guide.plan(data, 171, nil, "auction"))
eq(route.to, 300, "the route's end")
eq(#route.steps, 20, "its steps")
eq(route.steps[1].recipeId, 1245250, "a step's recipe")
eq(route.steps[1].learn, nil, "a flag only when true")
eq(route.ranks[2].rank, "Expert", "the ranks")
eq(route.recipesToBuy[4].vendor, true, "a recipe a vendor sells: vendor = true")

return checks()
