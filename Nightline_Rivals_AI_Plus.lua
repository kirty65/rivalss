-- RIVALS AI by Nightline Research (etherealhub.cc/research/rivals-ai). Apache License 2.0, keep the NOTICE file.
-- Plus copy: own GUI (rivals_gui.lua, embedded below), modified rivals_ai.lua and rivals_menu.lua; no external UI library, no analytics.
-- This one file gets the menu, brain and map. Press F4 in a match.
-- Assets: getgenv().RivalsAIBase overrides the mirror URL (trailing slash optional); getgenv().RivalsAIOwnOnly = true skips the original host.
local MIRROR = "https://raw.githubusercontent.com/kirty65/rivalss/main/assets/"
local ORIGIN = "https://etherealhub.cc/research/rivals-ai/run/"
local function normBase(u)
    u = tostring(u or "")
    if u ~= "" and u:sub(-1) ~= "/" then u = u .. "/" end
    return u
end
local BASES = { normBase(getgenv().RivalsAIBase or MIRROR) }
if not getgenv().RivalsAIOwnOnly then BASES[#BASES + 1] = ORIGIN end
local AI, KEEP = "Nightline/rivals/ai/", "Nightline/rivals/live/"
local FILES = {
    ["rivals_ai.lua"] = {url = "rivals_ai.lua", v = "7111383b", size = 25946, parts = {25946}, keep = false},
    ["rivals_brain.lua"] = {url = "rivals_brain.lua", v = "448c7890", size = 8241, parts = {8241}, keep = false},
    ["rivals_menu.lua"] = {url = "rivals_menu.lua", v = "1b887bd0", size = 14073, parts = {14073}, keep = false},
    ["brain.bin"] = {url = "brain.bin", v = "5712866c", size = 1056680, parts = {1056680}, keep = false},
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

-- one web file, tried on every base in order. Some executors change raw data in game:HttpGet, so the size is checked and request is the second try
local function get(path, size)
    local web = request or http_request or (syn and syn.request)
    for try = 1, 3 do
        for _, base in ipairs(BASES) do
            if base ~= "" then
                local url = base .. path
                local ok, d = pcall(function() return game:HttpGet(url) end)
                if ok and type(d) == "string" and #d == size then return d end
                if web then
                    local ok2, r = pcall(web, {Url = url, Method = "GET"})
                    if ok2 and type(r) == "table" and type(r.Body) == "string" and #r.Body == size then return r.Body end
                end
            end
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
     yaw-rotated maps handled. ]]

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
}
local D = {
	opt = opts, gunsonly = true, on = false, heat = 0.6, held = {}, log = {},
	stats = {steps = 0, shots = 0, hits = 0, kills = 0}, cons = {},
}
getgenv().NLRivalsAI = D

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
	D.turn, D.aim, D.aimId = nil, nil, nil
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
	local to = Brain.npos(map, Brain.nxt(map, node, g.goal)) - g.pos
	if to.Magnitude < 1.5 then to = Brain.npos(map, Brain.nxt(map, Brain.nxt(map, node, g.goal), g.goal)) - g.pos end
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
	D.stats.shots += 1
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
		D.stats.hits += 1
		g.hp -= (head and head <= t) and weapon.crit or weapon.damage
		if g.hp <= 0 then
			D.stats.kills += 1
			D.ghost = nil
		end
	end
end

