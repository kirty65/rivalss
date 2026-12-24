--[[
	AI_Config.lua
	RivalsProAI - Phase 1: configuration, NPC attribute schema, weapon tables, map profiles.

	Place in: ServerScriptService.RivalsProAI.AI_Config (ModuleScript)

	Runtime tuning lives on the NPC Model as Attributes. Precedence, lowest to highest:
		1. AI_Config.Defaults
		2. Active Difficulty preset (Hard / Pro / Nightmare)
		3. Explicit Attributes present on the Model (numeric values are clamped)
]]

local AI_Config = {}

AI_Config.Version = "1.0.0"

function AI_Config.Clamp(value, minValue, maxValue)
	if value < minValue then
		return minValue
	elseif value > maxValue then
		return maxValue
	end
	return value
end

-- Attribute schema -----------------------------------------------------------

AI_Config.Defaults = {
	Difficulty = "Pro",
	BaseWalkSpeed = 20,
	SlideVelocityBoost = 54,
	SlideDuration = 0.45,
	SlideCooldown = 1.15,
	BhopJumpWindow = 0.12,
	AimTrackingSpeed = 0.28,
	ReactionDelayMs = 110,
	HeadshotBias = 0.42,
	AggressionRating = 0.78,
	CurrentPrimary = "AssaultRifle",
	CurrentSecondary = "Revolver",
	CurrentMelee = "Katana",
	CurrentUtility = "FragGrenade",
	ShowAIDebug = true,
}

-- Stable order: later phases iterate this for debug panels and resets.
AI_Config.AttributeNames = {
	"Difficulty",
	"BaseWalkSpeed",
	"SlideVelocityBoost",
	"SlideDuration",
	"SlideCooldown",
	"BhopJumpWindow",
	"AimTrackingSpeed",
	"ReactionDelayMs",
	"HeadshotBias",
	"AggressionRating",
	"CurrentPrimary",
	"CurrentSecondary",
	"CurrentMelee",
	"CurrentUtility",
	"ShowAIDebug",
}

local NUMERIC_BOUNDS = {
	BaseWalkSpeed = { 8, 40 },
	SlideVelocityBoost = { 20, 100 },
	SlideDuration = { 0.15, 1.2 },
	SlideCooldown = { 0.3, 3.0 },
	BhopJumpWindow = { 0.02, 0.3 },
	AimTrackingSpeed = { 0.05, 1.0 },
	ReactionDelayMs = { 0, 500 },
	HeadshotBias = { 0, 1 },
	AggressionRating = { 0, 1 },
}

AI_Config.NumericBounds = NUMERIC_BOUNDS

-- Difficulty presets ---------------------------------------------------------
-- Attributes: the nine tunable combat numbers written by ApplyDifficulty.
-- Tuning: derived knobs consumed by later AI_* phases.

AI_Config.DifficultyPresets = {
	Hard = {
		Attributes = {
			BaseWalkSpeed = 18,
			SlideVelocityBoost = 50,
			SlideDuration = 0.42,
			SlideCooldown = 1.35,
			BhopJumpWindow = 0.11,
			AimTrackingSpeed = 0.22,
			ReactionDelayMs = 160,
			HeadshotBias = 0.32,
			AggressionRating = 0.62,
		},
		Tuning = {
			AimNoiseStuds = 0.9,
			AimNoiseFrequency = 1.7,
			ReactionJitterMs = 65,
			StrafeIntervalMin = 0.38,
			StrafeIntervalMax = 0.78,
			CoverSeekDelay = 0.6,
			UtilityUseChance = 0.45,
			LeadPrecision = 0.82,
			JigglePeekScale = 0.8,
			FlankPreference = 0.45,
			DodgeLookaheadScale = 0.85,
		},
	},
	Pro = {
		Attributes = {
			BaseWalkSpeed = 20,
			SlideVelocityBoost = 54,
			SlideDuration = 0.45,
			SlideCooldown = 1.15,
			BhopJumpWindow = 0.12,
			AimTrackingSpeed = 0.28,
			ReactionDelayMs = 110,
			HeadshotBias = 0.42,
			AggressionRating = 0.78,
		},
		Tuning = {
			AimNoiseStuds = 0.42,
			AimNoiseFrequency = 2.1,
			ReactionJitterMs = 35,
			StrafeIntervalMin = 0.28,
			StrafeIntervalMax = 0.68,
			CoverSeekDelay = 0.35,
			UtilityUseChance = 0.72,
			LeadPrecision = 0.93,
			JigglePeekScale = 1.0,
			FlankPreference = 0.65,
			DodgeLookaheadScale = 1.0,
		},
	},
	Nightmare = {
		Attributes = {
			BaseWalkSpeed = 22,
			SlideVelocityBoost = 58,
			SlideDuration = 0.48,
			SlideCooldown = 0.95,
			BhopJumpWindow = 0.13,
			AimTrackingSpeed = 0.36,
			ReactionDelayMs = 70,
			HeadshotBias = 0.55,
			AggressionRating = 0.92,
		},
		Tuning = {
			AimNoiseStuds = 0.18,
			AimNoiseFrequency = 2.6,
			ReactionJitterMs = 15,
			StrafeIntervalMin = 0.22,
			StrafeIntervalMax = 0.55,
			CoverSeekDelay = 0.18,
			UtilityUseChance = 0.9,
			LeadPrecision = 0.985,
			JigglePeekScale = 1.15,
			FlankPreference = 0.84,
			DodgeLookaheadScale = 1.15,
		},
	},
}

