-- The window: one main tab per function at the top (Jump, Backwards, Teleport, SF, Blow, Writing), below it the tabs of that function.
-- The content of Writing is in text_panel_c.lua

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
local FEEL_LOW, FEEL_HIGH = 0.8, 1.25                     -- this much gravity during the flight still feels normal (1 = 100 %)
local TARGET_STEP = 0.5                                  -- m per click on - or +
local CLICK_DELAY = 300                                  -- ms after opening in which clicks do not count
local CAMERA_MODE, CURSOR_MODE = 1, 2                    -- same as in editor_main

-- target, look, lists, tabs, listTabs, kindTabs: one entry per function (jump, back, tele, sf, blow). stop and boost use those of jump, but have their own look
local gui = {target = {}, look = {}, lists = {}, tabs = {}, listTabs = {}, kindTabs = {}, heights = {}, firstTabs = {}}
local inputs = {}      -- everything that is grayed out for a locked jump
local openedAt = 0
local listed, listUpdated -- what the list currently shows
local marked, revealed    -- highlighted marker, and the list that was already scrolled to it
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
	local tilt = jump and (gui.look[jump.kind] or {}).tilt
	if tilt and not Jumps.isFlat(jump.type) then guiSetEnabled(tilt, false) end
	Panel.refreshFeel(jump)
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

-- Highlight the row of the clicked marker. It is scrolled to only once, after that the list can be scrolled freely
local function markRow(list, widget)
	marked = Jumps.getMarked()
	local found
	for index, entry in ipairs(list) do
		if entry.jump.marker == marked then found = index - 1 end
	end
	local target = found and widget.list
	local reveal = found ~= nil and not (revealed and revealed.marker == marked and revealed.list == target)
	Skin.markRow(widget.list, found, reveal)
	revealed = found and {marker = marked, list = target} or nil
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
	if state == listed then return markRow(list, widget) end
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
			if not jump.jumpLine then cell(widget.line, "-", 150, 150, 150) elseif jump.jumpLine == 1 then cell(widget.line, "On", 90, 220, 90) else cell(widget.line, "Off", 150, 150, 150) end
		end
		cell(widget.teleport, "Go", 90, 180, 255)
		guiGridListSetItemData(widget.list, row, widget.name, jump.marker)
	end
	markRow(list, widget)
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
		if not jump.jumpLine then return end -- no target, no line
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
	local same = jump.backOwn == 1 and jump.backPower == 100
	if skip ~= gui.backSpeed then setText(gui.backSpeed, number(jump.backSpeed)) end
	if skip ~= gui.backSpeedBar then setBar(gui.backSpeedBar, speedToSlider(jump.backSpeed)) end
	guiCheckBoxSetSelected(gui.backOwn, same)
	refreshLook(jump, skip)
	refreshLock(jump)
	if same then
		guiSetEnabled(gui.backSpeed, false)
		guiSetEnabled(gui.backSpeedBar, false)
	end
	guiSetText(gui.info, same and "Enter at 100 km/h,\nget shot back at 100 km/h."
		or jump.backOwn == 1 and string.format("Older marker: still %.0f %% of the entry speed.\nSet a speed to use km/h instead.", jump.backPower)
		or string.format("Everyone is shot back at %.0f km/h,\nno matter how fast they enter.", jump.backSpeed))
	updating = false
end

local function refreshBoost(jump, skip)
	updating = true
	if skip ~= gui.boostSpeed then setText(gui.boostSpeed, number(jump.boostSpeed)) end
	if skip ~= gui.boostSpeedBar then setBar(gui.boostSpeedBar, speedToSlider(jump.boostSpeed)) end
	refreshLook(jump, skip)
	refreshLock(jump)
	guiSetText(gui.info, jump.boostFixed == 1 and string.format("Everyone continues at %.0f km/h.\nFaster cars are not slowed down.", jump.boostSpeed)
		or string.format("Older marker: still +%.0f km/h.\nSet a speed to use it directly.", jump.boostAdd))
	updating = false
end

