--[[
	AI_MathAndPhysics.lua
	RivalsProAI - Phase 1: Maid cleanup, math helpers, aim/angle helpers,
	velocity prediction, ballistic solvers, projectile kinematics and humanized noise.

	Place in: ServerScriptService.RivalsProAI.AI_MathAndPhysics (ModuleScript)
	Requires: script.Parent.AI_Config
]]

local AI_Config = require(script.Parent.AI_Config)

local AI_MathAndPhysics = {}

AI_MathAndPhysics.Version = "1.0.0"

local EPSILON = 1e-6
local GRAVITY_FALLBACK = 196.2
local AIM_TRACKING_GAIN = 20
local UP_VECTOR = Vector3.new(0, 1, 0)
local DOWN_VECTOR = Vector3.new(0, -1, 0)
local FORWARD_FALLBACK = Vector3.new(0, 0, -1)

AI_MathAndPhysics.Epsilon = EPSILON
AI_MathAndPhysics.AimTrackingGain = AIM_TRACKING_GAIN

local typeofValue = typeof or type

-- Maid ------------------------------------------------------------------------

local Maid = {}
Maid.__index = Maid

function Maid.new(name)
	return setmetatable({
		Name = name or "Maid",
		_tasks = {},
		_keys = {},
		_cleaning = false,
		_destroyed = false,
	}, Maid)
end

local function reportMaidError(name, err)
	local message = string.format("[%s] cleanup error: %s", name, tostring(err))
	if warn then
		warn(message)
	else
		print(message)
	end
end

local function destroyTask(item)
	local kind = typeofValue(item)
	if kind == "Instance" then
		item:Destroy()
	elseif kind == "RBXScriptConnection" then
		item:Disconnect()
	elseif type(item) == "function" then
		item()
	elseif type(item) == "thread" then
		if task and task.cancel then
			task.cancel(item)
		elseif coroutine.close then
			coroutine.close(item)
		end
	elseif type(item) == "table" then
		if type(item.Destroy) == "function" then
			item:Destroy()
		elseif type(item.Disconnect) == "function" then
			item:Disconnect()
		elseif type(item.destroy) == "function" then
			item:destroy()
		elseif type(item.disconnect) == "function" then
			item:disconnect()
		else
			error("unsupported table task (no Destroy/Disconnect method)")
		end
	else
		error("unsupported task type: " .. kind)
	end
end

function Maid:_destroyEntry(entry)
	local ok, err = pcall(destroyTask, entry.Task)
	if not ok then
		reportMaidError(self.Name, err)
	end
end

function Maid:_removeEntry(entry)
	for index = #self._tasks, 1, -1 do
		if self._tasks[index] == entry then
			table.remove(self._tasks, index)
			break
		end
	end
	if entry.Key ~= nil and self._keys[entry.Key] == entry then
		self._keys[entry.Key] = nil
	end
end

-- Add(item, key?): item may be an Instance, RBXScriptConnection, function,
-- thread, thread/task handle, or table with Destroy/Disconnect. Supplying a
-- key replaces and cleans the previous task stored under that key.
function Maid:Add(item, key)
	assert(not self._destroyed, "Maid:Add: maid has been destroyed")
	assert(not self._cleaning, "Maid:Add: cannot add while cleaning")
	assert(item ~= nil, "Maid:Add: task is nil")
	if key ~= nil then
		local previous = self._keys[key]
		if previous ~= nil then
			self:_removeEntry(previous)
			self:_destroyEntry(previous)
		end
	end
	local entry = { Task = item, Key = key }
	table.insert(self._tasks, entry)
	if key ~= nil then
		self._keys[key] = entry
	end
	return item
end

Maid.Give = Maid.Add

function Maid:AddMany(items)
	for _, item in ipairs(items) do
		self:Add(item)
	end
	return self
end

function Maid:Get(key)
	local entry = self._keys[key]
	if entry then
		return entry.Task
	end
	return nil
end

function Maid:Has(key)
	return self._keys[key] ~= nil
end

function Maid:Remove(key)
	local entry = self._keys[key]
	if not entry then
		return nil
	end
	self:_removeEntry(entry)
	self:_destroyEntry(entry)
	return entry.Task
end

function Maid:Count()
	return #self._tasks
end

-- Run every stored cleanup in reverse insertion order, then clear the maid.
-- Errors in one task are reported and do not stop the rest of the sweep.
function Maid:Cleanup()
	if self._cleaning or self._destroyed then
		return 0
	end
	self._cleaning = true
	local cleaned = 0
	for index = #self._tasks, 1, -1 do
		local entry = self._tasks[index]
		self._tasks[index] = nil
		if entry.Key ~= nil and self._keys[entry.Key] == entry then
			self._keys[entry.Key] = nil
		end
		self:_destroyEntry(entry)
		cleaned += 1
	end
	self._keys = {}
	self._cleaning = false
	return cleaned
end

Maid.DoCleaning = Maid.Cleanup

function Maid:Destroy()
	if self._destroyed then
		return 0
	end
	local cleaned = self:Cleanup()
	self._destroyed = true
	return cleaned
end

Maid.Disconnect = Maid.Destroy

function Maid:IsDestroyed()
	return self._destroyed
end

AI_MathAndPhysics.Maid = Maid
AI_MathAndPhysics.newMaid = Maid.new

-- Scalar helpers ----------------------------------------------------------------

function AI_MathAndPhysics.Clamp(value, minValue, maxValue)
	if value < minValue then
		return minValue
	elseif value > maxValue then
		return maxValue
	end
	return value
end

function AI_MathAndPhysics.Lerp(a, b, alpha)
	return a + (b - a) * alpha
end

function AI_MathAndPhysics.InverseLerp(a, b, value)
	if a == b then
		return 0
	end
	return (value - a) / (b - a)
end

function AI_MathAndPhysics.SmoothStep(edge0, edge1, value)
	if edge0 == edge1 then
		return value >= edge1 and 1 or 0
	end
	local t = AI_MathAndPhysics.Clamp((value - edge0) / (edge1 - edge0), 0, 1)
	return t * t * (3 - 2 * t)
