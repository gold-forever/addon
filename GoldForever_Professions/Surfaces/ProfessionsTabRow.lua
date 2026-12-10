-- Gold Forever: Professions, the column of tabs along the window's left edge (design 018 decision 14, amended
-- 2026-12-10): from under the title down, the Overview, then a tab a profession spell (ProfessionsTabs). A
-- spell's tab is a secure action button that casts it: a profession opens in the window, a tracking turns on,
-- Disenchant takes its target. Secure buttons are built, moved, shown and hidden only out of combat
-- (ns.afterCombat); in combat only their marks change. The column lies over the window but is UIParent's
-- child, placed where the window is, a stratum above it: a window that is a secure button's parent or anchor
-- could not be closed or dragged in combat. The window's pages stand Kit.RAIL right of its edge to make room.

local _, ns = ...
local L = ns.L
local Theme, UI = ns.Theme, ns.UI
local Tabs, Client = ns.ProfessionsTabs, ns.ProfessionsClient

-- A tab's side, the gap between two, the column's distance from the window's left edge and from its top (under
-- the title, level with the controls beside it).
local SIZE, GAP, INSET, TOP = 28, 4, 6, 42

local row -- the holder, UIParent's child
local window -- the window the column lies over, while it shows
local built -- the tabs the buttons were last built for
local wanted -- the tabs as they should be now
local buttons = {} -- [1] the Overview's, then a spell's each

local function color(texture, hex, alpha)
	local r, g, b = Theme.rgb(hex)
	texture:SetColorTexture(r, g, b, alpha or 1)
end

local function tooltip(self)
	local tab = self.tab
	if not (tab and GameTooltip) then
		return
	end
	GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
	if tab.key == "overview" then
		GameTooltip:SetText(L["Overview"])
		GameTooltip:AddLine(L["All professions"], 1, 1, 1)
	else
		GameTooltip:SetText(tab.name or "")
		if tab.profession and tab.skill and tab.max then
			GameTooltip:AddLine(string.format(L["%s: %d / %d"], tab.profession, tab.skill, tab.max), 1, 1, 1)
		end
		if tab.active then
			GameTooltip:AddLine(L["Tracking on"], Theme.rgb(Theme.color.success))
		end
	end
	GameTooltip:Show()
end

local function untooltip()
	if GameTooltip then
		GameTooltip:Hide()
	end
end

-- A tab's face: a rim (the accent on the one shown), the icon on the surface inside it, the mark under it for
-- the one shown (current) or a tracking on (active).
local function face(b)
	b:SetSize(SIZE, SIZE)
	b.rim = b:CreateTexture(nil, "BACKGROUND")
	b.rim:SetAllPoints()
	b.bg = b:CreateTexture(nil, "BORDER")
	b.bg:SetPoint("TOPLEFT", 2, -2)
	b.bg:SetPoint("BOTTOMRIGHT", -2, 2)
	b.art = b:CreateTexture(nil, "ARTWORK")
	b.mark = b:CreateTexture(nil, "OVERLAY")
	b.mark:SetPoint("BOTTOMLEFT", 2, 2)
	b.mark:SetPoint("BOTTOMRIGHT", -2, 2)
	b.mark:SetHeight(3)
	b:SetScript("OnEnter", tooltip)
	b:SetScript("OnLeave", untooltip)
end

local function overviewButton()
	local b = CreateFrame("Button", nil, row)
	face(b)
	b:SetScript("OnClick", function()
		ns.ProfessionWindow.overview()
	end)
	return b
end

-- A spell's tab: casts it. The profession already open behind the Overview is shown again instead, as casting
-- it again would close it; the type is set before the click, out of combat only (in combat it casts).
local function spellButton()
	local b = CreateFrame("Button", nil, row, "SecureActionButtonTemplate")
	face(b)
	b:RegisterForClicks("AnyUp", "AnyDown")
	b:SetScript("PreClick", function(self)
		if ns.inCombat() then
			return
		end
		self.shows = self.tab.kind == "open" and ns.ProfessionWindow.openLine() == self.tab.line
		self:SetAttribute("type", not self.shows and "spell" or nil)
	end)
	b:SetScript("PostClick", function(self)
		if self.shows then
			ns.ProfessionWindow.profession()
		end
	end)
	return b
end

