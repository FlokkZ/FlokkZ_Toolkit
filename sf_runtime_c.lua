-- SF RUNTIME (v3)
-- Brings cars at the marker back to the recorded flight path and, if wanted, to the recorded rotation.
-- The editor writes this code into the sf.lua of the map when saving.
-- Marker data: flyAngle/flyPitch/flySpeed = recorded flight path (degrees, degrees, km/h), flyOwn = 1: the car keeps its own speed,
-- flyPower = how many % of the deviation are corrected (100 = instantly on the exact path),
-- flyTurn = 1: also set the rotation, turnPower = 0 to 97: recorded angular velocity, stronger to the right, from 98: instantly in the exact orientation,
-- turnX/Y/Z = recorded angular velocity, rotX/Y/Z = recorded orientation of the car

SlowbugFix = {}

local MAX_SPEED = 1500 -- km/h, physics goes crazy above that
local HOLD_FRAMES = 3  -- number of frames in which the velocity is corrected again if a slowbug brakes the car right at the marker
local GLIDE_TIME = 500 -- ms, below 100 % the car slides sideways to the path during this time
local EXACT_TURN = 98

local hold, glide

-- Settings of this marker, nil = normal marker. The sf.lua of a map uses its own list instead
function SlowbugFix.getSettings(marker)
	local function get(field, default) return tonumber(getElementData(marker, field)) or default end
	local angle = get("flyAngle")
	if not angle then return nil end
	local pitch = get("flyPitch", 0)
	return {angle = angle, pitch = pitch, speed = get("flySpeed", 200), ownSpeed = get("flyOwn", 0) == 1, power = get("flyPower", 100),
		turn = get("flyTurn", 0) == 1, turnPower = get("turnPower", 0),
		turnVelocity = {get("turnX", 0), get("turnY", 0), get("turnZ", 0)},
		rotation = {get("rotX", pitch), get("rotY", 0), get("rotZ", angle)}}
end

-- Position of the slider "Rotation" -> factor for the recorded angular velocity, nil = instantly the exact recorded orientation
function SlowbugFix.getTurnBoost(power)
	if power >= EXACT_TURN then return nil end
	return power < 50 and 1 + power / 50 or power / 5 - 8
end

local function length(x, y, z)
	return math.sqrt(x * x + y * y + z * z)
end

-- Tube from end to end (tube_runtime_c.lua). The map and the toolkit use their own lists for this
function SlowbugFix.getMarkers()
	return {}
end

function SlowbugFix.getTube(marker)
	return MarkerTube.read(marker)
end

function SlowbugFix.getColor(marker)
	return getMarkerColor(marker)
end

-- Stop correcting
function SlowbugFix.stop()
	hold, glide = nil, nil
end

