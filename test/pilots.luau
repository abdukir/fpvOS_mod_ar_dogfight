-- Made-up pilots for the tests. react: seconds they see things late; acc, top: what their quad does; swing: degrees a
-- second they turn the camera; shake: degrees they are off; track: how sharply they follow, 1/s.
local V, dot, size = vector.create, vector.dot, vector.magnitude
local Pilots = {
    { name = "watching", react = 0, acc = 0, top = 0, swing = 0, shake = 0, track = 0 },
    { name = "new", react = 0.45, acc = 9, top = 14, swing = 110, shake = 6, track = 5 },
    { name = "club", react = 0.28, acc = 15, top = 20, swing = 190, shake = 3.5, track = 9 },
    { name = "race", react = 0.18, acc = 24, top = 28, swing = 300, shake = 2, track = 16 },
}
function Pilots.chance(seed)
    local s = seed * 7919 + 1
    return function() s = (s * 1664525 + 1013904223) % 4294967296; return (s // 256) / 16777216 end
end
local function unit(a) local n = size(a) return if n > 1e-9 then a / n else V(1, 0, 0) end

function Pilots.fly(skill, at, look, chance)
    return { skill = skill, p = at, v = V(0, 0, 0), look = unit(look), off = V(0, 0, 0), chance = chance, seen = {}, outside = false }
end
-- Sees the plane pl (late), goes to a place `back` metres behind it, points the camera at where `shot` m/s would meet it.
-- tag: flies right at it instead.
function Pilots.go(me, id, pl, back, home, shot, dt, tag)
    local s, c = me.skill, me.chance
    if s.top == 0 then return end
    local want, along, face = home, V(0, 0, 0), home
    if pl then
        if me.id ~= id then me.id, me.seen = id, {} end
        table.insert(me.seen, { pl.p, pl.v })
        while #me.seen > s.react // dt + 1 do table.remove(me.seen, 1) end
        local p, v = me.seen[1][1], me.seen[1][2]
        local now = p + v * (s.react * 0.8)
        face = if shot then now + v * (size(now - me.p) / shot) else now
        want, along = now - unit(v) * back, v
    end
    local k = math.rad(s.shake) * math.sqrt(2 * dt / 0.5) * 2
    local function n() return (c() + c() + c() - 1.5) * k end
    me.off += V(n(), n(), n()) - me.off * (dt / 0.5)
    local vd = along + (want - me.p) * 1.2
    if tag then
        local to = size(want - me.p)
        vd = along + unit(want + along * (math.min(0.8, to / math.max(8, size(me.v))) * 0.5) - me.p) * math.min(9, 3 + 2 * to)
    end
    if size(vd) > s.top then vd = unit(vd) * s.top end
    local a = (vd - me.v) * 3
    if size(a) > s.acc then a = unit(a) * s.acc end
    me.v += a * dt
    me.p += me.v * dt
    if me.p.z < 1.5 then me.p = V(me.p.x, me.p.y, 1.5); me.v = V(me.v.x, me.v.y, math.max(0, me.v.z)) end
    local to = unit(unit(face - me.p) + me.off)
    local an = math.acos(math.clamp(dot(to, me.look), -1, 1))
    if an > 1e-6 then
        local turn = math.min(an, math.min(math.rad(s.swing), s.track * an) * dt)
        me.look = unit(me.look + unit(to - me.look * dot(to, me.look)) * math.tan(math.min(turn, 1.5)))
    end
end
return Pilots
