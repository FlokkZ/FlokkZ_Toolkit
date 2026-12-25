-- Writing: place a text box in the map, move it, drag its corners and insert the text in it.
-- Bally writing = real objects (model 3437), Digital = an invisible marker that the text.lua of the map draws.
-- The first object or the marker holds the whole text (textData), all parts have the same number (textGroup). This way it can be opened again.

Write = {
	field = nil,   -- open text box: {x, y, z, n = away from the surface, base = up without rotation, w, h}
	group = nil,   -- this text from the map is being changed
	drag = nil,    -- {index = 1 to 4: corner, 5: center, x, y, moved}
	-- Settings from the window, also used for the next box. thick and glow in %, size in m (0 = fits the box)
	settings = {lines = {"", "", "", ""}, style = "bally", font = "standard", dir = "h", size = 0, thick = 100, glow = 70, board = 0, color = "00C8FF", angle = 0},
	MIN = 0.5, MAX = 300,       -- m, edges of the box
	MIN_THICK = 30, MAX_THICK = 300,
	MAX_OBJECTS = 400,
}

local MODEL = 3437
local LENGTH = 11.729                     -- m, length of the model at scale 1
local TIP = 1.342                         -- m, from the center to the narrow edge
local BEND, BEND_WIDTH = 0.512, 0.325     -- m, how far behind the edge it gets flatter, and how wide it is there to each side
local SLOPE = 0.226                       -- how the width grows behind that
local WIDEST = 0.46                       -- m, it never sticks out wider than this
local HALF_WIDTH = 0.0413                 -- m, half the stroke width at 100 %: the pillar sticks out 6.5 cm then
local MAX_PIECE = 7                       -- m, longer strokes are split, otherwise they stick out below the track
local LETTER = 4                          -- m, height of the letters in a new box
local GRAB = 26                           -- pixels
local CORNERS = {{-1, 1}, {1, 1}, {1, -1}, {-1, -1}}

local pending                             -- requested parts: {group, parts, arrived, sent, data, time}
local PER_FRAME = 10                      -- how many objects are requested per frame, so nothing freezes
local hidden = {}                         -- hidden objects of the open text -> their opacity before
local texts, textsUpdated = {}, 0
local version, cached, cachedKey = 0, nil, nil

local function normalize(v)
	local length = math.sqrt(v[1] * v[1] + v[2] * v[2] + v[3] * v[3])
	if length < 0.001 then return nil end
	return {v[1] / length, v[2] / length, v[3] / length}
end

local function dot(a, b) return a[1] * b[1] + a[2] * b[2] + a[3] * b[3] end

local function cross(a, b)
	return {a[2] * b[3] - a[3] * b[2], a[3] * b[1] - a[1] * b[3], a[1] * b[2] - a[2] * b[1]}
end

-- v without its part in direction n
local function flatten(v, n)
	local d = dot(v, n)
	return {v[1] - n[1] * d, v[2] - n[2] * d, v[3] - n[3] * d}
end

local function clamp(value, low, high)
	return math.max(low, math.min(high, value))
end

---------------------------------------------------------------- Box

-- Up and right in the box, with the chosen rotation
function Write.getAxes()
	local field, angle = Write.field, math.rad(Write.settings.angle)
	local side = cross(field.base, field.n)
	local c, s = math.cos(angle), math.sin(angle)
	local up = {field.base[1] * c + side[1] * s, field.base[2] * c + side[2] * s, field.base[3] * c + side[3] * s}
	return up, cross(up, field.n)
end

-- Everything together the way text_runtime_c.lua needs it
local function getText()
	local field, settings = Write.field, Write.settings
	local up = field and Write.getAxes() or {0, 0, 1}
	local text = {lines = settings.lines, style = settings.style, font = settings.font, dir = settings.dir, size = settings.size, thick = settings.thick,
		glow = settings.glow, board = settings.board, color = settings.color, ux = up[1], uy = up[2], uz = up[3],
		w = field and field.w or 10, h = field and field.h or 10, x = 0, y = 0, z = 0, nx = 0, ny = 0, nz = 1}
	if field then
		text.x, text.y, text.z = field.x, field.y, field.z
		text.nx, text.ny, text.nz = field.n[1], field.n[2], field.n[3]
	end
	return text
