-- The raid: waves of aircraft come for a station in the air, and you keep them off it.
--   RAIDERS dive at it and shoot, fly out and come round again. BOMBERS cross it once a pass and drop. HUNTERS come after
--   you: hits wear your shield down, and without it your guns are down a while.
-- Your guns fire by themselves at what is in the sight. It goes on, each wave harder, until the station is gone.
-- Only the rules, as chase.luau.
local Flight = require("flight")
local Crafts = require("crafts")
local V, dot, cross, size = vector.create, vector.dot, vector.cross, vector.magnitude
local min, max, clamp, sin, cos, acos, sqrt, rad = math.min, math.max, math.clamp, math.sin, math.cos, math.acos, math.sqrt, math.rad
local unit, turn_to, G = Flight.unit, Flight.turn_to, Flight.G
local UP = V(0, 0, 1)
local function hypot(x, y) return sqrt(x * x + y * y) end

local SIGHT, RANGE = 8.5, 42            -- your guns: degrees from the middle of the picture, metres
local RATE, SHOT, SPREAD = 11, 110, 0.7 -- shots a second, their speed, degrees
local FOE_SHOT = 75
local TOP = 6                           -- the station's height over the field's middle
local STEP = 1 / 60

local Raid = {}
Raid.__index = Raid
Raid.SIGHT, Raid.TOP = SIGHT, TOP

