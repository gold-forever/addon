-- Gold Forever: the shape of the price data file, the twin of the companion's internal/addondata/format.go.
-- The companion writes Interface/AddOns/GoldForever_Data/ (an optional dependency): Data.lua sets one global,
-- GoldForever_Prices, and nothing else. Its readers (Prices, Lists, the auction panel) index it by
-- the names below, never by literal strings; the smoke run fails on a field read that is not listed here.
--
-- What the addon does with a file it was not written for (today's behaviour, tested in prices_test.lua):
--   * prices are read only from a file whose v is VERSION: any other, newer or older, shows no prices;
--     /gf prices says which version the file is and which this addon reads, and the Companion page calls
--     it a newer version and asks for the addon to be updated, whichever way it differs;
--   * the shared lists and profiles, and your characters, are read whatever v says;
--   * a field the addon does not know is ignored, as is an item figure past the fifth; a known field of
--     another type is taken as absent.

local _, ns = ...

local DataFormat = {}
ns.DataFormat = DataFormat

-- Data.lua's v. It changes when an addon reading the file as it is would misread it: a field removed,
-- renamed or given another type, or the item figures reordered. A new optional field does not, nor does
-- dropping one the addon reads as absent: dings was dropped at v = 1, and a file that still has it is read
-- as any other, that field ignored.
DataFormat.VERSION = 1

-- The addon the companion writes, and the one global its Data.lua sets.
DataFormat.ADDON = "GoldForever_Data"
DataFormat.GLOBAL = "GoldForever_Prices"

-- The fields of Data.lua's tables, as the addon reads them.
local F = {
	version = "v",
	at = "at",
	shared = "shared",
	lists = "lists",
	profiles = "profiles",
	id = "id",
	edited = "edited",
	string = "string",
	characters = "characters",
	realm = "realm",
	name = "name",
	markets = "markets",
	units = "units",
	sold = "sold",
	listed = "listed",
	volatile = "volatile",
	dayPrice = "dayPrice",
	namesWanted = "namesWanted",
	locale = "locale",
	items = "items",
	recipes = "recipes",
	quests = "quests",
	factions = "factions",
	maps = "maps",
	-- The plans (format.go's), then a plan's own, as the companion writes them (plans.go, the server's names).
	plans = "plans",
	market = "market",
	professions = "professions",
	skill = "skill",
	computedAt = "computedAt",
	scannedAt = "scannedAt",
	auction = "auction",
	vendor = "vendor",
	to = "to",
	from = "from",
	cost = "cost",
	back = "back",
	crafts = "crafts",
	training = "training",
	unpricedSteps = "unpricedSteps",
	gaps = "gaps",
	ranks = "ranks",
	rank = "rank",
	level = "level",
	recipesToBuy = "recipesToBuy",
	trainers = "trainers",
	npcId = "npcId",
	map = "map",
	x = "x",
	y = "y",
	steps = "steps",
	recipeId = "recipeId",
	itemId = "itemId",
	buyCrafts = "buyCrafts",
	reagents = "reagents",
	count = "count",
	perWeek = "perWeek",
	learn = "learn",
	trainingCost = "trainingCost",
	buy = "buy",
	tool = "tool",
	buyTools = "buyTools",
	price = "price",
	madeWith = "madeWith",
	skillLine = "skillLine",
	on = "on",
}
DataFormat.field = F

-- An item's figures in markets[<market key>][<item id>], by place: integers, week optional. Beside them,
-- keyed so that it never takes week's place, the item's fields (tables.item).
DataFormat.item = { value = 1, minBuyout = 2, players = 3, scannedAt = 4, week = 5 }

-- Each table and its fields' types. Times are epoch seconds; every number is an integer; keys and strings
-- are quoted printable ASCII.
DataFormat.tables = {
	prices = {
		[F.version] = "integer",
		[F.at] = "integer: when the server built the prices",
		[F.shared] = "shared, optional: the account's shared lists and sale profiles",
		[F.characters] = "{ character, ... }, optional: the account's characters in this game, on every WoW account",
		[F.namesWanted] = "namesWanted, optional: the IDs whose names in this client's language the server lacks",
		[F.markets] = "{ [market key] = { [item id] = item } }",
		[F.plans] = "{ [realm] = { [name] = characterPlans } }, optional: the levelling plans of the account's characters in this game; a Forever realm is \"\"",
	},
	-- At most 2,000 IDs a kind, those to ask first first (gf#397); a kind with none is {}.
	namesWanted = {
		[F.locale] = "string: the client's GetLocale() the list is for",
		[F.items] = "{ integer, ... }: item IDs",
		[F.recipes] = "{ integer, ... }: recipe spell IDs",
		[F.quests] = "{ integer, ... }: quest IDs",
		[F.factions] = "{ integer, ... }: faction IDs",
		[F.maps] = "{ integer, ... }: ui map IDs",
	},
	shared = {
		[F.at] = "integer: when the set last changed",
		[F.lists] = "{ entry, ... }",
		[F.profiles] = "{ entry, ... }",
	},
	entry = {
		[F.id] = "string",
		[F.edited] = "integer",
		[F.string] = "string",
	},
	character = {
		[F.realm] = "string",
		[F.name] = "string",
	},
	item = {
		[F.units] = "integer, optional: the units on sale, there only for a thin price",
		[F.sold] = "integer, optional: the units gone per 7 days; 0 is known, none gone",
		[F.listed] = "integer, optional: the units in the latest scan; 0 when absent from it",
		[F.volatile] = "true, optional: the site's Highly volatile tag, there only when true",
		[F.dayPrice] = "integer, optional: the copper of today's hourly votes; 0 kept",
	},
	-- A character's levelling plans (gf#435): each profession's, both routes, every step to the top. Copper is an
	-- integer; items, recipes (spell IDs) and NPCs are IDs, never names; a flag is there only when true.
	characterPlans = {
		[F.market] = "string: the market key its prices are from",
		[F.professions] = "{ [skill line] = professionPlan }",
	},
	professionPlan = {
		[F.skill] = "integer: the skill the plan starts from",
		[F.computedAt] = "integer: when the server worked it out",
		[F.scannedAt] = "integer, optional: the scan its prices are from",
		[F.auction] = "route: crafts sold on the auction house",
		[F.vendor] = "route: crafts sold to a vendor",
	},
	route = {
		[F.to] = "integer: the skill the path reaches",
		[F.cost] = "integer: copper to buy",
		[F.back] = "integer: copper back from the crafts",
		[F.crafts] = "integer",
		[F.training] = "integer: copper of the ranks' training",
		[F.unpricedSteps] = "integer, optional: steps without a price",
		[F.gaps] = "{ gap, ... }, optional: skill the route has no step for",
		[F.ranks] = "{ rank, ... }, optional",
		[F.recipesToBuy] = "{ recipeToBuy, ... }, optional",
		[F.trainers] = "{ trainer, ... }, optional",
		[F.steps] = "{ step, ... }: in skill order",
	},
	gap = {
		[F.from] = "integer",
		[F.to] = "integer",
	},
	rank = {
		[F.rank] = "string: the rank's English name",
		[F.at] = "integer: the skill it is trained at",
		[F.cost] = "integer, optional",
		[F.level] = "integer, optional: the character level it needs",
	},
	recipeToBuy = {
		[F.recipeId] = "integer",
		[F.at] = "integer: the skill it is needed at",
		[F.itemId] = "integer: the recipe item",
		[F.price] = "integer",
		[F.vendor] = "true, optional: sold by a vendor",
	},
	trainer = {
		[F.npcId] = "integer",
		[F.map] = "integer, optional: ui map ID",
		[F.x] = "number, optional: percent of the map",
		[F.y] = "number, optional: percent of the map",
	},
	step = {
		[F.from] = "integer",
		[F.to] = "integer",
		[F.recipeId] = "integer: the recipe's spell ID",
		[F.itemId] = "integer, optional: what it makes; none for an enchant",
		[F.crafts] = "integer: crafts expected from from to to",
		[F.buyCrafts] = "integer: crafts to buy materials for",
		[F.reagents] = "{ reagent, ... }",
		[F.cost] = "integer, optional: none when unpriced",
		[F.back] = "integer",
		[F.sold] = "string: week, part or none",
		[F.perWeek] = "integer, optional",
		[F.learn] = "true, optional: learned from the trainer",
		[F.trainingCost] = "integer, optional",
		[F.buy] = "purchase, optional: the recipe item to buy",
		[F.tool] = "true, optional: needs a tool",
		[F.buyTools] = "{ purchase, ... }, optional",
		[F.madeWith] = "{ madeWith, ... }, optional: its materials another profession makes",
	},
	-- A material of the step's recipe that another profession makes, for the step's buy crafts.
	madeWith = {
		[F.itemId] = "integer: the material",
		[F.count] = "integer: whole units for the step's buy crafts",
		[F.recipeId] = "integer: the other profession's recipe (spell ID) that makes it",
		[F.skillLine] = "integer: that profession's skill line",
		[F.learn] = "true, optional: learned from its trainer first (the fee is in the plan's cost)",
		[F.on] = "string, optional: the alt on the same realm who makes it; none when the character itself does",
	},
	reagent = {
		[F.itemId] = "integer",
		[F.count] = "integer",
	},
	purchase = {
		[F.itemId] = "integer",
		[F.price] = "integer",
		[F.vendor] = "true, optional: sold by a vendor",
	},
}
