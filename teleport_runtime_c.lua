-- TELEPORT RUNTIME (v1)
-- Moves cars from the marker to another place.
-- The editor writes this code into the teleport.lua of the map when saving.
-- Marker data: teleX/Y/Z = target, teleAngle = facing direction there in degrees, teleKeep = 1: keep the direction from entering,
-- telePower = speed afterwards in % of the entry speed, teleDelay = seconds the car waits in the marker first

Teleport = {}

local MAX_SPEED = 1500 / 180 -- 1500 km/h, physics goes crazy above that
local REPEAT_DELAY = 500     -- ms after arriving, so a marker at the target does not send you on right away
local NEAR = 150             -- m, a target this close is already loaded
local LOAD_TIME = 1000       -- ms, the car waits at most this long until the track at the target is loaded

local job              -- running teleport
local arrivedAt = -REPEAT_DELAY

-- Settings of this marker, nil = normal marker. The teleport.lua of a map uses its own list instead
function Teleport.getSettings(marker)
	local function get(field, default) return tonumber(getElementData(marker, field)) or default end
	local x, y, z = get("teleX"), get("teleY"), get("teleZ")
	if not (x and y and z) then return nil end
	return {target = {x, y, z}, angle = get("teleAngle", 0), keepAngle = get("teleKeep", 0) == 1,
		power = get("telePower", 100), delay = get("teleDelay", 0)}
end

-- Track at the target: slope of the surface, or nil while nothing is loaded there
local function findGround(x, y, z, vehicle)
	local hit, _, _, _, _, nx, ny, nz = processLineOfSight(x, y, z + 1.5, x, y, z - 5, true, false, false, true, false, false, false, false, vehicle)
	if hit then return nx, ny, nz end
end

-- Put the car at the target, tilted to match a slope. Returns the driving direction
local function place(settings, nx, ny, nz)
	local vehicle = job.vehicle
	local x, y, z = unpack(settings.target)
	local above = getElementDistanceFromCentreOfMassToBaseOfModel(vehicle) + 0.1
	if settings.keepAngle then
		setElementPosition(vehicle, x, y, z + above)
		return nil
	end
	local angle = math.rad(settings.angle)
	local fx, fy, fz = -math.sin(angle), math.cos(angle), 0
	if not nz or nz < 0.5 or nz > 0.999 then
		setElementPosition(vehicle, x, y, z + above)
		setElementRotation(vehicle, 0, 0, settings.angle)
		return fx, fy, fz
	end
	local along = fx * nx + fy * ny
	fx, fy, fz = fx - nx * along, fy - ny * along, -nz * along
	local length = math.sqrt(fx * fx + fy * fy + fz * fz)
	fx, fy, fz = fx / length, fy / length, fz / length
	setElementMatrix(vehicle, {
		{fy * nz - fz * ny, fz * nx - fx * nz, fx * ny - fy * nx, 0},
		{fx, fy, fz, 0},
		{nx, ny, nz, 0},
		{x + nx * above, y + ny * above, z + nz * above, 1},
	})
	return fx, fy, fz
end

local function freeze()
	if job.frozen then return end
	job.frozen = true
	setElementFrozen(job.vehicle, true)
end

local function finish(nx, ny, nz)
	local vehicle, settings = job.vehicle, job.settings
	if job.frozen then setElementFrozen(vehicle, false) end
	local fx, fy, fz = place(settings, nx, ny, nz)
	local vx, vy, vz = unpack(job.velocity)
	local speed = math.sqrt(vx * vx + vy * vy + vz * vz)
	local factor = speed > 0 and math.min(settings.power / 100, MAX_SPEED / speed) or 0
	if fx then
		vx, vy, vz = fx * speed, fy * speed, fz * speed
	end
	setElementVelocity(vehicle, vx * factor, vy * factor, vz * factor)
	setElementAngularVelocity(vehicle, 0, 0, 0)
	setCameraTarget(localPlayer) -- otherwise the camera slowly swings behind the car
	job = nil
	arrivedAt = getTickCount()
end

local function arrive()
	local x, y, z = unpack(job.settings.target)
	local cx, cy, cz = getElementPosition(job.vehicle)
	local nx, ny, nz = findGround(x, y, z, job.vehicle)
	if nx or getDistanceBetweenPoints3D(x, y, z, cx, cy, cz) < NEAR then return finish(nx, ny, nz) end
	-- Far away: the car would fall through the track, which still has to be loaded there
	freeze()
	place(job.settings)
	job.loadUntil = getTickCount() + LOAD_TIME
end

addEventHandler("onClientMarkerHit", root, function(player, matchingDimension)
	if player ~= localPlayer or not matchingDimension then return end
	if Teleport.isActive and not Teleport.isActive() then return end

	local settings = Teleport.getSettings(source)
	if not settings or job or getTickCount() - arrivedAt < REPEAT_DELAY then return end
	local vehicle = getPedOccupiedVehicle(localPlayer)
	if not vehicle or getVehicleController(vehicle) ~= localPlayer or isElementFrozen(vehicle) then return end

	-- A running jump would otherwise keep the car on its path
	if JumpFlight and JumpFlight.stop then JumpFlight.stop() end
	job = {vehicle = vehicle, settings = settings, velocity = {getElementVelocity(vehicle)}, startAt = getTickCount() + settings.delay * 1000}
	if settings.delay > 0 then freeze() else arrive() end
end)

addEventHandler("onClientPreRender", root, function()
	if not job then return end
	if not isElement(job.vehicle) or getPedOccupiedVehicle(localPlayer) ~= job.vehicle or isPedDead(localPlayer) then
		if job.frozen and isElement(job.vehicle) then setElementFrozen(job.vehicle, false) end
		job = nil
		return
	end
	if job.loadUntil then
		local x, y, z = unpack(job.settings.target)
		local nx, ny, nz = findGround(x, y, z, job.vehicle)
		if nx or getTickCount() >= job.loadUntil then finish(nx, ny, nz) end
	elseif getTickCount() >= job.startAt then
		arrive()
	end
end)

addEventHandler("onClientResourceStop", resourceRoot, function()
	if job and job.frozen and isElement(job.vehicle) then setElementFrozen(job.vehicle, false) end
end)
