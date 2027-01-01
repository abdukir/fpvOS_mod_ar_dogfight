-- Dogfight: aircraft in the air with you. CHASE: stay behind one that flies its patterns, or catch the little wing that
-- will not be caught. RAID: waves of them come for a station, and you keep them off it.
-- (this file: one round after the other, and what is said of it. chase.luau and raid.luau have the rules, flight.luau and
-- crafts.luau how the aircraft fly, room.luau where; show.luau draws and noise.luau plays)
local Flight = require("flight")
local Crafts = require("crafts")
local Chase = require("chase")
local Raid = require("raid")
local Room = require("room")
local Show = require("show")
local Noise = require("noise")
local V, size = vector.create, vector.magnitude

local AGAIN = 8             -- seconds after a round: the next starts by itself
local FOOT = 7              -- the station's foot: so high over the ground

local mode = {}
local game, kind = nil, nil             -- the round that is on, and "chase" or "raid"; nil: there is no room for one
local craft, station = nil, nil
local foes = {}                         -- RAID: what is drawn of each, by its number
local over_at, result = 0, ""
local landing = nil                     -- the score and the result of the round before this one
local ticked, close_told, behind_t, low_told = 0, 0, 0, false

local function raiding() return settings.game == 1 end
local function chased() return Crafts.order[settings.plane + 1] end
-- Each game, each plane and each length of a round has a best of its own.
local function best_name() return if raiding() then "raid" else chased() .. " " .. settings.secs end

local function new_round()
    scene.clear()
    Show.start()
    Noise.stop()
    foes, craft, station, game = {}, nil, nil, nil
    ticked, close_told, behind_t, low_told = 99, -9, -9, false
    kind = if raiding() then "raid" else "chase"
    best.show(best_name())
    local box = Room.find(if raiding() then 4 else 6, if raiding() then FOOT else 0)
    if not box then return end
    if raiding() then
        game = Raid.new({ field = box, chance = rng.unit })
        station = Show.start_raid(box)
    else
        game = Chase.new({ craft = chased(), field = box, secs = settings.secs, chance = rng.unit })
        craft = Show.craft(chased(), game.pl, box.c, 2.6)
        craft.thing.target = true
    end
end

function mode.start()
    Noise.start()
    landing = nil
    new_round()
end
function mode.field_changed() if drone.flying then new_round() end end

-- Too far out of the box, or over it.
local function outside(f)
    local d = drone.pos - f.c
    return math.abs(vector.dot(d, f.x)) > f.long + 25 or math.abs(vector.dot(d, f.y)) > f.wide + 25 or d.z > f.high + 15
end

local function finish(words)
    over_at, result = time.now, words
    landing = { math.floor(game.score + 0.5), words }
    best.submit(landing[1], best_name())
end

-- What happened in the chase, and in the raid.
local CHASE = {
    start = function() Noise.say("start") end,
    lock = function() Noise.say("lock") end,
    lost = function() Noise.say("lost"); hud.flash("LOST IT", "bad", 1) end,
    level = function() if game.times > 1 then Noise.say("level"); hud.flash("X" .. game.times, "good", 1) end end,
    figure = function() Noise.say("figure"); hud.flash(game:figure(), "good", 2) end,
    spotted = function() Noise.say("spotted") end,
    close = function() Noise.say("close"); hud.flash("SO CLOSE", "good", 0.9) end,
    tag = function() Noise.say("tag", 0.8); hud.flash("TAGGED", "good", 1.6); hud.streaks(1.5) end,
    over = function()
        Noise.say("over", 0.8)
        finish(if game.runaway then string.format("%d TAG%s", game.tags, if game.tags == 1 then "" else "S") else string.format("ON ITS TAIL %.0f S", game.on_tail))
    end,
}
local RAID = {
    wave = function() Noise.say("wave", 0.8); hud.flash("WAVE " .. game.wave, "good") end,
    shot = function(e) Noise.say("shot", 0.3) end,
    foe_shot = function(e) Noise.at("foe_shot", e.p, 0.55) end,
    hit = function(e) Noise.at("hit", e.p, 0.6) end,
    hurt = function() Noise.say("hurt", 0.8) end,
    base_hit = function(e) Noise.at("base_hit", e.p, 0.7) end,
    bomb = function(e) Noise.at("bomb", e.p, 0.6) end,
    blast = function(e) Show.blast(e.p, 2 * e.size); Noise.at("blast", e.p, 0.9 + 0.1 * e.size) end,
    kill = function() Noise.say("kill"); hud.flash("+" .. game.kill_points, "good", 1) end,
    guns_down = function() Noise.say("guns_down", 0.8); hud.flash("GUNS DOWN", "bad", 1.5) end,
    guns_up = function() Noise.say("guns_up") end,
    over = function() Noise.say("base_lost", 0.9); hud.flash("STATION LOST", "bad", 2.5); finish(string.format("WAVE %d   %d DOWN", game.wave, game.kills)) end,
}