AI_Config.DifficultyOrder = { "Hard", "Pro", "Nightmare" }

AI_Config.DifficultyAliases = {
	easy = "Hard",
	hard = "Hard",
	normal = "Pro",
	medium = "Pro",
	pro = "Pro",
	nightmare = "Nightmare",
	insane = "Nightmare",
	hardcore = "Nightmare",
}

-- Weapons --------------------------------------------------------------------
-- Canonical keys are the names used in Rivals tool Grip / Tool.Name after spaces are stripped.

AI_Config.WeaponOrder = {
	"AssaultRifle",
	"BurstRifle",
	"Sniper",
	"Bow",
	"Crossbow",
	"Shotgun",
	"Shorty",
	"RPG",
	"GrenadeLauncher",
	"Minigun",
	"Flamethrower",
	"EnergyRifle",
	"Revolver",
	"Handgun",
	"Exogun",
	"Uzi",
	"Daggers",
	"Slingshot",
	"Katana",
	"Scythe",
	"Chainsaw",
	"BattleAxe",
	"Fists",
	"Knife",
	"Trowel",
}

-- MinRange: below this the weapon is out of its comfort band.
-- IdealRange: preferred engagement distance.
-- MaxRange: beyond this shots are wasted at this weapon's speed/spread.
-- RetreatThreshold: if the enemy closes inside this, break away to restore spacing.
--   0 means the weapon never wants to disengage due to proximity (melee / shotguns).
AI_Config.EngagementRanges = {
	AssaultRifle = { MinRange = 10, IdealRange = 38, MaxRange = 90, RetreatThreshold = 7 },
	BurstRifle = { MinRange = 16, IdealRange = 52, MaxRange = 115, RetreatThreshold = 10 },
	Sniper = { MinRange = 30, IdealRange = 110, MaxRange = 240, RetreatThreshold = 18 },
	Bow = { MinRange = 18, IdealRange = 70, MaxRange = 150, RetreatThreshold = 12 },
	Crossbow = { MinRange = 20, IdealRange = 75, MaxRange = 160, RetreatThreshold = 13 },
	Shotgun = { MinRange = 0, IdealRange = 14, MaxRange = 32, RetreatThreshold = 0 },
	Shorty = { MinRange = 0, IdealRange = 11, MaxRange = 26, RetreatThreshold = 0 },
	RPG = { MinRange = 18, IdealRange = 55, MaxRange = 130, RetreatThreshold = 16 },
	GrenadeLauncher = { MinRange = 16, IdealRange = 48, MaxRange = 100, RetreatThreshold = 14 },
	Minigun = { MinRange = 8, IdealRange = 30, MaxRange = 65, RetreatThreshold = 6 },
	Flamethrower = { MinRange = 0, IdealRange = 10, MaxRange = 22, RetreatThreshold = 0 },
	EnergyRifle = { MinRange = 14, IdealRange = 45, MaxRange = 100, RetreatThreshold = 10 },
	Revolver = { MinRange = 4, IdealRange = 28, MaxRange = 65, RetreatThreshold = 6 },
	Handgun = { MinRange = 4, IdealRange = 22, MaxRange = 55, RetreatThreshold = 5 },
	Exogun = { MinRange = 6, IdealRange = 32, MaxRange = 72, RetreatThreshold = 7 },
	Uzi = { MinRange = 3, IdealRange = 20, MaxRange = 48, RetreatThreshold = 5 },
	Daggers = { MinRange = 0, IdealRange = 8, MaxRange = 35, RetreatThreshold = 0 },
	Slingshot = { MinRange = 5, IdealRange = 26, MaxRange = 58, RetreatThreshold = 8 },
	Katana = { MinRange = 0, IdealRange = 6, MaxRange = 18, RetreatThreshold = 0 },
	Scythe = { MinRange = 0, IdealRange = 9, MaxRange = 24, RetreatThreshold = 0 },
	Chainsaw = { MinRange = 0, IdealRange = 4, MaxRange = 12, RetreatThreshold = 0 },
	BattleAxe = { MinRange = 0, IdealRange = 5, MaxRange = 15, RetreatThreshold = 0 },
	Fists = { MinRange = 0, IdealRange = 3.5, MaxRange = 8, RetreatThreshold = 0 },
	Knife = { MinRange = 0, IdealRange = 4, MaxRange = 11, RetreatThreshold = 0 },
	Trowel = { MinRange = 2, IdealRange = 8, MaxRange = 18, RetreatThreshold = 4 },
}

