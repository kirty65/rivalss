--[[
	AI_Perception.lua
	RivalsProAI - Phase 2 (Nightmare / Demon-Tier): multi-point line-of-sight,
	9-point extremity peek detection, corner pre-aim (PredictPeekEdge), velocity
	pre-fire, sticky 60 Hz aim lock with recoil compensation, target loadout /
	animation / stance analysis, hazard + projectile scanning, and cover /
	high-ground scoring.

	Place in: ServerScriptService.RivalsProAI.AI_Perception (ModuleScript)
	Requires: script.Parent.AI_Config, script.Parent.AI_MathAndPhysics

	Demon-tier defaults (AI_Perception.DemonDefaults):
		- 9 extremity rays every RunService.Heartbeat (60 Hz)
		- 7-ray horizontal peek-edge fan, PeekCornerPoint = EdgePos + (0, 1.5, 0)
		- Corner pre-fire 0.10 s before the hitbox clears the wall
		- Aim stiffness 0.90, HeadshotBias 0.65, ReactionDelayMs 35 (peek bypass)
		- Vertical recoil-pitch compensation during sustained bursts

	Conventions:
		- Colors of visibility are 0.0 .. 1.0 (percent = count / total).
		- ThreatVector always points FROM the NPC TO the danger point.
		- SafeEscapeDirection is a horizontal unit Vector3 pointing away.
		- Lead prediction is linear: AimBone + Velocity * (Distance / ProjectileSpeed).
]]

local AI_Config = require(script.Parent.AI_Config)
local AI_MathAndPhysics = require(script.Parent.AI_MathAndPhysics)

local AI_Perception = {}
AI_Perception.Version = "2.0.0"

local clamp = AI_MathAndPhysics.Clamp
local EPSILON = AI_MathAndPhysics.Epsilon
local ZERO = Vector3.new(0, 0, 0)
local UP = Vector3.new(0, 1, 0)
local DOWN = Vector3.new(0, -1, 0)
local FORWARD = Vector3.new(0, 0, -1)

local function safeUnit(vector, fallback)
	return AI_MathAndPhysics.SafeUnit(vector, fallback or FORWARD)
end

local function flatten(vector)
	return AI_MathAndPhysics.Flatten(vector)
end

local function horizontalMagnitude(vector)
	return AI_MathAndPhysics.HorizontalMagnitude(vector)
end

local function horizontalDistance(a, b)
	return AI_MathAndPhysics.HorizontalDistance(a, b)
end

local function normalizeKey(name)
	if type(name) ~= "string" then
		return nil
	end
	return string.gsub(string.lower(name), "[^%w]", "")
end

local function isFiniteNumber(value)
	return type(value) == "number" and value == value and value ~= math.huge and value ~= -math.huge
end

local function numberOr(value, fallback)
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
	if instance == nil or type(name) ~= "string" then
		return nil
	end
	local ok, child = pcall(function()
		return instance:FindFirstChild(name, true)
	end)
	if ok then
		return child
	end
	local okDirect, direct = pcall(function()
		return instance:FindFirstChild(name)
	end)
	if okDirect then
		return direct
	end
	return nil
end

local function findFirstChildOfClass(instance, className)
	if instance == nil then
		return nil
	end
	local ok, child = pcall(function()
		return instance:FindFirstChildOfClass(className)
	end)
	if ok then
		return child
	end
	for _, candidate in ipairs(getChildren(instance)) do
		if candidate.ClassName == className or isA(candidate, className) then
			return candidate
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
	while current ~= nil and guard < 256 do
		if current == ancestor then
			return true
		end
		current = getParent(current)
		guard += 1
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
function AI_Perception.GetInstancePosition(instance)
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
	if cframe ~= nil then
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
	end
	return nil
end

-- World <-> local helpers using only RightVector/UpVector/LookVector so they
-- behave identically on real CFrame userdata and on the CLI stub.
local function worldToLocal(cframe, point)
	local delta = point - cframe.Position
	return Vector3.new(
		delta:Dot(cframe.RightVector),
		delta:Dot(cframe.UpVector),
		-delta:Dot(cframe.LookVector)
	)
end

local function localToWorld(cframe, localPoint)
	return cframe.Position
		+ cframe.RightVector * localPoint.X
		+ cframe.UpVector * localPoint.Y
		- cframe.LookVector * localPoint.Z
end

local function rotateAroundAxis(vector, axis, angle)
	local cosAngle = math.cos(angle)
	local sinAngle = math.sin(angle)
	local unitAxis = safeUnit(axis, Vector3.new(1, 0, 0))
	return vector * cosAngle
		+ unitAxis:Cross(vector) * sinAngle
		+ unitAxis * (unitAxis:Dot(vector) * (1 - cosAngle))
end

local function castRay(origin, direction, params)
	if origin == nil or direction == nil or direction.Magnitude <= EPSILON then
		return nil
	end
	if workspace == nil or type(workspace.Raycast) ~= "function" then
		return nil
	end
	return workspace:Raycast(origin, direction, params)
end

-- Access to Roblox services with guarded lookup so the module loads under the
-- Luau CLI smoke harness as well.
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

local CollectionService = getService("CollectionService")
local RunService = getService("RunService")

local function getTagged(tagName)
	local service = CollectionService or getService("CollectionService")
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

AI_Perception.GetTagged = getTagged

-- Extra 2026 weapon profiles that post-date the Phase 1 AI_Config tables.
-- AI_Config remains the source of truth for canonical Rivals weapons; these
-- entries let perception classify newer tools without failing closed.
AI_Perception.ExtraWeaponProfiles = {
	FreezeRay = { Key = "FreezeRay", Class = "Beam", Hitscan = true, ProjectileSpeed = math.huge, GravityScale = 0, MinLeadDistance = 0, MaxLifetime = 0.8, MaxRange = 90, Effect = "Freeze", FreezeSeconds = 4.0 },
	Permafrost = { Key = "Permafrost", Class = "Beam", Hitscan = true, ProjectileSpeed = math.huge, GravityScale = 0, MinLeadDistance = 0, MaxLifetime = 0.8, MaxRange = 120, Effect = "Freeze", FreezeSeconds = 4.0 },
	FlareGun = { Key = "FlareGun", Class = "Projectile", Hitscan = false, ProjectileSpeed = 170, GravityScale = 0.85, MinLeadDistance = 5, MaxLifetime = 4.0, FireRadius = 16, FireDuration = 5.0 },
	Distortion = { Key = "Distortion", Class = "Vortex", Hitscan = false, ProjectileSpeed = 140, GravityScale = 0.3, MinLeadDistance = 4, MaxLifetime = 4.0, VortexRadius = 25 },
	RiotShield = { Key = "RiotShield", Class = "Barrier", Hitscan = false, ProjectileSpeed = 0, GravityScale = 0, MinLeadDistance = 0, MaxLifetime = 0, FrontBlock = true },
	Holodome = { Key = "Holodome", Class = "Barrier", Hitscan = false, ProjectileSpeed = 0, GravityScale = 0, MinLeadDistance = 0, MaxLifetime = 0, AreaRadius = 14 },
	Warper = { Key = "Warper", Class = "Portal", Hitscan = false, ProjectileSpeed = 0, GravityScale = 0, MinLeadDistance = 0, MaxLifetime = 0 },
	PaintballGun = { Key = "PaintballGun", Class = "Gun", Hitscan = false, ProjectileSpeed = 760, GravityScale = 0.3, MinLeadDistance = 6, MaxLifetime = 2.0, MaxRange = 70 },
	Wildcat = { Key = "Wildcat", Class = "Gun", Hitscan = false, ProjectileSpeed = 880, GravityScale = 0.24, MinLeadDistance = 6, MaxLifetime = 2.2, MaxRange = 80 },
	Maul = { Key = "Maul", Class = "Melee", Hitscan = false, ProjectileSpeed = 0, GravityScale = 0, MinLeadDistance = 0, MaxLifetime = 0 },
	Spear = { Key = "Spear", Class = "Melee", Hitscan = false, ProjectileSpeed = 0, GravityScale = 0, MinLeadDistance = 0, MaxLifetime = 0 },
	GlastShard = { Key = "GlastShard", Class = "Melee", Hitscan = false, ProjectileSpeed = 0, GravityScale = 0, MinLeadDistance = 0, MaxLifetime = 0 },
	Grappler = { Key = "Grappler", Class = "Utility", Hitscan = false, ProjectileSpeed = 240, GravityScale = 0.2, MinLeadDistance = 0, MaxLifetime = 1.5 },
	Warpstone = { Key = "Warpstone", Class = "Utility", Hitscan = false, ProjectileSpeed = 0, GravityScale = 0, MinLeadDistance = 0, MaxLifetime = 0 },
}

AI_Perception.ExtraWeaponAliases = {
	freezeray = "FreezeRay",
	freeze = "FreezeRay",
	freezegun = "FreezeRay",
	permafrost = "Permafrost",
	perma = "Permafrost",
	flaregun = "FlareGun",
	flare = "FlareGun",
	distortion = "Distortion",
	vortex = "Distortion",
	riotshield = "RiotShield",
	riot = "RiotShield",
	holodome = "Holodome",
	holo = "Holodome",
	warper = "Warper",
	paintball = "PaintballGun",
	paintballgun = "PaintballGun",
	wildcat = "Wildcat",
	maul = "Maul",
	spear = "Spear",
	glastshard = "GlastShard",
	glast = "GlastShard",
	grappler = "Grappler",
	grapple = "Grappler",
	warpstone = "Warpstone",
}

local EXTRA_WEAPON_LOOKUP = {}
for alias, canonical in pairs(AI_Perception.ExtraWeaponAliases) do
	EXTRA_WEAPON_LOOKUP[normalizeKey(alias)] = canonical
end
for canonical in pairs(AI_Perception.ExtraWeaponProfiles) do
	EXTRA_WEAPON_LOOKUP[normalizeKey(canonical)] = canonical
end

function AI_Perception.ResolveWeapon(weaponName)
	local canonical = AI_Config.ResolveWeapon(weaponName)
	if canonical ~= nil then
		return canonical
	end
	local key = normalizeKey(weaponName)
	if key == nil then
		return nil
	end
	return EXTRA_WEAPON_LOOKUP[key]
end

function AI_Perception.GetWeaponProfile(weaponName)
	local canonical = AI_Perception.ResolveWeapon(weaponName)
	if canonical == nil then
		return nil
	end
	return AI_Config.GetProjectileProfile(canonical) or AI_Perception.ExtraWeaponProfiles[canonical]
end

-- Demon-tier tuning ---------------------------------------------------------------

AI_Perception.DemonDefaults = {
	DemonTier = true,

	-- Aim lock / reaction
	AimTrackingSpeed = 0.90,
	AimStiffness = 0.90,
	HeadshotBias = 0.65,
	ReactionDelayMs = 35,
	ReactionBypassHold = 0.18,

	-- 9-point extremity scan
	ExtremityPeekClearance = 0.2,
	ExtremityReactionBypass = true,

	-- Corner pre-aim / pre-fire
	PeekFanRays = 7,
	PeekFanHalfAngleDeg = 30,
	PeekFanReachExtra = 10,
	PeekFanMinReach = 6,
	PeekCornerHeightOffset = 1.5,
	PeekPredictTime = 0.12,
	PeekEdgeRefreshInterval = 0.10,
	CornerPrefireLeadTime = 0.10,
	CornerPrefirePredictTime = 0.12,
	CornerPrefireMinVelocity = 2.0,
	CornerPrefireExitSearchLimit = 0.35,
	CornerPrefireExitSamples = 14,
	CornerPrefireBurstDuration = 0.24,
	PrefireAimHeightOffset = 1.2,

	-- Recoil compensation
	RecoilCompensationEnabled = true,
	RecoilPitchKickDeg = 0.32,
	RecoilPitchCompScale = 1.0,
	RecoilRecoveryRate = 6.5,
	RecoilRecoveryDelay = 0.12,
	RecoilBurstWindow = 0.35,
	RecoilMaxCompDeg = 9.0,

	-- Memory / cadence
	LKPMemorySeconds = 6.0,
	MaxAimDistance = 300,
	CoverReacquireInterval = 0.5,
	HazardRefreshInterval = 0.5,
	TelemetryInterval = 0.5,
	HistoryLength = 8,
}

local EXTREMITY_NAMES = {
	"Head",
	"UpperTorso",
	"LeftUpperArm",
	"RightUpperArm",
	"LeftHand",
	"RightHand",
	"LeftLowerLeg",
	"RightLowerLeg",
	"HumanoidRootPart",
}

local EXTREMITY_FALLBACK_OFFSETS = {
	Head = Vector3.new(0, 1.5, 0),
	UpperTorso = Vector3.new(0, 0.9, 0),
	LeftUpperArm = Vector3.new(-1.05, 0.85, 0),
	RightUpperArm = Vector3.new(1.05, 0.85, 0),
	LeftHand = Vector3.new(-1.15, 0.1, 0),
	RightHand = Vector3.new(1.15, 0.1, 0),
	LeftLowerLeg = Vector3.new(-0.45, -1.75, 0),
	RightLowerLeg = Vector3.new(0.45, -1.75, 0),
	HumanoidRootPart = Vector3.new(0, 0, 0),
}

local LOS_FALLBACK_OFFSETS = {
	Head = Vector3.new(0, 1.5, 0),
	UpperTorso = Vector3.new(0, 0.9, 0),
	LowerTorso = Vector3.new(0, 0.25, 0),
	LeftFoot = Vector3.new(-0.45, -2.55, 0),
	RightFoot = Vector3.new(0.45, -2.55, 0),
}

AI_Perception.ExtremityNames = EXTREMITY_NAMES
AI_Perception.ExtremityFallbackOffsets = EXTREMITY_FALLBACK_OFFSETS
AI_Perception.LoSFallbackOffsets = LOS_FALLBACK_OFFSETS

function AI_Perception.ResolveTuning(overrides)
	local tuning = {}
	for key, value in pairs(AI_Perception.DemonDefaults) do
		tuning[key] = value
	end
	for key, value in pairs(AI_Config.Tuning) do
		if tuning[key] == nil then
			tuning[key] = value
		end
	end
	if type(overrides) == "table" then
		for key, value in pairs(overrides) do
			tuning[key] = value
		end
	end
	-- Demon-tier floors and sanity bounds.
	tuning.PeekFanRays = math.max(3, math.floor(numberOr(tuning.PeekFanRays, 7)))
	tuning.PeekFanHalfAngleDeg = clamp(numberOr(tuning.PeekFanHalfAngleDeg, 30), 5, 85)
	tuning.PeekCornerHeightOffset = numberOr(tuning.PeekCornerHeightOffset, 1.5)
	tuning.PeekPredictTime = math.max(numberOr(tuning.PeekPredictTime, 0.12), 0)
	tuning.CornerPrefireLeadTime = math.max(numberOr(tuning.CornerPrefireLeadTime, 0.10), 0)
	tuning.CornerPrefirePredictTime = math.max(numberOr(tuning.CornerPrefirePredictTime, 0.12), 0)
	tuning.CornerPrefireExitSamples = math.max(4, math.floor(numberOr(tuning.CornerPrefireExitSamples, 14)))
	tuning.AimTrackingSpeed = clamp(numberOr(tuning.AimTrackingSpeed, 0.90), 0.05, 1)
	tuning.AimStiffness = clamp(numberOr(tuning.AimStiffness, tuning.AimTrackingSpeed), 0.05, 1)
	tuning.HeadshotBias = clamp(numberOr(tuning.HeadshotBias, 0.65), 0, 1)
	tuning.ExtremityPeekClearance = math.max(numberOr(tuning.ExtremityPeekClearance, 0.2), 0)
	tuning.RecoilPitchKickRad = math.rad(numberOr(tuning.RecoilPitchKickDeg, 0.32))
	tuning.RecoilMaxCompRad = math.rad(numberOr(tuning.RecoilMaxCompDeg, 9))
	tuning.HistoryLength = math.max(1, math.floor(numberOr(tuning.HistoryLength, 8)))
	return tuning
end

-- Resolves the effective aim profile. In DemonTier the profile is floored at
-- stiffness 0.90, HeadshotBias 0.65 and ReactionDelayMs 35 unless explicitly
-- overridden by options or DemonTier = false.
function AI_Perception.ResolveAimProfile(settings, options)
	local opts = type(options) == "table" and options or {}
	local tuning = AI_Perception.ResolveTuning(opts.Tuning or opts)
	local s = type(settings) == "table" and settings or {}
	local demon = boolOr(opts.DemonTier, boolOr(tuning.DemonTier, true))
	local configDefaults = type(AI_Config.Defaults) == "table" and AI_Config.Defaults or {}
	local optsTuning = type(opts.Tuning) == "table" and opts.Tuning or nil

	-- Non-demon profiles fall back to AI_Config.Defaults (Hard preset values),
	-- not the demon-seeded tuning table. Explicit tuning keys still win.
	local function nonDemonDefault(key, demonFallback)
		if optsTuning ~= nil and optsTuning[key] ~= nil then
			return numberOr(optsTuning[key], demonFallback)
		end
		return numberOr(configDefaults[key], demonFallback)
	end

	local tracking = numberOr(opts.AimTrackingSpeed, numberOr(s.AimTrackingSpeed, nil))
	if tracking == nil then
		tracking = demon and tuning.AimTrackingSpeed or nonDemonDefault("AimTrackingSpeed", tuning.AimTrackingSpeed)
	end
	local explicitStiffness = numberOr(opts.AimStiffness, numberOr(s.AimStiffness, nil))
	if explicitStiffness == nil and demon == false and optsTuning ~= nil then
		explicitStiffness = numberOr(optsTuning.AimStiffness, nil)
	end
	local stiffness = numberOr(explicitStiffness, demon and tuning.AimStiffness or tracking)
	local bias = numberOr(opts.HeadshotBias, numberOr(s.HeadshotBias, nil))
	if bias == nil then
		bias = demon and tuning.HeadshotBias or nonDemonDefault("HeadshotBias", tuning.HeadshotBias)
	end
	local reaction = numberOr(opts.ReactionDelayMs, numberOr(s.ReactionDelayMs, nil))
	if reaction == nil then
		reaction = demon and tuning.ReactionDelayMs or nonDemonDefault("ReactionDelayMs", tuning.ReactionDelayMs)
	end

	if demon then
		tracking = math.max(tracking, tuning.AimTrackingSpeed)
		stiffness = math.max(stiffness, math.max(tuning.AimStiffness, tuning.AimTrackingSpeed))
		bias = math.max(bias, tuning.HeadshotBias)
		reaction = math.min(reaction, tuning.ReactionDelayMs)
	end

	return {
		DemonTier = demon,
		AimTrackingSpeed = clamp(tracking, 0.05, 1),
		AimStiffness = clamp(stiffness, 0.05, 1),
		HeadshotBias = clamp(bias, 0, 1),
		ReactionDelayMs = math.max(reaction, 0),
		PeekBypass = demon and boolOr(tuning.ExtremityReactionBypass, true),
		RecoilCompensation = boolOr(tuning.RecoilCompensationEnabled, true),
		IntermediateBypass = demon,
	}
end

-- Raycast parameter factory --------------------------------------------------------

local function resolveExcludeFilter()
	if Enum ~= nil and Enum.RaycastFilterType ~= nil then
		return Enum.RaycastFilterType.Exclude or Enum.RaycastFilterType.Blacklist or "Exclude"
	end
	return "Exclude"
end

-- Builds a RaycastParams that excludes the NPC (its accessories and cosmetic
-- children included) plus optional extras and respects CanCollide so
-- transparent non-colliding barriers, particles and hitbox-less cosmetics are
-- never treated as solid cover.
function AI_Perception.BuildRaycastParams(npcModel, extraExcludes, options)
	local opts = options or {}
	if opts.RaycastParams ~= nil then
		return opts.RaycastParams
	end
	local excludes = {}
	local seen = {}
	local function add(instance)
		if instance ~= nil and not seen[instance] then
			seen[instance] = true
			table.insert(excludes, instance)
		end
	end
	add(npcModel)
	if type(extraExcludes) == "table" then
		local isSingle = extraExcludes.ClassName ~= nil
			or extraExcludes.__kind ~= nil
			or type(extraExcludes.FindFirstChild) == "function"
			or type(extraExcludes.IsA) == "function"
			or (extraExcludes[1] == nil and next(extraExcludes) ~= nil)
		if isSingle then
			add(extraExcludes)
		else
			for _, item in ipairs(extraExcludes) do
				add(item)
			end
		end
	else
		add(extraExcludes)
	end
	if opts.IncludeNpc == true then
		-- Caller explicitly wants the NPC in the world; remove it from the list.
		for index = #excludes, 1, -1 do
			if excludes[index] == npcModel then
				table.remove(excludes, index)
			end
		end
	end

	local params
	if RaycastParams ~= nil and type(RaycastParams.new) == "function" then
		params = RaycastParams.new()
	else
		params = {}
	end
	params.FilterType = resolveExcludeFilter()
	params.FilterDescendantsInstances = excludes
	params.IgnoreWater = true
	params.RespectCanCollide = opts.RespectCanCollide ~= false
	if opts.CollisionGroup ~= nil then
		params.CollisionGroup = opts.CollisionGroup
	end
	if opts.BruteForceAllSlow ~= nil then
		params.BruteForceAllSlow = opts.BruteForceAllSlow == true
	end
	return params
end


-- Character / bone resolution ------------------------------------------------------

function AI_Perception.GetCharacterRoot(character)
	if character == nil then
		return nil
	end
	local ok, primary = pcall(function()
		return character.PrimaryPart
	end)
	if ok and primary ~= nil then
		return primary
	end
	return findFirstChildDeep(character, "HumanoidRootPart") or findFirstChildDeep(character, "Torso")
end

function AI_Perception.GetCharacterHumanoid(character)
	if character == nil then
		return nil
	end
	return findFirstChildOfClass(character, "Humanoid") or findFirstChildDeep(character, "Humanoid")
end

function AI_Perception.GetRootPosition(character)
	local root = AI_Perception.GetCharacterRoot(character)
	return AI_Perception.GetInstancePosition(root)
end

function AI_Perception.IsAlive(character)
	if character == nil then
		return false
	end
	local root = AI_Perception.GetCharacterRoot(character)
	if root == nil then
		return false
	end
	local humanoid = AI_Perception.GetCharacterHumanoid(character)
	if humanoid ~= nil then
		local ok, health = pcall(function()
			return humanoid.Health
		end)
		if ok and isFiniteNumber(health) then
			return health > 0
		end
	end
	return true
end

function AI_Perception.GetTargetVelocity(character)
	if character == nil then
		return ZERO
	end
	local root = AI_Perception.GetCharacterRoot(character)
	local velocity = readVector(root, "AssemblyLinearVelocity")
	if velocity == nil then
		velocity = readVector(root, "Velocity")
	end
	if velocity == nil then
		local attr = getAttribute(character, "Velocity")
		if attr ~= nil and (typeof(attr) == "Vector3" or (type(attr) == "table" and attr.X ~= nil)) then
			velocity = attr
		end
	end
	if velocity == nil then
		return ZERO
	end
	return velocity
end

function AI_Perception.GetBonePosition(character, boneName, fallbackOffsets)
	if character == nil or type(boneName) ~= "string" then
		return nil, nil
	end
	local part = findFirstChildDeep(character, boneName)
	local position = AI_Perception.GetInstancePosition(part)
	if position ~= nil then
		return position, part
	end
	local offsets = fallbackOffsets or LOS_FALLBACK_OFFSETS
	local offset = offsets[boneName] or EXTREMITY_FALLBACK_OFFSETS[boneName]
	local rootPosition = AI_Perception.GetRootPosition(character)
	if rootPosition == nil then
		return nil, nil
	end
	if offset == nil then
		offset = ZERO
	end
	return rootPosition + offset, part
