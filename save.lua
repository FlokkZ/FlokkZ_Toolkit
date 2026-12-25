-- Writes the scripts from export.lua (jump.lua, backwards.lua, boost.lua, teleport.lua, sf.lua, blow.lua, text.lua) into the map on every save
-- and lists them in the meta.xml of the map. Hand-written files are never touched.
-- The editor itself does not have to be changed for this, only the right from the meta.xml has to be allowed once.

local RIGHT = "general.ModifyOtherObjects"
local TEMPORARY = {editor_dump = true}    -- automatic backup of the editor, no message in the chat for this one

local function isAllowed()
	return hasObjectPermissionTo(getThisResource(), RIGHT, false)
end

local permissionTimer
local function showHowToAllow(player)
	local command = "aclrequest allow " .. getResourceName(getThisResource()) .. " all"
	outputChatBox("#FFA500[Toolkit] #FFFFFFOne step is missing: the toolkit may not write into your maps yet.", player, 255, 255, 255, true)
	outputChatBox("#FFA500[Toolkit] #FFFFFFType this into the console (F8) as admin: #FFA500" .. command, player, 255, 255, 255, true)
	triggerClientEvent(player, "toolkit:permission", resourceRoot, command)
	-- Take the notice away as soon as the command was entered
	if permissionTimer then return end
	permissionTimer = setTimer(function()
		if not isAllowed() then return end
		killTimer(permissionTimer)
		permissionTimer = nil
		triggerClientEvent(root, "toolkit:permission", resourceRoot, false)
		outputChatBox("#FFA500[Toolkit] #FFFFFFAll set. Save the map again so that it gets the current values.", root, 255, 255, 255, true)
	end, 2000, 0)
end

local function readFile(path)
	local file = fileExists(path) and fileOpen(path, true)
	if not file then return nil end
	local size = fileGetSize(file)
	local content = size > 0 and fileRead(file, size) or ""
	fileClose(file)
	return content
end

local function writeFile(path, content)
	local file = fileCreate(path)
	if not file then return false end
	local written = fileWrite(file, content)
	fileClose(file)
	return written == #content
end

-- Deleted elements are kept in another dimension for undo, so they are left out here
local function getMarkers()
	local markers, dimension = {}, exports.editor_main:getWorkingDimension()
	for _, marker in ipairs(getElementsByType("marker")) do
		if getElementDimension(marker) == dimension then
			markers[#markers + 1] = marker
		end
	end
	return markers
end

local function setMetaEntry(meta, name, wanted)
	local found = false
	for _, node in ipairs(xmlNodeGetChildren(meta)) do
		if xmlNodeGetName(node) == "script" and xmlNodeGetAttribute(node, "src") == name then
			if wanted and not found then
				found = true
				xmlNodeSetAttribute(node, "type", "client")
			else
				xmlDestroyNode(node)
			end
		end
	end
	if wanted and not found then
		local node = xmlCreateChild(meta, "script")
		xmlNodeSetAttribute(node, "src", name)
		xmlNodeSetAttribute(node, "type", "client")
	end
end

-- content = false: the map does not need this script (any more)
local function writeScript(script, meta, map)
	local content = script.content or nil
	local success = content == nil
	for _, name in ipairs(script.files) do
		local path = ":" .. map .. "/" .. name
		local exists, current = fileExists(path), readFile(path)
		-- Never touch a script that was written by hand
		if not exists or current and current:sub(1, #script.signature) == script.signature then
			if content and not success and writeFile(path, content) then
				success = true
				setMetaEntry(meta, name, true)
			else
				setMetaEntry(meta, name, false)
				if fileExists(path) then fileDelete(path) end
			end
		end
	end
	if not success then
		outputDebugString("Could not write " .. script.files[1] .. " into " .. map, 1)
	end
end

local function writeScripts(map)
	local scripts = getMapScripts(getMarkers())
	if not isAllowed() then
		local needed = false
		for _, script in ipairs(scripts) do
			needed = needed or script.content
		end
		if needed and not TEMPORARY[map] then showHowToAllow(root) end
		return
	end
	local meta = xmlLoadFile(":" .. map .. "/meta.xml")
	if not meta then
		outputDebugString("Could not open the meta.xml of " .. map, 1)
		return
	end
	for _, script in ipairs(scripts) do
		writeScript(script, meta, map)
	end
	xmlSaveFile(meta)
	xmlUnloadFile(meta)
end

-- On every save the editor sets the type of the resource to "map", then it writes and closes the meta.xml.
-- Right after closing it is the moment to add the scripts: before a map test starts and before anything else is loaded
local savedMap
addDebugHook("postFunction", function(source, name, _, _, _, resource, key, value)
	if not source or getResourceName(source) ~= "editor_main" then return end
	if name == "setResourceInfo" then
		if key == "type" and value == "map" and resource then
			savedMap = getResourceName(resource)
		end
	elseif savedMap then
		local map = savedMap
		savedMap = nil
		writeScripts(map)
	end
end, {"setResourceInfo", "xmlUnloadFile"})

addEventHandler("onPlayerResourceStart", root, function(resource)
	if resource == getThisResource() and not isAllowed() then showHowToAllow(source) end
end)
