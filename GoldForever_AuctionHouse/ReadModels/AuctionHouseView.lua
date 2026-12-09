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

-- Browse's groups: the items whose name holds `query` (any case), by their class's name, each by name;
-- a group of no known class last. opts: query, name(id), class(id), className(class).
function View.groups(items, opts)
	local query = string.lower(opts.query or "")
	local byClass, out = {}, {}
	for id, it in pairs(items or {}) do
		local name = opts.name(id) or tostring(id)
		if query == "" or string.find(string.lower(name), query, 1, true) then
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
	return out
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
