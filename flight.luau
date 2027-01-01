-- Aircraft that fly by their lift, not along a rail: a point held up by its wing. To turn it banks and pulls, as
-- far as its roll rate, its g and its airspeed let it; pulling and climbing cost speed, and its engine gives only so
-- much back. What steers it says which way it would like to accelerate, and the rest follows.
-- (Nothing of the goggles in here but vectors: x east, y north, z up, metres, seconds. test/ flies it by itself.)
local V, dot, cross, size = vector.create, vector.dot, vector.cross, vector.magnitude
local sqrt, exp, cos, sin, atan2, acos, abs = math.sqrt, math.exp, math.cos, math.sin, math.atan2, math.acos, math.abs
local min, max, clamp, pi, rad = math.min, math.max, math.clamp, math.pi, math.rad

local G = 9.80665
local UP, NONE = V(0, 0, 1), V(0, 0, 0)

local Flight = { G = G }

local function unit(a, other)
    local n = size(a)
    return if n > 1e-9 then a / n else (other or UP)
end
Flight.unit = unit

-- An airframe: stall, cruise and top speed level (m/s); g: what it pulls; turn: the g its patterns are laid out for;
-- roll (degrees/s) and lag (s): how fast it rolls, and how soon; thrust against its weight; bank: no farther, degrees.
function Flight.airframe(stall, cruise, top, g, turn, roll, lag, thrust, bank)
    local a = { stall = stall, cruise = cruise, top = top, g = g, turn = turn, roll = roll, lag = lag, thrust = thrust, bank = bank or 180 }
    return Flight.drag(a)
end
-- Its drag: the airframe's by the speed squared (from its top speed), the lift's by the load squared.
function Flight.drag(a)
    a.lift_drag = 0.09 * G * a.stall * a.stall
    a.full = a.thrust * G
    a.air_drag = max(0.0005, (0.55 * a.full - a.lift_drag / (a.top * a.top)) / (a.top * a.top))
    a.tan_bank = if a.bank < 90 then math.tan(rad(a.bank)) else nil
    return a
end

-- A plane: p, v; up: where its lift points, across v; g: its load now; spin: its roll rate; push: its throttle, 0 to 1.
function Flight.plane(p, v)
    local dir = unit(v)
    return { p = p, v = v, up = unit(UP - dir * dot(UP, dir)), g = 1, spin = 0, push = 0.5 }
end
function Flight.copy(a, to)
    to = to or {}
    to.p, to.v, to.up, to.g, to.spin, to.push = a.p, a.v, a.up, a.g, a.spin, a.push
    return to
end

-- want: the acceleration it is steered to, gravity not in it. speed: the airspeed it holds if it can.
function Flight.step(pl, f, want, speed, dt)
    local v, up = pl.v, pl.up
    local sp = max(1, size(v))
    if v.z > 0 then                 -- slow and still climbing: the nose down before it stalls
        local slow = clamp((1.35 * f.stall - sp) / (0.35 * f.stall), 0, 1)
        if slow > 0 then want = want * (1 - slow) + V(0, 0, -0.7 * G * slow) end
    end
    local dir = v / sp
    -- The lift that would do it, across the way it flies. A little of what it has now is mixed in, so that over the
    -- top, with next to none wanted, it does not roll about for nothing.
    local w = want + V(0, 0, G)
    local lift = w - dir * dot(w, dir) + up * (0.12 * G)
    if f.tan_bank then              -- one that stays the right way up: its height first, then what is left for the turn
        local high = unit(UP - dir * dir.z, up)
        local h = max(0.35 * G, dot(lift, high))
        local side = lift - high * dot(lift, high)
        local most, n = h * f.tan_bank, size(side)
        lift = high * h + (if n > most then side * (most / n) else side)
    end
    local need = size(lift)
    local to = if need > 1e-9 then lift / need else up
    local off = atan2(dot(cross(up, to), dir), dot(up, to))          -- still to roll
    local fastest = rad(f.roll) * clamp(sp / f.cruise, 0.5, 1.2)
    local spin = pl.spin
    spin += (clamp(off * 5, -fastest, fastest) - spin) * (1 - exp(-dt / f.lag))
    local lim = sp / f.stall                                         -- no more than the wing gives at this speed
    local pull = clamp(need / G * max(0, cos(off)), 0, min(f.g, lim * lim))
    local g = pl.g + (pull - pl.g) * (1 - exp(-dt / 0.13))
    local drag = f.air_drag * sp * sp + f.lift_drag * g * g / (sp * sp)
    local most = f.full * clamp(1 - 0.45 * sp / f.top, 0.3, 1)       -- a propeller pulls less, faster
    local push = clamp(drag + dir.z * G + (speed - sp) * 1.6, 0, most)
    local throttle = pl.push + (push / most - pl.push) * (1 - exp(-dt / 0.25))

    local v2 = v + (up * (g * G) + dir * (throttle * most - drag) + V(0, 0, -G)) * dt
    pl.p += (v + v2) * (0.5 * dt)
    dir = unit(v2)
    local turn = spin * dt
    local u = up * cos(turn) + cross(dir, up) * sin(turn)
    pl.v, pl.up, pl.g, pl.spin, pl.push = v2, unit(u - dir * dot(u, dir), up), g, spin, throttle
