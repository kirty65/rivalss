--[[
	AI_MapMemory.lua
	RivalsProAI - Map memory: parses the real RIVALS navigation .bin assets
	(header JSON + node positions + next-hop matrix + distance matrix + grid
	cell map), answers route queries on the real graph, binds local graph
	coordinates to a placed map's Primary CFrame, and derives a tactical map
	profile from measured graph geometry when AI_Config has no hand-authored
	profile for that map.

	Place in: ServerScriptService.RivalsProAI.AI_MapMemory (ModuleScript)
	Requires: script.Parent.AI_Config

	Binary layout (little-endian):
		u32 headerLength
		UTF-8 JSON header {name, dim:[x,y,z], nn, origin:[3], primary:[3], right:[3]}
		nn * 3 f32                        node positions, node id 0..nn-1
		nn * nn i16                       next-hop matrix [from][to], -1 = none
		nn * nn u16                       distance matrix / 50 = studs, 0xFFFF = unreachable
		dimX * dimY * dimZ i16            grid cell -> node id, -1 = empty
	cell index = (x * dimY + y) * dimZ + z

	Conventions:
		- Map node ids and the grid index are 0-based; Lua arrays are 1-based.
		- Every public query validates its inputs and fails closed with nil
		  (plus an error string on loaders/planners) instead of throwing.
		- Load validates the exact byte size, header fields, node finiteness,
		  every next-hop and distance entry, and every grid cell before the map
		  is returned or cached.
		- A next-hop equal to the source node, a distance >= 49950 raw, or a
		  0xFFFF distance marks an unreachable pair. ShortestPath follows the
		  stored next-hop chain with a node-count hop cap and fails on a cycle.
		- World binding mirrors the hub's map transform:
			world = Org + rot(local), Org = Primary.Position + rot(origin - primary)
			rot(v) = (v.X*Cs + v.Z*Sn, v.Y, v.Z*Cs - v.X*Sn)
		  Tilted placements (|Primary.CFrame.UpVector.Y| < 0.999) are rejected.
		- AI_Config.MapProfiles stay authoritative for hand-authored maps; any
		  map that AI_Config.ResolveMapName maps to "Default" gets a profile
		  derived from its real graph metrics (GetMetrics -> DeriveProfile).
		- Parsed maps cache in a bounded LRU of CacheLimit (2) entries keyed by
		  normalized map name; storage is read from StorageRoots on demand.
]]

local AI_Config = require(script.Parent.AI_Config)

local AI_MapMemory = {}
AI_MapMemory.Version = "1.0.0"

local MAP_TAG = "AI_MapMemory.Map"
local BINDING_TAG = "AI_MapMemory.Binding"

AI_MapMemory.StorageRoots = { "Nightline/rivals/live/", "Nightline/rivals/ai/" }
AI_MapMemory.CacheLimit = 2
AI_MapMemory.DefaultSnapDistance = 12

local UNREACHABLE_RAW = 49950
local UNREACHABLE_FFFF = 0xFFFF
local MAX_HEADER_BYTES = 65536
local MAX_NODES = 8192
local MAX_DIMENSION = 4096
local MAX_GRID_CELLS = 16 * 1024 * 1024
local MAX_NAME_LENGTH = 96
local MIN_UP_Y = 0.999

local bufferFromstring = buffer.fromstring
local bufferReadu32 = buffer.readu32
local bufferReadstring = buffer.readstring
local bufferReadf32 = buffer.readf32
local bufferReadi16 = buffer.readi16
local bufferReadu16 = buffer.readu16

-- Generic helpers --------------------------------------------------------------

local function clamp(value, minValue, maxValue)
	if value < minValue then
		return minValue
	elseif value > maxValue then
		return maxValue
	end
	return value
end

local function isFiniteNumber(value)
	return type(value) == "number" and value == value and value ~= math.huge and value ~= -math.huge
end

local function isInteger(value)
	return isFiniteNumber(value) and value % 1 == 0
end

local function readVector(value)
	if value == nil then
		return nil
	end
	local valueType = type(value)
	if valueType ~= "table" and valueType ~= "userdata" and valueType ~= "Vector3" then
		return nil
	end
	local ok, x, y, z = pcall(function()
		return value.X, value.Y, value.Z
	end)
	if not ok or not isFiniteNumber(x) or not isFiniteNumber(y) or not isFiniteNumber(z) then
		return nil
	end
	return Vector3.new(x, y, z)
end

local function normalizeKey(name)
	if type(name) ~= "string" then
		return nil
	end
	local key = string.lower(name):gsub("[^%w]", "")
	if key == "" then
		return nil
	end
	return key
end

local function trimName(name)
	if type(name) ~= "string" then
		return nil
	end
	local trimmed = name:match("^%s*(.-)%s*$")
	if trimmed == "" then
		return nil
	end
	return trimmed
end

local function sanitizeMapName(name)
	local trimmed = trimName(name)
	if trimmed == nil or #trimmed > MAX_NAME_LENGTH then
		return nil
	end
	if trimmed:find("[%c]") or trimmed:find("[/\\:]") or trimmed:find("%.%.") then
		return nil
	end
	local base = trimmed:gsub("%.[bB][iI][nN]$", "")
	base = trimName(base)
	if base == nil or #base > MAX_NAME_LENGTH then
		return nil
	end
	return base
end

local function isMap(map)
	return type(map) == "table" and map.Kind == MAP_TAG
		and map.Buffer ~= nil and type(map.NodeCount) == "number"
		and type(map._positions) == "table"
end

local function isBinding(binding)
	return type(binding) == "table" and binding.Kind == BINDING_TAG
		and isMap(binding.Map) and isFiniteNumber(binding.Cs)
		and isFiniteNumber(binding.Sn) and binding.Org ~= nil
end

-- AI_Config profile bridge -----------------------------------------------------

local function resolveConfigMapName(name)
	if AI_Config == nil or type(AI_Config.ResolveMapName) ~= "function" then
		return "Default"
	end
	local ok, resolved = pcall(AI_Config.ResolveMapName, name)
	if ok and type(resolved) == "string" and resolved ~= "" then
		return resolved
	end
	return "Default"
