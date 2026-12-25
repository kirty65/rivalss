-- The trained network and its inputs, ported 1:1 from rivals_sim.py / rivals_train.py. Pure maths, no game access.
local HS = game:GetService("HttpService")
local B = {}
local sin, cos, atan2, abs, min, max, sqrt, log, pi = math.sin, math.cos, math.atan2, math.abs, math.min, math.max, math.sqrt, math.log, math.pi
local function clamp(x, a, b) return x < a and a or x > b and b or x end
local function wrap(a) return (a + pi) % (2 * pi) - pi end
local function head(s) local n = string.unpack("<I4", s) return HS:JSONDecode(s:sub(5, 4 + n)), 4 + n end
function B.load(raw)
    local info, at = head(raw)
    local buf, L = buffer.fromstring(raw), {}
    for i, sh in info.shapes do
        local W = table.create(sh[1])
        for r = 1, sh[1] do
            local row = table.create(sh[2])
            for c = 1, sh[2] do row[c] = buffer.readf32(buf, at) at += 4 end
            W[r] = row
        end
        local b = table.create(sh[2])
        for c = 1, sh[2] do b[c] = buffer.readf32(buf, at) at += 4 end
        L[i] = {W, b, sh[2]}
    end
    B.info, B.L = info, L
    return info
end
local function lin(l, x, relu)
    local W, o, n = l[1], table.clone(l[2]), l[3]
    for i, v in x do
        if v ~= 0 then local r = W[i] for j = 1, n do o[j] += v * r[j] end end
    end
    if relu then for j = 1, n do if o[j] < 0 then o[j] = 0 end end end
    return o