-- What each button shows: its icon, its mark. Not secure: drawn in combat too.
local function drawMarks()
	for i, b in ipairs(buttons) do
		local tab = b.tab
		if tab and b:IsShown() then
			tab = wanted and wanted[i] and tostring(wanted[i].key) == tostring(tab.key) and wanted[i] or tab
			b.tab = tab
			color(b.rim, tab.current and Theme.color.accent or Theme.color.borderStrong)
			color(b.bg, Theme.color.surfaceRaised)
			b.art:ClearAllPoints()
			if tab.key == "overview" then
				b.art:SetPoint("CENTER")
				b.art:SetSize(18, 18)
				b.art:SetTexture(Theme.icon("book-open"))
				b.art:SetTexCoord(0, 1, 0, 1)
				b.art:SetVertexColor(Theme.rgb(tab.current and Theme.color.accent or Theme.color.textMuted))
			else
				b.art:SetPoint("TOPLEFT", 2, -2)
				b.art:SetPoint("BOTTOMRIGHT", -2, 2)
				b.art:SetTexture(tab.icon)
				b.art:SetTexCoord(0.08, 0.92, 0.08, 0.92)
				b.art:SetVertexColor(1, 1, 1)
			end
			b.art:SetDesaturated(tab.kind == "tracking" and not tab.active)
			color(b.mark, tab.active and Theme.color.success or Theme.color.accent)
			b.mark:SetShown(tab.current or tab.active)
		end
	end
end

-- The buttons set for `tabs`: one each, in order, the rest hidden. Out of combat only.
local function build(tabs)
	for i, tab in ipairs(tabs) do
		local b = buttons[i] or (i == 1 and overviewButton() or spellButton())
		buttons[i] = b
		b.tab = tab
		if tab.spell then
			b:SetAttribute("type", "spell")
			b:SetAttribute("spell", tab.spell)
		end
		b:ClearAllPoints()
		b:SetPoint("TOPLEFT", 0, -(i - 1) * (SIZE + GAP))
		b:Show()
	end
	for i = #tabs + 1, #buttons do
		buttons[i]:Hide()
		buttons[i].tab = nil
	end
	row:SetSize(SIZE, math.max(1, #tabs * (SIZE + GAP) - GAP))
	built = tabs
end

-- The column inside the window's top left, under its title, at the window's scale; both are UIParent's
-- children, so the window's edges are in the column's coordinates.
local function place()
	local left, top = window:GetLeft(), window:GetTop()
	if type(left) ~= "number" or type(top) ~= "number" then
		return
	end
	row:SetScale(window:GetScale() or 1)
	row:ClearAllPoints()
	row:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", left + INSET, top - TOP)
end

-- The column as the window wants it: built, placed and shown with it, hidden without it. Out of combat only;
-- in combat a column that should go is made see-through until the fight ends.
local function sync()
	if not row then
		return
	end
	local shown = window ~= nil and window:IsShown()
	if ns.inCombat() then
		row:SetAlpha(shown and 1 or 0)
		ns.afterCombat("professions tabs", sync)
		return
	end
	if shown and wanted then
		if Tabs.plan(built, wanted, false).build then
			build(wanted)
		else
			built = wanted -- the same spells on the same buttons
		end
		place()
		row:SetAlpha(1)
		row:Show()
		drawMarks()
	else
		row:Hide()
	end
end

local function holder()
	if not row then
		row = CreateFrame("Frame", "GoldForeverProfessionTabs", UIParent)
		row:SetFrameStrata("DIALOG") -- over the window (HIGH), however it is raised
		row:SetSize(SIZE, 1)
		row:Hide()
	end
	return row
end

-- The tabs read again (the spellbook, the tracking, the page shown and the profession open) and the column set to
-- them: at once out of combat; in combat the marks at once, the buttons after the fight.
local function refresh()
	if not window then
		return
	end
	holder()
	local professions = Client.professionSpells()
	wanted = Tabs.list(professions, { page = ns.ProfessionWindow.page(), open = ns.ProfessionWindow.openLine(),
		tracking = Client.trackingOn(professions) })
	if Tabs.plan(built, wanted, ns.inCombat()).marks then
		drawMarks()
	end
	sync()
end

-- The window `f` shows: the column over its left edge, following it when it is dragged or hidden (Escape too).
local hooked = {}
local function attach(f)
	window = f
	if not hooked[f] then
		hooked[f] = true
		f:HookScript("OnHide", sync)
		f:HookScript("OnShow", sync)
		f:HookScript("OnDragStop", sync)
	end
	refresh()
end

for _, event in ipairs({ "SPELLS_CHANGED", "SKILL_LINES_CHANGED", "MINIMAP_UPDATE_TRACKING" }) do
	ns.on(event, "professions", function()
		if window and window:IsShown() then
			refresh()
		end
	end)
end

ns.ProfessionsTabRow = {
	attach = attach,
	refresh = refresh,
	-- For the smoke test and the preview: the column, its buttons and the tabs built.
	frame = function()
		return row
	end,
	buttons = function()
		return buttons
	end,
	built = function()
		return built
	end,
}
