-- Where the game is played: the largest box that fits into the play area, or into the open field ahead of the pilot.
local Flight = require("flight")
local V, dot, size = vector.create, vector.dot, vector.magnitude
local min, max, abs, clamp = math.min, math.max, math.abs, math.clamp

local Room = {}
local SIZES = { { 60, 32 }, { 54, 30 }, { 48, 27 } }     -- half its length, half its width: in less they fly out of it
local BEFORE = 12       -- metres from the take-off to its near side, in an open field
local LEAST = 15        -- metres from its lowest to its highest

local function flat(v) return V(v.x, v.y, 0) end

-- Whether a box lies in the area: its middle does, and no side of the area comes into it.
local function fits(corners, c, along, long, wide)
    local y = V(-along.y, along.x, 0)
    local odd, n = false, #corners
    for i = 1, n do
        local a, b = corners[i] - c, corners[i % n + 1] - c
        if (a.y > 0) ~= (b.y > 0) and 0 < (b.x - a.x) * -a.y / (b.y - a.y) + a.x then odd = not odd end
        -- the part of this side between the box's two ends, then of that between its two flanks
        local from, to = 0, 1
        for k = 1, 2 do
            local way, half = if k == 1 then along else y, if k == 1 then long else wide
            local p = dot(a, way)
            local d = dot(b, way) - p
            if abs(d) < 1e-9 then
                if abs(p) >= half then to = -1 end
            else
                local t0, t1 = (-half - p) / d, (half - p) / d
                from, to = max(from, min(t0, t1)), min(to, max(t0, t1))
            end
        end
        if from < to then return false end
    end
    return odd
end

local function best(corners, look)
    -- Along each side of the area, and across the way the pilot looks.
    local ways = { V(-look.y, look.x, 0) }
    for i, p in corners do
        local d = flat(corners[i % #corners + 1] - p)
        if #ways < 9 and size(d) > 10 then table.insert(ways, d / size(d)) end
    end
    local home = flat(field.home)
    for _, s in SIZES do
        local found, worth = nil, -math.huge
        local long, wide = s[1] + 3, s[2] + 3       -- with a little to spare
        for _, way in ways do
            local y = V(-way.y, way.x, 0)
            local x0, x1, y0, y1 = math.huge, -math.huge, math.huge, -math.huge
            for _, p in corners do
                local px, py = dot(p, way), dot(p, y)
                x0, x1, y0, y1 = min(x0, px), max(x1, px), min(y0, py), max(y1, py)
            end
            x0 += long; x1 -= long; y0 += wide; y1 -= wide      -- where its middle can be
            if x0 > x1 or y0 > y1 then continue end
            local nx, ny = clamp(math.ceil((x1 - x0) / 5), 2, 14), clamp(math.ceil((y1 - y0) / 5), 2, 14)
            for i = 0, nx do
                for j = 0, ny do
                    local c = way * (x0 + (x1 - x0) * i / nx) + y * (y0 + (y1 - y0) * j / ny)
                    -- best with the pilot outside of it, and it in front
                    local d = home - c
                    local clear = max(abs(dot(d, way)) - s[1], abs(dot(d, y)) - s[2])
                    local w = min(clear, BEFORE) * 3 - size(d) * 0.1 - dot(d, look) * 0.1
                    if w > worth and fits(corners, c, way, long - 0.01, wide - 0.01) then found, worth = { c = c, way = way, long = s[1], wide = s[2] }, w end
                end
            end
        end
        if found then return found end
    end
    return nil
end

-- The box for a game: low: metres of it over the ground at the least; over: its heights count from so far over the
-- ground. nil: there is no room for one.
function Room.find(low, over)
    local look = flat(drone.nose)
    look = if size(look) > 0.1 then look / size(look) else V(0, 1, 0)
    local box
    if field.bounded and field.area and #field.area > 2 then
        local corners = {}
        for i, p in field.area do corners[i] = flat(p) end
        box = best(corners, look)
    else
        for _, s in SIZES do
            local far = BEFORE + 2 * s[2]
            if math.sqrt(far * far + s[1] * s[1]) < field.radius - 3 then
                box = { c = flat(field.home) + look * (BEFORE + s[2]), way = V(-look.y, look.x, 0), long = s[1], wide = s[2] }
                break
            end
        end
    end
    if not box then return nil end
    local foot = field.home.z + field.ground(box.c + V(0, 0, field.home.z)) + over
    local bottom = max(low, field.floor + 1 - over)
    local top = min(34, field.home.z + field.top - 1 - foot)
    if top - bottom < LEAST then return nil end
    local way = box.way
    -- Its y is away from the pilot.
    if dot(V(-way.y, way.x, 0), box.c - flat(field.home)) < 0 then way = -way end
    return Flight.field(V(box.c.x, box.c.y, foot), way, box.long, box.wide, bottom, top)
end

return Room
