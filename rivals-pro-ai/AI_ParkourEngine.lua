--[[
	AI_ParkourEngine.lua
	RivalsProAI - Phase 3: slide / slide-cancel / downhill slide, bhop timing
	window, air strafing, crouch-duck, obstacle raycast scan with ledge vault
	(mantle), jiggle-peek bursts, jump-pad discovery + routing, spaced paths
	and a per-NPC 60 Hz controller.

	Place in: ServerScriptService.RivalsProAI.AI_ParkourEngine (ModuleScript)
	Requires: script.Parent.AI_Config, script.Parent.AI_MathAndPhysics

	Conventions:
		- Tuning comes from AI_Config.Tuning (movement block) plus overrides.
		- Effective movement attributes (BaseWalkSpeed, SlideVelocityBoost,
		  SlideDuration, SlideCooldown, BhopJumpWindow) come from the NPC
		  Attribute binding via AI_Config.Bind, clamped to AI_Config bounds.
		- Origin is the NPC root / HumanoidRootPart position unless options
		  provide one.
		- Jiggle-peek sampling, obstacle scans and path spacing are side-effect
		  free; the Controller applies velocity, hip height and walk speed.
]]

local AI_Config = require(script.Parent.AI_Config)
local AI_MathAndPhysics = require(script.Parent.AI_MathAndPhysics)

local AI_ParkourEngine = {}
AI_ParkourEngine.Version = "3.0.0"

local clamp = AI_MathAndPhysics.Clamp
local EPSILON = AI_MathAndPhysics.Epsilon or 1e-6
local TIME_EPSILON = 1e-9
local ZERO = Vector3.new(0, 0, 0)
local UP = Vector3.new(0, 1, 0)
local FORWARD = Vector3.new(0, 0, -1)
local DEFAULT_JUMP_VELOCITY = Vector3.new(0, 50, 0)
local DEFAULT_JUMP_PAD_VELOCITY = Vector3.new(0, 120, 0)

-- States / Actions -------------------------------------------------------------

local States = {
	Stand = "Stand",
	Crouch = "Crouch",
	Duck = "Duck",
	Slide = "Slide",
	SlideCancel = "SlideCancel",
	Airborne = "Airborne",
	Bhop = "Bhop",
	Vault = "Vault",
	JigglePeek = "JigglePeek",
}
AI_ParkourEngine.States = States

local Actions = {
	None = "None",
	Slide = "Slide",
	SlideCancel = "SlideCancel",
	Jump = "Jump",
	Bhop = "Bhop",
	AirStrafe = "AirStrafe",
	Duck = "Duck",
	Vault = "Vault",
	JigglePeek = "JigglePeek",
	JumpPad = "JumpPad",
}
AI_ParkourEngine.Actions = Actions

-- Movement tuning defaults (mirror AI_Config.Tuning) -----------------------------

AI_ParkourEngine.MovementTuningKeys = {
	"SlideHipHeight",
	"StandHipHeight",
	"CrouchHipHeight",
	"SlideCancelPreservedVelocity",
	"DownhillNormalYThreshold",
	"DownhillDotThreshold",
	"DownhillSlideExtension",
	"DownhillVelocityMultiplier",
	"VaultNormalYThreshold",
	"VaultApexVelocity",
	"ObstacleScanInterval",
	"ObstacleScanDistance",
	"AirStrafeAcceleration",
	"AirStrafeMaxSpeed",
	"CrouchDuckDuration",
	"JigglePeekOutDistance",
	"JigglePeekOutTime",
	"JigglePeekReturnTime",
	"JigglePeekBurstMin",
	"JigglePeekBurstMax",
	"JumpPadSearchRadius",
	"PathWaypointSpacing",
}

AI_ParkourEngine.MovementAttributeNames = {
	"BaseWalkSpeed",
	"SlideVelocityBoost",
	"SlideDuration",
	"SlideCooldown",
	"BhopJumpWindow",
}

AI_ParkourEngine.Defaults = {
	SlideHipHeight = 0.45,
	StandHipHeight = 2.0,
	CrouchHipHeight = 1.1,
	SlideCancelPreservedVelocity = 0.92,
	DownhillNormalYThreshold = 0.94,
	DownhillDotThreshold = 0.3,
	DownhillSlideExtension = 0.35,
	DownhillVelocityMultiplier = 1.25,
	VaultNormalYThreshold = 0.35,
	VaultApexVelocity = Vector3.new(26, 38, 26),
	ObstacleScanInterval = 0.05,
	ObstacleScanDistance = 4.5,
	AirStrafeAcceleration = 38,
	AirStrafeMaxSpeed = 54,
	CrouchDuckDuration = 0.22,
	JigglePeekOutDistance = 3.8,
	JigglePeekOutTime = 0.22,
	JigglePeekReturnTime = 0.25,
	JigglePeekBurstMin = 3,
	JigglePeekBurstMax = 5,
	JumpPadSearchRadius = 25,
	PathWaypointSpacing = 3.0,
}

AI_ParkourEngine.MovementAttributeDefaults = {
	BaseWalkSpeed = 20,
	SlideVelocityBoost = 54,
	SlideDuration = 0.45,
	SlideCooldown = 1.15,
	BhopJumpWindow = 0.12,
}

-- Small helpers -----------------------------------------------------------------

local function isFiniteNumber(value)
	return type(value) == "number" and value == value and value ~= math.huge and value ~= -math.huge
end

local function numberOr(value, fallback)
	if isFiniteNumber(value) then
		return value
	end
	local n = tonumber(value)
	if isFiniteNumber(n) then
		return n
	end
	return fallback
end

local function boolOr(value, fallback)
	if type(value) == "boolean" then
		return value
	end
	return fallback
end

local function getAttribute(instance, name)
	if instance == nil then
		return nil
	end
	local ok, value = pcall(function()
		return instance:GetAttribute(name)
	end)
	if ok then
		return value
	end
	return nil
end

local function firstAttribute(instance, names)
	for _, name in ipairs(names) do
		local value = getAttribute(instance, name)
		if value ~= nil then
			return value, name
		end
	end
	return nil, nil
end

local function isA(instance, className)
	if instance == nil then
		return false
	end
	local ok, result = pcall(function()
		return instance:IsA(className)
	end)
	if ok then
		return result == true
	end
	return instance.ClassName == className
end

local function getChildren(instance)
	if instance == nil then
		return {}
	end
	local ok, children = pcall(function()
		return instance:GetChildren()
	end)
	if ok and type(children) == "table" then
		return children
	end
	return {}
end

local function getDescendants(instance)
	if instance == nil then
		return {}
	end
	local ok, descendants = pcall(function()
		return instance:GetDescendants()
	end)
	if ok and type(descendants) == "table" then
		return descendants
	end
	return {}
end

local function findFirstChildDeep(instance, name)
	if instance == nil then
		return nil
	end
	local ok, found = pcall(function()
		return instance:FindFirstChild(name, true)
	end)
	if ok and found ~= nil then
		return found
	end
	return nil
end

local function findFirstChildOfClass(instance, className)
	if instance == nil then
		return nil
	end
	local ok, found = pcall(function()
		return instance:FindFirstChildOfClass(className)
	end)
	if ok and found ~= nil then
		return found
	end
	for _, child in ipairs(getChildren(instance)) do
		if child.ClassName == className or isA(child, className) then
			return child
		end
	end
	return nil
end

local function getParent(instance)
	if instance == nil then
		return nil
	end
	local ok, parent = pcall(function()
		return instance.Parent
	end)
	if ok then
		return parent
	end
	return nil
end

local function isDescendantOf(instance, ancestor)
	if instance == nil or ancestor == nil then
		return false
	end
	local current = instance
	local guard = 0
	while current ~= nil and guard < 128 do
		if current == ancestor then
			return true
		end
		current = getParent(current)
		guard += 1
	end
	return false
end

local function hasTag(instance, tag)
	if instance == nil or type(tag) ~= "string" then
		return false
	end
	local ok, result = pcall(function()
		return instance:HasTag(tag)
	end)
	if ok then
		return result == true
	end
	return false
end

-- Reads a Vector3 property without trusting the Instance to be healthy.
local function readVector(instance, propertyName)
	if instance == nil then
		return nil
	end
	local ok, value = pcall(function()
		return instance[propertyName]
	end)
	if ok and value ~= nil then
		return value
	end
	return nil
end

-- Position of any Part, Attachment, Model or pivot-bearing instance.
function AI_ParkourEngine.GetInstancePosition(instance)
	if instance == nil then
		return nil
	end
	local position = readVector(instance, "WorldPosition")
	if position ~= nil then
		return position
	end
	position = readVector(instance, "Position")
	if position ~= nil then
		return position
	end
	local cframe = readVector(instance, "CFrame")
	if cframe ~= nil and cframe.Position ~= nil then
		return cframe.Position
	end
	local ok, pivot = pcall(function()
		return instance:GetPivot()
	end)
	if ok and pivot ~= nil and pivot.Position ~= nil then
		return pivot.Position
	end
	local primary = readVector(instance, "PrimaryPart")
	if primary ~= nil then
		local primaryPosition = readVector(primary, "Position")
		if primaryPosition ~= nil then
			return primaryPosition
		end
		local primaryCframe = readVector(primary, "CFrame")
		if primaryCframe ~= nil and primaryCframe.Position ~= nil then
			return primaryCframe.Position
		end
	end
	local root = findFirstChildDeep(instance, "HumanoidRootPart")
	if root ~= nil then
		local rootPosition = readVector(root, "Position")
		if rootPosition ~= nil then
			return rootPosition
		end
	end
	return nil
end

local function getHeading(direction, fallback)
	local d = direction or fallback or AI_ParkourEngine.CurrentWishDirection or FORWARD
	local dx, dy, dz
	if type(d) == "table" then
		dx, dy, dz = d.X, d.Y, d.Z
	else
		local ok, x, y, z = pcall(function()
			return d.X, d.Y, d.Z
		end)
		if ok then
			dx, dy, dz = x, y, z
		end
	end
	if not isFiniteNumber(dx) or not isFiniteNumber(dz) then
		local fb = fallback or FORWARD
		local fx, fz
		if type(fb) == "table" then
			fx, fz = fb.X, fb.Z
		else
			local ok, x, _, z = pcall(function()
				return fb.X, fb.Y, fb.Z
			end)
			if ok then
				fx, fz = x, z
			end
		end
		dx, dz = (isFiniteNumber(fx) and fx or FORWARD.X), (isFiniteNumber(fz) and fz or FORWARD.Z)
	end
	local flat = Vector3.new(dx, 0, dz)
	if flat.Magnitude > EPSILON then
		return flat.Unit
	end
	if fallback ~= nil then
		local fb = fallback
		local fx, fz
		if type(fb) == "table" then
			fx, fz = fb.X, fb.Z
		else
			local ok, x, _, z = pcall(function()
				return fb.X, fb.Y, fb.Z
			end)
			if ok then
				fx, fz = x, z
			end
		end
		if isFiniteNumber(fx) and isFiniteNumber(fz) then
			local fbFlat = Vector3.new(fx, 0, fz)
			if fbFlat.Magnitude > EPSILON then
				return fbFlat.Unit
			end
		end
	end
	return FORWARD
end

-- Services, tags and raycast plumbing ---------------------------------------------

local function getService(serviceName)
	if game == nil or type(game.GetService) ~= "function" then
		return nil
	end
	local ok, service = pcall(function()
		return game:GetService(serviceName)
	end)
	if ok then
		return service
	end
	return nil
end

local function getTagged(tagName)
	local service = getService("CollectionService")
	if service == nil then
		return {}
	end
	local ok, tagged = pcall(function()
		return service:GetTagged(tagName)
	end)
	if ok and type(tagged) == "table" then
		return tagged
	end
	return {}
end

AI_ParkourEngine.GetTagged = getTagged

local function castRay(origin, direction, params)
	if origin == nil or direction == nil or direction.Magnitude <= EPSILON then
		return nil
	end
	local ok, result = pcall(function()
		return workspace:Raycast(origin, direction, params)
	end)
	if ok then
		return result
	end
	return nil
end

-- Builds an exclusion RaycastParams for one NPC. npcModel (and its descendants)
-- never block the NPC's own obstacle probes.
function AI_ParkourEngine.BuildRaycastParams(npcModel, extraExcludes, options)
	local excludes = {}
	local seen = {}
	local function addExclude(item)
		if item ~= nil and not seen[item] then
			seen[item] = true
			table.insert(excludes, item)
		end
	end
	addExclude(npcModel)
	if type(extraExcludes) == "table" and extraExcludes.ClassName == nil and extraExcludes.__kind ~= "Instance" and extraExcludes._children == nil then
		for _, item in ipairs(extraExcludes) do
			addExclude(item)
		end
	else
		addExclude(extraExcludes)
	end

	local ok, params = pcall(function()
		return RaycastParams.new()
	end)
	if not ok or params == nil then
		params = {}
	end
	local filterType = Enum and Enum.RaycastFilterType
	params.FilterType = (filterType and filterType.Exclude) or "Exclude"
	params.FilterDescendantsInstances = excludes
	params.IgnoreWater = boolOr(options and options.IgnoreWater, true)
	params.RespectCanCollide = boolOr(options and options.RespectCanCollide, true)
	if options and type(options.CollisionGroup) == "string" then
		params.CollisionGroup = options.CollisionGroup
	end
	return params
end

-- Pure tuning + movement attribute resolution ---------------------------------------

local function vectorXYZ(value)
	if value == nil then
		return nil
	end
	local x, y, z
	if type(value) == "table" then
		x, y, z = value.X, value.Y, value.Z
	else
		local ok, vx, vy, vz = pcall(function()
			return value.X, value.Y, value.Z
		end)
		if ok then
			x, y, z = vx, vy, vz
		end
	end
	if isFiniteNumber(x) and isFiniteNumber(y) and isFiniteNumber(z) then
		return x, y, z
	end
	local position = nil
	if type(value) == "table" then
		position = value.Position
	else
		local ok, p = pcall(function()
			return value.Position
		end)
		if ok then
			position = p
		end
	end
	if position ~= nil and position ~= value then
		if type(position) == "table" then
			x, y, z = position.X, position.Y, position.Z
		else
			local ok, px, py, pz = pcall(function()
				return position.X, position.Y, position.Z
			end)
			if ok then
				x, y, z = px, py, pz
			end
		end
		if isFiniteNumber(x) and isFiniteNumber(y) and isFiniteNumber(z) then
			return x, y, z
		end
	end
	return nil
end

local function toVector3(value, fallback)
	local x, y, z = vectorXYZ(value)
	if x == nil then
		return fallback
	end
	return Vector3.new(x, y, z)
end

