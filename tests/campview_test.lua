-- CampView.lua: Home's crafting camp card for this character: its Merchant's Favor, its standing with its
-- side's camp, the writs it delivered today, whether the Shipping Label still waits, and the crate that
-- buys a Favor cheapest at the prices the addon holds.

local DAY = 20 * 86400
local me = {
	ref = 1,
	faction = "Horde",
	currencies = { items = "3402*820+1220*5" },
	reputation = { factions = "76:6:9500+2587:6:11450+2586:4:100" },
}
local save = {
	fields = { rep = "t,char,faction,delta,standing,map" },
	catalogue = { factions = { [2587] = "Durotar Supply and Logistics" } },
	events = {
		["1970-01-21"] = {
			rep = { (DAY + 100) .. ",1,2587,125,11250,1;" .. (DAY + 200) .. ",1,2587,200,11450,1;" .. (DAY + 210) .. ",1,2587,50,11500,1;"
				.. (DAY + 300) .. ",2,2587,125,500,1;" .. (DAY + 400) .. ",1,76,125,9500,1" },
		},
		["1970-01-20"] = { rep = { (DAY - 100) .. ",1,2587,75,11125,1" } },
	},
}
local ns = { db = function() return save end, me = function() return me end }
loadEncode(ns)
assert(load(SOURCES["Views.lua"], "@Views.lua"))("GoldForever", ns)
assert(load(SOURCES["CampView.lua"], "@CampView.lua"))("GoldForever", ns)
local C = ns.CampView

local p = C.progress(DAY + 500)
eq(p.faction .. " " .. p.name, "2587 Durotar Supply and Logistics", "a Horde character's camp is Durotar Supply and Logistics, named as the catalogue has it")
eq(p.favor, 820, "Merchant's Favor from the currencies")
eq(p.reputation .. " " .. p.reaction, "11450 6", "the standing with the camp, Honored")
eq(p.from .. "-" .. p.to, "9000-21000", "Honored runs from 9,000 to Revered at 21,000")
eq(p.writs, 2, "writs today: this character's, this camp's, writ-sized (not the 50), from the day's start")
eq(p.labelWaiting, false, "past 2,000 reputation the Shipping Label is done")
eq(p.started, true, "at the camp")

me.reputation = { factions = "2587:4:150" }
p = C.progress(DAY + 500)
eq(p.labelWaiting, true, "under 2,000 reputation the Shipping Label still waits")
eq(p.from .. "-" .. p.to, "0-3000", "Neutral runs to Friendly at 3,000")

me.reputation = { factions = "2587:8:42999" }
eq(C.progress(DAY + 500).to, nil, "Exalted has no next standing")

me.faction = "Alliance"
me.reputation = { factions = "2586:5:4000" }
p = C.progress(DAY + 500)
eq(p.faction .. " " .. p.reputation .. " " .. p.writs, "2586 4000 0", "an Alliance character's camp is the Azeroth Commerce Authority")

me.currencies, me.reputation = nil, nil
p = C.progress(DAY + 500)
eq(tostring(p.started) .. " " .. p.favor, "false 0", "never at the camp")
me = nil
eq(C.progress(DAY + 500), nil, "no character yet")

-- The cheapest Favor: crate + bundle − the copper the clerk pays back, over the crate's Favor.
-- Expert Parts (248710, crafted: 30 Favor, 1,500c back) at 2,586c, 8 Iron Strut (4387) at 974c: 8,878c, 296c a Favor.
local prices = { [248710] = 2586, [4387] = 974, [248684] = 100, [2318] = 1000, [248698] = 1, [4304] = 1 }
local best = C.cheapest(function(id) return prices[id] end)
eq(best.crate .. " " .. best.fill .. " " .. best.count, "248710 4387 8", "Expert Parts filled with 8 Iron Strut")
eq(best.perFavor, 296, "296c a Favor, rounded")
eq(best.crate ~= 248698, true, "an Artisan crate, its Favor unknown, is never the answer")
prices[10559] = 1
eq(C.cheapest(function(id) return prices[id] end).fill, 10559, "the crate's cheapest bundle")
eq(C.cheapest(function() return nil end), nil, "no prices: no answer")
return checks()