local quad = {}
function mode.update(dt)
    if not game then return end
    if game.over and time.now - over_at > AGAIN then new_round() if not game then return end end
    quad.p, quad.v, quad.look, quad.outside = drone.pos, drone.vel, drone.forward, outside(game.field)
    dt = math.min(dt, 0.25)
    game:update(quad, dt)
    local told = if kind == "raid" then RAID else CHASE
    for _, e in game.events do told[e.kind](e) end
    table.clear(game.events)
    local due = Noise.due()
    if kind == "chase" then
        Show.move(craft, game.pl, time.now)
        local t, color = craft.thing, hud.colors
        t.label = if game.over then nil else string.format("%.0f M", game.dist)
        t.label_tint = if game.runaway then (if game:safe() then color.quiet elseif game:dodging() then color.warn else color.next)
            elseif game.locked then color.next elseif game.lock > 0 then color.warn else color.text
        t.alpha = if game.runaway and game:safe() then 0.6 else 1
        if due then Noise.engine("craft", chased(), game.pl.p, game.pl.v, game.pl.push, 0.7) end
        local left = math.ceil(game:left())
        if not game.over and left <= 10 and left < ticked and left > 0 then Noise.say("tick", 0.5) end
        ticked = left
    else
        local worst = game:worst(quad)
        local seen = {}
        for _, e in game.foes do
            seen[e.id] = true
            local c = foes[e.id]
            if not c then c = Show.craft(e.model, e.pl, game.field.c, if e.role == "hunter" then 0 else 1.4); foes[e.id] = c end
            Show.move(c, e.pl, time.now)
            c.thing.tint = if game.t - e.hit_t < 0.07 then V(3, 3, 3) elseif e.falling then V(0.35, 0.3, 0.3) else V(1, 1, 1)
            c.thing.target = if e == worst then true elseif e.falling then false else "dot"
            if due then Noise.engine(e.id, e.model, e.pl.p, e.pl.v, e.pl.push, if e.role == "hunter" then 0.7 else 0.55) end
        end
        for id, c in foes do if not seen[id] then Show.gone(c); foes[id] = nil end end
        Show.shots(game.shots, game.bombs)
        Show.blasts(dt)
        Show.sight(Raid.SIGHT, if game.target then game.aim else nil, game:guns_down() or game.over)
        if station then
            station.tint = if game.t - game.base_hit_t < 0.1 then V(2.5, 1.2, 1) else V(1, 1, 1) * (0.45 + 0.55 * game.base / 100)
            if game.over then station:remove(); station = nil end
        end
        if due and station then Noise.engine("station", "station", game.field.c, V(0, 0, 0), game.base / 100, 0.4) end
        if game.hunted and time.now - behind_t > 2.5 then behind_t = time.now; Noise.say("behind") end
        if game.base < 30 ~= low_told then
            low_told = not low_told
            if low_told and not game.over then Noise.say("base_low", 0.8) end
        end
    end
    if due then Noise.done() end
