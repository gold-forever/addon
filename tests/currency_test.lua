-- Character.lua (schema 15): each change of a currency is a currencyChange row, "t,char,currency,delta,total,npc,map",
-- from CURRENCY_DISPLAY_UPDATE's ID, total and change; npc is the NPC of an open merchant, gossip or quest frame
-- (a crate handed to the camp clerk), empty in the open. The currency is named into catalogue.currencies.

local npc -- UnitGUID("npc"): set while a merchant, gossip or quest frame is open
function UnitGUID(unit) return unit == "npc" and npc or nil end
C_Map = { GetBestMapForUnit = function() return 1429 end }
C_CurrencyInfo = {
	GetCurrencyInfo = function(id) return id == 3402 and { name = "Merchant's Favor", quantity = 40 } or nil end,
}

local save = { catalogue = { currencies = {}, factions = {} } }
local handlers, rows = {}, {}
local ns = {
	on = function(event, _, fn)
		handlers[event] = handlers[event] or {}
		table.insert(handlers[event], fn)
	end,
	throttle = function(_, _, fn) return function() end end, -- the balance re-read is Character.lua's other listener
	after = function() end,
	module = function() end,
	safely = function(_, fn, ...) return fn(...) end,
	db = function() return save end,
	me = function() return { ref = 3 } end,
	now = function() return 1793175968 end,
	readable = function(v) return v end,
	record = function(stream, row)
		rows[#rows + 1] = stream .. ":" .. table.concat({ row.t, row.char, row.currency, row.delta, row.total, row.npc or "", row.map or "" }, ",")
	end,
}
local function fire(event, ...)
	for _, fn in ipairs(handlers[event] or {}) do
		fn(...)
	end
end
loadEncode(ns)
assert(load(SOURCES["Character.lua"], "@Character.lua"))("GoldForever", ns)

-- A filled crate handed to the camp clerk: 15 Favor, the clerk's frame open.
npc = "Creature-0-4620-0-12-262100-0000000001"
fire("CURRENCY_DISPLAY_UPDATE", 3402, 55, 15, 1, nil)
eq(rows[1], "currencyChange:1793175968,3,3402,15,55,262100,1429", "a gain at the clerk: the clerk's NPC")
eq(save.catalogue.currencies[3402], "Merchant's Favor", "the currency is named")

-- Favor spent in the open (no frame): no NPC.
npc = nil
fire("CURRENCY_DISPLAY_UPDATE", 3402, 40, -15, nil, 2)
eq(rows[2], "currencyChange:1793175968,3,3402,-15,40,,1429", "a change in the open: no NPC")
eq(#rows, 2, "one row per change")

-- An update that names no currency or no change (a list refresh) records nothing; nor does a change of 0.
fire("CURRENCY_DISPLAY_UPDATE")
fire("CURRENCY_DISPLAY_UPDATE", 3402, 40)
fire("CURRENCY_DISPLAY_UPDATE", 3402, 40, 0)
eq(#rows, 2, "no row without an ID and a change")

-- A player's GUID in "npc" (a trade, an inspect) is no NPC.
npc = "Player-4620-0ABCDEF0"
fire("CURRENCY_DISPLAY_UPDATE", 3402, 45, 5)
eq(rows[3], "currencyChange:1793175968,3,3402,5,45,,1429", "a player is no NPC")

-- A client without the naming call or UnitGUID: the row stands, unnamed and without an NPC, no error.
save.catalogue.currencies = {}
C_CurrencyInfo, UnitGUID = nil, nil
local ok = pcall(fire, "CURRENCY_DISPLAY_UPDATE", 3402, 50, 5)
eq(ok, true, "no error without the calls")
eq(rows[4], "currencyChange:1793175968,3,3402,5,50,,1429", "the row without an NPC")
eq(save.catalogue.currencies[3402], nil, "not named")

return checks()
