-- The chase: an aircraft to fly after.
--   FOLLOW: it flies its patterns; points come for staying behind it with it in the picture, more the closer and the
--   longer. It eases off when you fall back and picks a harder pattern as you do well.
--   RASCAL: a small wing that sees you coming and gets out of the way. Touch it for a tag. Its hard turns cost it speed
--   and its battery sags, so a chase kept up is won in the end.
-- Only the rules: it is told where the quad is and says where the craft is. main.luau draws it and plays it.
local Flight = require("flight")
local Crafts = require("crafts")
local V, dot, size = vector.create, vector.dot, vector.magnitude
local min, max, clamp, abs, sin = math.min, math.max, math.clamp, math.abs, math.sin
local unit, step, ease, recover, G = Flight.unit, Flight.step, Flight.ease, Flight.recover, Flight.G
local UP = V(0, 0, 1)

local NEAR, FAR, OFF = 2.5, 22, 32      -- the slot behind it: metres, and degrees from the middle of the picture
local TAG = 2.1                         -- RASCAL: this near is a tag
local STEP = 1 / 60

local Chase = {}
Chase.__index = Chase
Chase.NEAR = NEAR

-- o: craft (its name in crafts.luau), field, secs (how long a round is), chance (a function: 0 to 1)
function Chase.new(o)
    local craft = Crafts[o.craft]
    local g = setmetatable({
        craft = craft, air = craft.air, field = o.field, secs = o.secs, chance = o.chance, runaway = o.craft == "rascal",
        t = 0, over = false, events = {}, score = 0, level = 0, dist = 1e9, outside = false,
        lock = 0, locked = false, held = 0, lost = 0, times = 1, on_tail = 0,                                       -- FOLLOW
        fig_held = 0, figure_t = -1e9, best_fig = 0,
        tags = 0, battery = 1, dodge_until = -1e9, notice = 15, see_at = nil, next_pick = 0, safe_until = -1e9,     -- RASCAL
        spotted_t = -1e9, tag_t = -1e9, close_t = -1e9, near = 1e9, last_tag = 0, move = 1, move_t = 0,
        back_until = -1e9, next_look = 0, tired = table.clone(craft.air),
    }, Chase)
    -- All its patterns, both ways round, while there is time for it. Those the field has no room for are left out.
    g.paths = {}
    for _, name in craft.figures do
        local a = Flight.path(name, g.air, g.field, false)
        if a then table.insert(g.paths, { a, Flight.path(name, g.air, g.field, true) }) end
    end
    -- It comes in from the far end, on its pattern.
    local path = g.paths[1][if o.chance() < 0.5 then 1 else 2]
    local s = path.long * (0.15 + 0.2 * o.chance())
    local a = Flight.along(path, s)
    g.pl = Flight.plane(a, unit(Flight.along(path, s + 1) - a) * g.air.cruise)
    g.on = { path = path, s = s, off = V(0, 0, 0), wear = 2 }
    g.fig = 1
    -- A pattern's own line is 6 m inside; dodging, or getting on to one, is watched.
    g.room = if g.runaway then Flight.within(g.field, 3.5, 0.5, 1) else Flight.within(g.field, 1, 0.5, 1)
    g.pick_room = Flight.within(g.field, 4, 1, 1)
    g:say("start")
    return g
end

function Chase:say(kind) if #self.events < 32 then table.insert(self.events, { kind = kind, p = self.pl.p }) end end
function Chase:left() return max(0, self.secs - self.t) end
function Chase:dodging() return self.dodge_until > self.t end
function Chase:safe() return self.t < self.safe_until end       -- just tagged: cannot be again yet
function Chase:figure() return Flight.figures[self.on.path.figure] end

-- On to pattern k, the way round that is less trouble, if that takes no more than most (metres, about).
function Chase:next_figure(k, most)
    local two = self.paths[k]
    local a, on_a = Flight.join(two[1], self.pl)
    local b, on_b = Flight.join(two[2], self.pl)
    if min(a, b) > most then return false end
    self.on = if a < b then on_a else on_b
    self.fig, self.fig_held, self.figure_t = k, 0, self.t
    return true
end
function Chase:rejoin()
    local _, on = Flight.join(self.on.path, self.pl)
    self.on = on
end

