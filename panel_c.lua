-- The window: one main tab per function at the top (Jump, Backwards, Teleport, SF, Blow), below it the tabs of that function

Panel = {}

local MAX_HEIGHT, MIN_SPEED, MAX_SPEED = 2000, 10, 1500 -- limits when typing
local SLIDER_HEIGHT, SLIDER_SPEED = 200, 700            -- right end of the sliders
local MAX_CURVE = 2000
local MIN_SIZE, MAX_SIZE, SLIDER_SIZE = 0.1, 100, 20     -- marker size: limits when typing, right end of the slider
local MIN_POWER, MAX_POWER, SLIDER_POWER = 10, 1000, 300 -- strength in %: limits when typing, right end of the slider
local MIN_TURN, MAX_TURN = 5, 180                         -- Blow: allowed difference in degrees
local MIN_DIST, MAX_DIST, SLIDER_DIST = 0.5, 100, 20      -- Blow: allowed distance in m, right end of the slider
local MAX_DELAY, SLIDER_DELAY = 60, 10                   -- duration in s: limit when typing, right end of the slider
local TYPE_BUTTONS = {{"arrow", "Arrow", 58}, {"checkpoint", "Checkpoint", 90}, {"corona", "Corona", 66}, {"cylinder", "Cylinder", 70}, {"ring", "Ring", 48}}
local TARGET_STEP = 0.5                                  -- m per click on - or +
local CLICK_DELAY = 300                                  -- ms after opening in which clicks do not count
local CAMERA_MODE, CURSOR_MODE = 1, 2                    -- same as in editor_main

-- target, look, lists, tabs, listTabs, kindTabs: one entry per function (jump, back, tele, sf, blow)
local gui = {target = {}, look = {}, lists = {}, tabs = {}, listTabs = {}, kindTabs = {}}
local inputs = {}      -- everything that is grayed out for a locked jump
local openedAt = 0
local listed, listUpdated -- what the list currently shows
local revertTimer      -- runs while "Discard changes" waits for the second click
local edits = {}       -- all text fields
local updating = false -- changes made by the script are not user input
local shown = {}       -- values last set by the script, in case MTA reports the change later
local previousInputMode
local switchedToCursor = false -- the window turned on the cursor mode
local focusedEdit              -- own field that is being typed in

local function clamp(value, low, high)
	return math.max(low, math.min(high, value))
end

local function number(value)
	return (string.gsub(string.format("%.1f", value), "%.0$", ""))
end

-- The height slider is finer at the bottom than at the top
local function heightToSlider(height) return math.sqrt(clamp(height / SLIDER_HEIGHT, 0, 1)) * 100 end
local function sliderToHeight(position) return math.floor((position / 100) ^ 2 * SLIDER_HEIGHT * 2 + 0.5) / 2 end
local function speedToSlider(speed) return clamp((speed - MIN_SPEED) / (SLIDER_SPEED - MIN_SPEED), 0, 1) * 100 end
local function sliderToSpeed(position) return math.floor(MIN_SPEED + position / 100 * (SLIDER_SPEED - MIN_SPEED) + 0.5) end

-- The range of the curve slider depends on the jump distance, it snaps to 0 in the middle
local function curveRange()
	return math.max(20, Jumps.getFlight(Jumps.edit).distance / 2)
end
local function curveToSlider(curve) return clamp(50 + curve / curveRange() * 50, 0, 100) end
local function sliderToCurve(position)
	if math.abs(position - 50) < 1.5 then return 0 end
	return math.floor((position - 50) / 50 * curveRange() * 2 + 0.5) / 2
end

local function sizeToSlider(size) return clamp(size / SLIDER_SIZE, 0, 1) * 100 end
local function sliderToSize(position) return math.max(0.5, math.floor(position / 100 * SLIDER_SIZE * 2 + 0.5) / 2) end

local function powerToSlider(power) return clamp(power / SLIDER_POWER, 0, 1) * 100 end
local function sliderToPower(position)
	local power = position / 100 * SLIDER_POWER
	if math.abs(power - 100) < 5 then return 100 end -- snaps to "same speed"
	return math.max(MIN_POWER, math.floor(power / 5 + 0.5) * 5)
end

local function hex(r, g, b)
	return string.format("%02X%02X%02X", r, g, b)
end

local function paint(image, color)
	guiSetProperty(image, "ImageColours", string.format("tl:FF%s tr:FF%s bl:FF%s br:FF%s", color, color, color, color))
end

-- Color palette: gray at the top, below it all colors from light to dark
local function paletteColor(column, row, columns)
	if row == 0 then
		local value = math.floor((1 - column / (columns - 1)) * 255 + 0.5)
		return value, value, value
	end
	local light = ({0.78, 0.5, 0.36, 0.2})[row]
	local chroma = 1 - math.abs(2 * light - 1)
	local function channel(offset)
		local h = (column / columns * 6 + offset) % 6
		return math.floor((light - chroma / 2 + chroma * clamp(math.abs(h - 3) - 1, 0, 1)) * 255 + 0.5)
	end
	return channel(0), channel(4), channel(2)
end

local function setText(edit, text)
	shown[edit] = text
	guiSetText(edit, text)
end

local function setBar(bar, position)
	shown[bar] = position
	guiScrollBarSetScrollPosition(bar, position)
end

-- Locked jumps can only be viewed
local function isEditable()
	return Jumps.edit ~= nil and not Jumps.isLocked()
end

local function isInput(element)
	if updating or not isEditable() then return false end
	if edits[element] then
		if guiGetText(element) == shown[element] then return false end
	elseif shown[element] and math.abs(guiScrollBarGetScrollPosition(element) - shown[element]) < 0.05 then
		return false
	end
	shown[element] = nil
	return true
end

-- "Discard changes" asks for confirmation on the button itself
local function resetRevert()
	if revertTimer then
		killTimer(revertTimer)
		revertTimer = nil
	end
	guiSetText(gui.revert, "Discard changes")
end

