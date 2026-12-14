-- Gold Forever: Professions, the levelling path in the game (design 018 decisions 4, 9–11): this character's
-- own plan, which the companion writes into its data file (DataFormat.lua's plans), placed at the
-- character's skill on the route the AH / vendor switch picks: the steps done, the current one and what is
-- left of it, what comes first (a rank, a recipe, a tool), the recipes to pin, the bar's marks and the
-- Path tab's lines. A plan worked out at a lower skill places the same way: steps under the skill are done.
-- Pure Lua with no game API (tests/professionspath_test.lua).

local _, ns = ...

local Path = {}
ns.ProfessionsPath = Path

local F = ns.DataFormat.field

local function plain(s)
	return string.lower((string.gsub(s or "", "%s", "")))
end

local function tableOf(t, key)
	local v = type(t) == "table" and t[key] or nil
	return type(v) == "table" and v or nil
end

-- The realm's plans: Forever's realm is "", a retail realm as the save spells it, in any case and without spaces.
local function realmPlans(plans, realm)
	if type(plans[realm]) == "table" then
		return plans[realm]
	end
	for key, byName in pairs(plans) do
		if type(key) == "string" and type(byName) == "table" and plain(key) == plain(realm) then
			return byName
		end
	end
end

-- This character's plan for a profession (its skill line), and why there is none: "absent" when the file
-- carries no plans (no companion, or one from before them), "none" when it has none for this one.
function Path.find(data, realm, name, line)
	local plans = tableOf(data, F.plans)
	if not plans then
		return nil, "absent"
	end
	local byName = realmPlans(plans, realm or "")
	local professions = tableOf(tableOf(byName, name), F.professions)
	local plan = tableOf(professions, line)
	if not plan then
		return nil, "none"
	end
	return plan
end

-- A plan's route, "auction" unless "vendor" is chosen; nil without one, or one without steps.
function Path.route(plan, route)
	local r = tableOf(plan, route == "vendor" and F.vendor or F.auction)
	return tableOf(r, F.steps) and r or nil
end

local function number(t, key)
	local v = t[key]
	return type(v) == "number" and v or nil
end

-- A route's steps in shape (from, to, recipe and crafts), out-of-shape ones left out.
local function steps(route)
	local out = {}
	for _, s in ipairs(route[F.steps]) do
		if type(s) == "table" and number(s, F.from) and number(s, F.to) and number(s, F.recipeId) and number(s, F.crafts) then
			out[#out + 1] = s
		end
	end
	return out
end

-- A step's materials another profession makes (DataFormat.lua's madeWith), those in shape: { itemId, count,
-- recipeId, skillLine, learn, on }, on the alt who makes it (nil when the character itself does); empty without any.
function Path.madeWith(step)
	local out = {}
	for _, m in ipairs(tableOf(step, F.madeWith) or {}) do
		if type(m) == "table" and number(m, F.itemId) and number(m, F.count) and number(m, F.recipeId) and number(m, F.skillLine) then
			out[#out + 1] = { itemId = m[F.itemId], count = m[F.count], recipeId = m[F.recipeId], skillLine = m[F.skillLine], learn = m[F.learn] == true,
				on = type(m[F.on]) == "string" and m[F.on] ~= "" and m[F.on] or nil }
		end
	end
	return out
end

-- What is left of a step from `skill`: its share of the step's points, from 0 to 1.
local function share(step, skill)
	local from, to = step[F.from], step[F.to]
	if skill <= from or to <= from then
		return 1
	end
	return (to - skill) / (to - from)
end

local function up(n, f)
	return n and math.ceil(n * f - 1e-9) or nil
end

local function round(n, f)
	return n and math.floor(n * f + 0.5) or nil
end

-- The route placed at `skill`: { steps = { { step, state = "done" | "current" | "later" } }, done, current and
-- next (indexes, nil past the end), and of the current step what is left: left (crafts), buyLeft (crafts to
-- buy for), cost and back, each in proportion to the points left of it. A step ends at its to: one whose
-- to the skill has reached is done.
function Path.place(route, skill)
	local placed = { steps = {}, done = 0 }
	for i, step in ipairs(steps(route)) do
		local state = "later"
		if step[F.to] <= skill then
			state = "done"
			placed.done = placed.done + 1
		elseif not placed.current then
			state = "current"
			placed.current = i
		elseif not placed.next then
			placed.next = i
		end
		placed.steps[i] = { step = step, state = state }
	end
	local current = placed.current and placed.steps[placed.current].step
	if current then
		local f = share(current, skill)
		placed.step = current
		placed.share = f
		placed.left = up(current[F.crafts], f)
		placed.buyLeft = up(number(current, F.buyCrafts) or current[F.crafts], f)
		placed.cost = round(number(current, F.cost), f)
		placed.back = round(number(current, F.back), f)
	end
	return placed
end

-- The rank to train first: at the rank's cap, the plan's rank trained there (nil when it names none).
local function training(route, skill, cap)
	if not cap or skill < cap then
		return nil
	end
	for _, rank in ipairs(tableOf(route, F.ranks) or {}) do
		if type(rank) == "table" and number(rank, F.at) and rank[F.at] <= skill and rank[F.at] >= cap then
			return { kind = "train", rank = rank, cost = number(rank, F.cost), level = number(rank, F.level) }
		end
	end
	return { kind = "train" }
end

local function purchase(kind, p)
	return { kind = kind, itemId = p[F.itemId], price = number(p, F.price), vendor = p[F.vendor] == true }
end

-- What comes before the current step's crafts, in order: the rank at its cap, the recipe from the trainer or
-- its recipe item when not yet learned, a tool not held. opts: skill, cap (the rank's, nil when unknown),
-- learned(recipe ID), held(item ID).
function Path.first(route, placed, opts)
	local out = {}
	local step = placed.step
	if not step then
		return out
	end
	out[#out + 1] = training(route, opts.skill, opts.cap)
	local learned = opts.learned(step[F.recipeId])
	if not learned and step[F.learn] then
		out[#out + 1] = { kind = "learn", recipeId = step[F.recipeId], cost = number(step, F.trainingCost) }
	elseif not learned and tableOf(step, F.buy) and number(step[F.buy], F.itemId) then
		out[#out + 1] = purchase("recipe", step[F.buy])
	end
	for _, tool in ipairs(tableOf(step, F.buyTools) or {}) do
		if type(tool) == "table" and number(tool, F.itemId) and (opts.held(tool[F.itemId]) or 0) == 0 then
			out[#out + 1] = purchase("tool", tool)
		end
	end
	return out
end

-- "+ Next path step": the current step's recipe and the crafts left to buy for; nil past the end.
function Path.nextCrafts(placed)
	if not placed.step then
		return nil
	end
	return { recipe = placed.step[F.recipeId], count = placed.buyLeft }
end

-- The recipes the list pins: the current step's, then those of the steps still to come, each once.
function Path.recipes(placed)
	local out, seen = {}, {}
	for _, s in ipairs(placed.steps) do
		local id = s.step[F.recipeId]
		if s.state ~= "done" and not seen[id] then
			seen[id] = true
			out[#out + 1] = id
		end
	end
	return out
end

-- The skill bar's marks: target, the current step's end (nil past the end); stops, each step's end.
function Path.marks(placed)
	local stops = {}
	for _, s in ipairs(placed.steps) do
		stops[#stops + 1] = s.step[F.to]
	end
	return { target = placed.step and placed.step[F.to] or nil, stops = stops }
end

-- The Path tab's lines, in skill order: { step, state }, a rank before the step it opens as { rank, state }
-- (done once trained: the cap past it, or the skill), the skill the route has no step for last as { gap }.
-- Under a step, each material another profession makes as { made = { itemId, count, recipeId, skillLine, learn, on },
-- step, state }, its count what is left of it on the current step, and when its recipe is learned from a trainer
-- first, a line { made, learn = true, step, state } under it.
function Path.lines(route, placed, cap)
	local out = {}
	local ranks = {}
	for _, rank in ipairs(tableOf(route, F.ranks) or {}) do
		if type(rank) == "table" and number(rank, F.at) then
			ranks[#ranks + 1] = rank
		end
	end
	local r = 1
	for _, s in ipairs(placed.steps) do
		while ranks[r] and ranks[r][F.at] <= s.step[F.from] do
			local rank = ranks[r]
			local trained = (cap and cap > rank[F.at]) or s.state == "done"
			out[#out + 1] = { rank = rank, state = trained and "done" or "later" }
			r = r + 1
		end
		out[#out + 1] = { step = s.step, state = s.state }
		for _, m in ipairs(Path.madeWith(s.step)) do
			if s.state == "current" and placed.share then
				m.count = up(m.count, placed.share)
			end
			out[#out + 1] = { made = m, step = s.step, state = s.state }
			if m.learn then
				out[#out + 1] = { made = m, learn = true, step = s.step, state = s.state }
			end
		end
	end
	-- A rank inside the last step: after it, while under the route's end.
	local to = number(route, F.to)
	while ranks[r] and (not to or ranks[r][F.at] < to) do
		local trained = cap and cap > ranks[r][F.at]
		out[#out + 1] = { rank = ranks[r], state = trained and "done" or "later" }
		r = r + 1
	end
	for _, gap in ipairs(tableOf(route, F.gaps) or {}) do
		if type(gap) == "table" and number(gap, F.from) then
			out[#out + 1] = { gap = gap, state = "later" }
		end
	end
	return out
end
