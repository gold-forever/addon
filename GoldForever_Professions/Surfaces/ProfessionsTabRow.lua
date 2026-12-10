-- Gold Forever: Professions, the column of tabs along the window's left edge (design 018 decision 14, amended
-- 2026-12-10, addon#109): from under the title down, the Overview, then a tab a profession with a recipe window
-- (ProfessionsTabs.list); and on the Overview, a row of buttons for the other profession spells (Disenchant,
-- Fishing, Find Minerals: ProfessionsTabs.spells). A spell's button is a secure action button that casts it: a
-- profession opens in the window, a tracking turns on, Disenchant takes its target.
--
-- Secure buttons are built, moved, shown and hidden only out of combat (ns.afterCombat); in combat only their
-- marks change. Both groups lie over the window but are UIParent's children, a stratum above it: a window that
-- is a secure button's parent or anchor could not be closed in combat. They follow the window each frame it
-- shows (ProfessionsTabs.follow), and the window is not dragged in combat, when they could not follow.

local _, ns = ...
local L = ns.L
local Theme = ns.Theme
local Tabs, Client, Kit = ns.ProfessionsTabs, ns.ProfessionsClient, ns.ProfessionsKit

-- A tab's side, the gap between two, the column's distance from the window's left edge and from its top (under
-- the title, level with the controls beside it).
local SIZE, GAP, INSET, TOP = 28, 4, 6, 42
-- The Overview's row of spells: its gap, and its place on the page (ProfessionsOverview leaves it free).
local ROW_GAP, ROW_LEFT, ROW_TOP = 6, Kit.RAIL + 16, 44
-- The chosen tab's accent bar, on its right edge, toward the content; how dim the others are; the hover's light.
local BAR, DIM, HOVER = 3, 0.6, 0.12

local window -- the window the groups lie over, while it shows
local placed -- where the groups were last placed: the window's { left, top, scale } then

