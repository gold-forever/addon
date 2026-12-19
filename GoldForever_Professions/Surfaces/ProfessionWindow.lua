-- Gold Forever: Professions, the profession window (design 018 decisions 2 to 6): in place of the game's,
-- the skill bar along its top (steady while crafting: the batch bar under it counts the crafts), Levelling or Crafting, the
-- Learned / Unlearned / All tabs, the recipes each with its profit, and the chosen recipe's details: its
-- colour and odds of a point, its reagents (held, in the bags, in the bank, and their cost and source),
-- what it costs, brings back and earns by route (the AH / vendor switch), an amount, Create and Create all.
-- While levelling, the character's own path (gf#435): a strip under the bar with the next step and what
-- comes first, the path's marks on the bar, the current step's recipe pinned and marked, a Path tab.
-- Along its left edge a column of tabs (decision 14, ProfessionsTabRow): the Overview (ProfessionsOverview) is
-- its first page, then a tab a profession spell. Under the bar while crafting, the batch bar.

local _, ns = ...
local L = ns.L
local Theme, UI = ns.Theme, ns.UI
local View, Client, Kit, Shopping, Path = ns.ProfessionsView, ns.ProfessionsClient, ns.ProfessionsKit, ns.ProfessionsShopping, ns.ProfessionsPath
local EnchantSlot = ns.ProfessionsEnchantSlot
local F = ns.DataFormat.field