local function refreshStop(jump, skip)
	updating = true
	if skip ~= gui.hold then setText(gui.hold, (string.gsub(string.format("%.2f", jump.jumpHold), "%.?0+$", ""))) end
	if skip ~= gui.holdBar then setBar(gui.holdBar, clamp(jump.jumpHold / SLIDER_DELAY, 0, 1) * 100) end
	refreshLook(jump, skip)
	refreshLock(jump)
	guiSetText(gui.info, jump.jumpHold <= 0 and "The car stands still for a moment.\nThen it falls or drives on normally."
		or string.format("The car is held for %s s, in the air as well.\nThen it falls or drives on normally.", (string.gsub(string.format("%.2f", jump.jumpHold), "%.?0+$", ""))))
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
	guiSetText(gui.info, jump.flyPower > 0 and Jumps.isTilted(jump) and "Tube: direction and speed are corrected,\nthe car stays in its lane."
		or jump.flyPower >= 100 and "Too far left or right:\nthe car is instantly back on the exact flight path."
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
	if Jumps.kind == "text" then
		for _, element in ipairs(inputs) do guiSetEnabled(element, false) end
		return TextPanel.refresh(skip)
	end
	refreshList()
	if not jump then return refreshLock(nil) end
	if jump.kind == "stop" then return refreshStop(jump, skip) end
	if jump.kind == "boost" then return refreshBoost(jump, skip) end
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
	guiSetText(gui.curveInfo, boost and "The boost always goes straight." or jump.jumpCurve == 0 and "Straight. Move the slider for a curve."
		or string.format("Curve to the %s, landing %.0f° to the %s.", jump.jumpCurve > 0 and "Right" or "Left",
			angle, jump.jumpCurve > 0 and "Left" or "Right"))
	updating = false
end

-- How the jump feels: gravity during the flight compared to the normal one (1 = as usual)
local function getFeel(jump, height)
	local flight = Jumps.getFlight(height and setmetatable({jumpHeight = height}, {__index = jump}) or jump)
	return flight.g / math.max(JumpFlight.getGravity(), 0.5)
end

-- Closest height that makes the jump feel normal at the set speed. nil = no sensible one
local function findNormalHeight(jump)
	local current, low = jump.jumpHeight, getFeel(jump) < 1
	local limit = clamp(current * 4, 20, SLIDER_HEIGHT)
	local start = math.floor(current * 2 + 0.5) / 2
	for step = 0, math.max(limit, start), 0.5 do
		for sign = 1, -1, -2 do
			local height = start + step * sign
			if height >= 0 and (height <= limit or sign < 0) then
				local feel = getFeel(jump, height)
				if math.abs(feel - 1) < 0.03 or (feel < 1) ~= low then
					return feel > FEEL_LOW and feel < FEEL_HIGH and height or nil
				end
			end
		end
	end
end

function Panel.refreshFeel(jump)
	if not jump or jump.kind ~= "jump" or jump.jumpHeight < 0 then return guiSetText(gui.feel, "") end
	local feel = getFeel(jump)
	if feel > FEEL_LOW and feel < FEEL_HIGH then
		guiLabelSetColor(gui.feel, 90, 220, 90)
		return guiSetText(gui.feel, "Normal jump")
	end
	local ways = {}
	local height = findNormalHeight(jump)
	if height then ways[1] = number(height) .. " m" end
	-- At the same height the speed that "Automatic" uses fits
	local speed = math.floor(Jumps.getFlight(setmetatable({jumpSpeed = 0}, {__index = jump})).kmh + 0.5)
	if speed >= MIN_SPEED and speed <= MAX_SPEED then ways[#ways + 1] = speed .. " km/h" end
	if feel < 1 then guiLabelSetColor(gui.feel, 90, 180, 255) else guiLabelSetColor(gui.feel, 255, 90, 90) end
	guiSetText(gui.feel, (feel < 1 and "Floats" or "Drops fast") .. (#ways > 0 and ", normal: " .. table.concat(ways, " or ") or ""))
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

-- Backwards: fixed speed in km/h, nil = back as fast as it entered
local function setBackSpeed(value, from)
	if not isEditable() then return end
	local jump = Jumps.edit
	jump.backPower = 100 -- Percentages only exist on older markers
	jump.backOwn = value and 0 or 1
	if value then jump.backSpeed = clamp(value, MIN_SPEED, MAX_SPEED) end
	Jumps.setDefault("back", "backOwn", jump.backOwn)
	Jumps.setDefault("back", "backSpeed", jump.backSpeed)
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

-- free: does not belong to a marker (Writing), so it is not locked with one
local function registerEdit(edit, free)
	edits[edit] = true
	if not free then inputs[#inputs + 1] = edit end
	addEventHandler("onClientGUIFocus", edit, function() focusedEdit = edit end, false)
	addEventHandler("onClientGUIBlur", edit, function()
		if focusedEdit == edit then focusedEdit = nil end
	end, false)
end

-- Row with name, exclamation mark (explanation), slider and text field
local function createRow(tab, y, name, help)
	local label = guiCreateLabel(10, y + 4, 105, 18, name, false, tab)
	Skin.addHelp(label, help)
	return guiCreateScrollBar(118, y + 3, 157, 20, true, false, tab), guiCreateEdit(285, y, 65, 25, "", false, tab)
end

local function createCheck(tab, x, y, name, selected, help)
	local checkBox = guiCreateCheckBox(x, y, 340, 20, name, selected, false, tab)
	Skin.addHelp(checkBox, help)
	return checkBox
end

-- Heading of a section, with a line above it from the second one on
local function createHeading(tab, y, name, help)
	if y > 10 then paint(guiCreateStaticImage(10, y - 4, 340, 1, "white.png", false, tab), "3A4452") end
	local label = guiCreateLabel(10, y, 300, 18, name, false, tab)
	guiLabelSetColor(label, 255, 165, 0)
	if help then Skin.addHelp(label, help) end
end

-- Size, type, visibility and color of the marker, the same for every function. Needs a height of 200
local function buildLook(kind, tab, top)
	local look = {}
	gui.look[kind] = look
	look.sizeBar, look.size = createRow(tab, top, "Size", "How big the marker is. The bigger it is, the earlier it triggers and the harder it is to miss.")
	look.type = guiCreateLabel(10, top + 30, 320, 18, "Type", false, tab)
	Skin.addHelp(look.type, "What the marker looks like.\n\nCheckpoint and Cylinder trigger at any height, so also on a track above them. If tracks cross each other, better use Corona, Ring or Arrow.")
	look.typeButtons = {}
	local x = 10
	for _, info in ipairs(TYPE_BUTTONS) do
		local button = guiCreateButton(x, top + 50, info[3], 23, info[2], false, tab)
		x = x + info[3] + 2
		look.typeButtons[info[1]] = button
		inputs[#inputs + 1] = button
		onClick(button, function()
			if not isEditable() then return end
			Jumps.setType(info[1])
			Panel.refresh()
		end)
	end
	look.visible = createCheck(tab, 10, top + 79, "Visible", true, "Off: Players cannot see the marker, but it works just the same. In the editor a white ring shows you where it is.")
	if KINDS[kind].tube then
		-- Only for Cylinder and Checkpoint, the other types have no direction
		look.tilt = createCheck(tab, 180, top + 79, "Tilted tube", true, kind ~= "blow" and "Only for Cylinder and Checkpoint. On: The marker is a tube that lies across the track, also on wallrides. Drag the dots at both ends in the map to make it longer or shorter. - and + in the middle make it thinner or thicker. Switching it off and on again places it anew. Off: It stands upright like a normal marker." or "Only for Cylinder and Checkpoint. On: The marker is a tube that lies across the track, also on wallrides. Off: It stands upright like a normal marker.")
		inputs[#inputs + 1] = look.tilt
		onClick(look.tilt, function()
			if not isEditable() then return end
			local tilted = guiCheckBoxGetSelected(look.tilt)
			Jumps.setTilt(tilted)
			Jumps.setDefault(kind, "blowTilt", tilted and 1 or 0)
			Panel.refresh()
		end)
	end
	local label = guiCreateLabel(10, top + 108, 105, 18, "Color", false, tab)
	Skin.addHelp(label, "Color of the marker. Click a color below or type a color code on the right, for example FF0000 for red.")
	look.colorPreview = guiCreateStaticImage(118, top + 107, 157, 20, "white.png", false, tab)
	look.color = guiCreateEdit(285, top + 104, 65, 25, "", false, tab)
	guiEditSetMaxLength(look.color, 7)
	local columns = 18
	for row = 0, 4 do
		for column = 0, columns - 1 do
			local r, g, b = paletteColor(column, row, columns)
			local swatch = guiCreateStaticImage(10 + column * 19, top + 135 + row * 13, 18, 12, "white.png", false, tab)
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

-- Create a subtab, height = how much space it needs. The window grows or shrinks to match
local function createTab(name, kind, height)
	local tab = guiCreateTab(name, gui.tabs[kind])
	gui.heights[tab] = height
	gui.firstTabs[kind] = gui.firstTabs[kind] or tab
	return tab
end

-- Tab "Marker" of the functions that have only one kind of marker. For Jump the look is part of "Jump", "Stop" and "Boost"
local function buildLookTab(kind)
	buildLook(kind, createTab("Marker", kind, 212), 8)
end

-- Coordinate to type in, with - and + next to it
local function connectTarget(kind, field, minus, edit, plus)
	gui.target[kind][field] = edit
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

-- Three fields next to each other: X, Y, Z
local function buildTarget(kind, tab, y)
	gui.target[kind] = {}
	for i, axis in ipairs({{"jumpX", "X"}, {"jumpY", "Y"}, {"jumpZ", "Z"}}) do
		local x = 10 + (i - 1) * 115
		guiCreateLabel(x, y + 3, 11, 18, axis[2], false, tab)
		local minus = guiCreateButton(x + 11, y, 15, 24, "-", false, tab)
		local edit = guiCreateEdit(x + 27, y, 67, 24, "", false, tab)
		connectTarget(kind, axis[1], minus, edit, guiCreateButton(x + 95, y, 15, 24, "+", false, tab))
	end
end

-- Tab "List": not a function, only the overview. Backwards has no line to a target
local function buildListTab(kind, title)
	local tab, widget = createTab("List", kind, 292), {}
	Skin.setApart(tab)
	gui.listTabs[kind], gui.lists[kind] = tab, widget
	createHeading(tab, 5, title, "There is nothing to set here, this is only the overview of all markers of this kind in your map. The clicked marker is highlighted.\n\n"
		.. "Lock: On = the marker is protected. It cannot be moved, changed or deleted by accident.\n"
		.. (kind ~= "back" and "Line: shows or hides the lines of the marker in the editor.\n" or "")
		.. "Teleport: \"Go\" moves your camera to the marker and opens it.")
	widget.list = guiCreateGridList(5, 28, 358, 238, false, tab)
	guiGridListSetSelectionMode(widget.list, 2) -- single cells
	guiGridListSetSortingEnabled(widget.list, false)
	widget.name = guiGridListAddColumn(widget.list, "Start point", kind == "back" and 0.52 or 0.42)
	widget.lock = guiGridListAddColumn(widget.list, "Lock", 0.15)
	if kind ~= "back" then widget.line = guiGridListAddColumn(widget.list, "Line", 0.15) end
	widget.teleport = guiGridListAddColumn(widget.list, "Teleport", 0.18)
	guiCreateLabel(8, 270, 310, 18, "Click On/Off or Go.", false, tab)
	onClick(widget.list, function() onListClick(widget) end)
end

-- Jump, Stop or Boost? The subtab decides. The list belongs to all three, there it stays the way it was
local function getJumpKind()
	local tab = guiGetSelectedTab(gui.tabs.jump)
	if tab == gui.stopTab then return "stop" end
	if tab == gui.boostTab then return "boost" end
	if tab == gui.listTabs.jump and (Jumps.kind == "stop" or Jumps.kind == "boost") then return Jumps.kind end
	return "jump"
end

-- Show the matching tab when a marker of the other kind is opened
local function selectJumpTab()
	local tab = guiGetSelectedTab(gui.tabs.jump)
	local wanted = ({jump = gui.jumpTab, stop = gui.stopTab, boost = gui.boostTab})[Jumps.kind]
	if wanted and tab ~= wanted and tab ~= gui.listTabs.jump then guiSetSelectedTab(gui.tabs.jump, wanted) end
end

local function buildKindTab(kind)
	gui.kindTabs[kind] = guiCreateTab(KINDS[kind].name, gui.top)
	gui.tabs[kind] = guiCreateTabPanel(2, 4, 374, 300, false, gui.kindTabs[kind])
	addEventHandler("onClientGUITabSwitched", gui.kindTabs[kind], function() Jumps.setKind(kind == "jump" and getJumpKind() or kind) end, false)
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
local function sliderToDelay(position) return math.floor(position / 100 * SLIDER_DELAY * 4 + 0.5) / 4 end

-- Everything that belongs to a jump on one page
local function buildJump()
	local tab = createTab("Jump", "jump", 560)
	gui.jumpTab = tab
	createHeading(tab, 4, "Flight", "The car flies from the marker to a target you choose. J places the start, a left click after that sets the target. Here you decide how it flies there.\n\nThe text on the right tells you how the jump feels:\nGreen = like a normal jump.\nBlue = the car floats, because the jump is too flat for its speed and distance or the speed is too low.\nRed = it drops faster than normal.\nAfter that you see which height or which speed makes it normal. One of the two is enough.")
	gui.feel = guiCreateLabel(78, 4, 272, 18, "", false, tab)
	gui.heightBar, gui.height = createRow(tab, 24, "Height (m)", "How high the car flies: the peak of the flight is this many meters above the higher one of the two points (start or target).")
	gui.speedBar, gui.speed = createRow(tab, 51, "Speed (km/h)", "Top speed of the flight, the car never gets faster. If the jump is very high or far for that, it floats to the target more slowly. As soon as you change something here, \"Automatic\" is off.")
	gui.automatic = createCheck(tab, 10, 79, "Automatic (normal fall)", true, function()
		if Jumps.edit and Jumps.edit.kind == "jump" and Jumps.edit.jumpHeight < 0 then
			return "On: With the boost everyone keeps the speed they enter the marker with. Off: Everyone gets the speed you set above."
		end
		return "On: The speed results from height and gravity, the flight looks like a normal jump. Off: You set the speed yourself above."
	end)
	gui.curveBar, gui.curve = createRow(tab, 102, "Curve (m)", "Makes the car fly in a curve instead of straight. Slider to the left = curve to the left, to the right = curve to the right. The number is how many meters the curve goes to the side. The car turns along with it.")
	gui.curveInfo = guiCreateLabel(10, 129, 262, 20, "", false, tab)
	guiLabelSetColor(gui.curveInfo, 155, 166, 180)
	gui.straight = guiCreateButton(285, 129, 65, 21, "Straight", false, tab)
	Skin.setHelp(gui.straight, "Sets the curve to 0, the car flies straight again.")
	gui.boost = createCheck(tab, 10, 152, "Boost without jump", false, "On: The car does not fly to the target. It only gets one push in that direction and is free right after it. Height, curve and landing do not count then.")

	createHeading(tab, 182, "Landing", "How fast the car continues after the landing. If both are off, it keeps the speed of the flight.")
	gui.keep = createCheck(tab, 10, 202, "Restore entry speed", false, "On: After the landing the car drives as fast again as it entered the marker. The speed only comes back once the wheels are on the ground, and gradually, so there is no jerk. On ramps the car aligns with the slope and takes its speed up with it. Whoever brakes stays slower.")
	gui.after = createCheck(tab, 10, 224, "Fixed speed (km/h)", false, "On: After the landing everyone gets to the speed you set below, gradually and without a jerk. Does not work together with \"Restore entry speed\".")
	gui.landBar = guiCreateScrollBar(10, 249, 265, 20, true, false, tab)
	gui.land = guiCreateEdit(285, 246, 65, 25, "", false, tab)

	createHeading(tab, 281, "Target", "Where the car lands, as coordinates. Z is the height, - and + move it by half a meter.\n\nIt is easier in the map: click the point at the target, hold and drag it. \"New target\" below sets it from scratch.")
	buildTarget("jump", tab, 301)

	createHeading(tab, 336, "Look of the start marker")
	buildLook("jump", tab, 354)
end

local function buildStop()
	local tab = createTab("Stop", "jump", 330)
	gui.stopTab, gui.firstTabs.stop = tab, tab
	createHeading(tab, 4, "Stopping", "The car stops as soon as it touches the marker. Then it falls or drives on normally. This also ends a running jump. There is no target here.")
	gui.holdBar, gui.hold = createRow(tab, 24, "Hold (s)", "For this many seconds the car is held in place and cannot be moved, in the air as well. With 0 it only stops for a moment.")
	connect("jumpHold", gui.holdBar, gui.hold, sliderToDelay, 0, MAX_DELAY)
	createHeading(tab, 62, "Look of the stop marker")
	buildLook("stop", tab, 82)
	local hint = guiCreateLabel(10, 288, 340, 38, "While this tab is selected, J places a stop marker. For jumps, click \"Jump\" again.", false, tab)
	guiLabelSetColor(hint, 155, 166, 180)
	guiLabelSetHorizontalAlign(hint, "left", true)
end

local function setBoostSpeed(value, from)
	if not isEditable() then return end
	Jumps.edit.boostFixed = 1
	setValue("boostSpeed", clamp(value, MIN_SPEED, MAX_SPEED), from)
end

local function buildBoost()
	local tab = createTab("Boost", "jump", 330)
	gui.boostTab, gui.firstTabs.boost = tab, tab
	createHeading(tab, 4, "Speed up", "The car gets faster as soon as it touches the marker. The driving direction stays the same, there is no target here. This also ends a running jump.")
	gui.boostSpeedBar, gui.boostSpeed = createRow(tab, 24, "Speed (km/h)", "How fast everyone continues after the marker, no matter how slowly they enter. With 400 you can, for example, enter at 200 km/h and continue at 400 km/h. Cars that are already faster are not slowed down.")
	registerEdit(gui.boostSpeed)
	inputs[#inputs + 1] = gui.boostSpeedBar
	addEventHandler("onClientGUIScroll", gui.boostSpeedBar, function()
		if isInput(gui.boostSpeedBar) then setBoostSpeed(sliderToSpeed(guiScrollBarGetScrollPosition(gui.boostSpeedBar)), gui.boostSpeedBar) end
	end, false)
	addEventHandler("onClientGUIChanged", gui.boostSpeed, function()
		-- Only apply from the lowest speed on, otherwise the value jumps around while typing
		local value = typed(gui.boostSpeed)
		if isInput(gui.boostSpeed) and value and value >= MIN_SPEED then setBoostSpeed(value, gui.boostSpeed) end
	end, false)
	createHeading(tab, 62, "Look of the boost marker")
	buildLook("boost", tab, 82)
	local hint = guiCreateLabel(10, 288, 340, 38, "While this tab is selected, J places a boost marker. For jumps, click \"Jump\" again.", false, tab)
	guiLabelSetColor(hint, 155, 166, 180)
	guiLabelSetHorizontalAlign(hint, "left", true)
end

local function buildBackwards()
	buildKindTab("back")
	local tab = createTab("Push", "back", 142)
	gui.backSpeedBar, gui.backSpeed = createRow(tab, 10, "Speed (km/h)", "How fast every car flies back, no matter how fast it entered.")
	gui.backOwn = createCheck(tab, 10, 42, "Same speed as on entry", true, "On: Whoever enters at 100 km/h flies back at 100 km/h. Off: Everyone flies back at the speed from above.")
	local hint = guiCreateLabel(10, 76, 340, 60, "Shoots the car back to where it came from. The car does not turn around.", false, tab)
	guiLabelSetHorizontalAlign(hint, "left", true)
	registerEdit(gui.backSpeed)
	inputs[#inputs + 1] = gui.backSpeedBar
	inputs[#inputs + 1] = gui.backOwn
	addEventHandler("onClientGUIScroll", gui.backSpeedBar, function()
		if isInput(gui.backSpeedBar) then setBackSpeed(sliderToSpeed(guiScrollBarGetScrollPosition(gui.backSpeedBar)), gui.backSpeedBar) end
	end, false)
	addEventHandler("onClientGUIChanged", gui.backSpeed, function()
		-- Only apply from the lowest speed on, otherwise the value jumps around while typing
		local value = typed(gui.backSpeed)
		if isInput(gui.backSpeed) and value and value >= MIN_SPEED then setBackSpeed(value, gui.backSpeed) end
	end, false)
	onClick(gui.backOwn, function()
		if isEditable() then setBackSpeed(not guiCheckBoxGetSelected(gui.backOwn) and Jumps.edit.backSpeed or nil) end
	end)
	buildLookTab("back")
	buildListTab("back", "All Backwards markers in this map")
end

local function buildSf()
	buildKindTab("sf")
	local tab = createTab("Flight path", "sf", 200)
	gui.flyPowerBar, gui.flyPower = createRow(tab, 10, "Correction (%)", "How strongly a car is brought back to the recorded flight path when it arrives too far left, right, high or low. 0 = not at all, 50 = smoothly, 100 = instantly on the exact path.")
	gui.flySpeedBar, gui.flySpeed = createRow(tab, 42, "Speed (km/h)", "How fast every car is after the marker. At first it is the speed you had when you placed it.")
	gui.flyOwn = createCheck(tab, 10, 72, "Keep own speed", false, "On: Only the direction is corrected, everyone keeps their own speed. Off: Everyone gets the speed from above.")
	local hint = guiCreateLabel(10, 104, 340, 90, "While driving, Num 1 records your flight path and Num 3 deletes the last point.\n\nNew points get the settings you changed here last.", false, tab)
	guiLabelSetHorizontalAlign(hint, "left", true)

	local turnTab = createTab("Rotation", "sf", 110)
	gui.flyTurn = createCheck(turnTab, 10, 10, "Correct rotation (turn velocity)", false, "On: After the marker the car rotates the way yours did when you placed it. Off: It just keeps rotating as before.")
	gui.turnPowerBar, gui.turnPower = createRow(turnTab, 38, "Strength (%)", "On the left the car rotates as fast as when it was placed, further right it is faster. Far right (from 98) it instantly has exactly the rotation your car had.")
	gui.turnInfo = guiCreateLabel(10, 70, 340, 34, "", false, turnTab)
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
	buildListTab("sf", "All SF points in this map")
end

local function buildBlow()
	buildKindTab("blow")
	local tab = createTab("Detection", "blow", 226)
	gui.blowTurnBar, gui.blowTurn = createRow(tab, 10, "Rotation (°)", "How many degrees a car may be rotated differently from yours when you placed the marker, before it explodes. 60 is a good start, with 180 the rotation does not matter.")
	gui.blowDir = createCheck(tab, 10, 42, "Check driving direction, too", true, "On: The car also explodes if it drives in a different direction than you did when you placed the marker. The limit is the same as for the rotation.")
	gui.blowPos = createCheck(tab, 10, 68, "Check distance, too", true, "On: The car also explodes if it drives too far off your line. This does not count for a tube across the track, there any lane is fine.")
	gui.blowDistBar, gui.blowDist = createRow(tab, 92, "Distance (m)", "How many meters a car may be off your line. Only counts if \"Check distance, too\" is on.")
	gui.blowFlip = guiCreateButton(10, 126, 265, 26, "Turn car around (forwards / backwards)", false, tab)
	Skin.setHelp(gui.blowFlip, "Turns the remembered car around: whoever had to go through forwards now has to go backwards, and the other way round.")
	local hint = guiCreateLabel(10, 162, 340, 60, "While driving, Num 2 remembers your car, Num 3 deletes the last marker. New markers use the settings from here.", false, tab)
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
	buildListTab("blow", "All Blow markers in this map")
end

local function buildTeleport()
	buildKindTab("tele")
	local tab = createTab("Arrival", "tele", 224)
	createHeading(tab, 4, "Arrival")
	gui.angleBar, gui.angle = createRow(tab, 24, "Facing (°)", "Where the car faces at the target. 0 = north, 90 = west, 180 = south, 270 = east.")
	gui.cameraAngle = guiCreateButton(10, 54, 265, 24, "Face where the camera looks now", false, tab)
	Skin.setHelp(gui.cameraAngle, "Takes over the direction you are looking in right now in the editor.")
	gui.teleKeep = createCheck(tab, 10, 83, "Keep facing direction", false, "On: At the target the car faces the same way as when it entered. The angle from above does not count then.")
	gui.telePowerBar, gui.telePower = createRow(tab, 108, "Speed (%)", "How fast the car is at the target, compared to the speed it entered with. 100 = same speed, 0 = it stands still.")
	gui.delayBar, gui.delay = createRow(tab, 136, "Delay (s)", "How many seconds the car waits in the marker before it is teleported. 0 = instantly.")
	createHeading(tab, 174, "Target", "Where the car arrives, as coordinates. Z is the height, - and + move it by half a meter.\n\nIt is easier in the map: click the point at the target, hold and drag it. \"New target\" below sets it from scratch.")
	buildTarget("tele", tab, 194)
	inputs[#inputs + 1] = gui.cameraAngle
	inputs[#inputs + 1] = gui.teleKeep
	connect("teleAngle", gui.angleBar, gui.angle, sliderToAngle, 0, 360)
	connect("telePower", gui.telePowerBar, gui.telePower, function(position)
		return position < 1 and 0 or sliderToPower(position)
	end, 0, MAX_POWER)
	connect("teleDelay", gui.delayBar, gui.delay, sliderToDelay, 0, MAX_DELAY)
	onClick(gui.cameraAngle, function()
		if isEditable() and Jumps.edit.teleKeep ~= 1 then setValue("teleAngle", Jumps.getCameraAngle()) end
	end)
	onClick(gui.teleKeep, function() setValue("teleKeep", guiCheckBoxGetSelected(gui.teleKeep) and 1 or 0) end)

	buildLookTab("tele")
	buildListTab("tele", "All Teleport markers in this map")
end

-- Fit the height of the window to the open subtab. The width always stays the same
local function fitHeight()
	for kind, tab in pairs(gui.kindTabs) do
		if tab == guiGetSelectedTab(gui.top) then
			local height = gui.heights[guiGetSelectedTab(gui.tabs[kind])]
			Skin.setHeight(gui.tabs[kind], height, 1) -- 1, 2: how many rows of tabs are added
			Skin.setHeight(gui.top, height + 6, 2)
			local y = 25 + height + 6
			Skin.setY(gui.info, y + 6, 2)
			for _, button in ipairs({gui.retarget, gui.close, gui.unlock, gui.revert}) do Skin.setY(button, y + 44, 2) end
			Skin.setY(gui.hint, y + 82, 2)
			return Skin.setHeight(gui.window, y + 134, 2)
		end
	end
end

-- Building blocks for text_panel_c.lua
Panel.tools = {gui = gui, shown = shown, createTab = createTab, buildKindTab = buildKindTab, createHeading = createHeading, createRow = createRow,
	createCheck = createCheck, registerEdit = registerEdit, onClick = onClick, setText = setText, setBar = setBar, typed = typed, number = number,
	paint = paint, hex = hex, paletteColor = paletteColor}

local function build()
	local screenX, screenY = guiGetScreenSize()
	local width, height = 400, 783 -- as high as with the biggest tab ("Jump")
	local window = guiCreateWindow(screenX - width - 20, (screenY - height) / 2, width, height, "FlokkZ Toolkit", false)
	guiWindowSetSizable(window, false)
	gui.window = window

	gui.top = guiCreateTabPanel(10, 25, 380, 332, false, window)
	buildKindTab("jump")
	buildJump()
	buildStop()
	buildBoost()
	buildListTab("jump", "All jump, stop and boost markers")
	for _, name in ipairs({"lists", "tabs", "listTabs", "kindTabs"}) do
		gui[name].stop, gui[name].boost = gui[name].jump, gui[name].jump
	end
	for _, tab in ipairs({gui.jumpTab, gui.stopTab, gui.boostTab}) do
		addEventHandler("onClientGUITabSwitched", tab, function() Jumps.setKind(getJumpKind()) end, false)
	end
	buildBackwards()
	buildTeleport()
	buildSf()
	buildBlow()
	TextPanel.build()

	gui.info = guiCreateLabel(15, 396, 370, 34, "", false, window)
	guiLabelSetColor(gui.info, 255, 165, 0)

	-- "Edit" (locked) and "Discard changes" (open) are never visible at the same time
	local retarget = guiCreateButton(222, 436, 88, 30, "New target", false, window)
	Skin.setHelp(retarget, "After this, set a completely new target in the map with a left click. Right click cancels.")
	gui.retarget = retarget
	gui.close = guiCreateButton(315, 436, 70, 30, "Done", false, window)
	Skin.setHelp(gui.close, "Closes the window. Changes always apply immediately, there is nothing to confirm. They get into the map when you save it.")
	Skin.setPrimary(gui.close)
	gui.unlock = guiCreateButton(15, 436, 202, 30, "Edit", false, window)
	Skin.setHelp(gui.unlock, "This marker is locked. One click unlocks it, then you can change it.")
	gui.revert = guiCreateButton(15, 436, 202, 30, "Discard changes", false, window)
	Skin.setHelp(gui.revert, "Puts the marker back to the state before the last unlock and locks it again.")
	gui.hint = guiCreateLabel(15, 476, 370, 48, "J places a marker for the open tab. F: cursor on/off. Ctrl+J: open/close the window. Move: click the marker or target in the map. Point at an exclamation mark for an explanation.", false, window)
	guiLabelSetColor(gui.hint, 155, 166, 180)
	guiLabelSetHorizontalAlign(gui.hint, "left", true)
	addEventHandler("onClientGUITabSwitched", window, fitHeight)
	fitHeight()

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
		if not guiGetVisible(gui.window) then revealed = nil end
		selectJumpTab()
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
		UpdateNotice.show()
	else
		focusedEdit = nil
		Skin.hideHelp()
		UpdateNotice.hide()
		guiSetInputMode(previousInputMode or "allow_binds")
		if switchedToCursor then
			switchedToCursor = false
			setEditorMode(CAMERA_MODE)
		end
	end
end

function Panel.leaveEdit()
	if not focusedEdit then return end
	guiBlur(focusedEdit)
	focusedEdit = nil
end

function Panel.isOpen()
	return gui.window ~= nil and guiGetVisible(gui.window)
end

-- First subtab of the function, a stop or boost marker has its own
function Panel.showSettings()
	Panel.show(true)
	guiSetSelectedTab(gui.tabs[Jumps.kind], gui.firstTabs[Jumps.kind])
end

function Panel.showList()
	Panel.show(true)
	guiSetSelectedTab(gui.tabs[Jumps.kind], gui.listTabs[Jumps.kind])
end

-- Pick up new, deleted or renamed markers
function Panel.updateList()
	if Jumps.kind == "text" then return Panel.isOpen() and TextPanel.update() end
	if Panel.isOpen() and (getTickCount() - (listUpdated or 0) > 500 or Jumps.getMarked() ~= marked) then refreshList() end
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