-- jump = nil: only the list is open
local function refreshLock(jump)
	local locked = not jump or jump.jumpDone == 1
	for _, element in ipairs(inputs) do
		guiSetEnabled(element, not locked)
	end
	guiSetText(gui.window, not jump and "FlokkZ Toolkit" or string.format("FlokkZ Toolkit: %s%s", Panel.getName(jump), locked and " (locked)" or ""))
	guiSetVisible(gui.retarget, KINDS[Jumps.kind].target == true)
	guiSetVisible(gui.unlock, jump ~= nil and locked) -- locking is done in the list
	guiSetVisible(gui.revert, not locked and jump.saved ~= nil)
	if not jump then
		guiSetText(gui.info, string.format("No marker open. J places a new one (%s),\nor click \"Go\" in the list.", KINDS[Jumps.kind].name))
	end
end

function Panel.getName(jump)
	for _, entry in ipairs(Jumps.list(jump.kind)) do
		if entry.jump.marker == jump.marker then return entry.name end
	end
	return KINDS[jump.kind].name
end

-- Only refill the list when something changed, otherwise it jumps while scrolling
local function refreshList()
	local list, parts = Jumps.list(), {Jumps.kind}
	local widget = gui.lists[Jumps.kind]
	for _, entry in ipairs(list) do
		parts[#parts + 1] = table.concat({tostring(entry.jump.marker), entry.name, entry.jump.jumpDone, entry.jump.jumpLine or "",
			tostring(entry.jump == Jumps.edit)}, "|")
	end
	local state = table.concat(parts, "\n")
	listUpdated = getTickCount()
	if state == listed then return end
	listed = state
	guiGridListClear(widget.list)
	for _, entry in ipairs(list) do
		local jump = entry.jump
		local row = guiGridListAddRow(widget.list)
		local function cell(column, text, r, g, b)
			guiGridListSetItemText(widget.list, row, column, text, false, false)
			guiGridListSetItemColor(widget.list, row, column, r, g, b)
		end
		if jump == Jumps.edit then cell(widget.name, entry.name, 255, 165, 0) else cell(widget.name, entry.name, 255, 255, 255) end
		if jump.jumpDone == 1 then cell(widget.lock, "On", 255, 90, 90) else cell(widget.lock, "Off", 150, 150, 150) end
		if widget.line then
			if jump.jumpLine == 1 then cell(widget.line, "On", 90, 220, 90) else cell(widget.line, "Off", 150, 150, 150) end
		end
		cell(widget.teleport, "Go", 90, 180, 255)
		guiGridListSetItemData(widget.list, row, widget.name, jump.marker)
	end
end

local function onListClick(widget)
	local row, column = guiGridListGetSelectedItem(widget.list)
	if not row or row < 0 then return end
	local marker = guiGridListGetItemData(widget.list, row, widget.name)
	guiGridListSetSelectedItem(widget.list, -1, -1) -- the same click should work again
	local jump = isElement(marker) and Jumps.read(marker)
	if not jump then return end
	if column == widget.lock then
		Jumps.setLocked(jump, jump.jumpDone ~= 1)
	elseif widget.line and column == widget.line then
		Jumps.setLine(jump, jump.jumpLine ~= 1)
	elseif column == widget.teleport then
		return Jumps.teleport(marker)
	end
	Panel.refresh()
end

local function refreshLook(jump, skip)
	local look = gui.look[jump.kind]
	if skip ~= look.size then setText(look.size, number(jump.size)) end
	if skip ~= look.sizeBar then setBar(look.sizeBar, sizeToSlider(jump.size)) end
	if skip ~= look.color then setText(look.color, hex(jump.r, jump.g, jump.b)) end
	paint(look.colorPreview, hex(jump.r, jump.g, jump.b))
	guiCheckBoxSetSelected(look.visible, jump.visible)
	local tilted = Jumps.isTilted(jump)
	if look.tilt then guiCheckBoxSetSelected(look.tilt, jump.blowTilt > 0) end
	for _, info in ipairs(TYPE_BUTTONS) do
		Skin.setActive(look.typeButtons[info[1]], info[1] == jump.type)
		if info[1] == jump.type then guiSetText(look.type, "Type: " .. info[2] .. (tilted and (jump.blowEnds == 1 and " (tube from end to end)" or " (tilted like the car)") or Jumps.isFlat(info[1]) and " (works at any height)" or "")) end
	end
end

local function refreshBackwards(jump, skip)
	updating = true
	if skip ~= gui.power then setText(gui.power, number(jump.backPower)) end
	if skip ~= gui.powerBar then setBar(gui.powerBar, powerToSlider(jump.backPower)) end
	refreshLook(jump, skip)
	refreshLock(jump)
	guiSetText(gui.info, string.format("Enter at 200 km/h,\nget shot back at %.0f km/h.", 200 * jump.backPower / 100))
	updating = false
end

local function refreshTarget(jump, skip)
	for field, edit in pairs(gui.target[jump.kind]) do
		if skip ~= edit then setText(edit, (string.gsub(string.format("%.2f", jump[field]), "%.?0+$", ""))) end
	end
end

local function refreshTeleport(jump, skip)
	updating = true
	if skip ~= gui.angle then setText(gui.angle, number(jump.teleAngle)) end
	if skip ~= gui.angleBar then setBar(gui.angleBar, jump.teleAngle / 360 * 100) end
	if skip ~= gui.telePower then setText(gui.telePower, number(jump.telePower)) end
	if skip ~= gui.telePowerBar then setBar(gui.telePowerBar, powerToSlider(jump.telePower)) end
	if skip ~= gui.delay then setText(gui.delay, number(jump.teleDelay)) end
	if skip ~= gui.delayBar then setBar(gui.delayBar, clamp(jump.teleDelay / SLIDER_DELAY, 0, 1) * 100) end
	guiCheckBoxSetSelected(gui.teleKeep, jump.teleKeep == 1)
	refreshTarget(jump, skip)
	refreshLook(jump, skip)
	refreshLock(jump)
	if jump.teleKeep == 1 then
		for _, element in ipairs({gui.angle, gui.angleBar, gui.cameraAngle}) do
			guiSetEnabled(element, false)
		end
	end
	guiSetText(gui.info, string.format("%s\n%s",
		jump.telePower == 0 and "The car stands still at the target." or string.format("Enter at 200 km/h, leave the target at %.0f km/h.", 200 * jump.telePower / 100),
		jump.teleDelay == 0 and "Teleports instantly." or string.format("The car waits in the marker for %s s first.", number(jump.teleDelay))))
	updating = false
end