end

-- Frame-rate independent exponential response. rate is 1/seconds.
function AI_MathAndPhysics.DampAlpha(rate, dt)
	if rate <= 0 or dt <= 0 then
		return 0
	end
	return 1 - math.exp(-rate * dt)
end

function AI_MathAndPhysics.Damp(current, target, rate, dt)
	return current + (target - current) * AI_MathAndPhysics.DampAlpha(rate, dt)
end

function AI_MathAndPhysics.Approach(current, target, maxDelta)
	if current < target then
		return math.min(current + maxDelta, target)
	elseif current > target then
		return math.max(current - maxDelta, target)
	end
	return target
end

-- Wraps an angle in radians to (-pi, pi].
function AI_MathAndPhysics.WrapAngle(angle)
	angle = math.fmod(angle + math.pi, 2 * math.pi)
	if angle <= 0 then
		angle += 2 * math.pi
	end
	return angle - math.pi
end

function AI_MathAndPhysics.AngleDelta(fromAngle, toAngle)
	return AI_MathAndPhysics.WrapAngle(toAngle - fromAngle)
end

function AI_MathAndPhysics.DampAngle(currentAngle, targetAngle, rate, dt)
	local alpha = AI_MathAndPhysics.DampAlpha(rate, dt)
	return AI_MathAndPhysics.WrapAngle(currentAngle + AI_MathAndPhysics.AngleDelta(currentAngle, targetAngle) * alpha)
end

-- Vector helpers -----------------------------------------------------------------

function AI_MathAndPhysics.IsFiniteNumber(value)
	return type(value) == "number" and value == value and value ~= math.huge and value ~= -math.huge
end

function AI_MathAndPhysics.SafeUnit(vector, fallback)
	if vector == nil then
		return fallback or FORWARD_FALLBACK
	end
	local magnitude = vector.Magnitude
	if magnitude > EPSILON then
		return vector / magnitude
	end
	return fallback or FORWARD_FALLBACK
end

function AI_MathAndPhysics.Flatten(vector)
	return Vector3.new(vector.X, 0, vector.Z)
end

function AI_MathAndPhysics.HorizontalMagnitude(vector)
	return math.sqrt(vector.X * vector.X + vector.Z * vector.Z)
end

function AI_MathAndPhysics.HorizontalDistance(a, b)
	local dx = b.X - a.X
	local dz = b.Z - a.Z
	return math.sqrt(dx * dx + dz * dz)
end

function AI_MathAndPhysics.HorizontalDirection(fromPosition, toPosition, fallback)
	local delta = Vector3.new(toPosition.X - fromPosition.X, 0, toPosition.Z - fromPosition.Z)
	return AI_MathAndPhysics.SafeUnit(delta, fallback or FORWARD_FALLBACK)
end

-- Right-hand vector of a horizontal direction (LookVector:Cross(Up)).
function AI_MathAndPhysics.HorizontalRight(direction)
	local flat = AI_MathAndPhysics.SafeUnit(AI_MathAndPhysics.Flatten(direction), FORWARD_FALLBACK)
	return Vector3.new(-flat.Z, 0, flat.X)
end

function AI_MathAndPhysics.RotateAroundY(vector, radians)
	local cosValue = math.cos(radians)
	local sinValue = math.sin(radians)
	return Vector3.new(
		vector.X * cosValue + vector.Z * sinValue,
		vector.Y,
		-vector.X * sinValue + vector.Z * cosValue
	)
end

-- Lateral axis for 3D dodging (Scythe vertical dashes included). Falls back to
-- world X when the direction itself is straight up/down.
function AI_MathAndPhysics.LateralRight(direction, upReference)
	local dir = AI_MathAndPhysics.SafeUnit(direction, FORWARD_FALLBACK)
	if math.abs(dir.Y) > 0.999 then
		return Vector3.new(1, 0, 0)
	end
	local up = upReference or UP_VECTOR
	local right = dir:Cross(up)
	if right.Magnitude <= EPSILON then
		right = dir:Cross(Vector3.new(1, 0, 0))
		if right.Magnitude <= EPSILON then
			return Vector3.new(1, 0, 0)
		end
	end
	return right.Unit
end

-- Any unit vector perpendicular to input (for uneven blast escape options).
function AI_MathAndPhysics.PerpendicularVector(direction)
	local dir = AI_MathAndPhysics.SafeUnit(direction, FORWARD_FALLBACK)
	local axis = Vector3.new(1, 0, 0)
	if math.abs(dir.X) > 0.9 then
		axis = Vector3.new(0, 0, 1)
	end
	return AI_MathAndPhysics.SafeUnit(dir:Cross(axis), Vector3.new(1, 0, 0))
end

-- Angle & CFrame helpers -----------------------------------------------------------

function AI_MathAndPhysics.DirectionFromYawPitch(yaw, pitch)
	local cosPitch = math.cos(pitch)
	return Vector3.new(-math.sin(yaw) * cosPitch, math.sin(pitch), -math.cos(yaw) * cosPitch)
end

-- Returns yaw, pitch in radians for a direction (Roblox LookVector convention:
-- forward is -Z, positive pitch looks up).
function AI_MathAndPhysics.YawPitchFromDirection(direction)
	local dir = AI_MathAndPhysics.SafeUnit(direction, FORWARD_FALLBACK)
	local yaw = math.atan2(-dir.X, -dir.Z)
	if math.abs(dir.X) <= EPSILON and math.abs(dir.Z) <= EPSILON then
		yaw = 0
	end
	local pitch = math.asin(AI_MathAndPhysics.Clamp(dir.Y, -1, 1))
	return yaw, pitch
end

function AI_MathAndPhysics.YawFromDirection(direction, fallback)
	local flat = AI_MathAndPhysics.Flatten(direction)
	if flat.Magnitude <= EPSILON then
		flat = AI_MathAndPhysics.Flatten(fallback or FORWARD_FALLBACK)
		if flat.Magnitude <= EPSILON then
			flat = FORWARD_FALLBACK
		end
	end
	return math.atan2(-flat.X, -flat.Z)
