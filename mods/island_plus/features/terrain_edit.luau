-- Changes to many cells of the terrain at once, kept within the game's rules. Pure: it works on a copy and says what changed.
--
-- Maps and pieces are as in terrain_tiles.luau. The rules, as every map the game starts with keeps them:
--   - a cell is at most one level above or below each of the 8 around it
--   - water is on flat ground, or falls straight over an edge, one level down
-- What a batch asks for is brought within them: a hill gets steps, water that could not stay is left out.
--
-- ground: { width, height, highest = 3, fixed = { i -> true }, busy = { i -> true }, loose = { i -> true } }
--   fixed: the coast, buildings, bridges, people. Not changed, nor the ground beside them
--   busy: furniture or a design is there. The ground under it stays, and does not become an edge
--   loose: something else stands there, a tree or a flower, which goes up and down with the ground, but not onto an edge
local shapes = require("./terrain_shapes")
local tiles = require("./terrain_tiles")

local edit = {}

local WATER, ROAD = tiles.WATER, tiles.ROAD

local function neighbours(ground, i, f)
    local width, height = ground.width, ground.height
    local x, z = (i - 1) % width, (i - 1) // width
    for _, way in shapes.DIRECTIONS do
        local nx, nz = x + way[1], z + way[2]
        if nx >= 0 and nz >= 0 and nx < width and nz < height then
            f(nz * width + nx + 1)
        end
    end
end

local function isBeside(ground, set, i)
    local found = set[i] == true
    neighbours(ground, i, function(n)
        found = found or set[n] == true
    end)
    return found
end

-- Moves the levels that are too far from those around them, those above down (by = -1) or those below up (1)
local function settle(ground, levels, changed, by)
    local queue = {}
    for i in changed do
        table.insert(queue, i)
    end
    while #queue > 0 do
        local i = table.remove(queue)
        local limit = levels[i]
        neighbours(ground, i, function(n)
            limit = if by < 0 then math.min(limit, levels[n] + 1) else math.max(limit, levels[n] - 1)
        end)
        if limit ~= levels[i] then
            levels[i] = limit
            neighbours(ground, i, function(n)
                if changed[n] then
                    table.insert(queue, n)
                end
            end)
        end
    end
end

-- Whether water can be on a cell: flat, or a straight edge whose water beside it falls the same way
local function waterFits(ground, map, i)
    local width, height = ground.width, ground.height
    local lower = tiles.lower(map, width, height, i)
    if lower == 0 then
        return true
    end
    local turns = shapes.fallOf(lower)
    if not turns then
        return false
    end
    local x, z = (i - 1) % width, (i - 1) // width
    local dx, dz = if turns % 2 == 0 then 1 else 0, if turns % 2 == 0 then 0 else 1 -- along the edge
    for _, side in { -1, 1 } do
        local nx, nz = x + dx * side, z + dz * side
        if nx >= 0 and nz >= 0 and nx < width and nz < height then
            local n = nz * width + nx + 1
            if map[n] % 16 >= WATER and map[n] % 8 == map[i] % 8
                and shapes.fallOf(tiles.lower(map, width, height, n)) ~= turns then
                return false
            end
        end
    end
    return true
end
edit.waterFits = waterFits

