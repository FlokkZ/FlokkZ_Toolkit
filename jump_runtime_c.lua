-- JUMPTOOL RUNTIME (v11)
-- Makes cars fly from jump markers to the chosen target.
-- The toolkit writes this code into the jump.lua of the map when saving.
-- Marker data: jumpX, jumpY, jumpZ = target, jumpHeight = height in m, jumpSpeed = top speed in km/h (0 = automatic),
-- jumpCurve = sideways offset in m (minus = left, plus = right), jumpKeep = 1: restore the entry speed after landing
-- jumpAfter = speed after landing in km/h (0 = off), has priority over jumpKeep. Both are applied gradually and only after touchdown
-- Height -1 = boost without jump: a single push from the start marker towards the target, then the car is free right away.
-- Only the direction of the target counts there, and jumpSpeed 0 means: everyone keeps their own speed
-- jumpStop = 1: stop marker without a target. The car stands still once and is free again right away,
-- with jumpHold only after that many seconds

JumpFlight = {}

local MIN_RISE = 0.5          -- m, a flight path cannot be flatter
local COLLISION_GRACE = 0.25  -- s, the car may still touch the ground while taking off
local CORRECTION = 4          -- how fast deviations from the path are corrected (per s)
local LANDING_NEAR = 12       -- m, touching something this close to the target counts as landing
local TOUCHDOWN = 2           -- m/s, the car never touches down harder than this if a speed is set for afterwards
local SETTLE_TIME = 0.1       -- s on the ground before the speed is applied. By then the wheels are down
local SETTLE_LIMIT = 3        -- s, without ground for this long the speed is not applied any more
local GLIDE_TIME = 0.5       -- s after touchdown. From then on sliding along close to the ground is enough: on steep ramps the wheels often never count as on the ground
local GLIDE_NEAR = 0.6       -- m, how close to the ground the car has to be for that
local GLIDE_DRIFT = 2        -- m/s, a car that falls or rises faster gets nothing, otherwise it would be pushed into the ground
local LAND_GAIN = 15          -- m/s per s, how fast the speed builds up. Like strong acceleration, so nobody notices it
local GAIN_MIN, GAIN_MAX = 0.4, 4 -- s, it never takes shorter or longer than this
local ALIGN_TIME = 0.4        -- s before landing the car tilts like the ground at the target, otherwise its nose hits the ramp
local TURN_CORRECTION = 5    -- how fast the car turns into the curve (per s)
local BOOST_PREVIEW = 100     -- km/h, the editor assumes this if everyone keeps their own speed in a boost
local BOOST_MIN = 30          -- km/h, a boost makes you at least this fast

local current

-- Flight path from point 1 to point 2. height = peak above the higher one of the two points.
-- kmh = top speed on the whole path, up and down included. High jumps take longer because of that, the car floats.
-- 0 = results from gravity (gravity in m/s²)
function JumpFlight.solve(x1, y1, z1, x2, y2, z2, height, kmh, gravity, curve)
	local top = math.max(z1, z2) + math.max(height, 0)
	if (top - z1) + (top - z2) < MIN_RISE then
		top = math.max(z1, z2) + MIN_RISE
	end
	local roots = math.sqrt(top - z1) + math.sqrt(top - z2)
	local distance = math.sqrt((x2 - x1) ^ 2 + (y2 - y1) ^ 2)

	-- Sideways offset: largest in the middle, 0 at start and target
	local sideX, sideY = 0, 0
	if curve and curve ~= 0 and distance > 1 then
		sideX, sideY = (y2 - y1) / distance * curve, -(x2 - x1) / distance * curve
	end

	if height < 0 then
		local speed = kmh > 0 and kmh or BOOST_PREVIEW
		local time = math.max(distance, 1) / (speed / 3.6)
		return {
			x = x1, y = y1, z = z1,
			vx = (x2 - x1) / time, vy = (y2 - y1) / time, vz = (z2 - z1) / time,
			sideX = 0, sideY = 0, curved = false,
			g = 0, time = time, top = math.max(z1, z2), distance = distance, kmh = speed, boost = true,
		}
	end

	-- The car is always fastest at takeoff or landing. fastest = speed there if the flight took 1 s
	local flat = math.sqrt(distance ^ 2 + 16 * (sideX ^ 2 + sideY ^ 2))
	local fastest = math.sqrt(flat ^ 2 + 4 * roots ^ 2 * (top - math.min(z1, z2)))
	local time
	if kmh > 0 then
		time = fastest / (kmh / 3.6)
	else
		time = roots * math.sqrt(2 / math.max(gravity, 0.5))
	end
	local g = 2 * roots * roots / (time * time)
	return {
		x = x1, y = y1, z = z1,
		vx = (x2 - x1) / time, vy = (y2 - y1) / time, vz = math.sqrt(2 * g * (top - z1)),
		sideX = sideX, sideY = sideY, curved = sideX ~= 0 or sideY ~= 0,
		g = g, time = time, top = top, distance = distance, kmh = fastest / time * 3.6,
	}
