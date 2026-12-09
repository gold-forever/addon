-- The addon's windows outside the game: runs the addon's real Lua on a stand-in client (game.lua,
-- widgets.lua), plays a scenario (scenarios.lua) and writes what it drew to build/preview/<scenario>.json,
-- a self-contained <scenario>.html and, through headless Chrome, <scenario>.png.
--
--   luajit tools/preview/preview.lua [scenario ...]      every scenario when none is named
--
-- Each scenario runs in its own luajit process (a fresh client), then Chrome takes its picture.
-- GF_PREVIEW_CHROME names Chrome's binary; GF_PREVIEW_NO_PNG=1 skips the pictures.

PREVIEW_DIR = (arg[0]:match("^(.*)/[^/]*$") or ".")
-- The repository, absolute: Chrome is handed a file:// URL.
REPO_DIR = io.popen("cd '" .. PREVIEW_DIR .. "/../..' && pwd"):read("*l")
PREVIEW_DIR = REPO_DIR .. "/tools/preview"
local OUT_DIR = REPO_DIR .. "/build/preview"

local function sh(cmd)
	local ok = os.execute(cmd)
	return ok == true or ok == 0
end

local function quote(s)
	return "'" .. tostring(s):gsub("'", "'\\''") .. "'"
end

-- One scenario, in this process: the addon logged in, the scenario played, the drawing written.
local function one(name)
	local G = dofile(PREVIEW_DIR .. "/game.lua")
	local S = dofile(PREVIEW_DIR .. "/scenarios.lua")
	local Render = dofile(PREVIEW_DIR .. "/render.lua")
	local scenario = assert(S[name], "no scenario " .. name)
	local ns = G.login()
	G.seed(ns)
	scenario.play(G, ns)
	G.wait(1)
	G.W.sized()
	G.wait(0.1)
	local errors = {}
	for key, e in pairs(GoldForeverDB and GoldForeverDB.errors or {}) do
		errors[#errors + 1] = key .. ": " .. tostring(e.msg)
	end
	table.sort(errors)
	local drawing = Render.collect(G, name, scenario.title)
	drawing.errors = errors
	Render.write(drawing, OUT_DIR)
	for _, e in ipairs(errors) do
		io.stderr:write("  addon error: ", e, "\n")
	end
	io.write(string.format("%s: %d regions drawn, %d windows\n", name, #drawing.regions, #drawing.windows))
	os.exit(#errors == 0 and #drawing.windows > 0 and 0 or 1)
end

-- Headless Chrome's picture of the page, its window the drawing's size.
local CHROME = os.getenv("GF_PREVIEW_CHROME") or "/Applications/Google Chrome.app/Contents/MacOS/Google Chrome"
local function png(name)
	local size = io.open(OUT_DIR .. "/" .. name .. ".size")
	local w, h = (size and size:read("*a") or "1200x800"):match("(%d+)x(%d+)")
	if size then
		size:close()
	end
	local html = OUT_DIR .. "/" .. name .. ".html"
	local cmd = string.format("%s --headless --disable-gpu --hide-scrollbars --force-device-scale-factor=1 --virtual-time-budget=8000 "
		.. "--window-size=%s,%s --screenshot=%s file://%s >/dev/null 2>&1",
		quote(CHROME), w, h, quote(OUT_DIR .. "/" .. name .. ".png"), html)
	return sh(cmd)
end

local function main(args)
	if args[1] == "--one" then
		return one(args[2])
	end
	local S = dofile(PREVIEW_DIR .. "/scenarios.lua")
	local names = #args > 0 and args or S.ORDER
	sh("mkdir -p " .. quote(OUT_DIR))
	local failed = 0
	local pictures = os.getenv("GF_PREVIEW_NO_PNG") ~= "1" and io.open(CHROME) ~= nil
	if not pictures then
		print("no pictures: " .. (os.getenv("GF_PREVIEW_NO_PNG") == "1" and "GF_PREVIEW_NO_PNG=1" or "no Chrome at " .. CHROME))
	end
	for _, name in ipairs(names) do
		if not S[name] then
			print("no scenario " .. name .. "; there are: " .. table.concat(S.ORDER, ", "))
			failed = failed + 1
		elseif not sh(string.format("%s %s --one %s", quote(arg[-1] or "luajit"), quote(arg[0]), quote(name))) then
			print("✗ " .. name)
			failed = failed + 1
		elseif pictures and not png(name) then
			print("✗ " .. name .. ": no picture")
			failed = failed + 1
		else
			print("✓ " .. name .. " → build/preview/" .. name .. (pictures and ".png" or ".html"))
		end
	end
	os.exit(failed == 0 and 0 or 1)
end

main(arg)
