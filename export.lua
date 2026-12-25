-- Builds the scripts that belong into the map (save.lua writes them on every save).
-- A new function only needs another entry in SCRIPTS.

local JUMP_HEADER = [[

-- Written by the editor. This file is created again every time the map is saved, changes made here will be lost.
-- Change jumps in the editor instead: press J on the start marker.
--
-- start/target = start and target, size = size of the start marker, height = height in m (-1 = boost without jump),
-- speed = km/h (0 = automatic), curve = curve in m (minus = left, plus = right),
-- keepSpeed = gradually back to the entry speed after touchdown, landSpeed = the same, but to this speed in km/h (0 = off)
-- stop = true: stop marker without a target, the car stands still once and then drives or falls on normally,
-- hold = it is held for this many seconds first (0 = only a short stop)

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
-- ownSpeed = true: back as fast as it entered, false: always with speed (km/h),
-- power = only with ownSpeed = true: % of the entry speed (100 = same speed)
-- tube = offset of both ends of the tube from the marker (nil = normal marker), color = color of the tube

local BackwardsMarkers = {}

]]

local BACK_FOOTER = [[

-- Invisible markers from the list above. The visible markers are in the .map
local markers, list = {}, {}
for _, back in pairs(BackwardsMarkers) do
	local x, y, z = unpack(back.position)
	local marker = createMarker(x, y, z, back.type, back.size, 0, 0, 0, 0)
	setElementInterior(marker, back.interior)
	setElementDimension(marker, back.dimension)
	markers[marker] = back
	list[#list + 1] = marker
end

function Backwards.getSettings(marker)
	return markers[marker]
end

function Backwards.getMarkers()
	return list
end

function Backwards.getTube(marker)
	return markers[marker] and markers[marker].tube
end

function Backwards.getColor(marker)
	return unpack(markers[marker].color)
end

MarkerTube.hideUpright(Backwards, markers)
]]

local BOOST_HEADER = [[

-- Written by the editor. This file is created again every time the map is saved, changes made here will be lost.
-- Change markers in the editor instead: press J on the marker.
--
-- speed = it brings every car to this speed (km/h), faster cars stay faster,
-- fixed = false: only for the very first boost markers, those add add km/h instead
-- tube = offset of both ends of the tube from the marker (nil = normal marker), color = color of the tube

local BoostMarkers = {}

]]

local BOOST_FOOTER = [[

-- Invisible markers from the list above. The visible markers are in the .map
local markers, list = {}, {}
for _, boost in pairs(BoostMarkers) do
	local x, y, z = unpack(boost.position)
	local marker = createMarker(x, y, z, boost.type, boost.size, 0, 0, 0, 0)
	setElementInterior(marker, boost.interior)
	setElementDimension(marker, boost.dimension)
	markers[marker] = boost
	list[#list + 1] = marker
end

function SpeedBoost.getSettings(marker)
	return markers[marker]
end

function SpeedBoost.getMarkers()
	return list
end

function SpeedBoost.getTube(marker)
	return markers[marker] and markers[marker].tube
end

function SpeedBoost.getColor(marker)
	return unpack(markers[marker].color)
end

MarkerTube.hideUpright(SpeedBoost, markers)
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
-- tube = offset of both ends of the tube from the marker (nil = normal marker), color = color of the tube

local SfPoints = {}

]]

local SF_FOOTER = [[

-- Invisible markers from the list above. The visible markers are in the .map
local markers, list = {}, {}
for _, point in pairs(SfPoints) do
	local x, y, z = unpack(point.position)
	local marker = createMarker(x, y, z, point.type, point.size, 0, 0, 0, 0)
	setElementInterior(marker, point.interior)
	setElementDimension(marker, point.dimension)
	markers[marker] = point
	list[#list + 1] = marker
end

function SlowbugFix.getSettings(marker)
	return markers[marker]
end

function SlowbugFix.getMarkers()
	return list
end

function SlowbugFix.getTube(marker)
	return markers[marker] and markers[marker].tube
end

function SlowbugFix.getColor(marker)
	return unpack(markers[marker].color)
end

MarkerTube.hideUpright(SlowbugFix, markers)
]]

local BLOW_HEADER = [[

-- Written by the editor. This file is created again every time the map is saved, changes made here will be lost.
-- So change Blow markers in the editor: press J on the marker.
--
-- turn = how many degrees the rotation may differ, checkDirection = check the driving direction as well (same limit),
-- checkPosition, distance = how many m the car may be off the remembered line,
-- front, roof, direction = remembered car: where its front and roof pointed and where it was driving,
-- tilt = 1: the tube is tilted like the car (2 = the same, but higher), 0 = normal marker, color = color of the tilted tube,
-- ends = offset of both ends of the tube from the marker if the tube goes from end to end (then distance does not count)

local BlowMarkers = {}

]]

local BLOW_FOOTER = [[

-- Invisible markers from the list above. The visible markers are in the .map
local markers, list = {}, {}
for _, blow in pairs(BlowMarkers) do
	local x, y, z = unpack(blow.position)
	local marker = createMarker(x, y, z, blow.type, blow.size, 0, 0, 0, 0)
	setElementInterior(marker, blow.interior)
	setElementDimension(marker, blow.dimension)
	markers[marker] = blow
	list[#list + 1] = marker
end

function BlowCheck.getMarkers()
	return list
end

-- For tilted tubes the .map contains an upright marker, it is hidden here
local function hideUpright()
	for _, own in ipairs(list) do
		if markers[own].tilt > 0 then
			local x, y, z = getElementPosition(own)
			for _, marker in ipairs(getElementsByType("marker", root, true)) do
				if not markers[marker] and getMarkerType(marker) == "cylinder" and getDistanceBetweenPoints3D(x, y, z, getElementPosition(marker)) < 0.2 then
					local r, g, b, alpha = getMarkerColor(marker)
					if alpha > 0 then setMarkerColor(marker, r, g, b, 0) end
				end
			end
		end
	end
end
hideUpright()
setTimer(hideUpright, 500, 0)

function BlowCheck.getSettings(marker)
	return markers[marker]
end
]]

local TEXT_HEADER = [[

-- Written by the editor. This file is created again every time the map is saved, changes made here will be lost.
-- Change texts in the editor instead: in the tab Writing of the toolkit.
--
-- Only the texts in the digital style are in here. Bally writing consists of objects in the .map
-- position = center of the text box, data = the text with all its settings (read by ToolkitText.decode)

local Texts = {}

]]

local TEXT_FOOTER = [[

for _, text in pairs(Texts) do
	ToolkitText.add(text.data, unpack(text.position))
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

-- Tube from end to end (Backwards, SF)
local function describeTube(element)
	local get = reader(element)
	local isTube = getMarkerType(element) == "cylinder" and get("tubeEnds", 0) == "1" and get("tubeTilt", 0) ~= "0"
	return isTube and string.format("\ttube = {%s, %s, %s, %s, %s, %s}, color = {%d, %d, %d, %d},",
		get("tubeAX", 0), get("tubeAY", 0), get("tubeAZ", 0), get("tubeBX", 0), get("tubeBY", 0), get("tubeBZ", 0), getMarkerColor(element)) or "\ttube = nil,"
end

local function describeStop(index, element)
	local x, y, z = getElementPosition(element)
	local look, place = describeMarker(element)
	return table.concat({
		string.format("Jumps.Stop%d = {", index),
		string.format("\tstart = {%s, %s, %s},", number(x), number(y), number(z)),
		string.format("\tstop = true, hold = %s,", reader(element)("jumpHold", 0)),
		look, place,
		"}\n",
	}, "\n")
end

local function describeJump(index, element)
	if tonumber(getElementData(element, "jumpStop")) == 1 then return describeStop(index, element) end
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
		string.format("\townSpeed = %s, speed = %s, power = %s,", tostring(reader(element)("backOwn", 1) ~= "0"), reader(element)("backSpeed", 200), reader(element)("backPower", 100)),
		describeTube(element),
		look, place,
		"}\n",
	}, "\n")
end

local function describeBoost(index, element)
	if not tonumber(getElementData(element, "boostSpeed")) then return nil end
	local get = reader(element)
	local x, y, z = getElementPosition(element)
	local look, place = describeMarker(element)
	return table.concat({
		string.format("BoostMarkers.Boost%d = {", index),
		string.format("\tposition = {%s, %s, %s},", number(x), number(y), number(z)),
		string.format("\tadd = %s, fixed = %s, speed = %s,", get("boostAdd", 50), tostring(get("boostFixed", 0) == "1"), get("boostSpeed", 200)),
		describeTube(element),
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
		describeTube(element),
		look, place,
		"}\n",
	}, "\n")
end

local function describeBlow(index, element)
	if not tonumber(getElementData(element, "blowTurn")) then return nil end
	local get = reader(element)
	local x, y, z = getElementPosition(element)
	local look, place = describeMarker(element)
	local tilt = getMarkerType(element) == "cylinder" and get("blowTilt", 1) or "0"
	return table.concat({
		string.format("BlowMarkers.Blow%d = {", index),
		string.format("\tposition = {%s, %s, %s},", number(x), number(y), number(z)),
		string.format("\tturn = %s, checkDirection = %s,", get("blowTurn", 60), tostring(get("blowDir", 1) == "1")),
		string.format("\tcheckPosition = %s, distance = %s,", tostring(get("blowPos", 1) == "1"), get("blowDist", 5)),
		string.format("\tfront = {%s, %s, %s},", get("blowFX", 0), get("blowFY", 1), get("blowFZ", 0)),
		string.format("\troof = {%s, %s, %s},", get("blowUX", 0), get("blowUY", 0), get("blowUZ", 1)),
		string.format("\tdirection = {%s, %s, %s},", get("blowDX", 0), get("blowDY", 1), get("blowDZ", 0)),
		string.format("\ttilt = %s, color = {%d, %d, %d, %d},", tilt, getMarkerColor(element)),
		tilt ~= "0" and get("blowEnds", 0) == "1" and string.format("\tends = {%s, %s, %s, %s, %s, %s},",
			get("blowAX", 0), get("blowAY", 0), get("blowAZ", 0), get("blowBX", 0), get("blowBY", 0), get("blowBZ", 0)) or "\tends = nil,",
		look, place,
		"}\n",
	}, "\n")
end

local function describeText(index, element)
	local data = getElementData(element, "textData")
	-- Only characters that ToolkitText.encode writes
	if type(data) ~= "string" or not data:find("^1|digital|[A-Za-z0-9%.%-|=%%]+$") then return nil end
	local x, y, z = getElementPosition(element)
	return table.concat({
		string.format("Texts.Text%d = {", index),
		string.format("\tposition = {%s, %s, %s},", number(x), number(y), number(z)),
		string.format("\tdata = %q,", data),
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
		runtime = "backwards_runtime_c.lua", shared = "tube_runtime_c.lua",
		header = BACK_HEADER, footer = BACK_FOOTER, describe = describeBackwards,
	},
	{
		signature = "-- FLOKKZ TOOLKIT BOOST",
		files = {"boost.lua", "boost_auto.lua"},
		runtime = "boost_runtime_c.lua", shared = "tube_runtime_c.lua",
		header = BOOST_HEADER, footer = BOOST_FOOTER, describe = describeBoost,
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
		runtime = "sf_runtime_c.lua", shared = "tube_runtime_c.lua",
		header = SF_HEADER, footer = SF_FOOTER, describe = describeSf,
	},
	{
		signature = "-- FLOKKZ TOOLKIT BLOW",
		files = {"blow.lua", "blow_auto.lua"},
		runtime = "blow_runtime_c.lua",
		header = BLOW_HEADER, footer = BLOW_FOOTER, describe = describeBlow,
	},
	{
		signature = "-- FLOKKZ TOOLKIT TEXT",
		files = {"text.lua", "text_auto.lua"},
		runtime = "text_runtime_c.lua",
		header = TEXT_HEADER, footer = TEXT_FOOTER, describe = describeText,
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
			if runtime and script.shared then
				local shared = readFile(script.shared)
				runtime = shared and shared .. "\n" .. runtime
			end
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
