-- Gold Forever: Professions, what its windows share (design 018): the settings, the game's skill-up colours,
-- money, the open profession's recipes quoted by route, the skill bar that also counts a batch, and the
-- amount control (- / + / typed).

local _, ns = ...
local L = ns.L
local Theme, UI = ns.Theme, ns.UI
local View, Client, Path = ns.ProfessionsView, ns.ProfessionsClient, ns.ProfessionsPath

local Kit = {}
ns.ProfessionsKit = Kit

-- on: the module (Settings > Modules); blizzard: the game's own window chosen instead; route: what a craft
-- brings back ("auction" or "vendor"); mode and tab: the recipe list's; places: where each window was left.
Kit.DEFAULTS = { on = true, blizzard = false, route = "auction", mode = "level", tab = "learned", places = {} }

-- The column of profession tabs along the window's left edge (ProfessionsTabRow): how far the window's pages
-- stand right of it.
Kit.RAIL = 28

function Kit.settings()
	return ns.settings("professions", Kit.DEFAULTS)
end

function Kit.on()
	return Kit.settings().on ~= false
end

-- Where the window `key` was dragged to, kept (UI.Dialog's store).
function Kit.place(key)
	return function()
		local places = Kit.settings().places
		places[key] = places[key] or {}
		return places[key]
	end
end

-- The game's own skill-up colours (its profession window's), the same in every look.
Kit.COLOUR = { orange = "#ff8040", yellow = "#ffff00", green = "#40bf40", grey = "#808080" }

function Kit.colour(colour)
	return Kit.COLOUR[colour] or Theme.color.textMuted
end

function Kit.money(copper)
	return UI.layout.money(copper, "gold")
end

function Kit.faint(text)
	return Theme.escape(Theme.color.textFaint) .. text .. "|r"
end

-- A profit with its sign, green or red; faint when unknown.
function Kit.profit(copper)
	if not copper then
		return Kit.faint(L["unknown"])
	end
	if copper >= 0 then
		return Theme.escape(Theme.color.success) .. "+|r" .. Kit.money(copper)
	end
	return Theme.escape(Theme.color.danger) .. "-|r" .. Kit.money(-copper)
end

-- A recipe's quote by route, with what the character holds (bags and bank); nil for one the catalogue lacks.
-- q.random: its result is random or can fail; q.noItem: it makes no item (an enchant), so no sale or profit.
function Kit.quote(id, route)
	local recipe = ns.catalogueRecipe(id)
	if not recipe then
		return nil
	end
	if not recipe.output then
		local q = View.quote(recipe, ns.price, Client.stock, ns.price.cut, route, true)
		q.recipe, q.noItem = recipe, true
		return q
	end
	local _, _, class = ns.price.itemInfo(recipe.output)
	local random = ns.Crafting.randomResult(class, ns.price.market(recipe.output))
	local q = View.quote(recipe, ns.price, Client.stock, ns.price.cut, route, random)
	q.recipe, q.random, q.gear = recipe, random, not random and ns.isGear(recipe.output)
	return q
end

