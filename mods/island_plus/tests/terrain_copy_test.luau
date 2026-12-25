-- Filling water in, taking paths away, and copying and putting a copy: undo and redo, on made-up maps:
-- luau mods/island_plus/tests/terrain_copy_test.luau
local shapes = require("../features/terrain_shapes")
local tiles = require("../features/terrain_tiles")
local select = require("../features/terrain_select")
local edit = require("../features/terrain_edit")
local history = require("../features/terrain_history")

-- A catalog with numbers of our own
local NAMES = { "0A", "1A", "2A", "2B", "3A", "3B", "4A", "4B", "4C", "5A", "5B", "6A", "6B", "7A", "8A" }
local catalog, ids = { base = 0, river = {}, cliff = {}, roads = { { name = "Soil" }, { name = "Brick" } }, falls = {}, info = {} }, 0
catalog.info[0] = { kind = "land", shape = "8A", variations = 0 }
local function add(into, key, info)
    ids += 1
    into[key], catalog.info[ids] = ids, info
end
for _, shape in NAMES do
    add(catalog.river, shape, { kind = "river", shape = shape, variations = 0 })
    add(catalog.cliff, shape, { kind = "cliff", shape = shape, variations = 3 })
    for n, road in catalog.roads do
        add(road, shape, { kind = "road", road = n, shape = shape, variations = 0 })
    end
end
for upper = 0, 255 do
    for below = 0, 255 do
        local key = table.concat({ shapes.fallPattern(upper, below) }, "/")
        if not catalog.falls[key] then
            add(catalog.falls, key, { kind = "fall", variations = 0 })
        end
    end
end

local W, H = 40, 30
local function island()
    local pieces = { unit = {}, road = {}, level = {} }
    for i = 1, W * H do
        pieces.unit[i], pieces.road[i], pieces.level[i] = 0, 0, 0
    end
    local ground = { width = W, height = H, highest = 3, fixed = {}, busy = {}, loose = {} }
    for i = 1, W * H do
        local x, z = (i - 1) % W, (i - 1) // W
        ground.fixed[i] = (x < 2 or z < 2 or x >= W - 2 or z >= H - 2) or nil
    end
    return pieces, ground
end
local function put(pieces, changes, which)
    for _, change in changes do
        pieces.unit[change.i], pieces.road[change.i], pieces.level[change.i] = table.unpack(change[which])
    end
end
local function run(pieces, ground, ask, ...)
    local map = tiles.read(catalog, pieces)
    local after, touched, left = edit.apply(ground, map, ask(...))
    assert(after, "refused")
    local changes = assert(edit.diff(ground, catalog, pieces, map, after, touched))
    put(pieces, changes, "after")
    local now = tiles.read(catalog, pieces)
    for i, cell in after do
        assert(now[i] == cell, "the pieces are not what the map is")
    end
    return changes, left, after
end

-- ---- what the map is, cell by cell ----

local function snapshot(pieces)
    local map = tiles.read(catalog, pieces)
    local all = {}
    for i = 1, W * H do
        all[i] = map[i] or 0
    end
    return all
end

local function same(a, b)
    for i = 1, W * H do
        if a[i] ~= b[i] then
            return false, i
        end
    end
    return true
end

-- Do a batch, put it in the history as one step, then undo it and redo it: the map has to be exactly what it was
-- before the undo and after the redo
local function turn(pieces, ground, ask, ...)
    local before, steps = snapshot(pieces), history.new()
    local changes, left, after = run(pieces, ground, ask, ...)
    local done = snapshot(pieces)
    steps:push({ label = "step", undo = function() put(pieces, changes, "before") end, redo = function() put(pieces, changes, "after") end })
    local ok, where
    assert(steps:undo(), "not undone")
    ok, where = same(before, snapshot(pieces))
    assert(ok, "undo did not give the map back, at " .. tostring(where))
    assert(steps:redo(), "not redone")
    ok, where = same(done, snapshot(pieces))
    assert(ok, "redo did not give the map back, at " .. tostring(where))
    return after, left
