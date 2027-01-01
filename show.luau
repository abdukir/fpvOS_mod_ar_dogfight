-- What the pilot sees: the aircraft and their smoke, shots, blasts, the station and the sight.
local Flight = require("flight")
local Crafts = require("crafts")
local V, dot, cross, size = vector.create, vector.dot, vector.cross, vector.magnitude
local min, max, clamp, deg = math.min, math.max, math.clamp, math.deg
local UP = V(0, 0, 1)

local Show = {}

local models = {}
for name in Crafts do if name ~= "order" then models[name] = assets.model("assets/" .. name .. ".glb") end end
local station_model = assets.model("assets/station.glb")
local blast_model, flash_model = assets.model("assets/blast.glb"), assets.model("assets/flash.glb")
local shot_model, foe_shot_model, bomb_model = assets.model("assets/shot.glb"), assets.model("assets/foe_shot.glb"), assets.model("assets/bomb.glb")
local sight_model, mark_model = assets.model("assets/sight.glb"), assets.model("assets/mark.glb")

-- ---- Smoke: ribbons that always turn their flat side to the pilot. They are made once and changed in flight.
local POINTS, RIBBONS = 24, 6
local faces = {}
for i = 0, POINTS - 2 do for _, k in { 1, 2, 4, 1, 4, 3 } do table.insert(faces, 2 * i + k) end end
local ribbons = {}
for r = 1, RIBBONS do
    local corners = {}
    for i = 1, POINTS do corners[2 * i - 1], corners[2 * i] = V(0, i, 0), V(0.1, i, 0) end
    ribbons[r] = { mesh = assets.mesh(corners, faces, { unlit = true }) }
end

-- One to draw a trail with, if there is one left. secs: how long its smoke lasts.
local function take_ribbon(anchor, tint, secs, wide)
    for _, r in ribbons do
        if r.used then continue end
        r.used, r.anchor, r.secs, r.wide, r.at, r.next = true, anchor, secs, wide, {}, 0
        r.thing = scene.add(r.mesh, { place = { at = anchor }, alpha = 0, tint = tint, solid = false })
        return r
    end
    return nil