local function refreshSf(jump, skip)
	updating = true
	if skip ~= gui.flySpeed then setText(gui.flySpeed, number(jump.flySpeed)) end
	if skip ~= gui.flySpeedBar then setBar(gui.flySpeedBar, speedToSlider(jump.flySpeed)) end
	if skip ~= gui.flyPower then setText(gui.flyPower, number(jump.flyPower)) end
	if skip ~= gui.flyPowerBar then setBar(gui.flyPowerBar, jump.flyPower) end
	if skip ~= gui.turnPower then setText(gui.turnPower, number(jump.turnPower)) end
	if skip ~= gui.turnPowerBar then setBar(gui.turnPowerBar, jump.turnPower) end
	guiCheckBoxSetSelected(gui.flyOwn, jump.flyOwn == 1)
	guiCheckBoxSetSelected(gui.flyTurn, jump.flyTurn == 1)
	local boost = SlowbugFix.getTurnBoost(jump.turnPower)
	guiSetText(gui.turnInfo, jump.flyTurn ~= 1 and "Off: the car just keeps rotating."
		or not boost and "Direct: instantly in the exact recorded rotation."
		or boost == 1 and "Rotates as fast as when it was placed."
		or string.format("Rotates %.1f times as fast as when it was placed.", boost))
	refreshLook(jump, skip)
	refreshLock(jump)
	if jump.flyOwn == 1 then
		guiSetEnabled(gui.flySpeed, false)
		guiSetEnabled(gui.flySpeedBar, false)
	end
	if jump.flyTurn ~= 1 then
		guiSetEnabled(gui.turnPower, false)
		guiSetEnabled(gui.turnPowerBar, false)
	end
	guiSetText(gui.info, jump.flyPower >= 100 and "Too far left or right:\nthe car is instantly back on the exact flight path."
		or jump.flyPower <= 0 and "The flight path is not corrected."
		or string.format("Too far left or right:\n%.0f %% of the deviation is corrected smoothly.", jump.flyPower))
	updating = false
end

local function refreshBlow(jump, skip)
	updating = true
	if skip ~= gui.blowTurn then setText(gui.blowTurn, number(jump.blowTurn)) end
	if skip ~= gui.blowTurnBar then setBar(gui.blowTurnBar, clamp((jump.blowTurn - MIN_TURN) / (MAX_TURN - MIN_TURN), 0, 1) * 100) end
	if skip ~= gui.blowDist then setText(gui.blowDist, number(jump.blowDist)) end
	if skip ~= gui.blowDistBar then setBar(gui.blowDistBar, clamp(jump.blowDist / SLIDER_DIST, 0, 1) * 100) end
	guiCheckBoxSetSelected(gui.blowDir, jump.blowDir == 1)
	guiCheckBoxSetSelected(gui.blowPos, jump.blowPos == 1)
	refreshLook(jump, skip)
	refreshLock(jump)
	if not Jumps.isFlat(jump.type) then guiSetEnabled(gui.look.blow.tilt, false) end
	local free = Jumps.isTilted(jump) and jump.blowEnds == 1
	if free then guiSetEnabled(gui.blowPos, false) end -- across the track any lane is fine
	if jump.blowPos ~= 1 or free then
		guiSetEnabled(gui.blowDist, false)
		guiSetEnabled(gui.blowDistBar, false)
	end
	guiSetText(gui.info, string.format("Remembered: the car drives %s.\n%s", Jumps.getBlowStyle(jump),
		jump.blowTurn >= MAX_TURN and "The rotation does not matter." or string.format("More than %.0f° off: it explodes.", jump.blowTurn)))
	updating = false
end

-- skip = field that is being typed in
function Panel.refresh(skip)
	local jump = Jumps.edit
	refreshList()
	if not jump then return refreshLock(nil) end
	if jump.kind == "back" then return refreshBackwards(jump, skip) end
	if jump.kind == "tele" then return refreshTeleport(jump, skip) end
	if jump.kind == "sf" then return refreshSf(jump, skip) end
	if jump.kind == "blow" then return refreshBlow(jump, skip) end
	local flight = Jumps.getFlight(jump)
	local automatic, boost = jump.jumpSpeed <= 0, flight.boost
	updating = true
	if skip ~= gui.height then setText(gui.height, number(math.max(jump.jumpHeight, 0))) end
	if skip ~= gui.speed then setText(gui.speed, number(automatic and flight.kmh or jump.jumpSpeed)) end
	if skip ~= gui.heightBar then setBar(gui.heightBar, heightToSlider(jump.jumpHeight)) end
	if skip ~= gui.speedBar then setBar(gui.speedBar, speedToSlider(automatic and flight.kmh or jump.jumpSpeed)) end
	if skip ~= gui.curve then setText(gui.curve, number(jump.jumpCurve)) end
	if skip ~= gui.curveBar then setBar(gui.curveBar, curveToSlider(jump.jumpCurve)) end
	guiCheckBoxSetSelected(gui.automatic, automatic)
	guiCheckBoxSetSelected(gui.keep, jump.jumpKeep == 1)
	guiCheckBoxSetSelected(gui.after, jump.jumpAfter > 0)
	guiCheckBoxSetSelected(gui.boost, boost == true)
	guiSetText(gui.automatic, boost and "Keep own speed" or "Automatic (normal fall)")

	local vx, vy, vz = JumpFlight.velocityAt(flight, flight.time)
	local landSpeed = jump.jumpAfter > 0 and jump.jumpAfter or math.sqrt(vx * vx + vy * vy + vz * vz) * 3.6
	if skip ~= gui.land then setText(gui.land, number(landSpeed)) end
	if skip ~= gui.landBar then setBar(gui.landBar, speedToSlider(landSpeed)) end

	refreshTarget(jump, skip)
	refreshLook(jump, skip)
	refreshLock(jump)
	if jump.jumpAfter <= 0 then
		guiSetEnabled(gui.land, false)
		guiSetEnabled(gui.landBar, false)
	end
	if boost then
		-- A boost has no height, landing or curve
		for _, element in ipairs({gui.height, gui.heightBar, gui.keep, gui.after, gui.land, gui.landBar, gui.curve, gui.curveBar, gui.straight}) do
			guiSetEnabled(element, false)
		end
	end

	local landing = jump.jumpKeep == 1 and "Landing at entry speed"
		or string.format("Landing at %.0f km/h", landSpeed)
	guiSetText(gui.info, string.format("Distance %.0f m, flight time %.1f s\n%s", flight.distance, flight.time, landing))
	if boost then
		guiSetText(gui.info, "A single push, then the car drives on normally.\nOnly the direction of the target matters.")
	end

	-- Angle between the straight line and the direction at landing
	local angle = math.deg(math.atan2(4 * math.abs(jump.jumpCurve), math.max(flight.distance, 1)))
	guiSetText(gui.curveInfo, boost and "A boost always goes straight." or jump.jumpCurve == 0 and "The jump flies straight."
		or string.format("Curve to the %s, landing turned %.0f° to the %s.", jump.jumpCurve > 0 and "right" or "left",
			angle, jump.jumpCurve > 0 and "left" or "right"))
	updating = false
