-- BLOW RUNTIME (v4)
-- Blows up cars that drive through the marker very differently than when it was placed, for example forwards instead of backwards.
-- The editor writes this code into the blow.lua of the map when saving.
-- Marker data: blowFX/FY/FZ = where the front of the car pointed, blowUX/UY/UZ = where the roof pointed,
-- blowDX/DY/DZ = where it was driving, blowTurn = allowed difference in degrees,
-- blowDir = 1: check the driving direction as well, blowPos = 1: check the distance to the line as well, blowDist = allowed distance in m
-- blowTilt = 1: a cylinder is tilted like the remembered car, 2 = the same, but as high as a checkpoint, 0 = upright.
-- blowEnds = 1: the tube goes from end A to end B, for example across the whole track. blowAX/AY/AZ and blowBX/BY/BZ =
-- offset of the ends from the marker. Then the distance to the line does not count, because any lane is fine.
-- MTA has no tilted tubes. They are drawn here and trigger exactly where they can be seen

BlowCheck = {}

local MIN_SPEED = 5 / 180 -- a car that barely moves has no driving direction
local CAR_LENGTH = 2      -- m, how far the car reaches from its middle to the front and back
local CAR_MARGIN = 0.9    -- m, how far to the sides, up and down
local TUBE_BELOW = 2      -- m, how far a tilted tube reaches down
local TUBE_SEGMENTS = 28
local TUBE_DISTANCE = 400 -- m, not drawn further away than this

-- Settings of this marker, nil = normal marker. The blow.lua of a map uses its own list instead
function BlowCheck.getSettings(marker)
	local function get(field, default) return tonumber(getElementData(marker, field)) or default end
	local turn = get("blowTurn")
	if not turn then return nil end
	return {turn = turn, checkDirection = get("blowDir", 1) == 1, checkPosition = get("blowPos", 1) == 1, distance = get("blowDist", 5),
		tilt = getMarkerType(marker) == "cylinder" and get("blowTilt", 1) or 0,
		ends = get("blowEnds", 0) == 1 and {get("blowAX", 0), get("blowAY", 0), get("blowAZ", 0), get("blowBX", 0), get("blowBY", 0), get("blowBZ", 0)} or nil,
		front = {get("blowFX", 0), get("blowFY", 1), get("blowFZ", 0)},
		roof = {get("blowUX", 0), get("blowUY", 0), get("blowUZ", 1)},
		direction = {get("blowDX", 0), get("blowDY", 1), get("blowDZ", 0)}}
end

local function dot(a, b)
	return a[1] * b[1] + a[2] * b[2] + a[3] * b[3]
end

local function cross(a, b)
	return {a[2] * b[3] - a[3] * b[2], a[3] * b[1] - a[1] * b[3], a[1] * b[2] - a[2] * b[1]}
end

local function toDegrees(cosine)
	return math.deg(math.acos(math.max(-1, math.min(1, cosine))))
end

-- Difference to the remembered car: rotation in degrees, driving direction in degrees, distance to the line in m
function BlowCheck.compare(vehicle, marker, settings)
	local matrix = getElementMatrix(vehicle)
	local front, top = matrix[2], matrix[3]
	-- How far the car would have to be turned to match the remembered one (yaw, pitch and roll together)
	local turned = toDegrees((dot(front, settings.front) + dot(top, settings.roof)
		+ dot(cross(front, top), cross(settings.front, settings.roof)) - 1) / 2)

	local direction = settings.direction
	local vx, vy, vz = getElementVelocity(vehicle)
	local speed = math.sqrt(vx * vx + vy * vy + vz * vz)
	local moved = speed < MIN_SPEED and 0 or toDegrees(dot({vx / speed, vy / speed, vz / speed}, direction))

	-- The line goes through the middle of the marker in the remembered direction
	local x, y, z = getElementPosition(vehicle)
	local mx, my, mz = getElementPosition(marker)
	local ox, oy, oz = x - mx, y - my, z - mz
	local dx, dy, dz = direction[1], direction[2], direction[3]
	local kind, roof = getMarkerType(marker), settings.roof
	if settings.tilt > 0 and settings.ends then return turned, moved, 0 end
	if settings.tilt > 0 then
		-- How high the car is inside the tilted tube does not count
		local height, slope = ox * roof[1] + oy * roof[2] + oz * roof[3], dot(direction, roof)
		ox, oy, oz = ox - roof[1] * height, oy - roof[2] * height, oz - roof[3] * height
		dx, dy, dz = dx - roof[1] * slope, dy - roof[2] * slope, dz - roof[3] * slope
	elseif kind == "cylinder" or kind == "checkpoint" then
		oz, dz = 0, 0 -- these work at any height
	end
	local length = dx * dx + dy * dy + dz * dz
	local along = length > 0.0001 and (ox * dx + oy * dy + oz * dz) / length or 0
	ox, oy, oz = ox - dx * along, oy - dy * along, oz - dz * along
	return turned, moved, math.sqrt(ox * ox + oy * oy + oz * oz)