end

-- Where its nose points and its upper side: the nose is over the way it flies by the angle its wing needs.
function Flight.pose(pl, f)
    local sp = max(1, size(pl.v))
    local dir, a = pl.v / sp, clamp(0.21 * pl.g * f.stall * f.stall / (sp * sp), 0, 0.26)
    return dir * cos(a) + pl.up * sin(a), pl.up * cos(a) - dir * sin(a)
end

-- The room it has: a box in the air. middle: on the ground under it (or as low as it counts from); along: the way of
-- its long side; heights over the middle's.
function Flight.field(middle, along, half_long, half_wide, low, high)
    along = unit(V(along.x, along.y, 0), V(1, 0, 0))
    return { c = middle, x = along, y = V(-along.y, along.x, 0), long = half_long, wide = half_wide, low = low, high = high }
end
-- The same with so much less at its ends and sides, below and above.
function Flight.within(f, side, below, above)
    return { c = f.c, x = f.x, y = f.y, long = f.long - side, wide = f.wide - side, low = f.low + below, high = f.high - above }
end
function Flight.place(f, x, y, h) return f.c + f.x * x + f.y * y + V(0, 0, h) end
function Flight.outside(f, p)               -- how far outside of it, metres; its heights count too
    local d = p - f.c
    return max(0, abs(dot(d, f.x)) - f.long, abs(dot(d, f.y)) - f.wide, f.low - d.z, d.z - f.high)
end

-- The same turn, the nose lowered if it is climbing itself to a standstill.
local function ease(f, pl, want)
    local vz = pl.v.z
    if vz <= 0 then return want end
    local sp = max(1, size(pl.v))
    local soon = sp - 0.65 * G * vz / sp                             -- its speed in a moment
    local k = clamp((1.4 * f.stall - soon) / (0.3 * f.stall), 0, 1)
    return if k > 0 then V(want.x, want.y, want.z + (min(want.z, -0.6 * G) - want.z) * k) else want
end
Flight.ease = ease

-- Its way back to the middle of the field, as hard as it can.
local function recover(field, f, pl)
    local sp = max(1, size(pl.v))
    local lim = sp / f.stall
    local can = min(f.g, lim * lim)
    local dir, d = pl.v / sp, field.c - pl.p
    local home = unit(V(d.x, d.y, 0), dir)
    -- out of a dive first; then gently: what it needs is the turn
    local climb = clamp((0.5 * (field.low + field.high) + d.z) / 25, -0.45, 0.3) + 1.4 * max(0, -dir.z)
    local to = unit(home + V(0, 0, climb))
    local c = dot(to, dir)
    local a = to - dir * c
    if c < 0 and size(a) < 0.45 then                                 -- about straight behind: the way it is banked already
        a = V(-dir.y, dir.x, 0)
        if dot(a, pl.up) < 0 then a = -a end
    end
    -- As hard as it can near an edge, gently once it is pointed home.
    local hard = clamp(1.4 * acos(clamp(c, -1, 1)), 0, 1)
    return ease(f, pl, unit(a) * (hard * 0.95 * sqrt(max(0.2, can * can - 1)) * G))
