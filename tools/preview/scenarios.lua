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
local ICON = { [171] = 136240, [197] = 136249, [333] = 136244 }

local function professions(G, list)
	G.professions = {}
	for _, p in ipairs(list) do
		G.professions[#G.professions + 1] = { line = p.line, name = p.name, skill = p.skill, max = p.max, icon = ICON[p.line] }
	end
end

-- The bags and bank: a few herbs and vials, as a levelling alchemist carries them.
local function stock(G)
	G.bags = { [2447] = 14, [2449] = 9, [765] = 6, [3371] = 12, [785] = 3, [2452] = 2 }
	G.bank = { [765] = 20, [2450] = 4, [3372] = 5 }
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

-- Not one of the five asked for: the shopping list where it first opens, over the profession window.
S.overlap = { title = "Shopping list where it first opens", play = shopping(false) }

S.ORDER = { "overview", "levelling", "crafting", "unlearned", "shopping", "overlap" }

return S
