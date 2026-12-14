-- Gold Forever: Professions, what the game's profession API gives the window (design 018, phase 1): the open
-- profession and its skill, its recipes as the client lists them (learned and not), what the character
-- holds of a reagent, crafting, and the game's own window put out of sight and back.
--
-- The client is read as retail's C_TradeSkillUI, as Recording/Professions.lua reads it on both clients.
-- ASSUMED for Forever, as the crafting strip assumes it: its profession window is ProfessionsFrame. Every
-- global and every function is checked before it is called; the owner checks the rest in game.

local _, ns = ...

local Client = {}
ns.ProfessionsClient = Client

local function api()
	return type(C_TradeSkillUI) == "table" and C_TradeSkillUI or nil
end

local function has(name)
	local t = api()
	return t and type(t[name]) == "function" and t[name] or nil
end

-- The game's own profession window, nil without one.
function Client.host()
	return ProfessionsFrame or TradeSkillFrame
end

-- Whether the open profession is the character's own: not someone else's linked one, a guild's or an
-- NPC's crafting order.
function Client.own()
	if not has("GetAllRecipeIDs") or not has("GetRecipeInfo") then
		return false
	end
	for _, name in ipairs({ "IsTradeSkillLinked", "IsTradeSkillGuild", "IsNPCCrafting" }) do
		local asks = has(name)
		if asks and asks() then
			return false
		end
	end
	return true
end

-- Forever's professions go to 300 (Apprentice 75 to Artisan 300); retail's to the expansion's cap.
local FOREVER_TOP = 300
function Client.top(cap)
	if ns.retail then
		return cap or 0
	end
	return math.max(FOREVER_TOP, cap or 0)
end

-- The open profession: { line, name, skill, cap (the rank's), top (the profession's maximum) }; nil
-- without one. Retail's skill is the expansion's (the child profession), its line the base's.
function Client.profession()
	local base = has("GetBaseProfessionInfo") and has("GetBaseProfessionInfo")()
	if type(base) ~= "table" or not base.professionID then
		return nil
	end
	local child = has("GetChildProfessionInfo") and has("GetChildProfessionInfo")()
	local info = type(child) == "table" and (child.maxSkillLevel or 0) > 0 and child or base
	return { line = base.professionID, name = base.professionName or info.professionName, skill = info.skillLevel or 0,
		cap = info.maxSkillLevel, top = Client.top(info.maxSkillLevel) }
end

local categories = {} -- category ID -> name, read once a session

local function categoryName(id)
	if not id then
		return nil
	end
	if categories[id] == nil then
		local info = has("GetCategoryInfo") and has("GetCategoryInfo")(id)
		categories[id] = type(info) == "table" and info.name or false
	end
	return categories[id] or nil
end

-- The recipes the client lists for the open profession: { id, name, learned, difficulty, category, icon,
-- available }. Gathering and placeholder recipes are left out, as is one the client hides until learned.
function Client.recipes()
	local out = {}
	if not Client.own() then
		return out
	end
	local info = has("GetRecipeInfo")
	for _, id in ipairs(has("GetAllRecipeIDs")() or {}) do
		local r = info(id)
		if type(r) == "table" and not r.isDummyRecipe and not r.isGatheringRecipe and (r.learned or not r.hiddenUnlessLearned) then
			out[#out + 1] = { id = id, name = r.name or tostring(id), learned = r.learned == true, difficulty = r.relativeDifficulty,
				category = categoryName(r.categoryID), icon = r.icon, available = r.numAvailable }
		end
	end
	return out
end

-- How a recipe not yet learned is learned, as the client says it (a trainer and its cost, a vendor, a
-- drop), nil where it says nothing.
function Client.source(id)
	local text = has("GetRecipeSourceText") and has("GetRecipeSourceText")(id)
	return type(text) == "string" and text ~= "" and text or nil
end

-- A recipe's name as the client gives it (the path's data carries IDs only); nil where it gives none.
function Client.recipeName(id)
	local r = has("GetRecipeInfo") and has("GetRecipeInfo")(id)
	return type(r) == "table" and type(r.name) == "string" and r.name ~= "" and r.name or nil
end

-- Seconds until a recipe can be crafted again, as the client tells it (the core's Cooldowns.lua reads it):
-- 0 when it can now or has no cooldown, nil where the client has no call for it.
function Client.cooldown(id)
	return ns.recipeCooldown and ns.recipeCooldown(id) or nil
end

-- A recipe's name from its spell, for a recipe of a profession not open; nil where the client gives none.
function Client.spellName(id)
	local name = C_Spell and C_Spell.GetSpellName and C_Spell.GetSpellName(id) or GetSpellInfo and (GetSpellInfo(id))
	return type(name) == "string" and name ~= "" and name or nil
end

-- An item's chat link, nil until the client has loaded the item.
function Client.itemLink(id)
	local info = C_Item and C_Item.GetItemInfo or GetItemInfo
	local link = info and select(2, info(id))
	return type(link) == "string" and link or nil
end

-- A spell's chat link (a recipe's), nil where the client gives none.
function Client.spellLink(id)
	local link = C_Spell and C_Spell.GetSpellLink and C_Spell.GetSpellLink(id) or GetSpellLink and GetSpellLink(id)
	return type(link) == "string" and link or nil
