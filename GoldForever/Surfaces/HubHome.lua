-- Gold Forever: the hub's Home page: the next moves, a gold goal, today's money and the bag items
-- worth most.

local _, ns = ...
local L = ns.L
local Theme, UI, Views = ns.Theme, ns.UI, ns.Views
local Kit = ns.HubKit
local settings, itemName, itemQuality = Kit.settings, Kit.itemName, Kit.itemQuality

-- Every window's Home, kept current while it shows: money as it moves, the bags as they are read (manual
-- test run 001: Home stayed as it was after a fight). A moment's wait gathers a burst of changes into one
-- refresh. Listened for once here, not once a window.
local homes = {}
local homeSoon = ns.throttle("ui home", 2, function()
	for _, page in ipairs(homes) do
		if page:IsVisible() then
			ns.safely("ui home", page.Refresh, page)
		end
	end
end)
ns.on("PLAYER_MONEY", "ui home", homeSoon)
ns.listen("bagsRead", "ui home", homeSoon)

-- The next moves: scan, sell what the bags hold, the best craft.
local function buildActions(page, cardW, GAP)
	local actions = {}
	for i, a in ipairs({ { icon = "search", go = nil }, { icon = "package", go = "inventory" }, { icon = "flask-conical", go = "crafting" } }) do
		local card = CreateFrame("Button", nil, page)
		card:SetSize(cardW, 72)
		card:SetPoint("TOPLEFT", (i - 1) * (cardW + GAP), 0)
		local _, rim = UI.surface(card, Theme.color.surfaceRaised, 1, Theme.color.border, Theme.skin.radius and Theme.skin.radius.card or 0)
		local box = CreateFrame("Frame", nil, card)
		box:SetSize(38, 38)
		box:SetPoint("LEFT", 14, 0)
		UI.surface(box, Theme.color.accentSoft, 1, nil, Theme.skin.radius and 6 or 0)
		local icon = UI.Icon(box, a.icon, 20, "accent")
		icon:SetPoint("CENTER")
		card.title = UI.Text(card, "", { size = "sm", medium = true })
		card.title:SetPoint("TOPLEFT", 64, -18)
		card.title:SetWidth(cardW - 76)
		card.line = UI.Text(card, "", { size = "xs", tone = "faint" })
		card.line:SetPoint("TOPLEFT", card.title, "BOTTOMLEFT", 0, -5)
		card.line:SetWidth(cardW - 76)
		-- A card that opens a page says so: "Open ›" in its corner, and its edge lights up under the pointer
		-- (manual test run 001: hard to know it can be clicked).
		if a.go then
			local open = UI.Text(card, L["Open >"], { size = "xs", tone = "faint" })
			open:SetPoint("TOPRIGHT", -10, -8)
			card:SetScript("OnClick", function()
				ns.openPage(a.go)
			end)
			card:SetScript("OnEnter", function()
				if rim then
					rim:SetColor(Theme.color.accent)
				end
				open:SetTextColor(Theme.rgb(Theme.color.accent))
			end)
			card:SetScript("OnLeave", function()
				if rim then
					rim:SetColor(Theme.color.border)
				end
				open:SetTextColor(Theme.rgb(Theme.color.textFaint))
			end)
		end
		actions[i] = card
	end
	return actions
end

