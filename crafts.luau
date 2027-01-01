-- The aircraft: how each flies, what it does, and what it is worth. Their shapes are in assets/, made by src/make_models.py.
local Flight = require("flight")
local frame = Flight.airframe
local V = vector.create

-- name, kind: as the pilot reads them. figures: its patterns, the easiest first. span: metres. smoke: its colour.
-- trails: where its smoke comes from (x to its right, y forward, z up). hits: shots it takes in a raid; points: for downing it.
--                                 stall cruise top  g   turn roll  lag   thrust bank
local Crafts = {
    sunny    = { name = "SUNNY",     kind = "RC TRAINER",   air = frame(6.5, 11, 17, 3.5, 1.7, 130, 0.16, 0.7, 60), figures = { "oval", "eight", "hills" },
        span = 2.04, smoke = V(1, 1, 1), trails = { V(0, -1, 0.06) }, hits = 5, points = 50 },
    bigmo    = { name = "BIG MO",    kind = "CARGO PLANE",  air = frame(6.0, 11, 16, 2.6, 1.5, 75, 0.22, 0.6, 50), figures = { "oval", "eight", "lazy" },
        span = 5.2, smoke = V(0.75, 0.95, 1), trails = { V(2.55, -0.1, 0.62), V(-2.55, -0.1, 0.62) }, hits = 20, points = 200 },
    brawler  = { name = "BRAWLER",   kind = "WARBIRD",      air = frame(7.5, 15, 25, 7, 2.2, 230, 0.10, 1.15), figures = { "eight", "lazy", "barrel", "loop" },
        span = 2.44, smoke = V(1, 0.72, 0.45), trails = { V(0, -1.12, 0.05) }, hits = 9, points = 100 },
    stiletto = { name = "STILETTO",  kind = "JET",          air = frame(8.5, 19, 30, 8, 3.2, 320, 0.08, 1.4), figures = { "oval", "hills", "barrel", "over" },
        span = 2.2, smoke = V(0.85, 0.9, 1), trails = { V(0, -1.15, 0.03) }, hits = 8, points = 150 },
    comet    = { name = "COMET",     kind = "STAR RACER",   air = frame(7.0, 18, 30, 8, 3.0, 360, 0.08, 1.6), figures = { "eight", "weave", "barrel", "over" },
        span = 2.17, smoke = V(0.35, 0.95, 1), trails = { V(0, -0.98, 0.02) }, hits = 9, points = 150 },
    nightray = { name = "NIGHT RAY", kind = "STAR GLIDER",  air = frame(6.5, 15, 26, 7, 2.4, 260, 0.10, 1.3), figures = { "lazy", "weave", "hills", "loop" },
        span = 2.92, smoke = V(1, 0.45, 0.85), trails = { V(1.4, 0.3, 0.2), V(-1.4, 0.3, 0.2) }, hits = 10, points = 150 },
    rascal   = { name = "RASCAL",    kind = "RUNAWAY WING", air = frame(6.5, 13, 23, 5.5, 2.0, 400, 0.07, 1.25), figures = { "eight" },
        span = 1.57, smoke = V(1, 0.65, 0.35), trails = { V(0.78, 0.07, 0.04), V(-0.78, 0.07, 0.04) }, hits = 6, points = 150 },
}
-- In the order of the option Plane.
Crafts.order = { "sunny", "bigmo", "brawler", "stiletto", "comet", "nightray", "rascal" }

return Crafts
