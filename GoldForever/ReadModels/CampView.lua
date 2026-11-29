-- Gold Forever: what Home's crafting camp card shows (design 014 §7.2 item 7, owner 2026-11-29): this
-- character's Merchant's Favor, its standing with its side's camp and the way to the next, the writs it
-- delivered today, whether the Shipping Label still waits, and the crate that buys a Favor cheapest at the
-- prices the addon holds. The crates are gold-forever's campFacts.ts (2026-11-27), kept in step by hand.

local _, ns = ...
local Encode, Views = ns.Encode, ns.Views

local CampView = {}
ns.CampView = CampView

local FAVOR = 3402 -- Merchant's Favor, the camps' currency
-- Each side's camp: Durotar Supply and Logistics (Horde), the Azeroth Commerce Authority (Alliance).
local CAMPS = { Horde = 2587, Alliance = 2586 }
-- Where each standing starts, by reaction (4 Neutral … 8 Exalted), as the reputation list counts it.
local STANDING_FROM = { [4] = 0, [5] = 3000, [6] = 9000, [7] = 21000, [8] = 42000 }
-- A writ pays 75, 125 or 200, the Diplomat perk up to a tenth more; a receipt's 50 and the label's 2,000 are not.
local WRIT_MIN, WRIT_MAX = 75, 220
-- The Shipping Label's one-time 2,000. Under that much reputation it cannot have been handed in; over it, it
-- is taken as done, since its row may be past the save's retention days.
local LABEL = 2000

-- Favor a raw crate of each tier pays, a crafted one double; nil where no turn-in has been seen (Artisan).
local TIER_FAVOR = { apprentice = 5, journeyman = 10, expert = 15 }
-- Copper the clerk pays back for a raw crate, a crafted one double.
local TIER_COPPER = { apprentice = 250, journeyman = 500, expert = 750, artisan = 0 }

-- Every Waylaid Crate: { item, tier, crafted, { bundle item, count, bundle item, count, … } }.
local CRATES = {
	{ 248684, "apprentice", false, { 2318, 20, 2589, 40 } }, -- Apprentice Textiles
	{ 248683, "apprentice", false, { 2770, 20, 2771, 20 } }, -- Apprentice Ore
	{ 248682, "apprentice", false, { 765, 20, 785, 10, 2447, 20, 2449, 10, 2450, 10 } }, -- Apprentice Herbs
	{ 248685, "apprentice", false, { 10939, 4, 10940, 20, 10978, 6, 11084, 2 } }, -- Apprentice Curiosities
	{ 248702, "apprentice", true, { 2996, 20, 4231, 2 } }, -- Apprentice Fabrics
	{ 248703, "apprentice", true, { 2840, 20, 2841, 10, 3576, 20 } }, -- Apprentice Ingots
	{ 248704, "apprentice", true, { 4359, 16, 4361, 16, 4363, 4 } }, -- Apprentice Parts
	{ 248688, "journeyman", false, { 2319, 20, 2592, 40, 4306, 40 } }, -- Journeyman Textiles
	{ 248687, "journeyman", false, { 2772, 20, 2775, 10 } }, -- Journeyman Ore
	{ 248686, "journeyman", false, { 2453, 10, 3355, 10, 3356, 10, 3369, 10, 3820, 10 } }, -- Journeyman Herbs
	{ 248689, "journeyman", false, { 11082, 4, 11083, 20, 11138, 6, 11139, 2 } }, -- Journeyman Curiosities
	{ 248705, "journeyman", true, { 2997, 6, 4233, 2, 4305, 10 } }, -- Journeyman Fabrics
	{ 248706, "journeyman", true, { 2842, 10, 3575, 20 } }, -- Journeyman Ingots
	{ 248707, "journeyman", true, { 4371, 8, 4375, 7, 4382, 4, 10558, 45 } }, -- Journeyman Parts
	{ 248693, "expert", false, { 4234, 20, 4338, 40 } }, -- Expert Textiles
	{ 248692, "expert", false, { 2776, 10, 3858, 20 } }, -- Expert Ore
	{ 248690, "expert", false, { 3357, 20, 3358, 10, 3818, 10, 3821, 10 } }, -- Earthly Expert Herbs
	{ 248691, "expert", false, { 3819, 10, 4625, 10, 8831, 20, 8836, 10 } }, -- Flowering Expert Herbs
	{ 248694, "expert", false, { 11135, 4, 11137, 20, 11177, 6, 11178, 2 } }, -- Expert Curiosities
	{ 248708, "expert", true, { 4236, 2, 4339, 8 } }, -- Expert Fabrics
	{ 248709, "expert", true, { 3577, 10, 3859, 15, 3860, 20 } }, -- Expert Ingots
	{ 248710, "expert", true, { 4387, 8, 10559, 5, 10560, 12, 10561, 5 } }, -- Expert Parts
	{ 248698, "artisan", false, { 4304, 20, 8170, 20, 14047, 40 } }, -- Artisan Textiles
	{ 248697, "artisan", false, { 7911, 10, 10620, 20, 11370, 20 } }, -- Artisan Ore
	{ 248695, "artisan", false, { 8838, 20, 8839, 10, 8845, 10, 8846, 10, 13464, 10 } }, -- Earthly Artisan Herbs
	{ 248696, "artisan", false, { 13463, 20, 13465, 20, 13466, 20, 13467, 20 } }, -- Flowering Artisan Herbs
	{ 248699, "artisan", false, { 11175, 4, 11176, 20, 14343, 6, 14344, 2 } }, -- Artisan Curiosities
	{ 248711, "artisan", true, { 8172, 2, 14048, 8 } }, -- Artisan Fabrics
	{ 248712, "artisan", true, { 6037, 10, 11371, 2, 12359, 20 } }, -- Artisan Ingots
	{ 248713, "artisan", true, { 15994, 5, 16000, 2, 18631, 5 } }, -- Artisan Parts
}

