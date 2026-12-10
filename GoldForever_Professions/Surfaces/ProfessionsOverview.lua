-- Gold Forever: Professions, the overview (design 018 decision 8, compact since addon#112): a slim row a
-- profession the character has, with its icon, name, bar and rank's cap, and in its tooltip one line: at the
-- maximum, today's best craft; at the rank's cap, to train; else what it takes to go on. A click opens it.
-- Under them, the account's cooldowns on this realm, as tall as they need; a click on one of this character's
-- opens its recipe. It is the profession window's first tab (decision 14): /gf prof and the minimap menu open
-- the window on it.

local _, ns = ...
local L = ns.L
local Theme, UI = ns.Theme, ns.UI
local View, Client, Kit = ns.ProfessionsView, ns.ProfessionsClient, ns.ProfessionsKit

local ROW, ROWS = 34, 8
local ICON = 22
local NAME_W, CAP_W = 150, 120
-- The page's top line, under the title: the profession spells' buttons on the left (ProfessionsTabRow lays them
-- over it), the game's window on the right; the rows under it.
local TOP = 80
local HOVER = 0.08 -- a row's light under the pointer

-- A clickable row's look: lit under the pointer, a tooltip where it has one.
local function hoverable(b)
	b.hover = UI.solid(b, "HIGHLIGHT", "#ffffff", HOVER)
	b.hover:SetAllPoints()
	b:SetScript("OnEnter", function(self)
		if self.tip and GameTooltip then
			GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
			GameTooltip:SetText(self.tipTitle or "")
			GameTooltip:AddLine(self.tip, 1, 1, 1, true)
			GameTooltip:Show()
		end
	end)
	b:SetScript("OnLeave", function()
		if GameTooltip then
			GameTooltip:Hide()
		end
	end)
end

-- A profession's row opens it: the one open behind the Overview is shown again, another opened by the client.
local function openProfession(line)
	local W = ns.ProfessionWindow
	if W.openLine() == line then
		W.profession()
	else
		Client.openProfession(line)
	end
end

-- The page, under the window's title: a card a profession, the cooldowns under them. Hidden until shown.
local function build(window)
	local f = CreateFrame("Frame", nil, window)
	f:SetPoint("TOPLEFT", Kit.RAIL, 0) -- right of the column of tabs
	f:SetPoint("BOTTOMRIGHT")
	f:Hide()
	-- The professions, a row each on one raised panel.
	local list = UI.Panel(f, { color = Theme.color.surfaceRaised, borderColor = Theme.color.border })
	list:SetPoint("TOPLEFT", 16, -TOP)
	list:SetPoint("RIGHT", f, "RIGHT", -16, 0)
	f.list = list
	f.rows = {}
	for i = 1, ROWS do
		local r = CreateFrame("Button", nil, list)
		r:SetHeight(ROW)
		r:SetPoint("TOPLEFT", 1, -1 - (i - 1) * ROW)
		r:SetPoint("RIGHT", list, "RIGHT", -1, 0)
		hoverable(r)
		r.rule = UI.solid(r, "BORDER", Theme.color.border)
		r.rule:SetPoint("TOPLEFT")
		r.rule:SetPoint("TOPRIGHT")
		r.rule:SetHeight(1)
		r.icon = Kit.Icon(r, ICON)
		r.icon:SetPoint("LEFT", 8, 0)
		r.name = UI.Text(r, "", { size = "sm", medium = true, tone = "accent" })
		r.name:SetPoint("LEFT", ICON + 18, 0)
		r.name:SetWidth(NAME_W)
		r.rank = UI.Text(r, "", { size = "xs", tone = "muted", align = "RIGHT" })
		r.rank:SetPoint("RIGHT", -10, 0)
		r.rank:SetWidth(CAP_W)
		r.bar = Kit.Bar(r, 14)
		r.bar:SetPoint("LEFT", ICON + 18 + NAME_W + 8, 0)
		r.bar:SetPoint("RIGHT", r.rank, "LEFT", -10, 0)
		r:SetScript("OnClick", function(self)
			if self.line then
				openProfession(self.line)
			end
		end)
		f.rows[i] = r
	end
	-- The account's cooldowns on this realm (gold-forever/addon#105), under the professions: a row each.
	local cd = UI.Panel(f, { color = Theme.color.surfaceRaised, borderColor = Theme.color.border })
	cd:SetPoint("RIGHT", f, "RIGHT", -16, 0)
	cd.title = UI.Text(cd, L["Cooldowns"], { size = "sm", medium = true, tone = "accent" })
	cd.title:SetPoint("TOPLEFT", 10, -8)
	cd.rows = {}
	f.cooldowns = cd
	-- The game's own window (K), where a profession is unlearned (addon#109).
	f.blizzard = UI.Button(f, L["Blizzard window"], function()
		ns.ProfessionsTakeover.openBook()
	end, { kind = "ghost", height = 24 })
	f.blizzard:SetPoint("TOPRIGHT", -14, -44)
	f.empty = UI.Text(f, L["No profession read yet: open each of yours once with Gold Forever on."], { size = "sm", tone = "faint", wrap = true })
	f.empty:SetPoint("TOPLEFT", 16, -TOP - 4)
	f.empty:SetPoint("RIGHT", f, "RIGHT", -16, 0)
	return f
end

-- The learned recipes of a profession, as the best craft is picked from them: each quoted by route; an enchant,
-- which makes no item to sell, is none.
local function learned(prof, route)
	local out = {}
	for id in string.gmatch(prof.recipes or "", "%d+") do
		id = tonumber(id)
		local q = Kit.quote(id, route)
		if q and not q.noItem then
			out[#out + 1] = { id = id, name = ns.itemName(q.recipe.output), learned = true, profit = q.profit, gear = q.gear }
		end
	end
	return out
end

local function gear(recipe)
	return recipe.gear
end

-- The one line under a profession's bar.
local function line(prof, model, route)
	if model.maxed then
		local best = View.best(learned(prof, route), gear)
		if not best then
			return Kit.faint(L["No craft makes a profit at today's prices."])
		end
		return string.format(L["Best today: %s, %s a craft"], best.name, Kit.profit(best.profit))
	end
	if model.atCap then
		return Theme.escape(Theme.color.danger) .. L["At your rank's cap: train the next rank to go on."] .. "|r"
	end
	return Kit.faint(L["Open it to see which recipes still give a point."])
end

-- The character's professions, highest skill first.
local function professions()
	local me = ns.me()
	local out = {}
	for line, p in pairs(me and me.prof or {}) do
		if p.skill and p.name then
			out[#out + 1] = { line = line, name = p.name, skill = p.skill, cap = p.max, recipes = p.recipes }
		end
	end
	table.sort(out, function(a, b)
		if a.skill ~= b.skill then
			return a.skill > b.skill
		end
		return a.name < b.name
	end)
	return out
end

local COOLDOWN_LINE, COOLDOWN_TOP = 20, 28
local DAY = 86400

-- "Ready", or "ready at 21:35 (in 9h 35m)" within a day, else "ready in 2d 4h".
local function readiness(row)
	if row.ready then
		return Theme.escape(Theme.color.success) .. L["Ready"] .. "|r"
	end
	local left = ns.Views.duration(row.left)
	local text = row.left < DAY and string.format(L["ready at %s (in %s)"], date("%H:%M", row.readyAt), left)
		or string.format(L["ready in %s"], left)
	return Theme.escape(Theme.color.danger) .. text .. "|r"
end

local function recipeName(id)
	return Client.spellName(id) or Client.recipeName(id) or string.format(L["recipe %d"], id)
end

-- A cooldown's row, made the first time it is needed: this character's opens its recipe.
local function cooldownRow(cd, i)
	local r = cd.rows[i]
	if r then
		return r
	end
	r = CreateFrame("Button", nil, cd)
	r:SetHeight(COOLDOWN_LINE)
	r:SetPoint("TOPLEFT", 1, -COOLDOWN_TOP - (i - 1) * COOLDOWN_LINE)
	r:SetPoint("RIGHT", cd, "RIGHT", -1, 0)
	hoverable(r)
	r.text = UI.Text(r, "", { size = "xs" })
	r.text:SetPoint("LEFT", 9, 0)
	r.text:SetPoint("RIGHT", r, "RIGHT", -9, 0)
	r:SetScript("OnClick", function(self)
		if self.recipe then
			ns.ProfessionWindow.showRecipe(self.recipe)
		end
	end)
	cd.rows[i] = r
	return r
end

-- The Cooldowns panel at `top`, a row a cooldown; hidden without any. Its height, or 0.
local function drawCooldowns(f, top)
	local rows = View.accountCooldowns(ns.now())
	local cd = f.cooldowns
	cd:SetShown(#rows > 0)
	if #rows == 0 then
		return 0
	end
	local me = ns.me()
	for i, row in ipairs(rows) do
		local r = cooldownRow(cd, i)
		r:Show()
		r.text:SetText(Theme.escape(Theme.color.accent) .. row.character .. "|r  " .. recipeName(row.recipe) .. "  " .. readiness(row))
		-- Only this character's recipes open here.
		r.recipe = me and row.character == me.name and row.recipe or nil
		r:EnableMouse(r.recipe ~= nil)
	end
	for i = #rows + 1, #cd.rows do
		cd.rows[i]:Hide()
		cd.rows[i].recipe = nil
	end
	local height = COOLDOWN_TOP + #rows * COOLDOWN_LINE + 6
	cd:ClearAllPoints()
	cd:SetPoint("TOPLEFT", 16, top)
	cd:SetPoint("RIGHT", f, "RIGHT", -16, 0)
	cd:SetHeight(height)
	return height + 8
end

-- The page drawn; the window's height it needs.
local function draw(f)
	local route = Kit.settings().route
	local list = professions()
	f.empty:SetShown(#list == 0)
	local shown = math.min(#list, ROWS)
	f.list:SetShown(shown > 0)
	f.list:SetHeight(shown * ROW + 2)
	for i, r in ipairs(f.rows) do
		local prof = list[i]
		r:SetShown(prof ~= nil)
		r.line = prof and prof.line
		if prof then
			local model = View.bar(prof.skill, prof.cap, Client.top(prof.cap))
			r.rule:SetShown(i > 1)
			r.icon:SetIcon(Kit.professionIcon(prof.line))
			r.name:SetText(prof.name)
			r.rank:SetText(model.maxed and L["maxed"] or model.cap and string.format(L["rank's cap %d"], model.cap) or "")
			r.bar:Skill(model, string.format("%d / %d", prof.skill, model.max))
			r.tipTitle, r.tip = prof.name, line(prof, model, route)
		end
	end
	local top = TOP + (shown > 0 and (shown * ROW + 2 + 8) or 30)
	return top + drawCooldowns(f, -top) + 8
end

local function shown()
	local W = ns.ProfessionWindow
	return W.shown() and W.page() == "overview"
end

-- /gf prof and the minimap menu: the window on the Overview; on it already, back to the profession open in
-- it, else closed.
local function toggle()
	local W = ns.ProfessionWindow
	if shown() and W.openLine() then
		W.profession()
	elseif shown() then
		W.close()
	else
		ns.ProfessionWindow.overview()
	end
end

ns.ProfessionsOverview = {
	build = build,
	draw = draw,
	toggle = toggle,
	shown = shown,
	refresh = function()
		if shown() then
			ns.ProfessionWindow.redraw()
		end
	end,
	-- For the smoke test and the preview: a profession's row, a cooldown's row.
	row = function(i)
		return ns.ProfessionWindow.frame().overviewPage.rows[i]
	end,
	cooldownRow = function(i)
		return ns.ProfessionWindow.frame().overviewPage.cooldowns.rows[i]
	end,
}
