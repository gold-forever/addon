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

-- A recipe's quote by route, with what the character holds (bags and bank); nil for one the catalogue
-- lacks or one that makes no item (an enchant). q.random: its result is random or can fail.
function Kit.quote(id, route)
	local recipe = ns.recipeOf(id)
	if not recipe then
		return nil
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
		r.cooldown = r.learned and View.cooldown(Client.cooldown(r.id), recorded[r.id], ns.now()) or nil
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

-- A path step's name: the recipe's as the client lists it, else what it makes, else the client's recipe name.
function Kit.stepName(recipeId, itemId, recipes)
	for _, r in ipairs(recipes or {}) do
		if r.id == recipeId then
			return r.name
		end
	end
	return itemId and ns.itemName(itemId) or Client.recipeName(recipeId) or string.format(L["recipe %d"], recipeId)
end

-- A cooldown still running: the clock mark and the time left ("9h 35m"); nil when there is none or it is ready.
function Kit.cooldownLeft(cooldown)
	if not cooldown or cooldown.ready then
		return nil
	end
	return "|T" .. Theme.icon("timer") .. ":12:12|t " .. Theme.escape(Theme.color.danger) .. ns.Views.duration(cooldown.left) .. "|r"
end

-- An item, recipe or profession icon, `size` pixels inside a 1-pixel rim, its edge trimmed as the game's
-- buttons trim it. icon:SetIcon(texture) shows one; none hides it.
function Kit.Icon(parent, size)
	local f = CreateFrame("Frame", nil, parent)
	f:SetSize(size + 2, size + 2)
	f.rim = UI.solid(f, "BACKGROUND", Theme.color.borderStrong)
	f.rim:SetAllPoints()
	f.art = f:CreateTexture(nil, "ARTWORK")
	f.art:SetPoint("TOPLEFT", 1, -1)
	f.art:SetPoint("BOTTOMRIGHT", -1, 1)
	f.art:SetTexCoord(0.08, 0.92, 0.08, 0.92)
	function f:SetIcon(texture)
		self.art:SetTexture(texture)
		self:SetShown(texture ~= nil)
	end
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

-- The skill bar: the fill, the rank's cap as a red line, a label on each side, and a tick a craft while a
-- batch is crafted. bar:Skill(model, left, right) or bar:Batch(model, left, right) (ProfessionsView).
function Kit.Bar(parent, height)
	local f = UI.Bar(parent, 1, {}, height or 18)
	f.cap = UI.solid(f, "OVERLAY", Theme.color.danger)
	f.cap:SetWidth(2)
	-- The levelling path: its next stop as a gold band past the fill, each step's end a gold mark.
	f.target = UI.solid(f, "ARTWORK", Theme.color.gold, 0.35)
	f.target:Hide()
	f.stops = {}
	f.left = UI.Text(f, "", { size = "xs", medium = true, outline = true })
	f.left:SetPoint("LEFT", 6, 0)
	f.right = UI.Text(f, "", { size = "xs", outline = true, align = "RIGHT" })
	f.right:SetPoint("RIGHT", -6, 0)
	f.ticks = {}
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
			t:SetShown(at ~= nil and at > model.value and at < model.max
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
		self.last = { "Skill", model, left, right, marks }
		place(self, model, left, right)
		path(self, model, marks)
		local width = self:GetWidth() or 0
		self.cap:SetShown(model.cap ~= nil)
		if model.cap then
			self.cap:ClearAllPoints()
			self.cap:SetPoint("TOPLEFT", width * model.cap / model.max - 1, 0)
			self.cap:SetPoint("BOTTOMLEFT", width * model.cap / model.max - 1, 0)
		end
		for _, t in ipairs(self.ticks) do
			t:Hide()
		end
	end
	function f:Batch(model, left, right)
		self.last = { "Batch", model, left, right }
		place(self, model, left, right)
		path(self, model, nil)
		self.cap:Hide()
		local width = self:GetWidth() or 0
		for i = 1, math.max(#self.ticks, model.ticks - 1) do
			local t = self.ticks[i] or UI.solid(self, "OVERLAY", Theme.color.bg, 0.6)
			self.ticks[i] = t
			t:SetWidth(1)
			t:ClearAllPoints()
			t:SetPoint("TOPLEFT", width * i / math.max(1, model.ticks), 0)
			t:SetPoint("BOTTOMLEFT", width * i / math.max(1, model.ticks), 0)
			t:SetShown(i < model.ticks)
		end
	end
	-- The cap and the ticks placed again once the bar has its width.
	f:HookScript("OnSizeChanged", function(self)
		local last = self.last
		if last then
			self[last[1]](self, last[2], last[3], last[4], last[5])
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
