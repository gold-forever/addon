-- The preview's game: WoW: Forever's client API as the addon reads it, fed from the fixture
-- (fixtures/data.lua) and the scenario. Only what the addon calls on the way to its windows is stood in;
-- a global the client has and this lacks reads as nil, and the run lists every one read (game.missing).

local W = dofile(PREVIEW_DIR .. "/widgets.lua")
local DATA = dofile(PREVIEW_DIR .. "/fixtures/data.lua")

local G = { W = W, data = DATA, missing = {} }

-- The client, its time and its timers ---------------------------------------------------------------

local NOW = 1796817600 -- 2026-12-09 12:00 UTC: the fixture's prices were read that day
local clock = 1000
local timers, seq = {}, 0

function GetServerTime() return NOW + math.floor(clock - 1000) end
function time(t) if t then return os.time(t) end return GetServerTime() end
function GetTime() return clock end
function GetTimePreciseSec() return clock end
function debugprofilestop() return os.clock() * 1000 end
function date(f, t) return os.date(f, t or GetServerTime()) end
G.said = {}
function print(...)
	local parts = {}
	for i = 1, select("#", ...) do
		parts[#parts + 1] = tostring((select(i, ...)))
	end
	G.said[#G.said + 1] = table.concat(parts, " ")
end

-- A timer runs on a frame: at the soonest, the next one (a 60 fps client).
local FRAME = 1 / 60
local function after(s, fn)
	seq = seq + 1
	timers[#timers + 1] = { at = clock + math.max(s or 0, FRAME), fn = fn, n = seq }
end
local function ticker(every, fn, times)
	local t = { every = every, fn = fn, left = times }
	function t:Cancel() self.cancelled = true end
	function t:IsCancelled() return self.cancelled == true end
	local function beat()
		if t.cancelled then return end
		fn(t)
		if t.left then
			t.left = t.left - 1
			if t.left <= 0 then return end
		end
		after(every, beat)
	end
	after(every, beat)
	return t
end
C_Timer = {
	After = after,
	NewTicker = function(every, fn, times) return ticker(every, fn, times) end,
	NewTimer = function(s, fn) return ticker(s, fn, 1) end,
}

-- Runs the timers due in the next `seconds` (a frame's worth by default); a chain that never ends fails.
function G.wait(seconds)
	local upto = clock + (seconds or 0.05)
	local ran = 0
	while true do
		table.sort(timers, function(a, b) if a.at ~= b.at then return a.at < b.at end return a.n < b.n end)
		local t = timers[1]
		if not t or t.at > upto then break end
		table.remove(timers, 1)
		if t.at > clock then clock = t.at end
		ran = ran + 1
		assert(ran < 20000, "more than 20,000 timers in one wait")
		t.fn()
	end
	clock = upto
end

function G.fire(e, ...)
	W.fire(e, ...)
	G.wait()
end

-- The frame API -----------------------------------------------------------------------------------------

CreateFrame = W.CreateFrame
UIParent = W.UIParent
WorldFrame = W.CreateFrame("Frame", "WorldFrame")
Minimap = W.CreateFrame("Frame", "Minimap", UIParent)
W.state[Minimap].shown = false
function CreateFont(name) return W.font(name, "Fonts\\FRIZQT__.TTF", 12, "") end
STANDARD_TEXT_FONT = "Fonts\\FRIZQT__.TTF"
UNIT_NAME_FONT, DAMAGE_TEXT_FONT = "Fonts\\FRIZQT__.TTF", "Fonts\\FRIZQT__.TTF"
for name, spec in pairs({
	GameFontNormal = { 12, { 1, 0.82, 0 } }, GameFontNormalSmall = { 10, { 1, 0.82, 0 } }, GameFontNormalLarge = { 16, { 1, 0.82, 0 } },
	GameFontHighlight = { 12, { 1, 1, 1 } }, GameFontHighlightSmall = { 10, { 1, 1, 1 } }, GameFontHighlightLarge = { 16, { 1, 1, 1 } },
	GameFontDisable = { 12, { 0.5, 0.5, 0.5 } }, GameFontDisableSmall = { 10, { 0.5, 0.5, 0.5 } }, GameFontNormalHuge = { 20, { 1, 0.82, 0 } },
	ChatFontNormal = { 14, { 1, 1, 1 } }, NumberFontNormal = { 12, { 1, 1, 1 } }, GameTooltipText = { 12, { 1, 1, 1 } },
	GameTooltipTextSmall = { 10, { 1, 1, 1 } }, GameTooltipHeaderText = { 14, { 1, 1, 1 } }, SystemFont_Shadow_Med1 = { 12, { 1, 1, 1 } },
}) do
	local f = W.font(name, "Fonts\\FRIZQT__.TTF", spec[1], "")
	f.color = { spec[2][1], spec[2][2], spec[2][3], 1 }
	_G[name] = f
end
function GetPhysicalScreenSize() return W.SCREEN_W, W.SCREEN_H end
function GetScreenWidth() return W.SCREEN_W end
function GetScreenHeight() return W.SCREEN_H end
function GetCursorPosition() return 0, 0 end
function GetMouseFoci() return {} end
function GetMouseFocus() return nil end
UISpecialFrames = {}
BackdropTemplateMixin = {}
function CreateColor(r, g, b, a)
	return { r = r, g = g, b = b, a = a or 1, GetRGB = function(self) return self.r, self.g, self.b end,
		GetRGBA = function(self) return self.r, self.g, self.b, self.a end }
end
function Mixin(object, ...)
	for i = 1, select("#", ...) do
		for k, v in pairs((select(i, ...))) do object[k] = v end
	end
	return object
end
function CreateFromMixins(...) return Mixin({}, ...) end
function hooksecurefunc(a, b, c)
	local t, name, hook = _G, a, b
	if type(a) == "table" then t, name, hook = a, b, c end
	local old = t[name]
	if type(old) ~= "function" then return end
	t[name] = function(...)
		local out = { old(...) }
		hook(...)
		return unpack(out)
	end
end
function ShowUIPanel(f) if f then f:Show() end end
function HideUIPanel(f) if f then f:Hide() end end
function PlaySound() end
function PlaySoundFile() end
function InCombatLockdown() return false end
function issecurevariable() return true, nil end
function securecallfunction(fn, ...) return fn(...) end
function geterrorhandler() return function(e) error(e) end end
function seterrorhandler() end
function IsShiftKeyDown() return false end
function IsControlKeyDown() return false end
function IsAltKeyDown() return false end
function IsModifiedClick() return false end
function GetLocale() return "enUS" end
function ReloadUI() end
function strsplit(sep, s, limit)
	local out = {}
	for part in (s .. sep):gmatch("([^" .. sep:gsub("%p", "%%%0") .. "]*)" .. sep:gsub("%p", "%%%0")) do out[#out + 1] = part end
	return unpack(out)
end
function strtrim(s) return (s:gsub("^%s+", ""):gsub("%s+$", "")) end
function strjoin(sep, ...) return table.concat({ ... }, sep) end
function strlower(s) return s:lower() end
function strupper(s) return s:upper() end
strlen, strsub, strfind, strmatch, gsub, format, tinsert, tremove, wipe = string.len, string.sub, string.find, string.match, string.gsub, string.format, table.insert, table.remove, function(t) for k in pairs(t) do t[k] = nil end return t end
floor, ceil, abs, max, min, mod = math.floor, math.ceil, math.abs, math.max, math.min, math.fmod
function tContains(t, v) for _, x in ipairs(t) do if x == v then return true end end return false end
function CopyTable(t) local o = {} for k, v in pairs(t) do o[k] = type(v) == "table" and CopyTable(v) or v end return o end
SlashCmdList = {}
hash_SlashCmdList = {}
GameTooltip = W.CreateFrame("GameTooltip", "GameTooltip", UIParent)
W.state[GameTooltip].shown = false
ItemRefTooltip = W.CreateFrame("GameTooltip", "ItemRefTooltip", UIParent)
W.state[ItemRefTooltip].shown = false
ChatFrame1 = W.CreateFrame("ScrollingMessageFrame", "ChatFrame1", UIParent)
W.state[ChatFrame1].shown = false
ChatFrame1.AddMessage = function(_, text) G.said[#G.said + 1] = text end
DEFAULT_CHAT_FRAME = ChatFrame1
NUM_CHAT_WINDOWS = 1
-- The client's message formats in English (its global strings), as the tests and the smoke run have them.
dofile(REPO_DIR .. "/tests/clienttext.lua")

-- The client and the character ----------------------------------------------------------------------

function GetBuildInfo() return "1.60.1", "70450", "", 16001 end
function GetNormalizedRealmName() return "Firemaw" end
function GetRealmName() return "Firemaw" end
function GetCurrentRegion() return 3 end
function GetCurrentRegionName() return "EU" end
function GetCVar() return nil end
function GetCVarBool() return false end
function UnitRace() return "Human", "Human" end
function UnitClass() return "Priest", "PRIEST" end
function UnitName(u) if u == "player" then return "Previewer", nil end return nil end
function UnitLevel() return 40 end
function UnitGUID(u) if u == "player" then return "Player-4620-00AB12CD" end return nil end
function UnitFactionGroup() return "Alliance", "Alliance" end
function UnitSex() return 2 end
function UnitExists(u) return u == "player" end
function UnitIsPlayer(u) return u == "player" end
function UnitIsDead() return false end
function UnitIsDeadOrGhost() return false end
function UnitAffectingCombat() return false end
function UnitXP() return 1200 end
function UnitXPMax() return 50000 end
function GetXPExhaustion() return nil end
function GetMaxPlayerLevel() return 60 end
function GetMoney() return 1234567 end
function IsResting() return true end
function IsInGuild() return false end
function GetGuildInfo() return nil end
function IsInInstance() return false, "none" end
function GetInstanceInfo() return "Eastern Kingdoms", "none", 0, "", 0, 0, false, 0 end
function GetZoneText() return "Stormwind City" end
function GetSubZoneText() return "Trade District" end
function GetRealZoneText() return "Stormwind City" end
function IsFlying() return false end
function UnitOnTaxi() return false end
function RequestTimePlayed() end
function GetNumSkillLines() return 0 end
function GetInventoryItemLink() return nil end
function GetInventoryItemID() return nil end
-- Forever's talent trees: none paid in Legacy here.
C_Traits = { GetConfigIDByTreeID = function() return nil end, GetTreeNodes = function() return {} end, GetConfigInfo = function() return nil end }
function GetSkillLineInfo() end
C_Map = { GetBestMapForUnit = function() return 1453 end, GetPlayerMapPosition = function() return nil end,
	GetMapInfo = function(m)
		if m == 1453 then return { name = "Stormwind City", mapType = 3, parentMapID = 1415 } end
		if m == 1415 then return { name = "Eastern Kingdoms", mapType = 2, parentMapID = 0 } end
	end }
Enum = { TooltipDataType = { Item = 0, Unit = 2 }, LootSlotType = { None = 0, Item = 1, Money = 2 },
	BagIndex = { Backpack = 0, Bag_1 = 1, Bag_2 = 2, Bag_3 = 3, Bag_4 = 4, Bank = -1, BankBag_1 = 6 },
	TradeskillRelativeDifficulty = { Optimal = 0, Medium = 1, Easy = 2, Trivial = 3 } }

-- Items: the fixture's, as the client answers for them ------------------------------------------------

local ICONS = "Interface\\Icons\\"
local function item(id) return DATA.items[id] end
G.item = item

-- Items the fixture lacks that the client loads when asked (C_Item.RequestLoadItemDataByID), and those loaded.
G.late, G.loaded = { [11145] = "Runed Truesilver Rod" }, {}

-- Bags and bank: what the scenario says the character holds.
G.bags, G.bank = {}, {}
local function count(id, withBank)
	local n = G.bags[id] or 0
	if withBank then n = n + (G.bank[id] or 0) end
	return n
end
-- What the fixture does not say of an item and the auction house's Browse filters read: its subclass,
-- required level and slot. Made up for the preview: the gear's here; a consumable's subclass by its name
-- and its level ten under its item level; anything else of subclass 0, no level and no slot.
local GEAR = {
	[14136] = { 1, 52, "INVTYPE_ROBE" }, [14139] = { 1, 56, "INVTYPE_SHOULDER" }, [14146] = { 1, 57, "INVTYPE_HAND" },
	[18405] = { 1, 57, "INVTYPE_WAIST" }, [18413] = { 1, 56, "INVTYPE_CLOAK" }, [19050] = { 2, 54, "INVTYPE_SHOULDER" },
	[19059] = { 3, 58, "INVTYPE_SHOULDER" }, [254119] = { 1, 52, "INVTYPE_SHOULDER" },
	[21341] = { 1, 0, "INVTYPE_BAG" }, [22251] = { 2, 0, "INVTYPE_BAG" },
	[249144] = { 19, 37, "INVTYPE_RANGEDRIGHT" }, [249232] = { 19, 49, "INVTYPE_RANGEDRIGHT" }, [249234] = { 19, 43, "INVTYPE_RANGEDRIGHT" },
}
local function detail(id, i)
	local g = GEAR[id]
	if g then return g[1], g[2], g[3] end
	if (i.class or 0) == 0 then
		local sub = i.name:find("Flask") and 3 or i.name:find("Elixir") and 2 or i.name:find("Potion") and 1 or 0
		return sub, math.max(0, i.ilvl - 10), ""
	end
	return 0, 0, i.equip or "" -- a scenario's own gear says where it is worn
end
G.itemDetail = detail
C_Item = {
	GetItemInfo = function(id)
		id = tonumber(id) or tonumber(tostring(id):match("item:(%d+)"))
		local i = item(id)
		if not i then return nil end
		local link = string.format("|cffffffff|Hitem:%d::::::::40|h[%s]|h|r", id, i.name)
		local sub, level, slot = detail(id, i)
		return i.name, link, i.quality, i.ilvl, level, "", "", 20, slot, ICONS .. i.icon, i.sell, i.class or 0, sub, 0
	end,
	GetItemInfoInstant = function(id)
		local i = item(tonumber(id))
		if not i then return nil end
		local sub, _, slot = detail(tonumber(id), i)
		return id, "", "", slot, ICONS .. i.icon, i.class or 0, sub
	end,
	GetItemNameByID = function(id) local i = item(id) return i and i.name or G.loaded[id] end,
	GetItemQualityByID = function(id) local i = item(id) return i and i.quality end,
	GetItemIconByID = function(id) local i = item(id) return i and (ICONS .. i.icon) end,
	GetItemCount = function(id, withBank) return count(id, withBank) end,
	IsEquippableItem = function(id) local i = item(id) return i ~= nil and (i.class == 2 or i.class == 4) end,
	GetItemMaxStackSizeByID = function() return 20 end,
	-- An item the fixture lacks but the client knows (G.late): its name a moment after it is asked for, as the
	-- client loads an item not yet seen, with GET_ITEM_INFO_RECEIVED.
	RequestLoadItemDataByID = function(id)
		if G.late[id] and not G.loaded[id] then
			C_Timer.After(0.1, function()
				G.loaded[id] = G.late[id]
				W.fire("GET_ITEM_INFO_RECEIVED", id, true)
			end)
		end
	end,
	IsItemDataCachedByID = function(id) return item(id) ~= nil end,
}
GetItemInfo = C_Item.GetItemInfo
GetItemCount = function(id, withBank) return count(id, withBank) end
GetItemIcon = C_Item.GetItemIconByID

-- The game's tooltip, drawn (addon#114): a dark box whose bottom left is at its owner's top right (ANCHOR_RIGHT),
-- an item's name in its quality's colour over its item level, or a spell's name. Comparisons are not drawn.
do
	local QUALITY = { [0] = { 0.62, 0.62, 0.62 }, { 1, 1, 1 }, { 0.12, 1, 0 }, { 0, 0.44, 0.87 }, { 0.64, 0.21, 0.93 }, { 1, 0.5, 0 } }
	local LINE = 18
	local tip, rows = GameTooltip, {}
	tip:SetFrameStrata("TOOLTIP")
	local face = tip:CreateTexture(nil, "BACKGROUND")
	face:SetAllPoints()
	face:SetColorTexture(0.03, 0.03, 0.08, 0.94)
	tip.n = 0
	function tip:SetOwner(owner)
		for _, fs in ipairs(rows) do
			fs:Hide()
		end
		self.n, self.owner = 0, owner
		self:ClearAllPoints()
		self:SetPoint("BOTTOMLEFT", owner, "TOPRIGHT")
	end
	function tip:GetOwner()
		return self.owner
	end
	function tip:AddLine(text, r, g, b)
		self.n = self.n + 1
		local fs = rows[self.n]
		if not fs then
			fs = self:CreateFontString(nil, "ARTWORK", self.n == 1 and "GameTooltipHeaderText" or "GameTooltipText")
			fs:SetPoint("TOPLEFT", 10, -10 - (self.n - 1) * LINE)
			rows[self.n] = fs
		end
		fs:SetText(text)
		fs:SetTextColor(r or 1, g or 0.82, b or 0)
		fs:Show()
	end
	function tip:SetItemByID(id)
		local name, _, quality, level = C_Item.GetItemInfo(id)
		local c = QUALITY[quality or 1] or QUALITY[1]
		self:AddLine(name or ("item:" .. id), c[1], c[2], c[3])
		self:AddLine("Item Level " .. (level or 1))
	end
	function tip:SetSpellByID(id)
		self:AddLine(C_Spell.GetSpellName(id) or ("spell:" .. id), 1, 1, 1)
	end
	local show, hide = tip.Show, tip.Hide
	function tip:Show()
		local width = 0
		for i = 1, self.n do
			width = math.max(width, rows[i]:GetStringWidth())
		end
		self:SetSize(width + 20, self.n * LINE + 16)
		show(self)
	end
	function tip:Hide()
		self.owner = nil
		hide(self)
	end
end
function GetContainerNumSlots() return 0 end
C_Container = { GetContainerNumSlots = function() return 0 end, GetContainerNumFreeSlots = function() return 0, 0 end,
	GetContainerItemInfo = function() return nil end, GetContainerItemID = function() return nil end }

-- Professions: the scenario's, through retail's C_TradeSkillUI as Forever's client reads it ---------------

-- The professions the character has: { line, name, skill, max, icon (a file ID, as GetProfessionInfo gives),
-- spells = { { id, name, icon } } in its part of the spellbook }, in GetProfessions' places.
G.professions = {}
-- The tracking on, { [spell] = true }, of the profession spells that track.
G.tracking = {}
-- The profession window open now: { line, name, skill, max, recipes = { [id] = { learned, difficulty, source } } }.
G.open = nil

function GetProfessions()
	local p = G.professions
	return p[1] and 1 or nil, p[2] and 2 or nil, p[3] and 3 or nil, p[4] and 4 or nil, p[5] and 5 or nil
end
-- Each profession's spells in the professions' spellbook, one after another.
local function spellOffset(i)
	local offset = 0
	for j = 1, i - 1 do offset = offset + #(G.professions[j].spells or {}) end
	return offset
end
function GetProfessionInfo(i)
	local p = G.professions[i]
	if not p then return nil end
	return p.name, p.icon or 0, p.skill, p.max, #(p.spells or {}), spellOffset(i), p.line
end
local function bookSpell(slot)
	for _, p in ipairs(G.professions) do
		for _, spell in ipairs(p.spells or {}) do
			slot = slot - 1
			if slot == 0 then return spell end
		end
	end
end
function GetSpellBookItemInfo(slot, book)
	local spell = book == "professions" and bookSpell(slot)
	if spell then return "SPELL", spell.id end
end
local function spellById(id)
	for _, p in ipairs(G.professions) do
		for _, spell in ipairs(p.spells or {}) do
			if spell.id == id then return spell end
		end
	end
end
-- The minimap's tracking menu: the profession spells that track, each on or off.
C_Minimap = {
	GetNumTrackingTypes = function()
		local n = 0
		for _, p in ipairs(G.professions) do
			for _, spell in ipairs(p.spells or {}) do n = n + (spell.tracking and 1 or 0) end
		end
		return n
	end,
	GetTrackingInfo = function(i)
		for _, p in ipairs(G.professions) do
			for _, spell in ipairs(p.spells or {}) do
				if spell.tracking then
					i = i - 1
					if i == 0 then return { name = spell.name, texture = spell.icon, active = G.tracking[spell.id] == true, spellID = spell.id } end
				end
			end
		end
	end,
}

local function openRecipes()
	local ids = {}
	for id in pairs(G.open and G.open.recipes or {}) do ids[#ids + 1] = id end
	table.sort(ids)
	return ids
end

C_TradeSkillUI = {
	GetAllRecipeIDs = function() return openRecipes() end,
	GetRecipeInfo = function(id)
		local r, d = G.open and G.open.recipes[id], DATA.recipes[id]
		if not r or not d then return nil end
		local output = item(d.output)
		return { recipeID = id, name = d.name, learned = r.learned, relativeDifficulty = r.difficulty, categoryID = r.category,
			icon = d.icon or output and (ICONS .. output.icon), numAvailable = r.available or 0, hiddenUnlessLearned = false }
	end,
	GetRecipeSchematic = function(id)
		local d = DATA.recipes[id]
		if not d then return nil end
		local slots = {}
		for _, x in ipairs(d.reagents) do
			slots[#slots + 1] = { reagentType = 1, quantityRequired = x[2], reagents = { { itemID = x[1] } } }
		end
		return { recipeID = id, outputItemID = d.output, quantityMin = d.yield, quantityMax = d.yield, reagentSlotSchematics = slots }
	end,
	GetBaseProfessionInfo = function()
		local o = G.open
		if not o then return {} end
		return { professionID = o.line, professionName = o.name, skillLevel = o.skill, maxSkillLevel = o.max }
	end,
	GetChildProfessionInfo = function() return {} end,
	GetTradeSkillLineForRecipe = function() return G.open and G.open.line, nil, nil end,
	GetCategoryInfo = function(id) return { name = "Category " .. id } end,
	GetRecipeSourceText = function(id) local r = G.open and G.open.recipes[id] return r and r.source end,
	IsTradeSkillLinked = function() return false end,
	IsTradeSkillGuild = function() return false end,
	IsNPCCrafting = function() return false end,
	CraftRecipe = function() end,
	CloseTradeSkill = function() G.fire("TRADE_SKILL_CLOSE") end,
	-- Seconds until a recipe can be crafted again: the scenario's `cooldown`, else 0.
	GetRecipeCooldown = function(id) local r = G.open and G.open.recipes[id] return r and r.cooldown or 0 end,
}

-- The player's cast: the scenario's G.cast ({ spell, start, finish } in seconds of the clock), as
-- UnitCastingInfo gives it (milliseconds); a recipe's is a trade skill's.
G.cast = nil
function UnitCastingInfo(unit)
	local c = unit == "player" and G.cast
	if not c then return nil end
	local d = DATA.recipes[c.spell]
	return d and d.name or tostring(c.spell), nil, nil, c.start * 1000, c.finish * 1000, d ~= nil, "Cast-" .. c.spell, false, c.spell
end

-- A spell's name: a recipe's from the fixture, else one the scenario names (G.spells).
G.spells = {}
C_Spell = { GetSpellName = function(id) local d = DATA.recipes[id] return d and d.name or G.spells[id] end,
	GetSpellInfo = function(id) local spell = spellById(id) return spell and { name = spell.name, iconID = spell.icon, spellID = id } end }

-- The game's own profession window, which the addon puts out of sight while its own shows.
G.host = nil
function G.openProfession(p)
	G.open = p
	if not G.host then
		G.host = W.CreateFrame("Frame", "ProfessionsFrame", UIParent)
		G.host:SetSize(942, 658)
		G.host:SetPoint("TOPLEFT", 16, -116)
		-- Its face, drawn only when the game's window shows: a flat stand-in and its profession's name.
		local face = G.host:CreateTexture(nil, "BACKGROUND")
		face:SetAllPoints()
		face:SetColorTexture(0.12, 0.1, 0.08, 0.95)
		G.host.title = G.host:CreateFontString(nil, "ARTWORK", "GameFontNormalLarge")
		G.host.title:SetPoint("CENTER")
	end
	G.host.title:SetText(p.name .. ": the game's own window (a stand-in)")
	G.host:Show()
	G.fire("TRADE_SKILL_SHOW")
	G.wait(3) -- the recipe read is throttled; the window opens on the next frame
end
function G.closeProfession()
	G.fire("TRADE_SKILL_CLOSE")
	if G.host then G.host:Hide() end
	G.open = nil
	G.wait(1)
end

-- The auction house: the scenario's bags, books and auctions, through retail's C_AuctionHouse --------------

-- The bags slot by slot (backpack, bag 0): { { id, count, enchant } }; G.bags (counts by item) is filled from them.
G.slots = {}
-- An item's live book: G.books[id] = { { unit, qty, own } }, cheapest first; a search answers with it.
G.books = {}
-- The character's auctions: { { id, qty, unit } }.
G.owned = {}
-- A full scan's listings, as GetReplicateItemInfo gives them: { { id, count, buyout } }, repeated up to G.replicateN.
G.replicate, G.replicateN = {}, 0

function G.setSlots(slots)
	G.slots = slots
	G.bags = {}
	for _, s in ipairs(slots) do
		G.bags[s[1]] = (G.bags[s[1]] or 0) + s[2]
	end
end

-- Gear is an item; the rest is a commodity, one book an item.
local function commodity(id)
	local i = item(id)
	return not (i and (i.class == 2 or i.class == 4))
end
G.commodity = commodity

local function link(id, enchant)
	local i = item(id)
	return string.format("|cffffffff|Hitem:%d:%s::::::::40|h[%s]|h|r", id, enchant or "", i and i.name or ("item " .. id))
end

C_Container.GetContainerNumSlots = function(bag) return bag == 0 and #G.slots or 0 end
C_Container.GetContainerItemInfo = function(bag, slot)
	local s = bag == 0 and G.slots[slot]
	if not s then return nil end
	local i = item(s[1])
	return { itemID = s[1], stackCount = s[2], hyperlink = link(s[1], s[3]), iconFileID = i and (ICONS .. i.icon), quality = i and i.quality or 1, isBound = false }
end
C_Container.GetContainerItemID = function(bag, slot) local s = bag == 0 and G.slots[slot] return s and s[1] end
C_Container.GetContainerItemLink = function(bag, slot) local s = bag == 0 and G.slots[slot] return s and link(s[1]) end
ItemLocation = { CreateFromBagAndSlot = function(_, bag, slot)
	return { bag = bag, slot = slot, GetBagAndSlot = function(self) return self.bag, self.slot end, IsBagAndSlot = function() return true end }
end }
C_Item.DoesItemExist = function(loc) return loc and loc.bag == 0 and G.slots[loc.slot] ~= nil end
C_Item.GetItemID = function(loc) local s = loc and G.slots[loc.slot] return s and s[1] end
C_Item.GetItemClassInfo = function(class)
	return ({ [0] = "Consumable", [1] = "Container", [2] = "Weapon", [4] = "Armor", [5] = "Reagent", [7] = "Trade Goods", [9] = "Recipe", [12] = "Quest", [15] = "Miscellaneous" })[class]
end

local function key(id) return { itemID = id, itemLevel = 0, itemSuffix = 0, battlePetSpeciesID = 0 } end
local function slotItem(loc) local s = loc and G.slots[loc.slot] return s and s[1] end
local function answer(itemKey)
	C_Timer.After(0.2, function()
		if commodity(itemKey.itemID) then
			W.fire("COMMODITY_SEARCH_RESULTS_UPDATED", itemKey.itemID)
		else
			W.fire("ITEM_SEARCH_RESULTS_UPDATED", itemKey)
		end
	end)
end
local function deposit(id, duration, quantity)
	local i = item(id)
	return math.max(100, math.floor((i and i.sell or 100) * 0.15) * (quantity or 1)) * (duration or 2)
end

C_AuctionHouse = {
	IsSellItemValid = function(loc) return slotItem(loc) ~= nil end,
	GetItemCommodityStatus = function(loc) return commodity(slotItem(loc)) and 2 or 1 end,
	GetItemKeyFromItem = function(loc) local id = slotItem(loc) return id and key(id) end,
	MakeItemKey = function(id) return key(id) end,
	GetItemKeyInfo = function(itemKey)
		local i = item(itemKey.itemID)
		return i and { itemID = itemKey.itemID, itemName = i.name, quality = i.quality, isCommodity = commodity(itemKey.itemID), iconFileID = ICONS .. i.icon }
	end,
	SendSearchQuery = function(itemKey) answer(itemKey) end,
	GetNumCommoditySearchResults = function(id) return #(G.books[id] or {}) end,
	GetCommoditySearchResultInfo = function(id, i)
		local l = (G.books[id] or {})[i]
		return l and { itemID = id, unitPrice = l[1], quantity = l[2], numOwnerItems = l[3] or 0, auctionID = id * 100 + i }
	end,
	GetNumItemSearchResults = function(itemKey) return #(G.books[itemKey.itemID] or {}) end,
	GetItemSearchResultInfo = function(itemKey, i)
		local l = (G.books[itemKey.itemID] or {})[i]
		return l and { itemKey = itemKey, buyoutAmount = l[1], quantity = l[2], containsOwnerItem = (l[3] or 0) > 0, auctionID = itemKey.itemID * 100 + i }
	end,
	CalculateCommodityDeposit = function(id, duration, quantity) return deposit(id, duration, quantity) end,
	CalculateItemDeposit = function(loc, duration, quantity) return deposit(slotItem(loc), duration, quantity) end,
	QueryOwnedAuctions = function() C_Timer.After(0.1, function() W.fire("OWNED_AUCTIONS_UPDATED") end) end,
	GetNumOwnedAuctions = function() return #G.owned end,
	GetOwnedAuctionInfo = function(i)
		local a = G.owned[i]
		return a and { auctionID = 9000 + i, itemKey = key(a[1]), status = 0, quantity = a[2], buyoutAmount = a[3] * (commodity(a[1]) and 1 or 1), timeLeftSeconds = 36000 }
	end,
	ReplicateItems = function() end,
	GetNumReplicateItems = function() return G.replicateN end,
	GetReplicateItemInfo = function(index)
		local r = G.replicate[index % math.max(1, #G.replicate) + 1]
		if not r then return nil end
		local i = item(r[1])
		return i and i.name, ICONS .. (i and i.icon or ""), r[2], i and i.quality or 1, true, 1, 0, 0, 0, r[3], 0, false, nil, "Someone", nil, 0, r[1], true
	end,
	GetReplicateItemLink = function(index) local r = G.replicate[index % math.max(1, #G.replicate) + 1] return r and link(r[1]) end,
	GetReplicateItemTimeLeft = function() return 2 end,
	CloseAuctionHouse = function() end,
}

-- The game's own auction house window, which the addon puts out of sight while its own shows.
function G.openAuctionHouse()
	if not AuctionHouseFrame then
		AuctionHouseFrame = W.CreateFrame("Frame", "AuctionHouseFrame", UIParent)
		AuctionHouseFrame:SetSize(800, 538)
		AuctionHouseFrame:SetPoint("TOPLEFT", 16, -116)
	end
	AuctionHouseFrame:Show()
	G.fire("AUCTION_HOUSE_SHOW")
	G.wait(3)
end

-- Loading the addon -----------------------------------------------------------------------------------

local function tocFiles(addon)
	local out = {}
	for line in io.lines(REPO_DIR .. "/" .. addon .. "/" .. addon .. "_Forever.toc") do
		if line:match("%.lua%s*$") then out[#out + 1] = (line:match("^%s*(.-)%s*$"):gsub("\\", "/")) end
	end
	return out
end

local loaded = {}
local function loadAddon(addon, ns)
	ns = ns or {}
	for _, f in ipairs(tocFiles(addon)) do
		local chunk = assert(loadfile(REPO_DIR .. "/" .. addon .. "/" .. f))
		chunk(addon, ns)
	end
	loaded[addon] = true
	return ns
end
function LoadAddOn(addon)
	if loaded[addon] then return true end
	if addon ~= "GoldForever_Professions" and addon ~= "GoldForever_Auctions" and addon ~= "GoldForever_AuctionHouse" then return false, "MISSING" end
	loadAddon(addon)
	G.fire("ADDON_LOADED", addon)
	return true
end
C_AddOns = { LoadAddOn = LoadAddOn, IsAddOnLoaded = function(a) return loaded[a] == true end,
	GetAddOnMetadata = function(_, field) if field == "Version" then return "preview" end end,
	GetAddOnEnableState = function() return 2 end, DoesAddOnExist = function(a) return a:find("^GoldForever") ~= nil end }
function IsAddOnLoaded(a) return loaded[a] == true end
function GetAddOnMetadata(_, field) if field == "Version" then return "preview" end end

-- The core loaded and logged in, as the client does it at login: its namespace.
function G.login()
	local ns = loadAddon("GoldForever")
	G.ns = ns
	G.fire("ADDON_LOADED", "GoldForever")
	G.fire("PLAYER_LOGIN")
	-- A returning player's save: the first-run card was done long ago.
	ns.settings("firstRun").done = true
	G.fire("PLAYER_ENTERING_WORLD", true, false)
	G.wait(10)
	return ns
end

-- What a returning player's save and the companion's data file hold: the fixture's prices, as the
-- companion writes them for this character's markets, and the vendor prices of what vendors sell.
function G.seed(ns)
	local me = ns.me()
	local client = ns.db().client
	local markets = ns.Prices.markets(ns.market(string.lower(me.faction or "?")), client.interface, client.portal)
	local figures = {}
	for id, p in pairs(DATA.prices) do
		figures[id] = { p.market, p.minBuyout, p.players, NOW - 3600, units = math.floor(p.soldPerDay + 0.5) }
	end
	GoldForever_Prices = { v = ns.DataFormat.VERSION, at = NOW - 3600, markets = {} }
	for _, key in ipairs(markets) do
		GoldForever_Prices.markets[key] = figures
	end
	local vendor = ns.db().catalogue.vendor
	for id, i in pairs(DATA.items) do
		if i.buy and i.class == 7 and (i.name:find("Vial") or i.name:find("Thread") or i.name:find("Dye")) then
			vendor[id] = string.format("%d,0,%d,1", i.buy, NOW - 86400)
		end
	end
end

-- The site's candles as the companion will write them (gold-forever#444, not produced yet): GoldForeverData
-- .candles[market][item] = { from, d = { { o, h, l, c, listed, sold } or false, ... } }, the last 14 UTC days up
-- to today, for `ids`, around each item's fixture market value; made up, a steady wobble with a dip in the
-- middle, and one day (five days ago) missing.
function G.siteCandles(ns, ids)
	local client = ns.db().client
	local markets = ns.Prices.markets(ns.market(string.lower(ns.me().faction or "?")), client.interface, client.portal)
	local today = NOW - NOW % 86400
	local per = {}
	for _, id in ipairs(ids) do
		local m = DATA.prices[id].market
		local d, close = {}, math.floor(m * 1.04)
		for i = 1, 14 do
			local open = close
			local swing = math.sin(i * 1.7) * 0.06 - (i >= 6 and i <= 8 and 0.05 or 0) + (i >= 11 and 0.03 or 0)
			close = math.floor(m * (1 + swing))
			local high = math.floor(math.max(open, close) * (1.02 + (i % 3) * 0.01))
			local low = math.floor(math.min(open, close) * (0.97 - (i % 2) * 0.015))
			local listed = 80 + (i * 37) % 60
			d[i] = i == 9 and false or { open, high, low, close, listed, math.floor(listed * (0.3 + (i % 4) * 0.08)) }
		end
		per[id] = { from = today - 13 * 86400, d = d }
	end
	GoldForeverData = { candles = {} }
	for _, key in ipairs(markets) do
		GoldForeverData.candles[key] = per
	end
end

-- A slash command typed in the chat box, as the client hands it to the addon's handler.
function G.slash(text)
	local command, rest = text:match("^(%S+)%s*(.*)$")
	for key, fn in pairs(SlashCmdList) do
		for i = 1, 9 do
			local name = rawget(_G, "SLASH_" .. key .. i)
			if not name then break end
			if name:lower() == command:lower() then
				fn(rest)
				G.wait(1)
				return true
			end
		end
	end
	error("no slash command " .. command)
end

-- A global the client has and this lacks: nil, as on a client without it, and noted.
setmetatable(_G, { __index = function(_, k)
	if type(k) == "string" and k:match("^[%u_]") then G.missing[k] = (G.missing[k] or 0) + 1 end
	return nil
end })

return G
