-- AuctionSettings.lua: the saved auction settings, moved once to the rule's current defaults.

local saved
local ns = { db = function() return { settings = { auction = saved } } end }
loadEncode(ns)
assert(load(SOURCES["Post.lua"], "@Post.lua"))("GoldForever", ns)
assert(load(SOURCES["AuctionSettings.lua"], "@AuctionSettings.lua"))("GoldForever", ns)

-- addon#113: "step" was the default written into every saved rule, so it moves to matching the lowest;
-- the old maximums are dropped (no maximum any more).
saved = { undercutStep = true, rule = { undercut = "step", floor = 70, normal = 120, belowFloor = "hold", maximum = 3, volatileMaximum = 5, supplyDays = 2 } }
local s = ns.auctionSettings()
eq(s.rule.undercut .. ":" .. s.rule.floor, "match:70", "the old default step moves to match; the player's floor stays")
eq(tostring(s.rule.maximum) .. tostring(s.rule.volatileMaximum), "nilnil", "the saved maximums are gone")
s.rule.undercut = "step"
eq(ns.auctionSettings().rule.undercut, "step", "a step picked after the move is kept")

saved = { undercutStep = true, rule = { undercut = "1c", maximum = 4 } }
eq(ns.auctionSettings().rule.undercut, "1c", "another undercut picked is kept")

-- Older still: "1s" was the default before the step, so it moves too, to match.
saved = { rule = { undercut = "1s" } }
eq(ns.auctionSettings().rule.undercut, "match", "the first default, 1 silver, ends at match")

return checks()