end

local function setHeight(value, from)
	if not isEditable() or not value or Jumps.edit.jumpHeight < 0 then return end
	Jumps.edit.jumpHeight = clamp(value, 0, MAX_HEIGHT)
	Jumps.changed()
	Panel.refresh(from)
end

local function setSpeed(value, from)
	if not isEditable() or not value then return end
	Jumps.edit.jumpSpeed = value > 0 and clamp(value, MIN_SPEED, MAX_SPEED) or 0
	Jumps.changed()
	Panel.refresh(from)
end

-- Fixed speed after landing, 0 = off. Rules out the entry speed
local function setLandSpeed(value, from)
	if not isEditable() or not value or Jumps.edit.jumpHeight < 0 then return end
	Jumps.edit.jumpAfter = value > 0 and clamp(value, MIN_SPEED, MAX_SPEED) or 0
	if value > 0 then Jumps.edit.jumpKeep = 0 end
	Jumps.changed()
	Panel.refresh(from)
end

-- The boost is stored as height -1, so it ends up in the jump.lua without extra work
local function setBoost(enabled)
	local jump = Jumps.edit
	if not isEditable() or (jump.jumpHeight < 0) == enabled then return end
	if enabled then
		jump.heightBefore = jump.jumpHeight
		jump.jumpHeight = -1
	else
		jump.jumpHeight = jump.heightBefore or 5
	end
	Jumps.changed()
	Panel.refresh()
end

local function setCurve(value, from)
	if not isEditable() or not value then return end
	Jumps.edit.jumpCurve = clamp(value, -MAX_CURVE, MAX_CURVE)
	Jumps.changed()
	Panel.refresh(from)
end

local function setSize(value, from)
	if not isEditable() or not value then return end
	Jumps.edit.size = clamp(value, MIN_SIZE, MAX_SIZE)
	Jumps.lookChanged()
	Panel.refresh(from)
end

local function setColor(r, g, b, from)
	if not isEditable() then return end
	Jumps.edit.r, Jumps.edit.g, Jumps.edit.b = r, g, b
	Jumps.lookChanged()
	Panel.refresh(from)
end

local function setPower(value, from)
	if not isEditable() or not value then return end
	Jumps.edit.backPower = clamp(value, MIN_POWER, MAX_POWER)
	Jumps.changed()
	Panel.refresh(from)
end

-- Field of the open marker that needs no check of its own (Teleport, SF, Blow)
local function setValue(field, value, from)
	if not isEditable() or not value then return end
	Jumps.edit[field] = value
	Jumps.setDefault(Jumps.edit.kind, field, value)
	Jumps.changed()
	Panel.refresh(from)
end

-- field = jumpX, jumpY or jumpZ
local function setTarget(field, value, from)
	local jump = Jumps.edit
	if not jump or not value or math.abs(value) > 20000 then return end
	local target = {jumpX = jump.jumpX, jumpY = jump.jumpY, jumpZ = jump.jumpZ}
	target[field] = value
	if Jumps.setTarget(target.jumpX, target.jumpY, target.jumpZ) then Panel.refresh(from) end
end

local function typed(edit)
	return tonumber((string.gsub(guiGetText(edit), ",", ".")))
end

-- The click that opened the window must not trigger anything in it
local function onClick(element, handler)
	addEventHandler("onClientGUIClick", element, function()
		if getTickCount() - openedAt < CLICK_DELAY then return Panel.refresh() end
		handler()
	end, false)
end