end

function AI_MathAndPhysics.CFrameFromYawPitch(position, yaw, pitch)
	return CFrame.new(position) * CFrame.fromEulerAnglesYXZ(pitch, yaw, 0)
end

-- Full-3D look CFrame with a safe up-vector for vertical aims.
function AI_MathAndPhysics.LookCFrame(origin, direction, upOverride)
	local dir = AI_MathAndPhysics.SafeUnit(direction, FORWARD_FALLBACK)
	if upOverride ~= nil then
		if math.abs(dir:Dot(AI_MathAndPhysics.SafeUnit(upOverride, UP_VECTOR))) > 0.999 then
			local alt = math.abs(dir:Cross(Vector3.new(1, 0, 0)).Magnitude) > 0.1 and Vector3.new(1, 0, 0) or FORWARD_FALLBACK
			return CFrame.lookAt(origin, origin + dir, alt)
		end
		return CFrame.lookAt(origin, origin + dir, upOverride)
	end
	if math.abs(dir.Y) > 0.999 then
		return CFrame.lookAt(origin, origin + dir, FORWARD_FALLBACK)
	end
	return CFrame.lookAt(origin, origin + dir, UP_VECTOR)
end

-- Y-locked aiming CFrame: keeps the look level and preserves origin height.
function AI_MathAndPhysics.YawLockedCFrame(origin, targetPosition, fallbackDirection)
	local horizontal = AI_MathAndPhysics.Flatten(targetPosition - origin)
	if horizontal.Magnitude <= EPSILON then
		horizontal = AI_MathAndPhysics.Flatten(fallbackDirection or FORWARD_FALLBACK)
		if horizontal.Magnitude <= EPSILON then
			horizontal = FORWARD_FALLBACK
		end
	end
	return CFrame.lookAt(origin, origin + horizontal.Unit, UP_VECTOR)
end

function AI_MathAndPhysics.AngleBetween(a, b)
	if a.Magnitude <= EPSILON or b.Magnitude <= EPSILON then
		return 0
	end
	local dot = AI_MathAndPhysics.Clamp(a.Unit:Dot(b.Unit), -1, 1)
	return math.acos(dot)
end

function AI_MathAndPhysics.AngleBetweenDegrees(a, b)
	return math.deg(AI_MathAndPhysics.AngleBetween(a, b))
end

function AI_MathAndPhysics.SlerpDirection(fromDirection, toDirection, alpha)
	local from = AI_MathAndPhysics.SafeUnit(fromDirection, FORWARD_FALLBACK)
	local to = AI_MathAndPhysics.SafeUnit(toDirection, FORWARD_FALLBACK)
	return AI_MathAndPhysics.SafeUnit(from:Lerp(to, AI_MathAndPhysics.Clamp(alpha, 0, 1)), from)
end

function AI_MathAndPhysics.DampCFrame(current, target, rate, dt)
	return current:Lerp(target, AI_MathAndPhysics.DampAlpha(rate, dt))
end

-- AimTrackingSpeed from AI_Config (0.05..1.0) mapped to a responsive frame-rate
-- independent CFrame lerp. Higher values track faster.
function AI_MathAndPhysics.AimCFrame(current, target, trackingSpeed, dt)
	local rate = math.max(tonumber(trackingSpeed) or 0.28, 0) * AIM_TRACKING_GAIN
	return current:Lerp(target, AI_MathAndPhysics.DampAlpha(rate, dt))
end

-- Angular-speed-limited aim step; prevents instant aimbot snaps.
function AI_MathAndPhysics.LimitCFrameStep(current, target, maxRadiansPerSecond, dt)
	local currentLook = current.LookVector
	local targetLook = target.LookVector
	local angle = AI_MathAndPhysics.AngleBetween(currentLook, targetLook)
	local maxStep = math.max(maxRadiansPerSecond, 0) * math.max(dt, 0)
	if angle <= EPSILON or maxStep <= 0 then
		if maxStep <= 0 and angle > EPSILON then
			return current
		end
		return target
	end
	if angle <= maxStep then
		return target
	end
	return current:Lerp(target, maxStep / angle)
end

-- World gravity & time to target -------------------------------------------------

function AI_MathAndPhysics.GetWorldGravity()
	local ok, value = pcall(function()
		return workspace.Gravity
	end)
	if ok and AI_MathAndPhysics.IsFiniteNumber(value) and value > 0 then
		return value
	end
	return GRAVITY_FALLBACK
end

-- Base formula: TimeToTarget = Distance / ProjectileSpeed. Hitscan, melee and
-- zero/invalid speed profiles return 0 (never NaN or infinity).
function AI_MathAndPhysics.TimeToTarget(distance, projectileSpeed)
	local d = tonumber(distance) or 0
	local s = tonumber(projectileSpeed) or 0
	if d <= 0 or s <= 0 or s == math.huge or not AI_MathAndPhysics.IsFiniteNumber(s) then
		return 0
	end
	return d / s
end

function AI_MathAndPhysics.GetWeaponTimeToTarget(weaponName, distance)
	return AI_Config.GetTimeToTarget(weaponName, distance)
end

function AI_MathAndPhysics.GetWeaponGravity(weaponName, worldGravity)
	return AI_Config.GetEffectiveGravity(weaponName, worldGravity or AI_MathAndPhysics.GetWorldGravity())
end

-- Target prediction ---------------------------------------------------------------

-- position + velocity * time + 0.5 * acceleration * time^2
function AI_MathAndPhysics.PredictPosition(position, velocity, time, acceleration)
	local t = math.max(tonumber(time) or 0, 0)
	local predicted = position + (velocity or Vector3.zero) * t
	if acceleration ~= nil then
		predicted += acceleration * (0.5 * t * t)
	end
	return predicted
end