-- ResolveTuning fills the movement block from AI_Config.Tuning, applies raw
-- overrides, then floors/clamps each knob so no caller can zero a duration or
-- produce NaN velocities.
function AI_ParkourEngine.ResolveTuning(overrides)
	local tuning = {}
	for _, key in ipairs(AI_ParkourEngine.MovementTuningKeys) do
		local value = AI_ParkourEngine.Defaults[key]
		if value == nil and type(AI_Config) == "table" and type(AI_Config.Tuning) == "table" then
			value = AI_Config.Tuning[key]
		end
		tuning[key] = value
	end
	if type(overrides) == "table" then
		for key, value in pairs(overrides) do
			tuning[key] = value
		end
	end

	tuning.SlideHipHeight = clamp(numberOr(tuning.SlideHipHeight, 0.45), 0.05, 6)
	tuning.StandHipHeight = clamp(numberOr(tuning.StandHipHeight, 2.0), 0.5, 6)
	tuning.CrouchHipHeight = clamp(numberOr(tuning.CrouchHipHeight, 1.1), 0.05, 6)
	tuning.SlideCancelPreservedVelocity = clamp(numberOr(tuning.SlideCancelPreservedVelocity, 0.92), 0, 1)
	tuning.DownhillNormalYThreshold = clamp(numberOr(tuning.DownhillNormalYThreshold, 0.94), 0.05, 1)
	tuning.DownhillDotThreshold = clamp(numberOr(tuning.DownhillDotThreshold, 0.3), -1, 1)
	tuning.DownhillSlideExtension = clamp(numberOr(tuning.DownhillSlideExtension, 0.35), 0, 10)
	tuning.DownhillVelocityMultiplier = clamp(numberOr(tuning.DownhillVelocityMultiplier, 1.25), 1, 5)
	tuning.VaultNormalYThreshold = clamp(numberOr(tuning.VaultNormalYThreshold, 0.35), 0, 1)
	local apex = toVector3(tuning.VaultApexVelocity, AI_ParkourEngine.Defaults.VaultApexVelocity)
	tuning.VaultApexVelocity = Vector3.new(
		clamp(apex.X, 0, 250),
		clamp(apex.Y, 1, 250),
		clamp(apex.Z, 0, 250)
	)
	tuning.ObstacleScanInterval = clamp(numberOr(tuning.ObstacleScanInterval, 0.05), 0.01, 1)
	tuning.ObstacleScanDistance = clamp(numberOr(tuning.ObstacleScanDistance, 4.5), 0.5, 50)
	tuning.AirStrafeAcceleration = clamp(numberOr(tuning.AirStrafeAcceleration, 38), 0, 500)
	tuning.AirStrafeMaxSpeed = clamp(numberOr(tuning.AirStrafeMaxSpeed, 54), 0, 500)
	tuning.CrouchDuckDuration = clamp(numberOr(tuning.CrouchDuckDuration, 0.22), 0, 5)
	tuning.JigglePeekOutDistance = clamp(numberOr(tuning.JigglePeekOutDistance, 3.8), 0, 50)
	tuning.JigglePeekOutTime = clamp(numberOr(tuning.JigglePeekOutTime, 0.22), 0, 5)
	tuning.JigglePeekReturnTime = clamp(numberOr(tuning.JigglePeekReturnTime, 0.25), 0, 5)
	tuning.JigglePeekBurstMin = clamp(math.floor(numberOr(tuning.JigglePeekBurstMin, 3)), 1, 16)
	tuning.JigglePeekBurstMax = clamp(math.floor(numberOr(tuning.JigglePeekBurstMax, 5)), tuning.JigglePeekBurstMin, 16)
	tuning.JumpPadSearchRadius = clamp(numberOr(tuning.JumpPadSearchRadius, 25), 1, 200)
	tuning.PathWaypointSpacing = clamp(numberOr(tuning.PathWaypointSpacing, 3.0), 0.25, 50)
	return tuning
end

local function clampAttribute(name, value)
	local defaults = AI_ParkourEngine.MovementAttributeDefaults
	local bounds = (type(AI_Config) == "table" and AI_Config.NumericBounds and AI_Config.NumericBounds[name])
		or (defaults[name] ~= nil and { defaults[name] * 0.25, defaults[name] * 2.5 } or { 0, 1 })
	return clamp(numberOr(value, defaults[name] or 0), bounds[1], bounds[2])
end

-- ResolveMovementAttributes merges Defaults < settings (ReadSettings output) <
-- explicit overrides and clamps BaseWalkSpeed / SlideVelocityBoost /
-- SlideDuration / SlideCooldown / BhopJumpWindow to AI_Config.NumericBounds.
function AI_ParkourEngine.ResolveMovementAttributes(settings, overrides)
	local attributes = {}
	local source = {}
	if type(settings) == "table" then
		if type(settings.Attributes) == "table" then
			source = settings.Attributes
		else
			source = settings
		end
	end
	for _, name in ipairs(AI_ParkourEngine.MovementAttributeNames) do
		local value = source[name]
		if value == nil then
			value = AI_ParkourEngine.MovementAttributeDefaults[name]
		end
		attributes[name] = clampAttribute(name, value)
	end
	if type(overrides) == "table" then
		for _, name in ipairs(AI_ParkourEngine.MovementAttributeNames) do
			local overrideValue = overrides[name]
			if type(overrideValue) == "string" then
				overrideValue = tonumber(overrideValue)
			end
			if isFiniteNumber(overrideValue) then
				attributes[name] = clampAttribute(name, overrideValue)
			end
		end
	end
	return attributes
end

function AI_ParkourEngine.ResolveHipHeight(state, tuning)
	local name = state
	if type(state) == "table" then
		name = state.State or state.Action
	end
	local t = tuning or AI_ParkourEngine.Defaults
	local slideHeight = numberOr(t.SlideHipHeight, 0.45)
	local standHeight = numberOr(t.StandHipHeight, 2.0)
	local crouchHeight = numberOr(t.CrouchHipHeight, 1.1)
	if name == States.Slide then
		return slideHeight
	elseif name == States.Crouch or name == States.Duck or name == States.JigglePeek or name == States.Vault then
		return crouchHeight
	elseif name == States.SlideCancel then
		return standHeight
	end
	return standHeight
end

AI_ParkourEngine.ResolveAttributes = AI_ParkourEngine.ResolveMovementAttributes
AI_ParkourEngine.ResolveSettings = AI_ParkourEngine.ResolveMovementAttributes
AI_ParkourEngine.HipHeightForState = AI_ParkourEngine.ResolveHipHeight

-- Slide / downhill slide / slide-cancel ----------------------------------------------

local function coerceVector(value, fallback)
	if value == nil then
		return fallback
	end
	if type(value) == "table" then
		if isFiniteNumber(value.X) and isFiniteNumber(value.Y) and isFiniteNumber(value.Z) then
			return Vector3.new(value.X, value.Y, value.Z)
		end
		local position = value.Position
		if position ~= nil and position ~= value then
			if type(position) == "table" then
				if isFiniteNumber(position.X) and isFiniteNumber(position.Y) and isFiniteNumber(position.Z) then
					return Vector3.new(position.X, position.Y, position.Z)
				end
			else
				local ok, x, y, z = pcall(function()
					return position.X, position.Y, position.Z
				end)
				if ok and isFiniteNumber(x) and isFiniteNumber(y) and isFiniteNumber(z) then
					return Vector3.new(x, y, z)
				end
			end
		end
		return fallback
	end
	local ok, x, y, z = pcall(function()
		return value.X, value.Y, value.Z
	end)
	if ok and isFiniteNumber(x) and isFiniteNumber(y) and isFiniteNumber(z) then
		return Vector3.new(x, y, z)
	end
	local okPosition, position = pcall(function()
		return value.Position
	end)
	if okPosition and position ~= nil and position ~= value then
		local okInner, px, py, pz = pcall(function()
			return position.X, position.Y, position.Z
		end)
		if okInner and isFiniteNumber(px) and isFiniteNumber(py) and isFiniteNumber(pz) then
			return Vector3.new(px, py, pz)
		end
	end
	return fallback
end

local function flatDirection(vector, fallback)
	local v = coerceVector(vector, nil)
	if v ~= nil then
		local flat = Vector3.new(v.X, 0, v.Z)
		if flat.Magnitude > EPSILON then
			return flat.Unit
		end
	end
	return getHeading(nil, fallback)
end

-- IsDownhill: a ground normal counts as downhill when it tilts away from vertical
-- (0 < normal.Y <= DownhillNormalYThreshold) and its horizontal component points
-- along the heading with dot >= DownhillDotThreshold.
function AI_ParkourEngine.IsDownhill(normal, moveDirection, tuning)
	local t = tuning or AI_ParkourEngine.Defaults
	local thresholdY = numberOr(t.DownhillNormalYThreshold, 0.94)
	local thresholdDot = numberOr(t.DownhillDotThreshold, 0.3)
	local n = coerceVector(normal, nil)
	if n == nil then
		return false
	end
	if n.Y <= 0 or n.Y > thresholdY + TIME_EPSILON then
		return false
	end
	local horizontalNormal = Vector3.new(n.X, 0, n.Z)
	local horizontalMagnitudeValue = horizontalNormal.Magnitude
	if horizontalMagnitudeValue <= EPSILON then
		return false
	end
	local heading = getHeading(moveDirection)
	local dot = (horizontalNormal / horizontalMagnitudeValue):Dot(heading)
	return dot >= thresholdDot - TIME_EPSILON
end

-- ComputeSlideProfile reports what StartSlide would do without mutating state.
function AI_ParkourEngine.ComputeSlideProfile(velocity, normal, moveDirection, tuning, attributes)
	local t = tuning or AI_ParkourEngine.Defaults
	local attrs = attributes or AI_ParkourEngine.MovementAttributeDefaults
	local v = coerceVector(velocity, ZERO)
	local n = coerceVector(normal, UP)
	local downhill = AI_ParkourEngine.IsDownhill(n, moveDirection, t)
	local boost = numberOr(attrs.SlideVelocityBoost, 54)
	local baseDuration = numberOr(attrs.SlideDuration, 0.45)
	local multiplier = numberOr(t.DownhillVelocityMultiplier, 1.25)
	local extension = numberOr(t.DownhillSlideExtension, 0.35)
	local currentSpeed = AI_MathAndPhysics.HorizontalMagnitude(v)
	local direction = flatDirection(v, moveDirection)
	local boostSpeed = boost * (downhill and multiplier or 1)
	local speed = math.max(currentSpeed, boostSpeed)
	local duration = baseDuration + (downhill and extension or 0)
	local velocityOut = Vector3.new(direction.X * speed, v.Y, direction.Z * speed)
	return {
		Direction = direction,
		Speed = speed,
		HorizontalSpeed = speed,
		CurrentHorizontalSpeed = currentSpeed,
		BoostSpeed = boostSpeed,
		Downhill = downhill,
		VelocityMultiplier = downhill and multiplier or 1,
		Extension = downhill and extension or 0,
		Duration = duration,
		BaseDuration = baseDuration,
		Velocity = velocityOut,
		Normal = n,
	}
end

function AI_ParkourEngine.StartSlide(velocity, normal, moveDirection, tuning, attributes, now)
	local t = tuning or AI_ParkourEngine.Defaults
	local attrs = attributes or AI_ParkourEngine.MovementAttributeDefaults
	local v = coerceVector(velocity, ZERO)
	local n = coerceVector(normal, UP)
	local profile = AI_ParkourEngine.ComputeSlideProfile(v, n, moveDirection, t, attrs)
	local cooldown = numberOr(attrs.SlideCooldown, 1.15)
	local startTime = numberOr(now, 0)
	return {
		Active = true,
		Finished = false,
		Canceled = false,
		Downhill = profile.Downhill,
		DownhillApplied = profile.Downhill,
		Extended = false,
		Direction = profile.Direction,
		Speed = profile.Speed,
		HorizontalSpeed = profile.Speed,
		BoostSpeed = profile.BoostSpeed,
		Velocity = profile.Velocity,
		Normal = n,
		Duration = profile.Duration,
		BaseDuration = profile.BaseDuration,
		Elapsed = 0,
		Remaining = profile.Duration,
		StartTime = startTime,
		Cooldown = cooldown,
		CooldownTotal = cooldown,
		Slides = 0,
	}
end

-- StepSlide advances one slide by dt. A downhill surface met mid-slide extends the
-- slide and applies the velocity multiplier exactly once (DownhillApplied).
function AI_ParkourEngine.StepSlide(slide, dt, tuning, groundNormal)
	if type(slide) ~= "table" then
		return nil
	end
	local t = tuning or AI_ParkourEngine.Defaults
	if slide.Finished then
		slide.Active = false
		return slide
	end
	local step = numberOr(dt, 0)
	if step < 0 then
		step = 0
	end

	if not slide.DownhillApplied and groundNormal ~= nil then
		if AI_ParkourEngine.IsDownhill(groundNormal, slide.Direction, t) then
			local multiplier = numberOr(t.DownhillVelocityMultiplier, 1.25)
			local extension = numberOr(t.DownhillSlideExtension, 0.35)
			local speed = numberOr(slide.Speed, AI_MathAndPhysics.HorizontalMagnitude(coerceVector(slide.Velocity, ZERO))) * multiplier
			slide.Downhill = true
			slide.DownhillApplied = true
			slide.Extended = true
			slide.Speed = speed
			slide.HorizontalSpeed = speed
			slide.VelocityMultiplier = multiplier
			slide.Duration = numberOr(slide.Duration, 0) + extension
			slide.Remaining = numberOr(slide.Remaining, 0) + extension
			local direction = coerceVector(slide.Direction, FORWARD)
			local velocity = coerceVector(slide.Velocity, ZERO)
			slide.Velocity = Vector3.new(direction.X * speed, velocity.Y, direction.Z * speed)
			slide.Normal = groundNormal
		end
	end

	local remaining = numberOr(slide.Remaining, 0) - step
	if remaining <= TIME_EPSILON then
		slide.Elapsed = numberOr(slide.Duration, 0)
		slide.Remaining = 0
		slide.Active = false
		slide.Finished = true
	else
		slide.Elapsed = math.min(numberOr(slide.Elapsed, 0) + step, numberOr(slide.Duration, 0))
		slide.Remaining = remaining
	end
	return slide
end

