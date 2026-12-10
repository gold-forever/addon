-- Gold Forever: Professions, the overview (design 018 decision 8): every profession the character has, with
-- its bar, its rank's cap and one line: at the maximum, today's best craft; at the rank's cap, to train;
-- else what it takes to go on. The levelling path's next step joins that line in phase 2. Under them, the
-- account's cooldowns on this realm. It is the profession window's first tab (decision 14): /gf prof
-- and the minimap menu open the window on it.

local _, ns = ...
local L = ns.L
local Theme, UI = ns.Theme, ns.UI
local View, Client, Kit = ns.ProfessionsView, ns.ProfessionsClient, ns.ProfessionsKit

local CARD, CARDS = 76, 6
local ICON = 40
-- The page's top line, under the title: the profession spells' buttons on the left (ProfessionsTabRow lays them
-- over it), the game's window on the right; the cards under it.
local TOP = 80

-- The page, under the window's title: a card a profession, the cooldowns under them. Hidden until shown.
local function build(window)
	local f = CreateFrame("Frame", nil, window)
	f:SetPoint("TOPLEFT", Kit.RAIL, 0) -- right of the column of tabs
	f:SetPoint("BOTTOMRIGHT")
	f:Hide()
	f.cards = {}
	for i = 1, CARDS do
		-- A card on a raised panel: the profession's icon, its name and rank, its bar and its line.
		local c = UI.Panel(f, { color = Theme.color.surfaceRaised, borderColor = Theme.color.border })
		c:SetPoint("TOPLEFT", 16, -TOP - (i - 1) * CARD)
		c:SetPoint("RIGHT", f, "RIGHT", -16, 0)
		c:SetHeight(CARD - 8)
		c.icon = Kit.Icon(c, ICON)
		c.icon:SetPoint("LEFT", 10, 0)
		c.name = UI.Text(c, "", { size = "md", medium = true, tone = "accent" })
		c.name:SetPoint("TOPLEFT", ICON + 22, -8)
		c.rank = UI.Text(c, "", { size = "xs", tone = "muted", align = "RIGHT" })
		c.rank:SetPoint("TOPRIGHT", -10, -8)
		c.bar = Kit.Bar(c, 14)
		c.bar:SetPoint("TOPLEFT", ICON + 22, -28)
		c.bar:SetPoint("TOPRIGHT", -10, -28)
		c.line = UI.Text(c, "", { size = "xs", wrap = true })
		c.line:SetPoint("TOPLEFT", c.bar, "BOTTOMLEFT", 0, -6)
		c.line:SetPoint("RIGHT", c, "RIGHT", -10, 0)
		f.cards[i] = c
	end
	-- The account's cooldowns on this realm (gold-forever/addon#105), under the last profession shown.
	local cd = UI.Panel(f, { color = Theme.color.surfaceRaised, borderColor = Theme.color.border })
	cd:SetPoint("RIGHT", f, "RIGHT", -16, 0)
	cd.title = UI.Text(cd, L["Cooldowns"], { size = "md", medium = true, tone = "accent" })
	cd.title:SetPoint("TOPLEFT", 10, -8)
	cd.lines = UI.Text(cd, "", { size = "xs" })
	cd.lines:SetPoint("TOPLEFT", 10, -30)
	cd.lines:SetPoint("RIGHT", cd, "RIGHT", -10, 0)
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

local COOLDOWN_LINE, COOLDOWN_TOP = 15, 38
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

-- The Cooldowns card at `top`, a line a cooldown; hidden without any. Its height, or 0.
local function drawCooldowns(f, top)
	local rows = View.accountCooldowns(ns.now())
	local cd = f.cooldowns
	cd:SetShown(#rows > 0)
	if #rows == 0 then
		return 0
	end
	local lines = {}
	for i, row in ipairs(rows) do
		lines[i] = Theme.escape(Theme.color.accent) .. row.character .. "|r  " .. recipeName(row.recipe) .. "  " .. readiness(row)
	end
	cd.lines:SetText(table.concat(lines, "\n"))
	local height = COOLDOWN_TOP + #rows * COOLDOWN_LINE
	cd:SetPoint("TOPLEFT", 16, top)
	cd:SetHeight(height)
	return height + 8
end

-- The page drawn; the window's height it needs.
local function draw(f)
	local route = Kit.settings().route
	local list = professions()
	f.empty:SetShown(#list == 0)
	for i, c in ipairs(f.cards) do
		local prof = list[i]
		c:SetShown(prof ~= nil)
		if prof then
			local model = View.bar(prof.skill, prof.cap, Client.top(prof.cap))
			c.icon:SetIcon(Kit.professionIcon(prof.line))
			c.name:SetText(prof.name)
			c.rank:SetText(model.maxed and L["maxed"] or model.cap and string.format(L["rank's cap %d"], model.cap) or "")
			c.bar:Skill(model, string.format("%d / %d", prof.skill, model.max))
			c.line:SetText(line(prof, model, route))
		end
	end
	local shown = math.min(#list, CARDS)
	local cooldowns = drawCooldowns(f, -TOP - shown * CARD - (#list == 0 and 30 or 0))
	return TOP + 8 + shown * CARD + cooldowns + (#list == 0 and 30 or 0)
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
	-- For the smoke test: a card's line.
	line = function(i)
		return ns.ProfessionWindow.frame().overviewPage.cards[i].line:GetText()
	end,
}
