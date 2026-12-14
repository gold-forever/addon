-- Professions.lua: each profession the window records holds spec, the spell ID of the specialization the
-- character knows in it (a Goblin or Gnomish Engineer, an Armorsmith or Weaponsmith and a Weaponsmith's
-- mastery, a Dragonscale, Elemental or Tribal Leatherworker), asked of the client's spell-known call; none known,
-- no spec.

local server = 1792517535
local ENGINEERING, BLACKSMITHING, LEATHERWORKING, TAILORING = 202, 164, 165, 197
local GOBLIN, GNOMISH, ARMORSMITH, WEAPONSMITH, HAMMERSMITH, TRIBAL = 20222, 20219, 9788, 9787, 17040, 10660

-- The open window's profession, and the spells the character knows.
local open, known = ENGINEERING, {}
C_TradeSkillUI = {
	GetAllRecipeIDs = function() return { open * 100 } end,
	GetRecipeInfo = function(id) return { name = "r" .. id, learned = true } end,
	GetRecipeSchematic = function() return nil end,
	GetBaseProfessionInfo = function() return { professionID = open, professionName = "p" .. open } end,
}
function IsPlayerSpell(id) return known[id] == true end

local me = { ref = 1, prof = {} }
local save = { characters = { ["Player-1-a"] = me }, catalogue = { recipes = {} } }
local handlers = {}
local ns = {
	on = function(event, _, fn)
		handlers[event] = handlers[event] or {}
		table.insert(handlers[event], fn)
	end,
	emit = function() end,
	throttle = function(_, _, fn) return fn end,
	module = function() end,
	commands = {},
	safely = function(_, fn, ...) return fn(...) end,
	me = function() return me end,
	db = function() return save end,
	now = function() return server end,
	catalogueItem = function() end,
}
loadEncode(ns)
assert(load(SOURCES["Professions.lua"], "@Professions.lua"))("GoldForever", ns)

-- The window of `line` opens, with `spells` known.
local function opens(line, spells)
	open, known = line, {}
	for _, id in ipairs(spells) do
		known[id] = true
	end
	for _, fn in ipairs(handlers.TRADE_SKILL_SHOW) do
		fn()
	end
	return me.prof[line]
end

-- A Goblin engineer.
local p = opens(ENGINEERING, { GOBLIN })
eq(p.spec, GOBLIN, "a Goblin engineer saves Goblin Engineer's spell")
eq(p.recipes, "20200", "beside the recipes")
eq(type(p.spec), "number", "as a number")

-- A Weaponsmith with a mastery knows both spells: the mastery is saved, as it needs Weaponsmith.
p = opens(BLACKSMITHING, { WEAPONSMITH, HAMMERSMITH })
eq(p.spec, HAMMERSMITH, "a Weaponsmith with a mastery saves the mastery")
eq(opens(BLACKSMITHING, { WEAPONSMITH }).spec, WEAPONSMITH, "a Weaponsmith without one saves Weaponsmith")
eq(opens(BLACKSMITHING, { ARMORSMITH }).spec, ARMORSMITH, "an Armorsmith saves Armorsmith")

-- None known: no spec, and one known before and unlearned goes.
eq(opens(LEATHERWORKING, {}).spec, nil, "a leatherworker with no specialization saves none")
eq(opens(LEATHERWORKING, { TRIBAL }).spec, TRIBAL, "a Tribal leatherworker saves Tribal's spell")
eq(opens(ENGINEERING, {}).spec, nil, "an engineer who unlearned Goblin Engineering saves none")

-- Another profession's specialization is not this one's, and a profession with none has no spec.
eq(opens(ENGINEERING, { GNOMISH, ARMORSMITH }).spec, GNOMISH, "each profession its own specialization")
eq(opens(TAILORING, { GOBLIN }).spec, nil, "a profession without specializations has none")

-- A client without a spell-known call cannot tell: what was saved stays.
IsPlayerSpell = nil
eq(opens(ENGINEERING, {}).spec, GNOMISH, "no spell-known call: the saved specialization stays")
function IsSpellKnown(id) return known[id] == true end
eq(opens(ENGINEERING, { GOBLIN }).spec, GOBLIN, "IsSpellKnown where IsPlayerSpell is missing")

return checks()
