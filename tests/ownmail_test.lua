-- Mail.lua and Ledger.lua: mail sent to one of your own characters is recorded (items, money, cash on
-- delivery) once the server takes it, and its gold is a transfer in the ledger on both sides. Mail to
-- anyone else records nothing, and no name is ever written.

-- As the client's: the hook runs after the original with the same arguments.
function hooksecurefunc(name, hook)
	local orig = _G[name]
	_G[name] = function(...)
		orig(...)
		hook(...)
	end
end

local clock, purse = 100, 0
function GetTime() return clock end
function GetMoney() return purse end

-- The send frame: its attachments, money and cash on delivery, cleared once the server takes the mail.
local attached, sendMoney, sendCod = {}, 0, 0
function GetSendMailItemLink(i) return attached[i] and attached[i].link end
function GetSendMailItem(i)
	local a = attached[i]
	if a then
		return "x", a.id, nil, a.count, 1
	end
end
function GetSendMailMoney() return sendMoney end
function GetSendMailCOD() return sendCod end
function SendMail() end

-- The inbox: sender, subject, money, flags and invoice type of each mail; a player's mail can be answered.
local inbox = {}
function GetInboxHeaderInfo(i)
	local m = inbox[i]
	return nil, nil, m.sender, m.subject, m.money, 0, 20, 0, false, false, false, m.canReply ~= false, m.isGM or false
end
function GetInboxInvoiceInfo(i)
	return inbox[i].invoice
end
function TakeInboxMoney() end
function AutoLootMailItem() end

