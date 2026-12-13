-- The preview's scenarios: what the character has and does before the picture is taken. Each sets the game
-- (game.lua) and plays the addon's own way there: a profession opened, a slash command typed, a craft queued.
--
-- The recipes' skill ranks are not in the site's public data: ORANGE below is each recipe's orange rank as
-- the scenarios assume it (WoW Classic's, approximately), and the client's difficulty is worked out from it
-- (yellow 15 points on, green 30, grey 45). How a recipe is learned is likewise written here.

local ORANGE = {
	[1245250] = 1, [4508] = 13, [2329] = 15, [1251735] = 20, [1250793] = 40, [1250788] = 45, [3230] = 50, [1250779] = 55,
	[2334] = 65, [1251736] = 75, [7836] = 80, [1250794] = 85, [8240] = 90, [1244646] = 110, [1251731] = 110, [3177] = 130,
	[1250789] = 125, [1244647] = 155, [6624] = 150, [3451] = 170, [11449] = 185, [7259] = 190, [1249632] = 235, [11461] = 235,
	[17551] = 250, [26277] = 260, [1231583] = 275, [17571] = 280, [17573] = 285, [17635] = 300, [25146] = 300,
}

local function difficulty(orange, skill)
	local d = skill - orange
	if d < 15 then
		return 0
	elseif d < 30 then
		return 1
	elseif d < 45 then
		return 2
	end
	return 3
end

local TRAINER = "|cffffd100Trainer:|r Lilyssia Nightbreeze, Stormwind City\n|cffffd100Cost:|r 50|TInterface\\MoneyFrame\\UI-SilverIcon:0:0:2:0|t"
local VENDOR = "|cffffd100Vendor:|r Ulthir, Darnassus\n|cffffd100Cost:|r 1|TInterface\\MoneyFrame\\UI-GoldIcon:0:0:2:0|t 80|TInterface\\MoneyFrame\\UI-SilverIcon:0:0:2:0|t"

-- Alchemy at `skill`: every recipe whose orange rank it has reached is learned (but `unlearned`), the rest
-- not, each with how it is learned; `available` how many the bags make.
local function alchemy(skill, unlearned, available)
	local recipes = {}
	for id, orange in pairs(ORANGE) do
		local learned = orange <= skill and not (unlearned and unlearned[id])
		recipes[id] = { learned = learned, difficulty = difficulty(orange, skill), available = available and available[id] or 0,
			source = not learned and (orange >= 230 and VENDOR or TRAINER) or nil }
	end
	return { line = 171, name = "Alchemy", skill = skill, max = skill < 75 and 75 or skill < 150 and 150 or skill < 225 and 225 or 300, recipes = recipes }
end

local function some(profession, data, skill)
	local recipes = {}
	for id, r in pairs(data.recipes) do
		if r.profession == profession then recipes[id] = { learned = true, difficulty = 3 } end
	end
	return recipes
end

-- File IDs of the professions' icons, as GetProfessionInfo gives them.
local ICON = { [171] = 136240, [197] = 136249, [333] = 136244, [186] = 136248 }

local function professions(G, list)
	G.professions = {}
	for _, p in ipairs(list) do
		G.professions[#G.professions + 1] = { line = p.line, name = p.name, skill = p.skill, max = p.max, icon = ICON[p.line], spells = p.spells }
	end
end

-- The bags and bank: a few herbs and vials, as a levelling alchemist carries them.
local function stock(G)
	G.bags = { [2447] = 14, [2449] = 9, [765] = 6, [3371] = 12, [785] = 3, [2452] = 2 }
	G.bank = { [765] = 20, [2450] = 4, [3372] = 5 }
end

-- The companion's levelling plan for this character's Alchemy (DataFormat.lua's plans), worked out at 65:
-- the client is Forever, so its realm is "". Steps, costs and the recipe items are made up but shaped as
-- the server writes them; the names are the client's.
local function step(from, to, recipe, item, crafts, extra)
	local s = { from = from, to = to, recipeId = recipe, itemId = item, crafts = crafts, buyCrafts = math.ceil(crafts * 1.15),
		reagents = {}, cost = crafts * 900, back = crafts * 700, sold = "week" }
	for k, v in pairs(extra or {}) do s[k] = v end
	return s
end

local function plan(G, ns, name)
	local route = function(steps, cost, back)
		return { to = 300, cost = cost, back = back, crafts = 0, training = 55000,
			ranks = { { rank = "Expert", at = 150, cost = 5000, level = 10 }, { rank = "Artisan", at = 225, cost = 50000, level = 35 } },
			trainers = { { npcId = 1386, map = 1453, x = 46.4, y = 79.5 } }, steps = steps }
	end
	GoldForever_Prices.plans = { [""] = { [name or ns.me().name] = { market = "forever-EU-normal-alliance", professions = { [171] = { skill = 65, computedAt = GetServerTime() - 600,
		auction = route({
			step(65, 80, 2334, 2458, 18),
			step(80, 100, 7836, 6370, 22, { learn = true, trainingCost = 500 }),
			step(100, 130, 8240, 6662, 34, { buy = { itemId = 6663, price = 2400 } }),
			step(130, 150, 3177, 3389, 24),
			step(150, 185, 6624, 5634, 40, { buy = { itemId = 5642, price = 1800, vendor = true } }),
			step(185, 225, 3451, 3826, 45),
			step(225, 300, 11449, 8949, 90),
		}, 310000, 352000),
		vendor = route({
			step(65, 110, 2334, 2458, 52, { back = 52 * 25 }),
			step(110, 150, 1244646, 247240, 46, { back = 46 * 60 }),
			step(150, 300, 6624, 5634, 170, { buy = { itemId = 5642, price = 1800, vendor = true }, back = 170 * 150 }),
		}, 290000, 41000),
	} } } } }
end

local S = {}

S.overview = {
	title = "Professions overview (/gf prof)",
	play = function(G, ns)
		stock(G)
		local alch = alchemy(300)
		local tail = { line = 197, name = "Tailoring", skill = 150, max = 150, recipes = some("Tailoring", G.data) }
		local ench = { line = 333, name = "Enchanting", skill = 112, max = 225, recipes = some("Enchanting", G.data) }
		professions(G, { alch, tail, ench })
		for _, p in ipairs({ tail, ench, alch }) do
			G.openProfession(p)
			G.closeProfession()
		end
		G.slash("/gf prof")
	end,
}

S.levelling = {
	title = "Alchemy at 77, Levelling",
	play = function(G, ns)
		stock(G)
		local alch = alchemy(77, nil, { [2334] = 4, [1251736] = 2, [3230] = 2 })
		professions(G, { alch })
		ns.settings("professions", {}).mode = "level"
		G.openProfession(alch)
		ns.ProfessionWindow.choose(2334)
	end,
}

-- Levelling with the character's own path, on each route (the AH / vendor switch).
local function levellingPath(route, tab, skill, unlearned, cap)
	return function(G, ns)
		stock(G)
		plan(G, ns)
		local alch = alchemy(skill or 77, unlearned, { [2334] = 4, [1251736] = 2, [3230] = 2 })
		alch.max = cap or alch.max
		professions(G, { alch })
		ns.settings("professions", {}).mode = "level"
		ns.settings("professions", {}).route = route
		ns.settings("professions", {}).tab = tab or "learned"
		G.openProfession(alch)
	end
end

S.path = { title = "Alchemy at 77 with its path, AH route", play = levellingPath("auction") }
S.pathVendor = { title = "Alchemy at 77 with its path, vendor route", play = levellingPath("vendor") }
-- At 112, past the plan's skill (65): the steps below it done and dimmed, the current one part way through.
S.pathTab = { title = "Alchemy at 112, the Path tab", play = levellingPath("auction", "path", 112) }

-- At 150, Expert's cap, the next step's recipe not learned: train Expert and buy the recipe first.
S.pathTrain = { title = "Alchemy at its cap 150: train, buy the recipe, then the step", play = levellingPath("auction", "learned", 150, { [6624] = true }, 150) }

-- The bar filled to the rank's cap (gold-forever/addon#105): Alchemy 150/150 full, to train; 150/225 two thirds.
S.cap150 = { title = "Alchemy 150 at Expert's cap 150: the bar full", play = levellingPath("auction", "learned", 150, nil, 150) }
S.cap225 = { title = "Alchemy 150 with Artisan bought (225): two thirds", play = levellingPath("auction", "learned", 150, nil, 225) }

-- Plans in the file, none for this character: the strip says the companion brings it.
S.noPlan = {
	title = "Alchemy at 77, no plan for this character",
	play = function(G, ns)
		stock(G)
		plan(G, ns, "Someone")
		local alch = alchemy(77)
		professions(G, { alch })
		ns.settings("professions", {}).mode = "level"
		G.openProfession(alch)
	end,
}

S.crafting = {
	title = "Alchemy at 300, Crafting",
	play = function(G, ns)
		stock(G)
		local alch = alchemy(300, nil, { [1250779] = 1 })
		professions(G, { alch })
		ns.settings("professions", {}).mode = "craft"
		G.openProfession(alch)
		ns.ProfessionWindow.choose(17571)
	end,
}

S.unlearned = {
	title = "Alchemy at 150, unlearned recipes",
	play = function(G, ns)
		stock(G)
		local alch = alchemy(150, { [7836] = true, [8240] = true })
		professions(G, { alch })
		ns.settings("professions", {}).mode = "level"
		ns.settings("professions", {}).tab = "unlearned"
		G.openProfession(alch)
		ns.ProfessionWindow.choose(1244647)
	end,
}

-- Crafts queued from the window, as "Add to shopping list" queues them (the core's craft queue opens too),
-- then the shopping list opened; `apart`: dragged beside the profession window, as a player would.
local function shopping(apart)
	return function(G, ns)
		stock(G)
		local alch = alchemy(120)
		professions(G, { alch })
		if apart then
			ns.settings("professions", {}).places = { shopping = { point = { "CENTER", "CENTER", 690, 40 } } }
		end
		G.openProfession(alch)
		for _, q in ipairs({ { 2334, 6 }, { 1251736, 4 }, { 3230, 3 }, { 1244646, 10 }, { 8240, 2 } }) do
			ns.ProfessionsShopping.set(ns.queueList(), q[1], q[2])
			ns.emit("queueChanged", "added")
		end
		G.wait(1)
		ns.ProfessionsShoppingList.toggle()
	end
end

S.shopping = { title = "Shopping list, several crafts queued", play = shopping(true) }

-- The shopping list where it first opens: beside the profession window.
S.overlap = { title = "Shopping list where it first opens", play = shopping(false) }

-- No companion: no data file. With a full scan of the character's own auction house (the fixture's prices as its
-- listings: half the units at the market value, half a fifth over), the addon works out the path itself
-- (ProfessionsPlanning) and says the companion's is better; without one, the strip asks for a scan.
local function ownScan(G, ns)
	local rows = {}
	for id, p in pairs(G.data.prices) do
		local units = math.max(2, math.floor(p.soldPerDay / 10))
		rows[#rows + 1] = string.format("%d,%d,%d,1;%d,%d,%d,1", id, p.market, math.ceil(units / 2), id, math.floor(p.market * 1.2), math.floor(units / 2))
	end
	table.insert(ns.db().scans, { t = GetServerTime() - 1800, kind = "full", market = ns.market(string.lower(ns.me().faction or "?")), rows = { table.concat(rows, ";") } })
	ns.scanVersion = (ns.scanVersion or 0) + 1
	ns.emit("scanSaved")
end

local function ownPath(tab, withScan)
	return function(G, ns)
		GoldForever_Prices = nil
		stock(G)
		if withScan then
			ownScan(G, ns)
		end
		local alch = alchemy(77, nil, { [2334] = 4, [1251736] = 2, [3230] = 2 })
		professions(G, { alch })
		ns.settings("professions", {}).mode = "level"
		ns.settings("professions", {}).route = "auction"
		ns.settings("professions", {}).tab = tab or "learned"
		G.openProfession(alch)
		G.wait(5) -- worked out over frames
	end
end

S.ownPath = { title = "Alchemy at 77, no companion, a scan: the path worked out in the game", play = ownPath("learned", true) }
S.ownPathTab = { title = "Alchemy at 77, no companion, a scan: the Path tab", play = ownPath("path", true) }
S.noScan = { title = "Alchemy at 77, no companion and no scan", play = ownPath("learned", false) }

-- Tailoring opened in ours, then the game's window chosen, ours again and the game's again
-- (gold-forever/addon#104): the game's window where it was, its button back to ours above it.
S.blizzard = {
	title = "Tailoring in the game's window after switching back",
	play = function(G, ns)
		stock(G)
		local tail = { line = 197, name = "Tailoring", skill = 150, max = 150, recipes = some("Tailoring", G.data) }
		professions(G, { tail })
		ns.settings("professions", {}).blizzard = false
		G.openProfession(tail)
		for _, blizzard in ipairs({ true, false, true }) do
			ns.ProfessionsTakeover.useBlizzard(blizzard)
			G.wait(1)
		end
	end,
}

-- A cooldown recipe 9h 35m from ready (gold-forever/addon#105): its row dimmed with the clock, its details
-- in red; while levelling at 290 and while crafting at 300.
local COOLING = 9 * 3600 + 35 * 60 + 20
local function cooldown(skill, mode)
	return function(G, ns)
		stock(G)
		local alch = alchemy(skill, nil, { [25146] = 2 })
		alch.recipes[25146].cooldown, alch.recipes[25146].learned, alch.recipes[25146].source = COOLING, true, nil
		professions(G, { alch })
		ns.settings("professions", {}).mode = mode
		G.openProfession(alch)
		ns.ProfessionWindow.choose(25146)
	end
end
S.cooldownLevel = { title = "Alchemy at 290, a transmute on cooldown, Levelling", play = cooldown(290, "level") }
S.cooldownCraft = { title = "Alchemy at 300, a transmute on cooldown, Crafting", play = cooldown(300, "craft") }

-- /gf prof with the account's cooldowns on this realm: this character's transmute, and two others' (one
-- ready, one in four days); a character on another realm left out, and a recipe none of them knows (addon#114).
S.overviewCooldowns = {
	title = "Professions overview with the account's cooldowns",
	play = function(G, ns)
		stock(G)
		local alch = alchemy(300)
		alch.recipes[25146].cooldown = COOLING
		local tail = { line = 197, name = "Tailoring", skill = 150, max = 150, recipes = some("Tailoring", G.data) }
		professions(G, { alch, tail })
		for _, p in ipairs({ tail, alch }) do
			G.openProfession(p)
			G.closeProfession()
		end
		local me, now = ns.me(), GetServerTime()
		G.spells[18560], G.spells[19566] = "Mooncloth", "Salt Shaker"
		local chars = ns.db().characters
		chars["Player-1-b"] = { ref = 90, name = "Moonweaver", realm = me.realm, region = me.region, cooldowns = { [18560] = now - 600 },
			prof = { [197] = { recipes = "18560" } } }
		chars["Player-1-c"] = { ref = 91, name = "Saltbeard", realm = me.realm, region = me.region, cooldowns = { [19566] = now + 4 * 86400 - 3600 },
			prof = { [202] = { recipes = "19566" } } }
		chars["Player-2-d"] = { ref = 92, name = "Elsewhere", realm = "Another", region = me.region, cooldowns = { [18560] = now + 60 },
			prof = { [197] = { recipes = "18560" } } }
		chars["Player-1-e"] = { ref = 93, name = "Unlearned", realm = me.realm, region = me.region, cooldowns = { [17187] = now + 60 },
			prof = { [171] = { recipes = "2330" } } }
		G.slash("/gf prof")
	end,
}

-- The column of tabs (gold-forever/addon#106, #107): an alchemist and miner who cooks, with Find Minerals on. Their
-- spells as the professions' spellbook lists them; icons as the client gives them (a file ID, or a path the preview draws).
local function tabbed(G, alch)
	alch.spells = { { id = 11611, name = "Alchemy", icon = 136240 } }
	local mining = { line = 186, name = "Mining", skill = 120, max = 150, recipes = {}, spells = {
		{ id = 2656, name = "Smelting", icon = "Interface\\Icons\\Spell_Fire_FlameBlades" }, { id = 2580, name = "Find Minerals", icon = "Interface\\Icons\\Spell_Nature_Earthquake", tracking = true } } }
	local cooking = { line = 185, name = "Cooking", skill = 60, max = 75, recipes = {}, spells = { { id = 2550, name = "Cooking", icon = "Interface\\Icons\\INV_Misc_Food_15" } } }
	professions(G, { alch, mining, cooking })
	G.tracking[2580] = true
	return mining, cooking
end

S.tabs = {
	title = "Alchemy at 77 with the column of tabs: Alchemy shown, Find Minerals on",
	play = function(G, ns)
		stock(G)
		local alch = alchemy(77, nil, { [2334] = 4 })
		tabbed(G, alch)
		ns.settings("professions", {}).mode = "level"
		G.openProfession(alch)
		ns.ProfessionWindow.choose(2334)
	end,
}

-- /gf prof with no profession open: the window on its Overview tab, the tabs along it.
S.overviewTab = {
	title = "/gf prof: the window on the Overview tab",
	play = function(G, ns)
		stock(G)
		local alch = alchemy(300)
		local mining, cooking = tabbed(G, alch)
		for _, p in ipairs({ mining, cooking, alch }) do
			G.openProfession(p)
			G.closeProfession()
		end
		G.fire("SKILL_LINES_CHANGED") -- the skills of every profession the game lists, recorded
		G.wait(3)
		G.slash("/gf prof")
	end,
}

-- Create all with the client's count at 0 (addon#107): the count the bags make, 14 Peacebloom, 9 Silverleaf
-- (2 a craft) and 12 Empty Vials: 4.
S.createAll = {
	title = "Alchemy at 77: Create all from the bags when the client says 0",
	play = function(G, ns)
		stock(G)
		local alch = alchemy(77)
		professions(G, { alch })
		ns.settings("professions", {}).mode = "level"
		G.openProfession(alch)
		ns.ProfessionWindow.choose(2334)
	end,
}

-- A batch on the batch bar (addon#108): Alchemy at 77, Elixir of Minor Fortitude chosen, `n` crafted of
-- `total` at 2 s a craft, the next half cast; the bar under the skill bar, the bar and the strip steady.
local function batch(total, n)
	return function(G, ns)
		stock(G)
		local alch = alchemy(77, nil, { [2334] = total })
		professions(G, { alch })
		ns.settings("professions", {}).mode = "level"
		G.openProfession(alch)
		ns.ProfessionWindow.choose(2334)
		ns.ProfessionWindow.craft(total)
		for i = 1, n do
			local now = GetTime()
			G.cast = { spell = 2334, start = now, finish = now + 2 }
			G.fire("UNIT_SPELLCAST_START", "player", "Cast-" .. i, 2334)
			G.wait(2)
			G.fire("UNIT_SPELLCAST_SUCCEEDED", "player", "Cast-" .. i, 2334)
			G.fire("UNIT_SPELLCAST_STOP", "player", "Cast-" .. i, 2334)
		end
		local now = GetTime()
		G.cast = { spell = 2334, start = now - 1, finish = now + 1 }
		G.fire("UNIT_SPELLCAST_START", "player", "Cast-next", 2334)
	end
end

S.batchBar = { title = "Alchemy at 77: 23 of 33 crafted, the 24th half cast", play = batch(33, 23) }
S.batchOne = { title = "Alchemy at 77: Create of 1, half cast", play = batch(1, 0) }
S.batchForty = { title = "Alchemy at 77: Create all of 40, 12 crafted", play = batch(40, 12) }

-- An enchant (addon#109): Enchanting at 225, Enchant Boots - Stamina chosen. It makes no item: its reagents, what
-- the bags make and the cost, "—" for the sale and the profit. The recipe is the client's, not in the site's
-- crafts list (it lists those that make an item): 5 Vision Dust, as the game asks (Classic's).
S.enchant = {
	title = "Enchanting at 225: Enchant Boots - Stamina, an enchant's reagents",
	play = function(G, ns)
		G.data.recipes[13836] = { name = "Enchant Boots - Stamina", profession = "Enchanting", icon = "Interface\\Icons\\Spell_Holy_GreaterHeal",
			yield = 1, reagents = { { 11137, 5 } } }
		G.bags, G.bank = { [11137] = 12 }, { [11137] = 4 }
		local recipes = some("Enchanting", G.data)
		recipes[13836].difficulty = 0
		local ench = { line = 333, name = "Enchanting", skill = 225, max = 300, recipes = recipes,
			spells = { { id = 13920, name = "Enchanting", icon = 136244 }, { id = 13262, name = "Disenchant", icon = "Interface\\Icons\\INV_Enchant_Disenchant" } } }
		professions(G, { ench })
		ns.settings("professions", {}).mode = "level"
		G.openProfession(ench)
		ns.ProfessionWindow.choose(13836)
		G.wait(0.5) -- the path's rod named once the client has loaded it
	end,
}

-- Gold Forever: Auction House (a concept) -------------------------------------------------------------------
-- The auction house window turned on (/gf ahwindow), opened at the auction house in place of the game's. The
-- character's own scans of this market: today's 12 minutes ago (the fixture's prices as listings, half the
-- units at the market value and half a fifth over, and a few deals below), and two older ones a day apart for
-- the price line. Live books answer each search a moment later; the bags, books and auctions are made up.

local AH_DEALS = { [3820] = 80, [13466] = 240, [14342] = 280000, [7080] = 30000, [14344] = 14000, [8846] = 3000 }

local function ahScan(G, ns, ago, factor, deals)
	local rows = {}
	for id, p in pairs(G.data.prices) do
		local units = math.max(2, math.floor(p.soldPerDay / 10))
		-- Each item's price spread around its market value (0.8 to 1.22 of it), so the verdicts differ.
		local m = math.floor(p.market * factor * (0.8 + (id % 7) * 0.07))
		rows[#rows + 1] = string.format("%d,%d,%d,1;%d,%d,%d,1", id, m, math.ceil(units / 2), id, math.floor(m * 1.2), math.floor(units / 2))
		if deals and deals[id] then
			rows[#rows + 1] = string.format("%d,%d,%d,1", id, deals[id], 4)
		end
	end
	table.insert(ns.db().scans, { t = GetServerTime() - ago, kind = "full", market = ns.market(string.lower(ns.me().faction or "?")), rows = { table.concat(rows, ";") } })
end

-- A live book an item, around its market value; the character's own auctions in it at their price.
local function books(G, owned)
	for id, p in pairs(G.data.prices) do
		local m = p.market
		G.books[id] = { { math.floor(m * 0.93), 12 }, { math.floor(m * 0.97), 20 }, { m, 40 }, { math.floor(m * 1.08), 15 }, { math.floor(m * 1.25), 30 } }
	end
	for _, a in ipairs(owned or {}) do
		local b = G.books[a[1]]
		b[#b + 1] = { a[3], a[2], a[2] }
		table.sort(b, function(x, y) return x[1] < y[1] end)
	end
end

local AH_BAGS = { { 13452, 5 }, { 13468, 1 }, { 12360, 2 }, { 13465, 20 }, { 14256, 8 }, { 14136, 1 }, { 20520, 3 }, { 8949, 10 }, { 3820, 14 }, { 6370, 6 } }
local AH_OWNED = { { 13510, 2, 389000 }, { 12360, 5, 300000 }, { 14342, 3, 520000 }, { 13468, 1, 140000 }, { 7080, 4, 59000 } }

local function auctionHouse(tab, before)
	return function(G, ns)
		ns.settings("scan").auto = false
		ns.settings("auctionHouse", {}).on = true
		ns.settings("auctionHouse", {}).tab = tab
		ahScan(G, ns, 2 * 86400, 1.06)
		ahScan(G, ns, 86400, 0.95)
		ahScan(G, ns, 720, 1, AH_DEALS)
		ns.scanVersion = (ns.scanVersion or 0) + 1
		ns.emit("scanSaved")
		G.wait(2)
		G.setSlots(AH_BAGS)
		G.owned = AH_OWNED
		books(G, AH_OWNED)
		if before then
			before(G, ns)
		end
		G.openAuctionHouse()
		ns.AuctionHouseWindow.open(tab)
		G.wait(6) -- the searches answer, one auction checked each 0.7 s
	end
end

S.ahBrowse = { title = "Auction House: Browse, Black Lotus chosen, its live listings", play = function(G, ns)
	auctionHouse("browse")(G, ns)
	ns.AuctionHouseWindow.choose(13468)
	ns.AuctionBooks.searchEntry({ itemId = 13468 })
	G.wait(1)
end }
-- Browse's filters: the category tree open at Armor > Cloth, its slots under it; and a filtered result,
-- Armor of levels 50 to 57, rare or better.
S.ahCategories = { title = "Auction House: Browse, the category tree open at Armor > Cloth", play = function(G, ns)
	auctionHouse("browse")(G, ns)
	ns.AuctionHouseWindow.filter({ category = { class = 4, sub = 1 } })
	ns.AuctionHouseWindow.choose(14136)
	G.wait(1)
end }
S.ahFiltered = { title = "Auction House: Browse filtered, Armor of levels 50 to 57, rare or better", play = function(G, ns)
	auctionHouse("browse")(G, ns)
	ns.AuctionHouseWindow.filter({ category = { class = 4 }, minLevel = 50, maxLevel = 57, rarity = 3 })
	ns.AuctionHouseWindow.choose(18405)
	G.wait(1)
end }
-- The item detail's candles: the site's when the companion wrote them; else built from the character's own
-- scans, here eight days of them, two or three a day.
S.ahCandlesSite = { title = "Auction House: Browse, Black Lotus's last 14 days from the site's candles", play = function(G, ns)
	G.siteCandles(ns, { 13468, 14342 })
	auctionHouse("browse")(G, ns)
	ns.AuctionHouseWindow.choose(13468)
	G.wait(1)
end }
local function ownScans(G, ns)
	local today = GetServerTime() - GetServerTime() % 86400
	local m = G.data.prices[13468].market
	for _, day in ipairs({ 12, 11, 9, 8, 7, 5, 4, 3 }) do
		for k, at in ipairs({ 3, 10, 19 }) do
			if not (k == 3 and day % 2 == 0) then
				local unit = math.floor(m * (0.92 + math.sin(day * 1.3 + k) * 0.08 + (day < 6 and 0.06 or 0)))
				table.insert(ns.db().scans, { t = today - day * 86400 + at * 3600, kind = "targeted", market = ns.market(string.lower(ns.me().faction or "?")),
					rows = { string.format("13468,%d,%d,1;13468,%d,%d,1", unit, 3 + (day * k) % 9, math.floor(unit * 1.1), 6 + day % 5) } })
			end
		end
	end
	table.sort(ns.db().scans, function(a, b) return a.t < b.t end)
end
S.ahCandlesScans = { title = "Auction House: Browse, Black Lotus's candles from the character's own scans", play = function(G, ns)
	auctionHouse("browse", ownScans)(G, ns)
	ns.AuctionHouseWindow.choose(13468)
	G.wait(1)
end }
S.ahSell = { title = "Auction House: Sell, the bags priced by the selling rules", play = auctionHouse("sell") }
-- The side panel turned off with /gf ah: the window builds it out of sight all the same.
-- Sell with a row chosen as a click chooses it: its search answers and the panel under the list fills (addon#117).
local function chooseSell(id)
	return function(G, ns)
		for _, r in ipairs((ns.AuctionPanel.state())) do
			if r.id == id then
				ns.ah.chosen, ns.ah.armed, ns.ah.confirm = r, nil, nil
			end
		end
		ns.AuctionHouseWindow.redraw()
		G.wait(3)
		ns.AuctionHouseWindow.redraw()
	end
end
S.ahSellListings = { title = "Auction House: Sell, Arcanite Bar chosen: its listings searched now, yours marked", play = function(G, ns)
	auctionHouse("sell")(G, ns)
	chooseSell(12360)(G, ns)
end }
S.ahSellAnyway = { title = "Auction House: Sell, Arcanite Bar held under your floor: Post anyway at another's listing", play = function(G, ns)
	auctionHouse("sell", function()
		-- Someone lists 25 at 70% of the market value, under the floor of 80% of it.
		local b = G.books[12360]
		table.insert(b, 1, { math.floor(G.data.prices[12360].market * 0.7 / 100) * 100, 25 })
	end)(G, ns)
	chooseSell(12360)(G, ns)
end }
S.ahAuctions = { title = "Auction House: My auctions, checked, three undercut; the side panel turned off with /gf ah", play = auctionHouse("auctions", function(G, ns)
	ns.auctionSettings().hidden = true
end) }
-- Four crafts on the Professions shopping list (and so on the craft queue).
local function queued(G, ns)
	local alch = alchemy(120)
	professions(G, { alch })
	G.openProfession(alch)
	for _, q in ipairs({ { 2334, 6 }, { 1251736, 4 }, { 3230, 3 }, { 8240, 2 } }) do
		ns.ProfessionsShopping.set(ns.queueList(), q[1], q[2])
		ns.emit("queueChanged", "added")
	end
	G.closeProfession()
	-- The core's craft queue opened with the first craft added; closed before the walk to the auction house.
	local queue = ns.CraftQueue.window()
	if queue then
		queue:Hide()
	end
end
S.ahShopping = { title = "Auction House: Shopping, the Professions shopping list's materials", play = auctionHouse("shopping", function(G, ns)
	queued(G, ns)
	ns.settings("auctionHouse", {}).shop = "materials"
end) }
-- The Shopping page with the player's lists (addon#110): two of their own, the craft queue's and a sale
-- profile's buy rules down the left, "Raid night" chosen: under market, a fixed price, a share of market with
-- How many, one held already, one with a share of the cheapest (lowest).
local function shoppingLists(G, ns)
	queued(G, ns)
	local s = ns.auctionSettings()
	s.lists = {
		ns.Lists.stamp({ name = "Raid night", entries = { { itemId = 13468 }, { itemId = 8846, maxUnit = 2500 }, { itemId = 13510, pct = 90, upTo = 5 },
			{ itemId = 3820, maxUnit = 120, upTo = 10 }, { itemId = 14342, maxUnit = 300000 }, { itemId = 12808, lowest = 120, upTo = 4 } } }),
		ns.Lists.stamp({ name = "Herbs for the alt", entries = { { itemId = 3820 }, { itemId = 8846 } } }),
	}
	s.profiles = { ns.Lists.stamp({ name = "Herbs", buy = { { itemID = 7080, maxUnit = 40000, upTo = 8 } } }) }
	s.profile = 1
	s.list = 1
end
S.ahShoppingLists = { title = "Auction House: Shopping, the player's lists, Raid night chosen, Black Lotus found", play = function(G, ns)
	auctionHouse("shopping", shoppingLists)(G, ns)
	-- Find pressed on Black Lotus: searched, its button now Buy.
	ns.AuctionHouseKit.buy(ns.auctionSettings().lists[1].entries[1])
	G.wait(1)
	ns.AuctionHouseWindow.redraw()
end }
S.ahDeals = { title = "Auction House: Deals of the latest scan", play = auctionHouse("deals") }
S.ahScanning = { title = "Auction House: a full scan being read", play = function(G, ns)
	auctionHouse("browse")(G, ns)
	ns.db().lastReplicate = nil
	G.replicate = {}
	for id, p in pairs(G.data.prices) do
		G.replicate[#G.replicate + 1] = { id, 5, p.market * 5 }
	end
	G.replicateN = 2000000
	ns.startScan()
	G.fire("REPLICATE_ITEM_LIST_UPDATE")
	G.wait(1.3)
end }

-- An enchant's item to enchant (addon#111): Enchanting at 225, Enchant Chest - Superior Stamina chosen, as in the
-- game's own window. In the bags: a chest piece with an enchant, one without, and boots. step: "suggested" (the
-- one without, greyed), "set" (the enchanted one chosen: the warning) or "empty" (no chest piece in the bags).
local function enchantTarget(step)
	return function(G, ns)
		G.data.recipes[20011] = { name = "Enchant Chest - Superior Stamina", profession = "Enchanting", icon = "Interface\\Icons\\Spell_Holy_GreaterHeal",
			yield = 1, reagents = { { 11137, 3 } } }
		G.data.items[2470] = { name = "Reinforced Leather Vest", quality = 2, icon = "inv_chest_leather_03", sell = 300, class = 4, ilvl = 22, equip = "INVTYPE_CHEST" }
		G.data.items[4249] = { name = "Black Duskwood Staff", quality = 2, icon = "inv_staff_02", sell = 900, class = 2, ilvl = 30, equip = "INVTYPE_2HWEAPON" }
		G.data.items[6467] = { name = "Deviate Scale Belt", quality = 2, icon = "inv_belt_03", sell = 700, class = 4, ilvl = 28, equip = "INVTYPE_WAIST" }
		G.data.items[2471] = { name = "Reinforced Leather Robe", quality = 2, icon = "inv_chest_cloth_07", sell = 320, class = 4, ilvl = 23, equip = "INVTYPE_ROBE" }
		G.setSlots(step == "empty" and { { 4249, 1 }, { 6467, 1 } } or { { 4249, 1 }, { 2470, 1, "1891" }, { 6467, 1 }, { 2471, 1 } })
		G.bags[11137], G.bank = 9, { [11137] = 4 }
		local recipes = some("Enchanting", G.data)
		recipes[20011].difficulty = 0
		local ench = { line = 333, name = "Enchanting", skill = 225, max = 300, recipes = recipes,
			spells = { { id = 13920, name = "Enchanting", icon = 136244 }, { id = 13262, name = "Disenchant", icon = "Interface\\Icons\\INV_Enchant_Disenchant" } } }
		professions(G, { ench })
		ns.settings("professions", {}).mode = "level"
		G.openProfession(ench)
		local PW = ns.ProfessionWindow
		PW.choose(20011)
		if step == "set" then
			local pick = PW.frame().detail.target.pick
			pick.menu.rows[1]:GetScript("OnClick")(pick.menu.rows[1])
		end
		G.wait(0.5) -- the path's rod named once the client has loaded it
	end
end

S.enchantSuggested = { title = "Enchant Chest - Superior Stamina: the robe suggested, greyed", play = enchantTarget("suggested") }
S.enchantTarget = { title = "Enchant Chest - Superior Stamina onto the enchanted vest: it replaces its enchant", play = enchantTarget("set") }
S.enchantEmpty = { title = "Enchant Chest - Superior Stamina: no chest piece in the bags", play = enchantTarget("empty") }

-- Enchanting at its maximum, 300/300 (addon#112): no path strip, so the lists right under the skill bar and the
-- window shorter; crafting, the batch bar in the skill bar's own row (4 of 10 Enchant Boots - Stamina, the 5th
-- half cast), so nothing moves.
local function enchantMax(crafting)
	return function(G, ns)
		G.data.recipes[13836] = { name = "Enchant Boots - Stamina", profession = "Enchanting", icon = "Interface\\Icons\\Spell_Holy_GreaterHeal",
			yield = 1, reagents = { { 11137, 5 } } }
		G.bags, G.bank = { [11137] = 50 }, { [11137] = 4 }
		local recipes = some("Enchanting", G.data)
		local ench = { line = 333, name = "Enchanting", skill = 300, max = 300, recipes = recipes,
			spells = { { id = 13920, name = "Enchanting", icon = 136244 }, { id = 13262, name = "Disenchant", icon = "Interface\\Icons\\INV_Enchant_Disenchant" } } }
		professions(G, { ench })
		G.openProfession(ench)
		local PW = ns.ProfessionWindow
		PW.choose(13836)
		if not crafting then
			return
		end
		PW.craft(10)
		for i = 1, 4 do
			local now = GetTime()
			G.cast = { spell = 13836, start = now, finish = now + 3 }
			G.fire("UNIT_SPELLCAST_START", "player", "Cast-" .. i, 13836)
			G.wait(3)
			G.fire("UNIT_SPELLCAST_SUCCEEDED", "player", "Cast-" .. i, 13836)
			G.fire("UNIT_SPELLCAST_STOP", "player", "Cast-" .. i, 13836)
		end
		local now = GetTime()
		G.cast = { spell = 13836, start = now - 1.5, finish = now + 1.5 }
		G.fire("UNIT_SPELLCAST_START", "player", "Cast-next", 13836)
	end
end

S.maxIdle = { title = "Enchanting at 300/300: no strip, the lists under the skill bar", play = enchantMax(false) }
S.maxCrafting = { title = "Enchanting at 300/300 crafting: the batch bar in the skill bar's row, 4 of 10", play = enchantMax(true) }

-- Smelting at 120 of Journeyman's 150 (gold-forever/addon#115): Mining has no guide, so no path will come. No
-- strip, no "No path" line, no Path tab; the lists under the skill bar as at the maximum, the recipes in their colours.
S.smelting = {
	title = "Smelting at 120/150, a profession with no guide: laid out as at its maximum",
	play = function(G, ns)
		local items, recipes = G.data.items, G.data.recipes
		local function bar(id, name, icon, ilvl) items[id] = { name = name, quality = 1, icon = icon, sell = 50, class = 7, ilvl = ilvl } end
		bar(2770, "Copper Ore", "inv_ore_copper_01", 10) bar(2840, "Copper Bar", "inv_ingot_02", 10)
		bar(2771, "Tin Ore", "inv_ore_tin_01", 20) bar(3576, "Tin Bar", "inv_ingot_05", 20) bar(2841, "Bronze Bar", "inv_ingot_bronze", 25)
		bar(2775, "Silver Ore", "inv_stone_16", 25) bar(2842, "Silver Bar", "inv_ingot_01", 25)
		bar(2772, "Iron Ore", "inv_ore_iron_01", 30) bar(3575, "Iron Bar", "inv_ingot_iron", 30)
		local list = {
			{ 2657, "Smelt Copper", 2840, { { 2770, 1 } }, 3 }, { 3304, "Smelt Tin", 3576, { { 2771, 1 } }, 3 },
			{ 2659, "Smelt Bronze", 2841, { { 2840, 1 }, { 3576, 1 } }, 2 }, { 2658, "Smelt Silver", 2842, { { 2775, 1 } }, 1 },
			{ 3307, "Smelt Iron", 3575, { { 2772, 1 } }, 0, false },
		}
		local known = {}
		for _, r in ipairs(list) do
			recipes[r[1]] = { name = r[2], profession = "Mining", output = r[3], yield = 1, reagents = r[4] }
			known[r[1]] = { learned = r[6] ~= false, difficulty = r[5], available = 0, source = r[6] == false and TRAINER or nil }
		end
		G.bags = { [2770] = 18, [2771] = 7, [2840] = 4, [2775] = 2 }
		local mining = { line = 186, name = "Mining", skill = 120, max = 150, recipes = known }
		professions(G, { mining })
		ns.settings("professions", {}).mode = "level"
		G.openProfession(mining)
		ns.ProfessionWindow.choose(2659)
	end,
}

-- Hovering an icon (gold-forever/addon#114): the game's tooltip beside it.
local function hover(icon)
	icon:GetScript("OnEnter")(icon)
end

-- A reagent's: Alchemy at 77, Elixir of Minor Fortitude chosen, its first reagent hovered.
S.tooltipReagent = {
	title = "A reagent hovered: its item's tooltip beside the icon",
	play = function(G, ns)
		S.levelling.play(G, ns)
		hover(ns.ProfessionWindow.frame().detail.reagents[1].icon)
	end,
}

-- An enchant's, which makes no item: its recipe's spell.
S.tooltipEnchant = {
	title = "An enchant's icon hovered: its spell's tooltip",
	play = function(G, ns)
		S.enchant.play(G, ns)
		hover(ns.ProfessionWindow.frame().detail.icon)
	end,
}

S.ORDER = { "overview", "levelling", "path", "pathVendor", "pathTab", "pathTrain", "noPlan", "ownPath", "ownPathTab", "noScan", "crafting", "unlearned", "shopping", "overlap", "blizzard", "cooldownLevel", "cooldownCraft", "overviewCooldowns", "cap150", "cap225", "tabs", "overviewTab", "createAll", "batchBar", "batchOne", "batchForty", "enchant", "enchantSuggested", "enchantTarget", "enchantEmpty", "maxIdle", "maxCrafting", "tooltipReagent", "tooltipEnchant", "smelting",
	"ahBrowse", "ahCategories", "ahFiltered", "ahCandlesSite", "ahCandlesScans", "ahSell", "ahSellListings", "ahSellAnyway", "ahAuctions", "ahShopping", "ahShoppingLists", "ahDeals", "ahScanning" }

return S
