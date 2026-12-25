-- TEXT RUNTIME (v1)
-- The letters, their layout in the text box and the drawing of the digital style.
-- Bally writing needs no script in the map, it consists of real objects.

ToolkitText = {}

local DRAW_DISTANCE = 500 -- m, nothing is drawn further away than this
local PIXELS = 8          -- pixels per unit, a letter is 10 units high
local GLOW = 3.5          -- how many units the glow reaches
local LETTER_GAP, SPACE = 2.4, 4
local LINE_GAP, STACK_GAP, COLUMN_GAP = 4.5, 3, 4.5

-- Polylines "x,y x,y ...", separated by ; A dot in front means: just a dot. Width mostly 6, height 10
local GLYPHS = {
	A = "0,0 3,10 6,0;1.1,3.6 4.9,3.6",
	B = "0,0 0,10 4,10 6,7.7 4,5.2 0,5.2;4,5.2 6,2.6 4,0 0,0",
	C = "6,8 4.2,10 1.8,10 0,8 0,2 1.8,0 4.2,0 6,2",
	D = "0,0 0,10 3.5,10 6,7.5 6,2.5 3.5,0 0,0",
	E = "6,10 0,10 0,0 6,0;0,5.2 4.8,5.2",
	F = "6,10 0,10 0,0;0,5.2 4.8,5.2",
	G = "6,8 4.2,10 1.8,10 0,8 0,2 1.8,0 4.2,0 6,2 6,4.8 3.5,4.8",
	H = "0,0 0,10;6,0 6,10;0,5 6,5",
	I = "0,0 0,10",
	J = "5,10 5,2.5 2.7,0 0,2",
	K = "0,0 0,10;6,10 0,4.2;2,6.1 6,0",
	L = "0,10 0,0 5.5,0",
	M = "0,0 0,10 3.5,4.5 7,10 7,0",
	N = "0,0 0,10 6,0 6,10",
	O = "1.8,0 0,2 0,8 1.8,10 4.2,10 6,8 6,2 4.2,0 1.8,0",
	P = "0,0 0,10 4,10 6,7.5 4,4.8 0,4.8",
	Q = "1.8,0 0,2 0,8 1.8,10 4.2,10 6,8 6,2 4.2,0 1.8,0;3.4,3 6.4,-0.6",
	R = "0,0 0,10 4,10 6,7.5 4,4.8 0,4.8;3.2,4.8 6,0",
	S = "6,8 4.2,10 1.8,10 0,7.7 1.8,5.3 4.2,4.7 6,2.3 4.2,0 1.8,0 0,2",
	T = "0,10 6.4,10;3.2,10 3.2,0",
	U = "0,10 0,2 1.8,0 4.2,0 6,2 6,10",
	V = "0,10 3.2,0 6.4,10",
	W = "0,10 2.2,0 4.4,8 6.6,0 8.8,10",
	X = "0,0 6,10;0,10 6,0",
	Y = "0,10 3.2,5 6.4,10;3.2,5 3.2,0",
	Z = "0,10 6,10 0,0 6,0",
	["0"] = "1.8,0 0,2.4 0,7.6 1.8,10 3.4,10 5.2,7.6 5.2,2.4 3.4,0 1.8,0",
	["1"] = "0,7.8 2.4,10 2.4,0",
	["2"] = "0,8 1.8,10 4.2,10 6,8 6,6.2 0,0 6,0",
	["3"] = "0,8.2 1.8,10 4.2,10 6,7.6 4,5.2 2,5.2;4,5.2 6,2.4 4.2,0 1.8,0 0,1.8",
	["4"] = "4.6,0 4.6,10 0,3 6.2,3",
	["5"] = "5.6,10 0,10 0,5.8 3.8,5.8 6,3.8 6,2 4,0 1.8,0 0,1.8",
	["6"] = "5.4,10 2.6,10 0,6.5 0,2 1.8,0 4.2,0 6,2 6,3.8 4.2,5.8 0.2,5.8",
	["7"] = "0,10 6,10 2,0",
	["8"] = "4.2,5.3 1.8,5.3 0,7.6 1.8,10 4.2,10 6,7.6 4.2,5.3 6,2.7 4.2,0 1.8,0 0,2.7 1.8,5.3",
	["9"] = "0.6,0 3.4,0 6,3.5 6,8 4.2,10 1.8,10 0,8 0,6.2 1.8,4.2 5.8,4.2",
	["+"] = "0,5 6,5;3,2 3,8",
	["-"] = "0,5 4.5,5",
	["="] = "0,6.5 5,6.5;0,3.5 5,3.5",
	["*"] = "0,5 5,5;1.2,2.8 3.8,7.2;3.8,2.8 1.2,7.2",
	["/"] = "0,0 5,10",
	["!"] = "0.6,10 0.6,3.2;.0.6,0.6",
	["?"] = "0,8 1.8,10 4.2,10 6,8 6,6.6 3,4.6 3,3;.3,0.6",
	["."] = ".0.6,0.6",
	[","] = "1,1.4 0,-1.4",
	[":"] = ".0.6,6.6;.0.6,1.6",
	["'"] = "0,10 0,7",
	["#"] = "1.2,0 2.4,10;3.8,0 5,10;0,3.2 5.6,3.2;0.6,6.8 6.2,6.8",
	["("] = "2.4,11 0,8 0,2 2.4,-1",
	[")"] = "0,11 2.4,8 2.4,2 0,-1",
	["%"] = "0,0 6,10;.1,8.4;.5,1.6",
	["&"] = "6,0 1,7.4 1.8,10 3.8,10 4.2,7.6 0,3 0,1.6 1.8,0 3.6,0 6,3.4",
	-- Arrows
	["<"] = "8,5 0,5;3.2,8.2 0,5 3.2,1.8",
	[">"] = "0,5 8,5;4.8,8.2 8,5 4.8,1.8",
	["^"] = "3.2,0 3.2,10;0,6.8 3.2,10 6.4,6.8",
	["_"] = "3.2,10 3.2,0;0,3.2 3.2,0 6.4,3.2",
	-- Space key, written as [] in the text
	["\1"] = "0,2.5 0,7.5 14,7.5 14,2.5 0,2.5",
}

