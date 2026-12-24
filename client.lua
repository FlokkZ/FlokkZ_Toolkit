-- Place and edit markers (Jump, Backwards, Teleport, SF), show flight paths and targets

CONFIG = {
	KEY = "j",                  -- place a marker or open an existing one. The target (Jump, Teleport) is set with the left mouse button
	MARKER_SIZE = 3,
	MARKER_COLOR = "#0064DCFF",
	BACK_COLOR = "#FF5A00FF",
	TELE_COLOR = "#A03CFFFF",
	DRIVE_KEY = "num_1",        -- while driving: place an SF point with the current flight path
	UNDO_KEY = "num_3",         -- while driving: delete the last SF point placed this way
	SF_COLOR = "#00C850FF",
	SF_SIZE = 5,
	SF_MIN_SPEED = 10,          -- km/h, a point makes no sense below this
	START_ABOVE_GROUND = 1,     -- m, roughly the middle of a car
	PICK_RADIUS = 45,           -- pixels, how close you have to aim at a start marker
	GRAB_RADIUS = 28,           -- pixels, how close you have to point at a target to grab it
	GRAB_DISTANCE = 250,        -- m, targets further away cannot be grabbed
	MESH_RANGE = 300,         -- m, objects within this range are hit on their visible model
	DRAW_DISTANCE = 600,
	SEGMENTS = 40,
	DOUBLE_CLICK = 500,         -- ms
}

MARKER_TYPES = {"arrow", "checkpoint", "corona", "cylinder", "ring"}

-- One function = one main tab in the window. check: field that identifies the marker, target: it also has a target
KINDS = {
	jump = {name = "Jump", check = "jumpX", target = true,
		fields = {"jumpX", "jumpY", "jumpZ", "jumpHeight", "jumpSpeed", "jumpCurve", "jumpKeep", "jumpAfter", "jumpDone", "jumpLine"},
		saved = {"jumpX", "jumpY", "jumpZ", "jumpHeight", "jumpSpeed", "jumpCurve", "jumpKeep", "size", "r", "g", "b", "alpha", "visible", "jumpLine", "type", "jumpAfter"},
		savedMinimum = 13},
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
}

-- "jump" stands for any marker of this tool in this file, jump.kind tells which function it has
Jumps = {
	kind = "jump",  -- open main tab, the key places markers of this kind
	start = nil,    -- start point has been set, the target is still missing
	edit = nil,     -- marker opened in the window: {marker, kind, plus the fields from KINDS}
	retarget = nil, -- a new target is being chosen for this jump
	grab = nil,     -- the new target was grabbed directly in the map, without the window: {x, y} = cursor position at that moment
	drag = nil,     -- the target of the open jump is being dragged with the mouse: {x, y, moved}
}

-- jumpDone = 1: locked (every function), the marker can only be viewed. jumpLine = 1: the flight path is visible
local lockedClick           -- last clicked locked start marker: {marker, time}
local lastClick             -- for the double click on a start marker: {time, x, y, marker}
local pending       -- marker requested from the editor
local commitTimer
local markers, markersUpdated = {}, 0
local focusedEdit
local mouseHeld = false     -- the click that set the target has not been released yet
local showPending = false   -- the window opens shortly after the mouse button is released
local showAt = 0            -- not before this time
local blockedUntil = 0      -- until then the editor must not select anything
local driven = {}           -- SF points placed while driving: {x, y, z, marker = in the map, test = stand-in during the map test}
local testMarkers = {}      -- these stand-in markers, so a new point can be tried right away
local sfReadyAt = 0         -- the point that was just placed must not trigger immediately
local sfDefaults = {flyOwn = 0, flyPower = 100, flyTurn = 0, turnPower = 0} -- new SF points use the settings that were changed last

function msg(text)
	outputChatBox("#FFA500[Toolkit] #FFFFFF" .. text, 255, 255, 255, true)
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
	return getTickCount() >= sfReadyAt and (testMarkers[marker] or isInEditorDimension()) or false
end

local function round(value)
	return math.floor(value * 10000 + 0.5) / 10000
end

-- Data -----------------------------------------------------------------------------------------

-- "jump", "back", "tele", "sf" or nil for markers that are not ours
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