local me = { ref = 1, name = "Ann", realm = "Argent Dawn" }
local save = { characters = {
	["Player-1-a"] = me,
	["Player-1-b"] = { ref = 2, name = "Bankalt", realm = "Argent Dawn" },
	["Player-2-c"] = { ref = 3, name = "Faraway", realm = "Silvermoon" },
} }
local handlers, rows = {}, {}
local ns = {
	on = function(event, _, fn)
		handlers[event] = handlers[event] or {}
		table.insert(handlers[event], fn)
	end,
	after = function() end,
	module = function() end,
	safely = function(_, fn, ...)
		return fn(...)
	end,
	me = function() return me end,
	db = function() return save end,
	now = function() return 1792517535 end,
	tornDown = function() return false end,
	catalogueItem = function() end,
	record = function(stream, row)
		rows[#rows + 1] = { stream = stream, row = row }
	end,
}
local function fire(event, ...)
	for _, fn in ipairs(handlers[event] or {}) do
		fn(...)
	end
end
loadEncode(ns)
assert(load(SOURCES["DataFormat.lua"], "@DataFormat.lua"))("GoldForever", ns)
assert(load(SOURCES["Ledger.lua"], "@Ledger.lua"))("GoldForever", ns)
assert(load(SOURCES["Mail.lua"], "@Mail.lua"))("GoldForever", ns)

-- The rows of a stream written since the last look, as "column=value" in the given columns' order.
local function written(stream, columns)
	local out = {}
	for _, r in ipairs(rows) do
		if r.stream == stream then
			local parts = {}
			for _, c in ipairs(columns) do
				parts[#parts + 1] = c .. "=" .. tostring(r.row[c])
			end
			out[#out + 1] = table.concat(parts, " ")
		end
	end
	rows = {}
	return table.concat(out, "; ")
end
local MAIL = { "char", "to", "items", "money", "cod" }
local MONEY = { "delta", "ctx" }

local function spend(amount)
	purse = purse - amount
	fire("PLAYER_MONEY")
end

fire("MAIL_SHOW")
purse = 5000000
fire("PLAYER_MONEY") -- the purse the changes are measured from

-- Items and gold to your bank alt: recorded once the server takes it, its gold a transfer and the
-- postage spent at the mailbox.
attached = {
	{ link = "|Hitem:2589::::::::30|h[Linen Cloth]|h", id = 2589, count = 20 },
	[3] = { link = "|Hitem:2589::::::::30|h[Linen Cloth]|h", id = 2589, count = 7 },
	[4] = { link = "|Hitem:14047::::::::30|h[Runecloth]|h", id = 14047, count = 3 },
}
sendMoney = 1000000
SendMail("Bankalt", "stuff", "")
eq(written("mail", MAIL), "", "nothing before the server takes the mail")
spend(1000000 + 60)
eq(written("money", MONEY), "delta=-1000000 ctx=mail+transfer; delta=-60 ctx=mail", "the gold sent is a transfer, the postage is mail")
attached, sendMoney = {}, 0
fire("MAIL_SEND_SUCCESS")
eq(written("mail", MAIL), "char=1 to=2 items=14047*3+2589*27 money=1000000 cod=nil", "the mail to your bank alt, its items and gold")

-- The server's answer may come before the money moves.
sendMoney = 2500
SendMail("bankalt-ArgentDawn", "", "")
fire("MAIL_SEND_SUCCESS")
eq(written("mail", MAIL), "char=1 to=2 items=nil money=2500 cod=nil", "your character named with its realm, any case")
spend(2500 + 30)
eq(written("money", MONEY), "delta=-2500 ctx=mail+transfer; delta=-30 ctx=mail", "the transfer is tagged after the answer too")

-- Cash on delivery to your own character: recorded; no gold moves.
sendMoney, attached, sendCod = 0, { { link = "|Hitem:14047::::::::30|h[Runecloth]|h", id = 14047, count = 1 } }, 900
SendMail("Bankalt", "", "")
fire("MAIL_SEND_SUCCESS")
eq(written("mail", MAIL), "char=1 to=2 items=14047*1 money=nil cod=900", "cash on delivery recorded")
attached, sendCod = {}, 0

-- A send that fails records nothing, and its gold is no transfer.
sendMoney = 7000
SendMail("Bankalt", "", "")
fire("MAIL_FAILED")
eq(written("mail", MAIL), "", "a failed send records nothing")
spend(7000)
eq(written("money", MONEY), "delta=-7000 ctx=mail", "and leaves no transfer to tag the next change")

-- Mail to anyone else: nothing about them, and its gold is spent at the mailbox as before.
for _, recipient in ipairs({ "Stranger", "Faraway", "Bankalt-Silvermoon", "Ann" }) do
	sendMoney = 400
	attached = { { link = "|Hitem:2589::::::::30|h[Linen Cloth]|h", id = 2589, count = 1 } }
	SendMail(recipient, "", "")
	fire("MAIL_SEND_SUCCESS")
	eq(written("mail", MAIL), "", "nothing recorded for mail to " .. recipient)
	spend(430)
	eq(written("money", MONEY), "delta=-430 ctx=mail", "mail to " .. recipient .. " is no transfer")
end
sendMoney, attached = 0, {}

-- The receiving side: gold taken from your own character's mail is a transfer; another's is not.
inbox = {
	{ sender = "Bankalt", subject = "gold", money = 300000 },
	{ sender = "Stranger", subject = "gold", money = 5000 },
}
TakeInboxMoney(1)
spend(-300000)
eq(written("money", MONEY), "delta=300000 ctx=mail+transfer", "gold from your own character is a transfer")
AutoLootMailItem(2)
spend(-5000)
eq(written("money", MONEY), "delta=5000 ctx=mail+player", "gold from another player is a player's mail")
AutoLootMailItem(1)
spend(-300000)
eq(written("money", MONEY), "delta=300000 ctx=mail+transfer", "taken with Open All too")

-- Gold sent waits for gold to leave: a rise meanwhile is not it.
sendMoney = 1000
SendMail("Bankalt", "", "")
fire("MAIL_SEND_SUCCESS")
written("mail", MAIL)
sendMoney = 0
AutoLootMailItem(2)
spend(-5000)
eq(written("money", MONEY), "delta=5000 ctx=mail+player", "a rise is not the gold sent")
spend(1030)
eq(written("money", MONEY), "delta=-1000 ctx=mail+transfer; delta=-30 ctx=mail", "the fall that follows is")

-- An expected transfer the money never matched is forgotten after a while.
TakeInboxMoney(1)
clock = clock + 60
spend(-300000)
eq(written("money", MONEY), "delta=300000 ctx=mail", "a transfer expected long ago tags nothing")

-- Each kind of mail its gold is taken from, from the invoice type, sender, subject and flags.
local function taken(mail)
	inbox[9] = mail
	AutoLootMailItem(9)
	spend(-mail.money)
	return written("money", MONEY)
end
local HOUSE = "Alliance Auction House"
eq(taken({ sender = HOUSE, subject = "Auction successful: Wool Cloth", money = 1925, canReply = false, invoice = "seller" }),
	"delta=1925 ctx=mail+sale", "an auction house sale")
eq(taken({ sender = HOUSE, subject = "Outbid on Linen Cloth", money = 5000, canReply = false }),
	"delta=5000 ctx=mail+outbid", "a bid given back: outbid")
eq(taken({ sender = HOUSE, subject = "Auction canceled: Linen Cloth", money = 5000, canReply = false }),
	"delta=5000 ctx=mail+outbid", "a bid given back: the auction cancelled")
eq(taken({ sender = HOUSE, subject = "Auction won: Ore", money = 40, canReply = false, invoice = "buyer" }),
	"delta=40 ctx=mail+auction", "other auction house mail with gold, by its invoice")
eq(taken({ sender = "Auktionshaus", subject = "Gewonnen: Erz", money = 40, canReply = false, invoice = "buyer" }),
	"delta=40 ctx=mail+auction", "an invoice alone says auction house, whatever the subject's language")
eq(taken({ sender = HOUSE, subject = "Auction expired: Ore", money = 40, canReply = false }),
	"delta=40 ctx=mail+auction", "other auction house mail with gold, by its subject")
eq(taken({ sender = "Thaddeus Webb", subject = "Your reward", money = 26340, canReply = false }),
	"delta=26340 ctx=mail+npc", "sent by an NPC or the game")
eq(taken({ sender = "Gamemaster", subject = "Outbid on Ore", money = 100, canReply = true, isGM = true }),
	"delta=100 ctx=mail+npc", "sent by a GM, whatever its subject")
eq(taken({ sender = "Mallory", subject = "Auction successful: Free gold", money = 700 }),
	"delta=700 ctx=mail+player", "a player's letter titled like the auction house's is a player's")
eq(taken({ sender = "Bankalt", subject = "Outbid on Ore", money = 900 }),
	"delta=900 ctx=mail+transfer", "your own character's gold stays a transfer")
eq(taken({ sender = "Who", subject = "?", money = 300, canReply = "unknown" }),
	"delta=300 ctx=mail+player", "an answerable mail is a player's")
inbox[9] = { sender = nil, subject = nil, money = 300 }
GetInboxHeaderInfo = (function(orig)
	return function(i)
		if i == 9 then
			return nil, nil, nil, nil, 300
		end
		return orig(i)
	end
end)(GetInboxHeaderInfo)
AutoLootMailItem(9)
spend(-300)
eq(written("money", MONEY), "delta=300 ctx=mail", "plain mail when the kind can't be told")

-- Taken together, each rise finds its own mail: the exact amount before a smaller one.
inbox[9] = nil
inbox[10] = { sender = "Stranger", subject = "hi", money = 300 }
inbox[11] = { sender = HOUSE, subject = "Auction successful: Ore", money = 500, canReply = false, invoice = "seller" }
TakeInboxMoney(10)
TakeInboxMoney(11)
spend(-500)
spend(-300)
eq(written("money", MONEY), "delta=500 ctx=mail+sale; delta=300 ctx=mail+player", "each rise its own mail's kind")

-- Two sales taken quickly, their gold in one rise (the client's purse moved twice before the first
-- PLAYER_MONEY was handled): each mail's gold is its own row, both tagged sale.
inbox[13] = { sender = HOUSE, subject = "Auction successful: Ore", money = 30000, canReply = false, invoice = "seller" }
inbox[14] = { sender = HOUSE, subject = "Auction successful: Wool Cloth", money = 11500, canReply = false, invoice = "seller" }
TakeInboxMoney(13)
TakeInboxMoney(14)
spend(-41500)
eq(written("money", MONEY), "delta=30000 ctx=mail+sale; delta=11500 ctx=mail+sale", "a rise holding two sales is two sales")
inbox[13].money, inbox[14].money = 11500, 30000
AutoLootMailItem(13)
AutoLootMailItem(14)
spend(-41500)
eq(written("money", MONEY), "delta=11500 ctx=mail+sale; delta=30000 ctx=mail+sale", "in the order taken, whatever the sizes")
TakeInboxMoney(13)
spend(-11520)
eq(written("money", MONEY), "delta=11500 ctx=mail+sale; delta=20 ctx=mail", "the rest of a rise with no mail of its own is plain mail")

-- No name or subject of another player's mail is kept: only the kind, in the money row.
local function holds(t, text, seen)
	seen = seen or {}
	if seen[t] then
		return false
	end
	seen[t] = true
	for k, v in pairs(t) do
		if (type(v) == "string" and v:find(text, 1, true)) or (type(k) == "string" and k:find(text, 1, true))
			or (type(v) == "table" and holds(v, text, seen)) then
			return true
		end
	end
	return false
end
inbox[12] = { sender = "Secretname", subject = "Secretsubject", money = 77 }
AutoLootMailItem(12)
spend(-77)
eq(written("money", MONEY), "delta=77 ctx=mail+player", "the kind is kept")
eq(tostring(holds(save, "Secret")), "false", "no sender or subject in the save")

-- Your characters on your other WoW accounts, from the companion's data file (DataFormat.lua): mail to one
-- on your realm is your own mail, its recipient named as on the list, "Name-Realm".
GoldForever_Prices = { v = 1, at = 1, markets = {}, characters = {
	{ realm = "Argent Dawn", name = "Otheralt" },
	{ realm = "Argent Dawn", name = "Bankalt" },
	{ realm = "Argent Dawn", name = "Ann" },
	{ realm = "Silvermoon", name = "Elsewhere" },
	{ realm = "Argent Dawn", name = "Odd,one" },
	{ realm = "Argent Dawn" },
	{ realm = "Argent Dawn", name = 7 },
	42,
} }
sendMoney = 5000
SendMail("Otheralt", "", "")
fire("MAIL_SEND_SUCCESS")
eq(written("mail", MAIL), "char=1 to=Otheralt-Argent Dawn items=nil money=5000 cod=nil", "a character only on the list, as the list names it")
spend(5000 + 30)
eq(written("money", MONEY), "delta=-5000 ctx=mail+transfer; delta=-30 ctx=mail", "its gold is a transfer")
SendMail("OTHERALT-argentdawn", "", "")
fire("MAIL_SEND_SUCCESS")
eq(written("mail", MAIL), "char=1 to=Otheralt-Argent Dawn items=nil money=5000 cod=nil", "matched in any case, without spaces")
spend(5000 + 30)
written("money", MONEY)
SendMail("Bankalt", "", "")
fire("MAIL_SEND_SUCCESS")
eq(written("mail", MAIL), "char=1 to=2 items=nil money=5000 cod=nil", "a character of this save is its ref, listed or not")
spend(5000 + 30)
written("money", MONEY)
SendMail("Odd,one", "", "")
fire("MAIL_SEND_SUCCESS")
eq(written("mail", MAIL), "char=1 to=Odd\226\128\154one-Argent Dawn items=nil money=5000 cod=nil", "a comma on the list never splits the row")
spend(5000 + 30)
written("money", MONEY)
for _, recipient in ipairs({ "Elsewhere", "Otheralt-Silvermoon", "Ann", "7" }) do
	SendMail(recipient, "", "")
	fire("MAIL_SEND_SUCCESS")
	eq(written("mail", MAIL), "", "nothing recorded for mail to " .. recipient .. " though listed")
	spend(5030)
	eq(written("money", MONEY), "delta=-5030 ctx=mail", "mail to " .. recipient .. " is no transfer")
end
sendMoney = 0
inbox[3] = { sender = "Otheralt", subject = "gold", money = 8000 }
TakeInboxMoney(3)
spend(-8000)
eq(written("money", MONEY), "delta=8000 ctx=mail+transfer", "gold from a character on the list is a transfer")

-- A data file without the list, one whose list is not a table, or none at all: only this save's characters.
for _, file in ipairs({ { v = 1, at = 1, markets = {} }, { v = 1, at = 1, markets = {}, characters = 42 }, false }) do
	GoldForever_Prices = file or nil
	sendMoney = 5000
	SendMail("Otheralt", "", "")
	fire("MAIL_SEND_SUCCESS")
	eq(written("mail", MAIL), "", "no list, no mail to Otheralt recorded")
	spend(5030)
	eq(written("money", MONEY), "delta=-5030 ctx=mail", "no list, no transfer")
	SendMail("Bankalt", "", "")
	fire("MAIL_SEND_SUCCESS")
	eq(written("mail", MAIL), "char=1 to=2 items=nil money=5000 cod=nil", "no list, your bank alt still")
	spend(5030)
	written("money", MONEY)
end
sendMoney = 0

-- Data.lua, as the companion writes it, runs once, as the UI loads: a character it lists after that is
-- your own only after a /reload, and the mail before it is spent at the mailbox, gold and postage together.
local function companionFile(...)
	local rows = {}
	for _, name in ipairs({ ... }) do
		rows[#rows + 1] = '    { realm = "Argent Dawn", name = "' .. name .. '" },\n'
	end
	return "-- Written by the Gold Forever companion and replaced on every refresh: do not edit.\n"
		.. "GoldForever_Prices = {\n  v = 1,\n  at = 1792517000,\n  characters = {\n" .. table.concat(rows) .. "  },\n"
		.. '  markets = {\n    ["retail-EU"] = {\n      [2589] = { 100, 90, 3, 1792516000, 95 },\n    },\n  },\n}\n'
end
local function uiLoads(file)
	assert(load(file, "@Data.lua"))()
end
uiLoads(companionFile("Ann", "Otheralt"))
local onDisk = companionFile("Ann", "Otheralt", "Z\\195\\169ri") -- written after the UI loaded
sendMoney = 100000
SendMail("Z\195\169ri", "", "")
fire("MAIL_SEND_SUCCESS")
eq(written("mail", MAIL), "", "a character listed after the UI loaded is not yet your own")
spend(100030)
eq(written("money", MONEY), "delta=-100030 ctx=mail", "its gold and postage are spent at the mailbox")
uiLoads(onDisk)
SendMail("Z\195\169ri", "", "")
fire("MAIL_SEND_SUCCESS")
eq(written("mail", MAIL), "char=1 to=Z\195\169ri-Argent Dawn items=nil money=100000 cod=nil", "after a /reload it is, its name as the file escapes it")
spend(100030)
eq(written("money", MONEY), "delta=-100000 ctx=mail+transfer; delta=-30 ctx=mail", "and its gold a transfer")
sendMoney = 0

-- On Forever the realm is "" and a character has a surname: the companion's list names it "Name Surname" on
-- realm "". One only on the list is "Name Surname-", its gold a transfer; one in this save is its ref, mailed
-- by its name or with its surname.
ns.forever = true
me.name, me.surname, me.realm = "Main", "Example", ""
save.characters["Player-1-b"] = { ref = 2, name = "Alt", surname = "Example", realm = "" }
GoldForever_Prices = { v = 1, at = 1, markets = {}, characters = {
	{ realm = "", name = "Main Example" },
	{ realm = "", name = "Alt Example" },
	{ realm = "", name = "Alt Elsewhere" },
	{ realm = "", name = "" },
} }
sendMoney = 5000
for _, recipient in ipairs({ "Alt Elsewhere", "alt elsewhere", "Alt Elsewhere-" }) do
	SendMail(recipient, "", "")
	fire("MAIL_SEND_SUCCESS")
	eq(written("mail", MAIL), "char=1 to=Alt Elsewhere- items=nil money=5000 cod=nil", recipient .. " is the full name, no realm after it")
	spend(5030)
	eq(written("money", MONEY), "delta=-5000 ctx=mail+transfer; delta=-30 ctx=mail", "its gold is a transfer")
end
for _, recipient in ipairs({ "Alt Example", "alt example", "Alt" }) do
	SendMail(recipient, "", "")
	fire("MAIL_SEND_SUCCESS")
	eq(written("mail", MAIL), "char=1 to=2 items=nil money=5000 cod=nil", recipient .. " of this save is its ref")
	spend(5030)
	written("money", MONEY)
end
for _, recipient in ipairs({ "Main Example", "Main", "Alt Stranger", " ", "", "-" }) do
	SendMail(recipient, "", "")
	fire("MAIL_SEND_SUCCESS")
	eq(written("mail", MAIL), "", "nothing recorded for mail to '" .. recipient .. "'")
	spend(5030)
	eq(written("money", MONEY), "delta=-5030 ctx=mail", "mail to '" .. recipient .. "' is no transfer")
end
sendMoney = 0
for _, sender in ipairs({ "Alt Elsewhere", "Alt Example" }) do
	inbox[3] = { sender = sender, subject = "gold", money = 8000 }
	TakeInboxMoney(3)
	spend(-8000)
	eq(written("money", MONEY), "delta=8000 ctx=mail+transfer", "gold from " .. sender .. " is a transfer")
end

-- Any other game names its realms: one listed without a realm gets no mail row.
ns.forever = false
sendMoney = 5000
SendMail("Alt Elsewhere", "", "")
fire("MAIL_SEND_SUCCESS")
eq(written("mail", MAIL), "", "no mail row without a realm outside Forever")
spend(5030)
written("money", MONEY)
sendMoney = 0

return checks()