end

function AI_Perception.ResolveLoSBones(character, boneNames)
	local names = boneNames or AI_Config.Tuning.LoSBones
	local bones = {}
	for _, name in ipairs(names) do
		local position, part = AI_Perception.GetBonePosition(character, name, LOS_FALLBACK_OFFSETS)
		if position ~= nil then
			table.insert(bones, { Name = name, Position = position, Part = part })
		end
	end
	return bones
end

function AI_Perception.ResolveExtremityBones(character)
	local bones = {}
	for index, name in ipairs(EXTREMITY_NAMES) do
		local position, part = AI_Perception.GetBonePosition(character, name, EXTREMITY_FALLBACK_OFFSETS)
		if position ~= nil then
			table.insert(bones, {
				Index = index,
				Name = name,
				Position = position,
				Offset = EXTREMITY_FALLBACK_OFFSETS[name] or ZERO,
				Part = part,
			})
		end
	end
	return bones
end

-- Raw line-of-sight ---------------------------------------------------------------

-- Casts one ray from origin toward a point. Returns a table so callers never
-- index a nil RaycastResult.
function AI_Perception.CastLine(origin, targetPosition, raycastParams, maxDistance)
	local delta = targetPosition - origin
	local distance = delta.Magnitude
	local result = {
		Origin = origin,
		TargetPosition = targetPosition,
		Distance = distance,
		Blocked = false,
		Visible = true,
		Hit = false,
		Position = targetPosition,
		Normal = nil,
		Instance = nil,
		HitDistance = distance,
		OutOfRange = false,
	}
	if maxDistance ~= nil and distance > maxDistance then
		result.OutOfRange = true
		result.Visible = false
		return result
	end
	if distance <= EPSILON then
		result.Distance = 0
		result.HitDistance = 0
		return result
	end
	local hit = castRay(origin, delta, raycastParams)
	if hit ~= nil then
		result.Blocked = true
		result.Visible = false
		result.Hit = true
		result.Instance = hit.Instance
		result.Position = hit.Position or (origin + delta)
		result.Normal = hit.Normal or ZERO
		result.HitDistance = numberOr(hit.Distance, distance)
		result.Distance = distance
	end
	return result
end

-- 5-point (configurable) visibility scan from a single origin.
function AI_Perception.ScanVisibility(origin, targetCharacter, options)
	local opts = options or {}
	local tuning = AI_Perception.ResolveTuning(opts.Tuning)
	local maxDistance = numberOr(opts.MaxDistance, tuning.MaxSightDistance or AI_Config.Tuning.MaxSightDistance)
	local boneNames = opts.BoneNames or AI_Config.Tuning.LoSBones
	local params = opts.RaycastParams
	if params == nil then
		params = AI_Perception.BuildRaycastParams(opts.NpcModel, { targetCharacter }, opts)
	end

	local result = {
		Origin = origin,
		Target = targetCharacter,
		Valid = false,
		TotalPoints = 0,
		VisibleCount = 0,
		VisibilityPercent = 0,
		VisibleBones = {},
		ExposedParts = {},
		Points = {},
		ByBone = {},
		HeadVisible = false,
		TorsoVisible = false,
		HeadOnly = false,
		HeadGlitch = false,
		HeadGlitchThreshold = numberOr(tuning.HeadGlitchVisiblePercent, AI_Config.Tuning.HeadGlitchVisiblePercent),
		BlockedNormal = nil,
		BlockingInstance = nil,
		BlockedPosition = nil,
		BlockedDistance = nil,
		OutOfRange = false,
		Distance = 0,
	}
	if origin == nil then
		result.Reason = "no_origin"
		return result
	end
	if targetCharacter == nil then
		result.Reason = "no_target"
		return result
	end
	local rootPosition = AI_Perception.GetRootPosition(targetCharacter)
	if rootPosition == nil then
		result.Reason = "no_target_root"
		return result
	end
	result.Valid = true
	result.Distance = (rootPosition - origin).Magnitude
	if result.Distance > maxDistance then
		result.OutOfRange = true
		result.Reason = "out_of_range"
	end

	local bones = AI_Perception.ResolveLoSBones(targetCharacter, boneNames)
	result.TotalPoints = #bones
	if #bones == 0 then
		result.Reason = "no_bones"
		return result
	end

	local anyOutOfRange = result.OutOfRange
	local firstBlocked = nil
	for _, bone in ipairs(bones) do
		local entry = {
			Name = bone.Name,
			Position = bone.Position,
			Visible = false,
			Blocked = false,
			OutOfRange = result.OutOfRange,
			Hit = false,
			Normal = nil,
			Instance = nil,
			HitPosition = nil,
			HitDistance = nil,
			Distance = (bone.Position - origin).Magnitude,
		}
		if result.OutOfRange then
			entry.Blocked = true
		else
			local line = AI_Perception.CastLine(origin, bone.Position, params, maxDistance)
			entry.Visible = line.Visible
			entry.Blocked = line.Blocked
			entry.OutOfRange = line.OutOfRange == true
			entry.Hit = line.Hit
			entry.Normal = line.Normal
			entry.Instance = line.Instance
			entry.HitPosition = line.Blocked and line.Position or nil
			entry.HitDistance = line.Blocked and line.HitDistance or nil
			if line.OutOfRange then
				anyOutOfRange = true
			end
			if line.Blocked and firstBlocked == nil then
				firstBlocked = entry
			end
		end
		if entry.Visible then
			result.VisibleCount += 1
			table.insert(result.VisibleBones, bone.Name)
			table.insert(result.ExposedParts, bone.Name)
		end
		table.insert(result.Points, entry)
		result.ByBone[bone.Name] = entry
	end

	result.VisibilityPercent = result.VisibleCount / result.TotalPoints
	result.HeadVisible = result.ByBone.Head ~= nil and result.ByBone.Head.Visible == true
	result.TorsoVisible = (result.ByBone.UpperTorso ~= nil and result.ByBone.UpperTorso.Visible == true)
		or (result.ByBone.LowerTorso ~= nil and result.ByBone.LowerTorso.Visible == true)
	result.HeadOnly = result.HeadVisible and not result.TorsoVisible
	local threshold = result.HeadGlitchThreshold
	result.HeadGlitch = result.HeadVisible and result.VisibilityPercent > 0 and result.VisibilityPercent <= threshold
	if anyOutOfRange then
		result.OutOfRange = true
		if result.Reason == nil then
			result.Reason = "out_of_range"
		end
	end
	if firstBlocked ~= nil then
		result.BlockedNormal = firstBlocked.Normal
		result.BlockingInstance = firstBlocked.Instance
		result.BlockedPosition = firstBlocked.HitPosition
		result.BlockedDistance = firstBlocked.HitDistance or firstBlocked.Distance
	end
	return result
end

-- Dual-origin visibility (Head eye line + weapon muzzle line). VisibilityPercent
-- is the union: a bone counts as exposed if either origin can see it.
function AI_Perception.ScanTargetVisibility(targetCharacter, options)
	local opts = options or {}
	local tuning = AI_Perception.ResolveTuning(opts.Tuning)
	local maxDistance = numberOr(opts.MaxDistance, tuning.MaxSightDistance or AI_Config.Tuning.MaxSightDistance)
	local eyeOrigin = opts.EyeOrigin
	local muzzleOrigin = opts.MuzzleOrigin or eyeOrigin
	local params = opts.RaycastParams
	if params == nil then
		params = AI_Perception.BuildRaycastParams(opts.NpcModel, { targetCharacter }, opts)
	end

	local scanOptions = {
		RaycastParams = params,
		BoneNames = opts.BoneNames,
		MaxDistance = maxDistance,
		Tuning = tuning,
	}
	local eye = AI_Perception.ScanVisibility(eyeOrigin, targetCharacter, scanOptions)
	local muzzle = eye
	if muzzleOrigin ~= nil and eyeOrigin ~= nil and (muzzleOrigin - eyeOrigin).Magnitude > 0.01 then
		muzzle = AI_Perception.ScanVisibility(muzzleOrigin, targetCharacter, scanOptions)
	elseif muzzleOrigin ~= nil and eyeOrigin == nil then
		muzzle = AI_Perception.ScanVisibility(muzzleOrigin, targetCharacter, scanOptions)
		eye = muzzle
	end

	local merged = {
		Valid = eye.Valid or muzzle.Valid,
		Target = targetCharacter,
		EyeOrigin = eyeOrigin,
		MuzzleOrigin = muzzleOrigin,
		Eye = eye,
		Muzzle = muzzle,
		EyeVisibilityPercent = eye.VisibilityPercent,
		MuzzleVisibilityPercent = muzzle.VisibilityPercent,
		VisibilityPercent = 0,
		ExposedPercent = 0,
		TotalPoints = eye.TotalPoints,
		VisibleCount = 0,
		VisibleBones = {},
		ExposedParts = {},
		ExposedBones = {},
		Points = {},
		ByBone = {},
		HeadVisible = false,
		HeadVisibleEye = eye.HeadVisible,
		HeadVisibleMuzzle = muzzle.HeadVisible,
		TorsoVisible = eye.TorsoVisible or muzzle.TorsoVisible,
		HeadOnly = false,
		HeadGlitch = false,
		ExposureLevel = "None",
		BlockedNormal = muzzle.BlockedNormal or eye.BlockedNormal,
		BlockingInstance = muzzle.BlockingInstance or eye.BlockingInstance,
		BlockedPosition = muzzle.BlockedPosition or eye.BlockedPosition,
		BlockedDistance = muzzle.BlockedDistance or eye.BlockedDistance,
		OutOfRange = eye.OutOfRange and muzzle.OutOfRange,
		Distance = eye.Distance,
		HeadGlitchThreshold = eye.HeadGlitchThreshold,
	}
	if not merged.Valid then
		merged.Reason = eye.Reason or muzzle.Reason
		return merged
	end

	local function appendMerged(eyePoint, muzzlePoint, position)
		local eyeVisible = eyePoint ~= nil and eyePoint.Visible == true
		local muzzleVisible = muzzlePoint ~= nil and muzzlePoint.Visible == true
		local visible = eyeVisible or muzzleVisible
		local name = (eyePoint or muzzlePoint).Name
		local result = {
			Name = name,
			Position = position,
			Visible = visible,
			EyeVisible = eyeVisible,
			MuzzleVisible = muzzleVisible,
			Blocked = not visible,
			EyeNormal = eyePoint ~= nil and eyePoint.Normal or nil,
			MuzzleNormal = muzzlePoint ~= nil and muzzlePoint.Normal or nil,
			Normal = (muzzlePoint ~= nil and muzzlePoint.Normal) or (eyePoint ~= nil and eyePoint.Normal) or nil,
			Instance = (muzzlePoint ~= nil and muzzlePoint.Instance) or (eyePoint ~= nil and eyePoint.Instance) or nil,
			Hit = not visible,
			Distance = (eyePoint ~= nil and eyePoint.Distance) or (muzzlePoint ~= nil and muzzlePoint.Distance) or 0,
			HitDistance = (eyePoint ~= nil and eyePoint.HitDistance) or (muzzlePoint ~= nil and muzzlePoint.HitDistance) or nil,
			EyeOutOfRange = eyePoint ~= nil and eyePoint.OutOfRange == true,
			MuzzleOutOfRange = muzzlePoint ~= nil and muzzlePoint.OutOfRange == true,
		}
		if result.Visible then
			merged.VisibleCount += 1
			table.insert(merged.VisibleBones, result.Name)
			table.insert(merged.ExposedParts, result.Name)
			table.insert(merged.ExposedBones, result.Name)
		end
		table.insert(merged.Points, result)
		merged.ByBone[result.Name] = result
	end

	for _, eyePoint in ipairs(eye.Points) do
		local muzzlePoint = muzzle.ByBone[eyePoint.Name]
		appendMerged(eyePoint, muzzlePoint, eyePoint.Position or (muzzlePoint ~= nil and muzzlePoint.Position) or nil)
	end
	for _, muzzlePoint in ipairs(muzzle.Points) do
		if merged.ByBone[muzzlePoint.Name] == nil then
			local eyePoint = eye.ByBone[muzzlePoint.Name]
			appendMerged(eyePoint, muzzlePoint, (eyePoint ~= nil and eyePoint.Position) or muzzlePoint.Position)
		end
	end

	merged.TotalPoints = #merged.Points
	merged.VisibilityPercent = merged.TotalPoints > 0 and merged.VisibleCount / merged.TotalPoints or 0
	merged.ExposedPercent = merged.VisibilityPercent
	merged.HeadVisible = merged.ByBone.Head ~= nil and merged.ByBone.Head.Visible == true
	merged.TorsoVisible = (merged.ByBone.UpperTorso ~= nil and merged.ByBone.UpperTorso.Visible == true)
		or (merged.ByBone.LowerTorso ~= nil and merged.ByBone.LowerTorso.Visible == true)
	merged.HeadOnly = merged.HeadVisible and not merged.TorsoVisible
	local threshold = merged.HeadGlitchThreshold
	merged.HeadGlitch = merged.HeadVisible and merged.VisibilityPercent > 0 and merged.VisibilityPercent <= threshold

	if merged.VisibleCount == 0 then
		merged.ExposureLevel = "None"
	elseif merged.VisibilityPercent <= 0.2 then
		merged.ExposureLevel = "Pixel"
	elseif merged.VisibilityPercent < 0.6 then
		merged.ExposureLevel = "Partial"
	elseif merged.VisibilityPercent < 1 then
		merged.ExposureLevel = "Heavy"
	else
		merged.ExposureLevel = "Full"
	end
	return merged
end

function AI_Perception.IsPointVisible(origin, point, raycastParams, maxDistance)
	local line = AI_Perception.CastLine(origin, point, raycastParams, maxDistance)
	return line.Visible, line
end

-- 9-point extremity scan (60 Hz) ----------------------------------------------------
-- Nine exact bone offsets: Head, UpperTorso, LeftUpperArm, RightUpperArm,
-- LeftHand, RightHand, LeftLowerLeg, RightLowerLeg, HumanoidRootPart.
-- When a bone's own ray is blocked, two micro-samples at +/- Clearance (0.2
-- studs) along the horizontal ray tangent test whether a shoulder, elbow or
-- hand is peeking out by at least that much. Any clear sample counts as a
-- visible extremity and arms the reaction-delay bypass.

function AI_Perception.ScanExtremities(origin, targetCharacter, options)
	local opts = options or {}
	local tuning = AI_Perception.ResolveTuning(opts.Tuning)
	local clearance = numberOr(opts.Clearance, tuning.ExtremityPeekClearance)
	local maxDistance = numberOr(opts.MaxDistance, tuning.MaxSightDistance or AI_Config.Tuning.MaxSightDistance)
	local params = opts.RaycastParams
	if params == nil then
		params = AI_Perception.BuildRaycastParams(opts.NpcModel, { targetCharacter }, opts)
	end

	local result = {
		Origin = origin,
		Target = targetCharacter,
		Valid = false,
		Timestamp = numberOr(opts.Now, os.clock()),
		TotalPoints = #EXTREMITY_NAMES,
		VisibleCount = 0,
		CenterVisibleCount = 0,
		PeekingCount = 0,
		VisibilityPercent = 0,
		AnyVisible = false,
		AnyCenterVisible = false,
		AnyPeeking = false,
		VisibleBones = {},
		CenterVisibleBones = {},
		PeekingBones = {},
		Bones = {},
		ByBone = {},
		FirstVisible = nil,
		TargetBone = nil,
		AimPoint = nil,
		BlockedNormal = nil,
		BlockingInstance = nil,
		OutOfRange = false,
		Clearance = clearance,
		RayCount = 0,
	}
	if origin == nil or targetCharacter == nil then
		result.Reason = "missing_origin_or_target"
		return result
	end
	local rootPosition = AI_Perception.GetRootPosition(targetCharacter)
	if rootPosition == nil then
		result.Reason = "no_target_root"
		return result
	end
	result.Valid = true
	result.Distance = (rootPosition - origin).Magnitude
	if result.Distance > maxDistance then
		result.OutOfRange = true
		result.Reason = "out_of_range"
	end

	local bones = AI_Perception.ResolveExtremityBones(targetCharacter)
	for _, bone in ipairs(bones) do
		local delta = bone.Position - origin
		local distance = delta.Magnitude
		local entry = {
			Index = bone.Index,
			Name = bone.Name,
			Position = bone.Position,
			Distance = distance,
			Visible = false,
			Blocked = false,
			CenterClear = false,
			Peeking = false,
			PeekSide = 0,
			PeekMargin = 0,
			PeekPoint = nil,
			Hit = false,
			Normal = nil,
			Instance = nil,
			HitPosition = nil,
			OutOfRange = result.OutOfRange,
		}
		if result.OutOfRange then
			entry.Blocked = true
		elseif distance <= EPSILON then
			-- Origin sits on the bone: nothing can block a zero-length ray.
			entry.CenterClear = true
			entry.Visible = true
		else
			result.RayCount += 1
			local hit = castRay(origin, delta, params)
			if hit == nil then
				entry.CenterClear = true
				entry.Visible = true
			else
				entry.Hit = true
				entry.Blocked = true
				entry.Normal = hit.Normal or ZERO
				entry.Instance = hit.Instance
				entry.HitPosition = hit.Position
				if clearance > 0 then
					local tangent = AI_MathAndPhysics.HorizontalRight(delta)
					local plusPoint = bone.Position + tangent * clearance
					local minusPoint = bone.Position - tangent * clearance
					result.RayCount += 1
					local plusHit = castRay(origin, plusPoint - origin, params)
					local minusClear = false
					if plusHit == nil then
						entry.Peeking = true
						entry.PeekSide = 1
					else
						result.RayCount += 1
						local minusHit = castRay(origin, minusPoint - origin, params)
						minusClear = minusHit == nil
						if minusClear then
							entry.Peeking = true
							entry.PeekSide = -1
						end
					end
					if entry.Peeking then
						entry.Visible = true
						entry.PeekMargin = clearance
						entry.PeekPoint = entry.PeekSide > 0 and plusPoint or minusPoint
					end
				end
			end
		end

		if entry.Visible then
			result.VisibleCount += 1
			table.insert(result.VisibleBones, entry.Name)
			if entry.CenterClear then
				result.CenterVisibleCount += 1
				table.insert(result.CenterVisibleBones, entry.Name)
			end
			if entry.Peeking then
				result.PeekingCount += 1
				table.insert(result.PeekingBones, entry.Name)
			end
			if result.FirstVisible == nil then
				result.FirstVisible = entry
			end
		elseif entry.Normal ~= nil and result.BlockedNormal == nil then
			result.BlockedNormal = entry.Normal
			result.BlockingInstance = entry.Instance
		end
		table.insert(result.Bones, entry)
		result.ByBone[entry.Name] = entry
	end

	result.AnyVisible = result.VisibleCount > 0
	result.AnyCenterVisible = result.CenterVisibleCount > 0
	result.AnyPeeking = result.PeekingCount > 0
	result.VisibilityPercent = result.VisibleCount / math.max(result.TotalPoints, 1)

	-- Bone priority: Head -> UpperTorso -> first visible extremity in list order.
	-- A peeking bone aims at its exposed sliver (PeekPoint), never the hidden center.
	local function exposedPoint(entry)
		if entry.Peeking and entry.PeekPoint ~= nil then
			return entry.PeekPoint
		end
		return entry.Position
	end
	local head = result.ByBone.Head
	local torso = result.ByBone.UpperTorso
	if head ~= nil and head.Visible then
		result.TargetBone = head.Name
		result.AimPoint = exposedPoint(head)
	elseif torso ~= nil and torso.Visible then
		result.TargetBone = torso.Name
		result.AimPoint = exposedPoint(torso)
	elseif result.FirstVisible ~= nil then
		result.TargetBone = result.FirstVisible.Name
		result.AimPoint = exposedPoint(result.FirstVisible)
	end
	return result
end


-- Loadout / animation / stance analyzer ---------------------------------------------

local function readMember(instance, key)
	if instance == nil then
		return nil
	end
	local ok, value = pcall(function()
		return instance[key]
	end)
	if ok then
		return value
	end
	return nil
end

AI_Perception.KatanaDeflectAnimationIds = {
	["110358509711635"] = true,
	["111943779640553"] = true,
	["114445579574252"] = true,
	["116315405171252"] = true,
	["118144291125935"] = true,
	["120567011479119"] = true,
	["122933360020674"] = true,
	["123293403148826"] = true,
	["127119144354477"] = true,
	["131072510521727"] = true,
	["132022220827223"] = true,
	["132079943418107"] = true,
	["136354716301184"] = true,
	["137002111895907"] = true,
	["14761220206"] = true,
	["14761221711"] = true,
	["14761223422"] = true,
	["14761225204"] = true,
	["14761232380"] = true,
	["14761234917"] = true,
	["14761240825"] = true,
	["72143637955900"] = true,
	["74059324495957"] = true,
	["75381142568185"] = true,
	["75844592081515"] = true,
	["75920677847533"] = true,
	["77995180947430"] = true,
	["81132288854196"] = true,
	["83541611040586"] = true,
	["84363873883173"] = true,
	["88249558809763"] = true,
	["90436105114997"] = true,
	["90797895557136"] = true,
	["92502373956550"] = true,
	["92773106977434"] = true,
	["98242486936084"] = true,
}

AI_Perception.AnimationCategories = {
	Deflect = { "deflect", "parry", "block", "blocking", "guard", "reflect", "bladeguard", "counterstance" },
	Aim = { "aim", "aiming", "scope", "scoped", "bowdraw", "drawbow", "chargebow", "sniperaim", "steady", "focus" },
	Reload = { "reload", "reloading", "rechamber", "magin", "magout", "insertmag", "ejectmag", "clipin" },
	Heal = { "heal", "healing", "medkit", "healthkit", "bandage", "syringe", "inject", "consume", "drink", "eat", "useitem", "medic" },
	WarHorn = { "warhorn", "horn", "banner", "rally", "trumpet" },
	MeleeWindup = { "windup", "wind_up", "chargeattack", "heavyattack", "dashwindup", "lungewindup", "scythecharge", "chainsawrev", "knifedash", "stabwindup", "slashwindup" },
	Throw = { "throw", "throwing", "toss", "lob", "overhand", "grenadethrow", "molotovthrow", "utilitythrow" },
	Attack = { "attack", "slash", "swing", "stab", "cleave", "swipe", "lunge", "dash", "punch", "combo", "swordswing", "scytheswing" },
	Slide = { "slide", "sliding", "powerslide" },
	Crouch = { "crouch", "crouching", "duck", "crouchwalk" },
	Jump = { "jump", "jumping", "bhop", "doublejump", "airborne", "flip" },
	Equip = { "equip", "holster", "unholster", "raise", "swap", "deploy" },
}

local ANIMATION_CATEGORY_ORDER = {
	"Deflect", "Reload", "Heal", "WarHorn", "MeleeWindup", "Throw", "Aim",
	"Attack", "Slide", "Crouch", "Jump", "Equip",
}

local AIM_WEAPONS = {
	Sniper = true,
	Bow = true,
	Crossbow = true,
	FlareGun = true,
	Distortion = true,
	FreezeRay = true,
	Permafrost = true,
}

local MELEE_DASH_WEAPONS = {
	Scythe = true,
	Chainsaw = true,
	Knife = true,
}