-- Projectile profiles --------------------------------------------------------
-- ProjectileSpeed is studs/second in world space. GravityScale multiplies
-- workspace.Gravity (effective gravity = worldGravity * GravityScale).
-- Hitscan weapons report math.huge speed; TimeToTarget is 0 for them.
-- MinLeadDistance: do not bother leading targets closer than this.
-- MaxLifetime: seconds before the projectile is despawned / ignored by dodge scans.

local HITSCAN_SPEED = math.huge

AI_Config.ProjectileProfiles = {
	AssaultRifle = { Class = "Gun", Hitscan = false, ProjectileSpeed = 920, GravityScale = 0.28, MinLeadDistance = 12, MaxLifetime = 2.5 },
	BurstRifle = { Class = "Gun", Hitscan = false, ProjectileSpeed = 980, GravityScale = 0.22, MinLeadDistance = 16, MaxLifetime = 2.5 },
	Sniper = { Class = "Gun", Hitscan = false, ProjectileSpeed = 1500, GravityScale = 0.12, MinLeadDistance = 35, MaxLifetime = 2.5 },
	Bow = { Class = "Projectile", Hitscan = false, ProjectileSpeed = 300, GravityScale = 1.0, MinLeadDistance = 10, MaxLifetime = 5.0 },
	Crossbow = { Class = "Projectile", Hitscan = false, ProjectileSpeed = 560, GravityScale = 0.5, MinLeadDistance = 12, MaxLifetime = 4.0 },
	Shotgun = { Class = "Gun", Hitscan = false, ProjectileSpeed = 780, GravityScale = 0.35, MinLeadDistance = 8, MaxLifetime = 1.2 },
	Shorty = { Class = "Gun", Hitscan = false, ProjectileSpeed = 720, GravityScale = 0.4, MinLeadDistance = 6, MaxLifetime = 1.0 },
	RPG = { Class = "Explosive", Hitscan = false, ProjectileSpeed = 190, GravityScale = 0.0, MinLeadDistance = 6, MaxLifetime = 6.0 },
	GrenadeLauncher = { Class = "Explosive", Hitscan = false, ProjectileSpeed = 165, GravityScale = 1.0, MinLeadDistance = 8, MaxLifetime = 5.0 },
	Minigun = { Class = "Gun", Hitscan = false, ProjectileSpeed = 850, GravityScale = 0.25, MinLeadDistance = 10, MaxLifetime = 2.5 },
	Flamethrower = { Class = "Stream", Hitscan = false, ProjectileSpeed = 110, GravityScale = 0.0, MinLeadDistance = 0, MaxLifetime = 0.28 },
	EnergyRifle = { Class = "Gun", Hitscan = true, ProjectileSpeed = HITSCAN_SPEED, GravityScale = 0.0, MinLeadDistance = 0, MaxLifetime = 0.8 },
	Revolver = { Class = "Gun", Hitscan = false, ProjectileSpeed = 1080, GravityScale = 0.15, MinLeadDistance = 6, MaxLifetime = 2.0 },
	Handgun = { Class = "Gun", Hitscan = false, ProjectileSpeed = 980, GravityScale = 0.18, MinLeadDistance = 6, MaxLifetime = 2.0 },
	Exogun = { Class = "Gun", Hitscan = false, ProjectileSpeed = 900, GravityScale = 0.2, MinLeadDistance = 8, MaxLifetime = 2.5 },
	Uzi = { Class = "Gun", Hitscan = false, ProjectileSpeed = 860, GravityScale = 0.22, MinLeadDistance = 5, MaxLifetime = 2.0 },
	Daggers = { Class = "Thrown", Hitscan = false, ProjectileSpeed = 240, GravityScale = 0.9, MinLeadDistance = 4, MaxLifetime = 3.0 },
	Slingshot = { Class = "Projectile", Hitscan = false, ProjectileSpeed = 380, GravityScale = 0.75, MinLeadDistance = 5, MaxLifetime = 3.0 },
	Katana = { Class = "Melee", Hitscan = false, ProjectileSpeed = 0, GravityScale = 0.0, MinLeadDistance = 0, MaxLifetime = 0 },
	Scythe = { Class = "Melee", Hitscan = false, ProjectileSpeed = 0, GravityScale = 0.0, MinLeadDistance = 0, MaxLifetime = 0 },
	Chainsaw = { Class = "Melee", Hitscan = false, ProjectileSpeed = 0, GravityScale = 0.0, MinLeadDistance = 0, MaxLifetime = 0 },
	BattleAxe = { Class = "Melee", Hitscan = false, ProjectileSpeed = 0, GravityScale = 0.0, MinLeadDistance = 0, MaxLifetime = 0 },
	Fists = { Class = "Melee", Hitscan = false, ProjectileSpeed = 0, GravityScale = 0.0, MinLeadDistance = 0, MaxLifetime = 0 },
	Knife = { Class = "Melee", Hitscan = false, ProjectileSpeed = 0, GravityScale = 0.0, MinLeadDistance = 0, MaxLifetime = 0 },
	Trowel = { Class = "Melee", Hitscan = false, ProjectileSpeed = 0, GravityScale = 0.0, MinLeadDistance = 0, MaxLifetime = 0 },
}

