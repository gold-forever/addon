-- Gold Forever: Professions, the overview (design 018 decision 8): every profession the character has, with
-- its bar, its rank's cap and one line: at the maximum, today's best craft; at the rank's cap, to train;
-- else what it takes to go on. The levelling path's next step joins that line in phase 2. Under them, the
-- account's cooldowns on this realm. /gf prof opens it.

local _, ns = ...
local L = ns.L
local Theme, UI = ns.Theme, ns.UI
local View, Client, Kit = ns.ProfessionsView, ns.ProfessionsClient, ns.ProfessionsKit

local W, CARD, CARDS = 560, 76, 6
local ICON = 40

local function build()
	local f = UI.Dialog({ window = true, width = W, height = 60 + CARDS * CARD, name = "GoldForeverProfessionsOverview", strata = "HIGH", movable = true,
		store = Kit.place("overview"), at = { "CENTER", -300, 40 }, icon = "book-open", title = L["Professions"], titleTone = "accent", close = true })
	f:Hide()
	f.cards = {}
	for i = 1, CARDS do
		-- A card on a raised panel: the profession's icon, its name and rank, its bar and its line.
		local c = UI.Panel(f, { color = Theme.color.surfaceRaised, borderColor = Theme.color.border })
		c:SetPoint("TOPLEFT", 16, -44 - (i - 1) * CARD)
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
	f.empty = UI.Text(f, L["No profession read yet: open each of yours once with Gold Forever on."], { size = "sm", tone = "faint", wrap = true })
	f.empty:SetPoint("TOPLEFT", 16, -48)
	f.empty:SetWidth(W - 32)
	return f
end

local overviews = UI.perLook(build, function(f)
	f:Restore()
end)

-- The learned recipes of a profession, as the best craft is picked from them: each quoted by route.
local function learned(prof, route)
	local out = {}
	for id in string.gmatch(prof.recipes or "", "%d+") do
		id = tonumber(id)
		local q = Kit.quote(id, route)
		if q then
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

local function refresh()
	local f = overviews.frame
	if not f or not f:IsShown() then
		return
	end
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
			c.bar:Skill(model, string.format("%d / %d", model.value, model.max))
			c.line:SetText(line(prof, model, route))
		end
	end
	local shown = math.min(#list, CARDS)
	local cooldowns = drawCooldowns(f, -44 - shown * CARD - (#list == 0 and 30 or 0))
	f:SetHeight(math.max(60 + CARDS * CARD, 52 + shown * CARD + cooldowns + (#list == 0 and 30 or 0)))
end

local function toggle()
	local f = overviews.frame
	if f and f:IsShown() then
		f:Hide()
		return
	end
	f = overviews:get()
	f:Restore()
	f:Show()
	refresh()
end

overviews:onLook("professions overview", refresh)

ns.ProfessionsOverview = {
	toggle = toggle,
	refresh = refresh,
	shown = function()
		return overviews.frame ~= nil and overviews.frame:IsShown()
	end,
	-- For the smoke test: a card's line.
	line = function(i)
		return overviews.frame.cards[i].line:GetText()
	end,
}
