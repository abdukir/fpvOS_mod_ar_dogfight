-- Can every craft be followed (and RASCAL be caught), and does it stay in its field?   args: craft, rounds, [half length, half width, top]
local Flight, Chase, Crafts, Pilots = require("flight"), require("chase"), require("crafts"), require("test/pilots")
local size = vector.magnitude
local which, rounds = args[1] or "all", tonumber(args[2] or "12")
local long, wide, high = tonumber(args[3] or "60"), tonumber(args[4] or "32"), tonumber(args[5] or "34")
local good = true
local function check(ok, who, what, v) if not ok then good = false; print(string.format("  FAIL %s: %s (%.2f)", who, what, v)) end end
for _, craft in Crafts.order do
    if which ~= "all" and which ~= craft then continue end
    local before = -1
    for _, s in Pilots do
        if type(s) ~= "table" then continue end
        local score, tail, tags, figs, out, low, near, over_g, slowest, spent, pictures, dry, least = 0, 0, 0, 0, 0, math.huge, math.huge, 0, 0, 0, 0, 0, math.huge
        local n_paths, setup = 0, 0
        for r = 1, rounds do
            local f = Flight.field(vector.create(0, 12 + wide, 0), vector.create(1, 0, 0), long, wide, 6, high)
            local a0 = clock()
            local g = Chase.new({ craft = craft, field = f, secs = 90, chance = Pilots.chance(r) })
            n_paths = #g.paths
            setup = math.max(setup, clock() - a0)
            local me = Pilots.fly(s, vector.create(0, 0, 10), f.c, Pilots.chance(1000 + r))
            local dt = 1 / 60
            while not g.over do
                local tag = g.runaway and not g:safe()
                Pilots.go(me, 1, g.pl, if tag then 0 else 8, f.c, nil, dt, tag)
                local a = clock()
                g:update(me, dt)
                local took = clock() - a
                spent += took; pictures += 1; slowest = math.max(slowest, took)
                table.clear(g.events)
                local p = g.pl.p
                if p.x ~= p.x then check(false, craft, "not a number", 0) return false end
                out = math.max(out, Flight.outside(f, p)); low = math.min(low, p.z); near = math.min(near, size(vector.create(p.x, p.y, 0)))
                over_g = math.max(over_g, g.pl.g - g.air.g)
            end
            score += g.score / rounds; tail += g.on_tail / rounds; tags += g.tags / rounds; figs += g.fig / rounds
            least = math.min(least, if g.runaway then g.tags else g.on_tail)
        end
        print(string.format("%-9s %-9s score %5.0f  on its tail %4.1f s  tags %4.1f  patterns %3.1f of %d  out %.1f m, lowest %.1f, nearest %.0f  %.3f ms, %.2f the slowest, %.1f to set up", craft, s.name, score, tail, tags, figs, n_paths, out, low, near, 1000 * spent / pictures, 1000 * slowest, 1000 * setup))
        check(out <= 2.5, craft, "left its field, m", out)
        check(low > 5, craft, "too low, m", low)      -- (its field begins at 6)
        check(near > 9, craft, "too near where the pilot stands, m", near)
        check(over_g < 0.01, craft, "more g than it has, by", over_g)
        if s.name ~= "watching" and s.name ~= "new" then
            check(if craft == "rascal" then least >= 1 else tail > 25, craft, "cannot be caught by " .. s.name, if craft == "rascal" then least else tail)
        end
        if s.name == "race" then check(score > before, craft, "a better pilot scores no more", score - before) end
        if s.name == "new" then before = score end
    end
end
print(if good then "all passed" else "FAILED")
return good