-- o: field (its middle is the station's foot), chance
function Raid.new(o)
    local g = setmetatable({
        field = o.field, chance = o.chance, t = 0, over = false, events = {}, outside = false, score = 0,
        foes = {}, shots = {}, bombs = {}, queue = {}, ids = 0, wave = 0, wave_t = -1e9, kills = 0, times = 1,
        base = 100, shield = 100, down_until = -1e9, base_hit_t = -1e9, hit_t = -1e9, kill_t = -1e9, kill_points = 0,
        target = nil, target_t = 0, aim = nil, next_shot = 0, fired = 0, landed = 0, taken = 0, hunted = false,
        next_spawn = 0, last_spawn = 0, rest_until = 2.5, hurt_by = { raider = 0, bomber = 0 },
    }, Raid)
    g.room = Flight.within(g.field, 3.5, 0.5, 1)
    return g
end

function Raid:say(kind, p, big) if #self.events < 96 then table.insert(self.events, { kind = kind, p = p or self.field.c, size = big or 1 }) end end
function Raid:alive()
    local n = 0
    for _, e in self.foes do if not e.falling then n += 1 end end
    return n
end
function Raid:left() return #self.queue + self:alive() end      -- of this wave, still to come or in the air
function Raid:guns_down() return self.t < self.down_until end

-- A way a little off from that one.
function Raid:loose(way, deg)
    local a = unit(cross(way, UP), V(1, 0, 0))
    local c, k = self.chance, rad(deg) * 1.4
    return unit(way + a * (k * (c() + c() - 1)) + cross(way, a) * (k * (c() + c() - 1)))
end
-- Where something will be when a shot gets there.
local function lead(from, p, v, speed)
    local k = size(p - from) / speed
    k = size(p + v * k - from) / speed
    return p + v * k
end
local function miss(a, b, c)                                    -- from c to the line from a to b
    local d = b - a
    local n = dot(d, d)
    return size(a + d * (if n > 1e-12 then clamp(dot(c - a, d) / n, 0, 1) else 0) - c)
end

local KINDS = { "sunny", "sunny", "brawler", "nightray", "stiletto", "comet" }
function Raid:next_wave()
    self.wave += 1
    self.wave_t = self.t
    local w, c, queue = self.wave, self.chance, {}
    local bombers = if w >= 9 then 2 elseif w >= 4 then 1 else 0
    local hunters = if w >= 7 then 2 elseif w >= 3 then 1 else 0
    local top, low = min(6, 1 + w // 2 + (if w > 2 then 1 else 0)), if w > 7 then 2 else 0
    for i = 0, min(10, 2 + (0.8 * (w - 1)) // 1) - 1 do
        if hunters > 0 and i % 3 == 2 then
            hunters -= 1
            table.insert(queue, { if w >= 8 and c() < 0.5 then "comet" else "brawler", "hunter" })
        elseif bombers > 0 and i % 3 == 1 then
            bombers -= 1
            table.insert(queue, { "bigmo", "bomber" })
        else
            table.insert(queue, { KINDS[low + (c() * (top - low)) // 1 + 1], "raider" })
        end
    end
    self.queue = queue
    self.next_spawn = self.t + 1
    self:say("wave")
end

-- A height between two, of what the field has over its lowest (a field with a low top has less).
function Raid:height(from, to)
    local f = self.field
    local k = (f.high - f.low) / 30
    return f.low + 3 + (from - 7 + (to - from) * self.chance()) * k
end

function Raid:spawn(quad)
    local due = table.remove(self.queue, 1)
    local craft, role, f, c = Crafts[due[1]], due[2], self.field, self.chance
    -- At an end of the field, never on your side of it (its y is away from you); the end you are farther from.
    local x = dot(quad.p - f.c, f.x)
    local side = if math.abs(x) > 15 then (if x > 0 then -1 else 1) elseif c() < 0.5 then -1 else 1
    local at = Flight.place(f, side * (f.long - 7), (0.75 - 0.75 * c()) * (f.wide - 8), if role == "bomber" then self:height(17, 21) else self:height(16, 25))
    local way = f.c - at
    self.ids += 1
    table.insert(self.foes, {
        id = self.ids, craft = craft, model = due[1], role = role, air = craft.air, pl = Flight.plane(at, unit(V(way.x, way.y, 0)) * craft.air.cruise),
        hp = craft.hits, out = false, falling = false, born = self.t, since = self.t, hit_t = -1e9, next_shot = 0, burst_end = 0, next_burst = self.t + 1.5,
        bombs = 3, evade = if c() < 0.5 then -1 else 1, evade_until = -1e9, back_until = -1e9, next_look = self.t + 0.07 * c(),
    })
    self.last_spawn = self.t
    self.next_spawn = self.t + max(1, 2.6 - 0.15 * self.wave) + c()
end

function Raid:hurt_base(by, role)
    if self.over then return end
    by *= 1 + 0.07 * (self.wave - 1)
    self.base = max(0, self.base - by)
    self.hurt_by[role] += by
    self.base_hit_t = self.t
    self:say("base_hit", self.field.c + V(0, 0, 3))
    if self.base <= 0 then
        self.over, self.target = true, nil
        self:say("blast", self.field.c + V(0, 0, 3), 9)
        self:say("over")
    end
end

function Raid:kill(e)
    e.falling, e.since = true, self.t
    self.kills += 1
    self.times = if self.t - self.kill_t < 8 then min(4, self.times + 1) else 1
    self.kill_t = self.t
    self.kill_points = e.craft.points * self.times
    self.score += self.kill_points
    self.base = min(100, self.base + 2)                         -- every one down buys it time
    self:say("blast", e.pl.p, 0.9 + 0.5 * e.craft.span)
    self:say("kill", e.pl.p)
end

function Raid:fly(e, quad, dt)
    local pl, t, f, air = e.pl, self.t, self.field, e.air
    if e.falling then                                           -- down it goes, rolling
        local v = pl.v * (1 - 0.25 * dt) - V(0, 0, G * dt)
        pl.p += (pl.v + v) * (0.5 * dt)
        local dir, turn = unit(v), e.evade * 5.5 * dt
        local up = pl.up * cos(turn) + cross(dir, pl.up) * sin(turn)
        pl.v, pl.up, pl.push, pl.g = v, unit(up - dir * dot(up, dir), pl.up), 0, 0
        return
    end
    local dir, base = unit(pl.v), f.c + V(0, 0, 3.5)
    local away = base - pl.p
    local flat = hypot(away.x, away.y)
    local speed = max(min(air.cruise * 0.95, 11 + 0.45 * self.wave), 1.45 * air.stall)
    local want
    local function outward()
        e.out, e.since = true, t
        local c = self.chance
        e.way = Flight.place(f, (if dot(dir, f.x) > 0 then 1 else -1) * (f.long - 16), (0.9 - c() * 1.3) * (f.wide - 12), self:height(17, 26))
    end
    local function shoot(at, deg)
        if t < e.next_shot then return end
        e.next_shot = t + 1 / 9
        table.insert(self.shots, { p = pl.p + dir * 0.8, v = self:loose(unit(at - pl.p), deg) * FOE_SHOT, till = t + 0.7, mine = false })
        self:say("foe_shot", pl.p)
    end
    if e.role == "hunter" then
        local d, at = size(quad.p - pl.p), lead(pl.p, quad.p, quad.v, FOE_SHOT)
        speed = min(air.top * 0.8, max(speed, size(quad.v) + clamp((d - 10) * 0.4, -3, 5)))
        if d < 7 and t > e.evade_until then e.evade_until, e.evade = t + 1.3, -e.evade end      -- not through you
        want = turn_to(air, pl, V(at.x, at.y, max(at.z, f.c.z + f.low + 3)), 0.75)
        local on = d < 26 and d > 5 and dot(unit(at - pl.p), dir) > cos(rad(10)) and not self.outside
        if on and t > e.next_burst then e.burst_end, e.next_burst = t + 0.8, t + max(1.8, 3.2 - 0.12 * self.wave) end
        if on and t < e.burst_end then shoot(at, 2.6) end
    elseif e.out then
        want = turn_to(air, pl, e.way, 0.7)
        if size(e.way - pl.p) < 12 or t - e.since > 7 then e.out, e.since, e.bombs = false, t, 3 end
    elseif e.role == "bomber" then
        want = turn_to(air, pl, V(base.x, base.y, f.c.z + f.low + 11 * (f.high - f.low) / 30), 0.8)
        local reach = hypot(pl.v.x, pl.v.y) * sqrt(2 * max(1, pl.p.z - f.c.z) / G)
        local lined = dot(unit(V(away.x, away.y, 0)), unit(V(dir.x, dir.y, 0))) > 0.9
        if lined and flat < reach + 4 and e.bombs > 0 and t > e.next_shot then
            e.bombs -= 1
            e.next_shot = t + 0.22
            table.insert(self.bombs, { p = pl.p - V(0, 0, 0.5), v = pl.v })
            self:say("bomb", pl.p)
        end
        if e.bombs == 0 or (flat < 9 and t - e.since > 1) then outward() end
    else                                                        -- in, weaving a little, then a dive at it
        local side = if flat > 26 then sin(1.7 * (t - e.born) + e.id) * min(9, (flat - 26) * 0.5) else 0
        want = turn_to(air, pl, base + unit(cross(dir, UP)) * side + V(0, 0, if flat > 26 then 11 * (f.high - f.low) / 30 else 1), 0.8)
        if flat < 27 and dot(unit(away), dir) > cos(rad(14)) and not self.over then shoot(base, 2.2) end
        if flat < 11 then outward() end
    end
    if t < e.evade_until then
        local way = unit(V(dir.x, dir.y, 0), V(0, 1, 0))
        want = Flight.ease(air, pl, V(way.y, -way.x, 0) * (e.evade * 0.8 * air.g * G) + UP * (0.25 * air.g * G))
    end
    if t >= e.next_look then
        e.next_look = t + 0.05
        if Flight.must_recover(self.room, air, pl, want, speed) then e.back_until = t + 0.12 end
    end
    if t < e.back_until then
        want, speed = Flight.recover(self.room, air, pl), air.cruise
        if dot(unit(V(-pl.p.x + f.c.x, -pl.p.y + f.c.y, 0)), dir) < 0.3 then e.back_until = max(e.back_until, t + 0.05) end     -- and all the way round
    end
    Flight.step(pl, air, want, speed, dt)
end

function Raid:guns(quad)
    -- What is nearest the middle of the sight, by where it will be when a shot gets there.
    local t, best, off, at = self.t, nil, rad(SIGHT), nil
    for _, e in self.foes do
        local d = size(e.pl.p - quad.p)
        if e.falling or t - e.born < 0.6 or d > RANGE or d < 1 then continue end
        local l = lead(quad.p, e.pl.p, e.pl.v, SHOT)
        local a = acos(clamp(dot(unit(l - quad.p), quad.look), -1, 1)) - (if e == self.target then rad(1.5) else 0)
        if a < off then off, best, at = a, e, l end
    end
    if best ~= self.target then self.target_t = t end
    self.target, self.aim = best, at
    if not best or self:guns_down() or self.outside or t - self.target_t < 0.1 or t < self.next_shot then return end
    self.next_shot = t + 1 / RATE
    self.fired += 1
    -- From two guns in turn, either side and under the lens: from the lens itself a shot is a dot.
    local right = unit(cross(quad.look, UP), V(1, 0, 0))
    local from = quad.p + right * (if self.fired % 2 == 0 then -0.7 else 0.7) + cross(quad.look, right) * 0.45 + quad.look * 0.6
    table.insert(self.shots, { p = from, v = self:loose(unit(at - from), SPREAD) * SHOT, till = t + 0.45, mine = true })
    self:say("shot", from)
end

function Raid:step(quad, dt)
    self.t += dt
    self.outside = quad.outside
    local t, foot, chance = self.t, self.field.c, self.chance
    -- Waves: the next when this one is down, or has had long enough.
    if not self.over then
        if #self.queue > 0 then
            if t >= self.next_spawn and self:alive() < (if self.wave >= 8 then 5 else 4) then self:spawn(quad) end
        elseif t >= self.rest_until then
            if self.wave == 0 then
                self:next_wave()
            elseif self:alive() == 0 then
                if self.rest_until < self.last_spawn then       -- just cleared: a breath, and the station mends a little
                    self.rest_until = t + 3
                    self.base = min(100, self.base + 8)
                    self.score += 50 * self.wave
                else
                    self:next_wave()
                end
            elseif t - self.last_spawn > 24 then
                self.rest_until = t
                self:next_wave()
            end
        end
    end
    for _, e in self.foes do self:fly(e, quad, dt) end
    if not self.over then self:guns(quad) end

    local flying = {}
    for _, s in self.shots do
        local was = s.p
        s.p += s.v * dt
        local gone = s.till < t
        if s.mine then
            for _, e in self.foes do
                if e.falling or miss(was, s.p, e.pl.p) > 0.45 + 0.3 * e.craft.span then continue end
                gone = true
                self.landed += 1
                e.hp -= 1
                e.hit_t = t
                self:say("hit", e.pl.p)
                if e.hp <= 0 then
                    self:kill(e)
                elseif e.role ~= "bomber" and t > e.evade_until + 2.5 and chance() < 0.06 + 0.02 * min(self.wave, 8) then
                    e.evade_until, e.evade = t + 0.9, if chance() < 0.5 then -1 else 1
                end
                break
            end
        elseif hypot(s.p.x - foot.x, s.p.y - foot.y) < 2.6 and s.p.z < foot.z + TOP + 1 and s.p.z > foot.z - 2 then
            self:hurt_base(0.5, "raider")
            gone = true
        elseif not self.over and miss(was, s.p, quad.p) < 0.8 then
            gone = true
            self.hit_t = t
            self.taken += 1
            self:say("hurt", quad.p)
            if not self:guns_down() then
                self.shield -= 16
                if self.shield <= 0 then self.shield, self.down_until = 0, t + 4; self:say("guns_down") end
            end
        end
        if not gone then table.insert(flying, s) end
    end
    self.shots = flying
    if self:guns_down() then
        self.shield = 60 * (1 - (self.down_until - t) / 4)
        self.was_down = true
    else
        if self.was_down then self.was_down = false; self:say("guns_up") end
        if t - self.hit_t > 4 then self.shield = min(100, self.shield + 12 * dt) end
    end

    local falling = {}
    for _, b in self.bombs do
        b.v = b.v * (1 - 0.05 * dt) - V(0, 0, G * dt)
        b.p += b.v * dt
        local d = hypot(b.p.x - foot.x, b.p.y - foot.y)
        if b.p.z > foot.z and not (d < 2 and b.p.z < foot.z + TOP) then table.insert(falling, b) continue end
        self:say("blast", b.p, 3.2)
        if d < 9 then self:hurt_base(4 * clamp(1.3 - d / 9, 0.2, 1), "bomber") end
    end
    self.bombs = falling

    self.hunted = false
    for i = #self.foes, 1, -1 do
        local e = self.foes[i]
        if e.falling then
            if e.pl.p.z < foot.z + 0.3 or t - e.since > 2.2 then
                self:say("blast", e.pl.p, 1.4 + 0.8 * e.craft.span)
                table.remove(self.foes, i)
            end
        elseif e.role == "hunter" then
            local to = e.pl.p - quad.p
            local way = unit(to)
            if size(to) < 28 and dot(way, quad.look) < 0.35 and dot(way, unit(e.pl.v)) < -0.85 then self.hunted = true end
        end
    end
    if t - self.kill_t > 8 then self.times = 1 end
end

function Raid:update(quad, dt)
    local n = math.ceil(dt / STEP - 0.01)
    for _ = 1, n do self:step(quad, dt / n) end
end

-- The one to go for: a hunter on you, else the nearest to the station.
function Raid:worst(quad)
    local best, d = nil, math.huge
    for _, e in self.foes do
        if e.falling then continue end
        local k = size(e.pl.p - self.field.c) + 0.5 * size(e.pl.p - quad.p) - (if e.role == "hunter" and self.hunted then 100 else 0) - (if e == self.worst_was then 12 else 0)
        if k < d then best, d = e, k end
    end
    self.worst_was = best
    return best
end

return Raid
