-- Place and edit markers (Jump, Backwards, Teleport, SF, Blow), show flight paths and targets

CONFIG = {
	KEY = "j",                  -- place a marker or open an existing one. The target (Jump, Teleport) is set with the left mouse button
	MARKER_SIZE = 3,
	MARKER_COLOR = "#0064DCFF",
	STOP_COLOR = "#FFD200FF",
	BACK_COLOR = "#FF5A00FF",
	TELE_COLOR = "#A03CFFFF",
	DRIVE_KEY = "num_1",        -- while driving: place an SF point with the current flight path
	UNDO_KEY = "num_3",         -- while driving: delete the last marker placed this way (SF or Blow)
	BLOW_KEY = "num_2",         -- while driving: place a Blow marker, it remembers rotation and driving direction of the car
	BLOW_COLOR = "#FF1E1EFF",
	BLOW_SIZE = 5,
	SF_COLOR = "#00C850FF",
	SF_SIZE = 5,
	SF_MIN_SPEED = 10,          -- km/h, below this the car has no clear direction
	START_ABOVE_GROUND = 1,     -- m, roughly the middle of a car
	PICK_RADIUS = 45,           -- pixels, how close you have to aim at a start marker
	GRAB_RADIUS = 28,           -- pixels, how close you have to point at a target to grab it
	GRAB_DISTANCE = 250,        -- m, targets further away cannot be grabbed
	MESH_RANGE = 300,         -- m, objects within this range are hit on their visible model
	DRAW_DISTANCE = 600,
	SEGMENTS = 40,
	DOUBLE_CLICK = 500,         -- ms
	TUBE_BUTTON = 26,           -- pixels, size of the buttons in the middle of the tube
	TUBE_SEARCH = 60,           -- m, how far to look for the edge of the track on each side
	TUBE_OVER = 2,              -- m, how far the tube sticks out over the edge
	TUBE_MAX = 200,             -- m, the end of a tube cannot be further away from the marker
}

MARKER_TYPES = {"arrow", "checkpoint", "corona", "cylinder", "ring"}

-- One function = one main tab in the window. check: field that identifies the marker, target: it also has a target
KINDS = {
	jump = {name = "Jump", check = "jumpX", target = true,
		fields = {"jumpX", "jumpY", "jumpZ", "jumpHeight", "jumpSpeed", "jumpCurve", "jumpKeep", "jumpAfter", "jumpDone", "jumpLine"},
		saved = {"jumpX", "jumpY", "jumpZ", "jumpHeight", "jumpSpeed", "jumpCurve", "jumpKeep", "size", "r", "g", "b", "alpha", "visible", "jumpLine", "type", "jumpAfter"},
		savedMinimum = 13},
	-- No main tab of its own: it is the subtab "Stop" of Jump and shares the list there
	stop = {name = "Stop", check = "jumpStop",
		fields = {"jumpStop", "jumpHold", "jumpDone"},
		saved = {"size", "r", "g", "b", "alpha", "visible", "type", "jumpHold"},
		savedMinimum = 7},
	back = {name = "Backwards", check = "backPower",
		fields = {"backPower", "jumpDone"},
		saved = {"backPower", "size", "r", "g", "b", "alpha", "visible", "type"},
		savedMinimum = 8},
	-- data: names of the fields on the marker. The target is handled like the one of a jump, but must not be called jumpX there
	tele = {name = "Teleport", check = "teleX", target = true,
		fields = {"jumpX", "jumpY", "jumpZ", "teleAngle", "teleKeep", "telePower", "teleDelay", "jumpDone", "jumpLine"},
		data = {jumpX = "teleX", jumpY = "teleY", jumpZ = "teleZ"},
		saved = {"jumpX", "jumpY", "jumpZ", "teleAngle", "teleKeep", "telePower", "teleDelay", "size", "r", "g", "b", "alpha", "visible", "jumpLine", "type"},
		savedMinimum = 15},
	sf = {name = "SF", check = "flyAngle",
		fields = {"flyAngle", "flyPitch", "flySpeed", "flyOwn", "flyPower", "flyTurn", "turnPower", "jumpDone", "jumpLine"},
		saved = {"flyAngle", "flyPitch", "flySpeed", "flyOwn", "size", "r", "g", "b", "alpha", "visible", "jumpLine", "type", "flyPower", "flyTurn", "turnPower"},
		savedMinimum = 12},
	blow = {name = "Blow", check = "blowTurn",
		fields = {"blowFX", "blowFY", "blowFZ", "blowUX", "blowUY", "blowUZ", "blowDX", "blowDY", "blowDZ", "blowTurn", "blowDir", "blowPos", "blowDist", "blowTilt",
			"blowEnds", "blowAX", "blowAY", "blowAZ", "blowBX", "blowBY", "blowBZ", "jumpDone", "jumpLine"},
		saved = {"blowFX", "blowFY", "blowFZ", "blowUX", "blowUY", "blowUZ", "blowDX", "blowDY", "blowDZ", "blowTurn", "blowDir", "blowPos", "blowDist",
			"size", "r", "g", "b", "alpha", "visible", "jumpLine", "type", "blowTilt",
			"blowEnds", "blowAX", "blowAY", "blowAZ", "blowBX", "blowBY", "blowBZ"},
		savedMinimum = 21},
}

-- "jump" stands for any marker of this tool in this file, jump.kind tells which function it has
Jumps = {
	kind = "jump",  -- open main tab (or "stop"), the key places markers of this kind
	start = nil,    -- start point has been set, the target is still missing
	edit = nil,     -- marker opened in the window: {marker, kind, plus the fields from KINDS}
	retarget = nil, -- a new target is being chosen for this jump
	grab = nil,     -- the new target was grabbed directly in the map, without the window: {x, y} = cursor position at that moment
	resize = nil,   -- a thickness button of the tube (Blow) is pressed: {jump, way = -1 or 1, next}
	endDrag = nil,  -- an end of the tube (Blow) is being dragged: {jump, index = 1 or 2, 0 = the whole tube, x, y, moved}
	drag = nil,     -- the target of the open jump is being dragged with the mouse: {x, y, moved}
}

-- jumpDone = 1: locked (every function), the marker can only be viewed. jumpLine = 1: the flight path is visible
local lockedClick           -- last clicked locked start marker: {marker, time}
local KEYBOARD_SUBMODE = 2  -- editor: selected, but not attached to the mouse
local lastClick             -- for the double click on a start marker: {time, x, y, marker}
local pending       -- marker requested from the editor
local commitTimer
local markers, markersUpdated = {}, 0
local focusedEdit
local mouseHeld = false     -- the click that set the target has not been released yet
local showPending = false   -- the window opens shortly after the mouse button is released
local showAt = 0            -- not before this time
local blockedUntil = 0      -- until then the editor must not select anything
local driven = {}           -- markers placed while driving (SF, Blow): {x, y, z, marker = in the map, test = stand-in during the map test}
local testMarkers = {}      -- these stand-in markers, so a new point can be tried right away
local readyAt = 0           -- the point that was just placed must not trigger immediately
local defaults = {          -- new markers use the settings that were changed last
	sf = {flyOwn = 0, flyPower = 100, flyTurn = 0, turnPower = 0},
	blow = {blowTurn = 60, blowDir = 1, blowPos = 1, blowDist = 5, blowTilt = 1},
}
local TUBE_ALPHA = 1        -- as good as invisible: marks a cylinder that has a tilted tube drawn instead
local tubeAlpha = {}        -- the real opacity of this cylinder
local drawnAt = {}          -- checkpoint or ring -> position where MTA last redrew it: {x, y, z, time}

function msg(text)
	outputChatBox("#FFA500[Toolkit] #FFFFFF" .. text, 255, 255, 255, true)
end

-- Like getMarkerColor, even while the cylinder is replaced by a tilted tube
local function getLookColor(marker)
	local r, g, b, alpha = getMarkerColor(marker)
	return r, g, b, alpha == TUBE_ALPHA and (tubeAlpha[marker] or 255) or alpha
end

-- State ---------------------------------------------------------------------------------------

addEventHandler("onClientGUIFocus", root, function()
	local kind = getElementType(source)
	if kind == "gui-edit" or kind == "gui-memo" then focusedEdit = source end
end)
addEventHandler("onClientGUIBlur", root, function()
	if source == focusedEdit then focusedEdit = nil end
end)

local function isTyping()
	return isChatBoxInputActive() or isConsoleActive() or isMainMenuActive() or guiGetInputEnabled()
		or (isElement(focusedEdit) and guiGetVisible(focusedEdit)) or false
end

local function isInEditorDimension()
	local editor = getResourceFromName("editor_main")
	return editor and getResourceState(editor) == "running"
		and getElementDimension(localPlayer) == exports.editor_main:getWorkingDimension() or false
end

local function isMapping()
	return not getPedOccupiedVehicle(localPlayer) and isInEditorDimension() and getCameraTarget() ~= localPlayer
end

Jumps.isMapping = isMapping

-- In the quick test (F6) the map is not running, so this tool handles the flight
JumpFlight.isActive = isInEditorDimension
Backwards.isActive = isInEditorDimension
Teleport.isActive = isInEditorDimension
-- In the normal map test the sf.lua of the map does the work, it just does not know points placed a moment ago
SlowbugFix.isActive = function(marker)
	return getTickCount() >= readyAt and (testMarkers[marker] or isInEditorDimension()) or false
end
BlowCheck.isActive = SlowbugFix.isActive

-- Tell what the marker measured while testing, this makes it easy to find the right limit
function BlowCheck.report(reason, turned, moved, distance, settings)
	local text = {turn = "wrong car rotation", direction = "wrong driving direction", position = "too far off the line"}
	msg(string.format("Blow: %s#FFFFFF. Rotation %.0f°, direction %.0f° (allowed %.0f°), distance %.1f m%s.",
		reason and "#FF5A5A" .. text[reason] or "#5ADC5Apasst", turned, moved, settings.turn, distance,
		settings.checkPosition and string.format(" (allowed %.1f m)", settings.distance) or ""))
end

local function round(value)
	return math.floor(value * 10000 + 0.5) / 10000
end

-- Data -----------------------------------------------------------------------------------------

-- "jump", "stop", "back", "tele", "sf", "blow" or nil for other markers
local function getKind(marker)
	for kind, info in pairs(KINDS) do
		if getElementData(marker, info.check) then return kind end
	end
end

local function dataName(kind, field)
	local names = KINDS[kind].data
	return names and names[field] or field
end

