-- Gold Forever: Home's crafting camp card (design 014 §7.2 item 7, owner's mock 2026-11-29): this
-- character's Merchant's Favor, its standing with its camp and the bar to the next, the writs it delivered
-- today, the Shipping Label while it waits, and the crate that buys a Favor cheapest, on two lines.

local _, ns = ...
local L = ns.L
local Theme, UI, Views = ns.Theme, ns.UI, ns.Views
local Kit = ns.HubKit

local HubCamp = {}
ns.HubCamp = HubCamp

local PAD = 12
local RIGHT_X = 180 -- where the standing and its bar start, right of the Favor
local CRATE_H = 48 -- the cheapest-Favor rows under the divider

-- The game's own name for a standing (4 Neutral … 8 Exalted), in the client's language.
local function standingName(reaction)
	return _G["FACTION_STANDING_LABEL" .. reaction] or tostring(reaction)
end

-- "Waylaid Crate: Expert Parts" reads "Expert Parts": every crate shares the part before the colon.
local function crateName(id)
	local name = Kit.itemName(id)
	return string.match(name, "^[^:]+:%s*(.+)$") or name
end

-- The card at (x, y) in parent, `width` wide. Returns it; card:Fill(now) sets it from the save and the
-- prices, card.height is what it takes then, the label above it included.
function HubCamp.build(parent, x, y, width)
	local card = { height = 0 }
	local label = UI.Text(parent, "", { size = "xs", medium = true, tone = "faint" })
	label:SetPoint("TOPLEFT", x, y)
	local panel = UI.Panel(parent, { color = Theme.color.surfaceRaised, borderColor = Theme.color.border })
	panel:SetPoint("TOPLEFT", x, y - 18)
	panel:SetWidth(width)

	local favorLabel = UI.Text(panel, L["Merchant's Favor"], { size = "xs", tone = "faint" })
	favorLabel:SetPoint("TOPLEFT", PAD, -PAD)
	local favor = UI.Text(panel, "", { size = "xl", medium = true })
	favor:SetPoint("TOPLEFT", PAD, -PAD - 16)
	local standing = UI.Text(panel, "", { size = "sm" })
	standing:SetPoint("TOPLEFT", RIGHT_X, -PAD - 2)
	standing:SetPoint("RIGHT", panel, "RIGHT", -PAD, 0)
	local bar = UI.Bar(panel, 100, {}, 6)
	bar:SetPoint("TOPLEFT", RIGHT_X, -PAD - 24)
	bar:SetPoint("RIGHT", panel, "RIGHT", -PAD, 0)
	local writs = UI.Text(panel, "", { size = "sm" })
	writs:SetPoint("TOPLEFT", PAD, -62)
	writs:SetPoint("RIGHT", panel, "RIGHT", -PAD, 0)
	local warn = UI.Text(panel, "", { size = "sm", tone = Theme.color.warning, wrap = true })
	warn:SetPoint("TOPLEFT", PAD, -82)
	warn:SetPoint("RIGHT", panel, "RIGHT", -PAD, 0)
	local start = UI.Text(panel, L["No standing with the camp yet. Your first filled crate, handed in at the camp, gives 2,000 reputation and 50 Favor."], { size = "sm", tone = "faint", wrap = true })
	start:SetPoint("TOPLEFT", PAD, -PAD)
	start:SetPoint("RIGHT", panel, "RIGHT", -PAD, 0)
	local progress = { favorLabel, favor, standing, bar, writs }

	local divider = panel:CreateTexture(nil, "ARTWORK")
	divider:SetHeight(1)
	divider:SetColorTexture(Theme.rgb(Theme.color.border))
	local icon = UI.Icon(panel, "package", 18, "accent")
	local price = UI.Text(panel, "", { size = "sm" })
	price:SetPoint("RIGHT", panel, "RIGHT", -PAD, 0)
	local bundle = UI.Text(panel, "", { size = "sm" })
	bundle:SetPoint("TOPLEFT", price, "BOTTOMLEFT", 0, -4)
	bundle:SetPoint("RIGHT", panel, "RIGHT", -PAD, 0)

	-- The progress part's height: the Favor and the standing, the writs, the label's two lines while it waits;
	-- or the one note of a character never at the camp.
	local function fillProgress(p)
		for _, region in ipairs(progress) do
			region:SetShown(p.started)
		end
		start:SetShown(not p.started)
		warn:SetShown(p.started and p.labelWaiting)
		if not p.started then
			return 52
		end
		local faint = Theme.escape(Theme.color.textFaint)
		favor:SetText(UI.layout.group(p.favor))
		local rep = p.reputation or 0
		if p.to then
			standing:SetText(standingName(p.reaction) .. " " .. faint .. string.format(L["%s / %s · %s to %s"], UI.layout.group(rep), UI.layout.group(p.to),
				UI.layout.group(p.to - rep), standingName(p.reaction + 1)) .. "|r")
			bar:Set(100, { { value = math.floor((rep - p.from) / (p.to - p.from) * 100), color = Theme.color.accent } })
		else
			standing:SetText(standingName(p.reaction) .. " " .. faint .. UI.layout.group(rep) .. "|r")
			bar:Set(100, { { value = 100, color = Theme.color.accent } })
		end
		writs:SetText(ns.plural(p.writs, L["%d writ delivered today"], L["%d writs delivered today"]))
		warn:SetText(L["Shipping Label not done: your first filled crate gives 2,000 reputation and 50 Favor."])
		return p.labelWaiting and 112 or 84
	end

	-- The cheapest Favor at the prices the addon holds, and where they come from.
	local function fillCrate(now)
		local best = ns.CampView.cheapest(ns.price.market)
		bundle:SetShown(best ~= nil)
		if not best then
			price:SetText(Theme.escape(Theme.color.textFaint) .. L["Cheapest Favor: scan the auction house first."] .. "|r")
			return
		end
		local _, from = ns.price.valued(best.crate)
		local latest = ns.price.latestScan()
		local source = from == "scan" and latest and string.format(L["from your scan %s"], Views.ago(latest.t, now)) or ns.price.sourceLabel(from)
		price:SetText(string.format(L["Cheapest Favor: %s"], UI.layout.money(best.perFavor)) .. Theme.escape(Theme.color.textFaint) .. " · " .. source .. "|r")
		local quality = Theme.quality[Kit.itemQuality(best.crate)] or Theme.color.text
		bundle:SetText(Theme.escape(quality) .. crateName(best.crate) .. "|r + " .. best.count .. " " .. Kit.itemName(best.fill))
	end

	function card:Fill(now)
		local p = ns.CampView.progress(now)
		local name = p and p.name
		label:SetText(name and string.format(L["CRAFTING CAMP · %s"], ns.upper(name)) or L["CRAFTING CAMP"])
		local top = p and fillProgress(p) or 52
		if not p then
			for _, region in ipairs(progress) do
				region:Hide()
			end
			warn:Hide()
			start:Show()
		end
		divider:ClearAllPoints()
		divider:SetPoint("TOPLEFT", PAD, -top)
		divider:SetPoint("RIGHT", panel, "RIGHT", -PAD, 0)
		icon:ClearAllPoints()
		icon:SetPoint("TOPLEFT", PAD, -top - 14)
		price:ClearAllPoints()
		price:SetPoint("TOPLEFT", PAD + 28, -top - 10)
		price:SetPoint("RIGHT", panel, "RIGHT", -PAD, 0)
		fillCrate(now)
		panel:SetHeight(top + CRATE_H)
		card.height = 18 + top + CRATE_H
	end

	return card
end