-- Map tactical profiles -------------------------------------------------------
-- VerticalityWeight (0..1): pull toward ramps, catwalks, ledges and high ground.
-- FlankRadius (studs): preferred off-angle distance when routing around a target.
-- JigglePeekFrequency (peeks/sec): how often the AI attempts corner jiggle peeks.
-- SlidePushAggression (0..1): willingness to spend slides/bhops to close or cross.
-- CoverDensity (0..1): estimated availability of usable hard cover nearby.
-- SightlineLength (studs): typical clear lane length; inflates open-lane danger.
-- CloseQuartersWeight (0..1): favors shotguns/SMGs/melee and wide spread avoidance.

AI_Config.MapProfiles = {
	Arena = {
		VerticalityWeight = 0.55,
		FlankRadius = 38,
		JigglePeekFrequency = 1.4,
		SlidePushAggression = 0.8,
		CoverDensity = 0.65,
		SightlineLength = 70,
		CloseQuartersWeight = 0.45,
	},
	Construction = {
		VerticalityWeight = 0.85,
		FlankRadius = 44,
		JigglePeekFrequency = 1.1,
		SlidePushAggression = 0.85,
		CoverDensity = 0.5,
		SightlineLength = 85,
		CloseQuartersWeight = 0.4,
	},
	Crossroads = {
		VerticalityWeight = 0.4,
		FlankRadius = 48,
		JigglePeekFrequency = 1.25,
		SlidePushAggression = 0.72,
		CoverDensity = 0.35,
		SightlineLength = 110,
		CloseQuartersWeight = 0.3,
	},
	Backrooms = {
		VerticalityWeight = 0.1,
		FlankRadius = 22,
		JigglePeekFrequency = 1.8,
		SlidePushAggression = 0.55,
		CoverDensity = 0.7,
		SightlineLength = 28,
		CloseQuartersWeight = 0.9,
	},
	Docks = {
		VerticalityWeight = 0.5,
		FlankRadius = 40,
		JigglePeekFrequency = 1.0,
		SlidePushAggression = 0.65,
		CoverDensity = 0.6,
		SightlineLength = 90,
		CloseQuartersWeight = 0.45,
	},
	Station = {
		VerticalityWeight = 0.35,
		FlankRadius = 34,
		JigglePeekFrequency = 1.35,
		SlidePushAggression = 0.7,
		CoverDensity = 0.55,
		SightlineLength = 65,
		CloseQuartersWeight = 0.6,
	},
	Splash = {
		VerticalityWeight = 0.3,
		FlankRadius = 30,
		JigglePeekFrequency = 1.5,
		SlidePushAggression = 0.75,
		CoverDensity = 0.45,
		SightlineLength = 55,
		CloseQuartersWeight = 0.7,
	},
	ShootingRange = {
		VerticalityWeight = 0.05,
		FlankRadius = 18,
		JigglePeekFrequency = 0.6,
		SlidePushAggression = 0.25,
		CoverDensity = 0.25,
		SightlineLength = 140,
		CloseQuartersWeight = 0.1,
	},
	Default = {
		VerticalityWeight = 0.45,
		FlankRadius = 36,
		JigglePeekFrequency = 1.25,
		SlidePushAggression = 0.7,
		CoverDensity = 0.5,
		SightlineLength = 80,
		CloseQuartersWeight = 0.45,
	},
}