end

-- A map's name as the client gives it (a trainer's place), nil where it gives none.
function Client.mapName(id)
	local info = id and type(C_Map) == "table" and type(C_Map.GetMapInfo) == "function" and C_Map.GetMapInfo(id)
	return type(info) == "table" and type(info.name) == "string" and info.name or nil
end

-- What the character holds of an item: in its bags, and in its bank as the client last saw it.
function Client.held(id)
	local count = C_Item and C_Item.GetItemCount or GetItemCount
	if not count then
		return 0, 0
	end
	local bags = count(id) or 0
	local all = count(id, true) or bags
	return bags, math.max(0, all - bags)
end

-- Bags and bank together, for a quote's "use what I have" and the shopping list.
function Client.stock(id)
	local bags, bank = Client.held(id)
	return bags + bank
end

-- An item's icon as the client has it, nil where it has none (an item not yet seen, or no such call).
function Client.itemIcon(id)
	local byId = C_Item and C_Item.GetItemIconByID or GetItemIcon
	return id and byId and byId(id) or nil
end

-- An item's quality (0 poor … 5 legendary): the client's, else the catalogue's; nil where neither knows.
function Client.quality(id)
	if not id then
		return nil
	end
	local q = C_Item and C_Item.GetItemQualityByID and C_Item.GetItemQualityByID(id)
	if q then
		return q
	end
	return (ns.price.itemInfo(id))
end

-- A profession's icon as the client's spellbook lists it (GetProfessions), by its skill line; nil where it
-- does not list it.
function Client.professionIcon(line)
	if not (GetProfessions and GetProfessionInfo) then
		return nil
	end
	for _, index in pairs({ GetProfessions() }) do
		local _, icon, _, _, _, _, skillLine = GetProfessionInfo(index)
		if skillLine == line then
			return icon
		end
	end
end

-- A profession's name by its skill line, in the client's language: as the spellbook lists it (GetProfessions),
-- else as retail's profession API names it, else its apprentice spell's (ProfessionsView); nil without any.
function Client.professionName(line)
	if GetProfessions and GetProfessionInfo then
		for _, index in pairs({ GetProfessions() }) do
			local name, _, _, _, _, _, skillLine = GetProfessionInfo(index)
			if skillLine == line and type(name) == "string" and name ~= "" then
				return name
			end
		end
	end
	local display = has("GetTradeSkillDisplayName")
	local name = display and display(line)
	if type(name) == "string" and name ~= "" then
		return name
	end
	local spell = ns.ProfessionsView.PROFESSION_SPELL[line]
	return spell and Client.spellName(spell) or nil
end

-- The window's tabs' spells (design 018 decision 14) -----------------------------------------------------------

-- A spell's name and icon as the client gives them.
local function spellInfo(id)
	if C_Spell and C_Spell.GetSpellInfo then
		local info = C_Spell.GetSpellInfo(id)
		if type(info) == "table" then
			return info.name, info.iconID
		end
	end
	if GetSpellInfo then
		local name, _, icon = GetSpellInfo(id)
		return name, icon
	end
end

-- The spell in a spellbook slot: { id, name, icon, passive }; nil for none, or one still to learn.
local PROFESSION_BOOK = "professions" -- BOOKTYPE_PROFESSION
local function bookSpell(slot, book)
	local id, passive
	if C_SpellBook and C_SpellBook.GetSpellBookItemInfo and Enum and Enum.SpellBookSpellBank then
		local item = C_SpellBook.GetSpellBookItemInfo(slot, Enum.SpellBookSpellBank.Player)
		if type(item) ~= "table" or item.itemType ~= (Enum.SpellBookItemType and Enum.SpellBookItemType.Spell or 1) then
			return nil
		end
		id, passive = item.spellID, item.isPassive
	elseif GetSpellBookItemInfo then
		local kind, spell = GetSpellBookItemInfo(slot, book)
		if kind ~= "SPELL" then
			return nil
		end
		id, passive = spell, IsPassiveSpell and IsPassiveSpell(slot, book)
	end
	if not id then
		return nil
	end
	local name, icon = spellInfo(id)
	return { id = id, name = name or tostring(id), icon = icon, passive = passive and true or nil }
