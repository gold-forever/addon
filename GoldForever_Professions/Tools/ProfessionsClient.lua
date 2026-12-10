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

-- Crafts `n` of a recipe; false when the client cannot.
function Client.craft(id, n)
	local craft = has("CraftRecipe")
	if not craft then
		return false
	end
	craft(id, n)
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
