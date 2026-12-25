-- Writes changes from the window to the marker. The editor saves this data with the map

local FIELDS = {
	jump = {"jumpX", "jumpY", "jumpZ", "jumpHeight", "jumpSpeed", "jumpCurve", "jumpKeep", "jumpAfter", "jumpDone", "jumpLine"},
	stop = {"jumpStop", "jumpHold", "jumpDone"},
	boost = {"boostAdd", "boostFixed", "boostSpeed", "jumpDone",
		"tubeTilt", "tubeEnds", "tubeAX", "tubeAY", "tubeAZ", "tubeBX", "tubeBY", "tubeBZ", "tubeUX", "tubeUY", "tubeUZ"},
	back = {"backPower", "backOwn", "backSpeed", "jumpDone",
		"tubeTilt", "tubeEnds", "tubeAX", "tubeAY", "tubeAZ", "tubeBX", "tubeBY", "tubeBZ", "tubeUX", "tubeUY", "tubeUZ"},
	sf = {"flyAngle", "flyPitch", "flySpeed", "flyOwn", "flyPower", "flyTurn", "turnPower", "jumpDone", "jumpLine",
		"tubeTilt", "tubeEnds", "tubeAX", "tubeAY", "tubeAZ", "tubeBX", "tubeBY", "tubeBZ", "tubeUX", "tubeUY", "tubeUZ"},
	blow = {"blowFX", "blowFY", "blowFZ", "blowUX", "blowUY", "blowUZ", "blowDX", "blowDY", "blowDZ", "blowTurn", "blowDir", "blowPos", "blowDist", "blowTilt",
		"blowEnds", "blowAX", "blowAY", "blowAZ", "blowBX", "blowBY", "blowBZ", "jumpDone", "jumpLine"},
	tele = {"teleX", "teleY", "teleZ", "teleAngle", "teleKeep", "telePower", "teleDelay", "jumpDone", "jumpLine"},
}
local TYPES = {arrow = true, checkpoint = true, corona = true, cylinder = true, ring = true}

addEvent("toolkit:update", true)
addEventHandler("toolkit:update", resourceRoot, function(marker, values)
	if not isElement(marker) or getElementType(marker) ~= "marker" or type(values) ~= "table" then return end
	local fields = FIELDS[values.kind]
	if not fields then return end
	for _, field in ipairs(fields) do
		if type(values[field]) ~= "number" or values[field] ~= values[field] then return end
	end
	for _, field in ipairs(fields) do
		setElementData(marker, field, values[field])
	end
	-- Only included if they were changed in the window
	local size, color = values.size, values.color
	if TYPES[values.type] and values.type ~= getMarkerType(marker) then
		exports.edf:edfSetElementProperty(marker, "type", values.type)
	end
	if type(size) == "number" and size == size and size > 0 then
		exports.edf:edfSetElementProperty(marker, "size", size)
	end
	if type(color) == "string" and color:find("^#%x%x%x%x%x%x%x%x$") then
		exports.edf:edfSetElementProperty(marker, "color", color)
	end
	-- State before the last unlock, "Discard changes" goes back to it
	local saved, position = values.saved, values.position
	if type(saved) == "string" and #saved < 500 then
		setElementData(marker, "jumpSaved", saved)
	end
	if type(position) == "table" and type(position[1]) == "number" and type(position[2]) == "number" and type(position[3]) == "number" then
		exports.edf:edfSetElementPosition(marker, position[1], position[2], position[3])
	end
end)