function Chase:fly_figure(dt)
    local want, air, k = Flight.follow(self.on, self.air, self.pl, dt), self.air, 1
    -- It waits for you, and runs when you are on top of it; never so slow that a loop does not go round.
    if not self.runaway then
        local slow = clamp(1.45 * air.stall / air.cruise, 0.62, 0.9)
        k = if self.dist > 12 then 1 - (1 - slow) * clamp((self.dist - 12) / 20, 0, 1) else 1 + 0.14 * clamp((6 - self.dist) / 4, 0, 1)
    end
    local fast = Flight.speed_at(self.on.path, self.on.s + 0.6 * size(self.pl.v))
    if fast > 1.05 then k = max(k, 1) end
    return want, min(air.top * 0.95, air.cruise * fast * k * (1 + 0.03 * min(self.level, 4)))
end

-- The runaway's ways out, as the acceleration each asks for.
local MOVES = {
    function(r, g) return r * -g + UP * (0.05 * g) end,             -- left, right
    function(r, g) return r * g + UP * (0.05 * g) end,
    function(r, g) return r * (-0.75 * g) + UP * (0.6 * g) end,     -- and up
    function(r, g) return r * (0.75 * g) + UP * (0.6 * g) end,
    function(r, g) return r * (-0.8 * g) - UP * (0.5 * g) end,      -- and down
    function(r, g) return r * (0.8 * g) - UP * (0.5 * g) end,
    function(r, g, t, up) return up * g end,                        -- wherever its lift points: up and over
    function(r, g, t, up) return (if up.z > 0 then r * (0.3 * g) else r * 0) - UP * g end,      -- on its back, and down through
    function(r, g, t) return r * (if t % 1.1 < 0.55 then g else -g) end,
    function(r, g, t) return UP * (0.05 * g) + r * (0.25 * g * sin(3 * t)) end,
}
local function move_want(m, t, pl, pull)
    local flat = unit(V(pl.v.x, pl.v.y, 0), V(0, 1, 0))
    return MOVES[m](V(flat.y, -flat.x, 0), pull * G, t, pl.up)
end

-- Each way out flown ahead in its head, with you coming after it as hard as a quad does; the one that leaves you
-- farthest behind. It is not always right: it does not know where you will turn. Three in a picture, so that none takes long.
local p = {}
function Chase:pick(quad)
    local q = self.picking
    if not q then q = { m = 1, best = -math.huge, which = 1 }; self.picking = q end
    local room, air, dt = self.pick_room, self.tired, 1 / 16
    for _ = 1, 3 do
        local m = q.m
        Flight.copy(self.pl, p)
        local c, cv, nearest, last, out = quad.p, quad.v, 1e9, 0, 0
        for i = 0, 21 do
            local t = i * dt
            step(p, air, if t < 0.7 then ease(air, p, move_want(m, t, p, air.g)) else recover(room, air, p), air.top, dt)
            out = max(out, Flight.outside(room, p.p))
            local a = (unit(p.p + p.v * 0.15 - c) * (size(p.v) + 7) - cv) * 3
            local n = size(a)
            if n > 20 then a *= 20 / n end
            cv += a * dt
            c += cv * dt
            last = size(p.p - c)
            nearest = min(nearest, last)
        end
        local worth = 1.6 * min(nearest, 8) + 0.6 * last - 4 * out + (6 - 0.9 * min(self.level, 5)) * self.chance() - (if m == self.move then 1.2 else 0)
        if worth > q.best then q.best, q.which = worth, m end
        q.m += 1
        if q.m > #MOVES then
            self.move, self.move_t, self.picking = q.which, self.t, nil
            self.next_pick = self.t + 0.37 + 0.35 * self.chance() + (if self.battery < 0.02 then 0.4 else 0)
            return
        end
    end
end

-- What is left in the wing.
function Chase:tire()
    local a, f, k = self.tired, self.air, self.battery
    a.g = 2.4 + (f.g - 2.4) * k
    a.top = f.cruise * 0.9 + (f.top * 0.95 - f.cruise * 0.9) * k
    a.thrust = f.thrust * (0.55 + 0.45 * k)
    return Flight.drag(a)
end

