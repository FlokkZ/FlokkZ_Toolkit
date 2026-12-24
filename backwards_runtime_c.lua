-- BACKWARDS RUNTIME (v1)
-- Shoots cars at the marker back to exactly where they came from.
-- The editor writes this code into the backwards.lua of the map when saving.
-- Marker data: backPower = speed afterwards in % of the entry speed (100 = same speed)

Backwards = {}

local MAX_SPEED = 1500 / 180 -- 1500 km/h, physics goes crazy above that
local REPEAT_DELAY = 300     -- ms, the same marker does not trigger again during this time

local lastMarker, lastTime = nil, 0

-- Settings of this marker, nil = normal marker. The backwards.lua of a map uses its own list instead
function Backwards.getSettings(marker)
	local power = tonumber(getElementData(marker, "backPower"))
	return power and {power = power}
end

addEventHandler("onClientMarkerHit", root, function(player, matchingDimension)
	if player ~= localPlayer or not matchingDimension then return end
	if Backwards.isActive and not Backwards.isActive() then return end

	local settings = Backwards.getSettings(source)
	if not settings then return end
	local vehicle = getPedOccupiedVehicle(localPlayer)
	if not vehicle or getVehicleController(vehicle) ~= localPlayer then return end
	if source == lastMarker and getTickCount() - lastTime < REPEAT_DELAY then return end
	lastMarker, lastTime = source, getTickCount()

	local vx, vy, vz = getElementVelocity(vehicle)
	local speed = math.sqrt(vx * vx + vy * vy + vz * vz)
	if speed < 0.001 then return end
	-- A running jump would otherwise keep the car on its path
	if JumpFlight and JumpFlight.stop then JumpFlight.stop() end
	local factor = -math.min(settings.power / 100, MAX_SPEED / speed)
	setElementVelocity(vehicle, vx * factor, vy * factor, vz * factor)
end)