-- The open profession's recipes as the list shows them: the client's, each with its colour at `skill`, its
-- quote by route and its cooldown (View.cooldown).
function Kit.recipes(skill, route)
	local out = {}
	local me = ns.me()
	local recorded = me and me.cooldowns or {}
	for _, r in ipairs(Client.recipes()) do
		local known = View.hasCooldown(ns.ProfessionsData, r.id)
		r.cooldown = r.learned and known and View.cooldown(Client.cooldown(r.id), recorded[r.id], ns.now()) or nil
		local q = Kit.quote(r.id, route)
		r.colour = View.colour(skill, nil, r.difficulty)
		r.quote = q
		-- Gear's price is one for every quality and item level: its profit is not to be trusted, nor sorted on.
		r.profit = q and not q.gear and q.profit or nil
		out[#out + 1] = r
	end
	return out
end

-- This character's levelling path for the open profession on `route` (ProfessionsPath): the companion's, from
-- its data file (a Forever character's realm is "", a retail one's its own), else the one the addon works out
-- (ProfessionsPlanning), and then own is true. Nil and why without one: "absent" (no plans in the file), "none"
-- (none for this profession or route), "noScan" (no prices to work one out on), "working" (being worked out).
-- recipes: the client's, as Kit.recipes gives them.
function Kit.route(prof, route, recipes)
	local me = ns.me()
	if not (me and prof) then
		return nil, "absent"
	end
	local plan, why = Path.find(_G[ns.DataFormat.GLOBAL], ns.retail and me.realm or "", me.name, prof.line)
	local r = plan and Path.route(plan, route)
	if r then
		return r, nil, false
	end
	local own, ownWhy = ns.ProfessionsPlanning.route(prof, route, recipes)
	if own then
		return own, nil, true
	end
	return nil, ownWhy or why or "none"
end

-- The items whose names the client was asked to load, for a redraw when one arrives (GET_ITEM_INFO_RECEIVED).
local awaited = {}

-- An item's name as the catalogue or the client has it; nil while the client has not loaded it.
local function knownName(id)
	local name = select(5, ns.price.itemInfo(id))
	return name or (C_Item and C_Item.GetItemNameByID and C_Item.GetItemNameByID(id)) or nil
end

-- An item's name, the client asked to load it when it has not, so the window is drawn again once it has.
local function loadedName(id)
	local name = knownName(id)
	if not name and C_Item and C_Item.RequestLoadItemDataByID then
		awaited[id] = true
		C_Item.RequestLoadItemDataByID(id)
	end
	return name
end

-- A material's name on the Path tab: as the client has it, "item <id>" while it loads it.
function Kit.materialName(id)
	return loadedName(id) or ns.itemName(id)
end

-- A material another profession makes, on the Path tab: "make <count> <item> (<profession>)", without the brackets
-- where the client names no profession; made on an alt, "make <count> <item> (<profession>, on <alt>)".
function Kit.makeLine(count, itemId, line, on)
	local profession = Client.professionName(line)
	if on then
		return string.format(L["make %d %s (%s, on %s)"], count, Kit.materialName(itemId), profession or "?", on)
	end
	local text = string.format(L["make %d %s (%s)"], count, Kit.materialName(itemId), profession or "")
	return profession and text or (string.gsub(text, "%s*%(%)", ""))
end

-- A path step's name: the recipe's as the client lists it, else what it makes, else its recipe's or spell's name
-- (addon#112: not "item 11145" while the client loads the item, which it is asked to).
function Kit.stepName(recipeId, itemId, recipes)
	for _, r in ipairs(recipes or {}) do
		if r.id == recipeId then
			return r.name
		end
	end
	return (itemId and loadedName(itemId)) or Client.recipeName(recipeId) or Client.spellName(recipeId) or string.format(L["recipe %d"], recipeId)
end

-- Whether an item that arrived from the client is one a step's name waited for.
function Kit.arrived(id)
	local waited = awaited[id] == true
	awaited[id] = nil
	return waited
end

-- A cooldown still running: the clock mark and the time left ("9h 35m"); nil when there is none or it is ready.
function Kit.cooldownLeft(cooldown)
	if not cooldown or cooldown.ready then
		return nil
	end
	return "|T" .. Theme.icon("timer") .. ":12:12|t " .. Theme.escape(Theme.color.danger) .. ns.Views.duration(cooldown.left) .. "|r"
end

-- An icon's tooltip beside it (addon#114): its item's, compared with what is worn while shift is held, as the
-- game's are; else its recipe's spell (an enchant makes no item).
local function showTip(icon)
	if not GameTooltip then
		return
	end
	if icon.item then
		UI.itemTip(icon, icon.item)
		if IsModifiedClick and IsModifiedClick("COMPAREITEMS") and GameTooltip_ShowCompareItem then
			GameTooltip_ShowCompareItem(GameTooltip)
		elseif GameTooltip_HideShoppingTooltips then
			GameTooltip_HideShoppingTooltips(GameTooltip)
		end
		return
	end
	GameTooltip:SetOwner(icon, "ANCHOR_RIGHT")
	if GameTooltip.SetSpellByID then
		GameTooltip:SetSpellByID(icon.spell)
	else
		GameTooltip:SetHyperlink("spell:" .. icon.spell)
	end
	GameTooltip:Show()
end

local function hideTip()
	if GameTooltip then
		GameTooltip:Hide()
	end
end

-- A shift-click links it in chat, a ctrl-click tries an item on, as the game's own window does; true when taken.
local function modifiedClick(icon)
	if icon.item then
		local link = Client.itemLink(icon.item)
		return link ~= nil and HandleModifiedItemClick ~= nil and HandleModifiedItemClick(link) == true
	end
	if not (IsModifiedClick and IsModifiedClick("CHATLINK") and ChatEdit_InsertLink) then
		return false
	end
	local link = Client.spellLink(icon.spell)
	return link ~= nil and ChatEdit_InsertLink(link) == true
end

-- Shift pressed or let go over an icon: its tooltip again, with or without the comparison. Made with the first icon.
local watch
local function watchModifiers()
	if watch then
		return
	end
	watch = CreateFrame("Frame")
	watch:RegisterEvent("MODIFIER_STATE_CHANGED")
	watch:SetScript("OnEvent", function()
		local owner = GameTooltip and GameTooltip:GetOwner()
		if owner and owner.kitIcon and owner.item then
			showTip(owner)
		end
	end)
end

-- An item, recipe or profession icon, `size` pixels inside a 1-pixel rim, its edge trimmed as the game's
-- buttons trim it. icon:SetIcon(texture, item, spell) shows one, standing for an item or else a recipe's spell
-- (showTip, modifiedClick); no texture hides it. A plain click on it is its parent button's.
function Kit.Icon(parent, size)
	watchModifiers()
	local f = CreateFrame("Frame", nil, parent)
	f.kitIcon = true
	f:SetSize(size + 2, size + 2)
	f.rim = UI.solid(f, "BACKGROUND", Theme.color.borderStrong)
	f.rim:SetAllPoints()
	f.art = f:CreateTexture(nil, "ARTWORK")
	f.art:SetPoint("TOPLEFT", 1, -1)
	f.art:SetPoint("BOTTOMRIGHT", -1, 1)
	f.art:SetTexCoord(0.08, 0.92, 0.08, 0.92)
	function f:SetIcon(texture, item, spell)
		self.art:SetTexture(texture)
		self:SetShown(texture ~= nil)
		self.item, self.spell = texture and item or nil, texture and spell or nil
		self:EnableMouse(self.item ~= nil or self.spell ~= nil)
	end
	f:SetScript("OnEnter", showTip)
	f:SetScript("OnLeave", hideTip)
	f:SetScript("OnMouseUp", function(self, button)
		if modifiedClick(self) or not parent.Click then
			return
		end
		parent:Click(button)
	end)
	-- An item dropped on it is dropped on its parent (the enchant slot's).
	f:SetScript("OnReceiveDrag", function()
		local dropped = parent:GetScript("OnReceiveDrag")
		if dropped then
			dropped(parent)
		end
	end)
	return f
end

-- A window's title mark (UI.Dialog's) as a game icon; without one, the kit's `fallback` in the accent.
function Kit.mark(f, texture, fallback)
	local mark = f.mark
	if texture then
		mark:SetTexture(texture)
		mark:SetVertexColor(1, 1, 1)
		mark:SetTexCoord(0.08, 0.92, 0.08, 0.92)
		mark:SetSize(20, 20)
	else
		mark:SetTexture(Theme.icon(fallback))
		mark:SetTone("accent")
		mark:SetTexCoord(0, 1, 0, 1)
		mark:SetSize(16, 16)
	end
end

-- A profession's icon by its skill line: the client's, else its own (ProfessionsView).
function Kit.professionIcon(line)
	return View.professionIcon(line, Client.professionIcon(line))
end

-- An item's name in its quality's colour; plain where the quality is unknown.
function Kit.itemName(id)
	local name = ns.itemName(id)
	local hex = Theme.quality[Client.quality(id) or -1]
	return hex and (Theme.escape(hex) .. name .. "|r") or name
end

-- A recipe's name in the list and the details: its skill-up colour while levelling, its item's quality
-- while crafting (ProfessionsView.tint).
function Kit.recipeName(r, mode)
	local output = r.quote and r.quote.recipe.output
	local by, key = View.tint(mode, r.colour, output and Client.quality(output))
	local hex = by == "quality" and Theme.quality[key] or Kit.colour(key)
	return Theme.escape(hex or Theme.color.text) .. r.name .. "|r"
end

-- The skill bar: the fill up to the rank's cap, a label on each side. bar:Skill(model, left, right, marks)
-- (ProfessionsView).
function Kit.Bar(parent, height)
	local f = UI.Bar(parent, 1, {}, height or 18)
	-- The levelling path: its next stop as a gold band past the fill, each step's end a gold mark.
	f.target = UI.solid(f, "ARTWORK", Theme.color.gold, 0.35)
	f.target:Hide()
	f.stops = {}
	f.left = UI.Text(f, "", { size = "xs", medium = true, outline = true })
	f.left:SetPoint("LEFT", 6, 0)
	f.right = UI.Text(f, "", { size = "xs", outline = true, align = "RIGHT" })
	f.right:SetPoint("RIGHT", -6, 0)
	local function place(self, model, left, right)
		self:Set(model.max > 0 and model.max or 1, { { value = model.value, color = Theme.color.accent } })
		self.left:SetText(left or "")
		self.right:SetText(right or "")
	end
	-- The path's marks (ProfessionsPath.marks) at their skill: the band from the skill to the next stop, a
	-- mark at each step's end still ahead.
	local function path(self, model, marks)
		local width = self:GetWidth() or 0
		local x = function(skill)
			return width * math.min(skill, model.max) / model.max
		end
		local target = marks and marks.target
		self.target:SetShown(target ~= nil and target > model.value)
		if target and target > model.value then
			self.target:ClearAllPoints()
			self.target:SetPoint("TOPLEFT", x(model.value), 0)
			self.target:SetPoint("BOTTOMLEFT", x(model.value), 0)
			self.target:SetWidth(math.max(1, x(target) - x(model.value)))
		end
		local stops = marks and marks.stops or {}
		for i = 1, math.max(#self.stops, #stops) do
			local t = self.stops[i] or UI.solid(self, "OVERLAY", Theme.color.gold)
			self.stops[i] = t
			local at = stops[i]
			t:SetShown(at ~= nil and View.markOnBar(at, model)
				and View.markClear(x(at), width, self.left:GetStringWidth(), self.right:GetStringWidth()))
			if at then
				t:SetWidth(2)
				t:ClearAllPoints()
				t:SetPoint("TOPLEFT", x(at) - 1, 0)
				t:SetPoint("BOTTOMLEFT", x(at) - 1, 0)
			end
		end
	end
	function f:Skill(model, left, right, marks)
		self.last = { model, left, right, marks }
		place(self, model, left, right)
		path(self, model, marks)
	end
	-- The marks placed again once the bar has its width.
	f:HookScript("OnSizeChanged", function(self)
		local last = self.last
		if last then
			self:Skill(last[1], last[2], last[3], last[4])
		end
	end)
	return f
end

-- An amount: - and + around a box to type it in; onChange(n) on each change, never under 1.
function Kit.Amount(parent, onChange)
	local f = CreateFrame("Frame", nil, parent)
	f:SetSize(96, 22)
	local box = CreateFrame("EditBox", nil, f)
	box:SetSize(40, 22)
	box:SetPoint("CENTER")
	box:SetAutoFocus(false)
	box:SetNumeric(true)
	box:SetMaxLetters(4)
	box:SetJustifyH("CENTER")
	UI.setFont(box, Theme.skin.font, Theme.text.sm, "")
	box:SetTextColor(Theme.rgb(Theme.color.text))
	local bg = UI.solid(box, "BACKGROUND", Theme.color.surfaceSunken)
	bg:SetAllPoints()
	f.box = box
	local function set(n)
		n = math.max(1, math.floor(tonumber(n) or 1))
		f.value = n
		box:SetText(tostring(n))
		onChange(n)
	end
	local minus = UI.Button(f, "-", function() set((f.value or 1) - 1) end, { kind = "ghost", width = 24, height = 22 })
	minus:SetPoint("RIGHT", box, "LEFT", -4, 0)
	local plus = UI.Button(f, "+", function() set((f.value or 1) + 1) end, { kind = "ghost", width = 24, height = 22 })
	plus:SetPoint("LEFT", box, "RIGHT", 4, 0)
	box:SetScript("OnEnterPressed", function(self)
		set(self:GetText())
		self:ClearFocus()
	end)
	box:SetScript("OnEditFocusLost", function(self)
		if tonumber(self:GetText()) ~= f.value then
			set(self:GetText())
		end
	end)
	-- Shows an amount without calling onChange.
	function f:SetAmount(n)
		self.value = n
		box:SetText(tostring(n))
	end
	return f
end
