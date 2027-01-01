-- Finds the box in fields of many shapes, and looks that it is inside of them and ahead of the pilot.
local V = vector.create
local bad = 0
local function check(ok, what, n) if not ok then bad += 1; print("  FAIL", what, n) end end
drone = { nose = V(0, 1, 0), pos = V(0, 0, 0) }
field = { home = V(0, 0, 0), floor = 2, top = 60, radius = 150, bounded = false, ground = function() return 0 end }
local Room = require("room")
local function turned(pts, a, by)
    local out = {}
    for i, p in pts do out[i] = V(p[1] * math.cos(a) - p[2] * math.sin(a), p[1] * math.sin(a) + p[2] * math.cos(a), 0) + by end
    return out
end
local function inside(c, p)
    local odd = false
    for i = 1, #c do
        local a, b = c[i], c[i % #c + 1]
        if (a.y > p.y) ~= (b.y > p.y) and p.x < (b.x - a.x) * (p.y - a.y) / (b.y - a.y) + a.x then odd = not odd end
    end
    return odd
end
local function try(name, pts, want)
    local found, n, slow = 0, 0, 0
    for a = 0, 345, 15 do
        for _, by in { V(0, 0, 0), V(20, 30, 0), V(-45, 60, 0) } do
            n += 1
            field.bounded, field.area = pts ~= nil, if pts then turned(pts, math.rad(a), by) else nil
            drone.nose = V(math.sin(math.rad(a * 7)), math.cos(math.rad(a * 7)), 0)
            local t = clock()
            local f = Room.find(6, 0)
            slow = math.max(slow, clock() - t)
            if f then
                found += 1
                check(f.high - f.low >= 15 and f.low >= 3, name .. ": its heights", f.low)
                for x = -1, 1, 0.25 do for y = -1, 1, 0.25 do
                    local p = f.c + f.x * (f.long * x) + f.y * (f.wide * y)
                    if pts then check(inside(field.area, p), name .. ": out of the area", a)
                    else check(vector.magnitude(V(p.x, p.y, 0)) < field.radius and vector.dot(p, drone.nose) > 8, name .. ": not ahead of the pilot", a) end
                end end
            end
        end
    end
    print(string.format("%-28s room in %d of %d, %.2f ms the slowest", name, found, n, 1000 * slow))
    check(if want then found == n else found == 0, name .. ": room", found)
end
try("open field", nil, true)
try("120 m square", { { -60, -60 }, { 60, -60 }, { 60, 60 }, { -60, 60 } }, true)
try("football field 105 x 68", { { -52.5, -34 }, { 52.5, -34 }, { 52.5, 34 }, { -52.5, 34 } }, true)
try("60 m square", { { -30, -30 }, { 30, -30 }, { 30, 30 }, { -30, 30 } }, false)
try("L", { { -70, -70 }, { 70, -70 }, { 70, 0 }, { 0, 0 }, { 0, 70 }, { -70, 70 } }, true)
try("narrow notch in the middle", { { -60, -45 }, { 60, -45 }, { 60, 45 }, { 2, 45 }, { 0, -40 }, { -2, 45 }, { -60, 45 } }, false)
try("triangle", { { -100, -50 }, { 100, -50 }, { 0, 120 } }, true)
field.top = 17
try("too low", nil, false)
if bad > 0 then print("FAILED") else print("all passed") end
