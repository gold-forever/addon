-- Gold Forever: Professions' bottom tabs (design 018 decision 14, gold-forever/addon#106): the Overview first,
-- then a tab a profession spell the character knows (the professions that open a window, then their other
-- spells such as Disenchant, then the tracking spells), the one shown marked, a tracking on marked active;
-- and what a change asks of the secure buttons: built again only out of combat, the marks at once.

local ns = {}
assert(load(SOURCES["ProfessionsTabs.lua"], "@ProfessionsTabs.lua"))("GoldForever_Professions", ns)
local Tabs = ns.ProfessionsTabs

-- The spellbook's professions in the game's order (GetProfessions): Mining, Enchanting, Cooking.
local function book()
	return {
		{ line = 186, name = "Mining", skill = 120, max = 150, abilities = {
			{ id = 2656, name = "Smelting", icon = 1 },
			{ id = 2580, name = "Find Minerals", icon = 2, tracking = true },
		} },
		{ line = 333, name = "Enchanting", skill = 101, max = 150, abilities = {
			{ id = 7412, name = "Enchanting", icon = 3 },
			{ id = 13262, name = "Disenchant", icon = 4 },
		} },
		{ line = 185, name = "Cooking", skill = 60, max = 75, abilities = { { id = 2550, name = "Cooking", icon = 5 } } },
	}
end