local MELEE_WEAPONS = {
	Katana = true,
	Scythe = true,
	Chainsaw = true,
	BattleAxe = true,
	Fists = true,
	Knife = true,
	Maul = true,
	Spear = true,
	GlastShard = true,
}

AI_Perception.DefaultActionDurations = {
	Reload = 1.8,
	Heal = 2.2,
	WarHorn = 1.4,
	Deflect = 0.6,
	Aim = 1.0,
	Throw = 0.5,
	Attack = 0.30,
	MeleeWindup = 0.35,
	Slide = 0.45,
	Crouch = 0.25,
	Jump = 0.3,
	Equip = 0.4,
}

AI_Perception.MeleeWindupDurations = {
	Scythe = 0.45,
	Chainsaw = 0.35,
	Knife = 0.28,
	Katana = 0.22,
	BattleAxe = 0.40,
	Fists = 0.25,
	Maul = 0.50,
	Spear = 0.35,
	GlastShard = 0.30,
}

local function containsAny(text, patterns)
	if text == nil or text == "" then
		return false, nil
	end
	for _, pattern in ipairs(patterns) do
		if string.find(text, pattern, 1, true) ~= nil then
			return true, pattern
		end
	end
	return false, nil
end

-- Boundary-aware track matching: tracks are tokenised on separators and
-- camelCase boundaries, and a pattern only matches a whole token or a short
-- contiguous token join. This keeps "eat" off "Death" and "aim" off "claim".
local function tokenizeText(value)
	if type(value) ~= "string" or value == "" then
		return {}
	end
	local tokens = {}
	for chunk in string.gmatch(value, "[%w]+") do
		local length = #chunk
		local start = 1
		for index = 2, length do
			local prev = string.sub(chunk, index - 1, index - 1)
			local current = string.sub(chunk, index, index)
			local nextChar = index < length and string.sub(chunk, index + 1, index + 1) or ""
			local boundary = false
			if string.match(prev, "%l") and string.match(current, "%u") then
				boundary = true
			elseif string.match(prev, "%u") and string.match(current, "%u") and nextChar ~= "" and string.match(nextChar, "%l") then
				boundary = true
			end
			if boundary then
				local part = string.lower(string.sub(chunk, start, index - 1))
				if part ~= "" then
					table.insert(tokens, part)
				end
				start = index
			end
		end
		local tail = string.lower(string.sub(chunk, start))
		if tail ~= "" then
			table.insert(tokens, tail)
		end
	end
	return tokens
end

local function tokensContainPattern(tokens, pattern)
	if type(pattern) ~= "string" or pattern == "" then
		return false
	end
	local count = #tokens
	local patternLength = #pattern
	for index = 1, count do
		local joined = ""
		for span = 1, math.min(3, count - index + 1) do
			joined = joined .. tokens[index + span - 1]
			if joined == pattern then
				return true
			end
			if #joined >= patternLength then
				break
			end
		end
	end
	return false
end

-- Classifies one playing AnimationTrack into a counter-relevant category.
-- Known Katana reflect animation IDs from the Rivals asset set always win.
function AI_Perception.ClassifyTrack(trackName, animationId, weaponName)
	local idKey = animationId ~= nil and tostring(animationId) or ""
	local digitKey = string.match(idKey, "%d+") or ""
	if digitKey ~= "" and AI_Perception.KatanaDeflectAnimationIds[digitKey] then
		return "Deflect"
	end
	local weapon = AI_Perception.ResolveWeapon(weaponName) or weaponName
	local nameTokens = tokenizeText(trackName)
	local idTokens = tokenizeText(idKey)
	local function matchesCategory(patterns)
		for _, pattern in ipairs(patterns) do
			local normalized = normalizeKey(pattern)
			if normalized ~= nil and normalized ~= "" then
				if tokensContainPattern(nameTokens, normalized) or tokensContainPattern(idTokens, normalized) then
					return true
				end
			end
		end
		return false
	end
	for _, category in ipairs(ANIMATION_CATEGORY_ORDER) do
		if matchesCategory(AI_Perception.AnimationCategories[category]) then
			return category
		end
	end
	-- Generic draw handling: Aim for bows/snipers/crossbows, Equip otherwise.
	if tokensContainPattern(nameTokens, "draw") or tokensContainPattern(nameTokens, "drawing") then
		if weapon ~= nil and (AIM_WEAPONS[weapon] == true or weapon == "Bow" or weapon == "Sniper" or weapon == "Crossbow") then
			return "Aim"
		end
		return "Equip"
	end
	return nil
end

local function normalizeAnimationId(animationId)
	if animationId == nil then
		return ""
	end
	return tostring(animationId)
end

-- Reads every playing AnimationTrack from the character's Animator(s).
function AI_Perception.CollectAnimationTracks(targetCharacter, weaponName, options)
	local opts = options or {}
	local playing = {}
	local animators = {}
	local seen = {}
	local function addAnimator(animator)
		if animator ~= nil and not seen[animator] then
			seen[animator] = true
			table.insert(animators, animator)
		end
	end
	if opts.Animator ~= nil then
		addAnimator(opts.Animator)
	end
	local humanoid = AI_Perception.GetCharacterHumanoid(targetCharacter)
	if humanoid ~= nil then
		addAnimator(findFirstChildOfClass(humanoid, "Animator"))
		addAnimator(findFirstChildDeep(humanoid, "Animator"))
	end
	addAnimator(findFirstChildDeep(targetCharacter, "Animator"))
	local viewModel = opts.ViewModel
	if viewModel ~= nil then
		addAnimator(findFirstChildDeep(viewModel, "Animator"))
	end

	local maxTracks = math.max(1, math.floor(numberOr(opts.MaxTracks, 32)))
	for _, animator in ipairs(animators) do
		local ok, tracks = pcall(function()
			return animator:GetPlayingAnimationTracks()
		end)
		if ok and type(tracks) == "table" then
			for _, track in ipairs(tracks) do
				if #playing >= maxTracks then
					break
				end
				local isPlaying = readMember(track, "IsPlaying")
				local speed = numberOr(readMember(track, "Speed"), 1)
				local length = numberOr(readMember(track, "Length"), nil)
				local timePosition = numberOr(readMember(track, "TimePosition"), 0)
				local animation = readMember(track, "Animation")
				local animationId = normalizeAnimationId(readMember(animation, "AnimationId"))
				local name = tostring(readMember(track, "Name") or readMember(animation, "Name") or "")
				local valid = isPlaying ~= false and speed > 0
				if valid and length ~= nil and length > 0 and timePosition >= length then
					valid = false
				end
				if valid then
					local category = AI_Perception.ClassifyTrack(name, animationId, weaponName)
					table.insert(playing, {
						Name = name,
						AnimationId = animationId,
						TimePosition = timePosition,
						Length = length,
						Speed = speed,
						Priority = readMember(track, "Priority"),
						IsPlaying = isPlaying ~= false,
						Category = category or "Other",
						Categorized = category ~= nil,
						Track = track,
					})
				end
			end
		end
	end
	return playing
end

local function remainingOfTrack(track, defaultDuration)
	if track == nil then
		return nil
	end
	local length = numberOr(track.Length, nil)
	local position = numberOr(track.TimePosition, 0)
	local speed = numberOr(track.Speed, 1)
	if speed <= 0 then
		speed = 1
	end
	if length ~= nil and length > 0 then
		local remaining = (length - position) / speed
		if remaining < 0 then
			remaining = 0
		end
		return remaining
	end
	return defaultDuration
end

local function attrAny(instances, names)
	for _, instance in ipairs(instances) do
		if instance ~= nil then
			for _, name in ipairs(names) do
				local value = getAttribute(instance, name)
				if value ~= nil then
					return value, name, instance
				end
			end
		end
	end
	return nil, nil, nil
end

local function attrTyped(instances, names, predicate)
	for _, instance in ipairs(instances) do
		if instance ~= nil then
			for _, name in ipairs(names) do
				local value = getAttribute(instance, name)
				if value ~= nil and predicate(value) then
					return value
				end
			end
		end
	end
	return nil
end

local function attrBoolean(instances, names)
	-- Wrong-typed attributes (e.g. a string in IsParrying) are skipped so a
	-- later source/alias carrying the real boolean still lands.
	local value = attrTyped(instances, names, function(candidate)
		return type(candidate) == "boolean" or (type(candidate) == "number" and isFiniteNumber(candidate))
	end)
	if type(value) == "boolean" then
		return value
	end
	if type(value) == "number" then
		return value ~= 0
	end
	return false
end

local function attrNumber(instances, names)
	return attrTyped(instances, names, function(candidate)
		return type(candidate) == "number" and isFiniteNumber(candidate)
	end)
end

function AI_Perception.GetEquippedTool(targetCharacter, explicitTool)
	if explicitTool ~= nil then
		return explicitTool
	end
	if targetCharacter == nil then
		return nil
	end
	local tool = findFirstChildOfClass(targetCharacter, "Tool")
	if tool ~= nil then
		return tool
	end
	local fallback = nil
	for _, child in ipairs(getChildren(targetCharacter)) do
		if isA(child, "Tool") or child.ClassName == "Tool" then
			if getAttribute(child, "Equipped") == true then
				return child
			end
			if fallback == nil then
				fallback = child
			end
		end
	end
	return fallback
end

local function detectAimLaser(targetCharacter, tool, options)
	local roots = {}
	if tool ~= nil then
		table.insert(roots, tool)
	end
	if targetCharacter ~= nil then
		table.insert(roots, targetCharacter)
	end
	local keywords = { "laser", "aimline", "sightline", "sniperline", "redline", "aimbeam", "laserbeam", "aimlaser" }
	local inspected = 0
	for _, root in ipairs(roots) do
		for _, descendant in ipairs(getDescendants(root)) do
			inspected += 1
			if inspected > 400 then
				break
			end
			local nameKey = normalizeKey(readMember(descendant, "Name")) or ""
			local matched = containsAny(nameKey, keywords)
			if matched then
				local enabled = readMember(descendant, "Enabled")
				local transparency = numberOr(readMember(descendant, "Transparency"), 0)
				local active = enabled ~= false and transparency < 0.95
				if active and getParent(descendant) ~= nil then
					local origin = nil
					local endpoint = nil
					local attachment0 = readMember(descendant, "Attachment0")
					local attachment1 = readMember(descendant, "Attachment1")
					origin = AI_Perception.GetInstancePosition(attachment0) or AI_Perception.GetInstancePosition(descendant)
					endpoint = AI_Perception.GetInstancePosition(attachment1)
					if endpoint == nil then
						local cframe = readMember(descendant, "CFrame")
						local look = cframe ~= nil and cframe.LookVector or nil
						if origin ~= nil and look ~= nil then
							endpoint = origin + look * numberOr(options.LaserRange, 120)
						end
					end
					return {
						Active = true,
						Instance = descendant,
						Name = readMember(descendant, "Name"),
						Origin = origin,
						Endpoint = endpoint,
					}
				end
			end
		end
	end
	return { Active = false, Instance = nil, Name = nil, Origin = nil, Endpoint = nil }
end

local function resolveWindow(active, trackRemaining, hasTrack, attrRemaining, previousRemaining, deltaTime, defaultDuration)
	if not active then
		return 0
	end
	if hasTrack and trackRemaining ~= nil then
		return math.max(trackRemaining, 0)
	end
	if attrRemaining ~= nil then
		return math.max(attrRemaining, 0)
	end
	if previousRemaining ~= nil and previousRemaining > 0 then
		return math.max(previousRemaining - math.max(deltaTime or 0, 0), 0.02)
	end
	return defaultDuration
end

-- Full target analysis: tool, attributes, playing tracks, weapon-specific
-- windows (Deflect, Aim/Laser, Reload, Heal, WarHorn, Throw, Melee windup) and
-- movement stance.
function AI_Perception.AnalyzeTarget(targetCharacter, previous, deltaTime, options)
	local opts = options or {}
	local dt = numberOr(deltaTime, 0)
	local now = numberOr(opts.Now, os.clock())
	local previousState = type(previous) == "table" and previous or nil
	local tool = AI_Perception.GetEquippedTool(targetCharacter, opts.Tool)
	-- Packed list: a nil tool must not create a hole that stops ipairs before
	-- the character's own attributes are read.
	local attributesSources = {}
	if tool ~= nil then
		table.insert(attributesSources, tool)
	end
	if targetCharacter ~= nil then
		table.insert(attributesSources, targetCharacter)
	end

	local weaponRaw = opts.WeaponOverride
	if weaponRaw == nil and tool ~= nil then
		weaponRaw = readMember(tool, "Name")
	end
	if weaponRaw == nil then
		local rawWeaponAttr = attrAny(attributesSources, { "EquippedWeapon", "CurrentWeapon", "Weapon", "ToolName" })
		weaponRaw = rawWeaponAttr
	end
	local weaponKey = AI_Perception.ResolveWeapon(weaponRaw)
	local weaponName = weaponKey or (type(weaponRaw) == "string" and weaponRaw or nil)
	if weaponName == nil and previousState ~= nil then
		weaponName = previousState.Weapon
		weaponKey = previousState.WeaponKey
	end
	if weaponName == nil then
		weaponName = "Unknown"
	end
	local profile = AI_Perception.GetWeaponProfile(weaponName)
	local weaponClass = profile ~= nil and profile.Class or "Unknown"
	local isMelee = profile ~= nil and profile.Class == "Melee" or MELEE_WEAPONS[weaponKey or weaponName] == true

	local tracks = AI_Perception.CollectAnimationTracks(targetCharacter, weaponName, opts)
	local byCategory = {}
	local latestByCategory = {}
	for _, track in ipairs(tracks) do
		local category = track.Categorized and track.Category or nil
		if category ~= nil then
			byCategory[category] = true
			local current = latestByCategory[category]
			if current == nil then
				latestByCategory[category] = track
			else
				local remaining = remainingOfTrack(track, nil)
				local currentRemaining = remainingOfTrack(current, nil)
				if remaining ~= nil and (currentRemaining == nil or remaining < currentRemaining) then
					latestByCategory[category] = track
				end
			end
		end
	end

	-- Attribute inputs (target Tool first, then Character).
	local attrReloading = attrBoolean(attributesSources, { "IsReloading", "Reloading", "IsReload" })
	local attrParrying = attrBoolean(attributesSources, { "IsParrying", "Parrying", "Deflecting", "IsDeflecting", "Blocking", "IsBlocking" })
	local attrCharging = attrBoolean(attributesSources, { "IsCharging", "Charging" })
	local attrAiming = attrBoolean(attributesSources, { "IsAiming", "Aiming", "Scoped", "IsScoped" })
	local attrHealing = attrBoolean(attributesSources, { "IsHealing", "Healing", "UsingMedkit", "IsUsingMedkit", "IsUsingItem" })
	local attrHorn = attrBoolean(attributesSources, { "IsUsingWarHorn", "UsingWarHorn", "IsRingingHorn", "RingingWarHorn" })
	local attrThrow = attrBoolean(attributesSources, { "IsThrowing", "Throwing", "IsCookingGrenade", "CookingGrenade" })
	local attrCrouch = attrBoolean(attributesSources, { "IsCrouching", "Crouching", "Crouched", "Ducked", "IsDucked" })
	local attrSlide = attrBoolean(attributesSources, { "IsSliding", "Sliding" })
	local attrLaser = attrBoolean(attributesSources, { "LaserActive", "AimLaserActive", "IsLaserActive" })

	local attrReloadRemaining = attrNumber(attributesSources, { "ReloadRemaining", "ReloadTimeLeft", "ReloadRemainingSeconds" })
	local attrHealRemaining = attrNumber(attributesSources, { "HealRemaining", "HealTimeLeft", "HealRemainingSeconds" })
	local attrHornRemaining = attrNumber(attributesSources, { "WarHornRemaining", "HornTimeLeft", "WarHornRemainingSeconds" })
	local attrThrowRemaining = attrNumber(attributesSources, { "ThrowRemaining", "ThrowTimeLeft", "IsThrowingRemaining" })
	local attrDeflectRemaining = attrNumber(attributesSources, { "ParryRemaining", "DeflectRemaining", "ParryTimeLeft" })
	local attrWindupRemaining = attrNumber(attributesSources, { "WindupRemaining", "ChargeRemaining", "AttackWindupRemaining" })
	local attrAimRemaining = attrNumber(attributesSources, { "AimChargeTime", "ChargeTimeRemaining", "AimTimeRemaining" })

	local ammoCount = attrNumber(attributesSources, { "AmmoCount", "Ammo", "CurrentAmmo", "Clip", "AmmoInMag" })
	local ammoMax = attrNumber(attributesSources, { "AmmoMax", "MaxAmmo", "MagSize", "MagazineSize" })
	local ammoReserve = attrNumber(attributesSources, { "ReserveAmmo", "AmmoReserve", "Reserve" })

	local laserInfo = detectAimLaser(targetCharacter, tool, opts)
	local laserActive = laserInfo.Active or attrLaser

	local hasReload = byCategory.Reload == true
	local hasDeflect = byCategory.Deflect == true
	local hasAim = byCategory.Aim == true
	local hasHeal = byCategory.Heal == true
	local hasHorn = byCategory.WarHorn == true
	local hasThrow = byCategory.Throw == true
	local hasWindup = byCategory.MeleeWindup == true
	local hasAttack = byCategory.Attack == true
	local hasSlide = byCategory.Slide == true
	local hasCrouch = byCategory.Crouch == true
	local hasJump = byCategory.Jump == true

	local previousDeflect = previousState and numberOr(previousState.DeflectRemainingSeconds, 0) or 0
	local previousReload = previousState and numberOr(previousState.ReloadRemainingSeconds, 0) or 0
	local previousHeal = previousState and numberOr(previousState.HealRemainingSeconds, 0) or 0
	local previousHorn = previousState and numberOr(previousState.WarHornRemainingSeconds, 0) or 0
	local previousThrow = previousState and numberOr(previousState.ThrowRemainingSeconds, 0) or 0
	local previousWindup = previousState and numberOr(previousState.WindupRemainingSeconds, 0) or 0
	local previousAim = previousState and numberOr(previousState.AimChargeRemainingSeconds, 0) or 0

	-- Deflect is a Katana mechanic. A generic "Block" track on another weapon
	-- (or on the character) does not arm reflect against projectiles; a deflect
	-- cue only counts for Katana or when the weapon could not be identified.
	local katana = weaponKey == "Katana" or weaponName == "Katana"
	local katanaDeflect = katana or (hasDeflect and (weaponKey == nil or weaponName == "Unknown"))
	local isParrying = (attrParrying or hasDeflect) and katanaDeflect
	local isDeflecting = isParrying
	local deflectTrackRemaining = (hasDeflect and katanaDeflect) and remainingOfTrack(latestByCategory.Deflect, AI_Perception.DefaultActionDurations.Deflect) or nil
	local deflectRemaining = resolveWindow(isDeflecting, deflectTrackRemaining, hasDeflect and katanaDeflect, attrDeflectRemaining, previousDeflect, dt, AI_Perception.DefaultActionDurations.Deflect)

	-- Reload / Heal / WarHorn / Throw windows.
	local isReloading = attrReloading or hasReload
	local reloadTrackRemaining = hasReload and remainingOfTrack(latestByCategory.Reload, AI_Perception.DefaultActionDurations.Reload) or nil
	local reloadRemaining = resolveWindow(isReloading, reloadTrackRemaining, hasReload, attrReloadRemaining, previousReload, dt, AI_Perception.DefaultActionDurations.Reload)

	local isHealing = attrHealing or hasHeal
	local healTrackRemaining = hasHeal and remainingOfTrack(latestByCategory.Heal, AI_Perception.DefaultActionDurations.Heal) or nil
	local healRemaining = resolveWindow(isHealing, healTrackRemaining, hasHeal, attrHealRemaining, previousHeal, dt, AI_Perception.DefaultActionDurations.Heal)

	local isUsingWarHorn = attrHorn or hasHorn
	local hornTrackRemaining = hasHorn and remainingOfTrack(latestByCategory.WarHorn, AI_Perception.DefaultActionDurations.WarHorn) or nil
	local hornRemaining = resolveWindow(isUsingWarHorn, hornTrackRemaining, hasHorn, attrHornRemaining, previousHorn, dt, AI_Perception.DefaultActionDurations.WarHorn)

	local isThrowing = attrThrow or hasThrow
	local throwTrackRemaining = hasThrow and remainingOfTrack(latestByCategory.Throw, AI_Perception.DefaultActionDurations.Throw) or nil
	local throwRemaining = resolveWindow(isThrowing, throwTrackRemaining, hasThrow, attrThrowRemaining, previousThrow, dt, AI_Perception.DefaultActionDurations.Throw)

	-- Aim / charge / laser.
	local aimWeapon = AIM_WEAPONS[weaponKey or weaponName] == true or weaponKey == "Sniper" or weaponKey == "Bow" or weaponKey == "Crossbow"
	local isCharging = attrCharging or hasAim
	local isAiming = attrAiming or (attrCharging and aimWeapon) or hasAim or (laserActive and aimWeapon)
	local aimKind = nil
	if isAiming or laserActive then
		if weaponKey == "Sniper" or weaponName == "Sniper" then
			aimKind = "Sniper"
		elseif weaponKey == "Bow" or weaponKey == "Crossbow" or weaponName == "Bow" then
			aimKind = "Bow"
		elseif weaponKey == "FlareGun" or weaponKey == "Distortion" then
			aimKind = weaponKey
		elseif weaponKey == "FreezeRay" or weaponKey == "Permafrost" then
			aimKind = weaponKey
		elseif laserActive then
			aimKind = "Laser"
		end
	end
	local aimTrackRemaining = (hasAim or attrAiming) and remainingOfTrack(latestByCategory.Aim, AI_Perception.DefaultActionDurations.Aim) or nil
	local aimRemaining = resolveWindow(isAiming, aimTrackRemaining, hasAim, attrAimRemaining, previousAim, dt, AI_Perception.DefaultActionDurations.Aim)

	-- Melee windup: Scythe / Chainsaw / Knife dash windup, plus any melee attack.
	local dashMelee = MELEE_DASH_WEAPONS[weaponKey or weaponName] == true
	local windupActive = hasWindup or (dashMelee and (attrCharging or hasAttack)) or (isMelee and attrCharging)
	local isMeleeWindup = windupActive and (dashMelee or hasWindup or isMelee)
	local windupDefault = AI_Perception.MeleeWindupDurations[weaponKey or weaponName] or AI_Perception.DefaultActionDurations.MeleeWindup
	local windupTrackRemaining = (hasWindup and remainingOfTrack(latestByCategory.MeleeWindup, windupDefault))
		or ((hasAttack and windupActive) and remainingOfTrack(latestByCategory.Attack, windupDefault) or nil)
	local windupRemaining = resolveWindow(isMeleeWindup, windupTrackRemaining, hasWindup or hasAttack, attrWindupRemaining, previousWindup, dt, windupDefault)
	local isMeleeAttack = isMelee and (hasAttack or hasWindup or attrCharging)

	-- Stance.
	local velocity = AI_Perception.GetTargetVelocity(targetCharacter)
	local horizontalSpeed = horizontalMagnitude(velocity)
	local verticalSpeed = velocity.Y or 0
	local isSliding = attrSlide or hasSlide
	local isCrouching = attrCrouch or hasCrouch
	local isAirborne = (not isSliding and not isCrouching) and (math.abs(verticalSpeed) > 6 or hasJump)
	local stance = "Standing"
	if isSliding then
		stance = "Sliding"
	elseif isAirborne then
		stance = "Airborne"
	elseif isCrouching then
		stance = "Crouching"
	elseif horizontalSpeed > 2 then
		stance = "Running"
	end
	local hipHeight = attrNumber(attributesSources, { "HipHeight" })
		or numberOr(readMember(AI_Perception.GetCharacterHumanoid(targetCharacter), "HipHeight"), nil)

	local vulnerable = isReloading or isHealing or isUsingWarHorn or isThrowing or isMeleeWindup
	local punishRemaining = 0
	if isReloading then
		punishRemaining = math.max(punishRemaining, reloadRemaining)
	end
	if isHealing then
		punishRemaining = math.max(punishRemaining, healRemaining)
	end
	if isUsingWarHorn then
		punishRemaining = math.max(punishRemaining, hornRemaining)
	end
	if isThrowing then
		punishRemaining = math.max(punishRemaining, throwRemaining)
	end
	if isMeleeWindup then
		punishRemaining = math.max(punishRemaining, windupRemaining)
	end

	local analysis = {
		Timestamp = now,
		DeltaTime = dt,
		Character = targetCharacter,
		Tool = tool,
		Weapon = weaponName,
		WeaponKey = weaponKey,
		WeaponClass = weaponClass,
		WeaponProfile = profile,
		IsMelee = isMelee,
		IsDashMelee = dashMelee,
		Tracks = tracks,
		TrackCount = #tracks,
		ByCategory = byCategory,

		IsReloading = isReloading,
		ReloadRemainingSeconds = reloadRemaining,
		IsParrying = isParrying,
		IsDeflecting = isDeflecting,
		DeflectActive = isDeflecting,
		DeflectRemainingSeconds = deflectRemaining,
		IsCharging = isCharging,
		IsAiming = isAiming,
		AimKind = aimKind,
		AimChargeRemainingSeconds = aimRemaining,
		LaserActive = laserActive,
		LaserInstance = laserInfo.Instance,
		LaserOrigin = laserInfo.Origin,
		LaserEnd = laserInfo.Endpoint,
		IsHealing = isHealing,
		HealRemainingSeconds = healRemaining,
		IsUsingWarHorn = isUsingWarHorn,
		WarHornRemainingSeconds = hornRemaining,
		IsThrowing = isThrowing,
		ThrowRemainingSeconds = throwRemaining,
		IsAttacking = isMeleeAttack,
		IsMeleeWindup = isMeleeWindup,
		IsMeleeAttack = isMeleeAttack,
		WindupWeapon = isMeleeWindup and weaponName or nil,
		WindupRemainingSeconds = windupRemaining,
		MeleeDashWindup = isMeleeWindup and dashMelee,

		AmmoCount = ammoCount,
		AmmoMax = ammoMax,
		AmmoReserve = ammoReserve,
		AmmoEmpty = ammoCount ~= nil and ammoCount <= 0,

		Stance = stance,
		IsCrouching = isCrouching,
		IsSliding = isSliding,
		IsAirborne = isAirborne,
		IsGrounded = not isAirborne and not isSliding,
		Velocity = velocity,
		Speed = velocity.Magnitude,
		HorizontalSpeed = horizontalSpeed,
		VerticalSpeed = verticalSpeed,
		HipHeight = hipHeight,

		Vulnerable = vulnerable,
		PunishWindowRemainingSeconds = punishRemaining,
	}

	-- Convenience flags table for counters that iterate flag names.
	analysis.Flags = {
		IsReloading = isReloading,
		IsDeflecting = isDeflecting,
		IsAiming = isAiming,
		LaserActive = laserActive,
		IsHealing = isHealing,
		IsUsingWarHorn = isUsingWarHorn,
		IsThrowing = isThrowing,
		IsMeleeWindup = isMeleeWindup,
		IsCrouching = isCrouching,
		IsSliding = isSliding,
		IsAirborne = isAirborne,
		Vulnerable = vulnerable,
	}
	return analysis