-- Exact intercept time against constant-velocity target and constant-speed
-- projectile: |r + v*t| = s*t. Returns time >= 0, or nil when the target
-- outruns the projectile (no real intercept).
function AI_MathAndPhysics.SolveLeadTime(origin, targetPos, targetVel, projectileSpeed)
	local speed = tonumber(projectileSpeed) or 0
	if speed <= 0 or speed == math.huge or not AI_MathAndPhysics.IsFiniteNumber(speed) then
		return 0
	end
	local r = targetPos - origin
	local v = targetVel or Vector3.zero
	local c = r:Dot(r)
	if c <= EPSILON * EPSILON then
		return 0
	end
	local a = v:Dot(v) - speed * speed
	local b = 2 * r:Dot(v)
	if math.abs(a) <= 1e-9 then
		if math.abs(b) <= 1e-9 then
			return nil
		end
		local t = -c / b
		if t >= 0 then
			return t
		end
		return nil
	end
	local discriminant = b * b - 4 * a * c
	if discriminant < 0 then
		return nil
	end
	local sqrtDisc = math.sqrt(discriminant)
	local t1 = (-b - sqrtDisc) / (2 * a)
	local t2 = (-b + sqrtDisc) / (2 * a)
	local best = nil
	if t1 >= 0 and t2 >= 0 then
		best = math.min(t1, t2)
	elseif t1 >= 0 then
		best = t1
	elseif t2 >= 0 then
		best = t2
	end
	return best
end

-- Returns direction, timeOfFlight, aimPoint against a constant-velocity target
-- with a flat (zero-gravity) projectile. nil when no intercept exists.
function AI_MathAndPhysics.SolveLeadDirection(origin, targetPos, targetVel, projectileSpeed)
	local speed = tonumber(projectileSpeed) or 0
	local velocity = targetVel or Vector3.zero
	if speed <= 0 or speed == math.huge then
		local direct = targetPos - origin
		if direct.Magnitude <= EPSILON then
			return nil
		end
		return direct.Unit, 0, targetPos
	end
	local t = AI_MathAndPhysics.SolveLeadTime(origin, targetPos, velocity, speed)
	if t == nil then
		return nil
	end
	local aimPoint = targetPos + velocity * t
	local delta = aimPoint - origin
	if delta.Magnitude <= EPSILON then
		return nil
	end
	return delta.Unit, t, aimPoint
end

-- Builds the lead aim point. leadPrecision (0..1) scales how much of the target's
-- velocity the AI believes in, which is what difficulty Tuning.LeadPrecision feeds.
-- Returns aimPoint, timeToTarget, direction, solved.
function AI_MathAndPhysics.ComputeLeadAimPoint(origin, targetPos, targetVel, projectileSpeed, leadPrecision)
	local speed = tonumber(projectileSpeed) or 0
	local precision = AI_MathAndPhysics.Clamp(tonumber(leadPrecision) or 1, 0, 1)
	local velocity = (targetVel or Vector3.zero) * precision
	local distance = (targetPos - origin).Magnitude
	local fallbackDirection = AI_MathAndPhysics.SafeUnit(targetPos - origin, FORWARD_FALLBACK)
	if distance <= EPSILON then
		return targetPos, 0, fallbackDirection, true
	end
	if speed <= 0 or speed == math.huge then
		return targetPos, 0, fallbackDirection, true
	end
	local direction, timeOfFlight, aimPoint = AI_MathAndPhysics.SolveLeadDirection(origin, targetPos, velocity, speed)
	if direction and aimPoint then
		return aimPoint, timeOfFlight, direction, true
	end
	local straightTime = AI_MathAndPhysics.TimeToTarget(distance, speed)
	return targetPos, straightTime, fallbackDirection, false
end

-- Ballistic solvers -----------------------------------------------------------------

-- SolveBallisticArc(origin, targetPos, projectileSpeed, gravity?, highArc?)
-- gravity is a positive magnitude in studs/s^2 and defaults to workspace.Gravity.
-- Returns a unit launch direction and time of flight, or nil when the target is
-- outside the projectile's reachable envelope at that speed and gravity.
function AI_MathAndPhysics.SolveBallisticArc(origin, targetPos, projectileSpeed, gravity, highArc)
	local speed = tonumber(projectileSpeed) or 0
	if not AI_MathAndPhysics.IsFiniteNumber(speed) or speed <= 0 then
		return nil
	end
	local g = tonumber(gravity)
	if g == nil then
		g = AI_MathAndPhysics.GetWorldGravity()
	end
	g = math.abs(g)
	local delta = targetPos - origin
	local x = AI_MathAndPhysics.HorizontalMagnitude(delta)
	local y = delta.Y
	if g <= EPSILON then
		local distance = delta.Magnitude
		if distance <= EPSILON then
			return nil
		end
		return delta / distance, distance / speed
	end
	if x <= 1e-4 then
		if y >= 0 then
			local term = speed * speed - 2 * g * y
			if term < -EPSILON then
				return nil
			end
			local root = math.sqrt(math.max(term, 0))
			local timeOfFlight = (speed - root) / g
			if highArc then
				timeOfFlight = (speed + root) / g
			end
			return UP_VECTOR, timeOfFlight
		end
		local term = speed * speed - 2 * g * y
		local timeOfFlight = (-speed + math.sqrt(math.max(term, 0))) / g
		return DOWN_VECTOR, timeOfFlight
	end
	local v2 = speed * speed
	local discriminant = v2 * v2 - g * (g * x * x + 2 * y * v2)
	if discriminant < 0 then
		return nil
	end
	local sqrtDisc = math.sqrt(discriminant)
	local tanTheta
	if highArc then
		tanTheta = (v2 + sqrtDisc) / (g * x)
	else
		tanTheta = (v2 - sqrtDisc) / (g * x)
	end
	local cosTheta = 1 / math.sqrt(1 + tanTheta * tanTheta)
	local sinTheta = tanTheta * cosTheta
	local horizontalUnit = Vector3.new(delta.X / x, 0, delta.Z / x)
	local direction = horizontalUnit * cosTheta + UP_VECTOR * sinTheta
	local timeOfFlight = x / (speed * cosTheta)
	return direction, timeOfFlight
end