end

-- Reason for the explosion ("turn", "direction", "position") or nil if everything roughly fits
function BlowCheck.getReason(settings, turned, moved, distance)
	if turned > settings.turn then return "turn" end
	if settings.checkDirection and moved > settings.turn then return "direction" end
	if settings.checkPosition and distance > settings.distance then return "position" end
end

-- quiet = only report if it explodes
local function hit(marker, settings, quiet)
	if BlowCheck.isActive and not BlowCheck.isActive(marker) then return end
	local vehicle = getPedOccupiedVehicle(localPlayer)
	if not vehicle or getVehicleController(vehicle) ~= localPlayer or isElementFrozen(vehicle) or isVehicleBlown(vehicle) then return end

	local turned, moved, distance = BlowCheck.compare(vehicle, marker, settings)
	local reason = BlowCheck.getReason(settings, turned, moved, distance)
	if BlowCheck.report and (reason or not quiet) then BlowCheck.report(reason, turned, moved, distance, settings) end
	if reason then blowVehicle(vehicle) end
	return reason
end

addEventHandler("onClientMarkerHit", root, function(player, matchingDimension)
	if player ~= localPlayer or not matchingDimension then return end
	local settings = BlowCheck.getSettings(source)
	if settings and settings.tilt == 0 then hit(source, settings) end
end)

-- Tilted tubes ---------------------------------------------------------------------------------

-- All Blow markers that exist right now. The map and the toolkit have their own lists for this
function BlowCheck.getMarkers()
	return {}
end

function BlowCheck.getColor(marker, settings)
	return unpack(settings.color)
end

function BlowCheck.getHeight(size, tilt)
	return tilt == 2 and math.max(30, size * 8) or math.max(10, size * 3)
end

-- One end of the tube, direction to the other end (length 1) and length
function BlowCheck.getTube(marker, settings)
	local x, y, z = getElementPosition(marker)
	local ends, roof = settings.ends, settings.roof
	if not ends then
		return {x - roof[1] * TUBE_BELOW, y - roof[2] * TUBE_BELOW, z - roof[3] * TUBE_BELOW}, roof,
			BlowCheck.getHeight(getMarkerSize(marker), settings.tilt) + TUBE_BELOW
	end
	local axis = {ends[4] - ends[1], ends[5] - ends[2], ends[6] - ends[3]}
	local length = math.max(0.001, math.sqrt(dot(axis, axis)))
	return {x + ends[1], y + ends[2], z + ends[3]}, {axis[1] / length, axis[2] / length, axis[3] / length}, length
end

-- margin = how many m beside it still count
function BlowCheck.isInTube(px, py, pz, marker, settings, margin)
	margin = margin or 0
	local from, axis, length = BlowCheck.getTube(marker, settings)
	local offset, size = {px - from[1], py - from[2], pz - from[3]}, getMarkerSize(marker)
	local along = dot(offset, axis)
	return along >= -margin and along <= length + margin and dot(offset, offset) - along * along <= (size + margin) ^ 2
end

