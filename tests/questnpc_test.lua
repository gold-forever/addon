-- Ledger.lua (schema 15): a quest row ends with npc, the NPC the quest was taken from or handed to while its
-- frame was open; with the rep row at the same t it tells a Craftsman's Writ's customer. Empty without a frame.

local npc -- UnitGUID("npc"): set while a quest or gossip frame is open
function UnitGUID(unit) return unit == "npc" and npc or nil end
function GetTime() return 100 end
function GetMoney() return 0 end
C_Map = { GetBestMapForUnit = function() return 1429 end }
local hooks = {}
function hooksecurefunc(name, fn) hooks[name] = fn end
local questId = 0
function GetQuestReward() end
function GetQuestID() return questId end
function GetQuestItemInfo() end
function GetQuestItemLink() end
function GetNumQuestRewards() return 0 end
function GetNumQuestChoices() return 0 end

local handlers, rows = {}, {}
local ns = {
	on = function(event, _, fn)
		handlers[event] = handlers[event] or {}
		table.insert(handlers[event], fn)
	end,
	after = function() end,
	module = function() end,
	safely = function(_, fn, ...) return fn(...) end,
	db = function() return { catalogue = { questNames = { [90001] = "x", [90002] = "x", [90003] = "x" } } } end,
	me = function() return { ref = 1 } end,
	now = function() return 1793175968 end,
	readable = function(v) return v end,
	tornDown = function() return false end,
	record = function(stream, row)
		if stream == "quest" then
			rows[#rows + 1] = table.concat({ row.quest, row.kind, row.npc or "" }, ",")
		end
	end,
}
local function fire(event, ...)
	for _, fn in ipairs(handlers[event] or {}) do
		fn(...)
	end
end
loadEncode(ns)
assert(load(SOURCES["Ledger.lua"], "@Ledger.lua"))("GoldForever", ns)

-- A writ taken from its customer: the quest frame open on the NPC.
npc = "Creature-0-4620-0-12-262200-0000000001"
fire("QUEST_ACCEPTED", 90001)
eq(rows[1], "90001,accept,262200", "an accept with the frame open: the giver")

-- Handed in: the reward window is open when Complete Quest is clicked, and may close before the turn-in's event.
questId = 90001
hooks.GetQuestReward(0)
npc = nil
fire("QUEST_TURNED_IN", 90001, 0, 0)
eq(rows[2], "90001,done,262200", "a turn-in: the NPC whose reward window it was")

-- Turned in with the frame still open at the event.
npc = "Creature-0-4620-0-12-262300-0000000002"
fire("QUEST_TURNED_IN", 90002, 0, 0)
eq(rows[3], "90002,done,262300", "a turn-in with the frame open at the event")

-- Taken without a frame (shared, or from an item): no NPC; a reward window of another quest gives none.
npc = nil
fire("QUEST_ACCEPTED", 90003)
eq(rows[4], "90003,accept,", "an accept without a frame: no NPC")
questId = 90001
npc = "Creature-0-4620-0-12-262200-0000000001"
hooks.GetQuestReward(0)
npc = nil
fire("QUEST_TURNED_IN", 90003, 0, 0)
eq(rows[5], "90003,done,", "another quest's reward window: no NPC")

-- A client without UnitGUID: the rows as before, no NPC, no error.
UnitGUID = nil
questId = 90002
hooks.GetQuestReward(0)
local ok = pcall(fire, "QUEST_TURNED_IN", 90002, 0, 0)
eq(ok, true, "no error without UnitGUID")
eq(rows[6], "90002,done,", "no NPC without UnitGUID")

return checks()
