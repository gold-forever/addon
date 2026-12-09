-- Gold Forever: Professions, the path the addon works out itself (design 018, decisions 12–13): the shipped
-- catalogue (ProfessionsData.lua) read into the planner's shapes, the player's own prices made into the
-- planner's input (material prices as the server makes them, listing depths from the own scan), and a character's
-- plan on both routes in the shape the companion writes (DataFormat.lua's professionPlan), with own = true.
-- Pure Lua with no game API: the game's side is a price source (Tools/ProfessionsPlanning.lua).
--
-- A source: market(id) the auction value (nil without one), soldPerDay(id), listed(id), listings(id) (the own
-- scan's { unit, units, … } by unit price, nil without), cut, faction ("horde" or "alliance"), scannedAt.

local _, ns = ...

local Guide = ns.ProfessionsGuidePlan
local F = ns.DataFormat.field

local Own = {}
ns.ProfessionsOwnPlan = Own

local SOURCES = { t = "trainer", v = "vendor", u = "unknown" }
local SIDES = { h = "horde", a = "alliance" }
local EMPTY = {}

local function reagents(flat)
	local out = {}
	for i = 1, #flat, 2 do
		local item = flat[i]
		if type(item) == "table" then
			out[#out + 1] = { itemId = item[1], options = item, count = flat[i + 1] }
		else
			out[#out + 1] = { itemId = item, count = flat[i + 1] }
		end
	end
	return out
end

-- The shipped catalogue as the planner reads it: recipes (every profession's, in the catalogue's order), ranks[id],
-- items[id] { vendorBuy, vendorSell }, rankServices[line] and trainers[line]; lines[line] true for each profession.
function Own.catalogue(shipped)
	local recipes, ranks, items, lines = {}, {}, {}, {}
	for line, list in pairs(shipped.recipes or EMPTY) do
		lines[line] = true
		for _, row in ipairs(list) do
			local teach = row[8]
			recipes[#recipes + 1] = {
				id = row[1], skillLine = line, outputItemId = row[2], yield = row[3] or 1, reagents = reagents(row[4]), source = SOURCES[row[5]] or "unknown",
				trainingCost = row[6], requiredSkill = row[7], cooldownSeconds = row[9], random = row[16] or nil,
				teachingItem = teach and { itemId = teach[1], requiredSkill = teach[2], vendorPrice = teach[3], vendor = teach[4] and { side = SIDES[teach[4]] } or nil } or nil,
			}
			ranks[row[1]] = { orange = row[10], yellow = row[11], green = row[12], grey = row[13], skillUps = row[14] or 1, tools = row[15] }
		end
	end
	-- One order whatever pairs gives: by skill line, then the catalogue's.
	local order = {}
	for i, r in ipairs(recipes) do
		order[r] = i
	end
	table.sort(recipes, function(a, b)
		if a.skillLine ~= b.skillLine then
			return a.skillLine < b.skillLine
		end
		return order[a] < order[b]
	end)
	for id, row in pairs(shipped.items or EMPTY) do
		items[id] = { vendorBuy = row[1], vendorSell = row[2] }
	end
	local services, trainers = {}, {}
	for line, list in pairs(shipped.ranks or EMPTY) do
		services[line] = {}
		for i, s in ipairs(list) do
			services[line][i] = { rank = s[1], cost = s[2], level = s[3] }
		end
	end
	for line, list in pairs(shipped.trainers or EMPTY) do
		trainers[line] = {}
		for i, t in ipairs(list) do
			trainers[line][i] = { npcId = t[1], map = t[2], x = t[3], y = t[4], side = SIDES[t[5]] }
		end
	end
	return { recipes = recipes, ranks = ranks, items = items, rankServices = services, trainers = trainers, lines = lines }
end

-- The planner's input on `source`'s prices: prices[id] { market, soldPerDay, units } read as asked, materials at the
-- cheapest of a vendor, the auction house and crafting, each bought on the auction house with its own scan's depth.
-- pause: called now and then, as the planner's.
function Own.data(catalogue, source, pause)
	local none = {}
	local prices = setmetatable({}, { __index = function(t, id)
		if none[id] or type(id) ~= "number" then
			return nil
		end
		local market = source.market(id)
		if not market or market <= 0 then
			none[id] = true
			return nil
		end
		local stat = { market = market, soldPerDay = source.soldPerDay(id), units = source.listed(id) }
		rawset(t, id, stat)
		return stat
	end })
	local items = catalogue.items
	local materials = Guide.materials(catalogue.recipes, function(id)
		return items[id] and items[id].vendorBuy
	end, function(id)
		return prices[id] and prices[id].market or nil
	end)
	local n = 0
	for id, m in pairs(materials) do
		if m.pricedBy == "auction" then
			local listings = source.listings(id)
			m.depth = listings and Guide.depth(m, listings) or nil
		end
		n = n + 1
		if pause and n % 50 == 0 then
			pause()
		end
	end
	return { recipes = catalogue.recipes, ranks = catalogue.ranks, items = items, materials = materials, prices = prices, crowd = EMPTY,
		rankServices = catalogue.rankServices, trainers = catalogue.trainers, cut = source.cut, faction = source.faction }
end

-- A character's plan for the profession on `line` from start { from, cap, known (set) }, both routes, as the companion
-- writes one (DataFormat.lua's professionPlan), own = true: worked out here. nil for a profession not shipped.
function Own.plan(catalogue, data, line, start, now, scannedAt, pause)
	if not catalogue.lines[line] then
		return nil
	end
	local plan = { [F.skill] = start.from, [F.computedAt] = now, [F.scannedAt] = scannedAt, own = true }
	for _, route in ipairs(Guide.ROUTES) do
		plan[route == "auction" and F.auction or F.vendor] = Guide.route(Guide.plan(data, line, start, route, pause))
	end
	return plan
end