-- Send everything to the server, which stores it in the map
local function send(jump)
	local values = {kind = jump.kind}
	for _, field in ipairs(KINDS[jump.kind].fields) do
		values[dataName(jump.kind, field)] = round(jump[field])
	end
	if jump.lookChanged then
		jump.lookChanged = nil
		values.type = jump.type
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
	if getMarkerType(jump.marker) ~= jump.type then setMarkerType(jump.marker, jump.type) end
	setMarkerSize(jump.marker, jump.size)
	setMarkerColor(jump.marker, jump.r, jump.g, jump.b, jump.visible and jump.alpha or 0)
	Jumps.changed()
end

local function standsOnGround(kind)
	return kind == "cylinder" or kind == "checkpoint"
end

Jumps.isFlat = standsOnGround -- these two trigger at any height, even on a track above

-- Cylinders and checkpoints start at the bottom, the other types have their position in the middle
function Jumps.setType(kind)
	local jump = Jumps.edit
	if not jump or Jumps.isLocked() or jump.type == kind then return end
	if standsOnGround(kind) ~= standsOnGround(jump.type) then
		local x, y, z = getElementPosition(jump.marker)
		z = z + (standsOnGround(kind) and -CONFIG.START_ABOVE_GROUND or CONFIG.START_ABOVE_GROUND)
		setElementPosition(jump.marker, x, y, z)
		jump.newPosition = {x, y, z}
	end
	jump.type = kind
	Jumps.lookChanged()
end

local function flush()
	if commitTimer then
		killTimer(commitTimer)
		commit()
	end
end

-- Read type, size, color and visibility from the marker
local function readLook(jump)
	local r, g, b, alpha = getMarkerColor(jump.marker)
	jump.type = getMarkerType(jump.marker)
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
	setElementPosition(jump.marker, values[1], values[2], values[3])
	jump.newPosition = {values[1], values[2], values[3]}
	Jumps.lookChanged()
	if jump.kind ~= "back" then Jumps.setLine(jump, line) end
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

-- Camera direction as the rotation of a car: 0 = north, 90 = west
function Jumps.getCameraAngle()
	local cx, cy, _, lx, ly = getCameraMatrix()
	return math.floor(math.deg(math.atan2(cx - lx, ly - cy)) + 0.5) % 360
end

-- Setting of an SF point changed: the next points get it as well
function Jumps.setSfDefault(field, value)
	if sfDefaults[field] then sfDefaults[field] = value end
end

-- turn = angular velocity, rotation = orientation of the car. Returns the data of the point
local function createSf(x, y, z, angle, pitch, speed, turn, rotation)
	local data = {flyAngle = angle, flyPitch = pitch, flySpeed = speed,
		turnX = turn[1], turnY = turn[2], turnZ = turn[3], rotX = rotation[1], rotY = rotation[2], rotZ = rotation[3]}
	for field, value in pairs(sfDefaults) do
		data[field] = value
	end
	local parameters = {
		position = {round(x), round(y), round(z)},
		type = "corona",
		size = CONFIG.SF_SIZE,
		color = CONFIG.SF_COLOR,
		jumpDone = 0,
	}
	for field, value in pairs(data) do
		parameters[field] = round(value)
	end
	exports.editor_main:doCreateElement("marker", "editor_main", parameters, false)
	return data
end

local function isDriving()
	local vehicle = getPedOccupiedVehicle(localPlayer)
	local editor = getResourceFromName("editor_main")
	return vehicle and getVehicleController(vehicle) == localPlayer and editor and getResourceState(editor) == "running" and vehicle or false
end