end

function JumpFlight.at(flight, t)
	local s = t / flight.time
	local side = 4 * s * (1 - s)
	return flight.x + flight.vx * t + flight.sideX * side, flight.y + flight.vy * t + flight.sideY * side,
		flight.z + flight.vz * t - flight.g * t * t / 2
end

function JumpFlight.velocityAt(flight, t)
	local side = 4 * (1 - 2 * t / flight.time) / flight.time
	return flight.vx + flight.sideX * side, flight.vy + flight.sideY * side, flight.vz - flight.g * t
end

-- Gravity of the map in m/s² (velocity 1 = 50 m/s)
function JumpFlight.getGravity()
	return getGravity() * 2500
end

-- Settings of the jump at this marker, nil = normal marker. The jump.lua of a map uses its own list instead
function JumpFlight.getJump(marker)
	if tonumber(getElementData(marker, "jumpStop")) == 1 then
		return {stop = true, hold = tonumber(getElementData(marker, "jumpHold")) or 0}
	end
	local x, y, z = tonumber(getElementData(marker, "jumpX")), tonumber(getElementData(marker, "jumpY")), tonumber(getElementData(marker, "jumpZ"))
	if not (x and y and z) then return nil end
	return {
		target = {x, y, z},
		height = tonumber(getElementData(marker, "jumpHeight")) or 5,
		speed = tonumber(getElementData(marker, "jumpSpeed")) or 0,
		curve = tonumber(getElementData(marker, "jumpCurve")) or 0,
		keepSpeed = tonumber(getElementData(marker, "jumpKeep")) == 1,
		landSpeed = tonumber(getElementData(marker, "jumpAfter")) or 0,
	}
end

local function stop()
	current = nil
end

JumpFlight.stop = stop

local held -- car held by a stop marker: {vehicle, left = seconds}

local function release()
	local vehicle = held and held.vehicle
	held = nil
	if vehicle and isElement(vehicle) then setElementFrozen(vehicle, false) end
end

-- Stop the car, hold = it stays there for this many seconds, in the air as well
local function halt(vehicle, hold)
	setElementVelocity(vehicle, 0, 0, 0)
	setElementAngularVelocity(vehicle, 0, 0, 0)
	-- If something else already froze the car (countdown, teleport), that also releases it
	if hold <= 0 or isElementFrozen(vehicle) then return end
	held = {vehicle = vehicle, left = hold}
	setElementFrozen(vehicle, true)
end

local function angleBetween(from, to)
	return (to - from + math.pi) % (2 * math.pi) - math.pi
end

-- Turns the car along with the curve. Pitch and roll are left to the driver
local function turn(vx, vy)
	local flight = current.flight
	local matrix = getElementMatrix(current.vehicle)
	local forward = matrix and matrix[2]
	if not forward or math.abs(forward[3]) > 0.9 then return end

	local course = math.atan2(vy, vx)
	local heading = math.atan2(forward[2], forward[1])
	if not current.offset then
		current.offset = angleBetween(course, heading)
	end
	-- If you roughly drive in flight direction, you land exactly in driving direction. Sideways or backwards stays that way
	local wanted = current.offset
	if math.abs(wanted) < math.rad(75) then
		wanted = wanted * (1 - math.min(1, current.elapsed / flight.time / 0.8))
	end
	-- Rotation of the path itself: (v x a) / v²
	local ax, ay = -8 * flight.sideX / flight.time ^ 2, -8 * flight.sideY / flight.time ^ 2
	local rate = (vx * ay - vy * ax) / math.max(vx * vx + vy * vy, 1)
	local rx, ry = getElementAngularVelocity(current.vehicle)
	setElementAngularVelocity(current.vehicle, rx, ry, (rate + angleBetween(heading, course + wanted) * TURN_CORRECTION) / 50)
end

-- Slope of the ground in this direction (0.1 = 10 cm up per m), nil = no ground below the car
local function getSlope(vehicle, dx, dy)
	local x, y, z = getElementPosition(vehicle)
	local hit, _, _, _, _, nx, ny, nz = processLineOfSight(x, y, z + 0.5, x, y, z - 4, true, false, false, true, false, false, false, false, vehicle)
	if hit and nz and nz > 0.3 then return -(dx * nx + dy * ny) / nz end