-- ends = ends of the tube, nil = normal marker
local function guide(marker, ends)
	hold, glide = nil, nil -- any other marker (Jump, Teleport, ...) has priority over correcting again
	if SlowbugFix.isActive and not SlowbugFix.isActive(marker) then return end

	local settings = SlowbugFix.getSettings(marker)
	if not settings then return end
	local vehicle = getPedOccupiedVehicle(localPlayer)
	if not vehicle or getVehicleController(vehicle) ~= localPlayer or isElementFrozen(vehicle) then return end

	-- A running jump would otherwise keep the car on its path
	if JumpFlight and JumpFlight.stop then JumpFlight.stop() end

	local vx, vy, vz = getElementVelocity(vehicle)
	local ownSpeed = length(vx, vy, vz)
	local speed = settings.ownSpeed and ownSpeed or math.min(settings.speed, MAX_SPEED) / 180
	local power = math.max(0, math.min(1, settings.power / 100))
	local angle, pitch = math.rad(settings.angle), math.rad(settings.pitch)
	local dx, dy, dz = -math.sin(angle) * math.cos(pitch), math.cos(angle) * math.cos(pitch), math.sin(pitch)

	-- The path runs through the center of the marker. ox, oy, oz = way from the car straight across to the path
	local x, y, z = getElementPosition(vehicle)
	local mx, my, mz = getElementPosition(marker)
	local kind = getMarkerType(marker)
	local ox, oy, oz = mx - x, my - y, mz - z
	if isVehicleOnGround(vehicle) or kind == "cylinder" or kind == "checkpoint" then
		-- On the ground only left and right, otherwise the car gets stuck in the track
		local flat = math.sqrt(dx * dx + dy * dy)
		if flat < 0.01 then
			ox, oy, oz = 0, 0, 0
		else
			local along = (ox * dx + oy * dy) / (flat * flat)
			ox, oy, oz = ox - dx * along, oy - dy * along, 0
		end
	else
		local along = ox * dx + oy * dy + oz * dz
		ox, oy, oz = ox - dx * along, oy - dy * along, oz - dz * along
	end

	-- In a tube across the track everyone stays in their lane, otherwise all cars would be pulled to the middle
	if ends then ox, oy, oz = 0, 0, 0 end

	local nx, ny, nz = vx + (dx * speed - vx) * power, vy + (dy * speed - vy) * power, vz + (dz * speed - vz) * power
	local mixed = length(nx, ny, nz)
	if settings.ownSpeed and mixed > 0.0001 then
		nx, ny, nz = nx / mixed * ownSpeed, ny / mixed * ownSpeed, nz / mixed * ownSpeed
	end

	local offset = length(ox, oy, oz)
	if power >= 1 then
		if offset > 0.02 then setElementPosition(vehicle, x + ox, y + oy, z + oz) end
	elseif power > 0 and offset > 0.02 then
		-- Slide it over smoothly instead of adding sideways speed, on the ground the tires would work against that
		glide = {vehicle = vehicle, x = ox * power, y = oy * power, z = oz * power, startAt = getTickCount(), done = 0}
	end
	if settings.turn then
		local boost = SlowbugFix.getTurnBoost(settings.turnPower)
		if not boost then setElementRotation(vehicle, unpack(settings.rotation)) end
		local tx, ty, tz = unpack(settings.turnVelocity)
		boost = boost or 1
		setElementAngularVelocity(vehicle, tx * boost, ty * boost, tz * boost)
	end
	if power > 0 then
		setElementVelocity(vehicle, nx, ny, nz)
		hold = {vehicle = vehicle, x = nx, y = ny, z = nz, limit = 0.02 + length(nx, ny, nz) * 0.05, frames = HOLD_FRAMES}
	end
end

addEventHandler("onClientMarkerHit", root, function(player, matchingDimension)
	if player ~= localPlayer or not matchingDimension or SlowbugFix.getTube(source) then return end
	guide(source)
end)

addEventHandler("onClientPreRender", root, function()
	local job = hold or glide
	if not job then return end
	local vehicle = job.vehicle
	if not isElement(vehicle) or getPedOccupiedVehicle(localPlayer) ~= vehicle or isElementFrozen(vehicle) then
		hold, glide = nil, nil
		return
	end
	local x, y, z = getElementVelocity(vehicle)
	if hold then
		if getDistanceBetweenPoints3D(x, y, z, hold.x, hold.y, hold.z) > hold.limit then
			x, y, z = hold.x, hold.y, hold.z
			setElementVelocity(vehicle, x, y, z)
		end
		hold.frames = hold.frames - 1
		if hold.frames <= 0 then hold = nil end
	end
	if glide then
		local progress = math.min(1, (getTickCount() - glide.startAt) / GLIDE_TIME)
		local eased = progress * progress * (3 - 2 * progress)
		local step = eased - glide.done
		glide.done = eased
		local px, py, pz = getElementPosition(vehicle)
		setElementPosition(vehicle, px + glide.x * step, py + glide.y * step, isVehicleOnGround(vehicle) and pz or pz + glide.z * step)
		if progress >= 1 then glide = nil end
	end
end)

MarkerTube.start(SlowbugFix, guide)