-- A group of secure buttons: its holder (UIParent's child), its buttons, the tabs they were last built for and
-- the tabs as they should be now; `across` lays them out in a row, else in a column.
local column = { buttons = {}, name = "GoldForeverProfessionTabs" }
local spells = { buttons = {}, name = "GoldForeverProfessionSpells", across = true }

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

-- A button's face, with no rim: the icon filling it, a soft light on hover, the accent bar on its right edge for
-- the tab shown and the mark along its foot for a tracking on.
local function face(b)
	b:SetSize(SIZE, SIZE)
	b.bg = b:CreateTexture(nil, "BACKGROUND")
	b.bg:SetAllPoints()
	b.art = b:CreateTexture(nil, "ARTWORK")
	b.hover = b:CreateTexture(nil, "HIGHLIGHT")
	b.hover:SetAllPoints()
	color(b.hover, "#ffffff", HOVER)
	b.bar = b:CreateTexture(nil, "OVERLAY")
	b.bar:SetPoint("TOPRIGHT")
	b.bar:SetPoint("BOTTOMRIGHT")
	b.bar:SetWidth(BAR)
	b.mark = b:CreateTexture(nil, "OVERLAY")
	b.mark:SetPoint("BOTTOMLEFT")
	b.mark:SetPoint("BOTTOMRIGHT")
	b.mark:SetHeight(BAR)
	b:SetScript("OnEnter", tooltip)
	b:SetScript("OnLeave", untooltip)
end

local function overviewButton(holder)
	local b = CreateFrame("Button", nil, holder)
	face(b)
	b:SetScript("OnClick", function()
		ns.ProfessionWindow.overview()
	end)
	return b
end

-- A spell's button: casts it. The profession already open behind the Overview is shown again instead, as casting
-- it again would close it; the type is set before the click, out of combat only (in combat it casts).
local function spellButton(holder)
	local b = CreateFrame("Button", nil, holder, "SecureActionButtonTemplate")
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

-- A button's look (addon#109): the tab shown at full brightness with the accent bar, the others a little dim; a
-- tracking off greyed, one on marked along its foot.
local function look(b, tab)
	local chosen = tab.current == true
	color(b.bg, Theme.color.surfaceRaised)
	b.art:ClearAllPoints()
	if tab.key == "overview" then
		b.art:SetPoint("CENTER")
		b.art:SetSize(18, 18)
		b.art:SetTexture(Theme.icon("book-open"))
		b.art:SetTexCoord(0, 1, 0, 1)
		b.art:SetVertexColor(Theme.rgb(chosen and Theme.color.accent or Theme.color.textMuted))
	else
		b.art:SetAllPoints()
		b.art:SetTexture(tab.icon)
		b.art:SetTexCoord(0.08, 0.92, 0.08, 0.92)
		local shade = (chosen or tab.kind ~= "open") and 1 or DIM
		b.art:SetVertexColor(shade, shade, shade)
	end
	b.art:SetDesaturated(tab.kind == "tracking" and not tab.active)
	color(b.bar, Theme.color.accent)
	b.bar:SetShown(chosen)
	color(b.mark, Theme.color.success)
	b.mark:SetShown(tab.active == true)
end

-- What each button shows: its icon, its marks. Not secure: drawn in combat too.
local function drawMarks(group)
	for i, b in ipairs(group.buttons) do
		local tab = b.tab
		if tab and b:IsShown() then
			local want = group.wanted and group.wanted[i]
			tab = want and tostring(want.key) == tostring(tab.key) and want or tab
			b.tab = tab
			look(b, tab)
		end
	end
end

-- The group's buttons set for `tabs`: one each, in order, the rest hidden. Out of combat only.
local function build(group, tabs)
	local step = SIZE + (group.across and ROW_GAP or GAP)
	for i, tab in ipairs(tabs) do
		local b = group.buttons[i] or (tab.key == "overview" and overviewButton(group.holder) or spellButton(group.holder))
		group.buttons[i] = b
		b.tab = tab
		if tab.spell then
			b:SetAttribute("type", "spell")
			b:SetAttribute("spell", tab.spell)
		end
		b:ClearAllPoints()
		if group.across then
			b:SetPoint("TOPLEFT", (i - 1) * step, 0)
		else
			b:SetPoint("TOPLEFT", 0, -(i - 1) * step)
		end
		b:Show()
	end
	for i = #tabs + 1, #group.buttons do
		group.buttons[i]:Hide()
		group.buttons[i].tab = nil
	end
	local length = math.max(1, #tabs * step - (step - SIZE))
	if group.across then
		group.holder:SetSize(length, SIZE)
	else
		group.holder:SetSize(SIZE, length)
	end
	group.built = tabs
end

-- Both groups where the window is (`to`, its { left, top, scale }): the column inside its top left, under its
-- title; the spells on the Overview's page. All are UIParent's children, so the window's edges are in their
-- coordinates at its scale. Out of combat only.
local function placeAt(to)
	for _, group in ipairs({ column, spells }) do
		local holder = group.holder
		if holder then
			local x, y = group.across and ROW_LEFT or INSET, group.across and ROW_TOP or TOP
			holder:SetScale(to.scale or 1)
			holder:ClearAllPoints()
			holder:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", to.left + x, to.top - y)
		end
	end
	placed = to
end

-- Keeps the groups on the window, frame by frame while it shows: dragged, laid out after a /reload, rescaled.
local function follow()
	if not window then
		return
	end
	local to = Tabs.follow(placed, window:GetLeft(), window:GetTop(), window:GetScale() or 1, ns.inCombat())
	if to then
		placeAt(to)
	end
end

local function holder(group)
	if not group.holder then
		local h = CreateFrame("Frame", group.name, UIParent)
		h:SetFrameStrata("DIALOG") -- over the window (HIGH), however it is raised
		h:SetSize(SIZE, SIZE)
		h:Hide()
		group.holder = h
	end
	return group.holder
end

-- Whether the group shows now: the column with the window, the spells with it on its Overview.
local function wanted(group)
	if not (window and window:IsShown() and group.wanted) then
		return false
	end
	if group.across then
		return #group.wanted > 0 and ns.ProfessionWindow.page() == "overview"
	end
	return true
end

-- The groups as the window wants them: built, placed and shown with it, hidden without it. Out of combat only;
-- in combat a group that should go is made see-through until the fight ends.
local function sync()
	if not column.holder then
		return
	end
	local inCombat = ns.inCombat()
	if inCombat then
		ns.afterCombat("professions tabs", sync)
	end
	for _, group in ipairs({ column, spells }) do
		local shown = wanted(group)
		if inCombat then
			group.holder:SetAlpha(shown and 1 or 0)
		else
			-- Built while the window shows, its page whichever: the spells are ready when the Overview is in combat.
			if window and window:IsShown() and group.wanted then
				if Tabs.plan(group.built, group.wanted, false).build then
					build(group, group.wanted)
				else
					group.built = group.wanted -- the same spells on the same buttons
				end
			end
			group.holder:SetAlpha(1)
			group.holder:SetShown(shown)
			if shown then
				drawMarks(group)
			end
		end
	end
	if not inCombat then
		placed = nil -- placed again at once, wherever the window is now
		follow()
	end
end

-- The tabs read again (the spellbook, the tracking, the page shown and the profession open) and the groups set to
-- them: at once out of combat; in combat the marks at once, the buttons after the fight.
local function refresh()
	if not window then
		return
	end
	holder(column)
	holder(spells)
	local professions = Client.professionSpells()
	local opts = { page = ns.ProfessionWindow.page(), open = ns.ProfessionWindow.openLine(), tracking = Client.trackingOn(professions) }
	column.wanted, spells.wanted = Tabs.list(professions, opts), Tabs.spells(professions, opts)
	for _, group in ipairs({ column, spells }) do
		if Tabs.plan(group.built, group.wanted, ns.inCombat()).marks then
			drawMarks(group)
		end
	end
	sync()
end

-- Not dragged in combat, when the groups over it could not follow; out of combat as UI.Dialog drags it.
local dragging = false
local function dragStart(self)
	if not ns.inCombat() then
		dragging = true
		self:StartMoving()
	end
end

-- The window `f` shows: the groups over it, following it when it is dragged or hidden (Escape too).
local hooked = {}
local function attach(f)
	window = f
	if not hooked[f] then
		hooked[f] = true
		f:HookScript("OnHide", sync)
		f:HookScript("OnShow", sync)
		f:SetScript("OnDragStart", dragStart)
		f:HookScript("OnDragStop", function()
			dragging = false
		end)
		-- The window's child, so it runs only while the window shows.
		local follower = CreateFrame("Frame", nil, f)
		follower:SetScript("OnUpdate", function()
			if window == f then
				follow()
			end
		end)
	end
	refresh()
end

-- A drag the fight starts during ends there, the window kept where it was let go (UI.Dialog's OnDragStop).
ns.on("PLAYER_REGEN_DISABLED", "professions", function()
	local stop = dragging and window and window:GetScript("OnDragStop")
	if stop then
		stop(window)
	end
end)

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
	-- How far down the window the column of tabs reaches, for the Overview's height (addon#112).
	bottom = function()
		return TOP + (column.holder and column.holder:GetHeight() or 0)
	end,
	-- For the smoke test and the preview: the column, its buttons and the tabs built; the spells' too.
	frame = function()
		return column.holder
	end,
	buttons = function()
		return column.buttons
	end,
	built = function()
		return column.built
	end,
	spellsFrame = function()
		return spells.holder
	end,
	spellButtons = function()
		return spells.buttons
	end,
	spellsBuilt = function()
		return spells.built
	end,
}
