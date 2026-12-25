-- TUBE RUNTIME (v1)
-- Tube from end to end, for example across the whole track. For Backwards and SF.
-- MTA has no such markers. They are drawn here and trigger exactly where you see them.
-- Is part of the backwards.lua and the sf.lua of the map. If both exist, it does not matter which one loads last.
-- Marker data: tubeTilt = 0: off, tubeEnds = 1: the ends are set, tubeAX/AY/AZ and tubeBX/BY/BZ = offset of the ends from the marker,
-- tubeUX/UY/UZ = away from the track

MarkerTube = {}

local CAR_LENGTH = 2      -- m, how far the car reaches from its center to the front and back
local CAR_MARGIN = 0.9    -- m, how far to the sides, up and down
local SEGMENTS = 28
local DRAW_DISTANCE = 400 -- m, it is not drawn further away

-- Ends of the tube at this marker, nil = normal marker
function MarkerTube.read(marker)
	local function get(field) return tonumber(getElementData(marker, field)) or 0 end
	if get("tubeEnds") ~= 1 or get("tubeTilt") == 0 or getMarkerType(marker) ~= "cylinder" then return nil end
	return {get("tubeAX"), get("tubeAY"), get("tubeAZ"), get("tubeBX"), get("tubeBY"), get("tubeBZ")}
end

-- One end, direction to the other end (length 1) and length
local function getAxis(marker, ends)
	local x, y, z = getElementPosition(marker)
	local ax, ay, az = ends[4] - ends[1], ends[5] - ends[2], ends[6] - ends[3]
	local length = math.max(0.001, math.sqrt(ax * ax + ay * ay + az * az))
	return x + ends[1], y + ends[2], z + ends[3], ax / length, ay / length, az / length, length
end

-- Does the car touch the tube? The whole car counts from back to front, not only its center
function MarkerTube.isTouching(x, y, z, front, marker, ends)
	local fx, fy, fz, ax, ay, az, length = getAxis(marker, ends)
	local radius = getMarkerSize(marker) + CAR_MARGIN
	for i = -2, 2 do
		local step = i / 2 * CAR_LENGTH
		local ox, oy, oz = x + front[1] * step - fx, y + front[2] * step - fy, z + front[3] * step - fz
		local along = ox * ax + oy * ay + oz * az
		if along >= -CAR_MARGIN and along <= length + CAR_MARGIN and ox * ox + oy * oy + oz * oz - along * along <= radius * radius then return true end
	end
	return false
end

local function draw(marker, ends, r, g, b, alpha)
	if alpha == 0 then return end
	local x, y, z, ax, ay, az, length = getAxis(marker, ends)
	local cx, cy, cz = getCameraMatrix()
	if getDistanceBetweenPoints3D(x, y, z, cx, cy, cz) > DRAW_DISTANCE + length then return end
	-- Two directions across the tube
	local size = getMarkerSize(marker)
	local sx, sy, sz
	if math.abs(az) < 0.9 then sx, sy, sz = ay, -ax, 0 else sx, sy, sz = 0, az, -ay end
	local scale = size / math.sqrt(sx * sx + sy * sy + sz * sz)
	sx, sy, sz = sx * scale, sy * scale, sz * scale
	local ox, oy, oz = ay * sz - az * sy, az * sx - ax * sz, ax * sy - ay * sx
	local color, points = tocolor(r, g, b, alpha * 0.4), {}
	for i = 0, SEGMENTS do
		local angle = i / SEGMENTS * math.pi * 2
		local c, s = math.cos(angle), math.sin(angle)
		local px, py, pz = x + sx * c + ox * s, y + sy * c + oy * s, z + sz * c + oz * s
		points[#points + 1] = {px, py, pz, color}
		points[#points + 1] = {px + ax * length, py + ay * length, pz + az * length, color}
	end
	dxDrawPrimitive3D("trianglestrip", false, unpack(points))
end

-- owner = Backwards or SlowbugFix, with getMarkers(), getTube(marker) and getColor(marker). hit(marker, ends) = the car is just entering
function MarkerTube.start(owner, hit)
	local inside = {}         -- markers whose tube the car is touching
	local lastX, lastY, lastZ -- where the car was in the last frame

	addEventHandler("onClientPreRender", root, function()
		local vehicle = getPedOccupiedVehicle(localPlayer)
		if not vehicle then
			inside, lastX = {}, nil
			return
		end
		local x, y, z = getElementPosition(vehicle)
		local fromX, fromY, fromZ = lastX, lastY, lastZ
		lastX, lastY, lastZ = x, y, z
		local distance = fromX and getDistanceBetweenPoints3D(x, y, z, fromX, fromY, fromZ) or 0
		local dimension, front = getElementDimension(localPlayer), nil
		for _, marker in ipairs(owner.getMarkers()) do
			local ends = getElementDimension(marker) == dimension and owner.getTube(marker)
			if ends then
				front = front or getElementMatrix(vehicle)[2]
				local now = MarkerTube.isTouching(x, y, z, front, marker, ends)
				local touched = now
				-- Very fast cars: also check the way since the last frame. Bigger jumps are warps
				if not now and not inside[marker] and distance > 0.5 and distance < 30 then
					local steps = math.min(40, math.ceil(distance / math.max(0.25, getMarkerSize(marker) / 2)))
					for i = 1, steps - 1 do
						local t = i / steps
						touched = touched or MarkerTube.isTouching(fromX + (x - fromX) * t, fromY + (y - fromY) * t, fromZ + (z - fromZ) * t, front, marker, ends)
					end
				end
				local entered = touched and not inside[marker]
				inside[marker] = now or nil
				if entered then hit(marker, ends) end
			else
				inside[marker] = nil
			end
		end
	end)

	addEventHandler("onClientRender", root, function()
		local dimension = getElementDimension(localPlayer)
		for _, marker in ipairs(owner.getMarkers()) do
			local ends = getElementDimension(marker) == dimension and owner.getTube(marker)
			if ends then draw(marker, ends, owner.getColor(marker)) end
		end
	end)
end

-- Only in the map: The .map contains an upright marker for each tube, it is hidden. own = markers from the script
function MarkerTube.hideUpright(owner, own)
	local function hide()
		for _, marker in ipairs(owner.getMarkers()) do
			if owner.getTube(marker) then
				local x, y, z = getElementPosition(marker)
				for _, other in ipairs(getElementsByType("marker", root, true)) do
					if not own[other] and getMarkerType(other) == "cylinder" and getDistanceBetweenPoints3D(x, y, z, getElementPosition(other)) < 0.2 then
						local r, g, b, alpha = getMarkerColor(other)
						if alpha > 0 then setMarkerColor(other, r, g, b, 0) end
					end
				end
			end
		end
	end
	local needed = false
	for _, marker in ipairs(owner.getMarkers()) do needed = needed or owner.getTube(marker) ~= nil end
	if not needed then return end
	hide()
	setTimer(hide, 500, 0)
end
