-- Gold Forever Auction House: the auction house window (a concept), loaded by the core at the auction house
-- while it is on (GoldForever/Tools/AuctionState.lua), after GoldForever_Auctions, whose tools it drives. Its
-- files share the core's namespace: what they read on this addon's own table is the core's, and what they
-- set there the core's.

local _, ns = ...

local core = GoldForever_Core -- the core's namespace, while the core loads this addon
assert(core, "Gold Forever Auction House is loaded by Gold Forever at the auction house")
setmetatable(ns, { __index = core, __newindex = core })