end
Flight.recover = recover

-- Whether going on as wanted a moment longer, and only then recovering, takes it out of the field. As long as that is
-- asked often and answered by recovering, it stays in.
local ahead = {}
function Flight.must_recover(field, f, pl, want, speed)
    local dt = 1 / 20
    local p = Flight.copy(pl, ahead)
    local was = Flight.outside(field, p.p)
    for i = 1, (1.6 + 200 / f.roll) // dt do
        if i <= 3 then Flight.step(p, f, want, speed, dt) else Flight.step(p, f, recover(field, f, p), f.cruise, dt) end
        local o = Flight.outside(field, p.p)
        if o > 0 and o > was then return true end
        was = o
    end
    return false
end

-- The turn that points it at a place, as hard as it is told (0 to 1).
function Flight.turn_to(f, pl, at, hard)
    local sp = max(1, size(pl.v))
    local lim = sp / f.stall
    local can = min(f.g, lim * lim)
    local dir = pl.v / sp
    local to = unit(at - pl.p, dir)
    local c = dot(to, dir)
    local side = to - dir * c
    if c < 0 and size(side) < 0.2 then side = V(-dir.y, dir.x, 0) end
    local a = min(2.6 * acos(clamp(c, -1, 1)) * sp, hard * sqrt(max(0.2, can * can - 1)) * G)
    return ease(f, pl, unit(side) * a)
end

-- ---- Patterns: closed lines in the air, with the speed for each place on them (times the cruise).

Flight.figures = { oval = "OVAL", eight = "FIGURE EIGHT", hills = "HILLS", lazy = "LAZY EIGHT", weave = "WEAVE", barrel = "BARREL ROLLS", loop = "LOOPS", over = "OVER THE TOP" }