-- CancelSlide scales horizontal velocity by SlideCancelPreservedVelocity (0.92 by
-- default), preserves vertical velocity, and reports the slide cooldown left.
function AI_ParkourEngine.CancelSlide(slide, tuning, now, attributes)
	if type(slide) ~= "table" then
		return nil
	end
	local t = tuning or AI_ParkourEngine.Defaults
	local factor = clamp(numberOr(t.SlideCancelPreservedVelocity, 0.92), 0, 1)
	local velocity = coerceVector(slide.Velocity, ZERO)
	local direction = coerceVector(slide.Direction, flatDirection(velocity, FORWARD))
	local speed = numberOr(slide.Speed, AI_MathAndPhysics.HorizontalMagnitude(velocity))
	local horizontal = math.max(AI_MathAndPhysics.HorizontalMagnitude(velocity), speed)
	local velocityOut = Vector3.new(direction.X * horizontal * factor, velocity.Y, direction.Z * horizontal * factor)
	local cooldownTotal = numberOr(attributes and attributes.SlideCooldown, numberOr(slide.CooldownTotal, numberOr(slide.Cooldown, 1.15)))
	local startTime = numberOr(slide.StartTime, 0)
	local currentTime = numberOr(now, startTime + numberOr(slide.Elapsed, 0))
	local elapsed = math.max(currentTime - startTime, 0)
	local cooldownLeft = clamp(cooldownTotal - elapsed, 0, cooldownTotal)

	slide.Active = false
	slide.Finished = true
	slide.Canceled = true
	slide.Cooldown = cooldownLeft

	return {
		Velocity = velocityOut,
		HorizontalSpeed = AI_MathAndPhysics.HorizontalMagnitude(velocityOut),
		VerticalVelocity = velocityOut.Y,
		PreservedVelocity = factor,
		Cooldown = cooldownLeft,
		CooldownLeft = cooldownLeft,
		CooldownTotal = cooldownTotal,
		Downhill = slide.Downhill == true,
		Canceled = true,
	}
end

function AI_ParkourEngine.CanSlide(cooldownLeft, grounded, slide)
	if grounded ~= true then
		return false
	end
	if type(slide) == "table" and slide.Active == true then
		return false
	end
	return numberOr(cooldownLeft, 0) <= TIME_EPSILON
end

-- Bhop jump window -------------------------------------------------------------------

function AI_ParkourEngine.BhopWindowRemaining(timeSinceLand, attributes)
	local window = numberOr(attributes and attributes.BhopJumpWindow, 0.12)
	if not isFiniteNumber(timeSinceLand) or timeSinceLand < 0 then
		return 0
	end
	return clamp(window - timeSinceLand, 0, window)
end

function AI_ParkourEngine.CanBhop(timeSinceLand, grounded, attributes)
	if grounded ~= true then
		return false
	end
	local window = numberOr(attributes and attributes.BhopJumpWindow, 0.12)
	if not isFiniteNumber(timeSinceLand) or timeSinceLand < 0 then
		return false
	end
	return timeSinceLand <= window + TIME_EPSILON
end

local function resolveJumpVelocity(jumpVelocity)
	if isFiniteNumber(jumpVelocity) then
		return Vector3.new(0, clamp(jumpVelocity, 0, 1000), 0)
	end
	local vector = coerceVector(jumpVelocity, nil)
	if vector ~= nil then
		return Vector3.new(0, clamp(vector.Y, 0, 1000), 0)
	end
	return DEFAULT_JUMP_VELOCITY
end

-- ResolveJump preserves horizontal velocity and sets vertical velocity from
-- jumpVelocity (value, vector, or default 50). Chained is true inside the bhop
-- window; an airborne call returns nil unless options.AllowAirborne.
function AI_ParkourEngine.ResolveJump(velocity, jumpVelocity, timeSinceLand, grounded, attributes, options)
	local opts = type(options) == "table" and options or {}
	if grounded ~= true and opts.AllowAirborne ~= true then
		return nil
	end
	local v = coerceVector(velocity, ZERO)
	local jump = resolveJumpVelocity(jumpVelocity or opts.JumpVelocity)
	local chained = opts.ForceBhop == true or AI_ParkourEngine.CanBhop(timeSinceLand, grounded, attributes)
	local out = Vector3.new(v.X, jump.Y, v.Z)
	return {
		Velocity = out,
		HorizontalSpeed = AI_MathAndPhysics.HorizontalMagnitude(out),
		VerticalVelocity = out.Y,
		JumpVelocity = jump,
		Jumped = true,
		Bhop = chained,
		Chained = chained,
		WindowRemaining = AI_ParkourEngine.BhopWindowRemaining(timeSinceLand, attributes),
	}
end

function AI_ParkourEngine.TryBhopJump(velocity, timeSinceLand, grounded, attributes, jumpVelocity, options)
	if not AI_ParkourEngine.CanBhop(timeSinceLand, grounded, attributes) then
		return nil
	end
	local opts = type(options) == "table" and table.clone(options) or {}
	opts.ForceBhop = true
	return AI_ParkourEngine.ResolveJump(velocity, jumpVelocity, timeSinceLand, grounded, attributes, opts)
end

AI_ParkourEngine.Jump = AI_ParkourEngine.ResolveJump
AI_ParkourEngine.BhopJump = AI_ParkourEngine.TryBhopJump

-- Air strafing ------------------------------------------------------------------------

-- StepAirStrafe accelerates along the horizontal wish direction by
-- AirStrafeAcceleration * dt (up to the remaining along-wish velocity room),
-- then caps total horizontal speed at AirStrafeMaxSpeed; vertical velocity is
-- untouched. Returns the new velocity plus the numbers the controller uses.
function AI_ParkourEngine.StepAirStrafe(velocity, wishDirection, dt, tuning)
	local t = tuning or AI_ParkourEngine.Defaults
	local v = coerceVector(velocity, ZERO)
	local step = numberOr(dt, 0)
	if step < 0 then
		step = 0
	end
	local rawWish = coerceVector(wishDirection, nil)
	local wish = nil
	if rawWish ~= nil then
		local flat = Vector3.new(rawWish.X, 0, rawWish.Z)
		if flat.Magnitude > EPSILON then
			wish = flat.Unit
		end
	end
	local before = AI_MathAndPhysics.HorizontalMagnitude(v)
	local horizontal = Vector3.new(v.X, 0, v.Z)
	if wish == nil then
		return {
			Velocity = v,
			HorizontalSpeed = before,
			BeforeSpeed = before,
			Added = 0,
			Accelerated = false,
			Capped = false,
			WishDirection = ZERO,
		}
	end

	local acceleration = numberOr(t.AirStrafeAcceleration, 38)
	local maxSpeed = numberOr(t.AirStrafeMaxSpeed, 54)
	local along = horizontal:Dot(wish)
	local room = math.max(maxSpeed - along, 0)
	local added = math.min(math.max(acceleration, 0) * step, room)
	local moved = horizontal + wish * added
	local speed = moved.Magnitude
	local capped = false
	if speed > maxSpeed + TIME_EPSILON then
		if speed > EPSILON then
			moved = moved.Unit * maxSpeed
		else
			moved = ZERO
		end
		speed = moved.Magnitude
		capped = true
	elseif before > maxSpeed + TIME_EPSILON then
		moved = speed > EPSILON and moved.Unit * maxSpeed or ZERO
		speed = moved.Magnitude
		capped = true
	end
	if maxSpeed <= 0 then
		moved = ZERO
		speed = 0
		capped = before > 0 or added > 0
		added = 0
	end

	return {
		Velocity = Vector3.new(moved.X, v.Y, moved.Z),
		HorizontalSpeed = speed,
		BeforeSpeed = before,
		Added = added,
		Accelerated = added > TIME_EPSILON,
		Capped = capped,
		WishDirection = wish,
	}
end

AI_ParkourEngine.AirStrafe = AI_ParkourEngine.StepAirStrafe

-- Crouch duck (absolute-time window) ---------------------------------------------------

function AI_ParkourEngine.StartCrouchDuck(now, tuning)
	local t = tuning or AI_ParkourEngine.Defaults
	local start = numberOr(now, 0)
	local duration = numberOr(t.CrouchDuckDuration, 0.22)
	return {
		Active = duration > TIME_EPSILON,
		Finished = duration <= TIME_EPSILON,
		StartTime = start,
		EndTime = start + duration,
		Duration = duration,
		Elapsed = 0,
		Remaining = duration,
		HipHeight = duration > TIME_EPSILON and numberOr(t.CrouchHipHeight, 1.1) or numberOr(t.StandHipHeight, 2.0),
	}
end

function AI_ParkourEngine.StepCrouchDuck(state, now, tuning)
	if type(state) ~= "table" then
		return nil
	end
	local t = tuning or AI_ParkourEngine.Defaults
	local start = numberOr(state.StartTime, 0)
	local duration = numberOr(state.Duration, numberOr(t.CrouchDuckDuration, 0.22))
	local endTime = numberOr(state.EndTime, start + duration)
	local time = numberOr(now, start)
	local elapsed = clamp(time - start, 0, duration)
	local remaining = clamp(endTime - time, 0, duration)
	local active = remaining > TIME_EPSILON
	state.Elapsed = elapsed
	state.Remaining = remaining
	state.Active = active
	state.Finished = not active
	state.HipHeight = active and numberOr(t.CrouchHipHeight, 1.1) or numberOr(t.StandHipHeight, 2.0)
	return state
end

-- Obstacle scan + ledge vault / mantle --------------------------------------------------

-- ScanObstacles fires a low ray (origin - StandHipHeight/2) and a high ray
-- (origin + StandHipHeight/2) over ObstacleScanDistance along the flattened
-- direction. A low hit with a clear high ray, a near-vertical face
-- (|normal.Y| <= VaultNormalYThreshold) and a walkable landing surface found by
-- a downward probe just past the face is Vaultable. Blocked means the obstacle
-- stops forward movement (either not vaultable or no landing within reach).
function AI_ParkourEngine.ScanObstacles(origin, direction, options)
	local opts = type(options) == "table" and options or {}
	local t = AI_ParkourEngine.ResolveTuning(opts.Tuning or opts)
	local o = coerceVector(origin, ZERO)
	local rawDir = coerceVector(direction, FORWARD)
	local flatRaw = Vector3.new(rawDir.X, 0, rawDir.Z)
	local dir = flatRaw.Magnitude > EPSILON and flatRaw.Unit or FORWARD

	local distance = numberOr(opts.Distance, numberOr(opts.ScanDistance, t.ObstacleScanDistance))
	local standHeight = numberOr(t.StandHipHeight, 2.0)
	local lowOffset = numberOr(opts.LowOffset, -0.5 * standHeight)
	local highOffset = numberOr(opts.HighOffset, 0.5 * standHeight)
	local riseLimit = numberOr(opts.MaxRise, standHeight + 1.5)
	local dropLimit = numberOr(opts.MaxDrop, standHeight + 1.5)
	local landingNormalThreshold = clamp(numberOr(opts.LandingNormalYThreshold, 0.6), 0, 1)
	local inset = numberOr(opts.LandingInset, 0.6)

	local params = opts.RaycastParams or opts.Params
	if params == nil then
		params = AI_ParkourEngine.BuildRaycastParams(opts.Exclude or opts.NpcModel or opts.Character, opts.ExtraExcludes, opts)
	end

	local rayVector = dir * distance
	local lowOrigin = o + Vector3.new(0, lowOffset, 0)
	local highOrigin = o + Vector3.new(0, highOffset, 0)
	local lowHit = castRay(lowOrigin, rayVector, params)
	local highHit = castRay(highOrigin, rayVector, params)

	local result = {
		Origin = o,
		Direction = dir,
		Distance = distance,
		LowOrigin = lowOrigin,
		HighOrigin = highOrigin,
		LowHit = lowHit,
		HighHit = highHit,
		Hit = lowHit ~= nil or highHit ~= nil,
		Blocked = false,
		Vaultable = false,
		Part = nil,
		Position = nil,
		Normal = ZERO,
		LandingHit = nil,
		LandingPosition = nil,
		LandingNormal = nil,
		Rise = nil,
		VaultVelocity = nil,
		FlightTime = nil,
		Reason = "clear",
	}

	if lowHit == nil and highHit == nil then
		result.Position = lowOrigin + rayVector
		return result
	end
	if lowHit == nil then
		result.Blocked = true
		result.Reason = "high_blocked"
		result.Part = highHit.Instance
		result.Position = highHit.Position
		result.Normal = highHit.Normal
		result.Distance = highHit.Distance
		return result
	end

	result.Part = lowHit.Instance
	result.Position = lowHit.Position
	result.Normal = lowHit.Normal
	result.Distance = lowHit.Distance

	if highHit ~= nil then
		result.Blocked = true
		result.Reason = "high_blocked"
		return result
	end
	if math.abs(lowHit.Normal.Y) > t.VaultNormalYThreshold + TIME_EPSILON then
		result.Blocked = true
		result.Reason = "steep_normal"
		return result
	end

	local probeOffset = inset
	local probeX = lowHit.Position.X + dir.X * probeOffset
	local probeZ = lowHit.Position.Z + dir.Z * probeOffset
	local margin = 0.05
	-- Probe from at least standing eye height so a step taller than a lowered
	-- MaxRise is still measured and reported as landing_rejected, not no_landing.
	local probeRise = math.max(riseLimit, standHeight + 1.5)
	local probeTopY = o.Y + probeRise + margin
	local probeTravel = probeRise + dropLimit + margin * 2
	local probeOrigin = Vector3.new(probeX, probeTopY, probeZ)
	local landingHit = castRay(probeOrigin, Vector3.new(0, -probeTravel, 0), params)
	result.LandingHit = landingHit
	if landingHit ~= nil then
		result.LandingPosition = landingHit.Position
		result.LandingNormal = landingHit.Normal
		result.Rise = landingHit.Position.Y - o.Y
	end

	local landingValid = false
	if landingHit ~= nil and landingHit.Normal ~= nil and landingHit.Normal.Y >= landingNormalThreshold - TIME_EPSILON then
		local rise = landingHit.Position.Y - o.Y
		if rise <= riseLimit + TIME_EPSILON and rise >= -(dropLimit + TIME_EPSILON) then
			landingValid = true
		end
	end

	if not landingValid then
		result.Blocked = true
		result.Reason = landingHit ~= nil and "landing_rejected" or "no_landing"
		return result
	end

	result.Vaultable = true
	result.Blocked = false
	result.Reason = "vaultable"
	result.VaultVelocity = AI_ParkourEngine.ComputeVaultVelocity(dir, t)
	result.FlightTime = AI_ParkourEngine.SolveFlightTime(result.VaultVelocity.Y, result.Rise or 0, AI_MathAndPhysics.GetWorldGravity())
	return result
end

function AI_ParkourEngine.ComputeVaultVelocity(direction, tuning)
	local t = tuning or AI_ParkourEngine.Defaults
	local apex = toVector3(t.VaultApexVelocity, AI_ParkourEngine.Defaults.VaultApexVelocity)
	local dir = flatDirection(direction, FORWARD)
	return Vector3.new(dir.X * apex.X, apex.Y, dir.Z * apex.Z)
end

