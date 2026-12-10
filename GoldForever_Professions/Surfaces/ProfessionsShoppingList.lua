-- Gold Forever: Professions, the shopping list (design 018 decision 7): the crafts planned, each with its own
-- amount (- / + / typed) and an X, and the materials they need in all, minus what the character holds, each
-- with its cost and where it is bought. The list is the core's craft queue: the auction panel's Buy tab
-- buys what it lacks, and each craft takes one off it. It opens beside the profession window, where it was
-- dragged to once moved.

local _, ns = ...
local L = ns.L
local Theme, UI = ns.Theme, ns.UI
local Client, Kit, Shopping = ns.ProfessionsClient, ns.ProfessionsKit, ns.ProfessionsShopping

local W, H = 460, 540
local GAP = 8 -- between the profession window and the list beside it
local CRAFTS, MATERIALS = 7, 10
local LINE, MATERIAL = 24, 20
local ICON, SMALL_ICON = 18, 16

local function changed()
	ns.emit("queueChanged", "added")
end

local function heading(f, text, y)
	local h = UI.Text(f, text, { size = "sm", medium = true, tone = "accent" })
	h:SetPoint("TOPLEFT", 16, y)
	return h
end

local function build()
	local f = UI.Dialog({ window = true, width = W, height = H, name = "GoldForeverProfessionsShoppingList", strata = "HIGH", movable = true,
		store = Kit.place("shopping"), at = { "CENTER", 460, 40 }, icon = "backpack", title = L["Shopping list"], titleTone = "accent", close = true })
	f:Hide()
	f.blurb = UI.Text(f, L["Crafts you plan, the materials they need, minus what you hold."], { size = "xs", tone = "faint", wrap = true })
	f.blurb:SetPoint("TOPLEFT", 16, -40)
	f.blurb:SetWidth(W - 32)
	heading(f, L["Crafts"], -66)
	f.crafts = {}
	for i = 1, CRAFTS do
		local y = -84 - (i - 1) * LINE
		local line = {}
		line.icon = Kit.Icon(f, ICON)
		line.icon:SetPoint("TOPLEFT", 16, y - 1)
		line.name = UI.Text(f, "", { size = "sm" })
		line.name:SetPoint("TOPLEFT", 16 + ICON + 8, y - 4)
		line.name:SetWidth(W - 190 - ICON - 8)
		line.amount = Kit.Amount(f, function(n)
			if line.recipe then
				Shopping.set(ns.queueList(), line.recipe, n)
				changed()
			end
		end)
		line.amount:SetPoint("TOPRIGHT", -48, y)
		line.remove = UI.Button(f, "x", function()
			if line.recipe then
				Shopping.remove(ns.queueList(), line.recipe)
				changed()
			end
		end, { kind = "ghost", width = 24, height = 22 })
		line.remove:SetPoint("TOPRIGHT", -16, y)
		f.crafts[i] = line
	end
	f.moreCrafts = UI.Text(f, "", { size = "xs", tone = "faint" })
	f.moreCrafts:SetPoint("TOPLEFT", 16, -84 - CRAFTS * LINE)
	local top = -84 - CRAFTS * LINE - 22
	heading(f, L["Materials"], top)
	f.materials = {}
	for i = 1, MATERIALS do
		local y = top - 20 - (i - 1) * MATERIAL
		local icon = Kit.Icon(f, SMALL_ICON)
		icon:SetPoint("TOPLEFT", 16, y)
		local name = UI.Text(f, "", { size = "xs" })
		name:SetPoint("TOPLEFT", 16 + SMALL_ICON + 8, y - 3)
		name:SetWidth(W - 200 - SMALL_ICON - 8)
		local cost = UI.Text(f, "", { size = "xs", align = "RIGHT" })
		cost:SetPoint("TOPRIGHT", -16, y - 3)
		cost:SetWidth(170)
		f.materials[i] = { icon = icon, name = name, cost = cost }
	end
	f.total = UI.Text(f, "", { size = "sm", tone = "muted" })
	f.total:SetPoint("BOTTOMLEFT", 16, 18)
	f.clear = UI.Button(f, L["Clear"], function()
		ns.queueClear()
	end, { kind = "ghost", height = 24 })
	f.clear:SetPoint("BOTTOMRIGHT", -16, 14)
	f.next = UI.Button(f, L["+ Next path step"], function()
		ns.ProfessionWindow.addNextStep()
	end, { height = 24 })
	f.next:SetPoint("RIGHT", f.clear, "LEFT", -8, 0)
	return f
