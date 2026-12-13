-- Gold Forever: Auction House (a concept), the window in place of the game's auction house, in Gold Forever:
-- Professions' look (design 018): a header with the market, the gold on hand and the scan's freshness, the
-- scan's bar along its top (its progress while a scan runs), a column of pages on the left (Browse, Sell, My
-- auctions, Shopping, Deals) and the page on the right. Browse and Deals read the player's own latest scan;
-- the listings, posts, purchases and cancels are the auction panel's own (GoldForever_Auctions), driven
-- through AuctionHouseKit. English only while a concept.

local _, ns = ...
local Theme, UI = ns.Theme, ns.UI
local View, Client, Kit = ns.AuctionHouseView, ns.AuctionHouseClient, ns.AuctionHouseKit
local Post = ns.Post

local W, H = 1100, 640
local NAV, NAV_ROW = 156, 34
local TOP = 116 -- the pages' top, under the bar
local PAD = 14
local ROW = 24

local PAGES = {
	{ key = "browse", label = "Browse", icon = "search" },
	{ key = "sell", label = "Sell", icon = "tag" },
	{ key = "auctions", label = "My auctions", icon = "gavel" },
	{ key = "shopping", label = "Shopping", icon = "package" },
	{ key = "deals", label = "Deals", icon = "trending-up" },
}

local state = {
	offset = 0, -- Browse's first line in view
	-- chosen: Browse's item ID; scanAt: the scan `items` was read from
	-- sellSearched: the Sell row whose choice was searched; sellPosted: a post pressed here, whose next row
	-- the panel searches itself
}

-- Browse's filters, each character's own for the session (not saved): { query, category, minLevel,
-- maxLevel, rarity, usable } (AuctionHouseView.match); `stamp` changes with them.
local filtersOf = {}
local function filters()
	local who = (UnitName and UnitName("player") or "?") .. "-" .. (GetRealmName and GetRealmName() or "?")
	local f = filtersOf[who]
	if not f then
		f = { query = "", usable = false, stamp = 0, resets = 0 }
		filtersOf[who] = f
	end
	return f
end
local function filtersChanged()
	local f = filters()
	f.stamp = f.stamp + 1
	state.offset = 0
	ns.AuctionHouseWindow.redraw()
end

local function settings()
	return Kit.settings()
end

local function money(copper)
	return copper and Kit.money(copper) or Kit.faint("-")
end

local function market(id)
	return (ns.Prices.value(id))
end

-- The player's latest full scan of this market, read once a scan (View.read).
local function scanItems()
	local scan = ns.price.latestScan()
	if scan and state.scan ~= scan then
		local read = View.read(scan)
		state.scanAt, state.scan, state.items, state.count = scan.t, scan, read.items, read.count
	elseif not scan then
		state.scanAt, state.scan, state.items, state.count = nil, nil, nil, 0
	end
	return state.items, state.scan
end

-- The scan's deals, worked out again only when the scan or the prices change ("pricesReady").
local pricesSeen = 0
ns.listen("pricesReady", "auction house window deals", function()
	pricesSeen = pricesSeen + 1
end)
local function deals()
	local items, scan = scanItems()
	local stamp = tostring(state.scanAt) .. "|" .. pricesSeen
	if state.dealsStamp ~= stamp then
		state.dealsStamp, state.deals = stamp, items and View.deals(items, ns.price.vendor, market, scan) or nil
	end
	return state.deals
end

-- The header ------------------------------------------------------------------------------------------

local function navButton(parent, i, page, onClick)
	local b = CreateFrame("Button", nil, parent)
	b:SetHeight(NAV_ROW)
	b:SetPoint("TOPLEFT", 0, -(i - 1) * (NAV_ROW + 4))
	b:SetPoint("RIGHT", parent, "RIGHT")
	b.on = UI.solid(b, "BACKGROUND", Theme.color.accentSoft)
	b.on:SetAllPoints()
	b.edge = UI.solid(b, "BORDER", Theme.color.accent)
	b.edge:SetPoint("TOPLEFT")
	b.edge:SetPoint("BOTTOMLEFT")
	b.edge:SetWidth(3)
	b.icon = UI.Icon(b, page.icon, 16, "muted")
	b.icon:SetPoint("LEFT", 12, 0)
	b.label = UI.Text(b, page.label, { size = "sm", medium = true })
	b.label:SetPoint("LEFT", b.icon, "RIGHT", 10, 0)
	b.count = UI.Text(b, "", { size = "xs", tone = "faint", align = "RIGHT" })
	b.count:SetPoint("RIGHT", -10, 0)
	b:SetScript("OnClick", function()
		onClick(page.key)
	end)
	b.key = page.key
	return b
end

