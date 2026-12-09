-- The version and the files, the same everywhere (review A-12): Core.lua's VERSION and every TOC's
-- "## Version", and each addon's three TOCs' files, the same list in the same order, each one there. The
-- release (addon-release.yml) checks the version against the tag. The auction house panel and the profession
-- window are addons of their own, GoldForever_Auctions and GoldForever_Professions, which the core loads on
-- demand: their TOCs say so and mirror the core's. So does GoldForever_AuctionHouse, the auction house window
-- (a concept), loaded at the auction house while it is on.

local version = SOURCES["Core.lua"]:match('\nlocal VERSION = "([^"]+)"')
eq(type(version), "string", "Core.lua has a VERSION")

local function files(toc)
	local out = {}
	for line in (toc .. "\n"):gmatch("([^\n]*)\n") do
		line = line:gsub("\r$", ""):match("^%s*(.-)%s*$")
		if line ~= "" and not line:find("^#") then
			out[#out + 1] = line
		end
	end
	return out
end

local function field(toc, name)
	return toc:match("\n## " .. name .. ": *([^\r\n]+)") or toc:match("^## " .. name .. ": *([^\r\n]+)")
end

local FLAVOURS = { "", "_Mainline", "_Forever" }
local listed = {}
for _, addon in ipairs({ "GoldForever", "GoldForever_Auctions", "GoldForever_Professions", "GoldForever_AuctionHouse" }) do
	local first = files(TOCS[addon .. ".toc"])
	for _, flavour in ipairs(FLAVOURS) do
		local name = addon .. flavour .. ".toc"
		local toc = TOCS[name]
		eq(type(toc), "string", name .. " is there")
		eq(field(toc, "Version"), version, name .. "'s version is Core.lua's")
		local list = files(toc)
		eq(table.concat(list, "\n"), table.concat(first, "\n"), name .. " lists " .. addon .. ".toc's files, in its order")
		for _, file in ipairs(list) do
			eq(FILES[addon .. "\\" .. file], true, name .. " lists " .. file .. ", which is in " .. addon .. "/")
		end
	end
	for _, file in ipairs(first) do
		listed[addon .. "\\" .. file] = true
	end
end

-- Loaded on demand, after the core, for the same clients; the first file links each to the core's namespace.
local FIRST = { GoldForever_Auctions = "Kernel\\Namespace.lua", GoldForever_Professions = "Kernel\\ProfessionsNamespace.lua",
	GoldForever_AuctionHouse = "Kernel\\AuctionHouseNamespace.lua" }
for addon, first in pairs(FIRST) do
	for _, flavour in ipairs(FLAVOURS) do
		local name = addon .. flavour .. ".toc"
		local toc = TOCS[name]
		eq(field(toc, "LoadOnDemand"), "1", name .. " loads on demand")
		eq(field(toc, "Dependencies"), "GoldForever", name .. " needs the core")
		eq(field(toc, "Interface"), field(TOCS["GoldForever" .. flavour .. ".toc"], "Interface"), name .. "'s interface is the core's")
	end
	eq(files(TOCS[addon .. ".toc"])[1], first, addon .. "'s first file links it to the core's namespace")
end

-- Every addon file is in its addon's TOCs: one left out is never loaded.
for name in pairs(SOURCES) do
	eq(listed[ADDON[name] .. "\\" .. PATHS[name]], true, name .. " is in " .. ADDON[name] .. "'s TOCs")
end
return checks()