-- Same solve scaled to a launch velocity magnitude. Returns velocity, timeOfFlight.
function AI_MathAndPhysics.SolveBallisticLaunchVelocity(origin, targetPos, launchSpeed, gravity, highArc)
	local direction, timeOfFlight = AI_MathAndPhysics.SolveBallisticArc(origin, targetPos, launchSpeed, gravity, highArc)
	if not direction then
		return nil
	end
	return direction * launchSpeed, timeOfFlight
end

-- Iteratively solves a gravity arc onto a moving target: predict where the
-- target will be at the arc's flight time, solve the arc there, repeat until
-- flight time stabilises. Returns nil when no arc exists.
function AI_MathAndPhysics.SolveMovingBallisticArc(origin, targetPos, targetVel, projectileSpeed, gravity, highArc, maxIterations, targetAcceleration)
	local speed = tonumber(projectileSpeed) or 0
	if not AI_MathAndPhysics.IsFiniteNumber(speed) or speed <= 0 then
		return nil
	end
	local g = tonumber(gravity)
	if g == nil then
		g = AI_MathAndPhysics.GetWorldGravity()
	end
	local velocity = targetVel or Vector3.zero
	local iterations = AI_MathAndPhysics.Clamp(math.floor(tonumber(maxIterations) or 6), 1, 16)
	local distance = (targetPos - origin).Magnitude
	local timeGuess = AI_MathAndPhysics.TimeToTarget(distance, speed)
	local bestDirection = nil
	local bestTime = timeGuess
	local bestAim = targetPos
	local usedIterations = 0
	for iteration = 1, iterations do
		usedIterations = iteration
		local aimPoint = AI_MathAndPhysics.PredictPosition(targetPos, velocity, timeGuess, targetAcceleration)
		local direction, timeOfFlight = AI_MathAndPhysics.SolveBallisticArc(origin, aimPoint, speed, g, highArc)
		if not direction then
			return nil
		end
		local deltaTime = math.abs(timeOfFlight - timeGuess)
		bestDirection = direction
		bestTime = timeOfFlight
		bestAim = aimPoint
		timeGuess = timeOfFlight
		if deltaTime <= 1e-4 then
			break
		end
	end
	bestAim = AI_MathAndPhysics.PredictPosition(targetPos, velocity, bestTime, targetAcceleration)
	local finalDirection, finalTime = AI_MathAndPhysics.SolveBallisticArc(origin, bestAim, speed, g, highArc)
	if not finalDirection then
		return nil
	end
	return {
		Direction = finalDirection,
		TimeOfFlight = finalTime,
		AimPoint = bestAim,
		ProjectileSpeed = speed,
		Gravity = g,
		HighArc = highArc == true,
		Iterations = usedIterations,
		Converged = math.abs(finalTime - bestTime) <= 1e-3,
	}
end

-- Flat (zero-gravity) moving-target intercept packaged as a solution table.
function AI_MathAndPhysics.SolveIntercept(origin, targetPos, targetVel, projectileSpeed)
	local direction, timeOfFlight, aimPoint = AI_MathAndPhysics.SolveLeadDirection(origin, targetPos, targetVel, projectileSpeed)
	if not direction then
		return nil
	end
	return {
		Direction = direction,
		TimeOfFlight = timeOfFlight,
		AimPoint = aimPoint,
		ProjectileSpeed = projectileSpeed,
	}
end

AI_MathAndPhysics.SolveMovingLinearIntercept = AI_MathAndPhysics.SolveIntercept

