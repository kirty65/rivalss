-- RIVALS AI by Nightline Research (etherealhub.cc/research/rivals-ai). Apache License 2.0, keep the NOTICE file.
-- Plus copy: offline Nightline library (vendor/Nightline_offline.lua, embedded below), modified rivals_ai.lua and rivals_menu.lua; no external UI library, no analytics.
-- This one file gets the menu, brain and map. Press F4 in a match.
-- Assets: own host only, no fallback. getgenv().RivalsAIBase overrides the mirror URL (trailing slash optional).
local MIRROR = "https://raw.githubusercontent.com/kirty65/rivalss/main/assets/"
local function normBase(u)
    u = tostring(u or "")
    if u ~= "" and u:sub(-1) ~= "/" then u = u .. "/" end
    return u
end
local BASE = normBase(getgenv().RivalsAIBase or MIRROR)
local AI, KEEP = "Nightline/rivals/ai/", "Nightline/rivals/live/"
local FILES = {
    ["rivals_ai.lua"] = {url = "rivals_ai.lua", v = "7ef6074c", size = 57837, parts = {57837}, keep = false},
    ["rivals_brain.lua"] = {url = "rivals_brain.lua", v = "48380be1", size = 15114, parts = {15114}, keep = false},
    ["rivals_menu.lua"] = {url = "rivals_menu.lua", v = "5625ba2b", size = 15224, parts = {15224}, keep = false},
    ["brain.bin"] = {url = "brain.bin", v = "ce7d32d3", size = 1056680, parts = {1056680}, keep = false},
    ["Arena.bin"] = {url = "Arena.bin", v = "2c7293b3", size = 1065157, parts = {1065157}, keep = true},
    ["Backrooms.bin"] = {url = "Backrooms.bin", v = "bcf5fbd2", size = 1138394, parts = {1138394}, keep = true},
    ["Battleground.bin"] = {url = "Battleground.bin", v = "a9e6624a", size = 6423725, parts = {6423725}, keep = true},
    ["Big Arena.bin"] = {url = "Big_Arena.bin", v = "52290db2", size = 3792786, parts = {3792786}, keep = true},
    ["Big Backrooms.bin"] = {url = "Big_Backrooms.bin", v = "edf8a552", size = 2759047, parts = {2759047}, keep = true},
    ["Big Crossroads.bin"] = {url = "Big_Crossroads.bin", v = "193f62a7", size = 42529536, parts = {20000000, 20000000, 2529536}, keep = true},
    ["Big Graveyard.bin"] = {url = "Big_Graveyard.bin", v = "62366837", size = 19505927, parts = {19505927}, keep = true},
    ["Big Onyx.bin"] = {url = "Big_Onyx.bin", v = "1cadeaf3", size = 7907073, parts = {7907073}, keep = true},
    ["Big Splash.bin"] = {url = "Big_Splash.bin", v = "a3856783", size = 30054188, parts = {20000000, 10054188}, keep = true},
    ["Big Station.bin"] = {url = "Big_Station.bin", v = "9ba9d110", size = 27884510, parts = {20000000, 7884510}, keep = true},
    ["Brawl.bin"] = {url = "Brawl.bin", v = "5ea2d061", size = 1191901, parts = {1191901}, keep = true},
    ["Bridge.bin"] = {url = "Bridge.bin", v = "9afd5cd8", size = 5827248, parts = {5827248}, keep = true},
    ["Chess.bin"] = {url = "Chess.bin", v = "16ca8af4", size = 5867182, parts = {5867182}, keep = true},
    ["Clash.bin"] = {url = "Clash.bin", v = "24a42fc3", size = 1409318, parts = {1409318}, keep = true},
    ["Construction.bin"] = {url = "Construction.bin", v = "3c8d3d93", size = 3009142, parts = {3009142}, keep = true},
    ["Crossroads.bin"] = {url = "Crossroads.bin", v = "a213fe09", size = 14807661, parts = {14807661}, keep = true},
    ["Delta.bin"] = {url = "Delta.bin", v = "c4a4a615", size = 1545078, parts = {1545078}, keep = true},
    ["Dimension.bin"] = {url = "Dimension.bin", v = "c0725888", size = 5916162, parts = {5916162}, keep = true},
    ["Docks.bin"] = {url = "Docks.bin", v = "5e654f68", size = 9022519, parts = {9022519}, keep = true},
    ["Gate.bin"] = {url = "Gate.bin", v = "77a288bd", size = 2568020, parts = {2568020}, keep = true},
    ["Graveyard.bin"] = {url = "Graveyard.bin", v = "cf842d19", size = 18584499, parts = {18584499}, keep = true},
    ["Iceberg.bin"] = {url = "Iceberg.bin", v = "56f1fda2", size = 18162775, parts = {18162775}, keep = true},
    ["Museum.bin"] = {url = "Museum.bin", v = "a6f33cc9", size = 10298736, parts = {10298736}, keep = true},
    ["Onyx.bin"] = {url = "Onyx.bin", v = "efd0194f", size = 5167330, parts = {5167330}, keep = true},
    ["Playground.bin"] = {url = "Playground.bin", v = "73fbe829", size = 2177356, parts = {2177356}, keep = true},
    ["Sandbox.bin"] = {url = "Sandbox.bin", v = "d2433d91", size = 6833280, parts = {6833280}, keep = true},
    ["Shooting Range.bin"] = {url = "Shooting_Range.bin", v = "5c19b901", size = 6841895, parts = {6841895}, keep = true},
    ["Splash.bin"] = {url = "Splash.bin", v = "58115abf", size = 9148596, parts = {9148596}, keep = true},
    ["Split.bin"] = {url = "Split.bin", v = "abbea1ba", size = 5840718, parts = {5840718}, keep = true},
    ["Station.bin"] = {url = "Station.bin", v = "f9a764c4", size = 10843178, parts = {10843178}, keep = true},
    ["Studio.bin"] = {url = "Studio.bin", v = "4a6407e2", size = 4107455, parts = {4107455}, keep = true},
    ["Village.bin"] = {url = "Village.bin", v = "3b6f9de0", size = 16026377, parts = {16026377}, keep = true},
    ["Westown.bin"] = {url = "Westown.bin", v = "b6b5c28e", size = 10400225, parts = {10400225}, keep = true},
}
local Gui = game:GetService("StarterGui")
local function tell(t) pcall(function() Gui:SetCore("SendNotification", {Title = "RIVALS AI", Text = t, Duration = 6}) end) end
if game.GameId ~= 6035872082 then tell("Join RIVALS first, then run this again.") return end

local canSave = pcall(function()
    for _, d in ipairs({"Nightline", "Nightline/rivals", "Nightline/rivals/live", "Nightline/rivals/ai"}) do if not isfolder(d) then makefolder(d) end end
end)

-- one web file from the mirror. Some executors change raw data in game:HttpGet, so the size is checked and request is the second try
local function get(path, size)
    local web = request or http_request or (syn and syn.request)
    if BASE == "" then return nil end
    local url = BASE .. path
    for try = 1, 3 do
        local ok, d = pcall(function() return game:HttpGet(url) end)
        if ok and type(d) == "string" and #d == size then return d end
        if web then
            local ok2, r = pcall(web, {Url = url, Method = "GET"})
            if ok2 and type(r) == "table" and type(r.Body) == "string" and #r.Body == size then return r.Body end
        end
        task.wait(try)
    end
    return nil
end