-- More fonts. What is missing here comes from the standard font.
-- ~x,y = corner of a curve that goes from the point before to the point after it
local ROUND = {
	B = "0,0 0,10 3.4,10 ~5.8,10 5.8,7.65 ~5.8,5.3 3.4,5.3 0,5.3;3.4,5.3 ~6.2,5.3 6.2,2.65 ~6.2,0 3.4,0 0,0",
	C = "6,7.7 ~5.6,10 3.2,10 ~0,10 0,6.5 0,3.5 ~0,0 3.2,0 ~5.6,0 6,2.3",
	D = "0,0 0,10 2.2,10 ~6,10 6,5 ~6,0 2.2,0 0,0",
	G = "6,7.7 ~5.6,10 3.2,10 ~0,10 0,6.5 0,3.5 ~0,0 3.1,0 ~6,0 6,3 6,4.8 3.5,4.8",
	J = "5,10 5,2.6 ~5,0 2.5,0 ~0,0 0,2.4",
	O = "3,0 ~0,0 0,3.4 0,6.6 ~0,10 3,10 ~6,10 6,6.6 6,3.4 ~6,0 3,0",
	P = "0,0 0,10 3.3,10 ~6,10 6,7.35 ~6,4.7 3.3,4.7 0,4.7",
	Q = "3,0 ~0,0 0,3.4 0,6.6 ~0,10 3,10 ~6,10 6,6.6 6,3.4 ~6,0 3,0;3.6,3 6.4,-0.6",
	R = "0,0 0,10 3.3,10 ~6,10 6,7.35 ~6,4.7 3.3,4.7 0,4.7;3,4.7 6,0",
	S = "5.8,7.9 ~5.4,10 3,10 ~0.2,10 0.2,7.6 ~0.2,5.6 3,5.1 ~6,4.6 6,2.6 ~6,0 3,0 ~0.4,0 0,2.2",
	U = "0,10 0,3 ~0,0 3,0 ~6,0 6,3 6,10",
	["0"] = "2.6,0 ~0,0 0,3.2 0,6.8 ~0,10 2.6,10 ~5.2,10 5.2,6.8 5.2,3.2 ~5.2,0 2.6,0",
	["2"] = "0,7.6 ~0.2,10 3,10 ~6,10 6,7.3 ~6,5.8 4.5,4.4 0,0 6,0",
	["3"] = "0.2,8.1 ~0.7,10 3,10 ~5.7,10 5.7,7.65 ~5.7,5.3 3,5.3 2,5.3;3,5.3 ~6,5.3 6,2.65 ~6,0 3,0 ~0.4,0 0,2.1",
	["5"] = "5.6,10 0.4,10 0.2,5.4 3,6 ~6,6 6,3 ~6,0 3,0 ~0.6,0 0,1.9",
	["6"] = "5.2,10 ~0,8.8 0,3 ~0,0 3,0 ~6,0 6,3 ~6,6 3,6 ~0,6 0,3",
	["8"] = "3,5.3 ~0.3,5.3 0.3,7.65 ~0.3,10 3,10 ~5.7,10 5.7,7.65 ~5.7,5.3 3,5.3 ~6,5.3 6,2.65 ~6,0 3,0 ~0,0 0,2.65 ~0,5.3 3,5.3",
	["9"] = "0.8,0 ~6,1.2 6,7 ~6,10 3,10 ~0,10 0,7 ~0,4 3,4 ~6,4 6,7",
	["?"] = "0,7.6 ~0.2,10 3,10 ~6,10 6,7.3 ~6,5.2 3,4.8 3,3;.3,0.6",
	["("] = "2.4,11 ~0,9 0,5 ~0,1 2.4,-1",
	[")"] = "0,11 ~2.4,9 2.4,5 ~2.4,1 0,-1",
}
local EDGY = {
	A = "0,0 0,10 6,10 6,0;0,4.8 6,4.8",
	B = "0,0 0,10 5,10 5,5.3;0,5.3 6,5.3 6,0 0,0",
	C = "6,10 0,10 0,0 6,0",
	D = "0,0 0,10 4,10 6,8 6,2 4,0 0,0",
	G = "6,10 0,10 0,0 6,0 6,4.8 3.2,4.8",
	J = "5.5,10 5.5,0 0,0 0,3",
	O = "0,0 0,10 6,10 6,0 0,0",
	P = "0,0 0,10 6,10 6,4.8 0,4.8",
	Q = "0,0 0,10 6,10 6,0 0,0;3.8,2.6 7,-1",
	R = "0,0 0,10 6,10 6,4.8 0,4.8;2.4,4.8 6,0",
	S = "6,10 0,10 0,5 6,5 6,0 0,0",
	U = "0,10 0,0 6,0 6,10",
	W = "0,10 0,0 8,0 8,10;4,0 4,6.5",
	Y = "0,10 0,5 6,5 6,10;3,5 3,0",
	["0"] = "0,0 0,10 5.2,10 5.2,0 0,0",
	["2"] = "0,10 6,10 6,5 0,5 0,0 6,0",
	["3"] = "0,10 6,10 6,0 0,0;1.2,5 6,5",
	["4"] = "0,10 0,4.6 6,4.6;6,10 6,0",
	["5"] = "6,10 0,10 0,5 6,5 6,0 0,0",
	["6"] = "6,10 0,10 0,0 6,0 6,5 0,5",
	["7"] = "0,10 6,10 6,0",
	["8"] = "0,0 0,10 6,10 6,0 0,0;0,5 6,5",
	["9"] = "0,0 6,0 6,10 0,10 0,5 6,5",
	["?"] = "0,10 6,10 6,5 3,5 3,3;.3,0.6",
	["("] = "2,11 0,11 0,-1 2,-1",
	[")"] = "0,11 2,11 2,-1 0,-1",
}
-- slant = how far to the right per unit of height
local FONTS = {
	standard = {glyphs = GLYPHS, slant = 0},
	round = {glyphs = ROUND, slant = 0},
	edgy = {glyphs = EDGY, slant = 0},
	italic = {glyphs = GLYPHS, slant = 0.25},
}
for umlaut, letter in pairs({["Ä"] = "A", ["Ö"] = "O", ["Ü"] = "U"}) do
	for _, glyphs in ipairs({GLYPHS, ROUND, EDGY}) do
		if glyphs[letter] then glyphs[umlaut] = glyphs[letter] .. ";.1.6,12.4;.4.4,12.4" end
	end
