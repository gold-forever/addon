-- Gold Forever: mail you send to your own characters (the mail stream), so items and gold moved to an
-- alt are known while they travel, and its gold is a transfer in the ledger on both sides (Ledger.lua).
-- Mail to or from anyone else records nothing about them: a recipient or sender is only ever compared
-- with your own characters, never written; gold taken from a mail tags its ledger row with the mail's
-- kind (sale, outbid, auction, npc, player), never a name or subject.

local _, ns = ...
local Encode = ns.Encode

-- A name or realm as a mail address compares: any case, without spaces or dashes.
local function plain(s)
	return string.lower((string.gsub(s or "", "[%s%-]", "")))
end
local function same(a, b)
	return plain(a) == plain(b)
end

-- Whether a name is a saved character's: its name, or on Forever its name and surname ("Name Surname").
local function names(name, c)
	return same(name, c.name) or (c.surname or "") ~= "" and same(name, (c.name or "") .. c.surname)
end

-- Your characters on your other WoW accounts, as the companion's data file lists them (DataFormat.lua);
-- empty without the file or the list.
local function listed()
	local F = ns.DataFormat.field
	local data = _G[ns.DataFormat.GLOBAL]
	local list = type(data) == "table" and data[F.characters]
	return type(list) == "table" and list or {}
end

-- Whether a mail address ("Name" or "Name-Realm") names your other character on this realm, and that
-- character as the mail stream's to: its ref when this save knows it, else "Name-Realm" as the companion's
-- list spells it. Forever names no realm (GetRealmName() is ""), so there it is "Name Surname-"; elsewhere
-- to is nil for one listed without a realm.
local function ownCharacter(address)
	local me = ns.me()
	local name, realm = string.match(type(address) == "string" and address or "", "^([^%-]+)%-?(.*)$")
	if not me or not name or plain(name) == "" or (realm ~= "" and not same(realm, me.realm)) or names(name, me) then
		return false
	end
	for _, c in pairs(ns.db().characters) do
		if c ~= me and c.ref and names(name, c) and same(c.realm, me.realm) then
			return true, c.ref
		end
	end
	local F = ns.DataFormat.field
	for _, c in ipairs(listed()) do
		local cName, cRealm = type(c) == "table" and c[F.name], type(c) == "table" and c[F.realm]
		if type(cName) == "string" and type(cRealm) == "string" and same(cName, name) and same(cRealm, me.realm) then
			return true, (ns.forever or plain(cRealm) ~= "") and Encode.text(cName .. "-" .. cRealm) or nil
		end
	end
	return false
end

-- Sending ------------------------------------------------------------------------------------------

-- The mail to your own character the server has not answered yet: { to, items, money, cod }; without a to
-- its gold is still a transfer, but no mail row is written.
local sending

local function attachments()
	local counts = {}
	for i = 1, ATTACHMENTS_MAX_SEND or 12 do
		local key = Encode.itemKey(GetSendMailItemLink(i))
		if key then
			local count = select(4, GetSendMailItem(i))
			counts[key] = (counts[key] or 0) + (count or 1)
			ns.catalogueItem(key)
		end
	end
	return next(counts) and Encode.items(counts) or nil
end

local function positive(n)
	return (n or 0) > 0 and n or nil
end

-- Read as SendMail is called: the send frame still holds the mail until the server answers.
local function send(recipient)
	sending = nil
	local own, to = ownCharacter(recipient)
	if not own then
		return
	end
	sending = { to = to, items = attachments(), money = positive(GetSendMailMoney()), cod = positive(GetSendMailCOD()) }
	if sending.money then
		ns.expectTransfer(-sending.money)
	end
end

if SendMail and GetSendMailItemLink then
	hooksecurefunc("SendMail", function(recipient)
		ns.safely("mail", send, recipient)
	end)
end

ns.on("MAIL_SEND_SUCCESS", "mail", function()
	local me = ns.me()
	if sending and sending.to and me then
		ns.record("mail", { t = ns.now(), char = me.ref, to = sending.to, items = sending.items, money = sending.money, cod = sending.cod })
	end
	sending = nil
end)

ns.on("MAIL_FAILED", "mail", function()
	if sending and sending.money then
		ns.forgetTransfer(-sending.money)
	end
	sending = nil
end)

-- Receiving ----------------------------------------------------------------------------------------

-- Whether a subject is one of the client's subject formats ("Outbid on %s"), %s standing for anything; a
-- format the client lacks (false) is none.
local function worded(subject, formats)
	if type(subject) ~= "string" then
		return false
	end
	for _, f in ipairs(formats) do
		local escaped = f and string.gsub(f, "([%(%)%.%+%-%*%?%[%]%^%$%%])", "%%%1")
		if escaped and string.find(subject, "^" .. string.gsub(escaped, "%%%%s", ".+") .. "$") then
			return true
		end
	end
	return false
end

-- The auction house's subjects: for a bid given back (outbid, or the auction cancelled), and the rest.
local function returnedBid()
	return { AUCTION_OUTBID_MAIL_SUBJECT or false, AUCTION_REMOVED_MAIL_SUBJECT or false }
end
local function otherAuction()
	return {
		AUCTION_SOLD_MAIL_SUBJECT or false,
		AUCTION_EXPIRED_MAIL_SUBJECT or false,
		AUCTION_WON_MAIL_SUBJECT or false,
	}
end

-- What kind of mail a mail with gold is, as its ledger tag, from what the client gives for it: its
-- invoice type, sender, subject and flags; nil when that can't be told. Only the kind leaves here.
local function kind(index)
	local _, _, sender, subject, _, _, _, _, _, _, _, canReply, isGM = GetInboxHeaderInfo(index)
	if ownCharacter(sender) then
		return "transfer"
	end
	local invoice = GetInboxInvoiceInfo and GetInboxInvoiceInfo(index)
	if invoice == "seller" then
		return "sale"
	end
	local fromHouse = canReply == false and not isGM
	if fromHouse and worded(subject, returnedBid()) then
		return "outbid"
	end
	if invoice or (fromHouse and worded(subject, otherAuction())) then
		return "auction"
	end
	if isGM or canReply == false then
		return "npc"
	end
	if canReply then
		return "player"
	end
end

-- Gold taken from a mail: the ledger's next rise of that much is tagged with the mail's kind.
local function take(index)
	local money = select(5, GetInboxHeaderInfo(index))
	local tag = positive(money) and kind(index)
	if tag then
		ns.expectMailMoney(money, tag)
	end
end

for _, name in ipairs({ "TakeInboxMoney", "AutoLootMailItem" }) do
	if _G[name] and GetInboxHeaderInfo then
		hooksecurefunc(name, function(index)
			ns.safely("mail", take, index)
		end)
	end
end