AI_Config.MapOrder = {
	"Arena",
	"Construction",
	"Crossroads",
	"Backrooms",
	"Docks",
	"Station",
	"Splash",
	"ShootingRange",
	"Default",
}

-- Utility definitions ---------------------------------------------------------

AI_Config.Utilities = {
	FragGrenade = { FuseTime = 2.6, BlastRadius = 24, MaxDamage = 125, ThrowVelocity = 70, LineOfSightBlocked = false },
	Molotov = { FuseTime = 0.0, BlastRadius = 16, MaxDamage = 18, Duration = 5.0, ThrowVelocity = 62, LineOfSightBlocked = true },
	SmokeGrenade = { FuseTime = 1.0, BlastRadius = 22, Duration = 12.0, ThrowVelocity = 60 },
	Flashbang = { FuseTime = 1.5, BlastRadius = 32, VisionHalfAngleDeg = 55, ThrowVelocity = 64 },
	Satchel = { FuseTime = 4.0, BlastRadius = 26, MaxDamage = 150, ThrowVelocity = 45, LineOfSightBlocked = false },
	SubspaceTripmine = { TriggerRadius = 8, BlastRadius = 20, ArmDelay = 0.6, MaxDamage = 140, LineOfSightBlocked = false },
	Medkit = { UseTime = 2.2, HealAmount = 100 },
	WarHorn = { UseTime = 1.2, BuffDuration = 6.0 },
}

AI_Config.UtilityOrder = {
	"FragGrenade",
	"Molotov",
	"SmokeGrenade",
	"Flashbang",
	"Satchel",
	"SubspaceTripmine",
	"Medkit",
	"WarHorn",
}

-- Shared tuning constants for later phases ------------------------------------

