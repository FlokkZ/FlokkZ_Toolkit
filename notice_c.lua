-- Two notices: the first one as long as the toolkit may not write into the maps, the second one about a new version.
-- The first one is big and in the middle of the screen.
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

---------------------------------------------------------------- New version: opens together with the window until "Later" is clicked

UpdateNotice = {}

local MAX_LINES = 10
local news           -- {version, installed, notes, command}, command = false for players who are not admins
local newsGui
local dismissed      -- version for which "Later" was clicked

-- Breaks the text into lines, because the height of the notice depends on their number
local function wrapText(text, width)
	local measure = guiCreateLabel(0, 0, 10, 10, "", false)
	guiSetFont(measure, fonts.normal)
	guiSetVisible(measure, false)
	local function fits(line)
		guiSetText(measure, line)
		return guiLabelGetTextExtent(measure) <= width
	end
	local lines = {}
	for paragraph in (text .. "\n"):gmatch("(.-)\n") do
		local line = ""
		for word in paragraph:gmatch("%S+") do
			local longer = line == "" and word or line .. " " .. word
			if line ~= "" and not fits(longer) then
				lines[#lines + 1] = line
				line = "   " .. word
			else
				line = longer
			end
		end
		if line ~= "" then lines[#lines + 1] = line end
	end
	local height = guiLabelGetFontHeight(measure)
	destroyElement(measure)
	if #lines > MAX_LINES then
		for i = #lines, MAX_LINES, -1 do lines[i] = nil end
		lines[MAX_LINES] = "... and more, see github.com/FlokkZ/FlokkZ_Toolkit/releases"
	end
	return lines, height
end

local function buildNews()
	if newsGui then destroyElement(newsGui.window) end
	newsGui = {}
	local lines, lineHeight = wrapText(news.notes, px(574) - 4)
	if #lines == 0 then lines = {"See github.com/FlokkZ/FlokkZ_Toolkit/releases"} end
	local notesHeight = math.ceil((#lines * lineHeight + 4) / scale)
	local top = 104 + notesHeight + 12
	local height = top + (news.command and 142 or 104)
	newsGui.window = guiCreateStaticImage((screenX - px(WIDTH)) / 2, math.max(0, math.min(px(200), screenY - px(height))), px(WIDTH), px(height), "white.png", false)
	guiSetProperty(newsGui.window, "ImageColours", "tl:FFFFA500 tr:FFFFA500 bl:FFFFA500 br:FFFFA500")
	local card = box(3, 3, WIDTH - 6, height - 6, "171B21", newsGui.window)
	label(20, 14, 574, 28, "FlokkZ Toolkit: update available", fonts.title, {255, 165, 0}, card)
	label(20, 48, 574, 24, "New version: " .. news.version .. "   (installed: " .. news.installed .. ")", fonts.normal, {232, 236, 241}, card)
	label(20, 78, 574, 24, "What is new:", fonts.bold, {232, 236, 241}, card)
	label(20, 104, 574, notesHeight, table.concat(lines, "\n"), fonts.normal, {232, 236, 241}, card)
	if news.command then
		label(20, top, 180, 34, "Type this into the chat:", fonts.normal, {155, 166, 180}, card)
		newsGui.command = label(0, 0, 374, 34, news.command, fonts.bold, {255, 255, 255}, box(220, top - 6, 374, 34, "0B0D10", card), true)
		label(20, top + 36, 574, 24, "The toolkit restarts, your markers stay in the map.", fonts.normal, {155, 166, 180}, card)
		newsGui.copy = label(0, 0, 180, 34, "Copy command", fonts.bold, {26, 18, 6}, box(20, top + 74, 180, 34, "FFA500", card), true)
		addEventHandler("onClientGUIClick", newsGui.copy, function()
			setClipboard(news.command)
			guiSetText(newsGui.copy, "Copied")
		end, false)
	else
		label(20, top, 574, 24, "Ask an admin of this server to install it.", fonts.normal, {155, 166, 180}, card)
	end
	local x, y = news.command and 210 or 20, news.command and top + 74 or top + 36
	newsGui.later = label(0, 0, 120, 34, "Later", fonts.bold, {232, 236, 241}, box(x, y, 120, 34, "2D3541", card), true)
	addEventHandler("onClientGUIClick", newsGui.later, function()
		dismissed = news.version
		UpdateNotice.hide()
	end, false)
end

-- The missing permission is more important, both would be on top of each other
function UpdateNotice.show()
	if not news or dismissed == news.version or Notice.isOpen() then return end
	if not newsGui then buildNews() end
	guiSetVisible(newsGui.window, true)
	guiBringToFront(newsGui.window)
end

function UpdateNotice.hide()
	if newsGui then guiSetVisible(newsGui.window, false) end
end

addEvent("toolkit:news", true)
addEventHandler("toolkit:news", resourceRoot, function(version, installed, notes, command)
	news = {version = version, installed = installed, notes = notes, command = command}
	if newsGui then
		destroyElement(newsGui.window)
		newsGui = nil
	end
	if Panel.isOpen() then UpdateNotice.show() end
end)