end

-- Only calculate again if something has changed
local function getLayout()
	local key = ToolkitText.encode(getText())
	if key ~= cachedKey then
		cachedKey = key
		cached = getText()
		cached.layout = ToolkitText.layout(cached)
	end
	return cached
end

-- With a fixed letter size the box must not be smaller than the text
local function fit()
	local field = Write.field
	if not field then return end
	field.w, field.h = clamp(field.w, Write.MIN, Write.MAX), clamp(field.h, Write.MIN, Write.MAX)
	if Write.settings.size > 0 then
		local layout = getLayout().layout
		field.w, field.h = math.max(field.w, layout.width / ToolkitText.getMargin(Write.settings)), math.max(field.h, layout.height / ToolkitText.getMargin(Write.settings))
	end
end

function Write.changed()
	fit()
end

function Write.hasText()
	return #getLayout().layout.letters > 0
end

-- Size of the text if the letters are this high (m)
local function getTextSize(size)
	local text = getText()
	text.size = size
	local layout = ToolkitText.layout(text)
	local margin = ToolkitText.getMargin(text)
	return layout.width / margin, layout.height / margin
end

-- Direction "up" on this surface: as on the screen, snapped to the edges of the object below
local function findUp(n, object)
	local cx, cy, cz, lx, ly, lz = getCameraMatrix()
	local look = normalize({lx - cx, ly - cy, lz - cz}) or {0, 1, 0}
	local cameraUp = normalize(flatten({0, 0, 1}, look)) or {0, 1, 0}
	local up = normalize(flatten(cameraUp, n)) or normalize(flatten(look, n)) or normalize(flatten({1, 0, 0}, n))
	if not object or not isElement(object) or getElementType(object) ~= "object" then return up end
	local matrix = getElementMatrix(object)
	local best, bestDot = nil, 0.7
	for row = 1, 3 do
		local axis = matrix and flatten({matrix[row][1], matrix[row][2], matrix[row][3]}, n)
		-- Only edges that lie on the surface
		if axis and dot(axis, axis) > 0.8 then
			axis = normalize(axis)
			for sign = -1, 1, 2 do
				local edge = {axis[1] * sign, axis[2] * sign, axis[3] * sign}
				if dot(edge, up) > bestDot then best, bestDot = edge, dot(edge, up) end
			end
		end
	end
	-- Exactly perpendicular to the measured surface
	return best and normalize(flatten(best, n)) or up
end

-- Surface at the point you aim at: point, direction away from it, object. In the air the box faces the camera
local function aimSurface()
	local x, y, z, found, object = Jumps.aim()
	local cx, cy, cz, lx, ly, lz = getCameraMatrix()
	local look = normalize({lx - cx, ly - cy, lz - cz}) or {0, 1, 0}
	if not found then return {cx + look[1] * 20, cy + look[2] * 20, cz + look[3] * 20}, {-look[1], -look[2], -look[3]}, nil, false end
	local n = Jumps.getNormal(x, y, z) or {0, 0, 1}
	if n[1] * (cx - x) + n[2] * (cy - y) + n[3] * (cz - z) < 0 then n = {-n[1], -n[2], -n[3]} end
	return {x, y, z}, n, object, true
end

local function getRay()
	local cx, cy, cz, lx, ly, lz = getCameraMatrix()
	if isCursorShowing() then
		local _, _, wx, wy, wz = getCursorPosition()
		lx, ly, lz = wx, wy, wz
	end
	return {cx, cy, cz}, normalize({lx - cx, ly - cy, lz - cz})
end

-- Point you aim at in the plane through point, plus its distance
local function aimPlane(point, n)
	local from, ray = getRay()
	local slope = ray and dot(ray, n) or 0
	if math.abs(slope) < 0.03 then return nil end
	local distance = dot({point[1] - from[1], point[2] - from[2], point[3] - from[3]}, n) / slope
	if distance <= 0 or distance > 1000 then return nil end
	return {from[1] + ray[1] * distance, from[2] + ray[2] * distance, from[3] + ray[3] * distance}, distance