-- SolveFlightTime returns the descending ballistic time to climb `rise` studs with
-- initial vertical velocity vy under gravity, or nil when the height is unreachable.
function AI_ParkourEngine.SolveFlightTime(vy, rise, gravity)
	local vertical = numberOr(vy, 0)
	local delta = numberOr(rise, 0)
	local g = numberOr(gravity, AI_MathAndPhysics.GetWorldGravity())
	if g <= 0 then
		return nil
	end
	local discriminant = vertical * vertical - 2 * g * delta
	if discriminant < -TIME_EPSILON then
		return nil
	end
	if discriminant < 0 then
		discriminant = 0
	end
	local flightTime = (vertical + math.sqrt(discriminant)) / g
	if not isFiniteNumber(flightTime) or flightTime < 0 then
		return nil
	end
	return flightTime
end

-- PredictVaultLanding reports where a vault arc lands without touching state.
function AI_ParkourEngine.PredictVaultLanding(origin, direction, tuning, options)
	local opts = type(options) == "table" and options or {}
	local t = tuning or AI_ParkourEngine.Defaults
	local o = coerceVector(origin, ZERO)
	local dir = flatDirection(direction, FORWARD)
	local velocity = coerceVector(opts.Velocity, AI_ParkourEngine.ComputeVaultVelocity(dir, t))
	local gravity = numberOr(opts.Gravity, AI_MathAndPhysics.GetWorldGravity())
	local rise = numberOr(opts.Rise, 0)
	if opts.LandingY ~= nil then
		rise = numberOr(opts.LandingY, o.Y + rise) - o.Y
	end
	local flightTime = AI_ParkourEngine.SolveFlightTime(velocity.Y, rise, gravity)
	if flightTime == nil then
		return {
			Success = false,
			Origin = o,
			Direction = dir,
			Velocity = velocity,
			VaultVelocity = velocity,
			Gravity = gravity,
			Rise = rise,
			FlightTime = nil,
			LandingPosition = nil,
		}
	end
	local horizontal = Vector3.new(velocity.X, 0, velocity.Z) * flightTime
	local landing = Vector3.new(o.X + horizontal.X, o.Y + rise, o.Z + horizontal.Z)
	local apexHeight = o.Y + (gravity > 0 and (velocity.Y * velocity.Y) / (2 * gravity) or 0)
	return {
		Success = true,
		Origin = o,
		Direction = dir,
		Velocity = velocity,
		VaultVelocity = velocity,
		Gravity = gravity,
		Rise = rise,
		FlightTime = flightTime,
		LandingPosition = landing,
		LandingY = landing.Y,
		ApexHeight = apexHeight,
		Distance = AI_MathAndPhysics.HorizontalMagnitude(horizontal),
	}
end

function AI_ParkourEngine.StartVault(origin, direction, options)
	local opts = type(options) == "table" and options or {}
	local t = AI_ParkourEngine.ResolveTuning(opts.Tuning or opts)
	local o = coerceVector(origin, ZERO)
	local dir = flatDirection(direction, FORWARD)
	local velocity = coerceVector(opts.Velocity, AI_ParkourEngine.ComputeVaultVelocity(dir, t))
	local gravity = numberOr(opts.Gravity, AI_MathAndPhysics.GetWorldGravity())
	if gravity <= 0 then
		return nil
	end
	local landingTarget = coerceVector(opts.LandingPosition, nil) or coerceVector(opts.TargetPosition, nil)
	local rise = numberOr(opts.Rise, landingTarget ~= nil and (landingTarget.Y - o.Y) or 0)
	local flightTime = AI_ParkourEngine.SolveFlightTime(velocity.Y, rise, gravity)
	if flightTime == nil or flightTime <= TIME_EPSILON then
		return nil
	end
	local landingPosition = Vector3.new(o.X + velocity.X * flightTime, o.Y + rise, o.Z + velocity.Z * flightTime)
	local startTime = numberOr(opts.Now, 0)
	return {
		Active = true,
		Finished = false,
		Landed = false,
		Origin = o,
		Direction = dir,
		Velocity = velocity,
		InitialVelocity = velocity,
		CurrentVelocity = velocity,
		Gravity = gravity,
		Rise = rise,
		FlightTime = flightTime,
		Duration = flightTime,
		Elapsed = 0,
		Remaining = flightTime,
		StartTime = startTime,
		StartY = o.Y,
		LandingY = o.Y + rise,
		LandingPosition = landingPosition,
		PredictedLanding = landingPosition,
		ApexHeight = o.Y + (velocity.Y * velocity.Y) / (2 * gravity),
		LandingVelocity = Vector3.new(velocity.X, velocity.Y - gravity * flightTime, velocity.Z),
		Position = o,
		VerticalVelocity = velocity.Y,
		Height = 0,
	}
end

-- StepVault integrates the ballistic vault arc. When elapsed reaches FlightTime
-- the state snaps to LandingPosition, Active clears and Landed/Finished set.
function AI_ParkourEngine.StepVault(state, dt)
	if type(state) ~= "table" then
		return nil
	end
	if state.Finished then
		state.Active = false
		return state
	end
	local step = math.max(numberOr(dt, 0), 0)
	local elapsed = numberOr(state.Elapsed, 0) + step
	local flight = numberOr(state.FlightTime, 0)
	if elapsed >= flight - TIME_EPSILON then
		elapsed = flight
		state.Active = false
		state.Finished = true
		state.Landed = true
	else
		state.Active = true
		state.Finished = false
		state.Landed = false
	end
	local o = coerceVector(state.Origin, ZERO)
	local v = coerceVector(state.Velocity, ZERO)
	local g = numberOr(state.Gravity, AI_MathAndPhysics.GetWorldGravity())
	local position = Vector3.new(
		o.X + v.X * elapsed,
		o.Y + v.Y * elapsed - 0.5 * g * elapsed * elapsed,
		o.Z + v.Z * elapsed
	)
	if state.Finished then
		position = coerceVector(state.LandingPosition, position)
	end
	state.Elapsed = elapsed
	state.Remaining = math.max(flight - elapsed, 0)
	state.Position = position
	state.CurrentVelocity = Vector3.new(v.X, v.Y - g * elapsed, v.Z)
	state.VerticalVelocity = state.CurrentVelocity.Y
	state.Height = position.Y - o.Y
	return state
end

AI_ParkourEngine.ScanObstacle = AI_ParkourEngine.ScanObstacles
AI_ParkourEngine.PredictLanding = AI_ParkourEngine.PredictVaultLanding

-- Jiggle-peek bursts ------------------------------------------------------------------

local JigglePeekPhases = {
	Out = "Out",
	Return = "Return",
	Done = "Done",
}
AI_ParkourEngine.JigglePeekPhases = JigglePeekPhases

local function normalizeRoll(value)
	if not isFiniteNumber(value) then
		return 0
	end
	if value < 0 or value >= 1 then
		value = value - math.floor(value)
	end
	if value < 0 then
		value = 0
	end
	if value >= 1 then
		value = 0.999999
	end
	return value
end

-- SelectJiggleBurstCount picks an integer in [JigglePeekBurstMin, JigglePeekBurstMax].
-- rng may be a function returning [0,1), an object with :Next() or :NextUint32(),
-- or a numeric roll. nil returns the minimum burst count.
function AI_ParkourEngine.SelectJiggleBurstCount(rng, tuning)
	local t = tuning or AI_ParkourEngine.Defaults
	local minBursts = clamp(math.floor(numberOr(t.JigglePeekBurstMin, 3)), 1, 16)
	local maxBursts = clamp(math.floor(numberOr(t.JigglePeekBurstMax, 5)), minBursts, 16)
	local roll = 0
	if type(rng) == "number" then
		roll = normalizeRoll(rng)
	elseif type(rng) == "function" then
		local ok, value = pcall(rng)
		if ok then
			roll = normalizeRoll(value)
		end
	elseif type(rng) == "table" then
		local value = nil
		if type(rng.Next) == "function" then
			local ok, result = pcall(function()
				return rng:Next()
			end)
			if ok then
				value = result
			end
		elseif type(rng.NextUint32) == "function" then
			local ok, result = pcall(function()
				return rng:NextUint32()
			end)
			if ok then
				value = result
			end
		end
		roll = normalizeRoll(value)
	end
	local span = maxBursts - minBursts + 1
	local count = minBursts + math.floor(roll * span)
	return clamp(count, minBursts, maxBursts)
end

-- SampleJigglePeek rolls one full burst profile without touching world state.
function AI_ParkourEngine.SampleJigglePeek(rng, tuning)
	local t = tuning or AI_ParkourEngine.Defaults
	local outTime = numberOr(t.JigglePeekOutTime, 0.22)
	local returnTime = numberOr(t.JigglePeekReturnTime, 0.25)
	local distance = numberOr(t.JigglePeekOutDistance, 3.8)
	local bursts = AI_ParkourEngine.SelectJiggleBurstCount(rng, t)
	local cycleTime = outTime + returnTime
	return {
		BurstCount = bursts,
		Bursts = bursts,
		OutTime = outTime,
		ReturnTime = returnTime,
		CycleTime = cycleTime,
		Distance = distance,
		OutDistance = distance,
		TotalTime = bursts * cycleTime,
	}
end

function AI_ParkourEngine.StartJigglePeek(origin, direction, options)
	local opts = type(options) == "table" and options or {}
	local t = AI_ParkourEngine.ResolveTuning(opts.Tuning or opts)
	local o = coerceVector(origin, ZERO)
	local dir = flatDirection(direction, FORWARD)
	local outTime = math.max(numberOr(opts.OutTime, t.JigglePeekOutTime), 0)
	local returnTime = math.max(numberOr(opts.ReturnTime, t.JigglePeekReturnTime), 0)
	local distance = math.max(numberOr(opts.Distance, t.JigglePeekOutDistance), 0)
	local bursts = AI_ParkourEngine.SelectJiggleBurstCount(opts.Rng or opts.Random or opts.BurstRoll, t)
	if isFiniteNumber(opts.BurstCount) then
		bursts = clamp(math.floor(opts.BurstCount), 1, 16)
	end
	local cycleTime = outTime + returnTime
	local totalTime = bursts * cycleTime
	local startTime = numberOr(opts.Now, 0)
	return {
		Active = true,
		Finished = false,
		Canceled = false,
		Origin = o,
		Direction = dir,
		StartTime = startTime,
		EndTime = startTime + totalTime,
		Elapsed = 0,
		TotalTime = totalTime,
		Remaining = totalTime,
		BurstCount = bursts,
		BurstIndex = 1,
		CompletedBursts = 0,
		OutTime = outTime,
		ReturnTime = returnTime,
		CycleTime = cycleTime,
		OutDistance = distance,
		Distance = distance,
		Phase = JigglePeekPhases.Out,
		PhaseTime = outTime,
		PhaseElapsed = 0,
		PhaseRemaining = outTime,
		IsOut = true,
		Offset = ZERO,
		OffsetDistance = 0,
		Position = o,
	}
end

local function finishJigglePeek(state)
	state.Active = false
	state.Finished = true
	state.Phase = JigglePeekPhases.Done
	state.PhaseTime = 0
	state.PhaseElapsed = 0
	state.PhaseRemaining = 0
	state.Remaining = 0
	state.IsOut = false
	state.Offset = ZERO
	state.OffsetDistance = 0
	state.Position = state.Origin
	state.BurstIndex = state.BurstCount
	state.CompletedBursts = state.BurstCount
	return state
end

function AI_ParkourEngine.StepJigglePeek(state, dt)
	if type(state) ~= "table" then
		return nil
	end
	if state.Finished or state.Active ~= true then
		state.Active = false
		state.Finished = true
		state.Phase = JigglePeekPhases.Done
		state.Offset = ZERO
		state.OffsetDistance = 0
		state.Position = state.Origin
		state.IsOut = false
		return state
	end
	local step = math.max(numberOr(dt, 0), 0)
	local totalTime = numberOr(state.TotalTime, 0)
	local elapsed = numberOr(state.Elapsed, 0) + step
	if totalTime <= TIME_EPSILON or elapsed >= totalTime - TIME_EPSILON then
		state.Elapsed = math.min(elapsed, totalTime)
		return finishJigglePeek(state)
	end
	state.Elapsed = elapsed

	local outTime = math.max(numberOr(state.OutTime, 0), 0)
	local returnTime = math.max(numberOr(state.ReturnTime, 0), 0)
	local cycleTime = outTime + returnTime
	if cycleTime <= TIME_EPSILON then
		return finishJigglePeek(state)
	end
	local cycleIndex = math.floor(elapsed / cycleTime)
	local within = elapsed - cycleIndex * cycleTime
	local burstIndex = math.min(cycleIndex + 1, state.BurstCount)
	local phase
	local alpha
	if within < outTime then
		phase = JigglePeekPhases.Out
		alpha = outTime > TIME_EPSILON and (within / outTime) or 1
		state.PhaseElapsed = within
		state.PhaseRemaining = outTime - within
		state.PhaseTime = outTime
		state.CompletedBursts = cycleIndex
	else
		phase = JigglePeekPhases.Return
		local back = within - outTime
		alpha = returnTime > TIME_EPSILON and (1 - back / returnTime) or 0
		state.PhaseElapsed = back
		state.PhaseRemaining = cycleTime - within
		state.PhaseTime = returnTime
		state.CompletedBursts = cycleIndex
	end
	alpha = clamp(alpha, 0, 1)
	local origin = coerceVector(state.Origin, ZERO)
	local dir = coerceVector(state.Direction, FORWARD)
	local distance = numberOr(state.OutDistance, 0) * alpha
	state.Phase = phase
	state.IsOut = phase == JigglePeekPhases.Out
	state.BurstIndex = burstIndex
	state.OffsetDistance = distance
	state.Offset = Vector3.new(dir.X * distance, 0, dir.Z * distance)
	state.Position = origin + state.Offset
	state.Remaining = math.max(totalTime - elapsed, 0)
	return state
end

function AI_ParkourEngine.StopJigglePeek(state)
	if type(state) ~= "table" then
		return nil
	end
	state.Active = false
	state.Finished = true
	state.Canceled = true
	state.Phase = JigglePeekPhases.Done
	state.PhaseTime = 0
	state.PhaseElapsed = 0
	state.PhaseRemaining = 0
	state.Remaining = 0
	state.IsOut = false
	state.Offset = ZERO
	state.OffsetDistance = 0
	state.Position = state.Origin
	return state
end

-- Jump pads: discovery, launch simulation, route planning --------------------------------

local JUMP_PAD_TAGS = { "JumpPad", "JumpPadActive", "LaunchPad" }
local JUMP_PAD_FLAG_ATTRS = { "JumpPad", "IsJumpPad" }
local JUMP_PAD_VELOCITY_ATTRS = { "JumpPadVelocity", "LaunchVelocity", "BoostVelocity" }
local JUMP_PAD_DIRECTION_ATTRS = { "JumpPadDirection", "LaunchDirection", "BoostDirection" }
local JUMP_PAD_POWER_ATTRS = { "JumpPadPower", "LaunchPower", "BoostPower" }
local JUMP_PAD_DEFAULT_MAX_DETOUR = 8.0

