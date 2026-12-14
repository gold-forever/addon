-- Gold Forever: Professions, what the profession window shows (design 018): a recipe's colour and its odds
-- of a skill point, a craft's profit by route (the auction house after its cut, or a vendor: design 016
-- decision 20), the recipe list's groups and order in each mode and tab, the skill bar, the batch bar and Create all's count.
-- Pure Lua with no game API, so it is unit-tested outside the client (tests/professions_test.lua).

local _, ns = ...
local L = ns.L

local View = {}
ns.ProfessionsView = View

-- The skill-up colours, from always a point to none; "none" is a recipe under its orange rank.
View.COLOURS = { "orange", "yellow", "green", "grey" }

-- The client's word for a recipe's difficulty (Enum.TradeskillRelativeDifficulty: Optimal, Medium, Easy,
-- Trivial) as a colour.
local DIFFICULTY = { [0] = "orange", [1] = "yellow", [2] = "green", [3] = "grey" }

-- A recipe's colour at `skill`: from its ranks ({ orange, yellow, green, grey }) where known, else from the
-- client's difficulty; nil without either.
-- Whether a path mark at `x` on a bar `width` wide stays clear of the bar's labels: the left one `left` wide
-- and the right one `right` wide, each 6 from its edge, with `pad` either side. A mark under a label is not
-- drawn, so the label stays readable.
function View.markClear(x, width, left, right, pad)
	pad = pad or 4
	if left and left > 0 and x <= 6 + left + pad then return false end
	if right and right > 0 and x >= width - 6 - right - pad then return false end
	return true
end

function View.colour(skill, ranks, difficulty)
	if ranks and ranks.orange and ranks.yellow and ranks.green and ranks.grey and skill then
		if skill < ranks.orange then
			return "none"
		elseif skill < ranks.yellow then
			return "orange"
		elseif skill < ranks.green then
			return "yellow"
		elseif skill < ranks.grey then
			return "green"
		end
		return "grey"
	end
	return DIFFICULTY[difficulty]
end

-- The chance a craft gives a point: certain at orange, none at grey or under the recipe's rank; at yellow
-- and green (grey - skill) / (grey - yellow) when the ranks are known, else unknown (nil).
function View.chance(colour, skill, ranks)
	if colour == "orange" then
		return 1
	elseif colour == "grey" or colour == "none" then
		return 0
	elseif not colour or not (ranks and ranks.yellow and ranks.grey and ranks.grey > ranks.yellow and skill) then
		return nil
	end
	return math.max(0, math.min(1, (ranks.grey - skill) / (ranks.grey - ranks.yellow)))
end

local ODDS = {
	orange = L["always a point"],
	yellow = L["likely a point"],
	green = L["sometimes a point"],
	grey = L["no more points"],
	none = L["skill too low"],
}

-- The odds as a player reads them: a percentage between certain and none when known, else the colour's word.
function View.odds(colour, chance)
	if chance and chance > 0 and chance < 1 then
		return string.format(L["%d%% a point"], math.floor(chance * 100 + 0.5))
	end
	return ODDS[colour]
end

local function minus(a, b)
	return a and b and a - b or nil
end

-- A recipe's quote (Crafting.quote) with what the craft brings back by route: "auction", its market value
-- after the cut; "vendor", what a vendor pays (price.vendor). A random result (or one that can fail) has
-- no sale and no profit, only its reagents' cost.
function View.quote(recipe, price, stock, cut, route, random)
	local q = ns.Crafting.quote(recipe, price, stock, cut)
	if random then
		q.revenue = nil
	elseif route == "vendor" then
		local paid = price.vendor(recipe.output)
		q.revenue = paid and math.floor(paid * recipe.yield + 0.5) or nil
	end
	q.profit = minus(minus(q.revenue, q.cash), q.ownedValue)
	return q
end

-- Most profitable first, an unknown profit last, then by name.
local function byProfit(a, b)
	if a.profit ~= b.profit then
		if a.profit == nil or b.profit == nil then
			return b.profit == nil
		end
		return a.profit > b.profit
	end
	return (a.name or "") < (b.name or "")
end

local function shown(recipe, tab, query)
	if tab == "learned" and not recipe.learned or tab == "unlearned" and recipe.learned then
		return false
	end
	return not query or query == "" or string.find(string.lower(recipe.name or ""), string.lower(query), 1, true) ~= nil
end

