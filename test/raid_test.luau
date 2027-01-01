-- Is the raid fair, and does everything stay where it should?   args: rounds, [pilot 1 to 4], [half length, half width, top of the field]
local Flight, Raid, Pilots = require("flight"), require("raid"), require("test/pilots")
local size, dot = vector.magnitude, vector.dot
local rounds, only = tonumber(args[1] or "20"), tonumber(args[2] or "0")
local long, wide, high = tonumber(args[3] or "60"), tonumber(args[4] or "32"), tonumber(args[5] or "34")
local good = true
local function check(ok, who, what, v) if not ok then good = false; print(string.format("  FAIL %s: %s (%.2f)", who, what, v)) end end
local FOOT = 6
for k, s in ipairs(Pilots) do
    if only > 0 and k ~= only then continue end
    local sum = { last = 0, wave = 0, kills = 0, score = 0, hit = 0, fired = 0, taken = 0, raider = 0, bomber = 0 }
    local lo, hi, out, low, near, over_g, most, slowest, spent, pictures = math.huge, 0, 0, math.huge, math.huge, 0, 0, 0, 0, 0
    for r = 1, rounds do
        local f = Flight.field(vector.create(0, 12 + wide, FOOT), vector.create(1, 0, 0), long, wide, 4, high)
        local g = Raid.new({ field = f, chance = Pilots.chance(r) })
        local me = Pilots.fly(s, vector.create(0, 0, 10), f.c, Pilots.chance(1000 + r))
        local dt = 1 / 60
        while not g.over and g.t < 900 do
            local e = g:worst(me)
            Pilots.go(me, if e then e.id else 0, if e then e.pl else nil, 11, f.c + vector.create(0, 0, 12), 110, dt)
            local a = clock()
            g:update(me, dt)
            local took = clock() - a
            spent += took; pictures += 1; slowest = math.max(slowest, took)
            table.clear(g.events)
            local up = 0
            for _, e in g.foes do
                if e.falling then continue end
                local p = e.pl.p
                if p.x ~= p.x then check(false, s.name, "not a number", 0) return false end
                up += 1
                out = math.max(out, Flight.outside(f, p)); low = math.min(low, p.z)
                near = math.min(near, size(vector.create(p.x, p.y, 0))); over_g = math.max(over_g, e.pl.g - e.air.g)
            end
            most = math.max(most, up)
        end
        sum.last += g.t; lo = math.min(lo, g.t); hi = math.max(hi, g.t)
        sum.wave += g.wave; sum.kills += g.kills; sum.score += g.score; sum.hit += g.landed; sum.fired += g.fired; sum.taken += g.taken
        sum.raider += g.hurt_by.raider; sum.bomber += g.hurt_by.bomber
    end
    for key, v in sum do if key ~= "hit" and key ~= "fired" then sum[key] = v / rounds end end
    print(string.format("%-9s lasts %3.0f s (%3.0f - %3.0f)  wave %4.1f  kills %4.1f  score %6.0f  hits %2.0f%%  station hurt by raiders %3.0f, bombers %3.0f  you hit %2.0f times",
        s.name, sum.last, lo, hi, sum.wave, sum.kills, sum.score, 100 * sum.hit / math.max(1, sum.fired), sum.raider, sum.bomber, sum.taken))
    print(string.format("          nearest to where the pilot stands %.0f m, lowest %.1f m over the take-off, out of the field %.1f m; %.3f ms a picture, %.2f the slowest", near, low, out, 1000 * spent / pictures, 1000 * slowest))
    check(out <= 2.5, s.name, "left the field, m", out)
    check(low > 7, s.name, "too low, m", low)
    check(near > 9, s.name, "too near where the pilot stands, m", near)
    check(over_g < 0.01, s.name, "more g than it has, by", over_g)
    check(most <= 5, s.name, "too many in the air", most)
    check(hi < 890, s.name, "a round without end, s", hi)
    check(lo > 25, s.name, "over before it began, s", lo)
end
print(if good then "all passed" else "FAILED")
return good