local function fillActions(actions, home, now)
	-- Scan: the cooldown, or how long ago the last one of the character's market was (an alt's on the
	-- other side is not this one's).
	local st = ns.scanState()
	local latest = ns.price.latestScan()
	local last = latest and latest.t
	actions[1].title:SetText(L["Scan the auction house"])
	actions[1].line:SetText(st.wait > 0 and string.format(L["Next full scan in %d:%02d"], math.floor(st.wait / 60), st.wait % 60)
		or (last and string.format(L["Last scan %s: scan again"], Views.ago(last, now)) or L["No scan yet: open the auction house"]))
	-- The bags: what they would sell for.
	local list, total = home.bags.list, home.bags.total
	actions[2].title:SetText(L["Sell your bags"])
	actions[2].line:SetText(#list > 0 and string.format(L["%d items, about %s"], #list, UI.layout.money(total, "gold")) or L["Nothing priced in your bags"])
	-- The best craft at the latest prices.
	local crafts = ns.profitableCrafts()
	local best = crafts[1]
	actions[3].title:SetText(best and string.format(L["Craft %s"], itemName(best.recipe.output)) or L["Craft for profit"])
	actions[3].line:SetText(best and string.format(L["%s profit a craft"], UI.layout.money(best.profit, "gold")) or L["No priced recipe makes a profit yet"])
end

local function column(page, half, x, title, rows, rowH)
	local label = UI.Text(page, title, { size = "xs", medium = true, tone = "faint" })
	local card = UI.Panel(page, { color = Theme.color.surfaceRaised, borderColor = Theme.color.border })
	card:SetSize(half, rows * rowH + 16)
	card.label, card.x = label, x
	card.rows = {}
	for i = 1, rows do
		local r = CreateFrame("Frame", nil, card)
		r:SetHeight(rowH)
		r:SetPoint("TOPLEFT", 8, -8 - (i - 1) * rowH)
		r:SetPoint("RIGHT", card, "RIGHT", -8, 0)
		card.rows[i] = r
	end
	card.empty = UI.Text(card, "", { size = "sm", tone = "faint", wrap = true })
	card.empty:SetPoint("TOPLEFT", 16, -16)
	card.empty:SetPoint("RIGHT", card, "RIGHT", -16, 0)
	return card, label
end

-- A column's label at y and its card under it: they move down as the camp card above them grows.
local function place(card, y)
	card.label:ClearAllPoints()
	card.label:SetPoint("TOPLEFT", card.x, y)
	card:ClearAllPoints()
	card:SetPoint("TOPLEFT", card.x, y - 18)
end

-- A gold goal (owner's answer, 2026-10-24): gold across all characters against an amount and a date.
-- Set, the strip shows the goal and an X that cancels it on a second press; unset, the amount field, the
-- days and Set (addon#48).
local CANCEL_ARMED = 5 -- seconds the first press on the X waits for the second

local function buildGoal(page, body)
	local goalStrip = CreateFrame("Frame", nil, body)
	goalStrip:SetPoint("TOPLEFT", 0, -86)
	goalStrip:SetPoint("RIGHT", body, "RIGHT")
	goalStrip:SetHeight(42)
	local goalText = UI.Text(goalStrip, "", { size = "sm" })
	goalText:SetPoint("TOPLEFT")
	goalText:SetWordWrap(false)
	local goalBar = UI.Bar(goalStrip, 100, {}, 6)
	goalBar:SetPoint("TOPLEFT", goalText, "BOTTOMLEFT", 0, -8)
	goalBar:SetPoint("RIGHT", goalStrip, "RIGHT", -40, 0)
	local strip = { frame = goalStrip, text = goalText, bar = goalBar }
	-- The field groups the digits as they are typed ("3,000,000"); Set reads the digits alone.
	local goalGold
	goalGold = UI.SearchBox(goalStrip, L["Goal in gold"], function(text)
		local digits = string.gsub(text, "%D", "")
		local grouped = digits ~= "" and UI.layout.group(tonumber(digits)) or ""
		if grouped ~= text then
			goalGold:SetText(grouped)
			goalGold:SetCursorPosition(#grouped)
		end
	end)
	-- As tall as the dropdown and the button beside it, in every look (it was shorter in some).
	goalGold:SetHeight(28)
	goalGold:SetPoint("TOPRIGHT", -196, 2)
	goalGold:SetWidth(100)
	local DAYS = { { value = 7, label = L["in 7 days"] }, { value = 14, label = L["in 14 days"] }, { value = 30, label = L["in 30 days"] }, { value = 60, label = L["in 60 days"] } }
	local goalDays = UI.Dropdown(goalStrip, DAYS, 30, nil)
	goalDays:SetPoint("TOPRIGHT", -84, 2)
	goalDays:SetWidth(106)
	local goalSet = UI.Button(goalStrip, L["Set"], function()
		local gold = tonumber((string.gsub(goalGold:GetText() or "", "%D", "")))
		if not gold or gold <= 0 then
			return
		end
		settings().goal = { gold = math.floor(gold * 10000), by = ns.now() + (goalDays.value or 30) * 86400 }
		goalGold:SetText("")
		goalGold:ClearFocus()
		page:Refresh()
	end, { kind = "ghost", width = 76, height = 28 })
	goalSet:SetPoint("TOPRIGHT", 0, 2)
	strip.form = { goalGold, goalDays, goalSet }
	-- The X: the first press asks, the second within CANCEL_ARMED seconds cancels.
	local cancel = UI.Button(goalStrip, "", function()
		if strip.armedAt and GetTime() - strip.armedAt < CANCEL_ARMED then
			strip.armedAt = nil
			settings().goal = nil
		else
			strip.armedAt = GetTime()
			C_Timer.After(CANCEL_ARMED, function()
				if page:IsVisible() then
					page:Refresh()
				end
			end)
		end
		page:Refresh()
	end, { kind = "ghost", width = 28, height = 28 })
	local x = UI.Icon(cancel, "x", 16, "muted")
	x:SetPoint("CENTER")
	cancel:SetPoint("TOPRIGHT", 0, 2)
	strip.cancel = cancel
	page.goal = strip
	return strip
end

local function fillGoal(goalStrip, home, now)
	local goalText, goalBar = goalStrip.text, goalStrip.bar
	local faint = Theme.escape(Theme.color.textFaint)
	local gold = home.gold
	local goal = settings().goal
	goalStrip.cancel:SetShown(goal ~= nil)
	for _, control in ipairs(goalStrip.form) do
		control:SetShown(goal == nil)
	end
	if not goal then
		goalStrip.armedAt = nil
		goalText:SetPoint("RIGHT", goalStrip.frame, "RIGHT", -310, 0)
		goalText:SetText(string.format(L["%s across your characters"], UI.layout.money(gold, "gold") .. faint) .. "|r")
		goalBar:Hide()
		return
	end
	local armed = goalStrip.armedAt and GetTime() - goalStrip.armedAt < CANCEL_ARMED
	local g = Views.goal(now, gold, goal)
	local line = string.format(L["Goal %s: %s now, %d%%"], UI.layout.money(goal.gold, "gold"), UI.layout.money(gold, "gold"), g.pct)
	if armed then
		line = line .. Theme.escape(Theme.color.warning) .. " · " .. L["press X again to cancel the goal"] .. "|r"
	elseif g.reached then
		line = line .. Theme.escape(Theme.color.success) .. " · " .. L["reached"] .. "|r"
	elseif g.late then
		line = line .. faint .. " · " .. L["the date has passed"] .. "|r"
	else
		local days = ns.plural(g.daysLeft, L["%d more day"], L["%d more days"])
		line = line .. faint .. " · " .. string.format(L["%s a day for %s"], "|r" .. UI.layout.money(g.perDay, "gold") .. faint, days) .. "|r"
	end
	goalText:SetText(line)
	goalText:SetPoint("RIGHT", goalStrip.frame, "RIGHT", -40, 0)
	goalBar:Set(100, { { value = g.pct, color = g.reached and Theme.color.success or Theme.color.accent } })
	goalBar:Show()
end

-- Today's money for this character, by where it came from.
local function buildToday(page, half)
	local today, todayLabel = column(page, half, 0, L["TODAY"], 7, 36)
	for _, r in ipairs(today.rows) do
		r.icon = UI.Icon(r, "trending-up", 15, "muted")
		r.icon:SetPoint("LEFT", 8, 0)
		r.label = UI.Text(r, "", { size = "sm" })
		r.label:SetPoint("LEFT", 34, 0)
		r.value = UI.Text(r, "", { size = "sm", align = "RIGHT" })
		r.value:SetPoint("RIGHT", -8, 0)
		r.value:SetWidth(150)
	end
	return today, todayLabel
end

local function fillToday(today, todayLabel, home)
	local ledger = home.today
	table.sort(ledger.categories, function(a, b)
		return math.abs(a.net) > math.abs(b.net)
	end)
	todayLabel:SetText(#ledger.categories > 0 and string.format(L["TODAY · NET %s"], ns.upper(UI.layout.money(ledger.net, "gold"))) or L["TODAY"])
	for i, r in ipairs(today.rows) do
		local c = ledger.categories[i]
		r:SetShown(c ~= nil)
		if c then
			r.icon:SetTexture(Theme.icon(c.net >= 0 and "trending-up" or "coins"))
			r.icon:SetTone(c.net >= 0 and Theme.color.success or "faint")
			r.label:SetText(c.label or c.key)
			r.value:SetText(c.net >= 0 and UI.layout.money(c.net, "gold") or (Theme.escape(Theme.color.danger) .. "-|r" .. UI.layout.money(-c.net, "gold")))
		end
	end
	today.empty:SetText(#ledger.categories == 0 and L["No money has moved today on this character."] or "")
end

-- The bag items worth most.
local function buildSell(page, half, GAP)
	local sell = column(page, half, half + GAP, L["WORTH SELLING NOW"], 5, 50)
	for _, r in ipairs(sell.rows) do
		r.icon = r:CreateTexture(nil, "ARTWORK")
		r.icon:SetSize(28, 28)
		r.icon:SetPoint("LEFT", 6, 0)
		r.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
		r.name = UI.Text(r, "", { size = "sm" })
		r.name:SetPoint("TOPLEFT", 44, -9)
		r.name:SetWidth(half - 190)
		r.hint = UI.Text(r, "", { size = "xs", tone = "faint" })
		r.hint:SetPoint("TOPLEFT", r.name, "BOTTOMLEFT", 0, -4)
		r.value = UI.Text(r, "", { size = "md", align = "RIGHT" })
		r.value:SetPoint("RIGHT", -8, 0)
		r.value:SetWidth(120)
		-- The item's own tooltip on hover.
		r:EnableMouse(true)
		Kit.itemTooltip(r)
	end
	return sell
end

local function fillSell(sell, home)
	local list, unpriced = home.bags.list, home.bags.unpriced
	local faint = Theme.escape(Theme.color.textFaint)
	for i, r in ipairs(sell.rows) do
		local it = list[i]
		r:SetShown(it ~= nil)
		r.itemId = it and it.id
		if it then
			local quality = itemQuality(it.id)
			local icon = C_Item and C_Item.GetItemIconByID and C_Item.GetItemIconByID(it.id) or (GetItemIcon and GetItemIcon(it.id))
			r.icon:SetTexture(icon or 134400)
			r.name:SetText(Theme.escape(Theme.quality[quality] or Theme.color.text) .. itemName(it.id) .. "|r" .. faint .. " x" .. it.count .. "|r")
			r.hint:SetText(it.where == "vendor" and L["to a vendor"] or L["at the auction house, after its cut"])
			r.value:SetText(UI.layout.money(it.value, "gold"))
		end
	end
	sell.empty:SetText(#list == 0 and (unpriced > 0 and string.format(L["Nothing priced in your bags (%d unpriced). Scan the auction house for prices."], unpriced)
		or L["Nothing priced in your bags. Scan the auction house for prices."]) or "")
end

-- The next moves, from the save and the prices; the crafting camp; today's money by where it came from;
-- and the bag items worth most. The page scrolls: with the camp card it is taller than the window.
local CAMP_Y = -140

local function buildHome(page)
	local W = Kit.pageWidth(page)
	local GAP = 16
	local cardW = math.floor((W - GAP * 2) / 3)
	local half = math.floor((W - GAP) / 2)
	local body = Kit.scrollBody(page, W, 600)
	local actions = buildActions(body, cardW, GAP)
	local goal = buildGoal(page, body)
	local camp = ns.HubCamp.build(body, 0, CAMP_Y, W)
	local today, todayLabel = buildToday(body, half)
	local sell = buildSell(body, half, GAP)

	homes[#homes + 1] = page

	function page:Refresh()
		local now = ns.now()
		local home = ns.HomeView.home(now, function(id)
			return ns.price.worth(id)
		end)
		fillActions(actions, home, now)
		fillGoal(goal, home, now)
		camp:Fill(now)
		local columnsY = CAMP_Y - camp.height - GAP
		place(today, columnsY)
		place(sell, columnsY)
		body:SetHeight(-columnsY + 18 + math.max(today:GetHeight(), sell:GetHeight()))
		fillToday(today, todayLabel, home)
		fillSell(sell, home)
	end
end

ns.hubPages.home = buildHome