end

local function getConfigProfile(resolved)
	if AI_Config == nil then
		return nil
	end
	if type(AI_Config.GetMapProfile) == "function" then
		local ok, profile = pcall(AI_Config.GetMapProfile, resolved)
		if ok and type(profile) == "table" then
			return profile
		end
	end
	if type(AI_Config.MapProfiles) == "table" then
		local profile = AI_Config.MapProfiles[resolved]
		if type(profile) == "table" then
			return profile
		end
	end
	return nil
end

-- Binary parsing / validation --------------------------------------------------

local function jsonDecode(text)
	local ok, value = pcall(function()
		if game == nil or type(game.GetService) ~= "function" then
			error("HttpService unavailable", 0)
		end
		local service = game:GetService("HttpService")
		if service == nil or type(service.JSONDecode) ~= "function" then
			error("HttpService unavailable", 0)
		end
		return service:JSONDecode(text)
	end)
	if ok and type(value) == "table" then
		return value
	end
	return nil
end

local function readTriple(value)
	if type(value) ~= "table" then
		return nil
	end
	local x, y, z = value[1], value[2], value[3]
	if not isFiniteNumber(x) or not isFiniteNumber(y) or not isFiniteNumber(z) then
		return nil
	end
	return x, y, z
end

function AI_MapMemory.Load(raw, sourceName)
	if type(raw) ~= "string" then
		return nil, "invalid map: raw data is not a string"
	end
	local byteLength = #raw
	if byteLength < 8 then
		return nil, "invalid map: file too short"
	end

	local buf = bufferFromstring(raw)
	local headerLength = bufferReadu32(buf, 0)
	if headerLength < 2 or headerLength > MAX_HEADER_BYTES or 4 + headerLength > byteLength then
		return nil, "invalid map: header length out of range"
	end

	local headerText = bufferReadstring(buf, 4, headerLength)
	local header = jsonDecode(headerText)
	if header == nil then
		return nil, "invalid map: header JSON did not decode"
	end

	local name = trimName(header.name)
	if name == nil or #name > MAX_NAME_LENGTH or name:find("[%c]") then
		return nil, "invalid map: header name missing or invalid"
	end

	local nn = header.nn
	if not isInteger(nn) or nn < 1 or nn > MAX_NODES then
		return nil, "invalid map: node count out of range"
	end
	nn = math.floor(nn)

	local dim = header.dim
	if type(dim) ~= "table" then
		return nil, "invalid map: grid dimensions missing"
	end
	local dimX, dimY, dimZ = dim[1], dim[2], dim[3]
	if not isInteger(dimX) or not isInteger(dimY) or not isInteger(dimZ)
		or dimX < 1 or dimY < 1 or dimZ < 1
		or dimX > MAX_DIMENSION or dimY > MAX_DIMENSION or dimZ > MAX_DIMENSION then
		return nil, "invalid map: grid dimensions out of range"
	end
	dimX, dimY, dimZ = math.floor(dimX), math.floor(dimY), math.floor(dimZ)
	local gridCells = dimX * dimY * dimZ
	if not isInteger(gridCells) or gridCells > MAX_GRID_CELLS then
		return nil, "invalid map: grid cell count out of range"
	end

	local originX, originY, originZ = readTriple(header.origin)
	local primaryX, primaryY, primaryZ = readTriple(header.primary)
	local rightX, rightY, rightZ = readTriple(header.right)
	if originX == nil then
		return nil, "invalid map: header origin invalid"
	end
	if primaryX == nil then
		return nil, "invalid map: header primary invalid"
	end
	if rightX == nil then
		return nil, "invalid map: header right axis invalid"
	end
	local rightFlat = math.sqrt(rightX * rightX + rightZ * rightZ)
	if rightFlat <= 1e-6 then
		return nil, "invalid map: header right axis is vertical"
	end

	local posOffset = 4 + headerLength
	local nxtOffset = posOffset + nn * 12
	local distOffset = nxtOffset + nn * nn * 2
	local gridOffset = distOffset + nn * nn * 2
	local expectedBytes = gridOffset + gridCells * 2
	if expectedBytes ~= byteLength then
		return nil, string.format("invalid map: byte length %d does not match layout %d", byteLength, expectedBytes)
	end

	local positions = table.create(nn)
	for index = 0, nn - 1 do
		local offset = posOffset + index * 12
		local x = bufferReadf32(buf, offset)
		local y = bufferReadf32(buf, offset + 4)
		local z = bufferReadf32(buf, offset + 8)
		if not isFiniteNumber(x) or not isFiniteNumber(y) or not isFiniteNumber(z) then
			return nil, "invalid map: non-finite node position at node " .. index
		end
		positions[index + 1] = Vector3.new(x, y, z)
	end

	for from = 0, nn - 1 do
		local nxtRow = nxtOffset + from * nn * 2
		local distRow = distOffset + from * nn * 2
		for to = 0, nn - 1 do
			local cell = to * 2
			local distanceRaw = bufferReadu16(buf, distRow + cell)
			local nextHop = bufferReadi16(buf, nxtRow + cell)
			if from == to then
				if distanceRaw ~= 0 then
					return nil, "invalid map: diagonal distance nonzero at node " .. from
				end
				if nextHop ~= from and nextHop ~= -1 then
					return nil, "invalid map: diagonal next-hop invalid at node " .. from
				end
			elseif distanceRaw == 0 then
				return nil, string.format("invalid map: zero distance off-diagonal at %d,%d", from, to)
			elseif distanceRaw == UNREACHABLE_FFFF or distanceRaw == UNREACHABLE_RAW then
				if nextHop ~= from and nextHop ~= -1 then
					return nil, string.format("invalid map: unreachable next-hop invalid at %d,%d", from, to)
				end
			elseif distanceRaw > UNREACHABLE_RAW then
				return nil, string.format("invalid map: distance raw out of range at %d,%d", from, to)
			elseif nextHop < 0 or nextHop >= nn or nextHop == from then
				return nil, string.format("invalid map: next-hop out of range at %d,%d", from, to)
			end
		end
	end

	for index = 0, gridCells - 1 do
		local cellNode = bufferReadi16(buf, gridOffset + index * 2)
		if cellNode < -1 or cellNode >= nn then
			return nil, "invalid map: grid cell out of range at index " .. index
		end
	end

	local map = {
		Kind = MAP_TAG,
		Name = name,
		Source = type(sourceName) == "string" and sourceName or nil,
		NodeCount = nn,
		Dim = { dimX, dimY, dimZ },
		DimX = dimX,
		DimY = dimY,
		DimZ = dimZ,
		GridCells = gridCells,
		Origin = Vector3.new(originX, originY, originZ),
		Primary = Vector3.new(primaryX, primaryY, primaryZ),
		Right = Vector3.new(rightX, rightY, rightZ),
		RightFlat = Vector3.new(rightX / rightFlat, 0, rightZ / rightFlat),
		Buffer = buf,
		ByteLength = byteLength,
		HeaderLength = headerLength,
		_positions = positions,
		_posOffset = posOffset,
		_nxtOffset = nxtOffset,
		_distOffset = distOffset,
		_gridOffset = gridOffset,
	}
	return map