-- Full aim solution for a weapon profile.
-- options = {
--   WorldGravity = number?,
--   LeadPrecision = number? (0..1),
--   HighArc = boolean?,
--   MaxIterations = number?,
--   TargetAcceleration = Vector3?,
-- }
-- Solution fields:
--   Direction     unit launch/look vector (always safe to feed to LookCFrame)
--   AimPoint      world point to look at from Origin (origin + Direction * range);
--                 equals ImpactPoint for flat/hitscan shots, sits above it for arcs
--   ImpactPoint   predicted world point where projectile and target meet
--   TimeToTarget  flight time used for lead/drop
--   DropCompensation = AimPoint - ImpactPoint
-- Returns solution table, or nil + reason for unknown weapons.
function AI_MathAndPhysics.BuildAimSolution(origin, targetPos, targetVel, weaponName, options)
	local canonical = AI_Config.ResolveWeapon(weaponName)
	local profile = AI_Config.GetProjectileProfile(canonical)
	if not profile then
		return nil, "unknown weapon: " .. tostring(weaponName)
	end
	local opts = options or {}
	local worldGravity = tonumber(opts.WorldGravity) or AI_MathAndPhysics.GetWorldGravity()
	local precision = AI_MathAndPhysics.Clamp(tonumber(opts.LeadPrecision) or 1, 0, 1)
	local velocity = (targetVel or Vector3.zero) * precision
	local acceleration = opts.TargetAcceleration
	local distance = (targetPos - origin).Magnitude
	local straightTime = AI_MathAndPhysics.TimeToTarget(distance, profile.ProjectileSpeed)
	local solution = {
		Weapon = canonical,
		Origin = origin,
		TargetPosition = targetPos,
		TargetVelocity = targetVel or Vector3.zero,
		EffectiveTargetVelocity = velocity,
		ProjectileSpeed = profile.ProjectileSpeed,
		GravityScale = profile.GravityScale,
		EffectiveGravity = worldGravity * profile.GravityScale,
		IsHitscan = profile.Hitscan,
		Class = profile.Class,
		StraightLineTime = straightTime,
		TimeToTarget = straightTime,
		AimPoint = targetPos,
		ImpactPoint = targetPos,
		Direction = AI_MathAndPhysics.SafeUnit(targetPos - origin, FORWARD_FALLBACK),
		DropCompensation = Vector3.zero,
		ArcSolved = false,
		LeadSolved = false,
		HighArc = opts.HighArc == true,
	}
	if profile.Class == "Melee" or profile.ProjectileSpeed <= 0 then
		solution.TimeToTarget = 0
		solution.LeadSolved = true
		return solution
	end
	if profile.Hitscan or profile.ProjectileSpeed == math.huge then
		solution.Direction = AI_MathAndPhysics.SafeUnit(targetPos - origin, FORWARD_FALLBACK)
		solution.TimeToTarget = 0
		solution.LeadSolved = true
		return solution
	end

	local effectiveGravity = solution.EffectiveGravity
	local minLeadDistance = profile.MinLeadDistance or 0
	if distance < minLeadDistance then
		local drop = Vector3.new(0, 0.5 * effectiveGravity * straightTime * straightTime, 0)
		solution.ImpactPoint = targetPos
		solution.AimPoint = targetPos + drop
		solution.DropCompensation = drop
		solution.Direction = AI_MathAndPhysics.SafeUnit(solution.AimPoint - origin, FORWARD_FALLBACK)
		solution.TimeToTarget = straightTime
		solution.LeadSolved = true
		return solution
	end

	if effectiveGravity > EPSILON then
		local arc = AI_MathAndPhysics.SolveMovingBallisticArc(
			origin,
			targetPos,
			velocity,
			profile.ProjectileSpeed,
			effectiveGravity,
			opts.HighArc == true,
			opts.MaxIterations,
			acceleration
		)
		if arc then
			-- arc.AimPoint is where target and projectile meet. The virtual aim
			-- point sits along the launch ray at the same range so callers can
			-- simply LookCFrame(origin, solution.AimPoint) and get arc.Direction.
			local rangeToImpact = (arc.AimPoint - origin).Magnitude
			local virtualAimPoint = origin + arc.Direction * rangeToImpact
			solution.ImpactPoint = arc.AimPoint
			solution.AimPoint = virtualAimPoint
			solution.Direction = arc.Direction
			solution.TimeToTarget = arc.TimeOfFlight
			solution.DropCompensation = virtualAimPoint - arc.AimPoint
			solution.ArcSolved = true
			solution.LeadSolved = true
			solution.Converged = arc.Converged
			solution.Iterations = arc.Iterations
			return solution
		end
		-- Out of ballistic reach: fall back to linear lead plus drop so the caller
		-- still gets a defined aim point and can gate the shot by distance.
		local leadTime = AI_MathAndPhysics.SolveLeadTime(origin, targetPos, velocity, profile.ProjectileSpeed)
		local solvedLead = leadTime ~= nil
		if leadTime == nil then
			leadTime = straightTime
		end
		local basePoint = targetPos
		if solvedLead then
			basePoint = AI_MathAndPhysics.PredictPosition(targetPos, velocity, leadTime, acceleration)
		end
		local drop = Vector3.new(0, 0.5 * effectiveGravity * leadTime * leadTime, 0)
		solution.TimeToTarget = leadTime
		solution.ImpactPoint = basePoint
		solution.AimPoint = basePoint + drop
		solution.DropCompensation = drop
		solution.Direction = AI_MathAndPhysics.SafeUnit(solution.AimPoint - origin, FORWARD_FALLBACK)
		solution.UnreachableArc = true
		solution.LeadSolved = solvedLead
		return solution
	end

	local leadTime = AI_MathAndPhysics.SolveLeadTime(origin, targetPos, velocity, profile.ProjectileSpeed)
	local solvedLead = leadTime ~= nil
	local aimPoint = targetPos
	if solvedLead then
		aimPoint = AI_MathAndPhysics.PredictPosition(targetPos, velocity, leadTime, acceleration)
	else
		leadTime = straightTime
	end
	solution.TimeToTarget = leadTime
	solution.AimPoint = aimPoint
	solution.ImpactPoint = aimPoint
	solution.Direction = AI_MathAndPhysics.SafeUnit(aimPoint - origin, FORWARD_FALLBACK)
	solution.LeadSolved = solvedLead
	return solution
end

-- Projectile kinematics -----------------------------------------------------------

-- gravity is the positive downward acceleration magnitude (studs/s^2).
function AI_MathAndPhysics.ProjectilePositionAtTime(origin, velocity, time, gravity)
	local t = tonumber(time) or 0
	local g = tonumber(gravity) or 0
	return origin + velocity * t + Vector3.new(0, -0.5 * g * t * t, 0)
end

function AI_MathAndPhysics.ProjectileVelocityAtTime(velocity, time, gravity)
	local t = tonumber(time) or 0
	local g = tonumber(gravity) or 0
	return velocity + Vector3.new(0, -g * t, 0)
end

function AI_MathAndPhysics.ProjectileSpeedAtTime(velocity, time, gravity)
	return AI_MathAndPhysics.ProjectileVelocityAtTime(velocity, time, gravity).Magnitude
end

-- Time until vertical velocity crosses zero. Returns 0 for non-positive
-- gravity or when the projectile is already falling.
function AI_MathAndPhysics.ProjectileTimeToApex(velocity, gravity)
	local g = tonumber(gravity) or 0
	if g <= 0 or velocity.Y <= 0 then
		return 0
	end
	return velocity.Y / g
end

-- Sampled trajectory for debug beams and grenade danger previews.
-- Returns an array of Vector3 from time 0 through duration inclusive.
function AI_MathAndPhysics.PredictProjectilePath(origin, velocity, gravity, duration, steps)
	local total = math.max(tonumber(duration) or 1, 0)
	local count = AI_MathAndPhysics.Clamp(math.floor(tonumber(steps) or 16), 2, 64)
	local path = table.create and table.create(count + 1) or {}
	for index = 0, count do
		local t = total * (index / count)
		path[index + 1] = AI_MathAndPhysics.ProjectilePositionAtTime(origin, velocity, t, gravity)
	end
	return path
end

-- Closest approach time for a constant-velocity projectile passing a stationary
-- point. Returns time (clamped to [0, maxTime]) and distance at that time.
function AI_MathAndPhysics.TimeToClosestApproach(origin, velocity, point, maxTime)
	local limit = tonumber(maxTime) or math.huge
	local offset = point - origin
	local speedSq = velocity:Dot(velocity)
	local time
	if speedSq <= EPSILON then
		time = 0
	else
		time = AI_MathAndPhysics.Clamp(offset:Dot(velocity) / speedSq, 0, limit)
	end
	local closestPosition = origin + velocity * time
	return time, (point - closestPosition).Magnitude