-- Num 1 while driving: point with the flight path the car has right now
local function setFromCar(vehicle)
	local vx, vy, vz = getElementVelocity(vehicle)
	local length = math.sqrt(vx * vx + vy * vy + vz * vz)
	local speed = length * 180
	if speed < CONFIG.SF_MIN_SPEED then return msg("You have to be moving: the point remembers your flight path.") end
	local dx, dy, dz = vx / length, vy / length, vz / length
	local angle, pitch = math.deg(math.atan2(-dx, dy)) % 360, math.deg(math.asin(math.max(-1, math.min(1, dz))))
	-- A marker already triggers at its edge. So it is placed one size further ahead, then its edge is exactly here
	local x, y, z = getElementPosition(vehicle)
	x, y, z = x + dx * CONFIG.SF_SIZE, y + dy * CONFIG.SF_SIZE, z + dz * CONFIG.SF_SIZE
	sfReadyAt = getTickCount() + 700
	local entry = {x = x, y = y, z = z}
	driven[#driven + 1] = entry
	local data = createSf(x, y, z, angle, pitch, speed, {getElementAngularVelocity(vehicle)}, {getElementRotation(vehicle)})
	if not isInEditorDimension() then
		local marker = createMarker(x, y, z, "corona", CONFIG.SF_SIZE, getColorFromString(CONFIG.SF_COLOR))
		setElementDimension(marker, getElementDimension(localPlayer))
		setElementInterior(marker, getElementInterior(localPlayer))
		for field, value in pairs(data) do
			setElementData(marker, field, value, false)
		end
		testMarkers[marker] = true
		entry.test = marker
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
		if not entry.marker then return msg("The point is still being created, press again in a moment.") end
		-- Skip points that were already deleted in the editor
		if isElement(entry.marker) and getElementDimension(entry.marker) == dimension then
			if tonumber(getElementData(entry.marker, "jumpDone")) == 1 then return msg("The last point is locked.") end
			driven[#driven] = nil
			removeTestMarker(entry.test)
			triggerServerEvent("doDestroyElement", entry.marker, true)
			return msg("Last SF point deleted.")
		end
		driven[#driven] = nil
		removeTestMarker(entry.test)
	end
	msg("No points placed while driving are left.")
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

-- All markers of this function for the list, sorted by number
function Jumps.list(kind)
	kind = kind or Jumps.kind
	local list, title = {}, KINDS[kind].name
	for i, marker in ipairs(getMarkers()) do
		local jump = isElement(marker) and Jumps.read(marker)
		if jump and jump.kind == kind then
			local id = getElementID(marker) or ""
			local number = tonumber(string.match(id, "%((%d+)%)$"))
			local _, _, _, alpha = getMarkerColor(marker)
			list[#list + 1] = {jump = jump, order = number or 100000 + i,
				name = (number and title .. " " .. number or id ~= "" and id or title) .. (alpha == 0 and " (invisible)" or "")}
		end
	end
	table.sort(list, function(a, b) return a.order < b.order end)
	return list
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

function Jumps.openList()
	if not isMapping() then return end
	if isChoosing() then cancelChoice() end
	Panel.showList()
end

addCommandHandler("jumps", Jumps.openList)
addCommandHandler("toolkit", Jumps.openList)

local function onPress()
	if getKeyState("lctrl") or getKeyState("rctrl") then return Jumps.openList() end
	if isChoosing() then return cancelChoice() end

	local marker = pick()
	if marker then return Jumps.open(marker) end
	if Jumps.edit then Jumps.close() end
	local x, y, z, ground = aim()
	Jumps.releaseSelection()
	z = z + (ground and CONFIG.START_ABOVE_GROUND or 0)
	if Jumps.kind == "back" then
		msg("Backwards marker placed. The tab at the top of the window (Ctrl+J) decides what #FFA500J #FFFFFFplaces.")
		return createBackwards(x, y, z)
	elseif Jumps.kind == "sf" then
		msg("SF point placed in view direction. While driving, #FFA500Num 1 #FFFFFFplaces one with your real flight path.")
		pending = {x, y, z}
		local angle = Jumps.getCameraAngle()
		return createSf(x, y, z, angle, 0, 200, {0, 0, 0}, {0, 0, angle})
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

-- Start marker of the jump whose target is being pointed at (cursor or crosshair)
local function findTarget()
	local px, py = getCursorPixels()
	local cx, cy, cz = getCameraMatrix()
	local best, bestDistance = nil, CONFIG.GRAB_RADIUS
	local function check(marker, x, y, z)
		if getDistanceBetweenPoints3D(cx, cy, cz, x, y, z) > CONFIG.GRAB_DISTANCE then return end
		local sx, sy = getScreenFromWorldPosition(x, y, z)
		local distance = sx and math.sqrt((sx - px) ^ 2 + (sy - py) ^ 2)
		if distance and distance < bestDistance then
			best, bestDistance = marker, distance
		end
	end
	for _, marker in ipairs(getMarkers()) do
		local jump = isElement(marker) and Jumps.read(marker)
		if jump then
			if KINDS[jump.kind].target and jump.jumpDone ~= 1 and isShown(jump) then check(marker, jump.jumpX, jump.jumpY, jump.jumpZ + 0.5) end
			-- If a start marker is closer, the editor should select that one
			check(false, getElementPosition(marker))
		end
	end
	return best or nil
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

addEventHandler("onClientKey", root, function(key, pressed)
	if key == CONFIG.KEY then
		if not pressed or isTyping() or not isMapping() then return end
		cancelEvent()
		return onPress()
	end
	if key == CONFIG.DRIVE_KEY or key == CONFIG.UNDO_KEY then
		local vehicle = pressed and not isTyping() and isDriving()
		if not vehicle then return end
		cancelEvent() -- so other tools with the same key do not react as well
		if key == CONFIG.DRIVE_KEY then setFromCar(vehicle) else undoFromCar() end
		return
	end
	if key ~= "mouse1" and key ~= "mouse2" then return end

	if not pressed then
		if mouseHeld == key then
			mouseHeld = false
			updateDrag()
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
		and not exports.editor_main:getSelectedElement() and findTarget()
	if target then
		cancelEvent()
		mouseHeld = key
		local x, y = getCursorPixels()
		if isCursorShowing() and Jumps.edit and Jumps.edit.marker == target then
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

local function drawBackwards(jump, x, y, z)
	local _, _, _, alpha = getMarkerColor(jump.marker)
	local active = jump == Jumps.edit
	if alpha > 0 and not active then return end
	-- Invisible markers can still be found in the editor
	if alpha == 0 then
		drawRing(x, y, z - (standsOnGround(getMarkerType(jump.marker)) and 0 or CONFIG.START_ABOVE_GROUND), tocolor(255, 255, 255, 200))
	end
	drawText(x, y, z + 1, string.format("Backwards: %.0f %%%s", jump.backPower, alpha == 0 and " (invisible)" or ""))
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

addEventHandler("onClientRender", root, function()
	clearTestMarkers()
	if not isMapping() then
		-- Nothing should stay on screen while testing
		Jumps.start, Jumps.retarget, Jumps.grab, Jumps.drag, mouseHeld = nil, nil, nil, nil, false
		if Jumps.edit or Panel.isOpen() then Jumps.close() end
		return
	end
	local dimension = getElementDimension(localPlayer)
	if Jumps.edit and (not isElement(Jumps.edit.marker) or getElementDimension(Jumps.edit.marker) ~= dimension) then
		Jumps.close()
	end

	updateDrag()
	if showPending and not getKeyState("mouse1") then showPanel() end
	Panel.updateList()
	-- Start marker is gone (deleted) while its target is being held
	if Jumps.retarget and (not isElement(Jumps.retarget) or getElementDimension(Jumps.retarget) ~= dimension) then
		Jumps.retarget, Jumps.grab = nil, nil
	end
	local hovered = not isChoosing() and not Jumps.drag and not exports.editor_main:getSelectedElement() and findTarget()

	local cx, cy, cz = getCameraMatrix()
	for _, marker in ipairs(getMarkers()) do
		if isElement(marker) and getElementDimension(marker) == dimension and marker ~= Jumps.retarget then
			local jump = Jumps.read(marker)
			local x, y, z = getElementPosition(marker)
			if jump and jump.kind == "sf" then
				if getDistanceBetweenPoints3D(cx, cy, cz, x, y, z) < CONFIG.DRAW_DISTANCE then drawSf(jump, x, y, z) end
			elseif jump and jump.kind == "back" then
				if getDistanceBetweenPoints3D(cx, cy, cz, x, y, z) < CONFIG.DRAW_DISTANCE then drawBackwards(jump, x, y, z) end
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
	msg("Ready. #FFA500Ctrl+" .. key .. " #FFFFFFopens the window, #FFA500" .. key .. " #FFFFFFplaces a marker for the open tab. While driving, #FFA500Num 1 #FFFFFFplaces an SF point.")
end)