-- Does the car touch the tube? The whole car counts from back to front, not just its middle
function BlowCheck.isTouching(x, y, z, front, marker, settings)
	for i = -2, 2 do
		local step = i / 2 * CAR_LENGTH
		if BlowCheck.isInTube(x + front[1] * step, y + front[2] * step, z + front[3] * step, marker, settings, CAR_MARGIN) then return true end
	end
	return false
end

local function drawTube(marker, settings)
	local r, g, b, alpha = BlowCheck.getColor(marker, settings)
	if alpha == 0 then return end
	local from, axis, height = BlowCheck.getTube(marker, settings)
	local x, y, z = from[1], from[2], from[3]
	local cx, cy, cz = getCameraMatrix()
	if getDistanceBetweenPoints3D(x, y, z, cx, cy, cz) > TUBE_DISTANCE + height then return end

	local size = getMarkerSize(marker)
	-- Two directions across the tube
	local side = cross(axis, math.abs(axis[3]) < 0.9 and {0, 0, 1} or {1, 0, 0})
	local length = math.sqrt(dot(side, side))
	side = {side[1] / length * size, side[2] / length * size, side[3] / length * size}
	local other = cross(axis, side)
	local bottom, top = tocolor(r, g, b, alpha * (settings.ends and 0.4 or 0.55)), tocolor(r, g, b, settings.ends and alpha * 0.4 or 0)
	local points = {}
	for i = 0, TUBE_SEGMENTS do
		local angle = i / TUBE_SEGMENTS * math.pi * 2
		local c, s = math.cos(angle), math.sin(angle)
		local px, py, pz = x + side[1] * c + other[1] * s, y + side[2] * c + other[2] * s, z + side[3] * c + other[3] * s
		points[#points + 1] = {px, py, pz, bottom}
		points[#points + 1] = {px + axis[1] * height, py + axis[2] * height, pz + axis[3] * height, top}
	end
	dxDrawPrimitive3D("trianglestrip", false, unpack(points))
end

local inside = {}         -- markers whose tube the car is touching. "done" = already exploded there
local lastX, lastY, lastZ -- where the car was in the last frame

addEventHandler("onClientPreRender", root, function()
	local vehicle = getPedOccupiedVehicle(localPlayer)
	if not vehicle then
		inside, lastX = {}, nil
		return
	end
	local x, y, z = getElementPosition(vehicle)
	local distance = lastX and getDistanceBetweenPoints3D(x, y, z, lastX, lastY, lastZ) or 0
	local dimension, front = getElementDimension(localPlayer), getElementMatrix(vehicle)[2]
	for _, marker in ipairs(BlowCheck.getMarkers()) do
		local settings = getElementDimension(marker) == dimension and BlowCheck.getSettings(marker)
		if settings and settings.tilt > 0 then
			local now = BlowCheck.isTouching(x, y, z, front, marker, settings)
			local touched = now
			-- Very fast cars: check the way since the last frame as well. Bigger jumps are warps
			if not now and not inside[marker] and distance > 0.5 and distance < 30 then
				local steps = math.min(40, math.ceil(distance / math.max(0.25, getMarkerSize(marker) / 2)))
				for i = 1, steps - 1 do
					local t = i / steps
					touched = touched or BlowCheck.isTouching(lastX + (x - lastX) * t, lastY + (y - lastY) * t, lastZ + (z - lastZ) * t, front, marker, settings)
				end
			end
			-- Checked for as long as the car touches the tube: landing or spinning inside it counts, too
			local state = inside[marker]
			if touched and state ~= "done" and hit(marker, settings, state ~= nil) then state = "done" end
			inside[marker] = now and (state or true) or nil
		else
			inside[marker] = nil
		end
	end
	lastX, lastY, lastZ = x, y, z
end)

addEventHandler("onClientRender", root, function()
	local dimension = getElementDimension(localPlayer)
	for _, marker in ipairs(BlowCheck.getMarkers()) do
		local settings = getElementDimension(marker) == dimension and BlowCheck.getSettings(marker)
		if settings and settings.tilt > 0 then drawTube(marker, settings) end
	end
end)