end
local function drop_ribbon(r) r.used = false; r.thing:remove(); r.thing = nil end
local function draw_ribbon(r, now, head, eye)
    local at, n = r.at, POINTS - 1
    if now >= r.next then
        r.next = now + r.secs / n
        table.insert(at, 1, { head, now })
        if #at > n then at[n + 1] = nil end
    end
    if #at < 3 then return end
    local corners, last = table.create(2 * POINTS), head
    for i = 0, n do
        local q = if i == 0 then nil else at[min(i, #at)]
        local p = if q then q[1] else head
        local age = if q then (now - q[2]) / r.secs else 0
        local along = if i == 0 then head - at[2][1] else last - p
        local side = cross(along, p - eye)
        local l = size(side)
        -- thinner to its end, and where it passes the pilot: what is beside the lens would end in a hard edge
        local w = r.wide * (0.35 + age) * max(0, 1 - age * age * age) * clamp((size(p - eye) - 2) / 7, 0, 1)
        side = if l > 1e-6 then side * (w / l) else V(w, 0, 0)
        corners[2 * i + 1], corners[2 * i + 2] = p - side - r.anchor, p + side - r.anchor
        if size(along) > 0.05 then last = p end
    end
    r.mesh:change(corners)
    r.thing.alpha = 0.42 * clamp((size(head - eye) - 1) / 4, 0.15, 1)
end

-- ---- Aircraft
local function turned(f, u)                 -- facing, pitch, roll of what points along f with its upper side towards u
    local across = math.sqrt(f.x * f.x + f.y * f.y)
    local facing = if across > 1e-6 then math.atan2(f.x, f.y) else 0
    local right = V(math.cos(facing), -math.sin(facing), 0)
    return deg(facing), deg(math.atan2(f.z, across)), deg(math.atan2(dot(u, right), dot(u, cross(right, f))))
end

-- One in the air. secs: its smoke; 0: none.
function Show.craft(name, pl, anchor, secs)
    local craft = Crafts[name]
    local c = { craft = craft, thing = scene.add(models[name], { place = { at = pl.p }, solid = false }), smoke = {} }
    if secs > 0 then
        for i, from in craft.trails do
            if i > 2 then break end
            local r = take_ribbon(anchor, craft.smoke, secs, if craft.span > 3 then 0.22 else 0.13)
            if r then table.insert(c.smoke, { r, from }) end
        end
    end
    return c
end
function Show.move(c, pl, now)
    local nose, up = Flight.pose(pl, c.craft.air)
    local t = c.thing
    t.pos = pl.p
    t.facing, t.pitch, t.roll = turned(nose, up)
    local right = cross(nose, up)
    for _, s in c.smoke do
        local from = s[2]
        draw_ribbon(s[1], now, pl.p + right * from.x + nose * from.y + up * from.z, drone.pos)
    end
end
function Show.gone(c)
    c.thing:remove()
    for _, s in c.smoke do drop_ribbon(s[1]) end
end

-- ---- Shots, bombs, blasts: crowds
local SHOTS, BLASTS = 40, 20
local shots, foe_shots, bombs, blasts, flashes, sight, mark
local going = {}

function Show.start()                       -- the scene is empty
    for _, r in ribbons do r.used, r.thing = false, nil end
    going, shots, sight = {}, nil, nil
end
function Show.start_raid(field_)
    shots, foe_shots = scene.many(shot_model, SHOTS), scene.many(foe_shot_model, SHOTS)
    bombs = scene.many(bomb_model, 12)
    blasts, flashes = scene.many(blast_model, BLASTS), scene.many(flash_model, BLASTS)
    sight = scene.add(sight_model, { place = { at = view.at(0.5, 0.5, 3) }, in_view = true, solid = false, alpha = 0.6 })
    mark = scene.add(mark_model, { place = { at = field_.c }, faces_you = true, solid = false, alpha = 0 })
    return scene.add(station_model, { place = { at = field_.c }, solid = false })
end

local function lay(crowd, n, i, s)          -- shot i of a crowd, along its way
    local f = s.v / size(s.v)
    crowd:put(i, s.p, deg(math.atan2(f.x, f.y)), n, deg(math.asin(clamp(f.z, -1, 1))))
end
function Show.shots(list, falling)
    local mine, foes = 0, 0
    for _, s in list do
        if s.mine and mine < SHOTS then mine += 1; lay(shots, 3.5, mine, s) elseif not s.mine and foes < SHOTS then foes += 1; lay(foe_shots, 3, foes, s) end
    end
    for i = mine + 1, Show.mine or 0 do shots:hide(i) end
    for i = foes + 1, Show.foes or 0 do foe_shots:hide(i) end
    Show.mine, Show.foes = mine, foes
    local n = min(12, #falling)
    for i = 1, n do lay(bombs, 0.9, i, falling[i]) end
    for i = n + 1, Show.bombs or 0 do bombs:hide(i) end
    Show.bombs = n
end

-- A blast so many metres across.
function Show.blast(p, across)
    for i = 1, BLASTS do
        if not going[i] then going[i] = { p = p, size = across, age = 0 } return end
    end
end
function Show.blasts(dt)
    local eye = drone.pos
    for i, b in going do
        b.age += dt
        local k = b.age / (0.55 + 0.05 * b.size)
        if k >= 1 then
            going[i] = nil
            blasts:hide(i); flashes:hide(i)
            continue
        end
        local grown = 1 - (1 - k) ^ 3
        local clear = clamp((size(b.p - eye) - b.size) / 8, 0, 1)        -- close to the lens it is thin: the pilot has to see
        blasts:put(i, b.p, 40 * i, max(0.1, b.size * (0.4 + 1.1 * grown)))
        blasts:paint(i, V(1.6 - 1.2 * k, 1.3 - 1.2 * k, 1 - 0.9 * k), (1 - k) * 0.9 * clear)
        if k < 0.35 and clear > 0.5 then flashes:put(i, b.p, 0, max(0.1, b.size * 0.75 * (1 - k / 0.35))) else flashes:hide(i) end
    end
end

-- The sight, so many degrees from its middle to its edge; where to point for the one in it.
function Show.sight(degrees, at, down)
    local color = hud.colors
    sight.pos = view.at(0.5, 0.5, 3)
    sight.size = 2 * 3 * math.tan(math.rad(degrees))
    sight.tint = if down then color.warn elseif at then color.next else color.text
    sight.alpha = if down then 0.35 elseif at then 0.95 else 0.55
    mark.alpha = if at and not down then 1 else 0
    if at then
        mark.pos = at
        mark.size = clamp(size(at - drone.pos) * 0.075, 0.3, 4)
        mark.tint = color.next
    end
end

return Show
