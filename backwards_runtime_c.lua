-- BACKWARDS RUNTIME (v3)
-- Shoots cars at the marker back to exactly where they came from.
-- The editor writes this code into the backwards.lua of the map when saving.
-- Marker data: backOwn = 1: back as fast as it entered, 0: with a fixed speed, backSpeed = this speed in km/h,
-- backPower = only with backOwn = 1: % of the entry speed, always 100 for new markers

Backwards = {}

local MAX_SPEED = 1500 / 180 -- 1500 km/h, physics goes crazy above that
local REPEAT_DELAY = 300     -- ms, the same marker does not trigger again during this time

local lastMarker, lastTime = nil, 0

-- Settings of this marker, nil = normal marker. The backwards.lua of a map uses its own list instead
function Backwards.getSettings(marker)
	local power = tonumber(getElementData(marker, "backPower"))
	if not power then return nil end
	-- Markers from older maps only know backPower, they stay as they are
	return {power = power, ownSpeed = tonumber(getElementData(marker, "backOwn")) ~= 0, speed = tonumber(getElementData(marker, "backSpeed")) or 200}
end

-- Tube from end to end (tube_runtime_c.lua). The map and the toolkit use their own lists for this
function Backwards.getMarkers()
	return {}
end

function Backwards.getTube(marker)
	return MarkerTube.read(marker)
end

function Backwards.getColor(marker)
	return getMarkerColor(marker)
end

local function bounce(marker)
	if Backwards.isActive and not Backwards.isActive() then return end

	local settings = Backwards.getSettings(marker)
	if not settings then return end
	local vehicle = getPedOccupiedVehicle(localPlayer)
	if not vehicle or getVehicleController(vehicle) ~= localPlayer then return end
	if marker == lastMarker and getTickCount() - lastTime < REPEAT_DELAY then return end
	lastMarker, lastTime = marker, getTickCount()

	local vx, vy, vz = getElementVelocity(vehicle)
	local speed = math.sqrt(vx * vx + vy * vy + vz * vz)
	if speed < 0.001 then return end
	-- A running jump would otherwise keep the car on its path
	if JumpFlight and JumpFlight.stop then JumpFlight.stop() end
	if SlowbugFix and SlowbugFix.stop then SlowbugFix.stop() end
	local target = settings.ownSpeed and speed * settings.power / 100 or settings.speed / 180
	local factor = -math.min(target, MAX_SPEED) / speed
	setElementVelocity(vehicle, vx * factor, vy * factor, vz * factor)
end

addEventHandler("onClientMarkerHit", root, function(player, matchingDimension)
	if player ~= localPlayer or not matchingDimension or Backwards.getTube(source) then return end
	bounce(source)
end)

MarkerTube.start(Backwards, bounce)
