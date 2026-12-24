-- Builds the scripts that belong into the map (save.lua writes them on every save).
-- A new function only needs another entry in SCRIPTS.

local JUMP_HEADER = [[

-- Written by the editor. This file is created again every time the map is saved, changes made here will be lost.
-- Change jumps in the editor instead: press J on the start marker.
--
-- start/target = start and target, size = size of the start marker, height = height in m (-1 = boost without jump),
-- speed = km/h (0 = automatic), curve = curve in m (minus = left, plus = right),
-- keepSpeed = restore the entry speed after landing, landSpeed = speed after landing in km/h (0 = off)

local Jumps = {}

]]

local JUMP_FOOTER = [[

-- Invisible start markers from the list above. The visible markers are in the .map
local markers = {}
for _, jump in pairs(Jumps) do
	local x, y, z = unpack(jump.start)
	local marker = createMarker(x, y, z, jump.type, jump.size, 0, 0, 0, 0)
	setElementInterior(marker, jump.interior)
	setElementDimension(marker, jump.dimension)
	markers[marker] = jump
end

function JumpFlight.getJump(marker)
	return markers[marker]
end
]]

local BACK_HEADER = [[

-- Written by the editor. This file is created again every time the map is saved, changes made here will be lost.
-- Change markers in the editor instead: press J on the marker.
--
-- power = speed after being shot back in % of the entry speed (100 = same speed)

local BackwardsMarkers = {}

]]

local BACK_FOOTER = [[

-- Invisible markers from the list above. The visible markers are in the .map
local markers = {}
for _, back in pairs(BackwardsMarkers) do
	local x, y, z = unpack(back.position)
	local marker = createMarker(x, y, z, back.type, back.size, 0, 0, 0, 0)
	setElementInterior(marker, back.interior)
	setElementDimension(marker, back.dimension)
	markers[marker] = back
end

function Backwards.getSettings(marker)
	return markers[marker]
end
]]

local TELE_HEADER = [[

-- Written by the editor. This file is created again every time the map is saved, changes made here will be lost.
-- Change teleports in the editor instead: press J on the start marker.
--
-- start/target = start and target, angle = facing direction at the target in degrees, keepAngle = keep the direction from entering,
-- power = speed at the target in % of the entry speed (100 = same speed),
-- delay = seconds the car waits in the marker first (0 = instant)

local Teleports = {}

]]

local TELE_FOOTER = [[

-- Invisible start markers from the list above. The visible markers are in the .map
local markers = {}
for _, teleport in pairs(Teleports) do
	local x, y, z = unpack(teleport.start)
	local marker = createMarker(x, y, z, teleport.type, teleport.size, 0, 0, 0, 0)
	setElementInterior(marker, teleport.interior)
	setElementDimension(marker, teleport.dimension)
	markers[marker] = teleport
end

function Teleport.getSettings(marker)
	return markers[marker]
end
]]

local SF_HEADER = [[

-- Written by the editor. This file is created again every time the map is saved, changes made here will be lost.
-- Change SF points in the editor instead: press J on the marker.
--
-- angle, pitch, speed = recorded flight path (direction and pitch in degrees, km/h), ownSpeed = the car keeps its own speed,
-- power = how many % of the deviation are corrected (100 = instantly on the exact path),
-- turn = also set the rotation, turnPower = strength of that (98 and above = instantly in the exact recorded orientation),
-- turnVelocity, rotation = recorded angular velocity and orientation of the car

local SfPoints = {}

]]

local SF_FOOTER = [[

-- Invisible markers from the list above. The visible markers are in the .map
local markers = {}
for _, point in pairs(SfPoints) do
	local x, y, z = unpack(point.position)
	local marker = createMarker(x, y, z, point.type, point.size, 0, 0, 0, 0)
	setElementInterior(marker, point.interior)
	setElementDimension(marker, point.dimension)
	markers[marker] = point
end

function SlowbugFix.getSettings(marker)
	return markers[marker]
end
]]

local function number(value)
	return (string.format("%.4f", value):gsub("0+$", ""):gsub("%.$", ""))
end

local function reader(element)
	return function(field, default)
		return number(tonumber(getElementData(element, field)) or default)
	end
end

local function describeMarker(element)
	return string.format("\ttype = %q, size = %s,", getMarkerType(element), number(getMarkerSize(element))),
		string.format("\tinterior = %s, dimension = %s,", number(exports.edf:edfGetElementInterior(element) or 0), reader(element)("me:dimension", 0))
end

local function describeJump(index, element)
	local tx = tonumber(getElementData(element, "jumpX"))
	local ty = tonumber(getElementData(element, "jumpY"))
	local tz = tonumber(getElementData(element, "jumpZ"))
	if not (tx and ty and tz) then return nil end
	local get = reader(element)
	local x, y, z = getElementPosition(element)
	local look, place = describeMarker(element)
	return table.concat({
		string.format("Jumps.Jump%d = {", index),
		string.format("\tstart = {%s, %s, %s},", number(x), number(y), number(z)),
		string.format("\ttarget = {%s, %s, %s},", number(tx), number(ty), number(tz)),
		string.format("\theight = %s,", get("jumpHeight", 5)),
		string.format("\tspeed = %s,", get("jumpSpeed", 0)),
		string.format("\tcurve = %s,", get("jumpCurve", 0)),
		string.format("\tkeepSpeed = %s,", tostring(get("jumpKeep", 0) == "1")),
		string.format("\tlandSpeed = %s,", get("jumpAfter", 0)),
		look, place,
		"}\n",
	}, "\n")