AI_ParkourEngine.JumpPadTags = JUMP_PAD_TAGS
AI_ParkourEngine.JumpPadDefaultVelocity = DEFAULT_JUMP_PAD_VELOCITY
AI_ParkourEngine.JumpPadDefaultMaxDetour = JUMP_PAD_DEFAULT_MAX_DETOUR

local function vectorAttr(instance, names)
	for _, name in ipairs(names) do
		local value = getAttribute(instance, name)
		local vector = coerceVector(value, nil)
		if vector ~= nil then
			return vector, name
		end
	end
	return nil, nil
end

-- ClassifyJumpPad reads one Instance and returns its launch descriptor, or nil
-- when the Instance is not a jump pad. A pad qualifies by tag (JumpPad /
-- JumpPadActive / LaunchPad), boolean flag attribute (JumpPad / IsJumpPad) or
-- explicit velocity/power attributes. Velocity wins over direction*power; the
-- fallback launch is (0, 120, 0).
function AI_ParkourEngine.ClassifyJumpPad(instance, options)
	if instance == nil then
		return nil
	end
	local opts = type(options) == "table" and options or {}
	local tagged = false
	local matchedTag = nil
	for _, tag in ipairs(JUMP_PAD_TAGS) do
		if hasTag(instance, tag) then
			tagged = true
			matchedTag = tag
			break
		end
	end

	local flagged = false
	for _, name in ipairs(JUMP_PAD_FLAG_ATTRS) do
		local value = getAttribute(instance, name)
		if value == true then
			flagged = true
			break
		elseif value ~= nil and value ~= false and type(value) ~= "boolean" then
			flagged = true
			break
		end
	end

	local velocityAttr, velocityName = vectorAttr(instance, JUMP_PAD_VELOCITY_ATTRS)
	local directionAttr, directionName = vectorAttr(instance, JUMP_PAD_DIRECTION_ATTRS)
	local powerValue, powerName = firstAttribute(instance, JUMP_PAD_POWER_ATTRS)
	local power = numberOr(powerValue, nil)

	local explicit = velocityAttr ~= nil or directionAttr ~= nil or power ~= nil
	local activeFlag = getAttribute(instance, "JumpPadActive")
	if activeFlag == false and not (tagged or flagged or explicit) then
		return nil
	end
	if not tagged and not flagged and not explicit then
		return nil
	end

	local position = AI_ParkourEngine.GetInstancePosition(instance) or coerceVector(opts.Origin, ZERO)
	local velocity = nil
	local usedDefault = false
	local source = "default"

	if velocityAttr ~= nil then
		velocity = velocityAttr
		source = velocityName or "velocity"
	elseif directionAttr ~= nil and power ~= nil then
		local dir = directionAttr.Magnitude > EPSILON and directionAttr.Unit or UP
		velocity = dir * power
		source = (directionName or "direction") .. "*" .. (powerName or "power")
	elseif power ~= nil then
		velocity = Vector3.new(0, power, 0)
		source = powerName or "power"
	elseif directionAttr ~= nil then
		local dir = directionAttr.Magnitude > EPSILON and directionAttr.Unit or UP
		velocity = dir * DEFAULT_JUMP_PAD_VELOCITY.Y
		source = (directionName or "direction") .. "*default"
	end
	if velocity == nil or velocity.Magnitude <= EPSILON then
		velocity = DEFAULT_JUMP_PAD_VELOCITY
		usedDefault = true
		source = "default"
	end

	local name = instance.Name
	if type(name) ~= "string" then
		name = tostring(name or "JumpPad")
	end
	return {
		Instance = instance,
		Name = name,
		Position = position,
		Velocity = velocity,
		Speed = velocity.Magnitude,
		Power = velocity.Magnitude,
		Direction = velocity.Magnitude > EPSILON and velocity.Unit or UP,
		Tagged = tagged,
		Tag = matchedTag,
		Flagged = flagged,
		Default = usedDefault,
		Source = source,
	}
end

local function padDistance(origin, pad)
	local delta = pad.Position - origin
	return delta.Magnitude
end