end

function mode.show()
    if not game then
        hud.title("DOGFIGHT")
        hud.sub("THE PLAY AREA IS TOO SMALL OR TOO LOW FOR THIS", "warn")
        return
    end
    local score = math.floor(game.score + 0.5)
    if game.over then
        hud.title("SCORE " .. score)
        hud.sub(string.format("%s   BEST %d   STARTS AGAIN BY ITSELF", result, best.of(best_name()) or 0), "important")
        hud.bar(nil)
        return
    end
    if kind == "raid" then
        hud.title(if game.times > 1 then string.format("%d  X%d", score, game.times) else tostring(score))
        hud.bar(game.base / 100)
        if game.outside then hud.sub("TOO FAR OUT: FLY BACK TO THE STATION", "warn")
        elseif game:guns_down() then hud.sub("GUNS DOWN: GET AWAY", "warn")
        elseif game.hunted then hud.sub("ONE BEHIND YOU", "warn")
        elseif game.wave == 0 then hud.sub("KEEP THEM OFF THE STATION")
        elseif game:left() == 0 then hud.sub(string.format("WAVE %d CLEARED   STATION %.0f", game.wave, math.ceil(game.base)))
        else hud.sub(string.format("WAVE %d   %d LEFT   STATION %.0f   SHIELD %.0f", game.wave, game:left(), math.ceil(game.base), game.shield)) end
        return
    end
    local left = math.ceil(game:left())
    local clock = string.format("%d:%02d", left // 60, left % 60)
    if game.runaway then
        hud.title(string.format("%d   %d TAG%s", score, game.tags, if game.tags == 1 then "" else "S"))
        hud.bar(if game:safe() then nil else game.battery)
        hud.sub(if game.outside then "TOO FAR OUT: FLY BACK" else clock .. "   " .. (if game:safe() then "IT GETS AWAY: GO AFTER IT" elseif game.battery < 0.3 then "ITS BATTERY IS LOW" else "TOUCH IT"), if game.outside then "warn" else nil)
    else
        hud.title(if game.times > 1 then string.format("%d  X%d", score, game.times) else tostring(score))
        hud.bar(if game.locked then (if game.times == 5 then 1 else game.held % 5 / 5) else game.lock)
        if game.outside then hud.sub("TOO FAR OUT: FLY BACK", "warn")
        elseif game.dist < Chase.NEAR then hud.sub("TOO CLOSE", "warn")
        else hud.sub(string.format("%s   %s", clock, if game.locked then game:figure() else "GET BEHIND " .. game.craft.name)) end
    end
end

-- What is on its page, before take-off.
function mode.settings_changed()
    best.show(best_name())
    if raiding() then hud.ready("RAID", "TAKE OFF, THEN KEEP THEM OFF THE STATION: IT FIRES BY ITSELF")
    elseif chased() == "rascal" then hud.ready("RASCAL", "TAKE OFF, THEN TOUCH THE WING THAT RUNS AWAY")
    else hud.ready(Crafts[chased()].name, "TAKE OFF, THEN STAY BEHIND IT") end
end

function mode.land()
    if not game then return end
    local score = math.floor(game.score + 0.5)
    best.submit(score, best_name())
    local words = if kind == "raid" then string.format("WAVE %d   %d DOWN", game.wave, game.kills)
        elseif game.runaway then string.format("%d TAG%s", game.tags, if game.tags == 1 then "" else "S")
        else string.format("ON ITS TAIL %.0f S", game.on_tail)
    if score == 0 and landing then score, words = landing[1], landing[2] end       -- the next had only just begun
    hud.title("SCORE " .. score)
    hud.sub(string.format("%s   BEST %d", words, best.of(best_name()) or 0))
end

return mode
