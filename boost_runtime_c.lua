-- BOOST RUNTIME (v1)
-- Makes cars faster at the marker, the driving direction stays the same.
-- The editor writes this code into the boost.lua of the map when saving.
-- Marker data: boostSpeed = it brings every car to this speed (km/h),
-- boostFixed = 0: only for the very first boost markers, those add boostAdd km/h instead

SpeedBoost = {}

local MAX_SPEED = 1500 / 180 -- 1500 km/h, physics goes crazy above that
local REPEAT_DELAY = 300     -- ms, the same marker does not trigger again during this time

local lastMarker, lastTime = nil, 0

-- Settings of this marker, nil = normal marker. The boost.lua of a map uses its own list instead
function SpeedBoost.getSettings(marker)
	local speed = tonumber(getElementData(marker, "boostSpeed"))
	if not speed then return nil end
	return {add = tonumber(getElementData(marker, "boostAdd")) or 50, fixed = tonumber(getElementData(marker, "boostFixed")) == 1, speed = speed}
end

-- Tube from end to end (tube_runtime_c.lua). The map and the toolkit use their own lists for this
function SpeedBoost.getMarkers()
	return {}
end

function SpeedBoost.getTube(marker)
	return MarkerTube.read(marker)
end

function SpeedBoost.getColor(marker)
	return getMarkerColor(marker)
end

local function boost(marker)
	if SpeedBoost.isActive and not SpeedBoost.isActive() then return end

	local settings = SpeedBoost.getSettings(marker)
	if not settings then return end
	local vehicle = getPedOccupiedVehicle(localPlayer)
	if not vehicle or getVehicleController(vehicle) ~= localPlayer or isElementFrozen(vehicle) then return end
	if marker == lastMarker and getTickCount() - lastTime < REPEAT_DELAY then return end
	lastMarker, lastTime = marker, getTickCount()

	local vx, vy, vz = getElementVelocity(vehicle)
	local speed = math.sqrt(vx * vx + vy * vy + vz * vz)
	local target = math.min(settings.fixed and settings.speed / 180 or speed + settings.add / 180, MAX_SPEED)
	if target <= speed then return end -- cars that are already faster are not slowed down
	-- A running jump would otherwise keep the car on its path
	if JumpFlight and JumpFlight.stop then JumpFlight.stop() end
	if SlowbugFix and SlowbugFix.stop then SlowbugFix.stop() end
	if speed < 0.01 then
		-- A standing car has no driving direction, so it goes where the car is facing
		local front = getElementMatrix(vehicle)[2]
		return setElementVelocity(vehicle, front[1] * target, front[2] * target, front[3] * target)
	end
	local factor = target / speed
	setElementVelocity(vehicle, vx * factor, vy * factor, vz * factor)
end

addEventHandler("onClientMarkerHit", root, function(player, matchingDimension)
	if player ~= localPlayer or not matchingDimension or SpeedBoost.getTube(source) then return end
	boost(source)
end)

MarkerTube.start(SpeedBoost, boost)
