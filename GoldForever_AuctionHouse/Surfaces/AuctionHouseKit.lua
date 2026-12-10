-- Gold Forever: Auction House (a concept), what its window shares: the settings, money, item icons and
-- names in their quality's colour, the verdict chip, a table of rows, and the auction panel's own actions
-- (GoldForever_Auctions: post, buy, check and cancel) driven from here, the panel kept out of sight. The
-- concept speaks English only; its texts go through ns.L once the design is kept.
--
-- Kit.Icon is ProfessionsKit's (GoldForever_Professions), which this addon cannot count on being loaded: if
-- the design is kept, both move into the core's UIKit.

local _, ns = ...
local Theme, UI = ns.Theme, ns.UI
local Client = ns.AuctionHouseClient

local Kit = {}
ns.AuctionHouseKit = Kit

-- on: the window (/gf ahwindow); blizzard: the game's own window chosen instead; tab: the page in view;
-- places: where the window was left.
Kit.DEFAULTS = { on = false, blizzard = false, tab = "browse", places = {} }

function Kit.settings()
	return ns.settings("auctionHouse", Kit.DEFAULTS)
end

function Kit.on()
	return Kit.settings().on == true
end

function Kit.place()
	local places = Kit.settings().places
	places.window = places.window or {}
	return places.window
end

function Kit.money(copper)
	return ns.Money.auction(copper)
end

function Kit.tint(hex, text)
	return Theme.escape(hex) .. text .. "|r"
end

function Kit.faint(text)
	return Kit.tint(Theme.color.textFaint, text)
end

-- An item's name in its quality's colour; plain where the quality is unknown.
function Kit.itemName(id)
	local hex = Theme.quality[Client.quality(id) or -1]
	local name = ns.itemName(id)
	return hex and Kit.tint(hex, name) or name
end

-- A verdict (AuctionHouseView.verdict) as a chip's text and colour.
local VERDICT = {
	cheap = { "cheap", "success" },
	fair = { "fair", "textMuted" },
	dear = { "dear", "danger" },
}
function Kit.verdict(v)
	local x = VERDICT[v]
	return x and Kit.tint(Theme.color[x[2]], x[1]) or ""
end

-- An item icon, `size` pixels inside a 1-pixel rim, its edge trimmed as the game's buttons trim it.
function Kit.Icon(parent, size)
	local f = CreateFrame("Frame", nil, parent)
	f:SetSize(size + 2, size + 2)
	f.rim = UI.solid(f, "BACKGROUND", Theme.color.borderStrong)
	f.rim:SetAllPoints()
	f.art = f:CreateTexture(nil, "ARTWORK")
	f.art:SetPoint("TOPLEFT", 1, -1)
	f.art:SetPoint("BOTTOMRIGHT", -1, 1)
	f.art:SetTexCoord(0.08, 0.92, 0.08, 0.92)
	function f:SetIcon(texture)
		self.art:SetTexture(texture)
		self:SetShown(texture ~= nil)
	end
	return f
end

-- A window's title mark (UI.Dialog's) as a game icon; without one, the kit's `fallback` in the accent.
function Kit.mark(f, texture, fallback)
	local mark = f.mark
	if texture then
		mark:SetTexture(texture)
		mark:SetVertexColor(1, 1, 1)
		mark:SetTexCoord(0.08, 0.92, 0.08, 0.92)
		mark:SetSize(20, 20)
	else
		mark:SetTexture(Theme.icon(fallback))
		mark:SetTone("accent")
		mark:SetTexCoord(0, 1, 0, 1)
		mark:SetSize(16, 16)
	end
end