end
local UPPER = {["ä"] = "Ä", ["ö"] = "Ö", ["ü"] = "Ü"}

local parsed = {}

-- {key, width, top, strokes = {{x1, y1, x2, y2}, ...}, dots = {{x, y}, ...}}, nil = there is no such character
-- pieces = how many strokes a curve has
function ToolkitText.getGlyph(char, fontName, pieces)
	local font = FONTS[fontName] or FONTS.standard
	pieces = pieces or 2
	local key = char .. (FONTS[fontName] and fontName or "standard") .. pieces
	if parsed[key] then return parsed[key] end
	local source = font.glyphs[char] or GLYPHS[char]
	if not source then return nil end
	local glyph = {char = char, key = key, width = 0, top = 10, strokes = {}, dots = {}}
	for part in string.gmatch(source, "[^;]+") do
		local isDot, lastX, lastY, cornerX, cornerY = string.sub(part, 1, 1) == ".", nil, nil, nil, nil
		for bow, x, y in string.gmatch(isDot and string.sub(part, 2) or part, "(~?)(%-?[%d%.]+),(%-?[%d%.]+)") do
			x, y = tonumber(x), tonumber(y)
			if bow == "~" then
				cornerX, cornerY = x, y
			elseif isDot then
				glyph.dots[#glyph.dots + 1] = {x, y}
				glyph.width = math.max(glyph.width, x + 0.6)
				if y > 11 then glyph.top = 13 end
			else
				local startX, startY, count = lastX, lastY, cornerX and pieces or 1
				for i = 1, startX and count or 0 do
					local px, py = x, y
					if i < count then
						-- A quarter of an ellipse
						local angle = i / count * math.pi / 2
						local a, b = 1 - math.sin(angle), 1 - math.cos(angle)
						px = cornerX + (startX - cornerX) * a + (x - cornerX) * b
						py = cornerY + (startY - cornerY) * a + (y - cornerY) * b
					end
					glyph.strokes[#glyph.strokes + 1] = {lastX, lastY, px, py}
					lastX, lastY = px, py
				end
				glyph.width = math.max(glyph.width, x)
				lastX, lastY, cornerX, cornerY = x, y, nil, nil
			end
		end
	end
	if font.slant > 0 then
		-- Slant it, then let the letter start at 0 again
		local left, right = math.huge, 0
		for _, stroke in ipairs(glyph.strokes) do
			stroke[1], stroke[3] = stroke[1] + stroke[2] * font.slant, stroke[3] + stroke[4] * font.slant
			left, right = math.min(left, stroke[1], stroke[3]), math.max(right, stroke[1], stroke[3])
		end
		for _, dot in ipairs(glyph.dots) do
			dot[1] = dot[1] + dot[2] * font.slant
			left, right = math.min(left, dot[1] - 0.6), math.max(right, dot[1] + 0.6)
		end
		for _, stroke in ipairs(glyph.strokes) do stroke[1], stroke[3] = stroke[1] - left, stroke[3] - left end
		for _, dot in ipairs(glyph.dots) do dot[1] = dot[1] - left end
		glyph.width = right - left
	end
	parsed[key] = glyph
	return glyph
end

-- Text -> list of its characters: glyph or "space". Second value: characters that do not exist
local function readLine(line, font, pieces)
	local list, unknown = {}, ""
	line = string.gsub(line, "%[%]", "\1")
	for char in string.gmatch(line, "[%z\1-\127\194-\244][\128-\191]*") do
		char = UPPER[char] or string.upper(char)
		if char == " " then
			list[#list + 1] = "space"
		elseif ToolkitText.getGlyph(char, font, pieces) then
			list[#list + 1] = ToolkitText.getGlyph(char, font, pieces)
		else
			unknown = unknown .. char
		end
	end
	return list, unknown
end

-- How much of the box the text may fill, with a board there is more margin around it
function ToolkitText.getMargin(text)
	return text.board == 1 and 0.86 or 0.94
end

-- Layout. text: lines, font, dir ("h" = horizontal, "v" = vertical, "s" = stacked letters), w, h, size (m, 0 = fits the box).
-- Returns: letters = {{glyph, x, y, ax, ay}, ...} (bottom left in the box, from its center in m, ax/ay = writing direction),
-- unit = m per unit, width, height = size of the text in m, unknown = characters that do not exist
function ToolkitText.layout(text)
	local lines, unknown = {}, ""
	for _, line in ipairs(text.lines) do
		-- Drawn curves may be finer, with Bally writing every stroke is an object
		local list, missing = readLine(line, text.font, text.style == "digital" and 6 or 2)
		lines[#lines + 1] = list
		unknown = unknown .. missing
	end
	while #lines > 0 and #lines[#lines] == 0 do table.remove(lines) end
	while #lines > 0 and #lines[1] == 0 do table.remove(lines, 1) end

	local placed, width, height = {}, 0, 0
	if text.dir == "s" then
		for index, line in ipairs(lines) do
			local column = 0
			for _, glyph in ipairs(line) do column = math.max(column, glyph ~= "space" and glyph.width or 2) end
			if index > 1 then width = width + COLUMN_GAP end
			local y = 0
			for i, glyph in ipairs(line) do
				if i > 1 then y = y - STACK_GAP end
				if glyph == "space" then
					y = y - SPACE
				else
					y = y - glyph.top
					placed[#placed + 1] = {glyph = glyph, x = width + (column - glyph.width) / 2, y = y}
				end
			end
			width, height = width + column, math.max(height, -y)
		end
		for _, letter in ipairs(placed) do letter.y = letter.y + height end
	else
		local widths = {}
		for index, line in ipairs(lines) do
			local x = 0
			for i, glyph in ipairs(line) do
				if i > 1 then x = x + LETTER_GAP end
				x = x + (glyph == "space" and SPACE or glyph.width)
			end
			widths[index] = x
			width = math.max(width, x)
		end
		local y = 0
		for index, line in ipairs(lines) do
			local top = 10
			for _, glyph in ipairs(line) do top = math.max(top, glyph ~= "space" and glyph.top or 10) end
			if index > 1 then y = y - LINE_GAP end
			y = y - top
			local x = (width - widths[index]) / 2
			for i, glyph in ipairs(line) do
				if i > 1 then x = x + LETTER_GAP end
				if glyph ~= "space" then placed[#placed + 1] = {glyph = glyph, x = x, y = y} end
				x = x + (glyph == "space" and SPACE or glyph.width)
			end
		end
		height = -y
		for _, letter in ipairs(placed) do letter.y = letter.y + height end
	end
	-- A single I or - needs an area as well
	width, height = math.max(width, 1), math.max(height, 1)

	local turned = text.dir == "v"
	local boxWidth, boxHeight = turned and height or width, turned and width or height
	local unit = text.size > 0 and text.size / 10 or math.min(text.w / boxWidth, text.h / boxHeight) * ToolkitText.getMargin(text)
	for _, letter in ipairs(placed) do
		local x, y = (letter.x - width / 2) * unit, (letter.y - height / 2) * unit
		letter.ax, letter.ay = 1, 0
		if turned then x, y, letter.ax, letter.ay = -y, x, 0, 1 end
		letter.x, letter.y = x, y
	end
	return {letters = placed, unit = unit, width = boxWidth * unit, height = boxHeight * unit, unknown = unknown}
end

-- Point of a letter (units) -> point in the box (m from the center)
function ToolkitText.toField(layout, letter, x, y)
	x, y = x * layout.unit, y * layout.unit
	return letter.x + letter.ax * x - letter.ay * y, letter.y + letter.ay * x + letter.ax * y
end

---------------------------------------------------------------- Saving as one line

local FIELDS = {"style", "dir", "w", "h", "size", "nx", "ny", "nz", "ux", "uy", "uz", "thick", "glow", "board", "color", "x", "y", "z"}
local STRINGS = {style = true, dir = true, color = true}

function ToolkitText.encode(text)
	local parts = {"1"}
	for _, field in ipairs(FIELDS) do
		parts[#parts + 1] = STRINGS[field] and text[field] or (string.format("%.4f", text[field]):gsub("0+$", ""):gsub("%.$", ""))
	end
	-- Without a font it is the standard font. This way older texts can still be read
	if FONTS[text.font] and text.font ~= "standard" then parts[#parts + 1] = text.font end
	for _, line in ipairs(text.lines) do
		parts[#parts + 1] = "=" .. string.gsub(line, "[^A-Za-z0-9]", function(char) return string.format("%%%02X", string.byte(char)) end)
	end
	return table.concat(parts, "|")
end

-- nil = no valid data
function ToolkitText.decode(data)
	if type(data) ~= "string" then return nil end
	local parts = {}
	for part in string.gmatch(data, "[^|]+") do parts[#parts + 1] = part end
	if parts[1] ~= "1" then return nil end
	local text = {lines = {}}
	for i, field in ipairs(FIELDS) do
		text[field] = STRINGS[field] and parts[i + 1] or tonumber(parts[i + 1])
		if not text[field] then return nil end
	end
	if not string.find(text.color, "^%x%x%x%x%x%x$") then return nil end
	local first = #FIELDS + 2
	text.font = "standard"
	if parts[first] and string.sub(parts[first], 1, 1) ~= "=" then
		text.font = FONTS[parts[first]] and parts[first] or "standard"
		first = first + 1
	end
	for i = first, #parts do
		text.lines[#text.lines + 1] = (string.gsub(string.sub(parts[i], 2), "%%(%x%x)", function(code) return string.char(tonumber(code, 16)) end))
	end
	return text
end

---------------------------------------------------------------- Images of the letters: a sharp core and the glow around it

local textures, waiting, textureCount = {}, {}, 0
local latest = {}     -- last finished image of a character, used while a new one with a different stroke width is missing
local white
local PIXEL = {}
for alpha = 0, 255 do PIXEL[alpha] = string.char(255, 255, 255, alpha) end

-- Not every MTA accepts pixels directly, then they are set afterwards
local acceptsPixels = true

local function createTexture(width, height, rows)
	local texture = dxCreateTexture(width, height, "argb", "clamp")
	if not texture then return nil end
	-- The size follows after the pixels, it is taken from the empty image
	local empty = dxGetTexturePixels(texture)
	if not empty or #empty < width * height * 4 then return texture end
	local pixels = table.concat(rows) .. string.sub(empty, width * height * 4 + 1)
	if acceptsPixels then
		local better = dxCreateTexture(pixels, "argb", true, "clamp") -- with mipmaps, does not flicker from far away
		if better then
			destroyElement(texture)
			return better
		end
		acceptsPixels = false
	end
	dxSetTexturePixels(texture, pixels)
	return texture
end

-- Distance of every pixel to the closest stroke, core and glow result from it
local function buildGlyph(glyph, half)
	local columns = math.ceil((glyph.width + 2 * GLOW) * PIXELS)
	local rows = math.ceil((glyph.top + 2 * GLOW) * PIXELS)
	local best = {}
	local reach = GLOW * PIXELS
	local limit = reach * reach
	for i = 1, columns * rows do best[i] = limit end
	local function add(x1, y1, x2, y2)
		-- In pixels, row 0 is at the top
		x1, x2 = (x1 + GLOW) * PIXELS, (x2 + GLOW) * PIXELS
		y1, y2 = (glyph.top + GLOW - y1) * PIXELS, (glyph.top + GLOW - y2) * PIXELS
		local dx, dy = x2 - x1, y2 - y1
		local length = dx * dx + dy * dy
		local left, right = math.max(0, math.floor(math.min(x1, x2) - reach)), math.min(columns - 1, math.ceil(math.max(x1, x2) + reach))
		for row = math.max(0, math.floor(math.min(y1, y2) - reach)), math.min(rows - 1, math.ceil(math.max(y1, y2) + reach)) do
			local py = row + 0.5 - y1
			local index = row * columns + left + 1
			for column = left, right do
				local px = column + 0.5 - x1
				local t = length > 0 and (px * dx + py * dy) / length or 0
				if t < 0 then t = 0 elseif t > 1 then t = 1 end
				local ox, oy = px - dx * t, py - dy * t
				local distance = ox * ox + oy * oy
				if distance < best[index] then best[index] = distance end
				index = index + 1
			end
		end
	end
	for _, stroke in ipairs(glyph.strokes) do add(stroke[1], stroke[2], stroke[3], stroke[4]) end
	for _, dot in ipairs(glyph.dots) do add(dot[1] - 0.2, dot[2], dot[1] + 0.2, dot[2]) end

	local core, glow = {}, {}
	local halfPixels = half * PIXELS
	for row = 0, rows - 1 do
		local coreRow, glowRow = {}, {}
		for column = 1, columns do
			local distance = best[row * columns + column]
			if distance >= limit then
				coreRow[column], glowRow[column] = PIXEL[0], PIXEL[0]
			else
				distance = math.sqrt(distance)
				local sharp = halfPixels + 0.5 - distance
				coreRow[column] = PIXEL[sharp >= 1 and 255 or sharp <= 0 and 0 or math.floor(sharp * 255)]
				local soft = 1 - math.max(0, distance - halfPixels) / math.max(1, reach - halfPixels)
				glowRow[column] = PIXEL[math.floor(math.max(0, soft) ^ 2.2 * 200)]
			end
		end
		core[row + 1], glow[row + 1] = table.concat(coreRow), table.concat(glowRow)
	end
	local result = {core = createTexture(columns, rows, core), glow = createTexture(columns, rows, glow),
		width = columns / PIXELS, height = rows / PIXELS}
	return result.core and result.glow and result or nil
end

local function clearTextures()
	for _, texture in pairs(textures) do
		if texture then
			destroyElement(texture.core)
			destroyElement(texture.glow)
		end
	end
	textures, waiting, latest, textureCount = {}, {}, {}, 0
end

-- Finished images or nil, then they are painted in the next frames (one per frame, so nothing stutters)
local function getTextures(glyph, half)
	half = math.max(1, math.min(20, math.floor(half * 10 + 0.5)))
	local key = glyph.key .. "/" .. half
	if textures[key] == nil and not waiting[key] then
		waiting[key] = true
		waiting[#waiting + 1] = {key = key, glyph = glyph, half = half / 10}
	end
	return textures[key] or latest[glyph.key]
end

local function buildNext()
	local job = table.remove(waiting, 1)
	if not job then return end
	waiting[job.key] = nil
	if textureCount >= 150 then return clearTextures() end -- many stroke widths were tried
	local result = buildGlyph(job.glyph, job.half)
	textures[job.key] = result or false
	if result then
		latest[job.glyph.key] = result
		textureCount = textureCount + 1
	end
end

---------------------------------------------------------------- Drawing

-- Rectangle in the box. x, y = center (m), ax, ay = writing direction, lift = distance to the surface
local function drawQuad(text, right, x, y, ax, ay, width, height, lift, texture, color)
	local upX, upY = -ay * height / 2, ax * height / 2
	local function world(px, py)
		return text.x + right[1] * px + text.ux * py + text.nx * lift, text.y + right[2] * px + text.uy * py + text.ny * lift, text.z + right[3] * px + text.uz * py + text.nz * lift
	end
	local sx, sy, sz = world(x + upX, y + upY)
	local ex, ey, ez = world(x - upX, y - upY)
	dxDrawMaterialLine3D(sx, sy, sz, ex, ey, ez, texture, width, color, false, sx + text.nx, sy + text.ny, sz + text.nz)
end

function ToolkitText.getRight(text)
	return {text.uy * text.nz - text.uz * text.ny, text.uz * text.nx - text.ux * text.nz, text.ux * text.ny - text.uy * text.nx}
end

function ToolkitText.draw(text)
	local cx, cy, cz = getCameraMatrix()
	local distance = getDistanceBetweenPoints3D(cx, cy, cz, text.x, text.y, text.z)
	if distance - math.max(text.w, text.h) > DRAW_DISTANCE then return end
	local layout = text.layout or ToolkitText.layout(text)
	text.layout = layout
	white = white or createTexture(4, 4, {string.rep(PIXEL[255], 16)})
	local right = ToolkitText.getRight(text)
	local r, g, b = tonumber(string.sub(text.color, 1, 2), 16), tonumber(string.sub(text.color, 3, 4), 16), tonumber(string.sub(text.color, 5, 6), 16)
	local lift = 0.04 + distance * 0.001 -- a bit higher from far away, otherwise it flickers with the surface below
	if text.board == 1 and white then
		local width, height = math.max(text.w, layout.width), math.max(text.h, layout.height)
		drawQuad(text, right, 0, 0, 1, 0, width, height, lift, white, tocolor(8, 10, 16, 225))
		local edge, frame = math.max(0.04, layout.unit * 0.3), tocolor(r, g, b, 255)
		for side = -1, 1, 2 do
			drawQuad(text, right, 0, side * (height - edge) / 2, 1, 0, width, edge, lift + 0.01, white, frame)
			drawQuad(text, right, side * (width - edge) / 2, 0, 1, 0, edge, height, lift + 0.01, white, frame)
		end
	end
	local half = 0.45 * text.thick / 100
	local glowColor = tocolor(r, g, b, math.floor(255 * math.min(1, text.glow / 100)))
	-- The core is brighter than the color, so it looks as if it glows
	local shine = 0.55 * math.min(1, text.glow / 100)
	local coreColor = tocolor(math.floor(r + (255 - r) * shine), math.floor(g + (255 - g) * shine), math.floor(b + (255 - b) * shine), 255)
	for layer = 1, 2 do
		for _, letter in ipairs(layout.letters) do
			local images = getTextures(letter.glyph, half)
			if images and (layer == 2 or text.glow > 0) then
				-- The image is bigger than the letter, by the glow on every side
				local x, y = ToolkitText.toField(layout, letter, images.width / 2 - GLOW, letter.glyph.top + GLOW - images.height / 2)
				drawQuad(text, right, x, y, letter.ax, letter.ay, images.width * layout.unit, images.height * layout.unit,
					lift + 0.01 + layer * 0.01, layer == 1 and images.glow or images.core, layer == 1 and glowColor or coreColor)
			end
		end
	end
end

-- Texts in the digital style. In the map they come from the list above, in the editor from the toolkit
local list = {}

function ToolkitText.add(data, x, y, z)
	local text = ToolkitText.decode(data)
	if not text then return end
	text.x, text.y, text.z = x, y, z
	list[#list + 1] = text
end

function ToolkitText.getList()
	return list
end

addEventHandler("onClientRender", root, function()
	buildNext()
	for _, text in ipairs(ToolkitText.getList()) do ToolkitText.draw(text) end
end)