function Jumps.read(marker)
	if Jumps.edit and Jumps.edit.marker == marker then return Jumps.edit end
	local kind = getKind(marker)
	if not kind then return nil end
	local jump = {marker = marker, kind = kind}
	for _, field in ipairs(KINDS[kind].fields) do
		jump[field] = tonumber(getElementData(marker, dataName(kind, field)))
	end
	if kind == "stop" then
		jump.jumpHold = jump.jumpHold or 0
		jump.jumpDone = jump.jumpDone or 0
		return jump
	end
	if kind == "back" then
		jump.backPower = jump.backPower or 100
		jump.jumpDone = jump.jumpDone or 0
		return jump
	end
	if kind == "sf" then
		jump.flyPitch = jump.flyPitch or 0
		jump.flySpeed = jump.flySpeed or 200
		jump.flyOwn = jump.flyOwn or 0
		jump.flyPower = jump.flyPower or 100
		jump.flyTurn = jump.flyTurn or 0
		jump.turnPower = jump.turnPower or 0
		jump.jumpDone = jump.jumpDone or 0
		jump.jumpLine = jump.jumpLine or (jump.jumpDone == 1 and 0 or 1)
		return jump
	end
	if kind == "blow" then
		-- Without a remembered car: upright, forwards to the north
		for field, default in pairs({blowFX = 0, blowFY = 1, blowFZ = 0, blowUX = 0, blowUY = 0, blowUZ = 1, blowDX = 0, blowDY = 1, blowDZ = 0,
			blowDir = 1, blowPos = 1, blowDist = 5, blowTilt = 1, jumpDone = 0,
			blowEnds = 0, blowAX = 0, blowAY = 0, blowAZ = 0, blowBX = 0, blowBY = 0, blowBZ = 0}) do
			jump[field] = jump[field] or default
		end
		jump.blowTurn = jump.blowTurn or 60
		if getMarkerType(marker) == "checkpoint" then jump.blowTilt = 0 end -- always upright
		jump.jumpLine = jump.jumpLine or (jump.jumpDone == 1 and 0 or 1)
		return jump
	end
	if not (jump.jumpX and jump.jumpY and jump.jumpZ) then return nil end
	if kind == "tele" then
		jump.teleAngle = jump.teleAngle or 0
		jump.teleKeep = jump.teleKeep or 0
		jump.telePower = jump.telePower or 100
		jump.teleDelay = jump.teleDelay or 0
	else
		jump.jumpHeight = jump.jumpHeight or 5
		jump.jumpSpeed = jump.jumpSpeed or 0
		jump.jumpCurve = jump.jumpCurve or 0
		jump.jumpKeep = jump.jumpKeep or 0
		jump.jumpAfter = jump.jumpAfter or 0
	end
	jump.jumpDone = jump.jumpDone or 0
	jump.jumpLine = jump.jumpLine or (jump.jumpDone == 1 and 0 or 1)
	return jump
end

local function isShown(jump)
	return jump.jumpLine == 1
end

local function solve(x, y, z, jump)
	return JumpFlight.solve(x, y, z, jump.jumpX, jump.jumpY, jump.jumpZ + CONFIG.START_ABOVE_GROUND,
		jump.jumpHeight, jump.jumpSpeed, JumpFlight.getGravity(), jump.jumpCurve)
end

function Jumps.getFlight(jump)
	local x, y, z = getElementPosition(jump.marker)
	return solve(x, y, z, jump)
end

-- These two trigger at any height, even on a track above
local function standsOnGround(kind)
	return kind == "cylinder" or kind == "checkpoint"
end

Jumps.isFlat = standsOnGround

-- Tilted tube of a Blow marker?
function Jumps.isTilted(jump)
	return jump.kind == "blow" and jump.blowTilt > 0 and standsOnGround(jump.type or getMarkerType(jump.marker))
end

-- The marker in the map: under a tilted tube there is always a cylinder. MTA cannot make checkpoints and arrows
-- invisible, so a type that triggers in exactly the same way is used instead
local function getRealType(jump)
	if Jumps.isTilted(jump) then return "cylinder" end
	if not jump.visible then return jump.type == "checkpoint" and "cylinder" or jump.type == "arrow" and "corona" or jump.type end
	return jump.type
end

-- Send everything to the server, which stores it in the map
local function send(jump)
	local values = {kind = jump.kind}
	for _, field in ipairs(KINDS[jump.kind].fields) do
		values[dataName(jump.kind, field)] = round(jump[field])
	end
	if jump.lookChanged then
		jump.lookChanged = nil
		values.type = getRealType(jump)
		values.size = round(jump.size)
		values.color = string.format("#%02X%02X%02X%02X", jump.r, jump.g, jump.b, jump.visible and jump.alpha or 0)
	end
	values.saved, jump.newSaved = jump.newSaved, nil
	values.position, jump.newPosition = jump.newPosition, nil
	triggerServerEvent("toolkit:update", resourceRoot, jump.marker, values)
end

local function commit()
	commitTimer = nil
	local jump = Jumps.edit
	if jump and isElement(jump.marker) then send(jump) end
end

-- Do not send every single movement of a slider
function Jumps.changed()
	if not commitTimer then
		commitTimer = setTimer(commit, 250, 1)
	end
end

-- Type, size, color or visibility of the marker: show it here right away, the server stores it in the map
function Jumps.lookChanged()
	local jump = Jumps.edit
	jump.lookChanged = true
	if Jumps.isTilted(jump) then jump.blowTilt = jump.type == "checkpoint" and 2 or 1 end
	local kind = getRealType(jump)
	if getMarkerType(jump.marker) ~= kind then setMarkerType(jump.marker, kind) end
	setMarkerSize(jump.marker, jump.size)
	setMarkerColor(jump.marker, jump.r, jump.g, jump.b, jump.visible and jump.alpha or 0)
	Jumps.changed()
end

-- From the marker to the middle of the car: cylinder and checkpoint start at the bottom, the other types have their point in the middle
local function getCarOffset(jump, kind)
	if not standsOnGround(kind) then return 0, 0, 0 end
	if jump.kind == "blow" and jump.blowTilt > 0 then
		return jump.blowUX * CONFIG.START_ABOVE_GROUND, jump.blowUY * CONFIG.START_ABOVE_GROUND, jump.blowUZ * CONFIG.START_ABOVE_GROUND
	end
	return 0, 0, CONFIG.START_ABOVE_GROUND
end

-- Change the type, the middle of the car stays where it is
local function changeShape(change)
	local jump = Jumps.edit
	local ax, ay, az = getCarOffset(jump, jump.type)
	change(jump)
	local bx, by, bz = getCarOffset(jump, jump.type)
	if ax ~= bx or ay ~= by or az ~= bz then
		local x, y, z = getElementPosition(jump.marker)
		x, y, z = x + ax - bx, y + ay - by, z + az - bz
		setElementPosition(jump.marker, x, y, z)
		jump.newPosition = {x, y, z}
	end
	Jumps.lookChanged()
end

function Jumps.setType(kind)
	local jump = Jumps.edit
	if not jump or Jumps.isLocked() or jump.type == kind then return end
	changeShape(function() jump.type = kind end)
	if Jumps.isTilted(jump) and jump.blowEnds == 0 then Jumps.layAcross() end
end

-- Blow: tilt the tube the way the remembered car lies
function Jumps.setTilt(tilted)
	local jump = Jumps.edit
	if not jump or jump.kind ~= "blow" or Jumps.isLocked() then return end
	changeShape(function() jump.blowTilt = tilted and 1 or 0 end)
	if Jumps.isTilted(jump) and jump.blowEnds == 0 then Jumps.layAcross() end
end

local function flush()
	if commitTimer then
		killTimer(commitTimer)
		commit()
	end
end

-- Read type, size, color and visibility from the marker
local function readLook(jump)
	local r, g, b, alpha = getLookColor(jump.marker)
	jump.type = getMarkerType(jump.marker)
	if jump.type == "cylinder" and jump.blowTilt == 2 then jump.type = "checkpoint" end
	jump.size = getMarkerSize(jump.marker)
	jump.r, jump.g, jump.b = r, g, b
	jump.visible = alpha > 0
	jump.alpha = alpha > 0 and alpha or 255 -- opacity when it is made visible again
end

function Jumps.open(marker)
	flush()
	Jumps.edit = nil
	Jumps.edit = Jumps.read(marker)
	local jump = Jumps.edit
	if not jump then return end
	lockedClick = nil
	Jumps.kind = jump.kind
	readLook(jump)
	jump.saved = getElementData(marker, "jumpSaved") or nil
	-- While the mouse button is held, wait for the release. Otherwise the click would hit a button in the window
	showPending, showAt = mouseHeld and true or false, 0
	if not showPending then Panel.show(true) end
end

local function showPanel()
	if not showPending or getTickCount() < showAt then return end
	showPending = false
	if Jumps.edit then Panel.show(true) end
end

function Jumps.close()
	flush()
	Jumps.edit, Jumps.drag = nil, nil
	showPending = false
	Panel.show(false)
end

-- Different main tab: the open marker does not belong there
function Jumps.setKind(kind)
	if Jumps.kind == kind then return end
	Jumps.kind = kind
	if Jumps.edit and Jumps.edit.kind ~= kind then
		flush()
		Jumps.edit, Jumps.drag = nil, nil
	end
	Panel.refresh()
end

-- Locked jumps can only be viewed
function Jumps.isLocked()
	return Jumps.edit ~= nil and Jumps.edit.jumpDone == 1
end

-- Lock and line apply here right away, before the server answers
local function setField(jump, field, value)
	jump[field] = value
	setElementData(jump.marker, dataName(jump.kind, field), value, false)
end

local function apply(jump)
	if jump == Jumps.edit then Jumps.changed() else send(jump) end
end