end

function AI_Perception.IsVulnerableWindow(analysis)
	return type(analysis) == "table" and analysis.Vulnerable == true
end

function AI_Perception.GetPunishWindowRemaining(analysis)
	if type(analysis) ~= "table" then
		return 0
	end
	return numberOr(analysis.PunishWindowRemainingSeconds, 0)
end

function AI_Perception.HasDeflectActive(analysis)
	return type(analysis) == "table" and analysis.IsDeflecting == true
end


-- Hazard / projectile scanner -------------------------------------------------------

AI_Perception.HazardDefs = {
	SubspaceTripmine = {
		Type = "SubspaceTripmine", Kind = "Tripmine",
		Tags = { "SubspaceTripmine", "Tripmine", "AI_Hazard_Tripmine" },
		NamePatterns = { "subspacetripmine", "tripmine", "subspace" },
		FuseTime = 0.15, BlastRadius = 18, DangerMargin = 2, Threat = 100,
		UsesBlast = true, CoverBlast = true, Corridor = true,
	},
	SmokeGrenade = {
		Type = "SmokeGrenade", Kind = "Smoke",
		Tags = { "SmokeGrenade", "SmokeZone", "AI_Hazard_Smoke" },
		NamePatterns = { "smokegrenade", "smokezone", "smokepuff", "smokescreen", "smoke" },
		FuseTime = 1.2, BlastRadius = 0, DangerMargin = 0, EffectRadius = 16, Threat = 25,
		UsesBlast = false, CoverBlast = false, Smoke = true, BlocksVision = true, DefaultDuration = 10,
	},
	Flashbang = {
		Type = "Flashbang", Kind = "Flash",
		Tags = { "Flashbang", "FlashGrenade", "AI_Hazard_Flashbang" },
		NamePatterns = { "flashbang", "flashgrenade", "flash" },
		FuseTime = 1.5, BlastRadius = 35, DangerMargin = 3, Threat = 72,
		UsesBlast = false, CoverBlast = false, Flash = true,
	},
	FragGrenade = {
		Type = "FragGrenade", Kind = "Grenade",
		Tags = { "FragGrenade", "AI_Hazard_FragGrenade" },
		NamePatterns = { "fraggrenade", "frag" },
		FuseTime = 2.6, BlastRadius = 18, DangerMargin = 2, Threat = 90,
		UsesBlast = true, CoverBlast = true,
	},
	Satchel = {
		Type = "Satchel", Kind = "Satchel",
		Tags = { "Satchel", "StickySatchel", "AI_Hazard_Satchel" },
		NamePatterns = { "satchel", "satchelcharge", "stickybomb", "c4" },
		FuseTime = 3.0, BlastRadius = 20, DangerMargin = 2, Threat = 95,
		UsesBlast = true, CoverBlast = true,
	},
	Molotov = {
		Type = "Molotov", Kind = "FireZone",
		Tags = { "Molotov", "MolotovFire", "FireZone", "AI_Hazard_Molotov" },
		NamePatterns = { "molotov", "molotovfire", "molotovbottle", "firezone", "firepuddle", "burnzone" },
		FuseTime = 0, BlastRadius = 16, DangerMargin = 2, Threat = 88,
		UsesBlast = true, CoverBlast = true, Fire = true, ActiveZone = true, DefaultDuration = 6,
	},
	FlareGun = {
		Type = "FlareGun", Kind = "FireZone",
		Tags = { "FlareGun", "Flare", "FlareFire", "AI_Hazard_Flare" },
		NamePatterns = { "flareshot", "flarefire", "flaregun", "flare" },
		FuseTime = 0.5, BlastRadius = 16, DangerMargin = 2, Threat = 86,
		UsesBlast = true, CoverBlast = true, Fire = true, Projectile = true, GravityScale = 0.85, DefaultDuration = 5,
	},
	Distortion = {
		Type = "Distortion", Kind = "Vortex",
		Tags = { "Distortion", "DistortionVortex", "Vortex", "AI_Hazard_Distortion" },
		NamePatterns = { "distortionvortex", "distortion", "vortex", "blackhole" },
		FuseTime = 0, BlastRadius = 25, DangerMargin = 1, Threat = 85,
		UsesBlast = true, CoverBlast = true, Vortex = true, ActiveZone = true, DefaultDuration = 3.5,
	},
	RPG = {
		Type = "RPG", Kind = "Rocket",
		Tags = { "RPG", "Rocket", "RPGProjectile", "AI_Hazard_RPG" },
		NamePatterns = { "rpgrocket", "rpgprojectile", "rocket", "rpg" },
		FuseTime = 0, BlastRadius = 16, DangerMargin = 2, Threat = 96,
		UsesBlast = true, CoverBlast = true, Projectile = true, GravityScale = 0, MaxLifetime = 5,
	},
	Trowel = {
		Type = "Trowel", Kind = "Wall",
		Tags = { "TrowelWall", "Trowel", "AI_Hazard_Trowel" },
		NamePatterns = { "trowelwall", "trowel", "playerwall", "placedwall" },
		FuseTime = 0, BlastRadius = 0, DangerMargin = 0, Threat = 0,
		UsesBlast = false, CoverBlast = false, Wall = true, BlocksVision = true,
	},
}

-- Discovery order is part of the classifier: specific names win before
-- broader substrings can steal them.
AI_Perception.HazardOrder = {
	"SubspaceTripmine", "SmokeGrenade", "Flashbang", "FragGrenade", "Satchel",
	"Molotov", "FlareGun", "Distortion", "RPG", "Trowel",
}

AI_Perception.HazardTypeAliases = {
	frag = "FragGrenade", fraggrenade = "FragGrenade", grenade = "FragGrenade",
	satchel = "Satchel", c4 = "Satchel", stickybomb = "Satchel",
	subspacetripmine = "SubspaceTripmine", tripmine = "SubspaceTripmine", subspace = "SubspaceTripmine",
	molotov = "Molotov", firezone = "Molotov", firepuddle = "Molotov",
	smoke = "SmokeGrenade", smokegrenade = "SmokeGrenade", smokezone = "SmokeGrenade",
	flashbang = "Flashbang", flash = "Flashbang",
	rpg = "RPG", rocket = "RPG", rpgrocket = "RPG",
	flare = "FlareGun", flaregun = "FlareGun", flarefire = "FlareGun",
	distortion = "Distortion", vortex = "Distortion",
	trowel = "Trowel", trowelwall = "Trowel", playerwall = "Trowel",
}

local HAZARD_NAME_LOOKUP = {}
for hazardType, definition in pairs(AI_Perception.HazardDefs) do
	for _, pattern in ipairs(definition.NamePatterns) do
		HAZARD_NAME_LOOKUP[normalizeKey(pattern)] = hazardType
	end
end

AI_Perception.HazardTagToType = {}
for hazardType, definition in pairs(AI_Perception.HazardDefs) do
	for _, tag in ipairs(definition.Tags) do
		AI_Perception.HazardTagToType[tag] = hazardType
	end
end

local function instanceHasTag(instance, tagName)
	if CollectionService ~= nil then
		local ok, result = pcall(function()
			return CollectionService:HasTag(instance, tagName)
		end)
		if ok and result == true then
			return true
		end
	end
	if instance ~= nil then
		local ok, result = pcall(function()
			return instance:HasTag(tagName) == true
		end)
		if ok and result == true then
			return true
		end
	end
	return false
end

local function hasAncestorClass(instance, className, maxDepth)
	local current = instance
	local depth = 0
	local limit = maxDepth or 6
	while current ~= nil and depth < limit do
		if isA(current, className) or (readMember(current, "ClassName") == className) then
			return true
		end
		current = getParent(current)
		depth += 1
	end
	return false
end

local function quickNameHazardType(name)
	local key = normalizeKey(name)
	if key == nil then
		return nil
	end
	for _, typeName in ipairs(AI_Perception.HazardOrder) do
		local def = AI_Perception.HazardDefs[typeName]
		for _, pattern in ipairs(def.NamePatterns) do
			if string.find(key, normalizeKey(pattern), 1, true) ~= nil then
				return typeName
			end
		end
	end
	return nil
end

-- Classifies one Instance as a hazard type, or nil when it is not a hazard.
-- Held Tools and character children are ignored so a player carrying a
-- FragGrenade/GrenadeLauncher never registers as a live hazard.
function AI_Perception.ClassifyHazard(instance)
	if instance == nil then
		return nil
	end
	if hasAncestorClass(instance, "Tool", 4) or isA(instance, "Tool") then
		return nil
	end
	if getAttribute(instance, "IsHazard") == false then
		return nil
	end
	local explicit = getAttribute(instance, "HazardType") or getAttribute(instance, "AIHazardType")
	if type(explicit) == "string" then
		local key = normalizeKey(explicit)
		local mapped = AI_Perception.HazardTypeAliases[key or ""]
		if mapped ~= nil then
			return mapped
		end
	end
	for _, tag in ipairs({ "Hazard", "AI_Hazard", "RivalsHazard" }) do
		if instanceHasTag(instance, tag) then
			local typed = getAttribute(instance, "HazardType")
			if type(typed) == "string" then
				local mapped = AI_Perception.HazardTypeAliases[normalizeKey(typed) or ""]
				if mapped ~= nil then
					return mapped
				end
			end
		end
	end
	for _, hazardType in ipairs(AI_Perception.HazardOrder) do
		local definition = AI_Perception.HazardDefs[hazardType]
		for _, tag in ipairs(definition.Tags) do
			if instanceHasTag(instance, tag) then
				return hazardType
			end
		end
	end
	local name = readMember(instance, "Name")
	return quickNameHazardType(name)
end

