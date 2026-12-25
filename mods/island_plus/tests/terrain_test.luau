-- The terrain editor's grid, rules and history, on made-up maps: luau mods/island_plus/tests/terrain_test.luau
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

-- Every join has a shape that is joined just so
for mask = 0, 255 do
    local name, turns = shapes.of(mask)
    assert(shapes.mask(name, turns) == shapes.clean(mask))
end

-- 20 by 20 cells, one step: a hill with steps, undone and redone
do
    local pieces, ground = island()
    local before = table.clone(pieces.level)
    local s = select.new(W, H)
    s:rect(8, 5, 27, 24, true)
    assert(s.count == 400)
    local map = tiles.read(catalog, pieces)
    local changes, _, after = run(pieces, ground, edit.level, s, map, 3)
    assert(after[10 * W + 15] == 3 and after[5 * W + 9] == 1 and after[6 * W + 10] == 2)
    local steps = history.new()
    steps:push({ label = "Raise", undo = function() put(pieces, changes, "before") end, redo = function() put(pieces, changes, "after") end })
    local raised = table.clone(pieces.level)
    assert(steps:undo() and not steps:undo())
    for i, level in before do assert(pieces.level[i] == level and pieces.unit[i] == 0) end
    assert(steps:redo() and not steps:redo())
    for i, level in raised do assert(pieces.level[i] == level) end
end

-- People, buildings and the coast: not changed, nor is the ground under what stands there
do
    local pieces, ground = island()
    local person, item = 12 * W + 15, 12 * W + 21
    ground.fixed[person], ground.busy[item] = true, true
    local s = select.new(W, H)
    s:rect(0, 0, W - 1, H - 1, true)
    local _, left, after = run(pieces, ground, edit.raise, s, tiles.read(catalog, pieces), 1)
    assert(after[person] == 0 and left[person] == "fixed" and after[person + 1] == 0 and left[person + 1] == "beside")
    assert(after[item] == 0 and left[item] == "busy")
    assert(after[1] == 0 and after[20 * W + 20] == 1)
end

-- What grows goes up with the ground, but not onto an edge
do
    local pieces, ground = island()
    local inside, rim = 12 * W + 15, 10 * W + 15
    ground.loose[inside], ground.loose[rim] = true, true
    local s = select.new(W, H)
    s:rect(8, 10, 24, 20, true)
    local _, left, after = run(pieces, ground, edit.raise, s, tiles.read(catalog, pieces), 1)
    assert(after[inside] == 1 and after[rim] == 0 and left[rim] == "busy" and not left[inside])
end

-- Nobody is shut in: not by a cliff around them, nor by water
do
    local pieces, ground = island()
    local person = 12 * W + 15
    for x = 14, 16 do for z = 11, 13 do ground.fixed[z * W + x] = true end end
    local map, s = tiles.read(catalog, pieces), select.new(W, H)
    s:rect(5, 5, 25, 25, true)
    for _, want in { edit.raise(s, map, 1), edit.water(s, map, true) } do
        assert(edit.traps(ground, map, assert((edit.apply(ground, map, want))), { person }))
    end
    s:rect(15, 5, 25, 25, false)
    assert(not edit.traps(ground, map, assert((edit.apply(ground, map, edit.raise(s, map, 1)))), { person }))
end

-- Water over an edge falls; on a corner it is left out
do
    local pieces, ground = island()
    local s = select.new(W, H)
    s:rect(10, 8, 20, 15, true)
    run(pieces, ground, edit.level, s, tiles.read(catalog, pieces), 1)
    s:clear()
    s:rect(14, 12, 16, 19, true)
    run(pieces, ground, edit.water, s, tiles.read(catalog, pieces), true)
    assert(catalog.info[pieces.unit[15 * W + 16] % 65536].kind == "fall")
    s:clear()
    s:put(s:index(20, 15), true)
    local _, left = run(pieces, ground, edit.water, s, tiles.read(catalog, pieces), true)
    assert(left[s:index(20, 15)] == "water")
end

-- A path, copied, turned and put elsewhere
do
    local pieces, ground = island()
    local s = select.new(W, H)
    s:rect(5, 5, 9, 5, true)
    run(pieces, ground, edit.path, s, tiles.read(catalog, pieces), 2)
    local map = tiles.read(catalog, pieces)
    local clip = edit.turnCopy(edit.copy(s, map))
    assert(clip.width == 1 and clip.height == 5)
    local _, _, after = run(pieces, ground, edit.paste, clip, ground, map, 20, 10)
    for z = 10, 14 do assert(tiles.road(after[z * W + 21]) == 2) end
end

