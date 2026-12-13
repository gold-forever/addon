-- Gold Forever: Auction House (a concept), what the window reads out of the player's own scans: each item's
-- cheapest unit and market value in a scan, a listing's verdict against the market value, Browse's filters
-- and groups, the deals of a scan, an item's last 14 days as candles (the site's, else the scans'), and the
-- Shopping page's lists and their rows.
-- Pure: the client is not read here.

local _, ns = ...
local Encode = ns.Encode

local View = {}
ns.AuctionHouseView = View

-- A scan's rows, read in place as Pricing.lua reads them: item key, unit price, quantity, auctions.
local ROW = "([^,;]+),(%d+),(%d+),?(%d*)[^;]*"

-- What a scan holds, read once a scan (addon#116: a draw read the whole scan for each deal):
-- { items = item ID -> { cheapest, market, units, auctions }, count (of items), listings = item ID ->
-- { { unit, units } a price, cheapest first } }. The market value is the scan's own
-- (Encode.marketValueFlat), not the pool's. The last scan read is kept (one: a full scan's is megabytes),
-- so reading it again costs nothing.
local read
function View.read(scan)
	local rows = scan.rows or {}
	local r = read
	if r and r.scan == scan and r.rows == rows and r.chunks == #rows then
		return r
	end
	local flat, items, byUnit, count = {}, {}, {}, 0
	for _, chunk in ipairs(rows) do
		for key, u, q, auctions in string.gmatch(chunk, ROW) do
			local id = Encode.itemId(key)
			if id then
				local unit, qty = tonumber(u), tonumber(q)
				local f = flat[id]
				if not f then
					f, count = {}, count + 1
					flat[id], byUnit[id], items[id] = f, {}, { units = 0, auctions = 0 }
				end
				f[#f + 1], f[#f + 2] = unit, qty
				local o = items[id]
				o.units = o.units + qty
				o.auctions = o.auctions + (tonumber(auctions) or 1)
				local b = byUnit[id]
				b[unit] = (b[unit] or 0) + qty
			end
		end
	end
	local listings = {}
	for id, f in pairs(flat) do
		items[id].cheapest = Encode.cheapestFlat(f)
		items[id].market = Encode.marketValueFlat(f)
		local l = {}
		for unit, units in pairs(byUnit[id]) do
			l[#l + 1] = { unit = unit, units = units }
		end
		table.sort(l, function(a, b)
			return a.unit < b.unit
		end)
		listings[id] = l
	end
	read = { scan = scan, rows = rows, chunks = #rows, items = items, count = count, listings = listings }
	return read
end

-- A scan's items (View.read); nil without a scan.
function View.items(scan)
	return scan and View.read(scan).items or nil
end

-- One item's listings straight from a scan's rows, nothing kept: each place its ID starts a row's key
-- (after ";" or at a chunk's start, followed by "," or ":").
local function oneItem(scan, id)
	local key, byUnit, out = tostring(id), {}, {}
	for _, chunk in ipairs(scan.rows or {}) do
		local at = string.find(chunk, key, 1, true)
		while at do
			local after = string.sub(chunk, at + #key, at + #key)
			if (at == 1 or string.sub(chunk, at - 1, at - 1) == ";") and (after == "," or after == ":") then
				local u, q = string.match(chunk, "^[^,;]*,(%d+),(%d+)", at)
				local unit = tonumber(u)
				if unit then
					local l = byUnit[unit]
					if not l then
						l = { unit = unit, units = 0 }
						byUnit[unit] = l
						out[#out + 1] = l
					end
					l.units = l.units + tonumber(q)
				end
			end
			at = string.find(chunk, key, at + 1, true)
		end
	end
	table.sort(out, function(a, b)
		return a.unit < b.unit
	end)
	return out
end

local NONE = {}

-- An item's listings in a scan, { unit, units } a price, cheapest first: the scan read last (View.read)
-- has them ready (shared: not to be changed), another is searched for the item alone; none without a scan.
function View.listings(scan, id)
	if not scan then
		return NONE
	end
	local r = read
	if r and r.scan == scan and r.rows == scan.rows and r.chunks == #(scan.rows or {}) then
		return r.listings[id] or NONE
	end
	return oneItem(scan, id)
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

-- Candles: an item's last 14 days, a candle a day ---------------------------------------------------------
-- Each: { days = 14 entries oldest first, a day { t, o, h, l, c, amount, amountKind ("sold" or "listed") } or
-- false; from (the first day's start, UTC); have (days with data); lo, hi (the lowest low and highest high);
-- top (the biggest amount); source ("site" or "scans") }. The window ends at the last day with data, today at
-- the latest.

local DAY, DAYS = 86400, 14
local MAX = Encode.MAX_COPPER

local function price(x)
	return type(x) == "number" and x > 0 and x <= MAX and x or nil
end
local function count(x)
	return type(x) == "number" and x >= 0 and x <= MAX and math.floor(x) or nil
end

-- byDay: day start -> a day; the 14 days up to the last with data (not after today); nil without one.
local function window(byDay, today, source)
	local last
	for t in pairs(byDay) do
		if t <= today and (not last or t > last) then
			last = t
		end
	end
	if not last then
		return nil
	end
	local out = { days = {}, from = last - (DAYS - 1) * DAY, have = 0, top = 0, source = source }
	for i = 1, DAYS do
		local d = byDay[out.from + (i - 1) * DAY] or false
		out.days[i] = d
		if d then
			out.have = out.have + 1
			out.lo = math.min(out.lo or d.l, d.l)
			out.hi = math.max(out.hi or d.h, d.h)
			out.top = math.max(out.top, d.amount or 0)
		end
	end
	return out
end

-- The site's candles when the companion wrote them: data.candles[market][item] = { from (UTC day start),
-- d = { { o, h, l, c, listed[, sold] } or false, ... } } oldest first (gold-forever#444; companion v1.0.2 writes
-- five, no sold, into GoldForever_Prices; read defensively: anything unexpected is a missing day, or no candles at all). The first of `markets`
-- (the server's keys) that has the item; amount: sold, else listed.
function View.siteCandles(data, markets, id, today)
	local all = type(data) == "table" and type(data.candles) == "table" and data.candles or nil
	if not all or type(markets) ~= "table" then
		return nil
	end
	for _, key in ipairs(markets) do
		local market = all[key]
		local e = type(market) == "table" and (market[id] or market[tostring(id)]) or nil
		if type(e) == "table" and type(e.from) == "number" and type(e.d) == "table" then
			local from = e.from - e.from % DAY
			local byDay = {}
			for i, x in ipairs(e.d) do
				if type(x) == "table" then
					local o, h, l, c = price(x[1]), price(x[2]), price(x[3]), price(x[4])
					if o and h and l and c and h >= math.max(o, c) and l <= math.min(o, c) then
						local sold, listed = count(x[6]), count(x[5])
						local t = from + (i - 1) * DAY
						byDay[t] = { t = t, o = o, h = h, l = l, c = c, amount = sold or listed, amountKind = sold and "sold" or "listed" }
					end
				end
			end
			return window(byDay, today, "site")
		end
	end
	return nil
end

-- Candles from the player's own scans that `same(scan)` keeps (any kind that lists the item): each day's
-- first, highest, lowest and last lowest buyout; amount: the units listed in its last scan.
function View.scanCandles(scans, same, id, today)
	local list = {}
	for _, s in ipairs(scans or {}) do
		if type(s.t) == "number" and same(s) then
			local l = View.listings(s, id)
			if l[1] then
				local units = 0
				for _, x in ipairs(l) do
					units = units + x.units
				end
				list[#list + 1] = { t = s.t, unit = l[1].unit, units = units }
			end
		end
	end
	table.sort(list, function(a, b)
		return a.t < b.t
	end)
	local byDay = {}
	for _, p in ipairs(list) do
		local t = p.t - p.t % DAY
		local d = byDay[t]
		if not d then
			d = { t = t, o = p.unit, h = p.unit, l = p.unit, amountKind = "listed" }
			byDay[t] = d
		end
		d.h, d.l, d.c, d.amount = math.max(d.h, p.unit), math.min(d.l, p.unit), p.unit, p.units
	end
	return window(byDay, today, "scans")
end

-- The candles to show: the site's when it has two days or more, else the scans' when they have, else the
-- one with more days (the site's on a tie); nil with neither.
function View.pickCandles(site, scans)
	if site and site.have >= 2 then
		return site
	elseif scans and scans.have >= 2 then
		return scans
	end
	if site and scans then
		return scans.have > site.have and scans or site
	end
	return site or scans
end

-- Shopping (gold-forever/addon#110) ---------------------------------------------------------------------

-- The Shopping page's left column: the lists the hub's Shopping lists page shows (`shown`, as Lists.lists
-- gives them: the player's own, then the craft queue's and the active profile's), then the Professions
-- materials as one entry (`materials`: their count, nil while GoldForever_Professions is not loaded). The
-- chosen one: the materials when `key` is "materials", else the list at the hub's index (`list`, clamped).
-- Returns the lines { key, name, n, kind, chosen } and the chosen line.
function View.shopLists(shown, list, key, materials)
	local lines = {}
	for i, l in ipairs(shown or {}) do
		lines[i] = { key = i, name = l.name, n = #(l.entries or {}), kind = l.queue and "queue" or l.profile and "profile" or "own" }
	end
	local count = #lines
	lines[#lines + 1] = { key = "materials", name = "Professions materials", n = materials, kind = "materials" }
	local chosen = key == "materials" and lines[#lines] or lines[math.max(1, math.min(list or 1, count))]
	chosen.chosen = true
	return lines, chosen
end

-- What choosing a line sets: a list, the hub's index (Buy and Edit lists open on it) with the materials'
-- key let go; the materials, their key.
function View.shopChoose(line)
	if line.kind == "materials" then
		return { key = "materials" }
	end
	return { list = line.key }
end

-- A list's rows, in its order: { entry, id, price { kind, value }, limit, upTo, have, short, cheapest, state }.
-- `look`: have(id), what the character holds; cheapest(id), in the last scan; market(id); limit(entry,
-- market), the most it pays a unit (Shopping.limit). The state: "done" (held up to How many), "under" (the
-- cheapest at or under the limit), "over", "unlisted" (not in the scan) or "unpriced" (no limit to judge by).
function View.shopRows(entries, look)
	local rows = {}
	for i, e in ipairs(entries or {}) do
		local id = e.itemId
		local m = look.market(id)
		local limit = look.limit(e, m)
		local have = look.have(id) or 0
		local cheapest = look.cheapest(id)
		local price = e.maxUnit and { kind = "fixed", value = e.maxUnit } or e.pct and { kind = "pct", value = e.pct }
			or e.lowest and { kind = "lowest", value = e.lowest } or { kind = "market" }
		local short = e.upTo and math.max(0, e.upTo - have) or nil
		local state
		if short == 0 then
			state = "done"
		elseif not cheapest then
			state = "unlisted"
		elseif not limit then
			state = "unpriced"
		else
			state = cheapest <= limit and "under" or "over"
		end
		rows[i] = { entry = e, id = id, price = price, limit = limit, upTo = e.upTo, have = have, short = short, cheapest = cheapest, state = state }
	end
	return rows
end

-- Sell: the chosen row's listings, searched now (addon#117) ---------------------------------------------

-- A live book's levels (the panel's: { unitPrice, quantity, own (units the player's) }; an item's an auction
-- each, its quantity the stack) a price a line, cheapest first: { unit, units, own (units), auctions and
-- stack (one stack size, else nil; `stacks` "2-5") for an item, nil for a commodity }.
function View.sellListings(levels, commodity)
	local byUnit, out = {}, {}
	for _, l in ipairs(levels or {}) do
		local q = l.quantity or 0
		local x = byUnit[l.unitPrice]
		if not x then
			x = { unit = l.unitPrice, units = 0, own = 0, auctions = not commodity and 0 or nil, low = q, high = q }
			byUnit[l.unitPrice] = x
			out[#out + 1] = x
		end
		x.units, x.own = x.units + q, x.own + (l.own or 0)
		x.low, x.high = math.min(x.low, q), math.max(x.high, q)
		if not commodity then
			x.auctions = x.auctions + 1
		end
	end
	for _, x in ipairs(out) do
		if not commodity then
			x.stack = x.low == x.high and x.low or nil
			x.stacks = x.low == x.high and tostring(x.low) or (x.low .. "-" .. x.high)
		end
		x.low, x.high = nil, nil
	end
	table.sort(out, function(a, b)
		return a.unit < b.unit
	end)
	return out
end

-- The listings panel from a row's live book ({ at, levels, commodity }; nil before its search answers):
-- { lines (the cheapest `max`), more (prices past them), empty, market, floor, ago (whole seconds since the
-- search, from `now`) }.
function View.sellPanel(book, opts)
	if not book then
		return nil
	end
	local all = View.sellListings(book.levels, book.commodity)
	local max = opts.max or #all
	local lines = {}
	for i = 1, math.min(max, #all) do
		lines[i] = all[i]
	end
	return { lines = lines, more = #all - #lines, empty = #all == 0, market = opts.market, floor = opts.floor,
		ago = math.max(0, math.floor((opts.now or 0) - (book.at or 0))) }
end

-- The Sell list's first row in view (0 for the first), `size` rows of `count` shown: within them, and moved
-- just enough to show the chosen row (its index; nil for none).
function View.sellOffset(offset, count, size, chosen)
	offset = math.max(0, math.min(offset, count - size))
	if chosen and chosen <= offset then
		offset = chosen - 1
	elseif chosen and chosen > offset + size then
		offset = chosen - size
	end
	return offset
end

-- Post anyway's price for a Sell row: held (under the floor or the vendor price) with another seller's
-- listing from the search just made; the rule's price without its floor (Post.advise's `anyway`). Not on the
-- last scan's price, which may be the player's own listing.
function View.anyway(r)
	local s = r and r.suggestion
	if not (s and s.reason == "hold" and not s.unit and r.cheapestFrom == "live") then
		return nil
	end
	return r.anyway
end

-- Whether Space posts the row: only at its own price, never a held one.
function View.spacePosts(r)
	return r ~= nil and r.suggestion ~= nil and r.suggestion.unit ~= nil
end

-- A Sell reason priced from the search just made says so (the window speaks English while a concept).
function View.searchedNow(label)
	return label and (string.gsub(label, "%(live%)", "(searched now)")) or nil
end