end
function B.forward(me, en)
    local L = B.L
    local a = lin(L[1], me, true)
    local q, X, w, any = lin(L[4], a), {}, {}, false
    local e = L[3][3]
    for k = 1, #en do
        if en[k][1] > 0 then
            any = true
            local x = lin(L[3], lin(L[2], en[k], true), true)
            local d = 0
            for j = 1, e do d += x[j] * q[j] end
            X[#X + 1], w[#w + 1] = x, d / sqrt(e)
        end
    end
    local n = #a
    for j = 1, 2 * e do a[n + j] = 0 end
    if any then
        local top, sum = max(unpack(w)), 0
        for k = 1, #w do w[k] = math.exp(w[k] - top) sum += w[k] end
        for k, x in X do local p = w[k] / sum for j = 1, e do local v = x[j] a[n + j] += v * p if v > a[n + e + j] then a[n + e + j] = v end end end
    end
    return lin(L[7], lin(L[6], lin(L[5], a, true), true))
end
-- heat 1 = plays exactly like in training, lower = less random
function B.pick(out, heat)
    local A, at = {}, 0
    for i, k in B.info.keys do
        local best, bi = -math.huge, 1
        for j = 1, B.info.sizes[i] do
            local v = out[at + j] / heat - log(-log(clamp(math.random(), 1e-9, 1 - 1e-9)))
            if v > best then best, bi = v, j end
        end
        A[k] = bi - 1
        at += B.info.sizes[i]
    end
    return A
end
-- map ------------------------------------------------------------------------------------------------------------------
function B.map(raw)
    local h, at = head(raw)
    local b, n = buffer.fromstring(raw), h.nn
    local M = {h = h, n = n, b = b, p = at, x = at + n * 12, d = at + n * 12 + n * n * 2}
    M.l = M.d + n * n * 2
    return M
end
local function npos(M, i) local o = M.p + i * 12 return Vector3.new(buffer.readf32(M.b, o), buffer.readf32(M.b, o + 4), buffer.readf32(M.b, o + 8)) end
local function node(M, p)
    local d, x, y, z = M.h.dim, math.floor(p.X), math.floor(p.Y + .3), math.floor(p.Z)
    if x < 0 or y < 0 or z < 0 or x >= d[1] or y >= d[2] or z >= d[3] then return -1 end
    return buffer.readi16(M.b, M.l + ((x * d[2] + y) * d[3] + z) * 2)
end
local function nxt(M, a, t) return buffer.readi16(M.b, M.x + (a * M.n + t) * 2) end
local function dist(M, a, t) return buffer.readu16(M.b, M.d + (a * M.n + t) * 2) / 50 end
B.node, B.npos, B.nxt = node, npos, nxt
-- voxel probes: negative cell values are solid; top(M, x, z) is the highest solid layer in that column
local function solid(M, x, y, z)
    local d = M.h.dim
    if x < 0 or y < 0 or z < 0 or x >= d[1] or y >= d[2] or z >= d[3] then return false end
    return buffer.readi16(M.b, M.l + ((x * d[2] + y) * d[3] + z) * 2) < 0
end
local function top(M, x, z)
    local d, c = M.h.dim, M.col
    if not c then c = {} M.col = c end
    local k = x * d[3] + z
    local t = c[k]
    if t == nil then
        t = -1
        if x >= 0 and z >= 0 and x < d[1] and z < d[3] then
            for y = d[2] - 1, 0, -1 do if solid(M, x, y, z) then t = y break end end
        end
        c[k] = t
    end
    return t
end
local function head(M, x, t, z, h)
    for i = 1, h do if solid(M, x, t + i, z) then return false end end
    return true
end
local function open(M, x, y, z)
    -- body clearance: five cells free from feet layer up, floor within two layers below
    for i = 0, 4 do if solid(M, x, y + i, z) then return false end end
    return solid(M, x, y - 1, z) or solid(M, x, y - 2, z) or solid(M, x, y - 3, z)
end
B.solid, B.top = solid, top
-- nearest map-checked ledge a hidden runner can climb onto: rise 1.6..maxRise, flat headroomed top, open approach
function B.climb(M, pos, yaw, maxRise)
    local cx, fy, cz = math.floor(pos.X), math.floor(pos.Y), math.floor(pos.Z)
    maxRise = maxRise or 5.9
    local steps = {{1, 0}, {-1, 0}, {0, 1}, {0, -1}}
    local best, bx, bz, by, brise, bd
    for ox = -4, 4 do
        for oz = -4, 4 do
            if ox ~= 0 or oz ~= 0 then
                local dd = sqrt(ox * ox + oz * oz)
                if dd <= 4.4 then
                    local x, z = cx + ox, cz + oz
                    local t = top(M, x, z)
                    local rise = t + 1 - pos.Y
                    if t >= 0 and rise >= 1.6 and rise <= maxRise and head(M, x, t, z, 5) then
                        local flat = 0
                        for _, e in ipairs(steps) do
                            if top(M, x + e[1], z + e[2]) == t and head(M, x + e[1], t, z + e[2], 5) then flat += 1 end
                        end
                        if flat >= 1 then
                            local approach = false
                            for _, e in ipairs(steps) do
                                local nx, nz = x + e[1], z + e[2]
                                local px, pz = nx + 0.5 - pos.X, nz + 0.5 - pos.Z
                                local nd = sqrt(px * px + pz * pz)
                                if nd < dd - 0.01 and open(M, nx, fy, nz) then
                                    local ok = true
                                    if nd > 0.05 then
                                        local step = 0.75 / nd
                                        for s = step, 1, step do
                                            if not open(M, math.floor(pos.X + px * s), fy, math.floor(pos.Z + pz * s)) then ok = false break end
                                        end
                                    end
                                    if ok then approach = true break end
                                end
                            end
                            if approach then
                                local off = abs(wrap(atan2(x + 0.5 - pos.X, z + 0.5 - pos.Z) - (yaw or 0)))
                                if off <= 1.9 then
                                    local score = dd + off * 1.6 - rise * 0.08
                                    if not best or score < best then
                                        best, bx, bz, by, brise, bd = score, x, z, t + 1, rise, dd
                                    end
                                end
                            end
                        end
                    end
                end
            end
        end
    end
    if not best then return nil end
    return {x = bx + 0.5, y = by, z = bz + 0.5, rise = brise, dist = bd}
end
-- trap pairs store nxt[a][b]=a with dist 999: b cannot be reached from a through the stored policy
local function lost(M, a, b) return a ~= b and (nxt(M, a, b) == a or dist(M, a, b) >= 900) end
-- closest node to b that a can actually reach; nil when a is cut off from every other node
local function detour(M, a, b)
    local tp, best, bn = npos(M, b), math.huge, nil
    for k = 0, M.n - 1 do
        if k ~= a and nxt(M, a, k) ~= a and dist(M, a, k) < 900 then
            local d = (npos(M, k) - tp).Magnitude
            if d < best then best, bn = d, k end
        end
    end
    return bn
end
local function target(me, foes)
    local best, tg = math.huge, foes[1].kpos
    for _, f in foes do
        local a = (f.alive and 0 or 1e4) + (f.kpos - me.pos).Magnitude * .01
        if a < best then best, tg = a, f.kpos end
    end
    return tg
end
-- adjacent hops from a, cached per map: a first-hop entry pointing at k itself means a-k is an edge
local function neighbors(M, a)
    M.nb = M.nb or {}
    local nb = M.nb[a]
    if nb then return nb end
    nb = {}
    for k = 0, M.n - 1 do
        if k ~= a and nxt(M, a, k) == k and dist(M, a, k) < 900 then nb[#nb + 1] = k end
    end
    M.nb[a] = nb
    return nb
end
-- near-optimal first hops toward b: every neighbor that still reaches b without walking back through a
local function hopPool(M, a, b, d)
    local pool = {}
    local best = math.huge
    for _, k in ipairs(neighbors(M, a)) do
        local c
        if k == b then
            c = dist(M, a, k)
        elseif not lost(M, k, b) and nxt(M, k, b) ~= a then
            c = dist(M, a, k) + dist(M, k, b)
        end
        if c then
            pool[#pool + 1] = {k = k, c = c}
            if c < best then best = c end
        end
    end
    if #pool == 0 then return pool end
    local base = min(d, best)
    local slack = max(2, min(6, base * .10))
    local near = {}
    for _, v in ipairs(pool) do
        if v.c <= base + slack + 1e-6 then near[#near + 1] = v end
    end
    return near
end
-- choose a first hop, holding it briefly so the body does not zig-zag between equal routes every tick
local function firstHop(M, a, b, d)
    local pool = hopPool(M, a, b, d)
    if #pool == 0 then return nxt(M, a, b) end
    local now = os.clock()
    local rt = M.rt
    if rt and rt.a == a and now < rt.till then
        for _, v in ipairs(pool) do
            if v.k == rt.hop then return rt.hop end
        end
    end
    local pick
    if rt and rt.a == a and #pool > 1 then
        local alt = {}
        for _, v in ipairs(pool) do
            if v.k ~= rt.hop then alt[#alt + 1] = v end
        end
        if #alt > 0 then pick = alt[math.floor(math.random() * #alt) + 1] end
    end
    pick = pick or pool[math.floor(math.random() * #pool) + 1] or pool[1]
    M.rt = {a = a, hop = pick.k, till = now + 0.5}
    return pick.k
end
-- where a person would look while nobody is in view: a bit ahead along the way towards the enemy
function B.ahead(M, me, foes)
    local tg = target(me, foes) local a, b = node(M, me.pos), node(M, tg)
    if a < 0 or b < 0 then return tg end
    if lost(M, a, b) then b = detour(M, a, b) or b end
    if lost(M, a, b) or dist(M, a, b) < 24 then return tg end
    a = firstHop(M, a, b, dist(M, a, b))
    for _ = 1, 3 do a = nxt(M, a, b) end
    return npos(M, a)
end
function B.route(M, me, foes)
    local tg = target(me, foes)
    local a, b = node(M, me.pos), node(M, tg)
    if a < 0 or b < 0 then return tg, tg, (tg - me.pos).Magnitude end
    if lost(M, a, b) then b = detour(M, a, b) end
    if not b or lost(M, a, b) then return tg, tg, (tg - me.pos).Magnitude end
    local d = dist(M, a, b)
    local x = firstHop(M, a, b, d)
    local y = nxt(M, x, b)
    return d < 12 and tg or npos(M, y), npos(M, x), min(d, 900)
end
-- inputs ---------------------------------------------------------------------------------------------------------------
local function rot(v, y) local c, k = cos(y), sin(y) return v.X * c - v.Z * k, v.Y, v.X * k + v.Z * c end
local function eye(p) return p.pos + Vector3.new(0, p.low > 0 and 3.5 or 4.5, 0) end
local function flat(v) return sqrt(v.X * v.X + v.Z * v.Z) end
local function n(b) return b and 1 or 0 end
function B.inputs(M, me, foes, mates)
    local g, Y, o = B.info.guns, me.yaw, {}
    local v2, ew = B.info.shapes[1][1] > 114, B.info.shapes[2][1]      -- round 3932 and later also see katanas, their own last move and the camera speed
    local function put(...) for _, v in {...} do o[#o + 1] = v end end
    local q, q1, pd = B.route(M, me, foes)
    local x, y, z = rot(me.vel, Y)
    put(x / 30, y / 30, z / 30, me.pit, me.hp / 150, n(me.gnd), me.slide, me.slcd * 4, me.low, me.ads, clamp(me.cd, 0, 1.5), n(me.rl), clamp(me.rel, 0, 3) / 3, me.eq, me.oob, me.t / 60, me.pdx[1] * 3, me.pdx[2] * 3)
    for i = 0, 2 do put(n(me.slot == i)) end
    for i = 1, 3 do
        local w = g[me.guns[i]]
        if i == 3 and me.nomel then for _ = 1, 12 do put(0) end continue end      -- guns only match, same as in training
        put(w.damage / 50, w.crit / 100, w.cooldown, w.pellets / 10, w.spread / 10, min(w.aim_spread, 2), min(w.drop_start, 200) / 100, w.drop_mult, min(w.mag, 30) / 20, w.speed, clamp(me.ammo[i] / w.mag, 0, 1), n(me.res[i] > 0))
    end
    for _, p in {q, q1} do local a, b, c = rot(p - me.pos, Y) local l = max(sqrt(a * a + b * b + c * c), 2) put(a / l, b / l, c / l) end
    local fa, ma = 0, 0
    for _, f in foes do fa += n(f.alive) end
    for _, f in mates do ma += n(f.alive) end
    put(min(pd / 100, 4), fa / 3, ma / 2)
    for _, v in me.lidar do o[#o + 1] = v end
    if v2 then put(me.df or 0, (me.dfc or 0) / 5, me.mrx or 0, me.mrz or 0, (me.vy or 0) / 7, (me.vp or 0) / 7, n(me.lock), min(me.sn or 1, 1)) end
    local E, my, mn = {}, eye(me), max(node(M, me.pos), 0)
    local function ent(p, foe)
        if not p.alive then return table.create(ew, 0) end
        local P, V = foe and p.kpos or p.pos, foe and p.kvel or p.vel
        local c = P + Vector3.new(0, 3, 0) - my
        local L = max(c.Magnitude, .5)
        local lx, ly, lz = rot(c, Y) local vx, vy, vz = rot(V, Y)
        local ya, pa = atan2(lx, lz), atan2(c.Y, max(flat(c), .3)) - me.pit
        local e = {1, n(not foe or p.vis), 0, n(foe), ya / pi, clamp(ya * 8, -1.5, 1.5), clamp(ya * 40, -1.5, 1.5), pa, clamp(pa * 8, -1.5, 1.5), clamp(pa * 40, -1.5, 1.5), log(L) / 5, 2 / L, lx / 60, ly / 60, lz / 60, vx / 30, vy / 30, vz / 30}
        if foe then
            local to = my - p.pos to /= max(to.Magnitude, 1)
            e[19] = sin(p.yaw) * cos(p.pit) * to.X + sin(p.pit) * to.Y + cos(p.yaw) * cos(p.pit) * to.Z
        else e[19] = p.hp / 150 end
        local w, to = g[p.gun], my - eye(p)
        local ey, ep = wrap(p.yaw - atan2(to.X, to.Z)), p.pit - atan2(to.Y, max(flat(to), .3))
        for _, v in {p.hp / 150, w.damage / 50, w.crit / 100, w.cooldown, w.pellets / 10, min(w.drop_start, 200) / 100, w.melee, n(p.rl), p.eq, p.ads, n(p.slide > 0), n(p.gnd), n(p.loud), sin(p.yaw - Y), cos(p.yaw - Y), clamp(ey * 4, -1.5, 1.5), clamp(ep * 4, -1.5, 1.5), min(dist(M, mn, max(node(M, p.pos), 0)), 400) / 100} do e[#e + 1] = v end
        if v2 then e[#e + 1] = n((p.df or 0) > 0) e[#e + 1] = (p.dfc or 0) / 5 end
        return e
    end
    for i = 1, 3 do E[i] = foes[i] and ent(foes[i], true) or table.create(ew, 0) end
    for i = 1, 2 do E[3 + i] = mates[i] and ent(mates[i], false) or table.create(ew, 0) end
    return o, E
end
return B