end

-- Cache / storage --------------------------------------------------------------

local cache = {}

local function cacheFind(key)
	if key == nil then
		return nil
	end
	for index = #cache, 1, -1 do
		local entry = cache[index]
		if entry.Key == key then
			if index ~= #cache then
				table.remove(cache, index)
				cache[#cache + 1] = entry
			end
			return entry.Map
		end
	end
	return nil
end

local function cacheInsert(key, map)
	if key == nil then
		return
	end
	local nameKey = normalizeKey(map.Name)
	for index = #cache, 1, -1 do
		local entry = cache[index]
		if entry.Key == key or entry.NameKey == key or (nameKey ~= nil and entry.NameKey == nameKey) then
			table.remove(cache, index)
		end
	end
	cache[#cache + 1] = { Key = key, NameKey = nameKey, Map = map }
	local limit = AI_MapMemory.CacheLimit
	if not isInteger(limit) or limit < 1 then
		limit = 1
	end
	while #cache > limit do
		table.remove(cache, 1)
	end
end

function AI_MapMemory.CacheSize()
	return #cache
end

function AI_MapMemory.Forget(name)
	if name == nil then
		local count = #cache
		for index = count, 1, -1 do
			cache[index] = nil
		end
		return count > 0
	end
	local requested = tostring(name)
	local key = normalizeKey(requested)
	local clean = sanitizeMapName(requested)
	if clean ~= nil then
		key = normalizeKey(clean) or key
	end
	if key == nil then
		return false
	end
	local removed = false
	for index = #cache, 1, -1 do
		local entry = cache[index]
		if entry.Key == key or entry.NameKey == key then
			table.remove(cache, index)
			removed = true
		end
	end
	return removed
end

local function joinRoot(root, leaf)
	if type(root) ~= "string" or root == "" then
		return leaf
	end
	local tail = root:sub(-1)
	if tail == "/" or tail == "\\" then
		return root .. leaf
	end
	return root .. "/" .. leaf
end

local function baseName(path)
	local text = tostring(path)
	return text:match("([^/\\]+)$") or text
end

local function candidateFiles(name)
	local list, seen = {}, {}
	local function add(file)
		if file ~= nil and file ~= "" and seen[file] == nil then
			seen[file] = true
			list[#list + 1] = file
		end
	end
	add(name .. ".bin")
	add((name:gsub("%s+", "_")) .. ".bin")
	add((name:gsub("_", " ")) .. ".bin")
	local collapsed = name:gsub("%s+", " ")
	if collapsed ~= name then
		add((collapsed:gsub("%s+", "_")) .. ".bin")
	end
	return list
end

local function findMapFile(name)
	local roots = AI_MapMemory.StorageRoots
	if type(roots) ~= "table" then
		return nil
	end
	local candidates = candidateFiles(name)
	local normalized = normalizeKey(name)
	local hasIsFile = type(isfile) == "function"
	if hasIsFile then
		for _, root in ipairs(roots) do
			if type(root) == "string" then
				for _, file in ipairs(candidates) do
					local path = joinRoot(root, file)
					local ok, exists = pcall(isfile, path)
					if ok and exists == true then
						return path
					end
				end
			end
		end
	end
	if type(listfiles) == "function" then
		for _, root in ipairs(roots) do
			if type(root) == "string" then
				local ok, files = pcall(listfiles, root)
				if ok and type(files) == "table" then
					for _, path in ipairs(files) do
						if type(path) == "string" then
							local file = baseName(path)
							if string.lower(file):sub(-4) == ".bin" then
								local stem = file:sub(1, -5)
								if string.lower(stem) == string.lower(name)
									or (normalized ~= nil and normalizeKey(stem) == normalized) then
									return path
								end
							end
						end
					end
				end
			end
		end
	end
	if not hasIsFile and type(listfiles) ~= "function" and type(readfile) == "function" then
		for _, root in ipairs(roots) do
			if type(root) == "string" then
				for _, file in ipairs(candidates) do
					local path = joinRoot(root, file)
					local ok, data = pcall(readfile, path)
					if ok and type(data) == "string" and #data > 0 then
						return path
					end
				end
			end
		end
	end
	return nil
end

function AI_MapMemory.ListAvailable()
	if type(listfiles) ~= "function" then
		return {}
	end
	local roots = AI_MapMemory.StorageRoots
	if type(roots) ~= "table" then
		return {}
	end
	local seen, names = {}, {}
	for _, root in ipairs(roots) do
		if type(root) == "string" then
			local ok, files = pcall(listfiles, root)
			if ok and type(files) == "table" then
				for _, path in ipairs(files) do
					if type(path) == "string" then
						local file = baseName(path)
						if string.lower(file):sub(-4) == ".bin" then
							local stem = file:sub(1, -5)
							local display = stem:gsub("_", " ")
							local key = normalizeKey(display)
							if key ~= nil and key ~= "brain" and seen[key] == nil then
								seen[key] = true
								names[#names + 1] = display
							end
						end
					end
				end
			end
		end
	end
	table.sort(names, function(a, b)
		return string.lower(a) < string.lower(b)
	end)
	return names
end

function AI_MapMemory.LoadNamed(name)
	local clean = sanitizeMapName(name)
	if clean == nil then
		return nil, "invalid map name"
	end
	local key = normalizeKey(clean)
	local cached = cacheFind(key)
	if cached ~= nil then
		return cached
	end
	local path = findMapFile(clean)
	if path == nil then
		return nil, "map file not found: " .. clean
	end
	if type(readfile) ~= "function" then
		return nil, "map readfile unavailable"
	end
	local ok, raw = pcall(readfile, path)
	if not ok or type(raw) ~= "string" then
		return nil, "map read failed: " .. path
	end
	local map, err = AI_MapMemory.Load(raw, path)
	if map == nil then
		return nil, err
	end
	map.Path = path
	cacheInsert(key, map)
	return map
end

-- Graph queries ----------------------------------------------------------------

local function checkNode(map, nodeId)
	if type(nodeId) ~= "number" or not isInteger(nodeId) then
		return nil
	end
	if nodeId < 0 or nodeId >= map.NodeCount then
		return nil
	end
	return math.floor(nodeId)
end

function AI_MapMemory.GetNodePosition(map, nodeId)
	if not isMap(map) then
		return nil
	end
	local id = checkNode(map, nodeId)
	if id == nil then
		return nil
	end
	return map._positions[id + 1]
end

function AI_MapMemory.NodeAt(map, position)
	if not isMap(map) then
		return -1
	end
	local pos = readVector(position)
	if pos == nil then
		return -1
	end
	local x = math.floor(pos.X)
	local y = math.floor(pos.Y + 0.3)
	local z = math.floor(pos.Z)
	if x < 0 or y < 0 or z < 0 or x >= map.DimX or y >= map.DimY or z >= map.DimZ then
		return -1
	end
	local index = (x * map.DimY + y) * map.DimZ + z
	return bufferReadi16(map.Buffer, map._gridOffset + index * 2)
end

function AI_MapMemory.NearestNode(map, position, maxDistance)
	if not isMap(map) then
		return -1
	end
	local pos = readVector(position)
	if pos == nil then
		return -1
	end
	local maxSq = math.huge
	if maxDistance ~= nil then
		if not isFiniteNumber(maxDistance) or maxDistance < 0 then
			return -1
		end
		maxSq = maxDistance * maxDistance
	end
	local positions = map._positions
	local bestIndex, bestSq = -1, maxSq
	for index = 1, map.NodeCount do
		local node = positions[index]
		local dx, dy, dz = node.X - pos.X, node.Y - pos.Y, node.Z - pos.Z
		local distSq = dx * dx + dy * dy + dz * dz
		if distSq <= bestSq and (bestIndex < 0 or distSq < bestSq) then
			bestIndex, bestSq = index, distSq
		end
	end
	if bestIndex < 0 then
		return -1
	end
	return bestIndex - 1
end

function AI_MapMemory.NextNode(map, from, to)
	if not isMap(map) then
		return -1
	end
	local fromId, toId = checkNode(map, from), checkNode(map, to)
	if fromId == nil or toId == nil then
		return -1
	end
	if fromId == toId then
		return fromId
	end
	local count = map.NodeCount
	local distanceRaw = bufferReadu16(map.Buffer, map._distOffset + (fromId * count + toId) * 2)
	if distanceRaw == 0 or distanceRaw >= UNREACHABLE_RAW then
		return -1
	end
	local nextHop = bufferReadi16(map.Buffer, map._nxtOffset + (fromId * count + toId) * 2)
	if nextHop < 0 or nextHop >= count or nextHop == fromId then
		return -1
	end
	return nextHop
end

function AI_MapMemory.DistanceStuds(map, from, to)
	if not isMap(map) then
		return nil
	end
	local fromId, toId = checkNode(map, from), checkNode(map, to)
	if fromId == nil or toId == nil then
		return nil
	end
	if fromId == toId then
		return 0
	end
	local distanceRaw = bufferReadu16(map.Buffer, map._distOffset + (fromId * map.NodeCount + toId) * 2)
	if distanceRaw == 0 or distanceRaw >= UNREACHABLE_RAW then
		return nil
	end
	return distanceRaw / 50
end

function AI_MapMemory.IsReachable(map, from, to)
	return AI_MapMemory.DistanceStuds(map, from, to) ~= nil
end

function AI_MapMemory.ShortestPath(map, from, to)
	if not isMap(map) then
		return nil, "invalid map"
	end
	local fromId, toId = checkNode(map, from), checkNode(map, to)
	if fromId == nil or toId == nil then
		return nil, "invalid node id"
	end
	if fromId == toId then
		return { fromId }, 0
	end
	local total = AI_MapMemory.DistanceStuds(map, fromId, toId)
	if total == nil then
		return nil, "unreachable"
	end
	local path = { fromId }
	local current = fromId
	for _ = 1, map.NodeCount do
		local nextHop = AI_MapMemory.NextNode(map, current, toId)
		if nextHop < 0 then
			return nil, "broken next-hop chain"
		end
		path[#path + 1] = nextHop
		if nextHop == toId then
			return path, total
		end
		current = nextHop
	end
	return nil, "next-hop cycle"
end

-- Route planning (local map coordinates) ---------------------------------------

local function resolveSnapDistance(options, fallback)
	local snap = nil
	if type(options) == "table" then
		snap = options.SnapDistance
	end
	if snap == nil then
		snap = fallback
	end
	if snap == false then
		return false
	end
	if not isFiniteNumber(snap) or snap < 0 then
		return nil
	end
	return snap
end

local function resolveEndpoint(map, value, snapDistance)
	if type(value) == "number" then
		local pos = AI_MapMemory.GetNodePosition(map, value)
		if pos == nil then
			return nil, nil, "invalid node id " .. tostring(value)
		end
		return pos, math.floor(value), nil
	end
	local pos = readVector(value)
	if pos == nil then
		return nil, nil, "invalid position"
	end
	local node = AI_MapMemory.NodeAt(map, pos)
	if node < 0 and snapDistance ~= false then
		node = AI_MapMemory.NearestNode(map, pos, snapDistance)
	end
	if node < 0 then
		return nil, nil, "no graph node within snap distance"
	end
	return pos, node, nil
end

function AI_MapMemory.PlanRoute(map, from, to, options)
	if not isMap(map) then
		return nil, "invalid map"
	end
	if options ~= nil and type(options) ~= "table" then
		return nil, "invalid options"
	end
	local snapDistance = resolveSnapDistance(options, AI_MapMemory.DefaultSnapDistance)
	if snapDistance == nil then
		return nil, "invalid SnapDistance"
	end
	local startPos, fromNode, startErr = resolveEndpoint(map, from, snapDistance)
	if startPos == nil then
		return nil, "start: " .. tostring(startErr)
	end
	local goalPos, toNode, goalErr = resolveEndpoint(map, to, snapDistance)
	if goalPos == nil then
		return nil, "goal: " .. tostring(goalErr)
	end
	local path, totalOrErr = AI_MapMemory.ShortestPath(map, fromNode, toNode)
	if path == nil then
		return nil, tostring(totalOrErr)
	end
	local waypoints = table.create(#path)
	for index, nodeId in ipairs(path) do
		waypoints[index] = map._positions[nodeId + 1]
	end
	return {
		Valid = true,
		World = false,
		Map = map,
		MapName = map.Name,
		FromNode = fromNode,
		ToNode = toNode,
		Nodes = path,
		Waypoints = waypoints,
		StartPosition = startPos,
		GoalPosition = goalPos,
		FromNodePosition = map._positions[fromNode + 1],
		ToNodePosition = map._positions[toNode + 1],
		Distance = totalOrErr,
		Hops = #path - 1,
		Direct = fromNode == toNode,
	}, nil
end

-- Map placement binding --------------------------------------------------------

local function resolveFrame(target, depth)
	if target == nil or (depth or 0) > 3 then
		return nil
	end
	local okFrame, frame = pcall(function() return target.CFrame end)
	if okFrame and frame ~= nil then
		return frame
	end
	local okSelf, pos, right, up = pcall(function()
		return target.Position, target.RightVector, target.UpVector
	end)
	if okSelf and pos ~= nil and right ~= nil and up ~= nil then
		return target
	end
	local okChild, child = pcall(function() return target:FindFirstChild("Primary") end)
	if okChild and child ~= nil and child ~= target then
		return resolveFrame(child, (depth or 0) + 1)
	end
	return nil
end

function AI_MapMemory.Bind(map, primary)
	if not isMap(map) then
		return nil, "invalid map"
	end
	local frame = resolveFrame(primary, 0)
	if frame == nil then
		return nil, "missing map primary"
	end
	local ok, pos, right, up = pcall(function()
		return frame.Position, frame.RightVector, frame.UpVector
	end)
	if not ok then
		return nil, "invalid map primary frame"
	end
	local posV, rightV, upV = readVector(pos), readVector(right), readVector(up)
	if posV == nil or rightV == nil or upV == nil then
		return nil, "invalid map primary frame"
	end
	if math.abs(upV.Y) < MIN_UP_Y then
		return nil, "tilted map placement"
	end
	local rightMag = math.sqrt(rightV.X * rightV.X + rightV.Z * rightV.Z)
	if rightMag <= 1e-6 then
		return nil, "degenerate map primary right vector"
	end
	local bx, bz = rightV.X / rightMag, rightV.Z / rightMag
	local headerRight = map.RightFlat
	local ax, az = headerRight.X, headerRight.Z
	local headerMag = math.sqrt(ax * ax + az * az)
	if headerMag <= 1e-6 then
		return nil, "degenerate map header right axis"
	end
	ax, az = ax / headerMag, az / headerMag
	local cs = ax * bx + az * bz
	local sn = bx * az - bz * ax
	local length = math.sqrt(cs * cs + sn * sn)
	if length <= 1e-6 then
		return nil, "degenerate map rotation"
	end
	cs, sn = cs / length, sn / length
	local delta = map.Origin - map.Primary
	local rotX = delta.X * cs + delta.Z * sn
	local rotZ = delta.Z * cs - delta.X * sn
	local org = posV + Vector3.new(rotX, delta.Y, rotZ)
	return {
		Kind = BINDING_TAG,
		Map = map,
		Name = map.Name,
		Frame = frame,
		Position = posV,
		Org = org,
		Cs = cs,
		Sn = sn,
		Yaw = math.atan2(sn, cs),
		Right = Vector3.new(bx, 0, bz),
		HeaderRight = Vector3.new(ax, 0, az),
		Origin = map.Origin,
		Primary = map.Primary,
	}, nil
end

function AI_MapMemory.LocalToWorld(binding, vector)
	if not isBinding(binding) then
		return nil
	end
	local v = readVector(vector)
	if v == nil then
		return nil
	end
	local cs, sn, org = binding.Cs, binding.Sn, binding.Org
	return Vector3.new(
		org.X + v.X * cs + v.Z * sn,
		org.Y + v.Y,
		org.Z + v.Z * cs - v.X * sn
	)
end

function AI_MapMemory.WorldToLocal(binding, vector)
	if not isBinding(binding) then
		return nil
	end
	local v = readVector(vector)
	if v == nil then
		return nil
	end
	local cs, sn, org = binding.Cs, binding.Sn, binding.Org
	local dx, dy, dz = v.X - org.X, v.Y - org.Y, v.Z - org.Z
	return Vector3.new(
		dx * cs - dz * sn,
		dy,
		dz * cs + dx * sn
	)
end

function AI_MapMemory.NodeWorldPosition(binding, nodeId)
	if not isBinding(binding) then
		return nil
	end
	local pos = AI_MapMemory.GetNodePosition(binding.Map, nodeId)
	if pos == nil then
		return nil
	end
	return AI_MapMemory.LocalToWorld(binding, pos)
end

function AI_MapMemory.WorldToNode(binding, worldPosition)
	if not isBinding(binding) then
		return -1
	end
	local localPos = AI_MapMemory.WorldToLocal(binding, worldPosition)
	if localPos == nil then
		return -1
	end
	return AI_MapMemory.NodeAt(binding.Map, localPos)
end

function AI_MapMemory.PlanWorldRoute(binding, fromWorld, toWorld, options)
	if not isBinding(binding) then
		return nil, "invalid map binding"
	end
	local fromV, toV = readVector(fromWorld), readVector(toWorld)
	if fromV == nil then
		return nil, "start: invalid world position"
	end
	if toV == nil then
		return nil, "goal: invalid world position"
	end
	local localFrom = AI_MapMemory.WorldToLocal(binding, fromV)
	local localTo = AI_MapMemory.WorldToLocal(binding, toV)
	local localRoute, err = AI_MapMemory.PlanRoute(binding.Map, localFrom, localTo, options)
	if localRoute == nil then
		return nil, err
	end
	local worldWaypoints = table.create(#localRoute.Waypoints)
	for index, point in ipairs(localRoute.Waypoints) do
		worldWaypoints[index] = AI_MapMemory.LocalToWorld(binding, point)
	end
	return {
		Valid = true,
		World = true,
		Map = binding.Map,
		MapName = binding.Map.Name,
		Binding = binding,
		FromNode = localRoute.FromNode,
		ToNode = localRoute.ToNode,
		Nodes = localRoute.Nodes,
		Waypoints = worldWaypoints,
		LocalWaypoints = localRoute.Waypoints,
		StartPosition = fromV,
		GoalPosition = toV,
		LocalStartPosition = localRoute.StartPosition,
		LocalGoalPosition = localRoute.GoalPosition,
		FromNodePosition = localRoute.FromNodePosition,
		ToNodePosition = localRoute.ToNodePosition,
		FromNodeWorldPosition = AI_MapMemory.LocalToWorld(binding, localRoute.FromNodePosition),
		ToNodeWorldPosition = AI_MapMemory.LocalToWorld(binding, localRoute.ToNodePosition),
		Distance = localRoute.Distance,
		Hops = localRoute.Hops,
		Direct = localRoute.Direct,
	}, nil
end

-- Metrics / derived tactical profiles -----------------------------------------

function AI_MapMemory.GetMetrics(map)
	if not isMap(map) then
		return nil, "invalid map"
	end
	if map.Metrics ~= nil then
		return map.Metrics
	end
	local n = map.NodeCount
	local positions = map._positions
	local first = positions[1]
	local minX, maxX = first.X, first.X
	local minY, maxY = first.Y, first.Y
	local minZ, maxZ = first.Z, first.Z
	local sumY = 0
	local levels, levelCount = {}, 0
	for index = 1, n do
		local p = positions[index]
		if p.X < minX then
			minX = p.X
		elseif p.X > maxX then
			maxX = p.X
		end
		if p.Y < minY then
			minY = p.Y
		elseif p.Y > maxY then
			maxY = p.Y
		end
		if p.Z < minZ then
			minZ = p.Z
		elseif p.Z > maxZ then
			maxZ = p.Z
		end
		sumY += p.Y
		local level = math.floor(p.Y / 4)
		if levels[level] == nil then
			levels[level] = true
			levelCount += 1
		end
	end
	local meanY = sumY / n
	local variance = 0
	for index = 1, n do
		local dy = positions[index].Y - meanY
		variance += dy * dy
	end
	variance /= n

	local buf = map.Buffer
	local distBase = map._distOffset
	local reachablePairs, unreachablePairs = 0, 0
	local maxRaw, sumRaw = 0, 0
	local minLinkSum, minLinkMax = 0, 0
	for from = 0, n - 1 do
		local row = distBase + from * n * 2
		local rowMin = nil
		for to = 0, n - 1 do
			if from ~= to then
				local raw = bufferReadu16(buf, row + to * 2)
				if raw == 0 or raw >= UNREACHABLE_RAW then
					unreachablePairs += 1
				else
					reachablePairs += 1
					sumRaw += raw
					if raw > maxRaw then
						maxRaw = raw
					end
					if rowMin == nil or raw < rowMin then
						rowMin = raw
					end
				end
			end
		end
		if rowMin ~= nil then
			minLinkSum += rowMin
			if rowMin > minLinkMax then
				minLinkMax = rowMin
			end
		end
	end

	local spanX, spanY, spanZ = maxX - minX, maxY - minY, maxZ - minZ
	local horizontalSpan = math.sqrt(spanX * spanX + spanZ * spanZ)
	local totalPairs = n * (n - 1)
	local metrics = {
		Name = map.Name,
		NodeCount = n,
		DimX = map.DimX,
		DimY = map.DimY,
		DimZ = map.DimZ,
		GridCells = map.GridCells,
		MinX = minX, MaxX = maxX, MinY = minY, MaxY = maxY, MinZ = minZ, MaxZ = maxZ,
		SpanX = spanX, SpanY = spanY, SpanZ = spanZ,
		MeanY = meanY, StdY = math.sqrt(variance), Levels = levelCount,
		HorizontalSpan = horizontalSpan,
		HorizontalMax = math.max(spanX, spanZ),
		HeightRatio = spanY / math.max(horizontalSpan, 1),
		GraphMaxStuds = maxRaw / 50,
		GraphMeanStuds = reachablePairs > 0 and (sumRaw / reachablePairs / 50) or 0,
		ReachablePairs = reachablePairs,
		UnreachablePairs = unreachablePairs,
		UnreachableFraction = totalPairs > 0 and (unreachablePairs / totalPairs) or 0,
		MinLinkMeanStuds = n > 0 and (minLinkSum / n / 50) or 0,
		MinLinkMaxStuds = minLinkMax / 50,
		WalkableRatio = n / map.GridCells,
	}
	map.Metrics = metrics
	return metrics
end

local function readMetric(metrics, key)
	local value = metrics[key]
	if not isFiniteNumber(value) then
		return nil
	end
	return value
end

function AI_MapMemory.DeriveProfile(input)
	if isMap(input) then
		if input.DerivedProfile ~= nil then
			return input.DerivedProfile
		end
		local metrics = AI_MapMemory.GetMetrics(input)
		if metrics == nil then
			return nil, "invalid map"
		end
		local profile, err = AI_MapMemory.DeriveProfile(metrics)
		if profile == nil then
			return nil, err
		end
		input.DerivedProfile = profile
		return profile
	end
	if type(input) ~= "table" then
		return nil, "invalid metrics"
	end
	local horizontalSpan = readMetric(input, "HorizontalSpan")
	local spanY = readMetric(input, "SpanY")
	local levels = readMetric(input, "Levels")
	local graphMaxStuds = readMetric(input, "GraphMaxStuds")
	if horizontalSpan == nil or spanY == nil or levels == nil or graphMaxStuds == nil then
		return nil, "invalid metrics"
	end
	local horizontal = math.max(horizontalSpan, 1)
	local sight = clamp(horizontal * 0.4, 28, 140)
	local flank = clamp(graphMaxStuds * 0.12, 18, 56)
	local verticality = clamp(0.08 + 3 * (math.max(spanY, 0) / horizontal) + 0.02 * (math.max(levels, 1) - 1), 0.05, 0.95)
	local jiggle = clamp(2.0 - 1.3 * (sight / 140), 0.6, 1.8)
	local closeQuarters = clamp(1.1 - sight / 140, 0.1, 0.9)
	local slide = clamp(0.35 + flank / 90, 0.25, 0.85)
	local cover = clamp(1.0 - sight / 160, 0.2, 0.8)
	return {
		VerticalityWeight = verticality,
		FlankRadius = flank,
		JigglePeekFrequency = jiggle,
		SlidePushAggression = slide,
		CoverDensity = cover,
		SightlineLength = sight,
		CloseQuartersWeight = closeQuarters,
	}
end

function AI_MapMemory.ResolveProfile(map, nameOverride)
	if not isMap(map) then
		return nil, "error", "Default", "invalid map"
	end
	local rawName = nameOverride
	if rawName == nil then
		rawName = map.Name
	end
	local resolved = resolveConfigMapName(rawName)
	if resolved ~= "Default" then
		local profile = getConfigProfile(resolved)
		if profile ~= nil then
			return profile, "config", resolved, nil
		end
	end
	local derived, err = AI_MapMemory.DeriveProfile(map)
	if derived == nil then
		return nil, "derived", resolved, err or "derived profile failed"
	end
	return derived, "derived", resolved, nil
end

function AI_MapMemory.GetProfile(map, nameOverride)
	local profile = AI_MapMemory.ResolveProfile(map, nameOverride)
	return profile
end

-- Workspace map detection / tracker --------------------------------------------

function AI_MapMemory.IsMapModel(model)
	if model == nil then
		return false
	end
	local modelType = type(model)
	if modelType == "string" or modelType == "number" or modelType == "boolean" or modelType == "function" then
		return false
	end
	local ok, spawns, extra, primary = pcall(function()
		return model:FindFirstChild("Spawns"), model:FindFirstChild("Extra"), model:FindFirstChild("Primary")
	end)
	return ok and spawns ~= nil and extra ~= nil and primary ~= nil
end

function AI_MapMemory.FindActiveMap(container)
	local root = container
	if root == nil then
		root = workspace
	end
	if root == nil then
		return nil
	end
	local ok, children = pcall(function() return root:GetChildren() end)
	if not ok or type(children) ~= "table" then
		return nil
	end
	for _, model in ipairs(children) do
		if AI_MapMemory.IsMapModel(model) then
			local okInfo, name, primary = pcall(function()
				return model.Name, model:FindFirstChild("Primary")
			end)
			local modelName = okInfo and type(name) == "string" and name or nil
			local primaryPart = okInfo and primary or nil
			return model, modelName, primaryPart
		end
	end
	return nil
end

local function copyOptionsWithDefaults(options, snapDistance)
	local result = {}
	if type(options) == "table" then
		for key, value in pairs(options) do
			result[key] = value
		end
	end
	if result.SnapDistance == nil then
		result.SnapDistance = snapDistance
	end
	return result
end

function AI_MapMemory.CreateTracker(options)
	local opts = type(options) == "table" and options or {}
	local refreshInterval = opts.RefreshInterval
	if not isFiniteNumber(refreshInterval) or refreshInterval < 0 then
		refreshInterval = 1.0
	end
	local snapDistance = opts.SnapDistance
	if snapDistance == nil then
		snapDistance = AI_MapMemory.DefaultSnapDistance
	end
	if snapDistance ~= false and (not isFiniteNumber(snapDistance) or snapDistance < 0) then
		snapDistance = AI_MapMemory.DefaultSnapDistance
	end
	local profileName = type(opts.ProfileName) == "string" and opts.ProfileName or nil
	local explicitName = nil
	if opts.Name ~= nil then
		explicitName = sanitizeMapName(opts.Name)
	end
	local workspaceRef = opts.Workspace
	local nowFn = type(opts.Now) == "function" and opts.Now or function() return os.clock() end

	local tracker = {
		Phase = "idle",
		Map = nil,
		MapName = nil,
		Model = nil,
		Binding = nil,
		Profile = nil,
		ProfileSource = nil,
		ProfileResolvedName = nil,
		DerivedProfile = nil,
		Metrics = nil,
		Error = nil,
		RefreshCount = 0,
		RefreshInterval = refreshInterval,
		Destroyed = false,
	}
	local lastRefresh = -math.huge

	local function clearMapState(phase, err)
		tracker.Phase = phase
		tracker.Map = nil
		tracker.Binding = nil
		tracker.Profile = nil
		tracker.ProfileSource = nil
		tracker.ProfileResolvedName = nil
		tracker.DerivedProfile = nil
		tracker.Metrics = nil
		tracker.Error = err
	end

	local function matchModel(container, wantedName)
		if wantedName == nil then
			local model, name, primary = AI_MapMemory.FindActiveMap(container)
			return model, name, primary
		end
		local wantedKey = normalizeKey(wantedName)
		local ok, children = pcall(function() return container:GetChildren() end)
		if not ok or type(children) ~= "table" then
			return nil, nil, nil
		end
		for _, child in ipairs(children) do
			if AI_MapMemory.IsMapModel(child) then
				local okName, childName = pcall(function() return child.Name end)
				if okName and normalizeKey(childName) == wantedKey then
					local okPrimary, primary = pcall(function() return child:FindFirstChild("Primary") end)
					return child, childName, okPrimary and primary or nil
				end
			end
		end
		return nil, nil, nil
	end

	function tracker.Refresh(force)
		if tracker.Destroyed then
			return tracker
		end
		local now = nowFn()
		if not isFiniteNumber(now) then
			now = 0
		end
		if not force and now - lastRefresh < refreshInterval then
			return tracker
		end
		lastRefresh = now
		tracker.RefreshCount += 1

		local container = workspaceRef
		if container == nil then
			container = workspace
		end
		if container == nil then
			tracker.Model, tracker.MapName = nil, explicitName
			clearMapState("idle", nil)
			return tracker
		end
		local model, modelName, primaryPart = matchModel(container, explicitName)
		if model == nil then
			tracker.Model, tracker.MapName = nil, explicitName
			clearMapState("idle", nil)
			return tracker
		end
		if type(modelName) ~= "string" or modelName == "" then
			if explicitName ~= nil then
				modelName = explicitName
			else
				tracker.Model, tracker.MapName = model, nil
				clearMapState("error", "map model has no name")
				return tracker
			end
		end

		local modelChanged = tracker.Model ~= model or tracker.MapName ~= modelName
		tracker.Model, tracker.MapName = model, modelName
		local map = tracker.Map
		if modelChanged or map == nil then
			local loadErr
			map, loadErr = AI_MapMemory.LoadNamed(modelName)
			if map == nil then
				local phase = "error"
				if type(loadErr) == "string" and loadErr:find("not found", 1, true) then
					phase = "missing"
				end
				clearMapState(phase, loadErr or "map load failed")
				tracker.MapName = modelName
				return tracker
			end
			tracker.Map = map
		end

		if primaryPart == nil then
			local okPrimary, found = pcall(function() return model:FindFirstChild("Primary") end)
			primaryPart = okPrimary and found or nil
		end
		local binding, bindErr = AI_MapMemory.Bind(map, primaryPart)
		tracker.Binding = binding
		tracker.Metrics = AI_MapMemory.GetMetrics(map)
		tracker.DerivedProfile = AI_MapMemory.DeriveProfile(map)
		local profile, source, resolvedName, profileErr = AI_MapMemory.ResolveProfile(map, profileName or modelName)
		tracker.Profile = profile
		tracker.ProfileSource = source
		tracker.ProfileResolvedName = resolvedName
		if profile == nil then
			tracker.Error = profileErr or "map profile failed"
			tracker.Phase = "error"
			return tracker
		end
		if binding == nil then
			tracker.Error = bindErr or "map binding failed"
			tracker.Phase = (bindErr == "tilted map placement") and "tilted" or "error"
			return tracker
		end
		tracker.Error = nil
		tracker.Phase = "ready"
		return tracker
	end

	function tracker.GetMap()
		return tracker.Map
	end

	function tracker.GetBinding()
		return tracker.Binding
	end

	function tracker.GetProfile()
		return tracker.Profile
	end

	function tracker.GetDerivedProfile()
		return tracker.DerivedProfile
	end

	function tracker.GetPhase()
		return tracker.Phase
	end

	function tracker.GetMetrics()
		return tracker.Metrics
	end

	function tracker.GetState()
		return {
			Phase = tracker.Phase,
			Ready = tracker.Phase == "ready",
			Destroyed = tracker.Destroyed,
			Map = tracker.Map,
			MapName = tracker.MapName,
			Model = tracker.Model,
			Binding = tracker.Binding,
			Profile = tracker.Profile,
			ProfileSource = tracker.ProfileSource,
			ProfileResolvedName = tracker.ProfileResolvedName,
			DerivedProfile = tracker.DerivedProfile,
			Metrics = tracker.Metrics,
			Error = tracker.Error,
			RefreshCount = tracker.RefreshCount,
		}
	end

	function tracker.PlanRoute(fromPos, toPos, routeOptions)
		if tracker.Destroyed or tracker.Map == nil then
			return nil, "no map loaded"
		end
		return AI_MapMemory.PlanRoute(tracker.Map, fromPos, toPos, copyOptionsWithDefaults(routeOptions, snapDistance))
	end

	function tracker.PlanWorldRoute(fromWorld, toWorld, routeOptions)
		if tracker.Destroyed or tracker.Binding == nil then
			return nil, "map not bound"
		end
		return AI_MapMemory.PlanWorldRoute(tracker.Binding, fromWorld, toWorld, copyOptionsWithDefaults(routeOptions, snapDistance))
	end

	function tracker.LocalToWorld(vector)
		if tracker.Destroyed or tracker.Binding == nil then
			return nil
		end
		return AI_MapMemory.LocalToWorld(tracker.Binding, vector)
	end

	function tracker.WorldToLocal(vector)
		if tracker.Destroyed or tracker.Binding == nil then
			return nil
		end
		return AI_MapMemory.WorldToLocal(tracker.Binding, vector)
	end

	function tracker.NodeWorldPosition(nodeId)
		if tracker.Destroyed or tracker.Binding == nil then
			return nil
		end
		return AI_MapMemory.NodeWorldPosition(tracker.Binding, nodeId)
	end

	function tracker.WorldToNode(worldPosition)
		if tracker.Destroyed or tracker.Binding == nil then
			return -1
		end
		return AI_MapMemory.WorldToNode(tracker.Binding, worldPosition)
	end

	function tracker.Destroy()
		if tracker.Destroyed then
			return
		end
		tracker.Destroyed = true
		tracker.Phase = "destroyed"
		tracker.Map = nil
		tracker.Model = nil
		tracker.Binding = nil
		tracker.Profile = nil
		tracker.ProfileSource = nil
		tracker.ProfileResolvedName = nil
		tracker.DerivedProfile = nil
		tracker.Metrics = nil
		tracker.Error = nil
	end

	return tracker
end

-- Exports / aliases ------------------------------------------------------------

AI_MapMemory.newTracker = AI_MapMemory.CreateTracker

return AI_MapMemory
