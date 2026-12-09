-- Gold Forever: Professions, the levelling path worked out in the game when the companion's file has none
-- (design 018, decision 12): ProfessionsOwnPlan on the player's own prices (the pool's when the companion wrote
-- a prices file, else the newest full scan of the character's market), over several frames, kept until the
-- skill, the rank's cap, the recipes known or the prices change. "professionsPlanned" says when one is ready.
-- Forever only: the shipped catalogue is Forever's.

local _, ns = ...

local Own, Client = ns.ProfessionsOwnPlan, ns.ProfessionsClient
local Encode = ns.Encode
local F = ns.DataFormat.field

local Planning = {}
ns.ProfessionsPlanning = Planning

-- A frame's share of the work (ns.frameSpent): about FRAME_MS, a larger share than the kernel's as the player
-- waits on it; without a profiling timer PAUSES_PER_FRAME skill points. A pause, a skill point planned, is about
-- WORK of the kernel's units, so the budget is looked at at each one.
local FRAME_MS = 6
local PAUSES_PER_FRAME = 4
local WORK = 25

local catalogue -- the shipped catalogue, read once
local plans, kept = {}, 0 -- key -> the plan worked out for it; at most KEEP, then started over
local KEEP = 16
local job -- { key, co } while one is worked out
local inputs -- { version, data } the planner's input on the prices of `version`

-- The prices' version: a new scan or a new prices file changes it.
local function pricesFile()
	return _G[ns.DataFormat.GLOBAL]
end

local function priceVersion(scan)
	local file = pricesFile()
	local pool = type(file) == "table" and file[F.at] or 0
	return string.format("%s:%s:%s", tostring(ns.scanVersion or 0), tostring(scan and scan.t or 0), tostring(pool))
end

-- Whether there are prices to plan on: the own scan of the character's market, or the companion's prices.
local function havePrices(scan)
	return scan ~= nil or ns.Prices.loaded(pricesFile())
end

local function knownOf(recipes)
	local known, n, sum = {}, 0, 0
	for _, r in ipairs(recipes or Client.recipes()) do
		if r.learned then
			known[r.id] = true
			n, sum = n + 1, sum + r.id
		end
	end
	return known, n .. "/" .. sum
end

-- The own scan's listings of `wanted` items: id -> { unit, units, … } by unit price. pause between chunks.
local function listingsOf(scan, wanted, pause)
	local out = {}
	for _, chunk in ipairs(scan and scan.rows or {}) do
		for key, unit, qty in string.gmatch(chunk, "([^,;]+),(%d+),(%d+)[^;]*") do
			local id = Encode.itemId(key)
			if id and wanted[id] then
				local l = out[id] or {}
				l[#l + 1] = { tonumber(unit), tonumber(qty) }
				out[id] = l
			end
		end
		pause()
	end
	for id, l in pairs(out) do
		table.sort(l, function(a, b)
			return a[1] < b[1]
		end)
		local flat = {}
		for _, x in ipairs(l) do
			flat[#flat + 1] = x[1]
			flat[#flat + 1] = x[2]
		end
		out[id] = flat
	end
	return out
end

-- The game's prices as ProfessionsOwnPlan reads them.
local function source(scan, pause)
	local wanted = {}
	for _, r in ipairs(catalogue.recipes) do
		for _, g in ipairs(r.reagents) do
			for _, id in ipairs(g.options or { g.itemId }) do
				wanted[id] = true
			end
		end
	end
	local listings = listingsOf(scan, wanted, pause)
	local me = ns.me()
	return {
		market = ns.price.market,
		soldPerDay = function(id)
			local sold = ns.Prices.supply(id)
			return sold and sold / 7 or nil
		end,
		listed = function(id)
			local _, listed = ns.Prices.supply(id)
			if listed then
				return listed
			end
			local l, n = listings[id], 0
			for i = 2, #(l or {}), 2 do
				n = n + l[i]
			end
			return n
		end,
		listings = function(id)
			return listings[id]
		end,
		cut = ns.price.cut,
		faction = me and string.lower(me.faction or "") or nil,
	}
end

-- One frame's share of the job: resumed until done or the frame's share is spent.
local function step()
	if not job then
		return
	end
	local started, pauses = ns.frameStart(), 0
	job.over = function()
		pauses = pauses + 1
		return ns.frameSpent(started, pauses * WORK, PAUSES_PER_FRAME * WORK, FRAME_MS)
	end
	local ok, err = coroutine.resume(job.co)
	if not ok then
		job = nil
		error(err, 0)
	end
	if coroutine.status(job.co) == "dead" then
		job = nil
		ns.emit("professionsPlanned")
		return
	end
	ns.after(0, "professions", step)
end

local function start(key, prof, known, scan, version)
	local function pause()
		if job and job.over and job.over() then
			coroutine.yield()
		end
	end
	job = { key = key }
	job.co = coroutine.create(function()
		catalogue = catalogue or Own.catalogue(ns.ProfessionsData or {})
		if not inputs or inputs.version ~= version then
			inputs = { version = version, data = Own.data(catalogue, source(scan, pause), pause) }
		end
		if kept >= KEEP then
			plans, kept = {}, 0
		end
		kept = kept + 1
		plans[key] = Own.plan(catalogue, inputs.data, prof.line, { from = prof.skill, cap = prof.cap or prof.skill, known = known },
			time and time() or nil, scan and scan.t or nil, pause) or false
	end)
	step()
end

-- The open profession's own path on `route` ("auction" or "vendor"), worked out in the game; nil and why without
-- one: "noScan" (no prices to plan on), "working" (being worked out; "professionsPlanned" follows), or nil where
-- the addon plans none (retail, a profession not shipped). recipes: the client's (Client.recipes()).
function Planning.route(prof, route, recipes)
	if ns.retail or not prof or not ns.ProfessionsData or not (ns.ProfessionsData.recipes or {})[prof.line] then
		return nil
	end
	local scan = ns.price.latestScan()
	if not havePrices(scan) then
		return nil, "noScan"
	end
	local known, sig = knownOf(recipes)
	local version = priceVersion(scan)
	local key = table.concat({ prof.line, prof.skill, prof.cap or 0, sig, version }, "|")
	local plan = plans[key]
	if plan == nil then
		if not job then
			start(key, prof, known, scan, version)
			plan = plans[key]
		end
		if plan == nil then
			return nil, "working"
		end
	end
	if not plan then
		return nil
	end
	return ns.ProfessionsPath.route(plan, route)
end