-- Builds the candidate list: explicit candidates, CollectionService tags and
-- a name-filtered workspace sweep. Duplicate instances are collapsed.
function AI_Perception.CollectHazardCandidates(options)
	local opts = options or {}
	local candidates = {}
	local seen = {}
	local registry = {}

	local function add(instance, source)
		if instance == nil or seen[instance] then
			return
		end
		seen[instance] = true
		registry[#registry + 1] = instance
		local hazardType = AI_Perception.ClassifyHazard(instance)
		if hazardType ~= nil then
			table.insert(candidates, { Instance = instance, Type = hazardType, Source = source })
		end
	end

	if type(opts.Candidates) == "table" then
		for _, candidate in ipairs(opts.Candidates) do
			if type(candidate) == "table" and candidate.Instance ~= nil then
				local hazardType = candidate.Type or AI_Perception.ClassifyHazard(candidate.Instance)
				if hazardType ~= nil then
					seen[candidate.Instance] = true
					table.insert(candidates, { Instance = candidate.Instance, Type = hazardType, Source = candidate.Source or "Explicit" })
				end
			else
				add(candidate, "Explicit")
			end
		end
	end

	if opts.SkipDiscovery ~= true then
		local allTags = {}
		for _, hazardType in ipairs(AI_Perception.HazardOrder) do
			for _, tag in ipairs(AI_Perception.HazardDefs[hazardType].Tags) do
				table.insert(allTags, tag)
			end
		end
		for _, tag in ipairs(allTags) do
			for _, instance in ipairs(getTagged(tag)) do
				add(instance, "Tag")
			end
		end

		if opts.TaggedOnly ~= true and workspace ~= nil and type(workspace.GetDescendants) == "function" then
			local scanned = 0
			local maxScan = math.max(1, math.floor(numberOr(opts.MaxCandidates, 4000)))
			for _, descendant in ipairs(getDescendants(workspace)) do
				scanned += 1
				if scanned > maxScan then
					break
				end
				if not seen[descendant] then
					local key = normalizeKey(readMember(descendant, "Name"))
					if key ~= nil and quickNameHazardType(readMember(descendant, "Name")) ~= nil then
						add(descendant, "Name")
					elseif getAttribute(descendant, "HazardType") ~= nil then
						add(descendant, "Attribute")
					end
				end
			end
		end
	end
	return candidates
end

local function readHazardNumber(instance, names, fallback)
	local value = attrNumber({ instance }, names)
	if value ~= nil then
		return value
	end
	-- Parent models frequently carry the authoritative fuse/radius when the
	-- visual children are unnamed parts.
	local parent = getParent(instance)
	if parent ~= nil then
		value = attrNumber({ parent }, names)
		if value ~= nil then
			return value
		end
	end
	return fallback
end

local function readHazardVector(instance, names)
	for _, name in ipairs(names) do
		local value = getAttribute(instance, name)
		if value ~= nil and (typeof(value) == "Vector3" or (type(value) == "table" and value.X ~= nil)) then
			return value
		end
	end
	return nil
end

local function fireEscapeDirection(origin, threatPosition, velocity)
	local offset = flatten(origin - threatPosition)
	local mag = offset.Magnitude
	if mag > 0.5 then
		return offset.Unit
	end
	local flatVelocity = flatten(velocity)
	if flatVelocity.Magnitude > 0.5 then
		return AI_MathAndPhysics.HorizontalRight(flatVelocity.Unit)
	end
	return AI_MathAndPhysics.HorizontalRight(FORWARD)
end

-- Evaluates one hazard instance relative to the NPC origin.
function AI_Perception.EvaluateHazard(instance, hazardType, origin, options, now)
	local opts = options or {}
	local tuning = AI_Perception.ResolveTuning(opts.Tuning)
	local definition = hazardType and AI_Perception.HazardDefs[hazardType] or nil
	if instance == nil or definition == nil then
		return nil
	end
	local position = AI_Perception.GetInstancePosition(instance)
	if position == nil then
		return nil
	end
	local timestamp = numberOr(now, numberOr(opts.Now, os.clock()))
	local scanRadius = numberOr(opts.ScanRadius, nil)
	if scanRadius == nil then
		local configured = definition.ScanRadiusKey and tuning[definition.ScanRadiusKey] or nil
		scanRadius = configured or tuning.HazardScanRadius or AI_Config.Tuning.HazardScanRadius
		if definition.Type == "SmokeGrenade" then
			scanRadius = tuning.SmokeScanRadius or scanRadius
		end
	end
	local delta = position - origin
	local distance = delta.Magnitude
	local horizontal = horizontalDistance(origin, position)
	if distance > scanRadius then
		return nil
	end

	local blastRadius = readHazardNumber(instance, { "BlastRadius", "ExplosionRadius", "FireRadius", "EffectRadius", "VortexRadius", "Radius" }, definition.BlastRadius or 0)
	if definition.Smoke == true then
		blastRadius = readHazardNumber(instance, { "SmokeRadius", "EffectRadius", "Radius" }, definition.EffectRadius or 16)
	elseif definition.Vortex == true then
		blastRadius = readHazardNumber(instance, { "VortexRadius", "PullRadius", "EffectRadius", "Radius" }, definition.BlastRadius or 25)
	elseif definition.Fire == true then
		blastRadius = readHazardNumber(instance, { "FireRadius", "BlastRadius", "Radius" }, definition.BlastRadius or 16)
	end
	local dangerMargin = numberOr(definition.DangerMargin, 2)
	local dangerRadius = blastRadius > 0 and (blastRadius + dangerMargin) or 0
	local threatWeight = numberOr(definition.Threat, 50)
	local fuseTime = readHazardNumber(instance, { "TimeToDetonate", "FuseTime", "DetonationDelay", "Fuse" }, definition.FuseTime or 0)
	local remainingDuration = readHazardNumber(instance, { "RemainingDuration", "BurnDuration", "Duration", "Lifetime" }, definition.DefaultDuration or 0)
	local activeAttr = getAttribute(instance, "Active")
	local active = activeAttr ~= false
	local velocity = readHazardVector(instance, { "Velocity", "LinearVelocity", "ProjectileVelocity" })
		or readVector(instance, "AssemblyLinearVelocity")
		or readVector(instance, "Velocity")
		or ZERO
	local speed = velocity.Magnitude
	local isProjectile = definition.Projectile == true or speed > 12
	local isZone = definition.ActiveZone == true and speed <= 12
	local worldGravity = math.max(numberOr(workspace and workspace.Gravity, AI_MathAndPhysics.GetWorldGravity()), 0)
	-- Bullets/rockets fly straight unless their definition says otherwise; only
	-- thrown bodies (Grenade/Satchel) and projectiles with explicit GravityScale
	-- feel gravity here.
	local gravityScale = numberOr(definition.GravityScale, definition.Projectile == true and 0 or 1)
	local gravityMagnitude = worldGravity * gravityScale

	local detonationPosition = position
	local timeToDetonation = math.max(fuseTime, 0)
	local closestDistance = distance
	local isCorridor = false
	local corridorPoint = nil
	local corridorDistance = nil
	local corridorDirection = nil
	local corridorRadius = nil
	local withinSafeDistance = nil
	local tripmineSafeDistance = numberOr(tuning.TripmineSafeDistance, AI_Config.Tuning.TripmineSafeDistance)

	if definition.Corridor == true then
		local cframe = readVector(instance, "CFrame")
		corridorDirection = readHazardVector(instance, { "CorridorDirection", "Direction" })
		if corridorDirection == nil and cframe ~= nil then
			corridorDirection = flatten(cframe.LookVector)
		end
		if corridorDirection == nil or flatten(corridorDirection).Magnitude < 0.01 then
			corridorDirection = flatten(origin - position)
		end
		corridorDirection = safeUnit(flatten(corridorDirection), FORWARD)
		local corridorLength = numberOr(tuning.TripmineCorridorLength, AI_Config.Tuning.TripmineCorridorLength)
		corridorRadius = numberOr(opts.TripmineCorridorRadius, 3.0)
		local along = clamp(flatten(origin - position):Dot(corridorDirection), 0, corridorLength)
		corridorPoint = Vector3.new(position.X, origin.Y, position.Z) + corridorDirection * along
		corridorDistance = (flatten(origin) - flatten(corridorPoint)).Magnitude
		isCorridor = corridorDistance <= corridorRadius
		withinSafeDistance = distance <= tripmineSafeDistance
		detonationPosition = isCorridor and Vector3.new(origin.X, position.Y, origin.Z) or position
		closestDistance = isCorridor and corridorDistance or distance
		timeToDetonation = isCorridor and clamp(along / math.max(horizontal, 30), 0, math.max(fuseTime, 0.05)) or math.max(fuseTime, 0)
	elseif definition.Projectile == true or (definition.Kind == "Grenade" or definition.Kind == "Satchel") then
		if isProjectile then
			local maxLifetime = math.max(numberOr(definition.MaxLifetime, 5), 0.1)
			local horizon = math.min(maxLifetime, math.max(distance / math.max(speed, 1) + 0.75, 0.25))
			local closestTime, closest = AI_MathAndPhysics.TimeToClosestApproachMoving(
				position, velocity, -gravityMagnitude, origin, ZERO, horizon
			)
			local predictedAtClosest = AI_MathAndPhysics.ProjectilePositionAtTime(position, velocity, closestTime, gravityMagnitude)
			closestDistance = closest
			if definition.Projectile == true then
				timeToDetonation = closestTime
				detonationPosition = predictedAtClosest
			else
				-- Thrown grenade: compare closest approach with fuse detonation.
				timeToDetonation = math.max(fuseTime, 0)
				local fuseAt = math.min(timeToDetonation, maxLifetime)
				detonationPosition = AI_MathAndPhysics.ProjectilePositionAtTime(position, velocity, fuseAt, gravityMagnitude)
				closestDistance = (detonationPosition - origin).Magnitude
				if closestTime < fuseAt and closest < blastRadius then
					detonationPosition = predictedAtClosest
					timeToDetonation = closestTime + 0.05
				end
			end
		else
			closestDistance = distance
		end
	elseif isZone then
		closestDistance = distance
		timeToDetonation = 0
	elseif speed > 1 and definition.Wall ~= true then
		local horizon = math.min(math.max(distance / math.max(speed, 1) + 0.5, 0.25), 4)
		local closestTime, closest = AI_MathAndPhysics.TimeToClosestApproach(position, velocity, origin, horizon)
		closestDistance = closest
		detonationPosition = position + velocity * closestTime
		timeToDetonation = math.max(fuseTime, closestTime)
	end

	-- A projectile that has already passed the NPC is not a threat.
	local approaching = true
	if isProjectile and speed > 1 then
		local toNpc = origin - position
		approaching = toNpc:Dot(velocity) > -0.5 * speed * speed * 0.05 or distance <= blastRadius + dangerMargin
	end

	local distanceToDetonation = (origin - detonationPosition).Magnitude
	local withinBlast = blastRadius > 0 and distanceToDetonation <= blastRadius
	local withinDanger = dangerRadius > 0 and distanceToDetonation <= dangerRadius
	local inDanger = false
	if definition.Wall ~= true then
		if isCorridor then
			inDanger = true
		elseif isProjectile then
			inDanger = approaching and (withinDanger or (closestDistance <= dangerRadius and timeToDetonation <= 2.5))
		elseif definition.Smoke == true or definition.Vortex == true or definition.Fire == true or isZone then
			inDanger = withinDanger or distance <= blastRadius
		else
			inDanger = withinDanger or (blastRadius > 0 and distance <= blastRadius)
		end
		if definition.Flash == true then
			inDanger = approaching and (withinBlast or timeToDetonation <= 2.5 and distanceToDetonation <= blastRadius)
		end
	end
	if not active then
		-- Inactive hazards (expired smoke, finished fire zone, disarmed charge)
		-- stay in the record as scenery but carry no danger or escape weight.
		inDanger = false
	end

	local threatVector = detonationPosition - origin
	if threatVector.Magnitude < 0.25 then
		threatVector = position - origin
	end
	local escapeDirection = fireEscapeDirection(origin, detonationPosition, velocity)
	if definition.Corridor == true then
		local perpendicular = Vector3.new(-corridorDirection.Z, 0, corridorDirection.X)
		local side = flatten(origin - (corridorPoint or position))
		if side.Magnitude > 0.5 then
			escapeDirection = safeUnit(side, perpendicular)
		else
			escapeDirection = perpendicular
		end
	end

	local edgeDistance = math.max(distanceToDetonation - blastRadius, 0)
	local urgency = (1 / (1 + edgeDistance * 0.15)) * (1 / (1 + math.max(timeToDetonation, 0) * 0.6))
	if isCorridor and not withinSafeDistance then
		urgency = urgency * 0.5
	end
	if definition.Projectile == true and not approaching then
		urgency = urgency * 0.15
	end
	if definition.Wall == true then
		urgency = 0
	end
	local escapeWeight = threatWeight * urgency
	if not active then
		escapeWeight = 0
		urgency = 0
	end

	local isHazard = definition.Wall ~= true
	local isBlastThreat = active and definition.UsesBlast == true and approaching
	local blocksCover = active and definition.CoverBlast == true and approaching
	local blocksVision = active and definition.BlocksVision == true
	if definition.Smoke == true then
		blocksVision = active == true
	end

	local record = {
		Type = definition.Type,
		Kind = definition.Kind,
		Instance = instance,
		Position = position,
		DetonationPosition = detonationPosition,
		Velocity = velocity,
		Speed = speed,
		Distance = distance,
		HorizontalDistance = horizontal,
		DistanceToDetonation = distanceToDetonation,
		FuseTime = fuseTime,
		TimeToDetonation = math.max(timeToDetonation, 0),
		BlastRadius = blastRadius,
		DangerRadius = dangerRadius,
		Threat = threatWeight,
		ThreatVector = threatVector,
		EscapeDirection = escapeDirection,
		EscapeWeight = escapeWeight,
		WithinBlastRadius = withinBlast,
		InDanger = inDanger,
		IsHazard = isHazard,
		IsBlastThreat = isBlastThreat,
		BlocksCover = blocksCover,
		BlocksVision = blocksVision,
		IsProjectile = isProjectile,
		IsZone = isZone,
		IsActive = active ~= false,
		IsFragile = false,
		RemainingDuration = remainingDuration,
		ClosestDistance = closestDistance,
		InCorridor = isCorridor,
		CorridorPoint = corridorPoint,
		CorridorDistance = corridorDistance,
		CorridorRadius = corridorRadius,
		CorridorDirection = corridorDirection,
		TripmineSafeDistance = tripmineSafeDistance,
		WithinSafeDistance = withinSafeDistance,
		ScanRadius = scanRadius,
		Source = opts.Source,
		Timestamp = timestamp,
		IsSmoke = definition.Smoke == true,
		IsFire = definition.Fire == true,
		IsWall = definition.Wall == true,
		IsFlash = definition.Flash == true,
		IsVortex = definition.Vortex == true,
	}
	return record
end

AI_Perception.PointThreatenedByHazard = function(point, threat, padding)
	if type(threat) ~= "table" or threat.BlocksCover ~= true then
		return false
	end
	local pad = numberOr(padding, 0)
	if threat.InCorridor == true and threat.CorridorPoint ~= nil then
		local lateral = flatten(point - threat.CorridorPoint).Magnitude
		if lateral <= numberOr(threat.CorridorRadius, 3.0) + pad then
			return true
		end
	end
	local center = threat.DetonationPosition or threat.Position
	if center == nil then
		return false
	end
	local radius = numberOr(threat.BlastRadius, 0)
	if radius <= 0 then
		return false
	end
	return (point - center).Magnitude <= radius + pad
end

-- Sums inverse-distance-weighted escape vectors. Returns direction, hasThreats,
-- totalWeight.
function AI_Perception.ComputeSafeEscapeDirection(origin, threats, options)
	local opts = options or {}
	local sum = ZERO
	local totalWeight = 0
	local strongest = nil
	local strongestWeight = 0
	local hasThreat = false
	if type(threats) ~= "table" then
		return ZERO, false, 0
	end
	for _, threat in ipairs(threats) do
		if type(threat) == "table" and threat.IsWall ~= true and threat.IsActive ~= false and (threat.Threat or 0) > 0 then
			local direction = threat.EscapeDirection
			if direction ~= nil then
				local weight = numberOr(threat.EscapeWeight, nil)
				if weight == nil then
					local center = threat.DetonationPosition or threat.Position or origin
					local distance = (origin - center).Magnitude
					weight = (numberOr(threat.Threat, 50) / 100) / (1 + distance * 0.1)
				end
				if weight > 0.001 then
					hasThreat = true
					local flatDirection = flatten(direction)
					if flatDirection.Magnitude > EPSILON then
						local unit = flatDirection.Unit
						sum += unit * weight
						totalWeight += weight
						if weight > strongestWeight then
							strongestWeight = weight
							strongest = unit
						end
					end
				end
			end
		end
	end
	if not hasThreat then
		return ZERO, false, 0
	end
	local flatSum = flatten(sum)
	if flatSum.Magnitude < math.max(totalWeight, 0.001) * 0.12 and strongest ~= nil then
		-- Opposite threats cancel: take the strongest single escape lane.
		return strongest, true, totalWeight
	end
	local fallback = strongest or AI_MathAndPhysics.HorizontalRight(safeUnit(opts.FallbackDirection or FORWARD))
	return safeUnit(flatSum, fallback), true, totalWeight
end

-- Scans tagged + named hazards within the configured radius and produces a
-- threat picture with SafeEscapeDirection.
function AI_Perception.ScanHazards(origin, options)
	local opts = options or {}
	local tuning = AI_Perception.ResolveTuning(opts.Tuning)
	local timestamp = numberOr(opts.Now, os.clock())
	local radius = numberOr(opts.Radius, tuning.HazardScanRadius or AI_Config.Tuning.HazardScanRadius)
	local result = {
		Valid = origin ~= nil,
		Timestamp = timestamp,
		Origin = origin,
		Radius = radius,
		Threats = {},
		All = {},
		Count = 0,
		ThreatCount = 0,
		BlastHazards = {},
		FireZones = {},
		SmokeZones = {},
		Walls = {},
		ByType = {},
		CandidateCount = 0,
		ScannedCount = 0,
		NearestThreat = nil,
		NearestDistance = nil,
		HighestThreat = nil,
		EarliestThreat = nil,
		EarliestDetonation = nil,
		DangerousCount = 0,
		InDanger = false,
		HasEscape = false,
		SafeEscapeDirection = ZERO,
		EscapeStrength = 0,
	}
	if origin == nil then
		result.Reason = "no_origin"
		return result
	end
	if opts.Candidates == nil and opts.Discover ~= false then
		opts = setmetatable({
			Candidates = AI_Perception.CollectHazardCandidates(opts),
		}, { __index = opts })
	end
	local candidates = opts.Candidates or {}
	result.CandidateCount = #candidates
	local onlyTypes = opts.OnlyTypes
	local skipTypes = opts.SkipTypes
	for _, candidate in ipairs(candidates) do
		local instance = candidate.Instance or candidate
		local hazardType = candidate.Type or AI_Perception.ClassifyHazard(instance)
		if hazardType ~= nil and (onlyTypes == nil or onlyTypes[hazardType] == true) and (skipTypes == nil or skipTypes[hazardType] ~= true) then
			if not isDescendantOf(instance, opts.NpcModel) then
				local evaluationOptions = {
					Tuning = tuning,
					Now = timestamp,
					ScanRadius = opts.Radius,
					TripmineCorridorRadius = opts.TripmineCorridorRadius,
				}
				local threat = AI_Perception.EvaluateHazard(instance, hazardType, origin, evaluationOptions, timestamp)
				if threat ~= nil and threat.IsActive ~= false then
					threat.Source = threat.Source or (type(candidate) == "table" and candidate.Source or nil)
					result.ScannedCount += 1
					table.insert(result.All, threat)
				end
			end
		end
	end

	for _, threat in ipairs(result.All) do
		result.ByType[threat.Type] = (result.ByType[threat.Type] or 0) + 1
		if threat.IsWall == true then
			table.insert(result.Walls, threat)
		else
			table.insert(result.Threats, threat)
			if threat.Threat > 0 then
				result.ThreatCount += 1
			end
			if threat.IsBlastThreat == true then
				table.insert(result.BlastHazards, threat)
			end
			if threat.IsFire == true then
				table.insert(result.FireZones, threat)
			end
			if threat.IsSmoke == true then
				table.insert(result.SmokeZones, threat)
			end
			if threat.InDanger == true then
				result.DangerousCount += 1
				result.InDanger = true
			end
			if result.NearestThreat == nil or threat.Distance < result.NearestThreat.Distance then
				if threat.Threat > 0 then
					result.NearestThreat = threat
					result.NearestDistance = threat.Distance
				end
			end
			if threat.Threat > 0 and (result.HighestThreat == nil or threat.Threat > result.HighestThreat.Threat) then
				result.HighestThreat = threat
			end
			if threat.Threat > 0 and threat.InDanger then
				if result.EarliestThreat == nil or threat.TimeToDetonation < result.EarliestDetonation then
					result.EarliestThreat = threat
					result.EarliestDetonation = threat.TimeToDetonation
				end
			end
		end
	end
	table.sort(result.Threats, function(a, b)
		if a.Threat == b.Threat then
			if a.TimeToDetonation == b.TimeToDetonation then
				return a.Distance < b.Distance
			end
			return a.TimeToDetonation < b.TimeToDetonation
		end
		return a.Threat > b.Threat
	end)
	result.Count = #result.All
	if result.NearestThreat ~= nil then
		result.NearestDistance = result.NearestThreat.Distance
	end
	if result.EarliestThreat == nil then
		result.EarliestDetonation = nil
	else
		result.EarliestDetonation = result.EarliestThreat.TimeToDetonation
	end

	local escapeDirection, hasThreats, escapeWeight = AI_Perception.ComputeSafeEscapeDirection(origin, result.Threats, {
		FallbackDirection = opts.FallbackDirection,
	})
	result.SafeEscapeDirection = escapeDirection
	result.HasEscape = hasThreats
	result.EscapeStrength = escapeWeight
	return result
end


-- Cover / high-ground evaluator ----------------------------------------------------

local COVER_NODE_TAGS = {
	{ Tag = "CoverNode", NodeType = "CoverNode" },
	{ Tag = "HighGroundNode", NodeType = "HighGroundNode" },
	{ Tag = "AI_CoverNode", NodeType = "CoverNode" },
	{ Tag = "AI_HighGroundNode", NodeType = "HighGroundNode" },
}

function AI_Perception.CollectCoverNodes(origin, maxRadius, options)
	local opts = options or {}
	local nodes = {}
	local seen = {}
	local radius = numberOr(maxRadius, numberOr(opts.NodeSearchRadius, 60))

	local function add(instance, nodeType, fallbackPosition)
		if instance == nil or seen[instance] then
			return
		end
		seen[instance] = true
		local position = AI_Perception.GetInstancePosition(instance) or fallbackPosition
		if position == nil then
			return
		end
		local distance = (position - origin).Magnitude
		if distance > radius then
			return
		end
		table.insert(nodes, {
			Instance = instance,
			Position = position,
			NodeType = nodeType,
			Distance = distance,
		})
	end

	if type(opts.Nodes) == "table" then
		for _, node in ipairs(opts.Nodes) do
			if type(node) == "table" and node.Instance == nil and node.Position ~= nil then
				local position = node.Position
				local distance = (position - origin).Magnitude
				if distance <= radius then
					table.insert(nodes, {
						Instance = node,
						Position = position,
						NodeType = node.NodeType or node.Type or "CoverNode",
						Distance = distance,
						FromExplicit = true,
					})
				end
			elseif type(node) == "table" and node.Instance ~= nil then
				add(node.Instance, node.Type or node.NodeType or "CoverNode", node.Position)
			else
				add(node, "CoverNode", nil)
			end
		end
	end

	if opts.SkipDiscovery ~= true then
		for _, entry in ipairs(COVER_NODE_TAGS) do
			for _, instance in ipairs(getTagged(entry.Tag)) do
				add(instance, entry.NodeType, nil)
			end
		end
		if opts.ScanNames ~= false and workspace ~= nil and type(workspace.GetDescendants) == "function" then
			local scanned = 0
			local maxScan = math.max(1, math.floor(numberOr(opts.MaxNodeScan, 3000)))
			for _, descendant in ipairs(getDescendants(workspace)) do
				scanned += 1
				if scanned > maxScan then
					break
				end
				if not seen[descendant] then
					local key = normalizeKey(readMember(descendant, "Name"))
					if key ~= nil then
						if string.find(key, "highgroundnode", 1, true) ~= nil then
							add(descendant, "HighGroundNode", nil)
						elseif string.find(key, "covernode", 1, true) ~= nil then
							add(descendant, "CoverNode", nil)
						end
					end
				end
			end
		end
	end
	return nodes
end

local function normalizeTargetInfo(targetInfo, options)
	local info = {
		Character = nil,
		HeadPosition = nil,
		RootPosition = nil,
		Velocity = ZERO,
		Weapon = nil,
		Analysis = nil,
		IsSniperThreat = false,
	}
	if targetInfo == nil then
		info.HeadPosition = options.TargetHeadPosition or options.TargetPosition
		info.RootPosition = info.HeadPosition
		return info
	end
	if typeof(targetInfo) == "Vector3" or (type(targetInfo) == "table" and targetInfo.X ~= nil and targetInfo.FindFirstChild == nil) then
		info.HeadPosition = targetInfo
		info.RootPosition = targetInfo - Vector3.new(0, 1.5, 0)
		return info
	end
	local function isCharacterLike(value)
		if type(value) ~= "table" and typeof(value) ~= "Instance" then
			return false
		end
		return type(value.FindFirstChild) == "function" or value.ClassName == "Model" or value.Head ~= nil or value.HumanoidRootPart ~= nil
	end
	if isCharacterLike(targetInfo) then
		info.Character = targetInfo
		info.RootPosition = AI_Perception.GetRootPosition(targetInfo) or options.TargetPosition
		info.HeadPosition = AI_Perception.GetBonePosition(targetInfo, "Head", LOS_FALLBACK_OFFSETS)
		info.Velocity = AI_Perception.GetTargetVelocity(targetInfo)
		local analysis = options.TargetAnalysis
		if analysis ~= nil then
			info.Analysis = analysis
			info.Weapon = analysis.Weapon
		end
		return info
	end
	info.Character = targetInfo.Character
	info.Analysis = targetInfo.Analysis or targetInfo.AnalysisState
	info.Weapon = targetInfo.Weapon or (info.Analysis and info.Analysis.Weapon) or nil
	info.Velocity = targetInfo.Velocity or (info.Character and AI_Perception.GetTargetVelocity(info.Character)) or ZERO
	info.RootPosition = targetInfo.RootPosition
		or targetInfo.Root
		or targetInfo.Position
		or (info.Character and AI_Perception.GetRootPosition(info.Character))
	info.HeadPosition = targetInfo.HeadPosition
		or targetInfo.Head
		or (info.Character and AI_Perception.GetBonePosition(info.Character, "Head", LOS_FALLBACK_OFFSETS))
		or (info.RootPosition and (info.RootPosition + Vector3.new(0, 1.5, 0)))
		or options.TargetHeadPosition
	if info.HeadPosition == nil then
		info.HeadPosition = options.TargetPosition or info.RootPosition
	end
	return info
end

AI_Perception.NormalizeTargetInfo = normalizeTargetInfo

local function collectHazardList(hazards)
	if type(hazards) ~= "table" then
		return {}
	end
	if hazards.Threats ~= nil or hazards.All ~= nil then
		return hazards.Threats or hazards.All or {}
	end
	return hazards
end

function AI_Perception.FindBlastIntersection(candidatePosition, hazards, padding)
	local list = collectHazardList(hazards)
	local pad = numberOr(padding, 0)
	local offending = {}
	for _, hazard in ipairs(list) do
		if type(hazard) == "table" and hazard.IsActive ~= false and hazard.BlocksCover == true then
			if AI_Perception.PointThreatenedByHazard(candidatePosition, hazard, pad) then
				table.insert(offending, hazard)
			end
		elseif type(hazard) == "table" and hazard.IsActive ~= false and hazard.BlocksCover == nil and hazard.IsWall ~= true and (hazard.Threat or 0) > 0 then
			-- Raw hazard records without precomputed flags still score.
			local center = hazard.DetonationPosition or hazard.Position
			if center ~= nil and (hazard.BlastRadius or 0) > 0 and (candidatePosition - center).Magnitude <= hazard.BlastRadius + pad then
				table.insert(offending, hazard)
			end
		end
	end
	return #offending > 0, offending
end

local function buildSniperLanes(target, options)
	local lanes = {}
	if type(options.SniperPositions) == "table" then
		for _, entry in ipairs(options.SniperPositions) do
			if typeof(entry) == "Vector3" or (type(entry) == "table" and entry.X ~= nil and entry.LookVector == nil and entry.Forward == nil) then
				table.insert(lanes, { Type = "Origin", Origin = entry, MaxRange = numberOr(options.SniperRange, 220) })
			elseif type(entry) == "table" then
				table.insert(lanes, {
					Type = "Origin",
					Origin = entry.Origin or entry.Position,
					MaxRange = numberOr(entry.MaxRange, numberOr(options.SniperRange, 220)),
					HalfWidth = entry.HalfWidth,
				})
			end
		end
	end
	local weapon = target.Weapon
	local analysis = target.Analysis
	local sniperWeapon = weapon == "Sniper" or weapon == "Crossbow" or weapon == "Bow" or (analysis ~= nil and (analysis.AimKind == "Sniper" or analysis.AimKind == "Bow" or analysis.IsAiming == true))
	local mapProfile = nil
	if options.MapProfile ~= nil then
		mapProfile = type(options.MapProfile) == "string" and AI_Config.GetMapProfile(options.MapProfile) or options.MapProfile
	end
	local sightlineLength = numberOr(options.SightlineLength, mapProfile and mapProfile.SightlineLength or 120)
	if sniperWeapon and target.HeadPosition ~= nil then
		table.insert(lanes, { Type = "Origin", Origin = target.HeadPosition, MaxRange = math.max(sightlineLength * 1.5, 180), FromTarget = true })
	end
	if options.IncludeSightlineParts ~= false then
		local parts = {}
		for _, instance in ipairs(getTagged("SniperSightline")) do
			table.insert(parts, instance)
		end
		for _, instance in ipairs(getTagged("SniperLane")) do
			table.insert(parts, instance)
		end
		for _, instance in ipairs(getTagged("FreezeBeam")) do
			table.insert(parts, instance)
		end
		if workspace ~= nil and type(workspace.GetDescendants) == "function" then
			local scanned = 0
			for _, descendant in ipairs(getDescendants(workspace)) do
				scanned += 1
				if scanned > 3000 then
					break
				end
				local key = normalizeKey(readMember(descendant, "Name"))
				if key ~= nil and (string.find(key, "sniperlane", 1, true) or string.find(key, "sightline", 1, true) or string.find(key, "sniperline", 1, true)) then
					table.insert(parts, descendant)
				end
			end
		end
		local seenParts = {}
		for _, part in ipairs(parts) do
			if not seenParts[part] then
				seenParts[part] = true
				local cframe = readVector(part, "CFrame")
				local origin = AI_Perception.GetInstancePosition(part)
				if origin ~= nil and cframe ~= nil then
					local direction = safeUnit(flatten(cframe.LookVector), FORWARD)
					local length = numberOr(options.SightlineLength, sightlineLength)
					local size = readVector(part, "Size")
					if size ~= nil and math.max(size.X, size.Z) > length then
						length = math.max(size.X, size.Z)
					end
					table.insert(lanes, {
						Type = "Segment",
						Origin = origin,
						Direction = direction,
						Length = length,
						HalfWidth = numberOr(options.SniperLaneHalfWidth, 6),
					})
				end
			end
		end
	end
	return lanes
end

local function distanceToSegment(point, origin, direction, length)
	local delta = point - origin
	local rawAlong = delta:Dot(direction)
	local along = clamp(rawAlong, 0, length)
	local closest = origin + direction * along
	return (point - closest).Magnitude, closest, rawAlong
end

local function pointInOpenSniperLane(candidateChest, lanes, params)
	for _, lane in ipairs(lanes) do
		if lane.Type == "Origin" and lane.Origin ~= nil then
			local distance = (candidateChest - lane.Origin).Magnitude
			if distance <= (lane.MaxRange or 220) and distance > 1 then
				local hit = castRay(lane.Origin, candidateChest - lane.Origin, params)
				if hit == nil then
					return true, lane
				end
			end
		elseif lane.Type == "Segment" and lane.Origin ~= nil and lane.Direction ~= nil then
			local lateral, closest, along = distanceToSegment(candidateChest, lane.Origin, lane.Direction, lane.Length or 120)
			if lateral <= (lane.HalfWidth or 6) and along >= 0 and along <= (lane.Length or 120) then
				local hit = castRay(lane.Origin, closest - lane.Origin, params)
				if hit == nil then
					return true, lane
				end
			end
		end
	end
	return false, nil
end

local function addUniqueCandidate(candidates, position, meta, dedupeDistance)
	for _, existing in ipairs(candidates) do
		if horizontalDistance(existing.Position, position) <= dedupeDistance and math.abs(existing.Position.Y - position.Y) <= 3 then
			if meta.NodeType ~= nil and existing.NodeType == nil then
				existing.NodeType = meta.NodeType
				existing.FromTag = true
				existing.Instance = meta.Instance
			end
			return false
		end
	end
	table.insert(candidates, {
		Position = position,
		NodeType = meta.NodeType,
		FromTag = meta.FromTag == true,
		Instance = meta.Instance,
		FromRing = meta.FromRing == true,
		RingRadius = meta.RingRadius,
		RingAngle = meta.RingAngle,
		Index = #candidates + 1,
	})
	return true
end

-- Evaluates a radial ring (16 points at 12 and 24 studs by default) plus every
-- nearby CoverNode / HighGroundNode. Scoring is additive:
--   +50  hard cover  : raycast TargetHead -> CandidatePoint + (0, 3.5, 0) blocked
--   +30  high ground : CandidatePoint.Y > TargetHead.Y + 4 (or HighGroundNode)
--   -100 blast hazard: candidate intersects an active Molotov/grenade/area hazard
--   -40  sniper lane : candidate crosses an open sniper sightline
function AI_Perception.EvaluateCover(npcModel, targetInfo, hazards, options)
	local opts = options or {}
	local tuning = AI_Perception.ResolveTuning(opts.Tuning)
	local timestamp = numberOr(opts.Now, os.clock())
	local origin = opts.Origin or AI_Perception.GetRootPosition(npcModel)
	local result = {
		Valid = false,
		Timestamp = timestamp,
		Origin = origin,
		Candidates = {},
		Best = nil,
		BestScore = nil,
		NodeCount = 0,
		CandidateCount = 0,
		Target = nil,
		Lanes = {},
	}
	if origin == nil then
		result.Reason = "no_origin"
		return result
	end
	local target = normalizeTargetInfo(targetInfo, opts)
	if target.HeadPosition == nil then
		target.HeadPosition = opts.TargetHeadPosition or opts.TargetPosition
		target.RootPosition = target.RootPosition or target.HeadPosition
	end
	if target.HeadPosition == nil then
		result.Reason = "no_target_head"
		return result
	end
	result.Target = target
	result.TargetHead = target.HeadPosition
	result.TargetRoot = target.RootPosition
	result.Valid = true

	local params = opts.RaycastParams
	if params == nil then
		local extraExcludes = {}
		if target.Character ~= nil then
			table.insert(extraExcludes, target.Character)
		end
		if type(opts.Exclude) == "table" then
			for _, item in ipairs(opts.Exclude) do
				table.insert(extraExcludes, item)
			end
		elseif opts.Exclude ~= nil then
			table.insert(extraExcludes, opts.Exclude)
		end
		-- Smoke and fire effects are never physical cover.
		for _, hazard in ipairs(collectHazardList(hazards)) do
			if type(hazard) == "table" and hazard.Instance ~= nil and (hazard.IsSmoke == true or hazard.IsFire == true or hazard.IsVortex == true) then
				table.insert(extraExcludes, hazard.Instance)
			end
		end
		params = AI_Perception.BuildRaycastParams(npcModel, extraExcludes, opts)
	end

	local ringRadii = opts.RingRadii or tuning.CoverRingRadii or AI_Config.Tuning.CoverRingRadii
	local ringSamples = math.max(1, math.floor(numberOr(opts.RingSamples, numberOr(tuning.CoverRingSamples, AI_Config.Tuning.CoverRingSamples))))
	local ringPhase = numberOr(opts.RingPhase, 0)
	local dedupeDistance = numberOr(opts.DedupeDistance, 1.5)
	local coverHeadOffset = opts.CoverHeadOffset or tuning.CoverHeadOffset or AI_Config.Tuning.CoverHeadOffset
	local highGroundDelta = numberOr(opts.HighGroundDelta, numberOr(tuning.CoverHighGroundDelta, AI_Config.Tuning.CoverHighGroundDelta))
	local scoreHard = numberOr(opts.HardCoverScore, numberOr(tuning.CoverScoreHardCover, 50))
	local scoreHigh = numberOr(opts.HighGroundScore, numberOr(tuning.CoverScoreHighGround, 30))
	local scoreBlast = numberOr(opts.HazardPenalty, numberOr(tuning.CoverScoreHazardPenalty, -100))
	local scoreSniper = numberOr(opts.OpenSniperPenalty, numberOr(tuning.CoverScoreOpenSniperPenalty, -40))

	local candidates = {}
	local nodes = AI_Perception.CollectCoverNodes(origin, opts.NodeSearchRadius or 60, opts)
	result.NodeCount = #nodes
	for _, node in ipairs(nodes) do
		addUniqueCandidate(candidates, node.Position, {
			NodeType = node.NodeType,
			FromTag = true,
			Instance = node.Instance,
		}, dedupeDistance)
	end

	local groundSnap = opts.GroundSnap == true
	for _, radius in ipairs(ringRadii) do
		for index = 1, ringSamples do
			local angle = ringPhase + (index - 1) * (math.pi * 2 / ringSamples)
			local offset = Vector3.new(math.sin(angle) * radius, 0, math.cos(angle) * radius)
			local position = origin + offset
			if groundSnap then
				local downStart = position + Vector3.new(0, 6, 0)
				local hit = castRay(downStart, Vector3.new(0, -14, 0), params)
				if hit ~= nil and hit.Position ~= nil and hit.Normal ~= nil and hit.Normal.Y >= 0.5 then
					position = Vector3.new(position.X, hit.Position.Y + 2.0, position.Z)
				end
			end
			addUniqueCandidate(candidates, position, {
				FromRing = true,
				RingRadius = radius,
				RingAngle = angle,
			}, dedupeDistance)
		end
	end

	local lanes = buildSniperLanes(target, opts)
	result.Lanes = lanes
	local hazardsList = collectHazardList(hazards)
	local blastPadding = numberOr(opts.BlastPadding, 0)
	result.RingRadii = ringRadii
	result.RingSamples = ringSamples

	for _, candidate in ipairs(candidates) do
		local position = candidate.Position
		local coverPoint = position + coverHeadOffset
		local targetToCover = coverPoint - target.HeadPosition
		local hit = nil
		if targetToCover.Magnitude > 0.05 then
			hit = castRay(target.HeadPosition, targetToCover, params)
		end
		local hardCover = hit ~= nil
		local highGround = (position.Y > target.HeadPosition.Y + highGroundDelta) or candidate.NodeType == "HighGroundNode"
		local inBlast, blastHazards = AI_Perception.FindBlastIntersection(position, hazardsList, blastPadding)
		if not inBlast then
			-- The head-height standing point is also tested against blast volumes.
			inBlast, blastHazards = AI_Perception.FindBlastIntersection(coverPoint, hazardsList, blastPadding)
		end
		local candidateChest = position + Vector3.new(0, 1.5, 0)
		local openSniper, sniperLane = pointInOpenSniperLane(candidateChest, lanes, params)

		local hardPoints = hardCover and scoreHard or 0
		local highPoints = highGround and scoreHigh or 0
		local blastPoints = inBlast and scoreBlast or 0
		local sniperPoints = openSniper and scoreSniper or 0
		local score = hardPoints + highPoints + blastPoints + sniperPoints

		table.insert(result.Candidates, {
			Position = position,
			CoverPoint = coverPoint,
			Score = score,
			Distance = horizontalDistance(origin, position),
			Offset = position - origin,
			HardCover = hardCover,
			HardCoverScore = hardPoints,
			HardCoverHit = hit ~= nil and hit.Instance or nil,
			HardCoverNormal = hit ~= nil and hit.Normal or nil,
			HighGround = highGround,
			HighGroundScore = highPoints,
			InBlastZone = inBlast,
			HazardScore = blastPoints,
			BlastHazards = blastHazards,
			OpenSniper = openSniper,
			OpenSniperScore = sniperPoints,
			SniperLane = sniperLane,
			NodeType = candidate.NodeType,
			FromTag = candidate.FromTag,
			FromRing = candidate.FromRing,
			RingRadius = candidate.RingRadius,
			RingAngle = candidate.RingAngle,
			Index = candidate.Index,
		})
	end

	table.sort(result.Candidates, function(a, b)
		if a.Score ~= b.Score then
			return a.Score > b.Score
		end
		if math.abs(a.Distance - b.Distance) > 1e-6 then
			return a.Distance < b.Distance
		end
		return a.Index < b.Index
	end)
	result.CandidateCount = #result.Candidates
	result.Best = result.Candidates[1]
	result.BestScore = result.Best and result.Best.Score or nil
	return result
end

function AI_Perception.GetBestCover(npcModel, targetInfo, hazards, options)
	local evaluation = AI_Perception.EvaluateCover(npcModel, targetInfo, hazards, options)
	return evaluation.Best, evaluation
end


-- Nightmare / Demon-tier corner pre-aim engine ------------------------------------

local function extractBox(obstacle)
	if obstacle == nil then
		return nil, nil
	end
	local cframe = readVector(obstacle, "CFrame")
	local size = readVector(obstacle, "Size")
	if cframe == nil or size == nil then
		return nil, nil
	end
	if not isFiniteNumber(size.X) or not isFiniteNumber(size.Y) or not isFiniteNumber(size.Z) then
		return nil, nil
	end
	if size.X <= 0 and size.Z <= 0 then
		return nil, nil
	end
	return cframe, size
end

-- Candidate corner on the obstacle's oriented bounding box nearest to where
-- the target is predicted to be (LKP + LKV * PeekPredictTime).
local function findNearestBoxCorner(cframe, size, lkp, lkv, predictTime)
	local halfX = math.max(size.X * 0.5, 0.05)
	local halfZ = math.max(size.Z * 0.5, 0.05)
	local halfY = math.max(size.Y * 0.5, 0.05)
	local localLkp = worldToLocal(cframe, lkp)
	local predicted = lkp + (lkv or ZERO) * predictTime
	local localPredicted = worldToLocal(cframe, predicted)
	local cornerY = clamp(localLkp.Y, -halfY, halfY)
	local best = nil
	local bestScore = math.huge
	local signs = { -1, 1 }
	for _, sx in ipairs(signs) do
		for _, sz in ipairs(signs) do
			local localCorner = Vector3.new(sx * halfX, cornerY, sz * halfZ)
			local worldCorner = localToWorld(cframe, localCorner)
			local toPredicted = horizontalDistance(worldCorner, predicted)
			local toLkp = horizontalDistance(worldCorner, lkp)
			local worldDelta = worldCorner - lkp
			local velocityOpposition = 0
			local flatVel = flatten(lkv or ZERO)
			if flatVel.Magnitude > 0.01 then
				velocityOpposition = -safeUnit(flatten(worldDelta), FORWARD):Dot(flatVel.Unit)
			end
			local score = horizontalDistance(Vector3.new(worldCorner.X, 0, worldCorner.Z), Vector3.new(predicted.X, 0, predicted.Z))
				+ toLkp * 0.25
				+ velocityOpposition * 0.5
			if score < bestScore then
				bestScore = score
				best = {
					Local = localCorner,
					World = worldCorner,
					DistanceToPredicted = toPredicted,
					DistanceToLKP = toLkp,
					SideX = sx,
					SideZ = sz,
				}
			end
		end
	end
	return best
end

-- PredictPeekEdge:
-- 1. Cast from the NPC eye/muzzle to the stored LKP. No hit = clear, invalid.
-- 2. Pick the wall bounding-box corner nearest the target's predicted position.
-- 3. Sweep a horizontal fan of PeekFanRays (7) short rays around that corner
--    from the LKP side; the blocked/clear transition brackets the silhouette.
-- 4. PeekCornerPoint = refined EdgePos + Vector3.new(0, PeekCornerHeightOffset, 0).
function AI_Perception.PredictPeekEdge(npcOrigin, lkp, lkv, options)
	local opts = options or {}
	local tuning = AI_Perception.ResolveTuning(opts.Tuning)
	local params = opts.RaycastParams
	if params == nil then
		params = AI_Perception.BuildRaycastParams(opts.NpcModel, opts.Exclude, opts)
	end
	local result = {
		Valid = false,
		Obstructed = false,
		Reason = nil,
		LKP = lkp,
		LKV = lkv or ZERO,
		Fan = {},
		FanRays = 0,
		FanBracketed = false,
		BoundaryAngle = nil,
		OpenDirection = nil,
		OpenSideSign = 0,
		EdgePos = lkp,
		CandidateEdge = nil,
		PeekCornerPoint = lkp,
		Obstacle = nil,
		BlockedNormal = nil,
		BlockedPosition = nil,
		BlockedDistance = nil,
		PredictTime = numberOr(tuning.PeekPredictTime, 0.12),
		PredictPeekPoint = lkp,
		Tuning = tuning,
	}
	if npcOrigin == nil or lkp == nil then
		result.Reason = "missing_origin_or_lkp"
		return result
	end
	local approach = lkp - npcOrigin
	local centerDistance = approach.Magnitude
	if centerDistance <= EPSILON then
		result.Reason = "zero_distance"
		return result
	end
	local blockedHit = castRay(npcOrigin, approach, params)
	if blockedHit == nil then
		result.Reason = "line_of_sight_clear"
		result.TargetPoint = lkp
		return result
	end
	result.Obstructed = true
	result.Obstacle = blockedHit.Instance
	result.BlockedNormal = blockedHit.Normal
	result.BlockedPosition = blockedHit.Position
	result.BlockedDistance = blockedHit.Distance
	result.PredictPeekPoint = lkp + result.LKV * result.PredictTime

	local cframe, size = extractBox(blockedHit.Instance)
	if cframe == nil then
		result.Reason = "obstacle_without_bounds"
		return result
	end
	local corner = findNearestBoxCorner(cframe, size, lkp, result.LKV, result.PredictTime)
	if corner == nil then
		result.Reason = "no_corner"
		return result
	end
	result.CandidateEdge = corner.World

	local fanOrigin = Vector3.new(lkp.X, corner.World.Y, lkp.Z)
	local centerVector = flatten(corner.World - fanOrigin)
	if centerVector.Magnitude < 0.25 then
		centerVector = flatten(npcOrigin - fanOrigin)
	end
	if centerVector.Magnitude < 0.25 then
		centerVector = FORWARD
	end
	local centerDirection = safeUnit(centerVector, FORWARD)
	local edgeDistance = math.max(centerVector.Magnitude, 0.25)
	local rayCount = tuning.PeekFanRays
	local halfAngle = math.rad(numberOr(tuning.PeekFanHalfAngleDeg, 30))
	local reach = math.max(edgeDistance + numberOr(tuning.PeekFanReachExtra, 10), numberOr(tuning.PeekFanMinReach, 6))

	local fan = {}
	for index = 1, rayCount do
		local t = rayCount > 1 and (index - 1) / (rayCount - 1) or 0.5
		local angle = -halfAngle + 2 * halfAngle * t
		local direction = safeUnit(AI_MathAndPhysics.RotateAroundY(centerDirection, angle), centerDirection)
		local rayVector = direction * reach
		local hit = castRay(fanOrigin, rayVector, params)
		local hitDistance = hit ~= nil and numberOr(hit.Distance, reach) or reach
		local blocked = hit ~= nil and hitDistance <= reach + 0.01
		fan[index] = {
			Index = index,
			Angle = angle,
			AngleDeg = math.deg(angle),
			Direction = direction,
			Distance = hitDistance,
			Reach = reach,
			Blocked = blocked,
			Clear = not blocked,
			Hit = hit ~= nil,
			Position = hit ~= nil and hit.Position or (fanOrigin + rayVector),
			Normal = hit ~= nil and hit.Normal or nil,
			Instance = hit ~= nil and hit.Instance or nil,
		}
	end
	result.Fan = fan
	result.FanRays = #fan
	result.FanOrigin = fanOrigin
	result.FanReach = reach

	-- Bracket the nearest blocked/clear transition around the candidate edge.
	local bestBoundary = nil
	for index = 1, #fan - 1 do
		local first = fan[index]
		local second = fan[index + 1]
		if first.Blocked ~= second.Blocked then
			local boundaryAngle = (first.Angle + second.Angle) * 0.5
			local openSign = second.Clear and 1 or -1
			local candidate = {
				Index = index,
				Angle = boundaryAngle,
				AngleDeg = math.deg(boundaryAngle),
				OpenSign = openSign,
				BlockedRay = first.Blocked and first or second,
				ClearRay = first.Clear and first or second,
				AbsAngle = math.abs(boundaryAngle),
			}
			if bestBoundary == nil
				or candidate.AbsAngle < bestBoundary.AbsAngle - 1e-9
				or (math.abs(candidate.AbsAngle - bestBoundary.AbsAngle) <= 1e-9 and candidate.OpenSign > 0 and bestBoundary.OpenSign < 0)
			then
				bestBoundary = candidate
			end
		end
	end

	local edgePos = corner.World
	local openDirection = nil
	if bestBoundary ~= nil then
		result.FanBracketed = true
		result.BoundaryAngle = bestBoundary.Angle
		result.OpenSideSign = bestBoundary.OpenSign
		local probeDistance = clamp(edgeDistance, 0.5, reach)
		local boundaryDirection = safeUnit(AI_MathAndPhysics.RotateAroundY(centerDirection, bestBoundary.Angle), centerDirection)
		edgePos = fanOrigin + boundaryDirection * probeDistance
		openDirection = safeUnit(AI_MathAndPhysics.RotateAroundY(centerDirection, bestBoundary.Angle + bestBoundary.OpenSign * 0.05), centerDirection)
		-- Keep the edge vertical coordinate on the obstacle box.
		edgePos = Vector3.new(edgePos.X, corner.World.Y, edgePos.Z)
	end
	result.OpenDirection = openDirection
	result.EdgePos = edgePos
	result.PeekCornerPoint = edgePos + Vector3.new(0, numberOr(tuning.PeekCornerHeightOffset, 1.5), 0)
	result.Valid = true
	result.TargetPosition = lkp
	result.EdgeToNpcDistance = (npcOrigin - result.PeekCornerPoint).Magnitude
	return result
end

-- Stateless corner pre-fire evaluation ---------------------------------------------

-- Finds the earliest time t in [0, maxTime] at which a ray from origin to
-- (enemyPosition + enemyVelocity * t) is unobstructed. Returns nil when even
-- the predicted endpoint is blocked.
function AI_Perception.EstimateTimeToExit(origin, enemyPosition, enemyVelocity, params, options)
	local opts = options or {}
	if origin == nil or enemyPosition == nil then
		return nil
	end
	local velocity = enemyVelocity or ZERO
	local tuning = AI_Perception.ResolveTuning(opts.Tuning)
	local maxTime = numberOr(opts.MaxTime, numberOr(tuning.CornerPrefirePredictTime, 0.12))
	local samples = math.max(2, math.floor(numberOr(opts.Samples, tuning.CornerPrefireExitSamples)))
	local function clearAt(t)
		local point = enemyPosition + velocity * t
		local delta = point - origin
		if delta.Magnitude <= EPSILON then
			return true
		end
		return castRay(origin, delta, params) == nil
	end
	if clearAt(0) then
		return 0
	end
	if not clearAt(maxTime) then
		return nil
	end
	local lastBlocked = 0
	local firstClear = maxTime
	for index = 1, samples - 1 do
		local t = maxTime * (index / samples)
		if clearAt(t) then
			firstClear = t
			break
		end
		lastBlocked = t
	end
	for _ = 1, 6 do
		local mid = (lastBlocked + firstClear) * 0.5
		if clearAt(mid) then
			firstClear = mid
		else
			lastBlocked = mid
		end
	end
	return firstClear
end

-- EvaluateCornerPrefire: when PredictedPos = EnemyPos + EnemyVel * 0.12 is
-- clear of the cover edge, computes the exact exit time and a pre-fire burst
-- that opens CornerPrefireLeadTime (0.10 s) before the hitbox exits the wall.
function AI_Perception.EvaluateCornerPrefire(origin, enemyPosition, enemyVelocity, params, options, now)
	local opts = options or {}
	local tuning = AI_Perception.ResolveTuning(opts.Tuning)
	local timestamp = numberOr(now, numberOr(opts.Now, os.clock()))
	local velocity = enemyVelocity or ZERO
	local predictTime = numberOr(opts.PredictTime, numberOr(tuning.CornerPrefirePredictTime, 0.12))
	local leadTime = numberOr(opts.LeadTime, numberOr(tuning.CornerPrefireLeadTime, 0.10))
	local minVelocity = numberOr(opts.MinVelocity, numberOr(tuning.CornerPrefireMinVelocity, 2.0))
	local predictedPosition = nil
	if origin ~= nil and enemyPosition ~= nil then
		predictedPosition = enemyPosition + velocity * predictTime
	end
	local result = {
		Timestamp = timestamp,
		Eligible = false,
		Clear = false,
		Pending = false,
		Triggered = false,
		Active = false,
		Reason = nil,
		Origin = origin,
		EnemyPosition = enemyPosition,
		EnemyVelocity = velocity,
		PredictedPosition = predictedPosition,
		PredictedAimPoint = predictedPosition ~= nil
			and Vector3.new(predictedPosition.X, predictedPosition.Y + numberOr(tuning.PrefireAimHeightOffset, 1.2), predictedPosition.Z)
			or nil,
		PredictTime = predictTime,
		LeadTime = leadTime,
		TimeToExit = nil,
		FireAt = nil,
		BurstDuration = numberOr(tuning.CornerPrefireBurstDuration, 0.24),
		ClearanceHit = nil,
		HorizontalSpeed = horizontalMagnitude(velocity),
	}
	if origin == nil or enemyPosition == nil then
		result.Reason = "missing_origin_or_enemy"
		return result
	end
	if params == nil then
		params = AI_Perception.BuildRaycastParams(opts.NpcModel, opts.Exclude, opts)
	end
	if result.HorizontalSpeed < minVelocity then
		result.Reason = "velocity_too_low"
		return result
	end
	if velocity.Y > 12 then
		-- Upward rocket-jump / launch: not a horizontal corner peek.
		result.Reason = "vertical_launch"
		return result
	end
	local delta = predictedPosition - origin
	if delta.Magnitude <= EPSILON then
		result.Reason = "zero_distance"
		return result
	end
	local clearanceHit = castRay(origin, delta, params)
	if clearanceHit ~= nil then
		result.Reason = "predicted_position_blocked"
		result.ClearanceHit = clearanceHit.Instance
		return result
	end
	result.Clear = true
	result.Eligible = true
	local timeToExit = AI_Perception.EstimateTimeToExit(origin, enemyPosition, velocity, params, {
		Tuning = tuning,
		MaxTime = predictTime,
		Samples = opts.Samples or tuning.CornerPrefireExitSamples,
	})
	if timeToExit == nil then
		result.Eligible = false
		result.Reason = "exit_not_reached"
		return result
	end
	result.TimeToExit = timeToExit
	result.FireAt = timestamp + math.max(timeToExit - leadTime, 0)
	result.Triggered = timeToExit <= leadTime + 1e-6
	result.Pending = not result.Triggered
	result.Active = result.Triggered
	result.Reason = result.Triggered and "prefire_window" or "prefire_pending"
	return result
end

-- Sticky high-frequency aim lock ---------------------------------------------------

local AIM_BONE_PRIORITY = {
	"Head",
	"UpperTorso",
	"LowerTorso",
	"LeftUpperArm",
	"RightUpperArm",
	"LeftHand",
	"RightHand",
	"LeftLowerLeg",
	"RightLowerLeg",
	"LeftFoot",
	"RightFoot",
	"HumanoidRootPart",
}

local function boneFromScans(input, name)
	local visibility = input.Visibility
	if visibility ~= nil and visibility.ByBone ~= nil then
		local entry = visibility.ByBone[name]
		if entry ~= nil then
			return entry
		end
	end
	local extremity = input.Extremity
	if extremity ~= nil and extremity.ByBone ~= nil then
		local entry = extremity.ByBone[name]
		if entry ~= nil then
			return entry
		end
	end
	return nil
end

local function isBoneVisible(input, name)
	local vis = input.Visibility
	if vis ~= nil and vis.Valid ~= false and vis.ByBone ~= nil then
		local entry = vis.ByBone[name]
		if entry ~= nil and entry.Visible == true then
			return true
		end
	end
	local ext = input.Extremity
	if ext ~= nil and ext.ByBone ~= nil then
		local entry = ext.ByBone[name]
		if entry ~= nil and entry.Visible == true then
			return true
		end
	end
	return false
end

local function bonePositionFrom(input, name)
	local entry = boneFromScans(input, name)
	if entry ~= nil then
		-- A peeking extremity is only exposed by its sliver: aim at the peek
		-- point, never at the hidden bone center behind the wall.
		if entry.Peeking == true and entry.PeekPoint ~= nil then
			return entry.PeekPoint
		end
		if entry.Position ~= nil then
			return entry.Position
		end
	end
	if input.TargetCharacter ~= nil then
		return AI_Perception.GetBonePosition(input.TargetCharacter, name, EXTREMITY_FALLBACK_OFFSETS)
	end
	return nil
end

local function leadTimeForWeapon(weaponName, distance)
	local profile = AI_Perception.GetWeaponProfile(weaponName)
	if profile == nil then
		return 0, nil
	end
	if profile.Hitscan == true then
		return 0, profile
	end
	local speed = tonumber(profile.ProjectileSpeed) or 0
	if speed <= 0 or speed == math.huge then
		return 0, profile
	end
	return math.max(distance, 0) / speed, profile
end

-- SolveStickyAim computes the whole 60 Hz aim pipeline:
--   visible target -> Head (HeadshotBias >= 0.5) or UpperTorso / visible limb
--   hidden target  -> corner pre-fire point, PeekCornerPoint, or LKP
--   lead           -> Velocity * (Distance / ProjectileSpeed)
--   recoil         -> pitch compensation around the aim right vector
--   smoothing      -> Slerp at stiffness alpha = 1 - (1 - s)^(dt * 60)
-- Returns a full AimState; the controller persists Direction as CurrentAim.
function AI_Perception.SolveStickyAim(input)
	if type(input) ~= "table" then
		input = {}
	end
	local state = {
		Valid = false,
		Timestamp = numberOr(input.Timestamp, os.clock()),
		Source = "None",
		TargetVisible = false,
		AimBone = nil,
		AimBonePosition = nil,
		LeadTime = 0,
		LeadOffset = ZERO,
		Stiffness = 0,
		Alpha = 0,
		Snap = false,
		RecoilCompensation = 0,
		RecoilPitch = 0,
		ConvergenceErrorDeg = 0,
		PeekEdge = input.PeekEdge,
		PeekCornerPoint = input.PeekEdge and input.PeekEdge.PeekCornerPoint or nil,
		Prefire = input.Prefire,
	}
	local eyeOrigin = input.EyeOrigin or input.MuzzleOrigin
	local muzzleOrigin = input.MuzzleOrigin or eyeOrigin
	if eyeOrigin == nil then
		state.Reason = "no_origin"
		return state
	end
	state.EyeOrigin = eyeOrigin
	state.MuzzleOrigin = muzzleOrigin

	local aimProfile = input.AimProfile or AI_Perception.ResolveAimProfile(input.Settings, {
		Tuning = input.Tuning,
		DemonTier = input.DemonTier,
	})
	local tuning = AI_Perception.ResolveTuning(input.Tuning)
	local stiffness = clamp(numberOr(input.Stiffness, aimProfile.AimStiffness or aimProfile.AimTrackingSpeed or tuning.AimStiffness), 0.01, 1)
	local headshotBias = clamp(numberOr(input.HeadshotBias, aimProfile.HeadshotBias or tuning.HeadshotBias), 0, 1)
	local dt = clamp(numberOr(input.DeltaTime, 0), 0, 0.25)
	state.Stiffness = stiffness
	state.HeadshotBias = headshotBias

	local visibility = input.Visibility
	local extremity = input.Extremity
	local targetVisible = input.TargetVisible
	if targetVisible == nil then
		targetVisible = (visibility ~= nil and (visibility.VisibilityPercent or 0) > 0)
			or (extremity ~= nil and extremity.AnyVisible == true)
	end
	state.TargetVisible = targetVisible == true

	local targetVelocity = input.TargetVelocity or ZERO
	local baseAimPoint = nil
	local aimBoneName = nil
	local aimBonePosition = nil
	local source = "None"
	local distanceForLead = 0

	if state.TargetVisible then
		local headVisible = isBoneVisible(input, "Head")
		local upperVisible = isBoneVisible(input, "UpperTorso")
		if headVisible and headshotBias >= 0.5 then
			aimBoneName = "Head"
		elseif upperVisible then
			aimBoneName = "UpperTorso"
		elseif headVisible then
			aimBoneName = "Head"
		else
			for _, name in ipairs(AIM_BONE_PRIORITY) do
				if isBoneVisible(input, name) then
					aimBoneName = name
					break
				end
			end
			if aimBoneName == nil and extremity ~= nil and extremity.TargetBone ~= nil then
				aimBoneName = extremity.TargetBone
			end
			if aimBoneName == nil and visibility ~= nil and type(visibility.VisibleBones) == "table" and #visibility.VisibleBones > 0 then
				aimBoneName = visibility.VisibleBones[1]
			end
		end
		if aimBoneName ~= nil then
			aimBonePosition = bonePositionFrom(input, aimBoneName)
		end
		if aimBonePosition == nil and input.TargetRootPosition ~= nil then
			aimBonePosition = input.TargetRootPosition + Vector3.new(0, 1.2, 0)
			aimBoneName = aimBoneName or "HumanoidRootPart"
		end
		if aimBonePosition ~= nil then
			source = "Visible"
			local leadTime, profile = leadTimeForWeapon(input.WeaponName, (aimBonePosition - muzzleOrigin).Magnitude)
			if input.WeaponProfile ~= nil then
				profile = input.WeaponProfile
				leadTime = 0
				local speed = tonumber(profile.ProjectileSpeed) or 0
				if profile.Hitscan ~= true and speed > 0 and speed ~= math.huge then
					leadTime = (aimBonePosition - muzzleOrigin).Magnitude / speed
				end
			end
			state.LeadTime = leadTime
			state.LeadOffset = targetVelocity * leadTime
			baseAimPoint = aimBonePosition + state.LeadOffset
			state.AimBone = aimBoneName
			state.AimBonePosition = aimBonePosition
			state.WeaponProfile = profile
			state.Distance = (aimBonePosition - muzzleOrigin).Magnitude
		end
	end

	local prefire = input.Prefire
	local prefireActive = input.PrefireActive == true or (type(prefire) == "table" and (prefire.Triggered == true or prefire.Active == true))
	if baseAimPoint == nil and prefireActive and type(prefire) == "table" then
		baseAimPoint = prefire.PredictedAimPoint or prefire.PredictedPosition
		source = "CornerPrefire"
		state.AimBone = "Prefire"
	end
	if baseAimPoint == nil and input.PeekEdge ~= nil and input.PeekEdge.Valid == true then
		baseAimPoint = input.PeekEdge.PeekCornerPoint
		source = "PeekEdge"
		state.AimBone = "PeekCorner"
	end
	if baseAimPoint == nil and input.Memory ~= nil and input.Memory.LKP ~= nil then
		baseAimPoint = input.Memory.LKP + Vector3.new(0, 1.5, 0)
		source = "LastKnownPosition"
		state.AimBone = "LastKnownPosition"
	end
	if baseAimPoint == nil then
		state.Reason = "no_aim_point"
		return state
	end
	state.Source = source
	state.IdealAimPoint = baseAimPoint

	-- Recoil pitch compensation (downward rotation around the aim right vector).
	local recoilPitch = numberOr(input.RecoilPitch, 0)
	local recoilComp = numberOr(input.RecoilCompensationRadians, nil)
	if recoilComp == nil then
		if tuning.RecoilCompensationEnabled == true then
			recoilComp = clamp(recoilPitch * tuning.RecoilPitchCompScale, -tuning.RecoilMaxCompRad, tuning.RecoilMaxCompRad)
		else
			recoilComp = 0
		end
	end
	recoilComp = clamp(recoilComp, -tuning.RecoilMaxCompRad, tuning.RecoilMaxCompRad)
	state.RecoilCompensation = recoilComp
	state.RecoilPitch = recoilPitch

	local rawVector = baseAimPoint - eyeOrigin
	local rawDistance = math.max(rawVector.Magnitude, EPSILON)
	local rawDirection = safeUnit(rawVector, FORWARD)
	local rightVector = AI_MathAndPhysics.LateralRight(rawDirection, UP)
	local compensatedDirection = safeUnit(rotateAroundAxis(rawDirection, rightVector, -recoilComp), rawDirection)
	state.BeforeCompensationDirection = rawDirection
	state.TargetDirection = compensatedDirection

	-- Sticky rotation: alpha = 1 - (1 - stiffness)^(dt * 60).
	local alpha = 1
	local currentDirection = input.CurrentDirection
	local snap = input.Snap == true or currentDirection == nil
	if input.PreviousAimBone ~= nil and state.AimBone ~= nil and input.PreviousAimBone ~= state.AimBone and source == "Visible" then
		snap = true
	end
	if not snap then
		alpha = 1 - (1 - stiffness) ^ (dt * 60)
		alpha = clamp(alpha, 0, 1)
	end
	local finalDirection
	if snap then
		finalDirection = compensatedDirection
		alpha = 1
	else
		finalDirection = AI_MathAndPhysics.SlerpDirection(currentDirection, compensatedDirection, alpha)
		if finalDirection.Magnitude <= EPSILON then
			finalDirection = compensatedDirection
		end
	end
	state.Snap = snap
	state.Alpha = alpha
	state.Direction = finalDirection

	local finalAimPoint = eyeOrigin + finalDirection * rawDistance
	state.AimPoint = finalAimPoint
	state.Distance = rawDistance
	state.AimCFrame = AI_MathAndPhysics.LookCFrame(eyeOrigin, finalDirection)
	local muzzleDistance = math.max((input.TargetRootPosition and rawDistance or rawDistance), EPSILON)
	local muzzleGoalPoint = eyeOrigin + finalDirection * math.max((muzzleOrigin - eyeOrigin).Magnitude + rawDistance, muzzleDistance)
	local muzzleDirection = safeUnit(muzzleGoalPoint - muzzleOrigin, finalDirection)
	state.MuzzleDirection = muzzleDirection
	state.MuzzleCFrame = AI_MathAndPhysics.LookCFrame(muzzleOrigin, muzzleDirection)
	local rootOrigin = input.RootOrigin or eyeOrigin
	state.RootCFrame = AI_MathAndPhysics.YawLockedCFrame(rootOrigin, rootOrigin + finalDirection, finalDirection)
	state.ConvergenceErrorDeg = math.deg(AI_MathAndPhysics.AngleBetween(finalDirection, compensatedDirection))
	state.Valid = true
	return state
end

-- Recoil pitch helpers -------------------------------------------------------------

function AI_Perception.ComputeRecoilCompensation(recoilPitch, tuning)
	local resolved = tuning or AI_Perception.ResolveTuning(nil)
	if resolved.RecoilCompensationEnabled ~= true then
		return 0
	end
	local maximum = numberOr(resolved.RecoilMaxCompRad, math.rad(9))
	return clamp(numberOr(recoilPitch, 0) * numberOr(resolved.RecoilPitchCompScale, 1), -maximum, maximum)
end

-- Advances the accumulated upward recoil pitch. Firing adds kick; after
-- RecoilRecoveryDelay the pitch decays exponentially at RecoilRecoveryRate.
function AI_Perception.UpdateRecoilPitch(recoilPitch, sinceLastShot, deltaTime, tuning)
	local resolved = tuning or AI_Perception.ResolveTuning(nil)
	local pitch = math.max(numberOr(recoilPitch, 0), 0)
	local dt = math.max(numberOr(deltaTime, 0), 0)
	local since = numberOr(sinceLastShot, math.huge)
	if since >= numberOr(resolved.RecoilRecoveryDelay, 0.12) then
		local rate = math.max(numberOr(resolved.RecoilRecoveryRate, 6.5), 0)
		pitch = pitch * math.exp(-rate * dt)
	end
	if pitch < 1e-5 then
		pitch = 0
	end
	return pitch
end


-- Perception controller ------------------------------------------------------------
--
-- Create(npcModel, options) wires one NPC to the perception engine:
--   60 Hz  (RunService.Heartbeat) : 9-point extremity scan, reaction gate with
--                                   0.2-stud peek bypass, PredictPeekEdge,
--                                   corner pre-fire burst, sticky aim + recoil.
--   10 Hz  (sub-cadence)          : dual-origin visibility (Head + muzzle),
--                                   loadout / animation analysis, LKP/LKV memory.
--   0.5 Hz cadence per tuning     : hazard scan (HazardRefreshInterval),
--                                   cover + high-ground reacquire.
--   2 Hz   (TelemetryInterval)    : rolling telemetry snapshot (HistoryLength cap).
--
-- Options:
--   Target, AutoStart, DemonTier, Tuning, Settings, EyeOrigin, MuzzleOrigin,
--   EyePartName, Exclude, RaycastParams, ViewModel, WeaponName, Tool, Animator,
--   MaxTracks, LaserRange, HazardCandidates, HazardRadius, DiscoverHazards,
--   TripmineCorridorRadius, CoverOptions, SniperPositions, MapProfile,
--   OnTelemetry, ObserveInterval, StartTime.

local Controller = {}
Controller.__index = Controller

local MUZZLE_PART_NAMES = { "Muzzle", "GunMuzzle", "WeaponMuzzle", "Barrel", "MuzzleAttachment" }

local function resolveOriginOverride(override, controller)
	if type(override) == "function" then
		local ok, value = pcall(override, controller)
		if ok and value ~= nil then
			return value
		end
		return nil
	end
	return override
end

local function defaultFireControl(reason, timestamp)
	return {
		CanFire = false,
		Reason = reason,
		Timestamp = timestamp or 0,
		TargetVisible = false,
		ReactionSatisfied = false,
		ReactionDelayMs = 0,
		ReactionRemainingSeconds = 0,
		Bypass = false,
		BypassTriggered = false,
		Prefire = false,
		DeflectBlocked = false,
		Snap = false,
	}
end

function Controller:GetEyeOrigin()
	local override = resolveOriginOverride(self.Options.EyeOrigin, self)
	if override ~= nil then
		return override
	end
	local part = findFirstChildDeep(self.NpcModel, self.Options.EyePartName or "Head")
	local position = AI_Perception.GetInstancePosition(part)
	if position ~= nil then
		return position
	end
	local root = AI_Perception.GetRootPosition(self.NpcModel)
	if root ~= nil then
		return root + Vector3.new(0, 1.5, 0)
	end
	return nil
end

function Controller:GetMuzzleOrigin()
	local override = resolveOriginOverride(self.Options.MuzzleOrigin, self)
	if override ~= nil then
		return override
	end
	for _, name in ipairs(MUZZLE_PART_NAMES) do
		local part = findFirstChildDeep(self.NpcModel, name)
		local position = AI_Perception.GetInstancePosition(part)
		if position ~= nil then
			return position
		end
	end
	local tool = findFirstChildOfClass(self.NpcModel, "Tool")
	if tool == nil then
		for _, child in ipairs(getChildren(self.NpcModel)) do
			if child.ClassName == "Tool" or isA(child, "Tool") then
				tool = child
				break
			end
		end
	end
	if tool ~= nil then
		local handle = findFirstChildDeep(tool, "Handle") or findFirstChildDeep(tool, "Muzzle") or findFirstChildDeep(tool, "Barrel")
		local position = AI_Perception.GetInstancePosition(handle)
		if position ~= nil then
			return position
		end
	end
	return self:GetEyeOrigin()
end

function Controller:GetFallbackDirection()
	local root = AI_Perception.GetCharacterRoot(self.NpcModel)
	local cframe = readVector(root, "CFrame")
	if cframe ~= nil and cframe.LookVector ~= nil then
		local flat = flatten(cframe.LookVector)
		if flat.Magnitude > EPSILON then
			return flat.Unit
		end
	end
	local facing = readVector(self.NpcModel, "CFrame")
	if facing ~= nil and facing.LookVector ~= nil then
		local flat = flatten(facing.LookVector)
		if flat.Magnitude > EPSILON then
			return flat.Unit
		end
	end
	return FORWARD
end

-- RaycastParams that exclude the NPC and its target plus optional extras.
function Controller:BuildTargetParams(target)
	if self.Options.RaycastParams ~= nil then
		return self.Options.RaycastParams
	end
	local excludes = {}
	if target ~= nil then
		table.insert(excludes, target)
	end
	local extra = self.Options.Exclude
	if type(extra) == "table" then
		if extra.ClassName ~= nil or extra.__kind ~= nil then
			table.insert(excludes, extra)
		else
			for _, item in ipairs(extra) do
				if item ~= nil then
					table.insert(excludes, item)
				end
			end
		end
	elseif extra ~= nil then
		table.insert(excludes, extra)
	end
	return AI_Perception.BuildRaycastParams(self.NpcModel, excludes, nil)
end

-- Settings / aim profile ------------------------------------------------------------

function Controller:ApplySettings(settings, changedName)
	self.Settings = settings
	self.AimProfile = AI_Perception.ResolveAimProfile(settings, {
		-- Raw caller overrides only: the demon-filled Tuning table must not
		-- masquerade as explicit overrides for a non-demon profile.
		Tuning = self.TuningOverrides,
		DemonTier = self.DemonTier,
	})
	self.LastSettingsChange = changedName
	return self.AimProfile
end

-- Target ----------------------------------------------------------------------------

function Controller:SetTarget(character)
	if self.Destroyed then
		return self
	end
	if self.Target == character then
		return self
	end
	self.Target = character
	self.CurrentAimDirection = nil
	self.LastAimBone = nil
	self.Visibility = nil
	self.VisibilityTime = nil
	self.Extremity = nil
	self.Analysis = nil
	self.PeekEdge = nil
	self.LastPeekTime = nil
	self.Prefire = nil
	self.PrefireBurst = nil
	self.PrefireLatched = false
	self.BypassUntil = nil
	self.BypassTriggered = false
	self.AimState = nil
	self.Cover = nil
	self.LastCoverTime = nil
	if character == nil then
		self.TargetState = nil
		self.FireControl = defaultFireControl("no_target", self.Clock)
		return self
	end
	local velocity = AI_Perception.GetTargetVelocity(character)
	self.TargetState = {
		Character = character,
		LKP = nil,
		LKV = velocity,
		Velocity = velocity,
		RootPosition = AI_Perception.GetRootPosition(character),
		WasVisible = false,
		VisibleNow = false,
		VisibleSince = nil,
		HiddenSince = nil,
		ReactionUntil = nil,
		LastSeenTime = nil,
		Analysis = nil,
		CreatedAt = self.Clock,
	}
	self.FireControl = defaultFireControl("pending_scan", self.Clock)
	return self
end

function Controller:GetTarget()
	return self.Target
end

function Controller:GetTargetState()
	return self.TargetState
end

function Controller:ClearTarget()
	return self:SetTarget(nil)
end

-- Hazard + cover refresh ------------------------------------------------------------

function Controller:RefreshHazards(now)
	if self.Destroyed then
		return nil
	end
	local tuning = self.Tuning
	self.LastHazardTime = now
	local origin = AI_Perception.GetRootPosition(self.NpcModel) or self:GetEyeOrigin()
	if origin == nil then
		self.Hazards = nil
		return nil
	end
	local options = {
		Tuning = tuning,
		Now = now,
		NpcModel = self.NpcModel,
		FallbackDirection = self:GetFallbackDirection(),
	}
	-- Omit Radius unless explicitly requested so per-hazard scan radii
	-- (SmokeScanRadius etc.) keep their tuned values inside ScanHazards.
	if self.Options.HazardRadius ~= nil then
		options.Radius = self.Options.HazardRadius
	end
	if type(self.Options.HazardCandidates) == "table" then
		options.Candidates = self.Options.HazardCandidates
		options.Discover = false
	end
	if self.Options.DiscoverHazards == false then
		options.Discover = false
	end
	if self.Options.TripmineCorridorRadius ~= nil then
		options.TripmineCorridorRadius = self.Options.TripmineCorridorRadius
	end
	self.Hazards = AI_Perception.ScanHazards(origin, options)
	return self.Hazards
end

function Controller:RefreshCover(now)
	if self.Destroyed then
		return nil
	end
	local target = self.Target
	local state = self.TargetState
	self.LastCoverTime = now
	if target == nil or state == nil then
		self.Cover = nil
		return nil
	end
	local analysis = state.Analysis
	local headPosition = nil
	local visibility = self.Visibility
	if visibility ~= nil and visibility.ByBone ~= nil and visibility.ByBone.Head ~= nil and visibility.ByBone.Head.Visible == true then
		headPosition = visibility.ByBone.Head.Position
	elseif state.LKP ~= nil then
		headPosition = state.LKP + Vector3.new(0, 1.5, 0)
	else
		headPosition = AI_Perception.GetBonePosition(target, "Head", LOS_FALLBACK_OFFSETS)
	end
	if headPosition == nil then
		headPosition = state.RootPosition or state.LKP
	end
	local rootPosition = state.RootPosition or state.LKP or AI_Perception.GetRootPosition(target)
	if headPosition == nil then
		self.Cover = nil
		return nil
	end
	local targetInfo = {
		Character = target,
		HeadPosition = headPosition,
		RootPosition = rootPosition or headPosition,
		Velocity = state.LKV or state.Velocity or ZERO,
		Analysis = analysis,
		Weapon = analysis ~= nil and analysis.Weapon or self.Options.WeaponName,
	}
	local options = {}
	if type(self.Options.CoverOptions) == "table" then
		for key, value in pairs(self.Options.CoverOptions) do
			options[key] = value
		end
	end
	options.Tuning = self.Tuning
	options.Now = now
	options.TargetAnalysis = analysis
	if options.SniperPositions == nil then
		options.SniperPositions = self.Options.SniperPositions
	end
	if options.MapProfile == nil then
		options.MapProfile = self.Options.MapProfile
	end
	self.Cover = AI_Perception.EvaluateCover(self.NpcModel, targetInfo, self.Hazards, options)
	return self.Cover
end

-- 10 Hz observation -----------------------------------------------------------------

function Controller:Observe(now)
	if self.Destroyed then
		return nil
	end
	local tuning = self.Tuning
	local observeDt = self.LastObserveTime ~= nil and math.max(now - self.LastObserveTime, 0) or 0
	self.LastObserveTime = now
	local target = self.Target
	if target ~= nil and not AI_Perception.IsAlive(target) then
		self:SetTarget(nil)
		self.FireControl = defaultFireControl("target_dead", now)
		target = nil
	end
	if target ~= nil and self.TargetState ~= nil then
		local state = self.TargetState
		local eye = self:GetEyeOrigin()
		local muzzle = self:GetMuzzleOrigin() or eye
		local params = self:BuildTargetParams(target)
		local rootPosition = AI_Perception.GetRootPosition(target)
		local velocity = AI_Perception.GetTargetVelocity(target)
		state.RootPosition = rootPosition
		state.Velocity = velocity
		local visibility = AI_Perception.ScanTargetVisibility(target, {
			EyeOrigin = eye,
			MuzzleOrigin = muzzle,
			NpcModel = self.NpcModel,
			RaycastParams = params,
			Tuning = tuning,
			MaxDistance = self.MaxSightDistance,
		})
		self.Visibility = visibility
		self.VisibilityTime = now
		local seen = visibility.Valid and (visibility.VisibilityPercent or 0) > 0
		if not seen and self.Extremity ~= nil and self.Extremity.AnyVisible == true then
			seen = true
		end
		if seen and rootPosition ~= nil then
			-- LKP/LKV advance only while the target is actually seen; they freeze
			-- the moment LoS breaks so PredictPeekEdge and pre-fire can use them.
			state.LKP = rootPosition
			state.LKV = velocity
			state.LastSeenTime = now
		end
		local analysis = AI_Perception.AnalyzeTarget(target, state.Analysis, observeDt, {
			Now = now,
			ViewModel = self.Options.ViewModel,
			WeaponOverride = self.Options.WeaponOverride,
			Tool = self.Options.Tool,
			Animator = self.Options.Animator,
			MaxTracks = self.Options.MaxTracks,
			LaserRange = self.Options.LaserRange,
		})
		state.Analysis = analysis
		self.Analysis = analysis
	else
		self.Analysis = nil
	end

	local hazardInterval = math.max(numberOr(tuning.HazardRefreshInterval, 0.5), 0)
	if self.LastHazardTime == nil or (now - self.LastHazardTime) >= hazardInterval - 1e-9 then
		self:RefreshHazards(now)
	end
	if target ~= nil then
		local coverInterval = math.max(numberOr(tuning.CoverReacquireInterval, 0.5), 0)
		if self.LastCoverTime == nil or (now - self.LastCoverTime) >= coverInterval - 1e-9 then
			self:RefreshCover(now)
		end
	end
end

-- 60 Hz tracking + fire control -----------------------------------------------------

function Controller:StepTracking(now, deltaTime, recoilCompensation)
	if self.Destroyed then
		return self.FireControl
	end
	local tuning = self.Tuning
	local profile = self.AimProfile
	local target = self.Target
	if target == nil or self.TargetState == nil then
		self.Extremity = nil
		self.AimState = nil
		self.PeekEdge = nil
		self.Prefire = nil
		self.PrefireBurst = nil
		self.FireControl = defaultFireControl("no_target", now)
		self.FireControl.ReactionDelayMs = profile.ReactionDelayMs
		return self.FireControl
	end
	local state = self.TargetState
	local eye = self:GetEyeOrigin()
	local muzzle = self:GetMuzzleOrigin() or eye
	if eye == nil or muzzle == nil then
		self.AimState = nil
		self.Extremity = nil
		self.FireControl = defaultFireControl("no_origin", now)
		return self.FireControl
	end
	local params = self:BuildTargetParams(target)
	local rootPosition = AI_Perception.GetRootPosition(target)
	local liveVelocity = AI_Perception.GetTargetVelocity(target)
	state.RootPosition = rootPosition
	state.LiveVelocity = liveVelocity

	-- 9-point extremity scan every heartbeat.
	local extremity = AI_Perception.ScanExtremities(muzzle, target, {
		NpcModel = self.NpcModel,
		RaycastParams = params,
		Tuning = tuning,
		Now = now,
		MaxDistance = self.MaxSightDistance,
	})
	self.Extremity = extremity

	local visibility = self.Visibility
	local visFresh = self.VisibilityTime ~= nil and (now - self.VisibilityTime) <= 0.15 + 1e-9
	local visibleNow = extremity.Valid and extremity.AnyVisible == true
	if not visibleNow and visFresh and visibility ~= nil and (visibility.VisibilityPercent or 0) > 0 then
		visibleNow = true
	end

	local wasVisible = state.WasVisible == true
	local becameVisible = visibleNow and not wasVisible
	local lostVisibility = (not visibleNow) and wasVisible
	state.VisibleNow = visibleNow

	if becameVisible then
		state.VisibleSince = now
		state.HiddenSince = nil
		state.ReactionUntil = now + math.max(numberOr(profile.ReactionDelayMs, 0), 0) / 1000
	end

	-- Any single extremity peeking at least ExtremityPeekClearance bypasses the
	-- reaction delay and keeps the faster reaction armed for ReactionBypassHold.
	local bypassTriggered = false
	if visibleNow and profile.PeekBypass == true and extremity.AnyPeeking == true then
		bypassTriggered = true
		self.BypassUntil = now + math.max(numberOr(tuning.ReactionBypassHold, 0.18), 0)
		if state.ReactionUntil == nil or state.ReactionUntil > now then
			state.ReactionUntil = now
		end
	end
	self.BypassTriggered = bypassTriggered

	local prefireActive = false
	if visibleNow then
		state.WasVisible = true
		self.PrefireLatched = false
		self.PrefireBurst = nil
		self.Prefire = nil
		self.PeekEdge = nil
		self.LastPeekTime = nil
	else
		if lostVisibility or state.HiddenSince == nil then
			state.HiddenSince = now
		end
		state.WasVisible = false
		if lostVisibility then
			-- LoS just broke: LKP/LKV are the frozen snapshot from the last sighting.
			self.LastPeekTime = nil
			self.PeekEdge = nil
			self.PrefireLatched = false
			self.PrefireBurst = nil
			if state.LKV == nil then
				state.LKV = liveVelocity
			end
		end
		if state.LKP ~= nil then
			local peekInterval = math.max(numberOr(tuning.PeekEdgeRefreshInterval, 0.10), 0)
			if self.LastPeekTime == nil or (now - self.LastPeekTime) >= peekInterval - 1e-9 then
				self.PeekEdge = AI_Perception.PredictPeekEdge(eye, state.LKP, state.LKV or ZERO, {
					NpcModel = self.NpcModel,
					RaycastParams = params,
					Tuning = tuning,
				})
				self.LastPeekTime = now
			end
			local prefire = AI_Perception.EvaluateCornerPrefire(muzzle, state.LKP, state.LKV or ZERO, params, {
				Tuning = tuning,
				NpcModel = self.NpcModel,
			}, now)
			self.Prefire = prefire
			if prefire.Triggered == true then
				if not self.PrefireLatched then
					self.PrefireLatched = true
					self.PrefireBurst = {
						StartedAt = now,
						Until = now + math.max(numberOr(prefire.BurstDuration, tuning.CornerPrefireBurstDuration), 0),
						Result = prefire,
					}
				end
			else
				self.PrefireLatched = false
			end
		else
			self.PeekEdge = nil
			self.Prefire = nil
		end
	end
	if self.PrefireBurst ~= nil then
		if now <= self.PrefireBurst.Until + 1e-9 and not visibleNow then
			prefireActive = true
		elseif now > self.PrefireBurst.Until + 1e-9 then
			self.PrefireBurst = nil
		end
	end

	-- Sticky aim solve.
	local analysis = state.Analysis
	local weaponName = analysis ~= nil and analysis.Weapon or self.Options.WeaponName
	local weaponProfile = analysis ~= nil and analysis.WeaponProfile or nil
	if weaponProfile == nil and weaponName ~= nil then
		weaponProfile = AI_Perception.GetWeaponProfile(weaponName)
	end
	local memory = nil
	if state.LKP ~= nil then
		memory = { LKP = state.LKP, LKV = state.LKV }
	end
	local targetVelocity = visibleNow and liveVelocity or state.LKV or liveVelocity or ZERO
	local aim = AI_Perception.SolveStickyAim({
		Timestamp = now,
		DeltaTime = deltaTime,
		EyeOrigin = eye,
		MuzzleOrigin = muzzle,
		RootOrigin = rootPosition or AI_Perception.GetRootPosition(self.NpcModel) or eye,
		TargetCharacter = target,
		TargetRootPosition = rootPosition,
		TargetVelocity = targetVelocity,
		Visibility = visFresh and visibility or nil,
		Extremity = extremity,
		TargetVisible = visibleNow,
		WeaponName = weaponName,
		WeaponProfile = weaponProfile,
		PreviousAimBone = self.LastAimBone,
		CurrentDirection = self.CurrentAimDirection,
		RecoilPitch = self.RecoilPitch,
		RecoilCompensationRadians = recoilCompensation,
		PeekEdge = self.PeekEdge,
		Prefire = self.Prefire,
		PrefireActive = prefireActive,
		Memory = memory,
		Snap = prefireActive,
		AimProfile = profile,
		Settings = self.Settings,
		Tuning = tuning,
	})
	if aim.Valid then
		self.CurrentAimDirection = aim.Direction
		self.LastAimBone = aim.AimBone
	end
	self.AimState = aim

	-- Fire control.
	local bypassActive = profile.PeekBypass == true and self.BypassUntil ~= nil and now <= self.BypassUntil
	local reactionSatisfied = state.ReactionUntil == nil
		or now >= state.ReactionUntil - 1e-9
		or bypassActive
	local deflectBlocked = analysis ~= nil and analysis.IsDeflecting == true
	local canFire = false
	local reason = "no_target"
	if not aim.Valid then
		reason = "no_aim"
	elseif deflectBlocked then
		reason = "deflect_blocked"
	elseif visibleNow then
		if bypassActive and extremity.AnyPeeking == true then
			canFire = true
			reason = "extremity_bypass"
		elseif reactionSatisfied then
			canFire = true
			reason = "visible"
		else
			reason = "reaction_delay"
		end
	elseif prefireActive then
		canFire = true
		reason = "corner_prefire"
	elseif self.Prefire ~= nil and self.Prefire.Pending == true then
		reason = "prefire_pending"
	else
		reason = "hidden"
	end
	local reactionRemaining = 0
	if not reactionSatisfied and state.ReactionUntil ~= nil then
		reactionRemaining = math.max(state.ReactionUntil - now, 0)
	end
	self.FireControl = {
		CanFire = canFire,
		Reason = reason,
		Timestamp = now,
		TargetVisible = visibleNow,
		ReactionDelayMs = profile.ReactionDelayMs,
		ReactionSatisfied = reactionSatisfied,
		ReactionRemainingSeconds = reactionRemaining,
		Bypass = bypassActive and extremity.AnyPeeking == true,
		BypassTriggered = bypassTriggered,
		Prefire = prefireActive,
		PrefireTimeToExit = self.Prefire ~= nil and self.Prefire.TimeToExit or nil,
		DeflectBlocked = deflectBlocked,
		Snap = aim.Snap == true or reason == "extremity_bypass" or reason == "corner_prefire",
		AimSource = aim.Source,
		AimBone = aim.AimBone,
	}
	return self.FireControl
end

-- Telemetry -------------------------------------------------------------------------

function Controller:BuildTelemetry(now)
	local state = self.TargetState
	local aim = self.AimState
	local fire = self.FireControl or {}
	local extremity = self.Extremity
	local visibility = self.Visibility
	local hazards = self.Hazards
	local cover = self.Cover
	local analysis = self.Analysis
	local peek = self.PeekEdge
	local recoilCompensation = self.RecoilCompensation or 0
	return {
		Timestamp = now,
		Target = self.Target,
		TargetName = self.Target ~= nil and readVector(self.Target, "Name") or nil,
		TargetVisible = fire.TargetVisible == true,
		VisibilityPercent = visibility ~= nil and visibility.VisibilityPercent or 0,
		ExposedParts = visibility ~= nil and visibility.ExposedParts or {},
		HeadGlitch = visibility ~= nil and visibility.HeadGlitch == true,
		ExposureLevel = visibility ~= nil and visibility.ExposureLevel or "None",
		ExtremityVisible = extremity ~= nil and extremity.VisibleCount or 0,
		ExtremityBones = extremity ~= nil and extremity.VisibleBones or {},
		PeekingBones = extremity ~= nil and extremity.PeekingBones or {},
		AnyPeeking = extremity ~= nil and extremity.AnyPeeking == true,
		TargetBone = extremity ~= nil and extremity.TargetBone or nil,
		AimValid = aim ~= nil and aim.Valid == true,
		AimSource = aim ~= nil and aim.Source or nil,
		AimBone = aim ~= nil and aim.AimBone or nil,
		AimDirection = aim ~= nil and aim.Direction or nil,
		AimPoint = aim ~= nil and aim.AimPoint or nil,
		AimCFrame = aim ~= nil and aim.AimCFrame or nil,
		ConvergenceErrorDeg = aim ~= nil and aim.ConvergenceErrorDeg or 0,
		LeadTime = aim ~= nil and aim.LeadTime or 0,
		RecoilPitch = self.RecoilPitch,
		RecoilCompensation = recoilCompensation,
		RecoilCompensationDeg = math.deg(recoilCompensation),
		CanFire = fire.CanFire == true,
		FireReason = fire.Reason,
		ReactionDelayMs = self.AimProfile.ReactionDelayMs,
		ReactionSatisfied = fire.ReactionSatisfied == true,
		ReactionRemainingSeconds = fire.ReactionRemainingSeconds or 0,
		BypassActive = fire.Bypass == true,
		PrefireActive = fire.Prefire == true,
		PrefireTimeToExit = self.Prefire ~= nil and self.Prefire.TimeToExit or nil,
		PrefireFireAt = self.Prefire ~= nil and self.Prefire.FireAt or nil,
		PrefireLatched = self.PrefireLatched == true,
		PeekEdgeValid = peek ~= nil and peek.Valid == true,
		PeekCornerPoint = peek ~= nil and peek.PeekCornerPoint or nil,
		LKP = state ~= nil and state.LKP or nil,
		LKV = state ~= nil and state.LKV or nil,
		HazardCount = hazards ~= nil and hazards.Count or 0,
		ThreatCount = hazards ~= nil and hazards.ThreatCount or 0,
		InDanger = hazards ~= nil and hazards.InDanger == true,
		DangerousCount = hazards ~= nil and hazards.DangerousCount or 0,
		EarliestDetonation = hazards ~= nil and hazards.EarliestDetonation or nil,
		EarliestHazardType = hazards ~= nil and hazards.EarliestThreat ~= nil and hazards.EarliestThreat.Type or nil,
		HighestThreatType = hazards ~= nil and hazards.HighestThreat ~= nil and hazards.HighestThreat.Type or nil,
		SafeEscapeDirection = hazards ~= nil and hazards.SafeEscapeDirection or ZERO,
		CoverValid = cover ~= nil and cover.Valid == true,
		CoverBest = cover ~= nil and cover.Best or nil,
		CoverScore = cover ~= nil and cover.BestScore or nil,
		CoverCandidateCount = cover ~= nil and cover.CandidateCount or 0,
		Weapon = analysis ~= nil and analysis.Weapon or nil,
		WeaponClass = analysis ~= nil and analysis.WeaponClass or nil,
		Stance = analysis ~= nil and analysis.Stance or nil,
		TargetVelocity = state ~= nil and (state.Velocity or state.LKV) or nil,
		Vulnerable = analysis ~= nil and analysis.Vulnerable == true,
		PunishWindowRemainingSeconds = analysis ~= nil and analysis.PunishWindowRemainingSeconds or 0,
		IsDeflecting = analysis ~= nil and analysis.IsDeflecting == true,
		IsReloading = analysis ~= nil and analysis.IsReloading == true,
		IsThrowing = analysis ~= nil and analysis.IsThrowing == true,
		IsAiming = analysis ~= nil and analysis.IsAiming == true,
		IsHealing = analysis ~= nil and analysis.IsHealing == true,
		IsUsingWarHorn = analysis ~= nil and analysis.IsUsingWarHorn == true,
		IsMeleeWindup = analysis ~= nil and analysis.IsMeleeWindup == true,
		LaserActive = analysis ~= nil and analysis.LaserActive == true,
		AimProfile = self.AimProfile,
		PeekEdge = peek,
		Prefire = self.Prefire,
		Hazards = hazards,
		Cover = cover,
		Analysis = analysis,
	}
end

function Controller:UpdateTelemetry(now)
	local snapshot = self:BuildTelemetry(now)
	self.Telemetry = snapshot
	self.TelemetryCount += 1
	self.LastTelemetryTime = now
	table.insert(self.History, snapshot)
	local limit = math.max(1, math.floor(numberOr(self.Tuning.HistoryLength, 8)))
	while #self.History > limit do
		table.remove(self.History, 1)
	end
	local listener = self.Options.OnTelemetry
	if type(listener) == "function" then
		local ok, err = pcall(listener, snapshot, self)
		if not ok and warn ~= nil then
			warn("[AI_Perception] OnTelemetry listener failed: " .. tostring(err))
		end
	end
	return snapshot
end

function Controller:GetTelemetry()
	if self.Telemetry == nil then
		return self:BuildTelemetry(self.Clock)
	end
	return self.Telemetry
end

function Controller:GetTelemetryHistory()
	return self.History
end

-- 60 Hz entry point -----------------------------------------------------------------

function Controller:Update(deltaTime, now)
	if self.Destroyed then
		return self.FireControl
	end
	local t
	local dt
	if now ~= nil then
		t = now
		dt = numberOr(deltaTime, t - self.Clock)
		self.Clock = t
	else
		dt = numberOr(deltaTime, 1 / 60)
		if dt < 0 then
			dt = 0
		end
		self.Clock += dt
		t = self.Clock
	end
	if dt < 0 then
		dt = 0
	end
	self.LastUpdateTime = t
	self.FrameCount += 1

	local tuning = self.Tuning
	local sinceShot = self.LastShotTime ~= nil and math.max(t - self.LastShotTime, 0) or math.huge
	self.RecoilPitch = AI_Perception.UpdateRecoilPitch(self.RecoilPitch, sinceShot, dt, tuning)
	local recoilCompensation = AI_Perception.ComputeRecoilCompensation(self.RecoilPitch, tuning)
	self.RecoilCompensation = recoilCompensation

	local observeInterval = math.max(numberOr(self.ObserveInterval, 0.1), 1 / 120)
	if self.LastObserveTime == nil or (t - self.LastObserveTime) >= observeInterval - 1e-9 then
		self:Observe(t)
	end

	self:StepTracking(t, dt, recoilCompensation)

	local telemetryInterval = math.max(numberOr(tuning.TelemetryInterval, 0.5), 0.05)
	if self.LastTelemetryTime == nil or (t - self.LastTelemetryTime) >= telemetryInterval - 1e-9 then
		self:UpdateTelemetry(t)
	end
	return self.FireControl
end

-- Recoil input ----------------------------------------------------------------------

-- Called by the firing layer for each round fired. Adds upward recoil pitch
-- that the solver compensates for and UpdateRecoilPitch decays after
-- RecoilRecoveryDelay. Returns the new accumulated pitch (radians).
function Controller:NotifyShot(radians, now)
	local t = numberOr(now, self.Clock)
	local kick = numberOr(radians, self.Tuning.RecoilPitchKickRad)
	self.RecoilPitch = math.min(self.RecoilPitch + kick, math.rad(45))
	self.RecoilCompensation = AI_Perception.ComputeRecoilCompensation(self.RecoilPitch, self.Tuning)
	self.LastShotTime = t
	self.ShotCount += 1
	return self.RecoilPitch
end

function Controller:GetRecoilCompensation()
	return AI_Perception.ComputeRecoilCompensation(self.RecoilPitch, self.Tuning)
end

-- State accessors -------------------------------------------------------------------

function Controller:GetAimState()
	return self.AimState
end

function Controller:GetFireControl()
	return self.FireControl or defaultFireControl("no_target", self.Clock)
end

function Controller:GetThreatState()
	return self.Hazards
end

function Controller:GetCoverState()
	return self.Cover
end

function Controller:GetVisibility()
	return self.Visibility
end

function Controller:GetExtremities()
	return self.Extremity
end

function Controller:GetAnalysis()
	return self.Analysis
end

function Controller:GetPeekEdge()
	return self.PeekEdge
end

function Controller:GetPrefire()
	return self.Prefire
end

function Controller:IsDestroyed()
	return self.Destroyed == true
end

function Controller:Destroy()
	if self.Destroyed then
		return
	end
	self.Destroyed = true
	self.Target = nil
	self.TargetState = nil
	self.AimState = nil
	self.Visibility = nil
	self.Extremity = nil
	self.Analysis = nil
	self.Hazards = nil
	self.Cover = nil
	self.PeekEdge = nil
	self.Prefire = nil
	self.PrefireBurst = nil
	self.CurrentAimDirection = nil
	self.LastAimBone = nil
	self.ConfigBinding = nil
	self.FireControl = defaultFireControl("destroyed", self.Clock)
	if self.Maid ~= nil then
		self.Maid:Destroy()
	end
end

-- Constructor -----------------------------------------------------------------------

function AI_Perception.Create(npcModel, options)
	assert(npcModel ~= nil, "AI_Perception.Create: npcModel is required")
	local opts = type(options) == "table" and options or {}
	local self = setmetatable({
		NpcModel = npcModel,
		Options = opts,
		Maid = AI_MathAndPhysics.Maid.new("AI_Perception"),
		Tuning = AI_Perception.ResolveTuning(opts.Tuning),
		TuningOverrides = type(opts.Tuning) == "table" and opts.Tuning or nil,
		Clock = numberOr(opts.StartTime, 0),
		FrameCount = 0,
		TelemetryCount = 0,
		ShotCount = 0,
		RecoilPitch = 0,
		RecoilCompensation = 0,
		LastShotTime = nil,
		History = {},
		Telemetry = nil,
		Destroyed = false,
		Connected = false,
		ConfigBinding = nil,
		Target = nil,
		TargetState = nil,
		Visibility = nil,
		VisibilityTime = nil,
		Extremity = nil,
		Analysis = nil,
		AimState = nil,
		Hazards = nil,
		Cover = nil,
		PeekEdge = nil,
		Prefire = nil,
		PrefireBurst = nil,
		PrefireLatched = false,
		BypassUntil = nil,
		BypassTriggered = false,
		CurrentAimDirection = nil,
		LastAimBone = nil,
		LastUpdateTime = nil,
		LastObserveTime = nil,
		LastTelemetryTime = nil,
		LastHazardTime = nil,
		LastCoverTime = nil,
		LastPeekTime = nil,
		LastSettingsChange = nil,
		FireControl = defaultFireControl("no_target", 0),
	}, Controller)

	self.DemonTier = boolOr(opts.DemonTier, true)
	self.MaxSightDistance = numberOr(self.Tuning.MaxSightDistance, AI_Config.Tuning.MaxSightDistance)
	self.ObserveInterval = numberOr(opts.ObserveInterval, 0.1)
	self.Settings = nil
	self.AimProfile = AI_Perception.ResolveAimProfile(nil, {
		Tuning = self.TuningOverrides,
		DemonTier = self.DemonTier,
	})

	-- Live attribute binding (AI_Config.Bind) when the NPC is a real Instance;
	-- pcall keeps the controller usable with plain stub tables too.
	if type(npcModel.GetAttribute) == "function" and AI_Config ~= nil and type(AI_Config.Bind) == "function" then
		local ok, binding = pcall(AI_Config.Bind, npcModel, function(settings, changedName)
			self:ApplySettings(settings, changedName)
		end)
		if ok and binding ~= nil then
			self.ConfigBinding = binding
			self.Maid:Add(binding)
			self:ApplySettings(binding.Settings, nil)
		end
	end
	if self.ConfigBinding == nil and type(opts.Settings) == "table" then
		self:ApplySettings(opts.Settings, nil)
	end

	if opts.Target ~= nil then
		self:SetTarget(opts.Target)
	end

	if opts.AutoStart ~= false then
		local runService = RunService or getService("RunService")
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


-- Exports / aliases -----------------------------------------------------------------

AI_Perception.new = AI_Perception.Create
AI_Perception.ScanTarget = AI_Perception.ScanTargetVisibility
AI_Perception.ScanExtremity = AI_Perception.ScanExtremities
AI_Perception.PredictPeek = AI_Perception.PredictPeekEdge
AI_Perception.CornerPrefire = AI_Perception.EvaluateCornerPrefire
AI_Perception.AdvanceRecoil = AI_Perception.UpdateRecoilPitch
AI_Perception.ExtremityBoneNames = EXTREMITY_NAMES
AI_Perception.HazardTypes = AI_Perception.HazardOrder
AI_Perception.Controller = Controller

return AI_Perception
