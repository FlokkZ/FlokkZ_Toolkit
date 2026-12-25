-- The look of the window. Replaces the gui functions used by panel_c.lua inside this toolkit with custom elements
-- that have the same names, values and events. Without this file the window looks like any other MTA window.

Skin = {}

local screenX, screenY = guiGetScreenSize()
local HEADER = 12                                 -- our title bar is this much higher than the one of MTA
local TAB_HEIGHT = 32
-- Everything in the window is this much bigger than given in panel_c.lua. 725 = height with the biggest tab, without title bar and tabs
local SCALE = math.min(1.2, (screenY - 30 - HEADER - 2 * TAB_HEIGHT) / 725)

local COLOR = {
	window = "171B21", card = "1F252D", line = "2E3641", field = "12151A", border = "3A4452",
	button = "2D3541", hover = "3B4655", accent = "FFA500", accentHover = "FFB733", onAccent = "1A1206",
	text = "E8ECF1", muted = "9BA6B4", knob = "FFFFFF", off = "465161", marked = "6B4A0C",
}

local native = {}
for _, name in ipairs({"guiCreateStaticImage", "guiCreateLabel", "guiCreateEdit", "guiSetText", "guiGetText", "guiSetVisible", "guiSetEnabled"}) do
	native[name] = _G[name]
end

local widgets = {}  -- element -> description
local editList = {}
local dirtyLists = {}
local drag          -- function(x, y) while something is being dragged with the mouse
local fonts = {
	normal = guiCreateFont("font/NotoSans-Regular.ttf", math.floor(10 * SCALE / 1.2 + 0.5)) or "default-normal",
	bold = guiCreateFont("font/NotoSans-Bold.ttf", math.floor(10 * SCALE / 1.2 + 0.5)) or "default-bold-small",
	title = guiCreateFont("font/NotoSans-Bold.ttf", math.floor(12 * SCALE / 1.2 + 0.5)) or "default-bold-small",
}

local function round(value)
	return math.floor(value + 0.5)
end

local function clamp(value, low, high)
	return math.max(low, math.min(high, value))
end

-- Sizes from panel_c.lua -> pixels
local function scaled(x, y, width, height, parent)
	local px, py = round(x * SCALE), round(y * SCALE)
	local offset = widgets[parent] and widgets[parent].offset or 0
	return px, py + offset, math.max(1, round((x + width) * SCALE) - px), math.max(1, round((y + height) * SCALE) - py)
end

---------------------------------------------------------------- Building blocks

local function tint(image, color, alpha)
	color = (alpha or "FF") .. color
	guiSetProperty(image, "ImageColours", string.format("tl:%s tr:%s bl:%s br:%s", color, color, color, color))
end

-- Pure decoration is disabled, so clicks go through it
local function image(x, y, width, height, file, parent, color)
	local element = native.guiCreateStaticImage(x, y, width, height, file, false, parent)
	if color then tint(element, color) end
	native.guiSetEnabled(element, false)
	return element
end

-- Invisible area: container or click area
local function area(x, y, width, height, parent)
	return native.guiCreateStaticImage(x, y, width, height, "img/clear.png", false, parent)
end

local function label(x, y, width, height, text, parent, font, color, align)
	local element = native.guiCreateLabel(x, y, width, height, text, false, parent)
	guiSetFont(element, font)
	guiLabelSetColor(element, getColorFromString("#" .. color))
	guiLabelSetVerticalAlign(element, "center")
	guiLabelSetHorizontalAlign(element, align or "left")
	native.guiSetEnabled(element, false)
	return element
end