local state = {
	eq = 0, rel = 0, cd = 0, slide = 0, slcd = 0, ads = 0, rl = false,
	pdx = {0, 0}, sn = 9, ky = 0, kp = 0, lv = Vector3.zero, mk = 0, sy = 0,
	tid = nil, bail = nil,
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
local function isReflecting(obj)
	for _, a in obj:GetDescendants() do
		if a:IsA("Animator") then
			for _, t in a:GetPlayingAnimationTracks() do
				local anim = t.Animation
				if anim and REFLECT[anim.AnimationId:match("%d+") or ""] then return true end
			end
		end
	end
	return false
end

local function checkKatana(p, char, e, dist)
	local last = guard[p] or {at = -9}
	guard[p] = last
	local up, now = false, os.clock()
	local vm = workspace:FindFirstChild("ViewModels")
	if vm then
		for _, v in vm:GetChildren() do
			if v:IsA("Model") and v.Name:sub(1, #p.Name + 3) == p.Name .. " - " and isReflecting(v) then up = true end
		end
	end
	if not up then up = isReflecting(char) end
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

	-- the hotbar gives us ammo but no timers, count those down here
	if state.slot ~= slot then
		state.eq, state.rl, state.cd, state.slot = weapon.equip, false, 0, slot
	elseif state.ammo and g.ammo < state.ammo then
		state.cd = weapon.cooldown
		state.rl = false
		state.shot = os.clock()
		if D.ghost then for _ = 1, state.ammo - g.ammo do hitGhost(g.name) end end
	end
	if state.rl and (g.ammo > (state.ammo or 0) and weapon.seg == 0 or state.rel <= 0) then state.rl = false end
	state.ammo = g.ammo
	if g.ammo <= 0 and g.res > 0 and not state.rl and weapon.melee == 0 and state.eq <= 0 then
		state.rl, state.rel = true, weapon.rl
	end
	if state.hp and hum.Health < state.hp - 1 then state.hurt = os.clock() end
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
	local foes, mates, count = {}, {}, 0
	local env, team = me:GetAttribute("EnvironmentID"), me:GetAttribute("TeamID")
	if env == nil or team == nil then
		D.ghost, D.foes, D.M, D.A = nil, nil, nil, nil
		release()
		return say("waiting for duel and team data")
	end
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
			checkKatana(p, other, ent, (wp - feetW).Magnitude)
			if p:GetAttribute("TeamID") ~= team then
				count += 1
				if #foes < 3 then table.insert(foes, ent) end
			elseif #mates < 2 then
				table.insert(mates, ent)
			end
		end
	end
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

	for _, f in foes do
		local feet = f.wp
		f.vis = f.alive and (clear(eye, feet + Vector3.new(0, 4.7, 0)) or clear(eye, feet + Vector3.new(0, 2.5, 0)))
		-- don't restart the reaction timer on a quick peek
		local id, now = f.id or "target", os.clock()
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
	local nearVis = 999
	for _, f in foes do if f.alive and f.vis then nearVis = math.min(nearVis, (f.wp - feetW).Magnitude) end end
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
	local aimYaw, aimPitch, now = wrap(yaw + dy), math.clamp(pitch + dp, -1.35, 1.35), os.clock()
	-- a player behind a wall can line up better than the one we can see
	local lock, near, hidden, raised = false, 9, 9, false
	local aimDir = Vector3.new(math.sin(aimYaw) * math.cos(aimPitch), math.sin(aimPitch), math.cos(aimYaw) * math.cos(aimPitch))
	local best, bestAngle, prev, prevAngle = nil, math.huge, nil, math.huge
	for _, e in foes do
		if e.alive then
			local angle = math.acos(math.clamp((e.wp + Vector3.new(0, 3, 0) - eye).Unit:Dot(aimDir), -1, 1))
			if e.vis then
				lock = true
				if angle < near then near = angle end
				if angle < bestAngle then best, bestAngle = e, angle end
			else
				hidden = math.min(hidden, angle)
			end
			if state.tid ~= nil and e.id == state.tid then prev, prevAngle = e, angle end
		end
	end
	if lock and hidden < 0.26 and near > 0.26 then lock = false end
	-- stay on the last target while it is still in view and not much further off the aim line
	local target = best
	if best and prev and prev.vis and prevAngle <= bestAngle + 0.12 then target = prev end
	raised = target ~= nil and (target.df or 0) > 0
	state.tid = target and target.id or nil
	if lock and target then
		D.aim = {id = target.id, part = target.part, ghost = target.ghost or false}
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
	local smartJump, smartDir = false, 0
	if opts.smart and act.move > 0 and self.gnd then
		local v = root.AssemblyLinearVelocity
		if math.sqrt(v.X * v.X + v.Z * v.Z) < 6 then
			local hi = ((act.move - 1) * 2) % 16
			local c = math.min(self.lidar[hi * 3 + 2] or 1, self.lidar[hi * 3 + 3] or 1)
			if c < 0.14 then
				smartJump = true
				smartDir = (math.floor(now * 3) % 2 == 0) and 1 or -1
				D.stats.unstick = (D.stats.unstick or 0) + 1
			end
		end
	end
	local angle = (act.move - 1) * math.pi / 4
	local fw, rt = act.move > 0 and math.cos(angle) or 0, act.move > 0 and -math.sin(angle) or 0
	hold("W", fw > 0.38)
	hold("S", fw < -0.38)
	if smartDir ~= 0 then
		hold("D", smartDir > 0)
		hold("A", smartDir < 0)
	else
		hold("D", rt > 0.38)
		hold("A", rt < -0.38)
	end
	hold("Space", act.jump == 1 or smartJump)
	if act.low == 1 and self.gnd and state.slide <= 0 and state.slcd <= 0 and act.move > 0 then
		hold("C", true)
		state.slide, state.slcd, state.sy = 1, 1.25, pos.Y
	elseif act.low == 2 then
		hold("C", true)
	elseif state.slide <= 0.6 then
		hold("C", false)
	end
	if act.jump == 1 or smartJump then state.slide = 0 end
	state.low = (act.low == 2 or state.slide > 0) and 1 or 0
	local ads = opts.zoom and lock and act.aim == 1 and weapon.melee == 0 and not state.rl and state.eq <= 0
	hold("M2", ads)
	state.ads = math.clamp(state.ads + (ads and DT / 0.2 * weapon.aim_speed or -DT / 0.12), 0, 1)
	hold("M1", lock and act.fire == 1 and not raised)
	if weapon.melee > 0 and lock and act.fire == 1 and state.cd <= 0 and state.eq <= 0 then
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
	D.stats.steps += 1
	say(("%s   %s %d   %s\nshots on target %d/%d   targets down %d"):format(
		D.map.h.name, g.name, g.ammo, count > 0 and (count .. " opponent(s) in duel") or "practice target", D.stats.hits, D.stats.shots, D.stats.kills))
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

-- re-read the target every frame so the crosshair sits on the moving hitbox
local function trackAim()
	local a = D.aim
	if not a then return end
	local wp
	if a.ghost then
		wp = D.ghost and toWorld(D.ghost.pos)
	else
		local part = a.part
		if part and part.Parent then wp = part.Position - Vector3.new(0, 3, 0) end
	end
	if not wp then return end
	local eyeP = cam.CFrame.Position
	local at
	if opts.head then
		local head = wp + Vector3.new(0, 4.75, 0)
		if clear(eyeP, head) then at = head end
	end
	if not at then
		local body = wp + Vector3.new(0, 2, 0)
		if clear(eyeP, body) then at = body end
	end
	if not at then return end
	local d = at - eyeP
	local flat = math.sqrt(d.X * d.X + d.Z * d.Z)
	if flat < 1e-4 then return end
	return math.atan2(d.X, d.Z), math.atan2(d.Y, flat), true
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
	local speed = D.lock and opts.aim or opts.look
	local t, top = (D.lock and 0.1 or 0.25) / speed, (D.lock and 7 or 4) * speed
	local ty, tp, live
	if D.lock and opts.track then ty, tp, live = trackAim() end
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
	D.aim, D.aimId = nil, nil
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
		local gui = loadstring(readfile("Nightline/rivals_gui.lua"), "rivals_gui")()
		loadstring(readfile("Nightline/rivals_menu.lua"), "rivals_menu")(D, gui)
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

assert(Library, "rivals_gui.lua did not load")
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
run:AddButton({Text = "Clear numbers", Func = function() S.stats, S.played = {steps = 0, shots = 0, hits = 0, kills = 0}, 0 say("Numbers cleared") end})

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
    for _, k in {"Zoom", "Jump", "Slide", "Swap", "Track", "Head", "Smart"} do Toggles[k]:SetValue(true) end
    Options.Level:SetValue("Full strength") say("Back to how it was trained")
end})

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
local KEEP = {"PlayKey", "Weapons", "Level", "Aim", "React", "Miss", "Random", "Look", "Reload", "HideMenu", "Target", "Corner", "Zoom", "Jump", "Slide", "Swap", "Track", "Head", "Smart"}
local ready, dirty, setting = false, false, false
local function apply()
    O.aim, O.react, O.err = Options.Aim.Value / 100, Options.React.Value / 1000, Options.Miss.Value
    O.look, O.reload, S.heat = Options.Look.Value / 100, Options.Reload.Value / 100, Options.Random.Value / 100
    O.zoom, O.jump, O.slide, O.swap = Toggles.Zoom.Value, Toggles.Jump.Value, Toggles.Slide.Value, Toggles.Swap.Value
    O.track, O.head, O.smart = Toggles.Track.Value, Toggles.Head.Value, Toggles.Smart.Value
    O.target, O.text, S.gunsonly = Toggles.Target.Value, Toggles.Corner.Value, Options.Weapons.Value == "Guns only"
    dirty = ready
