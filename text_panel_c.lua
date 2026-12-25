-- The main tab "Writing" in the window. Uses the building blocks from panel_c.lua (Panel.tools)

TextPanel = {}

local gui = {lines = {}, styles = {}, dirs = {}}
local updating = false
local lastLine = 1           -- the special characters are added to this line
local listed, listUpdated
local deleteTimer
local tools

local function clamp(value, low, high)
	return math.max(low, math.min(high, value))
end

-- Was this changed by the user and not by the script?
local function isInput(element)
	if updating then return false end
	local shown = tools.shown
	if shown[element] ~= nil then
		if type(shown[element]) == "string" then
			if guiGetText(element) == shown[element] then return false end
		elseif math.abs(guiScrollBarGetScrollPosition(element) - shown[element]) < 0.05 then
			return false
		end
	end
	shown[element] = nil
	return true
end

local function setValue(field, value, from)
	if value == nil then return end
	Write.settings[field] = value
	Write.changed()
	TextPanel.refresh(from)
end

local function resetDelete()
	if deleteTimer then
		killTimer(deleteTimer)
		deleteTimer = nil
	end
	guiSetText(gui.delete, "Delete")
end

local function refreshList()
	listUpdated = getTickCount()
	local parts = {}
	local texts = Write.getTexts()
	for _, entry in ipairs(texts) do parts[#parts + 1] = entry.group .. entry.name .. #entry.parts .. tostring(entry.group == Write.group) end
	local state = table.concat(parts, "\n")
	if state == listed then return end
	listed = state
	guiGridListClear(gui.list)
	for _, entry in ipairs(texts) do
		local row = guiGridListAddRow(gui.list)
		local function cell(column, text, r, g, b)
			guiGridListSetItemText(gui.list, row, column, text, false, false)
			guiGridListSetItemColor(gui.list, row, column, r, g, b)
		end
		if entry.group == Write.group then cell(gui.name, entry.name, 255, 165, 0) else cell(gui.name, entry.name, 255, 255, 255) end
		cell(gui.kind, entry.text.style == "digital" and "Digital" or "Bally " .. #entry.parts, 150, 150, 150)
		cell(gui.go, "Go", 90, 180, 255)
		guiGridListSetItemData(gui.list, row, gui.name, entry.group)
	end
end

function TextPanel.update()
	if getTickCount() - (listUpdated or 0) > 500 then refreshList() end
end

-- skip = field that is being typed in or dragged
function TextPanel.refresh(skip)
	local settings, field = Write.settings, Write.field
	updating = true
	for i, edit in ipairs(gui.lines) do
		if skip ~= edit then tools.setText(edit, settings.lines[i]) end
	end
	for name, button in pairs(gui.styles) do Skin.setActive(button, name == settings.style) end
	Skin.setSelected(gui.font, settings.font)
	for name, button in pairs(gui.dirs) do Skin.setActive(button, name == settings.dir) end
	if skip ~= gui.angle then tools.setText(gui.angle, tools.number(settings.angle)) end
	if skip ~= gui.angleBar then tools.setBar(gui.angleBar, clamp((settings.angle + 180) / 360, 0, 1) * 100) end
	local automatic = settings.size <= 0
	local height = automatic and (Write.hasText() and Write.getLetterHeight() or 4) or settings.size
	guiCheckBoxSetSelected(gui.automatic, automatic)
	if skip ~= gui.size then tools.setText(gui.size, tools.number(height)) end
	if skip ~= gui.sizeBar then tools.setBar(gui.sizeBar, math.sqrt(clamp(height / 30, 0, 1)) * 100) end
	if skip ~= gui.thick then tools.setText(gui.thick, tools.number(settings.thick)) end
	if skip ~= gui.thickBar then tools.setBar(gui.thickBar, clamp((settings.thick - Write.MIN_THICK) / (Write.MAX_THICK - Write.MIN_THICK), 0, 1) * 100) end
	if skip ~= gui.glow then tools.setText(gui.glow, tools.number(settings.glow)) end
	if skip ~= gui.glowBar then tools.setBar(gui.glowBar, settings.glow) end
	guiCheckBoxSetSelected(gui.board, settings.board == 1)
	if skip ~= gui.color then tools.setText(gui.color, settings.color) end
	tools.paint(gui.colorPreview, settings.color)
	local digital = settings.style == "digital"
	for _, element in ipairs(gui.digital) do guiSetEnabled(element, digital) end
	for _, element in ipairs(gui.field) do guiSetEnabled(element, field ~= nil) end
	guiSetEnabled(gui.size, not automatic)
	guiSetEnabled(gui.sizeBar, not automatic)
	guiSetText(gui.place, Write.group and "Apply" or "Insert")
	guiSetEnabled(gui.delete, field ~= nil and Write.group ~= nil)
	if not Write.group then resetDelete() end
	refreshList()

	-- The lower part of the window is shared by all tabs
	local shared = tools.gui
	guiSetText(shared.window, "FlokkZ Toolkit: " .. (Write.group and "Edit text" or "Writing"))
	guiSetVisible(shared.retarget, false)
	guiSetVisible(shared.unlock, false)
	guiSetVisible(shared.revert, false)
	local count, unknown = Write.count(), Write.getUnknown()
	local first = count == 0 and "Type your text above."
		or digital and "Digital: 1 invisible marker, no objects."
		or string.format("Bally writing: %d objects%s.", count, count > Write.MAX_OBJECTS and " (too many)" or "")
	guiSetText(shared.info, first .. "\n" .. (unknown ~= "" and "These characters are not available: " .. unknown
		or not field and "J places the text box where you aim."
		or string.format("Box %.1f x %.1f m, letters %.1f m high.", field.w, field.h, Write.getLetterHeight())))
	updating = false
end

local function buttonRow(tab, y, height, items, target)
	local x = 10
	for _, item in ipairs(items) do
		local button = guiCreateButton(x, y, item[2], height, item[1], false, tab)
		x = x + item[2] + 4
		target[item[3]] = button
		tools.onClick(button, item[4])
		if item[5] then Skin.setHelp(button, item[5]) end
	end
end

local function insert(char)
	local lines = Write.settings.lines
	lines[lastLine] = lines[lastLine] .. char
	Write.changed()
	TextPanel.refresh()
end

local function buildText()
	local tab = tools.createTab("Text", "text", 384)
	tools.createHeading(tab, 4, "Text", "Type your word here, use the next line for more lines of text.\n\nThere are A to Z, Ä Ö Ü, 0 to 9 and + - = * / ! ? . , : ' # % & ( ). Small letters become capital letters.\n\nArrows: < left, > right, ^ up, _ down.\n\nSpace key: [] becomes a wide rectangle, like the key. A normal space stays a gap.")
	for i = 1, 4 do
		local y = 24 + (i - 1) * 27
		guiCreateLabel(10, y + 4, 50, 18, "Line " .. i, false, tab)
		local edit = guiCreateEdit(65, y, 285, 25, "", false, tab)
		guiEditSetMaxLength(edit, 40)
		gui.lines[i] = edit
		tools.registerEdit(edit, true)
		addEventHandler("onClientGUIFocus", edit, function() lastLine = i end, false)
		addEventHandler("onClientGUIChanged", edit, function()
			if not isInput(edit) then return end
			Write.settings.lines[i] = guiGetText(edit)
			Write.changed()
			TextPanel.refresh(edit)
		end, false)
	end
	guiCreateLabel(10, 137, 52, 18, "Signs", false, tab)
	local x = 65
	for _, arrow in ipairs({{"Left", "<", 47}, {"Right", ">", 53}, {"Up", "^", 47}, {"Down", "_", 53}, {"Space key", "[]", 73}}) do
		tools.onClick(guiCreateButton(x, 134, arrow[3], 23, arrow[1], false, tab), function() insert(arrow[2]) end)
		x = x + arrow[3] + 3
	end

	tools.createHeading(tab, 168, "Style", "Bally writing: the letters are made of real objects (ID 3437) that are sunk into the track, without collision.\n\nDigital: glowing letters in your color. They need no objects, only a small file (text.lua) that is written into the map when you save it.")
	buttonRow(tab, 188, 24, {
		{"Bally writing", 168, "bally", function() setValue("style", "bally") end},
		{"Digital", 168, "digital", function() setValue("style", "digital") end},
	}, gui.styles)

	local fontLabel = guiCreateLabel(10, 220, 105, 18, "Font", false, tab)
	Skin.addHelp(fontLabel, "Works for Bally writing and Digital.\n\nStandard: with beveled corners.\nRound: with real curves. Needs a few more objects as Bally writing.\nEdgy: mostly straight strokes and right angles, needs the fewest objects.\nItalic: the standard font leaning to the right.")
	gui.font = Skin.createDropdown(118, 217, 232, 24, {{"standard", "Standard"}, {"round", "Round"}, {"edgy", "Edgy"}, {"italic", "Italic"}}, tab, function(font)
		setValue("font", font)
	end)

	tools.createHeading(tab, 252, "Direction", "Horizontal: normal, from left to right.\nVertical: the whole word turned by 90 degrees, it runs from bottom to top.\nStacked: the letters stand upright below each other, every line becomes a column.")
	buttonRow(tab, 272, 24, {
		{"Horizontal", 110.6, "h", function() Write.setDirection("h") end},
		{"Vertical", 110.6, "v", function() Write.setDirection("v") end},
		{"Stacked", 110.6, "s", function() Write.setDirection("s") end},
	}, gui.dirs)

	tools.createHeading(tab, 306, "Box in the map", "J places the box. Drag its four corners with the mouse to resize it, the dot in the center moves it. With Shift it keeps its shape while dragging.\n\nRectangle: the box fits exactly around the text. Square: all sides equally long.")
	local field = {}
	buttonRow(tab, 326, 24, {
		{"- Smaller", 82, "smaller", function() Write.resize(1 / 1.1) end},
		{"+ Bigger", 82, "bigger", function() Write.resize(1.1) end},
		{"Rectangle", 82, "rectangle", function() Write.shape(false) end, "Fits the box as a rectangle exactly around the text."},
		{"Square", 82, "square", function() Write.shape(true) end, "Makes all four sides equally long."},
	}, field)
	buttonRow(tab, 356, 26, {
		{"Insert", 140, "place", function() Write.place() end, "Puts the text into the map. After that you can open and change it again with J or in the list."},
		{"Cancel", 98, "cancel", function()
			Write.discard()
			TextPanel.refresh()
		end, "Only removes the box. A text that already was in the map stays as it was."},
		{"Delete", 94, "delete", function()
			if not deleteTimer then
				guiSetText(gui.delete, "Sure?")
				deleteTimer = setTimer(function()
					deleteTimer = nil
					resetDelete()
				end, 3000, 1)
				return
			end
			resetDelete()
			Write.delete()
		end, "Deletes the open text with all its objects from the map."},
	}, gui)
	Skin.setPrimary(gui.place)
	gui.field = {field.smaller, field.bigger, field.rectangle, field.square, gui.place, gui.cancel}
end

-- Slider and text field for one value
local function connect(field, bar, edit, fromSlider, minimum, maximum)
	tools.registerEdit(edit, true)
	addEventHandler("onClientGUIScroll", bar, function()
		if isInput(bar) then setValue(field, fromSlider(guiScrollBarGetScrollPosition(bar)), bar) end
	end, false)
	addEventHandler("onClientGUIChanged", edit, function()
		local value = tools.typed(edit)
		if isInput(edit) and value and value >= minimum then setValue(field, math.min(value, maximum), edit) end
	end, false)
end

local function buildLook()
	local tab = tools.createTab("Look", "text", 312)
	gui.angleBar, gui.angle = tools.createRow(tab, 8, "Rotation (°)", "Turns the box on the surface. 0 = straight with the object below.")
	connect("angle", gui.angleBar, gui.angle, function(position)
		local angle = math.floor((position / 100 * 360 - 180) / 5 + 0.5) * 5
		return angle
	end, -180, 180)
	gui.automatic = tools.createCheck(tab, 10, 38, "Letter size fits the box", true, "On: The letters get as big as the box allows. Off: You set the size yourself below, the box grows along if it is too small.")
	tools.onClick(gui.automatic, function()
		local automatic = guiCheckBoxGetSelected(gui.automatic)
		setValue("size", automatic and 0 or math.max(0.2, math.floor((Write.hasText() and Write.getLetterHeight() or 4) * 10) / 10))
	end)
	gui.sizeBar, gui.size = tools.createRow(tab, 61, "Size (m)", "How high a letter is.")
	connect("size", gui.sizeBar, gui.size, function(position)
		return math.max(0.2, math.floor((position / 100) ^ 2 * 30 * 10 + 0.5) / 10)
	end, 0.2, 100)
	gui.thickBar, gui.thick = tools.createRow(tab, 90, "Thickness (%)", "How thick the strokes are. With Bally writing, thicker also means that the objects stick out further. Short strokes can only get thicker to a limit.")
	connect("thick", gui.thickBar, gui.thick, function(position)
		return math.floor((Write.MIN_THICK + position / 100 * (Write.MAX_THICK - Write.MIN_THICK)) / 5 + 0.5) * 5
	end, Write.MIN_THICK, Write.MAX_THICK)

	tools.createHeading(tab, 126, "Digital only", "Bally writing always has the color of the object.")
	gui.glowBar, gui.glow = tools.createRow(tab, 146, "Glow (%)", "How strongly the letters glow. 0 = only the plain color.")
	connect("glow", gui.glowBar, gui.glow, function(position) return math.floor(position / 5 + 0.5) * 5 end, 0, 100)
	gui.board = tools.createCheck(tab, 10, 176, "Dark board behind it", false, "Puts a dark board with a frame behind the text, as big as the box. Then it looks like a display.")
	tools.onClick(gui.board, function() setValue("board", guiCheckBoxGetSelected(gui.board) and 1 or 0) end)
	guiCreateLabel(10, 207, 105, 18, "Color", false, tab)
	gui.colorPreview = guiCreateStaticImage(118, 206, 157, 20, "white.png", false, tab)
	gui.color = guiCreateEdit(285, 203, 65, 25, "", false, tab)
	guiEditSetMaxLength(gui.color, 7)
	tools.registerEdit(gui.color, true)
	addEventHandler("onClientGUIChanged", gui.color, function()
		local color = string.match(guiGetText(gui.color), "^#?(%x%x%x%x%x%x)$")
		if isInput(gui.color) and color then setValue("color", string.upper(color), gui.color) end
	end, false)
	gui.digital = {gui.glowBar, gui.glow, gui.board, gui.color}
	local columns = 18
	for row = 0, 4 do
		for column = 0, columns - 1 do
			local color = tools.hex(tools.paletteColor(column, row, columns))
			local swatch = guiCreateStaticImage(10 + column * 19, 236 + row * 13, 18, 12, "white.png", false, tab)
			tools.paint(swatch, color)
			gui.digital[#gui.digital + 1] = swatch
			tools.onClick(swatch, function() setValue("color", color) end)
		end
	end
end

local function buildList()
	local tab = tools.createTab("List", "text", 292)
	Skin.setApart(tab)
	tools.gui.listTabs.text = tab
	tools.createHeading(tab, 5, "All texts in this map", "A click on a name opens the text, then you can change or delete it. \"Go\" also moves your camera there.\n\nBally letters that were not placed with this tab are not listed here.")
	gui.list = guiCreateGridList(5, 28, 358, 238, false, tab)
	gui.name = guiGridListAddColumn(gui.list, "Text", 0.52)
	gui.kind = guiGridListAddColumn(gui.list, "Style", 0.23)
	gui.go = guiGridListAddColumn(gui.list, "Teleport", 0.18)
	guiCreateLabel(8, 270, 310, 18, "Click the name or Go.", false, tab)
	tools.onClick(gui.list, function()
		local row, column = guiGridListGetSelectedItem(gui.list)
		if not row or row < 0 then return end
		local group = guiGridListGetItemData(gui.list, row, gui.name)
		guiGridListSetSelectedItem(gui.list, -1, -1)
		for _, entry in ipairs(Write.getTexts()) do
			if entry.group == group then
				if column == gui.go then return Write.teleport(entry) end
				return Write.open(entry)
			end
		end
	end)
end

function TextPanel.build()
	tools = Panel.tools
	tools.buildKindTab("text")
	buildText()
	buildLook()
	buildList()
end