end

local place -- where it opens, below

local lists = UI.perLook(build, function(f)
	place(f)
end)

-- A craft's name, in its quality's colour, and its icon: what it makes, as the catalogue names it; an enchant,
-- which makes no item, by its recipe's name.
local function craftName(recipe)
	local r = ns.catalogueRecipe(recipe)
	if r and r.output then
		return Kit.itemName(r.output)
	end
	return Client.spellName(recipe) or Client.recipeName(recipe) or string.format(L["recipe %d"], recipe)
end

local function craftItem(recipe)
	local r = ns.catalogueRecipe(recipe)
	return r and r.output
end

local function drawCrafts(f, list)
	for i, line in ipairs(f.crafts) do
		local x = list[i]
		line.recipe = x and x.recipe
		line.name:SetText(x and craftName(x.recipe) or (i == 1 and Kit.faint(L["Nothing yet: add a recipe from the profession window."]) or ""))
		local item = x and craftItem(x.recipe)
		line.icon:SetIcon(Client.itemIcon(item), item, x and x.recipe)
		line.amount:SetShown(x ~= nil)
		line.remove:SetShown(x ~= nil)
		if x then
			line.amount:SetAmount(x.count)
		end
	end
	f.moreCrafts:SetText(#list > CRAFTS and string.format(L["+%d more"], #list - CRAFTS) or "")
end

local function drawMaterials(f, m)
	local shown = #m.lines > MATERIALS and MATERIALS - 1 or #m.lines
	for i, row in ipairs(f.materials) do
		local x = i <= shown and m.lines[i]
		if x then
			local held = x.held > 0 and Kit.faint(string.format(L[" (%d held)"], x.held)) or ""
			row.icon:SetIcon(Client.itemIcon(x.id), x.id)
			row.name:SetText(string.format("%dx %s", x.need, Kit.itemName(x.id)) .. held)
			if x.toBuy == 0 then
				row.cost:SetText(Theme.escape(Theme.color.success) .. L["held"] .. "|r")
			else
				local source = x.from == "vendor" and L["vendor"] or L["AH"]
				row.cost:SetText(string.format(L["buy %d"], x.toBuy) .. "  " .. (x.cost and (Kit.money(x.cost) .. " " .. Kit.faint(source)) or Kit.faint(L["unknown"])))
			end
		elseif i == shown + 1 and shown < #m.lines then
			row.icon:SetIcon(nil)
			row.name:SetText(Kit.faint(string.format(L["+%d more"], #m.lines - shown)))
			row.cost:SetText("")
		else
			row.icon:SetIcon(nil)
			row.name:SetText("")
			row.cost:SetText("")
		end
	end
	local total = string.format(L["To buy: %s at today's prices"], Kit.money(m.total))
	if m.unpriced > 0 then
		total = total .. Kit.faint(string.format(L[", %d without a price"], m.unpriced))
	end
	f.total:SetText(#m.lines > 0 and total or "")
end

local function refresh()
	local f = lists.frame
	if not f or not f:IsShown() then
		return
	end
	local list = ns.queueList()
	drawCrafts(f, list)
	drawMaterials(f, Shopping.materials(list, ns.catalogueRecipe, ns.price, Client.stock, ns.price.cut))
	f.next:SetShown(ns.ProfessionWindow.nextCrafts() ~= nil)
end

-- Where it opens: where it was dragged to, else beside the profession window's right edge while that is
-- shown, else its first place.
function place(f)
	f:Restore()
	local window = ns.ProfessionWindow.shown() and ns.ProfessionWindow.frame()
	if window and not (Kit.settings().places.shopping or {}).point then
		f:ClearAllPoints()
		f:SetPoint("TOPLEFT", window, "TOPRIGHT", GAP, 0)
	end
end

local function toggle()
	local f = lists.frame
	if f and f:IsShown() then
		f:Hide()
		return
	end
	f = lists:get()
	place(f)
	f:Show()
	refresh()
end

lists:onLook("professions shopping list", refresh)

ns.ProfessionsShoppingList = {
	toggle = toggle,
	refresh = refresh,
	shown = function()
		return lists.frame ~= nil and lists.frame:IsShown()
	end,
	frame = function()
		return lists.frame
	end,
	-- For the smoke test: a material line's text.
	material = function(i)
		return lists.frame.materials[i].name:GetText()
	end,
}