-- This character's standing with its camp, as the reputation list last showed it: reputation, reaction.
local function standing(me, faction)
	for id, reaction, value in string.gmatch((me.reputation and me.reputation.factions) or "", "(%d+):(%d*):(%-?%d*)") do
		if tonumber(id) == faction and value ~= "" then
			return tonumber(value), tonumber(reaction)
		end
	end
end

-- At `now`, this character's camp: { faction, name (the catalogue's, if known), favor, reputation (nil before the camp's list entry), reaction,
-- from, to (nil at Exalted), writs (today), labelWaiting, started }; nil before there is a character.
function CampView.progress(now)
	local me = ns.me()
	if not me then
		return nil
	end
	local faction = CAMPS[me.faction] or CAMPS.Horde
	local favor = Encode.parseItems(me.currencies and me.currencies.items)[FAVOR] or 0
	local reputation, reaction = standing(me, faction)
	local writs = 0
	for _, row in ipairs(Views.rows(ns.db(), "rep", me.ref, Views.dayStart(now))) do
		local delta = tonumber(row.delta) or 0
		if tonumber(row.faction) == faction and delta >= WRIT_MIN and delta <= WRIT_MAX then
			writs = writs + 1
		end
	end
	reaction = reaction and math.max(4, math.min(8, reaction)) or 4
	return {
		faction = faction,
		name = ns.db().catalogue and ns.db().catalogue.factions and ns.db().catalogue.factions[faction],
		favor = favor,
		reputation = reputation,
		reaction = reaction,
		from = STANDING_FROM[reaction],
		to = STANDING_FROM[reaction + 1],
		writs = writs,
		labelWaiting = (reputation or 0) < LABEL,
		started = reputation ~= nil or favor > 0,
	}
end

-- The crate and bundle that buy a Favor cheapest, with price(id) a unit's value: { crate, fill, count,
-- perFavor (copper, rounded) }; nil when no crate and bundle are both priced. What it costs: the crate, the
-- bundle, less the copper the clerk pays back, over the crate's Favor.
function CampView.cheapest(price)
	local best
	for _, c in ipairs(CRATES) do
		local item, tier, crafted, fills = c[1], c[2], c[3], c[4]
		local favor = TIER_FAVOR[tier]
		local crate = favor and price(item)
		if crate then
			local double = crafted and 2 or 1
			for i = 1, #fills, 2 do
				local unit = price(fills[i])
				if unit then
					local perFavor = (crate + unit * fills[i + 1] - TIER_COPPER[tier] * double) / (favor * double)
					if not best or perFavor < best.perFavor then
						best = { crate = item, fill = fills[i], count = fills[i + 1], perFavor = perFavor }
					end
				end
			end
		end
	end
	if best then
		best.perFavor = math.floor(best.perFavor + 0.5)
	end
	return best
end