end

local function describeBackwards(index, element)
	if not tonumber(getElementData(element, "backPower")) then return nil end
	local x, y, z = getElementPosition(element)
	local look, place = describeMarker(element)
	return table.concat({
		string.format("BackwardsMarkers.Backwards%d = {", index),
		string.format("\tposition = {%s, %s, %s},", number(x), number(y), number(z)),
		string.format("\tpower = %s,", reader(element)("backPower", 100)),
		look, place,
		"}\n",
	}, "\n")
end

local function describeTeleport(index, element)
	local tx = tonumber(getElementData(element, "teleX"))
	local ty = tonumber(getElementData(element, "teleY"))
	local tz = tonumber(getElementData(element, "teleZ"))
	if not (tx and ty and tz) then return nil end
	local get = reader(element)
	local x, y, z = getElementPosition(element)
	local look, place = describeMarker(element)
	return table.concat({
		string.format("Teleports.Teleport%d = {", index),
		string.format("\tstart = {%s, %s, %s},", number(x), number(y), number(z)),
		string.format("\ttarget = {%s, %s, %s},", number(tx), number(ty), number(tz)),
		string.format("\tangle = %s, keepAngle = %s,", get("teleAngle", 0), tostring(get("teleKeep", 0) == "1")),
		string.format("\tpower = %s,", get("telePower", 100)),
		string.format("\tdelay = %s,", get("teleDelay", 0)),
		look, place,
		"}\n",
	}, "\n")
end

local function describeSf(index, element)
	if not tonumber(getElementData(element, "flyAngle")) then return nil end
	local get = reader(element)
	local x, y, z = getElementPosition(element)
	local look, place = describeMarker(element)
	return table.concat({
		string.format("SfPoints.Point%d = {", index),
		string.format("\tposition = {%s, %s, %s},", number(x), number(y), number(z)),
		string.format("\tangle = %s, pitch = %s,", get("flyAngle", 0), get("flyPitch", 0)),
		string.format("\tspeed = %s, ownSpeed = %s,", get("flySpeed", 200), tostring(get("flyOwn", 0) == "1")),
		string.format("\tpower = %s,", get("flyPower", 100)),
		string.format("\tturn = %s, turnPower = %s,", tostring(get("flyTurn", 0) == "1"), get("turnPower", 0)),
		string.format("\tturnVelocity = {%s, %s, %s},", get("turnX", 0), get("turnY", 0), get("turnZ", 0)),
		string.format("\trotation = {%s, %s, %s},", get("rotX", tonumber(getElementData(element, "flyPitch")) or 0), get("rotY", 0), get("rotZ", tonumber(getElementData(element, "flyAngle")))),
		look, place,
		"}\n",
	}, "\n")
end

local SCRIPTS = {
	{
		signature = "-- JUMPTOOL JUMPS", -- the editor recognizes its own file by this, also in older maps
		-- The second name is used if the map already has a hand-written file with the first one
		files = {"jump.lua", "jump_auto.lua"},
		runtime = "jump_runtime_c.lua",
		header = JUMP_HEADER, footer = JUMP_FOOTER, describe = describeJump,
	},
	{
		signature = "-- FLOKKZ TOOLKIT BACKWARDS",
		files = {"backwards.lua", "backwards_auto.lua"},
		runtime = "backwards_runtime_c.lua",
		header = BACK_HEADER, footer = BACK_FOOTER, describe = describeBackwards,
	},
	{
		signature = "-- FLOKKZ TOOLKIT TELEPORT",
		files = {"teleport.lua", "teleport_auto.lua"},
		runtime = "teleport_runtime_c.lua",
		header = TELE_HEADER, footer = TELE_FOOTER, describe = describeTeleport,
	},
	{
		signature = "-- FLOKKZ TOOLKIT SF",
		files = {"sf.lua", "sf_auto.lua"},
		runtime = "sf_runtime_c.lua",
		header = SF_HEADER, footer = SF_FOOTER, describe = describeSf,
	},
}

local function readFile(path)
	local file = fileExists(path) and fileOpen(path, true)
	if not file then return nil end
	local content = fileRead(file, fileGetSize(file))
	fileClose(file)
	return content
end

-- elements = markers of the map. content = false: the map does not need the script (any more)
function getMapScripts(elements)
	local result = {}
	for _, script in ipairs(SCRIPTS) do
		local entries = {}
		for _, element in ipairs(elements) do
			entries[#entries + 1] = script.describe(#entries + 1, element)
		end
		local content = false
		if #entries > 0 then
			local runtime = readFile(script.runtime)
			if not runtime then
				outputDebugString(script.runtime .. " is missing, " .. script.files[1] .. " was not written", 1)
			else
				content = script.signature .. "\n" .. script.header .. table.concat(entries, "\n") .. "\n" .. runtime .. script.footer
				content = content:gsub("\r\n", "\n")
			end
		end
		if content or #entries == 0 then
			result[#result + 1] = {signature = script.signature, files = script.files, content = content}
		end
	end
	return result
end
