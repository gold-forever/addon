-- Gold Forever: Professions, an enchant's item to enchant (gold-forever/addon#111), under its reagents as the
-- game's own window has it ("Optional Target: Select Item to Enchant"): a slot and the bags' items it can go
-- on. A click on the slot takes the item suggested (greyed) or opens the list; an item dropped on it is
-- taken if it fits; a right-click clears it. Create and Create all cast onto the target (ProfessionsClient).

local _, ns = ...
local L = ns.L
local Theme, UI = ns.Theme, ns.UI
local Client, Kit, Enchant = ns.ProfessionsClient, ns.ProfessionsKit, ns.ProfessionsEnchant

local Slot = {}
ns.ProfessionsEnchantSlot = Slot

local ICON = 28
local HEAD_ROW, REAGENT_ROW = 16, 22
local TARGET_AFTER = 5 -- placed as if after at most this many reagents, so it stays above the sums
local SUGGESTED = 0.4 -- a suggestion's icon, until the player takes it

local state = {
	-- slot: the chosen enchant's ("chest", …), nil for a recipe that is no enchant; target: the item to enchant,
	-- a bag item (ProfessionsEnchant); suggested: the one offered while there is no target; items: those that fit
}

local changed -- the window redrawn when the target changes (build's)

local function take(item)
	state.target = item
	changed()
end

-- The item on the cursor, as a bag item that fits the enchant; nil otherwise.
local function onCursor()
	if not GetCursorInfo then
		return nil
	end
	local kind, id, link = GetCursorInfo()
	if kind ~= "item" then
		return nil
	end
	for _, i in ipairs(state.items or {}) do
		if i.link == link or (link == nil and i.id == id) then
			return i
		end
	end
	return nil
end

local function dropped()
	local item = onCursor()
	if item then
		if ClearCursor then
			ClearCursor()
		end
		take(item)
	end
end

-- The slot in `parent` (the reagents' table); redraw: the window drawn again when the target changes.
function Slot.build(parent, redraw)
	changed = redraw
	local f = CreateFrame("Frame", nil, parent)
	f:SetHeight(HEAD_ROW + ICON + 2 + 14)
	f.label = UI.Text(f, ns.upper(L["Item to enchant"]), { size = "xs", tone = "faint" })
	f.label:SetPoint("TOPLEFT", 0, 0)
	local b = CreateFrame("Button", nil, f)
	b:SetSize(ICON + 2, ICON + 2)
	b:SetPoint("TOPLEFT", 0, -HEAD_ROW)
	b:RegisterForClicks("LeftButtonUp", "RightButtonUp")
	b.empty = UI.solid(b, "BACKGROUND", Theme.color.surfaceSunken)
	b.empty:SetAllPoints()
	b.rim = UI.border(b, Theme.color.borderStrong)
	f.button = b
	f.icon = Kit.Icon(b, ICON)
	f.icon:SetPoint("CENTER")
	f.pick = UI.Dropdown(f, {}, nil, function(key)
		for _, i in ipairs(state.items or {}) do
			if i.key == key then
				take(i)
			end
		end
	end)
	f.pick:SetPoint("LEFT", b, "RIGHT", 8, 0)
	f.pick:SetPoint("RIGHT", f, "RIGHT")
	f.warning = UI.Text(f, "", { size = "xs" })
	f.warning:SetPoint("TOPLEFT", b, "BOTTOMLEFT", 0, -2)
	f.warning:SetPoint("RIGHT", f, "RIGHT")
	b:SetScript("OnClick", function(_, button)
		if button == "RightButton" then
			take(nil)
		elseif onCursor() then
			dropped()
		elseif not state.target and state.suggested then
			take(state.suggested)
		else
			f.pick.menu:SetShown(not f.pick.menu:IsShown())
		end
	end)
	b:SetScript("OnReceiveDrag", dropped)
	f:Hide()
	Slot.frame = f
	return f
end

-- An item's label in the list: its icon and its name.
local function label(i)
	return (i.icon and ("|T" .. i.icon .. ":14:14|t ") or "") .. i.name
end

-- The slot for recipe `r` with `reagents` rows above it: hidden for one that is no enchant on gear; else the
-- target, kept while it is in the bags and fits, or the item suggested.
function Slot.draw(f, r, reagents)
	state.slot = r and Enchant.slot(r.name)
	f:SetShown(state.slot ~= nil)
	if not state.slot then
		state.suggested, state.items, f.shows = nil, nil, nil
		return
	end
	local items = Client.bagItems()
	state.target = Enchant.keep(state.target, state.slot, items)
	state.suggested = not state.target and Enchant.suggest(state.slot, items) or nil
	state.items = Enchant.candidates(state.slot, items)
	f:ClearAllPoints()
	f:SetPoint("TOPLEFT", 14, -HEAD_ROW - math.min(reagents, TARGET_AFTER) * REAGENT_ROW - 8)
	f:SetPoint("RIGHT", f:GetParent(), "RIGHT", -14, 0)
	local options = {}
	for _, i in ipairs(state.items) do
		options[#options + 1] = { value = i.key, label = label(i) }
	end
	f.pick:SetOptions(options, state.target and state.target.key)
	local shown = state.target or state.suggested
	f.shows = state.target and "target" or state.suggested and "suggested" or nil
	f.icon:SetIcon(shown and shown.icon, shown and shown.id)
	f.icon:SetAlpha(state.target and 1 or SUGGESTED)
	if state.target then
		f.pick.text:SetText(label(state.target))
	elseif state.suggested then
		f.pick.text:SetText(Kit.faint(string.format(L["Suggested: %s. Click the slot to use it."], state.suggested.name)))
	else
		f.pick.text:SetText(Kit.faint(#options > 0 and L["Choose an item from your bags"] or L["Nothing in your bags it can go on."]))
	end
	f.warning:SetText(Enchant.replaces(state.target) and (Theme.escape(Theme.color.warning) .. L["This replaces its enchant."] .. "|r") or "")
end

-- The item to enchant for the chosen recipe, nil without one (a suggestion is none until taken).
function Slot.target()
	return state.slot and state.target or nil
end

-- The window closed: the target goes with it.
function Slot.reset()
	state.slot, state.target, state.suggested, state.items = nil, nil, nil, nil
end