-- The history: a limit, a jump, and what was undone is gone after a new step
do
    local steps, value = history.new(20), 0
    for n = 1, 25 do
        value += 1
        steps:push({ label = tostring(n), undo = function() value -= 1 end, redo = function() value += 1 end })
    end
    assert(#steps.steps == 20 and steps:jump(5) and value == 10 and steps:jump(20) and value == 25)
    steps:jump(18)
    steps:push({ label = "new", undo = function() end, redo = function() end })
    assert(#steps.steps == 19 and steps.done == 19 and steps.steps[19].label == "new")
end

-- Selecting: a brush without gaps, a fill that stays inside
do
    local s = select.new(W, H)
    s:line(2, 2, 20, 9, 1, true)
    assert(s.count >= 19)
    s:clear()
    s:fill(3, 3, function(i) local x, z = s:at(i) return x < 5 and z < 6 end, true)
    assert(s.count == 30)
end

-- The map and the pieces on it, to say whether undo and redo gave back exactly the same one
local function snapshot(pieces)
    local map, snap = tiles.read(catalog, pieces), {}
    for i, cell in map do
        snap[i] = { cell, pieces.unit[i], pieces.road[i], pieces.level[i] }
    end
    return snap
end
local function isSame(before, pieces)
    local now = snapshot(pieces)
    for i, was in before do
        local cell = now[i]
        assert(cell and cell[1] == was[1] and cell[2] == was[2] and cell[3] == was[3] and cell[4] == was[4], "cell " .. i .. " is not as it was")
    end
end

-- Lower: one level down where the ground allows, and the ground around it as it was
do
    local pieces, ground = island()
    local s = select.new(W, H)
    s:rect(10, 8, 20, 18, true)
    run(pieces, ground, edit.level, s, tiles.read(catalog, pieces), 2) -- a plateau, with a step at its edge
    local was = table.clone(pieces.level)
    local _, _, after = run(pieces, ground, edit.raise, s, tiles.read(catalog, pieces), -1)
    for i in s.cells do
        assert(after[i] % 8 == was[i] - 1 and pieces.level[i] == was[i] - 1, "not one level down")
    end
    assert(pieces.level[13 * W + 10] == 0 and pieces.level[19 * W + 16] == 0) -- the ground around it is as it was
end

-- Lower at the edge of the map: the coast keeps its ground, and so does the ground beside it
do
    local pieces, ground = island()
    local s = select.new(W, H)
    s:rect(0, 6, 5, 12, true)
    run(pieces, ground, edit.level, s, tiles.read(catalog, pieces), 1) -- one level, and no more where the coast is near
    local _, left, after = run(pieces, ground, edit.raise, s, tiles.read(catalog, pieces), -1)
    for z = 6, 12 do
        local row = z * W
        assert(after[row + 1] == 0 and after[row + 2] == 0, "the coast moved")
        assert(left[row + 1] == "fixed" and left[row + 2] == "fixed")
        assert(after[row + 3] == 0 and left[row + 3] == nil, "the ground beside the coast was asked for")
        assert(after[row + 4] == 0 and after[row + 5] == 0 and after[row + 6] == 0, "not one level down")
    end
end

-- Lower, undone and redone: the same map again
do
    local pieces, ground = island()
    local s = select.new(W, H)
    s:rect(10, 8, 20, 18, true)
    run(pieces, ground, edit.level, s, tiles.read(catalog, pieces), 2)
    s:clear()
    s:rect(12, 10, 16, 14, true)
    local before = snapshot(pieces)
    local changes = run(pieces, ground, edit.raise, s, tiles.read(catalog, pieces), -1)
    local lowered = snapshot(pieces)
    local steps = history.new()
    steps:push({ label = "Lower", undo = function() put(pieces, changes, "before") end, redo = function() put(pieces, changes, "after") end })
    assert(steps:undo())
    isSame(before, pieces)
    assert(steps:redo() and not steps:redo())
    isSame(lowered, pieces)
end

-- As high as the cursor: all of what is selected at the level under the cursor, and the steps around it as they were
do
    local pieces, ground = island()
    local s = select.new(W, H)
    s:rect(10, 8, 20, 18, true)
    run(pieces, ground, edit.level, s, tiles.read(catalog, pieces), 3) -- a hill with steps: one, two, then three
    s:clear()
    s:rect(12, 10, 16, 14, true)
    local _, _, after = run(pieces, ground, edit.level, s, tiles.read(catalog, pieces), 2)
    for i in s.cells do
        assert(after[i] % 8 == 2 and pieces.level[i] == 2, "not as high as the cursor")
    end
    assert(pieces.level[8 * W + 15] == 1 and pieces.level[9 * W + 15] == 2 and pieces.level[12 * W + 19] == 3)
end

-- As high as the cursor at the edge of the map: the coast and the ground beside it keep theirs
do
    local pieces, ground = island()
    local map, s = tiles.read(catalog, pieces), select.new(W, H)
    s:rect(0, 6, 5, 12, true)
    run(pieces, ground, edit.level, s, map, 2) -- one and two, for the ground beside the coast holds the rest at none
    local _, left, after = run(pieces, ground, edit.level, s, tiles.read(catalog, pieces), 1)
    for z = 6, 12 do
        local row = z * W
        assert(after[row + 1] == 0 and after[row + 2] == 0 and after[row + 3] == 0, "the coast moved")
        assert(left[row + 1] == "fixed" and left[row + 2] == "fixed" and left[row + 3] == "beside")
        assert(after[row + 4] == 1 and after[row + 5] == 1 and after[row + 6] == 1, "not as high as the cursor")
    end
end

-- As high as the cursor, undone and redone: the same map again
do
    local pieces, ground = island()
    local s = select.new(W, H)
    s:rect(10, 8, 20, 18, true)
    run(pieces, ground, edit.level, s, tiles.read(catalog, pieces), 3)
    s:clear()
    s:rect(12, 10, 16, 14, true)
    local before = snapshot(pieces)
    local changes = run(pieces, ground, edit.level, s, tiles.read(catalog, pieces), 2)
    local levelled = snapshot(pieces)
    local steps = history.new()
    steps:push({ label = "Level 2", undo = function() put(pieces, changes, "before") end, redo = function() put(pieces, changes, "after") end })
    assert(steps:undo())
    isSame(before, pieces)
    assert(steps:redo() and not steps:redo())
    isSame(levelled, pieces)
end

-- Clear to flat land: no water, no path, and as high as the lowest cell that was selected
do
    local pieces, ground = island()
    local s = select.new(W, H)
    s:rect(10, 8, 20, 18, true)
    run(pieces, ground, edit.level, s, tiles.read(catalog, pieces), 2) -- a hill with a step at its edge: one, then two
    s:clear()
    s:rect(13, 11, 16, 13, true)
    local _, _, pond = run(pieces, ground, edit.water, s, tiles.read(catalog, pieces), true)
    assert(tiles.isWater(pond[12 * W + 15]) and tiles.level(pond[12 * W + 15]) == 2)
    s:clear()
    s:rect(12, 15, 18, 15, true)
    local _, _, pathed = run(pieces, ground, edit.path, s, tiles.read(catalog, pieces), 2)
    assert(tiles.road(pathed[15 * W + 15]) == 2)
    s:clear()
    s:rect(10, 8, 20, 18, true)
    local _, _, after = run(pieces, ground, edit.clear, s, tiles.read(catalog, pieces))
    for i in s.cells do
        assert(tiles.level(after[i]) == 1 and not tiles.isWater(after[i]) and tiles.road(after[i]) == 0, "not flat land")
        assert(pieces.level[i] == 1, "not as high as the lowest cell that was selected")
    end
    assert(pieces.level[7 * W + 15] == 0) -- the ground around it is as it was
end

-- Clear to flat land at the edge of the map: the coast keeps its ground, and the water and the path go
do
    local pieces, ground = island()
    local s = select.new(W, H)
    s:rect(0, 6, 5, 12, true)
    run(pieces, ground, edit.level, s, tiles.read(catalog, pieces), 1) -- one level where the ground allows, and none by the coast
    s:clear()
    s:rect(4, 7, 4, 11, true)
    local _, _, pond = run(pieces, ground, edit.water, s, tiles.read(catalog, pieces), true)
    assert(tiles.isWater(pond[8 * W + 5]))
    s:clear()
    s:rect(3, 7, 3, 11, true)
    local _, _, pathed = run(pieces, ground, edit.path, s, tiles.read(catalog, pieces), 2)
    assert(tiles.road(pathed[8 * W + 4]) == 2)
    s:clear()
    s:rect(0, 6, 5, 12, true)
    local _, left, after = run(pieces, ground, edit.clear, s, tiles.read(catalog, pieces))
    for z = 6, 12 do
        local row = z * W
        assert(after[row + 1] == 0 and after[row + 2] == 0 and after[row + 3] == 0, "the coast moved")
        assert(left[row + 1] == "fixed" and left[row + 2] == "fixed")
        assert(after[row + 4] == 0 and after[row + 5] == 0 and after[row + 6] == 0, "not flat land")
        assert(not tiles.isWater(after[row + 5]) and tiles.road(after[row + 4]) == 0, "the water or the path stayed")
    end
end

-- Clear to flat land, undone and redone: the same map again
do
    local pieces, ground = island()
    local s = select.new(W, H)
    s:rect(10, 8, 20, 18, true)
    run(pieces, ground, edit.level, s, tiles.read(catalog, pieces), 2)
    s:clear()
    s:rect(12, 10, 16, 14, true)
    run(pieces, ground, edit.water, s, tiles.read(catalog, pieces), true)
    s:clear()
    s:rect(10, 8, 20, 18, true) -- the pond and the ground around it, so the lowest cell is the one at the edge
    local before = snapshot(pieces)
    local changes, _, after = run(pieces, ground, edit.clear, s, tiles.read(catalog, pieces))
    assert(not tiles.isWater(after[11 * W + 14]) and tiles.level(after[11 * W + 14]) == 1, "the water stayed")
    local cleared = snapshot(pieces)
    local steps = history.new()
    steps:push({ label = "Clear", undo = function() put(pieces, changes, "before") end, redo = function() put(pieces, changes, "after") end })
    assert(steps:undo())
    isSame(before, pieces)
    assert(steps:redo() and not steps:redo())
    isSame(cleared, pieces)
end

print("terrain: all good")