end

---------------------------------------------------------------- Texts that are already in the map

-- {group, data, text (decoded), element = first part, parts}
function Write.getTexts()
	if getTickCount() - textsUpdated < 500 then return texts end
	textsUpdated = getTickCount()
	local dimension, byGroup = getElementDimension(localPlayer), {}
	local before = {}
	for _, entry in ipairs(texts) do before[entry.element] = entry end
	texts = {}
	for _, kind in ipairs({"object", "marker"}) do
		for _, element in ipairs(getElementsByType(kind)) do
			local group = getElementDimension(element) == dimension and getElementData(element, "textGroup")
			if group then
				group = tostring(group)
				local entry = byGroup[group]
				if not entry then
					entry = {group = group, parts = {}}
					byGroup[group] = entry
				end
				entry.parts[#entry.parts + 1] = element
				local data = getElementData(element, "textData")
				if data and not entry.text then
					local old = before[element]
					entry.text = old and old.data == data and old.text or ToolkitText.decode(data)
					entry.element, entry.data = element, data
					if entry.text then texts[#texts + 1] = entry end
				end
			end
		end
	end
	for _, entry in ipairs(texts) do
		local words = {}
		for _, line in ipairs(entry.text.lines) do if line ~= "" then words[#words + 1] = line end end
		entry.name = table.concat(words, " / ")
	end
	table.sort(texts, function(a, b) return a.name == b.name and a.group < b.group or a.name < b.name end)
	return texts
end

local function findText(group)
	for _, entry in ipairs(Write.getTexts()) do
		if entry.group == group then return entry end
	end
end

-- Where the text really is now, even if it was moved in the editor
local function getPlace(entry)
	local text = entry.text
	local x, y, z = getElementPosition(entry.element)
	if text.style == "digital" then return x, y, z end
	local first = tonumber(getElementData(entry.element, "textX")) and entry.element
	if not first then return text.x, text.y, text.z end
	return text.x + x - tonumber(getElementData(first, "textX")), text.y + y - tonumber(getElementData(first, "textY")), text.z + z - tonumber(getElementData(first, "textZ"))
end

-- In the editor and in the quick test the toolkit draws, in the full map test the text.lua of the map
local drawn, drawnUpdated = {}, 0

function ToolkitText.getList()
	if not Jumps.isInEditorDimension() then return {} end
	if getTickCount() - drawnUpdated > 500 then
		drawnUpdated = getTickCount()
		local dimension, before = getElementDimension(localPlayer), drawn
		drawn = {}
		for _, marker in ipairs(getElementsByType("marker")) do
			local data = getElementDimension(marker) == dimension and getElementData(marker, "textData")
			if data then
				local text
				for _, old in ipairs(before) do
					if old.marker == marker and old.data == data then text = old end
				end
				text = text or ToolkitText.decode(data)
				if text and text.style == "digital" then
					text.marker, text.data, text.group = marker, data, tostring(getElementData(marker, "textGroup"))
					drawn[#drawn + 1] = text
				end
			end
		end
	end
	local visible = {}
	for _, text in ipairs(drawn) do
		if isElement(text.marker) and text.group ~= Write.group then
			text.x, text.y, text.z = getElementPosition(text.marker) -- follows right away when it is moved
			visible[#visible + 1] = text
		end
	end
	return visible
end

local function showHidden()
	for element, alpha in pairs(hidden) do
		if isElement(element) then setElementAlpha(element, alpha) end
	end
	hidden = {}
end

-- Text you are aiming at
local function pickText()
	local best, bestDistance = nil, 300
	for _, entry in ipairs(Write.getTexts()) do
		local text = entry.text
		local x, y, z = getPlace(entry)
		local point, distance = aimPlane({x, y, z}, {text.nx, text.ny, text.nz})
		if point and distance < bestDistance then
			local offset = {point[1] - x, point[2] - y, point[3] - z}
			if math.abs(dot(offset, ToolkitText.getRight(text))) < text.w / 2 and math.abs(dot(offset, {text.ux, text.uy, text.uz})) < text.h / 2 then
				best, bestDistance = entry, distance
			end
		end
	end
	return best
end

---------------------------------------------------------------- Placing and opening

local function openField(point, n, object)
	-- At first the box fits exactly around the text
	local size = Write.settings.size > 0 and Write.settings.size or LETTER
	Write.settings.angle = 0
	Write.field = {x = point[1], y = point[2], z = point[3], n = n, base = findUp(n, object), w = 1, h = 1}
	Write.field.w, Write.field.h = getTextSize(size)
	fit()
end

function Write.open(entry)
	if pending then return msg("The last text is still being placed, one moment.") end
	Write.discard()
	local text, settings = entry.text, Write.settings
	for i = 1, 4 do settings.lines[i] = text.lines[i] or "" end
	for _, name in ipairs({"style", "font", "dir", "size", "thick", "glow", "board", "color"}) do settings[name] = text[name] end
	settings.angle = 0
	local x, y, z = getPlace(entry)
	Write.field = {x = x, y = y, z = z, n = {text.nx, text.ny, text.nz}, base = {text.ux, text.uy, text.uz}, w = text.w, h = text.h}
	Write.group = entry.group
	for _, element in ipairs(entry.parts) do
		if getElementType(element) == "object" then
			hidden[element] = getElementAlpha(element)
			setElementAlpha(element, 0)
		end
	end
	Panel.show(true)
	Panel.refresh()
end

-- J in the tab "Writing"
function Write.press()
	if Write.drag then return end
	Jumps.releaseSelection()
	if not Write.field then
		local entry = pickText()
		if entry then return Write.open(entry) end
	end
	if not Write.hasText() then
		msg("Type your text in the window first, then #FFA500J #FFFFFFplaces the text box.")
		return Panel.showSettings()
	end
	local point, n, object, found = aimSurface()
	if Write.field then
		-- There already is a box: move it here, size and rotation stay
		local field = Write.field
		field.x, field.y, field.z, field.n, field.base = point[1], point[2], point[3], n, findUp(n, object)
	else
		openField(point, n, object)
	end
	msg(found and "Text box placed. Drag its corners and center with the mouse, then click #FFA500Insert #FFFFFFin the window."
		or "Text box placed in the air. Drag it by its center onto an object or click #FFA500Insert#FFFFFF.")
	Panel.show(true)
	Panel.refresh()
end

-- Remove the box without changing anything
function Write.discard()
	Write.field, Write.drag, Write.group = nil, nil, nil
	showHidden()
end

---------------------------------------------------------------- Bally writing

local function rotationFromAxes(right, forward, up)
	local rx = math.asin(clamp(forward[3], -1, 1))
	local ry, rz
	if math.abs(forward[3]) > 0.99999 then
		ry, rz = 0, math.atan2(right[2], right[1])
	else
		ry, rz = math.atan2(-right[3], up[3]), math.atan2(-forward[1], forward[2])
	end
	return math.deg(rx), math.deg(ry), math.deg(rz)
end

-- How far the pillar has to stick out to be this wide to each side
local function getHeight(half, scale)
	half = math.min(half, WIDEST * scale)
	if half <= BEND_WIDTH * scale then return half * BEND / BEND_WIDTH end
	return BEND * scale + (half - BEND_WIDTH * scale) / SLOPE
end

-- Objects for this text: {{x, y, z, rx, ry, rz, scale}, ...}
function Write.buildBallys(text)
	local layout, parts = text.layout or ToolkitText.layout(text), {}
	local n, up, right = {text.nx, text.ny, text.nz}, {text.ux, text.uy, text.uz}, ToolkitText.getRight(text)
	local half = HALF_WIDTH * text.thick / 100
	local function add(px, py, x, y, z, scale, depth)
		local rx, ry, rz = rotationFromAxes(x, y, z)
		parts[#parts + 1] = {
			x = text.x + right[1] * px + up[1] * py - n[1] * depth,
			y = text.y + right[2] * px + up[2] * py - n[2] * depth,
			z = text.z + right[3] * px + up[3] * py - n[3] * depth,
			rx = rx, ry = ry, rz = rz, scale = scale}
	end
	for _, letter in ipairs(layout.letters) do
		for _, stroke in ipairs(letter.glyph.strokes) do
			local x1, y1 = ToolkitText.toField(layout, letter, stroke[1], stroke[2])
			local x2, y2 = ToolkitText.toField(layout, letter, stroke[3], stroke[4])
			local length = math.sqrt((x2 - x1) ^ 2 + (y2 - y1) ^ 2)
			local dx, dy = (x2 - x1) / length, (y2 - y1) / length
			-- A bit longer, so there is no gap at the corners
			x1, y1, length = x1 - dx * half * 0.6, y1 - dy * half * 0.6, length + half * 1.2
			local count = math.ceil(length / MAX_PIECE)
			local scale = math.max(0.005, math.ceil(length / count / LENGTH * 1000) / 1000) -- the editor does not save it more precisely
			-- On edge: the narrow edge sticks out, the long side lies along the stroke
			local along = {right[1] * dx + up[1] * dy, right[2] * dx + up[2] * dy, right[3] * dx + up[3] * dy}
			for i = 1, count do
				local middle = (i - 0.5) * length / count
				add(x1 + dx * middle, y1 + dy * middle, n, cross(along, n), along, scale, TIP * scale - getHeight(half, scale))
			end
		end
		for _, point in ipairs(letter.glyph.dots) do
			-- Dots: only the long sides of the pillar are colored, its end is dark. So two short ones lie flat next to each other
			local x, y = ToolkitText.toField(layout, letter, point[1], point[2])
			local scale = math.max(0.01, math.ceil(math.max(1.1 * layout.unit, half * 5) / LENGTH * 1000) / 1000)
			local side = {right[1] * letter.ax + up[1] * letter.ay, right[2] * letter.ax + up[2] * letter.ay, right[3] * letter.ax + up[3] * letter.ay}
			-- As high as the strokes, but at least half above the surface
			local depth = math.min(0, BEND * scale - half * BEND / BEND_WIDTH)
			for row = -1, 1, 2 do
				local offset = row * TIP * scale * 0.85
				add(x - letter.ay * offset, y + letter.ax * offset, cross(n, side), n, side, scale, depth)
			end
		end
	end
	return parts
end

-- How many objects it takes
function Write.count()
	local text = getLayout()
	if #text.layout.letters == 0 then return 0 end
	if text.style == "digital" then return 1 end
	if not text.count then text.count = #Write.buildBallys(text) end
	return text.count
end

function Write.getUnknown()
	return getLayout().layout.unknown
end

function Write.getLetterHeight()
	return getLayout().layout.unit * 10
end

---------------------------------------------------------------- Inserting and deleting

local function destroyGroup(group)
	local entry = findText(group)
	for _, element in ipairs(entry and entry.parts or {}) do
		if isElement(element) then triggerServerEvent("doDestroyElement", element, true) end -- true = even without selecting it
	end
	textsUpdated, drawnUpdated = 0, 0
end

local function round(value) return math.floor(value * 10000 + 0.5) / 10000 end

-- Request the next objects from the editor
local function orderParts()
	for index = pending.sent + 1, math.min(#pending.parts, pending.sent + PER_FRAME) do
		local part = pending.parts[index]
		local parameters = {
			position = {round(part.x), round(part.y), round(part.z)}, rotation = {part.rx, part.ry, part.rz},
			model = MODEL, scale = part.scale, collisions = "false", textGroup = pending.group, textPart = index,
		}
		if index == 1 then
			parameters.textData = pending.data
			parameters.textX, parameters.textY, parameters.textZ = round(part.x), round(part.y), round(part.z)
		end
		pending.sent = index
		exports.editor_main:doCreateElement("object", "editor_main", parameters, false)
	end
end

function Write.place()
	if not Write.field then return msg("Place a text box in the map with #FFA500J #FFFFFFfirst.") end
	if not Write.hasText() then return msg("There is no text in the box yet.") end
	if pending then return msg("The last text is still being placed, one moment.") end
	local text = getLayout()
	local count = Write.count()
	if count > Write.MAX_OBJECTS then
		return msg(string.format("This would take %d objects, more than %d at once are not possible. Use less text or the style #FFA500Digital#FFFFFF.", count, Write.MAX_OBJECTS))
	end
	local old, group = Write.group, string.format("t%x%04x", getRealTime().timestamp, math.random(0, 65535))
	local data = ToolkitText.encode(text)
	if old then destroyGroup(old) end
	if text.style == "digital" then
		exports.editor_main:doCreateElement("marker", "editor_main", {
			position = {round(text.x), round(text.y), round(text.z)}, type = "corona", size = 1, color = "#00000000",
			textGroup = group, textData = data,
		}, false)
		msg("Digital text placed. It gets into the map when you save it.")
	else
		local parts = Write.buildBallys(text)
		pending = {group = group, parts = parts, arrived = {}, sent = 0, data = data, time = getTickCount()}
		msg(string.format("Bally writing placed: %d objects. To change it, aim at it and press #FFA500J #FFFFFFin the tab Writing.", #parts))
	end
	Write.discard()
	textsUpdated, drawnUpdated = 0, 0
	Panel.refresh()
end

-- The editor only saves rotation and collision if they are set once more after creating the object
local function finishParts()
	if not pending then return end
	if #pending.arrived > 0 then triggerServerEvent("toolkit:textParts", resourceRoot, pending.arrived) end
	if #pending.arrived < #pending.parts then
		msg(string.format("Careful: only %d of %d objects were created.", #pending.arrived, #pending.parts))
	end
	pending = nil
	textsUpdated = 0
	Panel.refresh()
end

addEventHandler("onClientElementCreate", root, function()
	textsUpdated, drawnUpdated = 0, 0
	if not pending or getElementType(source) ~= "object" or getElementData(source, "textGroup") ~= pending.group then return end
	local part = pending.parts[tonumber(getElementData(source, "textPart")) or 0]
	if not part then return end
	pending.arrived[#pending.arrived + 1] = {source, part.rx, part.ry, part.rz}
	pending.time = getTickCount()
	if #pending.arrived == #pending.parts then finishParts() end
end)

-- Delete the open text: the box, and if it already was in the map, there as well
function Write.delete()
	if not Write.field then return end
	local group = Write.group
	Write.discard()
	if group then
		destroyGroup(group)
		msg("Text deleted.")
	end
	Panel.refresh()
end

function Write.teleport(entry)
	local text = entry.text
	local x, y, z = getPlace(entry)
	-- From the front and slightly below, so the text is the right way up
	local distance = math.max(text.w, text.h) * 0.9 + 5
	local cx, cy, cz = x + text.nx * distance - text.ux * distance * 0.5, y + text.ny * distance - text.uy * distance * 0.5, z + text.nz * distance - text.uz * distance * 0.5
	Jumps.releaseSelection()
	setCameraMatrix(cx, cy, cz, x, y, z)
	Write.open(entry)
end

---------------------------------------------------------------- Buttons in the window for the box

function Write.resize(factor)
	local field = Write.field
	if not field then return end
	if Write.settings.size > 0 then Write.settings.size = clamp(Write.settings.size * factor, 0.2, 100) end
	field.w, field.h = field.w * factor, field.h * factor
	fit()
	Panel.refresh()
end

-- Other direction: the letters keep their size, the box is fitted around the text again
function Write.setDirection(dir)
	if Write.settings.dir == dir then return end
	local height = Write.getLetterHeight()
	Write.settings.dir = dir
	if Write.field and Write.hasText() then Write.field.w, Write.field.h = getTextSize(height) end
	fit()
	Panel.refresh()
end

-- square: all sides equally long, otherwise exactly around the text
function Write.shape(square)
	local field = Write.field
	if not field then return end
	if square then
		local side = math.max(field.w, field.h)
		field.w, field.h = side, side
	else
		-- Letters stay as high as they are
		field.w, field.h = getTextSize(Write.getLetterHeight())
	end
	fit()
	Panel.refresh()
end

---------------------------------------------------------------- Mouse

local function world(field, right, up, x, y, lift)
	lift = lift or 0.08
	return field.x + right[1] * x + up[1] * y + field.n[1] * lift, field.y + right[2] * x + up[2] * y + field.n[2] * lift,
		field.z + right[3] * x + up[3] * y + field.n[3] * lift
end

local function getCursorPixels()
	local width, height = guiGetScreenSize()
	if not isCursorShowing() then return width / 2, height / 2 end
	local x, y = getCursorPosition()
	return x * width, y * height
end

-- Screen positions of the four corners and the center
local function getHandles()
	local field, handles = Write.field, {}
	local up, right = Write.getAxes()
	for index = 1, 5 do
		local corner = CORNERS[index] or {0, 0}
		local sx, sy = getScreenFromWorldPosition(world(field, right, up, corner[1] * field.w / 2, corner[2] * field.h / 2))
		handles[index] = sx and {sx, sy} or false
	end
	return handles
end

local function findHandle()
	local px, py = getCursorPixels()
	local best, bestDistance = nil, GRAB
	for index, handle in ipairs(getHandles()) do
		local distance = handle and math.sqrt((handle[1] - px) ^ 2 + (handle[2] - py) ^ 2)
		if distance and distance < bestDistance then best, bestDistance = index, distance end
	end
	return best
end

local function updateDrag()
	local drag, field = Write.drag, Write.field
	if not drag or not field then return end
	local x, y = getCursorPixels()
	local _, ray = getRay()
	if not drag.moved then
		drag.ray = drag.ray or ray
		-- A simple click must not move anything
		if math.abs(x - drag.x) + math.abs(y - drag.y) < 4 and (not ray or not drag.ray or dot(ray, drag.ray) > 0.99999) then return end
		drag.moved = true
	end
	if drag.index == 5 then
		local point, n, object, found = aimSurface()
		if not found then
			point = aimPlane({field.x, field.y, field.z}, field.n)
			if point then field.x, field.y, field.z = point[1], point[2], point[3] end
			return
		end
		-- On a different slope it aligns again
		if dot(n, field.n) < 0.9999 then
			local old = normalize(flatten(field.base, n))
			field.base = dot(n, field.n) > 0.5 and old or findUp(n, object)
			field.n = n
		end
		field.x, field.y, field.z = point[1], point[2], point[3]
		return
	end
	local point = aimPlane({field.x, field.y, field.z}, field.n)
	if not point then return end
	local up, right = Write.getAxes()
	local corner = CORNERS[drag.index]
	-- The opposite corner stays where it is
	local fx, fy, fz = world(field, right, up, -corner[1] * field.w / 2, -corner[2] * field.h / 2, 0)
	local offset = {point[1] - fx, point[2] - fy, point[3] - fz}
	local width, height = dot(offset, right) * corner[1], dot(offset, up) * corner[2]
	if getKeyState("lshift") or getKeyState("rshift") then
		-- Shift keeps the ratio of the sides
		local factor = math.max(width / field.w, height / field.h)
		width, height = field.w * factor, field.h * factor
	end
	field.w, field.h = width, height
	fit()
	field.x = fx + right[1] * corner[1] * field.w / 2 + up[1] * corner[2] * field.h / 2
	field.y = fy + right[2] * corner[1] * field.w / 2 + up[2] * corner[2] * field.h / 2
	field.z = fz + right[3] * corner[1] * field.w / 2 + up[3] * corner[2] * field.h / 2
end

-- Called by client.lua while the tab "Writing" is open. true = handled, otherwise client.lua goes on
function Write.onKey(key, pressed)
	if key == "mouse1" and not pressed and Write.drag then
		updateDrag()
		Write.drag = nil
		Panel.refresh()
		return false -- client.lua releases the mouse again
	end
	if not pressed or not Write.field or Jumps.isTyping() or not Jumps.isMapping() then return false end
	if key == "delete" then
		if exports.editor_main:getSelectedElement() or Write.drag then return false end
		cancelEvent()
		Write.delete()
		return true
	end
	if key ~= "mouse1" or Jumps.isOverGUI() then return false end
	local index = findHandle()
	if not index then return false end
	cancelEvent()
	Panel.leaveEdit()
	Jumps.releaseSelection()
	Jumps.holdMouse()
	local x, y = getCursorPixels()
	Write.drag = {index = index, x = x, y = y}
	return true
end

---------------------------------------------------------------- Drawing

local function drawText(x, y, text)
	dxDrawText(text, x + 1, y + 1, x + 1, y + 1, tocolor(0, 0, 0, 220), 1.2, "default-bold", "center", "bottom")
	dxDrawText(text, x, y, x, y, tocolor(255, 255, 255), 1.2, "default-bold", "center", "bottom")
end

local function drawBallys(text)
	local field, layout = Write.field, text.layout
	local up, right = Write.getAxes()
	local color, width = tocolor(200, 90, 255), math.max(4, HALF_WIDTH * text.thick / 100 * 200)
	for _, letter in ipairs(layout.letters) do
		for _, stroke in ipairs(letter.glyph.strokes) do
			local x1, y1, z1 = world(field, right, up, ToolkitText.toField(layout, letter, stroke[1], stroke[2]))
			local x2, y2, z2 = world(field, right, up, ToolkitText.toField(layout, letter, stroke[3], stroke[4]))
			dxDrawLine3D(x1, y1, z1, x2, y2, z2, color, width)
		end
		for _, point in ipairs(letter.glyph.dots) do
			local x1, y1, z1 = world(field, right, up, ToolkitText.toField(layout, letter, point[1] - 0.5, point[2]))
			local x2, y2, z2 = world(field, right, up, ToolkitText.toField(layout, letter, point[1] + 0.5, point[2]))
			dxDrawLine3D(x1, y1, z1, x2, y2, z2, color, math.max(width, layout.unit * 45))
		end
	end
end

addEventHandler("onClientRender", root, function()
	if pending and pending.sent < #pending.parts then orderParts() end
	if pending and getTickCount() - pending.time > 5000 then finishParts() end
	if not Write.field then return end
	if not Jumps.isMapping() then
		-- While testing nothing should stay on screen and the old text has to be back
		return Write.discard()
	end
	if Jumps.kind ~= "text" then return end
	updateDrag()
	local field, text = Write.field, getLayout()
	if text.style == "digital" then ToolkitText.draw(text) else drawBallys(text) end

	local up, right = Write.getAxes()
	local color = tocolor(255, 165, 0)
	for index = 1, 4 do
		local a, b = CORNERS[index], CORNERS[index % 4 + 1]
		local x1, y1, z1 = world(field, right, up, a[1] * field.w / 2, a[2] * field.h / 2)
		local x2, y2, z2 = world(field, right, up, b[1] * field.w / 2, b[2] * field.h / 2)
		dxDrawLine3D(x1, y1, z1, x2, y2, z2, color, 4)
	end
	local hovered = Write.drag and Write.drag.index or not Jumps.isOverGUI() and findHandle()
	for index, handle in ipairs(getHandles()) do
		if handle then
			local size, over = index == 5 and 18 or 14, index == hovered
			dxDrawRectangle(handle[1] - size / 2 - 2, handle[2] - size / 2 - 2, size + 4, size + 4, tocolor(22, 26, 34, 220))
			dxDrawRectangle(handle[1] - size / 2, handle[2] - size / 2, size, size, over and tocolor(255, 255, 255) or color)
			if over then
				drawText(handle[1], handle[2] - 16, index == 5 and "Hold and drag: move"
					or string.format("%.1f x %.1f m, letters %.1f m (Shift = same shape)", field.w, field.h, Write.getLetterHeight()))
			end
		end
	end
end)

addEventHandler("onClientResourceStop", resourceRoot, showHidden)