end
for _, k in {"Look", "Random", "Reload", "Weapons", "PlayKey"} do Options[k]:OnChanged(apply) end
for _, k in {"HideMenu", "Target", "Corner", "Zoom", "Jump", "Slide", "Swap", "Track", "Head", "Smart"} do Toggles[k]:OnChanged(apply) end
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
        stats:SetText(("Played %d s, %d decisions\nReloads: %d   Gun swaps: %d%s"):format(S.played or 0, s.steps, s.reloads or 0, s.swaps or 0,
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
local gui = [==[
-- Own GUI for RIVALS AI Plus. Written for this copy: no HTTP, no telemetry, no external library.
-- API used by rivals_menu.lua: Library.Options, Library.Toggles, Library:Notify,
-- Library:CreateWindow, Library.ScreenGui, Library:Toggle, Library:OnUnload, Library:Unload.
-- Colours and sizes are in this file; edit freely.

local Players = game:GetService("Players")
local TweenService = game:GetService("TweenService")
local UIS = game:GetService("UserInputService")

if setthreadidentity then pcall(setthreadidentity, 8) end

-- Theme ------------------------------------------------------------------------------------------------------------------
local R = {
    Canvas = Color3.fromRGB(15, 15, 15),
    Panel = Color3.fromRGB(24, 24, 24),
    Card = Color3.fromRGB(29, 29, 29),
    Line = Color3.fromRGB(48, 48, 48),
    Ink = Color3.fromRGB(242, 242, 242),
    Secondary = Color3.fromRGB(205, 205, 205),
    Muted = Color3.fromRGB(148, 148, 148),
    Accent = Color3.fromRGB(120, 196, 255),
    AccentInk = Color3.fromRGB(12, 22, 32),
    Button = Color3.fromRGB(38, 38, 38),
    Hover = Color3.fromRGB(52, 52, 52),
    Track = Color3.fromRGB(62, 62, 62),
    Notify = Color3.fromRGB(26, 26, 26),
}

local Library = {
    Options = {},
    Toggles = {},
    Windows = {},
    Connections = {},
    UnloadCallbacks = {},
    ToggleKeybind = Enum.KeyCode.RightShift,
    Unloaded = false,
}

local keyPickers = {}
local capturing = nil

local function safe(fn, ...)
    if not fn then return end
    local ok, err = pcall(fn, ...)
    if not ok then warn("[RIVALS AI gui] " .. tostring(err)) end
end

local function track(conn)
    table.insert(Library.Connections, conn)
    return conn
end

local function new(class, props, children)
    local inst = Instance.new(class)
    for k, v in pairs(props or {}) do inst[k] = v end
    for _, c in ipairs(children or {}) do c.Parent = inst end
    return inst
end

local function corner(radius)
    local c = Instance.new("UICorner")
    c.CornerRadius = UDim.new(0, radius or 8)
    return c
end

local function stroke(color, thickness)
    local s = Instance.new("UIStroke")
    s.Color = color or R.Line
    s.Thickness = thickness or 1
    s.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
    return s
end

local function pad(top, right, bottom, left)
    local p = Instance.new("UIPadding")
    p.PaddingTop = UDim.new(0, top or 0)
    p.PaddingRight = UDim.new(0, right or top or 0)
    p.PaddingBottom = UDim.new(0, bottom or top or 0)
    p.PaddingLeft = UDim.new(0, left or right or top or 0)
    return p
end

local function list(padding, halign, valign)
    local l = Instance.new("UIListLayout")
    l.SortOrder = Enum.SortOrder.LayoutOrder
    l.Padding = UDim.new(0, padding or 0)
    l.FillDirection = Enum.FillDirection.Vertical
    l.HorizontalAlignment = halign or Enum.HorizontalAlignment.Left
    l.VerticalAlignment = valign or Enum.VerticalAlignment.Top
    return l
end

local function label(props)
    local base = {
        BackgroundTransparency = 1,
        BorderSizePixel = 0,
        TextColor3 = R.Ink,
        TextSize = 13,
        Font = Enum.Font.Gotham,
        TextXAlignment = Enum.TextXAlignment.Left,
        TextYAlignment = Enum.TextYAlignment.Center,
    }
    for k, v in pairs(props or {}) do base[k] = v end
    return new("TextLabel", base)
end

local function keyName(v)
    if typeof(v) == "EnumItem" then return v.Name end
    if type(v) == "table" then return keyName(v[1]) end
    if type(v) == "string" then return v end
    return nil
end

-- ScreenGui, parented as protected as the executor allows ------------------------------------------------------------
local gui = new("ScreenGui", {
    Name = "RivalsAI_Gui",
    IgnoreGuiInset = true,
    ResetOnSpawn = false,
    ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
    DisplayOrder = 1000,
    Enabled = true,
})

local function mountGui()
    if gethui then
        local ok, h = pcall(gethui)
        if ok and h then
            local ok2 = pcall(function() gui.Parent = h end)
            if ok2 and gui.Parent then return end
        end
    end
    local ok = pcall(function() gui.Parent = game:GetService("CoreGui") end)
    if ok and gui.Parent then return end
    local ok2 = pcall(function() gui.Parent = Players.LocalPlayer:WaitForChild("PlayerGui", 5) end)
    if not ok2 or not gui.Parent then gui.Parent = Players.LocalPlayer:FindFirstChild("PlayerGui") end
end
mountGui()
Library.ScreenGui = gui

-- Notifications (top right, stay visible when the window is hidden) ---------------------------------------------------
local notifyOrder = 0
local notifyHolder = new("Frame", {
    Name = "Notifications",
    AnchorPoint = Vector2.new(1, 0),
    Position = UDim2.new(1, -14, 0, 14),
    Size = UDim2.new(0, 300, 0, 0),
    AutomaticSize = Enum.AutomaticSize.Y,
    BackgroundTransparency = 1,
    ZIndex = 10,
    Parent = gui,
}, { list(8, Enum.HorizontalAlignment.Right, Enum.VerticalAlignment.Top) })

function Library:Notify(info, time)
    if Library.Unloaded then return end
    if type(info) ~= "table" then info = { Description = tostring(info), Time = time } end
    notifyOrder += 1
    local card = new("Frame", {
        Size = UDim2.new(1, 0, 0, 0),
        AutomaticSize = Enum.AutomaticSize.Y,
        BackgroundColor3 = R.Notify,
        BorderSizePixel = 0,
        LayoutOrder = notifyOrder,
        Parent = notifyHolder,
    }, { corner(10), stroke(R.Line), pad(12, 14, 12, 14), list(4) })
    label({
        Parent = card,
        Size = UDim2.new(1, 0, 0, 0),
        AutomaticSize = Enum.AutomaticSize.Y,
        Text = tostring(info.Title or "RIVALS AI"),
        TextSize = 13,
        Font = Enum.Font.GothamBold,
        TextColor3 = R.Ink,
        TextWrapped = true,
        LayoutOrder = 1,
    })
    local desc = tostring(info.Description or info.Text or "")
    if desc ~= "" then
        label({
            Parent = card,
            Size = UDim2.new(1, 0, 0, 0),
            AutomaticSize = Enum.AutomaticSize.Y,
            Text = desc,
            TextSize = 12,
            Font = Enum.Font.Gotham,
            TextColor3 = R.Secondary,
            TextWrapped = true,
            LayoutOrder = 2,
        })
    end
    local hold = math.max(1, tonumber(info.Time or time) or 5)
    task.delay(hold, function()
        if card and card.Parent then card:Destroy() end
    end)
end

-- Shared element plumbing ---------------------------------------------------------------------------------------------
local function element(kind, idx, info)
    info = info or {}
    local e = { Type = kind, Idx = idx, Info = info, Changed = nil, Callback = info.Callback }
    function e:OnChanged(fn) e.Changed = fn end
    function e:_fire()
        safe(e.Changed, e.Value)
        safe(e.Callback, e.Value)
    end
    return e
end

-- Key picker chip. Returns the KeyPicker element ---------------------------------------------------------------
local function makeKeyPicker(row, rightOffset, idx, kInfo)
    kInfo = kInfo or {}
    local kp = element("KeyPicker", idx, kInfo)
    kp.Mode = kInfo.Mode or "Toggle"
    kp.Value = keyName(kInfo.Default) or "None"

    local chip = new("TextButton", {
        AutoButtonColor = false,
        Text = "",
        AnchorPoint = Vector2.new(1, 0),
        Position = UDim2.new(1, -(rightOffset or 0), 0, -2),
        Size = UDim2.fromOffset(98, 26),
        BackgroundColor3 = R.Button,
        BorderSizePixel = 0,
        Parent = row,
    }, { corner(7) })
    local cs = stroke(R.Line)
    cs.Parent = chip
    local txt = label({
        Parent = chip,
        Position = UDim2.fromOffset(0, 0),
        Size = UDim2.new(1, 0, 1, 0),
        Text = kp.Value,
        TextSize = 12,
        Font = Enum.Font.GothamBold,
        TextColor3 = R.Secondary,
        TextXAlignment = Enum.TextXAlignment.Center,
        TextTruncate = Enum.TextTruncate.AtEnd,
    })
    local function paint()
        txt.Text = tostring(kp.Value or "None")
        cs.Color = R.Line
    end

    function kp:SetValue(v)
        if type(v) == "table" then
            kp.Mode = v[2] or kp.Mode
            v = v[1]
        end
        kp.Value = keyName(v) or "None"
        paint()
        kp:_fire()
    end
    function kp:OnClick(fn) kp.Clicked = fn end
    function kp:GetState() return kp.Toggled == true end

    chip.MouseEnter:Connect(function() chip.BackgroundColor3 = R.Hover end)
    chip.MouseLeave:Connect(function() chip.BackgroundColor3 = R.Button end)
    chip.MouseButton1Click:Connect(function()
        if capturing or Library.Unloaded then return end
        capturing = kp
        txt.Text = "Press a key."
        cs.Color = R.Accent
        local conn
        local function stop()
            if conn then conn:Disconnect() conn = nil end
            cs.Color = R.Line
            paint()
            task.defer(function() if capturing == kp then capturing = nil end end)
        end
        conn = UIS.InputBegan:Connect(function(input, processed)
            if processed then return end
            local key
            if input.UserInputType == Enum.UserInputType.Keyboard then
                key = input.KeyCode.Name
            elseif input.UserInputType == Enum.UserInputType.MouseButton2 then
                key = "MB2"
            else
                return
            end
            if key == "Escape" then
                if conn then conn:Disconnect() conn = nil end
                stop()
            elseif key == "Backspace" then
                if conn then conn:Disconnect() conn = nil end
                kp:SetValue("None")
                stop()
            else
                if conn then conn:Disconnect() conn = nil end
                kp:SetValue(key)
                stop()
            end
        end)
        task.delay(8, function()
            if capturing == kp then
                if conn then conn:Disconnect() conn = nil end
                stop()
            end
        end)
    end)

    table.insert(keyPickers, kp)
    paint()
    if idx then Library.Options[idx] = kp end
    return kp
end

-- Window --------------------------------------------------------------------------------------------------------------
function Library:CreateWindow(info)
    info = info or {}
    local Window = { Tabs = {}, Visible = info.AutoShow ~= false }
    table.insert(Library.Windows, Window)

    local view = (workspace.CurrentCamera and workspace.CurrentCamera.ViewportSize) or Vector2.new(1280, 720)
    local frame = new("Frame", {
        Name = "RivalsAI_Window",
        AnchorPoint = Vector2.new(0.5, 0.5),
        Position = UDim2.fromScale(0.5, 0.5),
        Size = info.Size or UDim2.fromOffset(780, 540),
        BackgroundColor3 = R.Canvas,
        BorderSizePixel = 0,
        Visible = Window.Visible,
        Parent = gui,
        ClipsDescendants = true,
    }, { corner(14), stroke(R.Line) })
    Window.MainFrame = frame

    -- Header, drag handle
    local header = new("TextButton", {
        AutoButtonColor = false,
        Text = "",
        Size = UDim2.new(1, 0, 0, 44),
        BackgroundColor3 = R.Canvas,
        BackgroundTransparency = 1,
        BorderSizePixel = 0,
        ZIndex = 2,
        Parent = frame,
    })
    label({
        Parent = header,
        Position = UDim2.fromOffset(16, 0),
        Size = UDim2.new(1, -32, 1, 0),
        Text = tostring(info.Title or "RIVALS AI"),
        TextSize = 15,
        Font = Enum.Font.GothamBold,
        TextColor3 = R.Ink,
        TextTruncate = Enum.TextTruncate.AtEnd,
        ZIndex = 2,
    })

    local dragging, dragStart, dragPos = false, nil, nil
    local resizing, resizeStart, resizePos = false, nil, nil
    header.InputBegan:Connect(function(input)
        if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
            dragging = true
            dragStart = input.Position
            dragPos = frame.Position
        end
    end)
    track(UIS.InputChanged:Connect(function(input)
        if dragging and (input.UserInputType == Enum.UserInputType.MouseMovement or input.UserInputType == Enum.UserInputType.Touch) then
            local d = input.Position - dragStart
            frame.Position = UDim2.new(dragPos.X.Scale, dragPos.X.Offset + d.X, dragPos.Y.Scale, dragPos.Y.Offset + d.Y)
        elseif resizing and (input.UserInputType == Enum.UserInputType.MouseMovement or input.UserInputType == Enum.UserInputType.Touch) then
            local d = input.Position - resizeStart
            local v = (workspace.CurrentCamera and workspace.CurrentCamera.ViewportSize) or view
            frame.Size = UDim2.fromOffset(
                math.clamp(resizePos.X + d.X, 520, math.max(520, v.X - 20)),
                math.clamp(resizePos.Y + d.Y, 340, math.max(340, v.Y - 20))
            )
        end
    end))
    track(UIS.InputEnded:Connect(function(input)
        if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
            dragging, resizing = false, false
        end
    end))

    if info.Resizable ~= false then
        local grip = new("TextButton", {
            AutoButtonColor = false,
            Text = "",
            AnchorPoint = Vector2.new(1, 1),
            Position = UDim2.new(1, 0, 1, 0),
            Size = UDim2.fromOffset(20, 20),
            BackgroundTransparency = 1,
            ZIndex = 4,
            Parent = frame,
        })
        local mark = new("Frame", {
            AnchorPoint = Vector2.new(1, 1),
            Position = UDim2.new(1, -5, 1, -5),
            Size = UDim2.fromOffset(8, 8),
            BackgroundColor3 = R.Line,
            BorderSizePixel = 0,
            ZIndex = 4,
            Parent = grip,
        }, { corner(2) })
        mark.Rotation = 0
        grip.InputBegan:Connect(function(input)
            if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
                resizing = true
                resizeStart = input.Position
                resizePos = frame.AbsoluteSize
            end
        end)
    end

    -- Sidebar
    local sidebar = new("Frame", {
        Position = UDim2.fromOffset(10, 50),
        Size = UDim2.new(0, 160, 1, -60),
        BackgroundColor3 = R.Panel,
        BorderSizePixel = 0,
        Parent = frame,
    }, { corner(12), stroke(R.Line) })
    local tabList = new("ScrollingFrame", {
        Position = UDim2.fromOffset(6, 6),
        Size = UDim2.new(1, -12, 1, -52),
        BackgroundTransparency = 1,
        BorderSizePixel = 0,
        ScrollBarThickness = 2,
        ScrollBarImageColor3 = R.Line,
        CanvasSize = UDim2.new(),
        AutomaticCanvasSize = Enum.AutomaticSize.Y,
        ScrollingDirection = Enum.ScrollingDirection.Y,
        Parent = sidebar,
    }, { list(4) })
    local footer = label({
        Parent = sidebar,
        AnchorPoint = Vector2.new(0, 1),
        Position = UDim2.new(0, 10, 1, -8),
        Size = UDim2.new(1, -20, 0, 38),
        Text = tostring(info.Footer or ""),
        TextSize = 11,
        Font = Enum.Font.Gotham,
        TextColor3 = R.Muted,
        TextWrapped = true,
        TextXAlignment = Enum.TextXAlignment.Left,
        TextYAlignment = Enum.TextYAlignment.Bottom,
    })

    -- Pages
    local pages = new("Frame", {
        Position = UDim2.new(0, 178, 0, 50),
        Size = UDim2.new(1, -188, 1, -60),
        BackgroundTransparency = 1,
        ClipsDescendants = true,
        Parent = frame,
    })

    local activeTab = nil
    local function paintTab(tab)
        local on = tab == activeTab
        tab.Btn.BackgroundTransparency = on and 0 or 1
        tab.Bar.Visible = on
        tab.Lbl.TextColor3 = on and R.Ink or R.Secondary
    end
    local function selectTab(tab)
        if activeTab == tab then return end
        local prev = activeTab
        activeTab = tab
        if prev then
            prev.Page.Visible = false
            paintTab(prev)
        end
        tab.Page.Visible = true
        paintTab(tab)
    end

    local sideOrder = 0
    function Window:AddTab(name, iconName)
        sideOrder += 1
        local Tab = { Name = name, Groupboxes = {} }
        local btn = new("TextButton", {
            AutoButtonColor = false,
            Text = "",
            Size = UDim2.new(1, 0, 0, 34),
            BackgroundColor3 = R.Button,
            BackgroundTransparency = 1,
            BorderSizePixel = 0,
            LayoutOrder = sideOrder,
            Parent = tabList,
        }, { corner(8) })
        local bar = new("Frame", {
            AnchorPoint = Vector2.new(0, 0.5),
            Position = UDim2.new(0, 4, 0.5, 0),
            Size = UDim2.fromOffset(3, 16),
            BackgroundColor3 = R.Accent,
            BorderSizePixel = 0,
            Visible = false,
            Parent = btn,
        }, { corner(2) })
        local lbl = label({
            Parent = btn,
            Position = UDim2.fromOffset(14, 0),
            Size = UDim2.new(1, -20, 1, 0),
            Text = tostring(name),
            TextSize = 13,
            Font = Enum.Font.GothamBold,
            TextColor3 = R.Secondary,
            TextTruncate = Enum.TextTruncate.AtEnd,
        })
        btn.MouseEnter:Connect(function()
            if activeTab ~= Tab then btn.BackgroundTransparency = 0.6 end
        end)
        btn.MouseLeave:Connect(function()
            if activeTab ~= Tab then btn.BackgroundTransparency = 1 end
        end)
        btn.MouseButton1Click:Connect(function() selectTab(Tab) end)

        local page = new("ScrollingFrame", {
            Size = UDim2.fromScale(1, 1),
            BackgroundTransparency = 1,
            BorderSizePixel = 0,
            ScrollBarThickness = 3,
            ScrollBarImageColor3 = R.Line,
            CanvasSize = UDim2.new(),
            AutomaticCanvasSize = Enum.AutomaticSize.Y,
            ScrollingDirection = Enum.ScrollingDirection.Y,
            Visible = false,
            Parent = pages,
        }, { pad(2, 8, 10, 2) })
        local cols = {
            Left = new("Frame", {
                Position = UDim2.new(0, 0, 0, 0),
                Size = UDim2.new(0.5, -6, 0, 0),
                AutomaticSize = Enum.AutomaticSize.Y,
                BackgroundTransparency = 1,
                Parent = page,
            }, { list(10) }),
            Right = new("Frame", {
                Position = UDim2.new(0.5, 6, 0, 0),
                Size = UDim2.new(0.5, -6, 0, 0),
                AutomaticSize = Enum.AutomaticSize.Y,
                BackgroundTransparency = 1,
                Parent = page,
            }, { list(10) }),
        }
        local colOrder = { Left = 0, Right = 0 }

        Tab.Page, Tab.Btn, Tab.Bar, Tab.Lbl = page, btn, bar, lbl
        table.insert(Window.Tabs, Tab)
        if not activeTab then selectTab(Tab) end

        function Tab:AddGroupbox(gInfo)
            if type(gInfo) ~= "table" then gInfo = { Name = gInfo } end
            local side = gInfo.Side == "Right" and "Right" or "Left"
            colOrder[side] += 1
            local card = new("Frame", {
                Size = UDim2.new(1, 0, 0, 0),
                AutomaticSize = Enum.AutomaticSize.Y,
                BackgroundColor3 = R.Panel,
                BorderSizePixel = 0,
                LayoutOrder = colOrder[side],
                Parent = cols[side],
            }, { corner(12), stroke(R.Line), pad(14, 14, 14, 14), list(8) })
            label({
                Parent = card,
                Size = UDim2.new(1, 0, 0, 0),
                AutomaticSize = Enum.AutomaticSize.Y,
                Text = tostring(gInfo.Name or ""),
                TextSize = 15,
                Font = Enum.Font.GothamBold,
                TextColor3 = R.Ink,
                TextWrapped = true,
                LayoutOrder = 0,
            })

            local order = 0
            local function newRow()
                order += 1
                return new("Frame", {
                    Size = UDim2.new(1, 0, 0, 0),
                    AutomaticSize = Enum.AutomaticSize.Y,
                    BackgroundTransparency = 1,
                    BorderSizePixel = 0,
                    LayoutOrder = order,
                    Parent = card,
                })
            end

            local function textColumn(row, title, sub, rightWidth)
                local col = new("Frame", {
                    Size = UDim2.new(1, -(rightWidth or 0), 0, 0),
                    AutomaticSize = Enum.AutomaticSize.Y,
                    BackgroundTransparency = 1,
                    Parent = row,
                }, { list(2) })
                local t = label({
                    Parent = col,
                    Size = UDim2.new(1, 0, 0, 0),
                    AutomaticSize = Enum.AutomaticSize.Y,
                    Text = tostring(title or ""),
                    TextSize = 13,
                    Font = Enum.Font.GothamBold,
                    TextColor3 = R.Ink,
                    TextWrapped = true,
                    LayoutOrder = 1,
                })
                local s
                if sub and sub ~= "" then
                    s = label({
                        Parent = col,
                        Size = UDim2.new(1, 0, 0, 0),
                        AutomaticSize = Enum.AutomaticSize.Y,
                        Text = tostring(sub),
                        TextSize = 12,
                        Font = Enum.Font.Gotham,
                        TextColor3 = R.Muted,
                        TextWrapped = true,
                        LayoutOrder = 2,
                    })
                end
                return col, t, s
            end

            local G = {}

            -- Toggle ---------------------------------------------------------------------------------------------
            function G:AddToggle(idx, wInfo)
                wInfo = wInfo or {}
                local row = newRow()
                local ctrlW = 40
                local col, title = textColumn(row, wInfo.Text or tostring(idx), wInfo.Tooltip, ctrlW + 10)
                local t = element("Toggle", idx, wInfo)
                t.Value = wInfo.Default == true

                local ctrl = new("Frame", {
                    AnchorPoint = Vector2.new(1, 0),
                    Position = UDim2.new(1, 0, 0, -1),
                    Size = UDim2.fromOffset(40, 22),
                    BackgroundColor3 = R.Track,
                    BorderSizePixel = 0,
                    Parent = row,
                }, { corner(11) })
                local knob = new("Frame", {
                    AnchorPoint = Vector2.new(0, 0.5),
                    Position = UDim2.new(0, 3, 0.5, 0),
                    Size = UDim2.fromOffset(16, 16),
                    BackgroundColor3 = R.Muted,
                    BorderSizePixel = 0,
                    Parent = ctrl,
                }, { corner(8) })
                local hit = new("TextButton", {
                    Size = UDim2.fromScale(1, 1),
                    BackgroundTransparency = 1,
                    Text = "",
                    AutoButtonColor = false,
                    ZIndex = 2,
                    Parent = row,
                })
                local function paint(animate)
                    local on = t.Value == true
                    local bg = on and R.Accent or R.Track
                    local pos = on and UDim2.new(0, 21, 0.5, 0) or UDim2.new(0, 3, 0.5, 0)
                    local kc = on and R.AccentInk or R.Muted
                    if animate then
                        TweenService:Create(ctrl, TweenInfo.new(0.12), { BackgroundColor3 = bg }):Play()
                        TweenService:Create(knob, TweenInfo.new(0.12), { Position = pos, BackgroundColor3 = kc }):Play()
                    else
                        ctrl.BackgroundColor3 = bg
                        knob.Position = pos
                        knob.BackgroundColor3 = kc
                    end
                end
                function t:SetValue(v)
                    v = v == true
                    if t.Value == v then paint(false) return end
                    t.Value = v
                    paint(true)
                    t:_fire()
                end
                function t:SetText(s) title.Text = tostring(s) end
                function t:AddKeyPicker(kidx, kInfo)
                    col.Size = UDim2.new(1, -(ctrlW + 14 + 104), 0, 0)
                    return makeKeyPicker(row, ctrlW + 10, kidx, kInfo)
                end
                hit.MouseButton1Click:Connect(function() t:SetValue(not t.Value) end)
                paint(false)
                if idx then Library.Toggles[idx] = t end
                return t
            end

            function G:AddCheckbox(idx, wInfo) return G:AddToggle(idx, wInfo) end
            function G:AddSwitch(idx, wInfo) return G:AddToggle(idx, wInfo) end

            -- Slider ---------------------------------------------------------------------------------------------
            function G:AddSlider(idx, wInfo)
                wInfo = wInfo or {}
                local row = newRow()
                new("UIListLayout", {
                    SortOrder = Enum.SortOrder.LayoutOrder,
                    Padding = UDim.new(0, 5),
                    FillDirection = Enum.FillDirection.Vertical,
                    Parent = row,
                })
                local s = element("Slider", idx, wInfo)
                local min, max, rounding = tonumber(wInfo.Min) or 0, tonumber(wInfo.Max) or 100, tonumber(wInfo.Rounding) or 0
                local head = new("Frame", {
                    Size = UDim2.new(1, 0, 0, 16),
                    BackgroundTransparency = 1,
                    LayoutOrder = 1,
                    Parent = row,
                })
                local title = label({
                    Parent = head,
                    Size = UDim2.new(1, -72, 1, 0),
                    Text = tostring(wInfo.Text or idx),
                    TextSize = 13,
                    Font = Enum.Font.GothamBold,
                    TextColor3 = R.Ink,
                    TextTruncate = Enum.TextTruncate.AtEnd,
                })
                local valueLbl = label({
                    Parent = head,
                    AnchorPoint = Vector2.new(1, 0),
                    Position = UDim2.new(1, 0, 0, 0),
                    Size = UDim2.new(0, 72, 1, 0),
                    Text = "",
                    TextSize = 13,
                    Font = Enum.Font.GothamBold,
                    TextColor3 = R.Secondary,
                    TextXAlignment = Enum.TextXAlignment.Right,
                })
                local area = new("TextButton", {
                    AutoButtonColor = false,
                    Text = "",
                    Size = UDim2.new(1, 0, 0, 18),
                    BackgroundTransparency = 1,
                    LayoutOrder = 2,
                    Parent = row,
                })
                local rail = new("Frame", {
                    AnchorPoint = Vector2.new(0, 0.5),
                    Position = UDim2.new(0, 7, 0.5, 0),
                    Size = UDim2.new(1, -14, 0, 4),
                    BackgroundColor3 = R.Track,
                    BorderSizePixel = 0,
                    Parent = area,
                }, { corner(2) })
                local fill = new("Frame", {
                    Size = UDim2.fromScale(0, 1),
                    BackgroundColor3 = R.Accent,
                    BorderSizePixel = 0,
                    Parent = rail,
                }, { corner(2) })
                local knob = new("Frame", {
                    AnchorPoint = Vector2.new(0.5, 0.5),
                    Position = UDim2.new(0, 0, 0.5, 0),
                    Size = UDim2.fromOffset(14, 14),
                    BackgroundColor3 = R.Ink,
                    BorderSizePixel = 0,
                    Parent = rail,
                }, { corner(7), stroke(R.Canvas) })

                local function fmt(v)
                    local str
                    if rounding > 0 then
                        str = string.format("%." .. tostring(math.floor(rounding)) .. "f", v)
                    else
                        str = tostring(math.floor(v + 0.5))
                    end
                    return str .. tostring(wInfo.Suffix or "")
                end
                local function round(v)
                    local m = 10 ^ rounding
                    return math.clamp(math.floor(v * m + 0.5) / m, min, max)
                end
                local function paint()
                    local a = max > min and (s.Value - min) / (max - min) or 0
                    fill.Size = UDim2.fromScale(a, 1)
                    knob.Position = UDim2.new(a, 0, 0.5, 0)
                    valueLbl.Text = fmt(s.Value)
                end
                s.Value = round(tonumber(wInfo.Default) or min)
                s.Min, s.Max = min, max
                function s:SetValue(v)
                    v = round(tonumber(v) or min)
                    if v == s.Value then paint() return end
                    s.Value = v
                    paint()
                    s:_fire()
                end
                function s:SetMin(v) min = tonumber(v) or min s.Min = min s:SetValue(s.Value) end
                function s:SetMax(v) max = tonumber(v) or max s.Max = max s:SetValue(s.Value) end
                function s:SetText(t) title.Text = tostring(t) end

                local dragBar = false
                local function setFrom(x)
                    local a = math.clamp((x - rail.AbsolutePosition.X) / math.max(1, rail.AbsoluteSize.X), 0, 1)
                    s:SetValue(min + (max - min) * a)
                end
                area.InputBegan:Connect(function(input)
                    if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
                        dragBar = true
                        setFrom(input.Position.X)
                    end
                end)
                track(UIS.InputChanged:Connect(function(input)
                    if dragBar and (input.UserInputType == Enum.UserInputType.MouseMovement or input.UserInputType == Enum.UserInputType.Touch) then
                        setFrom(input.Position.X)
                    end
                end))
                track(UIS.InputEnded:Connect(function(input)
                    if dragBar and (input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch) then
                        dragBar = false
                    end
                end))
                paint()
                if idx then Library.Options[idx] = s end
                return s
            end

            -- Dropdown (click to step through Values; use :SetValue to set one) --------------------------------
            function G:AddDropdown(idx, wInfo)
                wInfo = wInfo or {}
                local row = newRow()
                local d = element("Dropdown", idx, wInfo)
                d.Multi = wInfo.Multi == true
                d.Values = table.clone(wInfo.Values or {})
                local col, title = textColumn(row, wInfo.Text or tostring(idx), wInfo.Tooltip, 118)
                local btn = new("TextButton", {
                    AutoButtonColor = false,
                    Text = "",
                    AnchorPoint = Vector2.new(1, 0),
                    Position = UDim2.new(1, 0, 0, -2),
                    Size = UDim2.fromOffset(112, 26),
                    BackgroundColor3 = R.Button,
                    BorderSizePixel = 0,
                    Parent = row,
                }, { corner(7) })
                local bs = stroke(R.Line)
                bs.Parent = btn
                local txt = label({
                    Parent = btn,
                    Position = UDim2.fromOffset(8, 0),
                    Size = UDim2.new(1, -16, 1, 0),
                    Text = "",
                    TextSize = 12,
                    Font = Enum.Font.GothamBold,
                    TextColor3 = R.Secondary,
                    TextXAlignment = Enum.TextXAlignment.Left,
                    TextTruncate = Enum.TextTruncate.AtEnd,
                })
                local hit = new("TextButton", {
                    Size = UDim2.new(1, -114, 1, 0),
                    BackgroundTransparency = 1,
                    Text = "",
                    AutoButtonColor = false,
                    ZIndex = 2,
                    Parent = row,
                })
                local function exists(v)
                    for _, x in ipairs(d.Values) do if x == v then return true end end
                    return false
                end
                local function paint()
                    if d.Value ~= nil and exists(d.Value) then
                        txt.Text = tostring(d.Value)
                        txt.TextColor3 = R.Ink
                    else
                        txt.Text = tostring(wInfo.NullText or "None")
                        txt.TextColor3 = R.Muted
                    end
                end
                function d:SetValue(v)
                    if not exists(v) then return end
                    if d.Value == v then paint() return end
                    d.Value = v
                    paint()
                    d:_fire()
                end
                function d:SetValues(values)
                    d.Values = table.clone(values or {})
                    paint()
                end
                function d:AddValues(values)
                    for _, v in ipairs(values or {}) do table.insert(d.Values, v) end
                    paint()
                end
                function d:GetActiveValues() return d.Value end
                function d:SetText(t) title.Text = tostring(t) end
                local function step()
                    if #d.Values == 0 or Library.Unloaded then return end
                    local at = 1
                    for k, v in ipairs(d.Values) do
                        if v == d.Value then at = k + 1 break end
                    end
                    if at > #d.Values then at = 1 end
                    d:SetValue(d.Values[at])
                end
                btn.MouseEnter:Connect(function() btn.BackgroundColor3 = R.Hover end)
                btn.MouseLeave:Connect(function() btn.BackgroundColor3 = R.Button end)
                btn.MouseButton1Click:Connect(step)
                hit.MouseButton1Click:Connect(step)
                if wInfo.Default ~= nil and exists(wInfo.Default) then d.Value = wInfo.Default end
                paint()
                if idx then Library.Options[idx] = d end
                return d
            end

            -- Info card ---------------------------------------------------------------------------------------------
            function G:AddInfo(wInfo)
                wInfo = wInfo or {}
                local row = newRow()
                local dot = new("Frame", {
                    Position = UDim2.fromOffset(1, 5),
                    Size = UDim2.fromOffset(6, 6),
                    BackgroundColor3 = R.Accent,
                    BorderSizePixel = 0,
                    Parent = row,
                }, { corner(3) })
                local col = new("Frame", {
                    Position = UDim2.fromOffset(16, 0),
                    Size = UDim2.new(1, -16, 0, 0),
                    AutomaticSize = Enum.AutomaticSize.Y,
                    BackgroundTransparency = 1,
                    Parent = row,
                }, { list(2) })
                local t = label({
                    Parent = col,
                    Size = UDim2.new(1, 0, 0, 0),
                    AutomaticSize = Enum.AutomaticSize.Y,
                    Text = tostring(wInfo.Title or ""),
                    TextSize = 11,
                    Font = Enum.Font.GothamBold,
                    TextColor3 = R.Muted,
                    TextWrapped = true,
                    LayoutOrder = 1,
                })
                local d = label({
                    Parent = col,
                    Size = UDim2.new(1, 0, 0, 0),
                    AutomaticSize = Enum.AutomaticSize.Y,
                    Text = tostring(wInfo.Text or ""),
                    TextSize = 13,
                    Font = Enum.Font.Gotham,
                    TextColor3 = R.Secondary,
                    TextWrapped = true,
                    LayoutOrder = 2,
                })
                local e = element("Info", nil, wInfo)
                function e:SetText(x) d.Text = tostring(x) end
                function e:SetTitle(x) t.Text = tostring(x) end
                return e
            end

            -- Button ---------------------------------------------------------------------------------------------
            function G:AddButton(wInfo, func)
                if type(wInfo) ~= "table" then wInfo = { Text = wInfo, Func = func } end
                order += 1
                local b = new("TextButton", {
                    AutoButtonColor = false,
                    Text = tostring(wInfo.Text or "Button"),
                    TextSize = 13,
                    Font = Enum.Font.GothamBold,
                    TextColor3 = R.Ink,
                    Size = UDim2.new(1, 0, 0, 32),
                    BackgroundColor3 = R.Button,
                    BorderSizePixel = 0,
                    LayoutOrder = order,
                    Parent = card,
                }, { corner(8), stroke(R.Line) })
                local e = element("Button", nil, wInfo)
                function e:SetText(t) b.Text = tostring(t) end
                b.MouseEnter:Connect(function() b.BackgroundColor3 = R.Hover end)
                b.MouseLeave:Connect(function() b.BackgroundColor3 = R.Button end)
                b.MouseButton1Click:Connect(function()
                    if wInfo.DoubleClick then
                        if e.Armed and os.clock() - e.Armed < 1.5 then
                            e.Armed = nil
                            b.Text = tostring(wInfo.Text or "Button")
                            safe(wInfo.Func)
                            return
                        end
                        e.Armed = os.clock()
                        b.Text = "Click again to confirm"
                        task.delay(1.5, function()
                            if e.Armed then
                                e.Armed = nil
                                b.Text = tostring(wInfo.Text or "Button")
                            end
                        end)
                        return
                    end
                    safe(wInfo.Func)
                end)
                return e
            end

            -- Label (+ key picker) ---------------------------------------------------------------------------------
            function G:AddLabel(wInfo, wrap)
                if type(wInfo) ~= "table" then wInfo = { Text = wInfo, DoesWrap = wrap } end
                local wraps = wInfo.DoesWrap == true or wrap == true
                local row = newRow()
                local lbl = label({
                    Parent = row,
                    Size = UDim2.new(1, 0, 0, 0),
                    AutomaticSize = Enum.AutomaticSize.Y,
                    Text = tostring(wInfo.Text or ""),
                    TextSize = 13,
                    Font = wraps and Enum.Font.Gotham or Enum.Font.GothamBold,
                    TextColor3 = wraps and R.Muted or R.Ink,
                    TextWrapped = true,
                    LayoutOrder = 1,
                })
                local e = element("Label", nil, wInfo)
                e.Text = lbl.Text
                function e:SetText(t)
                    e.Text = tostring(t)
                    lbl.Text = e.Text
                end
                function e:AddKeyPicker(kidx, kInfo)
                    lbl.Size = UDim2.new(1, -104, 0, 0)
                    return makeKeyPicker(row, 0, kidx, kInfo)
                end
                return e
            end

            table.insert(Tab.Groupboxes, G)
            return G
        end

        return Tab
    end

    function Window:SetVisible(on)
        on = on == true
        Window.Visible = on
        frame.Visible = on
        if not on then dragging, resizing = false, false end
    end
    function Window:Center()
        frame.Position = UDim2.fromScale(0.5, 0.5)
    end
    function Window:SetFooter(t) footer.Text = tostring(t or "") end

    return Window
end

-- Global keys: menu toggle + key pickers --------------------------------------------------------------------------------
track(UIS.InputBegan:Connect(function(input, processed)
    if Library.Unloaded or capturing or processed or UIS:GetFocusedTextBox() then return end
    local code = input.KeyCode and input.KeyCode.Name
    if not code or code == "Unknown" then return end
    local toggle = keyName(Library.ToggleKeybind)
    if toggle and code == toggle then Library:Toggle() end
    for _, kp in ipairs(keyPickers) do
        if kp.Value == code and not kp.Disabled then
            kp.Toggled = not kp.Toggled
            safe(kp.Clicked, kp.Toggled)
        end
    end
end))

-- Library control -------------------------------------------------------------------------------------------------------
function Library:Toggle(show)
    for _, w in ipairs(Library.Windows) do
        if show == nil then
            w:SetVisible(not w.Visible)
        else
            w:SetVisible(show == true)
        end
    end
end

function Library:OnUnload(fn)
    table.insert(Library.UnloadCallbacks, fn)
end

function Library:Unload()
    if Library.Unloaded then return end
    Library.Unloaded = true
    capturing = nil
    for _, fn in ipairs(Library.UnloadCallbacks) do safe(fn) end
    for _, conn in ipairs(Library.Connections) do pcall(function() conn:Disconnect() end) end
    table.clear(Library.Connections)
    if gui then pcall(function() gui:Destroy() end) end
end

-- Compatibility no-ops for the old UI library's optional hooks ---------------------------------------------------------
function Library:SetTheme() end
function Library:SetLights() end
function Library:SetWatermark() end
function Library:UpdateColorsUsingRegistry() end

return Library
]==]
local net = fetch("brain.bin")
if not (code and brain and menu and gui and net) then tell("Could not download everything. Check your internet and run it again.") return end
local ready = {["Nightline/rivals_brain.lua"] = brain, ["Nightline/rivals_menu.lua"] = menu, ["Nightline/rivals_gui.lua"] = gui, [AI .. "brain.bin"] = net}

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