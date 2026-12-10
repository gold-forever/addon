-- Gold Forever: Professions' column of tabs (design 018 decision 14, gold-forever/addon#106, #109): the Overview
-- first, then a tab a profession with a recipe window, the one shown marked; the other profession spells
-- (Disenchant, Fishing, the tracking) as buttons on the Overview, a tracking on marked active; what a change asks
-- of the secure buttons: built again only out of combat, the marks at once; and where the column goes as the
-- window moves.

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

-- Only the professions with a recipe window are tabs (addon#109, as the game's own window, K, has them); the
-- other spells are buttons on the Overview (Tabs.spells).
local tabs = Tabs.list(book(), { page = "overview" })
eq(keys(tabs), "overview, Smelting, Enchanting, Cooking", "the Overview, then the professions that open a window, in the game's order")
eq(tabs[2].kind, "open", "a profession's first spell opens it")
eq(tabs[2].icon, 1, "each tab has its spell's icon")
eq(tabs[2].profession .. " " .. tabs[2].skill .. "/" .. tabs[2].max, "Mining 120/150", "and its profession's skill, for the tooltip")

local spells = Tabs.spells(book(), {})
eq(keys(spells), "Disenchant, Find Minerals", "the Overview's buttons: the other spells, the tracking last")
eq(spells[1].kind, "spell", "Disenchant is a spell of its own")
eq(spells[2].kind, "tracking", "Find Minerals is tracking")
eq(spells[1].profession, "Enchanting", "Disenchant's profession")

local herbalist = { { line = 182, name = "Herbalism", skill = 40, max = 75, abilities = { { id = 2383, name = "Find Herbs", icon = 6, tracking = true } } } }
eq(keys(Tabs.list(herbalist, {})), "overview", "a gathering profession with only its tracking spell has no tab")
eq(keys(Tabs.spells(herbalist, {})), "Find Herbs", "its tracking is on the Overview")
eq(keys(Tabs.list({}, {})), "overview", "no profession spell: the Overview alone")
eq(#Tabs.spells({}, {}), 0, "and no button on it")
local angler = { { line = 356, name = "Fishing", skill = 50, max = 75, abilities = { { id = 7620, name = "Fishing" } } } }
eq(keys(Tabs.list(angler, {})), "overview", "Fishing casts a line and opens no window: no tab")
eq(Tabs.spells(angler, {})[1].kind, "spell", "a button on the Overview")
local passive = { { line = 171, name = "Alchemy", skill = 1, max = 75, abilities = { { id = 1, name = "Passive", passive = true }, { id = 2259, name = "Alchemy" } } } }
eq(keys(Tabs.list(passive, {})), "overview, Alchemy", "a passive spell has no tab, and does not count as the first")
eq(#Tabs.spells(passive, {}), 0, "nor a button")
local secondary = { { line = 185, name = "Cooking", abilities = { { id = 2550, name = "Cooking" } } },
	{ line = 356, name = "Fishing", abilities = { { id = 7620, name = "Fishing" } } },
	{ line = 129, name = "First Aid", abilities = { { id = 3273, name = "First Aid" } } } }
eq(keys(Tabs.list(secondary, {})), "overview, Cooking, First Aid", "Cooking and First Aid are tabs, Fishing is not")

-- The one shown, and a tracking on ---------------------------------------------------------------------------

eq(marked(Tabs.list(book(), { page = "overview" }), "current"), "overview", "on the Overview, it is marked")
eq(marked(Tabs.list(book(), { page = "overview", open = 333 }), "current"), "overview", "the Overview over a profession open behind it")
eq(marked(Tabs.list(book(), { page = "profession", open = 333 }), "current"), "Enchanting", "Enchanting open: its tab, not Disenchant")
eq(marked(Tabs.list(book(), { page = "profession", open = 186 }), "current"), "Smelting", "Smelting opens Mining: its tab")
eq(marked(Tabs.list(book(), { page = "profession", open = 999 }), "current"), "", "a profession without a tab: none marked")
eq(marked(Tabs.spells(book(), { tracking = { [2580] = true } }), "active"), "Find Minerals", "Find Minerals on: its button active")
eq(marked(Tabs.spells(book(), { tracking = { [13262] = true } }), "active"), "", "only a tracking button is ever active")
eq(marked(Tabs.list(book(), { tracking = { [2656] = true } }), "active"), "", "a tab never is")

-- The spellbook without its professions' spells (an older client): the General tab's, by their known IDs ------

local recorded = { [186] = { name = "Mining", skill = 80, max = 150 }, [333] = { name = "Enchanting", skill = 30, max = 75 } }
local general = { { id = 6603, name = "Attack" }, { id = 2580, name = "Find Minerals", icon = 2 }, { id = 13262, name = "Disenchant", icon = 4 },
	{ id = 7411, name = "Enchanting", icon = 3 }, { id = 2656, name = "Smelting", icon = 1 } }
local fromBook = Tabs.fromBook(general, recorded)
eq(keys(Tabs.list(fromBook, {})) .. "; " .. keys(Tabs.spells(fromBook, {})), "overview, Smelting, Enchanting; Disenchant, Find Minerals",
	"the known profession spells by profession, each profession's opening spell first; Attack is none")
local found = Tabs.list(fromBook, { page = "profession", open = 333 })
eq(marked(found, "current"), "Enchanting", "the opening spell found by its ID, whatever the book's order")
eq(found[2].skill, 80, "the skill from what the addon recorded")
eq(keys(Tabs.list(Tabs.fromBook(general, {}), {})), "overview, Smelting, Enchanting", "nothing recorded: the tabs still")

-- What a change asks of the secure buttons ---------------------------------------------------------------------

local built = Tabs.list(book(), { page = "overview" })
local plan = Tabs.plan(built, Tabs.list(book(), { page = "profession", open = 333 }), false)
eq(tostring(plan.build) .. " " .. tostring(plan.marks) .. " " .. tostring(plan.wait), "false true false", "another one shown: the marks only")
plan = Tabs.plan(built, Tabs.list(book(), { page = "profession", open = 333 }), true)
eq(tostring(plan.build) .. " " .. tostring(plan.marks) .. " " .. tostring(plan.wait), "false true false", "in combat too: marks are not secure")
plan = Tabs.plan(built, Tabs.list(book(), { page = "overview" }), false)
eq(tostring(plan.build) .. " " .. tostring(plan.marks) .. " " .. tostring(plan.wait), "false false false", "nothing changed: nothing")

local learned = book()
table.insert(learned, 3, { line = 171, name = "Alchemy", skill = 1, max = 75, abilities = { { id = 2259, name = "Alchemy", icon = 7 } } })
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

-- Where the column goes as the window moves (addon#109) ----------------------------------------------------------

-- The column is UIParent's child laid over the window (a secure button's parent or anchor would lock the window in
-- combat): each frame the window shows, it goes where the window's top left now is.
local to = Tabs.follow(nil, 100, 700, 1, false)
eq(to and (to.left .. "," .. to.top .. "," .. to.scale), "100,700,1", "never placed: placed where the window is")
eq(Tabs.follow(to, 100, 700, 1, false), nil, "the window where it was: nothing to do")
local dragged = Tabs.follow(to, 340, 520, 1, false)
eq(dragged and (dragged.left .. "," .. dragged.top), "340,520", "dragged: the column follows it, frame by frame")
eq(Tabs.follow(to, 100, 700, 0.8, false).scale, 0.8, "a new scale: at the window's scale")
eq(Tabs.follow(to, 340, 520, 1, true), nil, "in combat it cannot move: it waits for the fight's end")
eq(Tabs.follow(nil, nil, nil, 1, false), nil, "a window not laid out yet (just after a /reload): waits for its edges")

return checks()
