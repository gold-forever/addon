-- The addon's own textures (uncompressed 32-bit TGA, tools/textures.py and tools/icons.sh) as PNG data
-- URIs, so the preview's page draws them without the game. LuaJIT (its bit library); the PNG is stored
-- uncompressed (deflate's stored blocks).

local bit = require("bit")

local P = {}

local function u32(n)
	return string.char(bit.band(bit.rshift(n, 24), 255), bit.band(bit.rshift(n, 16), 255), bit.band(bit.rshift(n, 8), 255), bit.band(n, 255))
end

local crcTable = {}
for i = 0, 255 do
	local c = i
	for _ = 1, 8 do
		if bit.band(c, 1) == 1 then
			c = bit.bxor(0xEDB88320, bit.rshift(c, 1))
		else
			c = bit.rshift(c, 1)
		end
	end
	crcTable[i] = c
end
local function crc32(s)
	local c = 0xFFFFFFFF
	for i = 1, #s do
		c = bit.bxor(crcTable[bit.band(bit.bxor(c, s:byte(i)), 255)], bit.rshift(c, 8))
	end
	return bit.bxor(c, 0xFFFFFFFF)
end

local function adler32(s)
	local a, b = 1, 0
	for i = 1, #s do
		a = (a + s:byte(i)) % 65521
		b = (b + a) % 65521
	end
	return b * 65536 + a
end

local function chunk(kind, data)
	return u32(#data) .. kind .. data .. u32(bit.tobit(crc32(kind .. data)) % 4294967296)
end

-- zlib of `raw`, in stored blocks of at most 65,535 bytes.
local function stored(raw)
	local out = { "\120\1" }
	local i = 1
	repeat
		local piece = raw:sub(i, i + 65534)
		i = i + #piece
		local last = i > #raw and 1 or 0
		out[#out + 1] = string.char(last, bit.band(#piece, 255), bit.rshift(#piece, 8), bit.band(bit.bnot(#piece), 255), bit.band(bit.rshift(bit.bnot(#piece), 8), 255))
		out[#out + 1] = piece
	until i > #raw
	out[#out + 1] = u32(adler32(raw))
	return table.concat(out)
end

-- A PNG from RGBA rows (width, height, a function giving row y's bytes).
function P.png(width, height, row)
	local rows = {}
	for y = 0, height - 1 do
		rows[#rows + 1] = "\0" .. row(y)
	end
	local header = u32(width) .. u32(height) .. "\8\6\0\0\0"
	return "\137PNG\r\n\26\n" .. chunk("IHDR", header) .. chunk("IDAT", stored(table.concat(rows))) .. chunk("IEND", "")
end

-- An uncompressed 32-bit TGA's pixels as a PNG; nil for anything else.
function P.fromTga(bytes)
	if not bytes or #bytes < 18 then
		return nil
	end
	local idLength, kind, depth, descriptor = bytes:byte(1), bytes:byte(3), bytes:byte(17), bytes:byte(18)
	local width = bytes:byte(13) + bytes:byte(14) * 256
	local height = bytes:byte(15) + bytes:byte(16) * 256
	if kind ~= 2 or depth ~= 32 then
		return nil
	end
	local start = 18 + idLength
	local topFirst = bit.band(descriptor, 0x20) ~= 0
	return P.png(width, height, function(y)
		local src = topFirst and y or (height - 1 - y)
		local at = start + src * width * 4
		local px = {}
		for x = 0, width - 1 do
			local b, g, r, a = bytes:byte(at + x * 4 + 1, at + x * 4 + 4)
			px[#px + 1] = string.char(r, g, b, a)
		end
		return table.concat(px)
	end)
end

local B64 = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/"
function P.base64(s)
	local out = {}
	for i = 1, #s, 3 do
		local a, b, c = s:byte(i, i + 2)
		local n = a * 65536 + (b or 0) * 256 + (c or 0)
		local chars = {}
		for k = 3, 0, -1 do
			local v = bit.band(bit.rshift(n, k * 6), 63)
			chars[#chars + 1] = B64:sub(v + 1, v + 1)
		end
		if not b then
			chars[3], chars[4] = "=", "="
		elseif not c then
			chars[4] = "="
		end
		out[#out + 1] = table.concat(chars)
	end
	return table.concat(out)
end

return P