local function buildHeader(f)
	f.sub = UI.Text(f, "Gold Forever: Auction House", { size = "xs", tone = "faint" })
	f.sub:SetPoint("LEFT", f.heading, "RIGHT", 10, 0)
	f.blizzard = UI.Button(f, "Blizzard window", function()
		ns.AuctionHouseTakeover.useBlizzard(true)
	end, { kind = "ghost", height = 24 })
	f.blizzard:SetPoint("TOPRIGHT", -PAD, -44)
	f.scan = UI.Button(f, "Scan", function()
		ns.startScan()
		ns.AuctionHouseWindow.refresh()
	end, { kind = "primary", width = 80, height = 24 })
	f.scan:SetPoint("RIGHT", f.blizzard, "LEFT", -8, 0)
	f.fresh = UI.Text(f, "", { size = "xs", tone = "muted", align = "RIGHT" })
	f.fresh:SetPoint("RIGHT", f.scan, "LEFT", -12, 0)
	f.gold = UI.Text(f, "", { size = "md", medium = true })
	f.gold:SetPoint("TOPLEFT", PAD, -48)
	f.market = UI.Text(f, "", { size = "xs", tone = "muted" })
	f.market:SetPoint("LEFT", f.gold, "RIGHT", 12, 0)
	-- The scan's bar: its progress while a scan runs, else the last scan's age and size.
	f.bar = UI.Bar(f, 1, {}, 18)
	f.bar:SetPoint("TOPLEFT", PAD, -82)
	f.bar:SetPoint("TOPRIGHT", -PAD, -82)
	f.bar.left = UI.Text(f.bar, "", { size = "xs", medium = true, outline = true })
	f.bar.left:SetPoint("LEFT", 6, 0)
	f.bar.right = UI.Text(f.bar, "", { size = "xs", outline = true, align = "RIGHT" })
	f.bar.right:SetPoint("RIGHT", -6, 0)
	-- The pages' column.
	local nav = CreateFrame("Frame", nil, f)
	nav:SetPoint("TOPLEFT", PAD, -TOP)
	nav:SetSize(NAV, #PAGES * (NAV_ROW + 4))
	f.nav = {}
	for i, page in ipairs(PAGES) do
		f.nav[i] = navButton(nav, i, page, function(key)
			ns.AuctionHouseWindow.open(key)
		end)
	end
	f.navHint = UI.Text(f, "", { size = "xs", tone = "faint", wrap = true })
	f.navHint:SetPoint("BOTTOMLEFT", PAD, PAD + 4)
	f.navHint:SetWidth(NAV)
end

local function minutes(seconds)
	return string.format("%d:%02d", math.floor(seconds / 60), seconds % 60)
end

local function lastScanAt()
	local last = ns.lastScan
	if last and last.t then
		return last.t
	end
	local scan = ns.price.latestScan()
	return scan and scan.t
end

local function drawHeader(f)
	f.gold:SetText(Kit.money(Client.money()))
	local realm = GetRealmName and GetRealmName() or ""
	local side = UnitFactionGroup and UnitFactionGroup("player") or ""
	f.market:SetText(realm .. "  ·  " .. side .. " auction house")
	local st = ns.scanState() or { phase = "idle", wait = 0 }
	local at = lastScanAt()
	scanItems()
	local count = state.count or 0
	if st.phase == "reading" then
		local total = math.max(1, st.total or 0)
		f.bar:Set(total, { { value = st.done or 0, color = Theme.color.accent } })
		f.bar.left:SetText("Scanning the auction house")
		f.bar.right:SetText(string.format("%d / %d listings", st.done or 0, total))
		f.fresh:SetText(Kit.tint(Theme.color.accent, string.format("Scanning · %d%%", math.floor(100 * (st.done or 0) / total))))
	elseif st.phase == "asking" then
		f.bar:Set(1, { { value = 1, color = Theme.color.accentSoft } })
		f.bar.left:SetText("Asking the server for every listing...")
		f.bar.right:SetText("")
		f.fresh:SetText(Kit.tint(Theme.color.accent, "Scanning..."))
	else
		f.bar:Set(1, { { value = at and 1 or 0, color = Theme.color.chartMuted } })
		f.bar.left:SetText(at and string.format("Last scan %s  ·  %d items", ns.Views.ago(at, ns.now()), count) or "No scan yet: Scan reads every listing")
		f.bar.right:SetText((st.wait or 0) > 0 and ("next scan in " .. minutes(st.wait)) or "a scan may start now")
		f.fresh:SetText(at and ("Scanned " .. ns.Views.ago(at, ns.now())) or Kit.tint(Theme.color.warning, "No scan yet"))
	end
end

-- Browse ----------------------------------------------------------------------------------------------

local TREE, TREE_ROW, TREE_ROWS = 160, 16, 29
local LIST_W, BROWSE_ROWS = 380, 17
local LISTINGS = 5
local DETAIL_W = 902 - (TREE + 8 + LIST_W + 12) -- the page's width less the tree and the list
local CHART_W, CHART_H = DETAIL_W - 22, 104
local FILTERS = 38 -- the search row's height and the gap under it

local RARITY = { { -1, "All" }, { 0, "Poor" }, { 1, "Common" }, { 2, "Uncommon" }, { 3, "Rare" }, { 4, "Epic" } }

-- The search row: the name, the level range, the rarity, usable items only, and Reset.
local function buildFilters(page)
	page.search = UI.SearchBox(page, "Search your scan's items", function(text)
		if filters().query ~= text then
			filters().query = text
			filtersChanged()
		end
	end)
	page.search:SetPoint("TOPLEFT", 0, -2)
	page.search:SetWidth(TREE + 8 + 200)
	page.levelLabel = UI.Text(page, "Level", { size = "xs", tone = "muted" })
	page.levelLabel:SetPoint("LEFT", page.search, "RIGHT", 16, 0)
	local function levelBox(field, hint)
		local box = UI.SearchBox(page, hint, function(text)
			local v = View.level(text)
			if filters()[field] ~= v then
				filters()[field] = v
				filtersChanged()
			end
		end)
		box:SetWidth(46)
		if box.SetNumeric then
			box:SetNumeric(true)
		end
		if box.SetMaxLetters then
			box:SetMaxLetters(3)
		end
		return box
	end
	page.minLevel = levelBox("minLevel", "min")
	page.minLevel:SetPoint("LEFT", page.levelLabel, "RIGHT", 6, 0)
	page.dash = UI.Text(page, "-", { size = "sm", tone = "muted" })
	page.dash:SetPoint("LEFT", page.minLevel, "RIGHT", 4, 0)
	page.maxLevel = levelBox("maxLevel", "max")
	page.maxLevel:SetPoint("LEFT", page.dash, "RIGHT", 4, 0)
	page.rarityLabel = UI.Text(page, "Rarity", { size = "xs", tone = "muted" })
	page.rarityLabel:SetPoint("LEFT", page.maxLevel, "RIGHT", 16, 0)
	local options = {}
	for i, r in ipairs(RARITY) do
		local hex = r[1] >= 0 and Theme.quality[r[1]]
		options[i] = { value = r[1], label = hex and Kit.tint(hex, r[2]) or r[2] }
	end
	page.rarity = UI.Dropdown(page, options, -1, function(v)
		filters().rarity = v >= 0 and v or nil
		filtersChanged()
	end)
	page.rarity:SetWidth(112)
	page.rarity:SetPoint("LEFT", page.rarityLabel, "RIGHT", 6, 0)
	page.usable = UI.Switch(page, false, function(on)
		filters().usable = on
		filtersChanged()
	end)
	page.usable:SetPoint("LEFT", page.rarity, "RIGHT", 16, 0)
	page.usableLabel = UI.Text(page, "Usable items only", { size = "xs" })
	page.usableLabel:SetPoint("LEFT", page.usable, "RIGHT", 6, 0)
	page.reset = UI.Button(page, "Reset", function()
		local f = filters()
		f.query, f.category, f.minLevel, f.maxLevel, f.rarity, f.usable = "", nil, nil, nil, nil, false
		f.resets = f.resets + 1 -- the controls set again from the filters
		filtersChanged()
	end, { kind = "ghost", height = 24 })
	page.reset:SetPoint("TOPRIGHT", 0, -4)
end

-- The controls as the filters are: at a window's first draw (one per look), and after a reset.
local function showFilters(page)
	local f = filters()
	if page.shown == f and page.resets == f.resets then
		return
	end
	page.shown, page.resets = f, f.resets
	-- Each box's hint shown as its text is, whether or not setting it calls OnTextChanged.
	for box, text in pairs({ [page.search] = f.query or "", [page.minLevel] = f.minLevel and tostring(f.minLevel) or "",
		[page.maxLevel] = f.maxLevel and tostring(f.maxLevel) or "" }) do
		box:SetText(text)
		box.hint:SetShown(text == "")
	end
	page.rarity:Set(f.rarity or -1)
	page.usable:Set(f.usable)
end

-- The category column, as the classic Browse's: All, the ten categories, the chosen one open.
local function buildTree(page)
	local t = UI.Panel(page, { color = Theme.color.surfaceSunken, borderColor = Theme.color.border })
	t:SetPoint("TOPLEFT", 0, -FILTERS)
	t:SetPoint("BOTTOMLEFT")
	t:SetWidth(TREE)
	t.rows = {}
	for i = 1, TREE_ROWS do
		local b = CreateFrame("Button", nil, t)
		b:SetHeight(TREE_ROW)
		b:SetPoint("TOPLEFT", 4, -4 - (i - 1) * TREE_ROW)
		b:SetPoint("RIGHT", t, "RIGHT", -4, 0)
		b.on = UI.solid(b, "BACKGROUND", Theme.color.accentSoft)
		b.on:SetAllPoints()
		b.edge = UI.solid(b, "BORDER", Theme.color.accent)
		b.edge:SetPoint("TOPLEFT")
		b.edge:SetPoint("BOTTOMLEFT")
		b.edge:SetWidth(2)
		b.text = UI.Text(b, "", { size = "xs" })
		b:SetScript("OnClick", function(self)
			filters().category = View.pick(filters().category, self.path)
			filtersChanged()
		end)
		t.rows[i] = b
	end
	page.tree = t
end

local function treeName(line)
	local p = line.path
	local client = p and (p.slot and Client.slotName(p.slot) or p.sub and Client.subclassName(p.class, p.sub) or not p.sub and Client.className(p.class))
	return client or line.name
end

local function drawTree(page)
	local lines = View.tree(filters().category)
	for i, b in ipairs(page.tree.rows) do
		local line = lines[i]
		b:SetShown(line ~= nil)
		if line then
			b.path = line.path
			b.on:SetShown(line.chosen)
			b.edge:SetShown(line.chosen)
			b.text:ClearAllPoints()
			b.text:SetPoint("LEFT", 8 + line.depth * 12, 0)
			b.text:SetPoint("RIGHT", -4, 0)
			local name = treeName(line)
			local hex = line.chosen and Theme.color.accent or (line.open and Theme.color.text) or (line.depth == 0 and Theme.color.text) or Theme.color.textMuted
			b.text:SetText(Kit.tint(hex, name))
		end
	end
end

local function buildBrowse(page)
	buildFilters(page)
	buildTree(page)
	local list = UI.Panel(page, { color = Theme.color.surfaceSunken, borderColor = Theme.color.border })
	list:SetPoint("TOPLEFT", TREE + 8, -FILTERS)
	list:SetPoint("BOTTOMLEFT", TREE + 8, 0)
	list:SetWidth(LIST_W)
	page.table = Kit.Table(list, { { title = "Item" }, { title = "Lowest", width = 84, align = "RIGHT" }, { title = "Market", width = 84, align = "RIGHT" },
		{ title = "", width = 44, align = "RIGHT", size = "xs" } }, BROWSE_ROWS, ROW)
	page.table:SetPoint("TOPLEFT", 0, -2)
	page.table:SetPoint("RIGHT", list, "RIGHT")
	page.table:EnableMouseWheel(true)
	page.table:SetScript("OnMouseWheel", function(_, delta)
		state.offset = math.max(0, math.min(#(state.lines or {}) - BROWSE_ROWS, state.offset - delta * 3))
		ns.AuctionHouseWindow.redraw()
	end)
	page.count = UI.Text(list, "", { size = "xs", tone = "faint" })
	page.count:SetPoint("BOTTOMLEFT", 10, 6)
	page.count:SetPoint("RIGHT", list, "RIGHT", -10, 0)
	page.empty = UI.Text(list, "", { size = "sm", tone = "muted", wrap = true, align = "CENTER" })
	page.empty:SetPoint("TOPLEFT", 20, -80)
	page.empty:SetPoint("RIGHT", list, "RIGHT", -20, 0)
	-- The chosen item.
	local d = UI.Panel(page, { color = Theme.color.surfaceRaised, borderColor = Theme.color.border })
	d:SetPoint("TOPLEFT", TREE + 8 + LIST_W + 12, -FILTERS)
	d:SetPoint("BOTTOMRIGHT")
	page.detail = d
	d.icon = Kit.Icon(d, 40)
	d.icon:SetPoint("TOPLEFT", 12, -12)
	d.name = UI.Text(d, "", { size = "lg", medium = true })
	d.name:SetPoint("TOPLEFT", d.icon, "TOPRIGHT", 10, -2)
	d.name:SetPoint("RIGHT", d, "RIGHT", -14, 0)
	d.chips = UI.Text(d, "", { size = "xs", tone = "muted" })
	d.chips:SetPoint("TOPLEFT", d.name, "BOTTOMLEFT", 0, -6)
	d.chips:SetPoint("RIGHT", d, "RIGHT", -14, 0)
	d.source = UI.Text(d, "", { size = "xs", tone = "faint" })
	d.source:SetPoint("TOPLEFT", 14, -70)
	d.listings = Kit.Table(d, { { title = "Units", width = 70, align = "RIGHT" }, { title = "Unit price", align = "RIGHT" }, { title = "vs market", width = 70, align = "RIGHT", size = "xs" },
		{ button = "Buy", width = 110 } }, LISTINGS, ROW, { icon = false })
	d.listings:SetPoint("TOPLEFT", 0, -86)
	d.listings:SetPoint("RIGHT", d, "RIGHT", -6, 0)
	-- Market value, lowest buyout and vendor price, side by side.
	d.facts = {}
	local third = (DETAIL_W - 28) / 3
	for i = 1, 3 do
		local k = UI.Text(d, "", { size = "xs", tone = "accent" })
		k:SetPoint("TOPLEFT", d.listings, "BOTTOMLEFT", 14 + (i - 1) * third, -8)
		local v = UI.Text(d, "", { size = "sm", medium = true })
		v:SetPoint("TOPLEFT", k, "BOTTOMLEFT", 0, -3)
		d.facts[i] = { k, v }
	end
	-- The last 14 days: the site's candles, else the player's own scans'.
	d.chartTitle = UI.Text(d, "", { size = "xs", tone = "muted" })
	d.chartTitle:SetPoint("TOPLEFT", d.listings, "BOTTOMLEFT", 14, -50)
	d.chart = Kit.Candles(d, CHART_W, CHART_H, 14)
	d.chart:SetPoint("TOPLEFT", d.listings, "BOTTOMLEFT", 14, -66)
	d.chartFrom = UI.Text(d, "", { size = "xs", tone = "faint" })
	d.chartFrom:SetPoint("TOPLEFT", d.chart, "BOTTOMLEFT", 0, -3)
	d.chartTo = UI.Text(d, "", { size = "xs", tone = "faint", align = "RIGHT" })
	d.chartTo:SetPoint("TOPRIGHT", d.chart, "BOTTOMRIGHT", 0, -3)
	d.chartRange = UI.Text(d, "", { size = "xs", tone = "muted", align = "CENTER" })
	d.chartRange:SetPoint("TOP", d.chart, "BOTTOM", 0, -3)
	d.note = UI.Text(d, "", { size = "xs", wrap = true })
	d.note:SetPoint("BOTTOMLEFT", 14, 12)
	d.note:SetPoint("RIGHT", d, "RIGHT", -14, 0)
end

-- Browse's lines: the scan's items that pass the filters, in groups (by subclass once a category is
-- chosen, else by class), worked out again only when the scan, the filters or the client's answers change.
local function browseLines(items)
	local f, player = filters(), Client.player()
	local stamp = table.concat({ tostring(state.scanAt), f.stamp, Client.infoVersion, player.level, tostring(player.class) }, "|")
	if state.linesStamp == stamp and state.lines then
		return state.lines, state.pending
	end
	local chosen = f.category
	local class, className = Client.class, Client.className
	if chosen then
		class = function(id)
			local i = Client.info(id)
			return i and i.sub
		end
		className = function(sub)
			for _, c in ipairs(View.CATEGORIES) do
				for _, s in ipairs(c.class == chosen.class and c.subs or {}) do
					if s.sub == sub then
						return Client.subclassName(chosen.class, sub) or s.name
					end
				end
			end
			return Client.subclassName(chosen.class, sub)
		end
	end
	local groups, pending = View.groups(items, { name = Client.name, class = class, className = className, filter = f, info = Client.info, player = player })
	local out, shown = {}, 0
	for _, g in ipairs(groups) do
		out[#out + 1] = { header = string.format("%s (%d)", g.name or "Other", #g.items) }
		for _, x in ipairs(g.items) do
			out[#out + 1] = x -- { id, name, item }
		end
		shown = shown + #g.items
	end
	state.linesStamp, state.lines, state.pending, state.shown = stamp, out, pending, shown
	return out, pending
end

-- The chosen item's listings: the live book the last search brought (the panel's), else the scan's.
local function listingsOf(id)
	local live = ns.ah.live[tostring(id)] or ns.ah.live[ns.AuctionBooks and ns.AuctionBooks.bookKey(id, false, 0) or ""]
	if live and live.levels then
		local out = {}
		for _, l in ipairs(live.levels) do
			out[#out + 1] = { unit = l.unitPrice, units = l.quantity or 0, own = (l.own or 0) > 0 }
		end
		return out, true
	end
	return View.listings(state.scan, id), false
end

local function drawListings(d, id)
	local list, live = listingsOf(id)
	local m = market(id)
	local lines = {}
	for i = 1, math.min(LISTINGS, #list) do
		local l = list[i]
		-- The player's own: no verdict, nothing to buy.
		lines[i] = { cells = { tostring(l.units), money(l.unit), l.own and Kit.tint(Theme.color.info, "yours") or Kit.verdict(View.verdict(l.unit, m)) },
			buttons = { [4] = not l.own and { label = i == 1 and "Buy cheapest" or "Buy to here", onClick = function()
				Kit.buy({ itemId = id, maxUnit = l.unit })
				ns.AuctionHouseWindow.redraw()
			end } or nil } }
	end
	d.listings:Draw(lines)
	d.source:SetText(live and Kit.tint(Theme.color.success, "Live listings") or
		(#list > 0 and "From your last scan  ·  Buy searches the live listings first" or "Not listed in your last scan"))
	return list
end

-- An item's candles, worked out again only when the item, the scans or the companion's file change.
local function candlesOf(id)
	local scans, data = Client.scans() or {}, Client.siteData()
	local newest = scans[#scans]
	local stamp = table.concat({ id, #scans, tostring(newest and newest.t), tostring(state.scanAt), tostring(type(data) == "table" and data.candles) }, "|")
	if state.candleStamp ~= stamp then
		local now = ns.now()
		local today = now - now % 86400
		local site = View.siteCandles(data, ns.Prices.mine(), id, today)
		local own = View.scanCandles(scans, function(s)
			return state.scan ~= nil and s.market == state.scan.market
		end, id, today)
		state.candleStamp, state.candles = stamp, View.pickCandles(site, own)
	end
	return state.candles
end

local function day(t)
	return date and date("!%d %b", t) or tostring(t)
end

local function drawCandles(d, id)
	local c = candlesOf(id)
	d.chart:Show()
	d.chart:Draw(c)
	local enough = c ~= nil and c.have >= 2
	d.chartTitle:SetText("Last 14 days  " .. (c == nil and "" or c.source == "site" and Kit.tint(Theme.color.accent, "Gold Forever site")
		or Kit.faint(string.format("from your scans · %d %s with data", c.have, c.have == 1 and "day" or "days"))))
	d.chartRange:SetText(enough and string.format("low %s  ·  high %s", Kit.money(c.lo), Kit.money(c.hi)) or "")
	d.chartFrom:SetText(enough and day(c.from) or "")
	d.chartTo:SetText(enough and day(c.from + 13 * 86400) or "")
end

-- The chosen item, whose listings and note change as the live searches answer.
local function drawDetail(page)
	local items = scanItems()
	local d, id = page.detail, state.chosen
	d.icon:SetIcon(Client.itemIcon(id))
	if not id then
		d.name:SetText(Kit.faint(items and "Choose an item." or "Scan the auction house: Browse lists what your scan found."))
		d.chips:SetText("")
		d.source:SetText("")
		d.listings:Draw({})
		for _, pair in ipairs(d.facts) do
			pair[1]:SetText("")
			pair[2]:SetText("")
		end
		d.chartTitle:SetText("")
		d.chartRange:SetText("")
		d.chartFrom:SetText("")
		d.chartTo:SetText("")
		d.chart:Draw(nil)
		d.chart:Hide()
		return
	end
	d.name:SetText(Kit.itemName(id))
	local it = items and items[id]
	local sold = ns.Prices.supply(id)
	local chips = {}
	chips[#chips + 1] = it and string.format("%d listed in %d auctions", it.units, it.auctions) or nil
	chips[#chips + 1] = sold and sold > 0 and string.format("~%s sold a day", ns.Prices.perDay(sold)) or nil
	d.chips:SetText(table.concat(chips, "   "))
	drawListings(d, id)
	local m, vendor = market(id), ns.price.vendor(id)
	local facts = {
		{ "Market value", money(m) },
		{ "Lowest buyout", money(it and it.cheapest) },
		{ "Vendor pays", money(vendor) },
	}
	for i, pair in ipairs(d.facts) do
		pair[1]:SetText(facts[i][1])
		pair[2]:SetText(facts[i][2])
	end
	drawCandles(d, id)
	d.note:SetText(Kit.note("shop"))
end

local function drawBrowse(page)
	local items = scanItems()
	showFilters(page)
	drawTree(page)
	local all, pending = browseLines(items)
	state.offset = math.max(0, math.min(state.offset, #all - BROWSE_ROWS))
	if not state.chosen and all[2] then
		state.chosen = all[2].id
	end
	local shown = state.shown
	local f = filters()
	page.reset:SetEnabled(View.active(f))
	page.count:SetText(items and (string.format("%d %s", shown, shown == 1 and "item" or "items")
		.. (pending > 0 and string.format("  ·  %d still loading", pending) or "")) or "")
	page.empty:SetText(items and #all == 0 and (pending > 0 and "Reading what these items are..." or "Nothing in your scan matches these filters.") or "")
	local lines = {}
	for i = 1, BROWSE_ROWS do
		local line = all[state.offset + i]
		if line and line.header then
			lines[i] = { header = line.header }
		elseif line then
			local id, it = line.id, line.item
			local m = market(id) or it.market
			lines[i] = { icon = Client.itemIcon(id), chosen = id == state.chosen,
				cells = { Kit.itemName(id), money(it.cheapest), money(m), Kit.verdict(View.verdict(it.cheapest, m)) },
				onClick = function()
					state.chosen = id
					ns.AuctionHouseWindow.redraw()
				end }
		end
	end
	page.table:Draw(lines)
	drawDetail(page)
end

-- Sell ------------------------------------------------------------------------------------------------

local SELL_ROWS = 9
local LISTED_ROWS, LISTED_ROW = 6, 22

local function buildSell(page)
	page.intro = UI.Text(page, "Your bags' items worth posting, priced by your selling rules. Space posts the chosen one, then the next.", { size = "xs", tone = "muted" })
	page.intro:SetPoint("TOPLEFT", 4, -4)
	page.table = Kit.Table(page, { { title = "Item" }, { title = "Post at", width = 104, align = "RIGHT" }, { title = "Why", width = 190, size = "xs" },
		{ title = "Deposit", width = 84, align = "RIGHT" }, { button = "Post", width = 170, kind = "primary" } }, SELL_ROWS, 26)
	page.table:SetPoint("TOPLEFT", 0, -24)
	page.table:SetPoint("RIGHT", page, "RIGHT")
	page.table:EnableMouseWheel(true)
	page.table:SetScript("OnMouseWheel", function(_, delta)
		state.sellOffset = (state.sellOffset or 0) - delta * 3
		state.sellFollow = false -- scrolled by hand: the chosen row may leave the view
		ns.AuctionHouseWindow.redraw()
	end)
	page.note = UI.Text(page, "", { size = "sm", wrap = true })
	page.note:SetPoint("BOTTOMLEFT", 4, 4)
	page.note:SetPoint("RIGHT", page, "RIGHT", -4, 0)
	-- The chosen row's listings on the auction house now (addon#117).
	local l = UI.Panel(page, { color = Theme.color.surfaceSunken, borderColor = Theme.color.border })
	l:SetPoint("TOPLEFT", 0, -24 - page.table:GetHeight() - 8)
	l:SetPoint("BOTTOMRIGHT", 0, 26)
	page.listed = l
	l.title = UI.Text(l, "", { size = "sm", medium = true })
	l.title:SetPoint("TOPLEFT", 12, -10)
	l.facts = UI.Text(l, "", { size = "xs", tone = "muted", align = "RIGHT" })
	l.facts:SetPoint("TOPRIGHT", -12, -12)
	l.table = Kit.Table(l, { { title = "Price each", width = 150, align = "RIGHT" }, { title = "Stack", width = 90, align = "RIGHT" },
		{ title = "Auctions", width = 90, align = "RIGHT" }, { title = "Units", width = 90, align = "RIGHT" }, { title = "", size = "xs" } },
		LISTED_ROWS, LISTED_ROW, { icon = false })
	l.table:SetPoint("TOPLEFT", 0, -30)
	l.table:SetPoint("RIGHT", l, "RIGHT")
	l.say = UI.Text(l, "", { size = "xs", tone = "faint" })
	l.say:SetPoint("BOTTOMLEFT", 12, 6)
end

local function why(r)
	local s = r.suggestion
	if not s then
		return Kit.faint("pricing...")
	end
	local text = View.searchedNow(s.label) or Post.REASONS[s.reason] or ""
	return s.unit and text or Kit.tint(Theme.color.warning, text)
end

-- Searches the chosen row once each time it is chosen. After a post from here the panel itself searches the
-- row it moves on to (AuctionSell.lua), so that one is not searched twice.
local function searchChosen(chosen)
	if not chosen or chosen.key == state.sellSearched then
		return
	end
	state.sellSearched = chosen.key
	if state.sellPosted then
		state.sellPosted = nil
		return
	end
	Kit.searchChosen()
end

local function posted()
	state.sellPosted = true
	ns.AuctionHouseWindow.redraw()
end

local function drawListed(l, r)
	if not r then
		l.title:SetText(Kit.faint("Choose a row to see its listings on the auction house."))
		l.facts:SetText("")
		l.table:Draw({})
		l.say:SetText("")
		return
	end
	local s = r.suggestion
	local floor = s and s.floor and s.floor > 0 and s.floor or nil
	local p = View.sellPanel(Kit.book(r), { now = GetTime(), max = LISTED_ROWS, market = r.market, floor = floor })
	l.title:SetText(Kit.itemName(r.id) .. Kit.faint("  on the auction house now"))
	if not p then
		l.facts:SetText(Kit.faint("searching..."))
		l.table:Draw({})
		l.say:SetText("")
		return
	end
	l.facts:SetText(string.format("Market %s  ·  Your floor %s  ·  searched %ds ago", money(p.market), money(p.floor), p.ago))
	local lines = {}
	for i, x in ipairs(p.lines) do
		local mine = x.own > 0 and Kit.tint(Theme.color.info, x.own < x.units and string.format("yours: %d", x.own) or "yours") or ""
		lines[i] = { cells = { money(x.unit), x.stacks or Kit.faint("-"), x.auctions and tostring(x.auctions) or Kit.faint("-"), tostring(x.units), mine } }
	end
	l.table:Draw(lines)
	l.say:SetText(p.empty and "No one lists it: nothing to match." or (p.more > 0 and string.format("%d more prices", p.more) or ""))
end

local function drawSell(page, reread)
	if not Kit.panel() then
		page.table:Draw({})
		drawListed(page.listed, nil)
		page.note:SetText(Kit.tint(Theme.color.warning, "Sell posts through Gold Forever: Auctions, which is not loaded."))
		return
	end
	local rows = Kit.sellRows(reread)
	local _, chosen = ns.AuctionPanel.state()
	searchChosen(chosen)
	local s = ns.auctionSettings()
	-- The chosen row kept in view as it moves (Space), unless scrolled away by hand since.
	if chosen and chosen.key ~= state.sellFollowed then
		state.sellFollowed, state.sellFollow = chosen.key, true
	end
	local at
	for i, r in ipairs(rows) do
		if chosen and r.key == chosen.key then
			at = i
		end
	end
	local offset = View.sellOffset(state.sellOffset or 0, #rows, SELL_ROWS, state.sellFollow and at or nil)
	state.sellOffset = offset
	local lines = {}
	for i = 1, math.min(SELL_ROWS, #rows - offset) do
		local r = rows[offset + i]
		local unit = r.suggestion and r.suggestion.unit
		local anyway = View.anyway(r)
		local quantity = r.commodity and r.count or 1
		local deposit = Client.deposit(r, (s.durations and s.durations[r.key]) or s.duration or 2, quantity)
		local button
		if unit then
			button = { label = "Post", onClick = function()
				Kit.post(r)
				posted()
			end }
		elseif anyway then
			-- Held, with another's listing to match: at it, on this press; its price uncoloured, as coin colours
			-- fade on the button.
			local price = string.gsub(string.gsub(Kit.money(anyway), "|c%x%x%x%x%x%x%x%x", ""), "|r", "")
			button = { label = "Post anyway at " .. price, onClick = function()
				Kit.postAnyway(r)
				posted()
			end }
		end
		lines[i] = { icon = r.icon or Client.itemIcon(r.id), chosen = chosen ~= nil and chosen.key == r.key,
			cells = { Kit.itemName(r.id) .. Kit.faint("  x" .. r.count), money(unit), why(r), money(deposit) },
			buttons = { [5] = button },
			onClick = function()
				ns.ah.chosen, ns.ah.armed, ns.ah.confirm = r, nil, nil
				state.sellSearched, state.sellPosted = nil, nil
				ns.AuctionHouseWindow.redraw()
			end }
	end
	page.table:Draw(lines)
	drawListed(page.listed, chosen)
	page.intro:SetText(#rows > SELL_ROWS and string.format("Your bags' items worth posting, priced by your selling rules. Space posts the chosen one, then the next.  %s",
		Kit.faint(string.format("%d-%d of %d: scroll for more", offset + 1, offset + #lines, #rows)))
		or "Your bags' items worth posting, priced by your selling rules. Space posts the chosen one, then the next.")
	local note = Kit.note("post")
	page.note:SetText(note ~= "" and note or (#rows == 0 and Kit.faint("Nothing in your bags the auction house takes.") or ""))
end

-- My auctions -----------------------------------------------------------------------------------------

local OWN_ROWS = 15

local function buildAuctions(page)
	page.check = UI.Button(page, "Check for undercuts", function()
		Kit.checkOwned()
		ns.AuctionHouseWindow.redraw()
	end, { height = 24 })
	page.check:SetPoint("TOPLEFT", 0, 0)
	page.cancel = UI.Button(page, "Cancel undercut", function()
		Kit.cancelNext()
		ns.AuctionHouseWindow.redraw()
	end, { kind = "primary", height = 24 })
	page.cancel:SetPoint("LEFT", page.check, "RIGHT", 8, 0)
	page.status = UI.Text(page, "", { size = "xs", tone = "muted" })
	page.status:SetPoint("LEFT", page.cancel, "RIGHT", 12, 0)
	page.table = Kit.Table(page, { { title = "Item" }, { title = "Units", width = 60, align = "RIGHT" }, { title = "Your price", width = 104, align = "RIGHT" },
		{ title = "Cheapest other", width = 116, align = "RIGHT" }, { title = "", width = 150, align = "RIGHT" } }, OWN_ROWS, 26)
	page.table:SetPoint("TOPLEFT", 0, -34)
	page.table:SetPoint("RIGHT", page, "RIGHT")
	page.note = UI.Text(page, "", { size = "sm", wrap = true })
	page.note:SetPoint("BOTTOMLEFT", 4, 4)
	page.note:SetPoint("RIGHT", page, "RIGHT", -4, 0)
end

local function ownStatus(a, tolerance)
	if a.cheapest == nil then
		return a.searched and Kit.tint(Theme.color.success, "only one listed") or Kit.faint("not checked")
	end
	local pct = Post.undercutPct(a.unit, a.cheapest)
	if pct > tolerance then
		return Kit.tint(Theme.color.danger, string.format("undercut by %d%%", math.floor(pct + 0.5)))
	end
	return Kit.tint(Theme.color.success, "lowest")
end

local function drawAuctions(page)
	if not Kit.panel() then
		page.table:Draw({})
		page.note:SetText(Kit.tint(Theme.color.warning, "My auctions checks through Gold Forever: Auctions, which is not loaded."))
		return
	end
	local owned, checking = Kit.owned()
	local tolerance = ns.auctionSettings().tolerance or 5
	local under = Post.undercutList(owned, tolerance)
	local lines = {}
	for i = 1, math.min(OWN_ROWS, #owned) do
		local a = owned[i]
		lines[i] = { icon = Client.itemIcon(a.itemID), cells = { Kit.itemName(a.itemID), tostring(a.quantity or 1), money(a.unit), money(a.cheapest), ownStatus(a, tolerance) } }
	end
	page.table:Draw(lines)
	page.cancel:SetLabel(string.format("Cancel undercut (%d)", #under))
	page.cancel:SetEnabled(#under > 0)
	page.status:SetText(checking == 0 and "Reading your auctions..." or checking and string.format("Checking %d of %d...", checking, #owned)
		or string.format("%d auctions  ·  %d undercut past %d%%", #owned, #under, tolerance))
	local note = Kit.note("cancel")
	page.note:SetText(note ~= "" and note or (#owned == 0 and Kit.faint("No auctions of yours read yet: Check reads them.") or ""))
end

-- Shopping --------------------------------------------------------------------------------------------

local SHOP_ROWS = 14
local LISTS_W, LIST_ROW = 200, 26

-- The Shopping page (gold-forever/addon#110): the player's shopping lists down the left as the hub's Shopping
-- lists page has them (their own, the craft queue's, the active profile's), the Professions materials as one
-- entry after them; the chosen one at the right. A list's items with their max price, what the character
-- holds, the cheapest in the last scan and a Buy button on the Buy tab's paths (Kit.buy: a press finds the
-- item, the next buys, a commodity's quote confirmed on a third). Lists are edited in the hub: Edit lists.
local function buildShopping(page)
	local left = UI.Panel(page, { color = Theme.color.surfaceSunken, borderColor = Theme.color.border })
	left:SetPoint("TOPLEFT")
	left:SetPoint("BOTTOMLEFT")
	left:SetWidth(LISTS_W)
	local head = UI.Text(left, ns.upper("Lists"), { size = "xs", tone = "faint" })
	head:SetPoint("TOPLEFT", 12, -10)
	page.lists = {}
	for i = 1, SHOP_ROWS do
		local b = CreateFrame("Button", nil, left)
		b:SetHeight(LIST_ROW)
		b:SetPoint("TOPLEFT", 4, -28 - (i - 1) * LIST_ROW)
		b:SetPoint("RIGHT", left, "RIGHT", -4, 0)
		b.on = UI.solid(b, "BACKGROUND", Theme.color.accentSoft)
		b.on:SetAllPoints()
		b.edge = UI.solid(b, "BORDER", Theme.color.accent)
		b.edge:SetPoint("TOPLEFT")
		b.edge:SetPoint("BOTTOMLEFT")
		b.edge:SetWidth(2)
		b.n = UI.Text(b, "", { size = "xs", tone = "faint", align = "RIGHT" })
		b.n:SetPoint("RIGHT", -8, 0)
		b.n:SetWidth(36)
		b.text = UI.Text(b, "", { size = "sm" })
		b.text:SetPoint("LEFT", 8, 0)
		b.text:SetPoint("RIGHT", b.n, "LEFT", -4, 0)
		b.text:SetWordWrap(false)
		b:SetScript("OnClick", function(self)
			local pick = View.shopChoose(self.line)
			local s = settings()
			s.shop = pick.key
			if pick.list then
				ns.auctionSettings().list = pick.list
			end
			ns.AuctionHouseWindow.redraw()
		end)
		page.lists[i] = b
	end
	page.edit = UI.Button(left, "Edit lists", function()
		ns.openPage("lists")
	end, { height = 26 })
	page.edit:SetPoint("BOTTOMLEFT", 8, 8)
	page.edit:SetPoint("BOTTOMRIGHT", -8, 8)

	local X = LISTS_W + 12
	page.intro = UI.Text(page, "", { size = "xs", tone = "muted" })
	page.intro:SetPoint("TOPLEFT", X + 4, -4)
	page.intro:SetPoint("RIGHT", page, "RIGHT", -4, 0)
	page.intro:SetWordWrap(false)
	-- The materials (GoldForever_Professions): need, have, to buy.
	page.table = Kit.Table(page, { { title = "Material" }, { title = "Need", width = 50, align = "RIGHT" }, { title = "Have", width = 50, align = "RIGHT" },
		{ title = "To buy", width = 56, align = "RIGHT" }, { title = "Cheapest", width = 90, align = "RIGHT" }, { title = "Market", width = 90, align = "RIGHT" },
		{ title = "", width = 50, align = "RIGHT", size = "xs" } }, SHOP_ROWS, 26)
	page.table:SetPoint("TOPLEFT", X, -24)
	page.table:SetPoint("RIGHT", page, "RIGHT")
	-- A list's items: the most a unit, have, the cheapest in the last scan, a Buy button.
	page.items = Kit.Table(page, { { title = "Item" }, { title = "Max price", width = 124, align = "RIGHT" }, { title = "Have", width = 60, align = "RIGHT" },
		{ title = "Cheapest", width = 90, align = "RIGHT" }, { title = "", width = 84, align = "RIGHT", size = "xs" },
		{ title = "", width = 70, button = "Buy" } }, SHOP_ROWS, 26)
	page.items:SetPoint("TOPLEFT", X, -24)
	page.items:SetPoint("RIGHT", page, "RIGHT")
	page.total = UI.Text(page, "", { size = "sm", medium = true })
	page.total:SetPoint("TOPLEFT", page.table, "BOTTOMLEFT", 8, -12)
	page.buy = UI.Button(page, "Buy all at or under market", function()
		local line = page.next
		if line then
			Kit.buy({ itemId = line.id, pct = 100, upTo = line.need })
			ns.AuctionHouseWindow.redraw()
		end
	end, { kind = "primary", height = 26 })
	page.buy:SetPoint("TOPRIGHT", page.table, "BOTTOMRIGHT", -4, -8)
	page.note = UI.Text(page, "", { size = "sm", wrap = true })
	page.note:SetPoint("BOTTOMLEFT", X + 4, 4)
	page.note:SetPoint("RIGHT", page, "RIGHT", -4, 0)
end

-- The Professions shopping list's materials (GoldForever_Professions), nil while it is not loaded.
local function materials()
	local shop, prof = ns.ProfessionsShopping, ns.ProfessionsClient
	if not (shop and prof and ns.queueList) then
		return nil
	end
	return shop.materials(ns.queueList(), ns.recipeOf, ns.price, prof.stock, ns.price.cut)
end

local function drawMaterials(page, m, items)
	page.items:Hide()
	page.table:Show()
	if not m then
		page.table:Draw({})
		page.intro:SetText("The shopping list of Gold Forever: Professions: open a profession once this session to bring it here.")
		page.total:SetText("")
		page.buy:Hide()
		return
	end
	page.intro:SetText("What the crafts on your shopping list (Gold Forever: Professions) still need.")
	page.next = nil
	local lines = {}
	for i, l in ipairs(m.lines) do
		if l.toBuy > 0 and not page.next then
			page.next = l
		end
		if i <= SHOP_ROWS then
			local it = items and items[l.id]
			local cheapest = it and it.cheapest
			local done = l.toBuy == 0
			lines[i] = { icon = Client.itemIcon(l.id), chosen = page.next == l,
				cells = { Kit.itemName(l.id), tostring(l.need), tostring(l.held), done and Kit.tint(Theme.color.success, "0") or tostring(l.toBuy),
					money(cheapest), money(market(l.id)), done and Kit.tint(Theme.color.success, "have") or Kit.verdict(View.verdict(cheapest, market(l.id))) } }
		end
	end
	page.table:Draw(lines)
	page.total:SetText(#m.lines == 0 and Kit.faint("Nothing on the shopping list.") or ("To buy: " .. money(m.total) .. (m.unpriced > 0 and Kit.faint(string.format("  (%d without a price)", m.unpriced)) or "")))
	page.buy:SetShown(page.next ~= nil)
	if page.next then
		local chosen = ns.ah.shopChosen
		local armed = chosen and chosen.itemId == page.next.id and chosen.pct == 100
		page.buy:SetLabel((armed and "Buy " or "Find ") .. ns.itemName(page.next.id) .. " at or under market")
		page.buy:SetWidth((page.buy.label:GetStringWidth() or 200) + 32)
	end
end

local function maxText(r)
	local p = r.price
	if p.kind == "fixed" then
		return money(p.value)
	elseif p.kind == "pct" then
		return Kit.faint(p.value .. "% ") .. money(r.limit)
	elseif p.kind == "lowest" then
		return Kit.faint(string.format("lowest, over %d%% asks", p.value))
	end
	return Kit.faint("under ") .. money(r.limit)
end

local STATE = {
	done = function() return Kit.tint(Theme.color.success, "have") end,
	under = function() return Kit.tint(Theme.color.success, "at your price") end,
	over = function() return Kit.faint("over") end,
	unlisted = function() return Kit.faint("not in scan") end,
	unpriced = function() return Kit.faint("no price") end,
}

-- The Buy button of a row: a press finds the item (the Buy tab's search), the next buys it, a commodity's
-- quote is confirmed on the press after.
local function buyLabel(e)
	local chosen = ns.ah.shopChosen
	if not (chosen and chosen.itemId == e.itemId and chosen.maxUnit == e.maxUnit and chosen.pct == e.pct) then
		return "Find"
	end
	return ns.ah.purchase and ns.ah.purchase.quoted and "Confirm" or "Buy"
end

local function drawList(page, list, items)
	page.table:Hide()
	page.buy:Hide()
	page.items:Show()
	local rows = View.shopRows(list.entries, {
		have = Client.have,
		cheapest = function(id)
			local it = items and items[id]
			return it and it.cheapest
		end,
		market = market,
		limit = ns.Shopping.limit,
	})
	local chosen = ns.ah.shopChosen
	local lines, under = {}, 0
	for i, r in ipairs(rows) do
		under = under + (r.state == "under" and 1 or 0)
		if i <= SHOP_ROWS then
			local e = r.entry
			lines[i] = { icon = Client.itemIcon(r.id), chosen = chosen ~= nil and chosen.itemId == r.id and chosen.maxUnit == e.maxUnit and chosen.pct == e.pct,
				cells = { Kit.itemName(r.id), maxText(r), r.upTo and string.format("%d / %d", r.have, r.upTo) or tostring(r.have), money(r.cheapest), STATE[r.state]() },
				buttons = { [6] = r.state ~= "done" and { label = buyLabel(e), onClick = function()
					Kit.buy(e)
					ns.AuctionHouseWindow.redraw()
				end } or nil } }
		end
	end
	page.items:Draw(lines)
	local what = list.queue and "What the craft queue still needs, at the prices set in the hub."
		or list.profile and "The buy rules of your active sale profile."
		or "Your list, as the hub's Shopping lists page keeps it."
	page.intro:SetText(what .. " Find searches the auction house; Buy then buys at or under the max price.")
	if #rows == 0 then
		page.total:SetText(Kit.faint("Nothing on this list yet: Edit lists adds items."))
	else
		page.total:SetText(string.format("%d of %d at or under your price in your last scan", under, #rows)
			.. (#rows > SHOP_ROWS and Kit.faint(string.format("  (the first %d shown)", SHOP_ROWS)) or ""))
	end
end

local function drawShopping(page)
	local m = materials()
	local items = scanItems()
	local _, _, shown = ns.Lists.lists()
	local lines, chosen = View.shopLists(shown, ns.auctionSettings().list, settings().shop, m and #m.lines or nil)
	for i, b in ipairs(page.lists) do
		local line = lines[i]
		b.line = line
		b:SetShown(line ~= nil)
		if line then
			b.on:SetShown(line.chosen == true)
			b.edge:SetShown(line.chosen == true)
			local hex = line.chosen and Theme.color.accent or line.kind == "own" and Theme.color.text or Theme.color.textMuted
			b.text:SetText(Kit.tint(hex, line.name))
			b.n:SetText(line.n and tostring(line.n) or "")
		end
	end
	if chosen.kind == "materials" then
		drawMaterials(page, m, items)
	else
		drawList(page, shown[chosen.key], items)
	end
	page.note:SetText(Kit.note("shop"))
end

-- Deals -----------------------------------------------------------------------------------------------

local DEAL_ROWS = 16

local function buildDeals(page)
	page.intro = UI.Text(page, "", { size = "xs", tone = "muted" })
	page.intro:SetPoint("TOPLEFT", 4, -4)
	page.table = Kit.Table(page, { { title = "Item" }, { title = "Price", width = 96, align = "RIGHT" }, { title = "Units", width = 56, align = "RIGHT" },
		{ title = "Vendor pays", width = 96, align = "RIGHT" }, { title = "Market", width = 96, align = "RIGHT" }, { title = "Why", width = 110, align = "RIGHT", size = "xs" },
		{ title = "Gain a unit", width = 96, align = "RIGHT" } }, DEAL_ROWS, 26)
	page.table:SetPoint("TOPLEFT", 0, -24)
	page.table:SetPoint("RIGHT", page, "RIGHT")
end

local function drawDeals(page)
	local _, scan = scanItems()
	local all = deals() or {}
	local lines = {}
	for i = 1, math.min(DEAL_ROWS, #all) do
		local x = all[i]
		local reason = x.kind == "vendor" and Kit.tint(Theme.color.success, "under vendor")
			or Kit.tint(Theme.color.gold, string.format("%d%% of market", math.floor(100 * x.unit / x.market + 0.5)))
		lines[i] = { icon = Client.itemIcon(x.id), cells = { Kit.itemName(x.id), money(x.unit), tostring(x.units), money(x.vendor), money(x.market), reason,
			Kit.tint(Theme.color.success, "+") .. money(x.gain) },
			onClick = function()
				local f = filters()
				state.chosen, f.query = x.id, ""
				f.stamp, f.resets = f.stamp + 1, f.resets + 1
				ns.AuctionHouseWindow.open("browse")
			end }
	end
	page.table:Draw(lines)
	page.intro:SetText(scan and string.format("From your scan %s: %d listed under what a vendor pays, or at 60%% of market value or less. A click shows it in Browse.",
		ns.Views.ago(scan.t, ns.now()), #all) or Kit.tint(Theme.color.warning, "Scan the auction house: Deals reads your latest scan."))
end

-- The window ------------------------------------------------------------------------------------------

local BUILD = { browse = buildBrowse, sell = buildSell, auctions = buildAuctions, shopping = buildShopping, deals = buildDeals }
local DRAW = { browse = drawBrowse, sell = drawSell, auctions = drawAuctions, shopping = drawShopping, deals = drawDeals }

-- The named button Space clicks on Sell (SetOverrideBindingClick takes a global name): a key press is a
-- hardware event, as a click is, so it may post.
local key = CreateFrame("Button", "GoldForeverAuctionHousePost", UIParent)
key:Hide()
key:SetScript("OnClick", function()
	if settings().tab ~= "sell" then
		return
	end
	-- The chosen row at its own price; a held one only by its Post anyway button.
	local chosen
	if ns.AuctionPanel then
		chosen = select(2, ns.AuctionPanel.state())
	end
	if View.spacePosts(chosen) then
		ns.safely("auction house post", Kit.post, nil)
		state.sellPosted = true
	end
	ns.AuctionHouseWindow.redraw()
end)

-- Space posts while Sell shows; elsewhere it jumps. In combat, bindings change once the fight ends.
local function bindSpace(f)
	if not SetOverrideBindingClick then
		return
	end
	if ns.inCombat() then
		ns.afterCombat("auction house window", function()
			bindSpace(f)
		end)
		return
	end
	local want = f:IsShown() and settings().tab == "sell"
	if want and not f.spaceBound then
		SetOverrideBindingClick(f, true, "SPACE", "GoldForeverAuctionHousePost")
	elseif not want and f.spaceBound then
		ClearOverrideBindings(f)
	end
	f.spaceBound = want
end

local function build()
	local f = UI.Dialog({ window = true, width = W, height = H, name = "GoldForeverAuctionHouseWindow", strata = "HIGH", movable = true,
		store = Kit.place, at = { "CENTER", 0, 30 }, icon = "gavel", title = "Auction House", titleTone = "accent", close = function()
			Client.close()
		end })
	f:Hide()
	buildHeader(f)
	f.pages = {}
	for _, p in ipairs(PAGES) do
		local page = CreateFrame("Frame", nil, f)
		page:SetPoint("TOPLEFT", PAD + NAV + 14, -TOP)
		page:SetPoint("BOTTOMRIGHT", -PAD, PAD)
		page:Hide()
		BUILD[p.key](page)
		f.pages[p.key] = page
	end
	f:HookScript("OnShow", bindSpace)
	f:HookScript("OnHide", bindSpace)
	return f
end

local windows = UI.perLook(build, function(f)
	f:Restore()
end)

local function drawNav(f, tab)
	local counts = {}
	local all = deals()
	counts.deals = all and #all or nil
	local owned = ns.AuctionPanel and ns.AuctionPanel.owned and ns.AuctionPanel.owned()
	counts.auctions = owned and #owned > 0 and #owned or nil
	local rows = ns.AuctionPanel and ns.AuctionPanel.state and ns.AuctionPanel.state()
	counts.sell = rows and #rows > 0 and #rows or nil
	for _, b in ipairs(f.nav) do
		local on = b.key == tab
		b.on:SetShown(on)
		b.edge:SetShown(on)
		b.icon:SetTone(on and "accent" or "muted")
		b.count:SetText(counts[b.key] and tostring(counts[b.key]) or "")
	end
	f.navHint:SetText("Gold Forever's auction panel and Blizzard's window are a click away: Blizzard window, top right.")
end

local function currentTab()
	local tab = settings().tab
	return DRAW[tab] and tab or "browse"
end

-- Draws the window; reread: the bags read again for Sell.
local function draw(reread)
	local f = windows.frame
	if not f or not f:IsShown() then
		return
	end
	local tab = currentTab()
	Kit.mark(f, "Interface\\Icons\\INV_Misc_Coin_02", "gavel")
	drawHeader(f)
	drawNav(f, tab)
	for key, page in pairs(f.pages) do
		page:SetShown(key == tab)
	end
	DRAW[tab](f.pages[tab], reread)
	bindSpace(f)
end

local function redraw()
	ns.safely("auction house window", draw, false)
end

local function refresh()
	ns.safely("auction house window", draw, true)
end

-- What changes by itself while the window shows, once a second: the scan's bar, the pages' counts and the
-- live answers (Browse's chosen item, Sell, My auctions, Shopping). Lists and deals are drawn on a real
-- change (addon#116: drawn every second, they froze the game on a busy market); a new scan is one.
local LIVE = { browse = drawDetail, sell = drawSell, auctions = drawAuctions, shopping = drawShopping }
local function tick()
	local f = windows.frame
	if not f or not f:IsShown() then
		return
	end
	if ns.price.latestScan() ~= state.scan then
		return draw(false)
	end
	local tab = currentTab()
	drawHeader(f)
	drawNav(f, tab)
	if LIVE[tab] then
		LIVE[tab](f.pages[tab], false)
	end
end

local ticker

local function show()
	local f = windows:get()
	f:Restore()
	f:Show()
	refresh()
	-- The scan's bar and the live answers, once a second while the window shows.
	if not ticker then
		ticker = C_Timer.NewTicker(1, function()
			ns.safely("auction house window", tick)
		end)
	end
end

local function hide()
	if windows.frame then
		windows.frame:Hide()
	end
	if ticker and ticker.Cancel then
		ticker:Cancel()
	end
	ticker = nil
end

-- A page chosen; My auctions reads the auctions at its first opening this visit.
local function open(tab)
	settings().tab = tab
	state.offset = 0
	if tab == "auctions" and not state.checked then
		state.checked = true
		Kit.checkOwned()
	end
	refresh()
end

windows:onLook("auction house window", refresh)
-- The client said what more items are: Browse's filters read them.
ns.listen("auctionHouseItemInfo", "auction house window", redraw)

ns.AuctionHouseWindow = {
	show = show,
	hide = hide,
	refresh = refresh,
	redraw = redraw,
	-- What the ticker draws each second (the performance check calls it: tests/ahwindow_perf.lua).
	tick = function()
		ns.safely("auction house window", tick)
	end,
	open = open,
	shown = function()
		return windows.frame ~= nil and windows.frame:IsShown()
	end,
	frame = function()
		return windows.frame
	end,
	-- A new visit: My auctions reads them again at its first opening.
	visit = function()
		-- The panel's books are cleared at each close: the chosen Sell row is searched again.
		state.checked, state.sellSearched, state.sellPosted = nil, nil, nil
	end,
	-- For the preview: Browse's filters set ({ query, category, minLevel, maxLevel, rarity, usable }).
	filter = function(set)
		local f = filters()
		for k, v in pairs(set) do
			f[k] = v
		end
		f.stamp, f.resets = f.stamp + 1, f.resets + 1
		redraw()
	end,
	-- For the preview: an item chosen in Browse.
	choose = function(id)
		state.chosen = id
		redraw()
	end,
}