local W, H = 860 + Kit.RAIL, 616
local LIST_W, ROW, ROWS = 330, 22, 16
local ICON, BIG_ICON = 18, 40
local REAGENTS, REAGENT_ROW = 8, 22
local TOP_OF_COLUMNS = 190
local SEARCH_AIR = 8 -- between the list's tabs and its search
local STRIP = 28
local CAST = 20 -- the batch bar's line, kept under the skill bar whether crafting or not (below the maximum)
local BAR_TOP, BAR_H = 84, 18
-- At the profession's maximum there is no strip (addon#112): the lists this far under the skill bar, the window
-- shorter by what that saves.
local MAXED_GAP = 8
local MAXED_SAVES = (TOP_OF_COLUMNS - 26) - (BAR_TOP + BAR_H + MAXED_GAP)
-- A profession with no guide below its maximum (addon#115, owner 2026-12-19): no strip either, but the skill bar
-- stays while crafting, the batch bar's line under it; the lists under that line.
local BARE_SAVES = MAXED_SAVES - (CAST + 4)
local LINGER = 1.5 -- seconds a batch's bar stays once it is done or stopped
local HEAD_ROW = 16
local TAB_PAD, TAB_PAD_LEAST, TAB_GAP = 28, 10, 4
-- The font's width in game runs wider than GetStringWidth says on a label not yet drawn: room kept spare.
local TAB_SLACK = 12

local state = {
	recipes = {}, -- the open profession's, as Kit.recipes gives them
	lines = {}, -- the list's lines: { header = text } or { recipe = r }
	offset = 0, -- the first line the list shows
	query = "",
	amount = 1,
	page = "profession", -- the tab shown: "overview" or "profession"
	open = false, -- a profession of the character's own is open in the window (TRADE_SKILL_SHOW to its close)
	-- route: the path on the chosen route while levelling, nil without one (why: "absent", "none", "noScan" or
	-- "working"); own: it is the addon's own (ProfessionsPlanning), not the companion's; placed: it at the
	-- character's skill (ProfessionsPath.place)
}

local GROUP = {
	path = L["On your path"],
	orange = L["Orange: always a point"],
	yellow = L["Yellow: likely a point"],
	green = L["Green: sometimes a point"],
	grey = L["Grey: no more points"],
	none = L["No colour"],
}

local COLOUR_NAME = { orange = L["orange"], yellow = L["yellow"], green = L["green"], grey = L["grey"], none = L["too low"] }

local function settings()
	return Kit.settings()
end

-- New labels on a row of page tabs, each as wide as its label, all of them within `room` (ProfessionsView.fitTabs).
local function relabel(bar, texts, room)
	local widths, shown = {}, {}
	for i, b in ipairs(bar.buttons) do
		b.label:SetText(Theme.skin.titleCaps and ns.upper(texts[i]) or texts[i])
		if b:IsShown() then
			shown[#shown + 1] = b
			widths[#widths + 1] = b.label:GetStringWidth() or 50
		end
	end
	local pad = View.fitTabs(widths, room - TAB_SLACK, TAB_GAP, TAB_PAD, TAB_PAD_LEAST)
	local x = 0
	for i, b in ipairs(shown) do
		b:SetWidth(widths[i] + pad)
		b:ClearAllPoints()
		b:SetPoint("BOTTOMLEFT", x, 0)
		x = x + widths[i] + pad + TAB_GAP
	end
	bar:SetWidth(math.max(1, x - TAB_GAP))
end

-- A recipe's line on the right of the list: its profit, or how it is learned.
local function rightOf(r)
	if not r.learned then
		return Kit.faint(L["not learned"])
	end
	local waiting = Kit.cooldownLeft(r.cooldown)
	if waiting then
		return waiting
	end
	if r.quote and r.quote.gear and r.quote.profit then
		return Kit.faint(UI.layout.plain(Kit.profit(r.quote.profit)))
	end
	return r.profit and Kit.profit(r.profit) or ""
end

-- The item a recipe makes, nil for one that makes none (an enchant) or one the catalogue lacks.
local function recipeItem(r)
	return r.quote and r.quote.recipe.output
end

-- A recipe's icon: the client's, else that of the item it makes; nil without either.
local function recipeIcon(r)
	return r.icon or Client.itemIcon(recipeItem(r))
end

local function listRow(parent, i, onClick)
	local b = CreateFrame("Button", nil, parent)
	b:SetHeight(ROW)
	b:SetPoint("TOPLEFT", 0, -(i - 1) * ROW)
	b:SetPoint("RIGHT", parent, "RIGHT")
	-- The chosen recipe: tinted, with a bar along its left edge. A group's header: on the surface, ruled above.
	b.on = UI.solid(b, "BACKGROUND", Theme.color.info, 0.2)
	b.on:SetAllPoints()
	b.edge = UI.solid(b, "BORDER", Theme.color.info)
	b.edge:SetPoint("TOPLEFT")
	b.edge:SetPoint("BOTTOMLEFT")
	b.edge:SetWidth(2)
	-- The path's current step: a gold bar along the left edge.
	b.path = UI.solid(b, "BORDER", Theme.color.gold)
	b.path:SetPoint("TOPLEFT")
	b.path:SetPoint("BOTTOMLEFT")
	b.path:SetWidth(3)
	b.group = UI.solid(b, "BACKGROUND", Theme.color.surface)
	b.group:SetAllPoints()
	b.rule = UI.solid(b, "BORDER", Theme.color.border)
	b.rule:SetPoint("TOPLEFT")
	b.rule:SetPoint("TOPRIGHT")
	b.rule:SetHeight(1)
	b.icon = Kit.Icon(b, ICON)
	b.icon:SetPoint("LEFT", 6, 0)
	b.name = UI.Text(b, "", { size = "sm" })
	b.name:SetPoint("LEFT", b.icon, "RIGHT", 6, 0)
	b.name:SetPoint("RIGHT", b, "RIGHT", -104, 0)
	b.right = UI.Text(b, "", { size = "xs", align = "RIGHT" })
	b.right:SetPoint("RIGHT", -6, 0)
	b.right:SetWidth(96)
	b:SetScript("OnClick", function(self)
		if self.recipe or self.step then
			onClick(self.recipe, self.step)
		end
	end)
	return b
end

-- The layout (kind): "level" below the profession's maximum, "maxed" at it (addon#112), "bare" below it with no
-- guide (addon#115). Level: the batch bar's line under the skill bar and the lists under the strip, steady whether
-- crafting or not. Maxed: no strip, so the lists right under the skill bar and the batch bar in the bar's own row.
-- Bare: no strip, the batch bar's line under the skill bar and the lists under that line. Placed again only when
-- the kind changes.
local SAVES = { level = 0, maxed = MAXED_SAVES, bare = BARE_SAVES }
local function lay(f, kind)
	if f.layout == kind then
		return
	end
	f.layout, f.maxed = kind, kind == "maxed"
	local maxed = f.maxed
	local p, cast = f.content, f.cast
	-- The note's line (at the rank's cap) is under the lists' top without the strip; the bar's own "rank's cap" says it.
	f.note:SetShown(kind == "level")
	cast:ClearAllPoints()
	if maxed then
		cast:SetPoint("TOPLEFT", f.bar, "TOPLEFT")
		cast:SetPoint("BOTTOMRIGHT", f.bar, "BOTTOMRIGHT")
	else
		cast:SetPoint("TOPLEFT", f.bar, "BOTTOMLEFT", 0, -4)
		cast:SetPoint("RIGHT", f, "RIGHT", -14, 0)
		cast:SetHeight(CAST)
	end
	local top = -(TOP_OF_COLUMNS - 26) + SAVES[kind]
	for _, panel in ipairs({ f.listPanel, f.detail }) do
		panel:ClearAllPoints()
	end
	f.listPanel:SetPoint("TOPLEFT", p, "TOPLEFT", 14, top)
	f.listPanel:SetPoint("BOTTOMLEFT", p, "BOTTOMLEFT", 14, 14)
	f.detail:SetPoint("TOPLEFT", p, "TOPLEFT", 14 + LIST_W + 16, top)
	f.detail:SetPoint("BOTTOMRIGHT", p, "BOTTOMRIGHT", -14, 14)
end

local function build()
	local f = UI.Dialog({ window = true, width = W, height = H, name = "GoldForeverProfessionWindow", strata = "HIGH", movable = true,
		store = Kit.place("window"), at = { "CENTER", 0, 40 }, icon = "flask-conical", title = "", titleTone = "accent", close = function()
			ns.ProfessionWindow.close()
		end })
	f:Hide()
	f.sub = UI.Text(f, L["Gold Forever: Professions"], { size = "xs", tone = "faint" })
	f.sub:SetPoint("LEFT", f.heading, "RIGHT", 10, 0)

	-- The Overview tab's page (ProfessionsOverview), and the open profession's: under the title, right of the
	-- column of tabs.
	f.overviewPage = ns.ProfessionsOverview.build(f)
	local p = CreateFrame("Frame", nil, f)
	p:SetPoint("TOPLEFT", Kit.RAIL, 0)
	p:SetPoint("BOTTOMRIGHT")
	f.content = p

	-- The controls under the title: the mode, the route, the shopping list, the game's window.
	f.mode = UI.TabBar(p, { { key = "level", label = L["Levelling"] }, { key = "craft", label = L["Crafting"] } }, function(key)
		settings().mode = key
		ns.ProfessionWindow.redraw()
	end)
	f.mode:SetPoint("TOPLEFT", 14, -42)
	f.route = UI.TabBar(p, { { key = "auction", label = L["Sell on the AH"] }, { key = "vendor", label = L["Sell to a vendor"] } }, function(key)
		settings().route = key
		ns.ProfessionWindow.refresh()
	end)
	f.route:SetPoint("LEFT", f.mode, "RIGHT", 12, 0)
	f.blizzard = UI.Button(p, L["Blizzard window"], function()
		ns.ProfessionsTakeover.useBlizzard(true)
	end, { kind = "ghost", height = 24 })
	f.blizzard:SetPoint("TOPRIGHT", -14, -44)
	f.list = UI.Button(p, L["Shopping list"], function()
		ns.ProfessionsShoppingList.toggle()
	end, { width = 140, height = 24 })
	f.list:SetPoint("RIGHT", f.blizzard, "LEFT", -8, 0)

	-- The bar, and the line under it: the rank's cap, or the batch.
	f.bar = Kit.Bar(p, BAR_H)
	f.bar:SetPoint("TOPLEFT", 14, -BAR_TOP)
	f.bar:SetPoint("TOPRIGHT", -14, -BAR_TOP)

	-- The batch bar's line under it (addon#108), empty but while crafting: a segment a craft with the batch's
	-- time left, the recipe's name and "23 / 33 crafted" on it, the item's icon at its end. A line of its own,
	-- so nothing moves.
	local cast = CreateFrame("Frame", nil, p)
	cast.bar = UI.Bar(cast, 1, {}, CAST)
	cast.bar:SetPoint("LEFT")
	cast.bar:SetPoint("RIGHT", -(CAST + 4), 0)
	cast.dividers = {}
	cast.clock = UI.Text(cast.bar, "", { size = "sm", medium = true, outline = true })
	cast.clock:SetPoint("LEFT", 6, 0)
	cast.name = UI.Text(cast.bar, "", { size = "sm", outline = true })
	cast.name:SetPoint("LEFT", cast.clock, "RIGHT", 8, 0)
	cast.count = UI.Text(cast.bar, "", { size = "sm", outline = true, align = "RIGHT" })
	cast.count:SetPoint("RIGHT", -6, 0)
	cast.name:SetPoint("RIGHT", cast.count, "LEFT", -6, 0)
	-- The item's icon as tall as the bar (Kit.Icon adds its 1 px rim on each side).
	cast.icon = Kit.Icon(cast.bar, CAST - 2)
	cast.icon:SetPoint("LEFT", cast.bar, "RIGHT", 4, 0)
	cast.bar:SetScript("OnUpdate", function()
		ns.ProfessionWindow.drawCast()
	end)
	cast.bar:Hide()
	f.cast = cast

	f.note = UI.Text(p, "", { size = "xs", tone = "muted" })
	f.note:SetPoint("TOPLEFT", cast, "BOTTOMLEFT", 0, -8)
	f.note:SetPoint("RIGHT", f, "RIGHT", -14, 0)

	-- The path strip, in the note's place while levelling: what to do next, Show, + Next path step, Path.
	local strip = UI.Panel(p, { color = Theme.color.accentSoft, borderColor = Theme.color.border })
	strip:SetPoint("TOPLEFT", cast, "BOTTOMLEFT", 0, -4)
	strip:SetPoint("RIGHT", f, "RIGHT", -14, 0)
	strip:SetHeight(STRIP)
	f.strip = strip
	strip.path = UI.Button(strip, L["Path"], function()
		settings().tab = "path"
		state.offset = 0
		ns.ProfessionWindow.redraw()
	end, { kind = "ghost", width = 120, height = 22 })
	strip.path:SetPoint("RIGHT", -4, 0)
	strip.add = UI.Button(strip, L["+ Next path step"], function()
		ns.ProfessionWindow.addNextStep()
	end, { height = 22 })
	strip.add:SetPoint("RIGHT", strip.path, "LEFT", -6, 0)
	strip.show = UI.Button(strip, L["Show"], function()
		local step = state.placed and state.placed.step
		if step then
			state.chosen, state.amount, state.offset = step[F.recipeId], 1, 0
			ns.ProfessionWindow.redraw()
		end
	end, { kind = "ghost", height = 22 })
	strip.show:SetPoint("RIGHT", strip.add, "LEFT", -6, 0)
	-- The next step's item (addon#114), its tooltip on hover.
	strip.icon = Kit.Icon(strip, ICON)
	strip.icon:SetPoint("LEFT", 6, 0)
	strip.text = UI.Text(strip, "", { size = "xs" })
	strip.text:SetPoint("LEFT", 8, 0)
	strip.text:SetPoint("RIGHT", strip.show, "LEFT", -8, 0)

	-- The list, on a sunken panel: tabs, search, the recipes in groups; the wheel scrolls it.
	local list = UI.Panel(p, { color = Theme.color.surfaceSunken, borderColor = Theme.color.border })
	list:SetWidth(LIST_W)
	f.listPanel = list
	f.tabs = UI.TabBar(list, { { key = "learned", label = L["Learned"] }, { key = "unlearned", label = L["Unlearned"] }, { key = "all", label = L["All"] },
		{ key = "path", label = L["Path"] } },
		function(key)
			settings().tab = key
			state.offset = 0
			ns.ProfessionWindow.redraw()
		end, { variant = "underline" })
	f.tabs:SetPoint("TOPLEFT", 6, -4)
	f.search = UI.SearchBox(list, L["Search recipes"], function(text)
		state.query, state.offset = text, 0
		ns.ProfessionWindow.redraw()
	end)
	-- Under the tabs (40 high, from 4 down) with air between (addon#112).
	f.search:SetPoint("TOPLEFT", 6, -4 - 40 - SEARCH_AIR)
	f.search:SetWidth(LIST_W - 12)
	local rows = CreateFrame("Frame", nil, list)
	rows:SetPoint("TOPLEFT", 0, -4 - 40 - SEARCH_AIR - 34)
	rows:SetSize(LIST_W, ROWS * ROW)
	rows:EnableMouseWheel(true)
	rows:SetScript("OnMouseWheel", function(_, delta)
		state.offset = math.max(0, math.min(#state.lines - ROWS, state.offset - delta * 3))
		ns.ProfessionWindow.redraw()
	end)
	f.rows = {}
	for i = 1, ROWS do
		f.rows[i] = listRow(rows, i, function(recipe, step)
			state.chosen, state.amount = recipe and recipe.id or step[F.recipeId], 1
			ns.ProfessionWindow.redraw()
		end)
	end

	-- The details.
	local d = UI.Panel(p, { color = Theme.color.surfaceRaised, borderColor = Theme.color.border })
	f.detail = d
	-- The head: what the recipe makes as a large icon, its name and the chips beside it.
	d.icon = Kit.Icon(d, BIG_ICON)
	d.icon:SetPoint("TOPLEFT", 12, -12)
	d.name = UI.Text(d, "", { size = "lg", medium = true, wrap = true })
	d.name:SetPoint("TOPLEFT", d.icon, "TOPRIGHT", 10, -2)
	d.name:SetPoint("RIGHT", d, "RIGHT", -14, 0)
	d.chips = UI.Text(d, "", { size = "xs", tone = "muted" })
	d.chips:SetPoint("TOPLEFT", d.name, "BOTTOMLEFT", 0, -6)
	d.chips:SetPoint("RIGHT", d, "RIGHT", -14, 0)
	d.howto = UI.Text(d, "", { size = "xs", wrap = true })
	d.howto:SetPoint("TOPLEFT", d.icon, "BOTTOMLEFT", 2, -10)
	d.howto:SetPoint("RIGHT", d, "RIGHT", -14, 0)
	-- The reagents' table: icon, name, held of needed, bags, bank, cost and source.
	local COLS = { { L["Reagents"], 14 + ICON + 8, "LEFT" }, { L["Have"], -230, "RIGHT" }, { L["Bags"], -180, "RIGHT" }, { L["Bank"], -130, "RIGHT" }, { L["Cost"], -14, "RIGHT" } }
	d.table = CreateFrame("Frame", nil, d)
	d.table:SetPoint("TOPLEFT", d.howto, "BOTTOMLEFT", -14, -10)
	d.table:SetPoint("RIGHT", d, "RIGHT")
	d.table:SetHeight(HEAD_ROW + REAGENTS * REAGENT_ROW)
	local function cell(row, y, col, tone)
		local t = UI.Text(d.table, "", { size = "xs", tone = tone, align = col[3] })
		if col[3] == "LEFT" then
			t:SetPoint("TOPLEFT", col[2], y)
			t:SetWidth(160)
		else
			t:SetPoint("TOPRIGHT", col[2], y)
			t:SetWidth(col[2] == -14 and 116 or 46)
		end
		row[#row + 1] = t
		return t
	end
	local head = {}
	for _, col in ipairs(COLS) do
		cell(head, 0, col, "faint"):SetText(ns.upper(col[1]))
	end
	d.reagents = {}
	for i = 1, REAGENTS do
		local row = {}
		local y = -HEAD_ROW - (i - 1) * REAGENT_ROW
		row.icon = Kit.Icon(d.table, ICON)
		row.icon:SetPoint("TOPLEFT", 14, y)
		for _, col in ipairs(COLS) do
			cell(row, y - 4, col)
		end
		d.reagents[i] = row
	end
	d.sums = {}
	for i = 1, 3 do
		local k = UI.Text(d, "", { size = "sm", tone = "accent" })
		k:SetPoint("TOPLEFT", d.table, "BOTTOMLEFT", 14, -8 - (i - 1) * 20)
		local v = UI.Text(d, "", { size = "sm", medium = i == 3, align = "RIGHT" })
		v:SetPoint("TOPRIGHT", d.table, "BOTTOMRIGHT", -14, -8 - (i - 1) * 20)
		v:SetWidth(260)
		d.sums[i] = { k, v }
	end
	-- An enchant's item to enchant, under its reagents (ProfessionsEnchantSlot).
	d.target = EnchantSlot.build(d.table, function()
		ns.ProfessionWindow.redraw()
	end)
	-- The foot: an amount, the shopping list, Create all and Create.
	d.amount = Kit.Amount(d, function(n)
		state.amount = n
	end)
	d.amount:SetPoint("BOTTOMLEFT", 10, 12)
	d.add = UI.Button(d, L["Add to shopping list"], function()
		if state.chosen then
			Shopping.set(ns.queueList(), state.chosen, state.amount)
			ns.emit("queueChanged", "added")
		end
	end, { height = 24 })
	d.add:SetPoint("LEFT", d.amount, "RIGHT", 8, 0)
	d.create = UI.Button(d, L["Create"], function()
		ns.ProfessionWindow.craft(state.amount)
	end, { kind = "primary", width = 80, height = 24 })
	d.create:SetPoint("BOTTOMRIGHT", -12, 12)
	d.createAll = UI.Button(d, L["Create all"], function()
		ns.ProfessionWindow.craft(state.available or 0)
	end, { width = 110, height = 24 })
	d.createAll:SetPoint("RIGHT", d.create, "LEFT", -8, 0)
	lay(f, "level")
	return f
end

local windows = UI.perLook(build, function(f)
	f:Restore()
end)

local function find(id)
	for _, r in ipairs(state.recipes) do
		if r.id == id then
			return r
		end
	end
end

-- The Path tab's lines (ProfessionsPath.lines), after a note when the path is the addon's own.
local function pathLines(prof)
	local out = {}
	if state.own then
		out[1] = { header = L["Rough path: the companion's is better"] }
	end
	for _, line in ipairs(Path.lines(state.route, state.placed, prof.cap)) do
		out[#out + 1] = { path = line }
	end
	return out
end

-- The list's lines from the groups: a header, then its recipes.
local function lines(groups)
	local out = {}
	for _, g in ipairs(groups) do
		out[#out + 1] = { header = string.format("%s (%d)", GROUP[g.key] or (g.key ~= "" and g.key) or L["Other"], #g.recipes) }
		for _, r in ipairs(g.recipes) do
			out[#out + 1] = { recipe = r }
		end
	end
	return out
end

local function gold(text)
	return Theme.escape(Theme.color.gold) .. text .. "|r"
end

local function range(from, to)
	return string.format("%d-%d", from, to)
end

-- The current path step's recipe ID, nil without one.
local function currentRecipe()
	local step = state.placed and state.placed.step
	return step and step[F.recipeId]
end

-- A path step's crafts: what is left of the current one, all of a later one.
local function stepCrafts(line)
	return line.state == "current" and state.placed.left or line.step[F.crafts]
end

-- A path step's icon: its recipe's, else its item's; standing for the item, else the recipe (an enchant).
local function stepIcon(icon, step)
	local r = find(step[F.recipeId])
	icon:SetIcon(r and recipeIcon(r) or Client.itemIcon(step[F.itemId]), step[F.itemId] or r and recipeItem(r), step[F.recipeId])
end

-- A Path tab line: a step (done ones dimmed, the current one gold), a material of it another profession makes,
-- a rank to train, or skill without a step.
local function drawPathLine(row, line)
	local step, rank, gap, made = line.step, line.rank, line.gap, line.made
	local tint = line.state == "done" and Kit.faint or line.state == "current" and gold or function(t) return t end
	if step and not made then
		local r = find(step[F.recipeId])
		row.recipe, row.step = r, step
		stepIcon(row.icon, step)
		row.name:SetText(tint(string.format(L["%dx %s"], stepCrafts(line), Kit.stepName(step[F.recipeId], step[F.itemId], state.recipes))))
		row.right:SetText(tint(range(step[F.from], step[F.to])))
	elseif made then
		-- A material another profession makes, under its step (it chooses the step's recipe), then whether its
		-- recipe is learned from a trainer first.
		row.recipe, row.step = find(step[F.recipeId]), step
		if line.learn then
			row.icon:SetIcon(nil)
			row.name:SetText(tint(L["Learn it at the trainer first"]))
		else
			row.icon:SetIcon(Client.itemIcon(made.itemId), made.itemId)
			row.name:SetText(tint(Kit.makeLine(made.count, made.itemId, made.skillLine, made.on)))
		end
		row.right:SetText("")
	elseif rank then
		row.icon:SetIcon(nil)
		row.name:SetText(tint(string.format(L["Train %s"], rank[F.rank] or "")))
		row.right:SetText(tint(tostring(rank[F.at])))
	else
		row.icon:SetIcon(nil)
		row.name:SetText(Kit.faint(L["No step on this route"]))
		row.right:SetText(Kit.faint(range(gap[F.from], gap[F.to] or gap[F.from])))
	end
end

-- What the bags hold of an item, as Create all counts.
local function bagCount(id)
	return (Client.held(id))
end

local function drawList(f)
	local current = currentRecipe()
	for i, row in ipairs(f.rows) do
		local line = state.lines[state.offset + i]
		row.recipe, row.step = line and line.recipe, nil
		row:SetShown(line ~= nil)
		local header, r = line and line.header, line and line.recipe
		row.group:SetShown(header ~= nil)
		row.rule:SetShown(header ~= nil)
		row.name:SetAlpha(1)
		if header then
			row.icon:SetIcon(nil)
			row.name:SetText(Theme.escape(Theme.color.accent) .. header .. "|r")
			row.right:SetText("")
		elseif r then
			row.icon:SetIcon(recipeIcon(r), recipeItem(r), r.id)
			local step = r.id == current and state.placed.step
			row.name:SetText(Kit.recipeName(r, state.mode) .. View.listCount(View.makeable(r, bagCount)) .. (step and ("  " .. gold(range(step[F.from], step[F.to]))) or ""))
			row.right:SetText(rightOf(r))
			-- On cooldown it cannot be crafted: dimmed until it is ready.
			row.name:SetAlpha(Kit.cooldownLeft(r.cooldown) and 0.5 or 1)
		elseif line then
			drawPathLine(row, line.path)
		end
		local id = row.recipe and row.recipe.id or row.step and row.step[F.recipeId]
		row.on:SetShown(id ~= nil and id == state.chosen)
		row.edge:SetShown(id ~= nil and id == state.chosen)
		row.path:SetShown(id ~= nil and id == current and (line.recipe ~= nil or line.path.state == "current"))
	end
end

-- The reagents' rows: name, the bags' count over the need, bags, bank, cost and where it is bought.
local function drawReagents(d, q)
	local lines = q and q.lines or {}
	for i, row in ipairs(d.reagents) do
		local line = lines[i]
		if line then
			local bags, bank = Client.held(line.id)
			local have, enough = View.have(bags, line.needed)
			row.icon:SetIcon(Client.itemIcon(line.id), line.id)
			row[1]:SetText(Kit.itemName(line.id))
			row[2]:SetText(Theme.escape(enough and Theme.color.success or Theme.color.danger) .. have .. "|r")
			row[3]:SetText(tostring(bags))
			row[4]:SetText(tostring(bank))
			local source = line.from == "vendor" and L["vendor"] or L["AH"]
			row[5]:SetText(line.unit and (Kit.money(line.unit * line.needed) .. " " .. Kit.faint(source)) or Kit.faint(L["unknown"]))
		else
			row.icon:SetIcon(nil)
			for _, t in ipairs(row) do
				t:SetText("")
			end
		end
	end
end

-- What a recipe that makes no item (an enchant) sells for and earns: nothing to sell (addon#109). A hyphen: the
-- em dash is beyond what the fonts draw in every locale (tests/glyphs_test.lua).
local NONE = "-"

-- What a craft costs, brings back by route and earns.
local function drawSums(d, q, route)
	local s = d.sums
	s[1][1]:SetText(L["Buy for"])
	s[2][1]:SetText(route == "vendor" and L["Vendor pays"] or L["Sells for"])
	s[3][1]:SetText(L["Profit"])
	if not q then
		for _, pair in ipairs(s) do
			pair[2]:SetText("")
		end
		return
	end
	s[1][2]:SetText(q.cost and Kit.money(q.cost) or Kit.faint(L["unknown"]))
	if q.noItem then
		s[2][2]:SetText(Kit.faint(NONE))
		s[3][2]:SetText(Kit.faint(NONE))
		return
	end
	if q.random then
		s[2][2]:SetText(Kit.faint(L["random, can fail"]))
		s[3][2]:SetText("")
		return
	end
	s[2][2]:SetText(q.revenue and (Kit.money(q.revenue) .. (route == "vendor" and "" or Kit.faint(L[" after the cut"]))) or Kit.faint(L["unknown"]))
	local profit = Kit.profit(q.profit)
	s[3][2]:SetText(q.gear and q.profit and Kit.faint(UI.layout.plain(profit) .. L[", gear prices are rough"]) or profit)
end

-- The chips under the name: colour and odds at this skill, sold a day.
local function chips(r, prof)
	local parts = {}
	if r.colour and prof.skill < prof.top then
		local odds = View.odds(r.colour, View.chance(r.colour, prof.skill))
		parts[#parts + 1] = Theme.escape(Kit.colour(r.colour)) .. string.format(L["%s at %d"], COLOUR_NAME[r.colour] or r.colour, prof.skill) .. "|r" .. (odds and (" · " .. odds) or "")
	end
	local cooldown = r.cooldown
	if cooldown then
		parts[#parts + 1] = cooldown.ready and (Theme.escape(Theme.color.success) .. L["Cooldown: ready"] .. "|r")
			or (Theme.escape(Theme.color.danger) .. string.format(L["Cooldown: ready in %s"], ns.Views.duration(cooldown.left)) .. "|r")
	end
	local step = r.id == currentRecipe() and state.placed.step
	if step then
		parts[#parts + 1] = gold(string.format(L["Path step %s · %dx"], range(step[F.from], step[F.to]), state.placed.left))
	end
	local output = r.quote and r.quote.recipe.output
	local sold = output and ns.Prices.supply(output)
	if sold and sold > 0 then
		parts[#parts + 1] = string.format(L["~%s/day"], ns.Prices.perDay(sold))
	end
	return table.concat(parts, "   ")
end

-- How a recipe not learned is learned, and how many crafts pay its recipe item back where the client names one.
local function howto(r)
	if r.learned then
		return ""
	end
	local text = Client.source(r.id) or L["The game does not say how it is learned."]
	return Theme.escape(Theme.color.warning) .. L["Not learned yet"] .. "|r\n" .. text
end

local function drawDetail(f, prof, route)
	local d = f.detail
	local r = state.chosen and find(state.chosen)
	d.icon:SetIcon(r and recipeIcon(r), r and recipeItem(r), r and r.id)
	if not r then
		d.name:SetText(Kit.faint(L["Choose a recipe."]))
		d.chips:SetText("")
		d.howto:SetText("")
		drawReagents(d, nil)
		EnchantSlot.draw(d.target, nil, 0)
		drawSums(d, nil, route)
		d.add:Disable()
		d.create:Disable()
		d.createAll:Disable()
		return
	end
	local q = r.quote
	local yield = q and not q.random and q.recipe.yield ~= 1 and (q.recipe.yield .. "x ") or ""
	d.name:SetText(yield .. Kit.recipeName(r, state.mode))
	d.chips:SetText(chips(r, prof))
	d.howto:SetText(howto(r))
	drawReagents(d, q)
	EnchantSlot.draw(d.target, r, q and #q.lines or 0)
	drawSums(d, q, route)
	d.amount:SetAmount(state.amount)
	d.add:SetEnabled(q ~= nil)
	state.available = View.craftable(r.available, q and q.lines, bagCount)
	local craftable = r.learned and not state.batch and not Kit.cooldownLeft(r.cooldown)
	d.create:SetEnabled(craftable)
	d.createAll:SetEnabled(craftable and state.available > 0)
	d.createAll:SetLabel(string.format(L["Create all (%d)"], state.available))
end

local function drawBar(f, prof)
	local model = View.bar(prof.skill, prof.cap, prof.top)
	local marks = state.placed and Path.marks(state.placed)
	local right = model.maxed and L["maxed"] or model.cap and string.format(L["rank's cap %d"], model.cap) or ""
	if marks and marks.target then
		right = string.format(L["next stop %d"], marks.target) .. "   " .. right
	end
	f.bar:Skill(model, string.format("%s %d / %d", prof.name or "", prof.skill, model.max), right, marks)
	f.note:SetText(model.atCap and (Theme.escape(Theme.color.warning) .. L["At your rank's cap: train the next rank to go on."] .. "|r") or "")
end

local function warn(text)
	return Theme.escape(Theme.color.warning) .. text .. "|r"
end

-- Where the plan's first trainer is: its map, as the client names it; nil without one.
local function trainerPlace()
	local trainer = state.route[F.trainers] and state.route[F.trainers][1]
	return type(trainer) == "table" and Client.mapName(trainer[F.map]) or nil
end

-- One thing to do before the step's crafts (ProfessionsPath.first), as the strip says it.
local function firstText(x)
	local details = {}
	if x.kind == "train" then
		details[#details + 1] = x.cost and Kit.money(x.cost) or nil
		details[#details + 1] = x.level and string.format(L["level %d"], x.level) or nil
		details[#details + 1] = trainerPlace()
		local name = x.rank and x.rank[F.rank]
		local text = warn(name and string.format(L["Train %s first"], name) or L["Train the next rank first"])
		return text .. (#details > 0 and (" " .. Kit.faint(table.concat(details, " · "))) or "")
	elseif x.kind == "learn" then
		return warn(L["Learn it at the trainer first"]) .. (x.cost and (" " .. Kit.money(x.cost)) or "")
	end
	local price = x.price and (Kit.money(x.price) .. " " .. Kit.faint(x.vendor and L["vendor"] or L["AH"])) or ""
	return warn(string.format(L["Buy %s first"], Kit.itemName(x.itemId))) .. " " .. price
end

-- The strip's line: the next step with its crafts left, its cost and what it brings back, after the one
-- thing to do before it (the rest follow as each is done); without a path, how to get one; at the path's
-- end, where it ends.
local function stripText(prof)
	local placed = state.placed
	if not state.route then
		local how = state.why == "noScan" and L["Scan the auction house first: the path is worked out from its prices."]
			or state.why == "working" and L["Working out your path..."]
			or state.why == "none" and L["No path for this profession yet: the companion brings it at its next refresh."]
			or L["No path yet: the Gold Forever companion brings your character's own."]
		return state.why == "noScan" and warn(how) or Kit.faint(how)
	end
	local step = placed.step
	if not step then
		return Kit.faint(string.format(L["The path on this route ends at %d."], state.route[F.to] or prof.skill))
	end
	local parts = {}
	local first = Path.first(state.route, placed, { skill = prof.skill, cap = prof.cap and prof.cap < prof.top and prof.cap or nil, held = Client.stock,
		learned = function(id)
			local r = find(id)
			return r ~= nil and r.learned
		end })
	if first[1] then
		parts[#parts + 1] = firstText(first[1]) .. Kit.faint("  >  ")
	end
	local name = Kit.stepName(step[F.recipeId], step[F.itemId], state.recipes)
	parts[#parts + 1] = gold(L["Next:"]) .. " " .. string.format(L["%dx %s"], placed.left, name) .. " " .. Kit.faint("(" .. range(step[F.from], step[F.to]) .. ")")
	local money = {}
	money[#money + 1] = placed.cost and string.format(L["%s to buy"], Kit.money(placed.cost)) or nil
	money[#money + 1] = placed.back and string.format(L["%s back"], Kit.money(placed.back)) or nil
	if #money > 0 and not first[1] then
		parts[#parts + 1] = Kit.faint("  ·  ") .. table.concat(money, Kit.faint("  ·  "))
	end
	return table.concat(parts)
end

-- The strip while levelling, in the note's place; hidden while crafting and for a profession with no guide.
local function drawStrip(f, prof)
	local shown = state.mode == "level" and state.guided
	f.strip:SetShown(shown)
	if not shown then
		return
	end
	f.note:SetText("")
	f.strip.text:SetText(stripText(prof))
	local step = state.placed and state.placed.step
	if step then
		stepIcon(f.strip.icon, step)
	else
		f.strip.icon:SetIcon(nil)
	end
	f.strip.text:SetPoint("LEFT", f.strip.icon:IsShown() and (ICON + 14) or 8, 0)
	f.strip.show:SetShown(step ~= nil)
	f.strip.add:SetShown(step ~= nil)
	f.strip.path:SetShown(state.route ~= nil)
	if state.route then
		f.strip.path:SetLabel(string.format(L["Path (%d steps)"], #state.placed.steps))
	end
end

-- The window `h` tall, its top left where it is (addon#112): the column of tabs over it is placed by that corner,
-- and cannot follow it in combat.
local function fit(f, h)
	local left, top = f:GetLeft(), f:GetTop()
	if left and top and f:GetHeight() ~= h then
		f:ClearAllPoints()
		f:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", left, top)
	end
	f:SetHeight(h)
end

-- The Overview tab: every profession on its page, the open profession's controls out of sight; the window as
-- tall as the page needs (addon#112), and as its column of tabs.
local OVERVIEW_LEAST = 200
local function drawOverview(f)
	f.content:Hide()
	f.overviewPage:Show()
	f.heading:SetText(Theme.skin.titleCaps and ns.upper(L["Professions"]) or L["Professions"])
	f.sub:SetText(L["Gold Forever: Professions"])
	Kit.mark(f, nil, "book-open")
	ns.ProfessionsTabRow.refresh()
	fit(f, math.max(OVERVIEW_LEAST, ns.ProfessionsTabRow.bottom() + 14, ns.ProfessionsOverview.draw(f.overviewPage)))
end

-- The profession and its recipes read again. A read the client gives while it updates (during a craft: no
-- profession, one without a name, or an empty list) leaves the last one standing, so the header stays filled.
local function readProfession()
	local prof = View.steady(state.prof, Client.profession())
	local recipes = prof and Kit.recipes(prof.skill, settings().route) or {}
	if #recipes == 0 and prof == state.prof then
		recipes = state.recipes
	end
	state.prof, state.recipes = prof, recipes
end

-- Draws the window; reread: the profession and its recipes read and quoted again (a change in the game or
-- the route), else those last read are grouped and drawn again (a tab, a search, the wheel, a choice).
local function draw(reread)
	local f = windows.frame
	if not f or not f:IsShown() then
		return
	end
	if state.page == "overview" or not state.open then
		drawOverview(f)
		return
	end
	f.content:Show()
	f.overviewPage:Hide()
	if reread or not state.prof then
		readProfession()
	end
	local prof = state.prof
	if not prof then
		fit(f, H)
		return
	end
	-- A profession with no guide (addon#115: Smelting, Skinning…) gets no path, so no strip: "bare" below its
	-- maximum, where the skill bar stays while crafting.
	state.guided = View.guided(ns.ProfessionsData, prof.line)
	local kind = prof.skill >= prof.top and "maxed" or state.guided and "level" or "bare"
	lay(f, kind)
	fit(f, H - SAVES[kind])
	local s = settings()
	local mode = View.mode(s.mode, prof.skill, prof.top)
	state.mode = mode
	state.route, state.why, state.own = nil, nil, false
	if mode == "level" and state.guided then
		state.route, state.why, state.own = Kit.route(prof, s.route, state.recipes)
	end
	state.placed = state.route and Path.place(state.route, prof.skill) or nil
	-- The Path tab only with a path; chosen without one, the Learned tab.
	local tab = (s.tab == "path" and not state.route) and "learned" or s.tab
	f.heading:SetText(prof.name or "")
	-- A path the addon worked out: says the companion's is better, and where to get it.
	f.sub:SetText(state.own and (Theme.escape(Theme.color.warning) .. L["A rough path worked out in the game: the companion's is better. gold-forever.app/companion"] .. "|r")
		or L["Gold Forever: Professions"])
	Kit.mark(f, Kit.professionIcon(prof.line), "flask-conical")
	f.mode:Select(mode)
	f.mode.buttons[1]:SetEnabled(prof.skill < prof.top)
	f.route:Select(s.route)
	f.tabs:Select(tab)
	local learned, unlearned = View.counts(state.recipes)
	f.tabs.buttons[4]:SetShown(state.route ~= nil)
	relabel(f.tabs, { string.format(L["Learned (%d)"], learned), string.format(L["Unlearned (%d)"], unlearned), L["All"], L["Path"] }, LIST_W - 12)
	f.list:SetLabel(string.format(L["Shopping list (%d)"], #ns.queueList()))
	if tab == "path" then
		state.lines = pathLines(prof)
	else
		local path = state.placed and Path.recipes(state.placed)
		state.lines = lines(View.groups(state.recipes, { mode = mode, tab = tab, query = state.query, path = path }))
	end
	state.offset = math.max(0, math.min(state.offset, #state.lines - ROWS))
	if not (state.chosen and find(state.chosen)) then
		local first = currentRecipe()
		if not find(first) then
			first = state.lines[1] and state.lines[2] and state.lines[2].recipe and state.lines[2].recipe.id
		end
		state.chosen = first or nil
	end
	drawBar(f, prof)
	drawStrip(f, prof)
	drawList(f)
	drawDetail(f, prof, s.route)
	ns.ProfessionsTabRow.refresh()
end

local function refresh()
	draw(true)
end

-- The path's next step's crafts (ProfessionsPath.nextCrafts), nil without one.
local function nextCrafts()
	return state.placed and Path.nextCrafts(state.placed)
end

-- "+ Next path step": the current step's recipe on the shopping list, with the crafts left to buy for.
local function addNextStep()
	local add = nextCrafts()
	if add then
		Shopping.set(ns.queueList(), add.recipe, add.count)
		ns.emit("queueChanged", "added")
	end
end

local function redraw()
	draw(false)
end

-- The window on `page`, shown (where it was left) if it was not, the column of tabs along it.
local function open(page)
	state.page = page
	local f = windows.frame
	if not (f and f:IsShown()) then
		f = windows:get()
		f:Restore()
		f:Show()
	end
	ns.ProfessionsTabRow.attach(f)
	refresh()
end

-- A recipe shown, from a cooldown's row on the Overview (addon#112): chosen in the profession open when it is
-- one of its recipes, else its profession opened on it by the client (the choice kept for when it shows).
local function showRecipe(id)
	state.chosen, state.amount, state.offset = id, 1, 0
	if state.open and find(id) then
		open("profession")
	else
		Client.openRecipe(id)
	end
end

-- A profession of the character's own opened: the window on its page.
local function show()
	state.open = true
	open("profession")
end

local function hide()
	if windows.frame then
		windows.frame:Hide()
	end
	state.batch, state.prof, state.open, state.cast, state.ended = nil, nil, false, nil, nil
	EnchantSlot.reset()
end

-- The profession closed in the game: the window goes with it, but for one on the Overview, which stays.
local function professionClosed()
	if state.page == "overview" and windows.frame and windows.frame:IsShown() then
		state.batch, state.prof, state.open = nil, nil, false
		refresh()
		return
	end
	hide()
end

-- The window's X (and /gf prof on the Overview): the profession open in it closed with it.
local function close()
	if state.open then
		Client.close()
	end
	hide()
end

-- Crafts `n` of the chosen recipe, an enchant onto its item to enchant where one is set; the batch bar counts
-- them (a batch of one too).
local function craft(n)
	local r = state.chosen and find(state.chosen)
	if not r or n < 1 or state.batch then
		return
	end
	if Client.craft(r.id, n, EnchantSlot.target()) then
		state.batch = { recipe = r.id, name = r.name, icon = recipeIcon(r), item = recipeItem(r), total = n, done = 0 }
		state.ended = nil
		redraw()
	end
end

-- The batch the bar draws: the one crafted, else a craft cast outside one (the game's own Create) as one of one.
local function shownBatch()
	local b, c = state.batch, state.cast
	if b and not (c and c.spell ~= b.recipe) then
		return b
	end
	return c and { recipe = c.spell, name = c.name, icon = c.icon, item = c.item, total = 1, done = 0 }
end

-- A batch done or stopped: its bar as it was then, for a moment (LINGER), before it hides.
local function endBatch(batch)
	state.ended = { recipe = batch.recipe, name = batch.name, icon = batch.icon, item = batch.item, hideAt = GetTime() + LINGER,
		model = View.batchBar(batch, state.cast, GetTime() * 1000) }
	state.batch = nil
end

-- The dividers between the segments, placed again only when their number or the bar's width changes.
local function divide(bar, dividers, count)
	local width = bar:GetWidth() or 0
	if bar.divided == count .. "@" .. width then
		return
	end
	bar.divided = count .. "@" .. width
	for i = 1, math.max(#dividers, count) do
		local t = dividers[i]
		if not t then
			-- Over the fill, under the texts.
			t = UI.solid(bar, "ARTWORK", Theme.color.bg, 0.7)
			t:SetDrawLayer("ARTWORK", 7)
			dividers[i] = t
		end
		t:SetWidth(1)
		t:ClearAllPoints()
		t:SetPoint("TOPLEFT", width * i / (count + 1), 0)
		t:SetPoint("BOTTOMLEFT", width * i / (count + 1), 0)
		t:SetShown(i <= count)
	end
end

-- The batch bar drawn (addon#108): the batch's segments, how far the current craft is, the count, the time
-- the batch has left; hidden while nothing is crafted.
local function drawCast()
	local f = windows.frame
	local cast = f and f.cast
	if not cast then
		return
	end
	local ended = state.ended
	if ended and GetTime() >= ended.hideAt then
		state.ended, ended = nil, nil
	end
	local b = ended or shownBatch()
	local model = ended and ended.model or b and View.batchBar(b, state.cast, GetTime() * 1000)
	cast.bar:SetShown(model ~= nil)
	-- At the maximum the batch bar takes the skill bar's row, the bar out of its way meanwhile.
	f.bar:SetShown(not (f.maxed and model ~= nil))
	if not model then
		return
	end
	cast.bar:Set(model.total, { { value = model.value, color = Theme.color.accent } })
	divide(cast.bar, cast.dividers, model.dividers)
	cast.name:SetText(b.name or "")
	cast.count:SetText(string.format(L["%d / %d crafted"], model.done, model.total))
	cast.clock:SetText(View.clock(model.left))
	cast.icon:SetIcon(b.icon, b.item, b.recipe)
end

-- A cast of the batch's recipe: one more crafted; the batch ends with its last, or when a cast stops. The
-- recipes read again: Create all's count from the client after the craft.
local function crafted(spell)
	local batch = state.batch
	if batch and spell == batch.recipe then
		batch.done = batch.done + 1
		if batch.done >= batch.total then
			endBatch(batch)
		end
		refresh()
	end
end

-- A cast started (UNIT_SPELLCAST_START): a craft's fills its segment of the batch bar; its time, from
-- UnitCastingInfo, times the crafts after it.
local function casting(spell)
	local c = Client.casting()
	if not (c and state.open) then
		return
	end
	local r = find(spell)
	if not (c.tradeSkill or r) then
		return
	end
	state.cast = { spell = spell, name = r and r.name or c.name, icon = r and recipeIcon(r), item = r and recipeItem(r), start = c.start, finish = c.finish }
	if state.batch and state.batch.recipe == spell then
		state.batch.each = c.finish - c.start
	end
	drawCast()
end

-- A cast ended, crafted or not: between two crafts the batch bar stays, the next segment empty.
local function castEnded()
	state.cast = nil
	drawCast()
end

-- The batch's craft interrupted or failed: the bar stays where it stopped for a moment, the count as crafted.
local function stopped(spell)
	if state.batch and spell == state.batch.recipe then
		endBatch(state.batch)
		state.cast = nil
		drawCast()
		redraw()
	end
end

windows:onLook("profession window", refresh)

ns.ProfessionWindow = {
	show = show,
	hide = hide,
	close = close,
	professionClosed = professionClosed,
	-- The Overview tab, and the open profession's tab again.
	overview = function()
		open("overview")
	end,
	profession = function()
		if state.open then
			open("profession")
		end
	end,
	-- The tab shown: "overview" or "profession".
	page = function()
		return (state.page == "overview" or not state.open) and "overview" or "profession"
	end,
	-- The skill line of the profession open in the window, nil without one.
	openLine = function()
		return state.open and state.prof and state.prof.line or nil
	end,
	refresh = refresh,
	redraw = redraw,
	showRecipe = showRecipe,
	craft = craft,
	crafted = crafted,
	casting = casting,
	castEnded = castEnded,
	drawCast = drawCast,
	nextCrafts = nextCrafts,
	addNextStep = addNextStep,
	stopped = stopped,
	shown = function()
		return windows.frame ~= nil and windows.frame:IsShown()
	end,
	frame = function()
		return windows.frame
	end,
	-- For the smoke test: the list's lines as text, and choose a recipe.
	lines = function()
		return state.lines
	end,
	choose = function(id)
		state.chosen = id
		redraw()
	end,
}
