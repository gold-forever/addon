-- Smoke test: loads the addon with a stubbed game API and plays a short session.
local dir = arg[1]
-- GF_SMOKE_LOCALE=frFR (or deDE, esES, esMX, ptBR, koKR, zhCN, zhTW, itIT, ruRU) plays the session on that language's client. The
-- session's checks of what the addon says are worded in English: on another language a check that fails is
-- counted (WORDING), not raised, and the run fails on an error the addon recorded or on one thrown. The
-- save it writes is English's (run.js).
local LOCALE = os.getenv("GF_SMOKE_LOCALE") or "enUS"
local wording = {}
if LOCALE ~= "enUS" then
  function assert(ok, ...)
    if not ok then wording[#wording + 1] = tostring((...)) end
    return ok, ...
  end
  -- A check that finds a line or a widget by its English text finds nothing: what it reads off that
  -- nothing is nothing, in this file alone, so the addon's own errors still raise.
  local here = debug.getinfo(1, "S").source
  local function mine() return debug.getinfo(3, "S").source == here end
  debug.setmetatable(nil, {
    __index = function()
      if not mine() then error("attempt to index a nil value", 2) end
      return function() return nil end
    end,
    __concat = function(a, b)
      if not mine() then error("attempt to concatenate a nil value", 2) end
      return (a == nil and "nil" or a) .. (b == nil and "nil" or b)
    end,
  })
  -- A lookup helper that ends without a return gives no value at all: in this file, that reads as nil.
  local tostringOf = tostring
  function tostring(...)
    if select("#", ...) == 0 and debug.getinfo(2, "S").source == here then return "nil" end
    return tostringOf(...)
  end
end
local now, money, clock = 1792517410, 79098, 100
local timers = {}
local frames = {}
-- Whether a key press or a click is being handled, as the client tracks its hardware event.
local keyPress = false
local function after_press(was, ...) keyPress = was return ... end
local function during(state, fn, ...) local was = keyPress keyPress = state return after_press(was, fn(...)) end
-- `fn`, run as a key press or a click would run it.
local function pressing(fn) return function(...) return during(true, fn, ...) end end
-- `fn` run now as a key press: Blizzard's own window, or a key the stand-in has no frame for.
function pressKey(fn, ...) return during(true, fn, ...) end
function GetServerTime() return now end
function GetTime() return clock end
-- The client's profiling timer (milliseconds), which work spread over frames budgets against.
function debugprofilestop() return os.clock() * 1000 end
function date(f, t) return os.date(f, t) end
function print(...) io.write("[chat] ", table.concat({...}, " "), "\n") end
-- As the client's: the hook runs after the original with the same arguments, and every value the
-- original returns is passed on (a hooked C_Item.GetItemInfo still gives its sell price, the 11th).
local function after(hook, args, ...) hook(unpack(args, 1, args.n)); return ... end
-- /reload: the addon hooks it to tell a reload from a logout.
function ReloadUI() end
function hooksecurefunc(a, b, c)
  if type(a) == "string" then local orig = _G[a]; _G[a] = function(...) return after(b, { n = select("#", ...), ... }, orig(...)) end
  else local orig = a[b]; a[b] = function(...) return after(c, { n = select("#", ...), ... }, orig(...)) end end
end
-- The send frame Mail.lua reads as SendMail runs: gold only.
sendMoney = 0
function SendMail() end
function GetSendMailItemLink() end
function GetSendMailItem() end
function GetSendMailMoney() return sendMoney end
function GetSendMailCOD() return 0 end
-- Taking a mail's gold, which Mail.lua hooks to tag the rise with the mail's kind.
function TakeInboxMoney() end
-- The client's modified-click handler, which the addon hooks (alt-click chooses in Sell, shift-click adds
-- to a shopping list).
function HandleModifiedItemClick() end
ChatFrameUtil = { InsertLink = function() return false end }
function TakeTaxiNode(slot) end
-- Shift, which the tooltip lines on Shift wait for (Tooltips.lua): held, so the checks below read every line;
-- the tooltip modes' check lets it go.
shiftDown = true
function IsShiftKeyDown() return shiftDown end
-- The number a page's redraw sets on a quantity slider (the fake slider keeps none).
function drawnQuantity(slider, page)
  local seen
  local set = slider.Set
  slider.Set = function(self, v) seen = v return set(self, v) end
  page:Refresh()
  slider.Set = set
  return seen
end
tooltipHooks = {}
itemTooltipHooks, unitTooltipHooks = {}, {}
TooltipDataProcessor = { AllTypes = "ALL", AddTooltipPostCall = function(kind, fn)
  if kind == "ALL" then tooltipHooks[#tooltipHooks + 1] = fn elseif kind == 2 then unitTooltipHooks[#unitTooltipHooks + 1] = fn else itemTooltipHooks[#itemTooltipHooks + 1] = fn end end }
function GetStatisticsCategoryList() return { 130 } end
function GetCategoryList() return { 92 } end
function GetCategoryInfo(c) return c == 130 and "Character" or "General, misc" end
function GetCategoryNumAchievements(c) return 2 end
function GetAchievementInfo(c, i) local id = c * 100 + i; return id, c == 130 and ("Total gold acquired" .. i) or "Level 10", 10, i == 1, 10, 20, 26, "Reach level 10;\nnow", 0, 236, "", false end
function GetStatistic(id) return id == 13001 and "1|TInterface\\MoneyFrame\\UI-GoldIcon:0:0:2:0|t 5" or "--" end
function GetTotalAchievementPoints() return 10 end
C_MajorFactions = { GetMajorFactionData = function() return { renownLevel = 16, maxLevel = 90, renownReputationEarned = 300, renownLevelThreshold = 1000 } end,
  GetRenownLevels = function() return { { level = 15 }, { level = 25 } } end,
  GetRenownRewardsForLevel = function(_, l) if l == 15 then return { { itemID = 276236, toastDescription = "Replica Ironforge Air Rifle", description = "Join a shootout, with your rifle;|nVisit Wiley." } } end return {} end }
C_Traits = { GetConfigIDByTreeID = function(t) return (t == 1187 or t == 1190) and 597063 or nil end, GetTreeNodes = function(t) if t == 1190 then return { 201 } end return { 101, 102, 103 } end, GetConfigInfo = function() return { treeIDs = { 1187 } } end,
  GetNodeInfo = function(_, n) if n == 103 then return { ID = 0 } end if n == 201 then return { ID = 201, activeRank = 5, maxRanks = 5, activeEntry = { entryID = 2010, rank = 5 } } end return { ID = n, activeRank = 0, ranksPurchased = n == 101 and 5 or 0, maxRanks = 5, activeEntry = { entryID = n * 10 } } end,
  GetEntryInfo = function(_, e) return { definitionID = e + 1 } end,
  GetDefinitionInfo = function(d) return { spellID = d * 2, overrideName = d == 1011 and "Bountiful Harvest" or nil } end,
  GetTreeCurrencyInfo = function() return { { traitCurrencyID = 4225, quantity = 0, spent = 16, maxQuantity = 16 } } end,
  GetMaxAvailableTraitCurrency = function() return 81 end }
C_Spell = { GetSpellName = function(id) return "Spell " .. id end, GetSpellDescription = function(id) return "Gather, more.\nFaster." end }
C_FakePerks = { GetPerkRanks = function(tree) return { { id = "bountiful-harvest", rank = 5 }, { id = "working-overtime", rank = 3 } } end, Spend = function() end }
C_Background = { GetThing = function() return 1 end }
function ToggleLegacySystemUI() C_Background.GetThing() C_FakePerks.GetPerkRanks(7) C_FakePerks.Spend() end
C_GameRules = { GetActiveGameMode = function() return 4 end, GetForeverExperiencePreset = function() return 2 end, IsHardcoreActive = function() return false end, IsGameRuleActive = function(id) return id == 1 end, GetGameRuleAsFloat = function() return 1.5 end }
function GetTaxiMapID() return 1415 end
C_TaxiMap = { GetAllTaxiNodes = function() return { { nodeID = 2, name = "Stormwind, Elwynn", slotIndex = 1, state = 0 }, { nodeID = 4, name = "Lakeshire, Redridge", slotIndex = 2, state = 1 } } end }
function TaxiNodeGetType(i) return i == 1 and "CURRENT" or "REACHABLE" end
function NumTaxiNodes() return 2 end
function TaxiNodeName(i) return "n" .. i end
function TaxiNodeCost(i) return 50 end
tailoring = 75
-- Any widget method not stubbed here is a no-op returning another such widget.
-- Sizes come back as numbers and text as strings, so the UI kit's layout arithmetic runs.
local NUMBERS = { GetWidth = 400, GetHeight = 300, GetStringWidth = 60, GetVerticalScroll = 0, GetEffectiveScale = 1, GetScale = 1, GetFrameLevel = 1 }
-- The widget methods the client documents (tests/widget_methods.lua, generated from Blizzard's API docs),
-- for the client this run plays; a method the client lacks fails the run, as it would fail in game.
local METHODS = assert(loadfile((dir or "GoldForever") .. "/../tests/widget_methods.lua"))()
local FLAVOUR = (tonumber(os.getenv("GF_SMOKE_INTERFACE") or "") or 16001) >= 110000 and "retail" or "forever"
-- Events Forever's client does not know: its /gf check listed them as unknown (gf#404).
local FOREVER_LACKS = { LEARNED_SPELL_IN_TAB = true }
-- Methods Blizzard's own frames, templates and mixins add (not in the widget docs), which the addon calls,
-- and child frames it reads by key.
local MIXIN = { AddLine = true, SetOwner = true, SelectBrowseResult = true, GetRecipeInfo = true, GetBagAndSlot = true, AddDoubleLine = true,
  SetBackdrop = true, SetBackdropColor = true, SetBackdropBorderColor = true }
local CHILDREN = { CraftingPage = true, SchematicForm = true }
-- What a widget was given by SetText, SetHeight and SetWidth (or SetSize), kept beside it: the addon keeps
-- child frames under keys such as `text` itself.
local texts, heights, widths = setmetatable({}, { __mode = "k" }), setmetatable({}, { __mode = "k" }), setmetatable({}, { __mode = "k" })
-- The width `w` was last given, or nil.
function width(w) return widths[w] end
-- And its anchors since the last ClearAllPoints, each as SetPoint was called.
local points = setmetatable({}, { __mode = "k" })
-- The anchor of `w` on `point` ({ point, ... } as given to SetPoint), or nil.
function anchor(w, point)
  for _, a in ipairs(points[w] or {}) do
    if a[1] == point then return a end
  end
end
-- The colour a font string was last given by SetTextColor, as { r, g, b }, or nil.
local colours = setmetatable({}, { __mode = "k" })
function colour(w) return colours[w] end
-- Every font string made, to find a line by its text.
fontStrings = setmetatable({}, { __mode = "k" })
-- The text of a font string that begins with `start`, or nil.
function shown(start)
  for fs in pairs(fontStrings) do
    if type(fs.text) == "string" and fs.text:sub(1, #start) == start then return fs.text end
  end
end
-- Every widget made, so SetPoint can refuse an anchor that is no frame, as the client does.
local widgets = setmetatable({}, { __mode = "k" })
-- Every font file text was drawn in.
local fontsUsed = {}
local function widget(t)
  t = t or {}
  widgets[t] = true
  return setmetatable(t, { __index = function(_, k)
    if NUMBERS[k] then return function() return NUMBERS[k] end end
    if k == "GetText" then return function(self) return texts[self] or "" end end
    if k == "SetText" and METHODS[FLAVOUR][k] then
      return function(self, text) texts[self] = type(text) == "number" and tostring(text) or text end
    end
    if k == "SetHeight" and METHODS[FLAVOUR][k] then return function(self, h) heights[self] = h end end
    if k == "SetWidth" and METHODS[FLAVOUR][k] then return function(self, w) widths[self] = w end end
    if k == "SetSize" and METHODS[FLAVOUR][k] then return function(self, w, h) widths[self], heights[self] = w, h end end
    if k == "SetPoint" and METHODS[FLAVOUR][k] then
      return function(self, ...)
        local relative = select(2, ...)
        if type(relative) == "table" and not widgets[relative] then
          error("SetPoint(): Wrong object type for function", 2)
        end
        points[self] = points[self] or {}
        table.insert(points[self], { ... })
      end
    end
    if k == "ClearAllPoints" and METHODS[FLAVOUR][k] then return function(self) points[self] = nil end end
    if k == "GetNumPoints" and METHODS[FLAVOUR][k] then return function(self) return #(points[self] or {}) end end
    if k == "GetPoint" and METHODS[FLAVOUR][k] then
      return function(self, i) local p = (points[self] or {})[i or 1] if p then return p[1], p[2], p[3], p[4], p[5] end end
    end
    if k == "SetTextColor" and METHODS[FLAVOUR][k] then return function(self, r, g, b) colours[self] = { r, g, b } end end
    if k == "SetFont" and METHODS[FLAVOUR][k] then return function(_, file) fontsUsed[file] = true end end
    -- Only methods (capitalised, as the client's are); a missing field is nil, as on a real frame.
    if type(k) ~= "string" or not k:match("^%u") then return nil end
    if CHILDREN[k] then return widget() end
    -- Anything else the client does not have is nil, as on a real frame: calling it fails as in game.
    if not METHODS[FLAVOUR][k] and not MIXIN[k] then return nil end
    return function() return widget() end
  end })
end
-- The stand-in refuses what the client lacks: a misspelt method is nil, a documented one works.
assert(widget().SetPointt == nil and type(widget().SetPoint) == "function", "the stand-in knows the client's methods")
do
  local w = widget()
  w:SetText("Linen")
  assert(w:GetText() == "Linen" and widget():GetText() == "", "GetText gives back what SetText was given")
end
function GetPhysicalScreenSize() return 2560, 1440 end
UISpecialFrames = {}
BackdropTemplateMixin = {}
function CreateColor(r, g, b, a) return { r = r, g = g, b = b, a = a } end
-- Frames as the client's: shown when made, visible when their parents are, and OnShow/OnHide (with
-- hooks) run on a frame and its shown children when what is visible changes.
-- The scripts a key press or a click runs.
local PRESS_SCRIPTS = { OnClick = true, OnDoubleClick = true, OnMouseDown = true, OnMouseUp = true, OnKeyDown = true, OnKeyUp = true, OnEnterPressed = true }
local function visible(f)
  while f do
    if f.shown == false then return false end
    f = f.parent
  end
  return true
end
local function run(f, script)
  local fn = f.scripts[script]
  if fn then fn(f) end
  for _, c in ipairs(f.children) do
    if c.shown then run(c, script) end
  end
end
local stratas, toplevels = setmetatable({}, { __mode = "k" }), setmetatable({}, { __mode = "k" })
local raises = setmetatable({ n = 0 }, { __mode = "k" })
-- Whether `a` is drawn over `b`: in a higher strata, or in the same one and raised after it.
local STRATA_ORDER = { BACKGROUND = 1, LOW = 2, MEDIUM = 3, HIGH = 4, DIALOG = 5, FULLSCREEN = 6, FULLSCREEN_DIALOG = 7, TOOLTIP = 8 }
function above(a, b)
  local sa, sb = STRATA_ORDER[a:GetFrameStrata()], STRATA_ORDER[b:GetFrameStrata()]
  if sa ~= sb then return sa > sb end
  return (raises[a] or 0) > (raises[b] or 0)
end
-- A left mouse-down on `target`, as the client handles it: its toplevel ancestor raised, then
-- GLOBAL_MOUSE_DOWN with `target` under the mouse.
function mouseDown(target)
  local top = target
  while top and not toplevels[top] do top = top.parent end
  if top then top:Raise() end
  local foci = GetMouseFoci
  GetMouseFoci = function() return { target } end
  fire("GLOBAL_MOUSE_DOWN", "LeftButton")
  GetMouseFoci = foci
end
function CreateFrame(kind, name, parent) local f = widget({ events = {}, shown = true, scripts = {}, children = {}, name = name })
  -- Retail's tooltip names the spell a trainer's service teaches (SERVICE_SPELLS); Forever's is not probed yet.
  if kind == "GameTooltip" and FLAVOUR == "retail" then
    function f:SetOwner() self.service = nil end
    function f:SetTrainerService(i) self.service = i end
    function f:GetSpell() local id = self.service and SERVICE_SPELLS[self.service] if id then return "Spell " .. id, id end end
  end
  -- Every client's tooltip shows a merchant's ware, its lines in the fontstrings named <name>TextLeft<n>.
  if kind == "GameTooltip" then
    local setOwner = f.SetOwner
    function f:SetOwner(...) self.lines = {} if setOwner then setOwner(self, ...) end end
    function f:ClearLines() self.lines = {} end
    function f:SetMerchantItem(i)
      self.lines = MERCHANT_TOOLTIPS[i] or {}
      for n = 1, #self.lines do local text = self.lines[n]; _G[name .. "TextLeft" .. n] = { GetText = function() return text end } end
    end
    function f:NumLines() return #(self.lines or {}) end
  end
  if type(parent) == "table" and parent.children then f.parent = parent; table.insert(parent.children, f) end
  function f:RegisterEvent(e) if e == "COMBAT_LOG_EVENT_UNFILTERED" then error("ADDON_ACTION_FORBIDDEN: " .. e) end if e:find("^UNKNOWN") or (FLAVOUR == "forever" and FOREVER_LACKS[e]) then error("unknown event") end self.events[e] = true end
  -- One unit's event only: the client passes the unit first, and calls the frame for no other.
  function f:RegisterUnitEvent(e, ...) self:RegisterEvent(e) self.units = self.units or {} self.units[e] = {} for _, u in ipairs({...}) do self.units[e][u] = true end end
  function f:SetScript(name, fn) if name == "OnEvent" then self.handler = fn else self.scripts[name] = fn and PRESS_SCRIPTS[name] and pressing(fn) or fn end end
  function f:GetScript(name) return self.scripts[name] end
  function f:HookScript(name, fn) local old = self.scripts[name]; local both = function(...) if old then old(...) end fn(...) end; self.scripts[name] = PRESS_SCRIPTS[name] and pressing(both) or both end
  function f:Show() if self.shown then return end local was = visible(self) self.shown = true if not was and visible(self) then run(self, "OnShow") end end
  function f:Hide() if not self.shown then return end local was = visible(self) self.shown = false if was then run(self, "OnHide") end end
  function f:SetShown(on) if on then self:Show() else self:Hide() end end
  function f:IsShown() return self.shown end
  function f:GetParent() return self.parent end
  function f:IsVisible() return visible(self) end
  -- Layering as the client keeps it: a strata (MEDIUM unless set), toplevel or not, and the order of raises.
  function f:SetFrameStrata(s) stratas[self] = s end
  function f:GetFrameStrata() return stratas[self] or "MEDIUM" end
  function f:SetToplevel(on) toplevels[self] = on and true or nil end
  function f:IsToplevel() return toplevels[self] == true end
  function f:Raise() raises.n = raises.n + 1; raises[self] = raises.n end
  function f:CreateFontString() local fs = widget({}); fontStrings[fs] = true; function fs:SetText(t) self.text = t; texts[self] = t; appraiserText = t end; function fs:GetStringHeight() return 80 end; return fs end
  frames[#frames+1] = f; return f end
UIParent = widget()
Minimap = widget()
function GetCursorPosition() return 0, 0 end
function strsplit(sep, s) local out = {} for part in (s .. sep):gmatch("([^" .. sep .. "]*)" .. sep) do out[#out + 1] = part end return unpack(out) end
GameTooltip = widget({ lines = {}, shades = {}, doubles = {} }); function GameTooltip:AddLine(t, r) table.insert(self.lines, t); self.shades[t] = r end
-- A double line, label on the left and value on the right, kept as "label → value".
function GameTooltip:AddDoubleLine(l, r, lr) local t = l .. " → " .. r; table.insert(self.lines, t); self.shades[t] = lr; self.doubles[t] = true end
-- Tickers run only when the session says so (tick), each its own handle.
C_Timer = { After = function(s, fn) timers[#timers+1] = { at = clock + s, fn = fn, n = #timers } end,
  NewTicker = function(s, fn) local t = { every = s, fn = fn, Cancel = function(self) self.cancelled = true end }; liveTickers[#liveTickers + 1] = t; return t end }
liveTickers = {}
-- Tickers of `every` seconds still running.
function running(every) local n = 0 for _, t in ipairs(liveTickers) do if t.every == every and not t.cancelled then n = n + 1 end end return n end
-- One beat of every ticker of `every` seconds still running; there must be one.
function tick(every)
  local beat = {}
  for _, t in ipairs(liveTickers) do if t.every == every and not t.cancelled then beat[#beat + 1] = t end end
  assert(#beat > 0, "no ticker of " .. every .. " s is running")
  for _, t in ipairs(beat) do if not t.cancelled then t.fn(t) end end
end
-- The timers due by `upto`; a chain that never ends (more than 5,000 in one go) fails the run.
local function runTimers(upto) local i = 0 while #timers > 0 do table.sort(timers, function(a, b) if a.at ~= b.at then return a.at < b.at end return a.n < b.n end); if timers[1].at > (upto or clock + 2) then break end assert(i < 5000, "more than 5,000 timers in one go"); local t = table.remove(timers, 1); if t.at > clock then clock = t.at end t.fn(); i = i + 1 end end
do
  local due = runTimers
  runTimers = function(upto) return during(false, due, upto) end
end
local function hears(f, e, unit) return f.events[e] and not (f.units and f.units[e] and not f.units[e][unit]) end
local function deliver(e, ...) for _, f in ipairs(frames) do if hears(f, e, ...) then f.handler(f, e, ...) end end end
function fire(e, ...) during(false, deliver, e, ...) runTimers() end
-- An event without running the timers due, for orderings within a second.
function fireNow(e, ...) during(false, deliver, e, ...) end
function wait(s) runTimers(clock + s) clock = clock + s end
-- What a list's row stands for: a Sell row's item key, an own auction, a shopping list's item.
local function ident(r) return r and (r.key or r.auctionID or r.itemId) end
-- A UI.Table paged on to its second page of one row, act(line) run on that page's row: the table is
-- still on that page, showing that row (addon#76).
function keepsPlace(tbl, what, act)
  local size = tbl.size
  tbl.size = 1
  tbl:Refresh()
  tbl.scripts.OnMouseWheel(tbl, -1)
  assert(tbl.page == 2, what .. " pages on: page " .. tostring(tbl.page))
  local line = tbl.lines[1]
  local row = line.row
  act(line)
  assert(tbl.page == 2, what .. " keeps its page: page " .. tostring(tbl.page))
  assert(ident(tbl.lines[1].row) == ident(row), what .. " still shows the row")
  tbl.size = size
  tbl:Refresh()
end
-- GF_SMOKE_INTERFACE=120105 plays the same session on a retail client.
local INTERFACE = tonumber(os.getenv("GF_SMOKE_INTERFACE") or "") or 16001
function GetBuildInfo() return "1.60.1", "70450", "", INTERFACE end
function GetNormalizedRealmName() return "ClassicBetaPvE2" end
C_AutoComplete = { GetAutoCompleteRealms = function() return { "ClassicBetaPvE2", "AnotherRealm" } end }
function GetLocale() return LOCALE end
-- The client's own font, in its alphabet: the Korean and Chinese clients' have Hangul and Han.
STANDARD_TEXT_FONT = ({ koKR = "Fonts\\2002.TTF", zhCN = "Fonts\\ARKai_T.ttf", zhTW = "Fonts\\blei00d.TTF", ruRU = "Fonts\\FRIZQT___CYR.TTF" })[LOCALE] or "Fonts\\FRIZQT__.TTF"
-- The client's message formats the addon reads, in English (clienttext.lua).
dofile((dir or "GoldForever") .. "/../tests/clienttext.lua")
function GetCurrentRegionName() return "" end
function GetCurrentRegion() return 3 end
function GetCVar() return "test" end
-- GF_SMOKE_FACTION=Horde plays the session as a Horde character (an Orc) instead of an Alliance Human.
SIDE = os.getenv("GF_SMOKE_FACTION") == "Horde" and "Horde" or "Alliance"
local side, otherSide = string.lower(SIDE), SIDE == "Horde" and "alliance" or "horde"
function UnitRace() if SIDE == "Horde" then return "Orc", "Orc" end return "Human", "Human" end
function UnitClass() return "Priest", "PRIEST" end
function UnitName() return "Testchar", "Testguild" end
function UnitLevel(u) return u == "player" and 30 or (u == "npc" and 25 or 12) end
function GetRealmName() return "Classic Beta PvE 2" end
function GetGuildInfo() return "Vault", "Officer", 1 end
function IsInGuild() return true end
function GetMoney() return money end
function UnitExists(u) return u == "npc" or u == "target" end
function UnitIsPlayer(u) return false end
function UnitIsDead(u) return false end
function UnitClassification() return "normal" end
function UnitCreatureType() return "Humanoid" end
-- An item's tooltip: the one the save keeps where this script seeded it (the game's word for it, read again
-- each session, gf#392), else a stand-in.
C_TooltipInfo = { GetItemByID = function(id)
  local kept = GoldForeverDB and GoldForeverDB.catalogue and GoldForeverDB.catalogue.tooltips and GoldForeverDB.catalogue.tooltips[id]
  if kept then
    local lines = {}
    for text in string.gmatch(kept .. "\n", "([^\n]*)\n") do
      local left, right = string.match(text, "^([^\t]*)\t(.*)$")
      lines[#lines + 1] = { leftText = left or text, rightText = right }
    end
    return { lines = lines }
  end
  return { lines = { { leftText = "Item " .. id }, { leftText = "Binds when picked up" }, { leftText = "Two-Hand", rightText = "Staff" } } }
end }
C_CurrencyInfo = { GetCurrencyListSize = function() return 2 end, GetCurrencyListInfo = function(i) if i == 1 then return { isHeader = true, name = "Misc" } end return { name = "Favor, of the Forever", quantity = 12 } end,
  GetCurrencyListLink = function(i) return i == 2 and "|Hcurrency:3001|h[Favor]|h" or nil end }
C_Reputation = { GetNumFactions = function() return 2 end, GetFactionDataByIndex = function(i) if i == 1 then return { isHeader = true, factionID = 0, name = "Alliance" } end return { factionID = 72, name = "Stormwind", reaction = 5, currentStanding = 3200 } end }
function GetInventoryItemLink(_, slot) return slot == 16 and "|Hitem:249392::::::::30|h[Glimmering Staff]|h" or nil end
function GetNumTrainerServices() return 2 end
function GetTrainerServiceInfo(i) return ({ "Bolt of Linen Cloth", "Heavy Linen Gloves" })[i], "", ({ "used", "available" })[i] end
function GetTrainerServiceCost(i) return 50 * i end
function GetTrainerServiceSkillReq(i) return "Tailoring", 35 * i, true end
function GetTrainerServiceLevelReq() return 0 end
filters = { available = true, unavailable = false, used = false }
function GetTrainerServiceTypeFilter(f) return filters[f] end
function SetTrainerServiceTypeFilter(f, on) filters[f] = on end
function UnitGUID(u) if u == "npc" then return "Creature-0-4620-0-12-8661-000A" end return "Player-4620-006C0FC1" end
-- The merchant's reaction to the player, which for a reputation faction's vendor is the player's standing.
function UnitReaction(unit, other) if unit == "npc" and other == "player" then return 6 end end
-- A merchant's wares' tooltip lines, by index: the first needs Honored with a faction (gf#393).
MERCHANT_TOOLTIPS = { { "Water", "Requires Orgrimmar - Honored" } }
function UnitFactionGroup(u) if u == "npc" then return nil end return SIDE end
function GetMaxPlayerLevel() return 60 end
xpmax = 47400
function UnitXP() return xpcur or 2570 end function UnitXPMax() return xpmax end
function GetXPExhaustion() return nil end
function IsResting() return false end
function IsFlying() return false end
function UnitOnTaxi() return false end
function UnitIsDeadOrGhost() return false end
function GetZoneText() return "Elwynn Forest" end
function GetSubZoneText() return "" end
C_Map = { GetBestMapForUnit = function() return 1429 end,
  GetPlayerMapPosition = function() return { GetXY = function() return 0.4123, 0.6789 end } end,
  GetMapArtLayers = function(m) if m == 1411 or m == 1429 then return { { layerWidth = 1002, layerHeight = 668, tileWidth = 256, tileHeight = 256 } } end return {} end,
  GetMapArtLayerTextures = function(m) return { 768730, 768731, 768732, 768733 } end,
  GetMapRectOnMap = function(m, c) return 0.4, 0.6, 0.3, 0.5 end,
  GetMapInfo = function(m) return m == 1429 and { name = "Elwynn Forest", mapType = 3, parentMapID = 1415 } or { name = "Eastern Kingdoms", mapType = 2, parentMapID = 0 } end }
Enum = { TooltipDataType = { Item = 0, Unit = 2 }, GameRule = { XpRate = 1, NoTrade = 2 }, LootSlotType = { None = 0, Item = 1, Money = 2 }, BagIndex = { Backpack = 0, Bag_1 = 1, Bag_2 = 2, Bag_3 = 3, Bag_4 = 4, Bank = -1, BankBag_1 = 6 } }
-- Retail's interaction manager names its windows as well as the older events do.
if INTERFACE >= 110000 then Enum.PlayerInteractionType = { TradePartner = 1, Merchant = 5, TaxiNode = 6, Trainer = 7, MailInfo = 17, Auctioneer = 21 }; Enum.TradeskillRecipeType = { Item = 1, Salvage = 2, Enchant = 3, Recraft = 4, Gathering = 5 } end
SERVICE_SPELLS = {}
-- The spellbook: General, then the class. Forever has the older tab calls, retail C_SpellBook.
SPELLBOOK = { general = { 6603 }, class = { 2050, 585, 17 }, future = 591 }
if INTERFACE >= 110000 then
  Enum.SpellBookSpellBank = { Player = 0 }; Enum.SpellBookItemType = { Spell = 1, FutureSpell = 2 }
  C_SpellBook = { GetNumSpellBookSkillLines = function() return 2 end,
    GetSpellBookSkillLineInfo = function(i) if i == 1 then return { name = "General", itemIndexOffset = 0, numSpellBookItems = #SPELLBOOK.general } end
      return { name = "Holy", itemIndexOffset = #SPELLBOOK.general, numSpellBookItems = #SPELLBOOK.class + 1 } end,
    GetSpellBookItemInfo = function(slot) local g = #SPELLBOOK.general
      if slot <= g then return { itemType = 1, spellID = SPELLBOOK.general[slot] } end
      if SPELLBOOK.class[slot - g] then return { itemType = 1, spellID = SPELLBOOK.class[slot - g] } end
      return { itemType = 2, spellID = SPELLBOOK.future } end }
else
  function GetNumSpellTabs() return 2 end
  function GetSpellTabInfo(tab) if tab == 1 then return "General", 0, 0, #SPELLBOOK.general end return "Holy", 0, #SPELLBOOK.general, #SPELLBOOK.class + 1 end
  function GetSpellBookItemInfo(slot) local g = #SPELLBOOK.general
    if slot <= g then return "SPELL", SPELLBOOK.general[slot] end
    if SPELLBOOK.class[slot - g] then return "SPELL", SPELLBOOK.class[slot - g] end
    return "FUTURESPELL", SPELLBOOK.future end
end
bagFree = 10
C_Container = { GetContainerNumFreeSlots = function(bag) if bag == 0 then return bagFree, 0 end return 0, 0 end, GetContainerNumSlots = function(b) return b == 0 and (bagsFull and 3 or 2) or 0 end,
  GetContainerItemInfo = function(b, s)
    if b ~= 0 then return nil end
    if s == 1 then return { itemID = 2589, stackCount = 7, hyperlink = "|Hitem:2589::::::::30|h[Linen]|h" } end
    if s == 2 and bagsFull then return { itemID = 251962, stackCount = 1, hyperlink = "|Hitem:251962::::::::30|h[Violet Sash]|h" } end
    if s == 3 and bagsFull then return { itemID = 271206, stackCount = 1, isBound = true, hyperlink = "|Hitem:271206::::::::30|h[Skin]|h" } end
  end,
  GetContainerItemID = function() return 2589 end, PickupContainerItem = function() end }
-- The game's answer for an item: what the save's row says where the session wrote one (the addon reads each
-- item it sees again, gf#392, and a row this script seeds is the game's word for it), else a stand-in.
local function rowInfo(id)
  local row = GoldForeverDB and GoldForeverDB.catalogue and GoldForeverDB.catalogue.items[id]
  if not row then return nil end
  local c = {}
  for v in string.gmatch(row .. ",", "([^,]*),") do c[#c + 1] = v end
  local n = function(i) return tonumber(c[i]) end
  return (string.gsub(c[1], "\226\128\154", ",")), nil, n(2), n(3), n(10), "", "", n(6), c[11] or "", n(9), n(7), n(4), n(5), n(8)
end
C_Item = { GetItemInfo = function(id)
    if rowInfo(id) then return rowInfo(id) end
    return "Item, " .. id, nil, 1, 10, 1, "", "", 20, "", 132889, 13, 7, 5, 0, 10
  end,
  GetItemInfoInstant = function(id) return id, "Tradeskill", "Cloth", "", 132889, 7, 5 end,
  GetItemMaxStackSizeByID = function(id) return id == 2589 and 1000 or nil end }
C_TradeSkillUI = { GetAllRecipeIDs = function() return { 2963, 3915 } end, GetRecipeInfo = function(id) return { learned = id == 2963, name = "Bolt of Linen" } end,
  GetBaseProfessionInfo = function() return { professionID = 197, professionName = "Tailoring", skillLevel = 75, maxSkillLevel = 150 } end,
  GetRecipeSchematic = function() return { outputItemID = 2996, quantityMin = 1, quantityMax = 1, reagentSlotSchematics = { { reagentType = 1, quantityRequired = 2, reagents = { { itemID = 2589 } } } } } end }
-- Retail answers Linen's crafting-quality tier; Forever's client has no such call.
if FLAVOUR == "retail" then
  C_TradeSkillUI.GetItemReagentQualityByItemInfo = function(id) return id == 2589 and 2 or nil end
end
function GetProfessions() return 1, 2, nil, 4, nil end
function GetProfessionInfo(i) if i == 2 then return "Enchanting", 0, 101, 150, 0, 0, 333 end return i == 1 and "Tailoring" or "Fishing", 0, i == 1 and tailoring or 75, 150, 0, 0, i == 1 and 197 or 356 end
local slots = {
  { kind = 2, sources = { "Creature-0-4620-0-12-299-000A", 30, "Creature-0-4620-0-12-299-000B", 70 } },
  { kind = 1, link = "|Hitem:2589::::::::30|h[Linen Cloth]|h", qty = 2, sources = { "Creature-0-4620-0-12-299-000A", 2 } },
  { kind = 1, link = "|Hitem:10221::::::612::30|h[Gloves]|h", qty = 1, sources = { "Creature-0-4620-0-12-299-000B", 1 } },
}
function GetNumLootItems() return #slots end
function GetLootSlotType(s) return slots[s].kind end
function GetLootSlotInfo(s) return nil, nil, slots[s].qty or 0, nil, 1, slots[s].locked or false, slots[s].quest ~= nil, slots[s].quest, false end
function GetLootSlotLink(s) return slots[s].link end
function GetLootSourceInfo(s) return unpack(slots[s].sources) end
function IsFishingLoot() return fishing end
function GetMerchantNumItems() return 1 end
function GetMerchantItemID() return 159 end
function GetMerchantItemInfo() return "Water", 0, 25, 5, -1, true, true, false end
C_AuctionHouse = { PostItem = function() end, PostCommodity = function() end, ConfirmPostCommodity = function() end, ReplicateItems = function() end, GetNumReplicateItems = function() return 3 end,
  GetReplicateItemInfo = function(i) local c = ({5, 10, 1})[i+1]; return "x", 0, c, 1, true, 1, 0, 1, 1, ({500, 1000, 9000})[i+1], 0, false, "Bidder", "Owner", "Owner-Realm", 0, ({2589, 2589, 14047})[i+1], true end,
  GetReplicateItemLink = function() return nil end,
  -- Time-left per replicate row (data gap D1), as the client answers it, 1–4: the two Linen auctions in different bands.
  GetReplicateItemTimeLeft = function(i) return ({ 1, 4, 4 })[i + 1] end,
  -- Buying and cancelling (data gap D7).
  ConfirmCommoditiesPurchase = function() end, PlaceBid = function() end, CancelAuction = function() end,
  GetAuctionInfoByID = function(id) if id == 77 then return { itemLink = "|Hitem:10221::::::::30|h[Gloves]|h", buyoutAmount = 25000, quantity = 1 } end end,
  GetNumOwnedAuctions = function() return 1 end,
  GetOwnedAuctionInfo = function(i) return { auctionID = 501, itemKey = { itemID = 2592 }, quantity = 20, buyoutAmount = 2100 } end }
-- Vendor trade (data gap D4): the calls the addon hooks, and the buyback list.
C_Container.UseContainerItem = function() end
function BuyMerchantItem() end
function BuybackItem() end
-- A quest's reward window: the reward the player clicks Complete Quest with (hooked), the quest it shows,
-- and its items, fixed ("reward") and to choose from ("choice"). The shown quest is set before a turn-in.
function GetQuestReward(choice) end
function GetQuestID() return questShown and questShown.id or 0 end
function GetNumQuestRewards() return questShown and #questShown.reward or 0 end
function GetNumQuestChoices() return questShown and #questShown.choice or 0 end
function GetQuestItemLink(kind, i) local it = questShown and questShown[kind][i]; return it and it.link end
function GetQuestItemInfo(kind, i) local it = questShown and questShown[kind][i]; if it then return "Reward", 0, it.n, 2, true, it.id end end
function MerchantFrame_UpdateMerchantInfo() end
function MerchantFrame_UpdateBuybackInfo() end
function GetMerchantItemLink() return "|Hitem:159::::::::30|h[Water]|h" end
function GetBuybackItemInfo(i) return "Linen", 0, 91, 7 end
function GetBuybackItemLink(i) return "|Hitem:2589::::::::30|h[Linen]|h" end
-- Retail's Sell All Junk button calls C_MerchantFrame.SellAllJunkItems; the junk advisor's turn below
-- swaps C_MerchantFrame, so the hooked table is kept here. Forever's session has no such call.
local sellAllJunk = FLAVOUR == "retail" and { SellAllJunkItems = function() end } or nil
C_MerchantFrame = sellAllJunk
function GetNumSkillLines() return 0 end
function GetSkillLineInfo() end

function GetInstanceInfo() if inDungeon then return "Ragefire Chasm", "party", 1, "Normal", 5, 0, false, 389 end return "Kalimdor", "none", 0, "", 0, 0, false, 1 end
function UnitAffectingCombat() return fighting or false end
function IsInInstance() return inDungeon or false, inDungeon and "party" or "none" end
played = { 86400, 600 }
function RequestTimePlayed() C_Timer.After(0.2, function() fire("TIME_PLAYED_MSG", played[1], played[2]) end) end
function CombatLogGetCurrentEventInfo() return unpack(cleu) end
NUM_CHAT_WINDOWS = 1
ChatFrame1 = { registered = { TIME_PLAYED_MSG = true }, heard = 0 }
function ChatFrame1:IsEventRegistered(e) return self.registered[e] end
function ChatFrame1:UnregisterEvent(e) self.registered[e] = nil end
function ChatFrame1:RegisterEvent(e) self.registered[e] = true end
SlashCmdList = setmetatable({}, { __newindex = function(t, k, fn) rawset(t, k, pressing(fn)) end })
-- The files the client loads of an addon (the core by default), in its order: the list in the TOC this
-- client reads, each path from the addon's folder.
function addonDir(addon)
  return addon and (dir .. "/../" .. addon) or dir
end
function tocFiles(addon)
  local out = {}
  for line in io.lines(addonDir(addon) .. "/" .. (addon or "GoldForever") .. (FLAVOUR == "retail" and "_Mainline.toc" or "_Forever.toc")) do
    -- The TOC's paths use the client's backslash.
    if line:match("%.lua%s*$") then out[#out + 1] = (line:match("^%s*(.-)%s*$"):gsub("\\", "/")) end
  end
  return out
end
-- The client's loader of an addon loaded on demand (GoldForever_Auctions): its files run there and then,
-- given a table of the addon's own. The global, as older clients have it: a C_AddOns stood in here would be
-- recorded among the client's namespaces, and the golden saves would differ (ondemand_test.lua uses it).
function LoadAddOn(addon)
  local own = {}
  for _, f in ipairs(tocFiles(addon)) do
    assert(loadfile(addonDir(addon) .. "/" .. f))(addon, own)
  end
  return true
end
local ns = {}
-- One of the addon's texts as the run's language shows it (ns.L): the session's checks of a label or a
-- line name it in English.
function T(text) return ns.L and ns.L[text] or text end
-- An observation the run prints, pinned: its value on WoW: Forever, and on retail where that differs.
local function seen(label, value, forever, retail)
  value = tostring(value)
  print(label .. value)
  local want = FLAVOUR == "retail" and retail or forever
  if value ~= want then
    local message = label:gsub("%s+$", "") .. ": expected [" .. tostring(want) .. "], got [" .. value .. "]"
    if LOCALE ~= "enUS" then wording[#wording + 1] = message else error(message, 2) end
  end
end
-- GoldForever_Prices, the companion's data file, as the addon reads it: its tables but those the addon walks
-- (the markets, an item's figures, the lists) stand empty in front of their fields,
-- so each field asked of them is noted; the run fails on one ReadModels/DataFormat.lua does not list.
local pricesFile, pricesAsked = nil, {}
-- A child is a table's shape, or { each = child } for a table of them keyed by data (an index, a realm, a
-- name, a skill line), which itself is not noted.
local function each(child) return { each = child } end
local PRICES_CHILDREN = {
  prices = { shared = "shared", namesWanted = "namesWanted", plans = each(each("characterPlans")) },
  shared = { lists = each("entry"), profiles = each("entry") },
  characterPlans = { professions = each("professionPlan") },
  professionPlan = { auction = "route", vendor = "route" },
  route = { gaps = each("gap"), ranks = each("rank"), recipesToBuy = each("recipeToBuy"), trainers = each("trainer"), steps = each("step") },
  step = { reagents = each("reagent"), buy = "purchase", buyTools = each("purchase"), madeWith = each("madeWith") },
}
local noting
local function notingAll(v, child)
  if type(child) == "string" then return noting(v, child) end
  if type(v) == "table" and not getmetatable(v) then
    for k, x in pairs(v) do v[k] = notingAll(x, child.each) end
  end
  return v
end
function noting(t, shape)
  if type(t) ~= "table" or getmetatable(t) then return t end
  local fields = {}
  for k, v in pairs(t) do fields[k] = v end
  for k in pairs(fields) do t[k] = nil end
  return setmetatable(t, {
    __index = function(_, k)
      pricesAsked[shape .. "." .. tostring(k)] = true
      local v, child = fields[k], (PRICES_CHILDREN[shape] or {})[k]
      if child then
        v = notingAll(v, child)
        fields[k] = v
      end
      return v
    end,
    __newindex = function(_, k, v) fields[k] = v end,
  })
end
-- What the client blocks without a key press or a click, from an event or a timer ("blocked from an action
-- only available to the Blizzard UI"), in one list: HasRestrictions in Blizzard's API docs, #hwevent or
-- #protected on warcraft.wiki.gg, and SetRaidTarget from the owner's game (2026-11-08). `true` is always; a
-- function decides for a call restricted by its arguments.
local OUT_LOUD = { SAY = true, EMOTE = true, YELL = true, CHANNEL = true }
local function spokenOutLoud(_, chatType) return OUT_LOUD[chatType] end
local KEY_PRESS_ONLY = {
  globals = { SetRaidTarget = true, SendChatMessage = spokenOutLoud, TargetUnit = true, TargetLastTarget = true, TargetNearestEnemy = true, ClearTarget = true, FocusUnit = true, AssistUnit = true,
    CastSpellByName = true, CastSpellByID = true, CastSpell = true, UseAction = true, UseItemByName = true, UseInventoryItem = true, RunMacroText = true,
    DeleteCursorItem = true },
  C_AuctionHouse = { PostItem = true, PostCommodity = true, ConfirmPostItem = true, ConfirmPostCommodity = true, PlaceBid = true, CancelAuction = true, StartCommoditiesPurchase = true },
  C_ChatInfo = { SendChatMessage = spokenOutLoud },
  C_Item = { UseItemByName = true },
  C_Spell = { CastSpell = true },
}
-- The reader and writer of a table's listed calls: read outside a press, each refuses as the client does;
-- kept apart from the table so a test's own stub of one is refused too.
local function pressOnly(list, label)
  local calls = {}
  return function(name)
    local when = list[name]
    local call = calls[name]
    if not (when and call) then return nil end
    return function(...)
      if not keyPress and (when == true or when(...)) then error("ADDON_ACTION_BLOCKED: " .. label .. name .. " outside a key press", 2) end
      return call(...)
    end
  end, function(name, fn) calls[name] = fn end, calls
end
local function guardCalls(t, name)
  local list = KEY_PRESS_ONLY[name]
  local get, set, calls = pressOnly(list, name .. ".")
  for call in pairs(list) do if t[call] then set(call, t[call]) t[call] = nil end end
  return setmetatable(t, { __index = function(_, k) return get(k) end,
    -- What pairs() lists: the table's own fields and its guarded calls, as the client's table has them.
    listed = function(self) local all = {} for k, v in next, self do all[k] = v end for k in next, calls do all[k] = get(k) end return all end,
    __newindex = function(self, k, v) if list[k] then set(k, v) else rawset(self, k, v) end end })
end
do
  local listAll = pairs
  function pairs(t)
    local mt = getmetatable(t)
    if mt and mt.listed then return next, mt.listed(t), nil end
    return listAll(t)
  end
end
guardCalls(C_AuctionHouse, "C_AuctionHouse")
guardCalls(C_Item, "C_Item")
guardCalls(C_Spell, "C_Spell")
local getGuarded, setGuarded = pressOnly(KEY_PRESS_ONLY.globals, "")
setmetatable(_G, {
  __index = function(_, k) if k == "GoldForever_Prices" then return pricesFile end return getGuarded(k) end,
  __newindex = function(g, k, v)
    if k == "GoldForever_Prices" then pricesFile = noting(v, "prices")
    elseif KEY_PRESS_ONLY.globals[k] then setGuarded(k, v)
    elseif k ~= "globals" and KEY_PRESS_ONLY[k] and type(v) == "table" then rawset(g, k, guardCalls(v, k))
    else rawset(g, k, v) end
  end,
})
-- Every listed call is refused from an event or a timer and allowed on a press; party chat is not restricted.
do
  local function refused(fn, ...) local ok, why = pcall(fn, ...) return not ok and tostring(why):find("ADDON_ACTION_BLOCKED", 1, true) ~= nil end
  for section, list in pairs(KEY_PRESS_ONLY) do
    local holder = section == "globals" and _G or _G[section] or guardCalls({}, section)
    for name in pairs(list) do
      local kept = rawget(holder, name) == nil and holder[name] or nil
      holder[name] = function() end
      local args = list[name] == true and {} or { "hello", "SAY" }
      assert(refused(holder[name], unpack(args)), section .. "." .. name .. " is refused without a press")
      assert(not refused(pressing(holder[name]), unpack(args)), section .. "." .. name .. " is allowed on a press")
      holder[name] = kept
    end
  end
  SendChatMessage = function() end
  assert(not refused(SendChatMessage, "hello", "PARTY"), "party chat needs no press")
  SendChatMessage = nil
  SetRaidTarget = function() end
  local holdsPress = pressing(function() local inEvent; C_Timer.After(0, function() inEvent = pcall(SetRaidTarget, "target", 8) end); runTimers(); return inEvent end)
  assert(holdsPress() == false, "a timer run during a press is no press")
  -- A click runs as a press, hooks included; hovering does not; an event during a press is no press.
  local button = CreateFrame("Button")
  local clicked, hooked, hovered, inEvent
  button:SetScript("OnClick", function() clicked = pcall(SetRaidTarget, "target", 8) end)
  button:HookScript("OnClick", function() hooked = pcall(SetRaidTarget, "target", 8) end)
  button:SetScript("OnEnter", function() hovered = pcall(SetRaidTarget, "target", 8) end)
  button:GetScript("OnClick")(button)
  button:GetScript("OnEnter")(button)
  assert(clicked and hooked and not hovered, "a click is a press, a hover is not")
  local plain, plainClicked = CreateFrame("Button"), nil
  plain:SetScript("OnClick", function() plainClicked = pcall(SetRaidTarget, "target", 8) end)
  plain:GetScript("OnClick")(plain)
  assert(plainClicked, "a click with no hook is a press")
  local listener = CreateFrame("Frame")
  listener:RegisterEvent("GF_SMOKE_PROBE")
  listener:SetScript("OnEvent", function() inEvent = pcall(SetRaidTarget, "target", 8) end)
  pressKey(fire, "GF_SMOKE_PROBE")
  assert(inEvent == false, "an event during a press is no press")
  SetRaidTarget = nil
end
local function unlistedPriceFields()
  local out = {}
  for asked in pairs(pricesAsked) do
    local shape, field = asked:match("^(%w+)%.(.*)$")
    if not ns.DataFormat.tables[shape][field] then out[#out + 1] = "GoldForever_Prices " .. shape .. " field " .. field .. " is read but not in DataFormat.lua" end
  end
  table.sort(out)
  return out
end
-- GF_SMOKE_DUMP=<a file>: the save as the run leaves it, written there with sorted keys (savedump.lua) for
-- run.js to compare with the golden copy; on a given save (GF_SMOKE_SAVE), what the run changed in it.
local function exit(code)
  local unlisted = unlistedPriceFields()
  if #unlisted > 0 then
    io.write(table.concat(unlisted, "\n"), "\n")
    code = 1
  end
  local file = os.getenv("GF_SMOKE_DUMP")
  if file then
    local Dump = dofile(dir .. "/../tests/savedump.lua")
    local text
    if os.getenv("GF_SMOKE_SAVE") then
      local before = {}
      setfenv(assert(loadfile(os.getenv("GF_SMOKE_SAVE"))), before)()
      text = Dump.changes(before.GoldForeverDB, GoldForeverDB)
    else
      text = Dump.save(GoldForeverDB)
    end
    local out = assert(io.open(file, "w"))
    out:write(text)
    out:close()
  end
  os.exit(code)
end
-- GF_SMOKE_SAVE=<a copy of a SavedVariables file>: the addon on a real save instead of the session
-- below, as that save's character, through every page, tab, look and panel, timed (tests/realsave.md).
local SAVE = os.getenv("GF_SMOKE_SAVE")
local SAVE_MOST_MIB = 8 -- the size guard (gf#404), under the site's 10 MiB upload cap (gf#402)
if SAVE then
  dofile(SAVE)
  local guid = os.getenv("GF_SMOKE_GUID")
  if not guid then for g in pairs(GoldForeverDB.characters or {}) do guid = guid or g end end
  local me = GoldForeverDB.characters[guid] or {}
  local realm = me.realm or "Shadowsong"
  UnitGUID = function(u) if u == "npc" then return "Creature-0-4620-0-12-8661-000A" end return guid end
  UnitName = function() return me.name or "Saved", nil end
  UnitFactionGroup = function(u) if u == "npc" then return nil end return me.faction or "Horde" end
  GetNormalizedRealmName = function() return (realm:gsub("[%s%-]", "")) end
  -- The realm's connected realms as the client lists them (GF_SMOKE_CONNECTED="Aszune,Shadowsong"),
  -- else the realm alone: on retail they name the market.
  local connected = {}
  for name in (os.getenv("GF_SMOKE_CONNECTED") or realm):gmatch("[^,]+") do connected[#connected + 1] = name end
  C_AutoComplete = { GetAutoCompleteRealms = function() return connected end }
  GetRealmName = function() return realm end
  now = math.max(now, GoldForeverDB.writtenAt or now)
  -- GF_SMOKE_PRICES=<a copy of the companion's Data.lua>: the shared prices the game has, as the pool
  -- every value comes from first.
  if os.getenv("GF_SMOKE_PRICES") then
    dofile(os.getenv("GF_SMOKE_PRICES"))
  end
end
-- Every UI.Table has its height when it is made: what is anchored below one is placed only then (manual
-- test run 001: the craft queue's buttons, Remove, Edit lists and the Sell box came up blank).
tablesMade = 0
local function tablesHaveHeights(ns)
  local make = ns.UI.Table
  ns.UI.Table = function(...)
    local t = make(...)
    assert(heights[t], "a UI.Table without a height when made")
    tablesMade = tablesMade + 1
    return t
  end
end
for _, f in ipairs(tocFiles()) do
  assert(loadfile(dir .. "/" .. f))("GoldForever", ns)
end
tablesHaveHeights(ns)
-- A follower dungeon on the save, frame by frame (addon#53: "script ran too long" in its first boss
-- fight): trash with its kills and loot, then a boss fight of 140 s with what the client sends through
-- one (achievement criteria by the dozen, nameplates, the mouseover and its tooltip, target changes).
-- A frame runs the timers due when it begins; one queued meanwhile waits for the next frame. The
-- worst frame is named with its slowest call and the client's achievement calls in it.
function dungeonReplay(rows)
  local db = GoldForeverDB
  -- The retail achievement API, sized as the save's: its statistics by category, and three times its
  -- earned achievements over 250 categories (the client lists more than a character has earned).
  local statCategories, statsIn = {}, {}
  for id, row in pairs(db.catalogue.statistics or {}) do
    local group = tostring(row):match(",(.*)$") or "?"
    if not statsIn[group] then statsIn[group] = {} statCategories[#statCategories + 1] = group end
    table.insert(statsIn[group], id)
  end
  local earned = db.account and db.account.achievements and db.account.achievements.earned or ""
  local _, commas = earned:gsub(",", "")
  local achievementsEach = math.max(1, math.floor((commas + 1) * 3 / 250))
  local apiCalls, inFight = 0, 0
  local cat = {}
  for i = 1, #statCategories do cat[i] = 1000 + i end
  local achievementCategories = {}
  for i = 1, 250 do achievementCategories[i] = 5000 + i end
  GetStatisticsCategoryList = function() return cat end
  GetCategoryList = function() return achievementCategories end
  GetCategoryInfo = function(c) return "Category " .. c end
  -- Each call takes the client a moment (20 µs here; retail's statistics are slower), so the frame
  -- budget bounds the calls a frame as it does on the client.
  local function clientCall()
    apiCalls = apiCalls + 1
    local t = os.clock() + 0.00002
    while os.clock() < t do end
  end
  GetCategoryNumAchievements = function(c)
    clientCall()
    if c >= 5000 then return achievementsEach end
    return #statsIn[statCategories[c - 1000]]
  end
  GetAchievementInfo = function(c, i)
    clientCall()
    if c >= 5000 then return c * 1000 + i, "Achievement", 10, i % 3 == 0, 10, 28, 26, "", 0, 236, "" end
    return statsIn[statCategories[c - 1000]][i], "Statistic", 0, false
  end
  GetStatistic = function() clientCall() return "12" end
  -- Frames of 1/60 s; each timed whole, and each call in it.
  local worst = { ms = 0 }
  local totalApi = 0
  local serverStart, clockStart = now, clock
  local frameN, slowest = 0, { ms = 0 }
  local function timedCall(fn, ...)
    local t = os.clock()
    fn(...)
    local ms = (os.clock() - t) * 1000
    if ms > slowest.ms then local info = debug.getinfo(fn, "S") slowest = { ms = ms, where = info.short_src:match("[^/]+$") .. ":" .. info.linedefined } end
  end
  local function frame(events)
    frameN = frameN + 1
    local t = os.clock()
    for _, e in ipairs(events or {}) do
      for _, f in ipairs(frames) do if hears(f, e[1], e[2]) then timedCall(f.handler, f, e[1], unpack(e, 2)) end end
      if e.hook then timedCall(e.hook, GameTooltip, e.data) end
    end
    table.sort(timers, function(a, b) if a.at ~= b.at then return a.at < b.at end return a.n < b.n end)
    local due = {}
    while timers[1] and timers[1].at <= clock do due[#due + 1] = table.remove(timers, 1) end
    for _, tm in ipairs(due) do timedCall(tm.fn) end
    local ms = (os.clock() - t) * 1000
    if ms > worst.ms then worst = { ms = ms, at = frameN, call = slowest, api = apiCalls } end
    totalApi, apiCalls, slowest = totalApi + apiCalls, 0, { ms = 0 }
    clock = clock + 1 / 60
    now = serverStart + math.floor(clock - clockStart)
  end
  -- `seconds` of frames, `perSecond` the events of each second's first frame.
  local function play(seconds, perSecond)
    for s = 1, seconds do
      for _, tk in ipairs(liveTickers) do if not tk.cancelled and s % tk.every == 0 then timedCall(tk.fn, tk) end end
      frame(perSecond and perSecond(s) or nil)
      for _ = 2, 60 do frame() end
    end
  end
  local boss = "Creature-0-3767-2805-1234-210156-0000ABCDEF"
  local unitGUID = UnitGUID
  UnitGUID = function(u) if u:find("^nameplate") or u == "mouseover" or u == "target" then return boss end return unitGUID(u) end
  inDungeon = true
  frame({ { "ZONE_CHANGED_NEW_AREA" }, { "PLAYER_ENTERING_WORLD", false, false } })
  play(40)
  -- Trash: 30 kills of 1080 XP, a corpse looted every third.
  xpcur, xpmax = xpcur or 2570, 3000000
  for k = 1, 30 do
    fighting = true
    play(1, function() return { { "PLAYER_REGEN_DISABLED" }, { "NAME_PLATE_UNIT_ADDED", "nameplate1" }, { "CRITERIA_UPDATE" } } end)
    xpcur = xpcur + 1080
    play(4, function() return { { "CHAT_MSG_COMBAT_XP_GAIN", "Trash dies, you gain 1080 experience." }, { "PLAYER_XP_UPDATE", "player" }, { "CRITERIA_UPDATE" } } end)
    fighting = false
    play(1, function() return { { "PLAYER_REGEN_ENABLED" } } end)
    if k % 3 == 0 then
      slots = { { kind = 2, qty = 3751, sources = { boss, 3751 } } }
      play(1, function() return { { "LOOT_READY" }, { "LOOT_SLOT_CLEARED", 1 }, { "LOOT_CLOSED" } } end)
      money = money + 3751
      play(2, function() return { { "PLAYER_MONEY" }, { "BAG_UPDATE_DELAYED" } } end)
    end
  end
  -- The boss: 140 s in combat.
  fighting = true
  local unitHooks = unitTooltipHooks
  local beforeFight = totalApi
  play(140, function(s)
    local events = { { "CRITERIA_UPDATE" }, { "CRITERIA_UPDATE" }, { "UPDATE_MOUSEOVER_UNIT" }, { "PLAYER_TARGET_CHANGED" },
      { "NAME_PLATE_UNIT_ADDED", "nameplate" .. (s % 5 + 1) }, { "UNIT_SPELLCAST_SUCCEEDED", "player", "Cast-" .. s, 585 } }
    if s == 1 then table.insert(events, 1, { "ENCOUNTER_START", 3057, "Derelict Duo", 205, 5 }) table.insert(events, 2, { "PLAYER_REGEN_DISABLED" }) end
    for _, h in ipairs(unitHooks) do events[#events + 1] = { hook = h, data = { guid = boss, lines = { { leftText = "Boss" } } } } end
    return events
  end)
  inFight = totalApi - beforeFight
  fighting = false
  xpcur = xpcur + 3244
  play(10, function(s)
    if s == 1 then return { { "ENCOUNTER_END", 3057, "Derelict Duo", 205, 5, 1 }, { "PLAYER_REGEN_ENABLED" }, { "CHAT_MSG_COMBAT_XP_GAIN", "Boss dies, you gain 3244 experience." },
      { "PLAYER_XP_UPDATE", "player" }, { "ACHIEVEMENT_EARNED", 1 } } end
  end)
  inDungeon, UnitGUID = false, unitGUID
  local budget = tonumber(os.getenv("GF_SMOKE_FRAME_MS")) or 100
  if worst.ms > budget then failedSteps = (failedSteps or 0) + 1 end
  rows[#rows + 1] = string.format("%-34s %8.1f ms  frame %d of %d: slowest call %.1f ms at %s, %d achievement calls%s", "dungeon: the worst frame", worst.ms,
    worst.at or 0, frameN, worst.call and worst.call.ms or 0, worst.call and worst.call.where or "?", worst.api or 0, worst.ms > budget and "  FAILED: over the budget" or "")
  -- Statistics and achievements change in a fight but wait for its end: a read is thousands of the
  -- client's calls, and retail stopped one before (af416de).
  if inFight > 0 then failedSteps = (failedSteps or 0) + 1 end
  rows[#rows + 1] = string.format("%-34s %8d calls%s", "dungeon: achievement calls in the boss fight", inFight, inFight > 0 and "  FAILED: none in combat" or "")
end
if SAVE then
  local rows = {}
  local function timed(label, fn)
    -- The collector stopped while a step runs, so what it allocates is counted, not what was freed.
    collectgarbage("collect")
    collectgarbage("stop")
    local kb, t = collectgarbage("count"), os.clock()
    local ok, err = pcall(fn)
    local ms = (os.clock() - t) * 1000
    local allocated = collectgarbage("count") - kb
    collectgarbage("restart")
    -- A loose budget a step (GF_SMOKE_BUDGET_MS, 1000 by default): it catches work grown tenfold, not noise.
    if ok and ms > (tonumber(os.getenv("GF_SMOKE_BUDGET_MS")) or 1000) then
      ok, err = false, "over the budget"
    end
    if not ok then failedSteps = (failedSteps or 0) + 1 end
    rows[#rows + 1] = string.format("%-34s %8.1f ms %8.0f KB%s", label, ms, allocated, ok and "" or ("  FAILED: " .. tostring(err)))
  end
  -- Login and the work it schedules; what stalls the game is the slowest single step, so each timer's
  -- step is timed too, and the worst one named.
  local worst, worstAt = 0, "?"
  local after = C_Timer.After
  C_Timer.After = function(sec, fn)
    after(sec, function()
      local t = os.clock()
      fn()
      local ms = (os.clock() - t) * 1000
      if ms > worst then
        local info = debug.getinfo(fn, "S")
        worst, worstAt = ms, info.short_src:match("[^/]+$") .. ":" .. info.linedefined
      end
    end)
  end
  timed("load and log in", function()
    local t = os.clock()
    fire("ADDON_LOADED", "GoldForever")
    fire("PLAYER_LOGIN")
    fire("PLAYER_ENTERING_WORLD", true, false)
    local ms = (os.clock() - t) * 1000
    if ms > worst then worst, worstAt = ms, "the login events themselves" end
    wait(40)
  end)
  C_Timer.After = after
  rows[#rows + 1] = string.format("%-34s %8.1f ms  (%s)", "slowest single step after login", worst, worstAt)
  -- GF_SMOKE_DUNGEON=1: the dungeon instead of the tour, a run of its own so the tour's save stays as it was.
  if os.getenv("GF_SMOKE_DUNGEON") then
    dungeonReplay(rows)
    for _, r in ipairs(rows) do io.write(r, "\n") end
    local errors = {}
    for name, e in pairs(GoldForeverDB.errors or {}) do
      if (e.t or 0) >= now - 3600 then errors[#errors + 1] = name .. ": " .. tostring(e.msg) end
    end
    io.write("ERRORS " .. #errors .. "\n", table.concat(errors, "\n"), "\n")
    exit((#errors == 0 and not failedSteps) and 0 or 1)
  end
  -- What the addon holds once logged in, before any window or the auction house is opened.
  collectgarbage("collect")
  local loginKB = collectgarbage("count")
  local pages = { "home", "money", "characters", "inventory", "sales", "crafting", "now", "levelling", "mobs", "rares", "companion", "settings", "guide", "design" }
  for _, look in ipairs({ "web", "classic", "arcane" }) do
    timed(look .. ": open the hub", function() SlashCmdList.GOLDFOREVER("look " .. look) SlashCmdList.GOLDFOREVER("ui home") end)
    for _, page in ipairs(pages) do
      timed(look .. ": " .. page, function() SlashCmdList.GOLDFOREVER("ui " .. page) end)
    end
    timed(look .. ": settings tabs", function()
      local p = ns.hubWindow().pages.settings
      for _, tab in ipairs({ "general", "modules", "looks" }) do p.ensure(tab) end
    end)
    timed(look .. ": revisit every page", function() for _, page in ipairs(pages) do SlashCmdList.GOLDFOREVER("ui " .. page) end end)
  end
  -- The character's own latest scan gives prices: an item of it is priced.
  do
    local latest
    for _, sc in ipairs(GoldForeverDB.scans or {}) do if sc.kind == "full" and (not latest or sc.t > latest.t) then latest = sc end end
    local id = latest and latest.rows[1] and tonumber(latest.rows[1]:match("^(%d+)"))
    if id then
      local value = ns.price.market(id)
      wait(5)
      value = ns.price.market(id)
      rows[#rows + 1] = string.format("%-34s %s (scan %s, item %d)", "own scan prices", value and "yes" or "NO", latest.market, id)
      if not value then failedSteps = (failedSteps or 0) + 1 end
    end
  end
  timed("HUD on and off", function() GoldForever_ToggleHud() wait(1) GoldForever_ToggleHud() end)
  AuctionHouseFrame = widget()
  timed("auction house: open", function() fire("AUCTION_HOUSE_SHOW") end)
  local AP = ns.AuctionPanel
  for _, tab in ipairs({ "scan", "post", "shop", "cancel" }) do
    timed("auction house: " .. tab, function() AP.tab(tab) end)
  end
  timed("selling rules page", function() SlashCmdList.GOLDFOREVER("ui rules") end)
  SlashCmdList.GOLDFOREVER("ui")
  timed("auction house: close", function() fire("AUCTION_HOUSE_CLOSED") end)
  timed("mailbox", function() fire("MAIL_SHOW") fire("MAIL_CLOSED") end)
  -- The catalogue's background re-read of rows without readAt (gf#392): ten seconds of its ticker.
  do
    local before = GoldForeverDB.reread and GoldForeverDB.reread.after
    timed("catalogue re-read: 40 beats", function() for _ = 1, 40 do if running(0.25) == 0 then break end tick(0.25) end end)
    local after = GoldForeverDB.reread and (GoldForeverDB.reread.after or GoldForeverDB.reread.done)
    assert(after and after ~= before, "the re-read moved on: " .. tostring(before) .. " to " .. tostring(after))
  end
  -- /gf export, the whole save (review B-1: 19 s in one call at level 9): built over frames, no frame's
  -- share over GF_SMOKE_FRAME_MS (100 by default, as the client stops a script far later), into one
  -- stream that inflates to the text of what it holds.
  do
    local steps, worst, total = 0, 0, 0
    local function measured(fn)
      local t = os.clock()
      fn()
      local ms = (os.clock() - t) * 1000
      steps, worst, total = steps + 1, math.max(worst, ms), total + ms
    end
    local after = C_Timer.After
    C_Timer.After = function(sec, fn) after(sec, function() measured(fn) end) end
    collectgarbage("collect")
    measured(function() SlashCmdList.GOLDFOREVER("export all") end)
    wait(1)
    C_Timer.After = after
    local f = ns.exportFrame()
    local ok = f and f:IsShown() and f.pending and true or false
    if ok then
      local packed = ns.Encode.unbase64(f.text:sub(#ns.Export.PREFIX + 1))
      ok = LibStub("LibDeflate"):DecompressDeflate(packed) == ns.Export.serialize(f.pending.picked)
    end
    local budget = tonumber(os.getenv("GF_SMOKE_FRAME_MS")) or 100
    if not ok or worst > budget then failedSteps = (failedSteps or 0) + 1 end
    rows[#rows + 1] = string.format("%-34s %8.1f ms  %d frames, the longest %.1f ms, %d characters%s", "export: the whole save", total, steps, worst,
      f and f.text and #f.text or 0, ok and (worst > budget and "  FAILED: a frame over the budget" or "") or "  FAILED: no export, or it does not inflate to what it holds")
    if f then f:Hide() end
  end
  -- The levelling path the addon works out without the companion (gf#436), on Forever: each shipped profession
  -- from skill 1 on the save's own scan, over frames as in game; its total, its frames and the longest frame.
  if FLAVOUR ~= "retail" then
    ns.loadOnDemand("GoldForever_Professions")
    local Planning = ns.ProfessionsPlanning
    local names = { [171] = "Alchemy", [164] = "Blacksmithing", [185] = "Cooking", [333] = "Enchanting", [202] = "Engineering", [129] = "First Aid", [165] = "Leatherworking", [197] = "Tailoring" }
    local budget = tonumber(os.getenv("GF_SMOKE_FRAME_MS")) or 100
    for _, line in ipairs({ 171, 164, 185, 333, 202, 129, 165, 197 }) do
      local steps, worst, total = 0, 0, 0
      local after = C_Timer.After
      local function measured(fn)
        local t = os.clock()
        fn()
        local ms = (os.clock() - t) * 1000
        steps, worst, total = steps + 1, math.max(worst, ms), total + ms
      end
      C_Timer.After = function(sec, fn) after(sec, function() measured(fn) end) end
      local prof = { line = line, name = names[line], skill = 1, cap = 75 }
      local route, why
      measured(function() route, why = Planning.route(prof, "auction", {}) end)
      for _ = 1, 600 do
        if why ~= "working" then break end
        wait(1 / 60)
        route, why = Planning.route(prof, "auction", {})
      end
      C_Timer.After = after
      local ok = route ~= nil and worst <= budget
      if not ok then failedSteps = (failedSteps or 0) + 1 end
      rows[#rows + 1] = string.format("%-34s %8.1f ms  %d frames, the longest %.1f ms, %d steps%s", "profession path: " .. names[line], total, steps, worst,
        route and #route.steps or 0, ok and "" or ("  FAILED: " .. (route and "a frame over the budget" or ("no path: " .. tostring(why)))))
    end
  end
  -- Each item tooltip hook on its own, over every catalogued item, so its share shows.
  -- Twice: a first look at every item, then a working set shown again and again, as play does.
  for pass = 1, 2 do
  for _, h in ipairs(itemTooltipHooks) do
    local where = debug.getinfo(h, "S")
    timed("item tooltips" .. (pass == 2 and " again: " or ": ") .. where.short_src:match("[^/]+$") .. ":" .. where.linedefined, function()
      local data = { id = 0, type = 0 }
      local ids = {}
      for id in pairs(GoldForeverDB.catalogue.items or {}) do ids[#ids + 1] = id end
      -- First a look at every item; again, the same 500 items 40 times over (hovering bags and the AH).
      local n, rounds = pass == 1 and #ids or math.min(500, #ids), pass == 1 and 1 or 40
      for _ = 1, rounds do
        for i = 1, n do
          GameTooltip.lines[1] = nil
          data.id = ids[i]
          h(GameTooltip, data)
        end
      end
    end)
  end
  end
  timed("logout", function() fire("PLAYER_LOGOUT") end)
  for _, r in ipairs(rows) do io.write(r, "\n") end
  local errors = {}
  for name, e in pairs(GoldForeverDB.errors or {}) do
    if (e.t or 0) >= now - 3600 then errors[#errors + 1] = name .. ": " .. tostring(e.msg) end
  end
  io.write("ERRORS " .. #errors .. "\n", table.concat(errors, "\n"), "\n")
  io.write(string.format("MEMORY %.0f KB after login, %.0f KB at the end, after a full collect\n", loginKB, (function() collectgarbage("collect") return collectgarbage("count") end)()))
  -- The save as the companion uploads it, under the size guard (gf#404) and so what the site takes (10 MiB).
  local saveMiB = ns.saveSize(GoldForeverDB) / 1048576
  io.write(string.format("SAVE %.1f MiB, under %d MiB\n", saveMiB, SAVE_MOST_MIB))
  exit((#errors == 0 and not failedSteps and saveMiB < SAVE_MOST_MIB) and 0 or 1)
end
-- The companion's data file at login lists the names the server lacks in this client's language (gf#397).
GoldForever_Prices = { v = 1, at = now, markets = {}, namesWanted = { locale = LOCALE, items = { 2592 }, recipes = {}, quests = {}, factions = {}, maps = { 1411 } } }
fire("ADDON_LOADED", "GoldForever")
fire("PLAYER_LOGIN")
fire("PLAYER_ENTERING_WORLD", true, false)
-- Logged in: every name a file reads on ns is set, but those play sets later (nsnames.lua; review A-2).
dofile(dir .. "/../tests/nsnames.lua")
for _, f in ipairs(tocFiles()) do
  if not f:find("^Libs/") then
    local source = assert(io.open(dir .. "/" .. f)):read("*a")
    for name, line in pairs((nsNames(source))) do
      assert(ns[name] ~= nil or NS_OPTIONAL[name], "ns." .. name .. " read at " .. f .. ":" .. line .. " is not set after login")
    end
  end
end
-- This character's guild, read at login: its name, the rank's name and index, and when seen.
do
  local g = ns.me().guild
  assert(g and g.name == "Vault" and g.rank == "Officer" and g.rankIndex == 1 and g.seen == now and not g.none,
    "the guild at login: " .. tostring(g and g.name) .. " " .. tostring(g and g.rank))
  local kept = GetGuildInfo
  -- The client knows the character is in a guild before it can name it: unknown until it says.
  ns.me().guild = nil
  GetGuildInfo = function() return nil end
  fire("PLAYER_GUILD_UPDATE", "player")
  assert(ns.me().guild == nil, "a guild not yet loaded is not recorded as none")
  GetGuildInfo = function() return "New Dawn", "Member", 4 end
  fire("GUILD_ROSTER_UPDATE")
  assert(ns.me().guild.name == "New Dawn" and ns.me().guild.rankIndex == 4, "the guild once the roster has come")
  -- Nothing is read in combat; a change then is read when the fight ends.
  fire("PLAYER_REGEN_DISABLED")
  GetGuildInfo = function() return "New Dawn", "Officer", 1 end
  local reads = 0
  local read = GetGuildInfo
  GetGuildInfo = function(...) reads = reads + 1 return read(...) end
  fire("PLAYER_GUILD_UPDATE", "player")
  fire("GUILD_ROSTER_UPDATE")
  assert(reads == 0 and ns.me().guild.rank == "Member", "no guild read in combat")
  fire("PLAYER_REGEN_ENABLED")
  assert(reads == 1 and ns.me().guild.rank == "Officer", "read once when the fight ends: " .. reads)
  -- Leaving: no guild, recorded as such.
  GetGuildInfo = function() return nil end
  IsInGuild = function() return false end
  wait(10)
  fire("PLAYER_GUILD_UPDATE", "player")
  g = ns.me().guild
  assert(g.none == true and g.name == nil and g.seen == now, "no guild, recorded as none")
  -- Another player's guild update is not this character's.
  GetGuildInfo = function() return "Elsewhere", "Member", 4 end
  fire("PLAYER_GUILD_UPDATE", "party1")
  assert(ns.me().guild.none, "another unit's guild is not read")
  GetGuildInfo, IsInGuild = kept, function() return true end
  fire("PLAYER_GUILD_UPDATE", "player")
end
-- Gold paid with no window open (a delve's reward chests, a boss's personal loot) is "loot" on retail, where
-- the client tells it with a gold toast, before or after the money moves; a rise no toast of its amount
-- tells, or told long before, stays empty. WoW: Forever records them all at once and empty, as before, and
-- does not listen for the toast.
do
  local day = GoldForeverDB.events[ns.Encode.day(now)]
  local rows = day and day.money
  local function ctxOf(delta)
    for _, r in ipairs(ns.Views.rows(GoldForeverDB, "money")) do if r.delta == tostring(delta) then return r.ctx or "" end end
  end
  local function toast(amount) fire("SHOW_LOOT_TOAST", "money", nil, amount, 0, 2, true, 0, false, false, false) end
  local forever = INTERFACE < 110000
  local listening = false
  for _, f in ipairs(frames) do listening = listening or hears(f, "SHOW_LOOT_TOAST") end
  assert(listening ~= forever, "the gold toast is heard on retail alone")
  money = money + 56172; fireNow("PLAYER_MONEY")
  assert(not forever or ctxOf(56172) == "", "WoW: Forever writes the row at once")
  toast(56172)
  wait(10)
  toast(31385)
  money = money + 31385; fire("PLAYER_MONEY")
  wait(10)
  toast(999)
  money = money + 4321; fireNow("PLAYER_MONEY")
  toast(998)
  wait(10)
  toast(777)
  wait(10)
  money = money + 777; fire("PLAYER_MONEY")
  wait(10)
  local reward = forever and "" or "loot"
  assert(ctxOf(56172) == reward, "a toast after its gold: " .. tostring(ctxOf(56172)))
  assert(ctxOf(31385) == reward, "a toast before its gold: " .. tostring(ctxOf(31385)))
  assert(ctxOf(4321) == "", "gold no toast tells: " .. tostring(ctxOf(4321)))
  assert(ctxOf(777) == "", "gold told long before: " .. tostring(ctxOf(777)))
  money = money - 56172 - 31385 - 4321 - 777; fire("PLAYER_MONEY")
  GoldForeverDB.events[ns.Encode.day(now)].money = rows
  wait(10)
end
fire("LOOT_READY")
fire("LOOT_READY")
fire("LOOT_SLOT_CLEARED", 1)
money = money + 100; fire("PLAYER_MONEY")
fire("LOOT_SLOT_CLEARED", 2) fire("LOOT_SLOT_CLEARED", 3)
fire("LOOT_CLOSED")
-- Five seconds on: a position sample and the HUD's clock.
now = now + 5; clock = clock + 5; tick(5); tick(1)
fire("PLAYER_TARGET_CHANGED")
fire("UNIT_SPELLCAST_SENT", "player", "Peacebloom", "Cast-9", 2366)
slots = { { kind = 1, link = "|Hitem:2447::::::::30|h[Peacebloom]|h", qty = 2, sources = { "GameObject-0-4620-0-12-1618-000C", 2 } } }
fire("LOOT_READY") fire("LOOT_SLOT_CLEARED", 1) fire("LOOT_CLOSED")
-- The client may say the trainer changed whenever a filter is switched: the read's own switches start no
-- read of their own (they did, once a second, while the window stayed open).
do
  -- This save has no trainer places yet, and has run until now without them.
  seen("TRAINER PLACES BEFORE ", tostring(GoldForeverDB.catalogue.trainerPlaces), "nil")
  local reads, set, count = 0, SetTrainerServiceTypeFilter, GetNumTrainerServices
  function SetTrainerServiceTypeFilter(f, on) filters[f] = on fireNow("TRAINER_UPDATE") end
  function GetNumTrainerServices() reads = reads + 1 return count() end
  fire("TRAINER_SHOW")
  wait(5)
  SetTrainerServiceTypeFilter, GetNumTrainerServices = set, count
  assert(reads == 1, "the trainer read once: " .. reads)
  seen("TRAINER PLACE ", tostring(GoldForeverDB.catalogue.trainerPlaces[8661]), "1429,412,679," .. string.sub(SIDE, 1, 1))
end
for _, h in ipairs(tooltipHooks) do h(nil, { guid = "GameObject-0-4620-0-12-180682-000D", lines = { { leftText = "Oily Blackmouth School" } } }) end
fishing = true
slots = { { kind = 1, link = "|Hitem:6358::::::::30|h[Oily Blackmouth]|h", qty = 1, sources = { "GameObject-0-4620-0-12-180682-000D", 1 } } }
fire("LOOT_READY") fire("LOOT_SLOT_CLEARED", 1) fire("LOOT_CLOSED")
fishing = false
-- A buff on oneself, then a bobber: the bobber is not named after the player.
fire("UNIT_SPELLCAST_SENT", "player", "Testchar", "Cast-8", 1243)
slots = { { kind = 1, link = "|Hitem:6358::::::::30|h[Oily Blackmouth]|h", qty = 1, sources = { "GameObject-0-4620-0-12-35591-000E", 1 } } }
fire("LOOT_READY") fire("LOOT_SLOT_CLEARED", 1) fire("LOOT_CLOSED")
seen("BOBBER NAMED ", tostring(GoldForeverDB.catalogue.objects[35591]), "nil")
-- A rolled item leaves everyone's window when anyone wins it: it is this character's loot only when its
-- bags gained it (Mograine's Might lost, then won; a roll started for a slot the client shows unlocked).
do
  local function day() return table.concat(GoldForeverDB.events[ns.Encode.day(GetServerTime())].loot, ";") end
  local count, held, rollLink = C_Item.GetItemCount, 0, GetLootRollItemLink
  C_Item.GetItemCount = function(id) return id == 7723 and held or 0 end
  local mograine = { kind = 1, link = "|Hitem:7723::::::::30|h[Mograine's Might]|h", qty = 1, locked = true, sources = { "Creature-0-4620-0-12-3976-000F", 1 } }
  slots = { mograine }
  fire("LOOT_READY") fire("LOOT_SLOT_CLEARED", 1) fire("LOOT_CLOSED")
  wait(2)
  assert(not string.find(day(), ",7723", 1, true), "a roll lost is no loot: " .. day())
  mograine.sources = { "Creature-0-4620-0-12-3976-0010", 1 }
  fire("LOOT_READY") held = 1; fire("LOOT_SLOT_CLEARED", 1) fire("LOOT_CLOSED")
  wait(2)
  assert(select(2, string.gsub(day(), "7723", "")) == 1, "a roll won is loot: " .. day())
  mograine.locked, mograine.sources = nil, { "Creature-0-4620-0-12-3976-0011", 1 }
  function GetLootRollItemLink() return mograine.link end
  fire("LOOT_READY") fire("START_LOOT_ROLL", 1) fire("LOOT_SLOT_CLEARED", 1) fire("LOOT_CLOSED")
  wait(2)
  assert(select(2, string.gsub(day(), "7723", "")) == 1, "a roll started, lost: no loot: " .. day())
  C_Item.GetItemCount, GetLootRollItemLink = count, rollLink
end
wait(30)
-- Disenchanting the item clicked in the bags (the stand-in's bags hold 2589): its loot is marked with it.
do
  local function day() return table.concat(GoldForeverDB.events[ns.Encode.day(GetServerTime())].loot, ";") end
  C_Container.PickupContainerItem(0, 1)
  fire("UNIT_SPELLCAST_START", "player", "Cast-10", 13262)
  fire("UNIT_SPELLCAST_SUCCEEDED", "player", "Cast-10", 13262)
  slots = { { kind = 1, link = "|Hitem:10940::::::::30|h[Strange Dust]|h", qty = 2, sources = { "Item-5-0-40000001", 2 } } }
  fire("LOOT_READY") fire("LOOT_SLOT_CLEARED", 1) fire("LOOT_CLOSED")
  wait(2)
  assert(string.find(day(), ",d2589,", 1, true), "the disenchant's loot row: " .. day())
  wait(30)
end
-- The names wanted, asked on the catalogue's ticker after the re-read (gf#397): the map and the item named.
do
  for _ = 1, 20 do if running(0.25) == 0 then break end tick(0.25) end
  assert(GoldForeverDB.catalogue.maps[1411], "the map the data file wants is named")
  assert(GoldForeverDB.catalogue.items[2592], "the item the data file wants is catalogued")
  GoldForever_Prices = nil -- the session's later steps start with no data file
end
fire("TRADE_SKILL_SHOW")
fire("MERCHANT_SHOW")
wait(1)
-- The vendor price with the visitor's standing, the ware that needs one (gf#393).
seen("VENDOR STANDING ", tostring(string.match(GoldForeverDB.catalogue.vendor[159] or "", "^25,,%d+,5,(%d*)$")), "6")
seen("WARE NEEDS ", tostring(string.match(GoldForeverDB.catalogue.merchants[8661] or "", ",([^,]*),[^,]*$")), "159:6:")
-- The ware is sold for gold alone: no extended cost in the merchant row's last column (schema 15).
seen("WARE COSTS ", tostring(string.match(GoldForeverDB.catalogue.merchants[8661] or "", ",([^,]*)$")), "")
-- The trainer was left without its close event; its frame is hidden, so the sale is the vendor's alone.
ClassTrainerFrame = { IsShown = function() return false end }
money = money + 37; fire("PLAYER_MONEY")
bolts = 0
C_Item.GetItemCount = function(id) return id == 2996 and bolts or 0 end
-- The addon hears its own casts only, not every unit's in a group.
for _, e in ipairs({ "UNIT_SPELLCAST_START", "UNIT_SPELLCAST_SENT" }) do
  local player, party = false, false
  for _, f in ipairs(frames) do player = player or hears(f, e, "player"); party = party or hears(f, e, "party1") end
  assert(player and not party, e .. " is registered for the player alone")
end
fire("UNIT_SPELLCAST_START", "player", "Cast-1", 2963)
bolts = 1
fire("UNIT_SPELLCAST_SUCCEEDED", "player", "Cast-1", 2963)
tailoring = 76; fire("SKILL_LINES_CHANGED")
-- "Create All": the second cast starts before the first's bolt is in the bags; the chat says what each made.
bolts = 1
fireNow("UNIT_SPELLCAST_START", "player", "Cast-2", 2963)
fireNow("UNIT_SPELLCAST_SUCCEEDED", "player", "Cast-2", 2963)
fireNow("UNIT_SPELLCAST_START", "player", "Cast-3", 2963)
bolts = 2
fireNow("CHAT_MSG_LOOT", "You create: |cffffffff|Hitem:2996::::::::30|h[Bolt of Linen Cloth]|h|r.")
fireNow("UNIT_SPELLCAST_SUCCEEDED", "player", "Cast-3", 2963)
bolts = 4
fireNow("CHAT_MSG_LOOT", "You create: |cffffffff|Hitem:2996::::::::30|h[Bolt of Linen Cloth]|h|rx2.")
wait(3)
seen("CRAFTS ", tostring(GoldForeverDB.events["2026-10-20"].craft and GoldForeverDB.events["2026-10-20"].craft[1]), "1792517415,1,2963,2996,1,75,1429;1792517415,1,2963,2996,1,76,1429;1792517415,1,2963,2996,2,76,1429")
Enum.FlightPathState = { Current = 0 }
TakeTaxiNode(2)
-- /gf check shows the flights' cost with the addon's own money text, which works on retail too.
do
  local me, said, saved = ns.me(), {}, print
  local cost = me.flights.cost
  me.flights.cost = 12345
  -- And in a box to copy from, the same lines as plain text.
  local showCopy, title, copied = ns.showCopy, nil, nil
  ns.showCopy = function(t, text)
    title, copied = t, text
    return showCopy(t, text)
  end
  function print(...) said[#said + 1] = table.concat({...}, " ") end
  SlashCmdList.GOLDFOREVER("check")
  print = saved
  ns.showCopy = showCopy
  me.flights.cost = cost
  assert(not GoldForeverDB.errors["/gf check"] and not GoldForeverDB.errors["check"], "/gf check runs without a failure")
  local plain = {}
  for i, l in ipairs(said) do plain[i] = ns.plainText(l) end
  assert(title == T("Gold Forever: check") and copied == table.concat(plain, "\n"), "the copy box gets the chat lines: " .. tostring(copied))
  local line
  for _, l in ipairs(said) do if l:find("paid flights", 1, true) then line = l end end
  for _, l in ipairs(said) do assert(not l:find("unknown events", 1, true), "every event the addon listens to is known: " .. l) end
  assert(line and line:find(ns.price.coins(12345), 1, true) and not line:find("12345c", 1, true), "flights line: " .. tostring(line))
end
-- /gf probe: its lines in the copy box too, focused and selected; Escape closes it.
do
  local said, saved = {}, print
  local copy
  for _, f in ipairs(frames) do if f.name == "GoldForeverCopy" then copy = f end end
  local box, focused, selected = copy and copy.box, false, false
  box.SetFocus = function() focused = true end
  box.HighlightText = function() selected = true end
  copy:Hide()
  function print(...) said[#said + 1] = table.concat({...}, " ") end
  SlashCmdList.GOLDFOREVER("probe")
  print = saved
  assert(not GoldForeverDB.errors["/gf probe"] and not GoldForeverDB.errors["probe"], "/gf probe runs without a failure")
  local lines = {}
  for i, l in ipairs(said) do lines[i] = l:sub(#ns.PREFIX + 3) end
  assert(#said == 7 and copy.shown and copy.heading:GetText() == T("Gold Forever: probe"), "the probe opens the copy box")
  assert(box:GetText() == table.concat(lines, "\n"), "the copy box gets the probe's lines: " .. tostring(box:GetText()))
  assert(focused and selected, "the probe's text focused and selected")
  box.scripts.OnEscapePressed(box)
  assert(not copy.shown, "Escape closes the copy box")
  box.SetFocus, box.HighlightText = nil, nil
end
-- A settings table saved before a default was added gets it; what the player set stays.
do
  GoldForeverDB.settings.smokeOld = { shown = false }
  local s = ns.settings("smokeOld", { shown = true, added = 3 })
  assert(s.shown == false and s.added == 3, "a later default reaches an older table")
  GoldForeverDB.settings.smokeOld = nil
end
C_QuestLog = { GetTitleForQuestID = function() return "The Fargodeep Mine, part 2" end }
fire("QUEST_ACCEPTED", 62)
wait(10)
-- Turned in with a fixed reward (two potions) and the second of two choices: both are its items.
questShown = { id = 62, reward = { { link = "|Hitem:118::::::::30|h[Potion]|h", n = 2 } },
  choice = { { link = "|Hitem:2575::::::::30|h[Shirt]|h", n = 1 }, { link = "|Hitem:6070::::::::30|h[Boots]|h", n = 1 } } }
GetQuestReward(2)
questShown = nil
fire("QUEST_TURNED_IN", 62, 450, 75)
money = money + 75; fire("PLAYER_MONEY")
wait(10)
do
  local rows = {}
  for _, r in ipairs(ns.Views.rows(GoldForeverDB, "quest")) do if r.quest == "62" then rows[#rows + 1] = r.kind .. ":" .. tostring(r.items) end end
  table.sort(rows)
  seen("QUEST ITEMS ", table.concat(rows, " "), "accept:nil done:118*2+6070*1", "accept:nil done:118*2+6070*1")
end
-- Money changed at the auction house has "auction" in ctx once, whichever events said the window opened.
do
  local day = GoldForeverDB.events[ns.Encode.day(now)]
  local rows = {}
  for i, chunk in ipairs(day.money or {}) do rows[i] = chunk end
  -- On by default (gf#394); off for this visit, which is about money, not a scan.
  assert(ns.settings("scan").auto == true, "Scan when I open is on by default")
  ns.settings("scan").auto = false
  fire("AUCTION_HOUSE_SHOW")
  if Enum.PlayerInteractionType then fire("PLAYER_INTERACTION_MANAGER_FRAME_SHOW", Enum.PlayerInteractionType.Auctioneer) end
  money = money - 20; fire("PLAYER_MONEY")
  fire("AUCTION_HOUSE_CLOSED")
  if Enum.PlayerInteractionType then fire("PLAYER_INTERACTION_MANAGER_FRAME_HIDE", Enum.PlayerInteractionType.Auctioneer) end
  local last
  for _, r in ipairs(ns.Views.rows(GoldForeverDB, "money")) do if not last or r.t >= last.t then last = r end end
  assert(last and last.delta == "-20" and ("+" .. tostring(last.ctx) .. "+"):find("+auction+", 1, true) and not last.ctx:find("auctioneer"), "auction money ctx: " .. tostring(last and last.ctx))
  -- Given back, and both rows taken out again, so the rest of the session is as it was.
  money = money + 20; fire("PLAYER_MONEY")
  day.money = rows
  wait(10)
end
-- A scan at the auction house by itself unless the player switches it off; on by default (gf#394).
do
  local before = GoldForeverDB.lastReplicate
  fire("AUCTION_HOUSE_SHOW")
  wait(2)
  assert(GoldForeverDB.lastReplicate == before, "no scan by itself while Scan when I open is off")
  fire("AUCTION_HOUSE_CLOSED")
  ns.settings("scan").auto = true
end
fire("AUCTION_HOUSE_SHOW")
fire("REPLICATE_ITEM_LIST_UPDATE")
wait(70)
do -- the scan's market names the realm on WoW: Forever, the connected group on retail
  local scan = GoldForeverDB.scans[#GoldForeverDB.scans]
  local want = INTERFACE >= 110000 and "-AnotherRealm-" or "-Classic Beta PvE 2-"
  assert(scan and scan.market and scan.market:find(want, 1, true), "scan market: " .. tostring(scan and scan.market))
  -- D1: rows grouped by time-left band too: the two Linen auctions at one price, in two bands.
  local rows = table.concat(scan.rows or {}, ";")
  assert(rows:find("2589,100,5,1,0", 1, true) and rows:find("2589,100,10,1,3", 1, true), "scan rows with time left: " .. rows)
  assert(scan.bands == 0, "the scan says its bands start at 0")
  -- Retail records each distinct item's class and stack; WoW: Forever's scan keeps its shape.
  if INTERFACE >= 110000 then
    local items = table.concat(scan.items or {}, ";")
    assert(items == "2589,7,5,1000;14047,7,5,", "retail scan items: " .. items)
  else
    assert(scan.items == nil, "a WoW: Forever scan records no items")
  end
end
SlashCmdList.GOLDFOREVER("scan")
C_Background.GetThing()
SlashCmdList.GOLDFOREVER("legacy")
-- Legacy is WoW: Forever's own: read there, never on retail.
if INTERFACE >= 110000 then
  assert(not (GoldForeverDB.account and (GoldForeverDB.account.legacy or GoldForeverDB.account.legacyTreeSearch)), "no Legacy read on retail")
else
  assert(GoldForeverDB.account and GoldForeverDB.account.legacy and GoldForeverDB.account.legacy.renown == 16, "Legacy read on WoW: Forever")
end
-- A claim code from the site, typed on this character (security review finding 4).
SlashCmdList.GOLDFOREVER("claim bcdf-2345")
C_Background.GetThing()
wait(60)
-- Appraiser: a scan of the character's market, then two loot windows.
table.insert(GoldForeverDB.scans, { t = 1792520000, kind = "full", market = "EU-Classic Beta PvE 2-" .. side, rows = { "2589,40,100,10;2589,50,200,5;2934,500,3,1" } })
ns.scanVersion = (ns.scanVersion or 0) + 1
GoldForeverDB.catalogue.items[2589] = "Linen Cloth,1,5,7,5,20,13,0,132889"
GoldForeverDB.settings.appraiser = nil
appraiserCommands = true
SlashCmdList.GOLDFOREVER("reset")
xpcur = 2900; fire("PLAYER_XP_UPDATE")
slots = { { kind = 2, sources = { "Creature-0-4620-0-12-1922-000F", 50 } }, { kind = 1, link = "|Hitem:2589::::::::30|h[Linen]|h", qty = 3, sources = { "Creature-0-4620-0-12-1922-000F", 3 } } }
-- The coin reaches the purse before its slot reports cleared: it is still this window's.
fire("LOOT_READY") money = money + 50; fire("PLAYER_MONEY") fire("LOOT_SLOT_CLEARED", 1) fire("LOOT_SLOT_CLEARED", 2) fire("LOOT_CLOSED")
clock = clock + 120
bagFree = 8; fire("BAG_UPDATE_DELAYED")
xpcur = 3300; fire("PLAYER_XP_UPDATE")
slots = { { kind = 1, link = "|Hitem:2934::::::::30|h[Light Leather]|h", qty = 2, sources = { "Creature-0-4620-0-12-1922-000G", 2 } } }
fire("LOOT_READY") fire("LOOT_SLOT_CLEARED", 1) fire("LOOT_CLOSED")
-- A blue drop: a big-drop alert.
raidNotices = {}
RaidWarningFrame = {}; function RaidNotice_AddMessage(_, text) table.insert(raidNotices, text) end
GoldForeverDB.catalogue.items[271206] = "Leftover Abomination Skin,3,20,4,1,1,687,1,132687,15,INVTYPE_CHEST"
GoldForeverDB.catalogue.tooltips[271206] = "Leftover Abomination Skin"
GoldForeverDB.catalogue.items[251962] = "Violet Sash,2,36,4,1,1,1585,1,132493,0,INVTYPE_WAIST"
GoldForeverDB.catalogue.items[11137] = "Vision Dust,1,40,7,12,20,1,0,132858"
table.insert(GoldForeverDB.scans, { t = 1792520100, kind = "full", market = "EU-Classic Beta PvE 2-" .. side,
  rows = { "2589,40,100,10;2589,50,200,5;2934,500,3,1;11137,2850,40,8;11135,3851,10,2;11139,25743,2,2" } })
ns.scanVersion = (ns.scanVersion or 0) + 1
slots = { { kind = 1, link = "|Hitem:271206::::::::30|h[Skin]|h", qty = 1, sources = { "Creature-0-4620-0-12-1922-000H", 1 } } }
fire("LOOT_READY") fire("LOOT_SLOT_CLEARED", 1) fire("LOOT_CLOSED")
seen("BIG DROP ", tostring(raidNotices[1]), "Big drop: Leftover Abomination Skin - 6s 87c")
GameTooltip.lines = {}
for _, h in ipairs(itemTooltipHooks) do h(GameTooltip, { id = 251962 }) end
-- The price block (gf#360): what a vendor pays, and disenchanting one (on Shift, held here).
seen("SASH TOOLTIP ", table.concat(GameTooltip.lines, " / "), "|cffe0ac45Gold Forever|r Vendor → 15s 85c / Disenchant → 53s 66c", "|cffe0ac45Gold Forever|r Vendor → 15s 85c") -- no disenchant value on retail: the table is the classic one
bagsFull = true
-- Where the merchant window has no junk button of its own (WoW: Forever), a Sell junk button on it sells
-- junk with Blizzard's own call: the first press says what, the second sells, once. No window opens
-- beside the merchant: the loot advisor is gone (addon#77).
local sold = 0
MerchantFrame = widget({ shown = true, children = {} })
function MerchantFrame:IsShown() return true end
C_MerchantFrame = { GetNumJunkItems = function() return 3 end, IsSellAllJunkEnabled = function() return true end,
  SellAllJunkItems = function() sold = sold + 1 end }
fire("MERCHANT_SHOW")
for _, f in ipairs(frames) do assert(f.name ~= "GoldForeverAdvisor", "no loot window at the merchant") end
do
  local sell = ns.SellJunk.button()
  assert(sell and sell:IsShown() and (sell.label:GetText()):find("Sell junk: 3 items", 1, true), "Sell junk shows: " .. tostring(sell and sell.label:GetText()))
  assert(sell.parent == MerchantFrame, "on the merchant window")
  sell.scripts.OnClick(sell)
  assert(sold == 0 and (sell.label:GetText()):find("Press again", 1, true), "the first press only asks")
  sell.scripts.OnClick(sell)
  assert(sold == 1, "the second press sells")
  -- A client whose merchant window has Blizzard's own button: none of ours.
  MerchantSellAllJunkButton = widget()
  fire("BAG_UPDATE_DELAYED")
  assert(not sell:IsShown(), "no second junk button beside Blizzard's")
  MerchantSellAllJunkButton = nil
  fire("BAG_UPDATE_DELAYED")
  assert(sell:IsShown(), "back with junk to sell")
  fire("MERCHANT_CLOSED")
  assert(not sell:IsShown(), "gone when the merchant closes")
end
MerchantFrame, C_MerchantFrame = nil, nil
-- A rare on a nameplate: announced once, recorded, never marked by itself: the live client blocks
-- SetRaidTarget from an event handler (owner, 2026-11-08), so the stand-in refuses it outside a typed
-- command; "/gf mark" sets the skull.
raidNotices = {}
marks = {}
function UnitClassification(u) return u == "nameplate3" and "rareelite" or "normal" end
function UnitIsDead() return false end
function IsInGroup() return false end
function GetRaidTargetIndex(u) return marks[u] end
function SetRaidTarget(u, i) marks[u] = i end
local unitGUID = UnitGUID
UnitGUID = function(u) if u == "nameplate3" then return "Creature-0-4620-0-12-947-0000ABC1" end return unitGUID(u) end
UnitExists = function(u) return u == "npc" or u == "target" or u == "nameplate3" end
fire("NAME_PLATE_UNIT_ADDED", "nameplate3")
fire("NAME_PLATE_UNIT_ADDED", "nameplate3")
seen("RARE ", tostring(raidNotices[1]) .. " | notices " .. #raidNotices .. " | skull " .. tostring(marks.nameplate3), "Rare: Testchar (12 elite) near 41.2, 67.9 · /gf mark to skull it | notices 1 | skull nil", "nil | notices 0 | skull nil")
assert(marks.nameplate3 == nil, "a rare seen is never marked by an event")
-- Off on retail for now: its cities' minimap markers made the announcer fire on ordinary NPCs (2026-10-22).
if INTERFACE >= 110000 then
  assert(#raidNotices == 0, "retail: no rare notice")
else
  assert(#raidNotices == 1, "WoW: Forever: the rare is announced once")
  -- Typed: the latest rare, still on its nameplate, gets the skull.
  SlashCmdList.GOLDFOREVER("mark")
  assert(marks.nameplate3 == 8, "/gf mark skulls the rare: " .. tostring(marks.nameplate3))
end
-- A value the client keeps secret (newer clients): anything but type() and issecretvalue() on it fails,
-- as in game: reading it as text, comparing it, indexing it, counting it, doing sums with it.
local function secretValue()
  local function refuse() error("attempt to use a secret value", 2) end
  return setmetatable({}, { __tostring = refuse, __concat = refuse, __eq = refuse, __lt = refuse, __le = refuse,
    __index = refuse, __newindex = refuse, __len = refuse, __call = refuse, __unm = refuse,
    __add = refuse, __sub = refuse, __mul = refuse, __div = refuse, __mod = refuse, __pow = refuse })
end
assert(not pcall(function() return secretValue().find end) and not pcall(function() return secretValue() < 1 end), "a secret refuses use")
-- A marker the client keeps secret: never read; the new spawn is announced and recorded as any other.
do
  local SECRET = secretValue()
  function issecretvalue(v) return rawequal(v, SECRET) end
  local index = GetRaidTargetIndex
  GetRaidTargetIndex = function() return SECRET end
  UnitGUID = function(u) if u == "nameplate3" then return "Creature-0-4620-0-12-947-0000ABC9" end return unitGUID(u) end
  marks.nameplate3 = nil
  fire("NAME_PLATE_UNIT_ADDED", "nameplate3")
  assert(marks.nameplate3 == nil, "never marked by an event")
  GetRaidTargetIndex = index
  issecretvalue = nil
end
-- A unit whose identity the client keeps secret (GUID, name, creature type): nothing read, nothing
-- recorded, no error (the errors table is checked at the end of the run).
do
  local SECRET = secretValue()
  function issecretvalue(v) return rawequal(v, SECRET) end
  local guid, name, kind = UnitGUID, UnitName, UnitCreatureType
  UnitGUID = function(u) if u == "nameplate3" or u == "npc" then return SECRET end return guid(u) end
  UnitName = function(u) if u == "nameplate3" then return SECRET end return name(u) end
  UnitCreatureType = function(u) if u == "nameplate3" then return SECRET end return kind(u) end
  local notices = #raidNotices
  fire("NAME_PLATE_UNIT_ADDED", "nameplate3")
  fire("PLAYER_TARGET_CHANGED")
  assert(#raidNotices == notices, "no alert for a unit the client keeps secret")
  for _, h in ipairs(tooltipHooks) do h(nil, { guid = SECRET, lines = { { leftText = SECRET } } }) end
  for _, h in ipairs(tooltipHooks) do h(nil, { guid = "GameObject-0-4620-0-12-180683-000D", lines = { { leftText = SECRET } } }) end
  assert(GoldForeverDB.catalogue.objects[180683] == nil, "no object named from a secret line")
  fire("UNIT_SPELLCAST_SENT", "player", SECRET, "Cast-10", 2366)
  UnitGUID, UnitName, UnitCreatureType = guid, name, kind
  issecretvalue = nil
end
-- A mob whose name is secret but whose GUID is not: recorded without a name, no error; out of combat
-- the readable name fills the row.
do
  local SECRET = secretValue()
  function issecretvalue(v) return rawequal(v, SECRET) end
  local guid, name = UnitGUID, UnitName
  UnitGUID = function(u) if u == "nameplate3" then return "Creature-0-4620-0-12-61234-0000ABD1" end return guid(u) end
  UnitName = function(u) if u == "nameplate3" then return SECRET end return name(u) end
  fireNow("PLAYER_REGEN_DISABLED")
  fire("NAME_PLATE_UNIT_ADDED", "nameplate3")
  local row = GoldForeverDB.catalogue.npcs[61234]
  assert(row and row:find("^,"), "a secret name is not written: " .. tostring(row))
  UnitName = function(u) if u == "nameplate3" then return "Ashfang Prowler" end return name(u) end
  fire("PLAYER_REGEN_ENABLED")
  row = GoldForeverDB.catalogue.npcs[61234]
  assert(row and row:find("^Ashfang Prowler,"), "the readable name fills the row: " .. tostring(row))
  UnitGUID, UnitName = guid, name
  issecretvalue = nil
end
-- A warlock's demon on its nameplate (addon#100): WoW: Forever gives it a Creature- GUID and the name its
-- player chose. A unit a player controls records nothing; the same creature no player controls does.
do
  local guid, name, classification = UnitGUID, UnitName, UnitClassification
  local demon = { nameplate3 = { "Creature-0-4620-0-12-416-0000ABE1", "Garuri", true } }
  UnitGUID = function(u) return demon[u] and demon[u][1] or guid(u) end
  UnitName = function(u) if demon[u] then return demon[u][2] end return name(u) end
  UnitClassification = function() return "normal" end
  function UnitPlayerControlled(u) return demon[u] ~= nil and demon[u][3] end
  fire("NAME_PLATE_UNIT_ADDED", "nameplate3")
  assert(GoldForeverDB.catalogue.npcs[416] == nil, "a demon a player controls is no npc: " .. tostring(GoldForeverDB.catalogue.npcs[416]))
  demon.nameplate3 = { "Creature-0-4620-0-12-416-0000ABE2", "Imp", false }
  fire("NAME_PLATE_UNIT_ADDED", "nameplate3")
  local row = GoldForeverDB.catalogue.npcs[416]
  assert(row and row:find("^Imp,"), "an Imp no player controls is recorded: " .. tostring(row))
  GoldForeverDB.catalogue.npcs[416] = nil -- the save stays the one the goldens hold
  UnitGUID, UnitName, UnitClassification, UnitPlayerControlled = guid, name, classification, nil
end
-- "Tell my party": nothing in chat while it is off (the default); on and in a party, one line a spawn.
do
  local said = {}
  function SendChatMessage(text, channel) said[#said + 1] = channel .. ": " .. text end
  assert(#said == 0, "nothing sent with it off")
  ns.settings("rares", { announce = true, mark = true }).party = true
  IsInGroup = function() return true end
  function UnitIsGroupLeader() return false end
  function UnitIsGroupAssistant() return false end
  IsInRaid = function() return false end
  UnitGUID = function(u) if u == "nameplate3" then return "Creature-0-4620-0-12-947-0000ABC2" end return unitGUID(u) end
  fire("NAME_PLATE_UNIT_ADDED", "nameplate3")
  fire("NAME_PLATE_UNIT_ADDED", "nameplate3")
  if INTERFACE < 110000 then
    assert(#said == 1 and said[1]:find("^PARTY: %[Gold Forever%] Rare: "), "one party line for the new spawn: " .. tostring(said[1]))
  else
    assert(#said == 0, "retail: rare alerts are off, nothing told")
  end
  ns.settings("rares", { announce = true, mark = true }).party = nil
  IsInGroup = function() return false end
end
-- The craft list at the auction house: Bolt of Linen Cloth from 2 Linen, Bolts selling at 2s.
table.insert(GoldForeverDB.scans, { t = 1792520200, kind = "full", market = "EU-Classic Beta PvE 2-" .. side,
  rows = { "2589,40,100,10;2589,50,200,5;2996,200,20,4;2934,500,3,1" } })
ns.scanVersion = (ns.scanVersion or 0) + 1
GoldForeverDB.catalogue.items[2996] = "Bolt of Linen Cloth,1,10,7,5,10,25,0,132890"
GoldForeverDB.catalogue.tooltips[2996] = "Bolt of Linen Cloth"
fire("AUCTION_HOUSE_SHOW")
-- The crafting strip: beside the profession window, the selected recipe's cost, sale and profit.
do
  ProfessionsFrame = widget()
  -- The game's window chosen over Gold Forever: Professions' own, as the strip docks beside it.
  ns.settings("professions", {}).blizzard = true
  fire("TRADE_SKILL_SHOW")
  ns.CraftingStrip.select(2963)
  local title = ns.CraftingStrip.shown()
  assert(title and title:find("Bolt of Linen Cloth", 1, true), "the strip names the recipe's item: " .. tostring(title))
  -- Docked right of the window, clear of the buttons that stick out past its edge (addon#93).
  local dock = anchor(ns.CraftingStrip.frame(), "TOPLEFT")
  assert(dock and dock[2] == ProfessionsFrame and dock[3] == "TOPRIGHT" and dock[4] >= 46 and dock[5] == 0,
    "the strip docks clear of the window's right edge: " .. tostring(dock and dock[4]))
  assert(ns.CraftingStrip.row(3) ~= "" and not ns.CraftingStrip.row(2):find("random", 1, true), "a fixed result keeps its sale and profit: " .. ns.CraftingStrip.row(2))
  -- A random result (Wild Experimentation): its output is a recipe item of its own name, never priced.
  -- It says so instead of an unknown sale and profit, and still costs its reagents.
  do
    local values = { strsplit(",", GoldForeverDB.catalogue.recipes[2963]) }
    local cols = ns.Encode.columns(GoldForeverDB.fields.recipe)
    -- The client gives the 20 herbs it takes as the count (addon#65): never the title's.
    values[cols.output], values[cols.min], values[cols.max] = "99995", "20", "20"
    GoldForeverDB.catalogue.recipes[99996] = table.concat(values, ",")
    GoldForeverDB.catalogue.items[99995] = "Wild Experimentation,3,1,9,6,1,0,0,413574"
    ns.CraftingStrip.select(99996)
    local sale = ns.CraftingStrip.row(2)
    assert(sale:find("random", 1, true) and not sale:find("unknown", 1, true), "the sale says the result is random: " .. sale)
    assert(ns.CraftingStrip.row(3) == "" and ns.CraftingStrip.row(4) == "", "no profit or margin: " .. ns.CraftingStrip.row(3))
    assert(not ns.CraftingStrip.row(1):find("unknown", 1, true), "the reagents' cost: " .. ns.CraftingStrip.row(1))
    local title = ns.CraftingStrip.shown()
    assert(title:find("Wild Experimentation", 1, true) and not title:find("20x", 1, true), "no count on a random result: " .. title)
    -- A slot of your choice of reagent (any of several herbs, "a/b*n" in the catalogue): one line, "any
    -- of", the cheapest first and priced at it; the queue needs that choice, not every one.
    values[cols.reagents] = "2934/2589*20"
    GoldForeverDB.catalogue.recipes[99996] = table.concat(values, ",")
    local stock = ns.me().bags.items
    local function choice(held)
      ns.me().bags.items = held and "2589*20+2934*20" or ""
      ns.CraftingStrip.select(99996)
    end
    choice(false)
    local line = ns.CraftingStrip.line(1)
    assert(line:sub(1, #("20x any of: " .. ns.itemName(2589) .. ", ")) == "20x any of: " .. ns.itemName(2589) .. ", " and ns.CraftingStrip.line(2) == "", "one line for the choice, cheapest first: " .. line)
    assert(ns.CraftingStrip.frame().lines[1].value:GetText():find("AH", 1, true), "priced at the auction house")
    -- The lines wrap at the strip's width, each below the last; one without a price spans the strip.
    local strip = ns.CraftingStrip.frame()
    local below = anchor(strip.lines[2].name, "TOPLEFT")
    assert(below and below[2] == strip.lines[1].name and below[3] == "BOTTOMLEFT", "a line sits below the one before it")
    local queue = ns.settings("crafting").queue
    ns.settings("crafting").queue = { { recipe = 99996, count = 2 } }
    local needs = ns.queueNeeds()
    assert(needs[2589] == 40 and needs[2934] == nil, "the queue needs the cheapest choice: " .. tostring(needs[2589]) .. " " .. tostring(needs[2934]))
    ns.settings("crafting").queue = queue
    choice(true)
    assert(ns.CraftingStrip.line(1):find(T("Nothing: your bags and bank hold it all."), 1, true), "nothing to buy: " .. ns.CraftingStrip.line(1))
    assert(width(strip.lines[1].name) == width(strip.note), "the line without a price spans the strip: " .. tostring(width(strip.lines[1].name)))
    ns.me().bags.items = stock
    GoldForeverDB.catalogue.recipes[99996], GoldForeverDB.catalogue.items[99995] = nil, nil
  end
  fire("TRADE_SKILL_CLOSE")
  assert(not ns.CraftingStrip.shown(), "and closes with the window")
  -- Another profession's window next, showing a recipe of its own: that one, not the last window's
  -- (review B-27). Opened as TRADE_SKILL_SHOW opens it, without the recipe read the event also starts.
  ProfessionsFrame = widget({ CraftingPage = { SchematicForm = { GetRecipeInfo = function() return { recipeID = 99999 } end } } })
  ns.CraftingStrip.open()
  title = ns.CraftingStrip.shown()
  assert(title and not title:find("Bolt of Linen Cloth", 1, true), "the strip follows the window's own recipe: " .. tostring(title))
  -- Eight reagents to buy and six lines: five, then how many more (review C-28).
  do
    local values = { strsplit(",", GoldForeverDB.catalogue.recipes[2963]) }
    local many = {}
    for i = 1, 8 do many[i] = (40000 + i) .. "*1" end
    values[ns.Encode.columns(GoldForeverDB.fields.recipe).reagents] = table.concat(many, "+")
    GoldForeverDB.catalogue.recipes[99997] = table.concat(values, ",")
    ns.CraftingStrip.select(99997)
    local last = ns.CraftingStrip.line(6)
    assert(ns.CraftingStrip.line(5):find("1x ", 1, true) and last and last:find("+3 more", 1, true), "the last line says how many more: " .. tostring(last))
    GoldForeverDB.catalogue.recipes[99997] = nil
  end
  -- Dragged out of the way of another addon's window: kept where it was left, the next window too.
  do
    local strip = ns.CraftingStrip.frame()
    strip.GetPoint = function() return "TOPLEFT", UIParent, "BOTTOMLEFT", 300, 500 end
    strip:GetScript("OnDragStop")(strip)
    strip.GetPoint = nil
    fireNow("TRADE_SKILL_CLOSE")
    ns.CraftingStrip.open()
    local at = anchor(ns.CraftingStrip.frame(), "TOPLEFT")
    assert(at and at[2] == UIParent and at[3] == "BOTTOMLEFT" and at[4] == 300 and at[5] == 500,
      "the strip stays where it was dragged: " .. tostring(at and at[3]))
    -- Its X turns it off, and chat says where it comes back on.
    local said, saved = {}, print
    function print(...) said[#said + 1] = table.concat({...}, " ") end
    strip.close:GetScript("OnClick")(strip.close)
    print = saved
    assert(not ns.CraftingStrip.shown(), "the X closes the strip")
    assert(ns.settings("crafting").strip == false, "and turns it off")
    assert(said[1] and said[1]:find(T("Crafting strip off: turn it back on in Settings > Modules."), 1, true),
      "chat says where to turn it back on: " .. tostring(said[1]))
    ns.CraftingStrip.open()
    assert(not ns.CraftingStrip.shown(), "the next profession window opens without it")
    ns.settings("crafting").strip, ns.settings("crafting").point = nil, nil
  end
  fireNow("TRADE_SKILL_CLOSE")
  -- Gold Forever: Professions (design 018), loaded at the first profession opened: our window in place of the
  -- game's, which stays open out of sight (crafting needs its session); the strip stands aside. Its
  -- "Blizzard window" button brings the game's back, and the choice is kept.
  do
    local alpha = 1
    ProfessionsFrame = widget({ SetAlpha = function(_, a) alpha = a end, GetAlpha = function() return alpha end })
    ns.settings("professions", {}).blizzard = false
    -- The client lists the professions' spells under General (GetProfessionInfo gives none): Tailoring,
    -- Disenchant and Enchanting, by their known IDs.
    local general = SPELLBOOK.general
    SPELLBOOK.general = { 6603, 3908, 13262, 7411 }
    fire("TRADE_SKILL_SHOW")
    local PW = ns.ProfessionWindow
    assert(PW and PW.shown(), "a profession opens our window")
    -- The column of tabs (addon#106, #109): the Overview, then the professions that open a window, the open one
    -- marked; Disenchant is a button on the Overview, not a tab.
    local Row = ns.ProfessionsTabRow
    local function tabs()
      local k = {}
      for _, t in ipairs(Row.built() or {}) do k[#k + 1] = tostring(t.key) .. (t.current and "*" or "") end
      return table.concat(k, " ")
    end
    local function spells()
      local k = {}
      for _, t in ipairs(Row.spellsBuilt() or {}) do k[#k + 1] = tostring(t.key) end
      return table.concat(k, " ")
    end
    assert(tabs() == "overview 3908* 7411", "the tabs, Tailoring shown: " .. tabs())
    assert(spells() == "13262" and not Row.spellsFrame():IsShown(), "Disenchant's button, not on the profession's page: " .. spells())
    assert(Row.frame():IsShown(), "the row under the window")
    -- The Overview tab: the overview in the window, the row still there; Tailoring's tab back to it, not cast
    -- again (which would close it).
    local buttons = Row.buttons()
    buttons[1]:GetScript("OnClick")(buttons[1])
    assert(ns.ProfessionsOverview.shown() and tabs() == "overview* 3908 7411", "the Overview tab: " .. tabs())
    assert(Row.spellsFrame():IsShown(), "Disenchant's button on the Overview")
    assert(not PW.frame().content:IsShown() and PW.frame().overviewPage:IsShown(), "the overview's page in place of the profession's")
    buttons[2]:GetScript("PreClick")(buttons[2])
    buttons[2]:GetScript("PostClick")(buttons[2])
    assert(PW.page() == "profession" and tabs() == "overview 3908* 7411", "the open profession's tab shows it again: " .. tabs())
    assert(not Row.spellsFrame():IsShown(), "the Overview's buttons go with it")
    -- The tabs a column inside the window's left edge (addon#107), one under the other; the window's pages
    -- right of it.
    local second = anchor(buttons[2], "TOPLEFT")
    assert(second and second[2] == 0 and second[3] < 0, "the second tab under the first: " .. tostring(second and second[3]))
    local content = anchor(PW.frame().content, "TOPLEFT")
    assert(content and content[2] == ns.ProfessionsKit.RAIL, "the profession's page right of the column")
    -- The window is not dragged in combat, when the column over it could not follow it (addon#109).
    local win, moved = PW.frame(), 0
    win.StartMoving = function() moved = moved + 1 end
    InCombatLockdown = function() return true end
    win:GetScript("OnDragStart")(win)
    assert(moved == 0, "not dragged in combat")
    InCombatLockdown = nil
    fireNow("PLAYER_REGEN_ENABLED")
    win:GetScript("OnDragStart")(win)
    assert(moved == 1, "dragged out of combat")
    local stopped = 0
    win.StopMovingOrSizing = function() stopped = stopped + 1 end
    fireNow("PLAYER_REGEN_DISABLED")
    assert(stopped == 1, "a drag the fight starts during ends there")
    fireNow("PLAYER_REGEN_ENABLED")
    win.StartMoving, win.StopMovingOrSizing = nil, nil
    ns.settings("professions").places.window.point = nil -- where the stand-in "dropped" it: not the golden save's
    -- A spell learned in combat: the buttons stay as they were until the fight ends, then are built again.
    InCombatLockdown = function() return true end
    SPELLBOOK.general = { 6603, 3908, 13262, 7411, 2580, 2259 }
    fire("SPELLS_CHANGED")
    assert(tabs() == "overview 3908* 7411" and spells() == "13262", "in combat the buttons stay: " .. tabs() .. "; " .. spells())
    InCombatLockdown = nil
    fireNow("PLAYER_REGEN_ENABLED")
    assert(tabs() == "overview 3908* 7411 2259", "built again when the fight ends, Alchemy a tab: " .. tabs())
    assert(spells() == "13262 2580", "Find Minerals a button on the Overview, last: " .. spells())
    assert(alpha == 0, "the game's window out of sight: " .. tostring(alpha))
    assert(not ns.CraftingStrip.shown(), "the strip stands aside")
    local names = {}
    for _, line in ipairs(PW.lines()) do
      if line.recipe then names[#names + 1] = line.recipe.name end
    end
    assert(table.concat(names, ", "):find("Bolt of Linen", 1, true), "the recipes listed: " .. table.concat(names, ", "))
    -- A recipe added to the shopping list with its amount: its materials there.
    PW.choose(2963)
    local d = PW.frame().detail
    -- Icons from the client: none, and no error, where it has no icon call; a reagent's when it has.
    assert(not d.reagents[1].icon:IsShown(), "no icon call, no reagent icon")
    C_Item.GetItemIconByID = function() return 132889 end
    PW.redraw()
    assert(d.reagents[1].icon:IsShown() and d.icon:IsShown(), "the reagent's icon and the craft's from the client")
    -- Each stands for its item, for its tooltip (addon#114): Linen, and Bolt of Linen made by recipe 2963.
    assert(d.reagents[1].icon.item == 2589 and d.reagents[1].icon:IsMouseEnabled(), "the reagent's icon: Linen's tooltip")
    assert(d.icon.item == 2996 and d.icon.spell == 2963, "the craft's icon: Bolt of Linen's tooltip: " .. tostring(d.icon.item))
    C_Item.GetItemIconByID = nil
    PW.redraw()
    -- Create all (addon#107): the client gives no count, the bags' 5 Linen make 2 of 2 a craft.
    local function createAll() return d.createAll.label:GetText() end
    assert(createAll() == string.format(T("Create all (%d)"), 0), "no Linen, none: " .. createAll())
    local itemCount = C_Item.GetItemCount
    C_Item.GetItemCount = function(id, bank) if id == 2589 then return 5 end return itemCount(id, bank) end
    PW.redraw()
    assert(createAll() == string.format(T("Create all (%d)"), 2), "5 Linen in the bags make 2: " .. createAll())
    -- The list shows what each makes now (addon#112): Bolt of Linen x2.
    local listed
    for _, row in ipairs(PW.frame().rows) do
      if row.recipe and row.recipe.id == 2963 then listed = row.name:GetText():gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "") end
    end
    assert(listed and listed:find("Bolt of Linen x2", 1, true), "the list's count: " .. tostring(listed))
    -- An enchant (addon#109) makes no item: the catalogue records no output. Its reagents, their cost and Create
    -- all as any recipe's; "-" for the sale and the profit it has none of.
    do
      local values = { strsplit(",", GoldForeverDB.catalogue.recipes[2963]) }
      local cols = ns.Encode.columns(GoldForeverDB.fields.recipe)
      values[cols.output], values[cols.reagents] = "", "2589*2"
      GoldForeverDB.catalogue.recipes[13836] = table.concat(values, ",")
      local api = C_TradeSkillUI
      C_TradeSkillUI = setmetatable({ GetAllRecipeIDs = function() return { 2963, 13836 } end,
        GetRecipeInfo = function(id) return { learned = true, name = id == 13836 and "Enchant Boots - Stamina" or "Bolt of Linen" } end }, { __index = api })
      PW.refresh()
      PW.choose(13836)
      local plain = function(t) return (t:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")) end
      assert(plain(d.reagents[1][1]:GetText()) == plain(ns.itemName(2589)) and plain(d.reagents[1][2]:GetText()) == "5/2",
        "the enchant's reagent, the bags' 5 over the 2 needed (addon#112): " .. d.reagents[1][1]:GetText() .. " " .. d.reagents[1][2]:GetText())
      assert(d.reagents[1][3]:GetText() == "5" and d.reagents[1][4]:GetText() == "0", "in the bags and the bank")
      assert(not plain(d.sums[1][2]:GetText()):find(T("unknown"), 1, true) and d.sums[1][2]:GetText() ~= "", "its cost: " .. d.sums[1][2]:GetText())
      assert(plain(d.sums[2][2]:GetText()) == "-" and plain(d.sums[3][2]:GetText()) == "-",
        "no item to sell: - for the sale and the profit: " .. d.sums[2][2]:GetText() .. " / " .. d.sums[3][2]:GetText())
      assert(createAll() == string.format(T("Create all (%d)"), 2), "Create all from the bags: " .. createAll())
      -- The enchant's target (addon#111): an item to enchant under its reagents, as the game's own window has it.
      local slot = d.target
      local keepBags, keepInstant, keepGuid = C_Container, C_Item.GetItemInfoInstant, C_Item.GetItemGUID
      local BOOTS = "|cff1eff00|Hitem:2309::::::::30|h[Handstitched Leather Boots]|h|r"
      local OLD_BOOTS = "|cff1eff00|Hitem:2309:911:::::::30|h[Handstitched Leather Boots]|h|r"
      local VEST = "|cff1eff00|Hitem:2470::::::::30|h[Reinforced Leather Vest]|h|r"
      local bag = { { itemID = 2470, hyperlink = VEST }, { itemID = 2309, hyperlink = OLD_BOOTS }, { itemID = 2309, hyperlink = BOOTS } }
      local WORN = { [2309] = "INVTYPE_FEET", [2470] = "INVTYPE_CHEST" }
      C_Container = setmetatable({ GetContainerNumSlots = function(b) return b == 0 and 3 or 0 end,
        GetContainerItemInfo = function(b, s) return b == 0 and bag[s] or nil end }, { __index = keepBags })
      C_Item.GetItemInfoInstant = function(id) return id, "", "", WORN[id] or "", 134581 end
      C_Item.GetItemGUID = function(at) local i = at.bag == 0 and bag[at.slot] return i and ("Item-" .. i.itemID .. "-" .. at.slot) end
      ItemLocation = { CreateFromBagAndSlot = function(_, b, s) return { bag = b, slot = s } end }
      local cast = {}
      C_TradeSkillUI.CraftRecipe = function(id, n) cast[#cast + 1] = "recipe " .. id .. " x" .. n end
      C_TradeSkillUI.CraftEnchant = function(id, n, _, at) cast[#cast + 1] = "enchant " .. id .. " x" .. n .. " on " .. at.bag .. ":" .. at.slot end
      -- Stopped at once (its bar lingers, the batch does not), with no timers run: none records these bags.
      local function endBatch()
        fireNow("UNIT_SPELLCAST_INTERRUPTED", "player", "Cast-1", 13836)
      end
      PW.refresh()
      assert(slot:IsShown(), "an enchant's detail shows the item to enchant")
      -- Suggested, greyed: the boots with no enchant, not the enchanted pair nor the vest.
      assert(slot.icon:IsShown() and slot.shows == "suggested", "a suggestion, greyed: " .. tostring(slot.shows))
      assert(plain(slot.pick.text:GetText()):find("Handstitched Leather Boots", 1, true), "the boots suggested: " .. plain(slot.pick.text:GetText()))
      -- Not yet accepted: Create crafts as before, the game asks for the item.
      d.create:GetScript("OnClick")(d.create)
      assert(cast[1] == "recipe 13836 x1", "a suggestion is no target: " .. tostring(cast[1]))
      endBatch()
      -- A click on the slot accepts it: Create all casts on it, the batch bar counting as before.
      slot.button:GetScript("OnClick")(slot.button, "LeftButton")
      assert(slot.shows == "target", "accepted: no longer greyed")
      d.createAll:GetScript("OnClick")(d.createAll)
      assert(cast[2] == "enchant 13836 x2 on 0:3", "Create all onto the boots: " .. tostring(cast[2]))
      PW.drawCast()
      assert(PW.frame().cast.count:GetText() == string.format(T("%d / %d crafted"), 0, 2), "the batch bar: " .. tostring(PW.frame().cast.count:GetText()))
      endBatch()
      -- Kept for another boots enchant, let go for a chest one; a recipe that is no enchant shows no slot.
      C_TradeSkillUI = setmetatable({ GetAllRecipeIDs = function() return { 2963, 13836, 13890, 13917 } end,
        GetRecipeInfo = function(id) return { learned = true, name = ({ [13836] = "Enchant Boots - Stamina", [13890] = "Enchant Boots - Minor Speed",
          [13917] = "Enchant Chest - Superior Mana" })[id] or "Bolt of Linen" } end }, { __index = C_TradeSkillUI })
      PW.refresh()
      PW.choose(13890)
      assert(slot.shows == "target" and plain(slot.pick.text:GetText()):find("Handstitched", 1, true), "kept for another boots enchant")
      PW.choose(2963)
      assert(not slot:IsShown(), "no slot for a recipe that is no enchant")
      PW.choose(13917)
      assert(slot.shows == "suggested" and plain(slot.pick.text:GetText()):find("Reinforced Leather Vest", 1, true), "a chest enchant: the boots let go, the vest suggested")
      PW.choose(13836)
      -- Chosen from the bags: the enchanted pair, with a line that this replaces its enchant.
      slot.button:GetScript("OnClick")(slot.button, "RightButton")
      assert(slot.shows == "suggested" and slot.warning:GetText() == "", "a right-click clears it: the suggestion back")
      local rows = slot.pick.menu.rows
      assert(#rows >= 2 and rows[1].text:GetText():find("Handstitched", 1, true), "the bags' boots to choose from, both pairs")
      rows[1]:GetScript("OnClick")(rows[1])
      assert(slot.shows == "target" and plain(slot.warning:GetText()) == T("This replaces its enchant."), "the enchanted pair, warned: " .. plain(slot.warning:GetText()))
      -- Dropped on the slot: the vest does not fit and stays on the cursor; the boots do.
      local held = VEST
      GetCursorInfo = function() if held then return "item", tonumber(held:match("item:(%d+)")), held end end
      ClearCursor = function() held = nil end
      slot.button:GetScript("OnReceiveDrag")(slot.button)
      assert(held == VEST and plain(slot.warning:GetText()) ~= "", "the vest does not fit: still on the cursor, the target as it was")
      held = BOOTS
      slot.button:GetScript("OnReceiveDrag")(slot.button)
      assert(held == nil and slot.warning:GetText() == "", "the boots dropped: the target, the cursor empty: " .. tostring(held) .. " / " .. slot.warning:GetText())
      -- Out of the bags: let go.
      bag[3] = nil
      PW.refresh()
      assert(slot.shows == nil, "the boots gone from the bags: let go, and the enchanted pair never suggested")
      d.create:GetScript("OnClick")(d.create)
      assert(cast[#cast] == "recipe 13836 x1", "and Create asks again: " .. tostring(cast[#cast]))
      endBatch()
      GetCursorInfo, ClearCursor, ItemLocation = nil, nil, nil
      C_Container, C_Item.GetItemInfoInstant, C_Item.GetItemGUID = keepBags, keepInstant, keepGuid
      C_TradeSkillUI = api
      wait(2) -- the stopped batch's bar gone, the game's bags back
      PW.drawCast()
      GoldForeverDB.catalogue.recipes[13836] = nil
      PW.refresh()
      PW.choose(2963)
    end
    -- At the profession's maximum (addon#112): no strip, so the lists right under the skill bar and the window
    -- shorter; a batch in the bar's own row, the bar out of its way, so nothing moves. Below it, as before.
    do
      local w, base, child = PW.frame(), C_TradeSkillUI.GetBaseProfessionInfo, C_TradeSkillUI.GetChildProfessionInfo
      local function columnsTop() local a = anchor(w.listPanel, "TOPLEFT") return a and a[5] end
      local below, belowHeight = columnsTop(), heights[w]
      C_TradeSkillUI.GetBaseProfessionInfo = function() local b = base() b.skillLevel, b.maxSkillLevel = 300, 300 return b end
      C_TradeSkillUI.GetChildProfessionInfo = function() return {} end
      PW.refresh()
      assert(columnsTop() > below and columnsTop() == anchor(w.detail, "TOPLEFT")[5], "at 300/300 the lists and the detail move up: " .. columnsTop() .. " (was " .. below .. ")")
      assert(heights[w] == belowHeight - (columnsTop() - below), "the window shorter by as much: " .. tostring(heights[w]))
      local inBar = anchor(w.cast, "TOPLEFT")
      assert(inBar and inBar[2] == w.bar, "the batch bar in the skill bar's row")
      local craft = C_TradeSkillUI.CraftRecipe
      C_TradeSkillUI.CraftRecipe = function() end
      d.create:GetScript("OnClick")(d.create)
      PW.drawCast()
      assert(w.cast.bar:IsShown() and not w.bar:IsShown(), "crafting: the batch bar where the skill bar was")
      assert(columnsTop() == anchor(w.detail, "TOPLEFT")[5] and heights[w] == belowHeight - (columnsTop() - below), "nothing moved")
      fireNow("UNIT_SPELLCAST_INTERRUPTED", "player", "Cast-1", 2963)
      wait(2)
      PW.drawCast()
      assert(w.bar:IsShown() and not w.cast.bar:IsShown(), "done: the skill bar back")
      C_TradeSkillUI.GetBaseProfessionInfo, C_TradeSkillUI.GetChildProfessionInfo, C_TradeSkillUI.CraftRecipe = base, child, craft
      PW.refresh()
      assert(columnsTop() == below and heights[w] == belowHeight, "below the maximum: the layout as before")
      assert(anchor(w.cast, "TOPLEFT")[2] == w.bar and anchor(w.cast, "TOPLEFT")[3] == "BOTTOMLEFT", "the batch bar's line under the bar again")
    end
    -- A profession with no guide (addon#115: Smelting at 120 of 150): no path will come, so no strip and the
    -- compact layout of the maximum, the real skill and cap on the bar. Retail ships no planner data: as before.
    if ns.ProfessionsData then
      local w, base = PW.frame(), C_TradeSkillUI.GetBaseProfessionInfo
      local function columnsTop() local a = anchor(w.listPanel, "TOPLEFT") return a and a[5] end
      local guidedTop = columnsTop()
      assert(ns.ProfessionsView.guided(ns.ProfessionsData, 197) and not ns.ProfessionsView.guided(ns.ProfessionsData, 186), "Tailoring guided, Mining not")
      C_TradeSkillUI.GetBaseProfessionInfo = function() return { professionID = 186, professionName = "Mining", skillLevel = 120, maxSkillLevel = 150 } end
      PW.refresh()
      assert(not w.strip:IsShown(), "Smelting: no strip, so no path line nor + Next path step")
      assert(columnsTop() > guidedTop, "Smelting: the lists under the skill bar, as at the maximum")
      -- Below its maximum the skill bar stays while crafting (owner, 2026-12-19): the batch bar's line under it.
      assert(anchor(w.cast, "TOPLEFT")[2] == w.bar and anchor(w.cast, "TOPLEFT")[3] == "BOTTOMLEFT", "the batch bar's line under the skill bar")
      assert(not w.tabs.buttons[4]:IsShown(), "no Path tab")
      C_TradeSkillUI.GetBaseProfessionInfo = function() return { professionID = 186, professionName = "Mining", skillLevel = 300, maxSkillLevel = 300 } end
      PW.refresh()
      assert(anchor(w.cast, "TOPLEFT")[3] == "TOPLEFT", "Smelting at 300: the batch bar in the skill bar's row, as at any maximum")
      C_TradeSkillUI.GetBaseProfessionInfo = base
      PW.refresh()
      assert(columnsTop() == guidedTop, "a guided profession below its maximum: as before")
    end
    -- A path step's item not yet loaded by the client (addon#112: "item 11145" on the strip): the recipe's own name
    -- meanwhile, the item asked for, and the window drawn again when the client has it.
    do
      local Kit, keep = ns.ProfessionsKit, { C_Item.GetItemNameByID, C_Item.RequestLoadItemDataByID, C_Spell, PW.redraw, C_Item.GetItemInfo }
      local asked, loaded, redrawn = {}, false, 0
      C_Item.GetItemNameByID = function(id) return id == 11145 and loaded and "Runed Truesilver Rod" or nil end
      C_Item.GetItemInfo = function(id) if id ~= 11145 then return keep[5](id) end end
      local recipeInfo = C_TradeSkillUI.GetRecipeInfo
      C_TradeSkillUI.GetRecipeInfo = function(id) if id ~= 13702 then return recipeInfo(id) end end
      C_Item.RequestLoadItemDataByID = function(id) asked[#asked + 1] = id end
      C_Spell = setmetatable({ GetSpellName = function(id) return id == 13702 and "Runed Truesilver Rod" or nil end }, { __index = keep[3] })
      assert(Kit.stepName(13702, 11145, {}) == "Runed Truesilver Rod", "not loaded: the recipe's name: " .. Kit.stepName(13702, 11145, {}))
      assert(asked[1] == 11145, "the item asked for: " .. tostring(asked[1]))
      PW.redraw = function() redrawn = redrawn + 1 end
      fire("GET_ITEM_INFO_RECEIVED", 2589, true)
      assert(redrawn == 0, "another item's arrival draws nothing")
      loaded = true
      fire("GET_ITEM_INFO_RECEIVED", 11145, true)
      assert(redrawn == 1, "drawn again when it arrives: " .. redrawn)
      assert(Kit.stepName(13702, 11145, {}) == "Runed Truesilver Rod", "then its own name")
      C_Item.GetItemNameByID, C_Item.RequestLoadItemDataByID, C_Spell, PW.redraw, C_Item.GetItemInfo = keep[1], keep[2], keep[3], keep[4], keep[5]
      C_TradeSkillUI.GetRecipeInfo = recipeInfo
    end
    -- A craft cast outside a batch (addon#108): the batch bar as one of one, from its start to its stop.
    UnitCastingInfo = function() return "Bolt of Linen", nil, nil, GetTime() * 1000, GetTime() * 1000 + 2000, true, nil, nil, 2963 end
    fire("UNIT_SPELLCAST_START", "player", "Cast-1", 2963)
    local cast = PW.frame().cast
    local function batchBar()
      return table.concat({ tostring(cast.bar:IsShown()), cast.clock:GetText(), cast.name:GetText(), cast.count:GetText() }, " | ")
    end
    assert(batchBar() == "true | 00:02 | Bolt of Linen | " .. string.format(T("%d / %d crafted"), 0, 1), "the batch bar: " .. batchBar())
    fire("UNIT_SPELLCAST_STOP", "player", "Cast-1", 2963)
    assert(not cast.bar:IsShown(), "gone when the cast stops")
    -- The header stays filled through a craft (addon#107): Create keeps the title, the skill bar and the strip as
    -- they were, and a list update mid-craft that reads the profession nameless and its list empty (as the client
    -- does while it updates) changes none of them.
    local w = PW.frame()
    local function header()
      return table.concat({ w.heading:GetText(), w.bar.left:GetText(), tostring(w.strip:IsShown()), tostring(#PW.lines() > 0) }, " | ")
    end
    local steady = header()
    C_TradeSkillUI.CraftRecipe = function() end
    d.create:GetScript("OnClick")(d.create)
    assert(header() == steady, "Create keeps the header: " .. header() .. " (was " .. steady .. ")")
    local base, ids = C_TradeSkillUI.GetBaseProfessionInfo, C_TradeSkillUI.GetAllRecipeIDs
    C_TradeSkillUI.GetBaseProfessionInfo = function() return { professionID = 197 } end
    C_TradeSkillUI.GetAllRecipeIDs = function() return {} end
    fire("TRADE_SKILL_LIST_UPDATE")
    wait(1)
    assert(header() == steady, "a list update mid-craft keeps the header: " .. header() .. " (was " .. steady .. ")")
    C_TradeSkillUI.GetBaseProfessionInfo, C_TradeSkillUI.GetAllRecipeIDs = base, ids
    -- Ended by an interrupt, which the ledger does not record (a craft would change the golden save).
    fire("UNIT_SPELLCAST_INTERRUPTED", "player", "Cast-1", 2963)
    assert(header() == steady, "and once the craft ends: " .. header())
    -- The batch bar stays where the batch stopped for a moment, nothing crafted, then hides (addon#108).
    assert(cast.bar:IsShown() and cast.count:GetText() == string.format(T("%d / %d crafted"), 0, 1), "stopped, for a moment: " .. batchBar())
    wait(2)
    PW.drawCast()
    assert(not cast.bar:IsShown(), "then hidden: " .. batchBar())
    C_TradeSkillUI.CraftRecipe = nil
    UnitCastingInfo = nil
    C_Item.GetItemCount = itemCount
    PW.redraw()
    d.amount.box:SetText("3")
    d.amount.box:GetScript("OnEnterPressed")(d.amount.box)
    d.add:GetScript("OnClick")(d.add)
    local queued = ns.queueList()[1]
    assert(queued and queued.recipe == 2963 and queued.count == 3, "the craft listed with its amount: " .. tostring(queued and queued.count))
    ns.ProfessionsShoppingList.toggle()
    local material = ns.ProfessionsShoppingList.material(1):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")
    assert(material:find("6x " .. ns.itemName(2589), 1, true), "its materials, 3 crafts of 2: " .. material)
    -- The shopping list opens beside the window, not over it: its top left at the window's top right.
    local beside = anchor(ns.ProfessionsShoppingList.frame(), "TOPLEFT")
    assert(beside and beside[2] == PW.frame() and beside[3] == "TOPRIGHT" and beside[4] == 8 and beside[5] == 0,
      "the shopping list beside the profession window: " .. tostring(beside and beside[3]))
    ns.queueClear()
    ns.ProfessionsShoppingList.toggle()
    -- Where it was dragged to wins over beside the window.
    ns.settings("professions").places.shopping.point = { "CENTER", "CENTER", 10, 20 }
    ns.ProfessionsShoppingList.toggle()
    local dragged = anchor(ns.ProfessionsShoppingList.frame(), "CENTER")
    assert(dragged and dragged[4] == 10 and not anchor(ns.ProfessionsShoppingList.frame(), "TOPLEFT"), "dragged: where it was left")
    ns.ProfessionsShoppingList.toggle()
    ns.settings("professions").places.shopping.point = nil
    local f = PW.frame()
    local function plainText(t) return (t:GetText() or ""):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "") end
    if FLAVOUR == "retail" then
      -- No path in the data file: the strip says how to get one, and there is no Path tab.
      assert(f.strip:IsShown() and plainText(f.strip.text):find(T("No path yet: the Gold Forever companion brings your character's own."), 1, true),
        "no path: how to get one: " .. plainText(f.strip.text))
      assert(not f.tabs.buttons[4]:IsShown(), "no path: no Path tab")
    else
      -- On Forever, with no path in the data file, the addon works one out over frames (gf#436) on the
      -- session's own scan: the strip shows it, the title line says the companion's is better, the Path tab
      -- opens with that note.
      wait(2)
      assert(plainText(f.strip.text):find(T("Next:"), 1, true), "no companion path: the addon's own: " .. plainText(f.strip.text))
      assert(plainText(f.sub):find("gold-forever.app/companion", 1, true), "and the companion's is better: " .. plainText(f.sub))
      assert(f.tabs.buttons[4]:IsShown(), "its Path tab")
      ns.settings("professions").tab = "path"
      PW.redraw()
      assert(PW.lines()[1].header == T("Rough path: the companion's is better"), "the Path tab's note: " .. tostring(PW.lines()[1].header))
      ns.settings("professions").tab = "learned"
      -- No scan of the character's market and no companion prices: the strip asks for a scan.
      local scans = GoldForeverDB.scans
      GoldForeverDB.scans = {}
      ns.scanVersion = (ns.scanVersion or 0) + 1
      PW.refresh()
      assert(plainText(f.strip.text):find(T("Scan the auction house first: the path is worked out from its prices."), 1, true),
        "no scan: scan first: " .. plainText(f.strip.text))
      assert(not f.tabs.buttons[4]:IsShown(), "no scan: no Path tab")
      GoldForeverDB.scans = scans
      ns.scanVersion = ns.scanVersion + 1
    end
    -- The levelling path (gf#435): this character's own from the companion's file, placed at 75, between
    -- its plan's 70 and 110; the recipe item and the tool first, then what is left of the step.
    local realm = ns.retail and GetRealmName() or ""
    local step = function(from, to, crafts, extra)
      local x = { from = from, to = to, recipeId = 2963, itemId = 2996, crafts = crafts, buyCrafts = crafts + 10, reagents = { { itemId = 2589, count = 2 } }, cost = crafts * 10, back = crafts * 5, sold = "none" }
      for k, v in pairs(extra or {}) do x[k] = v end
      return x
    end
    GoldForever_Prices = { v = 1, at = now, markets = {}, plans = { [realm] = { Testchar = { market = "m", professions = { [197] = { skill = 60, computedAt = now,
      auction = { to = 300, cost = 1, back = 1, crafts = 1, training = 0, ranks = { { rank = "Expert", at = 150, cost = 5000, level = 10 } },
        recipesToBuy = { { recipeId = 2963, at = 70, itemId = 2996, price = 10, vendor = true } }, trainers = { { npcId = 1, map = 1411, x = 50.1, y = 40.2 } },
        steps = { step(60, 70, 10), step(70, 110, 40, { buyTools = { { itemId = 6256, price = 1, vendor = true } },
          madeWith = { { itemId = 2840, count = 100, recipeId = 2657, skillLine = 186, learn = true },
            { itemId = 2841, count = 8, recipeId = 2659, skillLine = 186, on = "Alt" } } }) } },
      vendor = { to = 110, cost = 1, back = 1, crafts = 1, training = 0, unpricedSteps = 1, gaps = { { from = 110, to = 300 } }, steps = { step(60, 110, 50, { cost = false }) } },
    } } } } } }
    PW.refresh()
    local strip = plainText(f.strip.text)
    assert(strip:find("35x Bolt of Linen", 1, true) and strip:find("70-110", 1, true), "the strip: the step's crafts left at 75: " .. strip)
    assert(strip:find(ns.itemName(6256), 1, true), "the tool to buy first: " .. strip)
    assert(f.tabs.buttons[4]:IsShown() and f.bar.target:IsShown(), "a path: the Path tab, and the next stop on the bar")
    assert(PW.lines()[1].recipe == nil and PW.lines()[2].recipe.id == 2963, "the current step's recipe pinned on top")
    f.strip.add:GetScript("OnClick")(f.strip.add)
    local added = ns.queueList()[1]
    assert(added and added.recipe == 2963 and added.count == 44, "+ Next path step: the crafts left to buy for: " .. tostring(added and added.count))
    ns.queueClear()
    f.strip.path:GetScript("OnClick")(f.strip.path)
    local kinds = {}
    for _, line in ipairs(PW.lines()) do
      local p = line.path
      kinds[#kinds + 1] = p and (p.made and (p.learn and "learn" or "made") or p.step and p.state or p.rank and "rank") or "?"
    end
    assert(table.concat(kinds, " ") == "done current made learn made rank",
      "the Path tab: done, current with the material Mining makes for it and its recipe to learn, then one an alt makes, the rank: "
      .. table.concat(kinds, " "))
    -- The material's line: what is left of it at 75 (100 x 35/40, up), its name and the profession's.
    local drawn = {}
    for _, row in ipairs(f.rows) do if row:IsShown() then drawn[#drawn + 1] = plainText(row.name) end end
    local make = string.format(T("make %d %s (%s)"), 88, ns.itemName(2840), ns.ProfessionsClient.professionName(186))
    -- The one an alt makes: what is left of it (8 x 35/40, up) and the alt's name.
    local onAlt = string.format(T("make %d %s (%s, on %s)"), 7, ns.itemName(2841), ns.ProfessionsClient.professionName(186), "Alt")
    assert(drawn[3] == make and drawn[4] == T("Learn it at the trainer first") and drawn[5] == onAlt,
      "the Path tab draws the material and its recipe to learn, then the one an alt makes: " .. table.concat(drawn, " | "))
    -- The vendor route: one step, unpriced; the skill past it says where it ends.
    ns.settings("professions").route = "vendor"
    PW.refresh()
    assert(plainText(f.strip.text):find("60-110", 1, true), "the vendor route's step: " .. plainText(f.strip.text))
    ns.settings("professions").route, ns.settings("professions").tab = "auction", "learned"
    GoldForever_Prices = nil
    PW.refresh()
    -- The overview of every profession, /gf prof: the window's Overview tab; again, back to the profession.
    ns.commands.prof()
    assert(ns.ProfessionsOverview.shown(), "/gf prof opens the overview")
    ns.ProfessionsOverview.toggle()
    assert(PW.shown() and PW.page() == "profession", "/gf prof again: back to the open profession")
    -- The game's window back, and kept; our tabs go with ours.
    PW.frame().blizzard:GetScript("OnClick")(PW.frame().blizzard)
    assert(alpha == 1 and not PW.shown(), "the Blizzard window button brings the game's back: " .. tostring(alpha))
    assert(not Row.frame():IsShown(), "no tabs on the game's window")
    assert(ns.settings("professions").blizzard == true, "and the choice is kept")
    fire("TRADE_SKILL_CLOSE")
    ns.settings("professions").blizzard = false
    fire("TRADE_SKILL_SHOW")
    assert(PW.shown(), "ours again when chosen")
    fire("TRADE_SKILL_CLOSE")
    assert(not PW.shown() and alpha == 1, "closed with the profession, the game's window as it was")
    -- /gf prof with no profession open: the window on the Overview, the tabs under it, none open.
    ns.commands.prof()
    assert(ns.ProfessionsOverview.shown() and Row.frame():IsShown(), "/gf prof alone: the Overview and its tabs")
    assert(tabs() == "overview* 3908 7411 2259", "the Overview marked: " .. tabs())
    -- Compact (addon#112): a slim row a profession, a click opens it; the window as tall as its page.
    do
      local O, me = ns.ProfessionsOverview, ns.me()
      local row = O.row(1)
      assert(row:IsShown() and row.line, "a profession's row")
      local opened, recipe
      C_TradeSkillUI.OpenTradeSkill = function(line) opened = line return true end
      C_TradeSkillUI.OpenRecipe = function(id) recipe = id end
      row:GetScript("OnClick")(row)
      assert(opened == row.line, "a click on the row opens it: " .. tostring(opened))
      assert(heights[PW.frame()] < 616, "the window as tall as its page, not the profession's: " .. tostring(heights[PW.frame()]))
      local corner = anchor(PW.frame(), "TOPLEFT")
      assert(corner and corner[2] == UIParent and corner[3] == "BOTTOMLEFT", "its top left kept where it was, for the tabs over it")
      -- This character's cooldown opens its recipe; only real ones are listed (Brown Linen Vest has none on Forever),
      -- and only of recipes it knows (addon#114: Transmute: Arcanite, never learned, is left out).
      local kept = me.cooldowns
      me.cooldowns = { [18560] = ns.now() + 3600, [17187] = ns.now() + 7200 }
      me.prof.smoke = { recipes = "18560,2385" }
      if FLAVOUR ~= "retail" then
        me.cooldowns[2385] = ns.now() - 5 -- an older addon's record from a craft's global cooldown
      end
      PW.redraw()
      local first, second = O.cooldownRow(1), O.cooldownRow(2)
      assert(first:IsShown() and first.recipe == 18560, "Mooncloth's cooldown row")
      assert(not (second and second:IsShown()), "Brown Linen Vest is no cooldown, the unlearned transmute not listed")
      first:GetScript("OnClick")(first)
      assert(recipe == 18560, "a click opens its recipe: " .. tostring(recipe))
      me.cooldowns, me.prof.smoke = kept, nil
      C_TradeSkillUI.OpenTradeSkill, C_TradeSkillUI.OpenRecipe = nil, nil
      PW.redraw()
    end
    -- A profession opened from it, the Overview tab again, the profession closed in the game: the Overview stays.
    fire("TRADE_SKILL_SHOW")
    assert(PW.page() == "profession" and tabs() == "overview 3908* 7411 2259", "the profession opened: " .. tabs())
    buttons[1]:GetScript("OnClick")(buttons[1])
    fire("TRADE_SKILL_CLOSE")
    assert(ns.ProfessionsOverview.shown() and PW.openLine() == nil, "closed behind the Overview: the Overview stays")
    ns.ProfessionsOverview.toggle()
    assert(not PW.shown() and not Row.frame():IsShown(), "/gf prof again closes it")
    SPELLBOOK.general = general
  end
  -- K (addon#109): the game's profession book, ProfessionsFrame shown with no profession open, opens ours on the
  -- Overview instead, out of combat, while ours is chosen; in combat, or with the game's window chosen, the game's.
  do
    local PW = ns.ProfessionWindow
    local book = CreateFrame("Frame", "ProfessionsFrame", UIParent)
    book:Hide()
    ProfessionsFrame = book
    fire("ADDON_LOADED", "Blizzard_Professions") -- where the client makes it, if not at login
    ns.settings("professions").blizzard = false
    book:SetPoint("TOPLEFT", UIParent, "TOPLEFT", 16, -116)
    local alpha, mouse = 1, true
    function book:SetAlpha(a) alpha = a end
    function book:GetAlpha() return alpha end
    function book:EnableMouse(on) mouse = on end
    function book:IsMouseEnabled() return mouse end
    -- The game's window as it was: seen, taking clicks, where the game put it.
    local function asItWas()
      local p = anchor(book, "TOPLEFT")
      return book:GetAlpha() == 1 and book:IsMouseEnabled() and p and p[2] == UIParent and p[4] == 16 and p[5] == -116
    end
    book:Show()
    -- addon#118: out of sight in its own show, before the frame is drawn, not a frame later.
    assert(book:GetAlpha() == 0 and not book:IsMouseEnabled(), "K: the game's window out of sight in its own show")
    wait(1)
    assert(book:IsShown() and book:GetAlpha() == 0 and PW.shown() and ns.ProfessionsOverview.shown(),
      "K opens ours on the Overview, the game's open out of sight")
    -- K again: the game's toggle hides its window; ours goes with it, the game's as it was.
    book:Hide()
    assert(not PW.shown() and asItWas(), "K again closes ours, the game's as it was")
    book:Show()
    wait(1)
    assert(PW.shown() and book:GetAlpha() == 0, "K once more opens ours again")
    -- Escape on ours (a special frame): the game's goes with it.
    PW.frame():Hide()
    assert(not book:IsShown() and asItWas(), "Escape on ours closes the game's too, as it was")
    book:Show()
    wait(1)
    -- Ours' close button: both closed, the game's as it was, and K opens ours again.
    PW.frame().close:GetScript("OnClick")(PW.frame().close)
    assert(not book:IsShown() and not PW.shown() and asItWas(), "ours' X closes both, the game's as it was")
    book:Show()
    wait(1)
    assert(PW.shown() and book:GetAlpha() == 0, "and K opens ours again after the X")
    book:Hide()
    assert(not PW.shown() and asItWas(), "closed by K")
    InCombatLockdown = function() return true end
    book:Show()
    wait(1)
    assert(book:IsShown() and not PW.shown(), "in combat, K opens the game's as it does")
    InCombatLockdown = nil
    fireNow("PLAYER_REGEN_ENABLED")
    wait(1)
    assert(book:IsShown() and not PW.shown(), "and ours does not open when the fight ends")
    -- With no profession open, the game's window is K's, never taken for a profession's (as when Gold Forever:
    -- Professions is first loaded by K, or turned on while K shows).
    ns.ProfessionsTakeover.switched(true)
    assert(book:IsShown() and not PW.shown(), "no profession open: K's window stays as it is")
    book:Hide()
    ns.settings("professions").blizzard = true
    book:Show()
    wait(1)
    assert(book:IsShown() and not PW.shown(), "the game's window chosen: K opens it")
    book:Hide()
    ns.settings("professions").blizzard = false
    -- The module turned off: K opens the game's as before, seen.
    ns.settings("professions").on = false
    book:Show()
    wait(1)
    assert(book:IsShown() and asItWas() and not PW.shown(), "module off: K opens the game's window")
    book:Hide()
    ns.settings("professions").on = nil
    -- The Overview keeps a way to the game's, where a profession is unlearned: it opens, ours stays.
    ns.commands.prof()
    local button = PW.frame().overviewPage.blizzard
    button:GetScript("OnClick")(button)
    wait(1)
    assert(book:IsShown() and PW.shown(), "the Overview's Blizzard window button opens the game's")
    book:Hide()
    book:Show()
    wait(1)
    assert(book:GetAlpha() == 0 and PW.shown(), "only that once: K again opens ours")
    PW.close()
    assert(not book:IsShown() and asItWas(), "ours closed: the game's with it")
    -- A profession opened shows the same frame: it stays the profession's, out of sight behind ours.
    book:Show()
    fire("TRADE_SKILL_SHOW")
    wait(1)
    assert(book:IsShown() and PW.shown() and PW.page() == "profession", "a profession opened is not K: ours on its page")
    fire("TRADE_SKILL_CLOSE")
    book:Hide()
  end
  ProfessionsFrame = nil
end
-- A retail salvage recipe (Portioned Steak) has no reagent slots: its reagent is the salvage slot, any
-- of the items the client lists, as many as quantityMax (gold-forever#35).
-- A stale list: another profession's unlearned recipe makes no row for a profession the character lacks.
do
  local api, me = C_TradeSkillUI, ns.me()
  me.prof[333] = nil
  C_TradeSkillUI = setmetatable({ GetAllRecipeIDs = function() return { 7418, 2963 } end,
    GetRecipeInfo = function(id) return { learned = id == 2963, name = "x" } end,
    GetTradeSkillLineForRecipe = function(id) return id == 7418 and 333 or 197 end,
    GetBaseProfessionInfo = function() return { professionID = 197, professionName = "Tailoring", skillLevel = 75, maxSkillLevel = 150 } end }, { __index = api })
  fire("TRADE_SKILL_SHOW")
  wait(3)
  assert(me.prof[333] == nil, "no row for a profession the character lacks")
  assert(me.prof[197] and me.prof[197].name == "Tailoring", "the open profession still recorded")
  C_TradeSkillUI = api
end
-- An unlearned profession leaves the save: the game lists Tailoring and Fishing alone now, so the
-- Enchanting and Skinning rows go; a list not loaded yet (none at all) wipes nothing.
do
  local me, listed = ns.me(), GetProfessions
  me.prof[164] = { name = "Blacksmithing", skill = 90, max = 150, t = 1 }
  GetProfessions = function() return 1, nil, nil, 4, nil end
  fire("SKILL_LINES_CHANGED")
  wait(3)
  assert(me.prof[164] == nil and me.prof[333] == nil, "an unlearned profession's row is dropped")
  assert(me.prof[197] and me.prof[356], "the professions still held are kept")
  GetProfessions = function() return end
  fire("SKILL_LINES_CHANGED")
  wait(3)
  assert(me.prof[197] and me.prof[356], "an empty list wipes nothing")
  GetProfessions = listed
  fire("SKILL_LINES_CHANGED")
  wait(3)
  assert(me.prof[333], "Enchanting back once the game lists it again")
end
if INTERFACE >= 110000 then
  local api = C_TradeSkillUI
  C_TradeSkillUI = setmetatable({ GetAllRecipeIDs = function() return { 445118 } end,
    GetRecipeInfo = function() return { learned = true, name = "Portioned Steak" } end,
    GetBaseProfessionInfo = function() return { professionID = 185, professionName = "Cooking" } end,
    GetRecipeSchematic = function() return { recipeType = Enum.TradeskillRecipeType.Salvage, outputItemID = 222738, quantityMin = 5, quantityMax = 5, reagentSlotSchematics = {} } end,
    GetSalvagableItemIDs = function() return { 223512, 223513 } end }, { __index = api })
  fire("TRADE_SKILL_SHOW")
  wait(3)
  -- Every item the client lists is a choice (addon#65).
  seen("SALVAGE RECIPE ", tostring(GoldForeverDB.catalogue.recipes[445118]), "185,222738,5,5,223512/223513*5,Portioned Steak")
  -- The refines, shatters, Thaumaturgy and a Hearty Feast: the client lists no salvagable item, or
  -- does not call the recipe a salvage; the reagent is the recipe's first salvage input in the game data.
  local function read(id, line, name, recipeType, output, quantity, salvagable)
    C_TradeSkillUI = setmetatable({ GetAllRecipeIDs = function() return { id } end,
      GetRecipeInfo = function() return { learned = false, name = name } end,
      GetBaseProfessionInfo = function() return { professionID = line, professionName = name } end,
      GetRecipeSchematic = function() return { recipeType = recipeType, outputItemID = output, quantityMin = quantity, quantityMax = quantity, reagentSlotSchematics = {} } end,
      GetSalvagableItemIDs = function() return salvagable end }, { __index = api })
    fire("TRADE_SKILL_SHOW")
    wait(3)
    return tostring(GoldForeverDB.catalogue.recipes[id])
  end
  local SALVAGE, GATHERING = Enum.TradeskillRecipeType.Salvage, Enum.TradeskillRecipeType.Gathering
  seen("REFINE HIDES ", read(375731, 393, "Refine Hides", SALVAGE, 198424, 5, {}), "393,198424,5,5,193216*5,Refine Hides")
  seen("REFINE HERBS ", read(438811, 182, "Refine Herbs", GATHERING, 217105, 5, {}), "182,217105,5,5,210796*5,Refine Herbs")
  seen("SHATTER ESSENCE ", read(445466, 333, "Shatter Essence", SALVAGE, 220381, 1, {}), "333,220381,1,1,213611*1,Shatter Essence")
  seen("THAUMATURGY ", read(430315, 171, "Thaumaturgy", SALVAGE, 211796, 20, {}), "171,211796,20,20,211802*20,Thaumaturgy")
  seen("HEARTY FEAST ", read(1232247, 185, "Hearty Feast", SALVAGE, 228721, 10, {}), "185,228721,10,10,242273*10,Hearty Feast")
  -- What the client lists comes first.
  seen("CLIENT SALVAGE ", read(445120, 185, "Hearty Food", SALVAGE, 222693, 5, { 222735 }), "185,222693,5,5,222735*5,Hearty Food")
  -- Wild Experimentation: a salvage of any of several herbs whose output is a recipe item (a random
  -- result). Its 20 is the herbs it takes, never what it makes: no count recorded (addon#65).
  local instant = C_Item.GetItemInfoInstant
  C_Item.GetItemInfoInstant = function(id) if id == 99995 then return id, "Recipe", "Alchemy", "", 1, 9, 6 end return instant(id) end
  seen("WILD EXPERIMENTATION ", read(430346, 171, "Wild Experimentation", SALVAGE, 99995, 20, { 210796, 210799, 210802 }),
    "171,99995,,,210796/210799/210802*20,Wild Experimentation")
  C_Item.GetItemInfoInstant = instant
  -- A slot whose reagent you choose (each quality of a herb, or any of several): every choice, in the
  -- client's order; the currency in it is no item.
  C_TradeSkillUI = setmetatable({ GetAllRecipeIDs = function() return { 430400 } end,
    GetRecipeInfo = function() return { learned = false, name = "Algari Potion" } end,
    GetBaseProfessionInfo = function() return { professionID = 171, professionName = "Alchemy" } end,
    GetRecipeSchematic = function() return { recipeType = 1, outputItemID = 212239, quantityMin = 1, quantityMax = 1, reagentSlotSchematics = {
      { reagentType = Enum.CraftingReagentType and Enum.CraftingReagentType.Basic or 1, quantityRequired = 3, reagents = { { itemID = 210805 }, { itemID = 210806 }, { currencyID = 3000 } } },
      { reagentType = Enum.CraftingReagentType and Enum.CraftingReagentType.Basic or 1, quantityRequired = 1, reagents = { { itemID = 2320 } } } } } end }, { __index = api })
  fire("TRADE_SKILL_SHOW")
  wait(3)
  seen("CHOICE SLOT ", tostring(GoldForeverDB.catalogue.recipes[430400]), "171,212239,1,1,210805/210806*3+2320*1,Algari Potion")
  C_TradeSkillUI = api
end
-- "/gf recipeprobe <id>" prints what the client says of one recipe and the row the reader makes of it.
do
  local api = C_TradeSkillUI
  C_TradeSkillUI = setmetatable({ GetRecipeInfo = function() return { name = "Refine Hides", isSalvageRecipe = true } end,
    GetRecipeSchematic = function() return { recipeType = 2, outputItemID = 198424, quantityMin = 5, quantityMax = 5,
      reagentSlotSchematics = { { reagentType = 0, quantityRequired = 1, reagents = { { itemID = 190000 }, { currencyID = 3000 } } } } } end,
    GetSalvagableItemIDs = function() return { 193222, 193216 } end }, { __index = api })
  local said, out = print, {}
  print = function(...) out[#out + 1] = table.concat({ ... }, " ") end
  SlashCmdList.GOLDFOREVER("recipeprobe 375731")
  SlashCmdList.GOLDFOREVER("recipeprobe")
  print, C_TradeSkillUI = said, api
  -- WoW: Forever has no salvage recipe type, so only the game data's input counts there.
  local function want(salvage)
    return ns.PREFIX .. ": recipe 375731 Refine Hides / type 2, salvage true, output 198424, 5-5"
      .. " / slot 1: type 0, 1 of 190000, currency 3000 / salvagable: 193222, 193216"
      .. " / row: ,198424,5,5,190000*1+" .. salvage .. "*5,Refine Hides / " .. ns.PREFIX .. ": /gf recipeprobe <recipe ID>"
  end
  seen("RECIPE PROBE ", table.concat(out, " / "), want(193216), want("193222/193216"))
end
-- The panel's tests put fakes in place of the posts the addon hooked; the posting check below puts them back.
local hookedPost, hookedConfirm = C_AuctionHouse.PostCommodity, C_AuctionHouse.ConfirmPostCommodity
-- The auction panel: docked to the auction house, the bags' Linen priced and posted as a commodity.
do
  AuctionHouseFrame = widget()
  ItemLocation = { CreateFromBagAndSlot = function(_, bag, slot) return { bag = bag, slot = slot } end }
  C_Item.DoesItemExist = function() return true end
  local posts = {}
  C_AuctionHouse.IsSellItemValid = function() return true end
  C_AuctionHouse.GetItemCommodityStatus = function() return 2 end
  C_AuctionHouse.GetItemKeyFromItem = function() return { itemID = 2589, itemLevel = 0 } end
  C_AuctionHouse.SendSearchQuery = function() end
  C_AuctionHouse.GetNumCommoditySearchResults = function() return 2 end
  C_AuctionHouse.GetCommoditySearchResultInfo = function(_, i) return ({ { unitPrice = 3000, quantity = 5, numOwnerItems = 5 }, { unitPrice = 4250, quantity = 20, numOwnerItems = 0 } })[i] end
  C_AuctionHouse.PostCommodity = function(...) posts[#posts + 1] = { ... } end
  local framesBefore = #frames
  fire("AUCTION_HOUSE_SHOW")
  print("AH PANEL FRAMES at opening: " .. (#frames - framesBefore))
  -- 22 with the scan's line on Blizzard's window (gf#394), made once.
  assert((#frames - framesBefore) <= 22, "the auction panel builds at most 22 frames at opening: " .. (#frames - framesBefore))
  local AP = ns.AuctionPanel
  -- The presses the panel's buttons make (its smoke seam calls what they call).
  for _, press in ipairs({ "post", "shopBuy", "cancelNext" }) do AP[press] = pressing(AP[press]) end
  function SetOverrideBindingClick() end
  function ClearOverrideBindings() end
  AP.tab("scan")
  assert(not AP.bound(), "Space is free on the Scan tab")
  -- Alt-click on the bag's Linen (bag 0, slot 1) chooses it in Post, by slot or by link.
  ns.test.AuctionPanelAltClick(nil, { bag = 0, slot = 1 })
  local _, picked = AP.state()
  assert(picked and picked.id == 2589 and AP.bound(), "alt-click chose Linen and opened Post")
  AP.tab("scan")
  ns.test.AuctionPanelAltClick("|cffffffff|Hitem:2589::::::::30|h[Linen Cloth]|h|r", nil)
  _, picked = AP.state()
  assert(picked and picked.id == 2589, "by link where no slot is given")
  AP.tab("scan")
  AP.tab("post")
  assert(AP.bound(), "Space posts on the Post tab")
  -- Bindings cannot change in combat: Space is freed when the fight ends.
  InCombatLockdown = function() return true end
  AP.tab("scan")
  wait(0)
  assert(AP.bound(), "in combat the binding stays")
  InCombatLockdown = nil
  fireNow("PLAYER_REGEN_ENABLED")
  assert(not AP.bound(), "freed when the fight ends")
  AP.tab("post")
  -- gf#368: until the live search answers, the last scan prices the list only; a press posts nothing.
  do
    -- A scan price that would post: only the wait for the live search holds it.
    local keptCheapest = ns.price.cheapest
    ns.price.cheapest = function() return 4250 end
    AP.tab("scan")
    AP.tab("post")
    local _, early = AP.state()
    assert(early and early.suggestion and early.suggestion.estimate and early.suggestion.unit and early.cheapestFrom == "scan", "before the live search: an estimate from the scan")
    local before = #posts
    AP.post()
    AP.post() -- a second press too: a warned price posts on it
    assert(#posts == before, "an estimate is never posted")
    ns.price.cheapest = keptCheapest
  end
  fire("COMMODITY_SEARCH_RESULTS_UPDATED", 2589)
  local rows, chosen = AP.state()
  assert(not chosen.suggestion.estimate, "the live search answered: the price posts")
  assert(#rows >= 1 and chosen and chosen.id == 2589 and chosen.count == 7, "the bags' Linen is the row")
  assert(chosen.cheapest == 4250 and chosen.cheapestFrom == "live", "own listings left out of the cheapest")
  -- gf#375: commodity results name no sellers, so the Sell tab says the alts' listings are counted.
  assert(AP.panel().post.facts.text:find(T("Commodity results name no sellers: your alts' listings count as others'."), 1, true), "the alts' note: " .. tostring(AP.panel().post.facts.text))
  seen("AH POST ", tostring(chosen.suggestion and chosen.suggestion.reason) .. " " .. tostring(chosen.suggestion and chosen.suggestion.unit), "match 4200", "match 4200") -- addon#113: the lowest, never capped at a maximum
  -- The Sell list's price column is the typical price, and named so: the tooltip's "Market" is another
  -- number (addon#21). Without a typical price in the pool, nothing in it.
  do
    local tbl = AP.panel().post.table
    local col
    for i, c in ipairs(tbl.columns) do if c.title == T("Typical") then col = i end end
    assert(col and tbl.heads[col].text.text == "TYPICAL", "the Sell list's TYPICAL column")
    for _, c in ipairs(tbl.columns) do assert(c.title ~= T("Market"), "no Market column on the Sell list") end
    local cell = tbl.columns[col].text
    assert(cell(chosen) == "-", "no typical price without the pool's: " .. tostring(cell(chosen)))
    -- gf#323: no pool price and no own scan, Auctionator's price, named for its source.
    do
      local keptPrices, keptOwn = GoldForever_Prices, ns.ownPrice
      GoldForever_Prices, ns.ownPrice = nil, function() end
      Auctionator = { API = { v1 = { GetAuctionPriceByItemID = function() return 3000 end } } }
      AP.tab("scan")
      AP.tab("post")
      local facts = AP.panel().post.facts.text
      assert(facts:find("market " .. ns.Money.auction(3000), 1, true) and facts:find("(Auctionator)", 1, true), "Post names Auctionator's price: " .. facts)
      GoldForever_Prices, ns.ownPrice, Auctionator = keptPrices, keptOwn, nil
      AP.tab("scan")
      AP.tab("post")
    end
    local keep = GoldForever_Prices
    -- The pool's entry, scanned after the own scan: value 90s, typical 50s.
    GoldForever_Prices = { v = 1, at = now, markets = { [ns.Prices.mine()[1]] = { [2589] = { 9000, 8000, 3, now + 86400, 5000 } } } }
    AP.tab("scan")
    AP.tab("post")
    local _, typical = AP.state()
    assert(cell(typical) == ns.Money.auction(5000), "the column shows the typical price, not the market value: " .. tostring(cell(typical)))
    local facts = AP.panel().post.facts.text
    assert(facts:find("typical " .. ns.Money.auction(5000), 1, true) and not facts:find("market", 1, true), "the details name it the typical price: " .. facts)
    assert(not facts:find("sell a day", 1, true), "no sold in the file: no supply line: " .. facts)
    assert(drawnQuantity(AP.panel().post.quantity, AP.panel().post) == 7, "no sold in the file: all of them by default: " .. tostring(drawnQuantity(AP.panel().post.quantity, AP.panel().post)))
    -- gf#316: 14 sold in the week is 2 a day; two days of sales out of the 7 held.
    GoldForever_Prices.markets[ns.Prices.mine()[1]][2589].sold = 14
    GoldForever_Prices.markets[ns.Prices.mine()[1]][2589].listed = 20
    AP.tab("scan")
    AP.tab("post")
    facts = AP.panel().post.facts.text
    assert(facts:find("about 2 sell a day · 20 listed: about 10 days of supply · post up to 4", 1, true), "the supply line on Post: " .. facts)
    assert(drawnQuantity(AP.panel().post.quantity, AP.panel().post) == 4, "Post's default is the suggested size: " .. tostring(drawnQuantity(AP.panel().post.quantity, AP.panel().post)))
    -- gf#368: the size names its reason, and Post all is one press away.
    local supplyRow = select(2, AP.state())
    assert(supplyRow.sizeReason == ns.Post.supplyReason(2), "the post size's reason: " .. tostring(supplyRow.sizeReason))
    assert(AP.panel().post.allButton:IsShown(), "Post all beside a post of 2 days of supply")
    GoldForeverDB.settings.auction.quantities[supplyRow.key] = 6
    AP.tab("scan")
    AP.tab("post")
    assert(drawnQuantity(AP.panel().post.quantity, AP.panel().post) == 6, "a number the player chose stays: " .. tostring(drawnQuantity(AP.panel().post.quantity, AP.panel().post)))
    GoldForeverDB.settings.auction.quantities[supplyRow.key] = nil
    GoldForever_Prices = keep
    AP.tab("scan")
    AP.tab("post")
  end
  -- The Sell list keeps its page and its chosen row across a click on a row and the auction house's
  -- results that follow it (addon#76: a click sent it back to page 1). A page of one row, so the bags'
  -- two sellable items fill two pages.
  do
    local full = bagsFull
    bagsFull = true
    AP.tab("scan")
    AP.tab("post")
    local tbl = AP.panel().post.table
    keepsPlace(tbl, "the Sell list", function(line)
      local key = line.row.key
      line.scripts.OnClick(line)
      fire("COMMODITY_SEARCH_RESULTS_UPDATED", 2589)
      local _, chosen = AP.state()
      assert(chosen and chosen.key == key, "the clicked row is chosen")
    end)
    bagsFull = full
    ns.test.AuctionPanelAltClick(nil, { bag = 0, slot = 1 })
  end
  -- The Sell tab's wide / narrow toggle (addon#84): narrow at first, as before; wide widens the panel
  -- beside the auction house, the list taller and the item's box a column beside it, only on Sell and
  -- only as far as the screen has room; remembered for the next visit, in every look.
  do
    local auction = GoldForeverDB.settings.auction
    local look = GoldForeverDB.settings.window.look or "web"
    AuctionHouseFrame.GetRight = function() return 816 end
    UIParent.GetRight = function() return 1820 end
    AP.tab("post")
    local function page() return AP.panel().post end
    local function narrowShown(what)
      local pg = page()
      assert(width(AP.panel()) == 420 and pg.table.size == 5, what .. ": narrow, the panel's own width and five rows: " .. tostring(width(AP.panel())) .. " " .. tostring(pg.table.size))
      local top = anchor(pg.detail, "TOPLEFT")
      assert(top and top[2] == pg.table and top[3] == "BOTTOMLEFT", what .. ": narrow, the box under the list")
      assert(pg.detail:IsShown() and not pg.box:IsShown(), what .. ": narrow, the narrow box as before")
    end
    local function wideShown(what, w)
      local pg = page()
      assert(width(AP.panel()) == w and pg.table.size == 13, what .. ": wide, " .. w .. " and thirteen rows: " .. tostring(width(AP.panel())) .. " " .. tostring(pg.table.size))
      -- Two halves (addon#91): the box 416 wide, the page's full height, the list up to it 12 away.
      local top, bottom, right = anchor(pg.box, "TOPRIGHT"), anchor(pg.box, "BOTTOMRIGHT"), anchor(pg.table, "RIGHT")
      assert(top and top[2] == pg and bottom and bottom[2] == pg and width(pg.box) == 416, what .. ": wide, the box half the page at its right")
      assert(right and right[2] == pg.box and right[3] == "LEFT" and right[4] == -12, what .. ": wide, the list up to the box")
      assert(pg.box:IsShown() and not pg.detail:IsShown(), what .. ": wide, the wide box, not the narrow one")
    end
    assert(not auction.sellWide, "the Sell tab narrow at first")
    narrowShown("at first")
    local toggle = page().layoutButton
    assert(toggle and toggle.label.text:upper() == "WIDE", "the toggle offers wide: " .. tostring(toggle and toggle.label.text))
    toggle.scripts.OnClick(toggle)
    assert(auction.sellWide == true, "wide is saved")
    wideShown("toggled", 880)
    assert(page().layoutButton.label.text:upper() == "NARROW", "the toggle offers narrow")
    -- The wide box (addon#91): the item, the price and why, the facts, Post, and the listings as a table:
    -- the bags' 7 Linen against own 5 at 30s and 20 at 42s 50c.
    do
      local pg = page()
      local box = pg.box
      box.GetHeight = function() return 436 end -- as its anchors make it at the auction house's height
      fire("COMMODITY_SEARCH_RESULTS_UPDATED", 2589)
      pg:Refresh()
      local _, chosen = AP.state()
      assert(box.name.text:find(chosen.name, 1, true), "the item's name: " .. tostring(box.name.text))
      assert(box.sub.text == "7 in bags · all at one price", "how many, and how they post: " .. tostring(box.sub.text))
      assert(box.supply.text == "", "no sold in the file: no supply line in the wide box: " .. tostring(box.supply.text))
      local supplyFile = GoldForever_Prices
      GoldForever_Prices = { v = 1, at = now, markets = { [ns.Prices.mine()[1]] = { [2589] = { 9000, 8000, 3, now, 5000, sold = 14, listed = 20 } } } }
      AP.tab("scan")
      AP.tab("post")
      assert(box.supply.text == "about 2 sell a day · 20 listed: about 10 days of supply · post up to 4", "the supply line in the wide box: " .. tostring(box.supply.text))
      assert(drawnQuantity(box.quantity, pg) == 4, "wide: Post's default is the suggested size: " .. tostring(drawnQuantity(box.quantity, pg)))
      -- gf#374: without the tags, today's price unused; with today's price, alone at today's 90s, never capped
      -- (addon#113). The market is the pool's 50s on 120105, the newer own scan's on 16001.
      local plain = select(2, AP.state()).suggestion -- the row is priced again in place
      assert(plain.maximum == nil and plain.normal < 9000, "untagged: no maximum, no day price: " .. tostring(plain.maximum) .. " " .. tostring(plain.normal))
      GoldForever_Prices = { v = 1, at = now, markets = { [ns.Prices.mine()[1]] = { [2589] = { 9000, 8000, 3, now, 5000, volatile = true, dayPrice = 9000 } } } }
      AP.tab("scan")
      AP.tab("post")
      local _, tagged = AP.state()
      local t = tagged.suggestion
      assert(t.normal == 9000 and t.normal > plain.normal, "today at 90s: alone at 90s: " .. tostring(t.normal))
      GoldForever_Prices = supplyFile
      AP.tab("scan")
      AP.tab("post")
      assert(box.cheapest.text == ns.Money.format(4250, "colour"), "the cheapest other, own left out, in full: " .. tostring(box.cheapest.text))
      assert(box.post:IsShown() and not box.anyway:IsShown(), "a price: the primary Post")
      assert(box.listings.heading.text == "LISTINGS · 2 PRICES · 25 FOR SALE", "the listings counted: " .. tostring(box.listings.heading.text))
      assert(box.listings.heads.mid.text == T("QUANTITY") and box.listings.heads.right.text == "", "a commodity: price and quantity")
      local rows = box.listings.rows
      assert(rows[1].yours.text == "yours" and rows[2].yours.text == "", "the player's own marked")
      assert(rows[2].mid.text == "20" and rows[2].price.text == ns.Money.format(4250, "colour"), "a line a price, its quantity")
      assert(#rows == 6 and rows[3].price.text == "", "six rows at the panel's size, the rest empty")
      assert(box.durations[2].primary:IsShown() and not box.durations[2].ghost:IsShown() and box.durations[1].ghost:IsShown(), "the chosen duration primary")
      assert(pg.count.text == #AP.state() .. " item in your bags" or pg.count.text:find("items in your bags", 1, true), "how many under the list: " .. tostring(pg.count.text))
      -- Held under the floor: Held, the plain button, the first press asks, another row disarms, two posts.
      local _, row = AP.state()
      local inner, sent = C_AuctionHouse.PostCommodity, nil
      C_AuctionHouse.PostCommodity = function(_, _, _, unit) sent = unit end
      local function hold()
        row.suggestion = { reason = "hold", floor = 9000 }
        row.anyway = 4200
        pg:Refresh()
      end
      hold()
      assert(box.price.text:find(T("Held"), 1, true) and box.badge.label == T("Hold"), "held: Held, the badge Hold")
      assert(box.anyway:IsShown() and not box.post:IsShown(), "held: the plain button")
      assert(box.anyway.label.text:upper():find("POST ANYWAY: ", 1, true), "held: Post anyway: " .. tostring(box.anyway.label.text))
      AP.post()
      pg:Refresh()
      assert(sent == nil and pg.note:GetText():find("Under your floor of", 1, true), "the first press only warns: " .. tostring(pg.note:GetText()))
      assert(box.anyway.label.text:upper():find("PRESS AGAIN: POST ", 1, true), "armed: press again: " .. tostring(box.anyway.label.text))
      local line = pg.table.lines[1]
      line.scripts.OnClick(line)
      hold()
      assert(pg.note:GetText() == "", "another row: the warning gone")
      assert(box.anyway.label.text:upper():find("POST ANYWAY: ", 1, true), "another row disarms: " .. tostring(box.anyway.label.text))
      AP.post()
      AP.post()
      assert(sent == 4200, "the second press posts at the undercut price: " .. tostring(sent))
      C_AuctionHouse.PostCommodity = inner
      fire("AUCTION_HOUSE_SHOW_ERROR", 2) -- let the wait go
      pg.note:SetText("")
    end
    -- Previous / Next under the wide list, bottom right (addon#86): hidden with one page; with more, the
    -- page of how many, each off at its end; the buttons and the wheel page alike.
    do
      local pg = page()
      local pager, tbl = pg.pager, pg.table
      assert(pager and not pager:IsShown(), "wide, one page: no Previous / Next")
      local top = anchor(pager, "TOPRIGHT")
      assert(top and top[2] == tbl and top[3] == "BOTTOMRIGHT", "Previous / Next under the list, at its right")
      local on = {}
      for _, b in ipairs({ pager.previous, pager.next }) do
        b.SetEnabled = function(self, v) on[self] = v end
      end
      local size = tbl.size
      tbl.size = 1
      tbl:Refresh()
      local function at(what, text, prev, nxt)
        assert(pager:IsShown(), what .. ": shown")
        assert(pager.text.text == text, what .. ": " .. text .. ", not " .. tostring(pager.text.text))
        assert(on[pager.previous] == prev and on[pager.next] == nxt, what .. ": Previous " .. tostring(on[pager.previous]) .. ", Next " .. tostring(on[pager.next]))
      end
      at("two pages", "1 / 2", false, true)
      pager.next.scripts.OnClick(pager.next)
      assert(tbl.page == 2, "Next pages on")
      at("Next", "2 / 2", true, false)
      pager.previous.scripts.OnClick(pager.previous)
      assert(tbl.page == 1, "Previous pages back")
      at("Previous", "1 / 2", false, true)
      tbl.scripts.OnMouseWheel(tbl, -1)
      at("the wheel", "2 / 2", true, false)
      -- Narrow: never there, the narrow layout as before.
      local toggle = pg.layoutButton
      toggle.scripts.OnClick(toggle)
      tbl.size = 1
      tbl:Refresh()
      assert(not pager:IsShown(), "narrow, two pages: no Previous / Next")
      toggle.scripts.OnClick(toggle)
      tbl.size = size
      tbl:Refresh()
      assert(not pager:IsShown(), "back to one page: hidden")
    end
    -- Only Sell is wide: the other tabs keep the panel's own width.
    AP.tab("scan")
    assert(width(AP.panel()) == 420, "Scan at the panel's own width")
    AP.tab("post")
    wideShown("back on Sell", 880)
    -- Less room (a larger UI scale): as wide as the screen allows, never past it.
    UIParent.GetRight = function() return 1600 end
    AP.tab("scan")
    AP.tab("post")
    wideShown("less room", 1600 - 816 - 6 - 8)
    -- Too little room for a list beside the box: narrow, and the tab says why.
    UIParent.GetRight = function() return 1365 end
    AP.tab("scan")
    AP.tab("post")
    narrowShown("no room")
    assert(page().note:GetText():find("room", 1, true), "no room: said: " .. tostring(page().note:GetText()))
    UIParent.GetRight = function() return 1820 end
    -- The next visit opens wide (the panel hidden and shown, as closing and opening do; Scan at the
    -- panel's own width meanwhile), and a panel drawn anew in each look reads the setting.
    AP.panel():Hide()
    assert(width(AP.panel()) == 420, "hidden: the panel's own width")
    AP.panel():Show()
    wideShown("the next visit", 880)
    for _, l in ipairs({ "classic", "arcane", "web" }) do
      SlashCmdList.GOLDFOREVER("look " .. l)
      AP.tab("post")
      wideShown(l, 880)
    end
    SlashCmdList.GOLDFOREVER("look " .. look)
    -- And back: narrow as before.
    toggle = page().layoutButton
    toggle.scripts.OnClick(toggle)
    assert(auction.sellWide == false, "narrow is saved")
    narrowShown("toggled back")
    AuctionHouseFrame.GetRight, UIParent.GetRight = nil, nil
    ns.test.AuctionPanelAltClick(nil, { bag = 0, slot = 1 })
    fire("COMMODITY_SEARCH_RESULTS_UPDATED", 2589)
  end
  -- A bag item's tooltip at the auction house says what Post would ask.
  GameTooltip.lines = {}
  for _, h in ipairs(itemTooltipHooks) do h(GameTooltip, { id = 2589 }) end
  local postLine
  for _, l in ipairs(GameTooltip.lines) do if l:find(T("Post at"), 1, true) then postLine = l end end
  assert(postLine, "the Post line in the tooltip: " .. table.concat(GameTooltip.lines, " | "))
  -- A sale profile for Linen: keep 2, undercut 1 copper, floor 50%: the Post tab follows it.
  AP.importProfile(ns.SalePlan.encode({ name = "Cloth", author = "Test", sell = { { itemID = 2589, keep = 2, price = { kind = "undercut", by = 1 }, floorPct = 50 } }, buy = {} }))
  AP.tab("post")
  local sug = AP.suggestion()
  assert(sug and sug.reason == "plan" and sug.quantity == 5, "the profile's plan prices Linen and keeps 2: " .. tostring(sug and sug.label) .. " " .. tostring(sug and sug.quantity))
  assert(sug.unit and sug.unit % 100 == 0, "in whole silver")
  -- The logged-in character's profiles (addon#16): every character's and its own, not another's.
  do
    local auction = GoldForeverDB.settings.auction
    local me, other = UnitGUID("player"), "Player-4620-0FFFFFFF"
    local linen = { { itemID = 2589, keep = 2, price = { kind = "undercut", by = 1 }, floorPct = 50 } }
    local n = #auction.profiles
    auction.profiles[n + 1] = { id = "pa1", name = "Alt's", author = "Test", character = other, sell = linen, buy = { { itemID = 2589, upTo = 12, maxUnit = 4500 } } }
    auction.profile = n + 1
    AP.tab("post")
    sug = AP.suggestion()
    assert(sug and sug.reason ~= "plan", "another character's profile does not price the Sell tab: " .. tostring(sug and sug.reason))
    for _, l in ipairs(select(3, ns.Lists.lists())) do
      assert(not l.profile, "nor puts its buy list on the Buy tab: " .. l.name)
    end
    -- Imported here, another character's profile becomes this one's, in use, and prices the Sell tab.
    AP.importProfile(ns.SalePlan.encode({ name = "From an alt", author = "Test", character = other, sell = linen, buy = {} }))
    local got = auction.profiles[n + 2]
    assert(got.character == me and auction.profile == n + 2, "re-scoped to this character: " .. tostring(got.character))
    AP.tab("post")
    sug = AP.suggestion()
    assert(sug and sug.reason == "plan", "this character's profile prices the Sell tab: " .. tostring(sug and sug.reason))
    -- The Selling rules page offers every character's (Cloth) and its own, not the alt's.
    local labels = {}
    for i, row in ipairs(ns.rulesPage.profilePick.menu.rows) do
      if row:IsShown() then labels[#labels + 1] = row.text.text end
    end
    assert(table.concat(labels, "|") == "None: the rules|Cloth|From an alt", "the picker: " .. table.concat(labels, "|"))
    table.remove(auction.profiles)
    table.remove(auction.profiles)
  end
  GoldForeverDB.settings.auction.profile = nil -- back to the rule for the rest of the run
  -- An override for the item chosen in Post (Rule → Rule for → + The item): Post names it.
  AP.ruleScope("add-item")
  AP.ruleSet("normal", 200)
  assert(GoldForeverDB.settings.auction.overrides.items[2589].normal == 200, "the item's override holds what it changes")
  AP.tab("post")
  local over = AP.suggestion()
  assert(over and tostring(over.label):find("(item rule)", 1, true), "Post names the item's rule: " .. tostring(over and over.label))
  GoldForeverDB.settings.auction.overrides.items[2589] = nil
  AP.ruleScope("default")
  -- Held under the floor: Post anyway posts at the undercut price on a second press, never the first.
  do
    local _, row = AP.state()
    local inner, sent = C_AuctionHouse.PostCommodity, nil
    C_AuctionHouse.PostCommodity = function(_, _, _, unit) sent = unit end
    row.suggestion = { reason = "hold", floor = 9000 }
    row.anyway = 4200
    AP.post()
    assert(sent == nil and (AP.panel().post.note:GetText()):find("Press again to post anyway", 1, true), "the first press only warns: " .. tostring(AP.panel().post.note:GetText()))
    AP.post()
    assert(sent == 4200, "the second posts at the undercut price: " .. tostring(sent))
    C_AuctionHouse.PostCommodity = inner
    fire("AUCTION_HOUSE_SHOW_ERROR", 2) -- let the wait go
  end
  -- The title row names what the bank and mailbox hold that the auction house pays for; a hover lists it.
  do
    local me = ns.me()
    local bank = me.bank
    me.bank = { items = "2589*40", t = now + 1 }
    AP.tab("post")
    local away = AP.panel().away
    assert((away.text:GetText()):find("Bank & mail: 1 item", 1, true), "the bank's Linen in the title row: " .. tostring(away.text:GetText()))
    GameTooltip.lines = {}
    away.scripts.OnEnter(away)
    local listed = false
    for _, l in ipairs(GameTooltip.lines) do if l:find("1 item in your bank and mail sells for", 1, true) then listed = true end end
    assert(listed, "the hover says what they sell for, one item in the singular")
    -- A click on it opens the Bank tab; a click on a bank row chooses it to take.
    away.scripts.OnClick(away)
    assert(AP.panel().tab == "bank", "the title line opens the Bank tab")
    local bankPage = AP.panel().bank
    local rows = bankPage.rows
    assert(rows and rows[1] and rows[1].id == 2589 and rows[1].place == "bank", "the bank's Linen on the Bank tab")
    -- A click chooses it (and shows it in Blizzard's window); Take all marks it, Don't take unmarks it.
    bankPage.table.lines[1].scripts.OnClick(bankPage.table.lines[1])
    bankPage.take.all.scripts.OnClick(bankPage.take.all)
    assert(ns.fetchList()[2589] == true and bankPage.rows[1].take == true, "Take all marks it")
    bankPage.take.none.scripts.OnClick(bankPage.take.none)
    assert(ns.fetchList()[2589] == nil, "Don't take unmarks it")
    bankPage.take.typed(25)
    assert(ns.fetchList()[2589] == 25, "Take... 25")
    -- At the bank: its stacks move into the bags, and it leaves the list.
    local keep = { C_Container.GetContainerNumSlots, C_Container.GetContainerItemInfo, C_Container.UseContainerItem, C_Container.GetContainerNumFreeSlots,
      C_Container.SplitContainerItem, C_Container.PickupContainerItem }
    local used = {}
    local inBank = { [-1] = { [1] = 2589, [3] = 2589 } }
    C_Container.GetContainerNumSlots = function(bag) return inBank[bag] and 4 or (bag == 0 and 16) or 0 end
    C_Container.SplitContainerItem = function(bag, slot, n) used[#used + 1] = "split " .. bag .. ":" .. slot .. "x" .. n end
    C_Container.PickupContainerItem = function(bag, slot) used[#used + 1] = "to " .. bag .. ":" .. slot end
    C_Container.GetContainerItemInfo = function(bag, slot) local id = inBank[bag] and inBank[bag][slot] return id and { itemID = id, stackCount = 20, hyperlink = "|Hitem:" .. id .. "::::::::30|h[x]|h" } or nil end
    C_Container.UseContainerItem = function(bag, slot) used[#used + 1] = bag .. ":" .. slot end
    C_Container.GetContainerNumFreeSlots = function() return 10, 0 end
    -- Never in combat (the clock set back after, so the session's timers fall where they did).
    InCombatLockdown = function() return true end
    local at = clock
    fireNow("BANKFRAME_OPENED")
    runTimers(clock + 0.7)
    fireNow("BANKFRAME_CLOSED")
    clock = at
    InCombatLockdown = nil
    assert(#used == 0 and ns.fetchList()[2589] == 25, "nothing taken in combat: " .. table.concat(used, ","))
    fire("BANKFRAME_OPENED")
    wait(2)
    assert(table.concat(used, ",") == "-1:1,split -1:3x5,to 0:1", "25 of two stacks of 20: one whole, five split off: " .. table.concat(used, ","))
    assert(ns.fetchList()[2589] == nil, "and off the list")
    fire("BANKFRAME_CLOSED")
    -- The bank closed before its last stack was taken: the choice stays for the next visit.
    inBank[-1][3], used = nil, {}
    ns.fetchList()[2589] = true
    fireNow("BANKFRAME_OPENED")
    fireNow("BANKFRAME_CLOSED")
    wait(2)
    assert(#used == 0 and ns.fetchList()[2589] == true, "nothing taken, still chosen: " .. table.concat(used, ","))
    ns.fetchList()[2589] = nil
    C_Container.GetContainerNumSlots, C_Container.GetContainerItemInfo, C_Container.UseContainerItem, C_Container.GetContainerNumFreeSlots = keep[1], keep[2], keep[3], keep[4]
    C_Container.SplitContainerItem, C_Container.PickupContainerItem = keep[5], keep[6]
    AP.tab("post")
    me.bank = bank
  end
  -- Changing the rule's scope again and again builds no new frames (the picker's rows are reused).
  do
    local before = #frames
    for _ = 1, 5 do AP.ruleScope("add-item") AP.ruleScope("default") end
    assert(#frames == before, "no frames built by scope changes: " .. (#frames - before))
  end
  AP.tab("post")
  -- A post the client says needs confirming: nothing is waited for, the next press confirms it with the
  -- same four arguments.
  do
    local postInner, confirmed, asked = C_AuctionHouse.PostCommodity, nil, false
    C_AuctionHouse.PostCommodity = function() asked = true return true end
    C_AuctionHouse.ConfirmPostCommodity = function(...) confirmed = { n = select("#", ...), ... } end
    AP.post()
    if not asked then AP.post() end -- a sanity check's second press first, if one was asked
    assert(asked and not confirmed, "posted, the client asked to confirm")
    assert(select(3, AP.state()) == nil, "nothing waited for when the client asks to confirm")
    -- Blizzard's own warning popup is closed for the panel's post (its Accept would find no post of its
    -- own) only just after it; later, the warning is for a post from Blizzard's window, and left open
    -- (review B-6).
    do
      local hidden
      local popupHide = StaticPopup_Hide
      StaticPopup_Hide = function(which) hidden = which end
      fire("AUCTION_HOUSE_POST_WARNING")
      assert(hidden == "AUCTION_HOUSE_POST_WARNING", "just after the panel's post: closed")
      hidden = nil
      wait(5)
      fire("AUCTION_HOUSE_POST_WARNING")
      assert(hidden == nil, "a while later: Blizzard's own, left open")
      StaticPopup_Hide = popupHide
    end
    AP.post()
    assert(confirmed and confirmed.n == 4 and confirmed[3] >= 1 and confirmed[4] and confirmed[4] % 100 == 0, "confirmed with the post's four arguments")
    -- A refused post clears the wait at once (AUCTION_HOUSE_POST_ERROR), the item still chosen.
    fire("AUCTION_HOUSE_POST_ERROR")
    assert(select(3, AP.state()) == nil, "the refusal ends the wait")
    -- Warned, then the quantity changed: the press posts afresh rather than confirming the old one.
    confirmed, asked = nil, false
    AP.post()
    assert(asked and not confirmed, "warned again")
    local chosenRow = select(2, AP.state())
    GoldForeverDB.settings.auction.quantities[chosenRow.key] = 1
    asked = false
    AP.post()
    assert(asked and not confirmed, "a changed quantity is posted afresh, not confirmed")
    GoldForeverDB.settings.auction.quantities[chosenRow.key] = nil
    C_AuctionHouse.PostCommodity = postInner
    -- A post the server never answers frees the panel after the timeout; a stray game error does not
    -- end the wait, the auction house's own error does.
    AP.post()
    if select(3, AP.state()) == nil then AP.post() end
    assert(select(3, AP.state()) ~= nil, "waiting for the post's answer")
    fire("UI_ERROR_MESSAGE", 51, "Not enough mana")
    assert(select(3, AP.state()) ~= nil, "an unrelated error is not the answer")
    fire("AUCTION_HOUSE_SHOW_ERROR", 2)
    assert(select(3, AP.state()) == nil, "the auction house's error is")
    AP.post()
    if select(3, AP.state()) == nil then AP.post() end
    wait(6)
    assert(select(3, AP.state()) == nil, "no answer: the panel takes presses again after the timeout")
    for k in pairs(posts) do posts[k] = nil end
  end
  AP.duration(3) -- 48 hours for Linen, remembered for it
  AP.quantity(5) -- 5 of the 7 held, remembered for it
  AP.post()
  if chosen.suggestion and chosen.suggestion.unit then
    if #posts == 0 then AP.post() end -- a sanity check asked for a second press
    assert(#posts == 1 and posts[1][3] == 5, "one commodity post of the 5 chosen: " .. tostring(posts[1] and posts[1][3]))
    assert(posts[1][2] == 3, "for the duration remembered for the item")
    assert(GoldForeverDB.settings.auction.durations["2589"] == 3 and GoldForeverDB.settings.auction.duration == 2, "kept for Linen, the default unchanged")
    fire("AUCTION_HOUSE_AUCTION_CREATED", 1)
    assert(select(3, AP.state()) == nil, "the post is answered")
  end
  -- The Shop: a list entry for Linen up to 45s; its book from a search; Buy next quotes, a second press
  -- confirms; a quote more than 10% dearer than the deal asks again before buying.
  local calls = {}
  C_AuctionHouse.MakeItemKey = function(id) return { itemID = id, itemLevel = 0 } end
  -- Recorded around whatever the stand-in has (other files hook these: keep their hooks).
  local function around(name, label)
    local inner = C_AuctionHouse[name] or function() end
    C_AuctionHouse[name] = function(id, n, ...) calls[#calls + 1] = label .. " " .. id .. " " .. n return inner(id, n, ...) end
  end
  around("StartCommoditiesPurchase", "start")
  around("ConfirmCommoditiesPurchase", "confirm")
  -- The Buy list keeps its page and its chosen item across a click and the results that follow it (addon#76).
  GoldForeverDB.settings.auction.lists = { { name = "Two", entries = { { itemId = 2589, maxUnit = 4500 }, { itemId = 2592, maxUnit = 900 } } } }
  GoldForeverDB.settings.auction.list = 1
  AP.tab("shop")
  keepsPlace(AP.panel().shop.table, "the Buy list", function(line)
    local id = line.row.itemId
    line.scripts.OnClick(line)
    fire("COMMODITY_SEARCH_RESULTS_UPDATED", id)
    assert(AP.panel().shop.table.lines[1].row.itemId == id, "the clicked item still in view")
  end)
  GoldForeverDB.settings.auction.lists = { { name = "Mats", entries = { { itemId = 2589, maxUnit = 4500 } } } }
  AP.tab("shop")
  AP.shopChoose(GoldForeverDB.settings.auction.lists[1].entries[1])
  fire("COMMODITY_SEARCH_RESULTS_UPDATED", 2589) -- 5 own at 30s (left out), 20 at 42s50
  AP.shopBuy()
  assert(calls[#calls] == "start 2589 20", "Buy next asks a quote for the 20 at or under 45s: " .. tostring(calls[#calls]))
  fire("COMMODITY_PRICE_UPDATED", 4250, 85000)
  AP.shopBuy()
  assert(calls[#calls] == "confirm 2589 20", "the second press confirms the quote")
  -- A post from Blizzard's own Sell window meanwhile is not the purchase's answer (review B-10).
  do
    local postNote = AP.panel().post.note:GetText()
    fire("AUCTION_HOUSE_AUCTION_CREATED", 2)
    assert(select(3, AP.state()) ~= nil, "the purchase still waits for its own answer")
    assert(AP.panel().post.note:GetText() == postNote, "and Sell says no false Posted.: " .. tostring(AP.panel().post.note:GetText()))
  end
  fire("COMMODITY_PURCHASE_SUCCEEDED")
  fire("COMMODITY_SEARCH_RESULTS_UPDATED", 2589)
  AP.shopBuy()
  fire("COMMODITY_PRICE_UPDATED", 5000, 100000) -- 18% dearer than the deal
  assert(tostring(AP.shopNote()):find("price moved", 1, true), "a moved price is named before buying: " .. tostring(AP.shopNote()))
  -- Pressed again, the purchase is sent; no answer comes, and a later purchase in Blizzard's own window
  -- is not taken for it (review B-8).
  do
    local before = #(GoldForeverDB.settings.auction.bought or {})
    AP.shopBuy()
    assert(calls[#calls]:find("^confirm 2589") and select(3, AP.state()), "sent, waiting: " .. tostring(calls[#calls]))
    wait(6)
    assert(not select(3, AP.state()), "the wait timed out")
    fire("AUCTION_HOUSE_PURCHASE_COMPLETED")
    assert(#(GoldForeverDB.settings.auction.bought or {}) == before, "no phantom purchase recorded")
  end
  -- A profile's buy rule (up to 12 Linen at 45s at most) is the Shop's last list: holding 7, Buy next
  -- asks for the 5 still needed, not every cheap unit.
  -- The 20 bought above count as held until the mailbox is read: they are in it now.
  assert(ns.boughtSince(2589) == 20, "a purchase counts as held until the mailbox is read")
  GoldForeverDB.settings.auction.bought = nil
  local count = C_Item.GetItemCount
  C_Item.GetItemCount = function(id) if id == 2589 then return 7 end return count and count(id) or 0 end
  AP.importProfile(ns.SalePlan.encode({ name = "Mats", author = "Test", sell = {}, buy = { { itemID = 2589, upTo = 12, maxUnit = 4500 } } }))
  GoldForeverDB.settings.auction.list = #GoldForeverDB.settings.auction.lists + 1
  AP.tab("shop")
  AP.shopChoose({ itemId = 2589, maxUnit = 4500, upTo = 12 })
  fire("COMMODITY_SEARCH_RESULTS_UPDATED", 2589)
  AP.shopBuy()
  assert(calls[#calls] == "start 2589 5", "only what the profile still needs: " .. tostring(calls[#calls]))
  C_Item.GetItemCount = count
  GoldForeverDB.settings.auction.profile = nil
  GoldForeverDB.settings.auction.list = 1
  -- The craft queue: 3 Bolts of Linen need 6 Linen; with none in the bags the Shop's "Craft queue" list
  -- buys what the bank does not hold.
  ns.queueAdd(2963, 3)
  assert(ns.queueNeeds()[2589] == 6, "the queue needs 6 Linen")
  -- The craft queue window opens with a craft queued, plans each reagent, closes with its X and comes
  -- back with the next craft queued.
  local cq = ns.CraftQueue.window()
  assert(cq and cq:IsShown(), "the craft queue window opens")
  local planned
  for _, r in ipairs(ns.CraftQueue.plan()) do if r.id == 2589 then planned = r end end
  assert(planned and planned.need == 6, "it plans the Linen")
  -- The holdings of the queue's reagents alone: as every item's holdings, for those items.
  do
    local needs, all = ns.queueNeeds(), ns.Views.holdings(GoldForeverDB.characters, ns.Encode.parseItems)
    local some = ns.Views.holdingsOf(GoldForeverDB.characters, ns.Encode.parseItems, needs)
    for id in pairs(needs) do
      assert((all[id] and all[id].total) == (some[id] and some[id].total) and #(all[id] and all[id].by or {}) == #(some[id] and some[id].by or {}), "the same holdings of " .. id)
    end
    for id in pairs(some) do assert(needs[id], "only the reagents: " .. id) end
    assert(next(some) ~= nil, "someone holds a reagent")
  end
  -- An alt of the same name on another realm is another character: listed as one who holds the Linen;
  -- this character never is (review C-28).
  do
    GoldForeverDB.characters["Player-9999-00000001"] = { name = ns.me().name, realm = "Elsewhere", bags = { items = "2589*4", t = now } }
    local others
    for _, r in ipairs(ns.CraftQueue.plan()) do if r.id == 2589 then others = r.others end end
    GoldForeverDB.characters["Player-9999-00000001"] = nil
    local names = {}
    for _, o in ipairs(others or {}) do names[#names + 1] = o.name .. " " .. o.n end
    assert(#names == 1 and names[1] == ns.me().name .. " 4", "the alt's Linen, not this character's own: " .. table.concat(names, ", "))
  end
  -- The guild bank of this character's guild, as last read, is planned from.
  do
    local key = ns.market(string.lower(ns.me().faction or "?")) .. ":" .. GetGuildInfo("player")
    local kept = GoldForeverDB.guildBanks[key]
    GoldForeverDB.guildBanks[key] = { tabs = { { items = "2589*1" } } }
    local fromGuild
    for _, r in ipairs(ns.CraftQueue.plan()) do if r.id == 2589 then fromGuild = r.guild end end
    GoldForeverDB.guildBanks[key] = kept
    assert(fromGuild == 1, "the Linen in the guild bank: " .. tostring(fromGuild))
  end
  GoldForeverDB.settings.craftQueue.closed = true
  cq:Hide()
  ns.queueAdd(2963, 0)
  assert(cq:IsShown() and not GoldForeverDB.settings.craftQueue.closed, "a craft queued opens it again")
  -- Crafting a queued recipe counts it down.
  fire("UNIT_SPELLCAST_SUCCEEDED", "player", "Cast-1", 2963)
  assert(ns.queueList()[1].count == 2, "one Bolt of Linen crafted: two left in the queue")
  -- A party member's cast of the same recipe is theirs, and never reaches the queue.
  fire("UNIT_SPELLCAST_SUCCEEDED", "party1", "Cast-9", 2963)
  assert(ns.queueList()[1].count == 2, "a party member's craft counts nothing")
  -- Closed with its X, it stays closed while queued crafts are made (review B-25).
  GoldForeverDB.settings.craftQueue.closed = true
  cq:Hide()
  fire("UNIT_SPELLCAST_SUCCEEDED", "player", "Cast-2", 2963)
  assert(not cq:IsShown() and GoldForeverDB.settings.craftQueue.closed and ns.queueList()[1].count == 1, "a craft made does not open it again")
  -- Everything in the bags: the window goes, and says "ready to craft" once for the queue.
  do
    local said, chat, held = 0, print, C_Item.GetItemCount
    print = function(...) if table.concat({ ... }, " "):find("ready to craft", 1, true) then said = said + 1 end chat(...) end
    C_Item.GetItemCount = function() return 100 end
    ns.openCraftQueue()
    assert(not cq:IsShown(), "all in the bags: the window goes")
    ns.openCraftQueue()
    print, C_Item.GetItemCount = chat, held
    assert(said == 1, "ready to craft, said once: " .. said)
  end
  ns.queueAdd(2963, 1)
  assert(cq:IsShown() and ns.queueList()[1].count == 2, "a craft queued opens it again")
  ns.queueAdd(2963, 1)
  C_Item.GetItemCount = function() return 0 end
  -- A market value above the listings (the queue's list buys under market).
  local value = ns.Prices.value
  ns.Prices.value = function(id) if id == 2589 then return 5000, "pool" end return value(id) end
  calls[#calls + 1] = "-"
  local all = { unpack(GoldForeverDB.settings.auction.lists) }
  GoldForeverDB.settings.auction.list = #all + 1
  AP.tab("shop")
  AP.shopChoose({ itemId = 2589, upTo = 6 })
  fire("COMMODITY_SEARCH_RESULTS_UPDATED", 2589)
  AP.shopBuy()
  local me = ns.me()
  local inBank = me and me.bank and ns.Encode.parseItems(me.bank.items)[2589] or 0
  assert(calls[#calls] == "start 2589 " .. (6 - inBank), "the queue's missing Linen, the bank's counted: " .. tostring(calls[#calls]))
  -- A vendor's reagent: marked so, bought at a merchant that sells it, off the auction house's list.
  do
    local vendorRow = GoldForeverDB.catalogue.vendor[2589]
    GoldForeverDB.catalogue.vendor[2589] = "50,,1,1"
    local plan
    for _, r in ipairs(ns.CraftQueue.plan()) do if r.id == 2589 then plan = r end end
    assert(plan and plan.vendor, "Linen sold by a vendor: marked so")
    local keep = { GetMerchantNumItems, GetMerchantItemID, GetMerchantItemInfo, BuyMerchantItem, GetMerchantItemMaxStack }
    local buys = {}
    GetMerchantNumItems = function() return 1 end
    GetMerchantItemID = function() return 2589 end
    GetMerchantItemInfo = function() return "Linen Cloth", 1, 50, 1, -1, true, false, false end
    BuyMerchantItem = function(i, n) buys[#buys + 1] = i .. "x" .. n end
    GetMerchantItemMaxStack = function() return 200 end
    local mf = C_MerchantFrame
    C_MerchantFrame = nil
    -- Never in combat.
    InCombatLockdown = function() return true end
    fire("MERCHANT_SHOW")
    wait(1)
    InCombatLockdown = nil
    assert(#buys == 0, "nothing bought in combat: " .. table.concat(buys, ","))
    fire("MERCHANT_SHOW")
    wait(1)
    assert(#buys == 1 and buys[1]:find("^1x%d+$"), "bought at the merchant: " .. table.concat(buys, ","))
    fire("MERCHANT_CLOSED")
    C_MerchantFrame = mf
    GetMerchantNumItems, GetMerchantItemID, GetMerchantItemInfo, BuyMerchantItem, GetMerchantItemMaxStack = keep[1], keep[2], keep[3], keep[4], keep[5]
    GoldForeverDB.catalogue.vendor[2589] = vendorRow
  end
  ns.queueClear()
  assert(not ns.CraftQueue.window():IsShown(), "an empty queue closes the window")
  ns.Prices.value = value
  C_Item.GetItemCount = count
  GoldForeverDB.settings.auction.list = 1
  -- The purchase above is a test's, not one later checks expect to find recorded.
  for _, d in pairs(GoldForeverDB.events) do d.ahBuy = nil end
  -- Cancel undercut: one auction of 10 Linen at 50s; the book's cheapest other is 42s50 (15% under,
  -- past the 5% tolerance), so Cancel next cancels it.
  local cancelled
  local saved = {}
  for _, k in ipairs({ "QueryOwnedAuctions", "GetNumOwnedAuctions", "GetOwnedAuctionInfo", "GetItemKeyInfo", "GetCancelCost", "CancelAuction" }) do saved[k] = C_AuctionHouse[k] end
  C_AuctionHouse.QueryOwnedAuctions = function() end
  C_AuctionHouse.GetNumOwnedAuctions = function() return 1 end
  C_AuctionHouse.GetOwnedAuctionInfo = function() return { auctionID = 777, itemKey = { itemID = 2589, itemLevel = 0 }, status = 0, quantity = 10, buyoutAmount = 5000 } end
  C_AuctionHouse.GetItemKeyInfo = function() return { isCommodity = true, itemName = "Linen Cloth" } end
  C_AuctionHouse.GetCancelCost = function() return 300 end
  local cancelInner = C_AuctionHouse.CancelAuction or function() end
  C_AuctionHouse.CancelAuction = function(id, ...) cancelled = id return cancelInner(id, ...) end
  AP.tab("cancel")
  AP.cancelCheck()
  fire("OWNED_AUCTIONS_UPDATED")
  fire("COMMODITY_SEARCH_RESULTS_UPDATED", 1234) -- another item's search: the check waits for its own
  local _, stillChecking = AP.owned()
  assert(stillChecking == 1, "another search does not move the check on")
  fire("COMMODITY_SEARCH_RESULTS_UPDATED", 2589)
  wait(1)
  local mine, checking = AP.owned()
  assert(#mine == 1 and mine[1].under == 15 and not checking, "the auction is 15% undercut, the check done: " .. tostring(mine[1] and mine[1].under))
  AP.cancelNext()
  assert(cancelled == 777, "Cancel next cancels it")
  fire("AUCTION_CANCELED", 777)
  assert(#(AP.owned()) == 0, "and it leaves the list")
  -- The list of auctions never coming: the check ends after the wait; none up: the note says so (review B-9).
  AP.cancelCheck()
  wait(6)
  assert(select(2, AP.owned()) == nil, "no answer: the check ends")
  C_AuctionHouse.GetNumOwnedAuctions = function() return 0 end
  AP.cancelCheck()
  fire("OWNED_AUCTIONS_UPDATED")
  assert(select(2, AP.owned()) == nil and AP.panel().cancel.note:GetText() == T("You have no auctions up."), "none up: " .. tostring(AP.panel().cancel.note:GetText()))
  -- Gear: two own auctions of one item at item levels 590 and 610, each judged against its own book
  -- (review B-5, T-9). At 590 others ask 90g and up (10% under the 100g one); at 610, 210g and up (over
  -- the 200g one).
  do
    local GLOVES = 4321
    local mine = { { auctionID = 801, itemKey = { itemID = GLOVES, itemLevel = 590 }, status = 0, quantity = 1, buyoutAmount = 1000000 },
      { auctionID = 802, itemKey = { itemID = GLOVES, itemLevel = 610 }, status = 0, quantity = 1, buyoutAmount = 2000000 } }
    local books = { [590] = { 1000000, 900000, 910000, 920000 }, [610] = { 2000000, 2100000, 2150000, 2200000 } }
    local keep = { C_AuctionHouse.GetNumItemSearchResults, C_AuctionHouse.GetItemSearchResultInfo }
    C_AuctionHouse.GetNumOwnedAuctions = function() return #mine end
    C_AuctionHouse.GetOwnedAuctionInfo = function(i) return mine[i] end
    C_AuctionHouse.GetItemKeyInfo = function() return { isCommodity = false, itemName = "Gloves" } end
    C_AuctionHouse.GetNumItemSearchResults = function(key) return #books[key.itemLevel] end
    C_AuctionHouse.GetItemSearchResultInfo = function(key, i)
      return { auctionID = 900 + i, quantity = 1, buyoutAmount = books[key.itemLevel][i], containsOwnerItem = i == 1 }
    end
    AP.cancelCheck()
    fire("OWNED_AUCTIONS_UPDATED")
    fire("ITEM_SEARCH_RESULTS_UPDATED", { itemID = GLOVES, itemLevel = 590 })
    fire("ITEM_SEARCH_RESULTS_UPDATED", { itemID = GLOVES, itemLevel = 610 })
    wait(1)
    local owned, checking = AP.owned()
    assert(not checking and #owned == 2, "both checked")
    -- The Auctions list keeps its page across a click (Blizzard's window browses the item) and a check
    -- of the own auctions read again (addon#76).
    keepsPlace(AP.panel().cancel.table, "the Auctions list", function(line)
      line.scripts.OnClick(line)
      AP.cancelCheck()
      fire("OWNED_AUCTIONS_UPDATED")
      fire("ITEM_SEARCH_RESULTS_UPDATED", { itemID = GLOVES, itemLevel = 590 })
      fire("ITEM_SEARCH_RESULTS_UPDATED", { itemID = GLOVES, itemLevel = 610 })
      wait(1)
    end)
    assert(owned[1].cheapest == 900000 and owned[1].under == 10, "590 against its own book: " .. tostring(owned[1].cheapest) .. " " .. tostring(owned[1].under))
    assert(owned[2].cheapest == 2100000 and owned[2].under == 0, "610 against its own: " .. tostring(owned[2].cheapest) .. " " .. tostring(owned[2].under))
    cancelled = nil
    AP.cancelNext()
    assert(cancelled == 801, "Cancel next cancels the 590 one: " .. tostring(cancelled))
    fire("AUCTION_CANCELED", 801)
    C_AuctionHouse.GetNumItemSearchResults, C_AuctionHouse.GetItemSearchResultInfo = keep[1], keep[2]
  end
  -- gf#375: gear the account's alts list counts as own: left out of the cheapest on Sell and of the
  -- units ahead in the Cancel view; an auction a stranger shares with an alt does not.
  do
    local Sell = ns.AuctionSell
    local GEAR = { itemID = 4321, itemLevel = 600 }
    local keep = { C_Container.GetContainerNumSlots, C_Container.GetContainerItemInfo, C_AuctionHouse.GetItemCommodityStatus,
      C_AuctionHouse.GetItemKeyFromItem, C_AuctionHouse.GetNumItemSearchResults, C_AuctionHouse.GetItemSearchResultInfo }
    local me = ns.me()
    GoldForeverDB.characters["Player-0-ALT"] = { name = "Altie", realm = me.realm, region = me.region }
    local results = {
      { auctionID = 951, quantity = 1, buyoutAmount = 500000, owners = { "Altie" } },
      { auctionID = 952, quantity = 1, buyoutAmount = 600000, owners = { "Altie", "Stranger" } },
      { auctionID = 953, quantity = 1, buyoutAmount = 700000, owners = { "Stranger" } },
    }
    C_Container.GetContainerNumSlots = function(b) return b == 0 and 1 or 0 end
    C_Container.GetContainerItemInfo = function(b, s) return b == 0 and s == 1 and { itemID = 4321, stackCount = 1, quality = 3, hyperlink = "|Hitem:4321::::::::30|h[Gloves]|h" } or nil end
    C_AuctionHouse.GetItemCommodityStatus = function() return 1 end
    C_AuctionHouse.GetItemKeyFromItem = function() return GEAR end
    C_AuctionHouse.GetNumItemSearchResults = function() return #results end
    C_AuctionHouse.GetItemSearchResultInfo = function(_, i) return results[i] end
    AP.tab("scan")
    AP.tab("post")
    ns.test.AuctionPanelAltClick(nil, { bag = 0, slot = 1 })
    fire("ITEM_SEARCH_RESULTS_UPDATED", GEAR)
    local _, gloves = AP.state()
    assert(gloves and gloves.id == 4321 and gloves.cheapest == 600000, "the alt's 50g left out, the shared 60g kept: " .. tostring(gloves and gloves.cheapest))
    local mine = { { auctionID = 960, itemKey = GEAR, status = 0, quantity = 1, buyoutAmount = 650000 } }
    C_AuctionHouse.GetNumOwnedAuctions = function() return #mine end
    C_AuctionHouse.GetOwnedAuctionInfo = function(i) return mine[i] end
    C_AuctionHouse.GetItemKeyInfo = function() return { isCommodity = false, itemName = "Gloves" } end
    GoldForeverDB.settings.auction.ahead = 0
    Sell.showCancel(true)
    Sell.checkOwned()
    fire("OWNED_AUCTIONS_UPDATED")
    fire("ITEM_SEARCH_RESULTS_UPDATED", GEAR)
    wait(1)
    local found = Sell.review()
    assert(found.undercut[1] and found.undercut[1].ahead == 1, "one ahead: the stranger's shared one, not the alt's: " .. tostring(found.undercut[1] and found.undercut[1].ahead))
    Sell.showCancel(false)
    GoldForeverDB.settings.auction.ahead = nil
    GoldForeverDB.characters["Player-0-ALT"] = nil
    C_Container.GetContainerNumSlots, C_Container.GetContainerItemInfo, C_AuctionHouse.GetItemCommodityStatus,
      C_AuctionHouse.GetItemKeyFromItem, C_AuctionHouse.GetNumItemSearchResults, C_AuctionHouse.GetItemSearchResultInfo = unpack(keep, 1, 6)
    AP.tab("scan")
    AP.tab("post")
    ns.test.AuctionPanelAltClick(nil, { bag = 0, slot = 1 })
  end
  -- The Sell tab's Cancel view (gf#369): 10 Linen at 50s with 10 others' at 40s under it (past 3 ahead),
  -- and 5 Wool at 30s alone now, others' at 60s (the rule would post at 59s): Space cancels one a press,
  -- the undercut first.
  do
    local Sell = ns.AuctionSell
    local mine = { { auctionID = 901, itemKey = { itemID = 2589, itemLevel = 0 }, status = 0, quantity = 10, buyoutAmount = 5000 },
      { auctionID = 902, itemKey = { itemID = 2592, itemLevel = 0 }, status = 0, quantity = 5, buyoutAmount = 3000 } }
    local books = { [2589] = { { unitPrice = 4000, quantity = 10, numOwnerItems = 0 }, { unitPrice = 5000, quantity = 10, numOwnerItems = 10 } },
      [2592] = { { unitPrice = 3000, quantity = 5, numOwnerItems = 5 }, { unitPrice = 6000, quantity = 8, numOwnerItems = 0 } } }
    local keep = { C_AuctionHouse.GetNumCommoditySearchResults, C_AuctionHouse.GetCommoditySearchResultInfo, ns.Prices.value }
    C_AuctionHouse.GetNumOwnedAuctions = function() return #mine end
    C_AuctionHouse.GetOwnedAuctionInfo = function(i) return mine[i] end
    C_AuctionHouse.GetItemKeyInfo = function(key) return { isCommodity = true, itemName = key.itemID == 2589 and "Linen Cloth" or "Wool Cloth" } end
    C_AuctionHouse.GetNumCommoditySearchResults = function(id) return books[id] and #books[id] or 0 end
    C_AuctionHouse.GetCommoditySearchResultInfo = function(id, i) return books[id] and books[id][i] end
    ns.Prices.value = function() return nil end -- no market value: the cheapest other stands in
    local space
    for _, f in ipairs(frames) do if f.name == "GoldForeverPostKey" then space = f end end
    AP.tab("post")
    Sell.showCancel(true)
    local view = AP.panel().post.cancelView
    assert(view:IsShown() and AP.bound(), "the Cancel view shows on Sell, Space still bound")
    Sell.checkOwned()
    fire("OWNED_AUCTIONS_UPDATED")
    fire("COMMODITY_SEARCH_RESULTS_UPDATED", 2589)
    wait(1)
    fire("COMMODITY_SEARCH_RESULTS_UPDATED", 2592)
    wait(1)
    local found = Sell.review()
    assert(#found.undercut == 1 and found.undercut[1].auctionID == 901 and found.undercut[1].ahead == 10,
      "Linen undercut by 10: " .. #found.undercut .. " " .. tostring(found.undercut[1] and found.undercut[1].ahead))
    assert(#found.higher == 1 and found.higher[1].auctionID == 902 and found.higher[1].repost == 6000,
      "Wool would post at 60s now, the lowest: " .. #found.higher .. " " .. tostring(found.higher[1] and found.higher[1].repost))
    local reasons = { view.under.columns[3].text(found.undercut[1]), view.higher.columns[3].text(found.higher[1]) }
    assert(reasons[1]:find("10", 1, true) and reasons[2]:find("100", 1, true), "each with its reason: " .. table.concat(reasons, " / "))
    -- The tolerance: 10 ahead is not past 10.
    GoldForeverDB.settings.auction.ahead = 10
    assert(#Sell.review().undercut == 0, "not past a tolerance of 10")
    GoldForeverDB.settings.auction.ahead = nil
    cancelled = nil
    local cancels = 0
    local counting = C_AuctionHouse.CancelAuction
    C_AuctionHouse.CancelAuction = function(id) cancels = cancels + 1 return counting(id) end
    local ok = pcall(Sell.cancelNext)
    assert(not ok and cancels == 0, "never outside a key press")
    space.scripts.OnClick(space)
    assert(cancelled == 901, "Space cancels the undercut Linen first: " .. tostring(cancelled))
    space.scripts.OnClick(space)
    assert(cancels == 1, "one a press: the next waits for the answer")
    fire("AUCTION_CANCELED", 901)
    space.scripts.OnClick(space)
    assert(cancelled == 902 and cancels == 2, "then the Wool to post higher")
    fire("AUCTION_CANCELED", 902)
    assert(view.note:GetText():find(T("Cancelled: it comes back by mail."), 1, true), "the view says it comes back")
    space.scripts.OnClick(space)
    assert(cancels == 2 and view.note:GetText() == T("Nothing to cancel."), "none left")
    Sell.showCancel(false)
    assert(not view:IsShown(), "Back to the Sell list")
    C_AuctionHouse.GetNumCommoditySearchResults, C_AuctionHouse.GetCommoditySearchResultInfo, ns.Prices.value = keep[1], keep[2], keep[3]
    C_AuctionHouse.CancelAuction = counting
  end
  for _, d in pairs(GoldForeverDB.events) do d.auctionEnd = nil end
  for k, f in pairs(saved) do C_AuctionHouse[k] = f end
  for _, k in ipairs({ "QueryOwnedAuctions", "GetNumOwnedAuctions", "GetOwnedAuctionInfo", "GetItemKeyInfo", "GetCancelCost" }) do if not saved[k] then C_AuctionHouse[k] = nil end end
  AP.tab("scan")
  assert(not AP.bound(), "and is free again off it")
  fire("AUCTION_HOUSE_CLOSED")
  GameTooltip.lines = {}
  for _, h in ipairs(itemTooltipHooks) do h(GameTooltip, { id = 2589 }) end
  for _, l in ipairs(GameTooltip.lines) do assert(not l:find(T("Post at"), 1, true), "no Post line away from the auction house") end
  -- /gf ah with the auction house closed shows no panel and sends no search (review B-7).
  do
    local searches = 0
    local send = C_AuctionHouse.SendSearchQuery
    C_AuctionHouse.SendSearchQuery = function() searches = searches + 1 end
    AuctionHouseFrame.IsShown = function() return false end
    SlashCmdList.GOLDFOREVER("ah")
    assert(not AP.panel():IsShown() and searches == 0, "no panel and no search away from the auction house")
    assert(GoldForeverDB.settings.auction.hidden == false, "and it opens there next time")
    AuctionHouseFrame.IsShown, C_AuctionHouse.SendSearchQuery = nil, send
  end
  AuctionHouseFrame = nil
end
-- Blizzard's tabs and the panel's in step (manual test run 001): it opens on Blizzard's tab, follows it,
-- and moves it; showing an item from the panel does not switch the panel.
do
  local M = { Buy = {}, ItemBuy = {}, CommoditiesBuy = {}, ItemSell = {}, CommoditiesSell = {}, Auctions = {} }
  AuctionHouseFrameDisplayMode = M
  local f, clicked = widget(), nil
  f.displayMode = M.Auctions
  function f:SetDisplayMode(mode) self.displayMode = mode end
  function f:SelectBrowseResult() self:SetDisplayMode(M.ItemBuy) end
  for name, mode in pairs({ BuyTab = M.Buy, SellTab = M.ItemSell, AuctionsTab = M.Auctions }) do
    f[name] = widget()
    f[name].Click = function() clicked = name; f:SetDisplayMode(mode) end
  end
  AuctionHouseFrame = f
  -- A full scan possible: the panel opens on Scan, to prod one; else on Blizzard's tab.
  local lastScan, auto = GoldForeverDB.lastReplicate, ns.settings("scan", {}).auto
  GoldForeverDB.lastReplicate = 0
  ns.settings("scan", {}).auto = false
  fire("AUCTION_HOUSE_SHOW")
  local p = ns.AuctionPanel.panel()
  assert(p.tab == "scan", "a scan possible: opens on Scan, not " .. tostring(p.tab))
  fire("AUCTION_HOUSE_CLOSED")
  GoldForeverDB.lastReplicate = now
  fire("AUCTION_HOUSE_SHOW")
  assert(p.tab == "cancel", "in the cooldown: opens on Blizzard's tab, Auctions, not " .. tostring(p.tab))
  fire("AUCTION_HOUSE_CLOSED")
  -- The scan's line in Gold Forever's auction window (gf#394): the warning while it scans, AH scanned after.
  GoldForeverDB.lastReplicate = 0
  ns.settings("scan").auto = true
  local scans, lastScanRead = { unpack(GoldForeverDB.scans) }, ns.lastScan
  fire("AUCTION_HOUSE_SHOW")
  wait(2)
  local line = ns.ScanLine.frame()
  assert(line and line.text:GetText() == T("Scanning, don't close"), "the line while scanning: " .. tostring(line and line.text:GetText()))
  assert(line:GetParent() == ns.ah.panel, "the line sits in Gold Forever's auction window, not Blizzard's")
  fire("REPLICATE_ITEM_LIST_UPDATE")
  wait(70)
  assert(line.text:GetText() == T("Scan complete"), "the line after: " .. tostring(line.text:GetText()))
  -- Taken out again: the session's scans stay as they were.
  GoldForeverDB.scans = scans
  ns.lastScan = lastScanRead
  GoldForeverDB.lastReplicate = lastScan
  ns.settings("scan", {}).auto = auto
  f:SetDisplayMode(M.CommoditiesSell)
  assert(p.tab == "post", "Blizzard's Sell switches the panel to Sell")
  ns.AuctionPanel.tab("shop")
  assert(clicked == "BuyTab" and f.displayMode == M.Buy and p.tab == "shop", "the panel's Buy moves Blizzard's window")
  clicked = nil
  ns.AuctionPanel.tab("scan")
  assert(clicked == nil and p.tab == "scan", "Scan leaves Blizzard's window as it is")
  ns.AuctionPanel.tab("cancel")
  f:SelectBrowseResult()
  assert(p.tab == "shop", "an item shown by Blizzard itself is its Buy")
  -- An item chosen on Sell goes into Blizzard's Sell window; the panel stays on Sell.
  local posted
  function f:SetPostItem(loc) posted = loc; self:SetDisplayMode(M.CommoditiesSell) end
  ns.AuctionPanel.tab("post")
  ns.test.AuctionPanelAltClick(nil, { bag = 0, slot = 1 })
  assert(posted and p.tab == "post", "chosen on Sell: into Blizzard's Sell window")
  -- Posting from the panel empties Blizzard's Sell window first (its frame would ask the emptied bag slot
  -- for an item level and fail).
  f.ItemSellFrame = { itemLocation = { bag = 0, slot = 1 }, SetItem = function(self, loc) self.itemLocation = loc end }
  local _, row = ns.AuctionPanel.state()
  assert(row, "a row is chosen")
  row.suggestion = { unit = 4200, reason = "undercut", floor = 100, normal = 9000 }
  ns.AuctionPanel.post()
  assert(f.ItemSellFrame.itemLocation == nil, "Blizzard's Sell window emptied before the panel posts")
  fire("AUCTION_HOUSE_SHOW_ERROR", 2) -- let the wait go
  f.ItemSellFrame = nil
  -- Without it, Blizzard's Buy view shows the item, but only once the client has the item key's info.
  f.SetPostItem = nil
  local browsed, info = 0, nil
  function f:SelectBrowseResult() browsed = browsed + 1 end
  local keyInfo = C_AuctionHouse.GetItemKeyInfo
  C_AuctionHouse.GetItemKeyInfo = function() return info end
  ns.test.AuctionPanelAltClick(nil, { bag = 0, slot = 1 })
  assert(browsed == 0, "not shown before the item key's info is loaded")
  info = { isCommodity = true }
  fire("ITEM_KEY_ITEM_INFO_RECEIVED", 2589)
  assert(browsed == 1, "shown when it arrives")
  -- An item chosen on Buy is shown in Blizzard's window too.
  ns.AuctionPanel.tab("shop")
  ns.AuctionPanel.shopChoose({ itemId = 2589 })
  assert(browsed == 2 and p.tab == "shop", "chosen on Buy: its listings in Blizzard's window")
  -- Shopping lists in the hub: a new list, an item shift-clicked in while the page shows, priced at 80% of
  -- market up to 20, renamed, exported and read back, and deleted on the second press only.
  do
    SlashCmdList.GOLDFOREVER("ui lists")
    local L = ns.listsPage
    assert(L and L:IsVisible(), "the Shopping lists page shows")
    local c, mine = L.controls, GoldForeverDB.settings.auction.lists
    local before = #mine
    c.new.scripts.OnClick(c.new)
    assert(#mine == before + 1, "New makes a list")
    local list = mine[#mine]
    local shift = IsShiftKeyDown
    IsShiftKeyDown = function() return true end
    HandleModifiedItemClick("|cffffffff|Hitem:2589::::::::30|h[Linen Cloth]|h|r")
    IsShiftKeyDown = shift
    assert(list.entries[1] and list.entries[1].itemId == 2589, "a shift-click adds the item")
    -- A shift-click in the auction house sends the link to the chat link function only.
    ChatFrameUtil.InsertLink("|cffffffff|Hitem:2592::::::::30|h[Wool Cloth]|h|r")
    assert(list.entries[2] and list.entries[2].itemId == 2592, "an auction house shift-click adds it too")
    ChatFrameUtil.InsertLink("|cffffffff|Hitem:2592::::::::30|h[Wool Cloth]|h|r")
    assert(#list.entries == 2, "the same item twice is added once")
    c.setPrice("pct", "80")
    c.setMany("20")
    assert(list.entries[2].pct == 80 and list.entries[2].upTo == 20 and not list.entries[2].maxUnit, "80% of market, up to 20")
    c.setPrice("lowest", "120")
    assert(list.entries[2].lowest == 120 and not list.entries[2].pct and not list.entries[2].maxUnit, "lowest, asking over 120%")
    c.setPrice("fixed", "4g 50s")
    assert(list.entries[2].maxUnit == 45000 and not list.entries[2].pct, "a fixed price replaces the share")
    c.rename("Cloth")
    assert(list.name == "Cloth", "renamed")
    local back = ns.Shopping.decode(ns.Shopping.encode({ list }))
    assert(back[1].entries[2].maxUnit == 45000 and back[1].entries[2].upTo == 20, "its string reads back")
    c.delete.scripts.OnClick(c.delete)
    assert(#mine == before + 1, "the first Delete only asks")
    c.delete.scripts.OnClick(c.delete)
    assert(#mine == before, "the second deletes")
    SlashCmdList.GOLDFOREVER("ui")
  end
  -- The logged-in character's lists (addon#14): every character's and its own, not another's; the craft
  -- queue's always. Both the Buy tab and the Shopping lists page.
  do
    local auction = GoldForeverDB.settings.auction
    local keep, keepList = auction.lists, auction.list
    local me = UnitGUID("player")
    auction.lists = { { id = "e1", name = "Everyone", entries = {} }, { id = "o1", name = "Alt's", character = "Player-4620-0FFFFFFF", entries = {} },
      { id = "m1", name = "Mine", character = me, entries = {} } }
    auction.list = 1
    if not next(ns.queueNeeds()) then ns.queueAdd(2963, 3) end
    local function names(shown)
      local out = {}
      for i, l in ipairs(shown) do out[i] = l.name end
      return table.concat(out, "|")
    end
    local expected = "Everyone|Mine|Craft queue"
    assert(names(select(3, ns.Lists.lists())) == expected, "this character's lists: " .. names(select(3, ns.Lists.lists())))
    ns.AuctionPanel.tab("shop")
    ns.auctionRefresh()
    local pick, labels = ns.ah.panel.shop.listPick, {}
    for i, row in ipairs(pick.menu.rows) do
      if i <= 3 then labels[i] = row.text.text end
    end
    assert(table.concat(labels, "|") == expected and not (pick.menu.rows[4] and pick.menu.rows[4]:IsShown()), "the Buy tab: " .. table.concat(labels, "|"))
    SlashCmdList.GOLDFOREVER("ui lists")
    local rows = {}
    for i, r in ipairs(ns.listsPage.controls.lists.all) do rows[i] = r.name end
    assert(table.concat(rows, "|") == expected, "the Shopping lists page: " .. table.concat(rows, "|"))
    -- Chosen on the page, Mine is the one in view; a new list is chosen once made, and for every character.
    ns.listsPage.controls.choose(2)
    assert(select(2, ns.Lists.lists()).name == "Mine", "the second row is Mine")
    ns.listsPage.controls.new.scripts.OnClick(ns.listsPage.controls.new)
    local made = select(2, ns.Lists.lists())
    assert(made == auction.lists[4] and made.character == nil, "the new list is in view: " .. tostring(made.name))
    -- The list in view stays in view through the site merge at login, another character's lists before it.
    ns.listsPage.controls.choose(2)
    ns.test.mergeShared()
    assert(select(2, ns.Lists.lists()).name == "Mine", "Mine still in view after the merge: " .. select(2, ns.Lists.lists()).name)
    -- Imported here, another character's list becomes this one's (owner, 2026-10-25); every character's stays so.
    local c = ns.listsPage.controls
    c.field:SetText(ns.Shopping.encode({ { name = "From an alt", character = "Player-4620-0FFFFFFF", entries = {} }, { name = "Shared", entries = {} } }))
    c.import.scripts.OnClick(c.import)
    local n = #auction.lists
    assert(auction.lists[n - 1].name == "From an alt" and auction.lists[n - 1].character == me, "re-scoped to this character: " .. tostring(auction.lists[n - 1].character))
    assert(auction.lists[n].name == "Shared" and auction.lists[n].character == nil, "every character's stays every character's")
    assert(select(2, ns.Lists.lists()) == auction.lists[n], "the last imported in view")
    SlashCmdList.GOLDFOREVER("ui")
    auction.lists, auction.list = keep, keepList
  end
  -- Import's message sits under the paste box and the Import button, left-aligned with them and as wide
  -- as the box, in every look (addon#17); a message about the chosen item goes back under its settings.
  do
    local auction = GoldForeverDB.settings.auction
    local keep, keepList = auction.lists, auction.list
    for _, look in ipairs({ "web", "classic", "arcane" }) do
      SlashCmdList.GOLDFOREVER("look " .. look)
      SlashCmdList.GOLDFOREVER("ui lists")
      local L = ns.listsPage
      local c = L.controls
      local function under(what)
        local top, right = anchor(L.note, "TOPLEFT"), anchor(L.note, "RIGHT")
        return top and right and top[2] == what and top[3] == "BOTTOMLEFT" and top[4] == 0 and right[2] == c.field and right[3] == "RIGHT"
      end
      c.field:SetText(ns.Shopping.encode({ { name = "Imported", entries = {} } }))
      c.import.scripts.OnClick(c.import)
      assert(L.note:GetText() == "Imported 1 list." and under(c.import), look .. ": the Import message under the Import button")
      c.field:SetText("not a list")
      c.import.scripts.OnClick(c.import)
      assert(L.note:GetText():find("|r", 1, true) and under(c.import), look .. ": an Import refused says so under the button too")
      c.field:SetText(ns.Shopping.encode({ { name = "Imported", entries = {} } }))
      c.import.scripts.OnClick(c.import)
      L.addItem(2589)
      assert(L.note:GetText():find("^Added") and not under(c.import) and (anchor(L.note, "RIGHT") or {})[2] == L, look .. ": the added item's message under its settings")
      -- Export's and Delete's sit there too (addon#18).
      c.export.scripts.OnClick(c.export)
      assert(L.note:GetText():find("^Copy it") and under(c.import), look .. ": the Export message under the paste box")
      c.delete.scripts.OnClick(c.delete)
      assert(L.note:GetText():find("Press Delete again", 1, true) and under(c.import), look .. ": Delete's warning under the paste box")
      c.delete.scripts.OnClick(c.delete)
      assert(L.note:GetText() == T("Deleted.") and under(c.import), look .. ": Deleted under the paste box")
      SlashCmdList.GOLDFOREVER("ui")
    end
    SlashCmdList.GOLDFOREVER("look web")
    auction.lists, auction.list = keep, keepList
  end
  -- The widget report runs on what the client has.
  ns.AuctionPanel.tab("post")
  local showCopy, report = ns.showCopy, nil
  ns.showCopy = function(title, text)
    report = text
    return showCopy(title, text)
  end
  SlashCmdList.GOLDFOREVER("uidebug")
  ns.showCopy = showCopy
  assert(not GoldForeverDB.errors["/gf uidebug"], "uidebug: " .. tostring(GoldForeverDB.errors["/gf uidebug"] and GoldForeverDB.errors["/gf uidebug"].msg))
  assert(report and report:find("Gold Forever " .. GoldForeverDB.addon .. ", ", 1, true) == 1, "uidebug names the addon version: " .. tostring(report and report:match("^[^\n]*")))
  ns.AuctionPanel.tab("shop")
  -- A browse result carries a price, as Blizzard's list hands it; one Blizzard refuses falls back to its
  -- search bar.
  local given
  function f:SelectBrowseResult(r) given = r; error("refused") end
  local typed, searched
  f.SearchBar = { SearchBox = { SetText = function(_, t) typed = t end }, StartSearch = function() searched = true end }
  C_Item.GetItemNameByID = C_Item.GetItemNameByID or function() return "Linen Cloth" end
  ns.AuctionPanel.shopChoose({ itemId = 2589 })
  assert(given and type(given.minPrice) == "number", "the browse result has a price")
  assert(typed and searched and p.tab == "shop", "refused: the name searched in Blizzard's search bar")
  C_AuctionHouse.GetItemKeyInfo = keyInfo
  -- The panel and a profession window open together (owner, 2026-11-19: the panel covered it): the panel
  -- is layered as Blizzard's own panels are (MEDIUM, toplevel, as AuctionHouseFrame and ProfessionsFrame
  -- are declared), and whichever of the two was clicked last is on top; the auction house and the panel
  -- come up together.
  do
    local proto = CreateFrame("Frame")
    for _, m in ipairs({ "SetFrameStrata", "GetFrameStrata", "SetToplevel", "IsToplevel", "Raise", "GetParent" }) do f[m] = proto[m] end
    f:SetToplevel(true)
    local professions = CreateFrame("Frame", "ProfessionsFrame", UIParent)
    professions:SetToplevel(true)
    local recipe = CreateFrame("Button", nil, professions)
    assert(p:GetFrameStrata() == "MEDIUM" and p:IsToplevel(), "the panel is layered as Blizzard's panels: " .. p:GetFrameStrata())
    mouseDown(recipe)
    assert(above(professions, p) and above(professions, f), "a click in the profession window brings it over the panel")
    mouseDown(p)
    assert(above(p, professions) and above(f, professions), "a click on the panel brings it and the auction house over it")
    mouseDown(professions)
    mouseDown(f)
    assert(above(f, professions) and above(p, professions), "a click on the auction house brings the panel up with it")
    mouseDown(professions)
    local button = CreateFrame("Button", nil, p.pages.shop)
    mouseDown(button)
    assert(above(p, professions) and above(f, professions), "a click on a button inside the panel too")
  end
  -- A button on Blizzard's window hides and shows the panel, and the choice is kept: a hidden panel stays
  -- hidden when the auction house opens again and when Blizzard's tabs switch, with Space free.
  do
    local AP, auction = ns.AuctionPanel, GoldForeverDB.settings.auction
    local toggle = AP.toggle()
    local function says(text) return ns.upper(toggle.label:GetText()) == ns.upper(T(text)) end
    assert(toggle, "the button is made")
    assert(says("Hide Gold Forever"), "while the panel shows, the button hides it: " .. tostring(toggle.label:GetText()))
    GameTooltip.lines = {}
    toggle.scripts.OnEnter(toggle)
    local tip = table.concat(GameTooltip.lines, "\n")
    assert(tip:find(T("Shows or hides Gold Forever's auction panel beside the auction house."), 1, true), "its tooltip says what it does: " .. tip)
    AP.tab("post")
    assert(AP.bound(), "Space posts on Post")
    toggle.scripts.OnClick(toggle)
    assert(not p:IsShown() and auction.hidden == true, "a press hides the panel, and it is saved")
    assert(not AP.bound(), "Space is free while the panel is hidden")
    assert(says("Show Gold Forever"), "and the button now shows it: " .. tostring(toggle.label:GetText()))
    f:SetDisplayMode(M.Buy) -- another tab than the panel's (Post)
    assert(not p:IsShown() and not AP.bound(), "Blizzard's tab switch leaves it hidden")
    fire("AUCTION_HOUSE_CLOSED")
    fire("AUCTION_HOUSE_SHOW")
    assert(not p:IsShown() and not AP.bound(), "opening the auction house again leaves it hidden")
    assert(AP.toggle() == toggle and says("Show Gold Forever"), "the same button, offering to show it")
    toggle.scripts.OnClick(toggle)
    assert(p:IsShown() and auction.hidden == false and says("Hide Gold Forever"), "a press shows it again, and it is saved")
  end
  fire("AUCTION_HOUSE_CLOSED")
  AuctionHouseFrame, AuctionHouseFrameDisplayMode = nil, nil
end
-- A quest starter drops: recorded, alerted; the mob's tooltip names it.
GoldForeverDB.catalogue.items[1357] = "Captain Sander's Treasure Map,1,15,12,0,1,0,1,134269"
GoldForeverDB.catalogue.tooltips[1357] = "Captain Sander's Treasure Map\nThis Item Begins a Quest"
C_QuestLog.IsQuestFlaggedCompleted = function() return false end
raidNotices = {}
slots = { { kind = 1, link = "|Hitem:1357::::::::30|h[Map]|h", qty = 1, quest = 136, sources = { "Creature-0-4620-0-12-1922-000Q", 1 } } }
fire("LOOT_READY") fire("LOOT_SLOT_CLEARED", 1) fire("LOOT_CLOSED")
seen("QUEST ALERT ", tostring(raidNotices[1]) .. " | recorded quest " .. tostring(GoldForeverDB.catalogue.questStarters[1357]), "Starts a quest: Captain Sander's Treasure Map - right-click it in your bags to start it. | recorded quest 136")
GameTooltip.lines = {}
for _, h in ipairs(unitTooltipHooks) do h(GameTooltip, { guid = "Creature-0-4620-0-12-1922-000F" }) end
seen("MOB STARTER ", tostring(GameTooltip.lines[3]), "Drops a quest starter: Captain Sander's Treasure Map (25% of loots) · not done")
-- Stop: the session ends and its clock stops.
SlashCmdList.GOLDFOREVER("reset")
-- Posting: a commodity and its confirmation are one post, recorded when the server creates it; an item's unit price is its buyout per item. Each
-- carries the deposit the client asks for it, where the client tells it (retail); Forever's are empty.
C_Item.GetItemLink = function() return "|Hitem:2592::::::::30|h[Wool Cloth]|h" end
C_Item.GetItemID = function() return 2592 end
C_AuctionHouse.PostCommodity, C_AuctionHouse.ConfirmPostCommodity = hookedPost, hookedConfirm
if FLAVOUR == "retail" then
  C_AuctionHouse.CalculateCommodityDeposit = function(itemID, duration, quantity) return itemID == 2592 and duration == 2 and 3 * quantity end
  C_AuctionHouse.CalculateItemDeposit = function(location, duration, quantity) return location and duration == 3 and 250 * quantity end
end
-- A post is recorded only when the server creates the auction: one the deposit was short for (no
-- answer) or one the server refused is no post.
pressKey(C_AuctionHouse.PostItem, {}, 3, 1, 0, 9000) -- the money ran short: never created
clock = clock + 61
pressKey(C_AuctionHouse.PostItem, {}, 3, 4, 0, 8000)
fire("AUCTION_HOUSE_POST_ERROR") -- refused
pressKey(C_AuctionHouse.PostCommodity, {}, 2, 20, 95)
pressKey(C_AuctionHouse.ConfirmPostCommodity, {}, 2, 20, 95)
fire("AUCTION_HOUSE_AUCTION_CREATED", 11)
pressKey(C_AuctionHouse.PostItem, {}, 3, 2, 0, 3000)
pressKey(C_AuctionHouse.PostItem, {}, 3, 2, 0, 3000) -- a second alike auction, no confirmation: two posts
fire("AUCTION_HOUSE_AUCTION_CREATED", 12)
fire("AUCTION_HOUSE_AUCTION_CREATED", 13)
fire("AUCTION_HOUSE_AUCTION_CREATED", 14) -- nothing left waiting: no row
local day = GoldForeverDB.events["2026-10-20"]
seen("POSTS ", tostring(day.post and day.post[1]),
  "1792517415,1,2592,20,95,2,1,;1792517415,1,2592,2,1500,3,,;1792517415,1,2592,2,1500,3,,",
  "1792517415,1,2592,20,95,2,1,60;1792517415,1,2592,2,1500,3,,500;1792517415,1,2592,2,1500,3,,500")
-- A sale mail, read twice: one sale row, no buyer.
function GetInboxNumItems() return 1 end
function GetInboxInvoiceInfo(i) return "seller", "Wool Cloth, bundle", "SomeBuyer", 0, 1900, 120, 95, 0, 0, 20, false end
function GetInboxHeaderInfo(i) return nil, nil, "Alliance Auction House", "Auction successful", 1925, 0, 29.95 end
fire("MAIL_INBOX_UPDATE") wait(2) fire("MAIL_INBOX_UPDATE") wait(2)
seen("SALES ", tostring(day.sale and day.sale[1]), "1792517415,1,Wool Cloth‚ bundle,20,1900,120,95")
-- The same mail two minutes later (fewer days left): still one sale. Then two alike mails: two.
clock = clock + 120; now = now + 120
function GetInboxHeaderInfo(i) return nil, nil, "Alliance Auction House", "Auction successful", 1925, 0, 29.95 - 120 / 86400 end
fire("MAIL_INBOX_UPDATE") wait(2)
seen("SALES AFTER DRIFT ", tostring(day.sale and day.sale[1]), "1792517415,1,Wool Cloth‚ bundle,20,1900,120,95")
function GetInboxNumItems() return 2 end
function GetInboxHeaderInfo(i) return nil, nil, "Alliance Auction House", "Auction successful", 1925, 0, i == 1 and (29.95 - 120 / 86400) or 29.999 end
fire("MAIL_INBOX_UPDATE") wait(2)
seen("SALES AFTER SECOND MAIL ", tostring(day.sale and day.sale[1]), "1792517415,1,Wool Cloth‚ bundle,20,1900,120,95;1792517535,1,Wool Cloth‚ bundle,20,1900,120,95")
-- A sale mail read before its item's name has loaded (the client answers ""): no row without an item,
-- and the read once the name has come writes it, once.
do
  local count, header, invoice = GetInboxNumItems, GetInboxHeaderInfo, GetInboxInvoiceInfo
  local salesBefore = day.sale[1]
  function GetInboxNumItems() return 1 end
  function GetInboxHeaderInfo(i) return nil, nil, "Alliance Auction House", "Auction successful", 5250, 0, 12 end
  function GetInboxInvoiceInfo(i) return "seller", "", "SomeBuyer", 0, 5000, 200, 250, 0, 0, 0, false end
  fire("MAIL_INBOX_UPDATE") wait(2)
  seen("SALE WITHOUT NAME ", tostring(day.sale[1] == salesBefore), "true")
  function GetInboxInvoiceInfo(i) return "seller", "Linen Cloth", "SomeBuyer", 0, 5000, 200, 250, 0, 0, 0, false end
  fire("MAIL_INBOX_UPDATE") wait(2) fire("MAIL_INBOX_UPDATE") wait(2)
  seen("SALE ONCE NAMED ", day.sale[1]:sub(#salesBefore + 1), ";" .. now .. ",1,Linen Cloth,,5000,200,250")
  GetInboxNumItems, GetInboxHeaderInfo, GetInboxInvoiceInfo = count, header, invoice
end
-- The mailbox as a snapshot: a returned stack and gold; no sender kept.
function GetInboxHeaderInfo(i) return nil, nil, "SomeBuyer", "Auction expired", i == 1 and 1925 or 0, 0, 29.5 + i, 1 end
function GetInboxItemLink(i, slot) return slot == 1 and "|Hitem:2592::::::::30|h[Wool Cloth]|h" or nil end
function GetInboxItem(i, slot) return "Wool Cloth", 2592, 0, 20, 1, true end
ATTACHMENTS_MAX_RECEIVE = 12
-- A purchase counts as held until the mailbox is read after it: asking changes nothing in the save, and
-- reading the mailbox drops what it holds by now (review C-13).
GoldForeverDB.settings.auction.bought = { { id = 2592, n = 4, t = ns.me().mail.t - 1 }, { id = 2592, n = 6, t = now + 3600 } }
assert(ns.boughtSince(2592) == 6 and #GoldForeverDB.settings.auction.bought == 2, "the one bought since counts; asking keeps the save as it is")
fire("MAIL_INBOX_UPDATE") wait(3)
assert(#GoldForeverDB.settings.auction.bought == 1 and GoldForeverDB.settings.auction.bought[1].n == 6, "the mailbox read: the one in it dropped")
GoldForeverDB.settings.auction.bought = nil
do
  local m = GoldForeverDB.characters["Player-4620-006C0FC1"].mail
  seen("MAIL ", m.used .. " mails, " .. m.items .. ", " .. m.money .. "c, expires in " .. (m.expires - now) .. " s, sender kept: " .. tostring(m.sender ~= nil), "2 mails, 2592*40, 1925c, expires in 2635200 s, sender kept: false")
end
seen("BUYER KEPT ", tostring((table.concat(day.sale or {}, ";")):find("SomeBuyer") ~= nil), "false")
-- D7: expired auctions from the "expired" mails above (two alike mails, two rows; read again, still two).
fire("MAIL_INBOX_UPDATE") wait(2)
do
  local ends = table.concat(day.auctionEnd or {}, ";")
  local _, n = ends:gsub("expired", "")
  assert(n == 2 and ends:find(",2592,20,,expired", 1, true), "expired auctions: " .. ends)
end
-- D4: at a merchant, a stack sold from the bags, five bought, one bought back; away from it, nothing.
fire("MERCHANT_SHOW") wait(1)
C_Container.UseContainerItem(0, 1)
BuyMerchantItem(1, 5)
BuybackItem(1)
fire("MERCHANT_CLOSED")
C_Container.UseContainerItem(0, 1)
do
  local trades = table.concat(day.merchantTrade or {}, ";")
  assert(trades:find(",sell,2589,7,91,", 1, true), "vendor sale: " .. trades)
  assert(trades:find(",buy,159,5,25,", 1, true), "vendor purchase: " .. trades)
  assert(trades:find(",buyback,2589,7,91,", 1, true), "buyback: " .. trades)
  local _, n = trades:gsub(",sell,", "")
  assert(n == 1, "a sale away from the merchant: " .. trades)
  print("TRADES " .. trades)
end
-- Retail's Sell All Junk: three junk stacks, a sell row each, and no money of its own (the money stream
-- has the merchant's coin once, from PLAYER_MONEY).
if sellAllJunk then
  local keep = { C_Container.GetContainerNumSlots, C_Container.GetContainerItemInfo }
  local bag = {
    { itemID = 3300, quality = 0, stackCount = 2, hyperlink = "|Hitem:3300::::::::30|h[Rabbit's Foot]|h" },
    { itemID = 2589, quality = 1, stackCount = 7, hyperlink = "|Hitem:2589::::::::30|h[Linen]|h" },
    { itemID = 4865, quality = 0, stackCount = 1, hyperlink = "|Hitem:4865::::::::30|h[Ruined Pelt]|h" },
    { itemID = 4867, quality = 0, stackCount = 3, hyperlink = "|Hitem:4867::::::::30|h[Broken Scorpid Leg]|h" },
  }
  C_Container.GetContainerNumSlots = function(b) return b == 0 and #bag or 0 end
  C_Container.GetContainerItemInfo = function(b, s) return b == 0 and bag[s] or nil end
  C_MerchantFrame = sellAllJunk
  local moneyRows = #ns.Views.rows(GoldForeverDB, "money")
  fire("MERCHANT_SHOW") wait(1)
  C_MerchantFrame.SellAllJunkItems()
  fire("MERCHANT_CLOSED")
  local trades = table.concat(day.merchantTrade or {}, ";")
  for _, sale in ipairs({ ",sell,3300,2,26,", ",sell,4865,1,13,", ",sell,4867,3,39," }) do
    assert(trades:find(sale, 1, true), "Sell All Junk " .. sale .. ": " .. trades)
  end
  local _, n = trades:gsub(",sell,", "")
  assert(n == 4, "three junk sales beside the one before: " .. trades)
  local rows = ns.Views.rows(GoldForeverDB, "money")
  assert(#rows == moneyRows, "no money row from the sale itself: " .. (#rows - moneyRows))
  C_Container.GetContainerNumSlots, C_Container.GetContainerItemInfo = keep[1], keep[2]
  C_MerchantFrame = nil
end
-- D7: purchases count only when the server confirms them; a cancel when the server confirms it.
fire("AUCTION_HOUSE_SHOW")
fire("COMMODITY_PRICE_UPDATED", 280, 5600)
C_AuctionHouse.ConfirmCommoditiesPurchase(2589, 20)
fire("COMMODITY_PURCHASE_FAILED")
fire("COMMODITY_PRICE_UPDATED", 300, 6000)
C_AuctionHouse.ConfirmCommoditiesPurchase(2589, 20)
fire("COMMODITY_PURCHASE_SUCCEEDED")
pressKey(C_AuctionHouse.PlaceBid, 77, 10000) -- a bid under the buyout: not a purchase
fire("AUCTION_HOUSE_PURCHASE_COMPLETED", 77)
pressKey(C_AuctionHouse.PlaceBid, 77, 25000)
fire("AUCTION_HOUSE_PURCHASE_COMPLETED", 77)
pressKey(C_AuctionHouse.CancelAuction, 501)
fire("AUCTION_CANCELED", 501)
do
  local buys = table.concat(day.ahBuy or {}, ";")
  local _, n = buys:gsub("[^;]+", "")
  assert(n == 2 and buys:find(",2589,20,6000,1", 1, true) and buys:find(",10221,1,25000,", 1, true), "AH purchases: " .. buys)
  local ends = table.concat(day.auctionEnd or {}, ";")
  assert(ends:find(",2592,20,2100,cancelled", 1, true), "cancelled auction: " .. ends)
  print("AH BUYS " .. buys)
end
-- After a login or /reload, one chat line with what came from the site (gf#407); nothing when nothing is new,
-- nothing with its switch off, and the file seen is kept either way.
do
  local prices, arrival = GoldForever_Prices, ns.settings("arrival")
  local seen = arrival.seenAt
  local function arrive()
    local said, saved = {}, print
    function print(...) said[#said + 1] = table.concat({...}, " ") end
    ns.test.arrive()
    print = saved
    return said
  end
  local list = { { id = "a1", edited = 100, string = ns.Shopping.encode({ { name = "Arrived", entries = {} } }) } }
  GoldForever_Prices = { v = ns.DataFormat.VERSION, at = now - 180, markets = {}, shared = { at = 90, lists = list, profiles = {} } }
  local said = arrive()
  assert(#said == 1 and said[1] == ns.PREFIX .. ": " .. ns.Lists.arrivalLine(1, now - 180, nil, now), "the arrival line: " .. table.concat(said, " | "))
  assert(#arrive() == 0, "nothing new: no line")
  arrival.line = false
  GoldForever_Prices.at = now - 60
  assert(#arrive() == 0 and arrival.seenAt == now - 60, "switched off: no line, the file still seen")
  arrival.line = true
  -- A file of another version shows no prices, so the line does not speak of them.
  GoldForever_Prices = { v = ns.DataFormat.VERSION + 1, at = now - 30, markets = {} }
  assert(#arrive() == 0, "another version's prices: no line")
  GoldForever_Prices, arrival.seenAt = prices, seen
  for i = #ns.settings("auction").lists, 1, -1 do
    if ns.settings("auction").lists[i].id == "a1" then table.remove(ns.settings("auction").lists, i) end
  end
end
-- Lists and profiles carried from the site (Data.lua's `shared`): merged into the save, newest wins.
do
  local prices = GoldForever_Prices
  local site = ns.Shopping.encode({ { name = "From the site", entries = { { itemId = 2589, maxUnit = 3000 } } } })
  local profile = ns.SalePlan.encode({ name = "Site profile", author = "Me", sell = {}, buy = { { itemID = 2589, upTo = 10, maxUnit = 3000 } } })
  -- Read whatever the file's v says (DataFormat.lua): a file of another version still brings them.
  GoldForever_Prices = { v = 2, at = now, markets = {}, shared = { at = 77, lists = { { id = "s1", edited = 100, string = site } }, profiles = { { id = "p1", edited = 100, string = profile } } } }
  ns.test.mergeShared()
  local auction = ns.settings("auction", { rule = {}, duration = 2 })
  local found
  for _, l in ipairs(auction.lists) do if l.id == "s1" then found = l end end
  assert(found and found.name == "From the site" and found.entries[1].maxUnit == 3000, "the site's list is in the save")
  local p1
  for _, p in ipairs(auction.profiles) do if p.id == "p1" then p1 = p end end
  assert(p1 and p1.buy[1].upTo == 10, "and its profile")
  local count = #auction.lists
  ns.test.mergeShared()
  assert(#auction.lists == count, "the same file is not merged twice")
  -- A list for one character keeps its GUID in the save (settings.auction.lists[i].character).
  GoldForever_Prices.shared = { at = 76, lists = { { id = "s2", edited = 100, string = ns.Shopping.encode({ { name = "Alt's", character = "Player-4620-0FFFFFFF", entries = {} } }) } }, profiles = {} }
  ns.test.mergeShared()
  local alt
  for _, l in ipairs(auction.lists) do if l.id == "s2" then alt = l end end
  assert(alt and alt.character == "Player-4620-0FFFFFFF", "the site's list for one character, in the save for it")
  -- So does a profile (settings.auction.profiles[i].character, addon#16).
  GoldForever_Prices.shared = { at = 75, lists = {}, profiles = { { id = "p2", edited = 100, string = ns.SalePlan.encode({ name = "Alt's", author = "Test", character = "Player-4620-0FFFFFFF", sell = {}, buy = {} }) } } }
  ns.test.mergeShared()
  alt = nil
  for _, p in ipairs(auction.profiles) do if p.id == "p2" then alt = p end end
  assert(alt and alt.character == "Player-4620-0FFFFFFF", "the site's profile for one character, in the save for it")
  -- A list deleted in the game stays deleted, and the site's copies are never taken (manual test run 001:
  -- deleted lists and "(older copy)" lists came back at every reload).
  for i, l in ipairs(auction.lists) do if l.id == "s1" then table.remove(auction.lists, i) end end
  auction.removedShared = auction.removedShared or {}
  auction.removedShared.s1 = now
  local copy = ns.Shopping.encode({ { name = "From the site (older copy)", entries = {} } })
  GoldForever_Prices.shared = { at = 78, lists = { { id = "s1", edited = 100, string = site }, { id = "c1", edited = 100, string = copy } }, profiles = {} }
  ns.test.mergeShared()
  for _, l in ipairs(auction.lists) do
    assert(l.id ~= "s1" and l.id ~= "c1", "neither the deleted list nor a site copy came back: " .. tostring(l.name))
  end
  -- A list of the player's own named "(older copy)" is not taken for a copy and kept (review C-24).
  table.insert(auction.lists, { id = "g1", edited = now, name = "Old stock (older copy)", entries = {} })
  ns.test.mergeShared()
  assert(auction.lists[#auction.lists].id == "g1", "the player's list kept")
  table.remove(auction.lists)
  -- The profile in use stays in use when an earlier merge's copy before it is dropped (review B-11).
  local keepProfiles, keepProfile = auction.profiles, auction.profile
  local B, C = { id = "pb", name = "B", author = "", sell = {}, buy = {} }, { id = "pc", name = "C", author = "", sell = {}, buy = {} }
  auction.profiles = { { id = "pa", name = "A (older copy)", author = "", sell = {}, buy = {}, copyOf = "pz" }, B, C }
  auction.profile = 2
  ns.test.mergeShared()
  assert(#auction.profiles == 2 and auction.profiles[auction.profile] == B, "B still in use, not C: " .. tostring(auction.profile and auction.profiles[auction.profile] and auction.profiles[auction.profile].name))
  auction.profiles, auction.profile = keepProfiles, keepProfile
  GoldForever_Prices = prices
end
-- The mailbox's frames as the client places them: a box (left, bottom, width, height in the frame's own
-- units) at an effective scale; hooks chain as the client's do. A mail addon moves one by changing its
-- box, then calling SetPoint. The screen is UIParent: 768 pixels high, 16:9, at `scale`.
local function mailFrame(l, b, w, h, scale)
  local f = widget({ hooks = {}, shown = true, at = { l = l, b = b, w = w, h = h }, scale = scale or 1 })
  function f:GetLeft() return self.at.l end
  function f:GetBottom() return self.at.b end
  function f:GetRight() return self.at.l + self.at.w end
  function f:GetTop() return self.at.b + self.at.h end
  function f:GetEffectiveScale() return self.scale end
  function f:IsShown() return self.shown end
  function f:SetPoint() end
  function f:HookScript(name, fn) local was = self.hooks[name]; self.hooks[name] = function(...) if was then was(...) end fn(...) end end
  return f
end
local function mailScreen(scale)
  if not scale then
    UIParent.GetLeft, UIParent.GetBottom, UIParent.GetRight, UIParent.GetTop, UIParent.GetEffectiveScale = nil, nil, nil, nil, nil
    return
  end
  UIParent.GetLeft, UIParent.GetBottom = function() return 0 end, function() return 0 end
  UIParent.GetRight, UIParent.GetTop = function() return 1365 / scale end, function() return 768 / scale end
  UIParent.GetEffectiveScale = function() return scale end
end
-- The mail helper: one press opens the auction mails in turn (a player's letter and a COD mail stay),
-- the next when the inbox has changed.
do
  local keep = { GetInboxNumItems, GetInboxHeaderInfo, GetInboxInvoiceInfo, AutoLootMailItem }
  local inbox = {
    { "Kael", "Hello", 500, 0, 0, true },
    { "Mallory", "Auction successful: Free gold", 700, 0, 0, true },
    { "Alliance Auction House", "Auction expired: Linen Cloth", 0, 0, 1 },
    { "Alliance Auction House", "Auction successful: Wool Cloth", 1900, 0, 0 },
    { "Bob", "Auction won: Ore", 0, 100, 2 },
  }
  function GetInboxNumItems() return #inbox end
  function GetInboxHeaderInfo(i) local m = inbox[i] if m then return nil, nil, m[1], m[2], m[3], m[4], 20, m[5], false, false, false, m[6] or false end end
  function GetInboxInvoiceInfo() return nil end
  local opened = {}
  function AutoLootMailItem(i) opened[#opened + 1] = inbox[i][2]; table.remove(inbox, i) end
  mailScreen(1)
  MailFrame = mailFrame(16, 240, 338, 424)
  fire("MAIL_SHOW")
  assert(ns.Mail.panel():IsShown(), "the panel shows beside the mailbox")
  -- The inbox closed without MAIL_CLOSED (its close button, Escape): the panel goes with it.
  MailFrame.hooks.OnHide(MailFrame)
  assert(not ns.Mail.panel():IsShown(), "the panel closes when the inbox does")
  fire("MAIL_SHOW")
  assert(ns.Mail.panel():IsShown(), "and shows again at the next mailbox")
  ns.Mail.press()
  fireNow("MAIL_INBOX_UPDATE")
  wait(2)
  fireNow("MAIL_INBOX_UPDATE")
  wait(2)
  assert(#opened == 2 and opened[1]:find("expired") and opened[2]:find("Wool"), "the two auction mails, in order: " .. table.concat(opened, " | "))
  assert(#inbox == 3 and inbox[1][2] == "Hello" and inbox[2][1] == "Mallory", "the letters (one titled like the auction house's) and the COD mail stay")
  -- While the server still works on a mail nothing is taken; a refusal stops the batch.
  local pending = true
  C_Mail = C_Mail or {}
  C_Mail.IsCommandPending = function() return pending end
  table.insert(inbox, { "Alliance Auction House", "Auction successful: Silk", 500, 0, 0 })
  local before = #opened
  ns.Mail.press()
  wait(1)
  assert(#opened == before, "nothing taken while a command is pending")
  pending = false
  wait(1)
  assert(#opened == before + 1, "taken once the server is free")
  fire("MAIL_FAILED")
  C_Mail.IsCommandPending = nil
  -- A slow server (review T-8, B-3): the inbox drops a mail 0.2 s after its take, between the next step
  -- (0.15 s after the answer) and the take's own 0.5 s timeout. One take at a time, each mail once.
  local inFlight, most, takes = 0, 0, {}
  function AutoLootMailItem(i)
    local m = inbox[i]
    takes[#takes + 1] = m[2]
    inFlight = inFlight + 1
    most = math.max(most, inFlight)
    C_Timer.After(0.2, function()
      inFlight = inFlight - 1
      for k, x in ipairs(inbox) do if x == m then table.remove(inbox, k) end end
      fireNow("MAIL_INBOX_UPDATE")
    end)
  end
  for n = 1, 4 do table.insert(inbox, { "Alliance Auction House", "Auction successful: Cloth " .. n, 100, 0, 0 }) end
  ns.Mail.press()
  wait(10)
  assert(most == 1, "one take at a time: " .. most .. " at once")
  assert(table.concat(takes, ",") == "Auction successful: Cloth 1,Auction successful: Cloth 2,Auction successful: Cloth 3,Auction successful: Cloth 4", "each mail once, in order: " .. table.concat(takes, ","))
  -- A mail the server refuses each time: tried again three times, a second apart, then the batch ends.
  takes = {}
  function AutoLootMailItem(i)
    takes[#takes + 1] = inbox[i][2]
    C_Timer.After(0.2, function() fireNow("MAIL_FAILED") end)
  end
  table.insert(inbox, { "Alliance Auction House", "Auction successful: Stuck", 100, 0, 0 })
  ns.Mail.press()
  wait(10)
  assert(#takes == 4, "refused: the first take and three more: " .. #takes)
  assert(ns.Mail.panel().note:GetText():find("refused", 1, true), "and the panel says so: " .. ns.Mail.panel().note:GetText())
  table.remove(inbox)
  fire("MAIL_CLOSED")
  GetInboxNumItems, GetInboxHeaderInfo, GetInboxInvoiceInfo, AutoLootMailItem = keep[1], keep[2], keep[3], keep[4]
  MailFrame = nil
  mailScreen()
end
-- The panel never covers an opened mail (addon#89): under the inbox where there is room, else to its
-- left, else beside the open mail; placed again when a mail opens or a mail addon moves the frames; at
-- the usual UI scales, in both clients' frame sizes, in every look.
do
  -- The panel's box in screen pixels, from its one anchor and the box of the frame it is anchored to.
  local function panelBox(p)
    local a = anchor(p, "TOPLEFT") or anchor(p, "TOPRIGHT")
    local to, ps = a[2], p:GetEffectiveScale()
    local x = (a[3]:find("LEFT") and to.at.l or to.at.l + to.at.w) * to.scale + a[4] * ps
    local y = (a[3]:find("TOP") and to.at.b + to.at.h or to.at.b) * to.scale + a[5] * ps
    local w, h = p:GetWidth() * ps, p:GetHeight() * ps
    local l = a[1]:find("LEFT") and x or x - w
    return { l = l, r = l + w, t = y, b = y - h }
  end
  local function boxOf(f)
    local s = f.scale
    return { l = f.at.l * s, b = f.at.b * s, r = (f.at.l + f.at.w) * s, t = (f.at.b + f.at.h) * s }
  end
  local function meet(a, b) return a.l < b.r and b.l < a.r and a.b < b.t and b.b < a.t end
  local function clear(what, scale)
    local p = ns.Mail.panel()
    local box, open, inbox = panelBox(p), boxOf(OpenMailFrame), boxOf(MailFrame)
    local where = string.format("%s: panel %d,%d-%d,%d, open mail %d,%d-%d,%d", what, box.l, box.b, box.r, box.t, open.l, open.b, open.r, open.t)
    assert(not OpenMailFrame.shown or not meet(box, open), where .. ": the panel covers the open mail")
    assert(not meet(box, inbox), where .. ": the panel covers the inbox")
    assert(box.l >= 0 and box.b >= 0 and box.r <= 1365 and box.t <= 768, where .. ": the panel off the screen")
    return anchor(p, "TOPLEFT") or anchor(p, "TOPRIGHT")
  end
  -- The panel as drawn: 260 by 150 at the UI's scale.
  local function sized(scale)
    local p = ns.Mail.panel()
    p.GetWidth, p.GetHeight, p.GetEffectiveScale = function() return 260 end, function() return 150 end, function() return scale end
  end
  -- Inbox open, then a mail opened: the open mail right of the inbox, as both clients place it.
  local function openMail(scale, w, h, inboxScale)
    mailScreen(scale)
    local top = 768 / scale - 104
    MailFrame = mailFrame(16, top - h, w, h, inboxScale or scale)
    OpenMailFrame = mailFrame(16 + w, top - h, w, h, inboxScale or scale)
    OpenMailFrame.shown = false
    fire("MAIL_SHOW")
    sized(scale)
    OpenMailFrame.shown = true
    if OpenMailFrame.hooks.OnShow then OpenMailFrame.hooks.OnShow(OpenMailFrame) end
    wait(0.1)
  end
  local function close()
    if MailFrame.hooks.OnHide then MailFrame.hooks.OnHide(MailFrame) end
    fire("MAIL_CLOSED")
  end
  -- A mail opened at the usual UI scales, in the retail inbox's size and the classic one's.
  for _, scale in ipairs({ 0.64, 0.8, 1, 1.15 }) do
    for _, size in ipairs({ { 338, 424 }, { 384, 512 } }) do
      local what = string.format("scale %.2f, inbox %dx%d", scale, size[1], size[2])
      openMail(scale, size[1], size[2])
      clear(what, scale)
      close()
    end
  end
  -- Right of the inbox, tops aligned (owner, 2026-11-20); a mail opened there: right of the open mail.
  openMail(1, 338, 424)
  local at = clear("mail open", 1)
  assert(at[1] == "TOPLEFT" and at[2] == OpenMailFrame and at[3] == "TOPRIGHT", "mail open: right of the open mail: " .. tostring(at[3]))
  OpenMailFrame.shown = false
  OpenMailFrame.hooks.OnHide(OpenMailFrame)
  wait(0.1)
  at = clear("mail closed", 1)
  assert(at[1] == "TOPLEFT" and at[2] == MailFrame and at[3] == "TOPRIGHT", "mail closed: right of the inbox: " .. tostring(at[3]))
  OpenMailFrame.shown = true
  OpenMailFrame.hooks.OnShow(OpenMailFrame)
  wait(0.1)
  -- A mail addon puts the open mail under the inbox, where the panel was: it moves out of the way.
  OpenMailFrame.at.l, OpenMailFrame.at.b = 16, MailFrame.at.b - 6 - 424
  OpenMailFrame:SetPoint("TOPLEFT", MailFrame, "BOTTOMLEFT", 0, -6)
  wait(0.1)
  at = clear("open mail moved under the inbox", 1)
  assert(at[2] ~= MailFrame or at[3] ~= "BOTTOMLEFT", "moved off the open mail")
  close()
  -- No room right or below (an addon moved the inbox down and right): left of the inbox.
  openMail(1, 338, 424)
  MailFrame.at.l, MailFrame.at.b = 700, 40
  OpenMailFrame.at.l, OpenMailFrame.at.b = 1038, 40
  MailFrame:SetPoint("BOTTOMLEFT", UIParent, "BOTTOMLEFT", 700, 40)
  wait(0.1)
  at = clear("no room right or below", 1)
  assert(at[1] == "TOPRIGHT" and at[2] == MailFrame and at[3] == "TOPLEFT", "no room right or below: left of the inbox: " .. tostring(at[3]))
  close()
  -- The inbox's tabs hang 30 below it (owner, 2026-11-20: the panel covered them): the panel under them.
  -- No room right (the inbox moved right, no mail open): under it, below the tabs.
  openMail(1, 338, 424)
  OpenMailFrame.shown = false
  MailFrame.at.l = 1000
  MailFrameTab1 = mailFrame(MailFrame.at.l, MailFrame.at.b - 30, 80, 32)
  MailFrameTab2 = mailFrame(MailFrame.at.l + 80, MailFrame.at.b - 30, 80, 32)
  MailFrame:SetPoint("TOPLEFT", UIParent, "TOPLEFT", 1000, -104)
  wait(0.1)
  at = clear("tabs below", 1)
  local p = ns.Mail.panel()
  local tabsBox = boxOf(MailFrameTab1)
  assert(at[3] == "BOTTOMLEFT" and panelBox(p).t <= tabsBox.b, "under the tabs: panel top " .. panelBox(p).t .. ", tabs bottom " .. tabsBox.b)
  -- The button on the mailbox hides the panel and says so; again shows it; the choice is the settings' switch.
  local b = ns.Mail.toggle()
  local function says(text) return ns.upper(b.label:GetText()) == ns.upper(T(text)) end
  assert(b and b:IsShown() and says("Hide Gold Forever"), "the mailbox's button: " .. tostring(b and b.label:GetText()))
  local tipLines = GameTooltip.lines
  GameTooltip.lines = {}
  b.scripts.OnEnter(b)
  assert(table.concat(GameTooltip.lines, "\n"):find(T("Shows or hides Gold Forever's mail panel beside the mailbox."), 1, true), "its tooltip")
  b.scripts.OnLeave(b)
  GameTooltip.lines = tipLines
  b.scripts.OnClick(b)
  assert(not p:IsShown() and GoldForeverDB.settings.mail.helper == false and says("Show Gold Forever"), "the button hides the panel")
  close()
  fire("MAIL_SHOW")
  assert(not ns.Mail.panel():IsShown() and ns.Mail.toggle():IsShown(), "hidden at the next mailbox; the button still there")
  b.scripts.OnClick(b)
  assert(ns.Mail.toggle() == b and ns.Mail.panel():IsShown() and GoldForeverDB.settings.mail.helper == true, "the button shows it again")
  close()
  MailFrameTab1, MailFrameTab2 = nil, nil
  -- An addon scales the mail frames down (0.8) at UI scale 1.
  openMail(1, 384, 512, 0.8)
  clear("mail frames at 0.8", 1)
  close()
  -- Every look: the panel drawn again in it, a mail opened, still clear.
  local keepLook = ns.currentLook()
  for _, look in ipairs({ "web", "classic", "arcane" }) do
    SlashCmdList.GOLDFOREVER("look " .. look)
    openMail(1.15, 384, 512)
    clear(look, 1.15)
    close()
  end
  SlashCmdList.GOLDFOREVER("look " .. keepLook)
  MailFrame, OpenMailFrame = nil, nil
  mailScreen()
end
seen("RARE ROWS ", tostring(GoldForeverDB.events["2026-10-20"] and GoldForeverDB.events["2026-10-20"].rare and GoldForeverDB.events["2026-10-20"].rare[1]), "1792517415,1,947,1429,412,679,nameplate;1792517415,1,947,1429,412,679,nameplate;1792517415,1,61234,1429,412,679,nameplate;1792517415,1,947,1429,412,679,nameplate", "nil")
seen("APPRAISER\n", tostring(ns.test.sessionText and ns.test.sessionText()), "Loot something to start a session.")
for _, h in ipairs(itemTooltipHooks) do h(GameTooltip, { id = 2589 }) end
seen("TOOLTIP ", tostring(GameTooltip.lines[1]), "looted 4x · ~4s 50c a loot", "looted 4x · ~2s 62c a loot")
-- The market's prices in the price block (gf#360): the AH line and the AH (min) line under it, one price a
-- double line, as "AH → 12s 34c / AH (min) → 11s 0c"; another label's line.
local function poolLine(id, label)
  GameTooltip.lines = {}
  for _, h in ipairs(itemTooltipHooks) do h(GameTooltip, { id = id }) end
  local lines = GameTooltip.lines
  for k, l in ipairs(lines) do
    if l:find(label or (T("AH") .. " → "), 1, true) then
      local nextLine = lines[k + 1]
      if not label and nextLine and GameTooltip.doubles[nextLine] and nextLine:find("^" .. T("AH (min)"):gsub("%p", "%%%0") .. " → ") then
        return l .. " / " .. nextLine, GameTooltip.shades[l]
      end
      return l, GameTooltip.shades[l]
    end
  end  return nil
end
-- What the block's two market lines say for an item, from the addon's prices (ns.price, Prices.cheapest).
local function marketLines(id)
  local ah, low = ns.price.market(id), ns.Prices.cheapest(id)
  local text = ah and (T("AH") .. " → " .. ns.price.coins(ah)) or nil
  if text and low and ns.tipLine("minBuyout") then text = text .. " / " .. T("AH (min)") .. " → " .. ns.price.coins(low) end
  return text
end
local function saysMarket(id, why)
  local line, want = poolLine(id), marketLines(id)
  assert(want and line and line:find(want, 1, true), why .. ": " .. tostring(line) .. " for " .. tostring(want))
end
-- Without the companion's file: the own scan's price is the AH line's.
saysMarket(2589, "the own scan's price as AH")
-- gf#367: no supply line in the tooltip, even with sold in the file and a mode saved for it before.
do
  local keep, shiftWas, count = GoldForever_Prices, shiftDown, C_Item.GetItemCount
  C_Item.GetItemCount = function(id) return id == 2589 and 7 or 0 end
  GoldForever_Prices = { v = 1, at = now, markets = { [ns.Prices.mine()[1]] = {
    [2589] = { 1234, 1100, 3, now, nil, sold = 14, listed = 20 } } } }
  GoldForeverDB.settings.tooltip.supply = "always"
  shiftDown = true
  assert(poolLine(2589, "sell a day") == nil and poolLine(2589, "post up to") == nil, "no supply line, a saved mode ignored")
  GoldForeverDB.settings.tooltip.supply = nil
  GoldForever_Prices, shiftDown, C_Item.GetItemCount = keep, shiftWas, count
end
-- Held: how many each character holds, from the saved bags, bank and mail; its mode in Settings → Tooltip.
do
  local line = poolLine(2589, "Held ")
  assert(line and line:find("Held %d+: Testchar %d+ %(") , "the character's Linen in the tooltip: " .. tostring(line))
  GoldForeverDB.settings.tooltip.held = "off"
  assert(poolLine(2589, "Held ") == nil, "switched off, no line")
  GoldForeverDB.settings.tooltip.held = "shift"
  assert(poolLine(999999, "Held ") == nil, "nobody holds it, no line")
end
-- /gf prices without a file.
local said = {}
do
  local saved = print
  function print(...) said[#said + 1] = table.concat({...}, " ") end
  SlashCmdList.GOLDFOREVER("prices")
  print = saved
end
assert(#said == 1 and said[1]:find("no prices file loaded", 1, true), "/gf prices without a file: " .. tostring(said[1]))
-- The server's key for this character's market ("EU-Classic Beta PvE 2-alliance" on Forever), and the
-- other side's.
local POOL_MINE, POOL_OTHER = "forever-EU-normal-" .. side, "forever-EU-normal-" .. otherSide
GoldForever_Prices = { v = 1, at = now, markets = { [POOL_MINE] = { [2589] = { 1234, 1100, 3, now - 7200 } } } }
shiftDown = true -- AH (min) is on Shift by default
saysMarket(2589, "the market lines with the file")
do -- The public API on the running addon, each call on both clients.
  local function got(...) return table.concat({ tostring(select(1, ...)), tostring(select(2, ...)), tostring(select(3, ...)), tostring(select(4, ...)) }, " ") end
  local value, source = ns.Prices.value(2589)
  assert(source == "scan" and got(GoldForeverAPI.GetPrice(2589)):find("^" .. value .. " scan %d+ 1$"), "GetPrice from the own scan: " .. got(GoldForeverAPI.GetPrice(2589)))
  if INTERFACE < 110000 then
    GoldForever_Prices.markets[POOL_MINE][2593] = { 1500, 1400, 2, now - 60 }
    assert(got(GoldForeverAPI.GetPrice(2593)) == "1500 pool 60 2", "GetPrice from the pool: " .. got(GoldForeverAPI.GetPrice(2593)))
    GoldForever_Prices.markets[POOL_MINE][2593] = nil
  end
  assert(GoldForeverAPI.GetPrice(999999) == nil, "GetPrice of an unknown item")
  assert(GoldForeverAPI.GetVendorPrice(2589) == ns.price.vendor(2589), "GetVendorPrice is what a vendor pays")
  local de = GoldForeverAPI.GetDisenchantValue(251962)
  assert(de == nil or type(de) == "number", "GetDisenchantValue: " .. tostring(de))
  assert(GoldForeverAPI.version == 1, "the API's version")
end
if INTERFACE < 110000 then
  -- A reagent with no own listing costs the pool's minimum, so a craft from it shows its profit.
  assert(ns.price.cheapest(2590) == nil and ns.price.buy(2590) == nil, "no price of 2590 anywhere")
  GoldForever_Prices.markets[POOL_MINE][2590] = { 1500, 1400, 2, now }
  assert(ns.price.buy(2590) == 1400 and ns.price.cheapest(2590) == nil, "bought at the pool's minimum: " .. tostring(ns.price.buy(2590)))
  local q = ns.Crafting.quote({ output = 2589, yield = 1, reagents = { { id = 2590, count = 1 } } }, ns.price, function() return 0 end, ns.price.cut)
  assert(q.cost == 1400, "the craft's cost from the pool: " .. tostring(q.cost))
  GoldForever_Prices.markets[POOL_MINE][2590] = nil
else
  -- Retail (T06): the connected group's market ("EU-AnotherRealm-alliance" here), then the region's commodities.
  GoldForever_Prices.markets = { ["retail-EU-AnotherRealm"] = { [2589] = { 100, 90, 2, now } },
    ["retail-EU"] = { [2589] = { 500, 490, 9, now }, [2590] = { 200, 190, 4, now } } }
  assert(ns.price.market(2589) == 100 and ns.Prices.cheapest(2589) == 90, "retail: the group's price first")
  saysMarket(2589, "retail: the group's price")
  assert((poolLine(2590) or ""):find("AH → 2s 0c / " .. T("AH (min)") .. " → 1s 90c", 1, true), "retail: the region's commodity price: " .. tostring(poolLine(2590)))
  do -- The API's players and age are those of the entry the price came from, past a malformed one.
    GoldForever_Prices.markets["retail-EU-AnotherRealm"][2594] = { "x", 1, 1, 1 }
    GoldForever_Prices.markets["retail-EU"][2594] = { 300, 290, 7, now - 5 }
    local value, source, age, players = GoldForeverAPI.GetPrice(2594)
    assert(value == 300 and source == "pool" and age == 5 and players == 7, "GetPrice past a malformed entry: " .. tostring(value) .. " " .. tostring(age) .. " " .. tostring(players))
    GoldForever_Prices.markets["retail-EU-AnotherRealm"][2594], GoldForever_Prices.markets["retail-EU"][2594] = nil, nil
  end
  assert(poolLine(2591) == nil, "retail: neither market has it")
  GoldForever_Prices.markets = { [POOL_MINE] = { [2589] = { 1234, 1100, 3, now } } }
end
-- The typical price and the trend on it, when the companion's file carries the median of the 7 days before.
if INTERFACE < 110000 then
  local e = GoldForever_Prices.markets[POOL_MINE][2589]
  e[5] = 1100
  local at = e[4]
  e[4] = now + 86400 -- newer than the own scan, which would win by far otherwise (Prices.pick)
  assert((poolLine(2589) or ""):find("AH → 12s 34c / " .. T("AH (min)") .. " → 11s 0c", 1, true), "the pool's price, newer than the own scan: " .. tostring(poolLine(2589)))
  assert(select(3, ns.Prices.value(2589)) == 12, "Post gets the trend with the value")
  e[5], e[4] = nil, at
end
assert(poolLine(2590) == nil, "no AH line for an item without a price")
-- A trip to a zone with a neutral auction house (Tanaris, through a loading screen) and back: the zone rows
-- the session records later.
if INTERFACE < 110000 then
  local where = C_Map.GetBestMapForUnit
  C_Map.GetBestMapForUnit = function() return 1446 end
  fire("PLAYER_ENTERING_WORLD", false, false)
  C_Map.GetBestMapForUnit = where
  fire("ZONE_CHANGED_NEW_AREA")
end
-- Settings → Tooltip: the AH line Off takes it away at once, and back.
do
  local before = poolLine(2589)
  GoldForeverDB.settings.tooltip.price = "off"
  assert(poolLine(2589) == nil, "no AH line with it Off")
  GoldForeverDB.settings.tooltip.price = "always"
  assert(poolLine(2589) == before, "and back as it was with it Always")
end
if INTERFACE < 110000 then
  -- One price block: one line names the addon, one AH line, in the block's order (manual test run 001:
  -- three named lines were hard to read; gf#360: the separate scan and pool lines overlapped).
  GameTooltip.lines = {}
  for _, h in ipairs(itemTooltipHooks) do h(GameTooltip, { id = 2589 }) end
  local named, ah, order = 0, 0, {}
  for _, l in ipairs(GameTooltip.lines) do
    if l:find("Gold Forever", 1, true) then named = named + 1 end
    if l:find(T("AH") .. " → ", 1, true) then ah = ah + 1 end
    for _, label in ipairs({ T("Vendor"), T("AH"), T("AH (min)") }) do
      if GameTooltip.doubles[l] and l:gsub("^|cffe0ac45Gold Forever|r ", ""):sub(1, #(label .. " → ")) == label .. " → " then order[#order + 1] = label end
    end
  end
  assert(named <= 1 and ah == 1, "at most one line named, one AH line: " .. table.concat(GameTooltip.lines, " | "))
  assert(table.concat(order, ",") == table.concat({ T("Vendor"), T("AH"), T("AH (min)") }, ","), "Vendor, AH, AH (min) in that order: " .. table.concat(GameTooltip.lines, " | "))
  -- /gf prices with a file: its age, each market's item count, this character's marked.
  said = {}
  local saved = print
  function print(...) said[#said + 1] = table.concat({...}, " ") end
  SlashCmdList.GOLDFOREVER("prices")
  print = saved
  seen("PRICES ", table.concat(said, " / "), "|cffe0ac45Gold Forever|r: prices file written just now · 1 market /   " .. POOL_MINE .. ": 1 item · this character's")
  assert(said[1]:find("prices file written just now · 1 market", 1, true), "/gf prices: the file")
  assert(said[2] and said[2]:find(POOL_MINE .. ": 1 item · this character's", 1, true), "/gf prices: the market")
end
GoldForever_Prices.markets = { [POOL_OTHER] = { [2589] = { 1234, 1100, 3, now } }, [ns.market(side)] = { [2589] = { 1234, 1100, 3, now } } }
assert(not (poolLine(2589) or ""):find("12s 34c", 1, true), "no price from another side's market or the addon's own key: " .. tostring(poolLine(2589)))
GoldForever_Prices = { v = 1, markets = { [POOL_MINE] = { [2589] = { "x", 1100 } } } }
saysMarket(2589, "past a malformed entry: the own scan's")
GoldForever_Prices = { v = 1, markets = { [POOL_MINE] = "x" } }
saysMarket(2589, "past a malformed market: the own scan's")
-- One file with both factions and two regions (contract T05): each character reads its own market (newer
-- than the own scan, which would win otherwise: Prices.pick).
local later = now + 86400
GoldForever_Prices = { v = 1, at = now, markets = {
  ["forever-EU-normal-alliance"] = { [2589] = { 100, 90, 2, later } },
  ["forever-EU-normal-horde"] = { [2589] = { 200, 190, 4, later } },
  ["forever-NA-normal-horde"] = { [2589] = { 300, 290, 6, later } },
} }
if INTERFACE < 110000 then
  local me, client = ns.me(), ns.db().client
  local faction, region = me.faction, client.region
  me.faction = "Alliance"
  assert((poolLine(2589) or ""):find("AH → 1s 0c / " .. T("AH (min)") .. " → 90c", 1, true), "the Alliance character reads its market: " .. tostring(poolLine(2589)))
  me.faction = "Horde"
  assert((poolLine(2589) or ""):find("AH → 2s 0c / " .. T("AH (min)") .. " → 1s 90c", 1, true), "a Horde character reads its market")
  client.region = "US"
  assert((poolLine(2589) or ""):find("AH → 3s 0c / " .. T("AH (min)") .. " → 2s 90c", 1, true), "a Horde character in NA reads NA's")
  me.faction = "Alliance"
  assert(not (poolLine(2589) or ""):find("AH → 1s 0c", 1, true), "an Alliance character in NA has no market in the file")
  me.faction, client.region = faction, region
end
GoldForever_Prices = nil
assert(not (GoldForeverDB.errors and GoldForeverDB.errors["price block tooltip"]), "the price block recorded no error")
-- A client without TooltipDataProcessor loads the file without registering anything.
do
  local saved, before = TooltipDataProcessor, #itemTooltipHooks
  TooltipDataProcessor = nil
  assert(loadfile(dir .. "/ReadModels/Prices.lua"))("GoldForever", { Encode = ns.Encode, Views = ns.Views, Realms = ns.Realms, DataFormat = ns.DataFormat, commands = {}, on = function() end, module = function() end })
  TooltipDataProcessor = saved
  assert(#itemTooltipHooks == before, "nothing registered without TooltipDataProcessor")
end
GameTooltip.lines = {}
for _, h in ipairs(unitTooltipHooks) do h(GameTooltip, { guid = "Creature-0-4620-0-12-1922-000F" }) end
seen("MOB ", tostring(GameTooltip.lines[1]) .. " | " .. tostring(GameTooltip.lines[2]), "looted 4x · ~4s 50c a loot | Linen Cloth 25% · Item‚ 2934 25% · Captain Sander's Treasure Map 25%", "looted 4x · ~2s 62c a loot | Linen Cloth 25% · Item‚ 2934 25% · Captain Sander's Treasure Map 25%")
-- One more loot of that mob after its tooltip was built: counted in place, not by reading every row.
-- It is a fight of its own with no kill XP (a grey mob): its corpse counts as one kill once the fight
-- closes, and looting it again later counts nothing.
-- An enemy player's corpse in the same window (a battleground) is no kill; its coin still counts.
local killsBefore, coinBefore = ns.test.sessionKills() or 0, (ns.test.session() or {}).coin or 0
fire("PLAYER_REGEN_DISABLED")
fire("PLAYER_REGEN_ENABLED")
slots = { { kind = 2, sources = { "Creature-0-4620-0-12-1922-000J", 40, "Player-4620-0E0E0E0E", 25 } } }
fire("LOOT_READY") fire("LOOT_SLOT_CLEARED", 1) money = money + 65; fire("PLAYER_MONEY") fire("LOOT_CLOSED")
wait(10)
assert(ns.test.sessionKills() == killsBefore + 1, "a grey mob's corpse is a kill, the player's beside it none: " .. tostring(ns.test.sessionKills()) .. " after " .. killsBefore)
assert(ns.test.session().coin == coinBefore + 65, "both corpses' coin counts: " .. tostring(ns.test.session().coin) .. " after " .. coinBefore)
-- An enemy player's corpse alone, in a fight of its own: no kill, its coin counts.
fire("PLAYER_REGEN_DISABLED")
fire("PLAYER_REGEN_ENABLED")
slots = { { kind = 2, sources = { "Player-4620-0F0F0F0F", 30 } } }
fire("LOOT_READY") fire("LOOT_SLOT_CLEARED", 1) money = money + 30; fire("PLAYER_MONEY") fire("LOOT_CLOSED")
wait(10)
assert(ns.test.sessionKills() == killsBefore + 1, "an enemy player's corpse is no kill: " .. tostring(ns.test.sessionKills()))
assert(ns.test.session().coin == coinBefore + 95, "its coin counts: " .. tostring(ns.test.session().coin))
-- XP from a kill in a battleground or arena (an enemy player's): XP, but no kill and no XP a kill.
do
  local s, inside = ns.test.session(), IsInInstance
  local kills, xpKills, killXp, xp = s.kills, s.xpKills, s.killXp, s.xp
  IsInInstance = function() return true, "pvp" end
  fire("PLAYER_REGEN_DISABLED")
  ns.emit("xpGained", 200, "kill")
  fire("PLAYER_REGEN_ENABLED")
  wait(10)
  ns.emit("xpGained", 150, "kill") -- after the fight
  IsInInstance = inside
  assert(s.kills == kills and s.xpKills == xpKills and s.killXp == killXp, "a battleground kill's XP is no kill: " .. s.kills .. " after " .. kills .. ", " .. s.killXp .. " kill XP after " .. killXp)
  assert(s.xp == xp + 350, "its XP still counts: " .. s.xp .. " after " .. xp)
end
GameTooltip.lines = {}
for _, h in ipairs(unitTooltipHooks) do h(GameTooltip, { guid = "Creature-0-4620-0-12-1922-000F" }) end
seen("MOB AFTER LOOT ", tostring(GameTooltip.lines[1]), "looted 5x · ~3s 68c a loot", "looted 5x · ~2s 18c a loot")
-- Two corpses looted back to back: the first window's coin arrives after the second opened.
local coinDay = GoldForeverDB.events["2026-10-20"]
local before = #(table.concat(coinDay.loot, ";"))
slots = { { kind = 2, sources = { "Creature-0-4620-0-12-299-00C1", 30 } } }
fireNow("LOOT_READY") fireNow("LOOT_SLOT_CLEARED", 1) fireNow("LOOT_CLOSED")
slots = { { kind = 2, sources = { "Creature-0-4620-0-12-299-00C2", 20 } } }
fireNow("LOOT_READY")
money = money + 30; fireNow("PLAYER_MONEY")
fireNow("LOOT_SLOT_CLEARED", 1) fireNow("LOOT_CLOSED")
money = money + 20; fireNow("PLAYER_MONEY")
wait(3)
seen("BACK TO BACK ", string.sub(table.concat(coinDay.loot, ";"), before + 1), ";1792517535,1,1429,412,679,n299,1,30,,,;1792517535,1,1429,412,679,n299,1,20,,,")

-- A class trainer: spells by level, no profession skill. Tagged with the visitor's class; at the
-- level-up below, what is new there comes up in chat.
do
  local saved = { GetNumTrainerServices, GetTrainerServiceInfo, GetTrainerServiceSkillReq, GetTrainerServiceLevelReq, GetTrainerServiceCost }
  GetNumTrainerServices = function() return 3 end
  GetTrainerServiceInfo = function(i) return ({ "Smite", "Renew", "Smite" })[i], "unavailable", 135924 end
  GetTrainerServiceSkillReq = function() return nil end
  GetTrainerServiceLevelReq = function(i) return ({ 31, 31, 24 })[i] end
  GetTrainerServiceCost = function(i) return ({ 5000, 4000, 3000 })[i] end
  SERVICE_SPELLS = { 591, 139, 585 }
  local me = GoldForeverDB.characters["Player-4620-006C0FC1"]
  seen("SPELLS AT LOGIN ", tostring(me.spells), "17,585,2050", "17,585,2050")
  fire("TRAINER_SHOW") wait(2)
  GetNumTrainerServices, GetTrainerServiceInfo, GetTrainerServiceSkillReq, GetTrainerServiceLevelReq, GetTrainerServiceCost = unpack(saved)
  SERVICE_SPELLS = {}
  seen("TRAINER CLASS ", tostring(GoldForeverDB.catalogue.trainerClasses and GoldForeverDB.catalogue.trainerClasses[8661]), "PRIEST")
  -- Smite (591) trained there: the spellbook is read again once the trainer closes.
  table.insert(SPELLBOOK.class, 591)
  SPELLBOOK.future = 8092
  if INTERFACE >= 110000 then fire("PLAYER_INTERACTION_MANAGER_FRAME_HIDE", Enum.PlayerInteractionType.Trainer) else fire("TRAINER_CLOSED") end
  seen("SPELLS AFTER TRAINER ", tostring(me.spells), "17,585,591,2050", "17,585,591,2050")
end

-- A faction and a currency under closed headers keep what was read before; what shows is updated.
do
  local me = GoldForeverDB.characters["Player-4620-006C0FC1"]
  me.reputation = { factions = "69:6:1000+72:5:100" }
  me.currencies = { items = "3002*5+3001*1" }
  fire("UPDATE_FACTION") fire("CURRENCY_DISPLAY_UPDATE") wait(12)
  seen("REPUTATION ", me.reputation.factions .. " | CURRENCIES " .. me.currencies.items, "69:6:1000+72:5:3200 | CURRENCIES 3001*12+3002*5")
end

-- Levelling: a group kill in a dungeon with rested XP, a quest whose event follows its XP, a level-up.
local lday = GoldForeverDB.events["2026-10-20"]
seen("LOGIN LEVEL ", tostring(lday.level and lday.level[1]) .. " | chat listens " .. tostring(ChatFrame1.registered.TIME_PLAYED_MSG), "1792517410,1,login,30,86400,600,79098,1429,412,679 | chat listens true")
inDungeon = true
GetXPExhaustion = function() return 1000 end; fire("UPDATE_EXHAUSTION")

fighting = true
GetXPExhaustion = function() return 900 end
xpcur = 3600; fire("PLAYER_XP_UPDATE")
fighting = false
-- A boss in the dungeon: its kill's XP is boss XP; a wipe is a boss row too.
fire("ZONE_CHANGED_NEW_AREA")
wait(10)
fire("ENCOUNTER_END", 1443, "Taragaman the Hungerer", 1, 5, 0)
wait(10)
fire("ENCOUNTER_END", 1443, "Taragaman the Hungerer", 1, 5, 1)
-- The rested pool's fall reported before the XP itself: still rested XP spent.
GetXPExhaustion = function() return 800 end; fire("UPDATE_EXHAUSTION")
xpcur = 3700; fire("PLAYER_XP_UPDATE")
-- Out of the dungeon before the XP row is written: it keeps the instance it was earned in.
inDungeon = false
wait(10)
wait(10)
xpcur = 4200; fire("PLAYER_XP_UPDATE")
wait(1)
fire("QUEST_TURNED_IN", 63, 600, 0)
wait(10)
-- A place discovered, no zone change: the game's message says it is exploration XP.
fire("UI_INFO_MESSAGE", 0, "Discovered Razor Hill: 55 experience gained")
xpcur = 4255; fire("PLAYER_XP_UPDATE") wait(10)
-- Gathering: a herb picked (Herb Gathering, then its node's loot) and a vein mined, each its XP.
fire("UNIT_SPELLCAST_SUCCEEDED", "player", "Cast-20", 2366)
slots = { { kind = 1, link = "|Hitem:765::::::::30|h[Silverleaf]|h", qty = 1, sources = { "GameObject-0-4620-0-12-1617-000J", 1 } } }
fire("LOOT_READY") fire("LOOT_SLOT_CLEARED", 1) fire("LOOT_CLOSED")
xpcur = 4295; fire("PLAYER_XP_UPDATE") wait(10)
fire("UNIT_SPELLCAST_SUCCEEDED", "player", "Cast-21", 2575)
xpcur = 4355; fire("PLAYER_XP_UPDATE") wait(10)
-- A gathering spell of a client's own (retail's per expansion), known by the name it shares with Mining.
do
  local named = C_Spell.GetSpellName
  C_Spell.GetSpellName = function(id) return (id == 2575 or id == 423341) and "Mining" or named(id) end
  fire("UNIT_SPELLCAST_SUCCEEDED", "player", "Cast-22", 423341)
  C_Spell.GetSpellName = named
end
xpcur = 4365; fire("PLAYER_XP_UPDATE") wait(10)
-- Another spell is no gathering.
fire("UNIT_SPELLCAST_SUCCEEDED", "player", "Cast-23", 585)
xpcur = 4370; fire("PLAYER_XP_UPDATE") wait(10)
-- A kill or a discovery right next to a gather keeps its own kind: in combat, a kill the client told of
-- just after a fight, a place discovered.
fighting = true
fire("UNIT_SPELLCAST_SUCCEEDED", "player", "Cast-24", 2575)
xpcur = 4390; fire("PLAYER_XP_UPDATE")
fighting = false
wait(10)
fire("PLAYER_REGEN_ENABLED")
fire("UNIT_SPELLCAST_SUCCEEDED", "player", "Cast-25", 8613)
fire("CHAT_MSG_COMBAT_XP_GAIN", "Kobold dies, you gain 25 experience.")
xpcur = 4415; fire("PLAYER_XP_UPDATE") wait(10)
fire("UNIT_SPELLCAST_SUCCEEDED", "player", "Cast-26", 2366)
fire("UI_INFO_MESSAGE", 0, "Discovered Razor Hill: 55 experience gained")
xpcur = 4470; fire("PLAYER_XP_UPDATE") wait(10)
xpcur = 47000; fire("PLAYER_XP_UPDATE") wait(10)
xpcur = 300; xpmax = 49000; played = { 90000, 0 }
fire("PLAYER_REGEN_ENABLED")
fire("PLAYER_XP_UPDATE") fire("PLAYER_LEVEL_UP", 31)
wait(15)
seen("MAP RECT ", tostring(GoldForeverDB.mapArt and GoldForeverDB.mapArt.rects[1429]), "1415,0.40000,0.60000,0.30000,0.50000", "nil")
seen("MAP ART ", tostring(GoldForeverDB.mapArt and GoldForeverDB.mapArt.maps[1411]) .. " | maps " .. tostring(GoldForeverDB.mapArt and GoldForeverDB.mapArt.build), "1002,668,256,256;768730+768731+768732+768733 | maps 1.60.1.70450", "nil | maps nil")
seen("XP ROWS ", tostring(lday.xp and lday.xp[1]), "1792517415,1,330,other,,,1429,30,412,679,,;1792517415,1,400,other,,,1429,30,412,679,,;1792517535,1,300,kill,100,party,1429,30,412,679,,389;1792517535,1,100,boss,100,party,1429,30,412,679,,389;1792517535,1,500,quest,,,1429,30,412,679,,;1792517535,1,55,explore,,,1429,30,412,679,,;1792517535,1,40,gather,,,1429,30,412,679,,;1792517535,1,60,gather,,,1429,30,412,679,,;1792517535,1,10,gather,,,1429,30,412,679,,;1792517535,1,5,other,,,1429,30,412,679,,;1792517535,1,20,kill,,,1429,30,412,679,,;1792517535,1,25,kill,,,1429,30,412,679,Kobold,;1792517535,1,55,explore,,,1429,30,412,679,,;1792517535,1,42530,other,,,1429,30,412,679,,;1792517535,1,700,kill,,,1429,30,412,679,,")
seen("LEVEL ROWS ", tostring(lday.level and lday.level[1]) .. " | chat listens " .. tostring(ChatFrame1.registered.TIME_PLAYED_MSG), "1792517410,1,login,30,86400,600,79098,1429,412,679;1792517535,1,up,31,90000,0,79505,1429,412,679 | chat listens true")
seen("ZONE ROWS ", tostring(lday.zone and lday.zone[1]), "1792517410,1,1429,,;1792517535,1,1446,,;1792517535,1,1429,,;1792517535,1,1429,party,389", "1792517410,1,1429,,;1792517535,1,1429,party,389")
seen("BOSS ROWS ", tostring(lday.boss and lday.boss[1]) .. " | instance " .. tostring(GoldForeverDB.catalogue.instances and GoldForeverDB.catalogue.instances[389]), "1792517535,1,1443,Taragaman the Hungerer,1,5,,1429,389;1792517535,1,1443,Taragaman the Hungerer,1,5,1,1429,389 | instance Ragefire Chasm,party")
-- Scans from three days, several a day: the newest two and one from each earlier day stay.
for _, t in ipairs({ 1792300000, 1792300900, 1792390000, 1792390900 }) do
  table.insert(GoldForeverDB.scans, 1, { t = t, kind = "full", market = "EU-Classic Beta PvE 2-" .. side, rows = {} })
end
-- The in-game window: every page builds and fills from the saved file.
SlashCmdList.GOLDFOREVER("ui")
SlashCmdList.GOLDFOREVER("ui mobs")
SlashCmdList.GOLDFOREVER("ui inventory")
SlashCmdList.GOLDFOREVER("ui design")
SlashCmdList.GOLDFOREVER("ui characters")
SlashCmdList.GOLDFOREVER("ui levelling")
-- The XP by source names gathering on its own, beside kills, quests and exploring.
do
  local mix
  for _, t in pairs(texts) do
    if type(t) == "string" and t:find("^XP by source: ") and t:find(T("Exploring"), 1, true) then mix = t end
  end
  local labels = mix and mix:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")
  seen("LEVELLING MIX ", tostring(labels), "XP by source: Kills 2% · Quests 1% · Bosses 0% · Exploring 0% · Gathering 0% · Other 96%")
end
-- As the website draws them, Gathering in the look's success green and Exploring in its accent: true
-- when a Levelling page of the look in use shows both so.
local function gatheringGreen()
  local green = ns.Theme.escape(ns.Theme.color.success) .. "Gathering|r"
  local gold = ns.Theme.escape(ns.Theme.color.accent) .. "Exploring|r"
  for _, t in pairs(texts) do
    if type(t) == "string" and t:find("^XP by source: ") and t:find(green, 1, true) and t:find(gold, 1, true) then return true end
  end
  return false
end
assert(gatheringGreen(), "Gathering is green and Exploring the accent in the web look")
SlashCmdList.GOLDFOREVER("ui ledger")
-- The classic look: the window of that look opens in place of the web one, on the same page, and the
-- choice is kept; a name it does not know changes nothing.
SlashCmdList.GOLDFOREVER("look classic")
assert(GoldForeverDB.settings.window.look == "classic", "the look is kept in the settings")
SlashCmdList.GOLDFOREVER("ui levelling")
assert(gatheringGreen(), "Gathering is green and Exploring the accent in the classic look")
SlashCmdList.GOLDFOREVER("ui design")
SlashCmdList.GOLDFOREVER("ui inventory")
SlashCmdList.GOLDFOREVER("look nonsense")
assert(GoldForeverDB.settings.window.look == "classic", "an unknown look changes nothing")
-- "/gf" alone opens the hub; "/gf help" lists the commands.
do
  local helped = false
  local chat = print
  local bags = false
  print = function(...) local line = table.concat({ ... }, " ") if line:find("/gf hud", 1, true) then helped = true end if line:find("/gf bags", 1, true) then bags = true end chat(...) end
  local before = ns.hubWindow() ~= nil
  SlashCmdList.GOLDFOREVER("")
  assert((ns.hubWindow() ~= nil) ~= before, "/gf opens the hub, or closes it")
  SlashCmdList.GOLDFOREVER("help")
  print = chat
  assert(helped, "/gf help lists the commands")
  assert(not bags, "no /gf bags in the help")
  SlashCmdList.GOLDFOREVER("")
end
SlashCmdList.GOLDFOREVER("look arcane")
assert(GoldForeverDB.settings.window.look == "arcane", "the arcane look is kept")
SlashCmdList.GOLDFOREVER("ui design")
SlashCmdList.GOLDFOREVER("ui levelling")
assert(gatheringGreen(), "Gathering is green and Exploring the accent in the arcane look")
SlashCmdList.GOLDFOREVER("look web")
SlashCmdList.GOLDFOREVER("ui ledger")
-- The first-run card: due on this fresh save, shown after login, and a preset sets the modules.
do
  assert(GoldForeverDB.settings.firstRun.due == true, "a save with no characters at load is a new install")
  local card = ns.FirstRun.card()
  assert(card and card:IsShown(), "the card shows after login")
  card.show(2)
  card.choose("prices")
  -- Step 3: a look is seen at once, the card drawn again in it on the same step, the preset kept.
  card.show(3)
  card.pickLook("arcane")
  assert(GoldForeverDB.settings.window.look == "arcane", "the card's look button sets the look")
  local arcane = ns.FirstRun.card()
  assert(arcane ~= card and arcane:IsShown() and not card:IsShown(), "the card is drawn again in the new look")
  card = arcane
  local setHud, hudSet = ns.setHud, nil
  ns.setHud = function(on) hudSet = on setHud(on) end
  card.finish(false)
  ns.setHud = setHud
  assert(hudSet == false, "prices only: the HUD on screen goes too")
  SlashCmdList.GOLDFOREVER("look web")
  assert(GoldForeverDB.settings.firstRun.done == true and not card:IsShown(), "done, and closed")
  assert(GoldForeverDB.settings.auction.hidden == true and GoldForeverDB.settings.tooltip.price == "always", "prices only: the price line, no auction panel")
  -- Asked for in combat: shown when the fight ends.
  InCombatLockdown = function() return true end
  SlashCmdList.GOLDFOREVER("welcome")
  assert(not ns.FirstRun.card():IsShown(), "not in combat")
  InCombatLockdown = nil
  fireNow("PLAYER_REGEN_ENABLED")
  assert(ns.FirstRun.card():IsShown(), "shown when the fight ends")
  ns.FirstRun.card():Hide()
  GoldForeverDB.settings.firstRun.done = true
  -- Back to everything on, for the rest of the run.
  ns.FirstRun.apply("everything", { tooltip = GoldForeverDB.settings.tooltip, auction = GoldForeverDB.settings.auction,
    crafting = ns.settings("crafting", { strip = true }), appraiser = GoldForeverDB.settings.appraiser,
    advisor = GoldForeverDB.settings.advisor })
end
-- Settings draws its General tab only when it first opens; the others when chosen.
do
  local before = #frames
  SlashCmdList.GOLDFOREVER("look web")
  SlashCmdList.GOLDFOREVER("ui settings")
  print("SETTINGS FRAMES at opening: " .. (#frames - before))
  -- 55: the HUD's levelling pace picker (gf#379) is a cell and a three-way tab bar.
  assert((#frames - before) <= 55, "Settings builds at most 55 frames at opening: " .. (#frames - before))
end
-- The Guide names only commands the addon has.
for _, c in ipairs(ns.test.GUIDE_COMMANDS) do
  local word = c[1]:match("^/gf%s*(%S*)")
  assert(word == "" or ns.commands[word], "the Guide's command exists: " .. c[1])
end
-- A gold goal, so Home draws its strip with one.
GoldForeverDB.settings.window.goal = { gold = 10000000, by = now + 10 * 86400 }
-- The hub: every page builds in every look, and an accent goes over the look and back.
for _, look in ipairs({ "classic", "arcane", "web" }) do
  SlashCmdList.GOLDFOREVER("look " .. look)
  for _, page in ipairs({ "home", "ledger", "characters", "inventory", "money", "sales", "crafting", "session", "now", "levelling", "mobs", "rares", "companion", "settings", "guide", "design" }) do
    SlashCmdList.GOLDFOREVER("ui " .. page)
  end
  -- Every Settings tab, drawn as a click would.
  local w = ns.hubWindow()
  local settingsPage = w and w.pages.settings
  assert(settingsPage and settingsPage.ensure, "the Settings page is open")
  for _, tab in ipairs({ "general", "modules", "looks" }) do
    settingsPage.ensure(tab)
    assert(settingsPage[tab].built, "Settings tab drawn: " .. tab)
  end
end
-- A table's first order is saved by its column's key, which a column added or moved keeps (review B-42).
do
  local sort = GoldForeverDB.settings.window.sort
  assert(sort.mobs.key == "value" and sort.characters.key == "restedLevels" and sort.crafting.key == "profit", "the first orders are saved by key")
end
-- Settings shows each switch as it is now: the HUD switched by /gf hud, Settings opened again.
do
  SlashCmdList.GOLDFOREVER("ui settings")
  local p = ns.hubWindow().pages.settings
  p.ensure("modules")
  ns.setHud(false)
  SlashCmdList.GOLDFOREVER("ui settings")
  assert(p.modules.rows[2].switch.on == false, "the Session HUD switch (second, under Help translate names) follows /gf hud")
  ns.setHud(true)
  SlashCmdList.GOLDFOREVER("ui settings")
  assert(p.modules.rows[2].switch.on == true, "and back")
end
-- A sale while logged in (addon#94): the client's sold message, one coin sound and one chat line with what
-- arrives after the cut, from the character's own posts (the Wool Cloth posted above); Settings turns it off.
-- Nothing is recorded: the golden saves hold the same rows.
do
  local said, sounds = {}, {}
  local chat, playSound, getCVar = print, PlaySound, GetCVar
  print = function(...) local line = table.concat({ ... }, " ") if line:find(": sold ", 1, true) then said[#said + 1] = ns.plainText(line) end chat(...) end
  PlaySound = function(kit, channel) sounds[#sounds + 1] = tostring(kit) .. " " .. tostring(channel) end
  GetCVar = function(name) if name == "Sound_EnableAllSound" then return "1" end return getCVar(name) end
  local wool = ns.itemName(2592)
  local function sold(name) fire("CHAT_MSG_SYSTEM", "A buyer has been found for your auction of " .. name .. ".") end
  sold(wool)
  assert(said[1] == "Gold Forever: sold " .. wool .. " x20 for 18s 5c (arrives by mail)", "the sale's line, after the cut: " .. tostring(said[1]))
  assert(#sounds == 1 and sounds[1]:find(" Master$"), "one sound, on Master: " .. tostring(sounds[1]))
  sold("Copper Bar")
  assert(said[2] == "Gold Forever: sold Copper Bar (arrives by mail)", "no post of it: the item without an amount")
  local p = ns.hubWindow().pages.settings
  local row
  for _, r in ipairs(p.modules.rows) do if r.mod.name == T("Sale alert") then row = r end end
  assert(row and row.switch.on == true, "Sale alert is on by default in Settings")
  row.mod.set(false)
  sold(wool)
  assert(#said == 2 and #sounds == 2, "off: no line and no sound")
  row.mod.set(true)
  GoldForeverDB.settings.auction.soldAlert = nil
  print, PlaySound, GetCVar = chat, playSound, getCVar
end
-- The quest reward worth the most to sell (addon#95): at the reward choice a gold coin on its button and a
-- tooltip line with its value and the rewards unpriced; nothing on the others; gone when the window closes;
-- Settings turns it off. Linen Cloth x20 beats Wool Cloth x5; the third has no item to price.
do
  local frame = QuestInfoRewardsFrame
  QuestInfoRewardsFrame = CreateFrame("Frame")
  local buttons = {}
  for i = 1, 3 do
    local b = CreateFrame("Button", nil, QuestInfoRewardsFrame)
    b.type = "choice"
    function b:GetID() return i end
    function b:CreateTexture() local t = CreateFrame("Frame", nil, self) function t:SetTexture(path) self.path = path end return t end
    buttons[i] = b
  end
  QuestInfoRewardsFrame.RewardButtons = buttons
  local function coin(b) for _, c in ipairs(b.children) do if c.path and c:IsShown() then return c.path end end end
  local function hover(b)
    GameTooltip.lines = {}
    if b.scripts.OnEnter then b.scripts.OnEnter(b) end
    for _, line in ipairs(GameTooltip.lines) do if line:find("Best to sell", 1, true) then return ns.plainText(line) end end
  end
  questShown = { id = 64, reward = {}, choice = { { link = "|Hitem:2589::::::::30|h[Linen Cloth]|h", n = 20 },
    { link = "|Hitem:2592::::::::30|h[Wool Cloth]|h", n = 5 }, { n = 1 } } }
  fire("QUEST_COMPLETE")
  assert(coin(buttons[1]) == "Interface\\MoneyFrame\\UI-GoldIcon", "the best reward carries the gold coin")
  assert(not coin(buttons[2]) and not coin(buttons[3]), "the others carry none")
  local line = hover(buttons[1])
  local value = ns.plainText(ns.Money.auction(ns.price.worth(2589) * 20)) -- 7s 60c on Forever, 19s on retail
  assert(line and line:find("Best to sell: " .. value .. " (1 reward unpriced)", 1, true), "its tooltip line: " .. tostring(line))
  assert(hover(buttons[2]) == nil, "no line on another reward")
  shiftDown = false
  assert(hover(buttons[1]) == nil, "on Shift by default: Shift up, no line")
  shiftDown = true
  -- Drawn from tooltip data (the reward's own tooltip, or a redraw on Shift): the line once, not again on OnEnter.
  GameTooltip.lines, GameTooltip.GetOwner = {}, function() return buttons[1] end
  for _, h in ipairs(itemTooltipHooks) do h(GameTooltip, { id = 2589 }) end
  buttons[1].scripts.OnEnter(buttons[1])
  local best = 0
  for _, l in ipairs(GameTooltip.lines) do if l:find("Best to sell", 1, true) then best = best + 1 end end
  assert(best == 1, "the line once from the tooltip's data: " .. best)
  GameTooltip.GetOwner = nil
  assert(hover(buttons[1]), "hovered again without it: OnEnter adds it")
  fire("QUEST_FINISHED")
  assert(not coin(buttons[1]), "the window closed: the coin goes")
  questShown.choice = { { link = "|Hitem:2589::::::::30|h[Linen Cloth]|h", n = 1 }, { link = "|Hitem:2592::::::::30|h[Wool Cloth]|h", n = 100 } }
  fire("QUEST_COMPLETE")
  assert(coin(buttons[2]) and not coin(buttons[1]), "another quest: its own best is marked")
  assert(hover(buttons[1]) == nil and hover(buttons[2]), "the line on its best only, not on one marked before")
  fire("QUEST_FINISHED")
  local p = ns.hubWindow().pages.settings
  local row
  for _, r in ipairs(p.modules.rows) do if r.mod.name == T("Best quest reward") then row = r end end
  assert(row and row.switch.on == true, "Best quest reward is on by default in Settings")
  row.mod.set(false)
  fire("QUEST_COMPLETE")
  assert(not coin(buttons[1]) and hover(buttons[1]) == nil, "off: no coin and no line")
  row.mod.set(true)
  GoldForeverDB.settings.prices.bestReward = nil
  questShown, QuestInfoRewardsFrame = nil, frame
end
-- At a merchant (gf#317): an item that resells carries the coin and the tooltip line, Always by default; one with
-- no sales, a thin margin or a token cost gets nothing; limited stock says so; the buyback tab and the switch in
-- Settings take the coin away. Both ways of reading the merchant are driven.
do
  local keep = { GetMerchantNumItems, GetMerchantItemID, GetMerchantItemInfo, C_MerchantFrame, GoldForever_Prices }
  local mine = ns.Prices.mine()[1]
  GoldForever_Prices = { v = 1, at = now, markets = { [mine] = {
    [90001] = { 49800, 40000, 3, now, 49000 }, [90002] = { 49800, 40000, 3, now },
    [90003] = { 1000, 900, 3, now, 1000 }, [90004] = { 49800, 40000, 3, now, 49000 }, [90005] = { 49800, 40000, 3, now, 49000 },
    [90006] = { 49800, 40000, 3, now, 49000, sold = 21, listed = 9 }, [90007] = { 49800, 40000, 3, now, 49000, sold = 0, listed = 9 } } } }
  local goods = { { 90001, 9000, 1, -1, false }, { 90002, 9000, 1, -1, false }, { 90003, 900, 1, -1, false },
    { 90004, 9000, 1, 2, false }, { 90005, 9000, 1, -1, true }, { 90006, 9000, 1, -1, false }, { 90007, 9000, 1, -1, false } }
  GetMerchantNumItems = function() return #goods end
  GetMerchantItemID = function(i) return goods[i][1] end
  GetMerchantItemInfo = function(i) local g = goods[i]; return "Good", 0, g[2], g[3], g[4], true, true, g[5] end
  local buttons = {}
  for i = 1, #goods do
    local b = CreateFrame("Button", nil, UIParent)
    function b:GetID() return i end
    function b:IsShown() return true end
    function b:CreateTexture() local t = CreateFrame("Frame", nil, self) function t:SetTexture(path) self.path = path end return t end
    buttons[i] = b
    _G["MerchantItem" .. i .. "ItemButton"] = b
  end
  local function coin(b) for _, c in ipairs(b.children) do if c.path and c:IsShown() then return c.path end end end
  local function hover(b)
    GameTooltip.lines = {}
    if b.scripts.OnEnter then b.scripts.OnEnter(b) end
    for _, line in ipairs(GameTooltip.lines) do if line:find("Resell", 1, true) then return ns.plainText(line) end end
  end
  local function check(how)
    MerchantFrame_UpdateMerchantInfo()
    assert(coin(buttons[1]) == "Interface\\MoneyFrame\\UI-GoldIcon", how .. ": the coin on a resale")
    assert(not coin(buttons[2]), how .. ": no sales, no coin")
    assert(not coin(buttons[3]), how .. ": below the margin, no coin")
    assert(not coin(buttons[5]), how .. ": a token cost, no coin")
    local line = hover(buttons[1])
    assert(line and line:find("on the AH", 1, true) and line:find("after the cut", 1, true) and not line:find("limited", 1, true), how .. ": the line: " .. tostring(line))
    assert(hover(buttons[2]) == nil, how .. ": no line without the coin")
    assert(hover(buttons[4]):find("(limited)", 1, true), how .. ": limited stock says so")
    assert(not hover(buttons[1]):find(" a day)", 1, true), how .. ": no sold in the file, no rate")
    assert(hover(buttons[6]):find("on the AH (3 a day) · +", 1, true), how .. ": sold in the file, the rate: " .. tostring(hover(buttons[6])))
    assert(not coin(buttons[7]), how .. ": sold 0, no coin though a typical price")
  end
  C_MerchantFrame = nil
  check("GetMerchantItemInfo")
  C_MerchantFrame = { GetItemInfo = function(i) local g = goods[i]; return { price = g[2], stackCount = g[3], numAvailable = g[4], hasExtendedCost = g[5] } end }
  check("C_MerchantFrame.GetItemInfo")
  local shiftWas = shiftDown
  shiftDown = false
  assert(hover(buttons[1]), "Always by default: shown without Shift")
  GoldForeverDB.settings.tooltip.vendorResale = "shift"
  assert(hover(buttons[1]) == nil, "With Shift, Shift up: no line")
  shiftDown = true
  assert(hover(buttons[1]), "With Shift, Shift held: the line")
  shiftDown = false
  GoldForeverDB.settings.tooltip.vendorResale = "off"
  assert(hover(buttons[1]) == nil, "Off: no line")
  assert(coin(buttons[1]), "Off: the coin stays")
  GoldForeverDB.settings.tooltip.vendorResale = "always"
  shiftDown = shiftWas
  local recorded = tostring(GoldForeverDB.catalogue.vendor[90001])
  assert(recorded == "nil", "nothing recorded: " .. recorded)
  -- Drawn from tooltip data: the line once, not again on OnEnter.
  GameTooltip.lines, GameTooltip.GetOwner = {}, function() return buttons[1] end
  for _, h in ipairs(itemTooltipHooks) do h(GameTooltip, { id = 90001 }) end
  buttons[1].scripts.OnEnter(buttons[1])
  local shown = 0
  for _, l in ipairs(GameTooltip.lines) do if l:find("Resell", 1, true) then shown = shown + 1 end end
  assert(shown == 1, "the line once from the tooltip's data: " .. shown)
  GameTooltip.GetOwner = nil
  MerchantFrame_UpdateBuybackInfo()
  assert(not coin(buttons[1]) and hover(buttons[1]) == nil, "the buyback tab: no coin and no line")
  MerchantFrame_UpdateMerchantInfo()
  local p = ns.hubWindow().pages.settings
  local row
  for _, r in ipairs(p.modules.rows) do if r.mod.name == T("Vendor resale") then row = r end end
  assert(row and row.switch.on == true, "Vendor resale is on by default in Settings")
  row.mod.set(false)
  MerchantFrame_UpdateMerchantInfo()
  assert(not coin(buttons[1]) and hover(buttons[1]) == nil, "off: no coin and no line")
  row.mod.set(true)
  GoldForeverDB.settings.prices.vendorResale = nil
  MerchantFrame_UpdateMerchantInfo()
  print("VENDOR RESALE coin " .. tostring(coin(buttons[1])) .. ", line: " .. tostring(hover(buttons[1])))
  for i = 1, #goods do _G["MerchantItem" .. i .. "ItemButton"] = nil end
  GetMerchantNumItems, GetMerchantItemID, GetMerchantItemInfo, C_MerchantFrame, GoldForever_Prices = keep[1], keep[2], keep[3], keep[4], keep[5]
end
-- Bags full (addon#96): the stack worth least in all carries a copper coin on its slot in Blizzard's bag frame
-- and one tooltip line; a free slot, or the switch in Settings, takes it away. Nothing is moved or deleted
-- but by the throw-away button's second press (gf#360), nothing recorded (the bag frame is shown and
-- refreshed by hand, so no bag event re-reads the bags).
do
  local keep = { C_Container.GetContainerNumSlots, C_Container.GetContainerItemInfo, C_Container.GetContainerNumFreeSlots, C_Container.PickupContainerItem,
    ns.BagVerdict.wanted, ns.queueNeeds }
  local wanted = {}
  ns.BagVerdict.wanted, ns.queueNeeds = function() return wanted end, function() return {} end
  local free, touched = 0, 0
  local items = { { itemID = 2589, stackCount = 7 }, { itemID = 2589, stackCount = 1 }, { itemID = 2592, stackCount = 1, isBound = true } }
  C_Container.GetContainerNumSlots = function(b) return b == 0 and #items or 0 end
  C_Container.GetContainerItemInfo = function(b, s) return b == 0 and items[s] or nil end
  C_Container.GetContainerNumFreeSlots = function(b) return b == 0 and free or 0, 0 end
  C_Container.PickupContainerItem = function() touched = touched + 1 end
  -- Blizzard's first bag frame, as the classic client numbers it: Item1 is the bag's last slot.
  local frame = CreateFrame("Frame", "ContainerFrame1", UIParent)
  ContainerFrame1, frame.size = frame, #items
  frame.GetID = function() return 0 end
  frame:Hide()
  local coins = {}
  for i = 1, #items do
    local b = CreateFrame("Button", nil, frame)
    local slot = #items + 1 - i
    b.GetID = function() return slot end
    -- Only the copper coin counts here: a bag verdict's mark is another texture on the same button.
    b.CreateTexture = function()
      local t = CreateFrame("Frame")
      t.SetTexture = function(_, path) if path:find("CopperIcon", 1, true) then coins[slot] = t end end
      return t
    end
    _G["ContainerFrame1Item" .. i] = b
  end
  local function on(slot) return coins[slot] ~= nil and coins[slot]:IsShown() end
  -- Linen x7, Linen x1 and a soulbound Wool Cloth worth less than either: the single Linen is the one.
  local cheapest, total = 2, ns.price.worth(2589)
  assert(ns.price.worth(2592) < total, "the soulbound stack would be the cheapest")
  ns.BagMark.refresh()
  wait(0)
  assert(not on(1) and not on(2), "bags closed: no mark")
  frame:Show()
  wait(0)
  assert(on(cheapest) and not on(1) and not on(3), "full: the coin on the stack worth least, never the soulbound one")
  local function tip(slot)
    GameTooltip.lines = {}
    GameTooltip.GetOwner = function() return _G["ContainerFrame1Item" .. (#items + 1 - slot)] end
    for _, hook in ipairs(itemTooltipHooks) do hook(GameTooltip, { id = items[slot].itemID }) end
    for _, line in ipairs(GameTooltip.lines) do if line:find(T("Cheapest in your bags"), 1, true) then return line end end
  end
  assert(tip(cheapest) and tip(cheapest):find("Cheapest in your bags: " .. ns.price.coins(total), 1, true), "its tooltip line: " .. tostring(tip(cheapest)))
  assert(tip(1) == nil, "no line on another slot, though the same item")
  shiftDown = false
  assert(tip(cheapest) == nil, "on Shift by default: Shift up, no line")
  shiftDown = true
  C_Container.GetContainerItemQuestInfo = function(b, s) return { isQuestItem = b == 0 and s == 2 } end
  ns.BagMark.refresh()
  wait(0)
  assert(on(1) and not on(2), "a quest item is never it: the next cheapest")
  C_Container.GetContainerItemQuestInfo = nil
  ns.BagMark.refresh()
  wait(0)
  free = 1
  ns.BagMark.refresh()
  wait(0)
  assert(not on(cheapest), "a free slot: the mark goes")
  assert(tip(cheapest) == nil, "and its line")
  free = 0
  local p = ns.hubWindow().pages.settings
  local row
  for _, r in ipairs(p.modules.rows) do if r.mod.name == T("Cheapest in full bags") then row = r end end
  assert(row and row.switch.on == true, "on by default in Settings, Modules")
  -- Eleven modules and more run past the page's ~400 px (11 × 38): the list hangs in a body that scrolls.
  assert(row:GetParent():GetParent() == p.modules.body and p.modules.body:GetParent():GetParent() == p.modules, "the Modules list scrolls")
  ns.BagMark.refresh()
  wait(0)
  assert(on(cheapest), "full again: the mark is back")
  row.mod.set(false)
  wait(0)
  assert(not on(cheapest), "switched off: no mark")
  row.mod.set(true)
  wait(0)
  assert(on(cheapest), "switched on: the mark")
  assert(touched == 0, "nothing picked up, moved or deleted")
  -- The throw-away button (gf#360): beside the open backpack while the bags are full; the first press names
  -- the coin's stack and its worth, a second deletes it, on the click alone (its 5 s: bagmark_test.lua).
  local cursor, deleted, chat = nil, {}, {}
  GetCursorInfo = function() if cursor then return "item", items[cursor].itemID end end
  ClearCursor = function() cursor = nil end
  C_Container.PickupContainerItem = function(_, slot) touched = touched + 1 cursor = slot end
  DeleteCursorItem = function() deleted[#deleted + 1] = items[cursor].itemID .. "x" .. items[cursor].stackCount table.remove(items, cursor) cursor, free = nil, 1 end
  local function throw() return ns.BagMark.throwButton() end
  local function press(b) local said = print print = function(...) chat[#chat + 1] = table.concat({ ... }, " ") end b.scripts.OnClick(b) print = said end
  local b = throw()
  assert(b and b:IsShown() and b.parent == frame, "full bags: the button on the open backpack")
  assert(b.label:GetText() == T("Throw away cheapest"), "its label: " .. tostring(b.label:GetText()))
  free = 1
  ns.BagMark.refresh()
  wait(0)
  assert(throw() == nil, "a free slot: no button")
  free = 0
  ns.BagMark.refresh()
  wait(0)
  b = throw()
  press(b)
  assert(#deleted == 0 and touched == 0, "the first press deletes nothing")
  local armed = b.label:GetText()
  assert(armed:find(ns.itemName(2589), 1, true) and armed:find(ns.price.coins(total), 1, true), "the first press names the stack and its worth: " .. armed)
  wanted[2589] = true
  press(b)
  assert(#deleted == 0 and throw() == nil, "an item wanted since is never thrown away: " .. table.concat(deleted, ","))
  wanted[2589] = nil
  ns.BagMark.refresh()
  wait(0)
  b = throw()
  press(b)
  pressKey(function() return true end) -- another key between the presses changes nothing
  local ok = pcall(DeleteCursorItem)
  assert(not ok, "DeleteCursorItem is refused outside a press")
  press(b)
  assert(table.concat(deleted, ",") == "2589x1", "the second press deletes the coin's stack: " .. table.concat(deleted, ","))
  local line = chat[#chat] or ""
  assert(line:find(ns.itemName(2589), 1, true) and line:find(ns.price.coins(total), 1, true), "a chat line says what went and its worth: " .. line)
  ns.BagMark.refresh()
  wait(0)
  assert(throw() == nil, "a slot free now: the button goes")
  table.insert(items, 2, { itemID = 2589, stackCount = 1 })
  free = 0
  for _, r in ipairs(p.modules.rows) do if r.mod.name == T("Throw-away button") then row = r end end
  assert(row and row.switch.on == true, "the button's switch, on by default in Settings, Modules")
  row.mod.set(false)
  wait(0)
  assert(throw() == nil and on(cheapest), "switched off: no button, the coin stays")
  row.mod.set(true)
  wait(0)
  assert(throw(), "switched on: the button")
  GetCursorInfo, ClearCursor, DeleteCursorItem = nil, nil, nil
  frame:Hide()
  GoldForeverDB.settings.prices.bagMark = nil
  GoldForeverDB.settings.prices.throwAway = nil
  ns.BagVerdict.wanted, ns.queueNeeds = keep[5], keep[6]
  ContainerFrame1, GameTooltip.GetOwner, GameTooltip.lines = nil, nil, {}
  for i = 1, #items do _G["ContainerFrame1Item" .. i] = nil end
  C_Container.GetContainerNumSlots, C_Container.GetContainerItemInfo, C_Container.GetContainerNumFreeSlots, C_Container.PickupContainerItem = keep[1], keep[2], keep[3], keep[4]
end
-- Bag verdicts (gf#319): each bag and bank item carries post, vendor or disenchant, keep has no mark, and the
-- tooltip says the word; the coin keeps its corner, combat draws nothing, the switch takes it all away.
do
  local keep = { C_Container.GetContainerNumSlots, C_Container.GetContainerItemInfo, C_Container.GetContainerNumFreeSlots, C_Container.PickupContainerItem, C_Container.UseContainerItem, ns.price.worth, ns.price.vendor, ns.price.disenchant, ns.price.enchanting, ns.price.itemInfo, ns.queueNeeds, ns.price.valued, ns.price.cheapest }
  local started = clock -- set back at the end, so the session's timers fall where they did
  local POST, VENDOR, DE, LISTED, QUEUED, GEAR, QUEST, BANKED = 9001, 9002, 9003, 9004, 9005, 9006, 9007, 9008
  local items = { { itemID = POST }, { itemID = VENDOR }, { itemID = DE }, { itemID = LISTED }, { itemID = QUEUED }, { itemID = GEAR, isBound = true }, { itemID = QUEST } }
  local touched, free = 0, 1
  C_Container.GetContainerNumSlots = function(b) return b == 0 and #items or 0 end
  C_Container.GetContainerItemInfo = function(b, s) if b == -1 then return s == 1 and { itemID = BANKED } or nil end return b == 0 and items[s] or nil end
  C_Container.GetContainerNumFreeSlots = function(b) return b == 0 and free or 0, 0 end
  C_Container.PickupContainerItem = function() touched = touched + 1 end
  C_Container.UseContainerItem = C_Container.PickupContainerItem
  C_Container.GetContainerItemQuestInfo = function(_, s) return { isQuestItem = s == 7 } end
  ns.price.worth = function(id) if id == VENDOR then return 15, "vendor" end return 120, "auction" end
  ns.price.vendor = function() return 15 end
  -- gf#367: a post lists at the market value with nobody in the scan to undercut.
  ns.price.valued = function() return 12600, "market" end
  ns.price.cheapest = function() return nil end
  ns.price.disenchant = function(id) if id == DE then return 500, 25 end end
  ns.price.enchanting = function() return 300 end
  ns.price.itemInfo = function(id) return 2, 20, id == GEAR and 4 or 7 end
  ns.queueNeeds = function() return { [QUEUED] = 2 } end
  local auction = ns.auctionSettings()
  local listsWere = auction.lists
  auction.lists = { { name = "Verdict test", entries = { { itemId = LISTED } } } }
  local marks = {}
  local function button(slot, parent, name)
    local b = CreateFrame("Button", nil, parent)
    b.GetID = function() return slot end
    b.CreateTexture = function()
      local t = CreateFrame("Frame")
      t.SetTexture = function(_, path) t.path = path end
      marks[b] = marks[b] or {}
      table.insert(marks[b], t)
      return t
    end
    _G[name] = b
    return b
  end
  local frame = CreateFrame("Frame", "ContainerFrame1", UIParent)
  ContainerFrame1, frame.size = frame, #items
  frame.GetID = function() return 0 end
  frame:Hide()
  local buttons = {}
  for slot = 1, #items do buttons[slot] = button(slot, frame, "ContainerFrame1Item" .. slot) end
  local function icon(b)
    for _, t in ipairs(marks[b] or {}) do if t:IsShown() then return t.path end end
    return nil
  end
  local function redraw() ns.BagVerdict.refresh() wait(1) end
  frame:Show()
  wait(1)
  redraw()
  assert((icon(buttons[1]) or ""):find("gavel", 1, true), "post's mark: " .. tostring(icon(buttons[1])))
  assert((icon(buttons[2]) or ""):find("coins", 1, true), "vendor's mark: " .. tostring(icon(buttons[2])))
  assert((icon(buttons[3]) or ""):find(T("Disenchant"), 1, true), "disenchant's mark: " .. tostring(icon(buttons[3])))
  for slot = 4, 7 do assert(icon(buttons[slot]) == nil, "keep has no mark: slot " .. slot) end
  local function tip(b, id)
    GameTooltip.lines = {}
    GameTooltip.GetOwner = function() return b end
    for _, hook in ipairs(itemTooltipHooks) do hook(GameTooltip, { id = id }) end
    for _, line in ipairs(GameTooltip.lines) do if line:find(T("Suggestion") .. " → ", 1, true) then return (line:gsub("^.-" .. T("Suggestion") .. " → ", "")) end end
    return nil
  end
  shiftDown = true
  -- Nobody else lists it in the scan, so the Sell tab's price alone: 120% of the market value 12600, to the silver.
  local posted = string.format(T("Post at %s (you get %s)"), ns.price.coins(15100), ns.price.coins(math.floor(15100 * (1 - ns.price.cut))))
  assert(tip(buttons[1], POST) == posted, "post's line: the listing price and what arrives: " .. tostring(tip(buttons[1], POST)))
  assert((tip(buttons[2], VENDOR) or ""):find("vendor (vendor", 1, true), "vendor's line")
  assert((tip(buttons[3], DE) or ""):find("disenchant (~", 1, true), "disenchant's line")
  assert((tip(buttons[4], LISTED) or ""):find("keep (on a shopping list)", 1, true), "listed: keep")
  assert((tip(buttons[5], QUEUED) or ""):find("keep (in the craft queue)", 1, true), "queued: keep")
  assert((tip(buttons[6], GEAR) or ""):find("keep (soulbound gear)", 1, true), "soulbound gear: keep")
  assert((tip(buttons[7], QUEST) or ""):find("keep (a quest item)", 1, true), "quest item: keep")
  assert(tip(buttons[1], VENDOR) == nil, "another item on the button since the draw: no stale line")
  shiftDown = false
  assert(tip(buttons[1], POST) == nil, "on Shift by default: Shift up, no line")
  shiftDown = true
  -- gf#377: the slot read from the tooltip's own data, so another bag addon's button (no mark drawn on it), the
  -- bank and a merchant each show what they hold.
  do
    local foreign = CreateFrame("Button", nil, UIParent)
    local function block(getter, args, id, owner)
      GameTooltip.lines = {}
      GameTooltip.GetOwner = function() return owner or foreign end
      GameTooltip.GetPrimaryTooltipInfo = function() return { getterName = getter, getterArgs = args } end
      for _, hook in ipairs(itemTooltipHooks) do hook(GameTooltip, { id = id }) end
      GameTooltip.GetPrimaryTooltipInfo = nil
      local out = {}
      for _, line in ipairs(GameTooltip.lines) do
        local label, value = line:match("^(.-) → (.*)$")
        if label then out[label:sub(1, #ns.PREFIX + 1) == ns.PREFIX .. " " and label:sub(#ns.PREFIX + 2) or label] = value end
      end
      return out
    end
    local each = string.format(T("%s (%s/each)"), ns.price.coins(60), ns.price.coins(15))
    items[2] = { itemID = VENDOR, stackCount = 4 }
    local b = block("GetBagItem", { 0, 2 }, VENDOR)
    assert(b[T("Vendor")] == each, "another bag addon's button: the stack's total (each): " .. tostring(b[T("Vendor")]))
    assert((b[T("Suggestion")] or ""):find("vendor (vendor", 1, true), "and its Suggestion, with no mark drawn: " .. tostring(b[T("Suggestion")]))
    assert(block("GetBagItem", { 0, 2 }, POST)[T("Suggestion")] == nil, "the slot holds another item: no Suggestion")
    items[2] = { itemID = VENDOR }
    local numSlots = C_Container.GetContainerNumSlots
    C_Container.GetContainerNumSlots = function(bag) return bag == -1 and 2 or numSlots(bag) end
    local inv = BankButtonIDToInvSlotID
    BankButtonIDToInvSlotID = function(slot) return 47 + slot end
    local stack = C_Container.GetContainerItemInfo
    C_Container.GetContainerItemInfo = function(bag, slot) if bag == -1 and slot == 1 then return { itemID = BANKED, stackCount = 4 } end return stack(bag, slot) end
    b = block("GetInventoryItem", { "player", 48 }, BANKED)
    assert(b[T("Vendor")] == each and b[T("Suggestion")], "the bank's own slot: total (each) and the Suggestion: " .. tostring(b[T("Vendor")]))
    assert(block("GetInventoryItem", { "player", 16 }, BANKED)[T("Suggestion")] == nil, "worn gear is no bank slot")
    BankButtonIDToInvSlotID, C_Container.GetContainerItemInfo, C_Container.GetContainerNumSlots = inv, stack, numSlots
    -- Over a marked bag button, the data still wins: a merchant's item, one unit and no Suggestion.
    b = block("GetMerchantItem", { 1 }, VENDOR, buttons[2])
    assert(b[T("Vendor")] == ns.price.coins(15) and b[T("Suggestion")] == nil, "a merchant's item: one unit, no Suggestion: " .. tostring(b[T("Suggestion")]))
  end
  -- Bags full: the coin goes on the cheapest priced stack, and that slot's verdict mark gives way to it.
  free = 0
  ns.price.worth = function(id) if id == VENDOR then return 1, "vendor" end return 120, "auction" end
  ns.BagMark.refresh()
  wait(1)
  redraw()
  local coin
  for _, t in ipairs(marks[buttons[2]]) do if t:IsShown() then coin = t.path end end
  assert(coin and coin:find("CopperIcon", 1, true), "the coin wins its corner: " .. tostring(coin))
  assert(#marks[buttons[2]] == 2 and not marks[buttons[2]][1]:IsShown() ~= not marks[buttons[2]][2]:IsShown(), "one mark on the slot, not two")
  free = 1
  ns.BagMark.refresh()
  wait(1)
  redraw()
  ns.price.worth = function(id) if id == VENDOR then return 15, "vendor" end return 120, "auction" end
  -- The bank's own slots, as the classic client numbers them.
  local bank = CreateFrame("Frame", "BankFrame", UIParent)
  BankFrame = bank
  bank:Hide()
  local banked = button(1, bank, "BankFrameItem1")
  bank:Show()
  redraw()
  assert((icon(banked) or ""):find("gavel", 1, true), "a bank slot carries its mark: " .. tostring(icon(banked)))
  bank:Hide()
  -- Combat: nothing drawn until it ends.
  items[1] = { itemID = VENDOR }
  InCombatLockdown = function() return true end
  local at = clock
  redraw()
  clock = at
  assert((icon(buttons[1]) or ""):find("gavel", 1, true), "in combat the marks stay as they were")
  InCombatLockdown = nil
  fire("PLAYER_REGEN_ENABLED")
  wait(1)
  assert((icon(buttons[1]) or ""):find("coins", 1, true), "redrawn when the fight ends: " .. tostring(icon(buttons[1])))
  items[1] = { itemID = POST }
  -- Settings: on by default, and the switch takes every mark and line away.
  local p = ns.hubWindow().pages.settings
  local row
  for _, r in ipairs(p.modules.rows) do if r.mod.name == T("Bag verdicts") then row = r end end
  assert(row and row.switch.on == true, "on by default in Settings, Modules")
  row.mod.set(false)
  wait(1)
  assert(icon(buttons[2]) == nil and tip(buttons[2], VENDOR), "switched off: no mark; the Suggestion line has its own mode")
  row.mod.set(true)
  wait(1)
  assert(icon(buttons[2]) ~= nil, "switched on: the mark")
  assert(touched == 0, "nothing picked up, moved or sold")
  assert(rawget(GoldForeverDB.settings.tooltip, "bagVerdict") == "shift", "the line's mode, With Shift by default")
  frame:Hide()
  redraw()
  GoldForeverDB.settings.prices.bagVerdict = nil
  auction.lists = listsWere
  ContainerFrame1, BankFrame, GameTooltip.GetOwner, GameTooltip.lines, C_Container.GetContainerItemQuestInfo = nil, nil, nil, {}, nil
  for slot = 1, #items do _G["ContainerFrame1Item" .. slot] = nil end
  _G["BankFrameItem1"] = nil
  C_Container.GetContainerNumSlots, C_Container.GetContainerItemInfo, C_Container.GetContainerNumFreeSlots, C_Container.PickupContainerItem, C_Container.UseContainerItem = keep[1], keep[2], keep[3], keep[4], keep[5]
  ns.price.worth, ns.price.vendor, ns.price.disenchant, ns.price.enchanting, ns.price.itemInfo, ns.queueNeeds, ns.price.valued, ns.price.cheapest = keep[6], keep[7], keep[8], keep[9], keep[10], keep[11], keep[12], keep[13]
  clock = started
end
-- /gf bags (gf#331): why bag marks do or don't show, one section a line, every read guarded.
do
  local keep = { C_Container.GetContainerNumSlots, C_Container.GetContainerItemInfo, C_Container.GetContainerNumFreeSlots, ns.price.worth, ns.price.vendor, ns.price.disenchant, ns.price.enchanting, ns.price.itemInfo, ns.queueNeeds, C_AddOns, IsAddOnLoaded, ns.price.valued, ns.price.cheapest }
  local started = clock
  local items = { { itemID = 9001, hyperlink = "[Test Ore]" }, { itemID = 9002 } }
  C_Container.GetContainerNumSlots = function(b) return b == 0 and #items or 0 end
  C_Container.GetContainerItemInfo = function(b, s) return b == 0 and items[s] or nil end
  C_Container.GetContainerNumFreeSlots = function(b) return b == 0 and 1 or 0, 0 end
  ns.price.worth = function() return 120, "auction" end
  ns.price.vendor = function() return 15 end
  ns.price.disenchant = function() end
  ns.price.enchanting = function() return 300 end
  ns.price.itemInfo = function() return 2, 20, 7 end
  ns.price.valued = function() return 12600, "market" end
  ns.price.cheapest = function() return nil end
  ns.queueNeeds = function() return {} end
  local loaded = {}
  C_AddOns, IsAddOnLoaded = nil, function(name) return loaded[name] end
  local frame = CreateFrame("Frame", "ContainerFrame1", UIParent)
  ContainerFrame1, frame.size = frame, #items
  frame.GetID = function() return 0 end
  frame:Hide()
  local function button(slot)
    local b = CreateFrame("Button", nil, frame)
    b.GetID = function() return slot end
    b.CreateTexture = function()
      local t = CreateFrame("Frame")
      t.SetTexture = function() end
      return t
    end
    _G["ContainerFrame1Item" .. slot] = b
    return b
  end
  local buttons = { button(1), button(2) }
  local function bags()
    local said, chat = {}, print
    function print(...) said[#said + 1] = ns.plainText(table.concat({ ... }, " ")) end
    SlashCmdList.GOLDFOREVER("bags")
    print = chat
    assert(not GoldForeverDB.errors["/gf bags"], "/gf bags never errors: " .. tostring(GoldForeverDB.errors["/gf bags"] and GoldForeverDB.errors["/gf bags"].msg))
    return said
  end
  local function has(said, text, why)
    for _, l in ipairs(said) do if l:find(text, 1, true) then return l end end
    assert(false, why .. " (no \"" .. text .. "\" in: " .. table.concat(said, " / ") .. ")")
  end
  local function hasNot(said, text, why)
    for _, l in ipairs(said) do assert(not l:find(text, 1, true), why .. ": " .. l) end
  end
  -- Bags closed: the frames, the hint, and what needs no open bag.
  local said = bags()
  has(said, "ContainerFrame1: hidden", "a closed frame is listed")
  has(said, "open your bags first", "closed bags say so")
  hasNot(said, "sample", "closed bags have no sample")
  has(said, "replacement bag addon: none", "no replacement addon")
  -- Bags open, Blizzard's classic frames.
  frame:Show()
  wait(1)
  ns.BagVerdict.refresh()
  wait(30) -- the block before set the clock back, so the throttle's last draw is still ahead of it
  said = bags()
  hasNot(said, "open your bags first", "open bags have no hint")
  has(said, "ContainerFrame1: shown, named buttons, 2 buttons", "the frame, how its buttons are found and how many")
  has(said, "item buttons: 2", "the buttons found in all")
  local sample = has(said, "sample: bag 0 slot 1", "the first slot with an item")
  assert(sample:find("[Test Ore]", 1, true) and sample:find(string.format(T("Post at %s (you get %s)"), ns.price.coins(15100), ns.price.coins(math.floor(15100 * (1 - ns.price.cut)))), 1, true), "the sample's item and verdict: " .. sample)
  has(said, "marks showing: 2 verdict, 0 coin", "the marks showing")
  has(said, "switches: bag mark on, bag verdict on", "both switches")
  has(said, "last error: bag verdict none, bag mark none", "no errors")
  -- A switch off, and a failure on record.
  GoldForeverDB.settings.prices.bagVerdict = false
  GoldForeverDB.errors["bag verdict"] = { n = 3, msg = "boom", t = GetServerTime() - 120 }
  said = bags()
  has(said, "bag verdict off", "the switch off")
  has(said, "bag verdict failed 3x, 2 min ago: boom", "the last error")
  GoldForeverDB.settings.prices.bagVerdict = nil
  GoldForeverDB.errors["bag verdict"] = nil
  -- A replacement addon, by the retail client's C_AddOns too.
  loaded.Baganator = true
  has(bags(), "replacement bag addon: Baganator", "by the global")
  IsAddOnLoaded, loaded, C_AddOns = nil, {}, { IsAddOnLoaded = function(name) return name == "AdiBags" end }
  has(bags(), "replacement bag addon: AdiBags", "by C_AddOns")
  -- Retail's frames list their own buttons.
  frame.EnumerateValidItems = function() return ipairs({ buttons[2] }) end
  said = bags()
  has(said, "ContainerFrame1: shown, EnumerateValidItems, 1 button", "the frame lists its buttons")
  has(said, "sample: bag 0 slot 2", "the sample comes from that list")
  -- A read that fails costs only its own section.
  frame.EnumerateValidItems = function() error("no items yet") end
  said = bags()
  has(said, "ContainerFrame1: shown, EnumerateValidItems, could not read", "a frame that fails says so")
  has(said, "item buttons: could not read", "the count that fails says so")
  has(said, "switches: bag mark on", "the rest still prints")
  frame.EnumerateValidItems = nil
  C_Container.GetContainerItemInfo = function() error("no info") end
  said = bags()
  has(said, "sample: could not read", "the sample that fails says so")
  has(said, "replacement bag addon:", "the rest still prints")
  C_Container.GetContainerItemInfo = keep[2]
  frame:Hide()
  ns.BagVerdict.refresh()
  wait(30)
  ContainerFrame1 = nil
  for slot = 1, #items do _G["ContainerFrame1Item" .. slot] = nil end
  C_Container.GetContainerNumSlots, C_Container.GetContainerItemInfo, C_Container.GetContainerNumFreeSlots = keep[1], keep[2], keep[3]
  ns.price.worth, ns.price.vendor, ns.price.disenchant, ns.price.enchanting, ns.price.itemInfo, ns.queueNeeds = keep[4], keep[5], keep[6], keep[7], keep[8], keep[9]
  C_AddOns, IsAddOnLoaded, ns.price.valued, ns.price.cheapest = keep[10], keep[11], keep[12], keep[13]
  clock = started
end
do
  local listed, chat = false, print
  function print(...) if table.concat({ ... }, " "):find("/gf bags", 1, true) then listed = true end end
  SlashCmdList.GOLDFOREVER("help all")
  print = chat
  assert(listed, "/gf help all lists /gf bags")
end
-- Tooltip lines (addon#98): each Off, with Shift or Always, the price lines Always and the rest on Shift by
-- default; Shift pressed or let go draws the open tooltip again; Settings → Tooltip sets each with a picker,
-- and Modules no longer lists the tooltip switches.
do
  local modes = GoldForeverDB.settings.tooltip
  GameTooltip.GetOwner = function() return UIParent end -- the bag mark's slot is not the owner here
  local function held()
    GameTooltip.lines = {}
    for _, h in ipairs(itemTooltipHooks) do h(GameTooltip, { id = 2589 }) end
    for _, l in ipairs(GameTooltip.lines) do if l:find("Held ", 1, true) then return l end end
  end
  assert(modes.vendor == "always" and modes.price == "always" and modes.minBuyout == "shift" and modes.scan == nil and modes.held == "shift" and modes.mob == "shift", "the defaults")
  shiftDown = false
  assert(held() == nil, "held counts on Shift, Shift up: no line")
  shiftDown = true
  assert(held(), "Shift held: the line")
  modes.held = "always"
  shiftDown = false
  assert(held(), "Always: the line without Shift")
  modes.held = "off"
  shiftDown = true
  assert(held() == nil, "Off: no line, Shift or not")
  modes.held = "shift"
  -- A mob's lines and the disenchant value wait for Shift too; quest starters show with the mob's lines Off.
  local function lines(hooks, data)
    GameTooltip.lines = {}
    for _, h in ipairs(hooks) do h(GameTooltip, data) end
    return table.concat(GameTooltip.lines, " | ")
  end
  local mob = { guid = "Creature-0-4620-0-12-1922-000F" }
  shiftDown = false
  assert(lines(unitTooltipHooks, mob) == "", "a mob, Shift up: no line")
  assert(not lines(itemTooltipHooks, { id = 251962 }):find(T("Disenchant"), 1, true), "Shift up: no disenchant value")
  shiftDown = true
  if INTERFACE < 110000 then
    assert(lines(itemTooltipHooks, { id = 251962 }):find(T("Disenchant"), 1, true), "Shift held: the disenchant value")
  end
  modes.mob = "off"
  local starter = lines(unitTooltipHooks, mob)
  assert(starter:find("Drops a quest starter", 1, true) and not starter:find("looted", 1, true), "mob lines Off: the starter alone: " .. starter)
  modes.mob = "shift"
  -- Shift pressed and let go over an open tooltip: drawn again each time; another key, or no line on Shift: not.
  local redrawn = 0
  GameTooltip.RefreshData = function() redrawn = redrawn + 1 end
  GameTooltip:Show()
  fire("MODIFIER_STATE_CHANGED", "LSHIFT", 1)
  fire("MODIFIER_STATE_CHANGED", "LSHIFT", 0)
  fire("MODIFIER_STATE_CHANGED", "LALT", 1)
  assert(redrawn == 2, "Shift down and up redraw the tooltip: " .. redrawn)
  local saved = {}
  for k, v in pairs(modes) do saved[k] = v; modes[k] = v == "shift" and "always" or v end
  fire("MODIFIER_STATE_CHANGED", "LSHIFT", 1)
  assert(redrawn == 2, "no line on Shift: no redraw")
  for k, v in pairs(saved) do modes[k] = v end
  GameTooltip.RefreshData = nil
  GameTooltip:Hide()
  -- Settings → Tooltip: a row a line, each picker on its mode; a pick sets it at once. The price block's
  -- five lines come first, in its order (gf#360, gf#367).
  local p = ns.hubWindow().pages.settings
  p.ensure("tooltip")
  assert(#p.tooltip.rows == #ns.TOOLTIP_LINES, "a row for every tooltip line")
  local first = {}
  for i = 1, 5 do first[i] = p.tooltip.rows[i].line.key .. "=" .. p.tooltip.rows[i].picker.selected end
  assert(table.concat(first, " ") == "bagVerdict=shift vendor=always price=always minBuyout=shift disenchant=shift", "the block's lines and modes: " .. table.concat(first, " "))
  local row
  for _, r in ipairs(p.tooltip.rows) do if r.line.key == "held" then row = r end end
  assert(row and row.picker.selected == "shift", "the held counts' picker on With Shift")
  for _, b in ipairs(row.picker.buttons) do if b.key == "always" then b.scripts.OnClick(b) end end
  assert(modes.held == "always" and row.picker.selected == "always", "Always picked: set at once")
  shiftDown = false
  assert(held(), "and the line shows without Shift")
  shiftDown = true
  modes.held = "shift"
  p:Refresh()
  assert(row.picker.selected == "shift", "opened again: the picker shows the setting")
  assert(row:GetParent():GetParent() == p.tooltip.body, "the list scrolls in its body")
  for _, r in ipairs(p.modules.rows) do
    assert(r.mod.name ~= "Prices in tooltips" and r.mod.name ~= "Held counts in tooltips", "no tooltip switch in Modules: " .. r.mod.name)
  end
  GameTooltip.GetOwner = nil
end
-- A loot roll's value (addon#97): on START_LOOT_ROLL each shown roll frame gets one line under the item's
-- name, "AH … · vendor …", by the addon's prices; an unknown price reads "?"; no roll is made;
-- Settings turns it off. Linen Cloth x2 on the first frame, an item never scanned on the second.
do
  local rolls = { [7] = { link = "|Hitem:2589::::::::30|h[Linen Cloth]|h", n = 2 }, [8] = { link = "|Hitem:999999::::::::30|h[Nothing]|h", n = 1 } }
  local rolled = 0
  function GetLootRollItemInfo(id) local r = rolls[id]; if r then return "icon", "Item", r.n, 2, false, true, true end end
  function GetLootRollItemLink(id) return rolls[id] and rolls[id].link end
  function RollOnLoot() rolled = rolled + 1 end
  local made = {}
  for i = 1, 2 do
    local f = CreateFrame("Frame", "GroupLootFrame" .. i)
    f.Name = CreateFrame("Frame", nil, f)
    function f:CreateFontString() local fs = CreateFrame("Frame", nil, self); made[self] = fs; return fs end
    f.rollID = 6 + i
    _G["GroupLootFrame" .. i] = f
  end
  local function line(i) local fs = made[_G["GroupLootFrame" .. i]]; return fs and fs:IsShown() and ns.plainText(fs:GetText()) or nil end
  fire("START_LOOT_ROLL", 7, 60000)
  local auction, vendor = ns.price.market(2589), ns.price.vendor(2589)
  local want = "AH " .. (auction and ns.plainText(ns.Money.auction(auction * 2)) or "?") .. " · vendor " .. (vendor and ns.plainText(ns.Money.auction(vendor * 2)) or "?")
  assert(auction and vendor, "Linen Cloth has both prices in the smoke save")
  assert(line(1) == want, "the roll frame's value line: " .. tostring(line(1)) .. " for " .. want)
  assert(not ns.price.market(999999), "the second item was never scanned")
  assert(line(2) == "AH ? · vendor " .. ns.plainText(ns.Money.auction(ns.price.vendor(999999))), "no auction price: unknown: " .. tostring(line(2)))
  assert(rolled == 0, "the roll stays the player's")
  _G.GroupLootFrame1:Hide()
  _G.GroupLootFrame2.rollID = 7
  fire("START_LOOT_ROLL", 7, 60000)
  assert(line(2) == want, "a frame reused for another roll shows that roll's value")
  _G.GroupLootFrame1:Show()
  local p = ns.hubWindow().pages.settings
  local row
  for _, r in ipairs(p.modules.rows) do if r.mod.name == T("Loot roll value") then row = r end end
  assert(row and row.switch.on == true, "Loot roll value is on by default in Settings")
  row.mod.set(false)
  fire("START_LOOT_ROLL", 7, 60000)
  assert(line(1) == nil and line(2) == nil, "off: no line")
  row.mod.set(true)
  GoldForeverDB.settings.prices.rollValue = nil
  GroupLootFrame1, GroupLootFrame2, GetLootRollItemInfo, GetLootRollItemLink, RollOnLoot = nil, nil, nil, nil, nil
end
-- The best farm (addon#99): off by default in Settings, Modules; on, a check after new prices saves this
-- character's best and, the first time, says nothing.
do
  local p = ns.hubWindow().pages.settings
  local row
  for _, r in ipairs(p.modules.rows) do if r.mod.name == T("Best farm changed") then row = r end end
  assert(row and row.switch.on == false, "Best farm changed is off by default in Settings")
  local said, print0 = 0, print
  print = function(text) if tostring(text):find("best farm") then said = said + 1 end print0(text) end
  ns.emit("pricesReady")
  assert(GoldForeverDB.settings.prices.bestFarmBy == nil, "off: nothing saved")
  row.mod.set(true)
  ns.emit("pricesReady")
  assert(said == 0, "the first check says no best-farm line")
  print = print0
  row.mod.set(false)
  GoldForeverDB.settings.prices.bestFarm, GoldForeverDB.settings.prices.bestFarmBy = nil, nil
end
-- A Horde character on a realm whose only full scan is an Alliance alt's (review C-2): Home and the Scan
-- tab speak of the character's own market's scans. On Forever each side's auction house is its own, so
-- there is none; on retail one auction house serves both sides, so the alt's scan is the market's.
do
  local me = ns.me()
  local scans, lastScan, faction, replicated = GoldForeverDB.scans, ns.lastScan, me.faction, GoldForeverDB.lastReplicate
  me.faction, GoldForeverDB.lastReplicate = "Horde", nil
  GoldForeverDB.scans = { { kind = "full", t = now - 7200, market = ns.market("alliance"), auctions = 7, rows = {} } }
  ns.lastScan = nil
  for fs in pairs(fontStrings) do
    if type(fs.text) == "string" and (fs.text:find("^No scan yet") or fs.text:find("^Last scan") or fs.text == "never" or fs.text:find(" ago$")) then fs.text = nil end
  end
  SlashCmdList.GOLDFOREVER("ui home")
  seen("HOME SCAN, ALLIANCE SCAN ONLY ", shown("No scan yet") or shown("Last scan"), "No scan yet: open the auction house", "Last scan 2h ago: scan again")
  -- Home's crafting camp card (design 014 §7.2 item 7): Honored with the Horde camp, 820 Favor, no Horde prices.
  local currencies, reputation = me.currencies, me.reputation
  me.currencies, me.reputation = { items = "3402*820" }, { factions = "2587:6:11450" }
  local function has(text)
    for fs in pairs(fontStrings) do
      if type(fs.text) == "string" and fs.text:find(text, 1, true) then return true end
    end
    return false
  end
  SlashCmdList.GOLDFOREVER("ui home")
  local camp = tostring(shown("CRAFTING CAMP") ~= nil) .. " " .. tostring(has("11,450 / 21,000 · 9,550 to ")) .. " " .. tostring(has("Cheapest Favor: scan the auction house first."))
  seen("HOME CAMP ", camp, "true true true", "true true true")
  me.currencies, me.reputation = currencies, reputation
  -- The Scan tab drawn as after a /reload, with no scan this session (opening the auction house would
  -- start one, as the session set it to).
  ns.AuctionPanel.panel().scan:Refresh()
  seen("SCAN TAB, ALLIANCE SCAN ONLY ", shown("never") and "never" or "a scan", "never", "a scan")
  GoldForeverDB.scans, ns.lastScan, me.faction, GoldForeverDB.lastReplicate = scans, lastScan, faction, replicated
end
-- Stale prices beside the hub's X (addon#85): the warning's rule (the file over a day old), in the look's
-- warning colour, left of the X and above the page title's top so the two never meet; gone when fresh,
-- and read again as the window opens and every 10 s while it shows.
do
  local keep = GoldForever_Prices
  for _, look in ipairs({ "classic", "arcane", "web" }) do
    SlashCmdList.GOLDFOREVER("look " .. look)
    GoldForever_Prices = { v = 1, at = now - 38 * 3600, markets = {} }
    if ns.hubWindow() then ns.hubWindow():Hide() end
    SlashCmdList.GOLDFOREVER("ui home")
    local w = ns.hubWindow()
    local note = w.staleNote
    assert(note and note:GetText() == "Prices 38 h old", look .. ": the note beside the X: " .. tostring(note and note:GetText()))
    local r, g, b = ns.Theme.rgb(ns.Theme.color.warning)
    local c = colour(note)
    assert(c and c[1] == r and c[2] == g and c[3] == b, look .. ": in the look's warning colour")
    local at, cat = anchor(note, "TOPRIGHT"), anchor(w.close, "TOPRIGHT")
    assert(at and at[2] == w.close and at[3] == "TOPLEFT" and at[4] < 0, look .. ": left of the X")
    local title = anchor(w.pageTitle, "TOPLEFT")
    local bottom = cat[5] + at[5] - ns.Theme.text.xs
    assert(bottom > title[3], look .. ": above the page title's top: " .. bottom .. " vs " .. title[3])
    GoldForever_Prices = { v = 1, at = now - 3600, markets = {} }
    tick(10)
    assert(note:GetText() == "", look .. ": gone once the prices are fresh")
    GoldForever_Prices = { v = 1, at = now - 25 * 3600, markets = {} }
    tick(10)
    assert(note:GetText() == "Prices 25 h old", look .. ": back while it shows")
    w:Hide()
    GoldForever_Prices = { v = 1, at = now - 3600, markets = {} }
    SlashCmdList.GOLDFOREVER("ui home")
    assert(note:GetText() == "", look .. ": read again as the window opens")
  end
  GoldForever_Prices = keep
end
-- Opening the window onto the page it shows refreshes that page once, not once as it shows and again
-- as the page is chosen.
do
  SlashCmdList.GOLDFOREVER("ui home")
  local home = ns.hubWindow().pages.home
  local refresh, n = home.Refresh, 0
  home.Refresh = function(self) n = n + 1 return refresh(self) end
  ns.hubWindow():Hide()
  SlashCmdList.GOLDFOREVER("ui home")
  assert(n == 1, "Home refreshed once as the window opens on it: " .. n)
  -- Onto another page: that page refreshed once, the one it showed not first (review C-18).
  local ledger = ns.hubWindow().pages.ledger
  assert(ledger and ledger.Refresh, "the ledger page was built before")
  local ledgerRefresh, m = ledger.Refresh, 0
  ledger.Refresh = function(self) m = m + 1 return ledgerRefresh(self) end
  n = 0
  ns.hubWindow():Hide()
  SlashCmdList.GOLDFOREVER("ui ledger")
  assert(n == 0, "Home is not refreshed as the window opens on the ledger: " .. n)
  assert(m == 1, "the ledger refreshed once: " .. m)
  ledger.Refresh = ledgerRefresh
  home.Refresh = refresh
end
-- Home's goal line (addon#48): set, the goal and an X, which cancels on a second press within 5
-- seconds; unset, the amount, the days and Set, and nothing more on the line than the gold now.
do
  local settings = GoldForeverDB.settings.window
  local keep = settings.goal
  settings.goal = { gold = 10000000, by = now + 10 * 86400 }
  SlashCmdList.GOLDFOREVER("ui home")
  local goal = ns.hubWindow().pages.home.goal
  local function formShown()
    for _, c in ipairs(goal.form) do if not c:IsShown() then return false end end
    return true
  end
  local function formHidden()
    for _, c in ipairs(goal.form) do if c:IsShown() then return false end end
    return true
  end
  assert(goal.cancel:IsShown() and formHidden(), "a goal set: its X, no field, days or Set")
  assert(ns.UI.layout.plain(goal.text:GetText()):find("^Goal 1,000g: 7g now"), "the goal shows: " .. goal.text:GetText())
  -- The presses' timers held here and run as 6 seconds pass, then the clock put back: the session's own
  -- times stay as they were.
  local after, held = C_Timer.After, {}
  C_Timer.After = function(_, fn) held[#held + 1] = fn end
  goal.cancel.scripts.OnClick(goal.cancel)
  assert(settings.goal, "the first press on the X only asks")
  assert(goal.text:GetText():find(T("press X again to cancel the goal"), 1, true), "and says so: " .. goal.text:GetText())
  clock = clock + 6
  assert(#held == 1, "one timer for the question: " .. #held)
  table.remove(held)()
  assert(not goal.text:GetText():find("press X again", 1, true), "the question goes after 5 seconds")
  goal.cancel.scripts.OnClick(goal.cancel)
  assert(settings.goal, "a press after the wait asks again")
  goal.cancel.scripts.OnClick(goal.cancel)
  assert(settings.goal == nil, "the second press cancels the goal")
  assert(not goal.cancel:IsShown() and formShown(), "no goal: the field, the days and Set, no X")
  assert(not goal.bar:IsShown(), "no goal: no bar")
  assert(not goal.text:GetText():find(T("Goal"), 1, true) and goal.text:GetText():find("across your characters", 1, true), "no goal: the gold now: " .. goal.text:GetText())
  -- Set from there: the goal back, with its X.
  local field, set = goal.form[1], goal.form[3]
  field:SetText("2,000")
  set.scripts.OnClick(set)
  assert(settings.goal and settings.goal.gold == 20000000 and goal.cancel:IsShown() and formHidden(), "Set: the goal and its X")
  C_Timer.After, clock = after, clock - 6
  settings.goal = keep
end
-- A window opened for the first time (a new accent builds one) straight onto This session: the tab's
-- once-a-second refresh and the footer's 10-second memory reading run at once, and stop when it closes.
do
  local open = ns.hubWindow()
  if open then open:Hide() end
  local ones, tens = running(1), running(10)
  SlashCmdList.GOLDFOREVER("accent #123456")
  SlashCmdList.GOLDFOREVER("ui now")
  assert(running(1) == ones + 1, "This session ticks from its first opening: " .. running(1) - ones)
  assert(running(10) == tens + 1, "the memory line reads from the window's first opening")
  ns.hubWindow():Hide()
  assert(running(1) == ones and running(10) == tens, "both stop with the window")
  SlashCmdList.GOLDFOREVER("accent")
end
-- Switching looks back and forth builds nothing new once each look has been drawn: the HUD, the
-- first-run card and the crafting strip are reused per look (frames are never freed).
do
  ns.setHud(true)
  local function cycle()
    for _, look in ipairs({ "web", "classic", "arcane" }) do
      SlashCmdList.GOLDFOREVER("look " .. look)
      SlashCmdList.GOLDFOREVER("welcome")
      ns.FirstRun.card():Hide()
    end
  end
  cycle()
  local before = #frames
  cycle() cycle()
  assert(#frames == before, "switching looks again builds no frames: " .. (#frames - before))
  SlashCmdList.GOLDFOREVER("look web")
end
-- The Session page's This session tab reads the HUD's figures.
do
  local sum = ns.sessionSummary()
  assert(sum and sum.rates and sum.ranked, "the session's figures for the page")
end
-- The Crafting page's recipes: the known Bolt of Linen, quoted.
do
  local quotes = ns.allCraftQuotes()
  assert(#quotes >= 1 and quotes[1].recipe.output == 2996, "the known recipe is on the Crafting page")
end
-- Pages folded into tabs (design 009 decision 2): an old key opens its page on its tab.
SlashCmdList.GOLDFOREVER("ui levelling")
assert(GoldForeverDB.settings.window.page == "session" and GoldForeverDB.settings.window.tabs.session == "levelling", "levelling is Session's tab")
SlashCmdList.GOLDFOREVER("ui inventory")
assert(GoldForeverDB.settings.window.page == "ledger" and GoldForeverDB.settings.window.tabs.ledger == "inventory", "inventory is Ledger's tab")
do
  local sales = ns.Views.sales(ns.Views.rows(GoldForeverDB, "sale"), nil, 0)
  assert(sales.count >= 1 and sales.list[1].item ~= "?", "the sale mail is a row on the Sales tab")
end
SlashCmdList.GOLDFOREVER("look arcane")
SlashCmdList.GOLDFOREVER("accent #d6453b")
SlashCmdList.GOLDFOREVER("ui home")
assert(ns.Theme.skin.decor.rule[1] == "#d6453b", "Arcane draws in the chosen accent")
SlashCmdList.GOLDFOREVER("look web")
SlashCmdList.GOLDFOREVER("accent #2fd1a8")
assert(GoldForeverDB.settings.window.accent == "#2fd1a8", "the accent is kept")
assert(ns.Theme.color.accent == "#2fd1a8", "and goes over the look")
SlashCmdList.GOLDFOREVER("accent")
assert(GoldForeverDB.settings.window.accent == nil, "/gf accent alone goes back to the look's own")
-- Each new accent draws every panel again: past four in a session, one more is saved and waits for a reload.
do
  local before = #frames
  for _, hex in ipairs({ "#111111", "#222222", "#333333" }) do SlashCmdList.GOLDFOREVER("accent " .. hex) end
  assert(GoldForeverDB.settings.window.accent == "#333333", "the fifth colour is saved")
  assert(ns.Theme.color.accent ~= "#333333", "but not drawn until a reload")
  local drawn = #frames
  SlashCmdList.GOLDFOREVER("accent #444444")
  assert(#frames == drawn, "and builds nothing")
  SlashCmdList.GOLDFOREVER("accent")
end
-- A companion file that still carries the site's dings state (the retired "Announce dings" switch) loads
-- the Companion and Settings pages as any other, and nothing reads that state or writes a choice.
do
  local prices = GoldForever_Prices
  pricesAsked["prices.dings"] = nil
  GoldForever_Prices = { v = 1, at = now - 60, markets = {}, dings = { at = now - 30, webhook = true, characters = { [UnitGUID("player")] = true } } }
  SlashCmdList.GOLDFOREVER("ui companion")
  SlashCmdList.GOLDFOREVER("ui settings")
  assert(not pricesAsked["prices.dings"], "the site's dings state is not read")
  assert(GoldForeverDB.dings == nil, "no dings choice in the save")
  GoldForever_Prices = prices
end
SlashCmdList.GOLDFOREVER("ui ledger")
-- The ways in without a slash command: the compartment's click and the key bindings open and close
-- the window and switch the look; /gf minimap hides the button and brings it back, and remembers.
assert(type(GoldForever_OnAddonCompartmentClick) == "function", "the TOC's compartment function exists")
assert(BINDING_HEADER_GOLDFOREVER and BINDING_NAME_GOLDFOREVER_WINDOW and BINDING_NAME_GOLDFOREVER_LOOK and BINDING_NAME_GOLDFOREVER_HUD, "Bindings.xml's names are set")
do
  GoldForever_ToggleHud()
  local first = GoldForeverDB.settings.appraiser.shown
  GoldForever_ToggleHud()
  assert(GoldForeverDB.settings.appraiser.shown == not first, "the HUD binding toggles the HUD")
  if not GoldForeverDB.settings.appraiser.shown then GoldForever_ToggleHud() end
  -- Settings → Modules sets the HUD as switched, whatever the frame shows now.
  ns.setHud(false)
  assert(GoldForeverDB.settings.appraiser.shown == false, "switched off, it is off")
  ns.setHud(true)
  assert(GoldForeverDB.settings.appraiser.shown == true, "switched on, it is on")
  -- Tucked away in combat, the binding turns it off rather than on.
  local lockdown, hide = InCombatLockdown, GoldForeverDB.settings.appraiser.hideInCombat
  GoldForeverDB.settings.appraiser.hideInCombat = true
  -- Tucked away for a fight and back after it, while a session runs.
  assert(ns.Session.get() and ns.test.hud():IsShown(), "the HUD shows, a session running")
  fireNow("PLAYER_REGEN_DISABLED")
  assert(not ns.test.hud():IsShown(), "tucked away in combat")
  fireNow("PLAYER_REGEN_ENABLED")
  assert(ns.test.hud():IsShown(), "back after the fight")
  -- Asked for while the client locks the UI (a reload in combat, no fight start seen): shown after it.
  ns.test.hud():Hide()
  InCombatLockdown = function() return true end
  ns.setHud(true)
  assert(not ns.test.hud():IsShown(), "not shown while the UI is locked")
  InCombatLockdown = lockdown
  fireNow("PLAYER_REGEN_ENABLED")
  assert(ns.test.hud():IsShown(), "shown when the fight ends")
  InCombatLockdown = function() return true end
  fire("PLAYER_REGEN_DISABLED")
  GoldForever_ToggleHud()
  assert(GoldForeverDB.settings.appraiser.shown == false, "the binding in combat turns a tucked HUD off")
  InCombatLockdown, GoldForeverDB.settings.appraiser.hideInCombat = lockdown, hide
  fire("PLAYER_REGEN_ENABLED")
  ns.setHud(true)
end
-- Performance budget: no once-a-second ticker while the HUD is hidden (the auction panel's is closed).
do
  if GoldForeverDB.settings.appraiser.shown then GoldForever_ToggleHud() end
  for _, t in ipairs(liveTickers) do if t.every == 1 and not t.cancelled then t.fn() end end
  assert(running(1) == 0, "no ticker once the HUD is hidden: " .. running(1))
  GoldForever_ToggleHud()
  assert(running(1) == 1, "one while it shows")
end
-- Every binding Bindings.xml names calls a function the addon defines.
for call in io.open(dir .. "/Bindings.xml"):read("*a"):gmatch("([%w_]+)%(%)") do
  assert(type(_G[call]) == "function", "Bindings.xml calls " .. call)
end
GoldForever_SwitchLook()
assert(GoldForeverDB.settings.window.look == "classic", "the look binding switches the look")
GoldForever_OnAddonCompartmentClick("GoldForever", "RightButton")
assert(GoldForeverDB.settings.window.look == "arcane", "a right-click in the compartment steps on to the next look")
GoldForever_SwitchLook()
assert(GoldForeverDB.settings.window.look == "web", "and round again to the first")
GoldForever_ToggleWindow()
GoldForever_OnAddonCompartmentClick("GoldForever", "LeftButton")
GoldForever_OnAddonCompartmentEnter("GoldForever", UIParent)
GoldForever_OnAddonCompartmentLeave()
SlashCmdList.GOLDFOREVER("minimap")
assert(GoldForeverDB.settings.minimap.hidden == true, "/gf minimap hides the button")
SlashCmdList.GOLDFOREVER("minimap")
assert(GoldForeverDB.settings.minimap.hidden == false, "and brings it back")
seen("UI WINDOW ", tostring(GoldForeverDB.settings.window and GoldForeverDB.settings.window.page), "ledger")
do
  local V, db = ns.Views, GoldForeverDB
  local rows, best = V.characters(db.characters, GetServerTime(), UnitGUID("player"))
  seen("UI CHARACTERS ", #rows .. " best " .. tostring(best and best.name), "1 best nil")
  local led = V.ledger(V.rows(db, "money"), V.rows(db, "flight"), nil, 0)
  local cats = {}
  for _, c in ipairs(led.categories) do cats[#cats + 1] = c.key .. "=" .. c.net end
  seen("UI LEDGER ", table.concat(cats, " ") .. " net " .. led.net, "loot=295 quest=75 vendor=37 net 407")
  local lv = V.levelling(V.rows(db, "level"), V.rows(db, "xp"), ns.me().ref)
  seen("UI LEVELLING levels ", #lv.levels .. " xp " .. lv.xp .. " perHour " .. tostring(lv.perHour), "2 xp 45130 perHour nil")
end

-- A retail save is lean: no tooltip text, achievement catalogue or map art; Forever keeps them all.
do
  local function count(t) local n = 0 for _ in pairs(t or {}) do n = n + 1 end return n end
  local c = GoldForeverDB.catalogue
  if FLAVOUR == "retail" then
    -- (the run seeds a few tooltips itself; Linen is one the addon catalogued)
    assert(c.items[2589] and c.tooltips[2589] == nil and count(c.achievements) == 0, "retail keeps a lean save")
    assert(count(c.items) > 0, "but the items the hub names")
  else
    assert(c.tooltips[2589] and count(c.achievements) > 0, "Forever keeps its tooltips and achievements")
  end
end
-- Statistics go entry by entry on the frame budget (a retail category can be more than a frame may
-- spend on: "script ran too long"); logout, with no next frame, refreshes only the values already read.
do
  local lists = { GetStatisticsCategoryList, GetCategoryNumAchievements, debugprofilestop }
  GetStatisticsCategoryList = function() return { 130, 131, 132 } end
  GetCategoryNumAchievements = function() return 20 end
  -- A clock 10 ms on at every look: the budget runs out at its first check, after 25 entries.
  local ms = 0
  debugprofilestop = function() ms = ms + 10 return ms end
  local reads, stat = 0, GetStatistic
  GetStatistic = function(id) reads = reads + 1 return stat(id) end
  ns.me().statistics = nil
  wait(61)
  fireNow("CRITERIA_UPDATE")
  assert(ns.me().statistics == nil and reads == 25, "the first frame's share read, the rest on later frames: " .. reads)
  wait(1)
  assert(ns.me().statistics and ns.me().statistics[13201] == "--" and reads == 60, "all three categories read: " .. reads)
  reads = 0
  fire("PLAYER_LOGOUT")
  assert(reads > 0, "logout refreshes the values read")
  GetStatisticsCategoryList, GetCategoryNumAchievements, debugprofilestop, GetStatistic = lists[1], lists[2], lists[3], stat
end

-- A scan read only in part (the auction house closed mid-read) is no market: stored without rows.
assert(ns.Market.partial(1000, 500, false) and ns.Market.partial(1000, 1000, true), "half read, or cut short: partial")
assert(not ns.Market.partial(1000, 950, false) and not ns.Market.partial(0, 0, false), "nearly all read: full; none announced: not partial")
-- A call the client stops for running too long never returns, and the next call in a later frame records
-- it (Core.lua). The stand-in cannot stop a call; this checks only that calls which return or error are
-- never recorded as stopped.
do
  pcall(ns.safely, "erring", function() error("caught") end)
  ns.safely("returning", function() end)
  wait(1)
  ns.safely("next frame", function() end)
  assert(not GoldForeverDB.stopped, "nothing recorded as stopped")
  assert(GoldForeverDB.errors.erring and GoldForeverDB.errors.erring.n == 1, "the caught error is recorded")
  local stack = GoldForeverDB.errors.erring.stack
  assert(type(stack) == "string" and stack:find("smoke") and #stack <= 800, "with a trimmed stack that names where it came from: " .. tostring(stack))
  ns.safely("erring with arguments", function(a, b, c) assert(a == 1 and b == nil and c == 3) error("caught") end, 1, nil, 3)
  assert(GoldForeverDB.errors["erring with arguments"].msg:find("caught"), "the arguments, a nil among them, reach the call")
  GoldForeverDB.errors["erring with arguments"] = nil
  GoldForeverDB.errors.erring = nil
end
assert(tablesMade > 0, "the session made tables")
-- What the run recorded before the reload clears it: nothing failed, nothing was stopped.
local function recorded()
  local out = {}
  for name, e in pairs(GoldForeverDB.errors or {}) do out[#out + 1] = name .. ": " .. tostring(e.msg) end
  for name, e in pairs(GoldForeverDB.stopped or {}) do out[#out + 1] = name .. ": stopped " .. tostring(e.n) .. "x" end
  table.sort(out)
  return out
end
-- The auction panel hidden by the button on Blizzard's window: still hidden after the /reload below.
do
  AuctionHouseFrame = widget()
  fire("AUCTION_HOUSE_SHOW")
  local toggle = ns.AuctionPanel.toggle()
  toggle.scripts.OnClick(toggle)
  assert(not ns.AuctionPanel.panel():IsShown() and GoldForeverDB.settings.auction.hidden == true, "hidden by the button before the reload")
  fire("AUCTION_HOUSE_CLOSED")
  AuctionHouseFrame = nil
end
assert(#recorded() == 0, "errors before the reload:\n" .. table.concat(recorded(), "\n"))
-- A /reload: the file is written, the addon loads again from scratch with the same saved table.
local before = ns.test.sessionText()
fire("PLAYER_LOGOUT")
-- The save was written by an older version, with an error it recorded: the new version starts with none.
local thisVersion = GoldForeverDB.addon
GoldForeverDB.addon = "0.15.0"
GoldForeverDB.errors.old = { n = 3, msg = "fixed since", t = now - 86400 }
-- Days older than the 14 kept but not yet exported stay, up to 30 days; an older one goes.
local exportedBefore = GoldForeverDB.exportedAt
GoldForeverDB.exportedAt = now - 26 * 86400
for _, day in ipairs({ "2026-09-01", "2026-09-24", "2026-10-01" }) do GoldForeverDB.events[day] = { sys = {} } end
for k in pairs(frames) do frames[k] = nil end
local ns2 = {}
for _, f in ipairs(tocFiles()) do
  assert(loadfile(dir .. "/" .. f))("GoldForever", ns2)
end
tablesHaveHeights(ns2)
clock = clock + 5; now = now + 5
fire("ADDON_LOADED", "GoldForever") fire("PLAYER_LOGIN") fire("PLAYER_ENTERING_WORLD", false, true)
assert(GoldForeverDB.errors.old == nil and GoldForeverDB.addon == thisVersion, "an older version's errors are cleared")
assert(GoldForeverDB.events["2026-09-24"] and GoldForeverDB.events["2026-10-01"] and not GoldForeverDB.events["2026-09-01"],
  "days not yet exported are kept, within 30 days")
GoldForeverDB.events["2026-09-24"], GoldForeverDB.events["2026-10-01"] = nil, nil
GoldForeverDB.exportedAt = exportedBefore
local after = ns2.test.sessionText and ns2.test.sessionText() or ""
seen("AFTER RELOAD\n", tostring(after), "Farming 6:08\nCoin: 1s 45c\nItems: 13c\n|cffffffffTotal: 1s 58c|r\n|cffffd100Per hour: 15s 43c|r\nXP: 44750 · 436941/h · level 31 in 7m (~213 kills)\nBags: 8 free\n|cffaaaaaa1x Item, 765: 13c|r")
do
  -- The session's searches are saved as targeted scans too (addon#101), kept a day as other scans than full.
  local kinds, searched = {}, {}
  for _, sc in ipairs(GoldForeverDB.scans) do
    if sc.kind == "targeted" then
      searched[#searched + 1] = table.concat(sc.rows, ";")
    else
      kinds[#kinds + 1] = sc.kind .. "@" .. tostring(sc.t)
    end
  end
  seen("SCANS KEPT ", table.concat(kinds, " "), "full@1792300900 full@1792390900 full@1792517415 full@1792520100 full@1792520200", "full@1792517415 full@1792520200")
  -- Without the player's own: 5 Linen Cloth at 30s, the gloves at 100g and 200g, the alt's at 50g.
  table.sort(searched)
  local SEARCHED = "1234,4250,20,1,;2589,4250,20,1, | 2589,4000,10,1,;2592,6000,8,1, | 2589,4250,20,1, | 2589,4250,20,1, | 2589,4250,20,1, | 2589,4250,20,1,;2592,4250,20,1, | 4321,2100000,1,1,;4321,2150000,1,1,;4321,2200000,1,1,;4321,900000,1,1,;4321,910000,1,1,;4321,920000,1,1, | 4321,2100000,1,1,;4321,2150000,1,1,;4321,2200000,1,1,;4321,900000,1,1,;4321,910000,1,1,;4321,920000,1,1, | 4321,600000,1,1,;4321,700000,1,1,"
  seen("SEARCHES SAVED ", table.concat(searched, " | "), SEARCHED, SEARCHED)
end
seen("SAME TOTALS ", tostring((before:match("Total: [^|]*")) == (after:match("Total: [^|]*"))), "true")
assert(before:match("Total: [^|]*") and before:match("Total: [^|]*") == after:match("Total: [^|]*"), "the session survives a /reload")
-- The auction panel hidden before the reload stays hidden at the auction house; the button brings it back.
do
  AuctionHouseFrame = widget()
  fire("AUCTION_HOUSE_SHOW")
  local AP = ns2.AuctionPanel
  assert(AP and not (AP.panel() and AP.panel():IsShown()), "hidden after the reload")
  local toggle = AP.toggle()
  assert(ns2.upper(toggle.label:GetText()) == ns2.upper(ns2.L["Show Gold Forever"]), "the button offers to show it: " .. tostring(toggle.label:GetText()))
  toggle.scripts.OnClick(toggle)
  assert(AP.panel():IsShown() and GoldForeverDB.settings.auction.hidden == false, "shown again by the button")
  fire("AUCTION_HOUSE_CLOSED")
  AuctionHouseFrame = nil
end
-- An old prices file: one line at login, not again the same day.
do
  local prices, warned = GoldForever_Prices, 0
  GoldForever_Prices = { v = 1, at = now - 3 * 86400, markets = {} }
  local chat = print
  print = function(...) if table.concat({ ... }, " "):find("is the companion app running", 1, true) then warned = warned + 1 end chat(...) end
  fire("PLAYER_ENTERING_WORLD", true, false)
  fire("PLAYER_ENTERING_WORLD", true, false)
  print = chat
  assert(warned == 1, "one warning for an old file: " .. warned)
  GoldForever_Prices = prices
end
-- /gf export: the first holds everything, the next only what is new; both build without error, over
-- frames, into one raw DEFLATE stream that inflates to the text of what it holds.
local function exported(arg)
  SlashCmdList.GOLDFOREVER(arg and ("export " .. arg) or "export")
  wait(1)
  local f = ns2.exportFrame()
  assert(f and f:IsShown() and f.pending, "the export shows")
  local packed = ns2.Encode.unbase64(f.text:sub(#ns2.Export.PREFIX + 1))
  assert(LibStub("LibDeflate"):DecompressDeflate(packed) == ns2.Export.serialize(f.pending.picked), "the export inflates to the text of what it holds")
  return f
end
-- What it holds counts as sent only once copied (review B-26): closed with Escape, the next holds it all again.
local function copy(f)
  local ctrl = IsControlKeyDown
  IsControlKeyDown = function() return true end
  f.box.scripts.OnKeyUp(f.box, "C")
  IsControlKeyDown = ctrl
end
do
  local f = exported()
  assert(GoldForeverDB.exportedAt == nil and GoldForeverDB.exportSent == nil, "nothing counts as sent before the copy")
  f:Hide()
  -- Closed, the string and what it held are let go, copied or not (review B-26).
  assert(f.pending == nil and f.text == nil and f.box:GetText() == "", "closed without copying: the export is let go")
  f = exported()
  assert(f.pending.picked.export.since == nil, "closed without copying: the next export holds everything again")
  copy(f)
  assert(f.pending == nil, "copied: sent")
  assert(f.text and f.box:GetText() == f.text, "copied, the string stays while it shows")
  f:Hide()
  assert(f.text == nil and f.box:GetText() == "", "copied and closed: the export is let go")
end
-- A dropdown's options changed: the value shown again, in its new label (review C-27); past twelve
-- options the menu scrolls with the wheel.
do
  local d = ns2.UI.Dropdown(UIParent, { { value = 1, label = "One" } }, 1)
  d:SetOptions({ { value = 1, label = "Uno" } })
  assert(d.text:GetText() == "Uno", "the new label of the value chosen: " .. tostring(d.text:GetText()))
  local many = {}
  for i = 1, 20 do many[i] = { value = i, label = "Item " .. i } end
  d:SetOptions(many, 20)
  assert(d.value == 20 and d.text:GetText() == "Item 20", "or the value given")
  assert(d.menu.rows[12].shown and not d.menu.rows[13].shown, "twelve rows at a time")
  d.menu.scripts.OnMouseWheel(d.menu, -3)
  assert(not d.menu.rows[3].shown and d.menu.rows[4].shown and d.menu.rows[15].shown and not d.menu.rows[16].shown, "the wheel scrolls")
  d.menu.scripts.OnMouseWheel(d.menu, -30)
  assert(d.menu.rows[20].shown and d.menu.rows[9].shown, "to the last row, no further")
end
local firstAt = GoldForeverDB.exportedAt
seen("EXPORT AT ", tostring(firstAt) .. " sent items " .. tostring(GoldForeverDB.exportSent and GoldForeverDB.exportSent.items ~= nil), "1792517540 sent items true")
now = now + 60
local again = exported()
assert(again.pending.picked.export.since == firstAt, "the next export holds what is new since the last: " .. tostring(again.pending.picked.export.since))
copy(again)
seen("EXPORT AGAIN after ", tostring(GoldForeverDB.exportedAt and firstAt and GoldForeverDB.exportedAt - firstAt) .. " s", "60 s")
local all = exported("all")
assert(all.pending.picked.export.since == nil, "/gf export all holds everything again: " .. tostring(all.pending.picked.export.since))
all:Hide()
SlashCmdList.GOLDFOREVER("")
-- Mail to your character on another WoW account: Data.lua, as the companion writes it, runs as the UI
-- loads, so a character it lists after that is your own only after a /reload.
do
  local function companionFile(...)
    local rows = {}
    for _, name in ipairs({ ... }) do rows[#rows + 1] = '    { realm = "Classic Beta PvE 2", name = "' .. name .. '" },\n' end
    return "-- Written by the Gold Forever companion and replaced on every refresh: do not edit.\n"
      .. "GoldForever_Prices = {\n  v = 1,\n  at = " .. now .. ",\n  characters = {\n" .. table.concat(rows) .. "  },\n"
      .. '  markets = {\n    ["forever-Classic Beta PvE 2-Alliance"] = {\n      [2589] = { 100, 90, 3, ' .. now .. ', 95 },\n    },\n  },\n}\n'
  end
  local function send(to)
    sendMoney = 1000
    SendMail(to, "", "")
    fire("MAIL_SEND_SUCCESS")
    sendMoney = 0
    money = money - 1030; fire("PLAYER_MONEY")
  end
  local keep, day = GoldForever_Prices, GoldForeverDB.events[ns.Encode.day(now)]
  fire("MAIL_SHOW")
  assert(loadstring(companionFile("Testchar", "Otheracct")))()
  local onDisk = companionFile("Testchar", "Otheracct", "Z\\195\\169ri")
  send("Z\195\169ri")
  seen("MAIL BEFORE RELOAD ", tostring(day.mail and day.mail[1]) .. " | " .. day.money[1]:match("[^;]*$"), "nil | " .. now .. ",1,-1030,mail")
  assert(loadstring(onDisk))()
  send("Z\195\169ri")
  send("otheracct-ClassicBetaPvE2")
  seen("MAIL AFTER RELOAD ", tostring(day.mail and day.mail[1]),
    now .. ",1,Z\195\169ri-Classic Beta PvE 2,,1000,;" .. now .. ",1,Otheracct-Classic Beta PvE 2,,1000,")
  seen("MAIL TRANSFERS ", day.money[1]:match("[^;]*;[^;]*;[^;]*;[^;]*$"),
    now .. ",1,-1000,mail+transfer;" .. now .. ",1,-30,mail;" .. now .. ",1,-1000,mail+transfer;" .. now .. ",1,-30,mail")
  -- A sale's gold taken from the mailbox: its row says it was a sale, and names no one.
  local header, invoice = GetInboxHeaderInfo, GetInboxInvoiceInfo
  function GetInboxHeaderInfo() return nil, nil, "Alliance Auction House", "Auction successful: Wool Cloth", 1925, 0, 29.5, 0, false, false, false, false, false end
  function GetInboxInvoiceInfo() return "seller", "Wool Cloth", "SomeBuyer", 0, 1900, 120, 95, 0, 0, 20, false end
  TakeInboxMoney(1)
  money = money + 1925; fire("PLAYER_MONEY")
  seen("MAIL SALE ", day.money[1]:match("[^;]*$"), now .. ",1,1925,mail+sale")
  GetInboxHeaderInfo, GetInboxInvoiceInfo = header, invoice
  fire("MAIL_CLOSED")
  GoldForever_Prices = keep
end
money = 0; xpmax = 0; C_Container.GetContainerNumSlots = function() return 0 end
fire("PLAYER_LEAVING_WORLD")
fire("PLAYER_LOGOUT")
local function dump(v, indent)
  indent = indent or ""
  if type(v) ~= "table" then return type(v) == "string" and string.format("%q", v) or tostring(v) end
  local keys = {} for k in pairs(v) do keys[#keys+1] = k end
  table.sort(keys, function(a, b) return tostring(a) < tostring(b) end)
  local out = {}
  for _, k in ipairs(keys) do out[#out+1] = indent .. "  [" .. (type(k) == "string" and string.format("%q", k) or k) .. "] = " .. dump(v[k], indent .. "  ") end
  return "{\n" .. table.concat(out, ",\n") .. "\n" .. indent .. "}"
end
print("GoldForeverDB = " .. dump(GoldForeverDB))
-- Performance budget (design 009): a 30,000-auction scan read 500 a frame stays under ~2 ms a frame.
-- Measured with the JIT off, closer to the game's own Lua; printed always.
do
  local N = 30000
  C_AuctionHouse.GetNumReplicateItems = function() return N end
  C_AuctionHouse.GetReplicateItemInfo = function(i)
    local id = 2000 + i % 3000
    return "x", 0, 1 + i % 20, 1, true, 1, 0, 1, 1, 100 + (i % 97) * 37, 0, false, nil, nil, nil, 0, id, true
  end
  C_AuctionHouse.GetReplicateItemLink = function(i) return "|Hitem:" .. (2000 + i % 3000) .. "::::::::30|h[x]|h" end
  C_AuctionHouse.GetReplicateItemTimeLeft = function(i) return 1 + i % 4 end
  if jit then jit.off() end
  -- The chat, for the deals line.
  local chat = print
  print = function(...) local line = table.concat({ ... }, " ") if line:find("at or under your price", 1, true) then dealsLine = line end chat(...) end
  GoldForeverDB.settings.auction.lists = { { name = "Mats", entries = { { itemId = 2589, maxUnit = 4500 } } } }
  -- At an auctioneer of the character's side, so the scan is its market and its prices are rebuilt.
  local factionOf = UnitFactionGroup
  UnitFactionGroup = function(u) if u == "npc" then return SIDE end return factionOf(u) end
  GoldForeverDB.lastReplicate = 0
  now = 1792600000 -- after every scan in the file, so this one is the newest
  fire("AUCTION_HOUSE_SHOW")
  wait(2)
  local frames, worst, total = 0, 0, 0
  local before = #timers
  local slowest = {}
  local function step()
    local start = os.clock()
    table.sort(timers, function(a, b) if a.at ~= b.at then return a.at < b.at end return a.n < b.n end)
    while #timers > 0 and timers[1].at <= clock + 0.001 do
      local t = table.remove(timers, 1)
      local t0 = os.clock()
      t.fn()
      local one = (os.clock() - t0) * 1000
      if one > (slowest.ms or 0) then local info = debug.getinfo(t.fn, "S"); slowest = { ms = one, where = info.short_src .. ":" .. info.linedefined } end
    end
    return (os.clock() - start) * 1000
  end
  fireNow("REPLICATE_ITEM_LIST_UPDATE")
  clock = clock + 1
  while #timers > 0 and frames < 200 do
    local ms = step()
    frames = frames + 1
    total = total + ms
    if ms > worst then worst = ms end
    clock = clock + 0.001
  end
  -- The first price asked after the scan rebuilds the prices from it (Pricing.lua), over frames too.
  -- (The addon was reloaded above: ns2 is the one running now.)
  local rframes, rworst = 0, 0
  ns2.price.market(2001)
  while #timers > 0 and rframes < 400 do
    local ms = step()
    rframes = rframes + 1
    if ms > rworst then rworst = ms end
    clock = clock + 0.001
  end
  print(string.format("PRICE REBUILD after a %d-auction scan: %d frames, worst %.2f ms", N, rframes, rworst))
  -- A rebuild that fails part-way leaves no build marked as running: the next price asked starts again.
  do
    local itemId = ns2.Encode.itemId
    ns2.Encode.itemId = function() error("a bad row") end
    ns2.scanVersion = ns2.scanVersion + 1
    assert(not pcall(ns2.price.market, 2001), "the rebuild failed")
    ns2.Encode.itemId = itemId
    local waiting = #timers
    ns2.price.market(2001)
    assert(#timers > waiting, "a new rebuild started after the failed one")
    local n = 0
    while #timers > 0 and n < 400 do step() n = n + 1 clock = clock + 0.001 end
  end
  -- The deals line once the prices were in: the list's Linen (up to 45s) is listed cheaper in this scan.
  assert(dealsLine, "the deals line after the scan")
  seen("DEALS ", dealsLine, "|cffe0ac45Gold Forever|r: 1 item on your lists is at or under your price: Linen Cloth. Open the Buy tab.")
  assert(ns2.price.market(2001) and ns2.price.cheapest(2001), "the big scan's prices arrive")
  assert(rworst < 20, string.format("a frame of the price rebuild took %.2f ms", rworst))
  UnitFactionGroup = factionOf
  print = chat
  if jit then jit.on() end
  print(string.format("SCAN BUDGET %d auctions in %d frames: worst %.2f ms, mean %.2f ms a frame; slowest step %.2f ms at %s", N, frames, worst, total / frames, slowest.ms or 0, tostring(slowest.where)))
  -- A frame averages under the budget; the worst may hold a garbage-collection step, so it fails only
  -- far above it (saving the scan in one frame took ~100 ms here before it was spread).
  assert(total / frames < 2, string.format("scan frames average %.2f ms (budget ~2 ms)", total / frames))
  assert(worst < 20, string.format("a frame of the scan took %.2f ms", worst))
  fire("AUCTION_HOUSE_CLOSED")
end
-- A scan whose listings stop coming part-way (what the client does once the auction house is closed
-- mid-read) is stored without rows as partial, and the full scan before it stays the market.
do
  local scans = GoldForeverDB.scans
  local before = #scans
  local info = C_AuctionHouse.GetReplicateItemInfo
  -- As the client does once the auction house is closed: the item still, but no price or count.
  C_AuctionHouse.GetReplicateItemInfo = function(i)
    if i >= 10000 then
      return "x", 0, 0, 1, true, 1, 0, 1, 1, 0, 0, false, nil, nil, nil, 0, 2000 + i % 3000, true
    end
    return info(i)
  end
  dealsLine = nil
  GoldForeverDB.lastReplicate = 0
  now = now + 3600
  fire("AUCTION_HOUSE_SHOW")
  wait(2)
  fire("REPLICATE_ITEM_LIST_UPDATE")
  wait(5)
  local rec = scans[#scans]
  assert(#scans == before + 1 and rec.kind == "throttled" and rec.partial == true, "a scan read in part is stored as partial: " .. tostring(rec.kind) .. " " .. tostring(rec.partial))
  local rows = 0
  for _, c in ipairs(rec.rows or {}) do rows = rows + #c end
  assert(rows == 0, "with no rows")
  wait(5)
  assert(dealsLine == nil, "no deals line after a partial scan: " .. tostring(dealsLine))
  fire("AUCTION_HOUSE_CLOSED")
  C_AuctionHouse.GetReplicateItemInfo = info
end
-- On WoW: Forever an auction may have a bid and no buyout. A scan where a fifth of the listings are such is
-- read whole: it is stored full, its prices from the listings with a buyout.
do
  local scans = GoldForeverDB.scans
  local before = #scans
  local info = C_AuctionHouse.GetReplicateItemInfo
  C_AuctionHouse.GetReplicateItemInfo = function(i)
    if i % 5 == 0 then
      return "x", 0, 1 + i % 20, 1, true, 1, 0, 50, 1, 0, 0, false, nil, nil, nil, 0, 2000 + i % 3000, true
    end
    return info(i)
  end
  GoldForeverDB.lastReplicate = 0
  now = now + 3600
  fire("AUCTION_HOUSE_SHOW")
  wait(2)
  fire("REPLICATE_ITEM_LIST_UPDATE")
  wait(5)
  local rec = scans[#scans]
  assert(#scans == before + 1 and rec.kind == "full" and not rec.partial, "a scan with bid-only listings is full: " .. tostring(rec.kind) .. " " .. tostring(rec.partial))
  local rows = 0
  for _, c in ipairs(rec.rows or {}) do for row in c:gmatch("[^;]+") do rows = rows + 1; assert(not row:find("^[^,]*,0,"), "no price of 0: " .. row) end end
  assert(rows > 0 and ns2.lastScan.kind == "full", "with its prices")
  fire("AUCTION_HOUSE_CLOSED")
  C_AuctionHouse.GetReplicateItemInfo = info
end
-- Sessions by hand (issue 45): with "Start and stop sessions by themselves" off, loot starts nothing (it is
-- still recorded), the HUD offers Start, and Start and Stop are recorded as system events. A session that
-- ended under 10 minutes from its first loot to its last is not shown as finished.
do
  local Session = ns2.Session
  local function sysKinds()
    local out = {}
    for _, chunk in ipairs((GoldForeverDB.events[ns2.Encode.day(GetServerTime())] or {}).sys or {}) do
      for row in chunk:gmatch("[^;]+") do out[#out + 1] = row:match("([^,]+)$") end
    end
    return table.concat(out, " ")
  end
  local function stops()
    return select(2, sysKinds():gsub("session_stop", ""))
  end
  local function loot(copper)
    slots = { { kind = 2, sources = { "Creature-0-4620-0-12-1922-000K", copper } } }
    fire("LOOT_READY") money = money + copper; fire("PLAYER_MONEY") fire("LOOT_SLOT_CLEARED", 1) fire("LOOT_CLOSED")
  end
  local function lootRows()
    local n = 0
    for _, chunk in ipairs((GoldForeverDB.events[ns2.Encode.day(GetServerTime())] or {}).loot or {}) do
      for _ in chunk:gmatch("[^;]+") do n = n + 1 end
    end
    return n
  end
  assert(Session.automatic() == true, "sessions start and stop by themselves for a new player")
  ns2.setHud(true)
  Session.setAutomatic(false)
  assert(GoldForeverDB.settings.appraiser.autoSession == false, "the toggle is saved")
  SlashCmdList.GOLDFOREVER("reset")
  local rows = lootRows()
  loot(30)
  assert(lootRows() == rows + 1, "loot outside a session is still recorded")
  assert(Session.get() == nil and ns2.sessionSummary() == nil, "toggle off: loot starts no session")
  xpcur = xpcur + 100; fire("PLAYER_XP_UPDATE")
  assert(Session.get() == nil, "toggle off: kill XP starts no session")
  local hud = ns2.test.hud()
  assert(hud and hud:IsShown() and hud.start:IsShown() and not hud.stop:IsShown(), "the HUD shows Start")
  -- The idle line has the room up to Start for its text; a running session's rates keep their own widths.
  assert(width(hud.gold) == width(hud) - 94 - 12 - 72, "the idle line reaches Start: " .. tostring(width(hud.gold)))
  local kinds = sysKinds()
  kinds = kinds == "" and "" or kinds .. " "
  hud.start:GetScript("OnClick")(hud.start)
  assert(sysKinds() == kinds .. "session_start", "Start records session_start: " .. sysKinds())
  assert(Session.get() and not Session.idle() and hud.stop:IsShown() and not hud.start:IsShown(), "running, the HUD shows Stop")
  assert(width(hud.gold) == 140 and width(hud.xp) == 110 and width(hud.kills) == 92, "running, the rates keep their widths")
  loot(20)
  clock = clock + 16 * 60; now = now + 16 * 60
  assert(not Session.idle(), "toggle off: 15 minutes without loot does not end it")
  loot(20)
  hud.stop:GetScript("OnClick")(hud.stop)
  assert(sysKinds() == kinds .. "session_start session_stop", "Stop records session_stop: " .. sysKinds())
  local sum = ns2.sessionSummary()
  assert(sum and sum.ended and sum.coin == 40, "a session of 16 minutes from first to last loot is shown as ended")
  -- Under 10 minutes from first loot to last: ended, but not shown as a finished session.
  hud.start:GetScript("OnClick")(hud.start)
  loot(10)
  clock = clock + 9 * 60; now = now + 9 * 60
  loot(10)
  hud.stop:GetScript("OnClick")(hud.stop)
  assert(Session.get() == nil and ns2.sessionSummary() == nil, "a session under 10 minutes is not shown as finished")
  assert(ns2.test.sessionText() == T("Press Start on the HUD to start a session."), "nor in /gf session: " .. ns2.test.sessionText())
  -- New session during a running one ends it, recorded.
  hud.start:GetScript("OnClick")(hud.start)
  local before = stops()
  SlashCmdList.GOLDFOREVER("reset")
  assert(stops() == before + 1, "New session during a running session records session_stop")
  -- A logout ends a session started with Start, recorded; the next login has none, and time away never counts.
  hud.start:GetScript("OnClick")(hud.start)
  loot(10)
  before = stops()
  fire("PLAYER_LOGOUT")
  assert(stops() == before + 1 and Session.idle(), "a logout ends a session started with Start, recorded")
  assert(GoldForeverDB.appraiserSession == nil, "and keeps nothing for the next login")
  fire("PLAYER_ENTERING_WORLD", true, false)
  assert(Session.idle(), "the next login has no session running")
  -- A /reload is not a logout: the session survives it, and no stop is recorded.
  hud.start:GetScript("OnClick")(hud.start)
  loot(10)
  before = stops()
  ReloadUI(); fire("PLAYER_LOGOUT")
  assert(stops() == before and GoldForeverDB.appraiserSession and GoldForeverDB.appraiserSession.byHand, "a /reload keeps the session, no stop recorded")
  local kept = GoldForeverDB.appraiserSession
  fire("PLAYER_ENTERING_WORLD", false, true)
  assert(not Session.idle() and ns2.sessionSummary().coin == 10, "the session started with Start runs on after the /reload")
  -- Saved at a /reload and the game gone without a logout (a crash): the next login does not pick it up.
  SlashCmdList.GOLDFOREVER("reset")
  GoldForeverDB.appraiserSession = kept
  fire("PLAYER_ENTERING_WORLD", true, false)
  assert(Session.idle(), "a login restores no session started with Start: time away never counts")
  -- Back on: loot starts a session again, and the Stop under the HUD is recorded too.
  Session.stop()
  Session.setAutomatic(true)
  assert(not hud.start:IsShown() and not hud.stop:IsShown(), "toggle on: no Start or Stop on the line")
  assert(width(hud.gold) == width(hud) - 94 - 12, "toggle on: the idle line reaches the right edge")
  loot(10)
  assert(Session.get() and not Session.idle() and not Session.get().byHand, "toggle on: loot starts a session")
  before = stops()
  Session.stop()
  assert(stops() == before + 1, "Stop with the toggle on records session_stop")
  -- The session recap: a card when a session closes, from a session of real loot.
  -- Played on top of the run and then taken back: the card records nothing, so the golden saves stay as they were.
  local Recap, clockWas, nowWas, moneyWas = ns2.SessionRecap, clock, now, money
  local eventsWas, heldWas = ns2.copy(GoldForeverDB.events), {}
  for guid, c in pairs(GoldForeverDB.characters) do heldWas[guid] = c.money end
  local function card() return Recap.cards.frame end
  local function shown() return card() ~= nil and card():IsShown() end
  local function click(b) b:GetScript("OnClick")(b) end
  local function minutes(m) clock = clock + m * 60; now = now + m * 60 end
  local function played(m) loot(50000); minutes(m); loot(50000) end
  SlashCmdList.GOLDFOREVER("reset")
  assert(not shown() and not Recap.available(), "New session: no card, nothing to reopen")
  played(6)
  assert(not shown(), "no card while the session runs")
  Session.stop()
  assert(shown(), "Stop closes the session: the card")
  assert(card().values[1]:GetText() == "6m", "its time: " .. tostring(card().values[1]:GetText()))
  assert(card().values[2]:GetText():find("10", 1, true), "its gold: " .. tostring(card().values[2]:GetText()))
  assert(Session.get() == nil and hud.recap:IsShown(), "a session too short for the HUD still offers the recap on the line")
  click(card().hit)
  assert(not shown(), "a click closes it")
  click(hud.recap)
  assert(shown(), "the HUD reopens it")
  wait(29)
  assert(shown(), "still open at 29 seconds")
  wait(2)
  assert(not shown(), "gone after 30 seconds")
  -- A timer from an earlier opening does not close a later one.
  click(hud.recap)
  wait(20)
  click(card().hit)
  click(hud.recap)
  wait(15)
  assert(shown(), "the last opening has its own 30 seconds")
  click(card().hit)
  -- The next session ends the reopening.
  loot(10)
  assert(not Recap.available() and not hud.recap:IsShown(), "a new session: nothing to reopen")
  SlashCmdList.GOLDFOREVER("reset")
  -- 15 minutes without loot closes it, with nothing else happening; the HUD need not be up.
  ns2.setHud(false)
  local watchers = running(5) -- the first load of the addon may have a session of its own
  played(11) -- long enough that Session.get still gives it once it has ended
  assert(running(5) == watchers + 1, "the clock watched while a session runs")
  minutes(16)
  tick(5)
  assert(shown(), "gone idle: the card, the HUD hidden")
  assert(running(5) == watchers - 1, "no clock watched with no session running (the first load's went idle in the same tick)")
  ns2.setHud(true)
  click(card().hit)
  -- Combat: the card waits, and an open card gives way.
  played(6)
  fireNow("PLAYER_REGEN_DISABLED")
  Session.stop()
  assert(not shown(), "never in combat")
  fireNow("PLAYER_REGEN_ENABLED")
  assert(shown(), "shown when the fight ends")
  fireNow("PLAYER_REGEN_DISABLED")
  assert(not shown(), "a fight takes an open card away")
  fireNow("PLAYER_REGEN_ENABLED")
  -- Sessions that earn none.
  SlashCmdList.GOLDFOREVER("reset")
  assert(not Recap.available(), "New session: nothing left to reopen")
  played(6)
  fireNow("PLAYER_REGEN_DISABLED")
  Session.stop()
  SlashCmdList.GOLDFOREVER("reset")
  fireNow("PLAYER_REGEN_ENABLED")
  assert(not shown(), "New session in the fight: the waiting card is dropped")
  played(4)
  Session.stop()
  assert(not shown() and not Recap.available(), "under 5 minutes: no card")
  SlashCmdList.GOLDFOREVER("reset")
  Session.start()
  minutes(6)
  Session.stop()
  assert(not shown() and not Recap.available(), "nothing looted: no card")
  SlashCmdList.GOLDFOREVER("reset")
  -- Settings → Modules.
  local row
  for _, r in ipairs(ns.hubWindow().pages.settings.modules.rows) do if r.mod.name == T("Session recap") then row = r end end
  assert(row and row.switch.on == true, "on by default in Settings, Modules")
  row.mod.set(false)
  played(6)
  Session.stop()
  assert(not shown() and not Recap.available(), "switched off: no card")
  row.mod.set(true)
  SlashCmdList.GOLDFOREVER("reset")
  -- Item goals on the HUD (gf#337): list entries flagged a goal on the Shopping lists page, at most three,
  -- show under the HUD's line, counted from the bags and the bank as last seen, the pace from this
  -- session's loot only; reaching one ticks it and says so once; Settings -> Modules hides them.
  do
    local auction, appraiser, Session = GoldForeverDB.settings.auction, GoldForeverDB.settings.appraiser, ns2.Session
    local keep, keepList, count, chat, auto = auction.lists, auction.list, C_Item.GetItemCount, print, Session.automatic()
    -- Played on top of the run and then taken back, so the golden saves stay as they were.
    local eventsWas, catalogueWas, clockWas, nowWas = ns2.copy(GoldForeverDB.events), ns2.copy(GoldForeverDB.catalogue), clock, now
    local pageWas = GoldForeverDB.settings.window.page
    local me = ns2.me()
    local bank = me.bank
    me.bank = { items = "2589*4", t = now }
    local inBags = 10
    C_Item.GetItemCount = function(id) return id == 2589 and inBags or 0 end
    auction.lists = { { id = "goal1", name = "Farm", entries = { { itemId = 2589, upTo = 40 }, { itemId = 2592, upTo = 5 }, { itemId = 2447, upTo = 5 }, { itemId = 6358, upTo = 5 } } } }
    auction.list = 1
    SlashCmdList.GOLDFOREVER("ui lists")
    local L = ns2.listsPage
    local c = L.controls
    for _, id in ipairs({ 2589, 2592, 2447 }) do
      L.addItem(id)
      c.setGoal(true)
    end
    local entries = auction.lists[1].entries
    assert(entries[1].goal and entries[2].goal and entries[3].goal and c.goal.on, "three goals set on the page")
    L.addItem(6358)
    c.setGoal(true)
    assert(not entries[4].goal and L.note:GetText():find("turn one off first", 1, true), "a fourth goal is refused: " .. tostring(L.note:GetText()))
    assert(ns2.Shopping.decode(ns2.Shopping.encode(auction.lists))[1].entries[1].goal == nil, "the goal stays out of the shared string")
    SlashCmdList.GOLDFOREVER("ui")
    -- A session's loot: 6 Linen Cloth in 10 minutes.
    Session.setAutomatic(true)
    SlashCmdList.GOLDFOREVER("reset")
    ns2.setHud(true)
    local function lootLinen(n)
      slots = { { kind = 1, link = "|Hitem:2589::::::::30|h[Linen Cloth]|h", qty = n, sources = { "Creature-0-4620-0-12-99337-000G", n } } }
      fire("LOOT_READY") fire("LOOT_SLOT_CLEARED", 1) fire("LOOT_CLOSED")
    end
    lootLinen(3)
    clock = clock + 600; now = now + 600
    lootLinen(3)
    local hud = ns2.test.hud()
    local rows = hud.goals.rows
    local function line(i) return rows[i]:IsShown() and rows[i].text:GetText() or "" end
    assert(hud:IsShown() and hud.goals:IsShown() and rows[1]:IsShown() and rows[3]:IsShown(), "the goals under the HUD's line")
    assert(line(1):find("^14/40 ") and line(1):find("at this pace", 1, true), "bags and bank, with a pace: " .. line(1))
    assert(line(2):find(T("no pace yet"), 1, true), "nothing looted of it: " .. line(2))
    assert(anchor(hud.details, "TOPLEFT")[2] == hud.goals, "the session opens under the goals")
    -- Bought, mailed or traded: the count rises, the pace stays the loot's.
    inBags = 20
    fire("BAG_UPDATE_DELAYED")
    local sum = ns2.sessionSummary()
    local expected = ns2.Shopping.goalText(ns2.itemName(2589), ns2.Shopping.goalProgress(40, 24, 6, sum.elapsed), ns2.Views.duration)
    assert(Session.get().items[2589] == 6 and line(1) == expected, "the count rises, not the pace: " .. line(1) .. " / " .. expected)
    -- Reached: a tick, and one chat line.
    local said = 0
    print = function(...) if table.concat({ ... }, " "):find("goal reached: 40 " .. ns2.itemName(2589), 1, true) then said = said + 1 end chat(...) end
    inBags = 36
    fire("BAG_UPDATE_DELAYED")
    fire("BAG_UPDATE_DELAYED")
    print = chat
    assert(line(1):find("40/40 ", 1, true) and line(1):find("reached", 1, true), "reached: " .. line(1))
    assert(said == 1, "reached is said once: " .. said)
    -- Settings -> Modules: Item goals, on by default.
    SlashCmdList.GOLDFOREVER("ui settings")
    local p = ns2.hubWindow().pages.settings
    p.ensure("modules")
    local row
    for _, r in ipairs(p.modules.rows) do if r.mod.name == T("Item goals") then row = r end end
    assert(row and row.switch.on == true, "Item goals is on by default in Settings")
    row.mod.set(false)
    fire("BAG_UPDATE_DELAYED")
    assert(not hud.goals:IsShown() and anchor(hud.details, "TOPLEFT")[2] == hud, "switched off: no goals")
    row.mod.set(true)
    fire("BAG_UPDATE_DELAYED")
    assert(hud.goals:IsShown(), "switched on again")
    appraiser.goals = nil -- on by default, so nothing in the save
    SlashCmdList.GOLDFOREVER("ui")
    me.bank, C_Item.GetItemCount = bank, count
    auction.lists, auction.list = keep, keepList
    Session.setAutomatic(auto)
    SlashCmdList.GOLDFOREVER("reset")
    GoldForeverDB.events, GoldForeverDB.catalogue, clock, now = eventsWas, catalogueWas, clockWas, nowWas
    GoldForeverDB.settings.window.page = pageWas
  end
  clock, now, money, GoldForeverDB.events = clockWas, nowWas, moneyWas, eventsWas
  for guid, c in pairs(GoldForeverDB.characters) do c.money = heldWas[guid] end
end
-- Kills close together (addon#50): the client tells each kill's XP as it comes, then raises the XP bar
-- once for both, so one XP update holds two kills. Each kill is its own row, naming its mob (addon#52).
do
  local function xpRows()
    local out = {}
    for _, chunk in ipairs((GoldForeverDB.events[ns2.Encode.day(GetServerTime())] or {}).xp or {}) do
      for row in chunk:gmatch("[^;]+") do
        out[#out + 1] = row:match("^[^,]*,[^,]*,([^,]*,[^,]*,[^,]*)") .. "|" .. row:match("^" .. ("[^,]*,"):rep(10) .. "([^,]*)") -- mob
      end
    end
    return out
  end
  local function newRows(before)
    local all = xpRows()
    return table.concat(all, " ", before + 1, #all)
  end
  local bar, rested = { xpcur, xpmax }, GetXPExhaustion
  xpmax = 49000; fire("PLAYER_XP_UPDATE")
  wait(10)
  fighting = true
  local before = #xpRows()
  fire("CHAT_MSG_COMBAT_XP_GAIN", "Kobold Vermin dies, you gain 120 experience.")
  fire("CHAT_MSG_COMBAT_XP_GAIN", "Kobold Worker dies, you gain 130 experience.")
  xpcur = xpcur + 250; fire("PLAYER_XP_UPDATE")
  wait(5)
  seen("TWO KILLS IN ONE UPDATE ", newRows(before), "120,kill,|Kobold Vermin 130,kill,|Kobold Worker")
  -- With rested XP: each kill's share of the rested XP spent.
  before = #xpRows()
  GetXPExhaustion = function() return 2000 end; fire("UPDATE_EXHAUSTION")
  fire("CHAT_MSG_COMBAT_XP_GAIN", "Kobold Vermin dies, you gain 240 experience. (+120 exp Rested bonus)")
  fire("CHAT_MSG_COMBAT_XP_GAIN", "Kobold Vermin dies, you gain 240 experience. (+120 exp Rested bonus)")
  GetXPExhaustion = function() return 1760 end
  xpcur = xpcur + 480; fire("PLAYER_XP_UPDATE")
  wait(5)
  seen("TWO RESTED KILLS IN ONE UPDATE ", newRows(before), "240,kill,120|Kobold Vermin 240,kill,120|Kobold Vermin")
  -- A kill alone: one row, as before.
  before = #xpRows()
  fire("CHAT_MSG_COMBAT_XP_GAIN", "Kobold Vermin dies, you gain 120 experience.")
  xpcur = xpcur + 120; fire("PLAYER_XP_UPDATE")
  wait(5)
  seen("ONE KILL ", newRows(before), "120,kill,|Kobold Vermin")
  -- A kill alone whose XP is not the gain: the gain is not its alone, so no mob.
  before = #xpRows()
  fire("CHAT_MSG_COMBAT_XP_GAIN", "Kobold Vermin dies, you gain 120 experience.")
  xpcur = xpcur + 170; fire("PLAYER_XP_UPDATE")
  wait(5)
  seen("ONE KILL NOT FITTING THE GAIN ", newRows(before), "170,kill,|")
  -- XP told that does not fit the gain: one row for the gain, as before.
  before = #xpRows()
  fire("CHAT_MSG_COMBAT_XP_GAIN", "Kobold Vermin dies, you gain 120 experience.")
  fire("CHAT_MSG_COMBAT_XP_GAIN", "Kobold Worker dies, you gain 130 experience.")
  xpcur = xpcur + 200; fire("PLAYER_XP_UPDATE")
  wait(5)
  seen("KILLS NOT FITTING THE GAIN ", newRows(before), "200,kill,|")
  -- The levelling pace under the HUD line (gf#379): every gain above fed it; hidden at the cap, Off and,
  -- With Shift, without Shift.
  local appraiser = GoldForeverDB.settings.appraiser
  local function paceLine()
    ns2.setHud(true)
    local hud = ns2.test.hud()
    return hud.pace:IsShown() and hud.pace.text:GetText() or nil
  end
  local line = paceLine()
  -- A rate, and so a time to the next level: not "-" for either.
  assert(line and line:find(T(" XP/h"), 1, true) and not line:find(string.format(T("Level %d in %s"), UnitLevel("player") + 1, "-"), 1, true),
    "the pace line shows the time to the next level: " .. tostring(line))
  print("PACE LINE " .. line)
  local maxLevel, atMax = GetMaxPlayerLevel, IsPlayerAtEffectiveMaxLevel
  GetMaxPlayerLevel, IsPlayerAtEffectiveMaxLevel = function() return 30 end, nil
  assert(paceLine() == nil, "hidden at the level cap")
  GetMaxPlayerLevel, IsPlayerAtEffectiveMaxLevel = maxLevel, atMax
  appraiser.pace = "off"
  assert(paceLine() == nil, "Off: hidden")
  appraiser.pace = "shift"
  local held = shiftDown
  shiftDown = false
  assert(paceLine() == nil, "With Shift: hidden without it")
  shiftDown = true
  fire("MODIFIER_STATE_CHANGED", "LSHIFT", 1)
  assert(ns2.test.hud().pace:IsShown(), "With Shift: shown as it is pressed")
  shiftDown, appraiser.pace = held, "always"
  -- Messages the client keeps secret: still one kill each, the XP shared between them.
  local SECRET = secretValue()
  function issecretvalue(v) return rawequal(v, SECRET) end
  before = #xpRows()
  fire("CHAT_MSG_COMBAT_XP_GAIN", SECRET)
  fire("CHAT_MSG_COMBAT_XP_GAIN", SECRET)
  xpcur = xpcur + 251; fire("PLAYER_XP_UPDATE")
  wait(5)
  issecretvalue = nil
  seen("TWO SECRET KILLS IN ONE UPDATE ", newRows(before), "125,kill,| 126,kill,|")
  -- A secret message beside a told kill: the told one is named, the secret one is not.
  issecretvalue = function(v) return rawequal(v, SECRET) end
  before = #xpRows()
  fire("CHAT_MSG_COMBAT_XP_GAIN", "Defias Thug, the Bold dies, you gain 120 experience.")
  fire("CHAT_MSG_COMBAT_XP_GAIN", SECRET)
  xpcur = xpcur + 250; fire("PLAYER_XP_UPDATE")
  wait(5)
  issecretvalue = nil
  seen("A TOLD AND A SECRET KILL ", newRows(before), "120,kill,|Defias Thug\226\128\154 the Bold 130,kill,|")
  -- XP that is no kill's (out of combat, no kill told): no mob.
  fighting = false
  wait(10)
  before = #xpRows()
  xpcur = xpcur + 50; fire("PLAYER_XP_UPDATE")
  wait(5)
  seen("XP NOT FROM A KILL ", newRows(before), "50,other,|")
  fighting = false
  wait(10)
  xpcur, xpmax, GetXPExhaustion = bar[1], bar[2], rested
  fire("PLAYER_XP_UPDATE")
end
-- Reputation gains (addon#54): each gain or loss a rep row, its faction, delta, standing after and map.
do
  local function repRows(before)
    local out = {}
    for _, chunk in ipairs((GoldForeverDB.events[ns2.Encode.day(GetServerTime())] or {}).rep or {}) do
      for row in chunk:gmatch("[^;]+") do
        out[#out + 1] = row:match("^[^,]*,[^,]*,(.*)$")
      end
    end
    return table.concat(out, " ", before + 1, #out), #out
  end
  local reputation = C_Reputation
  local header = { isHeader = true, factionID = 0, name = "Alliance" }
  local factions = { header, { factionID = 72, name = "Stormwind", reaction = 5, currentStanding = 3200 },
    { factionID = 2744, name = "Valeera Sanguinar", reaction = 8, currentStanding = 41248 },
    { factionID = 2710, name = "Silvermoon Court", reaction = 5, currentStanding = 3000 } }
  C_Reputation = { GetNumFactions = function() return #factions end, GetFactionDataByIndex = function(i) return factions[i] end,
    IsMajorFaction = FLAVOUR == "retail" and function(id) return id == 2710 end or nil }
  local function standing(i, value) factions[i].currentStanding = value; fire("UPDATE_FACTION") end
  local _, before = repRows(0)
  -- A gain the client told: its delta, the standing after.
  fire("CHAT_MSG_COMBAT_FACTION_CHANGE", "Reputation with Stormwind increased by 250.")
  standing(2, 3450)
  wait(5)
  local rows, n = repRows(before)
  seen("REP GAIN ", rows, "72,250,3450,1429")
  -- A loss.
  fire("CHAT_MSG_COMBAT_FACTION_CHANGE", "Reputation with Stormwind decreased by 50.")
  standing(2, 3400)
  wait(5)
  rows, before = repRows(n)
  seen("REP LOSS ", rows, "72,-50,3400,1429")
  -- A gain on a faction new to the list: the told delta, as there is no standing before.
  factions[#factions + 1] = { factionID = 349, name = "Ravenholdt", reaction = 4, currentStanding = 25 }
  fire("UPDATE_FACTION")
  fire("CHAT_MSG_COMBAT_FACTION_CHANGE", "Reputation with Ravenholdt increased by 25.")
  wait(5)
  rows, n = repRows(before)
  seen("REP NEW FACTION ", rows, "349,25,25,1429")
  -- Two gains on one faction at once: each its own row, each with the standing after it.
  fire("CHAT_MSG_COMBAT_FACTION_CHANGE", "Reputation with Stormwind increased by 10.")
  fire("CHAT_MSG_COMBAT_FACTION_CHANGE", "Reputation with Stormwind increased by 15.")
  standing(2, 3425)
  wait(5)
  rows, before = repRows(n)
  seen("REP TWO GAINS ", rows, "72,10,3410,1429 72,15,3425,1429")
  -- A gain the client kept secret (in combat, on retail): the change in standing.
  local SECRET = secretValue()
  issecretvalue = function(v) return rawequal(v, SECRET) end
  fire("CHAT_MSG_COMBAT_FACTION_CHANGE", SECRET)
  standing(3, 41348)
  wait(5)
  issecretvalue = nil
  rows, n = repRows(before)
  seen("REP SECRET GAIN ", rows, "2744,100,41348,1429")
  -- A renown faction's standing stays put on retail: the told delta, no standing; on WoW: Forever, which has
  -- no renown, the faction's standing like any other's.
  fire("CHAT_MSG_COMBAT_FACTION_CHANGE", "Reputation with Silvermoon Court increased by 75.")
  fire("UPDATE_FACTION")
  wait(5)
  rows, before = repRows(n)
  seen("REP RENOWN ", rows, "2710,75,3000,1429", "2710,75,,1429")
  -- Retail tells a warband faction's change in its own words; WoW: Forever has no warband.
  fire("CHAT_MSG_COMBAT_FACTION_CHANGE", "Your Warband's reputation with Silvermoon Court increased by 40.")
  fire("UPDATE_FACTION")
  wait(5)
  rows, n = repRows(before)
  seen("REP WARBAND ", rows, "", "2710,40,,1429")
  before = n
  -- Nothing told and no standing changed: no row.
  fire("UPDATE_FACTION")
  wait(5)
  rows = repRows(before)
  seen("REP NO CHANGE ", rows, "")
  C_Reputation = reputation
end
-- The guild bank: its gold, once the server has sent it, and per viewable tab its items and how many a day
-- the rank may take (GetGuildBankTabInfo's fifth value: -1 unlimited, 0 none); a tab not viewable, nothing;
-- and the gold the rank may still take today (GetGuildBankWithdrawMoney: -1 unlimited), once sent.
do
  local bankMoney, allowance = 0, 0
  local tabs = {
    { "Mats", "icon", true, true, -1, -1 },
    { "Officers", "icon", true, false, 0, 0 },
    { "Raid", "icon", true, true, 5, 3 },
    { "Hidden", "icon", false, false, 0, 0 },
  }
  local stock = { [1] = { [1] = 2589 }, [2] = { [4] = 2592 }, [3] = { [7] = 2589 } }
  function GetGuildBankMoney() return bankMoney end
  function GetGuildBankWithdrawMoney() return allowance end
  function GetNumGuildBankTabs() return #tabs end
  function GetGuildBankTabInfo(tab) return unpack(tabs[tab]) end
  function GetCurrentGuildBankTab() return 1 end
  function QueryGuildBankTab() end
  function GetGuildBankItemLink(tab, slot) local id = stock[tab] and stock[tab][slot] return id and "|Hitem:" .. id .. "::::::::30|h[x]|h" or nil end
  -- A slot with an item can read a count of 0 (the client has not sent it): one item, never "*0".
  function GetGuildBankItemInfo(tab, slot) return "icon", tab == 2 and 0 or 10 end
  local key = ns.market(string.lower(ns.me().faction or "?")) .. ":" .. GetGuildInfo("player")
  fire("GUILDBANKFRAME_OPENED")
  wait(2)
  local bank = GoldForeverDB.guildBanks[key]
  assert(bank and bank.tabs[1] and bank.tabs[1].items == "2589*10", "the guild bank's first tab: " .. tostring(bank and bank.tabs[1] and bank.tabs[1].items))
  assert(bank.tabs[2] and bank.tabs[2].items == "2592*1", "a slot read with a count of 0 is one item: " .. tostring(bank.tabs[2] and bank.tabs[2].items))
  assert(bank.money == nil, "no gold before the server has sent it: " .. tostring(bank.money))
  assert(bank.moneyWithdraw == nil, "no allowance before the server has sent it: " .. tostring(bank.moneyWithdraw))
  assert(bank.tabs[1].withdraw == -1 and bank.tabs[2].withdraw == 0 and bank.tabs[3].withdraw == 5,
    "the rank's withdrawals a day per tab: " .. tostring(bank.tabs[1].withdraw) .. " " .. tostring(bank.tabs[2].withdraw) .. " " .. tostring(bank.tabs[3].withdraw))
  assert(bank.tabs[4] == nil, "a tab not viewable keeps nothing")
  bankMoney = 123456789
  fire("GUILDBANK_UPDATE_MONEY")
  wait(2)
  assert(bank.money == 123456789, "the bank's gold in copper: " .. tostring(bank.money))
  -- The gold sent is zero: zero is recorded.
  bankMoney = 0
  fire("GUILDBANK_UPDATE_MONEY")
  wait(2)
  assert(bank.money == 0, "an empty bank's gold: " .. tostring(bank.money))
  allowance = -1
  wait(2)
  fire("GUILDBANKFRAME_OPENED")
  wait(2)
  assert(bank.moneyWithdraw == -1, "an unlimited rank's gold a day: " .. tostring(bank.moneyWithdraw))
  allowance = 0
  fire("GUILDBANK_UPDATE_WITHDRAWMONEY")
  wait(2)
  assert(bank.moneyWithdraw == 0, "a rank that may take no gold: " .. tostring(bank.moneyWithdraw))
  allowance = 500000
  fire("GUILDBANK_UPDATE_WITHDRAWMONEY")
  wait(2)
  assert(bank.moneyWithdraw == 500000, "50 gold a day, in copper: " .. tostring(bank.moneyWithdraw))
  -- A withdrawal count the client does not give leaves what an earlier visit saw.
  tabs[3][5] = nil
  fire("GUILDBANKFRAME_OPENED")
  wait(2)
  assert(bank.tabs[3].withdraw == 5, "an unknown count keeps the last known: " .. tostring(bank.tabs[3].withdraw))
  bankMoney = 123456789
  fire("GUILDBANK_UPDATE_MONEY")
  wait(2)
  -- A later visit reads 0 until the server sends again: the last known stays.
  bankMoney, allowance = 0, 0
  fire("GUILDBANKFRAME_OPENED")
  wait(2)
  assert(bank.money == 123456789 and bank.moneyWithdraw == 500000,
    "a later visit before the server has sent: " .. tostring(bank.money) .. " " .. tostring(bank.moneyWithdraw))
  bankMoney, allowance = 123456789, 500000
end
-- Anything the addon recorded after the reload fails the run, as the big-save tour does: an error
-- caught by ns.safely is not raised, so only this sees it.
local left = recorded()
-- A newer version wrote the file: a reload and a session leave it as it was, and the player is told once.
do
  local Dump = dofile(dir .. "/../tests/savedump.lua")
  GoldForeverDB.schema = 99
  local before = Dump.save(GoldForeverDB)
  local chat, failed, off = print, {}, nil
  print = function(...)
    local line = table.concat({ ... }, " ")
    if line:find("failed:", 1, true) then failed[#failed + 1] = line end
    if line:find("off this session:", 1, true) then off = line end
    chat(...)
  end
  for k in pairs(frames) do frames[k] = nil end
  local ns3 = {}
  for _, f in ipairs(tocFiles()) do
    assert(loadfile(dir .. "/" .. f))("GoldForever", ns3)
  end
  clock = clock + 5; now = now + 5
  fire("ADDON_LOADED", "GoldForever") fire("PLAYER_LOGIN") fire("PLAYER_ENTERING_WORLD", false, true)
  slots = { { kind = 2, sources = { "Creature-0-4620-0-12-1922-000K", 10 } } }
  fire("LOOT_READY") money = money + 10; fire("PLAYER_MONEY") fire("LOOT_SLOT_CLEARED", 1) fire("LOOT_CLOSED")
  SlashCmdList.GOLDFOREVER("check")
  ReloadUI(); fire("PLAYER_LOGOUT")
  print = chat
  assert(off and off:find("newer version", 1, true), "/gf says why the addon is off: " .. tostring(off))
  assert(Dump.save(GoldForeverDB) == before, "a newer save is left as it was")
  assert(#failed == 1 and failed[1]:find("Store failed: this file was written by a newer version", 1, true),
    "the player is told once:\n" .. table.concat(failed, "\n"))
  GoldForeverDB.schema = 1
end
-- The addon's fonts (Roboto, Exo 2) lack Hangul and Han: on those clients no text is drawn in them.
do
  local bundled = {}
  for file in pairs(fontsUsed) do
    if file:find("GoldForever\\Media\\", 1, true) then bundled[#bundled + 1] = file end
  end
  table.sort(bundled)
  if ({ koKR = true, zhCN = true, zhTW = true })[LOCALE] then
    if #bundled > 0 then left[#left + 1] = "fonts: text drawn in the addon's own fonts on " .. LOCALE .. ": " .. table.concat(bundled, ", ") end
  elseif #bundled == 0 then
    left[#left + 1] = "fonts: the looks' own fonts were never drawn in, so the check above proves nothing"
  end
end
do
  if LOCALE ~= "enUS" then io.write("WORDING " .. #wording .. " checks worded in English\n") end
  io.write("ERRORS " .. #left .. "\n", table.concat(left, "\n"), "\n")
  exit(#left == 0 and 0 or 1)
end