AI_Config.Tuning = {
	-- Perception (Phase 2)
	MaxSightDistance = 300,
	LoSBones = { "Head", "UpperTorso", "LowerTorso", "LeftFoot", "RightFoot" },
	HeadGlitchVisiblePercent = 0.2,
	FlinchLaserAngleDeg = 8,
	RearKnifeSensorRadius = 18,
	KnifeRearConeHalfAngleDeg = 60,
	HazardScanRadius = 45,
	SmokeScanRadius = 45,
	SniperProjectileScanRadius = 35,
	TripmineCorridorLength = 28,
	TripmineSafeDistance = 18,
	CoverRingRadii = { 12, 24 },
	CoverRingSamples = 16,
	CoverHeadOffset = Vector3.new(0, 3.5, 0),
	CoverScoreHardCover = 50,
	CoverScoreHighGround = 30,
	CoverScoreHazardPenalty = -100,
	CoverScoreOpenSniperPenalty = -40,
	CoverHighGroundDelta = 4,
	CoverReacquireInterval = 0.5,

	-- Movement (Phase 3)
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

	-- Counters (Phase 4)
	ShotgunRangeGate = 32,
	ShotgunPreAimDistance = 20,
	KatanaSafeMinSpacing = 22,
	KatanaSafeMaxSpacing = 30,
	KatanaDeflectRearmDelay = 0.10,
	MinigunSustainedFireWindow = 2.5,
	RocketDodgeRadius = 35,
	UziPreferredMinRange = 30,
	UziPreferredMaxRange = 50,
	KnifeOverrideAimTime = 0.35,
	FlashVisionHalfAngleDeg = 55,
	FlashFlickTime = 0.35,
	FlushCoverMinTime = 2.2,
	FlushCoverMaxRange = 65,
	SmokeDeployHealthPercent = 0.6,
	MedkitHealthPercent = 0.38,
	MedkitEnemyClearRadius = 25,

	-- Tactical state machine (Phase 5)
	DecisionInterval = 0.10,
	MapTelemetryInterval = 0.5,
	StatePriorities = {
		EvadeHazard = 100,
		TacticalRetreatAndReset = 85,
		FinishLowHP = 80,
		HighGroundControl = 70,
		EngageAndCounter = 65,
		FlankAndPinch = 60,
		Idle = 0,
	},
	Hysteresis = {
		EvadeHazard = 0.15,
		TacticalRetreatAndReset = 0.45,
		FinishLowHP = 0.4,
		HighGroundControl = 0.5,
		EngageAndCounter = 0.25,
		FlankAndPinch = 0.6,
		Idle = 0.2,
	},
	EvadeHazardHoldTime = 0.25,
	RetreatHealthPercent = 0.35,
	ReengageHealthPercent = 0.65,
	FinishLowHPPercent = 0.25,
	FlankLoSBreakTime = 2.0,
	HighGroundElevationDelta = 6,
	StuckRecoveryInterval = 0.5,
	StuckMoveDistanceThreshold = 1.5,
	StuckRecoveryAttempts = 3,
	FiringConeFallbackDeg = 4,
}

-- Lookup helpers ---------------------------------------------------------------

local function normalizeKey(name)
	if type(name) ~= "string" then
		return nil
	end
	return string.gsub(string.lower(name), "[^%w]", "")
end

local WEAPON_LOOKUP = {}
for _, canonical in ipairs(AI_Config.WeaponOrder) do
	WEAPON_LOOKUP[normalizeKey(canonical)] = canonical
end

local WEAPON_ALIASES = {
	assault = "AssaultRifle",
	ar = "AssaultRifle",
	burst = "BurstRifle",
	burstrifle = "BurstRifle",
	sniperrifle = "Sniper",
	sniper = "Sniper",
	bow = "Bow",
	crossbow = "Crossbow",
	shotgun = "Shotgun",
	shorty = "Shorty",
	shotgunpistol = "Shorty",
	rocketlauncher = "RPG",
	rpg7 = "RPG",
	grenadelauncher = "GrenadeLauncher",
	gl = "GrenadeLauncher",
	minigun = "Minigun",
	flamethrower = "Flamethrower",
	flamer = "Flamethrower",
	energyrifle = "EnergyRifle",
	energy = "EnergyRifle",
	revolver = "Revolver",
	handgun = "Handgun",
	pistol = "Handgun",
	exogun = "Exogun",
	exo = "Exogun",
	uzi = "Uzi",
	dualpistols = "Uzi",
	dualis = "Uzi",
	smg = "Uzi",
	daggers = "Daggers",
	dagger = "Daggers",
	throwingdaggers = "Daggers",
	slingshot = "Slingshot",
	katana = "Katana",
	scythe = "Scythe",
	chainsaw = "Chainsaw",
	battleaxe = "BattleAxe",
	axe = "BattleAxe",
	fists = "Fists",
	fist = "Fists",
	knife = "Knife",
	trowel = "Trowel",
}
for alias, canonical in pairs(WEAPON_ALIASES) do
	WEAPON_LOOKUP[normalizeKey(alias)] = canonical
end

local UTILITY_LOOKUP = {}
for _, canonical in ipairs(AI_Config.UtilityOrder) do
	UTILITY_LOOKUP[normalizeKey(canonical)] = canonical
end