end

-- ---- filling water in ----

-- Water where it is asked for, and nothing else
do
    local pieces, ground = island()
    local s = select.new(W, H)
    s:rect(10, 8, 20, 15, true)
    local map = tiles.read(catalog, pieces)
    local after, left = turn(pieces, ground, edit.water, s, map, true)
    for i in s.cells do
        assert(after[i] % 16 >= tiles.WATER, "not water where it was asked for")
        assert(not left[i], "left out for no reason")
    end
    for i = 1, W * H do
        if not s.cells[i] then
            assert(after[i] == map[i], "a cell outside the selection changed")
        end
    end
end

-- The map's edge: the coast is fixed, so the water stops before it and the cells beside it are left too
do
    local pieces, ground = island()
    local s = select.new(W, H)
    s:rect(0, 0, W - 1, H - 1, true)
    local after, left = turn(pieces, ground, edit.water, s, tiles.read(catalog, pieces), true)
    assert(left[1] == "fixed" and left[W * H] == "fixed", "the coast was not left out")
    assert(left[2 * W + 3] == "beside", "the cell beside the coast was not left out")
    assert(left[(H - 3) * W + 20] == "beside", "the cell beside the coast was not left out")
    for i in s.cells do
        if not left[i] then
            assert(after[i] % 16 >= tiles.WATER, "no water where it was asked for")
        end
    end
end

-- The map's edge with nothing fixed: the water goes right to the corner, and undo and redo it all
do
    local pieces, ground = island()
    ground.fixed = {}
    local s = select.new(W, H)
    s:rect(0, 0, 2, 2, true)
    local after, left = turn(pieces, ground, edit.water, s, tiles.read(catalog, pieces), true)
    for i in s.cells do
        assert(after[i] % 16 >= tiles.WATER and not left[i], "the water did not reach the corner")
    end
end

-- ---- taking paths away ----

-- A path laid, then taken away again over the same cells, and undone and redone
do
    local pieces, ground = island()
    local s = select.new(W, H)
    s:rect(8, 8, 16, 12, true)
    local map = tiles.read(catalog, pieces)
    run(pieces, ground, edit.path, s, map, 2)
    map = tiles.read(catalog, pieces)
    for i in s.cells do
        assert(tiles.road(map[i]) == 2, "the path is not there to take away")
    end
    local after, left = turn(pieces, ground, edit.path, s, map, 0)
    for i in s.cells do
        assert(tiles.road(after[i]) == 0, "the path is still there")
        assert(after[i] % 16 < tiles.WATER and after[i] % 8 == 0, "the ground was changed other than the path")
        assert(not left[i], "left out for no reason")
    end
    for i = 1, W * H do
        if not s.cells[i] then
            assert(after[i] == map[i], "a cell outside the selection changed")
        end
    end
end

