-- Gold Forever: Professions, the tabs along the window's left edge (design 018 decision 14, addon#109): the
-- Overview first, then a tab a profession with a recipe window, the one shown marked; the profession's other
-- spells (Disenchant, Fishing, Find Minerals) are buttons on the Overview, a tracking on marked active.
-- The tabs are secure buttons, which change only out of combat: plan says what a change asks of them.
-- Pure Lua with no game API, so it is unit-tested outside the client (tests/professiontabs_test.lua).

local _, ns = ...

local Tabs = {}
ns.ProfessionsTabs = Tabs

local KIND_ORDER = { open = 1, spell = 2, tracking = 3 }
local FISHING = 356 -- a profession whose spell opens no window: it casts a line

-- An older client's spellbook lists a profession's spells under General: those known, by spell ID, with their
-- profession's skill line; kind "open" for the one that opens its window.
local function ranks(line, ids, kind)
	local out = {}
	for _, id in ipairs(ids) do
		out[id] = { line = line, kind = kind or "open" }
	end
	return out
end

Tabs.KNOWN = {}
for _, set in ipairs({
	ranks(171, { 2259, 3101, 3464, 11611 }), -- Alchemy
	ranks(164, { 2018, 3100, 3538, 9785 }), -- Blacksmithing
	ranks(333, { 7411, 7412, 7413, 13920 }), -- Enchanting
	ranks(333, { 13262 }, "spell"), -- Disenchant
	ranks(202, { 4036, 4037, 4038, 12656 }), -- Engineering
	ranks(165, { 2108, 3104, 3811, 10662 }), -- Leatherworking
	ranks(197, { 3908, 3909, 3910, 12180 }), -- Tailoring
	ranks(185, { 2550, 3102, 3413, 18260 }), -- Cooking
	ranks(129, { 3273, 3274, 7924, 10846 }), -- First Aid
	ranks(186, { 2656 }), -- Smelting
	ranks(186, { 2580 }, "tracking"), -- Find Minerals
	ranks(182, { 2383 }, "tracking"), -- Find Herbs
	ranks(FISHING, { 7620, 7731, 7732, 18248 }, "spell"), -- Fishing
}) do
	for id, known in pairs(set) do
		Tabs.KNOWN[id] = known
	end
end

-- The professions as list takes them, from the General tab's spells ({ id, name, icon }) of an older client:
-- the known ones by profession, in the order first seen, each profession's opening spell first. recorded:
-- the addon's own record by skill line ({ name, skill, max }), for the tooltips.
function Tabs.fromBook(spells, recorded)
	local out, byLine = {}, {}
	for _, s in ipairs(spells) do
		local known = Tabs.KNOWN[s.id]
		if known then
			local prof = byLine[known.line]
			if not prof then
				local r = recorded and recorded[known.line] or {}
				prof = { line = known.line, name = r.name, skill = r.skill, max = r.max, abilities = {} }
				byLine[known.line] = prof
				out[#out + 1] = prof
			end
			local ability = { id = s.id, name = s.name, icon = s.icon, tracking = known.kind == "tracking" }
			table.insert(prof.abilities, known.kind == "open" and 1 or #prof.abilities + 1, ability)
		end
	end
	return out
end

-- Every profession spell the character knows, each { key, spell, name, icon, kind ("open", "spell" or "tracking"),
-- line, profession, skill, max, current, active }, ordered by kind, then in the game's order.
local function allSpells(professions, opts)
	local spells = {}
	for p, prof in ipairs(professions or {}) do
		local opener = prof.line ~= FISHING
		for a, ability in ipairs(prof.abilities or {}) do
			if not ability.passive then
				local kind = ability.tracking and "tracking" or opener and "open" or "spell"
				if kind == "open" then
					opener = false
				end
				spells[#spells + 1] = { key = ability.id, spell = ability.id, name = ability.name, icon = ability.icon, kind = kind,
					line = prof.line, profession = prof.name, skill = prof.skill, max = prof.max, order = p * 100 + a,
					current = kind == "open" and opts.page == "profession" and prof.line == opts.open,
					active = kind == "tracking" and (opts.tracking or {})[ability.id] == true }
			end
		end
	end
	table.sort(spells, function(a, b)
		if a.kind ~= b.kind then
			return KIND_ORDER[a.kind] < KIND_ORDER[b.kind]
		end
		return a.order < b.order
	end)
	for _, t in ipairs(spells) do
		t.order = nil
	end
	return spells
end

-- The tabs, as the game's own window (K) has them (addon#109): { key = "overview", current } first, then a tab a
-- profession with a recipe window (its spell of kind "open"). professions: the spellbook's, in the game's order,
-- each { line, name, skill, max, abilities = { { id, name, icon, tracking, passive } } }. opts.page: "overview"
-- or "profession"; opts.open: the open profession's skill line; opts.tracking: { [spell] = true } for the
-- tracking on.
function Tabs.list(professions, opts)
	opts = opts or {}
	local out = { { key = "overview", current = opts.page ~= "profession" } }
	for _, t in ipairs(allSpells(professions, opts)) do
		if t.kind == "open" then
			out[#out + 1] = t
		end
	end
	return out
end

-- The Overview's buttons: the other profession spells (Disenchant, Fishing), then the tracking (Find Minerals),
-- shaped as list's tabs; a tracking on is active.
function Tabs.spells(professions, opts)
	local out = {}
	for _, t in ipairs(allSpells(professions, opts or {})) do
		if t.kind ~= "open" then
			out[#out + 1] = t
		end
	end
	return out
end

-- The spells on the buttons, in order: what only a build out of combat changes.
local function secure(tabs)
	local keys = {}
	for i, t in ipairs(tabs) do
		keys[i] = tostring(t.key)
	end
	return table.concat(keys, ",")
end

local DRAWN = { "current", "active", "name", "icon", "skill", "max", "profession" }

local function drawnAlike(a, b)
	for i, t in ipairs(a) do
		for _, field in ipairs(DRAWN) do
			if t[field] ~= b[i][field] then
				return false
			end
		end
	end
	return true
end

-- What going from the tabs `built` (nil: none yet) to `wanted` asks: build (the buttons set again, now), marks
-- (what they show drawn again, now: not secure, so in combat too), wait (the build after the fight).
function Tabs.plan(built, wanted, inCombat)
	if built and secure(built) == secure(wanted) then
		return { build = false, marks = not drawnAlike(built, wanted), wait = false }
	end
	if inCombat then
		return { build = false, marks = built ~= nil, wait = true }
	end
	return { build = true, marks = false, wait = false }
end

-- Where the column goes (addon#109): the window's top left and scale now, as { left, top, scale }, when the column
-- `placed` there last is elsewhere; nil when it is there, the window is not laid out yet, or in combat (it waits
-- for the fight's end). Called each frame: nothing is made while nothing moves.
function Tabs.follow(placed, left, top, scale, inCombat)
	if inCombat or type(left) ~= "number" or type(top) ~= "number" then
		return nil
	end
	if placed and placed.left == left and placed.top == top and placed.scale == scale then
		return nil
	end
	return { left = left, top = top, scale = scale }
end