end

-- Closest approach between a gravity-affected projectile and a linearly moving
-- target. Uses a coarse scan followed by golden-section refinement so it stays
-- robust for fast projectiles and asymmetric arcs.
-- Returns bestTime, minimumDistance.
function AI_MathAndPhysics.TimeToClosestApproachMoving(origin, projectileVelocity, gravity, targetPos, targetVel, maxTime)
	local limit = math.max(tonumber(maxTime) or 6, 0)
	if limit <= EPSILON then
		return 0, (targetPos - origin).Magnitude
	end
	local relStart = targetPos - origin
	local relVelocity = (targetVel or Vector3.zero) - projectileVelocity
	local relAcceleration = Vector3.new(0, 0.5 * (tonumber(gravity) or 0), 0)

	local function distanceSquared(time)
		local rel = relStart + relVelocity * time + relAcceleration * (time * time)
		return rel:Dot(rel)
	end

	local sampleCount = 24
	local bestTime = 0
	local bestValue = distanceSquared(0)
	for index = 1, sampleCount do
		local t = limit * (index / sampleCount)
		local value = distanceSquared(t)
		if value < bestValue then
			bestValue = value
			bestTime = t
		end
	end

	local step = limit / sampleCount
	local left = math.max(0, bestTime - step)
	local right = math.min(limit, bestTime + step)
	local inversePhi = (math.sqrt(5) - 1) / 2
	local probeA = right - inversePhi * (right - left)
	local probeB = left + inversePhi * (right - left)
	local valueA = distanceSquared(probeA)
	local valueB = distanceSquared(probeB)
	for _ = 1, 20 do
		if valueA < valueB then
			right = probeB
			probeB = probeA
			valueB = valueA
			probeA = right - inversePhi * (right - left)
			valueA = distanceSquared(probeA)
		else
			left = probeA
			probeA = probeB
			valueA = valueB
			probeB = left + inversePhi * (right - left)
			valueB = distanceSquared(probeB)
		end
	end
	local refinedTime = (left + right) * 0.5
	local refinedValue = distanceSquared(refinedTime)
	if refinedValue <= bestValue then
		bestTime = refinedTime
		bestValue = refinedValue
	end
	return bestTime, math.sqrt(math.max(bestValue, 0))
end

-- Deterministic RNG (xorshift32) ------------------------------------------------

function AI_MathAndPhysics.NewRng(seed)
	local state = bit32.band(math.floor(math.abs(tonumber(seed) or 1)), 0xFFFFFFFF)
	if state == 0 then
		state = 0x9E3779B9
	end
	local rng = {}

	function rng:NextUint32()
		state = bit32.bxor(state, bit32.band(bit32.lshift(state, 13), 0xFFFFFFFF))
		state = bit32.bxor(state, bit32.rshift(state, 17))
		state = bit32.bxor(state, bit32.band(bit32.lshift(state, 5), 0xFFFFFFFF))
		state = bit32.band(state, 0xFFFFFFFF)
		return state
	end

	-- Uniform float in [0, 1).
	function rng:Next()
		return self:NextUint32() / 4294967296
	end

	-- Uniform float in [minValue, maxValue] (swapped bounds are normalised).
	function rng:Range(minValue, maxValue)
		local a = tonumber(minValue) or 0
		local b = tonumber(maxValue) or 1
		if a > b then
			a, b = b, a
		end
		return a + (b - a) * self:Next()
	end

	-- Inclusive integer in [minValue, maxValue].
	function rng:Int(minValue, maxValue)
		local a = math.floor(tonumber(minValue) or 0)
		local b = math.floor(tonumber(maxValue) or a)
		if a > b then
			a, b = b, a
		end
		return a + math.floor(self:Next() * (b - a + 1))
	end

	function rng:Chance(probability)
		return self:Next() < (tonumber(probability) or 0)
	end

	function rng:Pick(list)
		local count = #list
		if count == 0 then
			return nil
		end
		return list[self:Int(1, count)]
	end

	function rng:Sign()
		if self:Next() < 0.5 then
			return -1
		end
		return 1
	end

	-- base +/- spread (uniform).
	function rng:Jitter(base, spread)
		local b = tonumber(base) or 0
		local s = tonumber(spread) or 0
		return b + (self:Next() * 2 - 1) * s
	end

	return rng
end

-- Perlin noise & humanized aim -----------------------------------------------------

local GRADIENT_TABLE = {
	{ 1, 1, 0 }, { -1, 1, 0 }, { 1, -1, 0 }, { -1, -1, 0 },
	{ 1, 0, 1 }, { -1, 0, 1 }, { 1, 0, -1 }, { -1, 0, -1 },
	{ 0, 1, 1 }, { 0, -1, 1 }, { 0, 1, -1 }, { 0, -1, -1 },
	{ 1, 1, 0 }, { -1, 1, 0 }, { 0, -1, 1 }, { 0, -1, -1 },
}

local function fadeCurve(t)
	return t * t * t * (t * (t * 6 - 15) + 10)
end

local function latticeHash(ix, iy, iz, seed)
	local n = ix * 73856093 + iy * 19349663 + iz * 83492791 + seed * 2654435761
	n = n % 4294967296
	n = (n * 1664525 + 1013904223) % 4294967296
	return math.floor(n / 65536) % 16
end

local function gradientDot(ix, iy, iz, dx, dy, dz, seed)
	local gradient = GRADIENT_TABLE[latticeHash(ix, iy, iz, seed) + 1]
	return gradient[1] * dx + gradient[2] * dy + gradient[3] * dz
end