-- The map's edge: the coast is fixed, so its paths stay, and every other path goes with the batch
do
    local pieces, ground = island()
    local s = select.new(W, H)
    s:rect(0, 0, W - 1, H - 1, true)
    run(pieces, ground, edit.path, s, tiles.read(catalog, pieces), 2)
    local map = tiles.read(catalog, pieces)
    local after, left = turn(pieces, ground, edit.path, s, map, 0)
    assert(left[1] == "fixed" and left[W * H] == "fixed", "the coast was not left out")
    assert(after[1] == map[1] and after[W * H] == map[W * H], "a cell on the coast changed")
    for i in s.cells do
        if not left[i] then
            assert(tiles.road(after[i]) == 0, "the path at " .. ((i - 1) % W) .. "," .. ((i - 1) // W) .. " is still there")
        end
    end
end

-- The map's edge with nothing fixed: the paths at the very corner go too
do
    local pieces, ground = island()
    ground.fixed = {}
    local s = select.new(W, H)
    s:rect(0, 0, 3, 3, true)
    run(pieces, ground, edit.path, s, tiles.read(catalog, pieces), 2)
    local map = tiles.read(catalog, pieces)
    local after, left = turn(pieces, ground, edit.path, s, map, 0)
    assert(not left[1] and not left[W * H - 1], "the corner was left out")
    assert(tiles.road(after[1]) == 0 and tiles.road(after[4 * W - 1]) == 0, "the path at the corner is still there")
end

-- ---- copying and putting a copy ----

-- A copy of a rectangle of path, put elsewhere: it lands cell for cell, and nothing else changes
do
    local pieces, ground = island()
    local s = select.new(W, H)
    s:rect(6, 6, 8, 7, true)
    run(pieces, ground, edit.path, s, tiles.read(catalog, pieces), 2)
    local map = tiles.read(catalog, pieces)
    local clip = edit.copy(s, map)
    assert(clip and clip.width == 3 and clip.height == 2 and clip.base == 0 and #clip.cells == 6, "the copy is not what was selected")
    local after = turn(pieces, ground, edit.paste, clip, ground, map, 20, 12)
    for i = 1, W * H do
        local x, z = (i - 1) % W, (i - 1) // W
        if x >= 20 and x < 23 and z >= 12 and z < 14 then
            assert(tiles.road(after[i]) == 2, "the copy did not land at " .. x .. "," .. z)
        else
            assert(after[i] == map[i], "a cell outside the copy changed")
        end
    end
end

-- A copy turned by a quarter: the copy of
--   X X X
--   X . .
-- put turned is
--   X X
--   . X
--   . X
do
    local pieces, ground = island()
    local s = select.new(W, H)
    s:rect(6, 6, 8, 6, true)
    s:put(s:index(6, 7), true)
    local map = tiles.read(catalog, pieces)
    run(pieces, ground, edit.path, s, map, 2)
    map = tiles.read(catalog, pieces)
    local turned = edit.turnCopy(edit.copy(s, map))
    assert(turned.width == 2 and turned.height == 3 and #turned.cells == 4, "the turned copy is not the copy turned")
    local after = turn(pieces, ground, edit.paste, turned, ground, map, 20, 12)
    local there = { ["20,12"] = true, ["21,12"] = true, ["21,13"] = true, ["21,14"] = true }
    for i = 1, W * H do
        local x, z = (i - 1) % W, (i - 1) // W
        if x >= 20 and x < 22 and z >= 12 and z < 15 then
            assert(tiles.road(after[i]) == (if there[x .. "," .. z] then 2 else 0), "the turned copy landed wrong at " .. x .. "," .. z)
        else
            assert(after[i] == map[i], "a cell outside the turned copy changed")
        end
    end
end

-- A copy that carries heights: what was high in the copy is high where it is put
do
    local pieces, ground = island()
    local s = select.new(W, H)
    s:rect(6, 6, 9, 7, true)
    local upper = select.new(W, H)
    upper:rect(6, 6, 9, 6, true)
    run(pieces, ground, edit.level, upper, tiles.read(catalog, pieces), 1)
    local map = tiles.read(catalog, pieces)
    local clip = edit.copy(s, map)
    assert(clip and clip.width == 4 and clip.height == 2 and clip.base == 0, "the copy of the ground is wrong")
    local after = turn(pieces, ground, edit.paste, clip, ground, map, 20, 12)
    for _, cell in clip.cells do
        local i = (12 + cell[2]) * W + 20 + cell[1] + 1
        assert(after[i] % 8 == cell[3], "the height of the copy did not land at " .. cell[1] .. "," .. cell[2])
    end
    for i = 1, W * H do
        local x, z = (i - 1) % W, (i - 1) // W
        if not (x >= 20 and x < 24 and z >= 12 and z < 14) then
            assert(after[i] == map[i], "a cell outside the copy changed")
        end
    end
end

-- The map's edge: a copy put so that it hangs over the south-east corner lands only what is on the map
do
    local pieces, ground = island()
    ground.fixed = {}
    local s = select.new(W, H)
    s:rect(0, 0, 3, 3, true)
    run(pieces, ground, edit.path, s, tiles.read(catalog, pieces), 2)
    local map = tiles.read(catalog, pieces)
    local clip = edit.copy(s, map)
    assert(clip.width == 4 and clip.height == 4 and #clip.cells == 16, "the copy at the corner is wrong")
    local after, landed, count = turn(pieces, ground, edit.paste, clip, ground, map, W - 2, H - 2), {}, 0
    for _, cell in clip.cells do
        local x, z = W - 2 + cell[1], H - 2 + cell[2]
        if x >= 0 and z >= 0 and x < W and z < H then
            local i = z * W + x + 1
            landed[i], count = true, count + 1
            assert(tiles.road(after[i]) == 2, "the copy hanging over the corner did not land at " .. x .. "," .. z)
        end
    end
    assert(count == 4, "the part of the copy over the corner that is on the map is " .. count .. " cells")
    for i = 1, W * H do
        if not landed[i] then
            assert(after[i] == map[i], "a cell outside the copy over the corner changed")
        end
    end
end

-- The map's edge: a copy put over the north-west corner, where the cells before it do not exist
do
    local pieces, ground = island()
    ground.fixed = {}
    local s = select.new(W, H)
    s:rect(4, 4, 7, 7, true)
    run(pieces, ground, edit.path, s, tiles.read(catalog, pieces), 2)
    local map = tiles.read(catalog, pieces)
    local clip = edit.copy(s, map)
    local after, count = turn(pieces, ground, edit.paste, clip, ground, map, -2, -1), 0
    for _, cell in clip.cells do
        local x, z = -2 + cell[1], -1 + cell[2]
        if x >= 0 and z >= 0 and x < W and z < H then
            count += 1
            assert(tiles.road(after[z * W + x + 1]) == 2, "the copy over the corner did not land at " .. x .. "," .. z)
        end
    end
    assert(count == 6, "the part of the copy over the corner that is on the map is " .. count .. " cells")
    for i = 1, W * H do
        local x, z = (i - 1) % W, (i - 1) // W
        if not (x < 2 and z < 3) then
            assert(after[i] == map[i], "a cell outside the copy over the corner changed")
        end
    end
end

-- ---- ground that is higher than the setting allows, and copies put on high ground ----

-- Raising leaves ground above the setting as it is, instead of digging it down to it
do
    local pieces, ground = island()
    for level = 1, 5 do
        for z = 5 + level, 25 - level do
            for x = 5 + level, 35 - level do
                pieces.level[z * W + x + 1] = level
            end
        end
    end
    local map = tiles.read(catalog, pieces)
    local s = select.new(W, H)
    s:rect(14, 13, 20, 16, true)
    for _, want in { edit.raise(s, map, 1), edit.level(s, map, 5) } do
        local after = assert(edit.apply(ground, map, want))
        for i = 1, W * H do
            assert(after[i] == map[i], "ground above the setting was changed")
        end
    end
end

-- A copy of a hill or of water stays what it is, however high the ground it is put on
do
    local _, ground = island()
    local clip = { width = 3, height = 1, x = 0, z = 0, base = 0, cells = { { 0, 0, 0 }, { 1, 0, 3 }, { 2, 0, tiles.WATER } } }
    local map = {}
    for i = 1, W * H do
        map[i] = 6
    end
    local want = edit.paste(clip, ground, map, 10, 10)
    local at = 10 * W + 10 + 1
    assert(want[at] == 6, "flat ground")
    assert(want[at + 1] == 7, "a hill past the highest level has to stop there, not turn into water")
    assert(want[at + 2] == 6 + tiles.WATER, "water has to stay water")
end

print("terrain copy: all good")