local function keys(tabs)
	local out = {}
	for _, t in ipairs(tabs) do out[#out + 1] = t.spell and t.name or t.key end
	return table.concat(out, ", ")
end

local function marked(tabs, flag)
	local out = {}
	for _, t in ipairs(tabs) do
		if t[flag] then out[#out + 1] = t.spell and t.name or t.key end
	end
	return table.concat(out, ", ")
end

-- Which spells, in which order ----------------------------------------------------------------------------

local tabs = Tabs.list(book(), { page = "overview" })
eq(keys(tabs), "overview, Smelting, Enchanting, Cooking, Disenchant, Find Minerals",
	"the Overview, the professions that open a window, their other spells, the tracking last")
eq(tabs[2].kind, "open", "a profession's first spell opens it")
eq(tabs[5].kind, "spell", "Disenchant is a spell of its own")
eq(tabs[6].kind, "tracking", "Find Minerals is tracking")
eq(tabs[2].icon, 1, "each tab has its spell's icon")
eq(tabs[2].profession .. " " .. tabs[2].skill .. "/" .. tabs[2].max, "Mining 120/150", "and its profession's skill, for the tooltip")
eq(tabs[5].profession, "Enchanting", "Disenchant's profession")

local herbalist = { { line = 182, name = "Herbalism", skill = 40, max = 75, abilities = { { id = 2383, name = "Find Herbs", icon = 6, tracking = true } } } }
eq(keys(Tabs.list(herbalist, {})), "overview, Find Herbs", "a gathering profession with only its tracking spell")
eq(keys(Tabs.list({}, {})), "overview", "no profession spell: the Overview alone")
local angler = { { line = 356, name = "Fishing", skill = 50, max = 75, abilities = { { id = 7620, name = "Fishing" } } } }
eq(Tabs.list(angler, {})[2].kind, "spell", "Fishing casts a line and opens no window: a spell of its own")
local passive = { { line = 171, name = "Alchemy", skill = 1, max = 75, abilities = { { id = 1, name = "Passive", passive = true }, { id = 2259, name = "Alchemy" } } } }
eq(keys(Tabs.list(passive, {})), "overview, Alchemy", "a passive spell has no tab, and does not count as the first")

-- The one shown, and a tracking on ---------------------------------------------------------------------------

eq(marked(Tabs.list(book(), { page = "overview" }), "current"), "overview", "on the Overview, it is marked")
eq(marked(Tabs.list(book(), { page = "overview", open = 333 }), "current"), "overview", "the Overview over a profession open behind it")
eq(marked(Tabs.list(book(), { page = "profession", open = 333 }), "current"), "Enchanting", "Enchanting open: its tab, not Disenchant")
eq(marked(Tabs.list(book(), { page = "profession", open = 186 }), "current"), "Smelting", "Smelting opens Mining: its tab")
eq(marked(Tabs.list(book(), { page = "profession", open = 999 }), "current"), "", "a profession without a tab: none marked")
eq(marked(Tabs.list(book(), { tracking = { [2580] = true } }), "active"), "Find Minerals", "Find Minerals on: its tab active")
eq(marked(Tabs.list(book(), { tracking = { [2656] = true } }), "active"), "", "only a tracking tab is ever active")

-- The spellbook without its professions' spells (an older client): the General tab's, by their known IDs ------

local recorded = { [186] = { name = "Mining", skill = 80, max = 150 }, [333] = { name = "Enchanting", skill = 30, max = 75 } }
local general = { { id = 6603, name = "Attack" }, { id = 2580, name = "Find Minerals", icon = 2 }, { id = 13262, name = "Disenchant", icon = 4 },
	{ id = 7411, name = "Enchanting", icon = 3 }, { id = 2656, name = "Smelting", icon = 1 } }
local fromBook = Tabs.fromBook(general, recorded)
eq(keys(Tabs.list(fromBook, {})), "overview, Smelting, Enchanting, Disenchant, Find Minerals",
	"the known profession spells by profession, each profession's opening spell first; Attack is none")
local found = Tabs.list(fromBook, { page = "profession", open = 333 })
eq(marked(found, "current"), "Enchanting", "the opening spell found by its ID, whatever the book's order")
eq(found[2].skill, 80, "the skill from what the addon recorded")
eq(keys(Tabs.list(Tabs.fromBook(general, {}), {})), "overview, Smelting, Enchanting, Disenchant, Find Minerals", "nothing recorded: the tabs still")

-- What a change asks of the secure buttons ---------------------------------------------------------------------

local built = Tabs.list(book(), { page = "overview" })
local plan = Tabs.plan(built, Tabs.list(book(), { page = "profession", open = 333 }), false)
eq(tostring(plan.build) .. " " .. tostring(plan.marks) .. " " .. tostring(plan.wait), "false true false", "another one shown: the marks only")
plan = Tabs.plan(built, Tabs.list(book(), { page = "profession", open = 333 }), true)
eq(tostring(plan.build) .. " " .. tostring(plan.marks) .. " " .. tostring(plan.wait), "false true false", "in combat too: marks are not secure")
plan = Tabs.plan(built, Tabs.list(book(), { page = "overview" }), false)
eq(tostring(plan.build) .. " " .. tostring(plan.marks) .. " " .. tostring(plan.wait), "false false false", "nothing changed: nothing")

local learned = book()
table.insert(learned[1].abilities, 2, { id = 2575, name = "Mining Journal", icon = 7 })
plan = Tabs.plan(built, Tabs.list(learned, {}), false)
eq(tostring(plan.build) .. " " .. tostring(plan.wait), "true false", "a spell more out of combat: built again now")
plan = Tabs.plan(built, Tabs.list(learned, {}), true)
eq(tostring(plan.build) .. " " .. tostring(plan.marks) .. " " .. tostring(plan.wait), "false true true",
	"a spell more in combat: the buttons stay as they are, their marks change, the build waits for the fight's end")
plan = Tabs.plan(nil, Tabs.list(book(), {}), true)
eq(tostring(plan.build) .. " " .. tostring(plan.wait), "false true", "never built, in combat: waits")
local icon = book()
icon[3].abilities[1].icon = 99
plan = Tabs.plan(built, Tabs.list(icon, {}), true)
eq(tostring(plan.build) .. " " .. tostring(plan.marks) .. " " .. tostring(plan.wait), "false true false",
	"a new icon or skill, in combat: drawn at once, the same spells on the same buttons")

return checks()
