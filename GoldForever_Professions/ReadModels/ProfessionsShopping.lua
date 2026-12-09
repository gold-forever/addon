-- Gold Forever: Professions, the shopping list (design 018 decision 7): several crafts, each with its own
-- amount, and the materials they need in all, minus what the character holds. The list is the core's
-- craft queue ({ { recipe, count } }, CraftPlanner.lua), so the auction panel's Buy tab buys from it and a
-- craft takes one off it. Pure Lua with no game API (tests/professions_test.lua).

local _, ns = ...

local Shopping = {}
ns.ProfessionsShopping = Shopping

local function find(list, recipe)
	for i, x in ipairs(list) do
		if x.recipe == recipe then
			return i, x
		end
	end
end

-- Removes a craft from the list.
function Shopping.remove(list, recipe)
	local i = find(list, recipe)
	if i then
		table.remove(list, i)
	end
end

-- Sets a craft's amount (a number, or what was typed); none or under removes it, and a typed amount that
-- is no number changes nothing.
function Shopping.set(list, recipe, n)
	n = tonumber(n)
	if not n then
		return
	end
	n = math.floor(n)
	if n <= 0 then
		Shopping.remove(list, recipe)
		return
	end
	local _, x = find(list, recipe)
	if x then
		x.count = n
	else
		list[#list + 1] = { recipe = recipe, count = n }
	end
end

-- One more or fewer (`by`) of a craft on the list, never under one.
function Shopping.change(list, recipe, by)
	local _, x = find(list, recipe)
	if x then
		x.count = math.max(1, x.count + by)
	end
end

local function none()
	return 0
end

-- What the list needs in all: { lines = { { id, need, held, toBuy, unit, from, cost } }, total, unpriced }.
-- recipeOf(id) gives a recipe's reagents (a slot of choices takes its cheapest choice: Crafting.choice);
-- held(id) what the character holds. A line still to buy costs toBuy at the cheaper of a vendor and the
-- auction house (unit, from); one fully held costs nothing. total adds what has a price, unpriced counts the
-- lines to buy that have none. Lines to buy first, then by item.
function Shopping.materials(list, recipeOf, price, held, cut)
	local Crafting = ns.Crafting
	local need = Crafting.queueReagents(list, recipeOf, function(slot)
		return Crafting.choice(slot, price, held, cut).id
	end)
	local lines, total, unpriced = {}, 0, 0
	for id, n in pairs(need) do
		local have = math.min(n, held(id) or 0)
		local line = { id = id, need = n, held = have, toBuy = n - have, cost = 0 }
		if line.toBuy > 0 then
			local bought = Crafting.choice({ options = { id }, count = line.toBuy }, price, none, cut)
			line.unit, line.from, line.cost = bought.unit, bought.from, bought.cash
			if line.cost then
				total = total + line.cost
			else
				unpriced = unpriced + 1
			end
		end
		lines[#lines + 1] = line
	end
	table.sort(lines, function(a, b)
		if (a.toBuy > 0) ~= (b.toBuy > 0) then
			return a.toBuy > 0
		end
		return a.id < b.id
	end)
	return { lines = lines, total = total, unpriced = unpriced }
end