local UTILITY_ALIASES = {
	frag = "FragGrenade",
	grenade = "FragGrenade",
	nade = "FragGrenade",
	molotov = "Molotov",
	molotovcocktail = "Molotov",
	smoke = "SmokeGrenade",
	smokegrenade = "SmokeGrenade",
	flash = "Flashbang",
	flashbang = "Flashbang",
	flashgrenade = "Flashbang",
	satchel = "Satchel",
	satchelcharge = "Satchel",
	c4 = "Satchel",
	tripmine = "SubspaceTripmine",
	subspace = "SubspaceTripmine",
	subspacetripmine = "SubspaceTripmine",
	medkit = "Medkit",
	medic = "Medkit",
	healthkit = "Medkit",
	warhorn = "WarHorn",
	horn = "WarHorn",
}
for alias, canonical in pairs(UTILITY_ALIASES) do
	UTILITY_LOOKUP[normalizeKey(alias)] = canonical
end

local MAP_LOOKUP = {}
for _, canonical in ipairs(AI_Config.MapOrder) do
	MAP_LOOKUP[normalizeKey(canonical)] = canonical
end

function AI_Config.ResolveWeapon(name)
	local key = normalizeKey(name)
	if not key then
		return nil
	end
	return WEAPON_LOOKUP[key]
end

function AI_Config.ResolveUtility(name)
	local key = normalizeKey(name)
	if not key then
		return nil
	end
	return UTILITY_LOOKUP[key]
end

function AI_Config.ResolveItem(name)
	return AI_Config.ResolveWeapon(name) or AI_Config.ResolveUtility(name)
end

function AI_Config.ResolveDifficulty(name)
	return AI_Config.DifficultyAliases[normalizeKey(name) or ""]
end

function AI_Config.ResolveMapName(mapName)
	local key = normalizeKey(mapName)
	if not key or key == "" then
		return "Default"
	end
	if MAP_LOOKUP[key] then
		return MAP_LOOKUP[key]
	end
	for _, canonical in ipairs(AI_Config.MapOrder) do
		if canonical ~= "Default" and string.find(key, normalizeKey(canonical), 1, true) then
			return canonical
		end
	end
	return "Default"
end

function AI_Config.GetMapProfile(mapName)
	return AI_Config.MapProfiles[AI_Config.ResolveMapName(mapName)]
end

function AI_Config.GetEngagementRange(weaponName)
	local canonical = AI_Config.ResolveWeapon(weaponName)
	if not canonical then
		return nil
	end
	return AI_Config.EngagementRanges[canonical]
end

function AI_Config.GetProjectileProfile(weaponName)
	local canonical = AI_Config.ResolveWeapon(weaponName)
	if not canonical then
		return nil
	end
	return AI_Config.ProjectileProfiles[canonical]
end

function AI_Config.IsMeleeWeapon(weaponName)
	local profile = AI_Config.GetProjectileProfile(weaponName)
	return profile ~= nil and profile.Class == "Melee"
end

function AI_Config.GetEffectiveGravity(weaponName, worldGravity)
	local profile = AI_Config.GetProjectileProfile(weaponName)
	if not profile then
		return 0
	end
	local gravity = tonumber(worldGravity) or 196.2
	return gravity * profile.GravityScale
end

-- Base TimeToTarget rule: Distance / ProjectileSpeed. Hitscan and zero-speed
-- (melee) profiles return 0, never NaN.
function AI_Config.GetTimeToTarget(weaponName, distance)
	local profile = AI_Config.GetProjectileProfile(weaponName)
	if not profile then
		return 0
	end
	local d = tonumber(distance) or 0
	if d <= 0 or profile.Hitscan or profile.ProjectileSpeed <= 0 then
		return 0
	end
	local speed = profile.ProjectileSpeed
	if speed == math.huge then
		return 0
	end
	return d / speed
end

-- Settings resolution ----------------------------------------------------------

local ATTRIBUTE_SET = {}
for _, name in ipairs(AI_Config.AttributeNames) do
	ATTRIBUTE_SET[name] = true
end

local function shallowCopy(source)
	local out = {}
	for key, value in pairs(source) do
		out[key] = value
	end
	return out
end

local function isFiniteNumber(value)
	return type(value) == "number" and value == value and value ~= math.huge and value ~= -math.huge
end

local function readRawAttributes(model)
	if model == nil then
		return {}
	end
	local ok, attrs = pcall(function()
		return model:GetAttributes()
	end)
	if ok and type(attrs) == "table" then
		return attrs
	end
	local out = {}
	for _, name in ipairs(AI_Config.AttributeNames) do
		local okValue, value = pcall(function()
			return model:GetAttribute(name)
		end)
		if okValue and value ~= nil then
			out[name] = value
		end
	end
	return out