-- The path's recipes, in its order, out of `pool`; the rest stay in it.
local function pathGroup(pool, path)
	local at = {}
	for i, id in ipairs(path) do
		at[id] = at[id] or i
	end
	local pinned, rest = {}, {}
	for _, recipe in ipairs(pool) do
		if at[recipe.id] then
			pinned[#pinned + 1] = recipe
		else
			rest[#rest + 1] = recipe
		end
	end
	table.sort(pinned, function(a, b)
		return at[a.id] < at[b.id]
	end)
	return pinned, rest
end

local function byColour(pool)
	local groups = {}
	for _, key in ipairs(View.COLOURS) do
		groups[#groups + 1] = { key = key, recipes = {} }
	end
	groups[#groups + 1] = { key = "none", recipes = {} }
	local index = {}
	for i, g in ipairs(groups) do
		index[g.key] = i
	end
	for _, recipe in ipairs(pool) do
		local g = groups[index[recipe.colour or "none"]]
		g.recipes[#g.recipes + 1] = recipe
	end
	return groups
end

-- By type (the client's category), the type with the most profitable recipe first.
local function byCategory(pool)
	local groups, index = {}, {}
	for _, recipe in ipairs(pool) do
		local key = recipe.category or ""
		if not index[key] then
			groups[#groups + 1] = { key = key, recipes = {} }
			index[key] = #groups
		end
		local g = groups[index[key]]
		g.recipes[#g.recipes + 1] = recipe
	end
	for _, g in ipairs(groups) do
		table.sort(g.recipes, byProfit)
		g.profit, g.name = g.recipes[1].profit, g.key
	end
	table.sort(groups, byProfit)
	return groups
end

-- The recipe list in groups ({ key, recipes }), none empty. recipes: { id, name, colour, profit, learned,
-- category }. opts: mode ("level" or "craft"), tab ("learned", "unlearned" or "all"), query (part of a
-- name, any case), path (recipe IDs in the levelling path's order: pinned on top while levelling, among
-- learned recipes). Levelling groups orange to grey, then those without a colour; crafting groups by type.
-- Each group most profitable first.
function View.groups(recipes, opts)
	local pool = {}
	for _, recipe in ipairs(recipes) do
		if shown(recipe, opts.tab, opts.query) then
			pool[#pool + 1] = recipe
		end
	end
	local groups
	if opts.mode == "level" then
		local pinned
		if opts.path and opts.tab ~= "unlearned" then
			pinned, pool = pathGroup(pool, opts.path)
		end
		table.sort(pool, byProfit)
		groups = byColour(pool)
		if pinned then
			table.insert(groups, 1, { key = "path", recipes = pinned })
		end
	else
		groups = byCategory(pool)
	end
	local out = {}
	for _, g in ipairs(groups) do
		if #g.recipes > 0 then
			out[#out + 1] = g
		end
	end
	return out
end

-- How many recipes are learned, and how many not.
function View.counts(recipes)
	local learned, unlearned = 0, 0
	for _, recipe in ipairs(recipes) do
		if recipe.learned then
			learned = learned + 1
		else
			unlearned = unlearned + 1
		end
	end
	return learned, unlearned
end

-- The window's mode: the one chosen (levelling at first), only crafting at the profession's maximum.
-- Whether a profession has a levelling guide (addon#115): the shipped planner data (ProfessionsData) has its
-- recipes. Without the data (retail) it may, as the companion's path may come.
function View.guided(data, line)
	return not (data and data.recipes) or data.recipes[line] ~= nil
end

function View.mode(wanted, skill, top)
	if skill and top and skill >= top then
		return "craft"
	end
	return wanted or "level"
end

-- The skill bar: the skill out of the rank's cap the game reports (150/150 is full, 150/225 two thirds),
-- out of the profession's maximum without one. cap: the rank's, named while below the maximum.
function View.bar(skill, cap, top)
	skill = skill or 0
	local rank = cap and cap > 0 and math.min(cap, top) or top
	local named = rank < top and rank or nil
	return { value = math.min(skill, rank), max = rank, cap = named, maxed = skill >= top, atCap = named ~= nil and skill >= named }
end

-- Whether a path mark at skill `at` is drawn on the bar (View.bar): still ahead, and not past the rank's cap.
function View.markOnBar(at, bar)
	return at > bar.value and at <= bar.max
end

-- How a recipe's name is coloured: ("skill", its skill-up colour) while levelling, ("quality", its item's
-- quality) while crafting, the colour where the quality is unknown.
function View.tint(mode, colour, quality)
	if mode == "craft" and quality then
		return "quality", quality
	end
	return "skill", colour
end

local ICONS = "Interface\\Icons\\"
-- Each profession's own icon by its skill line, for a client that gives none.
View.PROFESSION_ICON = {
	[129] = ICONS .. "Spell_Holy_SealOfSacrifice", -- First Aid
	[164] = ICONS .. "Trade_BlackSmithing",
	[165] = ICONS .. "Trade_LeatherWorking",
	[171] = ICONS .. "Trade_Alchemy",
	[182] = ICONS .. "Spell_Nature_NatureTouchGrow", -- Herbalism
	[185] = ICONS .. "INV_Misc_Food_15", -- Cooking
	[186] = ICONS .. "Trade_Mining",
	[197] = ICONS .. "Trade_Tailoring",
	[202] = ICONS .. "Trade_Engineering",
	[333] = ICONS .. "Trade_Engraving", -- Enchanting
	[356] = ICONS .. "Trade_Fishing",
	[393] = ICONS .. "INV_Misc_Pelt_Wolf_01", -- Skinning
	[755] = ICONS .. "INV_Misc_Gem_01", -- Jewelcrafting
	[773] = ICONS .. "INV_Inscription_Tradeskill01",
}

-- Each profession's apprentice spell by its skill line: its name is the profession's, in the client's language.
View.PROFESSION_SPELL = {
	[129] = 3273, -- First Aid
	[164] = 2018, -- Blacksmithing
	[165] = 2108, -- Leatherworking
	[171] = 2259, -- Alchemy
	[185] = 2550, -- Cooking
	[186] = 2575, -- Mining
	[197] = 3908, -- Tailoring
	[202] = 4036, -- Engineering
	[333] = 7411, -- Enchanting
	[356] = 7620, -- Fishing
	[393] = 8613, -- Skinning
	[755] = 25229, -- Jewelcrafting
	[773] = 45357, -- Inscription
}

-- A profession's icon: the client's (a file ID or path; 0 is none), else its own by its line; nil without.
function View.professionIcon(line, fromClient)
	if fromClient and fromClient ~= 0 and fromClient ~= "" then
		return fromClient
	end
	return View.PROFESSION_ICON[line]
end

-- The profession the window draws (addon#107): the client's read, but one it gives while it updates (none, or
-- the same profession without a name) leaves the last read standing, so the header stays filled through a craft.
function View.steady(last, read)
	if not read then
		return last
	end
	if last and read.line == last.line and (read.name or "") == "" then
		return last
	end
	return read
end

-- How many crafts Create all makes (addon#107): the client's count when above 0; else what the bags make, the
-- fewest crafts any reagent ({ id, needed }) covers. Forever's client can give 0 or a stale count with the
-- reagents in the bags. held(id): the bags' count.
function View.craftable(available, reagents, held)
	if available and available > 0 then
		return available
	end
	local fewest
	for _, r in ipairs(reagents or {}) do
		local n = math.floor((held(r.id) or 0) / r.needed)
		fewest = math.min(fewest or n, n)
	end
	return fewest or 0
end

-- What a recipe in the list makes now (addon#112): 0 when not learned or on cooldown, else as Create all counts.
function View.makeable(r, held)
	if not r.learned or (r.cooldown and not r.cooldown.ready) then
		return 0
	end
	return View.craftable(r.available, r.quote and r.quote.lines, held)
end

-- The list's " xN" after a recipe's name, as the game's window shows it; nothing at 0.
function View.listCount(n)
	return n > 0 and (" x" .. n) or ""
end

-- A reagent's HAVE (addon#112): the bags' count over the need, not capped at it, and whether it covers it.
function View.have(bags, needed)
	bags = bags or 0
	return bags .. "/" .. needed, bags >= needed
end

-- The batch bar's dividers are drawn up to this many crafts; a bigger batch is a bar alone, to stay readable.
View.MAX_DIVIDERS = 60

-- The batch bar (addon#108): a segment a craft of batch ({ done, total, each: the last cast's ms }), the
-- current cast ({ start, finish } in ms, nil between crafts) filling its own at `now`. value: the segments
-- filled; dividers: lines between segments; left: seconds the batch has left (the cast's left plus the crafts
-- after it at its time), nil before a cast has told the time.
function View.batchBar(batch, cast, now)
	local total = batch.total
	local done = math.min(batch.done, total)
	local after, each, value, castLeft = total - done, batch.each, done, 0
	if cast and after > 0 then
		each = math.max(0, cast.finish - cast.start)
		local fill = each > 0 and (now - cast.start) / each or 1
		value = done + math.max(0, math.min(1, fill))
		castLeft = math.max(0, cast.finish - now)
		after = after - 1
	end
	return {
		done = done,
		total = total,
		value = value,
		dividers = total <= View.MAX_DIVIDERS and total - 1 or 0,
		left = each and (castLeft + after * each) / 1000 or nil,
	}
end

-- A time left as the batch bar shows it: mm:ss, h:mm:ss from an hour; a part second as the next whole one.
function View.clock(seconds)
	if not seconds then
		return ""
	end
	local s = math.ceil(seconds)
	local h, m = math.floor(s / 3600), math.floor(s % 3600 / 60)
	if h > 0 then
		return string.format("%d:%02d:%02d", h, m, s % 60)
	end
	return string.format("%02d:%02d", m, s % 60)
end

-- The padding each of a row of tabs gets (labels `widths` wide, `gap` apart) to fit `room`: `pad` where it
-- fits, less where not, never under `least`.
function View.fitTabs(widths, room, gap, pad, least)
	local labels = 0
	for _, w in ipairs(widths) do
		labels = labels + w
	end
	local spare = room - labels - gap * math.max(0, #widths - 1)
	return math.max(least, math.min(pad, math.floor(spare / math.max(1, #widths))))
end

-- Today's best craft: the learned recipe with the most profit; gear(recipe) leaves gear out, its price
-- one for every quality. Nil without a profitable one.
function View.best(recipes, gear)
	local best
	for _, recipe in ipairs(recipes) do
		if recipe.learned and recipe.profit and recipe.profit > 0 and not (gear and gear(recipe)) and (not best or recipe.profit > best.profit) then
			best = recipe
		end
	end
	return best
end

-- A recipe's cooldown (gold-forever/addon#105): { ready } or { ready = false, left }, nil for a recipe not
-- known to have one. left: the client's seconds until it can be crafted again (nil where it cannot tell);
-- readyAt: when it was last recorded ready again (Cooldowns.lua, server time). The client's word wins.
function View.cooldown(left, readyAt, now)
	if left and left > 0 then
		return { ready = false, left = left }
	end
	if not readyAt then
		return nil
	end
	if left or readyAt <= now then
		return { ready = true }
	end
	return { ready = false, left = readyAt - now }
end

-- Each recipe's cooldown seconds in the catalogue (ProfessionsData), false for none; built once a catalogue.
local COOLDOWN = 9 -- the recipe row's field
local cooldownOf = setmetatable({}, { __mode = "k" })

-- Whether a recipe has a cooldown: false where the catalogue knows it with none (addon#112: a save may hold one an
-- older addon recorded from the global cooldown after a craft), else true, as the client recorded it.
function View.hasCooldown(data, recipe)
	if not (data and data.recipes) then
		return true
	end
	local index = cooldownOf[data]
	if not index then
		index = {}
		for _, rows in pairs(data.recipes) do
			for _, row in ipairs(rows) do
				index[row[1]] = row[COOLDOWN] ~= nil
			end
		end
		cooldownOf[data] = index
	end
	return index[recipe] ~= false
end

-- The recipes a character knows, as a set: each skill line's comma list in the save (Professions.lua).
local function knownRecipes(c)
	local known = {}
	for _, p in pairs(c.prof or {}) do
		for id in string.gmatch(p.recipes or "", "%d+") do
			known[tonumber(id)] = true
		end
	end
	return known
end

-- The cooldowns of `me`'s account on its realm: { character, recipe, readyAt, ready, left }, ready first,
-- then soonest. characters: the save's, each with its cooldowns (recipe ID -> ready-at) and its known recipes;
-- data: the catalogue, whose recipes without a cooldown are left out (View.hasCooldown). Only recipes the
-- character knows (addon#114): the client gives an unlearned transmute the shared cooldown of a learned one.
function View.cooldowns(characters, me, now, data)
	local out = {}
	if not me then
		return out
	end
	for _, c in pairs(characters) do
		if c.realm == me.realm and c.region == me.region then
			local known = knownRecipes(c)
			for recipe, readyAt in pairs(c.cooldowns or {}) do
				if known[recipe] and View.hasCooldown(data, recipe) then
					out[#out + 1] = { character = c.name or "?", recipe = recipe, readyAt = readyAt, ready = readyAt <= now,
						left = math.max(0, readyAt - now) }
				end
			end
		end
	end
	table.sort(out, function(a, b)
		local at, bt = math.max(a.readyAt, now), math.max(b.readyAt, now)
		if at ~= bt then
			return at < bt
		end
		if a.character ~= b.character then
			return a.character < b.character
		end
		return a.recipe < b.recipe
	end)
	return out
end

-- The same for the character playing, from the save.
function View.accountCooldowns(now)
	return View.cooldowns(ns.db().characters, ns.me(), now, ns.ProfessionsData)
end
