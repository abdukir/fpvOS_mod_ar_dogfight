-- What the pilot hears: engines from where the aircraft are, and everything that happens. (sounds.json, made by src/make_sounds.py)
local V, dot, size = vector.create, vector.dot, vector.magnitude
local clamp, max = math.clamp, math.max

local Noise = {}
local engines = {}      -- by who it is: what plays
local next_t = 0

function Noise.start() engines = {}; next_t = 0 end     -- (what goes round ends on landing)
function Noise.stop() for _, e in engines do e.loop:stop(0.4) end; engines = {} end

-- How loud it is from there, and from which side. By the distance, not as far off as it really would be.
local function ear(p, loud)
    local d = p - drone.pos
    local n = max(1, size(d))
    return loud * (5 / (5 + n)) ^ 0.9 * (if dot(d, drone.forward) < 0 then 0.8 else 1), clamp(dot(d, drone.right) / n * 0.8, -1, 1)
end

-- Once in each picture: true when the engines are to be told.
function Noise.due()
    if time.now < next_t then return false end
    next_t = time.now + 0.05
    for _, e in engines do e.heard = false end
    return true
end
-- name: its sound; p, v: where it is and how it moves; load: 0 to 1; loud
function Noise.engine(id, name, p, v, load, loud)
    local volume, pan = ear(p, loud)
    local d = p - drone.pos
    local away = dot(v - drone.vel, d) / max(1, size(d))
    local pitch = clamp(12 * math.log(343 / (343 + clamp(away, -60, 60)), 2) + 5 * (load - 0.5), -12, 12)
    local e = engines[id]
    if not e then
        e = { loop = sound.play(name, { loop = true, volume = volume * 0.3, pan = pan, pitch = pitch }) }
        engines[id] = e
    end
    e.heard = true
    e.loop.volume, e.loop.pan, e.loop.pitch = volume, pan, pitch
end
function Noise.done()                                   -- those not told of are gone
    for id, e in engines do
        if not e.heard then e.loop:stop(0.25); engines[id] = nil end
    end
end

function Noise.at(name, p, loud)
    local volume, pan = ear(p, loud)
    if volume > 0.02 then sound.play(name, { volume = volume, pan = pan, pitch = rng.range(-1, 1) }) end
end
function Noise.say(name, loud) sound.play(name, { volume = loud or 0.6 }) end

return Noise