end

-- A single push in this direction (km/h, 0 = own speed). Up and down is left to physics
local function boost(vehicle, dx, dy, kmh)
	local length = math.sqrt(dx * dx + dy * dy)
	if length < 0.01 then return end
	local vx, vy, vz = getElementVelocity(vehicle)
	if kmh <= 0 then kmh = math.max(BOOST_MIN, math.sqrt(vx * vx + vy * vy) * 180) end
	vx, vy = dx / length * kmh / 3.6, dy / length * kmh / 3.6
	local rise = isVehicleOnGround(vehicle) and getSlope(vehicle, vx, vy) or 0
	-- On ramps along the ground
	if math.abs(rise) > 0.02 * math.sqrt(vx * vx + vy * vy) then
		vz = rise > 0 and math.max(vz, rise / 50) or math.min(vz, rise / 50)
	end
	setElementVelocity(vehicle, vx / 50, vy / 50, vz)
end

local function steer()
	local flight, t = current.flight, current.elapsed
	local x, y, z = getElementPosition(current.vehicle)
	local px, py, pz = JumpFlight.at(flight, t)
	local dx, dy, dz = px - x, py - y, pz - z
	local vx, vy, vz = JumpFlight.velocityAt(flight, t)


	-- Far off the path: got stuck, warped or respawned
	local allowed = 6 + math.sqrt(vx * vx + vy * vy + vz * vz) * 0.15
	if dx * dx + dy * dy + dz * dz > allowed * allowed then
		return stop()
	end
	setElementVelocity(current.vehicle, (vx + dx * CORRECTION) / 50, (vy + dy * CORRECTION) / 50, (vz + dz * CORRECTION) / 50)
	if flight.curved then turn(vx, vy) end
end

-- Ground at this point: slope (length 1) and height, nil = none nearby
local function findGround(x, y, top, bottom, vehicle)
	local hit, _, _, z, _, nx, ny, nz = processLineOfSight(x, y, top, x, y, bottom, true, false, false, true, false, false, false, false, vehicle)
	if hit and nz and nz > 0.3 then return nx, ny, nz, z end
end

-- Ground below the car, plus the distance to its lowest point: wheels, nose or tail
local function getGround(vehicle)
	local x, y, z = getElementPosition(vehicle)
	local nx, ny, nz, height = findGround(x, y, z + 0.5, z - 6, vehicle)
	if not nx then return end
	local front = getElementMatrix(vehicle)[2]
	local _, back, _, _, nose = getElementBoundingBox(vehicle)
	local reach = back and nose and math.max(nose, -back) or 2.5
	local distance = (z - height - (getElementDistanceFromCentreOfMassToBaseOfModel(vehicle) or 0)) * nz
	return nx, ny, nz, distance - reach * math.abs(front[1] * nx + front[2] * ny + front[3] * nz)
end

-- Tilts the car to match the ground within this many seconds. Steering is left to the driver, a car on its side or roof stays that way
local function align(vehicle, nx, ny, nz, time)
	local up = getElementMatrix(vehicle)[3]
	local ux, uy, uz = up[1], up[2], up[3]
	local angle = math.acos(math.max(-1, math.min(1, ux * nx + uy * ny + uz * nz)))
	if angle > math.rad(75) or not current.aligning and angle < math.rad(10) then return end
	current.aligning = true
	local ax, ay, az = uy * nz - uz * ny, uz * nx - ux * nz, ux * ny - uy * nx
	local length = math.sqrt(ax * ax + ay * ay + az * az)
	local turning = length > 0.001 and math.min(angle / math.max(time, 0.1), 8) / 50 / length or 0
	local rx, ry, rz = getElementAngularVelocity(vehicle)
	local yaw = rx * ux + ry * uy + rz * uz
	setElementAngularVelocity(vehicle, ax * turning + ux * yaw, ay * turning + uy * yaw, az * turning + uz * yaw)
end

-- Shortly before landing, align with the ground at the target
local function prepareLanding()
	local flight = current.flight
	local left = flight.time - current.elapsed
	if left > ALIGN_TIME then return end
	if not current.slope then
		local x, y, z = JumpFlight.at(flight, flight.time)
		current.slope = {findGround(x, y, z + 1, z - 4, current.vehicle)}
	end
	if current.slope[1] then align(current.vehicle, current.slope[1], current.slope[2], current.slope[3], left) end
