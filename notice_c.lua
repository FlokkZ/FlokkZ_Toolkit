-- Big notice in the middle of the screen as long as the toolkit may not write into the maps.
-- Without that permission a map test silently uses the old values. save.lua decides when it is shown.
-- Has to be loaded before skin_c.lua, because it uses the normal gui functions.

Notice = {}

-- skin_c.lua replaces these later on
local guiCreateStaticImage, guiCreateLabel = guiCreateStaticImage, guiCreateLabel
local guiSetText, guiSetVisible = guiSetText, guiSetVisible

local WIDTH, HEIGHT = 620, 262
local screenX, screenY = guiGetScreenSize()
local scale = math.max(0.8, math.min(1.5, screenY / 1080))
local gui, command

local function px(value)
	return math.floor(value * scale + 0.5)
end

local fonts = {
	title = guiCreateFont("font/NotoSans-Bold.ttf", px(14)) or "default-bold-small",
	bold = guiCreateFont("font/NotoSans-Bold.ttf", px(11)) or "default-bold-small",
	normal = guiCreateFont("font/NotoSans-Regular.ttf", px(11)) or "default-normal",
}

local function box(x, y, width, height, color, parent)
	local image = guiCreateStaticImage(px(x), px(y), px(width), px(height), "white.png", false, parent)
	guiSetProperty(image, "ImageColours", ("tl:FF%s tr:FF%s bl:FF%s br:FF%s"):format(color, color, color, color))
	return image
end

local function label(x, y, width, height, text, font, color, parent, centered)
	local element = guiCreateLabel(px(x), px(y), px(width), px(height), text, false, parent)
	guiSetFont(element, font)
	guiLabelSetColor(element, unpack(color))
	guiLabelSetHorizontalAlign(element, centered and "center" or "left", not centered)
	guiLabelSetVerticalAlign(element, centered and "center" or "top")
	return element
end

local function build()
	gui = {}
	local x, y = (screenX - px(WIDTH)) / 2, math.min(px(200), screenY - px(HEIGHT))
	gui.window = guiCreateStaticImage(x, y, px(WIDTH), px(HEIGHT), "white.png", false)
	guiSetProperty(gui.window, "ImageColours", "tl:FFFFA500 tr:FFFFA500 bl:FFFFA500 br:FFFFA500")
	local card = box(3, 3, WIDTH - 6, HEIGHT - 6, "171B21", gui.window)
	label(20, 14, 574, 28, "FlokkZ Toolkit: one step is missing", fonts.title, {255, 165, 0}, card)
	label(20, 48, 574, 66, "The toolkit may not write into your maps yet. A map test and the saved map therefore use OLD values or none at all, no matter what the editor shows.\nType this once as admin into the console (F8) or the server console:", fonts.normal, {232, 236, 241}, card)
	local field = box(20, 132, 574, 34, "0B0D10", card)
	gui.command = label(0, 0, 574, 34, "", fonts.bold, {255, 255, 255}, field, true)
	label(20, 174, 574, 22, "Then save the map again. This notice disappears on its own.", fonts.normal, {155, 166, 180}, card)
	gui.copy = label(0, 0, 180, 34, "Copy command", fonts.bold, {26, 18, 6}, box(20, 208, 180, 34, "FFA500", card), true)
	gui.later = label(0, 0, 120, 34, "Later", fonts.bold, {232, 236, 241}, box(210, 208, 120, 34, "2D3541", card), true)

	addEventHandler("onClientGUIClick", gui.copy, function()
		setClipboard(command)
		guiSetText(gui.copy, "Copied")
	end, false)
	addEventHandler("onClientGUIClick", gui.later, Notice.hide, false)
end

function Notice.show(text)
	if not gui then build() end
	command = text
	guiSetText(gui.command, command)
	guiSetText(gui.copy, "Copy command")
	guiSetVisible(gui.window, true)
	guiBringToFront(gui.window)
end

function Notice.hide()
	if gui then guiSetVisible(gui.window, false) end
end

function Notice.isOpen()
	return gui and guiGetVisible(gui.window) or false
end

-- text = command that is still needed, false = everything is allowed
addEvent("toolkit:permission", true)
addEventHandler("toolkit:permission", resourceRoot, function(text)
	if text then Notice.show(text) else Notice.hide() end
end)