end

function AI_Config.GetPreset(difficultyName)
	local canonical = AI_Config.ResolveDifficulty(tostring(difficultyName or ""))
	if not canonical then
		canonical = "Pro"
	end
	return AI_Config.DifficultyPresets[canonical], canonical
end

-- Pure merge: Defaults < active preset < explicit Attributes. Invalid attribute
-- values are ignored rather than corrupting the AI's tuning.
function AI_Config.MergeSettings(rawAttributes)
	local raw = type(rawAttributes) == "table" and rawAttributes or {}
	local preset, presetName = AI_Config.GetPreset(raw.Difficulty)

	local settings = {}
	for _, name in ipairs(AI_Config.AttributeNames) do
		settings[name] = AI_Config.Defaults[name]
	end
	for name, value in pairs(preset.Attributes) do
		settings[name] = value
	end
	settings.Difficulty = presetName
	settings.PresetName = presetName
	settings.Tuning = shallowCopy(preset.Tuning)

	for name, bounds in pairs(NUMERIC_BOUNDS) do
		local value = tonumber(raw[name])
		if isFiniteNumber(value) then
			settings[name] = AI_Config.Clamp(value, bounds[1], bounds[2])
		end
	end

	local primary = AI_Config.ResolveWeapon(raw.CurrentPrimary)
	if primary then
		settings.CurrentPrimary = primary
	end
	local secondary = AI_Config.ResolveWeapon(raw.CurrentSecondary)
	if secondary then
		settings.CurrentSecondary = secondary
	end
	local melee = AI_Config.ResolveWeapon(raw.CurrentMelee)
	if melee then
		settings.CurrentMelee = melee
	end
	local utility = AI_Config.ResolveItem(raw.CurrentUtility)
	if utility then
		settings.CurrentUtility = utility
	end
	if type(raw.ShowAIDebug) == "boolean" then
		settings.ShowAIDebug = raw.ShowAIDebug
	end
	return settings
end

function AI_Config.ReadSettings(model)
	return AI_Config.MergeSettings(readRawAttributes(model))
end

-- Switches the Model onto a Difficulty preset by writing the Difficulty
-- attribute. Numeric attributes on the Model still override the preset in
-- ReadSettings; pass clearOverrides = true to remove those overrides first.
function AI_Config.ApplyDifficulty(model, difficultyName, clearOverrides)
	assert(model ~= nil, "AI_Config.ApplyDifficulty: model is required")
	local _, canonical = AI_Config.GetPreset(difficultyName)
	if clearOverrides then
		for name in pairs(NUMERIC_BOUNDS) do
			model:SetAttribute(name, nil)
		end
	end
	model:SetAttribute("Difficulty", canonical)
	return AI_Config.ReadSettings(model)
end

-- Live binder. Attribute edits on the Model are picked up immediately and
-- pushed to onChange(settings, changedAttributeName).
function AI_Config.Bind(model, onChange)
	assert(model ~= nil, "AI_Config.Bind: model is required")
	local signal = model.AttributeChanged
	assert(signal ~= nil and type(signal.Connect) == "function", "AI_Config.Bind: model must be a Roblox Instance")

	local controller = {
		Connected = true,
		Model = model,
		Settings = AI_Config.ReadSettings(model),
	}

	local function refresh(changedName)
		if not controller.Connected then
			return controller.Settings
		end
		controller.Settings = AI_Config.ReadSettings(model)
		if type(onChange) == "function" then
			local ok, err = pcall(onChange, controller.Settings, changedName)
			if not ok then
				if warn then
					warn("[AI_Config] attribute listener failed: " .. tostring(err))
				else
					print("[AI_Config] attribute listener failed: " .. tostring(err))
				end
			end
		end
		return controller.Settings
	end

	local connection = signal:Connect(function(changedName)
		if ATTRIBUTE_SET[changedName] then
			refresh(changedName)
		end
	end)

	controller.Connection = connection
	controller.Refresh = function()
		return refresh(nil)
	end
	controller.Destroy = function()
		if not controller.Connected then
			return
		end
		controller.Connected = false
		connection:Disconnect()
		controller.Connection = nil
		controller.Model = nil
	end
	controller.Disconnect = controller.Destroy
	return controller
end

return AI_Config