local function registerEdit(edit)
	edits[edit] = true
	inputs[#inputs + 1] = edit
	addEventHandler("onClientGUIFocus", edit, function() focusedEdit = edit end, false)
	addEventHandler("onClientGUIBlur", edit, function()
		if focusedEdit == edit then focusedEdit = nil end
	end, false)
end

-- Tab "Marker": size, type, visibility and color, the same for every function
local function buildLookTab(kind)
	local tab, look = guiCreateTab("Marker", gui.tabs[kind]), {}
	gui.look[kind] = look
	guiCreateLabel(10, 4, 200, 18, "Size", false, tab)
	look.sizeBar = guiCreateScrollBar(10, 22, 265, 20, true, false, tab)
	look.size = guiCreateEdit(285, 18, 65, 26, "", false, tab)
	look.type = guiCreateLabel(10, 46, 340, 18, "Type", false, tab)
	look.typeButtons = {}
	local x = 10
	for _, info in ipairs(TYPE_BUTTONS) do
		local button = guiCreateButton(x, 64, info[3], 23, info[2], false, tab)
		x = x + info[3] + 2
		look.typeButtons[info[1]] = button
		inputs[#inputs + 1] = button
		onClick(button, function()
			if not isEditable() then return end
			Jumps.setType(info[1])
			Panel.refresh()
		end)
	end
	look.visible = guiCreateCheckBox(10, 90, kind == "blow" and 200 or 340, 20, "Visible", true, false, tab)
	if kind == "blow" then
		-- Only for Cylinder and Checkpoint, the other types have no direction
		look.tilt = guiCreateCheckBox(220, 90, 130, 20, "Tilted tube", true, false, tab)
		inputs[#inputs + 1] = look.tilt
		onClick(look.tilt, function()
			if not isEditable() then return end
			local tilted = guiCheckBoxGetSelected(look.tilt)
			Jumps.setTilt(tilted)
			Jumps.setDefault("blow", "blowTilt", tilted and 1 or 0)
			Panel.refresh()
		end)
	end
	guiCreateLabel(10, 116, 50, 18, "Color", false, tab)
	look.colorPreview = guiCreateStaticImage(60, 114, 215, 20, "white.png", false, tab)
	look.color = guiCreateEdit(285, 111, 65, 26, "", false, tab)
	guiEditSetMaxLength(look.color, 7)
	local columns = 18
	for row = 0, 4 do
		for column = 0, columns - 1 do
			local r, g, b = paletteColor(column, row, columns)
			local swatch = guiCreateStaticImage(10 + column * 19, 140 + row * 18, 18, 17, "white.png", false, tab)
			paint(swatch, hex(r, g, b))
			inputs[#inputs + 1] = swatch
			onClick(swatch, function() setColor(r, g, b) end)
		end
	end
	registerEdit(look.size)
	registerEdit(look.color)
	inputs[#inputs + 1] = look.sizeBar
	inputs[#inputs + 1] = look.visible

	addEventHandler("onClientGUIScroll", look.sizeBar, function()
		if isInput(look.sizeBar) then setSize(sliderToSize(guiScrollBarGetScrollPosition(look.sizeBar)), look.sizeBar) end
	end, false)
	addEventHandler("onClientGUIChanged", look.size, function()
		local value = typed(look.size)
		if isInput(look.size) and value and value > 0 then setSize(value, look.size) end
	end, false)
	addEventHandler("onClientGUIChanged", look.color, function()
		local r, g, b = string.match(guiGetText(look.color), "^#?(%x%x)(%x%x)(%x%x)$")
		if isInput(look.color) and r then setColor(tonumber(r, 16), tonumber(g, 16), tonumber(b, 16), look.color) end
	end, false)
	onClick(look.visible, function()
		if not isEditable() then return end
		Jumps.edit.visible = guiCheckBoxGetSelected(look.visible)
		Jumps.lookChanged()
		Panel.refresh()
	end)
end

-- Tab "Target": coordinates to type in
local function buildTargetTab(kind)
	local tab, target = guiCreateTab("Target", gui.tabs[kind]), {}
	gui.target[kind] = target
	for i, axis in ipairs({{"jumpX", "X"}, {"jumpY", "Y"}, {"jumpZ", "Z (height)"}}) do
		local field, y = axis[1], 10 + (i - 1) * 32
		guiCreateLabel(10, y + 4, 70, 18, axis[2], false, tab)
		local minus = guiCreateButton(85, y, 34, 26, "-", false, tab)
		local edit = guiCreateEdit(124, y, 110, 26, "", false, tab)
		local plus = guiCreateButton(239, y, 34, 26, "+", false, tab)
		target[field] = edit
		registerEdit(edit)
		inputs[#inputs + 1] = minus
		inputs[#inputs + 1] = plus
		addEventHandler("onClientGUIChanged", edit, function()
			if isInput(edit) then setTarget(field, typed(edit), edit) end
		end, false)
		onClick(minus, function()
			if Jumps.edit then setTarget(field, Jumps.edit[field] - TARGET_STEP) end
		end)
		onClick(plus, function()
			if Jumps.edit then setTarget(field, Jumps.edit[field] + TARGET_STEP) end
		end)
	end
	local hint = guiCreateLabel(10, 110, 340, 80, "Or use the mouse: click the point at the target, hold and move it.\n\"New target\" sets it from scratch, even if you are far away.", false, tab)
	guiLabelSetHorizontalAlign(hint, "left", true)
end

-- Tab "List": all markers of this function. Backwards has no line to a target
local function buildListTab(kind)
	local tab, widget = guiCreateTab("List", gui.tabs[kind]), {}
	gui.listTabs[kind], gui.lists[kind] = tab, widget
	widget.list = guiCreateGridList(5, 5, 358, 206, false, tab)
	guiGridListSetSelectionMode(widget.list, 2) -- single cells
	guiGridListSetSortingEnabled(widget.list, false)
	widget.name = guiGridListAddColumn(widget.list, "Start point", kind == "back" and 0.52 or 0.42)
	widget.lock = guiGridListAddColumn(widget.list, "Lock", 0.15)
	if kind ~= "back" then widget.line = guiGridListAddColumn(widget.list, "Line", 0.15) end
	widget.teleport = guiGridListAddColumn(widget.list, "Teleport", 0.18)
	guiCreateLabel(8, 214, 310, 18, "Click On/Off or Go.", false, tab)
	onClick(widget.list, function() onListClick(widget) end)
end

local function buildKindTab(kind)
	gui.kindTabs[kind] = guiCreateTab(KINDS[kind].name, gui.top)
	gui.tabs[kind] = guiCreateTabPanel(2, 4, 374, 268, false, gui.kindTabs[kind])
	addEventHandler("onClientGUITabSwitched", gui.kindTabs[kind], function() Jumps.setKind(kind) end, false)
	return gui.tabs[kind]
end

local function buildBackwards()
	local tab = guiCreateTab("Push", buildKindTab("back"))
	guiCreateLabel(10, 8, 340, 18, "Strength in % (100 = back at the same speed)", false, tab)
	gui.powerBar = guiCreateScrollBar(10, 28, 265, 20, true, false, tab)
	gui.power = guiCreateEdit(285, 24, 65, 26, "", false, tab)
	local same = guiCreateButton(10, 58, 190, 28, "Same speed (100 %)", false, tab)
	local hint = guiCreateLabel(10, 98, 340, 90, "Shoots the car back to where it came from. The car does not turn around.\n\nBelow 100 % it is slower afterwards, above 100 % it is faster.", false, tab)
	guiLabelSetHorizontalAlign(hint, "left", true)
	registerEdit(gui.power)
	inputs[#inputs + 1] = gui.powerBar
	inputs[#inputs + 1] = same
	addEventHandler("onClientGUIScroll", gui.powerBar, function()
		if isInput(gui.powerBar) then setPower(sliderToPower(guiScrollBarGetScrollPosition(gui.powerBar)), gui.powerBar) end
	end, false)
	addEventHandler("onClientGUIChanged", gui.power, function()
		local value = typed(gui.power)
		if isInput(gui.power) and value and value >= MIN_POWER then setPower(value, gui.power) end
	end, false)
	onClick(same, function() setPower(100) end)
	buildLookTab("back")
	buildListTab("back")
end

-- Slider and text field for one field. Typed values out of range: too large is capped, too small is ignored
local function connect(field, bar, edit, fromSlider, minimum, maximum)
	registerEdit(edit)
	inputs[#inputs + 1] = bar
	addEventHandler("onClientGUIScroll", bar, function()
		if isInput(bar) then setValue(field, fromSlider(guiScrollBarGetScrollPosition(bar)), bar) end
	end, false)
	addEventHandler("onClientGUIChanged", edit, function()
		local value = typed(edit)
		if isInput(edit) and value and value >= minimum then setValue(field, math.min(value, maximum), edit) end
	end, false)
end

local function sliderToAngle(position) return math.floor(position / 100 * 72 + 0.5) * 5 end

local function buildSf()
	local tab = guiCreateTab("Flight path", buildKindTab("sf"))
	guiCreateLabel(10, 6, 340, 18, "Correction (left = soft, right = direct)", false, tab)
	gui.flyPowerBar = guiCreateScrollBar(10, 26, 265, 20, true, false, tab)
	gui.flyPower = guiCreateEdit(285, 22, 65, 26, "", false, tab)
	guiCreateLabel(10, 62, 340, 18, "Speed afterwards (km/h)", false, tab)
	gui.flySpeedBar = guiCreateScrollBar(10, 82, 265, 20, true, false, tab)
	gui.flySpeed = guiCreateEdit(285, 78, 65, 26, "", false, tab)
	gui.flyOwn = guiCreateCheckBox(10, 108, 340, 20, "Keep own speed", false, false, tab)
	local hint = guiCreateLabel(10, 140, 340, 90, "While driving, Num 1 records your flight path and Num 3 deletes the last point.\n\nNew points get the settings you changed here last.", false, tab)
	guiLabelSetHorizontalAlign(hint, "left", true)

	local turnTab = guiCreateTab("Rotation", gui.tabs.sf)
	gui.flyTurn = guiCreateCheckBox(10, 8, 340, 20, "Correct rotation (turn velocity)", false, false, turnTab)
	guiCreateLabel(10, 38, 340, 18, "Strength (left = soft, far right = direct)", false, turnTab)
	gui.turnPowerBar = guiCreateScrollBar(10, 58, 265, 20, true, false, turnTab)
	gui.turnPower = guiCreateEdit(285, 54, 65, 26, "", false, turnTab)
	gui.turnInfo = guiCreateLabel(10, 88, 340, 34, "", false, turnTab)
	guiLabelSetHorizontalAlign(gui.turnInfo, "left", true)
	guiLabelSetColor(gui.turnInfo, 255, 165, 0)

	local function whole(position) return position >= 98 and 100 or math.floor(position + 0.5) end
	connect("flyPower", gui.flyPowerBar, gui.flyPower, whole, 0, 100)
	connect("flySpeed", gui.flySpeedBar, gui.flySpeed, sliderToSpeed, MIN_SPEED, MAX_SPEED)
	connect("turnPower", gui.turnPowerBar, gui.turnPower, whole, 0, 100)
	for _, field in ipairs({"flyOwn", "flyTurn"}) do
		inputs[#inputs + 1] = gui[field]
		onClick(gui[field], function() setValue(field, guiCheckBoxGetSelected(gui[field]) and 1 or 0) end)
	end
	buildLookTab("sf")
	buildListTab("sf")
end

local function buildBlow()
	local tab = guiCreateTab("Detection", buildKindTab("blow"))
	guiCreateLabel(10, 6, 340, 18, "How many degrees the rotation may differ", false, tab)
	gui.blowTurnBar = guiCreateScrollBar(10, 26, 265, 20, true, false, tab)
	gui.blowTurn = guiCreateEdit(285, 22, 65, 26, "", false, tab)
	gui.blowDir = guiCreateCheckBox(10, 54, 340, 20, "Check driving direction, too (same limit)", true, false, tab)
	gui.blowPos = guiCreateCheckBox(10, 82, 340, 20, "Check distance to the line, too (m)", true, false, tab)
	gui.blowDistBar = guiCreateScrollBar(10, 108, 265, 20, true, false, tab)
	gui.blowDist = guiCreateEdit(285, 104, 65, 26, "", false, tab)
	gui.blowFlip = guiCreateButton(10, 138, 265, 26, "Turn car around (forwards / backwards)", false, tab)
	local hint = guiCreateLabel(10, 172, 340, 60, "While driving, Num 2 remembers your car, Num 3 deletes the last marker. New markers use the settings from here.", false, tab)
	guiLabelSetHorizontalAlign(hint, "left", true)

	connect("blowTurn", gui.blowTurnBar, gui.blowTurn, function(position)
		return math.floor((MIN_TURN + position / 100 * (MAX_TURN - MIN_TURN)) / 5 + 0.5) * 5
	end, MIN_TURN, MAX_TURN)
	connect("blowDist", gui.blowDistBar, gui.blowDist, function(position)
		return math.max(MIN_DIST, math.floor(position / 100 * SLIDER_DIST * 2 + 0.5) / 2)
	end, MIN_DIST, MAX_DIST)
	for _, field in ipairs({"blowDir", "blowPos"}) do
		inputs[#inputs + 1] = gui[field]
		onClick(gui[field], function() setValue(field, guiCheckBoxGetSelected(gui[field]) and 1 or 0) end)
	end
	inputs[#inputs + 1] = gui.blowFlip
	onClick(gui.blowFlip, function()
		if not isEditable() then return end
		Jumps.flipBlow()
		Panel.refresh()
	end)
	buildLookTab("blow")

	buildListTab("blow")
end

local function buildTeleport()
	local tab = guiCreateTab("Arrival", buildKindTab("tele"))
	guiCreateLabel(10, 6, 340, 18, "Facing direction at the target (degrees)", false, tab)
	gui.angleBar = guiCreateScrollBar(10, 26, 265, 20, true, false, tab)
	gui.angle = guiCreateEdit(285, 22, 65, 26, "", false, tab)
	gui.cameraAngle = guiCreateButton(10, 52, 265, 24, "Face where the camera looks now", false, tab)
	gui.teleKeep = guiCreateCheckBox(10, 80, 340, 20, "Keep the direction from entering", false, false, tab)
	guiCreateLabel(10, 110, 340, 18, "Speed at the target in % (100 = same speed)", false, tab)
	gui.telePowerBar = guiCreateScrollBar(10, 130, 265, 20, true, false, tab)
	gui.telePower = guiCreateEdit(285, 126, 65, 26, "", false, tab)
	guiCreateLabel(10, 162, 340, 18, "Delay in seconds (0 = instant)", false, tab)
	gui.delayBar = guiCreateScrollBar(10, 182, 265, 20, true, false, tab)
	gui.delay = guiCreateEdit(285, 178, 65, 26, "", false, tab)
	inputs[#inputs + 1] = gui.cameraAngle
	inputs[#inputs + 1] = gui.teleKeep
	connect("teleAngle", gui.angleBar, gui.angle, sliderToAngle, 0, 360)
	connect("telePower", gui.telePowerBar, gui.telePower, function(position)
		return position < 1 and 0 or sliderToPower(position)
	end, 0, MAX_POWER)
	connect("teleDelay", gui.delayBar, gui.delay, function(position) return math.floor(position / 100 * SLIDER_DELAY * 4 + 0.5) / 4 end, 0, MAX_DELAY)
	onClick(gui.cameraAngle, function()
		if isEditable() and Jumps.edit.teleKeep ~= 1 then setValue("teleAngle", Jumps.getCameraAngle()) end
	end)
	onClick(gui.teleKeep, function() setValue("teleKeep", guiCheckBoxGetSelected(gui.teleKeep) and 1 or 0) end)

	buildTargetTab("tele")
	buildLookTab("tele")
	buildListTab("tele")
end

local function build()
	local screenX, screenY = guiGetScreenSize()
	local width, height = 400, 480
	local window = guiCreateWindow(screenX - width - 20, (screenY - height) / 2, width, height, "FlokkZ Toolkit", false)
	guiWindowSetSizable(window, false)
	gui.window = window

	gui.top = guiCreateTabPanel(10, 25, 380, 300, false, window)
	local tabs = buildKindTab("jump")
	local jumpTab = guiCreateTab("Jump", tabs)
	guiCreateLabel(10, 8, 200, 18, "Height (m)", false, jumpTab)
	gui.heightBar = guiCreateScrollBar(10, 28, 265, 20, true, false, jumpTab)
	gui.height = guiCreateEdit(285, 24, 65, 26, "", false, jumpTab)
	guiCreateLabel(10, 58, 200, 18, "Speed (km/h)", false, jumpTab)
	gui.speedBar = guiCreateScrollBar(10, 78, 265, 20, true, false, jumpTab)
	gui.speed = guiCreateEdit(285, 74, 65, 26, "", false, jumpTab)
	gui.automatic = guiCreateCheckBox(10, 106, 340, 20, "Automatic (normal fall)", true, false, jumpTab)
	gui.keep = guiCreateCheckBox(10, 130, 340, 20, "Restore entry speed after landing", false, false, jumpTab)
	gui.after = guiCreateCheckBox(10, 154, 340, 20, "Set the speed after landing (km/h)", false, false, jumpTab)
	gui.landBar = guiCreateScrollBar(10, 180, 265, 20, true, false, jumpTab)
	gui.land = guiCreateEdit(285, 176, 65, 26, "", false, jumpTab)
	gui.boost = guiCreateCheckBox(10, 206, 340, 20, "Boost without jump (one push to the target)", false, false, jumpTab)

	local curveTab = guiCreateTab("Curve", tabs)
	guiCreateLabel(10, 8, 340, 18, "Curve in m (minus = left, plus = right)", false, curveTab)
	gui.curveBar = guiCreateScrollBar(10, 28, 265, 20, true, false, curveTab)
	gui.curve = guiCreateEdit(285, 24, 65, 26, "", false, curveTab)
	guiCreateLabel(10, 50, 60, 18, "left", false, curveTab)
	guiLabelSetHorizontalAlign(guiCreateLabel(215, 50, 60, 18, "right", false, curveTab), "right")
	gui.curveInfo = guiCreateLabel(10, 78, 340, 34, "", false, curveTab)
	guiLabelSetHorizontalAlign(gui.curveInfo, "left", true)
	guiLabelSetColor(gui.curveInfo, 255, 165, 0)
	gui.straight = guiCreateButton(10, 118, 145, 28, "Straight", false, curveTab)

	buildTargetTab("jump")
	buildLookTab("jump")
	buildListTab("jump")
	buildBackwards()
	buildTeleport()
	buildSf()
	buildBlow()

	gui.info = guiCreateLabel(15, 332, 370, 34, "", false, window)
	guiLabelSetColor(gui.info, 255, 165, 0)

	-- "Edit" (locked) and "Discard changes" (open) are never visible at the same time
	local retarget = guiCreateButton(222, 372, 88, 30, "New target", false, window)
	gui.retarget = retarget
	gui.close = guiCreateButton(315, 372, 70, 30, "Done", false, window)
	Skin.setPrimary(gui.close)
	gui.unlock = guiCreateButton(15, 372, 202, 30, "Edit", false, window)
	gui.revert = guiCreateButton(15, 372, 202, 30, "Discard changes", false, window)
	local hint = guiCreateLabel(15, 412, 370, 60, "J places a marker for the tab that is open at the top. F: cursor on/off. Move: click the marker or target in the map. Ctrl+J opens the list, Lock protects a marker.", false, window)
	guiLabelSetColor(hint, 155, 166, 180)
	guiLabelSetHorizontalAlign(hint, "left", true)

	for _, edit in ipairs({gui.height, gui.speed, gui.land, gui.curve}) do
		registerEdit(edit)
	end

	for _, element in ipairs({gui.heightBar, gui.speedBar, gui.curveBar, gui.automatic, gui.keep, gui.after, gui.landBar, gui.boost, gui.straight, retarget}) do
		inputs[#inputs + 1] = element
	end

	addEventHandler("onClientGUIScroll", gui.heightBar, function()
		if isInput(gui.heightBar) then setHeight(sliderToHeight(guiScrollBarGetScrollPosition(gui.heightBar)), gui.heightBar) end
	end, false)
	addEventHandler("onClientGUIScroll", gui.speedBar, function()
		if isInput(gui.speedBar) then setSpeed(sliderToSpeed(guiScrollBarGetScrollPosition(gui.speedBar)), gui.speedBar) end
	end, false)
	addEventHandler("onClientGUIChanged", gui.height, function()
		if isInput(gui.height) then setHeight(typed(gui.height), gui.height) end
	end, false)
	addEventHandler("onClientGUIChanged", gui.speed, function()
		-- Only apply from the lowest speed on, otherwise the path jumps around while typing
		local value = typed(gui.speed)
		if isInput(gui.speed) and value and value >= MIN_SPEED then setSpeed(value, gui.speed) end
	end, false)
	onClick(gui.automatic, function()
		if not isEditable() then return end
		local automatic = guiCheckBoxGetSelected(gui.automatic)
		setSpeed(automatic and 0 or math.max(MIN_SPEED, math.floor(Jumps.getFlight(Jumps.edit).kmh + 0.5)))
	end)
	addEventHandler("onClientGUIScroll", gui.curveBar, function()
		if isInput(gui.curveBar) and Jumps.edit then setCurve(sliderToCurve(guiScrollBarGetScrollPosition(gui.curveBar)), gui.curveBar) end
	end, false)
	addEventHandler("onClientGUIChanged", gui.curve, function()
		if isInput(gui.curve) then setCurve(typed(gui.curve), gui.curve) end
	end, false)
	onClick(gui.straight, function() setCurve(0) end)
	onClick(gui.keep, function()
		if not isEditable() then return end
		Jumps.edit.jumpKeep = guiCheckBoxGetSelected(gui.keep) and 1 or 0
		if Jumps.edit.jumpKeep == 1 then Jumps.edit.jumpAfter = 0 end
		Jumps.changed()
		Panel.refresh()
	end)
	onClick(gui.after, function()
		if not isEditable() then return end
		if not guiCheckBoxGetSelected(gui.after) then return setLandSpeed(0) end
		local flight = Jumps.getFlight(Jumps.edit)
		local vx, vy, vz = JumpFlight.velocityAt(flight, flight.time)
		setLandSpeed(math.max(MIN_SPEED, math.floor(math.sqrt(vx * vx + vy * vy + vz * vz) * 3.6 + 0.5)))
	end)
	addEventHandler("onClientGUIScroll", gui.landBar, function()
		if isInput(gui.landBar) then setLandSpeed(sliderToSpeed(guiScrollBarGetScrollPosition(gui.landBar)), gui.landBar) end
	end, false)
	addEventHandler("onClientGUIChanged", gui.land, function()
		local value = typed(gui.land)
		if isInput(gui.land) and value and value >= MIN_SPEED then setLandSpeed(value, gui.land) end
	end, false)
	onClick(gui.boost, function() setBoost(guiCheckBoxGetSelected(gui.boost)) end)
	onClick(retarget, function()
		if not isEditable() or not KINDS[Jumps.edit.kind].target then return end
		local marker = Jumps.edit.marker
		Jumps.close()
		Jumps.releaseSelection()
		Jumps.retarget = marker
		msg("Now set the new target with #FFA500left click#FFFFFF. Right click cancels.")
	end)
	onClick(gui.close, Jumps.close)
	onClick(gui.unlock, function()
		if not Jumps.edit then return end
		Jumps.setLocked(Jumps.edit, false)
		Panel.refresh()
	end)
	onClick(gui.revert, function()
		if revertTimer then
			resetRevert()
			return Jumps.revert()
		end
		guiSetText(gui.revert, "Sure? Click again")
		revertTimer = setTimer(function()
			revertTimer = nil
			resetRevert()
		end, 3000, 1)
	end)

	guiSetVisible(window, false)
end

-- The cursor belongs to the editor, only this way F can turn it off while the window is open
local function setEditorMode(mode)
	if not Jumps.isMapping() or exports.editor_main:getMode() == mode then return false end
	return exports.editor_main:setMode(mode)
end

function Panel.show(show)
	if show then
		if guiGetSelectedTab(gui.top) ~= gui.kindTabs[Jumps.kind] then guiSetSelectedTab(gui.top, gui.kindTabs[Jumps.kind]) end
		Panel.refresh()
	end
	if show == guiGetVisible(gui.window) then return end
	guiSetVisible(gui.window, show)
	resetRevert()
	if show then
		openedAt = getTickCount()
		previousInputMode = guiGetInputMode()
		guiSetInputMode("no_binds_when_editing")
		switchedToCursor = setEditorMode(CURSOR_MODE)
		if switchedToCursor then
			-- Otherwise the cursor is still on the button that was pressed last
			local screenX, screenY = guiGetScreenSize()
			setCursorPosition(screenX / 2, screenY / 2)
		end
		guiBringToFront(gui.window)
	else
		focusedEdit = nil
		guiSetInputMode(previousInputMode or "allow_binds")
		if switchedToCursor then
			switchedToCursor = false
			setEditorMode(CAMERA_MODE)
		end
	end
end

function Panel.isOpen()
	return gui.window ~= nil and guiGetVisible(gui.window)
end

function Panel.showList()
	Panel.show(true)
	guiSetSelectedTab(gui.tabs[Jumps.kind], gui.listTabs[Jumps.kind])
end

-- Pick up new, deleted or renamed markers
function Panel.updateList()
	if Panel.isOpen() and getTickCount() - (listUpdated or 0) > 500 then refreshList() end
end

-- The keys of the editor are off while typing in a field, so the window switches the mode itself
addEventHandler("onClientKey", root, function(key, pressed)
	if not focusedEdit or not Jumps.edit or not Jumps.isMapping() then return end
	if isChatBoxInputActive() or isConsoleActive() or isMainMenuActive() then return end
	if string.lower(key) ~= string.lower(exports.editor_main:getControls().toggle_cursor or "f") then return end
	cancelEvent()
	if not pressed then return end
	guiBlur(focusedEdit)
	focusedEdit = nil
	setEditorMode(exports.editor_main:getMode() == CURSOR_MODE and CAMERA_MODE or CURSOR_MODE)
	setTimer(Panel.refresh, 50, 1) -- in case the letter still ended up in the field
end)

-- Close before a test, while the editor can still take the cursor back
addEvent("onEditorSuspended")
addEventHandler("onEditorSuspended", root, function()
	if Jumps.edit or Panel.isOpen() then Jumps.close() end
end)

addEventHandler("onClientResourceStart", resourceRoot, build)
addEventHandler("onClientResourceStop", resourceRoot, function()
	if gui.window and guiGetVisible(gui.window) then Panel.show(false) end
end)