-- Rounded box made of four corners and three rectangles, so it fits any size
local function rounded(x, y, width, height, parent, color, radius)
	radius = radius or 6
	local box = {}
	local function part(px, py, w, h, file) box[#box + 1] = image(x + px, y + py, w, h, file, parent, color) end
	part(0, 0, radius, radius, "img/tl" .. radius .. ".png")
	part(width - radius, 0, radius, radius, "img/tr" .. radius .. ".png")
	part(0, height - radius, radius, radius, "img/bl" .. radius .. ".png")
	part(width - radius, height - radius, radius, radius, "img/br" .. radius .. ".png")
	part(radius, 0, width - 2 * radius, height, "white.png")
	part(0, radius, radius, height - 2 * radius, "white.png")
	part(width - radius, radius, radius, height - 2 * radius, "white.png")
	return box
end

-- Change the size of an existing area
local function resizeBox(box, x, y, width, height, radius)
	for index, part in ipairs({
		{0, 0, radius, radius}, {width - radius, 0, radius, radius}, {0, height - radius, radius, radius}, {width - radius, height - radius, radius, radius},
		{radius, 0, width - 2 * radius, height}, {0, radius, radius, height - 2 * radius}, {width - radius, radius, radius, height - 2 * radius},
	}) do
		guiSetPosition(box[index], x + part[1], y + part[2], false)
		guiSetSize(box[index], part[3], part[4], false)
	end
end

local function tintBox(box, color)
	for _, element in ipairs(box) do tint(element, color) end
end

local function absolutePosition(element)
	local x, y = 0, 0
	while isElement(element) and string.find(getElementType(element), "^gui%-") do
		local px, py = guiGetPosition(element, false)
		x, y = x + px, y + py
		element = getElementParent(element)
	end
	return x, y
end

local function onHover(element, handler)
	addEventHandler("onClientMouseEnter", element, function() handler(true) end, false)
	addEventHandler("onClientMouseLeave", element, function() handler(false) end, false)
end

local function onPress(element, handler)
	addEventHandler("onClientGUIMouseDown", element, function(button, x, y)
		if button ~= "left" then return end
		if type(x) ~= "number" or type(y) ~= "number" then
			-- Depending on the MTA version this is not the cursor position
			x, y = getCursorPosition()
			if not x then return end
			x, y = x * screenX, y * screenY
		end
		handler(x, y)
	end, false)
end

local function updateDrag()
	if not drag then return end
	if not getKeyState("mouse1") or not isCursorShowing() then
		drag = nil
		return
	end
	local x, y = getCursorPosition()
	drag(x * screenX, y * screenY)
end

---------------------------------------------------------------- Window

function guiCreateWindow(x, y, width, height, title)
	local w, h = round(width * SCALE), round(height * SCALE) + HEADER
	-- The right edge and the center stay where they were
	local window = area(round(clamp(x + width - w, 0, screenX - w)), round(clamp(y - (h - height) / 2, 0, math.max(0, screenY - h))), w, h)
	local border, body = rounded(0, 0, w, h, window, COLOR.border, 10), rounded(1, 1, w - 2, h - 2, window, COLOR.window, 10)
	image(18, 15, 4, 16, "white.png", window, COLOR.accent)
	local titleLabel = label(30, 8, w - 48, 30, title, window, fonts.title, COLOR.text)
	local handle = area(0, 0, w, 40, window)
	onPress(handle, function(mouseX, mouseY)
		local wx, wy = guiGetPosition(window, false)
		drag = function(cx, cy)
			guiSetPosition(window, round(clamp(wx + cx - mouseX, 60 - w, screenX - 60)), round(clamp(wy + cy - mouseY, 0, screenY - 40)), false)
		end
	end)
	widgets[window] = {label = titleLabel, offset = HEADER, width = w, frame = border, body = body}
	return window
end

function guiWindowSetSizable() end

---------------------------------------------------------------- Texts and images

function guiCreateLabel(x, y, width, height, text, _, parent)
	x, y, width, height = scaled(x, y, width, height, parent)
	local element = label(x, y, width, height, text, parent, fonts.normal, COLOR.text)
	if height > 30 then guiLabelSetVerticalAlign(element, "top") end
	return element
end

function guiCreateStaticImage(x, y, width, height, file, _, parent)
	x, y, width, height = scaled(x, y, width, height, parent)
	return native.guiCreateStaticImage(x, y, width, height, file, false, parent)
end

---------------------------------------------------------------- Buttons

local function drawButton(widget)
	local marked = widget.style == "primary" or widget.active
	tintBox(widget.back, marked and (widget.hovered and COLOR.accentHover or COLOR.accent) or widget.hovered and COLOR.hover or COLOR.button)
	guiLabelSetColor(widget.label, getColorFromString("#" .. (marked and COLOR.onAccent or COLOR.text)))
end

function guiCreateButton(x, y, width, height, text, _, parent)
	x, y, width, height = scaled(x, y, width, height, parent)
	local box = area(x, y, width, height, parent)
	local widget = {box = box, back = rounded(0, 0, width, height, box, COLOR.button)}
	widget.label = label(0, 0, width, height, text, box, fonts.bold, COLOR.text, "center")
	local button = area(0, 0, width, height, box)
	widgets[button] = widget
	onHover(button, function(hovered)
		widget.hovered = hovered
		drawButton(widget)
	end)
	drawButton(widget)
	return button
end

-- Most important button of the window
function Skin.setPrimary(button)
	widgets[button].style = "primary"
	drawButton(widgets[button])
end

-- Selected button of a group
function Skin.setActive(button, active)
	if widgets[button].active == active then return end
	widgets[button].active = active
	drawButton(widgets[button])
end

---------------------------------------------------------------- Dropdown list

local openDropdown

local function drawDropdown(widget)
	tintBox(widget.border, (widget.hovered or openDropdown == widget) and COLOR.accent or COLOR.border)
end

local function closeDropdown()
	local widget = openDropdown
	if not widget then return end
	openDropdown = nil
	-- Only hide it: this is also called from a click in the list itself, it is deleted the next time it opens
	native.guiSetVisible(widget.list, false)
	drawDropdown(widget)
end

local function openList(widget)
	-- Created anew every time, so it lies above all other elements
	if widget.list then destroyElement(widget.list) end
	local x, y = guiGetPosition(widget.box, false)
	local rowHeight = widget.height
	local height = #widget.items * rowHeight + 8
	widget.list = area(x, y + widget.height + 2, widget.width, height, widget.parent)
	rounded(0, 0, widget.width, height, widget.list, COLOR.accent)
	rounded(1, 1, widget.width - 2, height - 2, widget.list, COLOR.field)
	for index, item in ipairs(widget.items) do
		local top, selected = 4 + (index - 1) * rowHeight, item[1] == widget.selected
		local back = image(4, top, widget.width - 8, rowHeight, "white.png", widget.list, selected and COLOR.marked or COLOR.field)
		label(12, top, widget.width - 24, rowHeight, item[2], widget.list, selected and fonts.bold or fonts.normal, COLOR.text)
		local hit = area(4, top, widget.width - 8, rowHeight, widget.list)
		onHover(hit, function(hovered) tint(back, hovered and COLOR.hover or selected and COLOR.marked or COLOR.field) end)
		addEventHandler("onClientGUIClick", hit, function(button)
			if button ~= "left" or openDropdown ~= widget then return end
			closeDropdown()
			if item[1] ~= widget.selected then widget.handler(item[1]) end
		end, false)
	end
	openDropdown = widget
	drawDropdown(widget)
end

-- items = {{value, name}, ...}, handler(value) after a new choice
function Skin.createDropdown(x, y, width, height, items, parent, handler)
	x, y, width, height = scaled(x, y, width, height, parent)
	local box = area(x, y, width, height, parent)
	local widget = {box = box, parent = parent, items = items, handler = handler, width = width, height = height}
	widget.border = rounded(0, 0, width, height, box, COLOR.border)
	rounded(1, 1, width - 2, height - 2, box, COLOR.field)
	widget.label = label(12, 0, width - 40, height, "", box, fonts.normal, COLOR.text)
	-- Arrow pointing down
	for i = 0, 4 do image(width - 22 + i, math.floor(height / 2) - 2 + i, 10 - 2 * i, 1, "white.png", box, COLOR.accent) end
	local hit = area(0, 0, width, height, box)
	widget.hit = hit
	widgets[box] = widget
	onHover(hit, function(hovered)
		widget.hovered = hovered
		drawDropdown(widget)
	end)
	addEventHandler("onClientGUIClick", hit, function(button)
		if button ~= "left" then return end
		if openDropdown == widget then closeDropdown() else openList(widget) end
	end, false)
	return box
end

function Skin.setSelected(dropdown, value)
	local widget = widgets[dropdown]
	if widget.selected == value then return end
	widget.selected = value
	for _, item in ipairs(widget.items) do
		if item[1] == value then native.guiSetText(widget.label, item[2]) end
	end
end

-- A click anywhere else closes it. onClientClick also fires for clicks on the window, so only the position of the cursor counts
local function closeOutside()
	if not openDropdown then return end
	local mouseX, mouseY = getCursorPosition()
	if not mouseX then return closeDropdown() end
	mouseX, mouseY = mouseX * screenX, mouseY * screenY
	for _, element in ipairs({openDropdown.box, openDropdown.list}) do
		local x, y = absolutePosition(element)
		local width, height = guiGetSize(element, false)
		if mouseX >= x - 1 and mouseY >= y - 3 and mouseX <= x + width + 1 and mouseY <= y + height + 1 then return end
	end
	closeDropdown()
end
addEventHandler("onClientGUIMouseDown", root, closeOutside)
addEventHandler("onClientClick", root, function(_, state)
	if state == "down" then closeOutside() end
end)

---------------------------------------------------------------- Switches (check boxes)

local function drawSwitch(widget)
	tint(widget.pill, widget.selected and COLOR.accent or widget.hovered and COLOR.border or COLOR.off)
	guiSetPosition(widget.knob, widget.selected and 18 or 2, widget.knobY, false)
end

function guiCreateCheckBox(x, y, width, height, text, selected, _, parent)
	x, y, width, height = scaled(x, y, width, height, parent)
	local box = area(x, y, width, height, parent)
	local top = math.floor((height - 18) / 2)
	local widget = {box = box, selected = selected == true, knobY = top + 2}
	widget.pill = image(0, top, 34, 18, "img/pill.png", box)
	widget.knob = image(2, top + 2, 14, 14, "img/knob14.png", box, COLOR.knob)
	widget.label = label(42, 0, width - 42, height, text, box, fonts.normal, COLOR.text)
	local checkBox = area(0, 0, width, height, box)
	widgets[checkBox] = widget
	onHover(checkBox, function(hovered)
		widget.hovered = hovered
		drawSwitch(widget)
	end)
	-- Runs before the handler from panel_c.lua, so that one already sees the new state
	addEventHandler("onClientGUIClick", checkBox, function(button)
		if button ~= "left" then return end
		widget.selected = not widget.selected
		drawSwitch(widget)
	end, false)
	drawSwitch(widget)
	return checkBox
end

function guiCheckBoxGetSelected(checkBox)
	return widgets[checkBox].selected
end

function guiCheckBoxSetSelected(checkBox, selected)
	local widget = widgets[checkBox]
	if widget.selected == (selected == true) then return end
	widget.selected = selected == true
	drawSwitch(widget)
end

---------------------------------------------------------------- Sliders

local KNOB = 16

local function drawSlider(widget)
	local x = round(widget.value / 100 * (widget.width - KNOB))
	guiSetPosition(widget.knob, x, widget.knobY, false)
	guiSetSize(widget.fill, math.max(1, x + KNOB / 2), 4, false)
	tint(widget.knob, (widget.hovered or widget.held) and COLOR.accentHover or COLOR.knob)
end

function guiCreateScrollBar(x, y, width, height, _, _, parent)
	x, y, width, height = scaled(x, y, width, height, parent)
	local box = area(x, y, width, height, parent)
	local middle = math.floor(height / 2)
	local widget = {box = box, value = 0, width = width, knobY = middle - KNOB / 2}
	image(0, middle - 2, width, 4, "white.png", box, COLOR.off)
	widget.fill = image(0, middle - 2, 1, 4, "white.png", box, COLOR.accent)
	widget.knob = image(0, widget.knobY, KNOB, KNOB, "img/knob16.png", box)
	local bar = area(0, 0, width, height, box)
	widgets[bar] = widget
	onHover(bar, function(hovered)
		widget.hovered = hovered
		drawSlider(widget)
	end)
	onPress(bar, function(mouseX, mouseY)
		drag = function(cx)
			if widget.disabled then
				drag = nil
				return
			end
			local value = clamp((cx - absolutePosition(bar) - KNOB / 2) / (width - KNOB) * 100, 0, 100)
			if value == widget.value then return end
			widget.value = value
			drawSlider(widget)
			triggerEvent("onClientGUIScroll", bar, bar)
		end
		drag(mouseX, mouseY)
	end)
	drawSlider(widget)
	return bar
end

function guiScrollBarGetScrollPosition(bar)
	return widgets[bar].value
end

function guiScrollBarSetScrollPosition(bar, position)
	widgets[bar].value = clamp(position, 0, 100)
	drawSlider(widgets[bar])
end

---------------------------------------------------------------- Text fields: the real field lies on top, invisible, and takes the input

local measure = native.guiCreateLabel(0, 0, 10, 10, "", false)
guiSetFont(measure, fonts.normal)
native.guiSetVisible(measure, false)

local function textWidth(text)
	if text == "" then return 0 end
	native.guiSetText(measure, text)
	return guiLabelGetTextExtent(measure)
end

local function drawEdit(edit, widget)
	local text = native.guiGetText(edit)
	if text ~= widget.text then
		widget.text = text
		native.guiSetText(widget.label, text)
	end
	if not widget.focused then
		if widget.shift ~= 0 then
			widget.shift = 0
			guiSetPosition(widget.label, 0, 0, false)
		end
		return
	end
	local caret = textWidth(utf8.sub(text, 1, guiEditGetCaretIndex(edit)))
	local shift = math.min(0, widget.width - 3 - caret)
	if shift ~= widget.shift then
		widget.shift = shift
		guiSetPosition(widget.label, shift, 0, false)
	end
	guiSetPosition(widget.caret, caret + shift, 5, false)
	native.guiSetVisible(widget.caret, getTickCount() % 1000 < 550)
	local start, count = tonumber(guiGetProperty(edit, "SelectionStart")) or 0, tonumber(guiGetProperty(edit, "SelectionLength")) or 0
	native.guiSetVisible(widget.selection, count > 0)
	if count > 0 then
		local from = textWidth(utf8.sub(text, 1, start))
		guiSetPosition(widget.selection, from + shift, 4, false)
		guiSetSize(widget.selection, math.max(1, textWidth(utf8.sub(text, 1, start + count)) - from), widget.height - 8, false)
	end
end

function guiCreateEdit(x, y, width, height, text, _, parent)
	x, y, width, height = scaled(x, y, width, height, parent)
	local box = area(x, y, width, height, parent)
	local widget = {box = box, border = rounded(0, 0, width, height, box, COLOR.border), width = width - 16, height = height, shift = 0}
	rounded(1, 1, width - 2, height - 2, box, COLOR.field)
	local clip = area(8, 0, width - 16, height, box)
	native.guiSetEnabled(clip, false)
	widget.selection = image(0, 4, 1, height - 8, "white.png", clip, "6B4A0C")
	widget.label = label(0, 0, 400, height, "", clip, fonts.normal, COLOR.text)
	widget.caret = image(0, 5, 1, height - 10, "white.png", clip, COLOR.accent)
	native.guiSetVisible(widget.selection, false)
	native.guiSetVisible(widget.caret, false)
	local edit = native.guiCreateEdit(0, 0, width, height, text, false, box)
	guiSetFont(edit, fonts.normal)
	guiSetAlpha(edit, 0)
	widgets[edit] = widget
	editList[#editList + 1] = edit
	addEventHandler("onClientGUIFocus", edit, function()
		widget.focused = true
		tintBox(widget.border, COLOR.accent)
	end, false)
	addEventHandler("onClientGUIBlur", edit, function()
		widget.focused = false
		tintBox(widget.border, COLOR.border)
		native.guiSetVisible(widget.caret, false)
		native.guiSetVisible(widget.selection, false)
	end, false)
	drawEdit(edit, widget)
	return edit
end

---------------------------------------------------------------- Tabs: filled buttons outside, underlined words inside

local function drawTabs(panel)
	for _, tab in ipairs(panel.tabs) do
		local selected = tab.element == panel.selected
		if panel.inner then
			guiLabelSetColor(tab.label, getColorFromString("#" .. (selected and COLOR.accent or tab.hovered and COLOR.text or COLOR.muted)))
			native.guiSetVisible(tab.mark, selected)
		else
			tintBox(tab.back, selected and COLOR.accent or tab.hovered and COLOR.hover or COLOR.button)
			guiLabelSetColor(tab.label, getColorFromString("#" .. (selected and COLOR.onAccent or COLOR.text)))
		end
		native.guiSetVisible(tab.element, selected)
	end
end

-- The headers share the width, so every new tab arranges all of them again
local function layoutTabs(panel)
	local gap = panel.inner and 0 or 6
	local width = (panel.width + gap) / #panel.tabs
	-- There are many outer tabs: long names get more space than short ones
	local total = 0
	for _, tab in ipairs(panel.tabs) do total = total + textWidth(tab.name) * 1.08 end
	local spare = (panel.width + gap - total) / #panel.tabs
	local left = 0
	for index, tab in ipairs(panel.tabs) do
		if tab.head then destroyElement(tab.head) end
		local x = round((index - 1) * width)
		local w = round(index * width) - gap - x
		if not panel.inner then
			local own = textWidth(tab.name) * 1.08 + spare
			x, w = round(left), round(left + own) - gap - round(left)
			left = left + own
		end
		tab.head = area(x, 0, w, TAB_HEIGHT, panel.element)
		if panel.inner then
			tab.mark = image(10, TAB_HEIGHT - 3, w - 20, 3, "white.png", tab.head, COLOR.accent)
		else
			tab.back = rounded(0, 0, w, TAB_HEIGHT - 3, tab.head, COLOR.button)
		end
		tab.label = label(0, 0, w, TAB_HEIGHT - 3, tab.name, tab.head, fonts.bold, COLOR.text, "center")
		if tab.apart then image(0, 6, 2, TAB_HEIGHT - 15, "white.png", tab.head, COLOR.border) end
		local hit = area(0, 0, w, TAB_HEIGHT, tab.head)
		onHover(hit, function(hovered)
			tab.hovered = hovered
			drawTabs(panel)
		end)
		addEventHandler("onClientGUIClick", hit, function(button)
			if button == "left" then guiSetSelectedTab(panel.element, tab.element) end
		end, false)
	end
end

function guiCreateTabPanel(x, y, width, height, _, parent)
	local inner = widgets[parent] ~= nil and widgets[parent].isTab == true
	x, y, width, height = scaled(x, y, width, height, parent)
	local element = area(x, y, width, height, parent)
	widgets[element] = {element = element, tabs = {}, width = width, height = height, inner = inner, isPanel = true}
	if inner then
		widgets[element].card = rounded(0, 0, width, height, element, COLOR.card)
		image(0, TAB_HEIGHT - 1, width, 1, "white.png", element, COLOR.line)
	end
	return element
end

function guiCreateTab(name, panelElement)
	local panel = widgets[panelElement]
	local element = area(0, TAB_HEIGHT, panel.width, panel.height - TAB_HEIGHT, panelElement)
	widgets[element] = {isTab = true}
	panel.tabs[#panel.tabs + 1] = {element = element, name = name}
	panel.selected = panel.selected or element
	layoutTabs(panel)
	drawTabs(panel)
	return element
end

-- Line in front of this tab: it is not a function like the ones before it
function Skin.setApart(tabElement)
	local panel = widgets[getElementParent(tabElement)]
	for _, tab in ipairs(panel.tabs) do
		if tab.element == tabElement then tab.apart = true end
	end
	layoutTabs(panel)
	drawTabs(panel)
end

function guiGetSelectedTab(panelElement)
	return widgets[panelElement].selected
end

function guiSetSelectedTab(panelElement, tab)
	local panel = widgets[panelElement]
	if panel.selected == tab then return end
	panel.selected = tab
	drawTabs(panel)
	triggerEvent("onClientGUITabSwitched", tab, tab)
end

---------------------------------------------------------------- List

local ROW_HEIGHT, LIST_HEAD = 30, 28

-- Shows the rows starting at list.first
local function drawList(list)
	local last = math.max(0, #list.rows - #list.lines)
	if list.reveal and #list.lines > 0 then
		if list.marked and (list.marked < list.first or list.marked >= list.first + #list.lines) then
			list.first = list.marked - math.floor(#list.lines / 2)
		end
		list.reveal = false
	end
	list.first = clamp(list.first, 0, last)
	for index, line in ipairs(list.lines) do
		local row = list.rows[list.first + index]
		native.guiSetVisible(line.element, row ~= nil)
		for _, element in ipairs(line.mark) do native.guiSetVisible(element, list.marked == list.first + index - 1) end
		if row then
			for column, cell in ipairs(line.cells) do
				local item = row[column] or {}
				native.guiSetText(cell.label, item.text or "")
				guiLabelSetColor(cell.label, unpack(item.color or {255, 255, 255}))
			end
		end
	end
	native.guiSetVisible(list.track, last > 0)
	if last > 0 then
		local size = math.max(20, round(list.trackHeight * #list.lines / #list.rows))
		guiSetSize(list.thumb, 6, size, false)
		guiSetPosition(list.thumb, 3, round((list.trackHeight - size) * list.first / last), false)
	end
end

local function buildLines(list)
	for index = 1, math.floor((list.height - LIST_HEAD) / ROW_HEIGHT) do
		local line = {cells = {}, element = area(0, LIST_HEAD + (index - 1) * ROW_HEIGHT, list.width - 14, ROW_HEIGHT, list.element)}
		line.mark = {image(0, 0, list.width - 16, ROW_HEIGHT - 1, "white.png", line.element, COLOR.marked), image(0, 0, 4, ROW_HEIGHT - 1, "white.png", line.element, COLOR.accent)}
		image(6, ROW_HEIGHT - 1, list.width - 26, 1, "white.png", line.element, COLOR.line)
		for column, info in ipairs(list.columns) do
			local cell, isName = {}, column == 1
			local width = info.width - (isName and 0 or 6)
			if not isName then cell.back = rounded(info.x, 4, width, ROW_HEIGHT - 9, line.element, COLOR.button) end
			cell.label = label(info.x + (isName and 8 or 0), isName and 0 or 3, width - (isName and 8 or 0), ROW_HEIGHT - (isName and 1 or 7), "", line.element,
				isName and fonts.normal or fonts.bold, COLOR.text, isName and "left" or "center")
			local hit = area(info.x, 0, width, ROW_HEIGHT, line.element)
			if cell.back then onHover(hit, function(hovered) tintBox(cell.back, hovered and COLOR.hover or COLOR.button) end) end
			addEventHandler("onClientGUIClick", hit, function(button, state, x, y)
				if button ~= "left" then return end
				list.row, list.column = list.first + index - 1, column
				triggerEvent("onClientGUIClick", list.element, button, state, x, y)
			end, false)
			line.cells[column] = cell
		end
		list.lines[index] = line
	end
end

function guiCreateGridList(x, y, width, height, _, parent)
	x, y, width, height = scaled(x, y, width, height, parent)
	local element = area(x, y, width, height, parent)
	local list = {element = element, width = width, height = height, columns = {}, rows = {}, lines = {}, first = 0, row = -1, column = -1, trackHeight = height - LIST_HEAD}
	widgets[element] = list
	image(6, LIST_HEAD - 2, width - 26, 1, "white.png", element, COLOR.border)
	list.track = area(width - 13, LIST_HEAD, 12, list.trackHeight, element)
	image(3, 0, 6, list.trackHeight, "white.png", list.track, COLOR.field)
	list.thumb = image(3, 0, 6, 20, "white.png", list.track, COLOR.border)
	onPress(list.track, function(mouseX, mouseY)
		drag = function(_, cy)
			local _, top = absolutePosition(list.track)
			list.first = round(clamp((cy - top) / list.trackHeight, 0, 1) * math.max(0, #list.rows - #list.lines))
			drawList(list)
		end
		drag(mouseX, mouseY)
	end)
	addEventHandler("onClientMouseWheel", element, function(direction)
		list.first = list.first - direction
		drawList(list)
	end)
	dirtyLists[list] = true
	return element
end

function guiGridListSetSelectionMode() end
function guiGridListSetSortingEnabled() end

function guiGridListAddColumn(element, name, share)
	local list = widgets[element]
	local previous = list.columns[#list.columns]
	local info = {x = previous and previous.x + previous.width or 0, width = round(share * list.width)}
	list.columns[#list.columns + 1] = info
	local first = not previous
	label(info.x + (first and 8 or 0), 0, info.width - (first and 8 or 6), LIST_HEAD - 3, name, element, fonts.normal, COLOR.muted, first and "left" or "center")
	return #list.columns
end

function guiGridListClear(element)
	widgets[element].rows = {}
	dirtyLists[widgets[element]] = true
end

function guiGridListAddRow(element)
	local rows = widgets[element].rows
	rows[#rows + 1] = {}
	return #rows - 1
end

local function getCell(element, row, column)
	local list = widgets[element]
	dirtyLists[list] = true
	local cells = list.rows[row + 1]
	cells[column] = cells[column] or {}
	return cells[column]
end

function guiGridListSetItemText(element, row, column, text) getCell(element, row, column).text = text end
function guiGridListSetItemColor(element, row, column, r, g, b) getCell(element, row, column).color = {r, g, b} end
function guiGridListSetItemData(element, row, column, data) getCell(element, row, column).data = data end
function guiGridListGetItemData(element, row, column)
	local cells = widgets[element].rows[row + 1]
	return cells and cells[column] and cells[column].data
end

-- Highlight a row (from 0, nil = none), reveal: scroll to it if needed
function Skin.markRow(element, row, reveal)
	local list = widgets[element]
	if list.marked == row and not reveal then return end
	list.marked, list.reveal = row, reveal
	dirtyLists[list] = true
end

function guiGridListGetSelectedItem(element)
	return widgets[element].row, widgets[element].column
end

function guiGridListSetSelectedItem(element, row, column)
	widgets[element].row, widgets[element].column = row, column
end

---------------------------------------------------------------- Changing the height

-- Units as in panel_c.lua, rows = how many rows of tabs are added (they always have the same height)
function Skin.setHeight(element, height, rows)
	local widget = widgets[element]
	height = round(height * SCALE) + rows * TAB_HEIGHT + (widget.offset or 0)
	guiSetSize(element, widget.width, height, false)
	if widget.isPanel then
		for _, tab in ipairs(widget.tabs) do guiSetSize(tab.element, widget.width, height - TAB_HEIGHT, false) end
		if widget.card then resizeBox(widget.card, 0, 0, widget.width, height, 6) end
		return
	end
	resizeBox(widget.frame, 0, 0, widget.width, height, 10)
	resizeBox(widget.body, 1, 1, widget.width - 2, height - 2, 10)
	-- The top edge stays where it is. The window only moves up if there is no space left at the bottom
	local x, y = guiGetPosition(element, false)
	if y + height > screenY then guiSetPosition(element, x, math.max(0, screenY - height), false) end
end

function Skin.setY(element, y, rows)
	local box = widgets[element] and widgets[element].box or element
	guiSetPosition(box, (guiGetPosition(box, false)), round(y * SCALE) + rows * TAB_HEIGHT + HEADER, false)
end

---------------------------------------------------------------- Explanations: visible while the cursor is on the exclamation mark

local HELP_SIZE = 16
local helps = {}    -- element -> exclamation mark behind it
local help          -- explanation shown right now: {element, text, lines}
local helpFont = dxCreateFont("font/NotoSans-Regular.ttf", math.floor(10 * SCALE / 1.2 + 0.5)) or "default"

local function showHelp(element, text)
	return function(hovered)
		if hovered then
			help = {element = element, text = type(text) == "function" and text() or text}
		elseif help and help.element == element then
			help = nil
		end
	end
end

function Skin.hideHelp()
	help = nil
end

-- Explanation on the element itself, for buttons
function Skin.setHelp(element, text)
	onHover(element, showHelp(element, text))
end

-- Place it right behind the text, even when that changes
local function placeHelp(element)
	local widget, icon = widgets[element], helps[element]
	local target = widget and widget.box or element
	local x, y = guiGetPosition(target, false)
	local _, height = guiGetSize(target, false)
	local width = math.ceil(textWidth(native.guiGetText(widget and widget.label or element)))
	if widget then
		-- Switch: the clickable area ends before the exclamation mark
		width = width + 42
		guiSetSize(widget.box, width + 2, height, false)
		guiSetSize(widget.label, width - 40, height, false)
		guiSetSize(element, width + 2, height, false)
	end
	guiSetPosition(icon, x + width + 6, y + math.floor((height - HELP_SIZE) / 2), false)
end

-- Exclamation mark behind a label or a switch. text: may be a function if it can change
function Skin.addHelp(element, text)
	local box = widgets[element] and widgets[element].box or element
	local icon = area(0, 0, HELP_SIZE, HELP_SIZE, getElementParent(box))
	local circle = image(0, 0, HELP_SIZE, HELP_SIZE, "img/knob16.png", icon, COLOR.off)
	local mark = label(0, 0, HELP_SIZE, HELP_SIZE, "!", icon, fonts.bold, COLOR.text, "center")
	local hit = area(0, 0, HELP_SIZE, HELP_SIZE, icon)
	onHover(hit, showHelp(hit, text))
	onHover(hit, function(hovered)
		tint(circle, hovered and COLOR.accent or COLOR.off)
		guiLabelSetColor(mark, getColorFromString("#" .. (hovered and COLOR.onAccent or COLOR.text)))
	end)
	helps[element] = icon
	placeHelp(element)
end

local function wrap(text, width)
	local lines = {}
	for paragraph in string.gmatch(text .. "\n", "(.-)\n") do
		local line = ""
		for word in string.gmatch(paragraph, "%S+") do
			local longer = line == "" and word or line .. " " .. word
			if line ~= "" and dxGetTextWidth(longer, 1, helpFont) > width then
				lines[#lines + 1] = line
				line = word
			else
				line = longer
			end
		end
		lines[#lines + 1] = line
	end
	return lines
end

local function drawHelp()
	if not help then return end
	if not isElement(help.element) or not isCursorShowing() then
		help = nil
		return
	end
	local x, y = absolutePosition(help.element)
	local width, height = guiGetSize(help.element, false)
	local cx, cy = getCursorPosition()
	cx, cy = cx * screenX, cy * screenY
	-- In case MTA does not report leaving it, for example because the window has changed
	if cx < x - 2 or cy < y - 2 or cx > x + width + 2 or cy > y + height + 2 then
		help = nil
		return
	end
	local boxWidth, lineHeight, padding = round(300 * SCALE / 1.2), dxGetFontHeight(1, helpFont) + 1, 12
	help.lines = help.lines or wrap(help.text, boxWidth - 2 * padding)
	local boxHeight = #help.lines * lineHeight + 2 * padding
	-- Next to the window, so all settings stay visible. If there is no space left or right, below the exclamation mark
	local window = help.element
	while not (widgets[window] and widgets[window].frame) do window = getElementParent(window) end
	local windowX = guiGetPosition(window, false)
	local left, top = windowX - boxWidth - 8, y + height / 2 - 20
	if left < 5 then left = windowX + widgets[window].width + 8 end
	if left + boxWidth > screenX - 5 then
		left, top = clamp(x, 5, screenX - boxWidth - 5), y + height + 8
		if top + boxHeight > screenY - 5 then top = y - boxHeight - 8 end
	end
	top = clamp(top, 5, math.max(5, screenY - boxHeight - 5))
	local r, g, b = getColorFromString("#" .. COLOR.accent)
	dxDrawRectangle(left - 1, top - 1, boxWidth + 2, boxHeight + 2, tocolor(r, g, b, 255), true)
	r, g, b = getColorFromString("#" .. COLOR.window)
	dxDrawRectangle(left, top, boxWidth, boxHeight, tocolor(r, g, b, 255), true)
	r, g, b = getColorFromString("#" .. COLOR.text)
	for index, line in ipairs(help.lines) do
		local lineTop = top + padding + (index - 1) * lineHeight
		dxDrawText(line, left + padding, lineTop, left + boxWidth, lineTop + lineHeight, tocolor(r, g, b, 255), 1, helpFont, "left", "top", false, false, true)
	end
end

---------------------------------------------------------------- Shared

function guiSetText(element, text)
	local widget = widgets[element]
	if not widget or not widget.label then
		native.guiSetText(element, text)
		if helps[element] then placeHelp(element) end
		return true
	end
	native.guiSetText(widget.label, text)
	if helps[element] then placeHelp(element) end
	if widget.border then
		native.guiSetText(element, text)
		drawEdit(element, widget)
	end
	return true
end

function guiGetText(element)
	local widget = widgets[element]
	return native.guiGetText(widget and widget.label and not widget.border and widget.label or element)
end

function guiSetVisible(element, visible)
	local widget = widgets[element]
	if widget and widget.hovered and not visible then
		widget.hovered = false
		if widget.back then drawButton(widget) end
	end
	return native.guiSetVisible(widget and widget.box or element, visible)
end

local disabled = {}

function guiSetEnabled(element, enabled)
	if disabled[element] == not enabled then return true end
	disabled[element] = not enabled
	local widget = widgets[element]
	if widget then widget.disabled = not enabled end
	guiSetAlpha(widget and widget.box or element, enabled and 1 or 0.4)
	return native.guiSetEnabled(element, enabled)
end

addEventHandler("onClientCursorMove", root, updateDrag)
addEventHandler("onClientRender", root, function()
	updateDrag()
	for list in pairs(dirtyLists) do
		if #list.lines == 0 then buildLines(list) end
		drawList(list)
	end
	dirtyLists = {}
	for _, edit in ipairs(editList) do
		drawEdit(edit, widgets[edit])
	end
	if openDropdown and not guiGetVisible(openDropdown.box) then closeDropdown() end
	drawHelp()
end)

-- For tests: outer area of an element
function Skin.getBox(element)
	return widgets[element] and widgets[element].box or element
end