function Chase:fly_away(quad, dt)
    local pl, t = self.pl, self.t
    if self:safe() then                         -- tagged: off it goes, flat out, back to its pattern
        return Flight.follow(self.on, self.air, pl, dt), self.air.top, self.air
    end
    local closing = -dot(quad.v - pl.v, unit(quad.p - pl.p))
    local sees = self.dist < self.notice or (self.dist < self.notice * 2 and closing > 1 and self.dist / closing < 1.1)
    local was = self:dodging()
    if sees and not was then
        self.see_at = self.see_at or t + 0.37 - 0.05 * min(self.level, 5) + 0.1 * self.chance()
        if t >= self.see_at then
            if t - self.spotted_t > 4 then self.spotted_t = t; self:say("spotted") end
            self.dodge_until, self.next_pick, self.picking = t + 1.3, t, nil
        end
    elseif not sees then
        self.see_at = nil
    end
    if sees and was then self.dodge_until = max(self.dodge_until, t + 0.5) end
    -- The longer nobody has had it, the flatter its battery: everyone gets a tag.
    self.battery = min(self.battery, 1 - 0.9 * clamp((t - max(self.last_tag, self.safe_until) - 10) / 25, 0, 1))
    if not self:dodging() then
        if self.dodged then self.dodged = false; self:rejoin() end
        if self.dist > 24 then self.battery = min(1, self.battery + dt / 14) end      -- no rest with you about
        if not sees then self.notice = min(self.notice + dt, 14 + 1.2 * min(self.level, 5)) end
        local want, speed = self:fly_figure(dt)
        local air = self:tire()
        return ease(air, pl, want), speed, air
    end
    self.dodged = true
    self.battery = max(0, self.battery - dt / (3.5 + 1.2 * min(self.level, 5)))
    local air = self:tire()
    return ease(air, pl, move_want(self.move, t - self.move_t, pl, air.g)), air.top, air
end

function Chase:step(quad, dt)
    self.t += dt
    local t, pl = self.t, self.pl
    self.dist = size(pl.p - quad.p)
    local want, speed, air
    if self.runaway then want, speed, air = self:fly_away(quad, dt) else want, speed = self:fly_figure(dt); air = self.air end
    if self.runaway or size(self.on.off) > 4 then
        if t >= self.next_look then
            self.next_look = t + 0.05
            if Flight.must_recover(self.room, air, pl, want, speed) then self.back_until = t + 0.12 end
        end
        if t < self.back_until then
            want, speed = recover(self.room, air, pl), air.cruise
            self.next_pick = min(self.next_pick, t)
            if self.runaway and not self:dodging() then self.dodged = true else self:rejoin() end
        end
    end
    step(pl, air, want, speed, dt)
    self.outside = quad.outside
    if self.over then return end

    local to = pl.p - quad.p
    if self.runaway then
        if not self:safe() and not self.outside then
            self.near = min(self.near, self.dist)
            if self.dist < TAG then
                self.tags += 1
                self.score += 100 + max(0, 60 - 2 * (t - self.last_tag))
                self.last_tag, self.tag_t, self.safe_until, self.dodge_until, self.see_at = t, t, t + 3.5, -1e9, nil
                self.battery, self.near, self.level, self.dodged, self.picking = 1, 1e9, self.tags, false, nil
                self:rejoin()
                self:say("tag")
            elseif self.near < 4 and self.dist > self.near + 3 then     -- that was close
                self.score += 10
                self.close_t, self.near = t, 1e9
                self:say("close")
            elseif self.dist > 10 then
                self.near = 1e9
            end
        end
    else
        local way = unit(to)
        local off = math.deg(math.acos(clamp(dot(way, quad.look), -1, 1)))
        if self.dist > NEAR and self.dist < FAR and off < OFF and dot(way, unit(pl.v)) > 0.1 and not self.outside then
            self.lost = 0
            self.lock = min(1, self.lock + dt / 0.7)
            if self.lock >= 1 and not self.locked then self.locked, self.held = true, 0; self:say("lock") end
            if self.locked then
                self.held += dt
                self.on_tail += dt
                self.fig_held += dt
                local n = min(5, 1 + self.held // 5)
                if n ~= self.times then self.times = n; self:say("level") end
                local close = 1 - 0.65 * clamp((self.dist - 5) / (FAR - 5), 0, 1)
                self.score += 10 * close * (1 - 0.4 * off / OFF) * self.times * dt
            end
        else
            self.lost += dt
            if not self.locked or self.lost > 0.9 then self.lock = max(0, self.lock - dt / 0.5) end
            if self.locked and self.lost > 0.9 then self.locked, self.times, self.held = false, 1, 0; self:say("lost") end
        end
        -- Followed well for a while: the next pattern, once it is flying straight and level enough to change.
        if self.fig < #self.paths and self.fig_held > 14 and pl.up.z > 0.6 and abs(pl.v.z) < 4 and t >= self.best_fig then
            self.best_fig = t + 0.1
            if self:next_figure(self.fig + 1, 5 + 0.8 * max(0, self.fig_held - 16)) then self.level += 1; self:say("figure") end
        end
    end
    if t >= self.secs then self.over = true; self:say("over") end
end

-- On by dt, with the quad there: { p, v, look, outside }.
function Chase:update(quad, dt)
    local n = math.ceil(dt / STEP - 0.01)
    for _ = 1, n do self:step(quad, dt / n) end
    if self.runaway and self:dodging() and self.t >= self.next_pick then self:pick(quad) end
end

return Chase