end

-- What the minimap's tracking menu lists: { name, texture, active, spell }.
local function trackingList()
	local out = {}
	local m = type(C_Minimap) == "table" and C_Minimap or nil
	local count = m and m.GetNumTrackingTypes or GetNumTrackingTypes
	local info = m and m.GetTrackingInfo or GetTrackingInfo
	if not (count and info) then
		return out
	end
	for i = 1, count() or 0 do
		local name, texture, active, _, _, spell = info(i)
		if type(name) == "table" then
			name, texture, active, spell = name.name, name.texture, name.active, name.spellID
		end
		out[#out + 1] = { name = name, texture = texture, active = active and true or false, spell = spell }
	end
	return out
end

local function listed(list, ability)
	for _, t in ipairs(list) do
		if (t.spell and t.spell == ability.id) or (t.name and t.name == ability.name) then
			return t
		end
	end
end

-- The General tab's spells, where an older client lists the professions' own.
local function generalSpells()
	local out = {}
	local first, count
	if C_SpellBook and C_SpellBook.GetSpellBookSkillLineInfo then
		local info = C_SpellBook.GetSpellBookSkillLineInfo(1)
		first, count = info and info.itemIndexOffset, info and info.numSpellBookItems
	elseif GetSpellTabInfo then
		first, count = select(3, GetSpellTabInfo(1))
	end
	for slot = (first or 0) + 1, (first or 0) + (count or 0) do
		out[#out + 1] = bookSpell(slot, "spell")
	end
	return out
end

-- The character's professions with their spells, as ProfessionsTabs.list takes them: from the spellbook's
-- professions (GetProfessions), else the known ones on its General tab. Each spell the tracking menu
-- lists, or known to track, is tracking.
function Client.professionSpells()
	local Tabs = ns.ProfessionsTabs
	local tracking = trackingList()
	local out, spells = {}, 0
	if GetProfessions and GetProfessionInfo then
		for _, index in pairs({ GetProfessions() }) do
			local name, _, skill, max, abilities, offset, line = GetProfessionInfo(index)
			local prof = { line = line, name = name, skill = skill, max = max, abilities = {} }
			for i = 1, abilities or 0 do
				local spell = bookSpell((offset or 0) + i, PROFESSION_BOOK)
				if spell then
					prof.abilities[#prof.abilities + 1] = spell
					spells = spells + 1
				end
			end
			out[#out + 1] = prof
		end
	end
	if spells == 0 then
		local me = ns.me()
		out = Tabs.fromBook(generalSpells(), me and me.prof)
	end
	for _, prof in ipairs(out) do
		for _, ability in ipairs(prof.abilities) do
			local known = Tabs.KNOWN[ability.id]
			ability.tracking = ability.tracking or (known and known.kind == "tracking") or listed(tracking, ability) ~= nil
		end
	end
	return out
end

-- The tracking on, { [spell] = true }, of the spells given: as the tracking menu says, else the one tracking
-- texture an older client shows.
function Client.trackingOn(professions)
	local on = {}
	local list = trackingList()
	local texture = GetTrackingTexture and GetTrackingTexture()
	for _, prof in ipairs(professions) do
		for _, ability in ipairs(prof.abilities) do
			if ability.tracking then
				local t = listed(list, ability)
				on[ability.id] = (t and t.active) or (texture ~= nil and texture == ability.icon) or nil
			end
		end
	end
	return on
end

-- The player's cast as the client gives it (UnitCastingInfo): { name, start, finish (ms, GetTime's clock),
-- tradeSkill, spell }; nil without one.
function Client.casting()
	if type(UnitCastingInfo) ~= "function" then
		return nil
	end
	local name, _, _, start, finish, tradeSkill, _, _, spell = UnitCastingInfo("player")
	if not (name and start and finish) then
		return nil
	end
	return { name = name, start = start, finish = finish, tradeSkill = tradeSkill and true or false, spell = spell }
end

-- The bags an enchant's target comes from: the backpack and the four bags, never the bank or what is worn.
local BAGS = { 0, 1, 2, 3, 4 }

-- An item's GUID at a bag's slot, nil where the client has no call for it.
local function guid(bag, slot)
	local at = ItemLocation and ItemLocation.CreateFromBagAndSlot and ItemLocation:CreateFromBagAndSlot(bag, slot)
	return at and C_Item and C_Item.GetItemGUID and C_Item.GetItemGUID(at) or nil
end

-- The items in the bags that are worn somewhere, as ProfessionsEnchant takes them: { key (its GUID, else its
-- link), id, link, name, icon, equip (its INVTYPE_), enchanted, bag, slot }.
function Client.bagItems()
	local out = {}
	local c = type(C_Container) == "table" and C_Container or nil
	local instant = C_Item and C_Item.GetItemInfoInstant or GetItemInfoInstant
	if not (c and c.GetContainerNumSlots and c.GetContainerItemInfo and instant) then
		return out
	end
	for _, bag in ipairs(BAGS) do
		for slot = 1, c.GetContainerNumSlots(bag) or 0 do
			local info = c.GetContainerItemInfo(bag, slot)
			local _, _, _, equip, icon = instant(info and info.itemID or 0)
			if info and info.itemID and type(equip) == "string" and equip ~= "" then
				local link = info.hyperlink
				out[#out + 1] = { key = guid(bag, slot) or link, id = info.itemID, link = link, name = link and link:match("%[(.-)%]") or tostring(info.itemID),
					icon = info.iconFileID or icon, equip = equip, enchanted = ns.ProfessionsEnchant.enchanted(link), bag = bag, slot = slot }
			end
		end
	end
	return out
end

-- Crafts `n` of a recipe; false when the client cannot. An enchant with a target (a bag item) is cast onto it
-- with the client's enchant call (retail's CraftEnchant with an item location; ASSUMED for Forever); without
-- one, or without that call, it is crafted as before and the game asks for the item.
function Client.craft(id, n, target)
	local enchant = target and has("CraftEnchant")
	if enchant and ItemLocation and ItemLocation.CreateFromBagAndSlot then
		enchant(id, n, {}, ItemLocation:CreateFromBagAndSlot(target.bag, target.slot))
		return true
	end
	local craft = has("CraftRecipe")
	if not craft then
		return false
	end
	craft(id, n)
	return true
end

-- Opens a profession by its skill line, as the Overview's rows do (addon#112): retail's OpenTradeSkill, which is
-- not protected (ASSUMED for Forever); false where the client has no such call (fishing, or an older client).
function Client.openProfession(line)
	local open = has("OpenTradeSkill")
	return open ~= nil and open(line) ~= false
end

-- Opens a recipe's profession on it, as a cooldown's row does: retail's OpenRecipe (ASSUMED for Forever); false
-- where the client has no such call.
function Client.openRecipe(id)
	local open = has("OpenRecipe")
	if not open then
		return false
	end
	open(id)
	return true
end

-- Ends the profession session, as closing the game's window does.
function Client.close()
	local close = has("CloseTradeSkill")
	if close then
		close()
	elseif Client.host() and HideUIPanel then
		HideUIPanel(Client.host())
	end
end

-- The game's profession window as K shows it, with no profession open (addon#109): closed, as its close does,
-- when ours closes (addon#118); shown again, from the Overview, where a profession is unlearned. ASSUMED for
-- Forever: K's function is retail's ToggleProfessionsBook, else the window is shown as a panel.
function Client.hideBook()
	local host = Client.host()
	if not host then
		return
	end
	if HideUIPanel then
		HideUIPanel(host)
	else
		host:Hide()
	end
end

function Client.showBook()
	local host = Client.host()
	if type(ToggleProfessionsBook) == "function" then
		ToggleProfessionsBook()
	elseif host and ShowUIPanel then
		ShowUIPanel(host)
	elseif host then
		host:Show()
	end
end

-- The game's window out of sight, still open (closing it would end the profession session, and crafting
-- with it): see-through, taking no click and moved off the screen, at its own scale (a layout worked out at
-- a tiny scale does not come back, gold-forever/addon#104). Back: what was changed, as it was, and the
-- game's list redrawn.
local OFF_SCREEN = -10000
local hidden -- { frame, alpha, mouse, points } while it is out of sight

local function pointsOf(frame)
	local points = {}
	for i = 1, frame:GetNumPoints() do
		points[i] = { frame:GetPoint(i) }
	end
	return points
end

function Client.conceal()
	local host = Client.host()
	if not host or hidden then
		return
	end
	hidden = { frame = host, alpha = host:GetAlpha(), mouse = host:IsMouseEnabled(), points = pointsOf(host) }
	host:SetAlpha(0)
	host:EnableMouse(false)
	host:ClearAllPoints()
	host:SetPoint("TOPRIGHT", UIParent, "TOPLEFT", OFF_SCREEN, 0)
end

-- Whether the game's window is out of sight (conceal), not yet back.
function Client.concealed()
	return hidden ~= nil
end

function Client.reveal()
	if not hidden then
		return
	end
	local host = hidden.frame
	host:ClearAllPoints()
	for _, p in ipairs(hidden.points) do
		host:SetPoint(p[1], p[2], p[3], p[4], p[5])
	end
	host:EnableMouse(hidden.mouse)
	host:SetAlpha(hidden.alpha)
	hidden = nil
	if type(TradeSkillFrame_Update) == "function" then
		TradeSkillFrame_Update()
	end
end