end

-- Is the car about to touch down? Cushion it before that, afterwards it would already be damaged or have bounced off
local function isTouchingDown(step)
	local flight = current.flight
	if flight.time - current.elapsed > 0.5 then return false end
	local nx, ny, nz, distance = getGround(current.vehicle)
	if not nx then return false end
	local vx, vy, vz = JumpFlight.velocityAt(flight, current.elapsed)
	return distance < 0.1 - (vx * nx + vy * ny + vz * nz) * step * 2
end

-- Soft touchdown: only the hit downwards and the bounce are removed, the speed along the ground stays.
-- Uphill the impact would swallow most of it, so the forward speed is carried up the ramp, at most up to the target speed
local function cushion(vehicle, step)
	local nx, ny, nz, distance = getGround(vehicle)
	if not nx then return end
	align(vehicle, nx, ny, nz, 0.1)
	-- Driving direction from the flight path, the impact may already have changed the real velocity
	local vx, vy, vz = JumpFlight.velocityAt(current.flight, math.min(current.elapsed, current.flight.time))
	local ahead = math.sqrt(vx * vx + vy * vy)
	local rx, ry, rz = getElementVelocity(vehicle)
	local down = rx * nx + ry * ny + rz * nz
	local dx, dy, dz = rx - nx * down, ry - ny * down, rz - nz * down
	if ahead >= 1 then
		local into = (vx * nx + vy * ny) / ahead
		local hx, hy, hz = vx / ahead - nx * into, vy / ahead - ny * into, -nz * into
		local length = math.sqrt(hx * hx + hy * hy + hz * hz)
		hx, hy, hz = hx / length, hy / length, hz / length
		if not current.keep then
			local along = vx * hx + vy * hy + vz * hz
			current.keep = math.max(along, math.min(ahead, current.landSpeed * 50)) / 50
		end
		dx, dy, dz = hx * current.keep, hy * current.keep, hz * current.keep
	end
	-- Faster while higher up, so the car does not float above the ground
	local allowed = (TOUCHDOWN + math.max(0, distance) / math.max(step, 0.005) / 4) / 50
	down = math.max(-allowed, math.min(0, down))
	setElementVelocity(vehicle, dx + nx * down, dy + ny * down, dz + nz * down)
end
-- If the driver brakes, that wins. Going backwards, throttle and brake are swapped
local function isBraking(vehicle, vx, vy, vz)
	if getPedControlState(localPlayer, "handbrake") then return true end
	local front = getElementMatrix(vehicle)[2]
	local forward = vx * front[1] + vy * front[2] + vz * front[3] >= 0
	return getPedControlState(localPlayer, forward and "brake_reverse" or "accelerate")
end

-- After touchdown adjust the speed gradually, in the direction the car is driving right now
local function regainSpeed(step)
	local vehicle, landing = current.vehicle, current.landing
	landing.time = landing.time + step
	-- Until the wheels are settled, also at the very first contact
	if landing.ground < SETTLE_TIME and landing.time < 0.5 then cushion(vehicle, step) end
	local nx, ny, nz, distance = getGround(vehicle)
	local grounded = nx and isVehicleOnGround(vehicle)
	if nx and not grounded and landing.time >= GLIDE_TIME and distance < GLIDE_NEAR then
		local gx, gy, gz = getElementVelocity(vehicle)
		grounded = math.abs(gx * nx + gy * ny + gz * nz) * 50 < GLIDE_DRIFT
		if grounded then landing.ground = math.max(landing.ground, SETTLE_TIME) end
	end
	if not grounded then
		-- Still in the air or lifted off for a moment: wait, the push would be noticed there
		landing.last = nil
		if landing.time > SETTLE_LIMIT + (landing.duration or 0) then stop() end
		return
	end
	landing.ground = landing.ground + step
	if landing.ground < SETTLE_TIME then return end

	local vx, vy, vz = getElementVelocity(vehicle)
	local down = vx * nx + vy * ny + vz * nz
	local dx, dy, dz = vx - nx * down, vy - ny * down, vz - nz * down
	local speed, target = math.sqrt(dx * dx + dy * dy + dz * dz), current.landSpeed
	if speed < 0.02 or isBraking(vehicle, vx, vy, vz) then return stop() end
	-- Hit something: do not keep pushing against it
	if landing.last and speed < landing.last * 0.8 - 0.02 then return stop() end
	if not landing.duration then
		landing.from, landing.done = speed, 0
		landing.duration = math.max(GAIN_MIN, math.min(GAIN_MAX, math.abs(target - speed) * 50 / LAND_GAIN))
	end
	landing.done = math.min(1, landing.done + step / landing.duration)
	local eased = landing.done * landing.done * (3 - 2 * landing.done)
	local wanted = landing.from + (target - landing.from) * eased
	-- If the driver accelerates and is already faster, it stays that way
	if target > landing.from * 0.98 then wanted = math.max(speed, wanted) else wanted = math.min(speed, wanted) end
	local factor = wanted / speed
	setElementVelocity(vehicle, dx * factor + nx * down, dy * factor + ny * down, dz * factor + nz * down)
	landing.last = wanted
	if landing.done >= 1 then stop() end