local function attempt(ground, map, want, frozen, left)
    local highest = ground.highest or 3
    local levels, first, up, down = {}, {}, {}, {}
    for i, cell in map do
        levels[i] = cell % 8
    end
    -- What may change, by the kind of change
    local function leave(i, why)
        left[i] = left[i] or why
    end
    for i, cell in want do
        local level = math.clamp(cell % 8, 0, math.max(highest, levels[i])) -- what is higher already is not dug down
        if ground.fixed[i] then
            leave(i, "fixed")
        elseif level ~= levels[i] and not frozen[i] then
            if ground.busy[i] then
                leave(i, "busy")
            elseif isBeside(ground, ground.fixed, i) then
                leave(i, "beside")
            elseif level > levels[i] then
                up[i] = level
            else
                down[i] = level
            end
        end
    end
    for i, level in up do
        first[i] = true
        levels[i] = level
    end
    settle(ground, levels, first, -1)
    first = {}
    for i, level in down do
        neighbours(ground, i, function(n) -- what stands beside it does not get an edge
            if ground.busy[n] or ground.loose[n] and not down[n] then
                level = math.max(level, math.min(levels[n], levels[i]))
            end
        end)
        if level < levels[i] then
            first[i] = true
            levels[i] = level
        end
    end
    settle(ground, levels, first, 1)

    local isAgain = false
    for i in want do
        if ground.loose[i] and levels[i] ~= map[i] % 8 then
            local onEdge = false
            neighbours(ground, i, function(n)
                onEdge = onEdge or levels[n] < levels[i]
            end)
            if onEdge then
                frozen[i], isAgain = true, true
                leave(i, "busy")
            end
        end
    end
    if isAgain then
        return nil, true
    end

    local after, touched = table.clone(map), {}
    for i, cell in want do
        if not ground.fixed[i] then
            local water, had = cell % 16 >= WATER, map[i] % 16 >= WATER
            if water ~= had then
                if ground.busy[i] or ground.loose[i] then
                    leave(i, "busy")
                    water = had
                elseif isBeside(ground, ground.fixed, i) then
                    leave(i, "beside")
                    water = had
                end
            end
            after[i] = tiles.cell(levels[i], water, if water then 0 else cell // ROAD)
            if after[i] ~= map[i] then
                touched[i] = true
                neighbours(ground, i, function(n)
                    touched[n] = true
                end)
            end
        end
    end

    -- Water that no longer fits: what the batch made or moved goes; for what it did not, the ground beside it stays
    local again = true
    while again do
        again = false
        for i in touched do
            if after[i] % 16 >= WATER and not waterFits(ground, after, i) and (after[i] ~= map[i] or waterFits(ground, map, i)) then
                if want[i] and not ground.fixed[i] and not ground.busy[i] then
                    after[i] -= WATER
                    leave(i, "water")
                    neighbours(ground, i, function(n)
                        touched[n] = true
                    end)
                    again = true
                    break
                end
                local freed = false
                neighbours(ground, i, function(n)
                    if after[n] % 8 ~= map[n] % 8 and not frozen[n] then
                        frozen[n], freed = true, true
                        leave(n, "water")
                    end
                end)
                return nil, freed
            end
        end
    end
    return after, touched
end

-- What a batch makes of a map. want: { i -> cell }. The new map, the cells whose piece may be another, and what was left as it
-- was ({ i -> "fixed", "beside", "busy" or "water" }); nil when nothing of it can be done
function edit.apply(ground, map, want)
    local frozen, left = {}, {}
    for _ = 1, 200 do
        local after, touched = attempt(ground, map, want, frozen, left)
        if after then
            return after, touched, left
        elseif not touched then
            break
        end
    end
    return nil, nil, left
end

-- The cells that get other pieces, { i, unit, road, level } before and after, or nil and why
function edit.diff(ground, catalog, pieces, map, after, touched)
    local changes = {}
    for i in touched do
        local wasUnit, wasRoad, wasLevel = pieces.unit[i], pieces.road[i], pieces.level[i]
        if not ground.fixed[i] or map[i] ~= after[i] then
            local unit, road = tiles.piecesOf(catalog, after, ground.width, ground.height, i, wasUnit, wasRoad)
            if not unit then
                if after[i] ~= map[i] then
                    return nil, road
                end
                unit, road = wasUnit, wasRoad -- the game's own maps have falls on corners, which are not made here
            end
            if unit ~= wasUnit or road ~= wasRoad or after[i] % 8 ~= wasLevel then
                table.insert(changes, { i = i, before = { wasUnit, wasRoad, wasLevel }, after = { unit, road, after[i] % 8 } })
            end
        end
    end
    table.sort(changes, function(a, b)
        return a.i < b.i
    end)
    return changes
end

local ROOM = 80 -- as many cells one has to be able to walk to, unless it was less before

-- How many cells one can walk to from a cell, up to a number: on the same level, not over water
local function reach(ground, map, from, most)
    local width, height, seen, queue, count = ground.width, ground.height, { [from] = true }, { from }, 0
    while #queue > 0 and count < most do
        local i = table.remove(queue)
        count += 1
        local x, z = (i - 1) % width, (i - 1) // width
        for n, isThere in { [i - 1] = x > 0, [i + 1] = x < width - 1, [i - width] = z > 0, [i + width] = z < height - 1 } do
            if isThere and not seen[n] and map[n] % 16 < WATER and map[n] % 8 == map[i] % 8 then
                seen[n] = true
                table.insert(queue, n)
            end
        end
    end
    return count
end

-- Whether a batch would shut somebody in, or a door: people are the cells they are on
function edit.traps(ground, map, after, people)
    for _, i in people do
        if reach(ground, after, i, ROOM) < reach(ground, map, i, ROOM) then
            return true
        end
    end
    return false
end

-- ---- what to ask for ----

local function each(selection, map, f)
    local want = {}
    for i in selection.cells do
        want[i] = f(map[i], i)
    end
    return want
end

function edit.raise(selection, map, by)
    return each(selection, map, function(cell)
        return math.clamp(cell % 8 + by, 0, 7) + cell - cell % 8
    end)
end
function edit.level(selection, map, level)
    return each(selection, map, function(cell)
        return level + cell - cell % 8
    end)
end
function edit.water(selection, map, on)
    return each(selection, map, function(cell)
        return tiles.cell(cell % 8, on, if on then 0 else cell // ROAD)
    end)
end
function edit.path(selection, map, road) -- 0: none
    return each(selection, map, function(cell)
        return if cell % 16 >= WATER then cell else tiles.cell(cell % 8, false, road)
    end)
end
-- Flat land without water and paths, as high as the lowest cell that is selected
function edit.clear(selection, map)
    local lowest = 7
    for i in selection.cells do
        lowest = math.min(lowest, map[i] % 8)
    end
    return each(selection, map, function()
        return lowest
    end)
end

-- What is selected, to put elsewhere: heights are from its lowest cell
function edit.copy(selection, map)
    local minX, minZ, maxX, maxZ = selection:bounds()
    if not minX then
        return nil
    end
    local clip, base = { width = maxX - minX + 1, height = maxZ - minZ + 1, x = minX, z = minZ, cells = {} }, 7
    for i in selection.cells do
        base = math.min(base, map[i] % 8)
    end
    for i in selection.cells do
        local x, z = selection:at(i)
        table.insert(clip.cells, { x - minX, z - minZ, map[i] - base })
    end
    clip.base = base
    return clip
end

-- A copy turned by 90 degrees clockwise
function edit.turnCopy(clip)
    local turned = table.clone(clip)
    turned.width, turned.height, turned.cells = clip.height, clip.width, {}
    for _, cell in clip.cells do
        table.insert(turned.cells, { clip.height - 1 - cell[2], cell[1], cell[3] })
    end
    return turned
end

-- A copy put with its north-west corner at a cell: on ground as high as the lowest cell it covers. want, to begin with
-- another batch (a move clears where it was)
function edit.paste(clip, ground, map, x, z, want)
    want = want or {}
    local base, at = 7, {}
    for n, cell in clip.cells do
        local cx, cz = x + cell[1], z + cell[2]
        if cx >= 0 and cz >= 0 and cx < ground.width and cz < ground.height then
            at[n] = cz * ground.width + cx + 1
            base = math.min(base, (want[at[n]] or map[at[n]]) % 8)
        end
    end
    for n, i in at do
        local cell = clip.cells[n][3]
        want[i] = math.min(cell % 8 + base, 7) + cell - cell % 8 -- past 7 it would be read as water
    end
    return want
end

return edit
