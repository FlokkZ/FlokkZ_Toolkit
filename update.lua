-- Looks for a new release on GitHub and installs it with /toolkitupdate.
-- All files are downloaded first. Only if every single one arrived, the old ones are replaced and the toolkit restarts.

local REPOSITORY = "FlokkZ/FlokkZ_Toolkit"
local AUTO_UPDATE = false                -- true = install new releases without asking
local CHECK_INTERVAL = 24 * 60 * 60 * 1000
local COMMAND = "toolkitupdate"
local API_URL = "https://api.github.com/repos/" .. REPOSITORY .. "/releases/latest"
local FILE_URL = "https://raw.githubusercontent.com/" .. REPOSITORY .. "/"
local FETCH_OPTIONS = {queueName = "FlokkZ_Toolkit", connectionAttempts = 3, connectTimeout = 10000}

local available                          -- tag of a newer release, for example "v1.4.0"
local notes = ""                         -- what is new in it, the text of the release on GitHub
local ready = {}                         -- players whose toolkit has loaded
local busy = false

local function tell(player, text)
	if player and getElementType(player) == "console" then
		outputServerLog("[Toolkit] " .. text:gsub("#%x%x%x%x%x%x", ""))
	else
		outputChatBox("#FFA500[Toolkit] #FFFFFF" .. text, player or root, 255, 255, 255, true)
	end
end

local function isAllowed(right)
	return hasObjectPermissionTo(getThisResource(), right, false)
end

local function isAdmin(player)
	return getElementType(player) == "console" or hasObjectPermissionTo(player, "command.restart", false)
end

local function getVersion()
	return getResourceInfo(getThisResource(), "version") or "0"
end