-- Classic 3D Perlin gradient noise, seeded, in roughly [-1, 1].
function AI_MathAndPhysics.PerlinNoise(x, y, z, seed)
	local px = tonumber(x) or 0
	local py = tonumber(y) or 0
	local pz = tonumber(z) or 0
	local seedValue = math.floor(math.abs(tonumber(seed) or 0)) % 65536
	local x0 = math.floor(px)
	local y0 = math.floor(py)
	local z0 = math.floor(pz)
	local fx = px - x0
	local fy = py - y0
	local fz = pz - z0
	local u = fadeCurve(fx)
	local v = fadeCurve(fy)
	local w = fadeCurve(fz)

	local n000 = gradientDot(x0, y0, z0, fx, fy, fz, seedValue)
	local n100 = gradientDot(x0 + 1, y0, z0, fx - 1, fy, fz, seedValue)
	local n010 = gradientDot(x0, y0 + 1, z0, fx, fy - 1, fz, seedValue)
	local n110 = gradientDot(x0 + 1, y0 + 1, z0, fx - 1, fy - 1, fz, seedValue)
	local n001 = gradientDot(x0, y0, z0 + 1, fx, fy, fz - 1, seedValue)
	local n101 = gradientDot(x0 + 1, y0, z0 + 1, fx - 1, fy, fz - 1, seedValue)
	local n011 = gradientDot(x0, y0 + 1, z0 + 1, fx, fy - 1, fz - 1, seedValue)
	local n111 = gradientDot(x0 + 1, y0 + 1, z0 + 1, fx - 1, fy - 1, fz - 1, seedValue)

	local nx00 = n000 + (n100 - n000) * u
	local nx10 = n010 + (n110 - n010) * u
	local nx01 = n001 + (n101 - n001) * u
	local nx11 = n011 + (n111 - n011) * u
	local nxy0 = nx00 + (nx10 - nx00) * v
	local nxy1 = nx01 + (nx11 - nx01) * v
	local value = nxy0 + (nxy1 - nxy0) * w
	return AI_MathAndPhysics.Clamp(value, -1, 1)
end

-- Fractal sum of Perlin octaves. octaves is clamped to 1..6.
function AI_MathAndPhysics.FbmNoise(x, y, z, seed, octaves, lacunarity, gain)
	local count = AI_MathAndPhysics.Clamp(math.floor(tonumber(octaves) or 3), 1, 6)
	local lac = tonumber(lacunarity) or 2.0
	local persistence = tonumber(gain) or 0.5
	local frequency = 1
	local amplitude = 1
	local total = 0
	local normalizer = 0
	for octave = 0, count - 1 do
		local offset = octave * 101.37
		total += amplitude * AI_MathAndPhysics.PerlinNoise(x * frequency + offset, y * frequency, z * frequency, (tonumber(seed) or 0) + octave * 733)
		normalizer += amplitude
		frequency *= lac
		amplitude *= persistence
	end
	if normalizer <= 0 then
		return 0
	end
	return AI_MathAndPhysics.Clamp(total / normalizer, -1, 1)
end

-- Smooth bounded 3D offset for humanized aim. elapsed is seconds (monotonic
-- clock), seed is a fixed per-NPC integer, amplitudeStuds bounds the magnitude.
function AI_MathAndPhysics.HumanizedAimOffset(elapsed, seed, amplitudeStuds, frequency)
	local amplitude = math.max(tonumber(amplitudeStuds) or 0, 0)
	if amplitude <= 0 then
		return Vector3.zero
	end
	local t = (tonumber(elapsed) or 0) * (tonumber(frequency) or 1)
	local seedValue = math.floor(tonumber(seed) or 1)
	local offsetX = 0.72 * AI_MathAndPhysics.PerlinNoise(t, 0.31, 17.3, seedValue)
		+ 0.28 * AI_MathAndPhysics.PerlinNoise(t * 2.17, 9.4, 5.1, seedValue + 911)
	local offsetY = 0.72 * AI_MathAndPhysics.PerlinNoise(4.9, t, 3.7, seedValue + 233)
		+ 0.28 * AI_MathAndPhysics.PerlinNoise(12.6, t * 2.17, 8.2, seedValue + 1217)
	local offsetZ = 0.72 * AI_MathAndPhysics.PerlinNoise(8.1, 6.3, t, seedValue + 577)
		+ 0.28 * AI_MathAndPhysics.PerlinNoise(2.4, 14.8, t * 2.17, seedValue + 1609)
	local offset = Vector3.new(offsetX, offsetY, offsetZ)
	local magnitude = offset.Magnitude
	if magnitude > 1 then
		offset /= magnitude
	end
	return offset * amplitude
end

-- Same noise shape expressed as a bounded angular error (radians), for callers
-- that perturb yaw/pitch directly instead of offsetting a world aim point.
function AI_MathAndPhysics.HumanizedAngularOffset(elapsed, seed, maxAngleRadians, frequency)
	return AI_MathAndPhysics.HumanizedAimOffset(elapsed, seed, math.max(tonumber(maxAngleRadians) or 0, 0), frequency)
end

-- Adds humanized noise to an aim point, optionally scaling amplitude with range
-- (distanceScale is fraction of noise added per 100 studs of distance).
function AI_MathAndPhysics.NoisyAimPoint(aimPoint, origin, elapsed, seed, amplitudeStuds, frequency, distanceScale)
	local noise = AI_MathAndPhysics.HumanizedAimOffset(elapsed, seed, amplitudeStuds, frequency)
	local scale = 1
	if distanceScale and distanceScale ~= 0 then
		local distance = (aimPoint - origin).Magnitude
		scale = math.max(1 + distanceScale * (distance / 100), 0)
	end
	return aimPoint + noise * scale
end

-- Reaction delay in seconds with optional seeded jitter:
-- reactionDelayMs / 1000 + uniform(0, jitterMs / 1000).
function AI_MathAndPhysics.ReactionDelaySeconds(reactionDelayMs, jitterMs, rng)
	local base = math.max(tonumber(reactionDelayMs) or 0, 0) / 1000
	local jitter = math.max(tonumber(jitterMs) or 0, 0) / 1000
	if jitter <= 0 then
		return base
	end
	if rng and type(rng.Range) == "function" then
		return base + rng:Range(0, jitter)
	end
	return base + jitter * 0.5
end

return AI_MathAndPhysics