-- A table of rows: a head of column names, then `count` rows of `height`, each an icon and its cells.
-- columns: { { title, width (nil: the rest), align, button = label } }. t:Draw(lines): each line { icon,
-- cells = { text... }, header (a group's name, ruled), chosen, onClick, buttons = { [column] = { label,
-- onClick, enabled } } }; rows past the lines hidden. opts.icon = false: rows without an icon.
local HEAD = 18
function Kit.Table(parent, columns, count, height, opts)
	local room = (opts and opts.icon == false) and 0 or height
	local t = CreateFrame("Frame", nil, parent)
	t:SetHeight(HEAD + count * height)
	local flex = #columns + 1 -- the column without a width, which takes the rest
	for i, c in ipairs(columns) do
		if not c.width then
			flex = i
		end
	end
	-- The cells of a row: those left of the flexible column from the left edge (the first after the icon's
	-- room), those right of it from the right edge, it between.
	local function place(row, room, make)
		local out, x, right = {}, 8, 8
		for i = 1, flex - 1 do
			local cell = make(i, columns[i])
			cell:SetPoint("LEFT", row, "LEFT", x + (i == 1 and room or 0), 0)
			cell:SetWidth(columns[i].width - 8 - (i == 1 and room or 0))
			out[i], x = cell, x + columns[i].width
		end
		for i = #columns, flex + 1, -1 do
			local cell = make(i, columns[i])
			cell:SetPoint("RIGHT", row, "RIGHT", -right, 0)
			cell:SetWidth(columns[i].width - 8)
			out[i], right = cell, right + columns[i].width
		end
		if columns[flex] then
			local cell = make(flex, columns[flex])
			cell:SetPoint("LEFT", row, "LEFT", x + (flex == 1 and room or 0), 0)
			cell:SetPoint("RIGHT", row, "RIGHT", -right, 0)
			out[flex] = cell
		end
		return out
	end
	local head = CreateFrame("Frame", nil, t)
	head:SetPoint("TOPLEFT")
	head:SetPoint("TOPRIGHT")
	head:SetHeight(HEAD)
	place(head, room, function(_, c)
		return UI.Text(head, ns.upper(c.title or ""), { size = "xs", tone = "faint", align = c.align })
	end)
	t.rows = {}
	for i = 1, count do
		local b = CreateFrame("Button", nil, t)
		b:SetHeight(height)
		b:SetPoint("TOPLEFT", 0, -HEAD - (i - 1) * height)
		b:SetPoint("RIGHT", t, "RIGHT")
		b.on = UI.solid(b, "BACKGROUND", Theme.color.info, 0.2)
		b.on:SetAllPoints()
		b.edge = UI.solid(b, "BORDER", Theme.color.info)
		b.edge:SetPoint("TOPLEFT")
		b.edge:SetPoint("BOTTOMLEFT")
		b.edge:SetWidth(2)
		b.group = UI.solid(b, "BACKGROUND", Theme.color.surface)
		b.group:SetAllPoints()
		b.rule = UI.solid(b, "BORDER", Theme.color.border)
		b.rule:SetPoint("TOPLEFT")
		b.rule:SetPoint("TOPRIGHT")
		b.rule:SetHeight(1)
		b.cells = place(b, room, function(k, c)
			if c.button then
				local btn = UI.Button(b, c.button, function()
					local spec = b.line and b.line.buttons and b.line.buttons[k]
					if spec and spec.onClick then
						spec.onClick()
					end
				end, { height = math.min(22, height - 4), width = c.width - 8, kind = c.kind })
				return btn
			end
			local x = UI.Text(b, "", { size = c.size or "sm", align = c.align })
			x:SetWordWrap(false)
			return x
		end)
		b.icon = Kit.Icon(b, height - 6)
		b.icon:SetPoint("LEFT", 6, 0)
		b:SetScript("OnClick", function(self)
			if self.line and self.line.onClick then
				self.line.onClick()
			end
		end)
		t.rows[i] = b
	end
	function t:Draw(lines)
		for i, b in ipairs(self.rows) do
			local line = lines[i]
			b.line = line
			b:SetShown(line ~= nil)
			if line then
				b.group:SetShown(line.header ~= nil)
				b.rule:SetShown(line.header ~= nil)
				b.on:SetShown(line.chosen == true)
				b.edge:SetShown(line.chosen == true)
				b.icon:SetIcon(line.icon)
				for k, c in ipairs(columns) do
					local cell = b.cells[k]
					if c.button then
						local spec = line.buttons and line.buttons[k]
						cell:SetShown(spec ~= nil)
						if spec then
							cell:SetLabel(spec.label or c.button)
							cell:SetEnabled(spec.enabled ~= false)
						end
					elseif line.header then
						cell:SetText(k == 1 and Kit.tint(Theme.color.accent, line.header) or "")
					else
						cell:SetText(line.cells and line.cells[k] or "")
					end
				end
			end
		end
	end
	return t
end

-- The auction panel (GoldForever_Auctions) and one of its pages, built if it was not: out of sight while
-- /gf ah keeps it hidden, and only while this window is turned on (owner's answer, 2026-12-10). nil without
-- the panel's addon.
function Kit.panel(page)
	local api = ns.AuctionPanel
	local p = api and api.panel()
	if not p and api and api.build and Kit.on() then
		p = api.build()
		-- Kept out of sight while ours shows, should /gf ah show it.
		ns.AuctionHouseTakeover.panelAway()
	end
	if p and page then
		p.ensure(page)
	end
	return p
end

-- What the panel's page last said (a post, a purchase, a cancel), "" before anything.
function Kit.note(page)
	local p = Kit.panel()
	local note = p and p[page] and p[page].note
	return note and note:GetText() or ""
end

-- The panel's Sell rows, priced as its Sell tab prices them (the bags read again with `reread`).
function Kit.sellRows(reread)
	local p = Kit.panel("post")
	if not p then
		return {}
	end
	if reread then
		ns.AuctionSell.reread()
	end
	ns.AuctionSell.refresh(p.post)
	return (ns.AuctionPanel.state())
end

-- Posts a Sell row, as the panel's Post button and Space do: the panel's checks, second presses and queue.
function Kit.post(row)
	if not Kit.panel("post") then
		return
	end
	local _, chosen = ns.AuctionPanel.state()
	if row and (not chosen or chosen.key ~= row.key) then
		ns.ah.chosen, ns.ah.armed, ns.ah.confirm = row, nil, nil
	end
	ns.AuctionPanel.post()
end

-- Buys an entry ({ itemId, maxUnit?, pct?, upTo? }) as the panel's Buy next does: the first press chooses
-- and searches it; each press after buys, a commodity in two (a quote, then the confirmation).
function Kit.buy(entry)
	if not Kit.panel("shop") then
		return
	end
	local chosen = ns.ah.shopChosen
	if not chosen or chosen.itemId ~= entry.itemId or chosen.maxUnit ~= entry.maxUnit or chosen.pct ~= entry.pct then
		ns.AuctionPanel.shopChoose(entry)
		return
	end
	ns.AuctionPanel.shopBuy()
end

-- The character's auctions as the panel's Auctions tab last read them, each with the cheapest other listing
-- its check found (`cheapest`, `searched`: its book came back), and whether a check runs.
function Kit.owned()
	local p = Kit.panel("cancel")
	if not p then
		return {}, nil
	end
	ns.AuctionCancel.refresh(p.cancel)
	local owned, checking = ns.AuctionPanel.owned()
	return owned or {}, checking
end

function Kit.checkOwned()
	if Kit.panel("cancel") then
		ns.AuctionPanel.cancelCheck()
	end
end

function Kit.cancelNext()
	if Kit.panel("cancel") then
		ns.AuctionPanel.cancelNext()
	end
end