local STEP = 0.5
-- nil: the field has no room for it.
function Flight.path(figure, a, field, mirror)
    local raw, fast = {}, {}
    local function put(x, y, h, v)
        raw[#raw + 1] = Flight.place(field, x, if mirror then -y else y, h)
        fast[#fast + 1] = v
    end
    local X, Y, mid = field.long - 8, field.wide - 6, 0.5 * (field.low + field.high)
    local low, room = field.low + 3.5, field.high - field.low
    local bold = clamp((a.turn - 1) / 1.1, 0.4, 1) * clamp(room / 30, 0.3, 1)       -- how much it goes up and down
    local tight = a.cruise * a.cruise / (G * sqrt(max(0.2, a.turn * a.turn - 1)))    -- its turns' radius
    if figure == "eight" or figure == "hills" or figure == "lazy" then
        for i = 0, 599 do
            local t = 2 * pi * i / 600
            local h = if figure == "eight" then mid - 4 * bold + 2 * bold * sin(t)
                elseif figure == "hills" then mid - 4 * bold + 5 * bold * sin(3 * t) else mid - 2 * bold - 7 * bold * cos(2 * t)
            put(X * sin(t), Y * sin(2 * t), max(low, h), 1)
        end
    elseif figure == "over" then    -- up in half a loop, back over the top rolled upright, down in half a loop
        local R = min(0.42 * (field.high - 2 - low), 10.5)
        local L = min(X - R, 26)
        if R < 7 or L < 12 then return nil end
        for x = -L, L, 0.5 do put(x, 0, low, 1.2) end
        for t = 0, pi, 0.05 do put(L + R * sin(t), 2.5 * t / pi, low + R * (1 - cos(t)), 1.2) end
        for x = L, -L, -0.5 do put(x, 2.5, low + 2 * R, 0.95) end
        for t = 0, pi, 0.05 do put(-L - R * sin(t), 2.5 - 2.5 * t / pi, low + R * (1 + cos(t)), 1) end
    else
        local loop, roll = figure == "loop", figure == "barrel"
        local R = clamp(max(tight, 0.75 * Y), 8, max(8, Y))
        local L = max(10, X - R)
        local base = if loop then low + 1 elseif roll then low + 3 elseif figure == "weave" then mid - 5 * bold else mid - 6 * bold
        base = max(low, base)
        local r, run, Rl = 3.2, clamp(a.cruise * 2.3, 28, max(28, 1.5 * L)), min(0.33 * (field.high - base), 9)
        if (loop and (Rl < 7 or L < 24)) or (roll and (base + 2 * r > field.high - 2 or run > 2 * L)) then return nil end
        for side = 1, -1, -2 do
            local function at(x, y, h, v) put(side * x, side * (y - R), h, v) end
            local done = false
            for x = -L, L, 0.5 do
                if loop and not done and x >= 0 then
                    done = true
                    for t = 0, 2 * pi, 0.05 do at(x + Rl * sin(t), 4 * t / (2 * pi), base + Rl * (1 - cos(t)), 1.25) end
                end
                local y, h, v = if loop and done then 4 * (1 - clamp(x / 20, 0, 1)) else 0, base, if loop and x > -28 and x <= 2 then 1.25 else 1
                if roll and abs(x) < run / 2 then
                    local k = x / run + 0.5
                    k -= sin(2 * pi * k) / (2 * pi) * 0.6
                    y, h, v = r * sin(2 * pi * k), base + r * (1 - cos(2 * pi * k)), 1.1
                end
                if figure == "weave" then
                    local e = sin(pi * (x + L) / (2 * L))
                    y, h = 5 * e * sin(2 * pi * x / 46), base + 3 * e * bold
                end
                at(x, y, h, v)
            end
            for t = 0, pi, 0.04 do                                   -- round the end, over a rise
                local s = sin(t)
                at(L + R * s, R * (1 - cos(t)), base + (if loop or roll then 2 else 3.5 * bold) * s * s, 1)
            end
        end
    end
    local p, speed, at, next, n = {}, {}, 0, 0, #raw
    for i = 1, n do
        local u, w = raw[i], raw[i % n + 1]
        local l = size(w - u)
        while next < at + l do
            p[#p + 1] = u + (w - u) * ((next - at) / l)
            speed[#speed + 1] = fast[i]
            next += STEP
        end
        at += l
    end
    return { figure = figure, p = p, speed = speed, long = #p * STEP }
end

local function along(path, s)               -- the place so far along it
    local p = path.p
    local x = s % path.long / STEP
    local i = x // 1
    local a, b = p[i % #p + 1], p[(i + 1) % #p + 1]
    return a + (b - a) * (x - i)
end
Flight.along = along
function Flight.speed_at(path, s) return path.speed[s % path.long / STEP // 1 % #path.speed + 1] end

-- On to the path where that is least trouble: near, and going the same way. What it takes, about metres; then
-- who is on it: s: how far along, off: how far beside it still (worn off as it flies).
function Flight.join(path, pl)
    local dir, at, p = unit(pl.v), pl.p, path.p
    local best, s, n = math.huge, 0, #p
    for i = 1, n, 4 do
        local way = p[(i + 1) % n + 1] - p[i]
        local c = size(p[i] - at) + 14 * (1 - dot(dir, way) / max(1e-6, size(way)))
        if c < best then best, s = c, (i - 1) * STEP end
    end
    local off = at - along(path, s)
    return best, { path = path, s = s, off = off, wear = max(2, size(off) / 4) }
end

-- Steering along it: towards a point a little ahead on it.
function Flight.follow(on, f, pl, dt)
    local path, left = on.path, size(on.off)
    on.off = if left > on.wear * dt then on.off * (1 - on.wear * dt / left) else NONE
    local here, best, at = pl.p - on.off, math.huge, on.s
    for k = on.s - 1, on.s + 4, 0.5 do      -- on from the last place: a loop crosses itself
        local d = size(along(path, k) - here)
        if d < best then best, at = d, k end
    end
    on.s = at % path.long
    -- As far ahead as it takes this one to roll into a turn.
    local sp = max(1, size(pl.v))
    local d = along(path, on.s + max(4.5, sp * (0.24 + 40 / f.roll + 1.2 * f.lag))) - here
    local dir, to = pl.v / sp, unit(d)
    return (to - dir * dot(to, dir)) * (2 * sp * sp / max(3, size(d)))
end

return Flight