-- Remember the state that "Discard changes" goes back to
local function remember(jump)
	if jump ~= Jumps.edit then readLook(jump) end
	local values = {getElementPosition(jump.marker)}
	for _, field in ipairs(KINDS[jump.kind].saved) do
		local value = jump[field]
		if field == "visible" then
			value = value and 1 or 0
		elseif field == "type" then
			for i, kind in ipairs(MARKER_TYPES) do
				if kind == jump.type then value = i end
			end
		end
		values[#values + 1] = value
	end
	for i, value in ipairs(values) do
		values[i] = string.format("%.4f", value):gsub("%.?0+$", "")
	end
	jump.saved = table.concat(values, ",")
	jump.newSaved = jump.saved
	setElementData(jump.marker, "jumpSaved", jump.saved, false)
end

function Jumps.setLocked(jump, locked)
	if (jump.jumpDone == 1) == locked then return end
	if locked then
		if exports.editor_main:getSelectedElement() == jump.marker then Jumps.releaseSelection() end
		if Jumps.retarget == jump.marker then Jumps.retarget, Jumps.grab = nil, nil end
	else
		remember(jump)
	end
	setField(jump, "jumpDone", locked and 1 or 0)
	apply(jump)
end

function Jumps.setLine(jump, shown)
	setField(jump, "jumpLine", shown and 1 or 0)
	apply(jump)
end

-- "Discard changes": everything as it was before the last unlock, including the start point. Locked again afterwards
function Jumps.revert()
	local jump = Jumps.edit
	if not jump or Jumps.isLocked() or not jump.saved then return end
	local values = {}
	for value in string.gmatch(jump.saved, "[^,]+") do
		values[#values + 1] = tonumber(value)
	end
	local info, line = KINDS[jump.kind], false
	if #values < 3 + info.savedMinimum then return msg("The remembered state cannot be read.") end
	Jumps.releaseSelection()
	for i, field in ipairs(info.saved) do
		local value = values[3 + i]
		if value == nil then
			-- older states do not know this field yet, it stays as it is
		elseif field == "visible" then
			jump.visible = value == 1
		elseif field == "jumpLine" then
			line = value == 1
		elseif field == "type" then
			jump.type = MARKER_TYPES[value] or jump.type
		else
			jump[field] = value
		end
	end
	if jump.kind == "blow" and #values < 3 + #info.saved then jump.blowEnds = 0 end -- there were no separate ends back then
	setElementPosition(jump.marker, values[1], values[2], values[3])
	jump.newPosition = {values[1], values[2], values[3]}
	Jumps.lookChanged()
	if jump.kind ~= "back" and jump.kind ~= "stop" then Jumps.setLine(jump, line) end
	Jumps.setLocked(jump, true)
	Panel.refresh()
	msg("Changes discarded. The marker is back to how it was before editing, and locked.")
end

local function defaultHeight(x1, y1, x2, y2)
	return math.floor(math.max(2, math.min(60, getDistanceBetweenPoints2D(x1, y1, x2, y2) * 0.12)) + 0.5)
end

local function createBackwards(x, y, z)
	pending = {x, y, z}
	exports.editor_main:doCreateElement("marker", "editor_main", {
		position = {round(x), round(y), round(z)},
		type = "corona",
		size = CONFIG.MARKER_SIZE,
		color = CONFIG.BACK_COLOR,
		backPower = 100,
		jumpDone = 0,
	}, false)
end

local function createStop(x, y, z)
	pending = {x, y, z}
	exports.editor_main:doCreateElement("marker", "editor_main", {
		position = {round(x), round(y), round(z)},
		type = "corona",
		size = CONFIG.MARKER_SIZE,
		color = CONFIG.STOP_COLOR,
		jumpStop = 1,
		jumpHold = 0,
		jumpDone = 0,
	}, false)
end

-- Camera direction as the rotation of a car: 0 = north, 90 = west
function Jumps.getCameraAngle()
	local cx, cy, _, lx, ly = getCameraMatrix()
	return math.floor(math.deg(math.atan2(cx - lx, ly - cy)) + 0.5) % 360
end

-- Setting changed: the next markers of this function get it, too (SF, Blow)
function Jumps.setDefault(kind, field, value)
	if defaults[kind] and defaults[kind][field] then defaults[kind][field] = value end
end

-- Request a marker from the editor with the settings used last. Returns its data
local function createWithDefaults(kind, x, y, z, size, color, data)
	for field, value in pairs(defaults[kind]) do
		data[field] = value
	end
	local parameters = {
		position = {round(x), round(y), round(z)},
		type = "corona",
		size = size,
		color = color,
		jumpDone = 0,
	}
	for field, value in pairs(data) do
		parameters[field] = round(value)
	end
	exports.editor_main:doCreateElement("marker", "editor_main", parameters, false)
	return data
end

-- turn = angular velocity, rotation = orientation of the car. Returns the data of the point
local function createSf(x, y, z, angle, pitch, speed, turn, rotation)
	return createWithDefaults("sf", x, y, z, CONFIG.SF_SIZE, CONFIG.SF_COLOR, {flyAngle = angle, flyPitch = pitch, flySpeed = speed,
		turnX = turn[1], turnY = turn[2], turnZ = turn[3], rotX = rotation[1], rotY = rotation[2], rotZ = rotation[3]})
end

-- front, roof = direction of the front and the roof of the car, dx, dy, dz = driving direction (all with length 1)
local function createBlow(x, y, z, front, roof, dx, dy, dz)
	return createWithDefaults("blow", x, y, z, CONFIG.BLOW_SIZE, CONFIG.BLOW_COLOR, {blowFX = front[1], blowFY = front[2], blowFZ = front[3],
		blowUX = roof[1], blowUY = roof[2], blowUZ = roof[3], blowDX = dx, blowDY = dy, blowDZ = dz})
end

-- Forwards instead of backwards or the other way round: the remembered car turns around, the driving direction stays
function Jumps.flipBlow()
	local jump = Jumps.edit
	if not jump or jump.kind ~= "blow" or Jumps.isLocked() then return end
	jump.blowFX, jump.blowFY, jump.blowFZ = -jump.blowFX, -jump.blowFY, -jump.blowFZ
	Jumps.changed()
end

-- "forwards", "backwards" or "sideways": how the remembered car was driving
function Jumps.getBlowStyle(jump)
	local along = jump.blowFX * jump.blowDX + jump.blowFY * jump.blowDY + jump.blowFZ * jump.blowDZ
	return along > 0.7 and "forwards" or along < -0.7 and "backwards" or "sideways"
end

local function isDriving()
	local vehicle = getPedOccupiedVehicle(localPlayer)
	local editor = getResourceFromName("editor_main")
	return vehicle and getVehicleController(vehicle) == localPlayer and editor and getResourceState(editor) == "running" and vehicle or false
end

-- While driving: Num 1 = SF point with the flight path, Num 2 = Blow marker with the current rotation of the car
local function setFromCar(vehicle, kind)
	local size, color = CONFIG.SF_SIZE, CONFIG.SF_COLOR
	if kind == "blow" then size, color = CONFIG.BLOW_SIZE, CONFIG.BLOW_COLOR end
	local vx, vy, vz = getElementVelocity(vehicle)
	local length = math.sqrt(vx * vx + vy * vy + vz * vz)
	local speed = length * 180
	if speed < CONFIG.SF_MIN_SPEED then return msg("You have to be moving: the marker remembers " .. (kind == "blow" and "how the car drives." or "where the car flies.")) end
	local dx, dy, dz = vx / length, vy / length, vz / length
	local angle, pitch = math.deg(math.atan2(-dx, dy)) % 360, math.deg(math.asin(math.max(-1, math.min(1, dz))))
	-- A marker already triggers at its edge. So it is placed one size further ahead, then its edge is exactly here
	local x, y, z = getElementPosition(vehicle)
	x, y, z = x + dx * size, y + dy * size, z + dz * size
	readyAt = getTickCount() + 700
	local entry = {x = x, y = y, z = z, name = KINDS[kind].name}
	driven[#driven + 1] = entry
	local data
	if kind == "blow" then
		local matrix = getElementMatrix(vehicle)
		data = createBlow(x, y, z, matrix[2], matrix[3], dx, dy, dz)
	else
		data = createSf(x, y, z, angle, pitch, speed, {getElementAngularVelocity(vehicle)}, {getElementRotation(vehicle)})
	end
	if not isInEditorDimension() then
		local marker = createMarker(x, y, z, "corona", size, getColorFromString(color))
		setElementDimension(marker, getElementDimension(localPlayer))
		setElementInterior(marker, getElementInterior(localPlayer))
		for field, value in pairs(data) do
			setElementData(marker, field, value, false)
		end
		testMarkers[marker] = true
		entry.test = marker
	end
	if kind == "blow" then
		return msg("Blow marker placed: #FFA500" .. Jumps.getBlowStyle(data) .. "#FFFFFF. Num 3 deletes it again.")
	end
	msg(string.format("SF point placed: #FFA500%.0f km/h#FFFFFF. Num 3 deletes it again.", speed))
end

local function removeTestMarker(marker)
	if not marker then return end
	testMarkers[marker] = nil
	if isElement(marker) then destroyElement(marker) end
end

-- Num 3 while driving: delete the last point again
local function undoFromCar()
	local dimension = exports.editor_main:getWorkingDimension()
	while #driven > 0 do
		local entry = driven[#driven]
		if not entry.marker then return msg("The marker is still being created, press again in a moment.") end
		-- Skip points that were already deleted in the editor
		if isElement(entry.marker) and getElementDimension(entry.marker) == dimension then
			if tonumber(getElementData(entry.marker, "jumpDone")) == 1 then return msg("The last marker is locked.") end
			driven[#driven] = nil
			removeTestMarker(entry.test)
			triggerServerEvent("doDestroyElement", entry.marker, true)
			return msg("Last marker deleted (" .. entry.name .. ").")
		end
		driven[#driven] = nil
		removeTestMarker(entry.test)
	end
	msg("No markers placed while driving are left.")
end

-- Back in the editor the real markers are there
local function clearTestMarkers()
	if not next(testMarkers) or not isInEditorDimension() then return end
	for _, entry in ipairs(driven) do
		removeTestMarker(entry.test)
		entry.test = nil
	end
end

-- The car faces the direction you were looking in when placing the target
local function createTeleport(start, x, y, z)
	pending = {start[1], start[2], start[3]}
	exports.editor_main:doCreateElement("marker", "editor_main", {
		position = {round(start[1]), round(start[2]), round(start[3])},
		type = "corona",
		size = CONFIG.MARKER_SIZE,
		color = CONFIG.TELE_COLOR,
		teleX = round(x), teleY = round(y), teleZ = round(z),
		teleAngle = Jumps.getCameraAngle(),
		teleKeep = 0,
		telePower = 100,
		teleDelay = 0,
		jumpDone = 0,
	}, false)
end

local function create(start, x, y, z)
	pending = {start[1], start[2], start[3]}
	exports.editor_main:doCreateElement("marker", "editor_main", {
		position = {round(start[1]), round(start[2]), round(start[3])},
		type = "corona",
		size = CONFIG.MARKER_SIZE,
		color = CONFIG.MARKER_COLOR,
		jumpX = round(x), jumpY = round(y), jumpZ = round(z),
		jumpHeight = defaultHeight(start[1], start[2], x, y),
		jumpSpeed = 0,
		jumpCurve = 0,
		jumpKeep = 0,
		jumpAfter = 0,
		jumpDone = 0,
	}, false)
end

addEvent("onClientElementCreate", true)
addEventHandler("onClientElementCreate", root, function()
	markersUpdated = 0
	if getElementType(source) ~= "marker" then return end
	local x, y, z = getElementPosition(source)
	for _, entry in ipairs(driven) do
		if not entry.marker and getDistanceBetweenPoints3D(x, y, z, entry.x, entry.y, entry.z) < 0.1 then
			entry.marker = source
			return
		end
	end
	if not pending then return end
	if getDistanceBetweenPoints3D(x, y, z, pending[1], pending[2], pending[3]) > 0.1 then return end
	pending = nil
	Jumps.open(source)
end)

-- Aiming ----------------------------------------------------------------------------------------

local objects, objectsUpdated = {}, 0

-- Hits objects the way you see them. This way objects without collision count, too
local function traceMesh(cx, cy, cz, dx, dy, dz)
	if not processLineAgainstMesh then return nil end
	if getTickCount() - objectsUpdated > 300 then
		objectsUpdated = getTickCount()
		objects = getElementsByType("object", root, true)
	end
	local dimension, range = getElementDimension(localPlayer), CONFIG.MESH_RANGE
	local ex, ey, ez = cx + dx * range, cy + dy * range, cz + dz * range
	local best, bx, by, bz = range, nil, nil, nil
	for _, object in ipairs(objects) do
		if isElement(object) and getElementDimension(object) == dimension then
			local ox, oy, oz = getElementPosition(object)
			local scale = getObjectScale(object) or 1
			-- Rough filter: distance of the object center to the ray
			local along = math.max(0, math.min(range, (ox - cx) * dx + (oy - cy) * dy + (oz - cz) * dz))
			local away = getDistanceBetweenPoints3D(ox, oy, oz, cx + dx * along, cy + dy * along, cz + dz * along)
			if scale > 0.01 and away <= (getElementRadius(object) or 100) * scale * 1.5 + 5 then
				-- MTA checks the model at its original size, so the ray is converted to match
				local hit, _, _, _, _, x, y, z = processLineAgainstMesh(object,
					(cx - ox) / scale + ox, (cy - oy) / scale + oy, (cz - oz) / scale + oz,
					(ex - ox) / scale + ox, (ey - oy) / scale + oy, (ez - oz) / scale + oz)
				if hit and x then
					x, y, z = (x - ox) * scale + ox, (y - oy) * scale + oy, (z - oz) * scale + oz
					local distance = getDistanceBetweenPoints3D(cx, cy, cz, x, y, z)
					if distance < best then
						best, bx, by, bz = distance, x, y, z
					end
				end
			end
		end
	end
	return bx, by, bz, best
end

-- Point below the cursor or crosshair. If nothing is there, the camera position counts (points in the air)
local function aim()
	local cx, cy, cz, lx, ly, lz = getCameraMatrix()
	if getKeyState("lshift") or getKeyState("rshift") then return cx, cy, cz, false end

	local tx, ty, tz
	if isCursorShowing() then
		local _, _, wx, wy, wz = getCursorPosition()
		tx, ty, tz = wx, wy, wz
	else
		tx, ty, tz = lx, ly, lz
	end
	local dx, dy, dz = tx - cx, ty - cy, tz - cz
	local length = math.sqrt(dx * dx + dy * dy + dz * dz)
	if length < 0.001 then return cx, cy, cz, false end
	dx, dy, dz = dx / length, dy / length, dz / length
	local mx, my, mz, distance = traceMesh(cx, cy, cz, dx, dy, dz)
	-- If a visible object is hit, only the game world can be in front of it, not an invisible collision
	local hit, x, y, z = processLineOfSight(cx, cy, cz, cx + dx * 1000, cy + dy * 1000, cz + dz * 1000,
		true, true, false, not mx, true, false, false, false, localPlayer)
	if mx and (not hit or distance < getDistanceBetweenPoints3D(cx, cy, cz, x, y, z)) then
		return mx, my, mz, true
	end
	if hit then return x, y, z, true end
	return cx, cy, cz, false
end

local function getMarkers()
	if getTickCount() - markersUpdated > 500 then
		markersUpdated = getTickCount()
		markers = {}
		local dimension = getElementDimension(localPlayer)
		for _, marker in ipairs(getElementsByType("marker")) do
			if getElementDimension(marker) == dimension and getKind(marker) then
				markers[#markers + 1] = marker
			end
		end
	end
	return markers
end

-- The toolkit draws the tilted tubes in the editor and in the quick test. In the full map test the blow.lua of the map does it
function BlowCheck.getMarkers()
	local list = {}
	if not isInEditorDimension() then return list end
	for _, marker in ipairs(getMarkers()) do
		if isElement(marker) and getKind(marker) == "blow" then list[#list + 1] = marker end
	end
	return list
end

BlowCheck.getColor = getLookColor

-- Hide cylinders that have a tilted tube drawn instead. Color changes made in the editor still arrive
local function updateTubes()
	for _, marker in ipairs(BlowCheck.getMarkers()) do
		local r, g, b, alpha = getMarkerColor(marker)
		if BlowCheck.getSettings(marker).tilt > 0 then
			if alpha ~= TUBE_ALPHA and alpha > 0 then
				tubeAlpha[marker] = alpha
				setMarkerColor(marker, r, g, b, TUBE_ALPHA)
			end
		elseif alpha == TUBE_ALPHA then
			setMarkerColor(marker, r, g, b, tubeAlpha[marker] or 255)
		end
	end
end

-- Checkpoint and ring stay in place when moved until MTA creates them again. That happens when the size changes
local function followMarker(marker, x, y, z)
	local kind, last, now = getMarkerType(marker), drawnAt[marker], getTickCount()
	if kind ~= "checkpoint" and kind ~= "ring" then
		drawnAt[marker] = nil
	elseif not last then
		drawnAt[marker] = {x, y, z, now}
	elseif (x ~= last[1] or y ~= last[2] or z ~= last[3]) and now - last[4] >= 50 then
		local size = getMarkerSize(marker)
		setMarkerSize(marker, size + 0.01)
		setMarkerSize(marker, size)
		drawnAt[marker] = {x, y, z, now}
	end
end

addEventHandler("onClientElementDestroy", root, function()
	tubeAlpha[source], drawnAt[source] = nil, nil
end)

-- Without the toolkit the markers have to look normal in the editor again
addEventHandler("onClientResourceStop", resourceRoot, function()
	for marker, alpha in pairs(tubeAlpha) do
		if isElement(marker) then
			local r, g, b, now = getMarkerColor(marker)
			if now == TUBE_ALPHA then setMarkerColor(marker, r, g, b, alpha) end
		end
	end
end)

-- Tube from end to end (Blow) --------------------------------------------------------------------

-- Both ends in the world: {{x, y, z}, {x, y, z}}
function Jumps.getEnds(jump)
	local x, y, z = getElementPosition(jump.marker)
	if jump.blowEnds == 1 then
		return {{x + jump.blowAX, y + jump.blowAY, z + jump.blowAZ}, {x + jump.blowBX, y + jump.blowBY, z + jump.blowBZ}}
	end
	local from, axis, length = BlowCheck.getTube(jump.marker, {tilt = jump.blowTilt, roof = {jump.blowUX, jump.blowUY, jump.blowUZ}})
	return {from, {from[1] + axis[1] * length, from[2] + axis[2] * length, from[3] + axis[3] * length}}
end

-- Applies here immediately so the tube follows while dragging. false if the ends would be too close together or too far away
local function setEnds(jump, ends)
	local x, y, z = getElementPosition(jump.marker)
	local a, b = ends[1], ends[2]
	if getDistanceBetweenPoints3D(a[1], a[2], a[3], b[1], b[2], b[3]) < 1
		or getDistanceBetweenPoints3D(x, y, z, a[1], a[2], a[3]) > CONFIG.TUBE_MAX
		or getDistanceBetweenPoints3D(x, y, z, b[1], b[2], b[3]) > CONFIG.TUBE_MAX then return false end
	for i, name in ipairs({"X", "Y", "Z"}) do
		local origin = i == 1 and x or i == 2 and y or z
		setField(jump, "blowA" .. name, a[i] - origin)
		setField(jump, "blowB" .. name, b[i] - origin)
	end
	setField(jump, "blowEnds", 1)
	return true
end

local function normalize(x, y, z)
	local length = math.sqrt(x * x + y * y + z * z)
	if length < 0.001 then return nil end
	return {x / length, y / length, z / length}
end

-- Track below this point, normal = away from the track
local function findSurface(point, normal, above, below)
	local x, y, z = point[1] + normal[1] * above, point[2] + normal[2] * above, point[3] + normal[3] * above
	local range = above + below
	local mx, my, mz, distance = traceMesh(x, y, z, -normal[1], -normal[2], -normal[3])
	if mx and distance <= range then return {mx, my, mz} end
	local hit, hx, hy, hz = processLineOfSight(x, y, z, x - normal[1] * range, y - normal[2] * range, z - normal[3] * range,
		true, false, false, true, true, false, false, false, localPlayer)
	return hit and {hx, hy, hz} or nil
end

-- Feel the way sideways across the track until it ends, following its bends
local function findEdge(surface, side, roof, points)
	local last, normal = surface, roof
	local missed, i = 0, 0
	while i < CONFIG.TUBE_SEARCH do
		i = i + 1
		local step = missed + 1
		local found = findSurface({last[1] + side[1] * step, last[2] + side[2] * step, last[3] + side[3] * step}, normal, 1.5, 1.5)
		if found then
			side = normalize(found[1] - last[1], found[2] - last[2], found[3] - last[3]) or side
			local along = normal[1] * side[1] + normal[2] * side[2] + normal[3] * side[3]
			normal = normalize(normal[1] - side[1] * along, normal[2] - side[2] * along, normal[3] - side[3] * along) or normal
			last, missed = found, 0
			points[#points + 1] = {found[1] + normal[1], found[2] + normal[2], found[3] + normal[3]}
		else
			-- Small gaps between two objects still belong to the track
			missed = missed + 1
			if missed > 2 then break end
		end
	end
	local over = CONFIG.TUBE_OVER
	return {last[1] + normal[1] + side[1] * over, last[2] + normal[2] + side[2] * over, last[3] + normal[3] + side[3] * over}
end

-- Lay the tube across the driving direction from edge to edge, so nobody can pass beside, below or above it
function Jumps.layAcross()
	local jump = Jumps.edit
	if not jump or jump.kind ~= "blow" or Jumps.isLocked() then return end
	if not Jumps.isTilted(jump) then
		changeShape(function()
			if not standsOnGround(jump.type) then jump.type = "cylinder" end
			jump.blowTilt = 1
		end)
	end
	local roof = {jump.blowUX, jump.blowUY, jump.blowUZ}
	local function getSide(x, y, z)
		return normalize(y * roof[3] - z * roof[2], z * roof[1] - x * roof[3], x * roof[2] - y * roof[1])
	end
	local side = getSide(jump.blowDX, jump.blowDY, jump.blowDZ) or getSide(jump.blowFX, jump.blowFY, jump.blowFZ) or {1, 0, 0}
	local x, y, z = getElementPosition(jump.marker)
	local center = {x + roof[1], y + roof[2], z + roof[3]}
	-- Markers placed while driving are a bit ahead of the car, so in bends they are not exactly on the track
	local surface = findSurface(center, roof, 3, 12)
	if not surface then
		local ends = {}
		for i, way in ipairs({-15, 15}) do
			ends[i] = {center[1] + side[1] * way, center[2] + side[2] * way, center[3] + side[3] * way}
		end
		setEnds(jump, ends)
		Jumps.changed()
		return msg("There is no track below the marker. The tube lies crosswise now, drag both ends to the edges yourself.")
	end
	local points = {{surface[1] + roof[1], surface[2] + roof[2], surface[3] + roof[3]}}
	local a = findEdge(surface, {-side[1], -side[2], -side[3]}, roof, points)
	local b = findEdge(surface, side, roof, points)
	setEnds(jump, {a, b})
	-- On a bent track the tube has to be thick enough to reach the track everywhere
	local axis, away = normalize(b[1] - a[1], b[2] - a[2], b[3] - a[3]) or side, 0
	for _, point in ipairs(points) do
		local ox, oy, oz = point[1] - a[1], point[2] - a[2], point[3] - a[3]
		local along = ox * axis[1] + oy * axis[2] + oz * axis[3]
		away = math.max(away, math.sqrt(math.max(0, ox * ox + oy * oy + oz * oz - along * along)))
	end
	local size = math.ceil((away + 2) * 2) / 2
	if jump.size < size then
		jump.size = size
		Jumps.lookChanged()
		msg(string.format("The track is bent, so the tube is now #FFA500%.1f m #FFFFFFthick (size).", size))
	end
	Jumps.changed()
end

-- Point under the cursor for the end of a tube: free to the left, right, up and down, at the same distance from the camera.
-- With Shift on the track or, beside it, in line with it
local function aimEnd(point, roof)
	local cx, cy, cz, lx, ly, lz = getCameraMatrix()
	local look = normalize(lx - cx, ly - cy, lz - cz)
	local ray = look
	if isCursorShowing() then
		local _, _, wx, wy, wz = getCursorPosition()
		ray = normalize(wx - cx, wy - cy, wz - cz)
	end
	if not look or not ray then return nil end
	local function onPlane(normal)
		local slope = ray[1] * normal[1] + ray[2] * normal[2] + ray[3] * normal[3]
		if math.abs(slope) < 0.15 then return nil end -- almost parallel, even small movements would be huge
		local distance = ((point[1] - cx) * normal[1] + (point[2] - cy) * normal[2] + (point[3] - cz) * normal[3]) / slope
		return distance > 0 and {cx + ray[1] * distance, cy + ray[2] * distance, cz + ray[3] * distance} or nil
	end
	if not getKeyState("lshift") and not getKeyState("rshift") then return onPlane(look) end
	local flat = onPlane(roof)
	if not flat then return onPlane(look) end
	local x, y, z = traceMesh(cx, cy, cz, ray[1], ray[2], ray[3])
	if x and getDistanceBetweenPoints3D(x, y, z, flat[1], flat[2], flat[3]) < 8 then
		return {x + roof[1], y + roof[2], z + roof[3]}
	end
	return flat
end

local function pick()
	local width, height = guiGetScreenSize()
	local px, py = width / 2, height / 2
	if isCursorShowing() then
		local x, y = getCursorPosition()
		px, py = x * width, y * height
	end
	local best, bestDistance = nil, CONFIG.PICK_RADIUS
	for _, marker in ipairs(getMarkers()) do
		if isElement(marker) then
			local sx, sy = getScreenFromWorldPosition(getElementPosition(marker))
			if sx then
				local distance = math.sqrt((sx - px) ^ 2 + (sy - py) ^ 2)
				if distance < bestDistance then
					best, bestDistance = marker, distance
				end
			end
		end
	end
	return best
end

local function isChoosing()
	return Jumps.start ~= nil or Jumps.retarget ~= nil
end

local function cancelChoice()
	Jumps.start, Jumps.retarget, Jumps.grab = nil, nil, nil
	blockedUntil = getTickCount() + 400
	msg("Canceled.")
end

-- Release a selected object, otherwise other tools react to the click
function Jumps.releaseSelection()
	if exports.editor_main:getSelectedElement() then
		exports.editor_main:dropElement(true, true)
	end
end

local function isOverGUI()
	if not isCursorShowing() then return false end
	local ok, element = pcall(function() return exports.editor_gui:guiGetMouseOverElement() end)
	return ok and element and true or false
end

-- All markers of this function for the list, sorted by number. Jumps and stop markers share one list
function Jumps.list(kind)
	kind = kind or Jumps.kind
	if kind == "stop" then kind = "jump" end
	local list = {}
	for i, marker in ipairs(getMarkers()) do
		local jump = isElement(marker) and Jumps.read(marker)
		if jump and (jump.kind == kind or kind == "jump" and jump.kind == "stop") then
			local title = KINDS[jump.kind].name
			local id = getElementID(marker) or ""
			local number = tonumber(string.match(id, "%((%d+)%)$"))
			local _, _, _, alpha = getLookColor(marker)
			list[#list + 1] = {jump = jump, order = number or 100000 + i,
				name = (number and title .. " " .. number or id ~= "" and id or title) .. (alpha == 0 and " (invisible)" or "")}
		end
	end
	table.sort(list, function(a, b) return a.order < b.order end)
	return list
end

-- This marker is highlighted in the list: the one clicked in the editor (a locked one, too), otherwise the one opened in the window
function Jumps.getMarked()
	local selected = exports.editor_main:getSelectedElement()
	if selected and isElement(selected) and getElementType(selected) == "marker" and getKind(selected) then return selected end
	if lockedClick and isElement(lockedClick.marker) then return lockedClick.marker end
	return Jumps.edit and Jumps.edit.marker or nil
end

-- Move the camera in front of the start marker and open it in the window
function Jumps.teleport(marker)
	if not isElement(marker) or not isMapping() then return end
	-- Keep the view direction, otherwise the camera jumps back to the old direction when you fly on
	local cx, cy, cz, lx, ly, lz = getCameraMatrix()
	local dx, dy, dz = lx - cx, ly - cy, lz - cz
	local length = math.sqrt(dx * dx + dy * dy + dz * dz)
	if length < 0.001 then dx, dy, dz = 0, 1, 0 else dx, dy, dz = dx / length, dy / length, dz / length end
	-- Only turn the view when looking up or almost straight down: the camera would be inside the ground otherwise
	local flat = math.sqrt(dx * dx + dy * dy)
	if dz > -0.1 or flat < 0.3 then
		if flat < 0.001 then dx, dy, flat = 0, 1, 1 end
		dz = math.max(-0.8, math.min(-0.15, dz))
		local scale = math.sqrt(1 - dz * dz) / flat
		dx, dy = dx * scale, dy * scale
	end
	local x, y, z = getElementPosition(marker)
	local distance = 15 + getMarkerSize(marker) * 2
	Jumps.releaseSelection()
	setCameraMatrix(x - dx * distance, y - dy * distance, z - dz * distance, x, y, z)
	Jumps.open(marker)
	Panel.refresh()
end

-- Ctrl+J: a selected marker opens directly. Otherwise the list comes first, or the settings as long as there is no marker yet
function Jumps.openList()
	if not isMapping() then return end
	if isChoosing() then cancelChoice() end
	local marker = not Panel.isOpen() and Jumps.getMarked()
	if marker then
		Jumps.open(marker)
		return Panel.showSettings()
	end
	if #Jumps.list() == 0 then return Panel.showSettings() end
	Panel.showList()
end

addCommandHandler("jumps", Jumps.openList)
addCommandHandler("toolkit", Jumps.openList)

local function onPress()
	if getKeyState("lctrl") or getKeyState("rctrl") then
		if Panel.isOpen() then return Jumps.close() end
		return Jumps.openList()
	end
	if isChoosing() then return cancelChoice() end

	local marker = pick()
	if marker then return Jumps.open(marker) end
	if Jumps.edit then Jumps.close() end
	local x, y, z, ground = aim()
	Jumps.releaseSelection()
	z = z + (ground and CONFIG.START_ABOVE_GROUND or 0)
	if Jumps.kind == "stop" then
		msg("Stop marker placed. For normal jumps, open the window (Ctrl+J) and choose #FFA500Jump #FFFFFFnext to the tab Stop.")
		return createStop(x, y, z)
	elseif Jumps.kind == "back" then
		msg("Backwards marker placed. The tab at the top of the window (Ctrl+J) decides what #FFA500J #FFFFFFplaces.")
		return createBackwards(x, y, z)
	elseif Jumps.kind == "sf" then
		msg("SF point placed in view direction. While driving, #FFA500Num 1 #FFFFFFplaces one with your real flight path.")
		pending = {x, y, z}
		local angle = Jumps.getCameraAngle()
		return createSf(x, y, z, angle, 0, 200, {0, 0, 0}, {0, 0, angle})
	elseif Jumps.kind == "blow" then
		msg("Blow marker placed in view direction. While driving, #FFA500Num 2 #FFFFFFplaces one that remembers your car exactly.")
		pending = {x, y, z}
		local angle = math.rad(Jumps.getCameraAngle())
		local dx, dy = -math.sin(angle), math.cos(angle)
		return createBlow(x, y, z, {dx, dy, 0}, {0, 0, 1}, dx, dy, 0)
	end
	Jumps.start = {x, y, z, kind = Jumps.kind}
	msg((Jumps.kind == "tele" and "Teleport: " or "") .. "Start placed. Now set the target with #FFA500left click#FFFFFF. Right click cancels.")
end

-- Drop the grabbed target. Window and cursor mode stay as they are
local function placeGrabbed()
	local marker = Jumps.retarget
	local jump = isElement(marker) and Jumps.read(marker)
	if not jump then
		Jumps.retarget, Jumps.grab = nil, nil
		return
	end
	local x, y, z, found = aim()
	if not found and not getKeyState("lshift") and not getKeyState("rshift") then
		return msg("Nothing there. Point at an object, or hold #FFA500Shift #FFFFFFfor a point in the air.")
	end
	local sx, sy, sz = getElementPosition(marker)
	if getDistanceBetweenPoints3D(sx, sy, sz, x, y, z) < 2 then
		return msg("The target is too close to the start.")
	end
	Jumps.retarget, Jumps.grab = nil, nil
	if jump == Jumps.edit then
		Jumps.setTarget(x, y, z)
		return Panel.refresh()
	end
	setField(jump, "jumpX", x)
	setField(jump, "jumpY", y)
	setField(jump, "jumpZ", z)
	send(jump)
end

local function chooseTarget()
	if Jumps.grab then return placeGrabbed() end
	local x, y, z = aim()

	if Jumps.retarget then
		local marker = Jumps.retarget
		Jumps.retarget = nil
		if not isElement(marker) then return end
		Jumps.open(marker)
		if Jumps.edit then
			Jumps.edit.jumpX, Jumps.edit.jumpY, Jumps.edit.jumpZ = x, y, z
			Jumps.changed()
			Panel.refresh()
		end
		return
	end

	local start = Jumps.start
	if getDistanceBetweenPoints3D(start[1], start[2], start[3], x, y, z) < 2 then
		return msg("The target is too close to the start.")
	end
	Jumps.start = nil
	if start.kind == "tele" then return createTeleport(start, x, y, z) end
	create(start, x, y, z)
end

-- Move the target. false if it would be too close to the start
function Jumps.setTarget(x, y, z)
	local jump = Jumps.edit
	if Jumps.isLocked() then return false end
	local sx, sy, sz = getElementPosition(jump.marker)
	if getDistanceBetweenPoints3D(sx, sy, sz, x, y, z) < 2 then return false end
	jump.jumpX, jump.jumpY, jump.jumpZ = x, y, z
	Jumps.changed()
	return true
end

local function getCursorPixels()
	local width, height = guiGetScreenSize()
	if not isCursorShowing() then return width / 2, height / 2 end
	local x, y = getCursorPosition()
	return x * width, y * height
end

-- Middle of the tube
local function getMiddle(jump)
	local ends, middle = Jumps.getEnds(jump), {}
	for i = 1, 3 do middle[i] = (ends[1][i] + ends[2][i]) / 2 end
	return middle
end

local function updateEndDrag()
	local drag = Jumps.endDrag
	if not drag then return end
	if not isElement(drag.jump.marker) then
		Jumps.endDrag = nil
		return
	end
	local x, y = getCursorPixels()
	-- Without a cursor the camera moves when looking around
	local cx, _, cz, lx, ly = getCameraMatrix()
	local view = isCursorShowing() and 0 or (lx - cx) * 1000 + ly * 1000 + cz
	drag.view = drag.view or view
	if not drag.moved and math.abs(x - drag.x) + math.abs(y - drag.y) < 5 and math.abs(view - drag.view) < 5 then return end
	drag.moved = true
	local jump = drag.jump
	local ends = Jumps.getEnds(jump)
	local from = ends[drag.index] or getMiddle(jump)
	local point = aimEnd(from, {jump.blowUX, jump.blowUY, jump.blowUZ})
	if not point then return end
	if drag.index == 0 then
		-- The ends are relative to the marker and move along
		local mx, my, mz = getElementPosition(jump.marker)
		return setElementPosition(jump.marker, mx + point[1] - from[1], my + point[2] - from[2], mz + point[3] - from[3])
	end
	ends[drag.index] = point
	if setEnds(jump, ends) and jump == Jumps.edit then Panel.refresh() end
end

local function finishEndDrag()
	local drag = Jumps.endDrag
	updateEndDrag()
	Jumps.endDrag = nil
	if not drag or not isElement(drag.jump.marker) then return end
	if drag.moved then
		if drag.index == 0 then drag.jump.newPosition = {getElementPosition(drag.jump.marker)} end
		apply(drag.jump)
	elseif drag.index == 0 then
		-- Just clicked: open the menu, but only after the release is through
		mouseHeld = "mouse1"
		Jumps.open(drag.jump.marker)
		mouseHeld = false
	end
end

-- The buttons in the middle of the tube: {{sx, sy, way}, ...} on the screen, empty = not visible right now.
-- way = -1 thinner, 1 thicker, 0 edit (the only one for locked markers)
local function getSizeButtons(jump)
	if not Jumps.isTilted(jump) or not isShown(jump) then return {} end
	local middle = getMiddle(jump)
	local cx, cy, cz = getCameraMatrix()
	if getDistanceBetweenPoints3D(cx, cy, cz, middle[1], middle[2], middle[3]) > CONFIG.GRAB_DISTANCE then return {} end
	local sx, sy = getScreenFromWorldPosition(middle[1], middle[2], middle[3])
	if not sx then return {} end
	if jump.jumpDone == 1 then return {{sx, sy, 0}} end
	local away = CONFIG.TUBE_BUTTON * 1.3
	return {{sx, sy, 0}, {sx - away, sy, -1}, {sx + away, sy, 1}}
end

-- Button under the cursor or crosshair: marker and way as above
local function findSizeButton()
	local px, py = getCursorPixels()
	for _, marker in ipairs(getMarkers()) do
		local jump = isElement(marker) and getKind(marker) == "blow" and Jumps.read(marker)
		for _, button in ipairs(jump and getSizeButtons(jump) or {}) do
			if math.abs(button[1] - px) <= CONFIG.TUBE_BUTTON / 2 and math.abs(button[2] - py) <= CONFIG.TUBE_BUTTON / 2 then return marker, button[3] end
		end
	end
end

-- Holding it down keeps going
local function updateResize()
	local resize = Jumps.resize
	if not resize then return end
	local jump, now = resize.jump, getTickCount()
	if not isElement(jump.marker) then
		Jumps.resize = nil
		return
	end
	if now < resize.next then return end
	resize.next = now + (resize.started and 100 or 400)
	resize.started = true
	jump.size = math.max(0.5, math.min(50, math.floor(jump.size * 2 + 0.5) / 2 + resize.way * 0.5))
	setMarkerSize(jump.marker, jump.size)
	if jump == Jumps.edit then
		Jumps.lookChanged()
		Panel.refresh()
	end
end

local function startResize(marker, way)
	local jump = Jumps.read(marker)
	if jump ~= Jumps.edit then readLook(jump) end
	Jumps.resize = {jump = jump, way = way, next = 0}
	updateResize()
end

local function finishResize()
	local resize = Jumps.resize
	Jumps.resize = nil
	if resize and resize.jump ~= Jumps.edit and isElement(resize.jump.marker) then
		resize.jump.lookChanged = true
		send(resize.jump)
	end
end

local foundEnd -- 1 or 2: findTarget found this end of a tube, nil: a normal target

-- Start marker of the jump whose target is being pointed at (cursor or crosshair)
local function findTarget()
	foundEnd = nil
	local px, py = getCursorPixels()
	local cx, cy, cz = getCameraMatrix()
	local best, bestDistance = nil, CONFIG.GRAB_RADIUS
	local function check(marker, x, y, z, index)
		if getDistanceBetweenPoints3D(cx, cy, cz, x, y, z) > CONFIG.GRAB_DISTANCE then return end
		local sx, sy = getScreenFromWorldPosition(x, y, z)
		local distance = sx and math.sqrt((sx - px) ^ 2 + (sy - py) ^ 2)
		if distance and distance < bestDistance then
			best, bestDistance, foundEnd = marker, distance, index
		end
	end
	for _, marker in ipairs(getMarkers()) do
		local jump = isElement(marker) and Jumps.read(marker)
		if jump then
			if KINDS[jump.kind].target and jump.jumpDone ~= 1 and isShown(jump) then check(marker, jump.jumpX, jump.jumpY, jump.jumpZ + 0.5) end
			if Jumps.isTilted(jump) and jump.jumpDone ~= 1 and isShown(jump) then
				for index, point in ipairs(Jumps.getEnds(jump)) do check(marker, point[1], point[2], point[3], index) end
			end
			-- If a start marker is closer, the editor should select that one
			check(false, getElementPosition(marker))
		end
	end
	return best or nil
end

-- Like findTarget, but only if the click does not belong to the editor because something is still selected there.
-- If that is the marker of the tube itself and it is not attached to the mouse, the ends can still be grabbed
local function findFreeTarget()
	local target, selected = findTarget(), exports.editor_main:getSelectedElement()
	if not selected then return target end
	return foundEnd and selected == target and exports.editor_main:getSubmode() == KEYBOARD_SUBMODE and target or nil
end

local function updateDrag()
	local drag = Jumps.drag
	if not drag then return end
	if not Jumps.edit or not isCursorShowing() then
		Jumps.drag = nil
		return
	end
	local x, y = getCursorPixels()
	-- A simple click must not move the target
	if not drag.moved and math.abs(x - drag.x) + math.abs(y - drag.y) < 5 then return end
	drag.moved = true
	if x == drag.lastX and y == drag.lastY then return end
	drag.lastX, drag.lastY = x, y
	local tx, ty, tz, found = aim()
	if found and Jumps.setTarget(tx, ty, tz) then Panel.refresh() end
end

-- Second click on the same start marker? The first one goes to the editor as usual and selects it
local function getDoubleClicked()
	local x, y = getCursorPixels()
	local first, now = lastClick, getTickCount()
	lastClick = {time = now, x = x, y = y, marker = pick()}
	if not first or now - first.time > CONFIG.DOUBLE_CLICK or math.abs(x - first.x) + math.abs(y - first.y) > 10 then return nil end
	-- A locked marker is never selected. If something else is still selected, that must not count
	local marker = first.marker or lockedClick and lockedClick.time >= first.time and lockedClick.marker
		or exports.editor_main:getSelectedElement()
	if not marker or not isElement(marker) or getElementType(marker) ~= "marker" or not getKind(marker) then return nil end
	lastClick = nil
	return marker
end

-- Del: the marker under a tube cannot be selected in the editor. Deletes the tube whose buttons are
-- pointed at, otherwise the one opened in the window. false = this is up to the editor
local function deleteTube()
	if exports.editor_main:getSelectedElement() or isChoosing() or mouseHeld then return false end
	local marker = not isOverGUI() and findSizeButton() or Jumps.edit and Jumps.isTilted(Jumps.edit) and Jumps.edit.marker
	if not marker or not isElement(marker) then return false end
	if tonumber(getElementData(marker, "jumpDone")) == 1 then
		msg("The marker is locked. To delete it, click #FFA500Edit #FFFFFFin the menu first.")
		return true
	end
	if Jumps.edit and Jumps.edit.marker == marker then Jumps.close() end
	triggerServerEvent("doDestroyElement", marker, true) -- true = even without selecting it
	msg("Blow marker deleted.")
	return true
end

addEventHandler("onClientKey", root, function(key, pressed)
	if key == "delete" then
		if pressed and not isTyping() and isMapping() and deleteTube() then cancelEvent() end
		return
	end
	if key == CONFIG.KEY then
		if not pressed or isTyping() or not isMapping() then return end
		cancelEvent()
		return onPress()
	end
	if key == CONFIG.DRIVE_KEY or key == CONFIG.BLOW_KEY or key == CONFIG.UNDO_KEY then
		local vehicle = pressed and not isTyping() and isDriving()
		if not vehicle then return end
		cancelEvent() -- so other tools with the same key do not react as well
		if key == CONFIG.UNDO_KEY then undoFromCar() else setFromCar(vehicle, key == CONFIG.BLOW_KEY and "blow" or "sf") end
		return
	end
	if key ~= "mouse1" and key ~= "mouse2" then return end

	if not pressed then
		if mouseHeld == key then
			mouseHeld = false
			updateDrag()
			finishEndDrag()
			finishResize()
			Jumps.drag = nil
			-- Dragged with the mouse button held: drop it on release. Otherwise the next click drops it
			if Jumps.grab and isCursorShowing() then
				local x, y = getCursorPixels()
				if math.abs(x - Jumps.grab.x) + math.abs(y - Jumps.grab.y) >= 5 then placeGrabbed() end
			end
			blockedUntil = getTickCount() + 400
			cancelEvent()
			-- MTA still counts exactly this release as a click. The window may only appear after that
			showAt = getTickCount() + 100
		end
		return
	end
	if key == "mouse1" and not isChoosing() and not isTyping() and isMapping() and not isOverGUI() then
		local tube, way = findSizeButton()
		-- If something is attached to the mouse, the click belongs to the editor
		if tube and exports.editor_main:getSelectedElement() and exports.editor_main:getSubmode() ~= KEYBOARD_SUBMODE then tube = nil end
		if tube then
			cancelEvent()
			mouseHeld = key
			lastClick = nil
			if way ~= 0 then return startResize(tube, way) end
			local jump = Jumps.read(tube)
			if exports.editor_main:getSelectedElement() then Jumps.releaseSelection() end
			if jump.jumpDone == 1 then return Jumps.open(tube) end
			local x, y = getCursorPixels()
			Jumps.endDrag = {jump = jump, index = 0, x = x, y = y}
			return
		end
		local marker = getDoubleClicked()
		if marker then
			cancelEvent()
			mouseHeld = key
			Jumps.releaseSelection()
			return Jumps.open(marker)
		end
	end
	-- While you are holding an object, the click belongs to the editor
	local target = key == "mouse1" and not isChoosing() and isMapping() and not isOverGUI()
		and findFreeTarget()
	if target then
		cancelEvent()
		mouseHeld = key
		local x, y = getCursorPixels()
		if foundEnd then
			local index = foundEnd
			Jumps.releaseSelection()
			Jumps.endDrag = {jump = Jumps.read(target), index = index, x = x, y = y}
		elseif isCursorShowing() and Jumps.edit and Jumps.edit.marker == target then
			Jumps.drag = {x = x, y = y}
		else
			Jumps.retarget, Jumps.grab = target, {x = x, y = y}
			msg("Target grabbed. #FFA500Left click #FFFFFFdrops it, right click cancels.")
		end
		return
	end
	if not isChoosing() or isTyping() or not isMapping() or isOverGUI() then return end
	cancelEvent()
	mouseHeld = key
	if key == "mouse1" then
		chooseTarget()
	else
		cancelChoice()
	end
end)

-- While the target is being chosen, objects cannot be clicked. The editor asks through this event
addEvent("onClientElementSelect", false)
addEventHandler("onClientElementSelect", root, function()
	if isChoosing() or mouseHeld or getTickCount() < blockedUntil then
		return cancelEvent()
	end
	-- Locked jumps cannot be selected, so they cannot be moved or deleted by accident
	if getElementType(source) == "marker" and getKind(source) and tonumber(getElementData(source, "jumpDone")) == 1 then
		lockedClick = {marker = source, time = getTickCount()}
		cancelEvent()
	else
		lockedClick = nil
	end
end, true, "high+20")

-- A double click on a start marker opens this window, not the one with the properties
addEvent("onClientElementDoubleClick", false)
addEventHandler("onClientElementDoubleClick", root, function()
	if isChoosing() or mouseHeld or getTickCount() < blockedUntil then
		cancelEvent()
	end
end, true, "high+20")

-- Drawing ---------------------------------------------------------------------------------------

local function drawRing(x, y, z, color)
	local lastX, lastY = x + 2, y
	for i = 1, 16 do
		local angle = i / 16 * math.pi * 2
		local nextX, nextY = x + math.cos(angle) * 2, y + math.sin(angle) * 2
		dxDrawLine3D(lastX, lastY, z + 0.1, nextX, nextY, z + 0.1, color, 4)
		lastX, lastY = nextX, nextY
	end
end

local function drawText(x, y, z, text)
	local sx, sy = getScreenFromWorldPosition(x, y, z)
	if not sx then return end
	dxDrawText(text, sx + 1, sy + 1, sx + 1, sy + 1, tocolor(0, 0, 0, 220), 1.2, "default-bold", "center", "bottom")
	dxDrawText(text, sx, sy, sx, sy, tocolor(255, 255, 255), 1.2, "default-bold", "center", "bottom")
end

-- hovered = the target is being pointed at, a click grabs it
local function drawFlight(flight, jump, active, hovered)
	local color = active and tocolor(255, 165, 0, 255) or tocolor(0, 160, 255, 130)
	local lastX, lastY, lastZ = flight.x, flight.y, flight.z
	for i = 1, CONFIG.SEGMENTS do
		local x, y, z = JumpFlight.at(flight, flight.time * i / CONFIG.SEGMENTS)
		dxDrawLine3D(lastX, lastY, lastZ, x, y, z, color, active and 6 or 4)
		lastX, lastY, lastZ = x, y, z
	end
	drawRing(jump.jumpX, jump.jumpY, jump.jumpZ, hovered and tocolor(255, 255, 255) or color)
	-- Handle for moving it
	dxDrawLine3D(jump.jumpX, jump.jumpY, jump.jumpZ + 0.2, jump.jumpX, jump.jumpY, jump.jumpZ + 0.8,
		hovered and tocolor(255, 255, 255) or active and color or tocolor(0, 160, 255, 255), hovered and 26 or 20)
	if active or hovered then
		drawText(jump.jumpX, jump.jumpY, jump.jumpZ + 1.5, hovered and "Target: left click to move" or flight.boost and "Direction" or "Target")
	end
	if not active then return end
	if flight.boost then
		-- Just one push in this direction, physics decides how far the car slides
		return drawText(flight.x, flight.y, flight.z + 1,
			jump.jumpSpeed <= 0 and "Boost: own speed" or string.format("Boost: %.0f km/h", flight.kmh))
	end

	-- The dot flies as fast as the car will later
	local x, y, z = JumpFlight.at(flight, (getTickCount() / 1000) % flight.time)
	dxDrawLine3D(x, y, z - 0.4, x, y, z + 0.4, tocolor(255, 255, 255), 16)
	x, y, z = JumpFlight.at(flight, flight.vz / flight.g)
	drawText(x, y, z + 1, string.format("%.0f km/h, %.1f s", flight.kmh, flight.time))
end

-- Line to the target, there an outline in car size with an arrow in driving direction
local function drawTeleport(x, y, z, jump, active, hovered)
	local color = active and tocolor(255, 165, 0, 255) or tocolor(180, 90, 255, 150)
	local tx, ty, tz = jump.jumpX, jump.jumpY, jump.jumpZ
	dxDrawLine3D(x, y, z, tx, ty, tz + 0.5, color, active and 6 or 4)
	local outline = hovered and tocolor(255, 255, 255) or color
	if jump.teleKeep == 1 then
		drawRing(tx, ty, tz, outline)
	else
		local angle = math.rad(jump.teleAngle)
		local fx, fy = -math.sin(angle), math.cos(angle)
		local function point(forward, right)
			return tx + fx * forward + fy * right, ty + fy * forward - fx * right, tz + 0.15
		end
		local function line(f1, r1, f2, r2)
			local x1, y1, z1 = point(f1, r1)
			local x2, y2, z2 = point(f2, r2)
			dxDrawLine3D(x1, y1, z1, x2, y2, z2, outline, 6)
		end
		line(-2.5, -1.1, 2.5, -1.1)
		line(-2.5, 1.1, 2.5, 1.1)
		line(-2.5, -1.1, -2.5, 1.1)
		line(2.5, -1.1, 4, 0)
		line(2.5, 1.1, 4, 0)
	end
	-- Handle for moving it
	dxDrawLine3D(tx, ty, tz + 0.2, tx, ty, tz + 0.8, hovered and tocolor(255, 255, 255) or active and color or tocolor(180, 90, 255, 255), hovered and 26 or 20)
	if active or hovered then
		drawText(tx, ty, tz + 1.5, hovered and "Target: left click to move" or "Teleport target")
	end
end

-- Backwards and Stop: only a caption while the marker is open or invisible
local function drawSimple(jump, x, y, z, text)
	local _, _, _, alpha = getMarkerColor(jump.marker)
	local active = jump == Jumps.edit
	if alpha > 0 and not active then return end
	-- Invisible markers can still be found in the editor
	if alpha == 0 then
		drawRing(x, y, z - (standsOnGround(getMarkerType(jump.marker)) and 0 or CONFIG.START_ABOVE_GROUND), tocolor(255, 255, 255, 200))
	end
	drawText(x, y, z + 1, text .. (alpha == 0 and " (invisible)" or ""))
end

-- Flight path of the next moments, as it continues after the marker without ground and steering
local function drawSf(jump, x, y, z)
	local _, _, _, alpha = getMarkerColor(jump.marker)
	local active = jump == Jumps.edit
	if isShown(jump) then
		local color = active and tocolor(255, 165, 0, 255) or tocolor(0, 200, 80, 150)
		local angle, pitch, speed = math.rad(jump.flyAngle), math.rad(jump.flyPitch), jump.flySpeed / 3.6
		local vx, vy, vz = -math.sin(angle) * math.cos(pitch) * speed, math.cos(angle) * math.cos(pitch) * speed, math.sin(pitch) * speed
		local gravity, lastX, lastY, lastZ = JumpFlight.getGravity(), x, y, z
		for i = 1, 20 do
			local time = i / 20 * 1.5
			local nextX, nextY, nextZ = x + vx * time, y + vy * time, z + vz * time - gravity * time * time / 2
			dxDrawLine3D(lastX, lastY, lastZ, nextX, nextY, nextZ, color, active and 6 or 4)
			lastX, lastY, lastZ = nextX, nextY, nextZ
		end
	end
	if alpha == 0 then
		drawRing(x, y, z - (standsOnGround(getMarkerType(jump.marker)) and 0 or CONFIG.START_ABOVE_GROUND), tocolor(255, 255, 255, 200))
	end
	if alpha == 0 or active then
		drawText(x, y, z + 1, (jump.flyOwn == 1 and "SF: own speed" or string.format("SF: %.0f km/h", jump.flySpeed)) .. (alpha == 0 and " (invisible)" or ""))
	end
end

-- Outline of the remembered car with an arrow at the front, the white arrow shows the driving direction
local function drawBlow(jump, x, y, z, hovered)
	local _, _, _, alpha = getLookColor(jump.marker)
	local active = jump == Jumps.edit
	local flat = standsOnGround(getMarkerType(jump.marker))
	if isShown(jump) then
		local color = active and tocolor(255, 165, 0, 255) or tocolor(255, 60, 60, 200)
		local ox, oy, oz = getCarOffset(jump, getMarkerType(jump.marker))
		local x, y, cz = x + ox, y + oy, z + oz
		local fx, fy, fz, ux, uy, uz = jump.blowFX, jump.blowFY, jump.blowFZ, jump.blowUX, jump.blowUY, jump.blowUZ
		local rx, ry, rz = fy * uz - fz * uy, fz * ux - fx * uz, fx * uy - fy * ux
		local function line(f1, r1, f2, r2)
			dxDrawLine3D(x + fx * f1 + rx * r1, y + fy * f1 + ry * r1, cz + fz * f1 + rz * r1,
				x + fx * f2 + rx * r2, y + fy * f2 + ry * r2, cz + fz * f2 + rz * r2, color, active and 8 or 6)
		end
		line(-2.5, -1.1, 2.5, -1.1)
		line(-2.5, 1.1, 2.5, 1.1)
		line(-2.5, -1.1, -2.5, 1.1)
		line(2.5, -1.1, 4, 0)
		line(2.5, 1.1, 4, 0)
		-- Driving direction, the tip always faces the camera so it can be seen from anywhere
		local dx, dy, dz = jump.blowDX, jump.blowDY, jump.blowDZ
		local cx, cy, cameraZ = getCameraMatrix()
		local vx, vy, vz = cx - x, cy - y, cameraZ - cz
		local sx, sy, sz = dy * vz - dz * vy, dz * vx - dx * vz, dx * vy - dy * vx
		local length = math.max(0.001, math.sqrt(sx * sx + sy * sy + sz * sz))
		sx, sy, sz = sx / length, sy / length, sz / length
		local ex, ey, ez = x + dx * 9, y + dy * 9, cz + dz * 9
		local white = tocolor(255, 255, 255, active and 255 or 160)
		dxDrawLine3D(x, y, cz, ex, ey, ez, white, 5)
		dxDrawLine3D(ex, ey, ez, ex - dx * 1.5 + sx, ey - dy * 1.5 + sy, ez - dz * 1.5 + sz, white, 5)
		dxDrawLine3D(ex, ey, ez, ex - dx * 1.5 - sx, ey - dy * 1.5 - sy, ez - dz * 1.5 - sz, white, 5)
	end
	if isShown(jump) and Jumps.isTilted(jump) and jump.jumpDone ~= 1 then
		-- Handles at both ends of the tube
		local dragged = Jumps.endDrag and Jumps.endDrag.jump.marker == jump.marker and Jumps.endDrag.index
		for index, point in ipairs(Jumps.getEnds(jump)) do
			local marked = index == (dragged or hovered)
			dxDrawLine3D(point[1], point[2], point[3] - 0.3, point[1], point[2], point[3] + 0.3,
				marked and tocolor(255, 255, 255) or tocolor(255, 165, 0), marked and 26 or 20)
			-- A dot in front, so the end can be seen even if it is inside the track
			local sx, sy = getScreenFromWorldPosition(point[1], point[2], point[3])
			if sx then dxDrawRectangle(sx - 6, sy - 6, 12, 12, marked and tocolor(255, 255, 255) or tocolor(255, 165, 0)) end
			if active or marked then
				drawText(point[1], point[2], point[3] + 1.2, "End " .. index .. (dragged == index and ": Shift = on the track" or marked and ": hold and drag" or ""))
			end
		end
	end
	-- Buttons in the middle
	local overButton, overWay = nil, nil
	if not Jumps.endDrag and not isChoosing() then overButton, overWay = findSizeButton() end
	for _, button in ipairs(getSizeButtons(jump)) do
		local size, sx, sy = CONFIG.TUBE_BUTTON, button[1], button[2]
		local over = overButton == jump.marker and overWay == button[3]
		dxDrawRectangle(sx - size / 2, sy - size / 2, size, size, over and tocolor(255, 165, 0) or tocolor(22, 26, 34, 220))
		local color = over and tocolor(22, 26, 34) or tocolor(255, 255, 255)
		if button[3] == 0 then
			-- Pencil
			dxDrawLine(sx - 3, sy + 3, sx + 5, sy - 5, color, 5)
			dxDrawLine(sx - 7, sy + 7, sx - 4, sy + 4, color, 2)
		else
			dxDrawText(button[3] < 0 and "-" or "+", sx - size / 2, sy - size / 2, sx + size / 2, sy + size / 2, color, 1.8, "default-bold", "center", "center")
		end
		if over then
			local text = button[3] == 0 and (jump.jumpDone == 1 and "Click = menu (locked)" or "Click = menu, drag = move, Del = delete")
				or string.format("%s (%.1f m)", button[3] < 0 and "Thinner" or "Thicker", getMarkerSize(jump.marker))
			dxDrawText(text, sx + 1, sy + size + 1, sx + 1, sy + size + 1, tocolor(0, 0, 0, 220), 1.2, "default-bold", "center", "top")
			dxDrawText(text, sx, sy + size, sx, sy + size, tocolor(255, 255, 255), 1.2, "default-bold", "center", "top")
		end
	end
	if alpha == 0 then
		drawRing(x, y, z - (flat and 0 or CONFIG.START_ABOVE_GROUND), tocolor(255, 255, 255, 200))
	end
	if alpha == 0 or active then
		drawText(x, y, z + 2, string.format("Blow: %s, up to %.0f°%s", Jumps.getBlowStyle(jump), jump.blowTurn, alpha == 0 and " (invisible)" or ""))
	end
end

addEventHandler("onClientRender", root, function()
	clearTestMarkers()
	updateTubes()
	if not isMapping() then
		-- Nothing should stay on screen while testing
		Jumps.start, Jumps.retarget, Jumps.grab, Jumps.drag, Jumps.endDrag, Jumps.resize, mouseHeld = nil, nil, nil, nil, nil, nil, false
		if Jumps.edit or Panel.isOpen() then Jumps.close() end
		return
	end
	local dimension = getElementDimension(localPlayer)
	if Jumps.edit and (not isElement(Jumps.edit.marker) or getElementDimension(Jumps.edit.marker) ~= dimension) then
		Jumps.close()
	end

	updateDrag()
	updateEndDrag()
	updateResize()
	if showPending and not getKeyState("mouse1") then showPanel() end
	Panel.updateList()
	-- Start marker is gone (deleted) while its target is being held
	if Jumps.retarget and (not isElement(Jumps.retarget) or getElementDimension(Jumps.retarget) ~= dimension) then
		Jumps.retarget, Jumps.grab = nil, nil
	end
	local hovered = not isChoosing() and not Jumps.drag and not Jumps.endDrag and not Jumps.resize and findFreeTarget()

	local cx, cy, cz = getCameraMatrix()
	for _, marker in ipairs(getMarkers()) do
		if isElement(marker) and getElementDimension(marker) == dimension and marker ~= Jumps.retarget then
			local jump = Jumps.read(marker)
			local x, y, z = getElementPosition(marker)
			followMarker(marker, x, y, z)
			if jump and jump.kind == "sf" then
				if getDistanceBetweenPoints3D(cx, cy, cz, x, y, z) < CONFIG.DRAW_DISTANCE then drawSf(jump, x, y, z) end
			elseif jump and jump.kind == "blow" then
				if getDistanceBetweenPoints3D(cx, cy, cz, x, y, z) < CONFIG.DRAW_DISTANCE then drawBlow(jump, x, y, z, marker == hovered and foundEnd) end
			elseif jump and jump.kind == "back" then
				if getDistanceBetweenPoints3D(cx, cy, cz, x, y, z) < CONFIG.DRAW_DISTANCE then drawSimple(jump, x, y, z, string.format("Backwards: %.0f %%", jump.backPower)) end
			elseif jump and jump.kind == "stop" then
				if getDistanceBetweenPoints3D(cx, cy, cz, x, y, z) < CONFIG.DRAW_DISTANCE then drawSimple(jump, x, y, z, jump.jumpHold > 0 and string.format("Stop: %.4g s", jump.jumpHold) or "Stop") end
			elseif jump and (isShown(jump) or jump == Jumps.edit) and (getDistanceBetweenPoints3D(cx, cy, cz, x, y, z) < CONFIG.DRAW_DISTANCE
				or getDistanceBetweenPoints3D(cx, cy, cz, jump.jumpX, jump.jumpY, jump.jumpZ) < CONFIG.DRAW_DISTANCE) then
				if isShown(jump) and jump.kind == "tele" then
					drawTeleport(x, y, z, jump, jump == Jumps.edit, marker == hovered)
				elseif isShown(jump) then
					drawFlight(Jumps.getFlight(jump), jump, jump == Jumps.edit, marker == hovered)
				end
				-- Invisible start markers can still be found in the editor
				local _, _, _, alpha = getMarkerColor(marker)
				if alpha == 0 then
					drawRing(x, y, z - CONFIG.START_ABOVE_GROUND, tocolor(255, 255, 255, 200))
					drawText(x, y, z, "Start (invisible)")
				end
			end
		end
	end

	-- Otherwise it would not be clear why the marker cannot be clicked
	if lockedClick and getTickCount() - lockedClick.time < 1500 and isElement(lockedClick.marker) and not Jumps.edit then
		local x, y, z = getElementPosition(lockedClick.marker)
		drawText(x, y, z + 1, "Locked: double click opens the menu")
	end

	-- Preview while the target is being chosen
	local start, base = Jumps.start, nil
	if Jumps.retarget and isElement(Jumps.retarget) then
		start, base = {getElementPosition(Jumps.retarget)}, Jumps.read(Jumps.retarget)
	end
	if start then
		local x, y, z = aim()
		dxDrawLine3D(start[1], start[2], start[3] - 1, start[1], start[2], start[3] + 1, tocolor(0, 255, 0), 10)
		local far = getDistanceBetweenPoints3D(start[1], start[2], start[3], x, y, z) >= 2
		if far and (base and base.kind or start.kind) == "tele" then
			drawTeleport(start[1], start[2], start[3], {jumpX = x, jumpY = y, jumpZ = z,
				teleAngle = base and base.teleAngle or Jumps.getCameraAngle(), teleKeep = base and base.teleKeep or 0}, true)
		elseif far then
			local jump = {jumpX = x, jumpY = y, jumpZ = z,
				jumpHeight = base and base.jumpHeight or defaultHeight(start[1], start[2], x, y),
				jumpSpeed = base and base.jumpSpeed or 0,
				jumpCurve = base and base.jumpCurve or 0}
			drawFlight(solve(start[1], start[2], start[3], jump), jump, true)
		end
	end
end)

addEventHandler("onClientResourceStart", resourceRoot, function()
	local key = string.upper(CONFIG.KEY)
	msg("Ready. #FFA500Ctrl+" .. key .. " #FFFFFFopens the window, #FFA500" .. key .. " #FFFFFFplaces a marker for the open tab. While driving, #FFA500Num 1 #FFFFFFplaces an SF point, #FFA500Num 2 #FFFFFFa Blow marker.")
end)