-- FindJumpPads collects jump pads within Radius (default JumpPadSearchRadius = 25)
-- from origin: tagged instances via CollectionService, explicit Candidates, and a
-- workspace descendant fallback scan capped at ScanLimit (default 1024) when the
-- first two passes produced nothing. Result is sorted by distance, then name.
function AI_ParkourEngine.FindJumpPads(origin, options)
	local opts = type(options) == "table" and options or {}
	local o = coerceVector(origin, opts.Origin) or ZERO
	local t = AI_ParkourEngine.ResolveTuning(opts.Tuning or opts)
	local radius = math.max(numberOr(opts.Radius, t.JumpPadSearchRadius), 0)

	local seen = {}
	local classified = {}
	local function consider(instance)
		if instance == nil or seen[instance] then
			return
		end
		seen[instance] = true
		local pad = AI_ParkourEngine.ClassifyJumpPad(instance, opts)
		if pad ~= nil then
			table.insert(classified, pad)
		end
	end

	local explicit = opts.Candidates or opts.JumpPads or opts.Pads
	if explicit ~= nil then
		local isList = type(explicit) == "table" and explicit.ClassName == nil and explicit._children == nil
		if isList then
			for _, instance in ipairs(explicit) do
				consider(instance)
			end
		else
			consider(explicit)
		end
	end
	for _, tag in ipairs(JUMP_PAD_TAGS) do
		for _, instance in ipairs(getTagged(tag)) do
			consider(instance)
		end
	end

	local scanWorkspace = opts.ScanWorkspace == true or (#classified == 0 and opts.ScanWorkspace ~= false)
	if scanWorkspace then
		local limit = math.max(math.floor(numberOr(opts.ScanLimit, 1024)), 0)
		local scanned = 0
		for _, instance in ipairs(getDescendants(workspace)) do
			if scanned >= limit then
				break
			end
			scanned += 1
			consider(instance)
		end
	end

	local pads = {}
	for _, pad in ipairs(classified) do
		pad.Distance = padDistance(o, pad)
		if pad.Distance <= radius + TIME_EPSILON then
			table.insert(pads, pad)
		end
	end
	table.sort(pads, function(a, b)
		if math.abs(a.Distance - b.Distance) > 1e-9 then
			return a.Distance < b.Distance
		end
		if a.Name ~= b.Name then
			return a.Name < b.Name
		end
		return a.Position.X ~= b.Position.X and a.Position.X < b.Position.X or a.Position.Z < b.Position.Z
	end)
	return pads
end

-- SimulateJumpPadLaunch flies the pad's launch velocity ballistically until it
-- returns to LandingY (default: the launch origin's Y). Success is false when
-- the velocity cannot give a positive flight time.
function AI_ParkourEngine.SimulateJumpPadLaunch(pad, origin, options)
	local opts = type(options) == "table" and options or {}
	local descriptor = pad
	if type(pad) ~= "table" or pad.Velocity == nil then
		descriptor = AI_ParkourEngine.ClassifyJumpPad(pad, opts)
	end
	if descriptor == nil then
		return { Success = false, Reason = "not_a_jump_pad", Gravity = 0, FlightTime = nil }
	end
	local o = coerceVector(origin, descriptor.Position or ZERO)
	local velocity = coerceVector(descriptor.Velocity, DEFAULT_JUMP_PAD_VELOCITY)
	local gravity = numberOr(opts.Gravity, AI_MathAndPhysics.GetWorldGravity())
	if gravity <= 0 then
		return {
			Success = false,
			Reason = "gravity",
			Pad = descriptor,
			Instance = descriptor.Instance,
			Origin = o,
			Velocity = velocity,
			Gravity = gravity,
			FlightTime = nil,
		}
	end
	local landingY = numberOr(opts.LandingY, numberOr(opts.TargetY, o.Y))
	local rise = landingY - o.Y
	local flightTime = AI_ParkourEngine.SolveFlightTime(velocity.Y, rise, gravity)
	local success = flightTime ~= nil and flightTime > TIME_EPSILON
	if not success then
		return {
			Success = false,
			Reason = "unreachable",
			Pad = descriptor,
			Instance = descriptor.Instance,
			Origin = o,
			Velocity = velocity,
			Gravity = gravity,
			Rise = rise,
			LandingY = landingY,
			FlightTime = nil,
		}
	end
	local landing = Vector3.new(o.X + velocity.X * flightTime, landingY, o.Z + velocity.Z * flightTime)
	local apexHeight = o.Y + (velocity.Y * velocity.Y) / (2 * gravity)
	return {
		Success = true,
		Pad = descriptor,
		Instance = descriptor.Instance,
		Origin = o,
		Velocity = velocity,
		Gravity = gravity,
		Rise = rise,
		LandingY = landingY,
		FlightTime = flightTime,
		Duration = flightTime,
		ApexTime = velocity.Y / gravity,
		ApexHeight = apexHeight,
		LandingPosition = landing,
		Landing = landing,
		HorizontalDistance = AI_MathAndPhysics.HorizontalDistance(o, landing),
	}
end

-- PlanJumpPadRoute scores each pad as approach(origin -> pad) + flight + walk
-- (landing -> destination) against walking direct. Use is true for the best
-- route when total <= direct + MaxDetour (default 8 studs).
function AI_ParkourEngine.PlanJumpPadRoute(origin, destination, options)
	local opts = type(options) == "table" and options or {}
	local o = coerceVector(origin, opts.Origin) or ZERO
	local dest = coerceVector(destination, opts.Destination) or ZERO
	local t = AI_ParkourEngine.ResolveTuning(opts.Tuning or opts)
	local direct = AI_MathAndPhysics.HorizontalDistance(o, dest)
	local gravity = numberOr(opts.Gravity, AI_MathAndPhysics.GetWorldGravity())
	local maxDetour = numberOr(opts.MaxDetour, JUMP_PAD_DEFAULT_MAX_DETOUR)
	local destinationY = numberOr(opts.DestinationY, dest.Y)
	local pads = opts.JumpPads or opts.Pads or opts.Candidates
	if type(pads) ~= "table" or pads.ClassName ~= nil then
		pads = AI_ParkourEngine.FindJumpPads(o, opts)
	end

	local routes = {}
	for _, pad in ipairs(pads) do
		local descriptor = pad
		if type(pad) ~= "table" or pad.Velocity == nil then
			descriptor = AI_ParkourEngine.ClassifyJumpPad(pad, opts)
		end
		if descriptor ~= nil and descriptor.Position ~= nil then
			local approach = AI_MathAndPhysics.HorizontalDistance(o, descriptor.Position)
			local simulation = AI_ParkourEngine.SimulateJumpPadLaunch(descriptor, descriptor.Position, {
				Gravity = gravity,
				LandingY = destinationY,
				Rise = destinationY - descriptor.Position.Y,
			})
			if simulation.Success then
				local walk = AI_MathAndPhysics.HorizontalDistance(simulation.LandingPosition, dest)
				local total = approach + walk
				table.insert(routes, {
					Pad = descriptor,
					Instance = descriptor.Instance,
					Name = descriptor.Name,
					Approach = approach,
					Walk = walk,
					WalkAfter = walk,
					Total = total,
					Direct = direct,
					Detour = total - direct,
					Save = direct - total,
					LandingPosition = simulation.LandingPosition,
					FlightTime = simulation.FlightTime,
					ApexHeight = simulation.ApexHeight,
					Simulation = simulation,
					Use = total <= direct + maxDetour + TIME_EPSILON,
				})
			end
		end
	end
	table.sort(routes, function(a, b)
		if math.abs(a.Total - b.Total) > 1e-9 then
			return a.Total < b.Total
		end
		if a.Name ~= b.Name then
			return a.Name < b.Name
		end
		return a.Approach < b.Approach
	end)

	local best = routes[1]
	local use = best ~= nil and best.Total <= direct + maxDetour + TIME_EPSILON
	return {
		Found = best ~= nil,
		Use = use,
		Direct = direct,
		DirectDistance = direct,
		Total = best ~= nil and best.Total or direct,
		Distance = best ~= nil and best.Total or direct,
		Detour = best ~= nil and best.Detour or 0,
		Save = best ~= nil and best.Save or 0,
		MaxDetour = maxDetour,
		Pad = best ~= nil and best.Pad or nil,
		Instance = best ~= nil and best.Instance or nil,
		Name = best ~= nil and best.Name or nil,
		Approach = best ~= nil and best.Approach or nil,
		Walk = best ~= nil and best.Walk or nil,
		WalkAfter = best ~= nil and best.WalkAfter or nil,
		LandingPosition = best ~= nil and best.LandingPosition or nil,
		FlightTime = best ~= nil and best.FlightTime or nil,
		Origin = o,
		Destination = dest,
		DestinationY = destinationY,
		Gravity = gravity,
		Radius = math.max(numberOr(opts.Radius, t.JumpPadSearchRadius), 0),
		Routes = routes,
	}
end

AI_ParkourEngine.CollectJumpPads = AI_ParkourEngine.FindJumpPads
AI_ParkourEngine.PlanJumpPad = AI_ParkourEngine.PlanJumpPadRoute

-- Path spacing + PathfindingService wrapper ---------------------------------------------

-- SpacePathWaypoints resamples a polyline so consecutive waypoints are at most
-- `spacing` studs apart: it emits the first point, every accumulated-distance
-- multiple of spacing along the polyline, and the exact final endpoint. Input
-- entries may be Vector3 values or tables carrying .Position. Duplicate points
-- are dropped. spacing <= 0 returns the deduped vertices only.
function AI_ParkourEngine.SpacePathWaypoints(waypoints, spacing)
	if type(waypoints) ~= "table" then
		return {}
	end
	local step = numberOr(spacing, 3.0)
	local points = {}
	for _, entry in ipairs(waypoints) do
		local position = coerceVector(entry, nil)
		if position ~= nil then
			local last = points[#points]
			if last == nil or (position - last).Magnitude > 1e-6 then
				table.insert(points, position)
			end
		end
	end
	if #points <= 1 then
		return points
	end
	local out = { points[1] }
	if step <= EPSILON then
		for index = 2, #points do
			table.insert(out, points[index])
		end
		return out
	end

	local accumulated = 0
	local nextEmit = step
	for index = 1, #points - 1 do
		local a = points[index]
		local b = points[index + 1]
		local delta = b - a
		local segmentLength = delta.Magnitude
		if segmentLength > EPSILON then
			local direction = delta / segmentLength
			while nextEmit <= accumulated + segmentLength - 1e-9 do
				local distanceIntoSegment = nextEmit - accumulated
				local candidate = a + direction * distanceIntoSegment
				local last = out[#out]
				if last == nil or (candidate - last).Magnitude > 1e-6 then
					table.insert(out, candidate)
				end
				nextEmit += step
			end
			accumulated += segmentLength
		end
	end

	local finalPoint = points[#points]
	local last = out[#out]
	if last == nil or (finalPoint - last).Magnitude > 1e-6 then
		table.insert(out, finalPoint)
	end
	return out
end

AI_ParkourEngine.SpacePath = AI_ParkourEngine.SpacePathWaypoints

local function isPathStatusSuccess(status)
	if status == nil then
		return false
	end
	local enum = Enum and Enum.PathStatus and Enum.PathStatus.Success
	if enum ~= nil and status == enum then
		return true
	end
	local text = tostring(status)
	return text == "Success" or text == "Enum.PathStatus.Success"
end

-- BuildPath runs PathfindingService:CreatePath -> ComputeAsync -> GetWaypoints
-- behind pcall guards, then resamples the waypoint positions with
-- SpacePathWaypoints. Returns { Success, Status, Error, Waypoints, Points,
-- RawWaypoints, Actions, Spacing, Path, AgentParams }.
function AI_ParkourEngine.BuildPath(start, endPosition, options)
	local opts = type(options) == "table" and options or {}
	local t = AI_ParkourEngine.ResolveTuning(opts.Tuning or opts)
	local spacing = numberOr(opts.Spacing, numberOr(opts.PathWaypointSpacing, t.PathWaypointSpacing))
	local startPos = coerceVector(start, nil)
	local endPos = coerceVector(endPosition, nil)
	local result = {
		Success = false,
		Status = "NotComputed",
		Error = nil,
		Waypoints = {},
		Points = {},
		RawWaypoints = {},
		Actions = {},
		Spacing = spacing,
		Path = nil,
		AgentParams = nil,
		Start = startPos,
		Finish = endPos,
	}
	if startPos == nil or endPos == nil then
		result.Status = "InvalidArgument"
		result.Error = "start and end must be Vector3 coordinates"
		return result
	end

	local service = getService("PathfindingService")
	if service == nil then
		result.Status = "NoService"
		result.Error = "PathfindingService unavailable"
		return result
	end

	local agentParams = {
		AgentRadius = numberOr(opts.AgentRadius, 2),
		AgentHeight = numberOr(opts.AgentHeight, 5),
		AgentCanJump = boolOr(opts.AgentCanJump, true),
		AgentCanClimb = boolOr(opts.AgentCanClimb, false),
	}
	if isFiniteNumber(opts.WaypointSpacing) then
		agentParams.WaypointSpacing = opts.WaypointSpacing
	end
	if type(opts.AgentParams) == "table" then
		for key, value in pairs(opts.AgentParams) do
			agentParams[key] = value
		end
	end
	if type(opts.Costs) == "table" then
		local costs = {}
		local actionEnum = Enum and Enum.PathWaypointAction
		for action, cost in pairs(opts.Costs) do
			local key = action
			if actionEnum ~= nil and type(action) == "string" then
				if string.lower(action) == "jump" then
					key = actionEnum.Jump
				elseif string.lower(action) == "walk" then
					key = actionEnum.Walk
				end
			end
			costs[key] = cost
		end
		agentParams.Costs = costs
	end
	result.AgentParams = agentParams

	local createOk, path = pcall(function()
		return service:CreatePath(agentParams)
	end)
	if not createOk or path == nil then
		result.Status = "CreatePathFailed"
		result.Error = "CreatePath failed: " .. tostring(path)
		return result
	end
	result.Path = path

	local computeOk, computeError = pcall(function()
		return path:ComputeAsync(startPos, endPos)
	end)
	if not computeOk then
		result.Status = "ComputeFailed"
		result.Error = "ComputeAsync failed: " .. tostring(computeError)
		return result
	end

	local statusOk, status = pcall(function()
		return path.Status
	end)
	if not statusOk then
		result.Status = "StatusFailed"
		result.Error = "Status read failed: " .. tostring(status)
		return result
	end
	result.Status = status
	if not isPathStatusSuccess(status) then
		result.Error = "Path status: " .. tostring(status)
		return result
	end

	local waypointsOk, rawWaypoints = pcall(function()
		return path:GetWaypoints()
	end)
	if not waypointsOk or type(rawWaypoints) ~= "table" then
		result.Status = "WaypointsFailed"
		result.Error = "GetWaypoints failed: " .. tostring(rawWaypoints)
		return result
	end
	result.RawWaypoints = rawWaypoints

	local positions = {}
	for _, waypoint in ipairs(rawWaypoints) do
		local position = coerceVector(waypoint, nil)
		if position ~= nil then
			table.insert(positions, position)
			local okAction, action = pcall(function()
				return waypoint.Action
			end)
			if okAction and action ~= nil then
				table.insert(result.Actions, action)
			end
		end
	end
	if #positions == 0 then
		result.Status = "NoWaypoints"
		result.Error = "GetWaypoints returned no positions"
		return result
	end
	result.Points = positions
	result.Waypoints = AI_ParkourEngine.SpacePathWaypoints(positions, spacing)
	result.Success = true
	result.Status = (Enum and Enum.PathStatus and Enum.PathStatus.Success) or "Success"
	return result
end

AI_ParkourEngine.FindPath = AI_ParkourEngine.BuildPath

-- Controller: per-NPC 60 Hz locomotion ------------------------------------------------

local Controller = {}
Controller.__index = Controller
AI_ParkourEngine.Controller = Controller

local SLIDE_CANCEL_MOMENTUM_TIME = 0.12
local JUMP_PAD_REFRESH_INTERVAL = 0.5
local DEFAULT_REACH_RADIUS = 1.5

local function isVectorLike(value)
	return type(value) == "table" and isFiniteNumber(value.X) and isFiniteNumber(value.Y) and isFiniteNumber(value.Z)
end

local function flatWish(value)
	local vector = coerceVector(value, nil)
	if vector == nil then
		return ZERO
	end
	local flat = Vector3.new(vector.X, 0, vector.Z)
	if flat.Magnitude > EPSILON then
		return flat.Unit
	end
	return ZERO
end

-- Settings / tuning / accessors --------------------------------------------------------

function Controller:ApplySettings(settings, changedName)
	if self.Destroyed then
		return self.Attributes
	end
	self.Settings = settings
	local overrides = self.AttributeOverrides or self.FallbackOverrides
	self.Attributes = AI_ParkourEngine.ResolveMovementAttributes(settings, overrides)
	self.LastSettingsChange = changedName
	self.HipHeight = AI_ParkourEngine.ResolveHipHeight(self.State, self.Tuning)
	self.DesiredHipHeight = self.HipHeight
	return self.Attributes
end

function Controller:ApplyTuning(overrides)
	if self.Destroyed then
		return self.Tuning
	end
	self.TuningOverrides = type(overrides) == "table" and overrides or nil
	self.Tuning = AI_ParkourEngine.ResolveTuning(self.TuningOverrides)
	self.HipHeight = AI_ParkourEngine.ResolveHipHeight(self.State, self.Tuning)
	self.DesiredHipHeight = self.HipHeight
	return self.Tuning
end

function Controller:GetTuning()
	return self.Tuning
end

function Controller:GetMovement()
	return self.Attributes
end

function Controller:GetSettings()
	return self.Settings
end

function Controller:GetRootPart()
	if self.Destroyed then
		return nil
	end
	if self.RootPart ~= nil then
		return self.RootPart
	end
	local model = self.NpcModel
	if model == nil then
		return nil
	end
	local root = findFirstChildDeep(model, "HumanoidRootPart")
	if root == nil then
		local primary = readVector(model, "PrimaryPart")
		if primary ~= nil then
			root = primary
		end
	end
	if root == nil and isA(model, "BasePart") then
		root = model
	end
	self.RootPart = root
	return root
end

function Controller:GetHumanoid()
	if self.Destroyed then
		return nil
	end
	if self.Humanoid ~= nil then
		return self.Humanoid
	end
	local model = self.NpcModel
	if model == nil then
		return nil
	end
	local humanoid = findFirstChildOfClass(model, "Humanoid")
	if humanoid == nil then
		local ok, direct = pcall(function()
			return model.Humanoid
		end)
		if ok and direct ~= nil then
			humanoid = direct
		end
	end
	self.Humanoid = humanoid
	return humanoid
end

function Controller:GetPosition()
	local root = self:GetRootPart()
	local position = root ~= nil and AI_ParkourEngine.GetInstancePosition(root) or nil
	if position == nil then
		position = AI_ParkourEngine.GetInstancePosition(self.NpcModel)
	end
	if position == nil then
		position = self.LastPosition or ZERO
	end
	self.LastPosition = position
	return position
end

function Controller:GetFacingDirection()
	local current = flatWish(self.WishDirection)
	if current.Magnitude > EPSILON then
		return current
	end
	local root = self:GetRootPart()
	if root ~= nil then
		local cframe = readVector(root, "CFrame")
		if cframe ~= nil and cframe.LookVector ~= nil then
			local look = flatWish(cframe.LookVector)
			if look.Magnitude > EPSILON then
				return look
			end
		end
	end
	return FORWARD
end

function Controller:SetVelocity(velocity)
	if self.Destroyed then
		return self.Velocity
	end
	self.Velocity = coerceVector(velocity, ZERO)
	return self.Velocity
end

function Controller:GetVelocity()
	return self.Velocity
end

function Controller:GetWishDirection()
	return self.WishDirection
end

function Controller:SetWishDirection(direction)
	if self.Destroyed then
		return self.WishDirection
	end
	self.WishDirection = flatWish(direction)
	return self.WishDirection
end

function Controller:SetMoveInput(x, z)
	local vector
	if isVectorLike(x) then
		vector = Vector3.new(x.X, 0, x.Z)
	else
		vector = Vector3.new(numberOr(x, 0), 0, numberOr(z, 0))
	end
	return self:SetWishDirection(vector)
end

-- Grounding / timers -------------------------------------------------------------------

function Controller:SetGrounded(grounded, groundNormal, now)
	if self.Destroyed then
		return self
	end
	local isGrounded = grounded == true
	local wasGrounded = self.Grounded
	local time = now ~= nil and numberOr(now, self.Clock) or self.Clock
	if isGrounded then
		local normal = coerceVector(groundNormal, self.GroundNormal) or UP
		if normal.Y < 0 then
			normal = -normal
		end
		self.GroundNormal = normal
		if not wasGrounded then
			self.LandCount += 1
			self.LastLandingNormal = normal
		end
		self.LastLandTime = time
		self.BhopActive = false
	else
		if wasGrounded then
			self.LastTakeoffTime = time
		end
		if groundNormal ~= nil then
			self.GroundNormal = coerceVector(groundNormal, self.GroundNormal) or self.GroundNormal
		end
	end
	self.Grounded = isGrounded
	return self
end

function Controller:NotifyLanded(groundNormal, now)
	return self:SetGrounded(true, groundNormal, now)
end

function Controller:GetTimeSinceLand()
	if self.LastLandTime == nil then
		return math.huge
	end
	return math.max(self.Clock - self.LastLandTime, 0)
end

-- Path ---------------------------------------------------------------------------------

local function extractWaypoints(list)
	local out = {}
	if type(list) ~= "table" then
		return out
	end
	for _, entry in ipairs(list) do
		local position = coerceVector(entry, nil)
		if position ~= nil then
			table.insert(out, position)
		end
	end
	return out
end

function Controller:SetPath(path, options)
	if self.Destroyed then
		return self:GetPath()
	end
	local opts = type(options) == "table" and options or {}
	local spacing = numberOr(opts.Spacing, self.Tuning.PathWaypointSpacing)
	local waypoints = {}
	if type(path) == "table" then
		if type(path.Waypoints) == "table" then
			waypoints = extractWaypoints(path.Waypoints)
		elseif type(path.Points) == "table" then
			waypoints = AI_ParkourEngine.SpacePathWaypoints(extractWaypoints(path.Points), spacing)
		else
			waypoints = AI_ParkourEngine.SpacePathWaypoints(extractWaypoints(path), spacing)
		end
	end
	self.PathWaypoints = waypoints
	local index = math.floor(numberOr(opts.Index, 1))
	self.PathIndex = clamp(index, 1, math.max(#waypoints, 1))
	if opts.FollowPath ~= nil then
		self.FollowPath = opts.FollowPath == true
	end
	if self.FollowPath then
		self.WishDirection = self:GetPathDirection() or ZERO
	end
	return self.PathWaypoints
end

function Controller:ClearPath()
	if self.Destroyed then
		return self
	end
	self.PathWaypoints = {}
	self.PathIndex = 1
	if self.FollowPath then
		self.WishDirection = ZERO
	end
	return self
end

function Controller:GetPath()
	return self.PathWaypoints or {}
end

function Controller:GetPathIndex()
	return self.PathIndex or 1
end

function Controller:GetCurrentWaypoint()
	local waypoints = self.PathWaypoints
	if waypoints == nil then
		return nil
	end
	return waypoints[self.PathIndex or 1]
end

function Controller:IsPathComplete()
	return self:GetCurrentWaypoint() == nil
end

function Controller:GetPathDirection()
	local waypoint = self:GetCurrentWaypoint()
	if waypoint == nil then
		return nil
	end
	local position = self:GetPosition()
	local delta = Vector3.new(waypoint.X - position.X, 0, waypoint.Z - position.Z)
	if delta.Magnitude <= EPSILON then
		return nil
	end
	return delta.Unit
end

function Controller:AdvancePath(steps)
	if self.Destroyed then
		return nil
	end
	local waypoints = self.PathWaypoints or {}
	local count = math.max(math.floor(numberOr(steps, 1)), 1)
	self.PathIndex = math.min((self.PathIndex or 1) + count, #waypoints + 1)
	return self:GetCurrentWaypoint()
end

-- Slide --------------------------------------------------------------------------------

function Controller:CanSlide()
	return AI_ParkourEngine.CanSlide(self.SlideCooldownLeft, self.Grounded, self.Slide)
end

function Controller:RequestSlide(options)
	if self.Destroyed then
		return nil
	end
	local opts = type(options) == "table" and options or {}
	if self.Vault ~= nil then
		return nil
	end
	if not AI_ParkourEngine.CanSlide(self.SlideCooldownLeft, self.Grounded, self.Slide) then
		return nil
	end
	local now = numberOr(opts.Now, self.Clock)
	local velocity = coerceVector(opts.Velocity, self.Velocity)
	local normal = coerceVector(opts.Normal, self.GroundNormal) or UP
	local direction = coerceVector(opts.Direction, self.WishDirection)
	local slide = AI_ParkourEngine.StartSlide(velocity, normal, direction, self.Tuning, self.Attributes, now)
	self.Slide = slide
	self.SlideCount += 1
	self.SlideCancelTimer = 0
	self.SlideCooldownLeft = slide.CooldownTotal
	self.Velocity = Vector3.new(slide.Velocity.X, self.Grounded and 0 or slide.Velocity.Y, slide.Velocity.Z)
	self.State = States.Slide
	self.Action = Actions.Slide
	self.HipHeight = AI_ParkourEngine.ResolveHipHeight(States.Slide, self.Tuning)
	self.DesiredHipHeight = self.HipHeight
	return slide
end

function Controller:CancelSlide()
	if self.Destroyed then
		return nil
	end
	if self.Slide == nil or self.Slide.Active ~= true then
		return nil
	end
	local result = AI_ParkourEngine.CancelSlide(self.Slide, self.Tuning, self.Clock, self.Attributes)
	self.LastSlide = self.Slide
	self.Slide = nil
	self.SlideCancelCount += 1
	self.SlideEndCount += 1
	self.SlideCooldownLeft = result.CooldownLeft
	self.SlideCancelTimer = SLIDE_CANCEL_MOMENTUM_TIME
	self.Velocity = result.Velocity
	self.State = States.SlideCancel
	self.Action = Actions.SlideCancel
	self.HipHeight = AI_ParkourEngine.ResolveHipHeight(States.SlideCancel, self.Tuning)
	self.DesiredHipHeight = self.HipHeight
	return result
end

function Controller:GetSlide()
	return self.Slide
end

function Controller:GetLastSlide()
	return self.LastSlide
end

function Controller:GetSlideCooldown()
	return self.SlideCooldownLeft
end

function Controller:IsSliding()
	return self.Slide ~= nil and self.Slide.Active == true
end

-- Crouch duck --------------------------------------------------------------------------

function Controller:Duck(options)
	if self.Destroyed then
		return nil
	end
	local opts = type(options) == "table" and options or {}
	local now = numberOr(opts.Now, self.Clock)
	if self.DuckState ~= nil and self.DuckState.Active == true then
		self.LastDuck = self.DuckState
	end
	local state = AI_ParkourEngine.StartCrouchDuck(now, self.Tuning)
	self.DuckState = state
	self.DuckCount += 1
	self.State = States.Duck
	self.Action = Actions.Duck
	self.HipHeight = AI_ParkourEngine.ResolveHipHeight(States.Duck, self.Tuning)
	self.DesiredHipHeight = self.HipHeight
	return state
end

Controller.CrouchDuck = Controller.Duck

function Controller:GetDuck()
	return self.DuckState
end

function Controller:GetLastDuck()
	return self.LastDuck
end

function Controller:SetCrouch(enabled)
	if self.Destroyed then
		return self.Crouching == true
	end
	self.Crouching = enabled == true
	return self.Crouching
end

function Controller:IsCrouching()
	return self.Crouching == true
end

-- Jiggle peek --------------------------------------------------------------------------

function Controller:StartJigglePeek(directionOrOptions, maybeOptions)
	if self.Destroyed then
		return nil
	end
	local direction = nil
	local opts = {}
	if type(directionOrOptions) == "table" and not isVectorLike(directionOrOptions) then
		opts = directionOrOptions
	else
		direction = directionOrOptions
		opts = type(maybeOptions) == "table" and maybeOptions or {}
	end
	local origin = self:GetPosition()
	local dir = coerceVector(direction, self:GetFacingDirection()) or self:GetFacingDirection()
	if self.JigglePeek ~= nil and self.JigglePeek.Active == true then
		self.LastJigglePeek = AI_ParkourEngine.StopJigglePeek(self.JigglePeek)
	end
	local merged = {}
	for key, value in pairs(opts) do
		merged[key] = value
	end
	merged.Tuning = self.Tuning
	merged.Rng = opts.Rng or opts.Random or opts.BurstRoll or self.Rng
	merged.Now = numberOr(opts.Now, self.Clock)
	local state = AI_ParkourEngine.StartJigglePeek(origin, dir, merged)
	self.JigglePeek = state
	self.JigglePeekCount += 1
	self.State = States.JigglePeek
	self.Action = Actions.JigglePeek
	self.HipHeight = AI_ParkourEngine.ResolveHipHeight(States.JigglePeek, self.Tuning)
	self.DesiredHipHeight = self.HipHeight
	return state
end

function Controller:StopJigglePeek()
	if self.Destroyed then
		return nil
	end
	if self.JigglePeek == nil then
		return nil
	end
	local state = AI_ParkourEngine.StopJigglePeek(self.JigglePeek)
	self.LastJigglePeek = state
	self.JigglePeek = nil
	return state
end

function Controller:GetJigglePeek()
	return self.JigglePeek
end

function Controller:GetLastJigglePeek()
	return self.LastJigglePeek
end

function Controller:IsJiggling()
	return self.JigglePeek ~= nil and self.JigglePeek.Active == true
end

-- Controller: obstacle scan / vault / jump / jump pads / snapshots ------------------------

function Controller:ScanObstacles(direction, options)
	if self.Destroyed then
		return nil
	end
	local opts = {}
	if type(options) == "table" then
		for key, value in pairs(options) do
			opts[key] = value
		end
	end
	local dir = coerceVector(direction, nil)
	if dir == nil then
		local wish = flatWish(self.WishDirection)
		dir = wish.Magnitude > EPSILON and wish or self:GetFacingDirection()
	end
	opts.Tuning = self.Tuning
	if opts.RaycastParams == nil then
		opts.RaycastParams = self.RaycastParams
	end
	if opts.Exclude == nil then
		opts.Exclude = self.NpcModel
	end
	if opts.ExtraExcludes == nil then
		opts.ExtraExcludes = self.ExtraExcludes
	end
	local scan = AI_ParkourEngine.ScanObstacles(self:GetPosition(), dir, opts)
	self.Obstacle = scan
	self.LastObstacleScanTime = self.Clock
	self.ObstacleScanCount += 1
	return scan
end

function Controller:AdoptVault(state, scan)
	self.Vault = state
	self.VaultCount += 1
	self.Grounded = false
	self.LastTakeoffTime = self.Clock
	self.Velocity = state.Velocity
	if scan ~= nil then
		self.LastObstacle = scan
	end
	self.State = States.Vault
	self.Action = Actions.Vault
	self.HipHeight = AI_ParkourEngine.ResolveHipHeight(States.Vault, self.Tuning)
	self.DesiredHipHeight = self.HipHeight
	return state
end

function Controller:TryVault(scan)
	if self.Destroyed then
		return nil
	end
	if self.Slide ~= nil or (self.Vault ~= nil and self.Vault.Active) then
		return nil
	end
	local target = scan
	if target == nil then
		target = self:ScanObstacles(nil, nil)
	end
	if type(target) ~= "table" or target.Vaultable ~= true then
		return nil
	end
	local state = AI_ParkourEngine.StartVault(self:GetPosition(), target.Direction, {
		Tuning = self.Tuning,
		Velocity = target.VaultVelocity,
		LandingPosition = target.LandingPosition,
		Gravity = self.Options.Gravity,
		Now = self.Clock,
	})
	if state == nil then
		return nil
	end
	return self:AdoptVault(state, target)
end

function Controller:TryMantle(options)
	if self.Destroyed then
		return nil
	end
	local opts = type(options) == "table" and options or {}
	local direction = coerceVector(opts.Direction, nil)
	local scan = self:ScanObstacles(direction, opts)
	if scan == nil or scan.Vaultable ~= true then
		return nil
	end
	return self:TryVault(scan)
end

function Controller:BeginVault(options)
	if self.Destroyed then
		return nil
	end
	if self.Vault ~= nil and self.Vault.Active then
		return nil
	end
	local opts = type(options) == "table" and options or {}
	local merged = {}
	for key, value in pairs(opts) do
		merged[key] = value
	end
	merged.Tuning = self.Tuning
	if merged.Gravity == nil and self.Options.Gravity ~= nil then
		merged.Gravity = self.Options.Gravity
	end
	if merged.Now == nil then
		merged.Now = self.Clock
	end
	local origin = coerceVector(opts.Origin, self:GetPosition()) or self:GetPosition()
	local direction = coerceVector(opts.Direction, nil) or self:GetFacingDirection()
	local state = AI_ParkourEngine.StartVault(origin, direction, merged)
	if state == nil then
		return nil
	end
	return self:AdoptVault(state, opts.Scan)
end

function Controller:GetVault()
	return self.Vault
end

function Controller:GetLastVault()
	return self.LastVault
end

function Controller:GetObstacle()
	return self.Obstacle
end

-- Jump / bhop --------------------------------------------------------------------------

function Controller:RequestJump(jumpVelocity, options)
	if self.Destroyed then
		return nil
	end
	local opts = type(options) == "table" and options or {}
	local velocityOverride = jumpVelocity
	if type(jumpVelocity) == "table" and not isVectorLike(jumpVelocity) then
		opts = jumpVelocity
		velocityOverride = nil
	end
	local resolved = {}
	for key, value in pairs(opts) do
		resolved[key] = value
	end
	if velocityOverride == nil and resolved.JumpVelocity ~= nil then
		velocityOverride = resolved.JumpVelocity
	end
	local sinceLand = self:GetTimeSinceLand()
	local result = AI_ParkourEngine.ResolveJump(self.Velocity, velocityOverride, sinceLand, self.Grounded, self.Attributes, resolved)
	if result == nil then
		return nil
	end
	self.Velocity = result.Velocity
	self.Grounded = false
	self.LastTakeoffTime = self.Clock
	self.LastJump = result
	self.JumpCount += 1
	if result.Chained then
		self.BhopCount += 1
		self.BhopChain += 1
		self.BhopActive = true
	else
		self.BhopChain = 0
		self.BhopActive = false
	end
	self.State = result.Chained and States.Bhop or States.Airborne
	self.Action = result.Chained and Actions.Bhop or Actions.Jump
	self.HipHeight = AI_ParkourEngine.ResolveHipHeight(self.State, self.Tuning)
	self.DesiredHipHeight = self.HipHeight
	return result
end

function Controller:GetLastJump()
	return self.LastJump
end

function Controller:GetBhopChain()
	return self.BhopChain
end

-- Jump pads ----------------------------------------------------------------------------

function Controller:RefreshJumpPads()
	if self.Destroyed then
		return {}
	end
	local pads = AI_ParkourEngine.FindJumpPads(self:GetPosition(), {
		Tuning = self.Tuning,
		Candidates = self.Options.JumpPadCandidates,
	})
	self.JumpPads = pads
	self.LastJumpPadRefreshTime = self.Clock
	return pads
end

function Controller:GetJumpPads()
	return self.JumpPads or {}
end

function Controller:RouteTo(destination, options)
	if self.Destroyed then
		return nil
	end
	local opts = {}
	if type(options) == "table" then
		for key, value in pairs(options) do
			opts[key] = value
		end
	end
	opts.Tuning = self.Tuning
	if opts.JumpPads == nil and self.JumpPads ~= nil and #self.JumpPads > 0 then
		opts.JumpPads = self.JumpPads
	end
	local route = AI_ParkourEngine.PlanJumpPadRoute(self:GetPosition(), destination, opts)
	self.LastJumpPadRoute = route
	return route
end

function Controller:GetJumpPadRoute()
	return self.LastJumpPadRoute
end

-- Character application + snapshot -----------------------------------------------------

function Controller:ApplyCharacter()
	if self.Destroyed then
		return self
	end
	local humanoid = self:GetHumanoid()
	local root = self:GetRootPart()
	local walkSpeed = numberOr(self.Attributes and self.Attributes.BaseWalkSpeed, 20)
	if self.Slide ~= nil and self.Slide.Active then
		walkSpeed = math.max(walkSpeed, self.Slide.Speed)
	end
	if humanoid ~= nil then
		local hipHeight = self.HipHeight
		local speed = walkSpeed
		pcall(function()
			humanoid.HipHeight = hipHeight
		end)
		pcall(function()
			humanoid.WalkSpeed = speed
		end)
	end
	if root ~= nil and self.ApplyVelocity ~= false then
		local velocity = self.Velocity
		pcall(function()
			root.AssemblyLinearVelocity = velocity
		end)
	end
	self.AppliedWalkSpeed = walkSpeed
	return self
end

function Controller:GetState()
	return self.State
end

function Controller:GetHipHeight()
	return self.HipHeight
end

function Controller:GetAttributes()
	return self.Attributes
end

function Controller:GetSnapshot()
	if self.Destroyed then
		return {
			Destroyed = true,
			Timestamp = self.Clock,
			FrameCount = self.FrameCount,
			State = self.State,
			Action = self.Action,
		}
	end
	local attributes = self.Attributes or {}
	local velocity = self.Velocity
	return {
		Timestamp = self.Clock,
		FrameCount = self.FrameCount,
		State = self.State,
		Action = self.Action,
		HipHeight = self.HipHeight,
		DesiredHipHeight = self.DesiredHipHeight,
		WalkSpeed = attributes.BaseWalkSpeed,
		Grounded = self.Grounded,
		GroundNormal = self.GroundNormal,
		Position = self:GetPosition(),
		Velocity = velocity,
		HorizontalSpeed = AI_MathAndPhysics.HorizontalMagnitude(velocity),
		VerticalSpeed = velocity.Y,
		WishDirection = self.WishDirection,
		Sliding = self:IsSliding(),
		Slide = self.Slide,
		LastSlide = self.LastSlide,
		SlideCooldown = self.SlideCooldownLeft,
		SlideCancelTimer = self.SlideCancelTimer,
		SlideCount = self.SlideCount,
		SlideEndCount = self.SlideEndCount,
		SlideCancelCount = self.SlideCancelCount,
		Vault = self.Vault,
		LastVault = self.LastVault,
		VaultCount = self.VaultCount,
		Obstacle = self.Obstacle,
		ObstacleScanCount = self.ObstacleScanCount,
		Duck = self.DuckState,
		LastDuck = self.LastDuck,
		DuckCount = self.DuckCount,
		JigglePeek = self.JigglePeek,
		LastJigglePeek = self.LastJigglePeek,
		JigglePeekCount = self.JigglePeekCount,
		JumpCount = self.JumpCount,
		BhopCount = self.BhopCount,
		BhopChain = self.BhopChain,
		BhopActive = self.BhopActive,
		LandCount = self.LandCount,
		LastJump = self.LastJump,
		JumpPads = self.JumpPads,
		LastJumpPadRoute = self.LastJumpPadRoute,
		Crouching = self.Crouching,
		PathIndex = self.PathIndex,
		PathWaypoints = self.PathWaypoints,
		Settings = self.Settings,
		Attributes = self.Attributes,
		Tuning = self.Tuning,
	}
end

function Controller:IsDestroyed()
	return self.Destroyed == true
end

-- Controller: state sync, 60 Hz update, constructor / destructor -------------------------

function Controller:SyncState()
	local state = States.Stand
	local action = Actions.None
	if self.Vault ~= nil and self.Vault.Active then
		state, action = States.Vault, Actions.Vault
	elseif self.Slide ~= nil and self.Slide.Active then
		state, action = States.Slide, Actions.Slide
	elseif self.SlideCancelTimer > 0 then
		state, action = States.SlideCancel, Actions.SlideCancel
	elseif not self.Grounded then
		if self.BhopActive then
			state, action = States.Bhop, Actions.Bhop
		else
			state = States.Airborne
			action = self.AirStrafedThisFrame and Actions.AirStrafe or Actions.None
		end
	elseif self.DuckState ~= nil and self.DuckState.Active then
		state, action = States.Duck, Actions.Duck
	elseif self.JigglePeek ~= nil and self.JigglePeek.Active then
		state, action = States.JigglePeek, Actions.JigglePeek
	elseif self.Crouching then
		state, action = States.Crouch, Actions.None
	end
	self.State = state
	self.Action = action
	self.HipHeight = AI_ParkourEngine.ResolveHipHeight(state, self.Tuning)
	self.DesiredHipHeight = self.HipHeight
	return state
end

-- Update(dt, now):
--   timers  : slide cooldown, slide-cancel momentum, duck window, jiggle timeline,
--             vault timer, bhop chain expiry
--   path    : advances along waypoints inside ReachRadius, then steers the wish
--             direction while FollowPath is on
--   movement: grounded walk at BaseWalkSpeed, slide velocity + downhill extension,
--             ballistic vault arc, air strafe + gravity while airborne
--   scans   : obstacle raycast every ObstacleScanInterval with optional auto-vault;
--             jump pads refreshed at 2 Hz (0.5 s)
function Controller:Update(dt, now)
	if self.Destroyed then
		return nil
	end
	local step = numberOr(dt, 0)
	if step < 0 then
		step = 0
	end
	local t
	if now ~= nil then
		local n = tonumber(now)
		if isFiniteNumber(n) then
			t = n
			self.Clock = t
		else
			self.Clock += step
			t = self.Clock
		end
	else
		self.Clock += step
		t = self.Clock
	end
	self.LastUpdateTime = t
	self.FrameCount += 1
	local tuning = self.Tuning
	local attrs = self.Attributes
	local position = self:GetPosition()
	self.LastPosition = position

	if self.SlideCooldownLeft > 0 then
		self.SlideCooldownLeft = math.max(self.SlideCooldownLeft - step, 0)
	end
	if self.SlideCancelTimer > 0 then
		self.SlideCancelTimer = math.max(self.SlideCancelTimer - step, 0)
	end

	local waypoints = self.PathWaypoints
	if waypoints ~= nil and #waypoints > 0 then
		local guard = 0
		while self.PathIndex <= #waypoints and guard < #waypoints + 1 do
			local waypoint = waypoints[self.PathIndex]
			if waypoint == nil then
				break
			end
			if AI_MathAndPhysics.HorizontalDistance(position, waypoint) <= self.ReachRadius + 1e-9 then
				self.PathIndex += 1
			else
				break
			end
			guard += 1
		end
		if self.FollowPath then
			self.WishDirection = self:GetPathDirection() or ZERO
		end
	end

	local wish = flatWish(self.WishDirection)
	local walking = wish.Magnitude > EPSILON
	self.CurrentWishDirection = wish

	local handledLocomotion = false
	if self.Slide ~= nil then
		local slide = self.Slide
		AI_ParkourEngine.StepSlide(slide, step, tuning, self.GroundNormal)
		if slide.Active then
			local vertical = self.Grounded and 0 or self.Velocity.Y
			self.Velocity = Vector3.new(slide.Direction.X * slide.Speed, vertical, slide.Direction.Z * slide.Speed)
		else
			self.SlideCooldownLeft = clamp(slide.CooldownTotal - math.max(t - slide.StartTime, 0), 0, slide.CooldownTotal)
			self.LastSlide = slide
			self.Slide = nil
			self.SlideEndCount += 1
		end
		handledLocomotion = true
	end

	if self.Vault ~= nil then
		local vault = self.Vault
		AI_ParkourEngine.StepVault(vault, step)
		self.Velocity = vault.CurrentVelocity
		if vault.Finished then
			self.LastVault = vault
			self.Vault = nil
			self.Grounded = true
			self.GroundNormal = UP
			self.LastLandingNormal = UP
			self.LastLandTime = t
			self.LandCount += 1
			self.BhopActive = false
			self.Velocity = Vector3.new(vault.LandingVelocity.X, 0, vault.LandingVelocity.Z)
		end
		handledLocomotion = true
	end

	if self.DuckState ~= nil then
		local duck = self.DuckState
		AI_ParkourEngine.StepCrouchDuck(duck, t, tuning)
		if duck.Finished then
			self.LastDuck = duck
			self.DuckState = nil
		end
	end

	if self.JigglePeek ~= nil then
		local peek = self.JigglePeek
		AI_ParkourEngine.StepJigglePeek(peek, step)
		if peek.Finished then
			self.LastJigglePeek = peek
			self.JigglePeek = nil
		end
	end

	self.AirStrafedThisFrame = false
	if not handledLocomotion then
		if self.Grounded then
			local walkSpeed = numberOr(attrs.BaseWalkSpeed, 20)
			local horizontalSpeed = AI_MathAndPhysics.HorizontalMagnitude(self.Velocity)
			if self.SlideCancelTimer > 0 and horizontalSpeed > walkSpeed + EPSILON then
				-- Carry canceled-slide momentum through the short cancel window.
				self.Velocity = Vector3.new(self.Velocity.X, 0, self.Velocity.Z)
			elseif walking then
				self.Velocity = Vector3.new(wish.X * walkSpeed, 0, wish.Z * walkSpeed)
			else
				self.Velocity = ZERO
			end
		else
			local strafe = AI_ParkourEngine.StepAirStrafe(self.Velocity, wish, step, tuning)
			local gravity = AI_MathAndPhysics.GetWorldGravity()
			self.Velocity = Vector3.new(
				strafe.Velocity.X,
				strafe.Velocity.Y - gravity * step,
				strafe.Velocity.Z
			)
			self.LastAirStrafe = strafe
			if strafe.Accelerated then
				self.AirStrafedThisFrame = true
			end
		end
	end

	if self.AutoScan ~= false and self.Vault == nil and self.Slide == nil then
		local interval = math.max(numberOr(tuning.ObstacleScanInterval, 0.05), 0.01)
		if self.LastObstacleScanTime == nil or (t - self.LastObstacleScanTime) >= interval - 1e-9 then
			local scanDirection = walking and wish or self:GetFacingDirection()
			local scan = self:ScanObstacles(scanDirection, nil)
			if self.AutoVault ~= false and scan ~= nil and scan.Vaultable == true and self.Grounded then
				if self.Vault == nil and self.Slide == nil then
					self:TryVault(scan)
				end
			end
		end
	end

	if self.Grounded and self.BhopChain > 0 and self.LastLandTime ~= nil then
		local window = numberOr(attrs.BhopJumpWindow, 0.12)
		if (t - self.LastLandTime) > window + TIME_EPSILON then
			self.BhopChain = 0
			self.BhopActive = false
		end
	end

	if self.LastJumpPadRefreshTime == nil or (t - self.LastJumpPadRefreshTime) >= JUMP_PAD_REFRESH_INTERVAL - 1e-9 then
		self:RefreshJumpPads()
	end

	self:SyncState()
	self:ApplyCharacter()
	return self:GetSnapshot()
end

function Controller:Destroy()
	if self.Destroyed then
		return
	end
	self.Destroyed = true
	self.Slide = nil
	self.Vault = nil
	self.DuckState = nil
	self.JigglePeek = nil
	self.Obstacle = nil
	self.LastJumpPadRoute = nil
	self.JumpPads = {}
	self.PathWaypoints = {}
	self.WishDirection = ZERO
	self.Velocity = ZERO
	self.LastJump = nil
	self.LastAirStrafe = nil
	self.RootPart = nil
	self.Humanoid = nil
	self.ConfigBinding = nil
	if self.Maid ~= nil then
		self.Maid:Destroy()
	end
	self.Connected = false
end

-- Constructor ---------------------------------------------------------------------------

function AI_ParkourEngine.Create(npcModel, options)
	assert(npcModel ~= nil, "AI_ParkourEngine.Create: npcModel is required")
	local opts = type(options) == "table" and options or {}
	local tuningOverrides = type(opts.Tuning) == "table" and opts.Tuning or nil
	local groundNormal = coerceVector(opts.GroundNormal, UP) or UP
	if groundNormal.Y < 0 then
		groundNormal = -groundNormal
	end
	local self = setmetatable({
		NpcModel = npcModel,
		Options = opts,
		Maid = AI_MathAndPhysics.Maid.new("AI_ParkourEngine"),
		Tuning = AI_ParkourEngine.ResolveTuning(tuningOverrides),
		TuningOverrides = tuningOverrides,
		Clock = numberOr(opts.StartTime, 0),
		FrameCount = 0,
		Connected = false,
		Destroyed = false,
		ConfigBinding = nil,
		Settings = nil,
		Attributes = nil,
		AttributeOverrides = type(opts.MovementAttributes) == "table" and opts.MovementAttributes or nil,
		FallbackOverrides = nil,
		LastSettingsChange = nil,
		RootPart = nil,
		Humanoid = nil,
		LastPosition = coerceVector(opts.Origin, ZERO),
		Velocity = coerceVector(opts.Velocity, ZERO),
		WishDirection = flatWish(opts.WishDirection),
		FollowPath = boolOr(opts.FollowPath, true),
		Grounded = boolOr(opts.Grounded, true),
		GroundNormal = groundNormal,
		LastLandTime = opts.LastLandTime ~= nil and numberOr(opts.LastLandTime, nil) or nil,
		LastLandingNormal = nil,
		LastTakeoffTime = nil,
		State = States.Stand,
		Action = Actions.None,
		HipHeight = 0,
		DesiredHipHeight = 0,
		Slide = nil,
		LastSlide = nil,
		SlideCooldownLeft = 0,
		SlideCancelTimer = 0,
		SlideCount = 0,
		SlideEndCount = 0,
		SlideCancelCount = 0,
		Vault = nil,
		LastVault = nil,
		VaultCount = 0,
		Obstacle = nil,
		LastObstacle = nil,
		ObstacleScanCount = 0,
		LastObstacleScanTime = nil,
		DuckState = nil,
		LastDuck = nil,
		DuckCount = 0,
		JigglePeek = nil,
		LastJigglePeek = nil,
		JigglePeekCount = 0,
		Crouching = false,
		JumpCount = 0,
		BhopCount = 0,
		BhopChain = 0,
		BhopActive = false,
		LandCount = 0,
		LastJump = nil,
		JumpPads = {},
		LastJumpPadRefreshTime = nil,
		LastJumpPadRoute = nil,
		PathWaypoints = {},
		PathIndex = 1,
		Rng = nil,
		ApplyVelocity = boolOr(opts.ApplyVelocity, true),
		AutoVault = boolOr(opts.AutoVault, true),
		AutoScan = boolOr(opts.AutoScan, true),
		RaycastParams = opts.RaycastParams,
		ExtraExcludes = opts.ExtraExcludes,
		ReachRadius = numberOr(opts.ReachRadius, DEFAULT_REACH_RADIUS),
		AirStrafedThisFrame = false,
		LastAirStrafe = nil,
		LastUpdateTime = nil,
		AppliedWalkSpeed = nil,
	}, Controller)

	self.Rng = opts.Rng or AI_MathAndPhysics.NewRng(numberOr(opts.Seed, 7331))

	local bound = false
	if type(npcModel.GetAttribute) == "function" and AI_Config ~= nil and type(AI_Config.Bind) == "function" then
		local ok, binding = pcall(AI_Config.Bind, npcModel, function(settings, changedName)
			self:ApplySettings(settings, changedName)
		end)
		if ok and binding ~= nil then
			bound = true
			self.ConfigBinding = binding
			self.Maid:Add(binding)
			self:ApplySettings(binding.Settings, nil)
		end
	end
	if not bound then
		if type(opts.Settings) == "table" then
			self:ApplySettings(opts.Settings, nil)
		elseif type(opts.Attributes) == "table" then
			local settings = opts.Attributes
			if AI_Config ~= nil and type(AI_Config.MergeSettings) == "function" then
				local ok, merged = pcall(AI_Config.MergeSettings, opts.Attributes)
				if ok and type(merged) == "table" then
					settings = merged
				end
			end
			self.FallbackOverrides = opts.Attributes
			self:ApplySettings(settings, nil)
		else
			self:ApplySettings(nil, nil)
		end
	end

	self:SyncState()
	self:GetRootPart()
	self:GetHumanoid()

	if opts.AutoStart ~= false then
		local runService = getService("RunService")
		local heartbeat = runService ~= nil and runService.Heartbeat or nil
		if heartbeat ~= nil and type(heartbeat.Connect) == "function" then
			local ok, connection = pcall(function()
				return heartbeat:Connect(function(deltaTime)
					self:Update(deltaTime)
				end)
			end)
			if ok and connection ~= nil then
				self.Maid:Add(connection, "Heartbeat")
				self.Connected = true
			end
		end
	end
	return self
end

-- Exports / aliases -------------------------------------------------------------------

AI_ParkourEngine.new = AI_ParkourEngine.Create
AI_ParkourEngine.ResolveAttributes = AI_ParkourEngine.ResolveMovementAttributes
AI_ParkourEngine.ResolveSettings = AI_ParkourEngine.ResolveMovementAttributes
AI_ParkourEngine.HipHeightForState = AI_ParkourEngine.ResolveHipHeight
AI_ParkourEngine.AirStrafe = AI_ParkourEngine.StepAirStrafe
AI_ParkourEngine.Jump = AI_ParkourEngine.ResolveJump
AI_ParkourEngine.BhopJump = AI_ParkourEngine.TryBhopJump
AI_ParkourEngine.ScanObstacle = AI_ParkourEngine.ScanObstacles
AI_ParkourEngine.PredictLanding = AI_ParkourEngine.PredictVaultLanding
AI_ParkourEngine.CollectJumpPads = AI_ParkourEngine.FindJumpPads
AI_ParkourEngine.PlanJumpPad = AI_ParkourEngine.PlanJumpPadRoute
AI_ParkourEngine.SpacePath = AI_ParkourEngine.SpacePathWaypoints
AI_ParkourEngine.FindPath = AI_ParkourEngine.BuildPath

return AI_ParkourEngine
