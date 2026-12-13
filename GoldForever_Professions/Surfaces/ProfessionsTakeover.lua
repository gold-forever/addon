-- Gold Forever: Professions in place of the game's profession window (design 018 decision 2). A profession
-- of the character's own opens ours and puts the game's out of sight (still open, so crafting works); the
-- "Blizzard window" button switches back to the game's, and a button over the game's window switches to
-- ours again; the choice is kept. Ours has the column of tabs (ProfessionsTabRow); the game's never does. Someone else's profession, a guild's or an NPC's crafting order stays in
-- the game's window. K, the game's window with no profession open, opens ours on the Overview (addon#109).
-- Turned off in Settings > Modules, nothing of it shows; after a reload it is not loaded.

local _, ns = ...
local L = ns.L
local UI = ns.UI
local Client, Kit, Window = ns.ProfessionsClient, ns.ProfessionsKit, ns.ProfessionWindow

local back -- the button over the game's window that switches to ours

local function backButton()
	local host = Client.host()
	if not host then
		return nil
	end
	if not back then
		back = UI.Button(host, L["Gold Forever window"], function()
			ns.ProfessionsTakeover.useBlizzard(false)
		end, { kind = "primary", height = 22 })
		back:SetPoint("BOTTOMRIGHT", host, "TOPRIGHT", 0, 2)
	end
	return back
end

-- The crafting strip beside the game's window says what our details panel says: out of the way while ours shows.
local function hideStrip()
	local strip = ns.CraftingStrip and ns.CraftingStrip.frame()
	if strip then
		strip:Hide()
	end
end

local function ours()
	return Kit.on() and not Kit.settings().blizzard and Client.own()
end

-- A profession opened (or the one open changed): ours, or the game's with the button back to ours. The game's
-- window shown by K, no profession open, is not one (book).
local function opened()
	local host = Client.host()
	if not Kit.on() or not (host and host:IsShown()) or not ns.tradeSkillOpen() then
		return
	end
	if ours() then
		Client.conceal()
		Window.show()
		hideStrip()
		if back then
			back:Hide()
		end
	else
		Client.reveal()
		Window.hide()
		local b = Client.own() and backButton()
		if b then
			b:Show()
		end
	end
end

-- The profession closed: the game's window as it was; ours goes too, but for one on the Overview tab.
local function closed()
	Client.reveal()
	Window.professionClosed()
	if back then
		back:Hide()
	end
end

-- After the game's own handlers (the crafting strip's too) have run.
local function soon()
	C_Timer.After(0, function()
		ns.safely("professions", opened)
	end)
end

ns.on("TRADE_SKILL_SHOW", "professions", soon)
ns.on("TRADE_SKILL_DATA_SOURCE_CHANGED", "professions", soon)
ns.on("TRADE_SKILL_CLOSE", "professions", closed)
local refresh = ns.throttle("professions", 0.5, function()
	Window.refresh()
	ns.ProfessionsShoppingList.refresh()
end)
ns.on("TRADE_SKILL_LIST_UPDATE", "professions", refresh)
ns.on("BAG_UPDATE_DELAYED", "professions", refresh)
ns.listen("queueChanged", "professions", refresh)
-- A path step's item name the client was loading has come (addon#112).
ns.on("GET_ITEM_INFO_RECEIVED", "professions", function(id, ok)
	if ok ~= false and Kit.arrived(id) and Window.shown() then
		Window.redraw()
	end
end)
-- A path the addon worked out (ProfessionsPlanning) is ready.
ns.listen("professionsPlanned", "professions", refresh)
ns.on("UNIT_SPELLCAST_SUCCEEDED", "professions", function(_, _, spell)
	Window.crafted(spell)
end, "player")
for _, event in ipairs({ "UNIT_SPELLCAST_INTERRUPTED", "UNIT_SPELLCAST_FAILED" }) do
	ns.on(event, "professions", function(_, _, spell)
		Window.stopped(spell)
	end, "player")
end
-- The cast bar: a craft's cast shown from its start to its end, crafted or not.
ns.on("UNIT_SPELLCAST_START", "professions", function(_, _, spell)
	Window.casting(spell)
end, "player")
for _, event in ipairs({ "UNIT_SPELLCAST_STOP", "UNIT_SPELLCAST_INTERRUPTED", "UNIT_SPELLCAST_FAILED" }) do
	ns.on(event, "professions", function()
		Window.castEnded()
	end, "player")
end
-- K (addon#109, addon#118): the game's window shown with no profession open. Out of combat, while ours is chosen,
-- it is put out of sight in its own show (the core's OnShow hook emits "professionsBook" there), so no frame of it
-- is drawn; it stays open, so the game's K toggles it. A frame later (the profession's own show has been heard by
-- then) ours opens on the Overview, unless a profession opened (opened() answers that). The Overview's way to the
-- game's window skips it (bypass).
local bypass = false
local function chosen()
	return not (bypass or ns.inCombat() or not Kit.on() or Kit.settings().blizzard)
end

-- The two windows close together while the game's is out of sight with no profession open (K's): the game's
-- hidden (K again, Escape) closes ours, ours hidden (its X, Escape) closes the game's; the game's as it was.
-- A profession's close goes by TRADE_SKILL_CLOSE (closed above).
local function hostHidden()
	if Client.concealed() and not ns.tradeSkillOpen() then
		Client.reveal()
		Window.hide()
	end
end
local function oursHidden()
	local host = Client.host()
	if Client.concealed() and not ns.tradeSkillOpen() and host and host:IsShown() then
		Client.hideBook()
	end
end
local hooked = {}
local function onHide(frame, fn)
	if frame and not hooked[frame] then
		hooked[frame] = true
		frame:HookScript("OnHide", fn)
	end
end
local function tie()
	onHide(Client.host(), hostHidden)
	onHide(Window.frame(), oursHidden)
end

local function book()
	local host = Client.host()
	if not (host and host:IsShown()) or ns.tradeSkillOpen() or not Client.concealed() then
		return
	end
	Window.overview()
	tie()
end
ns.listen("professionsBook", "professions", function()
	if not chosen() then
		return
	end
	Client.conceal()
	tie()
	C_Timer.After(0, function()
		ns.safely("professions book", book)
	end)
end)

ns.listen("professionsOverview", "professions", function()
	ns.ProfessionsOverview.toggle()
end)

ns.ProfessionsTakeover = {
	-- The game's window chosen (true) or ours (false), kept.
	useBlizzard = function(on)
		Kit.settings().blizzard = on
		opened()
	end,
	-- The game's window from the Overview, where a profession is unlearned: as it is, this once.
	openBook = function()
		bypass = true
		Client.showBook()
		C_Timer.After(0, function()
			bypass = false
		end)
	end,
	-- Turned off or on in Settings > Modules: off, the game's window comes back at once.
	switched = function(on)
		if not on then
			closed()
			Window.hide()
		else
			opened()
		end
	end,
}
ns.listen("professionsSwitched", "professions", ns.ProfessionsTakeover.switched)

-- Loaded by the profession just opened (Kernel/OnDemand.lua), after its TRADE_SKILL_SHOW: open it now.
soon()