local busy, lastName, lastData = {}, nil, nil
local function fetch(name)
    local f = FILES[name]
    if not f then return nil end
    while busy[name] do task.wait(.1) end
    if lastName == name then return lastData end
    busy[name] = true
    local ok, data = pcall(function()
        if f.keep and canSave and isfile(KEEP .. name) then
            local d = readfile(KEEP .. name)
            if #d == f.size then return d end
        end
        if f.keep then tell(("Downloading %s (%.0f MB). Only the first time."):format((name:gsub("%.bin$", "")), math.max(f.size / 1e6, 1))) end
        local out = {}
        for i, size in ipairs(f.parts) do
            out[i] = get(f.url .. (#f.parts > 1 and "." .. i or "") .. "?v=" .. f.v, size)
            if not out[i] then return nil end
        end
        local d = table.concat(out)
        if f.keep and canSave then pcall(writefile, KEEP .. name, d) end
        return d
    end)
    if ok and data then lastName, lastData = name, data end
    busy[name] = nil
    return ok and data or nil
end

local code = [==[

--[[ Nightline Research - RIVALS AI
     etherealhub.cc/research
     F4 starts and stops it, F6 unloads, RightShift opens the menu.
     Apache License 2.0, keep the NOTICE file.
     Modified copy (Plus): render-rate tracking with a head/body choice, sticky
     target pick, reload and swap fixes, unstick, practice target restored,
     yaw-rotated maps handled. Pro counters: motion tracking with lead and jump
     prediction, strafe-reversal reads, peek hold with pre-aim, dodge strafing,
     slide-hop, and a hit-cone fire gate. ]]

local mode = ... -- "plain" skips the menu
if getgenv().NLRivalsAI then getgenv().NLRivalsAI.unload() end

local Players, RunService, UIS, _Http =
	game:GetService("Players"), game:GetService("RunService"),
	game:GetService("UserInputService"), game:GetService("HttpService")
local me, cam, DIR = Players.LocalPlayer, workspace.CurrentCamera, "Nightline/rivals/ai/"
local Brain = loadstring(readfile("Nightline/rivals_brain.lua"))()
local info = Brain.load(readfile(DIR .. "brain.bin"))
local guns, DT = info.guns, 1 / 15

-- rivals_menu.lua edits opts in place
local opts = {
	aim = 1, look = 1, react = 0, err = 0, reload = 0.5,
	zoom = true, jump = true, slide = true, swap = true, target = true, text = mode == "plain",
	track = true, head = true, smart = true,
	pro = true, lead = true, dodge = true, hop = true, gate = true, peek = true,
}
local D = {
	opt = opts, gunsonly = true, on = false, heat = 0.6, held = {}, log = {},
	stats = {steps = 0, shots = 0, hits = 0, kills = 0, reversals = 0, dodges = 0, hops = 0, gated = 0, unstick = 0, weaves = 0, parkour = 0, slides = 0, climbs = 0}, cons = {},
	trk = {},
}
getgenv().NLRivalsAI = D

-- Pro counter tuning. Distances in studs, time in seconds, speed in studs/s.
-- The arena gravity is 49.05; lead is one 15 Hz tick ahead, capped for fast peaks.
local PRO = {
	lead = 0.075, leadTMin = 0.05, leadTMax = 0.16, leadMax = 2.8, leadYMax = 1.6, grav = 49.05,
	revHold = 0.18, revLead = 0.3, revGap = 0.1,
	revAim = 0.30, erraticWindow = 0.75, airDist = 28, bodyDist = 70,
	threatDot = 0.94, threatBonus = 0.05, lowHp = 60, lowBonus = 0.03, stickyBonus = 0.07,
	peekKeep = 0.45, peekDist = 90,
	-- dodge cadence: guides put pro strafe flips around every 0.3-0.7 s
	dodgeBase = 0.49, dodgeJit = 0.19, dodgeMin = 0.30, dodgeMax = 0.68, dodgeDist = 68, dodgeWall = 0.15,
	hurtWithin = 0.12, minFlip = 0.16, hurtHopWithin = 0.12, hurtHopGap = 1.2,
	djDelay = 0.12, djGap = 0.55, djFall = -2,
	hopMin = 0.35, hopMax = 0.88, hopJit = 0.11, hopSpeed = 5,
	slideInSpeed = 17, slideInBase = 1.6, slideInJit = 1.3, slideInGap = 1.2,
	weaveSpeed = 11, weaveBase = 0.42, weaveJit = 0.2, weaveMin = 0.22, weaveMax = 0.62, weaveFlip = 0.72,
	weavePace = 0.0125, weavePaceMin = 0.75, weavePaceMax = 1.1,
	parkourSpeed = 12, wallHopDist = 0.14, sideWallDist = 0.06, wallHopUp = 1.2, parkourGap = 0.9,
	gapHopDist = 12, gapNear = 14, dropEdge = 2.5,
	-- wall climb: map-verified ledges are approached, jumped at the face, slide-jumped when tall
	climbPlainMax = 3.2, climbSlideMax = 5.8, climbDJMax = 7.0, climbWallDist = 2.2, climbSteer = 0.38,
	climbSlideDist = 4.4, climbTimeout = 2.8, climbCooldown = 1.2, climbDoneGap = 0.45,
	-- spacing: hold a working range instead of walking into their face or a blade
	spaceGun = 18, spaceGunHard = 12, spaceBlade = 26, spaceBladeHard = 18, spaceWall = 0.22, spaceReload = 30, spaceReloadHard = 26, spaceLowHp = 24, spaceLowHard = 20,
	-- jump discipline: one jump at a time, no hopping inside a visible gunfight
	jumpGap = 0.5, jumpCombatDist = 26, hurtHopNear = 18,
	headRad = 1.0, bodyRad = 1.45, gatePad = 0.012, meleeReach = 7.5,
	trkLife = 1.5, trkDrop = 5, velTau = 0.06, velMin = 0.5, velMax = 80, revVel = 2,
	katanaDist = 120,
	stuckSpeed = 3, stuckWindow = 0.55, stuckMove = 2.2, unstickTime = 0.34, unstickMinGap = 0.55,
}

local KEY = {
	W = 0x57, A = 0x41, S = 0x53, D = 0x44, Space = 0x20,
	C = 0x43, R = 0x52, ["1"] = 0x31, ["2"] = 0x32, ["3"] = 0x33,
}
local function hold(key, down)
	if (D.held[key] or false) == down then return end
	D.held[key] = down
	if key == "M1" then
		(down and mouse1press or mouse1release)()
	elseif key == "M2" then
		(down and mouse2press or mouse2release)()
	elseif down then
		keypress(KEY[key])
	else
		keyrelease(KEY[key])
	end
end

local function release()
	for key, down in D.held do if down then hold(key, false) end end
	D.turn, D.aim, D.aimId, D.peek, D.lock = nil, nil, nil, false, false
end

local text = Drawing.new("Text")
text.Size, text.Outline, text.Color, text.Position, text.Visible = 18, true, Color3.new(1, 1, 1), Vector2.new(20, 120), opts.text
local box = Drawing.new("Square")
box.Thickness, box.Color, box.Filled, box.Visible = 2, Color3.fromRGB(255, 90, 90), false, false
local function say(msg)
	D.status = msg
	text.Visible = opts.text
	text.Text = "RIVALS AI test  round " .. info.it .. "\n" .. msg
end

-- the brain uses +z for yaw 0, +x for 90
local function look()
	local v = cam.CFrame.LookVector
	return math.atan2(v.X, v.Z), math.asin(math.clamp(v.Y, -1, 1))
end
local function wrap(a) return (a + math.pi) % (2 * math.pi) - math.pi end

-- map files use the captured map axes; a map placed with a different yaw is turned back first.
-- world = D.org + rotV(local), D.org and D.cs/D.sn are set in findMap
local function rotV(v)
	return Vector3.new(v.X * D.cs + v.Z * D.sn, v.Y, v.Z * D.cs - v.X * D.sn)
end
local function unrotV(v)
	return Vector3.new(v.X * D.cs - v.Z * D.sn, v.Y, v.Z * D.cs + v.X * D.sn)
end
local function toWorld(p) return D.org + rotV(p) end
local function toLocal(w) return unrotV(w - D.org) end

local function hotbar()
	local frame = me.PlayerGui:FindFirstChild("MainGui")
	frame = frame and frame:FindFirstChild("MainFrame")
	frame = frame and frame:FindFirstChild("FighterInterfaces")
	frame = frame and frame:FindFirstChild(me.Name)
	frame = frame and frame:FindFirstChild("BottomRight")
	local container = frame and frame:FindFirstChild("Container")
	local bar = container and container:FindFirstChild("Hotbar")
	bar = bar and bar:FindFirstChild("Container")
	if not bar then return end
	local items = {}
	for _, slot in bar:GetChildren() do
		local g = guns[slot.Name]
		local label = slot:FindFirstChild("Ammo")
		label = label and label:FindFirstChild("Title")
		if g and label then
			local ammo, reserve = label.Text:gsub("<.->", " "):match("(%d+)%s*(%d*)")
			table.insert(items, {name = slot.Name, order = slot.LayoutOrder,
				ammo = tonumber(ammo) or g.mag, res = tonumber(reserve) or 1})
		end
	end
	table.sort(items, function(a, b) return a.order < b.order end)

	-- the label sometimes still shows the last gun, use the one in our hands
	local vm, held = workspace:FindFirstChild("ViewModels")
	vm = vm and vm:FindFirstChild("FirstPerson")
	if vm then for _, model in vm:GetChildren() do held = model.Name:match(" %- ([^%-]+)$") or held end end
	return items, held
end

local function findMap()
	for _, map in workspace:GetChildren() do
		if map:FindFirstChild("Spawns") and map:FindFirstChild("Extra") and map:FindFirstChild("Primary") then
			if D.model ~= map then
				D.model, D.map = map, nil
				local path = DIR .. map.Name .. ".bin"
				if not isfile(path) then
					say("no copy of map " .. map.Name)
					return
				end
				D.map = Brain.map(readfile(path))
				-- map files are in the captured map axes, line the map up by the Primary part
				local h, cr = D.map.h, map.Primary.CFrame.RightVector
				local hr = Vector3.new(unpack(h.right))
				local a, b = Vector3.new(hr.X, 0, hr.Z), Vector3.new(cr.X, 0, cr.Z)
				local an, bn = a.Magnitude > 1e-6 and a.Unit or nil, b.Magnitude > 1e-6 and b.Unit or nil
				local cs = an and bn and an:Dot(bn) or 1
				local sn = an and bn and (bn.X * an.Z - bn.Z * an.X) or 0
				D.yawOff = math.atan2(sn, cs)
				D.cs, D.sn = math.cos(D.yawOff), math.sin(D.yawOff)
				D.turned = math.abs(D.yawOff) > 1e-3
				D.tilted = math.abs(map.Primary.CFrame.UpVector.Y) < 0.999
				local d = Vector3.new(unpack(h.origin)) - Vector3.new(unpack(h.primary))
				D.org = map.Primary.Position + rotV(d)
				D.rp = RaycastParams.new()
				D.rp.FilterType = Enum.RaycastFilterType.Include
				D.rp.RespectCanCollide = true
				local include = {}
				for _, c in map:GetChildren() do if c.Name ~= "Barriers" then table.insert(include, c) end end
				D.rp.FilterDescendantsInstances = include
				D.ghost, D.born, D.prev = nil, os.clock(), {}
			end
			return D.map
		end
	end
	D.model, D.map = nil, nil
	return
end
local function clear(a, b) return workspace:Raycast(a, (b - a) * 0.985, D.rp) == nil end

-- practice target, walks the same routes stored in the map file
local function _stepGhost(dt, pos)
	local map, g = D.map, D.ghost
	if not g then
		local far, farNode, near, nearNode = 0, 0, math.huge, 0
		for _ = 1, 48 do
			local i = math.random(0, map.n - 1)
			local d = (Brain.npos(map, i) - pos).Magnitude
			if d < 130 and d > far then far, farNode = d, i end
			if d < near then near, nearNode = d, i end
		end
		g = {hp = 150, pos = Brain.npos(map, far > 0 and farNode or nearNode), vel = Vector3.zero, goal = math.random(0, map.n - 1), df = 0, dfc = 0}
		D.gid = (D.gid or 0) + 1
		g.tag = "ghost" .. D.gid
		D.ghost = g
	end
	g.df, g.dfc = math.max(0, g.df - dt), math.max(0, g.dfc - dt)
	local node = Brain.node(map, g.pos)
	if node < 0 then node = g.last or 0 end
	g.last = node
	if node == g.goal then g.goal = math.random(0, map.n - 1) end
	local q, q1 = Brain.route(map, {pos = g.pos}, {{kpos = Brain.npos(map, g.goal)}})
	local to = q1 - g.pos
	if to.Magnitude < 1.5 then to = q - g.pos end
	g.vel = to.Magnitude > 0.1 and to.Unit * 16 or Vector3.zero
	g.pos += g.vel * dt
	g.yaw = math.atan2(g.vel.X, g.vel.Z)
	return g
end

local function boxHit(o, d, c, h)
	local near, far = 0, 1e9
	for _, axis in {"X", "Y", "Z"} do
		local v = math.abs(d[axis]) < 1e-6 and 1e-6 or d[axis]
		local a: number, b: number = (c[axis] - h[axis] - o[axis]) / v, (c[axis] + h[axis] - o[axis]) / v
		if a > b then a, b = b, a end
		near, far = math.max(near, a), math.min(far, b)
	end
	return near <= far and near or nil
end

local function hitGhost(gun)
	local g, weapon = D.ghost, guns[gun]
	if not g or not weapon then return end
	local o, d, r = cam.CFrame.Position, cam.CFrame.LookVector, toWorld(g.pos) + Vector3.new(0, 3, 0)
	local head, body = boxHit(o, d, r + Vector3.new(0, 1.75, 0), Vector3.one),
		boxHit(o, d, r - Vector3.new(0, 1, 0), Vector3.new(1.5, 2, 1.5))
	local t = math.min(head or 1e9, body or 1e9)
	D.stats.shots = (D.stats.shots or 0) + 1
	if weapon.melee > 0 then
		head = nil
		t = body or 1e9
	end
	if t < (weapon.melee > 0 and 6 or 500) and clear(o, o + d * t) then
		if g.df > 0 then
			D.stats.reflected = (D.stats.reflected or 0) + 1
			return
		end
		if D.katana and g.dfc <= 0 then g.df, g.dfc = 1, 5 end
		D.stats.hits = (D.stats.hits or 0) + 1
		g.hp -= (head and head <= t) and weapon.crit or weapon.damage
		if g.hp <= 0 then
			D.stats.kills = (D.stats.kills or 0) + 1
			D.ghost = nil
		end
	end
end

local state = {
	eq = 0, rel = 0, cd = 0, slide = 0, slcd = 0, ads = 0, rl = false,
	pdx = {0, 0}, sn = 9, ky = 0, kp = 0, lv = Vector3.zero, mk = 0, sy = 0,
	tid = nil, bail = nil, dodgeDir = 0, dodgeNext = 0, dodgeFlip = -9, hurtPending = false,
	peekLow = true, wasPeek = false,
	stuckAt = nil, stuckPos = nil, unstickUntil = 0, unstickAt = -9, unstickJump = false, unstickSide = 1,
	hopAt = nil, weaveDir = 0, weaveNext = 0, parkourLast = -9, jumpAt = -9,
	slideInAt = nil, slideInLast = -9, air = false, airTime = 0, doubleJumpAt = -9,
	climb = nil, climbEnd = -9,
}
-- 16 headings, 3 rays each. keep the order the net was trained on
local rays = {}
for i = 0, 15 do
	for _, p in {-0.6, -0.12, 0.3} do table.insert(rays, {i * math.pi / 8, p}) end
end

local function gunOf(p)
	local vm = workspace:FindFirstChild("ViewModels")
	if vm then
		for _, v in vm:GetDescendants() do
			if v:IsA("Model") and v.Name:sub(1, #p.Name + 3) == p.Name .. " - " then
				local name = v.Name:match(" %- ([^%-]+)$")
				if name and guns[name] then return name end
			end
		end
	end
	return "Assault Rifle"
end

-- katana, just the number part of each reflect animation id
local REFLECT = {}
for _, id in {
	110358509711635, 111943779640553, 114445579574252, 116315405171252, 118144291125935, 120567011479119,
	122933360020674, 123293403148826, 127119144354477, 131072510521727, 132022220827223, 132079943418107,
	136354716301184, 137002111895907, 14761220206, 14761221711, 14761223422, 14761225204,
	14761232380, 14761234917, 14761240825, 72143637955900, 74059324495957, 75381142568185,
	75844592081515, 75920677847533, 77995180947430, 81132288854196, 83541611040586, 84363873883173,
	88249558809763, 90436105114997, 90797895557136, 92502373956550, 92773106977434, 98242486936084,
} do REFLECT[tostring(id)] = true end

local guard = {}
-- resolve the Animator directly instead of walking every descendant of every model
local function animatorOf(obj)
	local a = obj:FindFirstChildOfClass("Animator")
	if a then return a end
	local h = obj:FindFirstChildOfClass("Humanoid")
	if h then
		a = h:FindFirstChildOfClass("Animator")
		if a then return a end
	end
	for _, d in obj:GetDescendants() do if d:IsA("Animator") then return d end end
end
local function isReflecting(obj)
	local a = animatorOf(obj)
	if not a then return false end
	for _, t in a:GetPlayingAnimationTracks() do
		local anim = t.Animation
		if anim and REFLECT[anim.AnimationId:match("%d+") or ""] then return true end
	end
	return false
end

local function checkKatana(p, char, e, dist)
	local last = guard[p] or {at = -9}
	guard[p] = last
	local up, now = false, os.clock()
	-- distant models are never scanned for the reflect animation; only their damage fallback counts
	if dist <= PRO.katanaDist then
		local vm = workspace:FindFirstChild("ViewModels")
		if vm then
			for _, v in vm:GetChildren() do
				if v:IsA("Model") and v.Name:sub(1, #p.Name + 3) == p.Name .. " - " and isReflecting(v) then
					up = true
					break
				end
			end
		end
		if not up then up = isReflecting(char) end
	end
	-- also count damage right after a shot if they're too far away to hit us with the sword
	if up then
		e.gun, D.stats.seen_reflect = "Katana", (D.stats.seen_reflect or 0) + 1
	elseif e.gun == "Katana" and dist > 9 and state.hurt and now - state.hurt < 0.1 and state.shot and now - state.shot < 0.3 then
		up = true
		D.stats.felt_reflect = (D.stats.felt_reflect or 0) + 1
	end
	if up and now - last.at > 1.1 then last.at = now end
	e.df, e.dfc = (up or now - last.at < 1) and 1 or 0, math.clamp(5 - (now - last.at), 0, 5)
end

local function updateTrack(id, wp, raw, eye, now, gnd)
	local tr = D.trk[id]
	if not tr or now - tr.t > PRO.trkLife or (wp - tr.pos).Magnitude > 40 then
		tr = {pos = wp, vel = raw, lat = 0, revAt = -9, rev2 = -9, revs = 0, t = now, gnd = gnd}
		D.trk[id] = tr
		return tr
	end
	local dt = math.clamp(now - tr.t, 1 / 120, 0.2)
	local prev = tr.pos
	if raw.Magnitude < PRO.velMin then raw = (wp - prev) / dt end
	if raw.Magnitude > PRO.velMax then raw = raw.Unit * PRO.velMax end
	local k = 1 - math.exp(-dt / PRO.velTau)
	tr.vel += (raw - tr.vel) * k
	tr.pos, tr.t, tr.gnd = wp, now, gnd
	-- lateral velocity against the eye-to-target line: a sign flip is a strafe reversal
	local dx, dz = wp.X - eye.X, wp.Z - eye.Z
	local len = math.sqrt(dx * dx + dz * dz)
	if len > 1e-3 then
		local rx, rz = dz / len, -dx / len
		local lat = tr.vel.X * rx + tr.vel.Z * rz
		if math.abs(lat) >= PRO.revVel and tr.lat * lat < 0 and math.abs(tr.lat) >= PRO.revVel
			and now - (tr.revAt or -9) >= PRO.revGap then
			tr.rev2 = tr.revAt or -9
			tr.revAt = now
			tr.revs = (tr.revs or 0) + 1
			D.stats.reversals = (D.stats.reversals or 0) + 1
		end
		tr.lat = lat
	end
	return tr
end

local function aimFeet(a)
	if a.ghost then
		return D.ghost and toWorld(D.ghost.pos)
	end
	local part = a.part
	if part and part.Parent then return part.Position - Vector3.new(0, 3, 0) end
end

-- World point to aim at for a target. Pro mode leads velocity/fall, shifts to the
-- body on erratic strafers or long/air shots, and falls back to the raw hitbox
-- when the lead point is behind a wall. `hold` is the peek pre-aim path.
local function chooseAim(a, eyeP)
	local wp = aimFeet(a)
	if not wp then return end
	local tr = D.trk[a.id or "target"]
	local now = os.clock()
	local dist = (wp - eyeP).Magnitude
	local wantHead = opts.head
	local off = Vector3.zero
	if opts.pro and tr then
		if not a.ghost then
			local revAge = now - (tr.revAt or -9)
			local erratic = revAge < PRO.revAim or (now - (tr.rev2 or -9)) < PRO.erraticWindow
			if erratic or dist > PRO.bodyDist or (not tr.gnd and dist > PRO.airDist) then wantHead = false end
		end
		if opts.lead then
			local age = math.max(0, now - (tr.revAt or -9))
			local scale = 1
			if age < PRO.revHold then scale = PRO.revLead + (1 - PRO.revLead) * (age / PRO.revHold) end
			-- a slower aim speed needs a longer lead horizon to close the same angle
			local horizon = math.clamp(PRO.lead / math.max(opts.aim or 1, 0.2), PRO.leadTMin, PRO.leadTMax)
			local lx, lz = tr.vel.X * horizon * scale, tr.vel.Z * horizon * scale
			local flat = math.sqrt(lx * lx + lz * lz)
			if flat > PRO.leadMax then lx, lz = lx / flat * PRO.leadMax, lz / flat * PRO.leadMax end
			local ly = 0
			if not tr.gnd then
				ly = math.clamp(tr.vel.Y * horizon - 0.5 * PRO.grav * horizon * horizon, -PRO.leadYMax, PRO.leadYMax)
			end
			off = Vector3.new(lx, ly, lz)
		end
	end
	local leaded = off.Magnitude > 1e-4
	local function pick(offY, radius, isHead)
		local p = wp + off + Vector3.new(0, offY, 0)
		if a.hold or clear(eyeP, p) then return p, radius, isHead end
		if leaded then
			p = wp + Vector3.new(0, offY, 0)
			if clear(eyeP, p) then return p, radius, isHead end
		end
	end
	if wantHead then
		local at, rad, hd = pick(4.75, PRO.headRad, true)
		if at then return at, rad, hd end
	end
	local at, rad, hd = pick(2.0, PRO.bodyRad, false)
	if at then return at, rad, hd end
	if not wantHead and opts.head then
		at, rad, hd = pick(4.75, PRO.headRad, true)
		if at then return at, rad, hd end
	end
	-- partial cover can clip the 4.75/2.0 sample while the visibility probe slice is open
	if wantHead then
		at, rad, hd = pick(4.7, PRO.headRad, true)
		if at then return at, rad, hd end
	end
	at, rad, hd = pick(2.5, PRO.bodyRad, false)
	if at then return at, rad, hd end
	if not wantHead and opts.head then return pick(4.7, PRO.headRad, true) end
end

local function trackAim()
	local a = D.aim
	if not a then return end
	local eyeP = cam.CFrame.Position
	local at = chooseAim(a, eyeP)
	if not at then return end
	local d = at - eyeP
	local flat = math.sqrt(d.X * d.X + d.Z * d.Z)
	if flat < 1e-4 then return end
	return math.atan2(d.X, d.Z), math.atan2(d.Y, flat), true
end

local seenAt = {}
local function decide()
	local char = me.Character
	local root, hum = char and char:FindFirstChild("HumanoidRootPart"), char and char:FindFirstChildOfClass("Humanoid")
	if not me:GetAttribute("EnvironmentID") or not findMap() then
		release()
		return say("waiting for a match")
	end
	if D.tilted then
		release()
		return say("this copy of the map is tilted, not supported yet")
	end
	if not root or not hum or hum.Health <= 0 then
		release()
		D.born = os.clock()
		return say("dead")
	end

	local items, held = hotbar()
	if not items or #items < 1 then return say("cannot read the hotbar") end
	local primary, secondary, melee
	for _, g in items do
		if guns[g.name].melee > 0 then
			melee = melee or g
		elseif g.order == 1 then
			primary = g
		else
			secondary = secondary or g
		end
	end
	primary, secondary, melee =
		primary or {name = "Assault Rifle", ammo = 0, res = 0},
		secondary or {name = "Handgun", ammo = 0, res = 0},
		melee or {name = "Fists", ammo = 1e6, res = 1}
	local loadout = {primary, secondary, melee}
	local slot = state.slot or 0
	for i, g in loadout do if g.name == held then slot = i - 1 end end
	local g = loadout[slot + 1]
	local weapon = guns[g.name]
	local now = os.clock()

	-- the hotbar gives us ammo but no timers, count those down here
	if state.slot ~= slot then
		state.eq, state.rl, state.cd, state.slot = weapon.equip, false, 0, slot
	elseif state.ammo and g.ammo < state.ammo then
		state.cd = weapon.cooldown
		state.rl = false
		state.shot = now
		if D.ghost then for _ = 1, state.ammo - g.ammo do hitGhost(g.name) end end
	end
	if state.rl and (g.ammo > (state.ammo or 0) and weapon.seg == 0 or state.rel <= 0) then state.rl = false end
	state.ammo = g.ammo
	if g.ammo <= 0 and g.res > 0 and not state.rl and weapon.melee == 0 and state.eq <= 0 then
		state.rl, state.rel = true, weapon.rl
	end
	if state.hp and hum.Health < state.hp - 1 then state.hurt = now end
	state.hp = hum.Health
	-- sliding downhill resets the timer
	if state.slide > 0 and D.org then
		local y = root.Position.Y - 3 - D.org.Y
		if y < state.sy - 1 then
			state.slide, state.sy = 1, y
		else
			state.sy = math.max(state.sy, y)
		end
	end
	for _, k in {"eq", "rel", "cd", "slide", "slcd"} do state[k] = math.max(0, state[k] - DT) end

	local yaw, pitch = look()
	if D.turn then
		local s = D.stats
		s.turns = (s.turns or 0) + 1
		s.turn_off = (s.turn_off or 0) + math.deg(math.abs(wrap(D.turn.yaw - yaw)) + math.abs(D.turn.pit - pitch))
	end
	-- the brain works in the captured map axes: world yaw = local yaw + D.yawOff
	local feetW = root.Position - Vector3.new(0, 3, 0)
	local pos = toLocal(feetW)
	local self = {
		nomel = D.gunsonly, alive = true, pos = pos, vel = unrotV(root.AssemblyLinearVelocity), hp = hum.Health,
		yaw = wrap(yaw - D.yawOff), pit = pitch, gun = g.name, gnd = hum.FloorMaterial ~= Enum.Material.Air,
		slide = state.slide, slcd = state.slcd, low = state.low or 0, ads = state.ads,
		cd = state.cd, rl = state.rl, rel = state.rel, eq = state.eq, oob = 0,
		t = math.min(os.clock() - D.born, 40), pdx = state.pdx, slot = slot,
		guns = {primary.name, secondary.name, melee.name}, ammo = {primary.ammo, secondary.ammo, 1e6}, res = {primary.res, secondary.res, 0},
		lidar = {}, df = 0, dfc = 0,
		mrx = state.mk > 0 and math.sin((state.mk - 1) * math.pi / 4) or 0,
		mrz = state.mk > 0 and math.cos((state.mk - 1) * math.pi / 4) or 0,
		vy = D.vy or 0, vp = D.vp or 0, lock = D.lock, sn = state.sn,
	}
	local eye = feetW + Vector3.new(0, self.low > 0 and 3.5 or 4.5, 0)
	for i, a in rays do
		local y = yaw + a[1]
		local h = workspace:Raycast(eye,
			Vector3.new(math.sin(y) * math.cos(a[2]), math.sin(a[2]), math.cos(y) * math.cos(a[2])) * 60, D.rp)
		self.lidar[i] = h and h.Distance / 60 or 1
	end

	-- several duels can be running in the same server
	local mates, count = {}, 0
	local env, team = me:GetAttribute("EnvironmentID"), me:GetAttribute("TeamID")
	if env == nil or team == nil then
		D.ghost, D.foes, D.M, D.A = nil, nil, nil, nil
		release()
		return say("waiting for duel and team data")
	end
	-- gather everyone, then rank enemies so a 4v4/5v5 still feeds the brain the three that matter
	local ranked = {}
	for _, p in Players:GetPlayers() do
		local other = p.Character
		local r, h = other and other:FindFirstChild("HumanoidRootPart"), other and other:FindFirstChildOfClass("Humanoid")
		if p ~= me and r and h and p:GetAttribute("EnvironmentID") == env and p:GetAttribute("TeamID") ~= nil then
			local lookDir = unrotV(r.CFrame.LookVector)
			local head = other:FindFirstChild("Head")
			local wp = r.Position - Vector3.new(0, 3, 0)
			local q = toLocal(wp)
			local rv = unrotV(r.AssemblyLinearVelocity)
			local ent = {
				alive = h.Health > 0, pos = q, kpos = q, wp = wp, part = r, vel = rv, kvel = rv,
				hp = h.Health, yaw = math.atan2(lookDir.X, lookDir.Z),
				pit = head and math.asin(math.clamp(head.CFrame.LookVector.Y, -1, 1)) or 0,
				gun = gunOf(p), rl = false, eq = 0, ads = 0, slide = 0,
				gnd = h.FloorMaterial ~= Enum.Material.Air, loud = false, low = 0,
			}
			ent.id = p
			local dist = (wp - feetW).Magnitude
			checkKatana(p, other, ent, dist)
			if p:GetAttribute("TeamID") ~= team then
				count += 1
				local toUs = pos - q
				local threat = 0
				if ent.alive and toUs.Magnitude > 0.1 then
					local u, ep = toUs.Unit, ent.pit or 0
					if math.sin(ent.yaw) * math.cos(ep) * u.X + math.sin(ep) * u.Y + math.cos(ent.yaw) * math.cos(ep) * u.Z > PRO.threatDot then threat = 1 end
				end
				local vis = ent.alive and (clear(eye, wp + Vector3.new(0, 4.7, 0)) or clear(eye, wp + Vector3.new(0, 2.5, 0))) and 1 or 0
				table.insert(ranked, {
					ent = ent, i = count, vis = vis, threat = threat,
					low = (ent.hp or 150) <= PRO.lowHp and 1 or 0, dist = dist,
				})
			elseif #mates < 2 then
				table.insert(mates, ent)
			end
		end
	end
	-- stable on ties: index breaks equal rank so fixture order is preserved
	table.sort(ranked, function(a, b)
		if a.vis ~= b.vis then return a.vis > b.vis end
		if a.threat ~= b.threat then return a.threat > b.threat end
		if a.low ~= b.low then return a.low > b.low end
		if a.dist ~= b.dist then return a.dist < b.dist end
		return a.i < b.i
	end)
	local foes = {}
	for i = 1, math.min(#ranked, 3) do foes[i] = ranked[i].ent end
	D.real = count
	-- practice target: with nobody in the duel, walk the stored practice target as the opponent
	if count > 0 then
		D.ghost = nil
	elseif opts.target then
		local gs = _stepGhost(DT, pos)
		table.insert(foes, {
			alive = true, pos = gs.pos, kpos = gs.pos, wp = toWorld(gs.pos), ghost = true,
			vel = gs.vel, kvel = gs.vel, hp = gs.hp, yaw = gs.yaw or 0, pit = 0,
			gun = "Handgun", rl = false, eq = 0, ads = 0, slide = 0, gnd = true,
			loud = false, low = 0, df = gs.df or 0, dfc = gs.dfc or 0, id = gs.tag,
		})
	else
		D.ghost = nil
		D.foes, D.M, D.A = nil, nil, nil
		release()
		return say("waiting for an opponent in your duel")
	end

	if opts.pro then
		for id, tr in D.trk do if now - tr.t > PRO.trkDrop then D.trk[id] = nil end end
		for _, f in foes do
			if f.alive then updateTrack(f.id or "target", f.wp, rotV(f.vel), eye, now, f.gnd) end
		end
	end

	for _, f in foes do
		local feet = f.wp
		f.vis = f.alive and (clear(eye, feet + Vector3.new(0, 4.7, 0)) or clear(eye, feet + Vector3.new(0, 2.5, 0)))
		-- don't restart the reaction timer on a quick peek
		local id = f.id or "target"
		local seen = seenAt[id] or {last = -9}
		seenAt[id] = seen
		if f.vis then
			if now - seen.last > 0.5 then seen.from = now end
			seen.last = now
			f.vis = now - seen.from >= opts.react
		end
	end

	-- one row for us, then up to 3 opponents and 2 teammates
	local x, y = Brain.inputs(D.map, self, foes, mates)
	local act = Brain.pick(Brain.forward(x, y), D.heat)
	if D.gunsonly and act.slot == 3 then act.slot = slot == 2 and 1 or 0 end
	-- slot is 0/1/2 here, act.slot is 1/2/3 with 0 for no swap
	local seen = false
	for _, f in foes do if f.vis and f.alive then seen = true end end
	local other = slot < 2 and loadout[2 - slot] or nil
	local otherLoaded = other ~= nil and other.ammo > 0 and guns[other.name].melee == 0
	local empty = g.ammo <= 0
	if slot < 2 and opts.swap then
		local loaded = otherLoaded
		if seen and empty and loaded then
			act.slot = 2 - slot
			D.stats.swaps = (D.stats.swaps or 0) + (state.eq <= 0 and 1 or 0)
		elseif not seen and state.sn > 0.5 and slot == 1 and primary.ammo <= 0 and primary.res > 0 then
			act.slot = 1
		elseif seen and not empty and act.slot == 2 - slot and not loaded then
			act.slot = 0
		elseif empty and act.slot == 2 - slot and not loaded then
			act.slot = 0
		end
	end
	-- reloading with someone close: finish on the other gun and swap back once they are out of view
	local nearVis, nearGun, nearBlade = 999, 999, 999
	for _, f in foes do
		if f.alive and f.vis then
			local d = (f.wp - feetW).Magnitude
			nearVis = math.min(nearVis, d)
			local fg = guns[f.gun]
			if fg and fg.melee > 0 then nearBlade = math.min(nearBlade, d) else nearGun = math.min(nearGun, d) end
		end
	end
	-- reloading or hurting widens the gun gap: hold the line from farther out without giving ground
	local spaceGunKeep = (state.rl and PRO.spaceReload)
		or ((state.hp or 100) <= PRO.lowHp and PRO.spaceLowHp)
		or PRO.spaceGun
	if slot < 2 then
		if state.bail ~= nil and slot == state.bail then state.bail = nil end
		if opts.swap and state.bail == nil and state.rl and not empty and otherLoaded
			and g.ammo <= weapon.mag * math.max(0.5, opts.reload) and nearVis < 35
			and (act.slot == 0 or act.slot == slot + 1) then
			act.slot = 2 - slot
			state.bail = slot
			D.stats.save_swaps = (D.stats.save_swaps or 0) + 1
		elseif opts.swap and not seen and state.sn > 0.5 and state.bail ~= nil and slot == 1 - state.bail then
			local back = state.bail + 1
			local bg = loadout[back]
			if bg and (bg.ammo > 0 or bg.res > 0) then
				act.slot = back
			else
				state.bail = nil
			end
		end
	end
	if not opts.jump then act.jump = 0 end
	if not opts.slide then act.low = 0 end
	D.A, D.M, D.foes = act, self, foes

	local dy, dp = info.yaw[act.yaw + 1], info.pitch[act.pitch + 1]
	local aimYaw, aimPitch = wrap(yaw + dy), math.clamp(pitch + dp, -1.35, 1.35)
	-- a player behind a wall can line up better than the one we can see
	local lock, near, hidden, raised = false, 9, 9, false
	local aimDir = Vector3.new(math.sin(aimYaw) * math.cos(aimPitch), math.sin(aimPitch), math.cos(aimYaw) * math.cos(aimPitch))
	-- the brain action is quantized; the hidden-near guard must read the real camera line
	local camDir = cam.CFrame.LookVector
	local best, bestAngle, prev, prevAngle = nil, math.huge, nil, math.huge
	for _, e in foes do
		if e.alive then
			local toBody = (e.wp + Vector3.new(0, 3, 0) - eye).Unit
			local angle = math.acos(math.clamp(toBody:Dot(aimDir), -1, 1))
			local camAng = math.acos(math.clamp(toBody:Dot(camDir), -1, 1))
			if e.vis then
				lock = true
				if camAng < near then near = camAng end
				local score = angle
				if opts.pro then
					local toUs = pos - e.pos
					if toUs.Magnitude > 0.1 then
						local u, ep = toUs.Unit, e.pit or 0
						local dot = math.sin(e.yaw) * math.cos(ep) * u.X + math.sin(ep) * u.Y + math.cos(e.yaw) * math.cos(ep) * u.Z
						if dot > PRO.threatDot then score -= PRO.threatBonus end
					end
					if (e.hp or 150) <= PRO.lowHp then score -= PRO.lowBonus end
					if state.tid ~= nil and e.id == state.tid then score -= PRO.stickyBonus end
				end
				if score < bestAngle then best, bestAngle = e, score end
			else
				if camAng < hidden then hidden = camAng end
			end
			if state.tid ~= nil and e.id == state.tid then prev, prevAngle = e, angle end
		end
	end
	if lock and hidden < 0.26 and near > 0.26 then lock = false end
	-- stay on the last target while it is still in view and not much further off the aim line
	local target, peekHold = nil, false
	if best then
		target = best
		if not opts.pro and prev and prev.vis and prevAngle <= bestAngle + 0.12 then target = prev end
	elseif opts.pro and opts.peek and prev and prev.alive and not prev.vis then
		local seen = seenAt[prev.id or "target"]
		local age = seen and (now - seen.last) or 99
		if age >= 0 and age <= PRO.peekKeep and (prev.wp - feetW).Magnitude <= PRO.peekDist then
			target, peekHold = prev, true
		end
	end
	raised = target ~= nil and (target.df or 0) > 0
	state.tid = target and target.id or nil
	D.peek = peekHold
	if (lock or peekHold) and target then
		D.aim = {id = target.id, part = target.part, ghost = target.ghost or false, hold = peekHold}
		D.aimId = target.id
	else
		D.aim, D.aimId = nil, nil
	end
	if lock or state.sn <= 0 then state.ky, state.kp = yaw, pitch end
	state.sn = lock and 0 or state.sn + DT

	-- once we lose sight of them, hold the angle for 0.3s then look down the route
	local ahead = Brain.ahead(D.map, self, foes) - pos
	local flat = Vector3.new(ahead.X, 0, ahead.Z)
	local dist = flat.Magnitude
	state.lv = state.lv * 0.8 + (dist > 3 and flat / dist * 0.2 or Vector3.zero)
	if lock then
		local err, t = math.rad(opts.err) * 4, os.clock() * 0.9
		D.turn = {yaw = aimYaw + math.noise(t, 1.7) * err, pit = aimPitch + math.noise(t, 9.3) * err * 0.6}
	elseif D.peek then
		local ty, tp = trackAim()
		local err, t = math.rad(opts.err) * 4, os.clock() * 0.9
		if ty then
			D.turn = {yaw = ty + math.noise(t, 1.7) * err, pit = tp + math.noise(t, 9.3) * err * 0.6}
		else
			D.turn = {yaw = state.ky, pit = state.kp}
		end
	elseif state.sn < 0.3 then
		D.turn = {yaw = state.ky, pit = state.kp}
	else
		D.turn = {
			yaw = state.lv.Magnitude > 0.3 and wrap(math.atan2(state.lv.X, state.lv.Z) + D.yawOff) or yaw,
			pit = dist > 3 and math.clamp(math.atan2(ahead.Y + 4.5 - (self.low > 0 and 3.5 or 4.5), math.max(dist, 6)), -0.5, 0.5)
				or 0,
		}
	end
	D.lock, state.pdx, state.mk =
		lock, {math.clamp(wrap(D.turn.yaw - yaw), -0.6, 0.6), math.clamp(D.turn.pit - pitch, -0.6, 0.6)}, act.move
	if raised then D.stats.held = (D.stats.held or 0) + 1 end

	-- route says move but we are barely moving and the wall ahead is close: hop and side-step
	local rootVel = root.AssemblyLinearVelocity
	local hspeed = math.sqrt(rootVel.X * rootVel.X + rootVel.Z * rootVel.Z)
	local airTime = self.gnd and 0 or (state.airTime or 0) + DT
	-- spacing hold: with a gun out inside keep range, holding ground is deliberate, not being stuck
	local moveFw = act.move > 0 and math.cos((act.move - 1) * math.pi / 4) or 0
	local spacingHold = opts.pro and weapon.melee == 0 and moveFw > 0.38
		and (nearGun <= spaceGunKeep or nearBlade <= PRO.spaceBlade)
	-- pro climb: hidden near a map-verified ledge; commit, jump at the face, slide-jump the tall ones
	local djWeapon = melee.name == "Fists" or melee.name == "Bow" or melee.name == "Daggers"
	local climbing = false
	if state.climb then
		local t = state.climb.t
		local age = now - state.climb.at
		if not opts.pro or not opts.jump or seen or peekHold or lock or age > PRO.climbTimeout then
			state.climb, state.climbEnd = nil, now + PRO.climbCooldown
		elseif state.climb.jumped and self.gnd and now - state.climb.jumpedAt > 0.2 then
			if pos.Y >= t.y - 0.45 then
				D.stats.climbs = (D.stats.climbs or 0) + 1
				state.climb, state.climbEnd = nil, now + PRO.climbDoneGap
			else
				state.climb, state.climbEnd = nil, now + PRO.climbCooldown
			end
		end
	end
	if not state.climb and opts.pro and opts.jump and Brain.climb and not seen and not peekHold and not lock
		and self.gnd and act.move > 0 and now - (state.climbEnd or -9) >= PRO.climbCooldown then
		local slideOn = opts.slide and opts.hop
		local maxRise = djWeapon and PRO.climbDJMax or (slideOn and PRO.climbSlideMax or PRO.climbPlainMax)
		local t = Brain.climb(D.map, pos, yaw, maxRise)
		if t and t.dist <= PRO.climbSlideDist then
			state.climb = {t = t, at = now, jumped = false, slid = false, djed = false}
		end
	end
	climbing = state.climb ~= nil
	local smartJump, smartDir = false, 0
	if opts.smart and act.move > 0 and self.gnd and not spacingHold and not climbing
		and (not seen or nearVis > PRO.jumpCombatDist) then
		if hspeed < 6 then
			local hi = ((act.move - 1) * 2) % 16
			local c = math.min(self.lidar[hi * 3 + 2] or 1, self.lidar[hi * 3 + 3] or 1)
			if c < 0.14 then
				smartJump = true
				smartDir = (math.floor(now * 3) % 2 == 0) and 1 or -1
				D.stats.unstick = (D.stats.unstick or 0) + 1
			end
		end
	end
	-- stuck watchdog: the route says walk, the wall sensor is silent, but the root has not
	-- moved for stuckWindow. hop once, then hold a side-step for unstickTime; sides alternate
	-- and actions keep unstickMinGap between them.
	local watchdogJump, watchdogDir = false, 0
	if opts.smart and not spacingHold and not climbing then
		if act.move > 0 and hspeed < PRO.stuckSpeed then
			local anchor = state.stuckPos
			if not anchor then
				state.stuckPos, state.stuckAt = root.Position, now
			else
				local dx, dz = root.Position.X - anchor.X, root.Position.Z - anchor.Z
				if dx * dx + dz * dz > PRO.stuckMove * PRO.stuckMove then
					state.stuckPos, state.stuckAt = root.Position, now
				elseif now - state.stuckAt >= PRO.stuckWindow and now - (state.unstickAt or -9) >= PRO.unstickMinGap then
					state.unstickAt, state.unstickUntil = now, now + PRO.unstickTime
					state.unstickSide = -(state.unstickSide or 1)
					state.unstickJump = true
					state.stuckPos, state.stuckAt = root.Position, now
					D.stats.unstick = (D.stats.unstick or 0) + 1
				end
			end
		else
			state.stuckPos, state.stuckAt = nil, nil
		end
		if now < (state.unstickUntil or 0) then
			watchdogDir = state.unstickSide or 1
			if state.unstickJump then
				watchdogJump = not seen or nearVis > PRO.jumpCombatDist
				state.unstickJump = false
			end
		end
	end
	local angle = (act.move - 1) * math.pi / 4
	local fw, rt = act.move > 0 and math.cos(angle) or 0, act.move > 0 and -math.sin(angle) or 0
	-- pro spacing: with a gun out, stop walking in and backpedal off a blade; the strafe carries the dodge
	if opts.pro and weapon.melee == 0 and fw > 0 and not climbing then
		local blockedBack = math.min(self.lidar[26] or 1, self.lidar[27] or 1) < PRO.spaceWall
		local hardGun = PRO.spaceGunHard
		if state.rl then hardGun = PRO.spaceReloadHard
		elseif (state.hp or 100) <= PRO.lowHp then hardGun = PRO.spaceLowHard end
		local hard = nearGun <= hardGun or nearBlade <= PRO.spaceBladeHard
		if hard then
			if blockedBack then fw = 0 else fw = -1 end
		elseif nearGun <= spaceGunKeep or nearBlade <= PRO.spaceBlade then
			fw = 0
		end
	end
	hold("W", fw > 0.38)
	hold("S", fw < -0.38)
	-- pro dodge: alternate strafes on a jittered timer, flip early when hit, and avoid side walls
	local dodgeDir = 0
	if opts.pro and opts.dodge and nearVis <= PRO.dodgeDist and not climbing then
		local prevDir = state.dodgeDir
		local dir, reset = prevDir, false
		local function nextDodge()
			return now + math.clamp(PRO.dodgeBase + (math.random() * 2 - 1) * PRO.dodgeJit, PRO.dodgeMin, PRO.dodgeMax)
		end
		if dir == 0 then
			dir, reset = (math.random() < 0.5 and 1 or -1), true
		elseif now >= state.dodgeNext then
			dir, reset = -dir, true
		elseif state.hurtPending or (state.hurt and now - state.hurt < PRO.hurtWithin) then
			if now - state.dodgeFlip >= PRO.minFlip then
				dir, reset, state.hurtPending = -dir, true, false
			elseif state.hurt and now - state.hurt < PRO.hurtWithin then
				state.hurtPending = true
			end
		end
		-- lidar heading 4 is +90 degrees (left); 12 is -90 degrees (right)
		local function blocked(side)
			local h = side > 0 and 12 or 4
			return math.min(self.lidar[h * 3 + 2] or 1, self.lidar[h * 3 + 3] or 1) < PRO.dodgeWall
		end
		if dir ~= 0 and blocked(dir) then
			if not blocked(-dir) then
				dir, reset = -dir, true
			else
				dir = 0
			end
		end
		if reset then
			state.hurtPending, state.dodgeFlip, state.dodgeNext = false, now, nextDodge()
		end
		state.dodgeDir = dir
		if dir ~= 0 and dir ~= prevDir then D.stats.dodges = (D.stats.dodges or 0) + 1 end
		dodgeDir = dir
	else
		state.dodgeDir, state.hurtPending = 0, false
	end
	-- pro weave: while running outside dodge range (or unseen), strafe-feint on a jittered timer, around side walls, and air-strafe
	local roamDir = 0
	local dodging = opts.pro and opts.dodge and nearVis <= PRO.dodgeDist
	if opts.pro and not peekHold and not dodging and not climbing and hspeed > PRO.weaveSpeed
		and act.move > 0 and fw > 0.38 then
		local prevDir = state.weaveDir or 0
		local dir = prevDir
		local function blocked(side)
			local h = side > 0 and 12 or 4
			return math.min(self.lidar[h * 3 + 2] or 1, self.lidar[h * 3 + 3] or 1) < PRO.dodgeWall
		end
		local function nextWeave()
			local pace = math.clamp(1 - (hspeed - 16) * PRO.weavePace, PRO.weavePaceMin, PRO.weavePaceMax)
			return now + math.clamp((PRO.weaveBase + (math.random() * 2 - 1) * PRO.weaveJit) * pace, PRO.weaveMin, PRO.weaveMax)
		end
		if dir == 0 then
			dir = math.random() < 0.5 and 1 or -1
			state.weaveNext = nextWeave()
		elseif now >= (state.weaveNext or 0) then
			if math.random() < PRO.weaveFlip then dir = -dir end
			state.weaveNext = nextWeave()
		end
		if dir ~= 0 and blocked(dir) then
			if not blocked(-dir) then
				dir = -dir
				state.weaveNext = nextWeave()
			else
				dir = 0
			end
		end
		state.weaveDir = dir
		if dir ~= 0 and dir ~= prevDir then D.stats.weaves = (D.stats.weaves or 0) + 1 end
		roamDir = dir
	else
		state.weaveDir = 0
	end
	if watchdogDir ~= 0 then
		hold("D", watchdogDir > 0)
		hold("A", watchdogDir < 0)
	elseif dodgeDir ~= 0 then
		hold("D", dodgeDir > 0)
		hold("A", dodgeDir < 0)
	elseif smartDir ~= 0 then
		hold("D", smartDir > 0)
		hold("A", smartDir < 0)
	elseif roamDir ~= 0 then
		hold("D", roamDir > 0)
		hold("A", roamDir < 0)
	else
		hold("D", rt > 0.38)
		hold("A", rt < -0.38)
	end
	-- climb steering overrides the brain's travel keys while a ledge is locked in
	local climbSlide, climbDist = false, 999
	if climbing then
		local t = state.climb.t
		local dx, dz = t.x - pos.X, t.z - pos.Z
		climbDist = math.sqrt(dx * dx + dz * dz)
		if climbDist > 1e-4 then
			local sy, cy = math.sin(yaw), math.cos(yaw)
			local dfw, drt = (dx * sy + dz * cy) / climbDist, (-dx * cy + dz * sy) / climbDist
			hold("W", dfw > PRO.climbSteer)
			hold("S", dfw < -PRO.climbSteer)
			hold("D", drt > PRO.climbSteer)
			hold("A", drt < -PRO.climbSteer)
		end
		climbSlide = t.rise > PRO.climbPlainMax and opts.slide and opts.hop and self.gnd and not state.climb.slid
			and state.slide <= 0 and state.slcd <= 0 and climbDist <= PRO.climbSlideDist
		if climbSlide then state.climb.slid = true end
	end
	-- route lookahead shared by the ledge slide and parkour checks
	local rq, rq1, rpd
	if opts.pro and not seen and not peekHold and not lock and self.gnd and act.move > 0 and fw > 0.38
		and hspeed > PRO.parkourSpeed then
		rq, rq1, rpd = Brain.route(D.map, self, foes)
	end
	local dropAhead = rq ~= nil and math.min(rq.Y, rq1.Y) < pos.Y - PRO.dropEdge
	-- pro slide start: hidden and sprinting, fire a slide on a jittered cadence, any landing or a route drop
	local proSlide, landed = false, state.air and self.gnd
	if opts.pro and opts.slide and opts.hop and not seen and not peekHold and not lock and not climbing
		and self.gnd and act.low == 0 and act.jump ~= 1 and act.move > 0 and fw > 0.38
		and hspeed > PRO.slideInSpeed and state.slide <= 0 and state.slcd <= 0 then
		if landed or dropAhead then
			proSlide, state.slideInLast = true, now
			state.slideInAt = now + PRO.slideInBase + math.random() * PRO.slideInJit
		else
			if state.slideInAt == nil then
				state.slideInAt = now + PRO.slideInBase + math.random() * PRO.slideInJit
			end
			if now >= state.slideInAt and now - (state.slideInLast or -9) >= PRO.slideInGap then
				proSlide, state.slideInLast = true, now
				state.slideInAt = now + PRO.slideInBase + math.random() * PRO.slideInJit
			end
		end
	else
		state.slideInAt = nil
	end
	-- pro slide-hop: jump out of a slide while it still carries speed; never inside a visible close fight
	local combatClose = seen and nearVis <= PRO.jumpCombatDist
	local jumpReady = now - (state.jumpAt or -9) >= PRO.jumpGap
	local canSlide = (act.low == 1 or proSlide or climbSlide) and self.gnd and state.slide <= 0 and state.slcd <= 0
		and (act.move > 0 or climbing)
	local slideHop = opts.pro and opts.hop and act.jump ~= 1 and jumpReady and not combatClose
		and state.slide >= PRO.hopMin
		and state.slide <= math.min(PRO.hopMax, state.hopAt or PRO.hopMax)
		and self.gnd and act.move > 0 and hspeed > PRO.hopSpeed
	if slideHop then D.stats.hops = (D.stats.hops or 0) + 1 end
	-- pro hurt-hop: a fresh hit while grounded hops to break long-range tracking; not toe-to-toe beside a blade
	local hurtHop = false
	if opts.pro and opts.hop and jumpReady and state.hurt and now - state.hurt <= PRO.hurtHopWithin
		and self.gnd and state.slide <= 0 and not canSlide and not peekHold
		and now - (state.hurtHopLast or -9) >= PRO.hurtHopGap and act.jump ~= 1 and not slideHop
		and (not seen or nearVis > PRO.hurtHopNear) then
		hurtHop, state.hurtHopLast = true, now
		D.stats.dodgeHops = (D.stats.dodgeHops or 0) + 1
	end
	-- pro climb jump: at the wall face; tall ledges wait for the slide window, double-jump weapons mantle below the lip
	local climbJump, climbDJ = false, false
	if climbing then
		local t = state.climb.t
		local tallSlide = t.rise > PRO.climbPlainMax and opts.slide and opts.hop
		if self.gnd and jumpReady and climbDist <= PRO.climbWallDist then
			if not tallSlide or (state.slide >= PRO.hopMin and state.slide <= PRO.hopMax) then climbJump = true end
		end
		if not self.gnd and djWeapon and state.climb.jumped and not state.climb.djed and jumpReady
			and airTime >= PRO.djDelay and pos.Y < t.y - 0.05 then
			climbDJ = true
		end
	end
	-- pro peek height: alternate standing and crouched holds so a repeat peek is not at the same height
	if D.peek and not state.wasPeek then state.peekLow = not state.peekLow end
	state.wasPeek = D.peek and true or false
	local peekCrouch = opts.pro and opts.peek and D.peek and state.peekLow and state.slide <= 0 and not canSlide
	-- pro parkour: out of sight and sprinting, hop only for a real rise, wall or map gap; no flat-ground cadence
	local parkourJump = false
	if opts.pro and opts.jump and self.gnd and not seen and not peekHold and not lock and state.slide <= 0
		and not climbing and act.move > 0 and fw > 0.38 and hspeed > PRO.parkourSpeed and act.jump ~= 1 and not canSlide then
		if not rq then rq, rq1, rpd = Brain.route(D.map, self, foes) end
		local routeUp = math.max(rq.Y, rq1.Y) - pos.Y
		local frontWall = math.min(self.lidar[2] or 1, self.lidar[3] or 1)
		local sideWall = math.min(self.lidar[14] or 1, self.lidar[15] or 1, self.lidar[38] or 1, self.lidar[39] or 1)
		local gapAhead = rpd >= 12 and (rq - rq1).Magnitude > PRO.gapHopDist and (rq1 - pos).Magnitude <= PRO.gapNear
		local gapOk = now - (state.parkourLast or -9) >= PRO.parkourGap and jumpReady
		if gapOk and (routeUp > PRO.wallHopUp or gapAhead or frontWall < PRO.wallHopDist or sideWall < PRO.sideWallDist) then
			parkourJump = true
			state.parkourLast = now
			D.stats.parkour = (D.stats.parkour or 0) + 1
		end
	end
	-- pro double jump: Fists, Bow and Daggers give a second air jump; use it at the fall of a hidden sprint or a fresh hit
	local doubleJump = false
	if opts.pro and opts.jump and jumpReady and not self.gnd and djWeapon and not climbing
		and rootVel.Y < PRO.djFall and airTime >= PRO.djDelay and now - (state.doubleJumpAt or -9) >= PRO.djGap and not peekHold
		and ((not seen and not lock and hspeed > PRO.parkourSpeed and act.move > 0)
			or (state.hurt and now - state.hurt <= PRO.hurtHopWithin and (not seen or nearVis > PRO.hurtHopNear))) then
		doubleJump, state.doubleJumpAt = true, now
		D.stats.doubleJumps = (D.stats.doubleJumps or 0) + 1
	end
	-- brain jump only when it has a job: finish a slide out of combat, or clear a wall ahead, one at a time
	local brainJump = act.jump == 1
	if opts.pro and brainJump then
		if climbing then
			brainJump = false
		else
			local wallAhead = math.min(self.lidar[2] or 1, self.lidar[3] or 1) < PRO.wallHopDist
			local slideCancel = self.gnd and state.slide >= PRO.hopMin and not combatClose
			if not slideCancel and (combatClose or not jumpReady or not self.gnd or not wallAhead) then
				brainJump = false
			end
		end
	end
	if climbDJ then
		state.climb.djed = true
		D.stats.doubleJumps = (D.stats.doubleJumps or 0) + 1
	end
	state.airTime = airTime
	local jumpNow = brainJump or (smartJump and jumpReady) or slideHop or hurtHop or doubleJump or watchdogJump or parkourJump
		or climbJump or climbDJ
	if jumpNow then
		if climbing and not state.climb.jumped then state.climb.jumped, state.climb.jumpedAt = true, now end
		state.jumpAt = now
	end
	hold("Space", jumpNow)
	if canSlide then
		hold("C", true)
		state.slide, state.slcd, state.sy = 1, 1.25, pos.Y
		state.hopAt = PRO.hopMax - math.random() * PRO.hopJit
		D.stats.slides = (D.stats.slides or 0) + 1
	elseif slideHop or jumpNow then
		hold("C", false)
	elseif act.low == 2 or peekCrouch then
		hold("C", true)
	elseif state.slide <= 0.6 then
		hold("C", false)
	end
	if jumpNow then state.slide = 0 end
	state.low = (act.low == 2 or state.slide > 0 or peekCrouch) and 1 or 0
	state.air = not self.gnd
	local ads = opts.zoom and lock and act.aim == 1 and weapon.melee == 0 and not state.rl and state.eq <= 0
	hold("M2", ads)
	state.ads = math.clamp(state.ads + (ads and DT / 0.2 * weapon.aim_speed or -DT / 0.12), 0, 1)
	-- pro fires on its own while locked; the gate decides when the shot is on target
	local wantFire = lock and not raised and (opts.pro or act.fire == 1)
	local gateOk = true
	if wantFire and opts.pro and opts.gate then
		gateOk = false
		local eyeP = cam.CFrame.Position
		local lookV = cam.CFrame.LookVector
		local function inCone(at, rad)
			local d = at - eyeP
			local dist = d.Magnitude
			if dist <= 1e-3 then return false end
			local adsMul = state.ads > 0.9 and (weapon.aim_spread or 1) or 1
			local lowMul = state.low > 0 and 0.75 or 1
			local spread = math.max(0, (weapon.spread or 0) * math.min(adsMul, lowMul))
			local arc = math.atan(rad / dist) + math.rad(spread) + PRO.gatePad
			local ang = math.acos(math.clamp(lookV:Dot(d / dist), -1, 1))
			return ang <= arc and (weapon.melee <= 0 or dist <= PRO.meleeReach)
		end
		local at, rad
		if D.aim then at, rad = chooseAim(D.aim, eyeP) end
		if at then
			gateOk = inCone(at, rad)
		elseif D.aim then
			-- camera eye can sit off the visibility eye; test the raw head and body hitboxes
			local wp = aimFeet(D.aim)
			if wp then
				gateOk = inCone(wp + Vector3.new(0, 4.75, 0), PRO.headRad)
					or inCone(wp + Vector3.new(0, 2.0, 0), PRO.bodyRad)
			end
		end
		if not gateOk then D.stats.gated = (D.stats.gated or 0) + 1 end
	end
	local fire = wantFire and gateOk
	hold("M1", fire)
	if weapon.melee > 0 and wantFire and state.cd <= 0 and state.eq <= 0 and gateOk then
		state.cd = weapon.cooldown
		if D.ghost then hitGhost(g.name) end
	end
	for i = 1, 3 do hold(tostring(i), act.slot == i and slot ~= i - 1) end

	-- top up out of sight if nobody is close
	local nearest = 999
	for _, f in foes do if f.alive then nearest = math.min(nearest, (f.pos - pos).Magnitude) end end
	local canReload = weapon.melee == 0 and g.ammo < weapon.mag and g.res > 0 and state.eq <= 0
		and (act.slot == 0 or act.slot == slot + 1)
	local topUp = not seen and state.sn > 0.5 and g.ammo <= weapon.mag * opts.reload and nearest > 25
	if canReload and not state.rl and (g.ammo <= 0 or act.reload == 1 or topUp) then state.rl, state.rel = true, weapon.rl end
	-- R can get ignored mid reload, tap it again if the ammo hasn't changed
	if canReload and state.rl and state.rgun ~= g.name then
		state.rgun, state.rtap = g.name, 0
		D.stats.reloads = (D.stats.reloads or 0) + 1
	elseif not state.rl then
		state.rgun = nil
	end
	if canReload and state.rl and now - (state.rtap or 0) > 0.4 then state.rtap = now end
	hold("R", canReload and state.rl and now - (state.rtap or 0) < 0.1)
	D.stats.steps = (D.stats.steps or 0) + 1
	say(("%s   %s %d   %s\nshots on target %d/%d   targets down %d"):format(
		D.map.h.name, g.name, g.ammo, count > 0 and (count .. " opponent(s) in duel") or "practice target", (D.stats.hits or 0), (D.stats.shots or 0), (D.stats.kills or 0)))
	return
end

D.kx, D.ky = nil, nil
local function calibrate()
	local old = getgenv().NLRivalsK
	if old then
		D.kx, D.ky, D.k0 = old, old, old
		return true
	end
	local samples = {}
	for _ = 1, 3 do
		local y0 = look()
		mousemoverel(80, 0)
		task.wait(0.12)
		local y1 = look()
		mousemoverel(-80, 0)
		task.wait(0.12)
		table.insert(samples, wrap(y1 - y0) / 80)
	end
	table.sort(samples)
	if math.abs(samples[1]) < 1e-5 and math.abs(samples[3]) < 1e-5 then return false end
	-- take the middle reading if two agree, moving the mouse can throw one off
	local ok = math.abs(samples[2] - samples[1]) < math.abs(samples[2]) * 0.1
		or math.abs(samples[3] - samples[2]) < math.abs(samples[2]) * 0.1
	D.kx = ok and samples[2] < -1e-4 and samples[2] or -math.rad(0.05)
	D.ky, D.k0 = D.kx, D.kx
	if ok then getgenv().NLRivalsK = D.kx end
	return true
end

local px, py, ly, _lp, lastTime, lastMode = 0, 0, nil, nil, 0, nil
-- 0.05 degrees per pixel from the hip, about 0.01 scoped in
local zoom = {2000, 10000}
D.samples = {}
local function scopeMode() return state.ads > 0.95 and "ads" or state.ads < 0.05 and "hip" or nil end
-- blend the two while zooming in
local function perPixel()
	local a = zoom[2] > 0 and math.clamp(zoom[1] / zoom[2], 0.12, 1.3) or 1
	D.adsv = D.held.M2 and math.clamp((state.ads - 0.3) / 0.7, 0, 1) or 0
	return D.k0 * (1 + (a - 1) * D.adsv)
end
local function sample()
	if os.clock() - lastTime < 0.12 then return end
	local y, p, m = look()
	m = scopeMode()
	if ly and m and m == lastMode and os.clock() - lastTime < 0.3 and math.abs(px) > 25 and math.abs(p) < 1.1 then
		local turn = wrap(y - ly)
		if math.abs(turn) < 1.2 then
			if #D.samples < 400 then table.insert(D.samples, {m, px, math.deg(turn), cam.FieldOfView}) end
			if m == "ads" then
				zoom[1] = math.max(zoom[1], 0) * 0.95 + px * turn / D.k0
				zoom[2] = zoom[2] * 0.95 + px * px
			end
		end
	end
	ly, _lp, px, py, lastTime, lastMode = y, p, 0, 0, os.clock(), m
end

local rx, ry, vx, vy = 0, 0, 0, 0
-- smooth damp, top is in radians/sec
local function ease(off, v, t, top, dt)
	local o = 2 / t
	local x = o * dt
	local e = 1 / (1 + x + 0.48 * x * x + 0.235 * x * x * x)
	local c = math.clamp(-off, -top * t, top * t)
	local q = (v + o * c) * dt
	return -c + (c + q) * e, (v - o * q) * e
end

table.insert(D.cons, RunService.RenderStepped:Connect(function(dt)
	if D.ghost and D.on and D.lock and D.org then
		local gp = toWorld(D.ghost.pos)
		local p, visible = cam:WorldToViewportPoint(gp + Vector3.new(0, 5.7, 0))
		local q = cam:WorldToViewportPoint(gp)
		local h = math.abs(q.Y - p.Y)
		box.Visible, box.Size, box.Position = visible, Vector2.new(h * 0.55, h), Vector2.new(p.X - h * 0.275, p.Y)
	else
		box.Visible = false
	end
	if not D.on or D.menu or not D.turn or not D.kx or not isrbxactive()
		or UIS.MouseBehavior ~= Enum.MouseBehavior.LockCenter then
		vx, vy, D.vy, D.vp = 0, 0, 0, 0
		return
	end
	local y, p = look()
	dt = math.min(dt, 0.05)
	local mx, my
	local active = D.lock or D.peek
	local speed = active and opts.aim or opts.look
	local t, top
	if D.peek then
		t, top = (opts.pro and 0.09 or 0.1) / speed, (opts.pro and 8 or 7) * speed
	elseif D.lock then
		if opts.pro and opts.track then t, top = 0.075 / speed, 10 * speed
		else t, top = 0.1 / speed, 7 * speed end
	else
		t, top = 0.25 / speed, 4 * speed
	end
	local ty, tp, live
	if active and opts.track then ty, tp, live = trackAim() end
	if not ty then ty, tp, live = D.turn.yaw, D.turn.pit, false end
	if live then
		local err, tt = math.rad(opts.err) * 4, os.clock() * 0.9
		ty += math.noise(tt, 1.7) * err
		tp += math.noise(tt, 9.3) * err * 0.6
	end
	mx, vx = ease(wrap(ty - y), vx, t, top, dt)
	my, vy = ease(tp - p, vy, t, top * 0.6, dt)
	D.vy, D.vp = vx, vy
	D.kx = perPixel()
	rx += mx / D.kx
	ry += my / D.kx
	-- keep the fraction of a pixel for the next frame
	local ix, iy = math.round(rx), math.round(ry)
	rx, ry = math.clamp(rx - ix, -1, 1), math.clamp(ry - iy, -1, 1)
	if ix ~= 0 or iy ~= 0 then
		mousemoverel(ix, iy)
		px += ix
		py += iy
	end
	sample()
end))

local function changed() if D.changed then D.changed(D.on) end end
function D.start()
	if D.on or D.dead then return end
	D.on, D.born = true, os.clock()
	state.tid, state.bail, state.rgun = nil, nil, nil
	state.dodgeDir, state.dodgeNext, state.dodgeFlip, state.hurtPending = 0, 0, -9, false
	state.stuckAt, state.stuckPos, state.unstickUntil, state.unstickAt = nil, nil, 0, -9
	state.unstickJump, state.unstickSide = false, 1
	state.peekLow, state.wasPeek = true, false
	state.hopAt, state.weaveDir, state.weaveNext, state.parkourLast, state.jumpAt = nil, 0, 0, -9, -9
	state.slideInAt, state.slideInLast, state.hurtHopLast, state.air, state.airTime, state.doubleJumpAt = nil, -9, -9, false, 0, -9
	state.climb, state.climbEnd = nil, -9
	D.trk, D.aim, D.aimId, D.peek, D.lock = {}, nil, nil, false, false
	say("getting ready")
	changed()
end
function D.stop(why)
	if not D.on then return end
	D.on = false
	release()
	say(why or "stopped, press F4 to start")
	changed()
end
function D.unload()
	if D.dead then return end
	D.on, D.dead = false, true
	release()
	for _, c in D.cons do c:Disconnect() end
	text:Remove()
	box:Remove()
	getgenv().NLRivalsAI = nil
	if D.closed then D.closed() end
end

table.insert(D.cons, UIS.InputBegan:Connect(function(input)
	if input.KeyCode == Enum.KeyCode.F4 and not D.changed then
		if D.on then D.stop() else D.start() end
	elseif input.KeyCode == Enum.KeyCode.F6 then
		D.unload()
	end
end))

task.spawn(function()
	local nextTick = os.clock()
	while not D.dead do
		if D.on then
			if D.menu then
				release()
				say("paused while the menu is open")
			elseif not isrbxactive() then
				release()
				say("paused, click the Roblox window")
			elseif UIS.MouseBehavior ~= Enum.MouseBehavior.LockCenter then
				release()
				say("waiting for a match")
			elseif not D.kx then
				if not calibrate() then task.wait(0.5) end
				nextTick = os.clock()
			else
				local start = os.clock()
				local ok, e = pcall(decide)
				D.ms = (D.ms or 0) * 0.95 + (os.clock() - start) * 50
				D.played = (D.played or 0) + DT
				if not ok then
					release()
					D.err = e
					say("error: " .. tostring(e):sub(1, 90))
				end
			end
		end
		nextTick = math.max(nextTick + DT, os.clock())
		task.wait(nextTick - os.clock())
	end
end)

say("ready, press F4 to start")
D.info, D.dir, D.hud = info, DIR, hotbar
if mode ~= "plain" then
	local ok, e = pcall(function()
		local Library = loadstring(readfile("Nightline/Nightline.lua"), "Nightline")()
		loadstring(readfile("Nightline/rivals_menu.lua"), "rivals_menu")(D, Library)
	end)
	if not ok then
		D.changed, opts.text = nil, true
		say("the menu did not open (" .. tostring(e):sub(1, 80) .. "), press F4 to start")
	end
end

]==]
local brain = fetch("rivals_brain.lua")
local menu = [==[

-- The menu for RIVALS AI. rivals_ai.lua opens it by itself. RightShift hides it.
-- RIVALS AI by Nightline Research (etherealhub.cc/research). Apache License 2.0, keep the NOTICE file.
local S, Library = ...
local O, info, R = S.opt, S.info, S.dir
local Http, Run, UIS = game:GetService("HttpService"), game:GetService("RunService"), game:GetService("UserInputService")
local FILE = "Nightline/rivals/menu.json"

assert(Library, "Nightline.lua did not load")
if setthreadidentity then pcall(setthreadidentity, 8) end
local Options, Toggles = Library.Options, Library.Toggles
local function say(t) Library:Notify({Title = "RIVALS AI", Description = t, Time = 5}) end

local saved = {}
pcall(function() saved = Http:JSONDecode(readfile(FILE)) end)
if type(saved) ~= "table" then saved = {} end
local function start(id, default) if type(saved[id]) == type(default) then return saved[id] end return default end

local view = workspace.CurrentCamera.ViewportSize
local Window = Library:CreateWindow({Title = "Nightline Research", Footer = "RIVALS AI  ·  RightShift to hide", Center = true, AutoShow = true,
    Resizable = true, Size = UDim2.fromOffset(math.min(780, view.X - 40), math.min(540, view.Y - 60)), NotifySide = "Right", ShowCustomCursor = false})
-- RIVALS locks the mouse in a match. This frees it while the menu is open
local free = Instance.new("TextButton")
free.Name, free.Text, free.BackgroundTransparency, free.Size, free.Modal, free.Parent = "FreeMouse", "", 1, UDim2.fromOffset(0, 0), true, Library.ScreenGui

local Play, Skill, Maps, About = Window:AddTab("Play", "gamepad-2"), Window:AddTab("Skill", "sliders"), Window:AddTab("Maps", "map"), Window:AddTab("About", "book-open")

-- Play --------------------------------------------------------------------------------------------------------------------
local ai = Play:AddGroupbox({Name = "AI player", Side = "Left"})
ai:AddToggle("Play", {Text = "Let the AI play", Default = false, Tooltip = "It takes over your mouse and keyboard in a match."})
ai:AddLabel("Shortcut"):AddKeyPicker("PlayKey", {Default = start("PlayKey", "F4"), Mode = "Toggle", Text = "Let the AI play"})
ai:AddDropdown("Weapons", {Text = "Weapons", Values = {"Guns only", "Guns and melee"}, Default = start("Weapons", "Guns only"), Multi = false})
ai:AddToggle("HideMenu", {Text = "Hide the menu when it starts", Default = start("HideMenu", true), Tooltip = "The AI pauses while the menu is open, because the menu needs your mouse."})
local status = ai:AddLabel("Off", true)

local practice = Play:AddGroupbox({Name = "On your screen", Side = "Left"})
practice:AddToggle("Target", {Text = "Practice target", Default = start("Target", true), Tooltip = "Alone in a match, it hunts a drawn target that walks around the map."})
practice:AddToggle("Corner", {Text = "Status in the corner", Default = start("Corner", false), Tooltip = "Small text at the top left. Handy with the menu hidden, off for clean recordings."})

local live = Play:AddGroupbox({Name = "What it is doing", Side = "Right"})
local iGun = live:AddInfo({Icon = "crosshair", Title = "Weapon", Text = "-"})
local iEnemy = live:AddInfo({Icon = "eye", Title = "Enemy", Text = "-"})
local iMove = live:AddInfo({Icon = "compass", Title = "Decision", Text = "-"})
local iSpeed = live:AddInfo({Icon = "zap", Title = "Thinking speed", Text = "-"})

local run = Play:AddGroupbox({Name = "This session", Side = "Right"})
local stats = run:AddLabel("Nothing yet. Turn the AI on in a match.", true)
run:AddButton({Text = "Clear numbers", Func = function() S.stats, S.played = {steps = 0, shots = 0, hits = 0, kills = 0, reversals = 0, dodges = 0, hops = 0, gated = 0, unstick = 0}, 0 say("Numbers cleared") end})

-- Skill -------------------------------------------------------------------------------------------------------------------
local LEVELS = {["Full strength"] = {100, 0, 0}, ["Medium"] = {70, 250, 4}, ["Easy"] = {40, 500, 9}}
local lvl = Skill:AddGroupbox({Name = "How hard it is to beat", Side = "Left"})
lvl:AddDropdown("Level", {Text = "Level", Values = {"Full strength", "Medium", "Easy", "Custom"}, Default = start("Level", "Full strength"), Multi = false,
    Tooltip = "Make it easier so your friends have a chance."})
lvl:AddSlider("Aim", {Text = "Aim speed", Default = start("Aim", 100), Min = 20, Max = 150, Rounding = 0, Suffix = "%"})
lvl:AddSlider("React", {Text = "Reaction time", Default = start("React", 0), Min = 0, Max = 600, Rounding = 0, Suffix = " ms"})
lvl:AddSlider("Miss", {Text = "Aim error", Default = start("Miss", 0), Min = 0, Max = 15, Rounding = 1, Suffix = "°"})
local style = Skill:AddGroupbox({Name = "Play style", Side = "Left"})
style:AddSlider("Random", {Text = "Randomness", Default = start("Random", 60), Min = 10, Max = 120, Rounding = 0, Suffix = "%"})
style:AddSlider("Look", {Text = "Look around speed", Default = start("Look", 100), Min = 40, Max = 200, Rounding = 0, Suffix = "%"})
style:AddLabel("Randomness 60% is the normal setting. Lower repeats its favourite moves, higher tries more.", true)

local may = Skill:AddGroupbox({Name = "What it may do", Side = "Right"})
may:AddToggle("Zoom", {Text = "Aim down sights", Default = start("Zoom", true)})
may:AddToggle("Jump", {Text = "Jump", Default = start("Jump", true)})
may:AddToggle("Slide", {Text = "Slide and crouch", Default = start("Slide", true)})
may:AddToggle("Swap", {Text = "Swap guns when empty", Default = start("Swap", true), Tooltip = "Takes the other gun when it runs out with an enemy in view."})
may:AddToggle("Track", {Text = "Track target smoothly", Default = start("Track", true), Tooltip = "Keeps the crosshair on the target between decisions."})
may:AddToggle("Head", {Text = "Aim at the head", Default = start("Head", true), Tooltip = "Headshots when the head is visible, body otherwise."})
may:AddToggle("Smart", {Text = "Unstick when blocked", Default = start("Smart", true), Tooltip = "Hops and side-steps when the route walks into a wall."})
local rel = Skill:AddGroupbox({Name = "Reloading", Side = "Right"})
rel:AddSlider("Reload", {Text = "Reload when below", Default = start("Reload", 50), Min = 0, Max = 95, Rounding = 0, Suffix = "%"})
rel:AddLabel("Only when nobody is near or in view. An empty gun is always reloaded.", true)
local DEFAULTS = {Aim = 100, React = 0, Miss = 0, Random = 60, Look = 100, Reload = 50}
rel:AddButton({Text = "Put everything back to normal", Func = function()
    for k, v in DEFAULTS do Options[k]:SetValue(v) end
    for _, k in {"Zoom", "Jump", "Slide", "Swap", "Track", "Head", "Smart", "Pro", "Lead", "Dodge", "Hop", "Gate", "Peek"} do Toggles[k]:SetValue(true) end
    Options.Level:SetValue("Full strength") say("Back to how it was trained")
end})
local pro = Skill:AddGroupbox({Name = "Pro counters", Side = "Right"})
pro:AddToggle("Pro", {Text = "Pro movement counters", Default = start("Pro", true), Tooltip = "Master switch for firing while locked, lead, dodge, slide-hop, peek hold and the fire gate."})
pro:AddToggle("Lead", {Text = "Lead moving targets", Default = start("Lead", true), Tooltip = "Aims ahead of their speed and jump arc, and backs off the lead right after a strafe reversal."})
pro:AddToggle("Dodge", {Text = "Dodge strafe", Default = start("Dodge", true), Tooltip = "Strafe left and right while someone is in view, flipping every 0.3 to 0.7 seconds, when hit, or before a wall."})
pro:AddToggle("Hop", {Text = "Slide-hop", Default = start("Hop", true), Tooltip = "Jump out of a slide to keep its speed and break their aim."})
pro:AddToggle("Gate", {Text = "Fire only on target", Default = start("Gate", true), Tooltip = "Pro fires on its own while locked; hold fire until the crosshair is inside the hit cone. Melee waits until in reach."})
pro:AddToggle("Peek", {Text = "Hold peeks", Default = start("Peek", true), Tooltip = "Keep tracking a just-hidden target briefly for the next peek, and alternate standing and crouched peeks."})

-- Maps --------------------------------------------------------------------------------------------------------------------
local files = {}
local listed, found = pcall(listfiles, R)
for _, p in listed and found or {} do local n = p:match("([^/\\]+)%.bin$") if n and not n:find("^brain") then table.insert(files, n) end end
table.sort(files)
local here = Maps:AddGroupbox({Name = "This match", Side = "Left"})
local iMap = here:AddInfo({Icon = "map-pin", Title = "Map", Text = "Not in a match"})
here:AddInfo({Icon = "package", Title = "AI version", Text = ("Round %d, %.2f billion practice decisions"):format(info.it, info.steps / 1e9)})
here:AddLabel("The AI needs a copy of a map before it can play on it. The README shows how to make them.", true)
local have = Maps:AddGroupbox({Name = ("%d maps ready"):format(#files), Side = "Right"})
have:AddLabel(#files > 0 and table.concat(files, "\n") or "None yet.", true)

-- About -------------------------------------------------------------------------------------------------------------------
local about = About:AddGroupbox({Name = "RIVALS AI", Side = "Left"})
about:AddLabel("It taught itself to play by fighting itself in a copy of the game. It never trained against real players.", true)
about:AddLabel("It is told where every player is, even behind walls. It only aims at someone who is in view.", true)
about:AddButton({Text = "Copy the link to the report", Func = function() setclipboard("https://etherealhub.cc/research/rivals-ai") say("Link copied") end})
local rules = About:AddGroupbox({Name = "Good to know", Side = "Right"})
rules:AddInfo({Icon = "shield", Title = "Bans", Text = "Automating RIVALS can get your account banned."})
rules:AddInfo({Icon = "code", Title = "Open source", Text = "By Nightline Research, Apache License 2.0. Keep the NOTICE file if you share it."})

-- Wiring ------------------------------------------------------------------------------------------------------------------
local KEEP = {"PlayKey", "Weapons", "Level", "Aim", "React", "Miss", "Random", "Look", "Reload", "HideMenu", "Target", "Corner", "Zoom", "Jump", "Slide", "Swap", "Track", "Head", "Smart", "Pro", "Lead", "Dodge", "Hop", "Gate", "Peek"}
local ready, dirty, setting = false, false, false
local function apply()
    O.aim, O.react, O.err = Options.Aim.Value / 100, Options.React.Value / 1000, Options.Miss.Value
    O.look, O.reload, S.heat = Options.Look.Value / 100, Options.Reload.Value / 100, Options.Random.Value / 100
    O.zoom, O.jump, O.slide, O.swap = Toggles.Zoom.Value, Toggles.Jump.Value, Toggles.Slide.Value, Toggles.Swap.Value
    O.track, O.head, O.smart = Toggles.Track.Value, Toggles.Head.Value, Toggles.Smart.Value
    O.pro, O.lead, O.dodge, O.hop, O.gate, O.peek = Toggles.Pro.Value, Toggles.Lead.Value, Toggles.Dodge.Value, Toggles.Hop.Value, Toggles.Gate.Value, Toggles.Peek.Value
    O.target, O.text, S.gunsonly = Toggles.Target.Value, Toggles.Corner.Value, Options.Weapons.Value == "Guns only"
    dirty = ready
end
for _, k in {"Look", "Random", "Reload", "Weapons", "PlayKey"} do Options[k]:OnChanged(apply) end
for _, k in {"HideMenu", "Target", "Corner", "Zoom", "Jump", "Slide", "Swap", "Track", "Head", "Smart", "Pro", "Lead", "Dodge", "Hop", "Gate", "Peek"} do Toggles[k]:OnChanged(apply) end
Options.Level:OnChanged(function(v)
    local l = LEVELS[v]
    if l and not setting then setting = true Options.Aim:SetValue(l[1]) Options.React:SetValue(l[2]) Options.Miss:SetValue(l[3]) setting = false end
    apply()
end)
for _, k in {"Aim", "React", "Miss"} do Options[k]:OnChanged(function()
    if not setting then
        local name = "Custom"
        for n, l in LEVELS do if l[1] == Options.Aim.Value and l[2] == Options.React.Value and l[3] == Options.Miss.Value then name = n end end
        if Options.Level.Value ~= name then setting = true Options.Level:SetValue(name) setting = false end
    end
    apply()
end) end
apply() ready = true

local syncing = false
Toggles.Play:OnChanged(function(v)
    if syncing then return end
    if v then S.start() if S.on and Toggles.HideMenu.Value then Library:Toggle(false) end else S.stop("off") end
end)
Options.PlayKey:OnClick(function() Toggles.Play:SetValue(not Toggles.Play.Value) end)
S.changed = function(on)
    syncing = true if Toggles.Play.Value ~= on then Toggles.Play:SetValue(on) end syncing = false
    if not on and S.status ~= "off" then say(S.status:sub(1, 1):upper() .. S.status:sub(2)) end
end

local WAY = {[0] = "standing still", "forward", "forward left", "left", "back left", "back", "back right", "right", "forward right"}
local function doing(A)
    local t = {WAY[A.move] or "moving"}
    if A.jump == 1 then table.insert(t, "jump") end
    if A.low == 1 then table.insert(t, "slide") elseif A.low == 2 then table.insert(t, "crouch") end
    if S.held.M2 then table.insert(t, "aim") end if S.held.M1 then table.insert(t, "shoot") end if S.held.R then table.insert(t, "reload") end
    return table.concat(t, ", ")
end
local alive, last = true, 0
local conn = Run.Heartbeat:Connect(function()
    if S.menu ~= Window.Visible then
        S.menu = Window.Visible free.Visible = S.menu
        pcall(function() UIS.OverrideMouseIconBehavior = S.menu and Enum.OverrideMouseIconBehavior.ForceShow or Enum.OverrideMouseIconBehavior.None end)      -- the game hides the arrow
    end
    if os.clock() - last < .2 then return end last = os.clock()
    status:SetText(S.on and "On: " .. S.status:gsub("\n.*", "") or "Off")
    local M, A, f = S.M, S.A, S.foes and S.foes[1]
    if S.on and M and A then
        iGun:SetText(("%s, %d bullets"):format(M.gun, M.ammo[M.slot + 1] < 1e5 and M.ammo[M.slot + 1] or 0))
        if f then iEnemy:SetText(("%s%d studs away, %s"):format(S.real == 0 and "Practice target, " or "", (f.pos - M.pos).Magnitude, f.vis and "in view" or "out of view")) end
        iMove:SetText(doing(A))
        iSpeed:SetText(("%.1f ms for each decision, 15 a second"):format(S.ms or 0))
        local s = S.stats
        stats:SetText(("Played %d s, %d decisions\nReloads: %d   Gun swaps: %d\nPro: %d reversals, %d dodges, %d hops, %d gated, %d unstuck%s"):format(S.played or 0, s.steps, s.reloads or 0, s.swaps or 0,
            s.reversals or 0, s.dodges or 0, s.hops or 0, s.gated or 0, s.unstick or 0,
            s.shots > 0 and ("\nPractice target: %d of %d shots hit, %d down"):format(s.hits, s.shots, s.kills) or ""))
    end
    iMap:SetText(S.map and S.map.h.name .. ", ready" or S.model and S.model.Name .. ", no copy yet" or "Not in a match")
end)
task.spawn(function()
    while alive do
        task.wait(1)
        if dirty then
            dirty = false
            local t = {} for _, k in KEEP do local e = Options[k] or Toggles[k] t[k] = e.Value end
            pcall(writefile, FILE, Http:JSONEncode(t))
        end
    end
end)
local function arrow() pcall(function() UIS.OverrideMouseIconBehavior = Enum.OverrideMouseIconBehavior.None end) end
S.closed = function() alive = false conn:Disconnect() arrow() S.closed = nil Library:Unload() end
Library:OnUnload(function() alive = false pcall(function() conn:Disconnect() end) arrow() S.closed = nil S.unload() end)
S.library, S.window = Library, Window
say("Ready. Go into a match and press " .. tostring(Options.PlayKey.Value) .. ".")

]==]
local lib = [==[
-- Nightline UI: the ethereal.cc UI library, drawn in the style of the Nightline app (src/MainWindow.xaml).
-- Same calls as the Obsidian/Linoria subset the VXNQR scripts use, so a script switches with one line:
--   local Library = loadstring(readfile("VXNQR/lib/Nightline.lua"))()
--   local Window = Library:CreateWindow({Title="ethereal.cc", Footer="RightShift to hide"})
--   Window:AddSection("Main")                                        -- optional; tabs added after it fold under it
--   local Tab = Window:AddTab("Fishing", "fish")
--   local G = Tab:AddGroupbox({Name="Engine", Side="Left"})       -- or Tab:AddLeftGroupbox("Engine")
--   G:AddToggle("AutoFish", {Text="Auto fish", Default=false, Tooltip="..."})   -- switch
--   G:AddCheckbox("AutoCast", {Text="Auto cast", Default=true})                -- checkbox
--   G:AddSlider("Power", {Text="Cast power", Default=100, Min=10, Max=100, Rounding=0, Suffix="%"})
--   G:AddDropdown("Mode", {Text="Mode", Values={"Legit","OP"}, Multi=false, Searchable=true, AllowNull=true})
--   G:AddInput("Name", {Text="Name", Default="", Placeholder="...", Finished=true})
--   G:AddButton({Text="Go", Func=fn, Primary=false})
--   G:AddLabel("Text", true):AddKeyPicker("MenuKey", {Default="RightShift"})
--   G:AddDivider()
--   Library.Toggles.AutoFish.Value / :SetValue(v) / :OnChanged(fn);  Library.Options.Mode ...
--   Library:Notify({Title="ethereal.cc", Description="Loaded", Time=5});  Library:Unload()

local Players = game:GetService("Players")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")
local Http = game:GetService("HttpService")

local FONT_DIR = "VXNQR/loader"

local Library = {
    Options = {}, Toggles = {}, Scheme = {}, Registry = {},
    ToggleKeybind = Enum.KeyCode.RightShift, Unloaded = false,
    Connections = {}, UnloadCallbacks = {}, Windows = {},
}

---------------------------------------------------------------------------------------------------
-- Resources (MainWindow.xaml Window.Resources) + themes
-- Every colour comes from R. Instances created through new() that use a theme colour are registered, and
-- Library:SetTheme() rewrites them (plus the Rim / Silver / Logo gradients) live.
local function hex(h) return Color3.fromHex(h) end
local THEME_KEYS = {"Canvas", "Chrome", "Panel", "Line", "Ink", "Secondary", "Muted", "Accent", "AccentInk", "ButtonBg", "WindowEdge",
    "RowHover", "PrimaryEdge", "HoverEdge", "Overlay"}
local R = {}
Library.Colors = R
local RIM, SILVER, LOGO
local RIM_ROT = math.deg(math.atan2(1, 0.65))
local SILVER_ROT = math.deg(math.atan2(1, 0.25))
local function seq(list, mid)
    if #list == 2 then return ColorSequence.new(list[1], list[2]) end
    return ColorSequence.new({ColorSequenceKeypoint.new(0, list[1]), ColorSequenceKeypoint.new(mid or 0.55, list[2]), ColorSequenceKeypoint.new(1, list[3])})
end

-- Presets: Seeds drive the custom editor; Exact (Nightline) keeps the app's original values.
local PRESETS = {
    {Name="Nightline", Seeds={Background="#0F0F0F", Surface="#191919", Text="#F0F0F0", Accent="#F4F4F4", AccentShade="#BDBDBD", Logo="#FFFFFF", LogoShade="#C9C9C9"},
        Exact={Canvas="#0F0F0F", Chrome="#1C1C1C", Panel="#191919", Line="#363636", Ink="#F0F0F0", Secondary="#D5D5D5", Muted="#A4A4A4", Accent="#DCDCDC",
            AccentInk="#101010", ButtonBg="#262626", WindowEdge="#373737", RowHover="#2B2B2B", PrimaryEdge="#ECECEC", HoverEdge="#4A4A4A", Overlay="#0A0A0A",
            Rim={"#5B5B5B", "#323232", "#242424"}, Silver={"#F4F4F4", "#DADADA", "#BDBDBD"}}},
    {Name="Christmas", Seeds={Background="#0A1410", Surface="#11201A", Text="#F6F0E4", Accent="#F25A5A", AccentShade="#B41E2C", Logo="#FF6363", LogoShade="#3CC46E"}},
    {Name="Midnight", Seeds={Background="#090C15", Surface="#10152A", Text="#E9EDF9", Accent="#A4BEFF", AccentShade="#5577E0", Logo="#C2D3FF", LogoShade="#6D8BF2"}},
    {Name="Sakura", Seeds={Background="#130C11", Surface="#1E131A", Text="#F9EDF3", Accent="#FFB8D2", AccentShade="#E27AA3", Logo="#FFC9DD", LogoShade="#EE88B0"}},
    {Name="Gold", Seeds={Background="#0F0D08", Surface="#1A1710", Text="#F6EFDF", Accent="#F7D88F", AccentShade="#C8953B", Logo="#FFE6A8", LogoShade="#D8A243"}},
    {Name="Mint", Seeds={Background="#0A1312", Surface="#111E1C", Text="#EAF7F3", Accent="#93F2D2", AccentShade="#3DBD96", Logo="#ABF6DD", LogoShade="#44C79E"}},
}
Library.Themes = PRESETS
local function presetByName(name) for _, p in PRESETS do if p.Name == name then return p end end end

local BLACK, WHITE = Color3.new(0, 0, 0), Color3.new(1, 1, 1)
local function derive(seeds)
    local bg, sf, tx = hex(seeds.Background), hex(seeds.Surface), hex(seeds.Text)
    local a1, a2 = hex(seeds.Accent), hex(seeds.AccentShade)
    local mid = a1:Lerp(a2, 0.5)
    local lum = 0.299 * mid.R + 0.587 * mid.G + 0.114 * mid.B
    return {
        Canvas=bg, Panel=sf, Chrome=sf:Lerp(tx, 0.025), ButtonBg=sf:Lerp(tx, 0.055), RowHover=sf:Lerp(tx, 0.075), Line=sf:Lerp(tx, 0.13),
        WindowEdge=bg:Lerp(tx, 0.16), HoverEdge=sf:Lerp(tx, 0.22), Ink=tx, Secondary=tx:Lerp(sf, 0.12), Muted=tx:Lerp(sf, 0.38),
        Accent=a1:Lerp(a2, 0.3), AccentInk=lum > 0.6 and bg:Lerp(BLACK, 0.3) or WHITE, PrimaryEdge=a1:Lerp(WHITE, 0.35), Overlay=bg:Lerp(BLACK, 0.35),
        Rim={sf:Lerp(tx, 0.27), sf:Lerp(tx, 0.1), sf:Lerp(tx, 0.04)}, Silver={a1, a1:Lerp(a2, 0.45), a2},
        Logo={hex(seeds.Logo), hex(seeds.LogoShade)},
    }
end
local function resolve(theme)
    local seeds = theme.Seeds
    local out = derive(seeds)
    if theme.Exact then
        for k, v in theme.Exact do
            if type(v) == "table" then local l = {} for i, x in v do l[i] = hex(x) end out[k] = l else out[k] = hex(v) end
        end
    end
    -- Theme colours must be unique (and never pure white/black) so instances can be mapped back to their key.
    local used = {ffffff=true, ["000000"]=true}
    for _, k in THEME_KEYS do
        local c = out[k]
        while used[c:ToHex()] do c = Color3.fromRGB(math.clamp(math.floor(c.R * 255 + 0.5) + (c.R > 0.5 and -1 or 1), 0, 255), math.floor(c.G * 255 + 0.5), math.floor(c.B * 255 + 0.5)) end
        used[c:ToHex()] = true
        out[k] = c
    end
    return out
end

-- strong tables: weak Instance keys get collected while the Instance still exists, which dropped
-- parts from theme updates. Entries are removed when the Instance is destroyed / unparented.
local registry = {}
local gradients = {Rim={}, Silver={}, Logo={}}
local reverse = {}
Library.ThemeHooks = {}
local function rebuildReverse()
    reverse = {}
    for _, k in THEME_KEYS do reverse[R[k]:ToHex()] = k end
end
local function applyResolved(t)
    for _, k in THEME_KEYS do R[k] = t[k] end
    RIM, SILVER, LOGO = seq(t.Rim), seq(t.Silver, 0.62), seq(t.Logo)
    for inst, props in registry do
        if inst.Parent then for prop, key in props do pcall(function() inst[prop] = R[key] end) end else registry[inst] = nil end
    end
    for name, seqv in {Rim=RIM, Silver=SILVER, Logo=LOGO} do
        local set = gradients[name]
        for g in set do
            if g.Parent then g.Color = seqv else set[g] = nil end
        end
    end
    rebuildReverse()
    for _, fn in Library.ThemeHooks do pcall(fn) end
end
local THEME_FILE = "VXNQR/lib/theme.json"
Library.ThemeName, Library.ThemeSeeds = "Nightline", table.clone(PRESETS[1].Seeds)
do -- saved theme, applied before any UI exists
    local saved
    pcall(function() saved = Http:JSONDecode(readfile(THEME_FILE)) end)
    local theme = PRESETS[1]
    if type(saved) == "table" then
        if saved.Preset and presetByName(saved.Preset) then theme = presetByName(saved.Preset)
        elseif type(saved.Seeds) == "table" then
            local ok = pcall(derive, saved.Seeds)
            if ok then theme = {Name="Custom", Seeds=saved.Seeds} end
        end
    end
    Library.ThemeName, Library.ThemeSeeds = theme.Name, table.clone(theme.Seeds)
    applyResolved(resolve(theme))
end
local saveToken = 0
function Library:SetTheme(theme, noSave)
    if type(theme) == "string" then theme = presetByName(theme) or PRESETS[1] end
    if theme.Seeds and not theme.Name then theme = {Name="Custom", Seeds=theme.Seeds} end
    Library.ThemeName, Library.ThemeSeeds = theme.Name, table.clone(theme.Seeds)
    applyResolved(resolve(theme))
    if noSave then return end
    saveToken += 1
    local mine = saveToken
    task.delay(0.5, function()
        if mine ~= saveToken then return end
        local data = Library.ThemeName == "Custom" and {Seeds=Library.ThemeSeeds} or {Preset=Library.ThemeName}
        pcall(writefile, THEME_FILE, Http:JSONEncode(data))
    end)
end
function Library:Themed(inst, props)
    registry[inst] = registry[inst] or {}
    for prop, key in props do registry[inst][prop] = key inst[prop] = R[key] end
    return inst
end

local GEIST
pcall(function()
    local faces = {}
    for _, w in {{"Regular", 400}, {"SemiBold", 600}, {"Bold", 700}} do
        table.insert(faces, {name=w[1], weight=w[2], style="normal", assetId=getcustomasset(FONT_DIR .. "/Geist-" .. w[2] .. ".ttf")})
    end
    writefile(FONT_DIR .. "/Geist.json", Http:JSONEncode({name="Geist", faces=faces}))
    GEIST = getcustomasset(FONT_DIR .. "/Geist.json")
end)
local FAMILY = GEIST or "rbxasset://fonts/families/GothamSSm.json"
local REG = Font.new(FAMILY, Enum.FontWeight.Regular)
local SEMI = Font.new(FAMILY, Enum.FontWeight.SemiBold)
local BOLD = Font.new(FAMILY, Enum.FontWeight.Bold)
Library.Fonts = {Regular=REG, SemiBold=SEMI, Bold=BOLD}

---------------------------------------------------------------------------------------------------
-- Helpers
local function new(class, props, children)
    local o = Instance.new(class)
    for k, v in props or {} do
        o[k] = v
        if typeof(v) == "Color3" then
            local key = reverse[v:ToHex()]
            if key then registry[o] = registry[o] or {} registry[o][k] = key end
        end
    end
    for _, c in children or {} do c.Parent = o end
    return o
end
local function corner(r) return new("UICorner", {CornerRadius=UDim.new(0, r)}) end
local function stroke(color, t) return new("UIStroke", {Thickness=t or 1, Color=color, ApplyStrokeMode=Enum.ApplyStrokeMode.Border}) end
local function rim()
    local g = new("UIGradient", {Color=RIM, Rotation=RIM_ROT})
    gradients.Rim[g] = true
    return new("UIStroke", {Thickness=1, Color=Color3.new(1, 1, 1), ApplyStrokeMode=Enum.ApplyStrokeMode.Border}, {g})
end
local function silver()
    local g = new("UIGradient", {Color=SILVER, Rotation=SILVER_ROT})
    gradients.Silver[g] = true
    return g
end
local function logoGradient(parent)
    local g = new("UIGradient", {Color=LOGO, Rotation=70, Parent=parent})
    gradients.Logo[g] = true
    return g
end
local function pad(l, t, r, b)
    return new("UIPadding", {PaddingLeft=UDim.new(0, l), PaddingTop=UDim.new(0, t), PaddingRight=UDim.new(0, r or l), PaddingBottom=UDim.new(0, b or t)})
end
local function list(gap, dir)
    return new("UIListLayout", {Padding=UDim.new(0, gap or 0), SortOrder=Enum.SortOrder.LayoutOrder, FillDirection=dir or Enum.FillDirection.Vertical})
end
local function text(props)
    props.BackgroundTransparency = 1
    props.TextXAlignment = props.TextXAlignment or Enum.TextXAlignment.Left
    props.TextYAlignment = props.TextYAlignment or Enum.TextYAlignment.Top
    props.FontFace = props.FontFace or REG
    props.TextColor3 = props.TextColor3 or R.Ink
    props.TextSize = props.TextSize or 14
    return new("TextLabel", props)
end
local function tween(o, ms, props, style)
    local t = TweenService:Create(o, TweenInfo.new(ms / 1000, style or Enum.EasingStyle.Quad, Enum.EasingDirection.Out), props)
    t:Play()
    return t
end
local function track(c) table.insert(Library.Connections, c) return c end
local function safe(fn, ...)
    if type(fn) ~= "function" then return end
    local ok, err = pcall(fn, ...)
    if not ok then
        warn("[Nightline UI] callback error: " .. tostring(err))
        if Library.Hub and Library.Hub.ReportError then Library.Hub.ReportError(err) end
    end
end
local TextService = game:GetService("TextService")
local function measure(str, size, face)
    local p = Instance.new("GetTextBoundsParams")
    p.Text, p.Size, p.Font, p.Width = str, size, face, 10000
    local ok, v = pcall(TextService.GetTextBoundsAsync, TextService, p)
    return ok and v.X or #str * size * 0.55
end
local order = 0
local function nextOrder() order += 1 return order end

-- Icons: the XAML path geometries plus Lucide-style shapes, drawn as round-capped strokes in a 16x16 box
local GEOMETRY = {
    Download = {{{8, 2}, {8, 10.5}}, {{4.5, 7}, {8, 10.5}, {11.5, 7}}, {{2.5, 11.5}, {2.5, 14}, {13.5, 14}, {13.5, 11.5}}},
    Play = {{{5, 2.75}, {13, 8}, {5, 13.25}, {5, 2.75}}},
    Gear = {{{6.5, 1.5}, {9.5, 1.5}, {10, 3.5}, {11.75, 4.5}, {13.6, 4}, {15, 6.5}, {13.6, 8}, {13.6, 9.5}, {15, 11}, {13.6, 13.5}, {11.75, 13},
        {10, 14}, {9.5, 15}, {6.5, 15}, {6, 14}, {4.25, 13}, {2.4, 13.5}, {1, 11}, {2.4, 9.5}, {2.4, 8}, {1, 6.5}, {2.4, 4}, {4.25, 4.5}, {6, 3.5}, {6.5, 1.5}},
        circles={{8, 8.5, 2.5}}},
    Folder = {{{1.5, 4.5}, {6.25, 4.5}, {7.75, 6}, {14.5, 6}, {14.5, 13.5}, {1.5, 13.5}, {1.5, 4.5}}},
    Stack = {{{8, 2}, {14, 5.1}, {8, 8.3}, {2, 5.1}, {8, 2}}, {{2, 8.3}, {8, 11.4}, {14, 8.3}}, {{2, 11.4}, {8, 14.5}, {14, 11.4}}},
    X = {{{4, 4}, {12, 12}}, {{12, 4}, {4, 12}}},
    Min = {{{4, 8}, {12, 8}}},
    Check = {{{3.5, 8.5}, {6.5, 11.5}, {12.5, 4.5}}},
    Chevron = {{{5, 6.5}, {8, 9.5}, {11, 6.5}}},
    Search = {{{10.6, 10.6}, {14, 14}}, circles={{7, 7, 4.6}}},
    Logo = {{{1, 12}, {1, 2}, {12, 12}, {12, 2}}, {{16, 12}, {16, 2}}},
    fish = {{{1.5, 8}, {4.5, 5}, {8.5, 4.3}, {11.5, 5.8}, {13, 8}, {11.5, 10.2}, {8.5, 11.7}, {4.5, 11}, {1.5, 8}}, {{13, 8}, {15, 5.5}, {15, 10.5}, {13, 8}}},
    ["list-checks"] = {{{1.5, 4}, {3, 5.5}, {5.5, 3}}, {{8, 4.3}, {14.5, 4.3}}, {{1.5, 10}, {3, 11.5}, {5.5, 9}}, {{8, 10.3}, {14.5, 10.3}}},
    ["trending-up"] = {{{1.5, 12}, {6, 7.5}, {9, 10.5}, {14.5, 5}}, {{10.5, 5}, {14.5, 5}, {14.5, 9}}},
    gem = {{{4, 2.5}, {12, 2.5}, {15, 6}, {8, 14}, {1, 6}, {4, 2.5}}, {{1, 6}, {15, 6}}, {{5.8, 6}, {8, 14}, {10.2, 6}}},
    gift = {{{1.5, 5.5}, {14.5, 5.5}, {14.5, 8.5}, {1.5, 8.5}, {1.5, 5.5}}, {{2.5, 8.5}, {2.5, 14}, {13.5, 14}, {13.5, 8.5}}, {{8, 5.5}, {8, 14}},
        {{8, 5.5}, {5.5, 2.5}, {3.8, 3.4}, {4.6, 5.5}}, {{8, 5.5}, {10.5, 2.5}, {12.2, 3.4}, {11.4, 5.5}}},
    coins = {{{9.5, 4.5}, {11, 4.3}}, circles={{6, 6.5, 4.5}, {10.8, 10.2, 3.8}}},
    map = {{{1.5, 4}, {5.5, 2}, {10.5, 4}, {14.5, 2}, {14.5, 12}, {10.5, 14}, {5.5, 12}, {1.5, 14}, {1.5, 4}}, {{5.5, 2}, {5.5, 12}}, {{10.5, 4}, {10.5, 14}}},
    ["book-open"] = {{{8, 4}, {5, 2.5}, {1.5, 2.5}, {1.5, 12.5}, {5, 12.5}, {8, 14}, {11, 12.5}, {14.5, 12.5}, {14.5, 2.5}, {11, 2.5}, {8, 4}}, {{8, 4}, {8, 14}}},
    user = {{{2.5, 14.5}, {3.5, 11.5}, {6, 10}, {10, 10}, {12.5, 11.5}, {13.5, 14.5}}, circles={{8, 5, 3}}},
    eye = {{{1, 8}, {4, 4.5}, {8, 3}, {12, 4.5}, {15, 8}, {12, 11.5}, {8, 13}, {4, 11.5}, {1, 8}}, circles={{8, 8, 2.2}}},
    Grip = {{{14, 7}, {7, 14}}, {{14, 11}, {11, 14}}},
    Keyboard = {{{1.5, 4}, {14.5, 4}, {14.5, 12}, {1.5, 12}, {1.5, 4}}, {{4.5, 9.5}, {11.5, 9.5}}, {{4, 6.5}, {4.6, 6.5}}, {{7.7, 6.5}, {8.3, 6.5}}, {{11.4, 6.5}, {12, 6.5}}},
    ["egg"] = {{{8, 2.4}, {8.8, 2.52}, {9.6, 2.87}, {10.36, 3.44}, {11.09, 4.22}, {11.74, 5.16}, {12.3, 6.23}, {12.73, 7.39}, {13, 8.6}, {12.9, 9.81}, {12.62, 10.97}, {12.16, 12.04}, {11.54, 12.98}, {10.78, 13.76}, {9.91, 14.33}, {8.98, 14.68}, {8, 14.8}, {7.02, 14.68}, {6.09, 14.33}, {5.22, 13.76}, {4.46, 12.98}, {3.84, 12.04}, {3.38, 10.97}, {3.1, 9.81}, {3, 8.6}, {3.27, 7.39}, {3.7, 6.23}, {4.26, 5.16}, {4.91, 4.22}, {5.64, 3.44}, {6.4, 2.87}, {7.2, 2.52}, {8, 2.4}}},
    ["house"] = {{{1.8, 7.6}, {8, 2}, {14.2, 7.6}}, {{3.5, 6.2}, {3.5, 14}, {12.5, 14}, {12.5, 6.2}}, {{6.6, 14}, {6.6, 10}, {9.4, 10}, {9.4, 14}}},
    ["server"] = {{{2, 2}, {14, 2}, {14, 7}, {2, 7}, {2, 2}}, {{2, 9}, {14, 9}, {14, 14}, {2, 14}, {2, 9}}, {{4.6, 4.5}, {5, 4.5}}, {{4.6, 11.5}, {5, 11.5}}},
    ["crosshair"] = {{{8, 1}, {8, 4.3}}, {{8, 11.7}, {8, 15}}, {{1, 8}, {4.3, 8}}, {{11.7, 8}, {15, 8}}, circles={{8, 8, 5.4}}},
    ["box"] = {{{8, 1.5}, {14, 4.8}, {14, 11.2}, {8, 14.5}, {2, 11.2}, {2, 4.8}, {8, 1.5}}, {{2, 4.8}, {8, 8}, {14, 4.8}}, {{8, 8}, {8, 14.5}}},
    ["package"] = {{{8, 1.5}, {14, 4.8}, {14, 11.2}, {8, 14.5}, {2, 11.2}, {2, 4.8}, {8, 1.5}}, {{2, 4.8}, {8, 8}, {14, 4.8}}, {{8, 8}, {8, 14.5}}, {{5, 3.15}, {11, 6.4}}},
    ["sword"] = {{{14.5, 1.5}, {14.5, 4.6}, {6.6, 12.5}, {3.5, 9.4}, {11.4, 1.5}, {14.5, 1.5}}, {{2.4, 8.4}, {7.6, 13.6}}, {{4.6, 11.4}, {1.8, 14.2}}},
    ["flame"] = {{{8, 1.5}, {10.6, 4.6}, {12.6, 7.8}, {12.8, 10.6}, {11.3, 13.4}, {8, 14.6}, {4.7, 13.4}, {3.2, 10.6}, {3.6, 7.8}, {5.4, 6}, {5.9, 8.6}, {7.3, 6.8}, {7.6, 4}, {8, 1.5}}},
    ["heart"] = {{{8, 14}, {2.4, 8.4}, {1.4, 5.6}, {2.6, 3}, {5.2, 2.1}, {8, 4.2}, {10.8, 2.1}, {13.4, 3}, {14.6, 5.6}, {13.6, 8.4}, {8, 14}}},
    ["hammer"] = {{{6.4, 4.6}, {9.4, 1.6}, {14.4, 6.6}, {11.4, 9.6}, {6.4, 4.6}}, {{9.3, 7.6}, {2, 14.9}}},
    ["baby"] = {{{6.2, 6.4}, {6.3, 6.4}}, {{9.7, 6.4}, {9.8, 6.4}}, {{6.3, 9.4}, {8, 10.3}, {9.7, 9.4}}, {{6.6, 1.9}, {8, 3.2}}, circles={{8, 8, 6.2}}},
    ["drumstick"] = {{{8.3, 9.2}, {4.4, 13.1}}, circles={{10.6, 6, 4.2}, {3.1, 12.3, 1.2}, {4.6, 14, 1.2}}},
    ["castle"] = {{{1.5, 14.5}, {1.5, 3.5}, {4, 3.5}, {4, 5.8}, {6.6, 5.8}, {6.6, 3.5}, {9.4, 3.5}, {9.4, 5.8}, {12, 5.8}, {12, 3.5}, {14.5, 3.5}, {14.5, 14.5}, {1.5, 14.5}}, {{6.4, 14.5}, {6.4, 11}, {9.6, 11}, {9.6, 14.5}}},
    ["map-pin"] = {{{8, 14.6}, {3.6, 8.8}, {3, 6}, {4.4, 2.9}, {8, 1.5}, {11.6, 2.9}, {13, 6}, {12.4, 8.8}, {8, 14.6}}, circles={{8, 6, 2}}},
}
GEOMETRY.cloud = {{{4.4, 12.6}, {2.6, 11.9}, {1.6, 10.3}, {1.8, 8.5}, {3, 7.1}, {4.4, 6.7}, {5, 4.9}, {6.5, 3.6}, {8.5, 3.3}, {10.3, 4.1},
    {11.4, 5.7}, {11.6, 6.9}, {13.2, 7.4}, {14.3, 8.8}, {14.3, 10.6}, {13.2, 12}, {11.7, 12.6}, {4.4, 12.6}}}
GEOMETRY.swap = {{{2, 5.2}, {13.5, 5.2}}, {{10.6, 2.4}, {13.5, 5.2}, {10.6, 8}}, {{14, 10.8}, {2.5, 10.8}}, {{5.4, 8}, {2.5, 10.8}, {5.4, 13.6}}}
GEOMETRY.tag = {{{1.8, 1.8}, {7.6, 1.8}, {14.2, 8.4}, {8.4, 14.2}, {1.8, 7.6}, {1.8, 1.8}}, circles={{4.9, 4.9, 1}}}
GEOMETRY.settings = GEOMETRY.Gear
GEOMETRY.Settings = GEOMETRY.Gear

-- Offline fallbacks for tab icons when the Lucide sprite is not present.
GEOMETRY["gamepad-2"] = {
    {{2, 7}, {2.6, 4.4}, {4.8, 3.4}, {7.2, 3.6}, {8, 6.2}, {9.4, 6.2}, {10.2, 3.6}, {12.6, 3.4}, {14.6, 4.8}, {15, 8},
        {14.4, 11.2}, {12.4, 13}, {10.2, 12.8}, {8.8, 11.2}, {7.2, 11.2}, {5.8, 12.8}, {3.6, 13}, {1.6, 11.2}, {1.2, 8}, {2, 7}},
    {{4.2, 9.3}, {6.8, 9.3}}, {{5.5, 8}, {5.5, 10.6}},
    circles={{10.3, 8.5, 0.7}, {11.8, 10.2, 0.7}},
}
GEOMETRY.sliders = {
    {{2, 4}, {14, 4}}, {{2, 8}, {14, 8}}, {{2, 12}, {14, 12}},
    circles={{5, 4, 1.4}, {11, 8, 1.4}, {7, 12, 1.4}},
}
GEOMETRY.compass = {
    {{13.2, 2.8}, {10.8, 10.8}, {2.8, 13.2}, {5.2, 5.2}, {13.2, 2.8}},
    circles={{8, 8, 6.2}},
}
GEOMETRY.zap = {
    {{9, 1.5}, {2.5, 9}, {7.3, 9}, {6.6, 14.5}, {13.5, 7}, {8.6, 7}, {9, 1.5}},
}
GEOMETRY.shield = {
    {{8, 1.5}, {13.5, 3.4}, {13.5, 8.2}, {11.8, 11.4}, {8, 14.5}, {4.2, 11.4}, {2.5, 8.2}, {2.5, 3.4}, {8, 1.5}},
}
GEOMETRY.code = {
    {{5.5, 4}, {2, 8}, {5.5, 12}}, {{10.5, 4}, {14, 8}, {10.5, 12}}, {{9.2, 2.8}, {6.8, 13.2}},
}
-- Made by scripts/icons.mjs in the website project. Icons: Lucide (lucide.dev, ISC license).
local LUCIDE = {File="lucide-2.png", Size=48, At={["Download"]={0, 0}, ["Play"]={52, 0}, ["Gear"]={104, 0}, ["Folder"]={156, 0}, ["Stack"]={208, 0}, ["X"]={260, 0}, ["Min"]={312, 0}, ["Check"]={364, 0}, ["Chevron"]={416, 0}, ["Search"]={468, 0}, ["Grip"]={520, 0}, ["Keyboard"]={572, 0}, ["scroll"]={0, 52}, ["message"]={52, 52}, ["refresh"]={104, 52}, ["code"]={156, 52}, ["sliders"]={208, 52}, ["swap"]={260, 52}, ["discord"]={312, 52}, ["fish"]={364, 52}, ["list-checks"]={416, 52}, ["trending-up"]={468, 52}, ["gem"]={520, 52}, ["gift"]={572, 52}, ["coins"]={0, 104}, ["map"]={52, 104}, ["book-open"]={104, 104}, ["user"]={156, 104}, ["eye"]={208, 104}, ["egg"]={260, 104}, ["house"]={312, 104}, ["server"]={364, 104}, ["crosshair"]={416, 104}, ["box"]={468, 104}, ["sword"]={520, 104}, ["flame"]={572, 104}, ["heart"]={0, 156}, ["hammer"]={52, 156}, ["baby"]={104, 156}, ["drumstick"]={156, 156}, ["castle"]={208, 156}, ["map-pin"]={260, 156}, ["package"]={312, 156}, ["cloud"]={364, 156}, ["tag"]={416, 156}, ["star"]={468, 156}, ["globe"]={520, 156}, ["copy"]={572, 156}, ["hash"]={0, 208}, ["upload"]={52, 208}, ["flask-conical"]={104, 208}, ["paw-print"]={156, 208}, ["pickaxe"]={208, 208}, ["bell"]={260, 208}, ["gamepad-2"]={312, 208}, ["shopping-cart"]={364, 208}, ["handshake"]={416, 208}, ["calendar-days"]={468, 208}, ["compass"]={520, 208}, ["waves"]={572, 208}, ["shuffle"]={0, 260}, ["flag"]={52, 260}, ["trash-2"]={104, 260}, ["shell"]={156, 260}, ["fish-symbol"]={208, 260}, ["wand-sparkles"]={260, 260}, ["users"]={312, 260}, ["shield"]={364, 260}, ["zap"]={416, 260}, ["dices"]={468, 260}, ["chart-no-axes-column"]={520, 260}, ["tree-pine"]={572, 260}, ["snowflake"]={0, 312}, ["Bulb"]={52, 312}, ["BulbCap"]={104, 312}, ["Glow"]={156, 312}}}
LUCIDE.Image = nil
local ICON_DIR = "VXNQR/lib/icons"
local iconCache = {}
local function iconAsset(name)
    if iconCache[name] ~= nil then return iconCache[name] end
    local ok, id = pcall(function()
        local file = ICON_DIR .. "/" .. name .. ".png"
        return isfile(file) and getcustomasset(file) or nil
    end)
    iconCache[name] = ok and id or false
    return iconCache[name]
end
local function drawIcon(parent, name, color, thickness, scale)
    scale = scale or 1
    if name == "settings" or name == "Settings" then name = "Gear" end
    if not GEOMETRY[name] and not LUCIDE.At[name] then name = "Stack" end
    local at = LUCIDE.Image and LUCIDE.At[name]
    if at then
        local img = new("ImageLabel", {Size=UDim2.fromOffset(16 * scale, 16 * scale), BackgroundTransparency=1, Image=LUCIDE.Image, ImageColor3=color,
            ImageRectOffset=Vector2.new(at[1], at[2]), ImageRectSize=Vector2.new(LUCIDE.Size, LUCIDE.Size), Parent=parent})
        return {Frame=img, SetColor=function(c3) img.ImageColor3 = c3 end, Tween=function(c3, ms) tween(img, ms, {ImageColor3=c3}) end}
    end
    if not GEOMETRY[name] then name = "Stack" end
    local asset = iconAsset(name)
    if asset then
        local w, h = 16, 16
        if name == "Logo" then w, h = 17, 14 end
        local img = new("ImageLabel", {Size=UDim2.fromOffset(w * scale, h * scale), BackgroundTransparency=1, Image=asset, ImageColor3=color,
            ScaleType=Enum.ScaleType.Fit, Parent=parent})
        local api = {Frame=img}
        function api.SetColor(c3) img.ImageColor3 = c3 end
        function api.Tween(c3, ms) tween(img, ms, {ImageColor3=c3}) end
        return api
    end
    local geo = GEOMETRY[name]
    thickness = thickness or 1.45
    local holder = new("Frame", {Size=UDim2.fromOffset(16 * scale, 16 * scale), BackgroundTransparency=1, Parent=parent})
    local parts = {}
    for _, poly in ipairs(geo) do
        for i = 1, #poly - 1 do
            local a = Vector2.new(poly[i][1], poly[i][2]) * scale
            local b = Vector2.new(poly[i + 1][1], poly[i + 1][2]) * scale
            local d, mid = b - a, (a + b) / 2
            table.insert(parts, new("Frame", {AnchorPoint=Vector2.new(0.5, 0.5), Position=UDim2.fromOffset(mid.X, mid.Y),
                Size=UDim2.fromOffset(d.Magnitude + thickness, thickness), Rotation=math.deg(math.atan2(d.Y, d.X)),
                BackgroundColor3=color, BorderSizePixel=0, Parent=holder}, {corner(thickness)}))
        end
    end
    for _, c in geo.circles or {} do
        local ring = new("Frame", {AnchorPoint=Vector2.new(0.5, 0.5), Position=UDim2.fromOffset(c[1] * scale, c[2] * scale),
            Size=UDim2.fromOffset(c[3] * 2 * scale, c[3] * 2 * scale), BackgroundTransparency=1, Parent=holder}, {corner(100)})
        local s = stroke(color, thickness)
        s.Parent = ring
        table.insert(parts, s)
    end
    local api = {Frame=holder}
    function api.SetColor(c3) for _, p in parts do if p:IsA("UIStroke") then p.Color = c3 else p.BackgroundColor3 = c3 end end end
    function api.Tween(c3, ms)
        for _, p in parts do if p:IsA("UIStroke") then tween(p, ms, {Color=c3}) else tween(p, ms, {BackgroundColor3=c3}) end end
    end
    return api
end
Library.DrawIcon = drawIcon

-- Hover layer (White, .08 hover, .14 pressed) used by every button
local function hoverLayer(button, radius, padX)
    padX = padX or 0
    local h = new("Frame", {Position=UDim2.fromOffset(-padX, 0), Size=UDim2.new(1, padX * 2, 1, 0), BackgroundColor3=Color3.new(1, 1, 1), BackgroundTransparency=1, ZIndex=0, Parent=button}, {corner(radius or 11)})
    local over, down = false, false
    local function paint() tween(h, 90, {BackgroundTransparency=down and 0.86 or over and 0.92 or 1}) end
    button.MouseEnter:Connect(function() over = true paint() end)
    button.MouseLeave:Connect(function() over = false down = false paint() end)
    button.MouseButton1Down:Connect(function() down = true paint() end)
    button.MouseButton1Up:Connect(function() down = false paint() end)
    return h
end

-- Button styles: Default (#262626 + Line), Quiet (transparent, Secondary), Primary (Silver, AccentInk)
local function makeButton(parent, kind, label, opts)
    opts = opts or {}
    local isPrimary, isQuiet = kind == "Primary", kind == "Quiet"
    local b = new("TextButton", {AutoButtonColor=false, Text=label or "", FontFace=isPrimary and BOLD or SEMI, TextSize=opts.TextSize or (isPrimary and 14 or 13),
        TextColor3=isPrimary and R.AccentInk or isQuiet and R.Secondary or R.Ink,
        BackgroundColor3=isPrimary and Color3.new(1, 1, 1) or R.ButtonBg, BackgroundTransparency=isQuiet and 1 or 0,
        Size=opts.Size or UDim2.new(1, 0, 0, isPrimary and 42 or 34), AutomaticSize=opts.AutoX and Enum.AutomaticSize.X or Enum.AutomaticSize.None,
        Position=opts.Position or UDim2.new(), AnchorPoint=opts.AnchorPoint or Vector2.zero, LayoutOrder=opts.LayoutOrder or 0, Parent=parent},
        {corner(12), pad(opts.PadX or 12, 0)})
    if isPrimary then
        silver().Parent = b
        stroke(R.PrimaryEdge).Parent = b
        -- A UIGradient tints the button's own text too, so the label is a child that mirrors b.Text
        b.TextTransparency = 1
        local lbl = new("TextLabel", {Size=UDim2.fromScale(1, 1), BackgroundTransparency=1, Text=b.Text, FontFace=b.FontFace, TextSize=b.TextSize,
            TextColor3=R.AccentInk, ZIndex=2, Parent=b})
        b:GetPropertyChangedSignal("Text"):Connect(function() lbl.Text = b.Text end)
    elseif not isQuiet then stroke(R.Line).Parent = b end
    hoverLayer(b, 11, opts.PadX or 12)
    return b
end

---------------------------------------------------------------------------------------------------
-- ScreenGui + notifications
local parentGui = (gethui and gethui()) or game:GetService("CoreGui")
local old = parentGui:FindFirstChild("ethereal_ui")
if old then old:Destroy() end
local ScreenGui = new("ScreenGui", {Name="ethereal_ui", IgnoreGuiInset=true, ResetOnSpawn=false, ZIndexBehavior=Enum.ZIndexBehavior.Sibling,
    DisplayOrder=1000, Parent=parentGui})
Library.ScreenGui = ScreenGui

-- Phones and tablets: no keyboard, small screens measured in points, so the 1080p rule shrank the
-- window to 40%. There the window uses its minimum size and fills the screen instead.
local IS_TOUCH = UserInputService.TouchEnabled and not UserInputService.KeyboardEnabled
Library.IsTouch = IS_TOUCH
local BASE_W, BASE_H = 900, 600
if IS_TOUCH then BASE_W, BASE_H = 760, 500 end
-- Menu size: a zoom on top of the fitted scale. Phones fill the screen, so dragging the corner there zooms instead.
local ZOOM_FILE = "VXNQR/lib/menu_zoom.json"
Library.Zoom = 1
pcall(function() local z = tonumber(Http:JSONDecode(readfile(ZOOM_FILE)).Z) if z then Library.Zoom = math.clamp(z, 0.4, 1) end end)
local function baseFit(small)
    local vp = workspace.CurrentCamera.ViewportSize
    if IS_TOUCH and not small then
        return math.clamp(math.min(vp.X * 0.97 / BASE_W, vp.Y * 0.95 / BASE_H), 0.4, 1.6)
    end
    -- never shrink below full size just because the screen is under 1080p (emulators report ~600px tall and text went tiny)
    return math.clamp(math.min(math.max(vp.Y / 1080, 1), vp.X * 0.95 / BASE_W, vp.Y * 0.92 / BASE_H), 0.4, 1.6)
end
local function fitScale(small) return baseFit(small) * (small and 1 or Library.Zoom) end
local scales = {}
local function scaled(parent, small)
    local s = new("UIScale", {Scale=fitScale(small), Parent=parent})
    table.insert(scales, {s, small})
    return s
end
track(workspace.CurrentCamera:GetPropertyChangedSignal("ViewportSize"):Connect(function()
    for _, u in scales do u[1].Scale = fitScale(u[2]) end
end))
function Library:SetZoom(z, save)
    Library.Zoom = math.clamp(tonumber(z) or 1, 0.4, 1)
    for _, u in scales do u[1].Scale = fitScale(u[2]) end
    if save ~= false then pcall(writefile, ZOOM_FILE, Http:JSONEncode({Z=Library.Zoom})) end
end

local toastHolder = new("Frame", {AnchorPoint=Vector2.new(1, 1), Position=UDim2.new(1, -20, 1, -20), Size=UDim2.fromOffset(320, 600),
    BackgroundTransparency=1, Parent=ScreenGui}, {new("UIListLayout", {Padding=UDim.new(0, 8), SortOrder=Enum.SortOrder.LayoutOrder,
    VerticalAlignment=Enum.VerticalAlignment.Bottom, HorizontalAlignment=Enum.HorizontalAlignment.Right})})
scaled(toastHolder, true)

-- The game scripts' status HUD sits bottom-left, over the touch joystick and the first hotbar slot.
-- On touch devices put it top-centre instead, and never let it take touches.
if IS_TOUCH then
    local function moveHud(c)
        if c.Name ~= "VXNQR_HUD" or not c:IsA("GuiObject") then return end
        task.defer(function()
            c.AnchorPoint = Vector2.new(0.5, 0)
            c.Position = UDim2.new(0.5, 0, 0, 58)
            c.Active = false
            c.ZIndex = 0 -- under the menu window when both are up
            c.BackgroundTransparency = math.max(c.BackgroundTransparency, 0.25)
        end)
    end
    track(ScreenGui.ChildAdded:Connect(moveHud))
end

function Library:Notify(info, time)
    if Library.Unloaded then return end
    if type(info) ~= "table" then info = {Description=tostring(info), Time=time} end
    local title, desc = info.Title or "ethereal.cc", info.Description or info.Text or ""
    local slot = new("Frame", {Size=UDim2.fromOffset(320, 0), AutomaticSize=Enum.AutomaticSize.Y, BackgroundTransparency=1,
        LayoutOrder=nextOrder(), Parent=toastHolder})
    local card = new("CanvasGroup", {Size=UDim2.new(1, 0, 0, 0), AutomaticSize=Enum.AutomaticSize.Y, BackgroundColor3=R.Chrome,
        GroupTransparency=1, Position=UDim2.fromOffset(24, 0), Parent=slot}, {corner(14), rim(), pad(16, 13), list(4)})
    local head = new("Frame", {Size=UDim2.new(1, 0, 0, 18), BackgroundTransparency=1, LayoutOrder=1, Parent=card})
    local logo = drawIcon(head, "Logo", Color3.new(1, 1, 1), 1.4, 0.8)
    if logo.Frame:IsA("ImageLabel") then logoGradient(logo.Frame) end
    logo.Frame.Position = UDim2.fromOffset(0, 3)
    text({Parent=head, Position=UDim2.fromOffset(21, 0), Size=UDim2.new(1, -21, 1, 0), Text=title, TextSize=14, FontFace=SEMI,
        TextYAlignment=Enum.TextYAlignment.Center, TextTruncate=Enum.TextTruncate.AtEnd})
    if desc ~= "" then
        text({Parent=card, Size=UDim2.new(1, 0, 0, 0), AutomaticSize=Enum.AutomaticSize.Y, Text=desc, TextSize=13, TextColor3=R.Muted,
            TextWrapped=true, LayoutOrder=2})
    end
    tween(card, 160, {GroupTransparency=0, Position=UDim2.new()})
    task.delay(info.Time or 5, function()
        if not slot.Parent then return end
        tween(card, 120, {GroupTransparency=1, Position=UDim2.fromOffset(24, 0)}).Completed:Wait()
        slot:Destroy()
    end)
end

---------------------------------------------------------------------------------------------------
-- Keybinds
local capturing
local function keyName(v)
    if typeof(v) == "EnumItem" then return v.Name end
    if type(v) == "table" then return v.Value end
    return v
end

-- Menu extras, each one can be switched off in Settings
Library.Extras = {RunCount=false, Binds=false, BindPopup=false, Reset=false, Fold=false}
Library.ExtrasHooks = {}
local EXTRAS_FILE = "VXNQR/lib/menu_extras.json"
pcall(function() for k, v in Http:JSONDecode(readfile(EXTRAS_FILE)) do if type(v) == "boolean" and Library.Extras[k] ~= nil then Library.Extras[k] = v end end end)
function Library:SetExtra(name, on)
    Library.Extras[name] = on == true
    pcall(function() writefile(EXTRAS_FILE, Http:JSONEncode(Library.Extras)) end)
    for _, fn in Library.ExtrasHooks do task.spawn(safe, fn) end
end
-- Keys bound to toggles with right-click, saved per game
Library.ToggleBinds = (function()
    local file = "VXNQR/lib/binds_" .. tostring(game.GameId) .. ".json"
    local saved, live = {}, {}
    pcall(function() for k, v in Http:JSONDecode(readfile(file)) do if type(v) == "string" then saved[k] = v end end end)
    local B = {}
    function B.Get(id) return saved[id] end
    function B.Attach(id, key, t) live[id] = {Key=key, T=t} end
    function B.Set(id, key, t)
        saved[id] = key
        live[id] = key and {Key=key, T=t} or nil
        pcall(function() writefile(file, Http:JSONEncode(saved)) end)
    end
    table.insert(Library.Connections, UserInputService.InputBegan:Connect(function(input, processed)
        if not Library.Extras.Binds or capturing or processed or UserInputService:GetFocusedTextBox() or input.UserInputType ~= Enum.UserInputType.Keyboard then return end
        local flipped = {}
        for _, b in live do
            if b.Key == input.KeyCode.Name and not b.T.Disabled then
                b.T:SetValue(not b.T.Value)
                table.insert(flipped, (b.T.Text or "Toggle") .. (b.T.Value and " on" or " off"))
            end
        end
        if #flipped > 0 and Library.Extras.BindPopup then
            Library:Notify({Title=input.KeyCode.Name, Description=table.concat(flipped, ", "), Time=1.5})
        end
    end))
    return B
end)()
function Library:OnUnload(fn) table.insert(Library.UnloadCallbacks, fn) end
function Library:Unload()
    if Library.Unloaded then return end
    Library.Unloaded = true
    for _, fn in Library.UnloadCallbacks do safe(fn) end
    for _, c in Library.Connections do pcall(function() c:Disconnect() end) end
    ScreenGui:Destroy()
end
function Library:UpdateColorsUsingRegistry() end
function Library:SetWatermarkVisibility() end
function Library:SetWatermark() end
function Library:Toggle(show)
    for _, w in Library.Windows do
        if show == nil then w:SetVisible(not w.Visible) else w:SetVisible(show) end
    end
end

---------------------------------------------------------------------------------------------------
-- Window
-- Christmas lights along the top edge of the menu, 1 December to 6 January (the player's own clock).
-- Only an ornament: no colours of the theme change, it never takes clicks, and it stops while the menu is hidden.
local LIGHTS_FILE = "VXNQR/lib/lights.txt"
local lightHolders = {}
Library.LightsSeason = (function() local d = os.date("*t") return d.month == 12 or (d.month == 1 and d.day <= 6) end)()
Library.LightsOn = select(2, pcall(function() return isfile(LIGHTS_FILE) and readfile(LIGHTS_FILE) == "off" end)) ~= true
function Library:SetLights(on)
    Library.LightsOn = on == true
    for _, h in lightHolders do h.Visible = Library.LightsOn end
    pcall(writefile, LIGHTS_FILE, on and "on" or "off")
end
-- Live weather sky behind the Home greeting. Off = the plain card from before.
local LIVESKY_FILE = "VXNQR/lib/livesky.txt"
Library.LiveSkyOn = select(2, pcall(function() return isfile(LIVESKY_FILE) and readfile(LIVESKY_FILE) == "off" end)) ~= true
Library.LiveSkyHooks = {}
function Library:SetLiveSky(on)
    Library.LiveSkyOn = on == true
    pcall(writefile, LIVESKY_FILE, on and "on" or "off")
    for _, fn in Library.LiveSkyHooks do task.spawn(safe, fn, Library.LiveSkyOn) end
end
local function addLights(frame)
    if not Library.LightsSeason then return end
    if not LUCIDE.Image then return end -- the drawings are on the icon sheet
    local COLORS = {Color3.fromRGB(255, 70, 62), Color3.fromRGB(255, 190, 70), Color3.fromRGB(62, 205, 112), Color3.fromRGB(86, 160, 255)}
    local WIRE = Color3.fromRGB(58, 84, 66)
    local holder = new("Frame", {Name="Lights", Size=UDim2.new(1, 0, 0, 1), BackgroundTransparency=1, ZIndex=3, Visible=Library.LightsOn, Parent=frame})
    table.insert(lightHolders, holder)
    local bulbs = {}
    local function picture(name, size, z, parent, color)
        local at = LUCIDE.At[name]
        return new("ImageLabel", {AnchorPoint=Vector2.new(0.5, 0.5), Position=UDim2.fromScale(0.5, 0.5), Size=UDim2.fromOffset(size, size), BackgroundTransparency=1,
            Image=LUCIDE.Image, ImageRectOffset=Vector2.new(at[1], at[2]), ImageRectSize=Vector2.new(LUCIDE.Size, LUCIDE.Size),
            ImageColor3=color or Color3.new(1, 1, 1), ZIndex=z, Parent=parent})
    end
    local SIZE, PER, PIECES = 20, 3, 18
    local function build()
        holder:ClearAllChildren()
        table.clear(bulbs)
        local left, right = 14, frame.Size.X.Offset - 14
        local swags = math.max(3, math.floor((right - left) / 132 + 0.5))
        local span = (right - left) / swags
        local function wire(t) return -2 + 5 * 4 * t * (1 - t) end
        for s = 0, swags - 1 do
            local x0 = left + span * s
            for i = 1, PIECES do
                local a, b = (i - 1) / PIECES, i / PIECES
                local dx, dy = span / PIECES, wire(b) - wire(a)
                new("Frame", {AnchorPoint=Vector2.new(0.5, 0.5), Position=UDim2.fromOffset(x0 + span * (a + b) / 2, (wire(a) + wire(b)) / 2),
                    Size=UDim2.fromOffset(math.sqrt(dx * dx + dy * dy) + 1, 1.6), Rotation=math.deg(math.atan2(dy, dx)), BackgroundColor3=WIRE, BorderSizePixel=0,
                    ZIndex=4, Parent=holder})
            end
            for i = 1, PER do
                local t = (i - 0.5) / PER
                local n = #bulbs
                local color = COLORS[n % #COLORS + 1]
                -- each one hangs a little differently, so it looks strung by hand
                local tilt = (0.5 - t) * -22 + ((n * 37) % 9 - 4)
                local spot = new("Frame", {AnchorPoint=Vector2.new(0.5, 0), Position=UDim2.fromOffset(x0 + span * t, wire(t) - 1.5), Size=UDim2.fromOffset(SIZE, SIZE),
                    BackgroundTransparency=1, Rotation=tilt, ZIndex=3, Parent=holder})
                local glow = picture("Glow", 46, 3, spot, color)
                glow.Position = UDim2.fromScale(0.5, 0.6)
                local bulb = picture("Bulb", SIZE, 5, spot, color)
                picture("BulbCap", SIZE, 6, spot)
                table.insert(bulbs, {Bulb=bulb, Glow=glow, Color=color, Dim=color:Lerp(Color3.new(0, 0, 0), 0.3)})
            end
        end
    end
    build()
    local built, token = frame.Size.X.Offset, 0
    track(frame:GetPropertyChangedSignal("Size"):Connect(function()
        token += 1
        local mine = token
        task.delay(0.15, function()
            if mine == token and not Library.Unloaded and math.abs(frame.Size.X.Offset - built) > 1 then built = frame.Size.X.Offset build() end
        end)
    end))
    -- A slow twinkle: every other light softens, then they swap.
    task.spawn(function()
        local step = 0
        while not Library.Unloaded and frame.Parent do
            task.wait(1.8)
            if frame.Visible and holder.Visible then
                step = 1 - step
                for i, b in bulbs do
                    local on = i % 2 == step
                    tween(b.Bulb, 1100, {ImageColor3=on and b.Color or b.Dim}, Enum.EasingStyle.Sine)
                    tween(b.Glow, 1100, {ImageTransparency=on and 0.1 or 0.75}, Enum.EasingStyle.Sine)
                end
            end
        end
    end)
end
function Library:CreateWindow(info)
    info = info or {}
    local Window = {Tabs={}, Visible=info.AutoShow ~= false}
    table.insert(Library.Windows, Window)

    local frame = new("Frame", {AnchorPoint=Vector2.new(0.5, 0.5), Position=UDim2.fromScale(0.5, 0.5), Size=UDim2.fromOffset(BASE_W, BASE_H),
        BackgroundColor3=R.Canvas, Visible=Window.Visible, Parent=ScreenGui}, {corner(15), stroke(R.WindowEdge)})
    local frameScale = scaled(frame)
    Window.MainFrame = frame
    local SIZE_FILE = "VXNQR/lib/window_" .. tostring(info.Title or "ui"):gsub("[^%w]", "") .. ".json"
    pcall(function()
        local saved = Http:JSONDecode(readfile(SIZE_FILE))
        if IS_TOUCH then return end
        frame.Size = UDim2.fromOffset(math.max(760, saved.W), math.max(500, saved.H))
    end)
    Window.Holder = frame

    -- Title row (Height 65, Margin 16,0,12,0): brand pill (CornerRadius 19,9,9,19) + step pill (9,19,19,9)
    local function pill(leftR, rightR)
        local holder = new("Frame", {Position=UDim2.fromOffset(16, 13.5), Size=UDim2.fromOffset(60, 38), BackgroundTransparency=1, Parent=frame})
        local bg = new("Frame", {Size=UDim2.fromScale(1, 1), BackgroundTransparency=1, Parent=holder})
        local function setWidth(w)
            holder.Size = UDim2.fromOffset(w, 38)
            bg:ClearAllChildren()
            local half = math.floor(w / 2)
            local function side(x, cw, r)
                local clip = new("Frame", {Position=UDim2.fromOffset(x, -3), Size=UDim2.fromOffset(cw, 44), BackgroundTransparency=1, ClipsDescendants=true, Parent=bg})
                new("Frame", {Position=UDim2.fromOffset(-x, 3), Size=UDim2.fromOffset(w, 38), BackgroundColor3=R.Chrome, Parent=clip}, {corner(r), rim()})
            end
            side(-3, half + 3, leftR)
            side(half, w - half + 3, rightR)
        end
        return holder, setWidth
    end
    local title = info.Title or "ethereal.cc"
    local brand, setBrandW = pill(19, 9)
    local logo = drawIcon(brand, "Logo", Color3.new(1, 1, 1), 1.55, 1)
    logo.Frame.Position = UDim2.fromOffset(13, 12)
    if logo.Frame:IsA("ImageLabel") then logoGradient(logo.Frame) end
    text({Parent=brand, Position=UDim2.fromOffset(39, 0), Size=UDim2.new(1, -39, 1, 0), Text=title, TextSize=15, FontFace=SEMI,
        TextYAlignment=Enum.TextYAlignment.Center})
    local brandW = math.ceil(39 + measure(title, 15, SEMI) + 14)
    setBrandW(brandW)
    local step, setStepW = pill(9, 19)
    step.Position = UDim2.fromOffset(16 + brandW + 5, 13.5)
    local stepLabel = text({Parent=step, Position=UDim2.fromOffset(13, 0), Size=UDim2.new(1, -26, 1, 0), Text="", TextSize=13, TextColor3=R.Muted,
        TextYAlignment=Enum.TextYAlignment.Center})
    local function setStep(t)
        stepLabel.Text = t
        task.spawn(function() if stepLabel.Text == t then setStepW(math.ceil(26 + measure(t, 13, REG))) end end)
    end

    local function titleControl(iconName, x)
        local b = new("TextButton", {AutoButtonColor=false, Text="", BackgroundTransparency=1, Size=UDim2.fromOffset(36, 32), AnchorPoint=Vector2.new(1, 0),
            Position=UDim2.new(1, x, 0, 16.5), Parent=frame}, {corner(12)})
        hoverLayer(b, 11)
        local ic = drawIcon(b, iconName, R.Secondary)
        ic.Frame.Position = UDim2.fromOffset(10, 8)
        return b
    end
    local closeBtn = titleControl("X", -12)
    local minBtn = titleControl("Min", -48)
    local searchBtn = titleControl("Search", -84)
    safe(addLights, frame, Window)

    -- Body: sidebar card + scrolling pages
    local TOP, SIDE_W = 65, 196
    local sidebar = new("Frame", {Position=UDim2.fromOffset(16, TOP), Size=UDim2.new(0, SIDE_W, 1, -TOP - 16), BackgroundColor3=R.Panel, Parent=frame},
        {corner(20), rim()})
    local tabList = new("ScrollingFrame", {Position=UDim2.fromOffset(9, 9), Size=UDim2.new(1, -18, 1, -58), BackgroundTransparency=1, BorderSizePixel=0,
        ScrollBarThickness=0, ScrollBarImageTransparency=1, CanvasSize=UDim2.new(), AutomaticCanvasSize=Enum.AutomaticSize.Y,
        ScrollingDirection=Enum.ScrollingDirection.Y, Parent=sidebar}, {list(3), pad(1, 1, 1, 1)})
    local footer = text({Parent=sidebar, AnchorPoint=Vector2.new(0, 1), Position=UDim2.new(0, 18, 1, -14), Size=UDim2.new(1, -36, 0, 30),
        Text=info.Footer or "", TextSize=12, TextColor3=R.Muted, TextWrapped=true, TextYAlignment=Enum.TextYAlignment.Bottom})
    local pagesHolder = new("Frame", {Position=UDim2.fromOffset(16 + SIDE_W + 12, TOP), Size=UDim2.new(1, -(16 + SIDE_W + 12) - 10, 1, -TOP - 34),
        BackgroundTransparency=1, ClipsDescendants=true, Parent=frame})
    local status = text({Parent=frame, AnchorPoint=Vector2.new(1, 1), Position=UDim2.new(1, -30, 1, -9), Size=UDim2.fromOffset(200, 16), Text="", TextSize=12,
        TextColor3=R.Muted, TextXAlignment=Enum.TextXAlignment.Right, TextYAlignment=Enum.TextYAlignment.Center})

    -- Overlay + dialog (Background #A60A0A0A, DialogCard 449 wide, Padding 18, CornerRadius 18)
    local overlay = new("TextButton", {Size=UDim2.fromScale(1, 1), BackgroundColor3=R.Overlay, BackgroundTransparency=1 - 0xA6 / 255, AutoButtonColor=false,
        Text="", Visible=false, ZIndex=50, Parent=frame}, {corner(14)})
    local dialog = new("CanvasGroup", {AnchorPoint=Vector2.new(0.5, 0.5), Position=UDim2.fromScale(0.5, 0.5), Size=UDim2.fromOffset(449, 300),
        BackgroundColor3=R.Chrome, GroupTransparency=1, Parent=overlay}, {corner(18), rim()})
    local dialogTitle = text({Parent=dialog, Position=UDim2.fromOffset(18, 18), Size=UDim2.new(1, -72, 0, 32), TextSize=22, FontFace=SEMI,
        TextYAlignment=Enum.TextYAlignment.Center, TextTruncate=Enum.TextTruncate.AtEnd})
    local dialogClose = new("TextButton", {AutoButtonColor=false, Text="", BackgroundTransparency=1, Size=UDim2.fromOffset(36, 32), AnchorPoint=Vector2.new(1, 0),
        Position=UDim2.new(1, -18, 0, 18), Parent=dialog}, {corner(12)})
    hoverLayer(dialogClose, 11)
    drawIcon(dialogClose, "X", R.Secondary).Frame.Position = UDim2.fromOffset(10, 8)
    local dialogBody = new("Frame", {Position=UDim2.fromOffset(18, 62), Size=UDim2.new(1, -36, 1, -80), BackgroundTransparency=1, Parent=dialog})
    local dismissing, onDismiss = false, nil
    local function openDialog(title, height)
        dialogTitle.Text = title
        dialog.Size = UDim2.fromOffset(449, math.min(height, 520))
        dismissing = false
        overlay.Visible = true
        tween(dialog, 120, {GroupTransparency=0})
    end
    local function closeDialog()
        if not overlay.Visible or dismissing then return end
        dismissing = true
        local cb = onDismiss
        onDismiss = nil
        safe(cb)
        tween(dialog, 90, {GroupTransparency=1}).Completed:Connect(function()
            if dismissing then overlay.Visible = false dismissing = false dialogBody:ClearAllChildren() end
        end)
    end
    dialogClose.MouseButton1Click:Connect(closeDialog)
    overlay.MouseButton1Click:Connect(function()
        local m = UserInputService:GetMouseLocation() - game:GetService("GuiService"):GetGuiInset()
        local a, s = dialog.AbsolutePosition, dialog.AbsoluteSize
        if m.X < a.X or m.X > a.X + s.X or m.Y < a.Y or m.Y > a.Y + s.Y then closeDialog() end
    end)
    track(UserInputService.InputBegan:Connect(function(i) if i.KeyCode == Enum.KeyCode.Escape and overlay.Visible then closeDialog() end end))
    Window.CloseDialog = closeDialog
    Window._dialog = {Open=openDialog, Close=closeDialog, Body=dialogBody, SetCleanup=function(fn) onDismiss = fn end}

    -- Search field used by dropdown pickers and the window search
    local function searchField(parent, placeholder)
        local field = new("Frame", {Size=UDim2.new(1, 0, 0, 36), BackgroundColor3=R.ButtonBg, Parent=parent}, {corner(12)})
        local fs = stroke(R.Line) fs.Parent = field
        local ic = drawIcon(field, "Search", R.Muted)
        ic.Frame.Position = UDim2.fromOffset(12, 10)
        local box = new("TextBox", {Position=UDim2.fromOffset(38, 0), Size=UDim2.new(1, -48, 1, 0), BackgroundTransparency=1, Text="",
            PlaceholderText=placeholder or "Search", PlaceholderColor3=R.Muted, TextColor3=R.Ink, TextSize=13, FontFace=REG, ClearTextOnFocus=false,
            TextXAlignment=Enum.TextXAlignment.Left, TextTruncate=Enum.TextTruncate.AtEnd, Parent=field})
        box.Focused:Connect(function() fs.Color = R.HoverEdge ic.Tween(R.Ink, 90) end)
        box.FocusLost:Connect(function() fs.Color = R.Line ic.Tween(R.Muted, 90) end)
        return box, field
    end
    -- Debounced text-changed hook
    local function onQuery(box, fn)
        local token = 0
        box:GetPropertyChangedSignal("Text"):Connect(function()
            token += 1
            local mine = token
            task.delay(0.1, function() if mine == token then fn(box.Text:lower()) end end)
        end)
    end
    -- List height that fits n rows of rowH (gap 5, 1px padding top and bottom) up to maxH; scrollbar only when it overflows
    local function listFit(n, rowH, maxH)
        local need = math.max(1, n) * (rowH + 5) - 5 + 2
        return math.min(need, maxH), need > maxH
    end

    -- Dropdown picker dialog (BuildPanel + BuildTemplate)
    local function openPicker(dd)
        dialogBody:ClearAllChildren()
        local info2 = dd.Info
        local y = 0
        local query = ""
        local search
        if info2.Searchable ~= false then
            search = searchField(dialogBody, "Search " .. #dd.Values .. (#dd.Values == 1 and " option" or " options"))
            y = 46
        end
        local listH, overflow = listFit(#dd.Values, 41, 290)
        local scroller = new("ScrollingFrame", {Position=UDim2.fromOffset(0, y), Size=UDim2.new(1, 0, 0, listH), BackgroundTransparency=1, BorderSizePixel=0,
            ScrollBarThickness=overflow and 3 or 0, ScrollBarImageColor3=R.Line, CanvasSize=UDim2.new(), AutomaticCanvasSize=Enum.AutomaticSize.Y,
            ScrollingDirection=Enum.ScrollingDirection.Y, Parent=dialogBody}, {list(5), pad(1, 1, overflow and 8 or 1, 1)})
        y += listH + 16
        local status = text({Parent=dialogBody, AnchorPoint=Vector2.new(1, 0), Position=UDim2.new(1, -104, 0, y), Size=UDim2.new(1, -190, 0, 42), TextSize=12,
            TextColor3=R.Muted, TextXAlignment=Enum.TextXAlignment.Right, TextYAlignment=Enum.TextYAlignment.Center, TextTruncate=Enum.TextTruncate.AtEnd})
        local done = makeButton(dialogBody, "Primary", "Done", {Size=UDim2.fromOffset(90, 42), AnchorPoint=Vector2.new(1, 0), Position=UDim2.new(1, 0, 0, y)})
        local clear = makeButton(dialogBody, "Quiet", "Clear", {Size=UDim2.fromOffset(0, 34), AutoX=true, PadX=12, Position=UDim2.fromOffset(-12, y + 4)})
        clear.Visible = info2.AllowNull ~= false or info2.Multi
        local LIMIT = 150
        local rows = {}
        local function selected(v) if dd.Multi then return dd.Value[v] == true end return dd.Value == v end
        local function count() local n = 0 if dd.Multi then for _, on in dd.Value do if on then n += 1 end end else n = dd.Value ~= nil and 1 or 0 end return n end
        local function paintRow(r)
            local on = selected(r.Value)
            r.Stroke.Color = on and R.Accent or R.Line
            if r.Box then
                r.Box.BackgroundColor3 = on and Color3.new(1, 1, 1) or R.ButtonBg
                r.BoxGrad.Enabled = on
                r.BoxStroke.Color = on and R.PrimaryEdge or R.Line
                r.Mark.Frame.Visible = on
            else
                r.Mark.Frame.Visible = on
            end
        end
        local function updateStatus(shown, total)
            local parts = {}
            if dd.Multi then table.insert(parts, count() .. " selected") end
            if query ~= "" then table.insert(parts, ("%d of %d match"):format(total, #dd.Values))
            elseif shown < total then table.insert(parts, ("showing %d of %d"):format(shown, total)) end
            status.Text = table.concat(parts, "  ·  ")
        end
        local function build()
            for _, r in rows do r.Row:Destroy() end
            table.clear(rows)
            local total, shown = 0, 0
            for _, v in dd.Values do
                local s = tostring(v)
                if query == "" or s:lower():find(query, 1, true) then
                    total += 1
                    if shown < LIMIT then
                        shown += 1
                        local row = new("TextButton", {Size=UDim2.new(1, 0, 0, 41), BackgroundColor3=R.Panel, AutoButtonColor=false, Text="",
                            LayoutOrder=shown, Parent=scroller}, {corner(11)})
                        local st = stroke(R.Line) st.Parent = row
                        text({Parent=row, Position=UDim2.fromOffset(14, 0), Size=UDim2.new(1, -56, 1, 0), Text=s, TextSize=14, FontFace=SEMI,
                            TextYAlignment=Enum.TextYAlignment.Center, TextTruncate=Enum.TextTruncate.AtEnd})
                        local r = {Row=row, Stroke=st, Value=v}
                        if dd.Multi then
                            local box = new("Frame", {AnchorPoint=Vector2.new(1, 0.5), Position=UDim2.new(1, -12, 0.5, 0), Size=UDim2.fromOffset(18, 18),
                                BackgroundColor3=R.ButtonBg, Parent=row}, {corner(6)})
                            r.Box, r.BoxGrad, r.BoxStroke = box, silver(), stroke(R.Line)
                            r.BoxGrad.Parent = box r.BoxStroke.Parent = box
                            r.Mark = drawIcon(box, "Check", R.AccentInk, 1.8, 0.9)
                            r.Mark.Frame.Position = UDim2.fromOffset(1.8, 1.8)
                        else
                            r.Mark = drawIcon(row, "Check", R.Ink, 1.6)
                            r.Mark.Frame.AnchorPoint = Vector2.new(1, 0.5)
                            r.Mark.Frame.Position = UDim2.new(1, -13, 0.5, 0)
                        end
                        row.MouseEnter:Connect(function() row.BackgroundColor3 = R.RowHover end)
                        row.MouseLeave:Connect(function() row.BackgroundColor3 = R.Panel end)
                        row.MouseButton1Click:Connect(function()
                            if dd.Multi then
                                local t = table.clone(dd.Value)
                                t[v] = not t[v] or nil
                                dd:SetValue(t)
                            else
                                if dd.Value == v and info2.AllowNull ~= false then dd:SetValue(nil) else dd:SetValue(v) end
                            end
                            for _, other in rows do paintRow(other) end
                            updateStatus(shown, total)
                            if not dd.Multi then task.delay(0.08, closeDialog) end
                        end)
                        paintRow(r)
                        table.insert(rows, r)
                    end
                end
            end
            if total == 0 then
                local empty = text({Parent=scroller, Size=UDim2.new(1, 0, 0, 41), Text=#dd.Values == 0 and "No options yet." or "No matches.",
                    TextSize=13, TextColor3=R.Muted, TextYAlignment=Enum.TextYAlignment.Center, TextXAlignment=Enum.TextXAlignment.Center})
                table.insert(rows, {Row=empty, Stroke={}, Value=nil, Mark={Frame={}}})
            end
            updateStatus(shown, total)
        end
        if search then
            onQuery(search, function(q) query = q build() end)
            search.FocusLost:Connect(function(enter)
                -- Enter picks the only match in a single-select list
                if enter and not dd.Multi and #rows == 1 and rows[1].Value ~= nil then
                    dd:SetValue(rows[1].Value)
                    closeDialog()
                end
            end)
        end
        done.MouseButton1Click:Connect(closeDialog)
        clear.MouseButton1Click:Connect(function()
            dd:SetValue(dd.Multi and {} or nil)
            for _, r in rows do if r.Stroke.Color then paintRow(r) end end
            build()
        end)
        build()
        openDialog(info2.Text or dd.Idx or "Choose", 62 + y + 42 + 18)
    end

    -- Tabs
    local activeTab
    local function selectTab(tab)
        if activeTab == tab then return end
        if activeTab then
            activeTab.Page.Visible = false
            activeTab.Paint(false)
        end
        activeTab = tab
        if tab.Section and not tab.Section.Open then tab.Section:SetOpen(true) end
        tab.Page.Visible = true
        tab.Page.Position = UDim2.fromOffset(0, 8)
        tween(tab.Page, 160, {Position=UDim2.new()})
        tab.Paint(true)
        setStep(tab.Name)
        if tab.OnOpen then safe(tab.OnOpen) end
    end

    -- Tabs are 36 high; when the window is too short for all of them they shrink (down to 26), after that the list scrolls
    function Window.FitTabs()
        local n, heads = 0, 0
        for _, t in Window.Tabs do if t.Button.Visible then n += 1 end end
        for _ in Window.Sections do heads += 1 end
        if n == 0 then return end
        local avail = tabList.AbsoluteSize.Y / math.max(0.01, frameScale.Scale) - 2 - heads * 31
        local h = math.clamp(math.floor((avail - (n - 1) * 3) / n), 26, 36)
        for _, t in Window.Tabs do
            t.Button.Size = UDim2.new(1, 0, 0, h)
            t.Icon.Frame.Position = UDim2.fromOffset(12, (h - 16) / 2)
        end
    end
    tabList:GetPropertyChangedSignal("AbsoluteSize"):Connect(function() Window.FitTabs() end)

    -- Sections: Window:AddSection("World", {Open=true}); every tab added after it sits inside. Click the name to open or close it.
    Window.Sections = {}
    local sideOrder, currentSection = 0, nil
    local SECTION_FILE = "VXNQR/lib/sections_" .. tostring(game.GameId) .. ".json"
    local openState = {}
    pcall(function()
        local saved = Http:JSONDecode(readfile(SECTION_FILE))
        for k, v in saved do if type(v) == "boolean" then openState[k] = v end end
    end)
    Window.FoldFile = "VXNQR/lib/folds_" .. tostring(game.GameId) .. ".json"
    Window.FoldState = {}
    pcall(function() for k, v in Http:JSONDecode(readfile(Window.FoldFile)) do if v == true then Window.FoldState[k] = true end end end)
    function Window:AddSection(name, sInfo)
        local S = {Name=name, Tabs={}, Open=not (sInfo and sInfo.Open == false)}
        if openState[name] ~= nil then S.Open = openState[name] end
        sideOrder += 1
        local head = new("TextButton", {AutoButtonColor=false, Text="", BackgroundTransparency=1, Size=UDim2.new(1, 0, 0, 28), LayoutOrder=sideOrder,
            Parent=tabList})
        local lbl = text({Parent=head, Position=UDim2.fromOffset(12, 0), Size=UDim2.new(1, -40, 1, 0), Text=name, TextSize=12, FontFace=SEMI,
            TextColor3=R.Muted, TextYAlignment=Enum.TextYAlignment.Center, TextTruncate=Enum.TextTruncate.AtEnd})
        local ch = drawIcon(head, "Chevron", R.Muted)
        ch.Frame.AnchorPoint = Vector2.new(1, 0.5)
        ch.Frame.Position = UDim2.new(1, -10, 0.5, 0)
        local hovering = false
        function S.Paint()
            local holdsActive = activeTab ~= nil and activeTab.Section == S and not S.Open
            local c = (hovering or holdsActive) and R.Ink or R.Muted
            tween(lbl, 100, {TextColor3=c})
            ch.Tween(c, 100)
        end
        function S:SetOpen(on, remember)
            S.Open = on == true
            for _, t in S.Tabs do t.Button.Visible = S.Open end
            tween(ch.Frame, 120, {Rotation=S.Open and 0 or -90})
            S.Paint()
            Window.FitTabs()
            if remember then
                openState[name] = S.Open
                pcall(function() writefile(SECTION_FILE, Http:JSONEncode(openState)) end)
            end
        end
        head.MouseEnter:Connect(function() hovering = true S.Paint() end)
        head.MouseLeave:Connect(function() hovering = false S.Paint() end)
        head.MouseButton1Click:Connect(function() S:SetOpen(not S.Open, true) end)
        table.insert(Library.ThemeHooks, S.Paint)
        S.Button = head
        ch.Frame.Rotation = S.Open and 0 or -90
        table.insert(Window.Sections, S)
        currentSection = S
        return S
    end

    function Window:AddTab(name, iconName)
        if Window.GameName and not currentSection then Window:AddSection(Window.GameName) end
        local Tab = {Name=name, Groupboxes={}, Section=currentSection}
        sideOrder += 1
        local btn = new("TextButton", {AutoButtonColor=false, Text="", BackgroundColor3=R.ButtonBg, BackgroundTransparency=1, Size=UDim2.new(1, 0, 0, 36),
            LayoutOrder=sideOrder, Visible=currentSection == nil or currentSection.Open, Parent=tabList}, {corner(12)})
        if currentSection then table.insert(currentSection.Tabs, Tab) end
        local bs = stroke(R.Line) bs.Transparency = 1 bs.Parent = btn
        hoverLayer(btn, 11)
        local ic = drawIcon(btn, (GEOMETRY[iconName] or LUCIDE.At[iconName]) and iconName or "Stack", R.Muted)
        ic.Frame.Position = UDim2.fromOffset(12, 10)
        local lbl = text({Parent=btn, Position=UDim2.fromOffset(38, 0), Size=UDim2.new(1, -44, 1, 0), Text=name, TextSize=13, FontFace=SEMI,
            TextColor3=R.Secondary, TextYAlignment=Enum.TextYAlignment.Center, TextTruncate=Enum.TextTruncate.AtEnd})
        -- How many features you turned on in this tab: green dot + number on the right
        local runPill = new("Frame", {AnchorPoint=Vector2.new(1, 0.5), Position=UDim2.new(1, -10, 0.5, 0), Size=UDim2.fromOffset(0, 18), AutomaticSize=Enum.AutomaticSize.X,
            BackgroundColor3=Color3.fromRGB(46, 160, 92), BackgroundTransparency=0.82, Visible=false, Parent=btn}, {corner(9), pad(7, 0, 7, 0)})
        local runDot = new("Frame", {AnchorPoint=Vector2.new(0, 0.5), Position=UDim2.new(0, 0, 0.5, 0), Size=UDim2.fromOffset(6, 6), BackgroundColor3=Color3.fromRGB(74, 222, 128), Parent=runPill}, {corner(3)})
        local runTxt = text({Parent=runPill, Position=UDim2.fromOffset(10, 0), Size=UDim2.new(0, 0, 1, 0), AutomaticSize=Enum.AutomaticSize.X, TextSize=11, FontFace=SEMI,
            TextColor3=Color3.fromRGB(134, 239, 172), TextYAlignment=Enum.TextYAlignment.Center, Text="0"})
        function Tab.RecountRunning()
            local n = 0
            for _, G in Tab.Groupboxes do for _, t in (G.Toggles or {}) do if t.Value and t.Default ~= true then n += 1 end end end
            local show = n > 0 and Library.Extras.RunCount
            runPill.Visible = show
            runTxt.Text = tostring(n)
            lbl.Size = UDim2.new(1, show and -86 or -44, 1, 0)
        end
        table.insert(Library.ExtrasHooks, function() Tab.RecountRunning() end)
        task.spawn(function()
            local on = true
            while runDot.Parent and not Library.Unloaded do
                if runPill.Visible then on = not on tween(runDot, 700, {BackgroundTransparency=on and 0 or 0.55}) end
                task.wait(0.8)
            end
        end)
        function Tab.Paint(on)
            tween(btn, 120, {BackgroundTransparency=on and 0 or 1})
            tween(bs, 120, {Transparency=on and 0 or 1})
            tween(lbl, 120, {TextColor3=on and R.Ink or R.Secondary})
            ic.Tween(on and R.Ink or R.Muted, 120)
        end
        table.insert(Library.ThemeHooks, function() Tab.Paint(activeTab == Tab) end)
        local page = new("ScrollingFrame", {Size=UDim2.fromScale(1, 1), BackgroundTransparency=1, BorderSizePixel=0, ScrollBarThickness=3,
            ScrollBarImageColor3=R.Line, CanvasSize=UDim2.new(), AutomaticCanvasSize=Enum.AutomaticSize.Y, ScrollingDirection=Enum.ScrollingDirection.Y,
            Visible=false, Parent=pagesHolder}, {pad(1, 1, 9, 2)})
        Tab.Page = page
        local cols = {}
        for i, side in {"Left", "Right"} do
            cols[side] = new("Frame", {Position=UDim2.new((i - 1) * 0.5, (i - 1) * 6, 0, 0), Size=UDim2.new(0.5, -6, 0, 0), AutomaticSize=Enum.AutomaticSize.Y,
                BackgroundTransparency=1, Parent=page}, {list(12)})
        end
        btn.MouseButton1Click:Connect(function() selectTab(Tab) end)
        Tab.Button, Tab.Icon = btn, ic
        table.insert(Window.Tabs, Tab)
        Window.FitTabs()
        if not activeTab then selectTab(Tab) end

        function Tab:AddGroupbox(gInfo)
            if type(gInfo) ~= "table" then gInfo = {Name=gInfo} end
            local col = cols[gInfo.Side == "Right" and "Right" or "Left"]
            local card = new("Frame", {Size=UDim2.new(1, 0, 0, 0), AutomaticSize=Enum.AutomaticSize.Y, BackgroundColor3=R.Panel,
                LayoutOrder=gInfo.Order or nextOrder(), Parent=col}, {corner(18), rim(), pad(16, 15, 16, 16), list(11)})
            local head = new("TextButton", {AutoButtonColor=false, Text="", BackgroundTransparency=1, Size=UDim2.new(1, 0, 0, 0), AutomaticSize=Enum.AutomaticSize.Y,
                LayoutOrder=1, Parent=card})
            text({Parent=head, Size=UDim2.new(1, -110, 0, 0), AutomaticSize=Enum.AutomaticSize.Y, Text=gInfo.Name or "", TextSize=16, FontFace=SEMI,
                TextWrapped=true})
            local chev = drawIcon(head, "Chevron", R.Muted)
            chev.Frame.AnchorPoint = Vector2.new(1, 0)
            chev.Frame.Position = UDim2.new(1, 0, 0, 1)
            local reset = new("TextButton", {AutoButtonColor=false, AnchorPoint=Vector2.new(1, 0), Position=UDim2.new(1, -24, 0, -3), Size=UDim2.fromOffset(62, 24),
                BackgroundColor3=R.ButtonBg, Text="", Visible=false, ZIndex=2, Parent=head}, {corner(8), stroke(R.Line)})
            hoverLayer(reset, 7)
            text({Parent=reset, Size=UDim2.fromScale(1, 1), Text="Reset", TextSize=12, FontFace=SEMI, TextColor3=R.Secondary,
                TextXAlignment=Enum.TextXAlignment.Center, TextYAlignment=Enum.TextYAlignment.Center})
            local box = new("Frame", {Size=UDim2.new(1, 0, 0, 0), AutomaticSize=Enum.AutomaticSize.Y, BackgroundColor3=R.Canvas, LayoutOrder=2,
                Parent=card}, {corner(13), stroke(R.Line), list(0)})
            local G = {Card=card, Box=box, Count=0, LastKind=nil, LastRow=nil, Name=gInfo.Name, TabName=Tab.Name, Toggles={}, Tab=Tab, Side=gInfo.Side, NoExtras=gInfo.NoExtras}
            local foldKey = tostring(Tab.Name) .. "/" .. tostring(gInfo.Name)
            function G.SetFolded(on, remember)
                box.Visible = not on
                tween(chev.Frame, 120, {Rotation=on and -90 or 0})
                if remember then
                    Window.FoldState[foldKey] = on or nil
                    pcall(function() writefile(Window.FoldFile, Http:JSONEncode(Window.FoldState)) end)
                end
            end
            function G.OnToggle()
                local changed = false
                for _, t in G.Toggles do if t.Value ~= (t.Default == true) then changed = true break end end
                reset.Visible = changed and Library.Extras.Reset
                Tab.RecountRunning()
            end
            table.insert(Library.ExtrasHooks, function()
                G.OnToggle()
                chev.Frame.Visible = Library.Extras.Fold
                if not Library.Extras.Fold and not box.Visible then G.SetFolded(false) end
                if Library.Extras.Fold and Window.FoldState[foldKey] then G.SetFolded(true) end
            end)
            chev.Frame.Visible = Library.Extras.Fold
            head.MouseButton1Click:Connect(function() if Library.Extras.Fold then G.SetFolded(box.Visible, true) end end)
            reset.MouseButton1Click:Connect(function()
                for _, t in G.Toggles do if t.Value ~= (t.Default == true) then t:SetValue(t.Default == true) end end
                Library:Notify({Title=gInfo.Name or "Reset", Description="Set back to how it started.", Time=2.5})
            end)
            if Window.FoldState[foldKey] and Library.Extras.Fold then G.SetFolded(true) end
            table.insert(Tab.Groupboxes, G)
            return Library._groupbox(G, Window, openPicker)
        end
        function Tab:AddLeftGroupbox(n) return Tab:AddGroupbox({Name=n, Side="Left"}) end
        function Tab:AddRightGroupbox(n) return Tab:AddGroupbox({Name=n, Side="Right"}) end
        return Tab
    end

    -- Window search: every control row in every tab, found by its title, subtitle or groupbox name
    local function collectEntries()
        local out = {}
        for _, tab in Window.Tabs do
            for _, G in tab.Groupboxes do
                local gname = ""
                gname = G.Name or ""
                if gname == "" then for _, c in G.Card:GetChildren() do if c:IsA("TextLabel") then gname = c.Text break end end end
                for _, r in G.Box:GetChildren() do
                    if r:IsA("Frame") and r.Visible and r:FindFirstChildOfClass("UIPadding") then
                        local texts, title = {}, nil
                        for _, d in r:GetDescendants() do
                            if (d:IsA("TextLabel") or d:IsA("TextButton")) and d.Text ~= "" and d.Visible then
                                table.insert(texts, d.Text)
                                -- control titles are SemiBold; help text is Regular
                                if not title and d.FontFace.Weight ~= Enum.FontWeight.Regular then title = d.Text end
                            end
                        end
                        if #texts > 0 then
                            table.insert(out, {Tab=tab, Row=r, Title=title or texts[1], Plain=title == nil, Group=gname, Order=#out + 1,
                                TitleL=(title or texts[1]):lower(), Hay=(table.concat(texts, " ") .. " " .. gname .. " " .. tab.Name):lower(),
                                Where=(gname .. " " .. tab.Name):lower()})
                        end
                    end
                end
            end
        end
        return out
    end
    local function flashRow(r)
        local p = r:FindFirstChildOfClass("UIPadding")
        local l, t, rr, b = p.PaddingLeft.Offset, p.PaddingTop.Offset, p.PaddingRight.Offset, p.PaddingBottom.Offset
        local hl = new("Frame", {Position=UDim2.fromOffset(-l + 4, -t + 3), Size=UDim2.new(1, l + rr - 8, 1, t + b - 6), BackgroundColor3=R.Accent,
            BackgroundTransparency=0.86, ZIndex=0, Parent=r}, {corner(10)})
        local hs = stroke(R.Accent) hs.Parent = hl
        task.delay(0.9, function()
            tween(hl, 500, {BackgroundTransparency=1})
            tween(hs, 500, {Transparency=1}).Completed:Connect(function() hl:Destroy() end)
        end)
    end
    local function jumpTo(e)
        for _, G in e.Tab.Groupboxes do if G.SetFolded and e.Row:IsDescendantOf(G.Box) and not G.Box.Visible then G.SetFolded(false, true) end end
        selectTab(e.Tab)
        task.wait()
        local page, s = e.Tab.Page, math.max(0.01, frameScale.Scale)
        local rel = (e.Row.AbsolutePosition.Y - page.AbsolutePosition.Y) / s + page.CanvasPosition.Y
        local maxY = math.max(0, page.AbsoluteCanvasSize.Y / s - page.AbsoluteSize.Y / s)
        tween(page, 220, {CanvasPosition=Vector2.new(0, math.clamp(rel - 70, 0, maxY))})
        flashRow(e.Row)
    end
    local function openSearch()
        dialogBody:ClearAllChildren()
        local entries = collectEntries()
        local box = searchField(dialogBody, "Search " .. #entries .. " settings")
        local ROW_H, MAX_H = 46, 306
        local scroller = new("ScrollingFrame", {Position=UDim2.fromOffset(0, 46), Size=UDim2.new(1, 0, 0, MAX_H), BackgroundTransparency=1, BorderSizePixel=0,
            ScrollBarThickness=3, ScrollBarImageColor3=R.Line, CanvasSize=UDim2.new(), AutomaticCanvasSize=Enum.AutomaticSize.Y,
            ScrollingDirection=Enum.ScrollingDirection.Y, Parent=dialogBody}, {list(5), pad(1, 1, 8, 1)})
        local hint = text({Parent=dialogBody, Position=UDim2.new(0, 2, 0, 46 + MAX_H + 12), Size=UDim2.new(1, -4, 0, 16), TextSize=12, TextColor3=R.Muted})
        local shownRows, first = {}, nil
        local function build(q)
            for _, r in shownRows do r:Destroy() end
            table.clear(shownRows)
            first = nil
            local words = {}
            for w in q:gmatch("%S+") do table.insert(words, w) end
            local hits = {}
            for _, e in entries do
                local ok = true
                for _, w in words do if not e.Hay:find(w, 1, true) then ok = false break end end
                if ok then
                    -- rank: words in the control title, then in the group/tab name, then only in help text; plain text rows last
                    local score = 0
                    for _, w in words do
                        if (" " .. e.TitleL):find(" " .. w, 1, true) then score += 0
                        elseif e.TitleL:find(w, 1, true) then score += 1
                        elseif e.Where:find(w, 1, true) then score += 3
                        else score += 6 end
                    end
                    if e.Plain then score += 4 end
                    table.insert(hits, {e=e, s=score})
                end
            end
            table.sort(hits, function(a, b) if a.s ~= b.s then return a.s < b.s end return a.e.Order < b.e.Order end)
            for i, h in hits do
                if i > 80 then break end
                local e = h.e
                first = first or e
                local row = new("TextButton", {Size=UDim2.new(1, 0, 0, ROW_H), BackgroundColor3=R.Panel, AutoButtonColor=false, Text="", LayoutOrder=i,
                    Parent=scroller}, {corner(11)})
                local st = stroke(R.Line) st.Parent = row
                text({Parent=row, Position=UDim2.fromOffset(14, 6), Size=UDim2.new(1, -44, 0, 18), Text=e.Title, TextSize=14, FontFace=SEMI,
                    TextTruncate=Enum.TextTruncate.AtEnd})
                text({Parent=row, Position=UDim2.fromOffset(14, 25), Size=UDim2.new(1, -44, 0, 15), Text=e.Tab.Name .. "  ›  " .. e.Group, TextSize=12,
                    TextColor3=R.Muted, TextTruncate=Enum.TextTruncate.AtEnd})
                local ch = drawIcon(row, "Chevron", R.Muted)
                ch.Frame.AnchorPoint = Vector2.new(1, 0.5)
                ch.Frame.Position = UDim2.new(1, -12, 0.5, 0)
                ch.Frame.Rotation = -90
                row.MouseEnter:Connect(function() row.BackgroundColor3 = R.RowHover st.Color = R.HoverEdge end)
                row.MouseLeave:Connect(function() row.BackgroundColor3 = R.Panel st.Color = R.Line end)
                row.MouseButton1Click:Connect(function() closeDialog() task.spawn(jumpTo, e) end)
                table.insert(shownRows, row)
            end
            if #hits == 0 then
                table.insert(shownRows, text({Parent=scroller, Size=UDim2.new(1, 0, 0, 41), Text="No matches.", TextSize=13, TextColor3=R.Muted,
                    TextXAlignment=Enum.TextXAlignment.Center, TextYAlignment=Enum.TextYAlignment.Center}))
            end
            scroller.CanvasPosition = Vector2.new()
            hint.Text = (q == "" and #entries .. " settings" or #hits .. (#hits == 1 and " match" or " matches")) .. "  ·  Enter opens the top result"
        end
        onQuery(box, build)
        box.FocusLost:Connect(function(enter)
            if enter and first then local e = first closeDialog() task.spawn(jumpTo, e) end
        end)
        build("")
        openDialog("Search", 62 + 46 + MAX_H + 12 + 16 + 18)
        task.defer(function() box:CaptureFocus() end)
    end
    Window.OpenSearch = openSearch
    searchBtn.MouseButton1Click:Connect(openSearch)
    track(UserInputService.InputBegan:Connect(function(i, processed)
        if processed or not Window.Visible or overlay.Visible then return end
        if i.KeyCode == Enum.KeyCode.F and (UserInputService:IsKeyDown(Enum.KeyCode.LeftControl) or UserInputService:IsKeyDown(Enum.KeyCode.RightControl)) then
            openSearch()
        end
    end))

    local restorePill
    function Window:SetVisible(on)
        on = on == true
        Window.Visible = on
        frame.Visible = on
        if on and restorePill then restorePill:Destroy() restorePill = nil end
        if not on then closeDialog() end
    end
    function Window:Center() frame.Position = UDim2.fromScale(0.5, 0.5) end
    function Window:SetFooter(t) footer.Text = t end

    -- Minimise to the brand pill, close hides (menu key shows it again).
    -- Touch devices have no menu key, so close also leaves the pill there.
    local function minimise()
        Window:SetVisible(false)
        -- Top-centre: at the bottom it covered the hotbar on phones (abilities couldn't be dragged).
        restorePill = new("TextButton", {AnchorPoint=Vector2.new(0.5, 0), Position=UDim2.new(0.5, 0, 0, 12), Size=UDim2.fromOffset(brandW, 38),
            BackgroundTransparency=1, Text="", AutoButtonColor=false, Parent=ScreenGui})
        scaled(restorePill, true)
        local copy = brand:Clone()
        copy.Position = UDim2.new()
        copy.Parent = restorePill
        restorePill.MouseButton1Click:Connect(function() Window:SetVisible(true) end)
    end
    minBtn.MouseButton1Click:Connect(minimise)
    closeBtn.MouseButton1Click:Connect(function()
        if UserInputService.TouchEnabled and not UserInputService.KeyboardEnabled then return minimise() end
        Window:SetVisible(false)
        Library:Notify({Title=info.Title or "ethereal.cc", Description="Hidden. Press " .. tostring(keyName(Library.ToggleKeybind) or "the menu key") .. " to show it again.", Time=4})
    end)

    -- Resize grip (bottom-right corner); minimum 760x500, saved for next time
    local resizing = false
    do
        local grip = new("TextButton", {AnchorPoint=Vector2.new(1, 1), Position=UDim2.new(1, -3, 1, -3), Size=UDim2.fromOffset(18, 18),
            BackgroundTransparency=1, Text="", AutoButtonColor=false, ZIndex=40, Parent=frame})
        local gi = drawIcon(grip, "Grip", R.Muted)
        gi.Frame.Position = UDim2.fromOffset(1, 1)
        grip.MouseEnter:Connect(function() gi.Tween(R.Ink, 90) end)
        grip.MouseLeave:Connect(function() if not resizing then gi.Tween(R.Muted, 90) end end)
        local start, startSize, startPos, startZoom, startAbs
        if IS_TOUCH then grip.Size = UDim2.fromOffset(34, 34) gi.Frame.Position = UDim2.fromOffset(17, 17) end
        grip.InputBegan:Connect(function(i)
            if i.UserInputType ~= Enum.UserInputType.MouseButton1 and i.UserInputType ~= Enum.UserInputType.Touch then return end
            resizing, start, startSize, startPos = true, i.Position, frame.Size, frame.Position
            startZoom, startAbs = Library.Zoom, frame.AbsoluteSize
        end)
        track(UserInputService.InputEnded:Connect(function(i)
            if resizing and (i.UserInputType == Enum.UserInputType.MouseButton1 or i.UserInputType == Enum.UserInputType.Touch) then
                resizing = false
                gi.Tween(R.Muted, 90)
                if IS_TOUCH then Library:SetZoom(Library.Zoom) else pcall(writefile, SIZE_FILE, Http:JSONEncode({W=frame.Size.X.Offset, H=frame.Size.Y.Offset})) end
            end
        end))
        track(UserInputService.InputChanged:Connect(function(i)
            if not resizing or (i.UserInputType ~= Enum.UserInputType.MouseMovement and i.UserInputType ~= Enum.UserInputType.Touch) then return end
            if IS_TOUCH then
                -- phones: the window already fills the screen, so the corner zooms the whole menu
                local raw = i.Position - start
                local f = math.max((startAbs.X + raw.X) / startAbs.X, (startAbs.Y + raw.Y) / startAbs.Y)
                Library:SetZoom(startZoom * f, false)
                local grow = startAbs * (Library.Zoom / startZoom) - startAbs
                frame.Position = UDim2.new(startPos.X.Scale, startPos.X.Offset + grow.X / 2, startPos.Y.Scale, startPos.Y.Offset + grow.Y / 2)
                return
            end
            local s = frameScale.Scale
            local vp = workspace.CurrentCamera.ViewportSize / s
            local d = (i.Position - start) / s
            local w = math.clamp(startSize.X.Offset + d.X, 760, vp.X - 20)
            local h = math.clamp(startSize.Y.Offset + d.Y, 500, vp.Y - 20)
            frame.Size = UDim2.fromOffset(math.floor(w), math.floor(h))
            -- keep the top-left corner where it was (the window is centre-anchored)
            local dw, dh = (w - startSize.X.Offset) * s, (h - startSize.Y.Offset) * s
            frame.Position = UDim2.new(startPos.X.Scale, startPos.X.Offset + dw / 2, startPos.Y.Scale, startPos.Y.Offset + dh / 2)
        end))
    end

    -- Drag by the caption (CaptionHeight 65)
    do
        local dragging, start, startPos
        frame.InputBegan:Connect(function(i)
            if i.UserInputType ~= Enum.UserInputType.MouseButton1 and i.UserInputType ~= Enum.UserInputType.Touch then return end
            if overlay.Visible or resizing or (i.Position.Y - frame.AbsolutePosition.Y) > 65 * frameScale.Scale then return end
            dragging, start, startPos = true, i.Position, frame.Position
            i.Changed:Connect(function() if i.UserInputState == Enum.UserInputState.End then dragging = false end end)
        end)
        track(UserInputService.InputEnded:Connect(function(i)
            if i.UserInputType == Enum.UserInputType.MouseButton1 or i.UserInputType == Enum.UserInputType.Touch then dragging = false end
        end))
        track(UserInputService.InputChanged:Connect(function(i)
            if dragging and not UserInputService:IsMouseButtonPressed(Enum.UserInputType.MouseButton1) and i.UserInputType == Enum.UserInputType.MouseMovement then dragging = false end
            if dragging and (i.UserInputType == Enum.UserInputType.MouseMovement or i.UserInputType == Enum.UserInputType.Touch) then
                local d = i.Position - start
                frame.Position = UDim2.new(startPos.X.Scale, startPos.X.Offset + d.X, startPos.Y.Scale, startPos.Y.Offset + d.Y)
            end
        end))
    end
    if Library._attachHub and info.Hub ~= false then
        local ok, err = pcall(Library._attachHub, {Window=Window, Info=info, searchField=searchField, onQuery=onQuery, openPicker=openPicker, selectTab=selectTab, flashRow=flashRow,
            overlay=overlay, active=function() return activeTab end, Status=status})
        if not ok then warn("[Nightline UI] hub: " .. tostring(err)) end
    end
    return Window
end

-- Menu key
track(UserInputService.InputBegan:Connect(function(input, processed)
    if capturing or UserInputService:GetFocusedTextBox() then return end
    local k = keyName(Library.ToggleKeybind)
    if k and input.KeyCode.Name == k then Library:Toggle() end
end))

---------------------------------------------------------------------------------------------------
-- Groupbox elements
local function element(kind, idx, info)
    local e = {Type=kind, Idx=idx, Info=info, Changed=nil, Callback=info.Callback}
    function e:OnChanged(fn) e.Changed = fn end
    function e:_fire()
        safe(e.Changed, e.Value)
        safe(e.Callback, e.Value)
        if e._fav then safe(e._fav, e.Value) end
    end
    return e
end

function Library._groupbox(G, Window, openPicker)
    -- A row inside the inner box; rows after the first get a 1px divider inset 15 (Margin 15,0)
    local function row(kind, padY)
        local tight = kind == "Button" and G.LastKind == "Button"
        local divider
        if G.Count > 0 and not tight then
            divider = new("Frame", {Size=UDim2.new(1, 0, 0, 1), BackgroundTransparency=1, LayoutOrder=nextOrder(), Parent=G.Box},
                {new("Frame", {Position=UDim2.fromOffset(15, 0), Size=UDim2.new(1, -30, 1, 0), BackgroundColor3=R.Line, BorderSizePixel=0})})
        end
        padY = padY or 11
        local r = new("Frame", {Size=UDim2.new(1, 0, 0, 0), AutomaticSize=Enum.AutomaticSize.Y, BackgroundTransparency=1, LayoutOrder=nextOrder(), Parent=G.Box})
        local p = pad(kind == "Button" and 10 or 15, padY)
        p.Parent = r
        if tight and G.LastPad then G.LastPad.PaddingBottom = UDim.new(0, 4) p.PaddingTop = UDim.new(0, 4) end
        G.Count += 1
        G.LastKind, G.LastPad = kind, p
        return r, divider
    end
    local function visibility(e, r, divider)
        function e:SetVisible(on) r.Visible = on if divider then divider.Visible = on end end
        if Library._register then Library._register(e, r, G) end
    end
    -- Left text column: title + optional muted subtitle
    local function textColumn(r, title, sub, rightWidth)
        local col = new("Frame", {Size=UDim2.new(1, -rightWidth, 0, 0), AutomaticSize=Enum.AutomaticSize.Y, BackgroundTransparency=1, Parent=r}, {list(3)})
        local t = text({Parent=col, Size=UDim2.new(1, 0, 0, 0), AutomaticSize=Enum.AutomaticSize.Y, Text=title or "", TextSize=13, FontFace=SEMI,
            TextWrapped=true, LayoutOrder=1})
        local s = text({Parent=col, Size=UDim2.new(1, 0, 0, 0), AutomaticSize=Enum.AutomaticSize.Y, Text=sub or "", TextSize=12, TextColor3=R.Muted,
            TextWrapped=true, LayoutOrder=2, Visible=(sub or "") ~= ""})
        return col, t, s
    end
    -- Key picker chip, attached to the right side of a label or toggle row
    local function keyPicker(r, rightOffset, idx, kInfo)
        kInfo = kInfo or {}
        local kp = element("KeyPicker", idx, kInfo)
        kp.Value = keyName(kInfo.Default) or "None"
        kp.Mode = kInfo.Mode or "Toggle"
        local chip = new("TextButton", {AutoButtonColor=false, AnchorPoint=Vector2.new(1, 0), Position=UDim2.new(1, -rightOffset, 0, -4),
            Size=UDim2.fromOffset(96, 26), BackgroundColor3=R.ButtonBg, Text="", Parent=r}, {corner(9)})
        local cs = stroke(R.Line) cs.Parent = chip
        hoverLayer(chip, 8)
        local ic = drawIcon(chip, "Keyboard", R.Muted, 1.3, 0.8)
        ic.Frame.Position = UDim2.fromOffset(9, 6.6)
        local lbl = text({Parent=chip, Position=UDim2.fromOffset(28, 0), Size=UDim2.new(1, -34, 1, 0), TextSize=12, FontFace=SEMI, TextColor3=R.Secondary,
            TextYAlignment=Enum.TextYAlignment.Center, TextTruncate=Enum.TextTruncate.AtEnd})
        local function paint() lbl.Text = kp.Value end
        function kp:SetValue(v)
            if type(v) == "table" then kp.Mode = v[2] or kp.Mode v = v[1] end
            kp.Value = keyName(v) or "None"
            paint()
            kp:_fire()
        end
        function kp:OnClick(fn) kp.Clicked = fn end
        function kp:GetState() return kp.Toggled == true end
        chip.MouseButton1Click:Connect(function()
            if capturing then return end
            capturing = kp
            lbl.Text = "Press a key…"
            cs.Color = R.Ink
            local conn
            conn = UserInputService.InputBegan:Connect(function(input)
                local key
                if input.UserInputType == Enum.UserInputType.Keyboard then key = input.KeyCode.Name
                elseif input.UserInputType == Enum.UserInputType.MouseButton2 then key = "MB2"
                else return end
                conn:Disconnect()
                cs.Color = R.Line
                if key == "Escape" then paint() else kp:SetValue(key == "Backspace" and "None" or key) end
                task.defer(function() capturing = nil end)
            end)
        end)
        track(UserInputService.InputBegan:Connect(function(input, processed)
            if capturing or processed or UserInputService:GetFocusedTextBox() then return end
            if input.KeyCode.Name == kp.Value then
                kp.Toggled = not kp.Toggled
                safe(kp.Clicked, kp.Toggled)
            end
        end))
        paint()
        if idx then Library.Options[idx] = kp end
        return kp, chip
    end

    local G2 = {}

    local function addToggle(idx, info, style)
        info = info or {}
        local isSwitch = style ~= "Checkbox"
        local r, divider = row("Toggle")
        local ctrlW = isSwitch and 36 or 18
        local _, title, sub = textColumn(r, info.Text or idx, info.Tooltip, ctrlW + 14)
        local t = element("Toggle", idx, info)
        t.Value = info.Default == true
        local hit = new("TextButton", {Size=UDim2.fromScale(1, 1), BackgroundTransparency=1, Text="", ZIndex=2, Parent=r})
        local ctrl, knob, grad, cstroke, mark, markScale
        if isSwitch then
            ctrl = new("Frame", {AnchorPoint=Vector2.new(1, 0), Position=UDim2.new(1, 0, 0, -1.5), Size=UDim2.fromOffset(36, 20), BackgroundColor3=R.ButtonBg, Parent=r}, {corner(10)})
            grad = silver() grad.Parent = ctrl
            cstroke = stroke(R.Line) cstroke.Parent = ctrl
            knob = new("Frame", {AnchorPoint=Vector2.new(0, 0.5), Position=UDim2.new(0, 3, 0.5, 0), Size=UDim2.fromOffset(14, 14), BackgroundColor3=R.Muted, Parent=ctrl}, {corner(7)})
        else
            ctrl = new("Frame", {AnchorPoint=Vector2.new(1, 0), Position=UDim2.new(1, 0, 0, -0.5), Size=UDim2.fromOffset(18, 18), BackgroundColor3=R.ButtonBg, Parent=r}, {corner(6)})
            grad = silver() grad.Parent = ctrl
            cstroke = stroke(R.Line) cstroke.Parent = ctrl
            mark = drawIcon(ctrl, "Check", R.AccentInk, 1.8, 0.9)
            mark.Frame.Position = UDim2.fromOffset(1.8, 1.8)
            markScale = new("UIScale", {Parent=mark.Frame})
        end
        local over = false
        local function paint(animate)
            local on, ms = t.Value, animate and 140 or 0
            grad.Enabled = on
            local bg = on and Color3.new(1, 1, 1) or (over and R.RowHover or R.ButtonBg)
            if ms > 0 then tween(ctrl, ms, {BackgroundColor3=bg}) else ctrl.BackgroundColor3 = bg end
            cstroke.Color = on and R.PrimaryEdge or (over and R.HoverEdge or R.Line)
            if knob then
                local pos = UDim2.new(0, on and 19 or 3, 0.5, 0)
                local kc = on and R.AccentInk or (over and R.Secondary or R.Muted)
                if ms > 0 then tween(knob, ms, {Position=pos, BackgroundColor3=kc}, Enum.EasingStyle.Back) else knob.Position = pos knob.BackgroundColor3 = kc end
            else
                mark.Frame.Visible = on
                if on and ms > 0 then markScale.Scale = 0.5 tween(markScale, 160, {Scale=1}, Enum.EasingStyle.Back) end
            end
        end
        table.insert(Library.ThemeHooks, function() paint(false) end)
        hit.MouseEnter:Connect(function() over = true paint(false) end)
        hit.MouseLeave:Connect(function() over = false paint(false) end)
        function t:SetValue(v)
            v = v == true
            if t.Value == v then paint(false) return end
            t.Value = v
            paint(true)
            t:_fire()
            if G.OnToggle then G.OnToggle() end
        end
        t.Default, t.Text = info.Default == true, info.Text or idx
        if G.Toggles and not G.NoExtras then table.insert(G.Toggles, t) end
        -- Right-click binds a key to this toggle; the key shows next to its name.
        -- Keybind: a small key button left of the switch (hover to see it). Right-click stays for Favorites.
        if G.TabName and not G.NoExtras then
            local bindKey = tostring(G.TabName) .. "/" .. tostring(G.Name) .. "/" .. tostring(info.Text or idx)
            local textCol = title.Parent
            local keyBtn = new("TextButton", {AutoButtonColor=false, AnchorPoint=Vector2.new(1, 0), Position=UDim2.new(1, -(ctrlW + 8), 0, -1), Size=UDim2.fromOffset(22, 22),
                BackgroundColor3=R.ButtonBg, BackgroundTransparency=1, Text="", Visible=false, ZIndex=3, Parent=r}, {corner(7)})
            local kStroke = stroke(R.Line) kStroke.Transparency = 1 kStroke.Parent = keyBtn
            local kIcon = drawIcon(keyBtn, "Keyboard", R.Muted, 1.3, 0.8)
            kIcon.Frame.Position = UDim2.fromOffset(4, 4)
            local kLbl = text({Parent=keyBtn, Size=UDim2.fromScale(1, 1), TextSize=11, FontFace=SEMI, TextColor3=R.Secondary, ZIndex=4,
                TextXAlignment=Enum.TextXAlignment.Center, TextYAlignment=Enum.TextYAlignment.Center, Text=""})
            local overRow, overKey, waiting = false, false, false
            local function paintKey()
                local on = Library.Extras.Binds
                local k = Library.ToggleBinds.Get(bindKey)
                local label = waiting and "Press a key" or k
                keyBtn.Visible = on and (label ~= nil or overRow or overKey)
                kIcon.Frame.Visible = label == nil
                kLbl.Text = label or ""
                local w = label and (#label * 7 + 16) or 22
                keyBtn.Size = UDim2.fromOffset(w, 22)
                keyBtn.BackgroundTransparency = (label or overKey) and 0 or 1
                kStroke.Transparency = (label or overKey) and 0 or 1
                kStroke.Color = waiting and R.Ink or R.Line
                textCol.Size = UDim2.new(1, -(ctrlW + 14 + (on and (w + 10) or 0)), 0, 0)
            end
            local k = Library.ToggleBinds.Get(bindKey)
            if k then Library.ToggleBinds.Attach(bindKey, k, t) end
            hit.MouseEnter:Connect(function() overRow = true paintKey() end)
            hit.MouseLeave:Connect(function() overRow = false task.defer(paintKey) end)
            keyBtn.MouseEnter:Connect(function() overKey = true paintKey() end)
            keyBtn.MouseLeave:Connect(function() overKey = false paintKey() end)
            table.insert(Library.ExtrasHooks, paintKey)
            keyBtn.MouseButton1Click:Connect(function()
                if capturing then return end
                capturing, waiting = t, true
                paintKey()
                local conn, done
                local function finish(key)
                    if done then return end
                    done = true
                    if conn then conn:Disconnect() end
                    if key == "Backspace" then Library.ToggleBinds.Set(bindKey, nil, t)
                    elseif key and key ~= "Escape" then Library.ToggleBinds.Set(bindKey, key, t) end
                    waiting = false
                    paintKey()
                    task.defer(function() if capturing == t then capturing = nil end end)
                end
                task.defer(function()
                    conn = UserInputService.InputBegan:Connect(function(input)
                        if input.UserInputType == Enum.UserInputType.Keyboard then finish(input.KeyCode.Name)
                        elseif input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.MouseButton2 then finish(nil) end
                    end)
                end)
                task.delay(6, function() finish(nil) end)
            end)
            paintKey()
        end
        function t:SetText(s) title.Text = s end
        function t:SetDisabled(d) t.Disabled = d hit.Active = not d ctrl.BackgroundTransparency = d and 0.5 or 0 end
        function t:AddKeyPicker(kidx, kInfo)
            local kp = keyPicker(r, ctrlW + 10, kidx, kInfo)
            title.Parent.Size = UDim2.new(1, -(ctrlW + 14 + 106), 0, 0)
            local prev = kp.Clicked
            kp:OnClick(function(state) if kInfo and kInfo.SyncToggleState then t:SetValue(not t.Value) end safe(prev, state) end)
            return kp
        end
        hit.MouseButton1Click:Connect(function() if not t.Disabled then t:SetValue(not t.Value) end end)
        visibility(t, r, divider)
        paint(false)
        if idx then Library.Toggles[idx] = t end
        return t
    end
    function G2:AddToggle(idx, info) return addToggle(idx, info, info and info.Style) end
    function G2:AddCheckbox(idx, info) return addToggle(idx, info, "Checkbox") end
    function G2:AddSwitch(idx, info) return addToggle(idx, info, "Switch") end

    function G2:AddSlider(idx, info)
        info = info or {}
        local r, divider = row("Slider")
        list(10).Parent = r
        local s = element("Slider", idx, info)
        local min, max, rounding = info.Min or 0, info.Max or 100, info.Rounding or 0
        local head = new("Frame", {Size=UDim2.new(1, 0, 0, 17), BackgroundTransparency=1, LayoutOrder=1, Parent=r})
        local title = text({Parent=head, Size=UDim2.new(1, -80, 1, 0), Text=info.Text or idx, TextSize=13, FontFace=SEMI, TextTruncate=Enum.TextTruncate.AtEnd})
        local valueLbl = text({Parent=head, AnchorPoint=Vector2.new(1, 0), Position=UDim2.fromScale(1, 0), Size=UDim2.new(0, 80, 1, 0), TextSize=13,
            TextColor3=R.Muted, TextXAlignment=Enum.TextXAlignment.Right})
        local area = new("TextButton", {Size=UDim2.new(1, 0, 0, 18), BackgroundTransparency=1, Text="", AutoButtonColor=false, LayoutOrder=2, Parent=r})
        local rail = new("Frame", {AnchorPoint=Vector2.new(0, 0.5), Position=UDim2.new(0, 7, 0.5, 0), Size=UDim2.new(1, -14, 0, 4), BackgroundColor3=R.Line, Parent=area}, {corner(2)})
        local fill = new("Frame", {Size=UDim2.fromScale(0, 1), BackgroundColor3=Color3.new(1, 1, 1), Parent=rail}, {corner(2), silver()})
        local knob = new("Frame", {AnchorPoint=Vector2.new(0.5, 0.5), Position=UDim2.fromScale(0, 0.5), Size=UDim2.fromOffset(14, 14), BackgroundColor3=Color3.new(1, 1, 1),
            Parent=rail}, {corner(7), silver(), stroke(R.PrimaryEdge)})
        local knobScale = new("UIScale", {Parent=knob})
        local function fmt(v)
            local str = rounding > 0 and string.format("%." .. rounding .. "f", v) or tostring(math.floor(v + 0.5))
            if math.abs(v) >= 10000 and (info.Compact ~= false) then
                local a = math.abs(v)
                for _, u in {{1e12, "T"}, {1e9, "B"}, {1e6, "M"}, {1e3, "K"}} do
                    if a >= u[1] then str = (string.format("%.2f", v / u[1]):gsub("%.?0+$", "")) .. u[2] break end
                end
            end
            return str .. (info.Suffix or "")
        end
        local function round(v)
            local m = 10 ^ rounding
            return math.clamp(math.floor(v * m + 0.5) / m, min, max)
        end
        local function paint()
            local a = max > min and (s.Value - min) / (max - min) or 0
            fill.Size = UDim2.fromScale(a, 1)
            knob.Position = UDim2.fromScale(a, 0.5)
            valueLbl.Text = fmt(s.Value)
        end
        s.Value = round(info.Default or min)
        s.Min, s.Max = min, max
        function s:SetValue(v)
            v = round(tonumber(v) or min)
            if v == s.Value then paint() return end
            s.Value = v
            paint()
            s:_fire()
        end
        function s:SetMin(v) min = v s.Min = v s:SetValue(s.Value) end
        function s:SetMax(v) max = v s.Max = v s:SetValue(s.Value) end
        function s:SetText(t) title.Text = t end
        local dragging = false
        local function setFrom(x)
            local a = math.clamp((x - rail.AbsolutePosition.X) / math.max(1, rail.AbsoluteSize.X), 0, 1)
            s:SetValue(min + (max - min) * a)
        end
        area.InputBegan:Connect(function(i)
            if i.UserInputType == Enum.UserInputType.MouseButton1 or i.UserInputType == Enum.UserInputType.Touch then
                dragging = true
                tween(knobScale, 100, {Scale=1.15})
                setFrom(i.Position.X)
            end
        end)
        track(UserInputService.InputChanged:Connect(function(i)
            if dragging and (i.UserInputType == Enum.UserInputType.MouseMovement or i.UserInputType == Enum.UserInputType.Touch) then setFrom(i.Position.X) end
        end))
        track(UserInputService.InputEnded:Connect(function(i)
            if dragging and (i.UserInputType == Enum.UserInputType.MouseButton1 or i.UserInputType == Enum.UserInputType.Touch) then
                dragging = false
                tween(knobScale, 100, {Scale=1})
            end
        end))
        visibility(s, r, divider)
        paint()
        if idx then Library.Options[idx] = s end
        return s
    end

    function G2:AddDropdown(idx, info)
        info = info or {}
        local r, divider = row("Dropdown")
        local d = element("Dropdown", idx, info)
        d.Multi = info.Multi == true
        d.Values = table.clone(info.Values or {})
        d.Value = d.Multi and {} or nil
        local _, title, sub = textColumn(r, info.Text or idx, "", 96)
        sub.Visible = true
        sub.TextSize = 13
        sub.TextWrapped = false
        sub.TextTruncate = Enum.TextTruncate.AtEnd
        sub.AutomaticSize = Enum.AutomaticSize.None
        sub.Size = UDim2.new(1, 0, 0, 16)
        local btn = makeButton(r, "Quiet", "Choose", {Size=UDim2.fromOffset(0, 30), AutoX=true, PadX=9, AnchorPoint=Vector2.new(1, 0.5),
            Position=UDim2.new(1, 6, 0.5, 0)})
        btn.TextXAlignment = Enum.TextXAlignment.Left
        btn.Text = "Choose   "
        local chev = drawIcon(btn, "Chevron", R.Secondary, 1.45, 0.85)
        chev.Frame.AnchorPoint = Vector2.new(1, 0.5)
        chev.Frame.Position = UDim2.new(1, 4, 0.5, 0)
        local hit = new("TextButton", {Size=UDim2.new(1, -110, 1, 0), BackgroundTransparency=1, Text="", Parent=r})
        local function exists(v) for _, x in d.Values do if x == v then return true end end return false end
        local function display()
            if d.Multi then
                local keys = {}
                for k, on in d.Value do if on then table.insert(keys, tostring(k)) end end
                table.sort(keys)
                sub.Text = #keys == 0 and "None" or #keys <= 2 and table.concat(keys, ", ") or (keys[1] .. ", " .. keys[2] .. " +" .. (#keys - 2))
                btn.Text = (#keys == 0 and "Choose" or "Change") .. "   "
            else
                sub.Text = d.Value ~= nil and tostring(d.Value) or (info.NullText or "None")
                btn.Text = (d.Value == nil and "Choose" or "Change") .. "   "
            end
        end
        function d:SetValue(v)
            if d.Multi then
                if type(v) == "string" then v = v == "" and {} or {[v]=true} end
                local t = {}
                for k, on in v or {} do
                    if type(on) ~= "boolean" then t[on] = true elseif on and exists(k) then t[k] = true end
                end
                d.Value = t
            else
                if v == nil then d.Value = nil elseif exists(v) then d.Value = v else return end
            end
            display()
            d:_fire()
        end
        function d:SetValues(values)
            d.Values = table.clone(values or {})
            if d.Multi then
                for k in d.Value do if not exists(k) then d.Value[k] = nil end end
            end
            display()
        end
        function d:AddValues(values) for _, v in values do table.insert(d.Values, v) end display() end
        function d:GetActiveValues()
            if not d.Multi then return d.Value end
            local out = {}
            for k, on in d.Value do if on then table.insert(out, k) end end
            return out
        end
        function d:SetText(t) title.Text = t end
        local function open() openPicker(d) end
        btn.MouseButton1Click:Connect(open)
        hit.MouseButton1Click:Connect(open)
        if info.Default ~= nil then
            if d.Multi then d:SetValue(info.Default) elseif type(info.Default) == "number" and d.Values[info.Default] then d.Value = d.Values[info.Default] else d.Value = exists(info.Default) and info.Default or nil end
        end
        display()
        visibility(d, r, divider)
        if idx then Library.Options[idx] = d end
        return d
    end

    function G2:AddInput(idx, info)
        info = info or {}
        local r, divider = row("Input")
        list(8).Parent = r
        local e = element("Input", idx, info)
        e.Value = tostring(info.Default or "")
        local title = text({Parent=r, Size=UDim2.new(1, 0, 0, 0), AutomaticSize=Enum.AutomaticSize.Y, Text=info.Text or idx, TextSize=13, FontFace=SEMI,
            TextWrapped=true, LayoutOrder=1})
        local field = new("Frame", {Size=UDim2.new(1, 0, 0, 32), BackgroundColor3=R.ButtonBg, LayoutOrder=2, Parent=r}, {corner(10)})
        local fs = stroke(R.Line) fs.Parent = field
        local box = new("TextBox", {Position=UDim2.fromOffset(11, 0), Size=UDim2.new(1, -22, 1, 0), BackgroundTransparency=1, Text=e.Value,
            PlaceholderText=info.Placeholder or "", PlaceholderColor3=R.Muted, TextColor3=R.Ink, TextSize=13, FontFace=REG,
            ClearTextOnFocus=info.ClearTextOnFocus == true, TextXAlignment=Enum.TextXAlignment.Left, ClipsDescendants=true, Parent=field})
        local function commit()
            local v = box.Text
            if info.Numeric then v = tostring(tonumber(v) or tonumber(e.Value) or 0) box.Text = v end
            if info.MaxLength then v = v:sub(1, info.MaxLength) box.Text = v end
            if v == e.Value then return end
            e.Value = v
            e:_fire()
        end
        box.Focused:Connect(function() tween(fs, 100, {Color=R.Ink}) end)
        box.FocusLost:Connect(function() tween(fs, 100, {Color=R.Line}) commit() end)
        if not info.Finished then box:GetPropertyChangedSignal("Text"):Connect(function() if box:IsFocused() then commit() end end) end
        function e:SetValue(v) e.Value = tostring(v or "") box.Text = e.Value e:_fire() end
        function e:SetText(t) title.Text = t end
        visibility(e, r, divider)
        if idx then Library.Options[idx] = e end
        return e
    end

    function G2:AddButton(info, func)
        if type(info) ~= "table" then info = {Text=info, Func=func} end
        local r, divider = row("Button", 10)
        local b = makeButton(r, info.Primary and "Primary" or "Default", info.Text or "Button", {Size=UDim2.new(1, 0, 0, info.Primary and 38 or 34)})
        local e = {Type="Button", Button=b, Info=info}
        b.MouseButton1Click:Connect(function()
            if info.DoubleClick then
                if e.Armed and os.clock() - e.Armed < 1.5 then e.Armed = nil b.Text = info.Text safe(info.Func) return end
                e.Armed = os.clock()
                b.Text = "Click again to confirm"
                task.delay(1.5, function() if e.Armed then e.Armed = nil b.Text = info.Text end end)
                return
            end
            safe(info.Func)
        end)
        function e:SetText(t) b.Text = t end
        function e:AddButton(i2, f2) return G2:AddButton(i2, f2) end
        visibility(e, r, divider)
        return e
    end

    function G2:AddLabel(info, wrap)
        if type(info) ~= "table" then info = {Text=info, DoesWrap=wrap} end
        local wraps = info.DoesWrap == true or wrap == true
        local r, divider = row("Label")
        local lbl = text({Parent=r, Size=UDim2.new(1, 0, 0, 0), AutomaticSize=Enum.AutomaticSize.Y, Text=info.Text or "", TextSize=13,
            FontFace=wraps and REG or SEMI, TextColor3=wraps and R.Muted or R.Ink, TextWrapped=true, RichText=true})
        local e = {Type="Label", Label=lbl, Text=lbl.Text}
        function e:SetText(t) e.Text = tostring(t) lbl.Text = e.Text end
        function e:AddKeyPicker(kidx, kInfo)
            lbl.Size = UDim2.new(1, -106, 0, 0)
            return keyPicker(r, 0, kidx, kInfo)
        end
        visibility(e, r, divider)
        return e
    end

    -- Info row (the Nightline DockPanel rows): icon, title, muted text, optional right-side value
    function G2:AddInfo(info)
        info = info or {}
        local r, divider = row("Info", 12)
        local iconName = info.Icon or "Stack"
        local ic = drawIcon(r, iconName, iconName == "Logo" and Color3.new(1, 1, 1) or R.Muted, 1.45, iconName == "Logo" and 1 or 1)
        ic.Frame.Position = UDim2.fromOffset(1, iconName == "Logo" and 10 or 9)
        if iconName == "Logo" and ic.Frame:IsA("ImageLabel") then logoGradient(ic.Frame) end
        local col = new("Frame", {Position=UDim2.fromOffset(29, 0), Size=UDim2.new(1, -29 - (info.Value and 56 or 0), 0, 0), AutomaticSize=Enum.AutomaticSize.Y,
            BackgroundTransparency=1, Parent=r}, {list(3)})
        local t = text({Parent=col, Size=UDim2.new(1, 0, 0, 0), AutomaticSize=Enum.AutomaticSize.Y, Text=info.Title or "", TextSize=13, FontFace=SEMI,
            TextWrapped=true, LayoutOrder=1})
        local d = text({Parent=col, Size=UDim2.new(1, 0, 0, 0), AutomaticSize=Enum.AutomaticSize.Y, Text=info.Text or "", TextSize=13, TextColor3=R.Muted,
            TextWrapped=true, LayoutOrder=2, RichText=true})
        local v
        if info.Value then
            v = text({Parent=r, AnchorPoint=Vector2.new(1, 0), Position=UDim2.new(1, 0, 0, 0), Size=UDim2.fromOffset(52, 17), Text=info.Value, TextSize=12,
                FontFace=SEMI, TextColor3=R.Secondary, TextXAlignment=Enum.TextXAlignment.Right})
        end
        local e = {Type="Info"}
        function e:SetText(x) d.Text = x end
        function e:SetTitle(x) t.Text = x end
        function e:SetValue(x) if v then v.Text = x end end
        visibility(e, r, divider)
        return e
    end

    -- Colour picker: swatch + hex on the row; the dialog has a saturation/value square, a hue bar and a hex box
    function G2:AddColorPicker(idx, info)
        info = info or {}
        local r, divider = row("Color")
        local e = element("ColorPicker", idx, info)
        e.Value = info.Default or Color3.new(1, 1, 1)
        local _, title = textColumn(r, info.Text or info.Title or idx, nil, 120)
        local hexLbl = text({Parent=r, AnchorPoint=Vector2.new(1, 0), Position=UDim2.new(1, -38, 0, 0), Size=UDim2.fromOffset(76, 17), TextSize=12,
            TextColor3=R.Muted, TextXAlignment=Enum.TextXAlignment.Right})
        local sw = new("TextButton", {AnchorPoint=Vector2.new(1, 0), Position=UDim2.new(1, 0, 0, -2.5), Size=UDim2.fromOffset(28, 22), Text="",
            AutoButtonColor=false, Parent=r}, {corner(7), stroke(R.Line)})
        local hit = new("TextButton", {Size=UDim2.fromScale(1, 1), BackgroundTransparency=1, Text="", ZIndex=2, Parent=r})
        local function paint() sw.BackgroundColor3 = e.Value hexLbl.Text = "#" .. e.Value:ToHex():upper() end
        function e:Set(c, silent)
            e.Value = c
            paint()
            if not silent then e:_fire() end
        end
        function e:SetValueRGB(c) e:Set(c) end
        function e:SetValue(hsv) if typeof(hsv) == "Color3" then e:Set(hsv) elseif type(hsv) == "table" then e:Set(Color3.fromHSV(hsv[1], hsv[2], hsv[3])) end end
        function e:SetText(t) title.Text = t end
        local function open()
            local D = Window._dialog
            local body = D.Body
            body:ClearAllChildren()
            local original = e.Value
            local h, sat, val = e.Value:ToHSV()
            local sq = new("TextButton", {Size=UDim2.new(1, 0, 0, 150), Text="", AutoButtonColor=false, Parent=body}, {corner(10)})
            new("Frame", {Size=UDim2.fromScale(1, 1), BackgroundColor3=Color3.new(1, 1, 1), Parent=sq},
                {corner(10), new("UIGradient", {Transparency=NumberSequence.new(0, 1)})})
            new("Frame", {Size=UDim2.fromScale(1, 1), BackgroundColor3=Color3.new(0, 0, 0), Parent=sq},
                {corner(10), new("UIGradient", {Transparency=NumberSequence.new(1, 0), Rotation=90})})
            local ring = new("Frame", {AnchorPoint=Vector2.new(0.5, 0.5), Size=UDim2.fromOffset(14, 14), BackgroundTransparency=1, Parent=sq},
                {corner(7), new("UIStroke", {Color=Color3.new(1, 1, 1), Thickness=2})})
            local keys = {}
            for i = 0, 6 do table.insert(keys, ColorSequenceKeypoint.new(i / 6, Color3.fromHSV((i / 6) % 1, 1, 1))) end
            local hueBar = new("TextButton", {Position=UDim2.fromOffset(0, 162), Size=UDim2.new(1, 0, 0, 14), Text="", AutoButtonColor=false,
                BackgroundColor3=Color3.new(1, 1, 1), Parent=body}, {corner(7), new("UIGradient", {Color=ColorSequence.new(keys)})})
            local knob = new("Frame", {AnchorPoint=Vector2.new(0.5, 0.5), Position=UDim2.fromScale(0, 0.5), Size=UDim2.fromOffset(8, 20),
                BackgroundColor3=Color3.new(1, 1, 1), Parent=hueBar}, {corner(4), new("UIStroke", {Color=Color3.new(0, 0, 0), Transparency=0.5})})
            local preview = new("Frame", {Position=UDim2.fromOffset(0, 190), Size=UDim2.fromOffset(34, 34), Parent=body}, {corner(10), stroke(R.Line)})
            local field = new("Frame", {Position=UDim2.fromOffset(44, 190), Size=UDim2.new(1, -44, 0, 34), BackgroundColor3=R.ButtonBg, Parent=body}, {corner(12)})
            local fs = stroke(R.Line) fs.Parent = field
            local box = new("TextBox", {Position=UDim2.fromOffset(12, 0), Size=UDim2.new(1, -24, 1, 0), BackgroundTransparency=1, Text="",
                TextColor3=R.Ink, TextSize=13, FontFace=REG, ClearTextOnFocus=false, TextXAlignment=Enum.TextXAlignment.Left, Parent=field})
            local lastFire = 0
            local function update(fire)
                sq.BackgroundColor3 = Color3.fromHSV(h, 1, 1)
                ring.Position = UDim2.fromScale(sat, 1 - val)
                knob.Position = UDim2.fromScale(h, 0.5)
                local c = Color3.fromHSV(h, sat, val)
                preview.BackgroundColor3 = c
                if not box:IsFocused() then box.Text = "#" .. c:ToHex():upper() end
                if fire == true or (fire and os.clock() - lastFire > 0.06) then lastFire = os.clock() e:Set(c) end
            end
            local mode
            local function drag(pos)
                if mode == "sv" then
                    sat = math.clamp((pos.X - sq.AbsolutePosition.X) / sq.AbsoluteSize.X, 0, 1)
                    val = 1 - math.clamp((pos.Y - sq.AbsolutePosition.Y) / sq.AbsoluteSize.Y, 0, 1)
                elseif mode == "hue" then
                    h = math.clamp((pos.X - hueBar.AbsolutePosition.X) / hueBar.AbsoluteSize.X, 0, 0.999)
                end
                update("throttle")
            end
            local conns = {}
            local function begin(m) return function(i)
                if i.UserInputType == Enum.UserInputType.MouseButton1 or i.UserInputType == Enum.UserInputType.Touch then mode = m drag(i.Position) end
            end end
            table.insert(conns, sq.InputBegan:Connect(begin("sv")))
            table.insert(conns, hueBar.InputBegan:Connect(begin("hue")))
            table.insert(conns, UserInputService.InputChanged:Connect(function(i)
                if mode and (i.UserInputType == Enum.UserInputType.MouseMovement or i.UserInputType == Enum.UserInputType.Touch) then drag(i.Position) end
            end))
            table.insert(conns, UserInputService.InputEnded:Connect(function(i)
                if mode and (i.UserInputType == Enum.UserInputType.MouseButton1 or i.UserInputType == Enum.UserInputType.Touch) then mode = nil update(true) end
            end))
            box.Focused:Connect(function() fs.Color = R.Ink end)
            box.FocusLost:Connect(function()
                fs.Color = R.Line
                local ok, c = pcall(Color3.fromHex, (box.Text:gsub("[^%x]", "")))
                if ok and c then h, sat, val = c:ToHSV() end
                update(true)
            end)
            local cancel = makeButton(body, "Quiet", "Cancel", {Size=UDim2.fromOffset(0, 34), AutoX=true, PadX=12, Position=UDim2.fromOffset(-12, 240)})
            local done = makeButton(body, "Primary", "Done", {Size=UDim2.fromOffset(90, 42), AnchorPoint=Vector2.new(1, 0), Position=UDim2.new(1, 0, 0, 236)})
            cancel.MouseButton1Click:Connect(function() e:Set(original) D.Close() end)
            done.MouseButton1Click:Connect(function() update(true) D.Close() end)
            D.SetCleanup(function() for _, c in conns do c:Disconnect() end end)
            update(false)
            D.Open(info.Text or info.Title or "Colour", 62 + 236 + 42 + 18)
        end
        sw.MouseButton1Click:Connect(open)
        hit.MouseButton1Click:Connect(open)
        paint()
        visibility(e, r, divider)
        if idx then Library.Options[idx] = e end
        return e
    end
    function G2:AddLabelColorPicker(idx, info) return G2:AddColorPicker(idx, info) end

    -- Theme manager: presets plus a custom editor (Background, panels, text, accent pair, logo pair)
    function G2:AddThemeManager()
        local names = {}
        for _, p in PRESETS do table.insert(names, p.Name) end
        local dd = G2:AddDropdown(nil, {Text="Theme", Values=names, AllowNull=false, NullText="Custom"})
        dd.Value = Library.ThemeName ~= "Custom" and Library.ThemeName or nil
        dd:SetValues(names)
        local FIELDS = {{"Background", "Background"}, {"Surface", "Cards & panels"}, {"Text", "Text"}, {"Accent", "Accent"},
            {"AccentShade", "Accent shade"}, {"Logo", "Logo colour"}, {"LogoShade", "Logo shade"}}
        local pickers = {}
        local syncing = false
        local function sync()
            syncing = true
            for _, f in FIELDS do pickers[f[1]]:Set(hex(Library.ThemeSeeds[f[1]]), true) end
            syncing = false
        end
        for _, f in FIELDS do
            local pk = G2:AddColorPicker(nil, {Text=f[2], Default=hex(Library.ThemeSeeds[f[1]])})
            pk:OnChanged(function(c)
                if syncing then return end
                local seeds = table.clone(Library.ThemeSeeds)
                seeds[f[1]] = "#" .. c:ToHex():upper()
                Library:SetTheme({Seeds=seeds})
                if dd.Value ~= nil then dd.Value = nil dd:SetValues(names) end
            end)
            pickers[f[1]] = pk
        end
        dd:OnChanged(function(v) if v then Library:SetTheme(v) sync() end end)
        -- follow theme changes made anywhere (other windows, scripts)
        table.insert(Library.ThemeHooks, function()
            sync()
            local want = Library.ThemeName ~= "Custom" and Library.ThemeName or nil
            if dd.Value ~= want then dd.Value = want dd:SetValues(names) end
        end)
        G2:AddButton({Text="Reset to Nightline", Func=function() Library:SetTheme("Nightline") dd.Value = "Nightline" dd:SetValues(names) sync() end})
        -- Look and extras get their own boxes on the Settings tab
        local look, extras = G2, G2
        if G.Tab then
            look = G.Tab:AddGroupbox({Name="Menu look", Side=G.Side or "Left", NoExtras=true})
            extras = G.Tab:AddGroupbox({Name="Menu extras", Side=(G.Side == "Right") and "Left" or "Right", NoExtras=true})
        end
        if Library.LightsSeason then
            look:AddToggle(nil, {Text="Christmas lights", Default=Library.LightsOn, Callback=function(v) Library:SetLights(v) end})
        end
        look:AddToggle(nil, {Text="Live weather on Home", Default=Library.LiveSkyOn, Tooltip="The game's sky and weather behind the greeting.",
            Callback=function(v) Library:SetLiveSky(v) end})
        -- Same file the ethereal.cc loader reads: on = skip the loader window next time
        local AUTO_FILE = "VXNQR/autolaunch.txt"
        local autoNow = false
        pcall(function() autoNow = isfile(AUTO_FILE) and readfile(AUTO_FILE) == "1" end)
        look:AddToggle(nil, {Text="Auto launch", Default=autoNow, Tooltip="Skip the loader window next time.",
            Callback=function(v) pcall(function() if not isfolder("VXNQR") then makefolder("VXNQR") end writefile(AUTO_FILE, v and "1" or "0") end) end})
        do
            local token = 0
            look:AddSlider(nil, {Text="Menu size", Default=math.floor(Library.Zoom * 100 + 0.5), Min=40, Max=100, Rounding=0, Suffix="%",
                Callback=function(v)
                    token += 1
                    local me = token
                    task.delay(0.35, function() if me == token then Library:SetZoom(v / 100) end end)
                end})
        end
        for _, x in {
            {"RunCount", "Running count", "Green number next to each tab: how many of its features are on."},
            {"Binds", "Keybinds", "Hover a switch and click the key button next to it, then press a key."},
            {"BindPopup", "Keybind popup", "Small popup when a key turns something on or off."},
            {"Reset", "Reset buttons", "Puts a section back how it started."},
            {"Fold", "Fold sections", "Click a section's title to hide it."},
        } do
            extras:AddToggle(nil, {Text=x[2], Default=Library.Extras[x[1]], Tooltip=x[3], Callback=function(v) Library:SetExtra(x[1], v) end})
        end
        return dd
    end

    function G2:AddDivider()
        -- An empty spacer row: the next row draws its own divider
        local spacer = new("Frame", {Size=UDim2.new(1, 0, 0, 6), BackgroundTransparency=1, LayoutOrder=nextOrder(), Parent=G.Box})
        return {SetVisible=function(_, on) spacer.Visible = on end}
    end

    G2.Container = G.Box
    return G2
end


return Library
]==]
local net = fetch("brain.bin")
if not (code and brain and menu and lib and net) then tell("Could not download everything. Check your internet and run it again.") return end
local ready = {["Nightline/rivals_brain.lua"] = brain, ["Nightline/rivals_menu.lua"] = menu, ["Nightline/Nightline.lua"] = lib, [AI .. "brain.bin"] = net}

-- the script asks for its files by path. These two answer with the downloads, everything else is a normal file
local function read(path)
    if ready[path] then return ready[path] end
    if path:sub(1, #AI) == AI then return (assert(fetch(path:sub(#AI + 1)), "no file " .. path)) end
    return readfile(path)
end
local function has(path)
    if ready[path] then return true end
    if path:sub(1, #AI) ~= AI then return isfile(path) end
    local name, S = path:sub(#AI + 1), getgenv().NLRivalsAI
    local data = fetch(name)
    if S and (not S.model or S.model.Name .. ".bin" ~= name) then return false end          -- the match changed while it downloaded
    if not data and FILES[name] then
        tell("The map did not download. Trying again.")
        task.delay(3, function() if S then S.model = nil end end)
    end
    return data ~= nil
end

local run, err = loadstring("return function(readfile, isfile, ...) " .. code .. "\nend", "=rivals_ai")
if not run then tell("Could not start: " .. tostring(err):sub(1, 120)) return end
run()(read, has)

-- get the map as soon as a match opens, so it is there before F4
local S, seen = getgenv().NLRivalsAI, nil
while S and not S.dead do
    for _, m in ipairs(workspace:GetChildren()) do
        if m.Name ~= seen and m:FindFirstChild("Spawns") and m:FindFirstChild("Extra") and m:FindFirstChild("Primary") then
            seen = m.Name
            if not fetch(seen .. ".bin") then seen = nil end
        end
    end
    task.wait(1)
end