-- Gold Forever: Auction House (a concept), what the window reads out of the player's own scans: each item's
-- cheapest unit and market value in a scan, a listing's verdict against the market value, the Browse
-- groups, the deals of a scan and an item's price line over the scans. Pure: the client is not read here.

local _, ns = ...
local Encode = ns.Encode

local View = {}
ns.AuctionHouseView = View

-- A scan's rows, read in place as Pricing.lua reads them: item key, unit price, quantity, auctions.
local ROW = "([^,;]+),(%d+),(%d+),?(%d*)[^;]*"

-- A scan's items: item ID -> { cheapest, market, units, auctions }; nil without a scan. The market value is
-- the scan's own (Encode.marketValueFlat), not the pool's.
function View.items(scan)
	if not scan then
		return nil
	end
	local flat, out = {}, {}
	for _, chunk in ipairs(scan.rows or {}) do
		for key, unit, qty, auctions in string.gmatch(chunk, ROW) do
			local id = Encode.itemId(key)
			if id then
				local f = flat[id] or {}
				flat[id] = f
				f[#f + 1], f[#f + 2] = tonumber(unit), tonumber(qty)
				local o = out[id] or { units = 0, auctions = 0 }
				out[id] = o
				o.units = o.units + tonumber(qty)
				o.auctions = o.auctions + (tonumber(auctions) or 1)
			end
		end
	end
	for id, f in pairs(flat) do
		out[id].cheapest = Encode.cheapestFlat(f)
		out[id].market = Encode.marketValueFlat(f)
	end
	return out
end

-- An item's listings in a scan: { unit, units } a price, cheapest first; none without a scan.
function View.listings(scan, id)
	local byUnit, out = {}, {}
	for _, chunk in ipairs(scan and scan.rows or {}) do
		for key, u, qty in string.gmatch(chunk, ROW) do
			if Encode.itemId(key) == id then
				local unit = tonumber(u)
				local l = byUnit[unit]
				if not l then
					l = { unit = unit, units = 0 }
					byUnit[unit] = l
					out[#out + 1] = l
				end
				l.units = l.units + tonumber(qty)
			end
		end
	end
	table.sort(out, function(a, b)
		return a.unit < b.unit
	end)
	return out
end

-- A listing against the market value: "cheap" 15% or more under it, "dear" 15% or more over, else "fair".
-- In whole percents, so 15% is 15% exactly.
local MARGIN = 15
function View.verdict(unit, market)
	if not (unit and market and market > 0) then
		return nil
	end
	if unit * 100 <= market * (100 - MARGIN) then
		return "cheap"
	elseif unit * 100 >= market * (100 + MARGIN) then
		return "dear"
	end
	return "fair"
end

-- Browse's filters, as the classic Browse has them ------------------------------------------------------

local WEAPON, ARMOR = 2, 4

-- The category tree in the classic Browse's order: each class with its subclasses, and for armor each
-- subclass with the slots it comes in. English names, for where the client gives none.
local MISC_SLOTS = { { "INVTYPE_HEAD", "Head" }, { "INVTYPE_NECK", "Neck" }, { "INVTYPE_BODY", "Shirt" }, { "INVTYPE_TABARD", "Tabard" },
	{ "INVTYPE_FINGER", "Finger" }, { "INVTYPE_TRINKET", "Trinket" }, { "INVTYPE_HOLDABLE", "Held In Off-hand" } }
local BODY = { { "INVTYPE_HEAD", "Head" }, { "INVTYPE_SHOULDER", "Shoulder" }, { "INVTYPE_CHEST", "Chest" }, { "INVTYPE_WRIST", "Wrist" },
	{ "INVTYPE_HAND", "Hands" }, { "INVTYPE_WAIST", "Waist" }, { "INVTYPE_LEGS", "Legs" }, { "INVTYPE_FEET", "Feet" } }
local CLOTH_SLOTS = { BODY[1], BODY[2], { "INVTYPE_CLOAK", "Back" }, BODY[3], BODY[4], BODY[5], BODY[6], BODY[7], BODY[8] }

local function subs(list)
	local out = {}
	for i, x in ipairs(list) do
		local slots
		if x[3] then
			slots = {}
			for j, s in ipairs(x[3]) do
				slots[j] = { slot = s[1], name = s[2] }
			end
		end
		out[i] = { sub = x[1], name = x[2], slots = slots }
	end
	return out
end

View.CATEGORIES = {
	{ class = WEAPON, name = "Weapon", subs = subs({ { 0, "One-Handed Axes" }, { 1, "Two-Handed Axes" }, { 2, "Bows" }, { 3, "Guns" },
		{ 4, "One-Handed Maces" }, { 5, "Two-Handed Maces" }, { 6, "Polearms" }, { 7, "One-Handed Swords" }, { 8, "Two-Handed Swords" },
		{ 10, "Staves" }, { 13, "Fist Weapons" }, { 15, "Daggers" }, { 16, "Thrown" }, { 18, "Crossbows" }, { 19, "Wands" },
		{ 20, "Fishing Poles" }, { 14, "Miscellaneous" } }) },
	{ class = ARMOR, name = "Armor", subs = subs({ { 0, "Miscellaneous", MISC_SLOTS }, { 1, "Cloth", CLOTH_SLOTS }, { 2, "Leather", BODY },
		{ 3, "Mail", BODY }, { 4, "Plate", BODY }, { 6, "Shields" }, { 7, "Librams" }, { 8, "Idols" }, { 9, "Totems" } }) },
	{ class = 1, name = "Container", subs = subs({ { 0, "Bag" }, { 1, "Soul Bag" }, { 2, "Herb Bag" }, { 3, "Enchanting Bag" }, { 4, "Engineering Bag" } }) },
	{ class = 0, name = "Consumable", subs = subs({ { 5, "Food & Drink" }, { 1, "Potion" }, { 2, "Elixir" }, { 3, "Flask" }, { 7, "Bandage" },
		{ 6, "Item Enhancement" }, { 4, "Scroll" }, { 8, "Other" }, { 0, "Consumable" } }) },
	{ class = 7, name = "Trade Goods", subs = subs({ { 0, "Trade Goods" }, { 1, "Parts" }, { 2, "Explosives" }, { 3, "Devices" }, { 5, "Cloth" },
		{ 6, "Leather" }, { 7, "Metal & Stone" }, { 8, "Meat" }, { 9, "Herb" }, { 10, "Elemental" }, { 12, "Enchanting" }, { 11, "Other" } }) },
	{ class = 6, name = "Projectile", subs = subs({ { 2, "Arrow" }, { 3, "Bullet" } }) },
	{ class = 11, name = "Quiver", subs = subs({ { 2, "Quiver" }, { 3, "Ammo Pouch" } }) },
	{ class = 9, name = "Recipe", subs = subs({ { 0, "Book" }, { 1, "Leatherworking" }, { 2, "Tailoring" }, { 3, "Engineering" }, { 4, "Blacksmithing" },
		{ 5, "Cooking" }, { 6, "Alchemy" }, { 7, "First Aid" }, { 8, "Enchanting" }, { 9, "Fishing" } }) },
	{ class = 5, name = "Reagent" },
	{ class = 15, name = "Miscellaneous", subs = subs({ { 0, "Junk" }, { 1, "Reagent" }, { 2, "Pet" }, { 3, "Holiday" }, { 4, "Other" }, { 5, "Mount" } }) },
}

-- A slot that is another's for the tree: a robe is a chest.
local SAME_SLOT = { INVTYPE_ROBE = "INVTYPE_CHEST" }

-- What each class may wear and wield, as it can learn it (classic): armor and weapon subclasses. A class not
-- here (one the classic game has not) is checked by level alone.
local function set(list)
	local out = {}
	for _, v in ipairs(list) do
		out[v] = true
	end
	return out
end
local ANY_WEAPON = { 14, 20 } -- miscellaneous (held tools) and fishing poles
local function weapons(list)
	for _, v in ipairs(ANY_WEAPON) do
		list[#list + 1] = v
	end
	return set(list)
end
local PROFICIENT = {
	WARRIOR = { [ARMOR] = set({ 0, 1, 2, 3, 4, 6 }), [WEAPON] = weapons({ 0, 1, 2, 3, 4, 5, 6, 7, 8, 10, 13, 15, 16, 18 }) },
	PALADIN = { [ARMOR] = set({ 0, 1, 2, 3, 4, 6, 7 }), [WEAPON] = weapons({ 0, 1, 4, 5, 6, 7, 8 }) },
	HUNTER = { [ARMOR] = set({ 0, 1, 2, 3 }), [WEAPON] = weapons({ 0, 1, 2, 3, 6, 7, 8, 10, 13, 15, 16, 18 }) },
	ROGUE = { [ARMOR] = set({ 0, 1, 2 }), [WEAPON] = weapons({ 2, 3, 4, 7, 13, 15, 16, 18 }) },
	PRIEST = { [ARMOR] = set({ 0, 1 }), [WEAPON] = weapons({ 4, 10, 15, 19 }) },
	SHAMAN = { [ARMOR] = set({ 0, 1, 2, 3, 6, 9 }), [WEAPON] = weapons({ 0, 1, 4, 5, 10, 13, 15 }) },
	MAGE = { [ARMOR] = set({ 0, 1 }), [WEAPON] = weapons({ 7, 10, 15, 19 }) },
	WARLOCK = { [ARMOR] = set({ 0, 1 }), [WEAPON] = weapons({ 7, 10, 15, 19 }) },
	DRUID = { [ARMOR] = set({ 0, 1, 2, 8 }), [WEAPON] = weapons({ 4, 5, 10, 13, 15 }) },
}

-- Whether an item passes Browse's filters. info: { quality, level, class, sub, slot ("" for none) }, a
-- field nil while the client has not said; f: { category = { class, sub, slot }, minLevel, maxLevel, rarity
-- (that quality or better), usable }; player: { level, class (the client's token, "PRIEST") }. true or
-- false; nil while a filter needs what is not known yet (a field that is known may still rule it out).
function View.match(info, f, player)
	info = info or {}
	local unknown = false
	-- A test of a field: true when it passes or is not known yet.
	local function passes(value, ok)
		if value == nil then
			unknown = true
			return true
		end
		return ok(value)
	end
	local c = f.category
	if c then
		if c.class and not passes(info.class, function(v) return v == c.class end) then
			return false
		end
		if c.sub and not passes(info.sub, function(v) return v == c.sub end) then
			return false
		end
		if c.slot and not passes(info.slot, function(v) return (SAME_SLOT[v] or v) == c.slot end) then
			return false
		end
	end
	local lo, hi = f.minLevel, f.maxLevel
	if lo and hi and lo > hi then
		lo, hi = hi, lo
	end
	if lo and not passes(info.level, function(v) return v >= lo end) then
		return false
	end
	if hi and not passes(info.level, function(v) return v <= hi end) then
		return false
	end
	if f.rarity and not passes(info.quality, function(v) return v >= f.rarity end) then
		return false
	end
	if f.usable then
		if not passes(info.level, function(v) return v <= (player.level or 0) end) then
			return false
		end
		local can = PROFICIENT[player.class]
		if can and (info.class == ARMOR or info.class == WEAPON) and not passes(info.sub, function(v) return can[info.class][v] == true end) then
			return false
		end
	end
	if unknown then
		return nil
	end
	return true
end

-- A level box's text: a whole level of 1 or more, else no bound.
function View.level(text)
	local n = tonumber((string.gsub(text or "", "^%s*(.-)%s*$", "%1")))
	n = n and math.floor(n)
	return n and n >= 1 and n or nil
end

-- Whether any filter is set (Reset has something to clear).
function View.active(f)
	return (f.query or "") ~= "" or f.category ~= nil or f.minLevel ~= nil or f.maxLevel ~= nil or f.rarity ~= nil or f.usable == true
end

local function samePath(a, b)
	return (a and a.class) == (b and b.class) and (a and a.sub) == (b and b.sub) and (a and a.slot) == (b and b.slot)
end

-- The tree's lines with `chosen` ({ class, sub, slot } or nil for All) open: All, the ten categories, the
-- chosen class's subclasses under it, and the chosen armor subclass's slots under that. Each line: { depth,
-- name, path, chosen, branch (it has lines under it), open (they are shown) }.
function View.tree(chosen)
	local out = { { depth = 0, name = "All", chosen = chosen == nil } }
	for _, c in ipairs(View.CATEGORIES) do
		local path = { class = c.class }
		local open = chosen ~= nil and chosen.class == c.class
		out[#out + 1] = { depth = 0, name = c.name, path = path, chosen = samePath(chosen, path), branch = c.subs ~= nil,
			open = open and c.subs ~= nil }
		if open then
			for _, s in ipairs(c.subs or {}) do
				local sp = { class = c.class, sub = s.sub }
				local sOpen = chosen.sub == s.sub
				out[#out + 1] = { depth = 1, name = s.name, path = sp, chosen = samePath(chosen, sp), branch = s.slots ~= nil,
					open = sOpen and s.slots ~= nil }
				if sOpen then
					for _, slot in ipairs(s.slots or {}) do
						local lp = { class = c.class, sub = s.sub, slot = slot.slot }
						out[#out + 1] = { depth = 2, name = slot.name, path = lp, chosen = samePath(chosen, lp) }
					end
				end
			end
		end
	end
	return out
end

-- A tree line picked: it chosen; the chosen one picked again closes, back to the one above it.
function View.pick(chosen, path)
	if path and samePath(chosen, path) then
		if path.slot then
			return { class = path.class, sub = path.sub }
		elseif path.sub then
			return { class = path.class }
		end
		return nil
	end
	return path
end

-- Browse's groups: the items whose name holds `query` (any case) and that pass the filters, by their
-- class's name, each by name; a group of no known class last. opts: query (else the filter's), name(id),
-- class(id), className(class); filter, info(id), player (View.match's). Also how many may pass once the
-- client has said what they are.
function View.groups(items, opts)
	local filter, pending = opts.filter, 0
	local query = string.lower(opts.query or (filter and filter.query) or "")
	local byClass, out = {}, {}
	for id, it in pairs(items or {}) do
		local name = opts.name(id) or tostring(id)
		local ok = query == "" or string.find(string.lower(name), query, 1, true) ~= nil
		if ok and filter then
			ok = View.match(opts.info(id), filter, opts.player or {})
			if ok == nil then
				pending = pending + 1
			end
		end
		if ok then
			local class = opts.class(id)
			local key = class or "?"
			local g = byClass[key]
			if not g then
				g = { class = class, name = class and opts.className(class) or nil, items = {} }
				byClass[key] = g
				out[#out + 1] = g
			end
			g.items[#g.items + 1] = { id = id, name = name, item = it }
		end
	end
	for _, g in ipairs(out) do
		table.sort(g.items, function(a, b)
			return a.name < b.name
		end)
	end
	table.sort(out, function(a, b)
		if (a.name == nil) ~= (b.name == nil) then
			return a.name ~= nil
		end
		return (a.name or "") < (b.name or "")
	end)
	return out, pending
end

-- A deal well under market value: at most this share of it.
local UNDER_MARKET = 0.6

-- The scan's deals: an item whose cheapest unit is under what a vendor pays for it ("vendor": sure money),
-- else at most 60% of its market value ("market"); the biggest gain a unit first. Each: { id, kind,
-- unit, units (listed at that price, with `scan`), vendor, market, gain }.
function View.deals(items, vendorOf, marketOf, scan)
	local out = {}
	for id, it in pairs(items or {}) do
		local unit, vendor, market = it.cheapest, vendorOf(id), marketOf(id)
		local deal
		if unit and vendor and unit < vendor then
			deal = { kind = "vendor", gain = vendor - unit }
		elseif unit and market and unit <= market * UNDER_MARKET then
			deal = { kind = "market", gain = market - unit }
		end
		if deal then
			deal.id, deal.unit, deal.vendor, deal.market = id, unit, vendor, market
			local cheapest = scan and View.listings(scan, id)[1]
			deal.units = cheapest and cheapest.units or it.units
			out[#out + 1] = deal
		end
	end
	table.sort(out, function(a, b)
		if a.gain ~= b.gain then
			return a.gain > b.gain
		end
		return a.id < b.id
	end)
	return out
end

-- An item's cheapest unit in each full scan `same(scan)` keeps, oldest first.
function View.priceLine(scans, same, id)
	local list = {}
	for _, s in ipairs(scans or {}) do
		if s.kind == "full" and same(s) then
			local it = View.items(s)[id]
			if it then
				list[#list + 1] = { t = s.t, unit = it.cheapest }
			end
		end
	end
	table.sort(list, function(a, b)
		return a.t < b.t
	end)
	local out = {}
	for i, p in ipairs(list) do
		out[i] = p.unit
	end
	return out
end