end

local function land(step)
	local flight = current.flight
	if flight.curved then
		-- Stop turning along, otherwise the car keeps rotating on the ground
		local rx, ry = getElementAngularVelocity(current.vehicle)
		setElementAngularVelocity(current.vehicle, rx, ry, 0)
	end
	if not current.landSpeed then return stop() end
	cushion(current.vehicle, step)
	current.landing = {time = 0, ground = 0}
end

addEventHandler("onClientMarkerHit", root, function(player, matchingDimension)
	if player ~= localPlayer or not matchingDimension then return end
	if JumpFlight.isActive and not JumpFlight.isActive() then return end

	local jump = JumpFlight.getJump(source)
	if not jump then return end
	local vehicle = getPedOccupiedVehicle(localPlayer)
	if not vehicle or getVehicleController(vehicle) ~= localPlayer then return end

	if jump.stop then
		-- Also in the middle of a jump: this ends the flight
		stop()
		return halt(vehicle, jump.hold or 0)
	end

	if jump.height < 0 then
		-- Calculated from the marker, so it goes in the same direction for everyone
		stop()
		local startX, startY = getElementPosition(source)
		return boost(vehicle, jump.target[1] - startX, jump.target[2] - startY, jump.speed)
	end

	-- Calculated from the real position, so the target is also right when approaching at an angle
	local x, y, z = getElementPosition(vehicle)
	local vx, vy, vz = getElementVelocity(vehicle)
	local tx, ty, tz = unpack(jump.target)
	tz = tz + (getElementDistanceFromCentreOfMassToBaseOfModel(vehicle) or 0)

	local landSpeed = jump.landSpeed or 0
	current = {
		vehicle = vehicle,
		elapsed = 0,
		landSpeed = landSpeed > 0 and landSpeed / 180 or jump.keepSpeed and math.sqrt(vx * vx + vy * vy + vz * vz) or nil,
		flight = JumpFlight.solve(x, y, z, tx, ty, tz, jump.height, jump.speed, JumpFlight.getGravity(), jump.curve),
	}
	steer()
end)

addEventHandler("onClientPreRender", root, function(timeSlice)
	if not held then return end
	local vehicle = held.vehicle
	held.left = held.left - timeSlice / 1000
	if held.left <= 0 or not isElement(vehicle) or getPedOccupiedVehicle(localPlayer) ~= vehicle or isPedDead(localPlayer) or isVehicleBlown(vehicle) then
		release()
	end
end)

addEventHandler("onClientResourceStop", resourceRoot, release)

addEventHandler("onClientPreRender", root, function(timeSlice)
	if not current then return end
	local vehicle = current.vehicle
	if not isElement(vehicle) or getPedOccupiedVehicle(localPlayer) ~= vehicle or isPedDead(localPlayer)
		or isVehicleBlown(vehicle) or isElementFrozen(vehicle) then
		return stop()
	end
	local step = timeSlice / 1000 * getGameSpeed()
	if current.landing then
		return regainSpeed(step)
	end
	current.elapsed = current.elapsed + step
	if current.touched or current.elapsed >= current.flight.time or current.landSpeed and isTouchingDown(step) then
		return land(step)
	end
	steer()
	if current and current.landSpeed then prepareLanding() end
end)

-- If you hit something on the way, you just fly on normally. Close to the target it is the landing
addEventHandler("onClientVehicleCollision", root, function()
	if not current or source ~= current.vehicle or current.landing or current.elapsed <= COLLISION_GRACE then return end

	local x, y, z = getElementPosition(source)
	local tx, ty, tz = JumpFlight.at(current.flight, current.flight.time)
	if (x - tx) ^ 2 + (y - ty) ^ 2 + (z - tz) ^ 2 < LANDING_NEAR ^ 2 and current.elapsed > current.flight.time / 2 then
		current.touched = true
	else
		stop()
	end
end)
