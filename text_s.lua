-- Writing: the editor only saves rotation and collision of an object if they are set once more after creating it

local function isNumber(value)
	return type(value) == "number" and value == value and math.abs(value) < 100000
end

-- parts = {{object, rx, ry, rz}, ...}
addEvent("toolkit:textParts", true)
addEventHandler("toolkit:textParts", resourceRoot, function(parts)
	if type(parts) ~= "table" or #parts > 1000 then return end
	for _, part in ipairs(parts) do
		local object = type(part) == "table" and part[1]
		-- Only objects that were created by this tool
		if isElement(object) and getElementType(object) == "object" and getElementData(object, "textGroup")
			and isNumber(part[2]) and isNumber(part[3]) and isNumber(part[4]) then
			exports.edf:edfSetElementRotation(object, part[2], part[3], part[4], "ZXY")
			exports.edf:edfSetElementProperty(object, "collisions", "false")
			exports.edf:edfSetElementProperty(object, "breakable", "false")
		end
	end
end)