local function isNewer(new, old)
	local a, b = {}, {}
	for part in new:gmatch("%d+") do a[#a + 1] = tonumber(part) end
	for part in old:gmatch("%d+") do b[#b + 1] = tonumber(part) end
	for i = 1, math.max(#a, #b) do
		if (a[i] or 0) ~= (b[i] or 0) then return (a[i] or 0) > (b[i] or 0) end
	end
	return false
end

-- callback(content), content = nil if it did not work
local function download(url, callback)
	local started = fetchRemote(url, FETCH_OPTIONS, function(data, info)
		callback(info.success and info.statusCode == 200 and data or nil)
	end)
	if not started then callback(nil) end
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

-- All files named in a meta.xml, nil if it is damaged or does not belong to this version
local function getFiles(meta, tag)
	local node = xmlLoadString(meta)
	if not node then return nil end
	local files, info = {"README.txt"}, xmlFindChild(node, "info", 0)
	local valid = info and "v" .. (xmlNodeGetAttribute(info, "version") or "") == tag
	for _, child in ipairs(xmlNodeGetChildren(node)) do
		local path = xmlNodeGetAttribute(child, "src")
		if path then
			-- Only files inside this folder
			if path:find("..", 1, true) or path:find("[:\\]") or path:sub(1, 1) == "/" then valid = false end
			files[#files + 1] = path
		end
	end
	xmlUnloadFile(node)
	return valid and files or nil
end

local function install(contents, tag, player)
	local old = {}
	for path, content in pairs(contents) do
		old[path] = readFile(path) or false
		if not writeFile(path, content) then
			-- Put everything back, half an update would not run
			for changed, before in pairs(old) do
				if before then writeFile(changed, before) elseif fileExists(changed) then fileDelete(changed) end
			end
			busy = false
			return tell(player, "The update could not be saved. Nothing was changed.")
		end
	end
	outputServerLog("[Toolkit] Updated from v" .. getVersion() .. " to " .. tag)
	if isAllowed("function.restartResource") then
		tell(nil, "Updated to " .. tag .. ". Restarting, your markers stay in the map.")
		setTimer(function() restartResource(getThisResource()) end, 1000, 1)
	else
		tell(player, "Updated to " .. tag .. ". Now type #FFA500restart " .. getResourceName(getThisResource()))
	end
end

local function update(player)
	local tag = available
	busy = true
	tell(player, "Downloading " .. tag .. " ...")
	local function failed()
		busy = false
		tell(player, "The download did not work. Nothing was changed, please try again later.")
	end
	download(FILE_URL .. tag .. "/meta.xml", function(meta)
		local files = meta and getFiles(meta, tag)
		if not files then return failed() end
		local contents, waiting, stopped = {["meta.xml"] = meta}, #files, false
		for _, path in ipairs(files) do
			download(FILE_URL .. tag .. "/" .. path, function(content)
				if stopped then return end
				if not content then
					stopped = true
					return failed()
				end
				contents[path] = content
				waiting = waiting - 1
				if waiting == 0 then install(contents, tag, player) end
			end)
		end
	end)
end

-- The text of a release is written in Markdown, the notice only shows plain text
local function toPlainText(text)
	if type(text) ~= "string" or not utf8.len(text) then return "" end
	text = text:gsub("\r", ""):gsub("!%[[^%]]*%]%([^%)]*%)", ""):gsub("%[([^%]]*)%]%([^%)]*%)", "%1"):gsub("<[^>\n]*>", ""):gsub("%*%*", ""):gsub("`", "")
	local lines = {}
	for line in (text .. "\n"):gmatch("(.-)\n") do
		line = line:gsub("^%s*#+%s*", ""):gsub("^%s*[%*%+]%s+", "- "):gsub("^%s+", ""):gsub("%s+$", "")
		if line ~= "" then lines[#lines + 1] = line end
	end
	return utf8.sub(table.concat(lines, "\n"), 1, 1500)
end

-- The notice opens together with the window of the toolkit. Whoever is not an admin is told to ask one
local function sendNews(player)
	triggerClientEvent(player, "toolkit:news", resourceRoot, available, "v" .. getVersion(), notes, isAdmin(player) and "/" .. COMMAND or false)
end

local function announce(player)
	tell(player, "Update available: #FFA500" .. available .. " #FFFFFF(installed: v" .. getVersion() .. "). Install it with #FFA500/" .. COMMAND)
end

-- player = whoever asked for it, nil = automatic check
local function check(player, installNow)
	if busy then return end
	download(API_URL, function(data)
		local release = data and fromJSON(data)
		local tag = type(release) == "table" and release.tag_name
		if type(tag) ~= "string" or not tag:find("^v[%d%.]+$") then
			if player then tell(player, "GitHub could not be reached, please try again later.") end
			return
		end
		if not isNewer(tag, getVersion()) then
			if player then tell(player, "You already have the latest version (v" .. getVersion() .. ").") end
			return
		end
		local known = available == tag
		available, notes = tag, toPlainText(release.body)
		if busy then return end
		if installNow or AUTO_UPDATE then
			update(player)
		elseif not known then
			for _, other in ipairs(getElementsByType("player")) do
				if isAdmin(other) then announce(other) end
				if ready[other] then sendNews(other) end
			end
			outputServerLog("[Toolkit] Update available: " .. tag .. ". Install it with " .. COMMAND)
		end
	end)
end

addCommandHandler(COMMAND, function(player)
	if not isAdmin(player) then return tell(player, "Only admins can install updates.") end
	if not isAllowed("function.fetchRemote") then
		return tell(player, "Allow updates first: #FFA500aclrequest allow " .. getResourceName(getThisResource()) .. " all")
	end
	if busy then return tell(player, "The update is already running.") end
	check(player, true)
end)

addEventHandler("onResourceStart", resourceRoot, function()
	local function automatic()
		if isAllowed("function.fetchRemote") then check() end
	end
	setTimer(automatic, 10000, 1)
	setTimer(automatic, CHECK_INTERVAL, 0)
end)

addEventHandler("onPlayerResourceStart", root, function(resource)
	if resource ~= getThisResource() then return end
	ready[source] = true
	if not available then return end
	sendNews(source)
	if isAdmin(source) then announce(source) end
end)

addEventHandler("onPlayerQuit", root, function() ready[source] = nil end)
