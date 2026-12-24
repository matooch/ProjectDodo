-- From what a cell is (its height, water, path) to the pieces the game draws, and back. Nothing here asks the game.
--
-- A map is a table of `width * height` numbers, from the north-west, a row after another. Each is a cell: its level (0 to 7),
-- 8 for water, and 16 times its path (0 for none). The pieces are three such tables: `unit` (land, river, cliff or fall),
-- `road` and `level`; a piece is id + 65536 * variation + 2^32 * turns, as the save has these.
--
-- The catalog is what the game's table of pieces says (terrain_game.luau makes it):
--   { base = id, river = { shape -> id }, cliff = { shape -> id }, roads = { { name, shape -> id }... },
--     falls = { pattern -> id }, info = { id -> { kind = "river", shape = "8A", road = 1, variations = 3 } } }
local shapes = require("./terrain_shapes")

local tiles = {}

local WATER, ROAD = 8, 16
tiles.WATER, tiles.ROAD = WATER, ROAD
local VARIATION, TURNS = 65536, 4294967296

function tiles.level(cell)
    return cell % 8
end
function tiles.isWater(cell)
    return cell % 16 >= WATER
end
function tiles.road(cell)
    return cell // ROAD
end
function tiles.cell(level, water, road)
    return level + (if water then WATER else 0) + ROAD * (road or 0)
end

function tiles.pack(id, variation, turns)
    return id + VARIATION * variation + TURNS * turns
end
function tiles.unpack(piece)
    return piece % VARIATION, piece % TURNS // VARIATION, piece // TURNS
end

-- What the cells are, of the pieces
function tiles.read(catalog, pieces)
    local map, info = {}, catalog.info
    for i, unit in pieces.unit do
        local id, road = unit % VARIATION, info[pieces.road[i] % VARIATION]
        local kind = info[id] and info[id].kind
        map[i] = tiles.cell(pieces.level[i], kind == "river" or kind == "fall", if road and road.kind == "road" then road.road else 0)
    end
    return map
end

-- Bits of the neighbours for which f(cell, i, dx, dz) is true; those past the map's edge are as `past`
local function around(map, width, height, i, past, f)
    local x, z, mask = (i - 1) % width, (i - 1) // width, 0
    for _, way in shapes.DIRECTIONS do
        local nx, nz = x + way[1], z + way[2]
        local is = past
        if nx >= 0 and nz >= 0 and nx < width and nz < height then
            local n = nz * width + nx + 1
            is = f(map[n], n, way[1], way[2])
        end
        if is then
            mask += way[3]
        end
    end
    return mask
end
tiles.around = around

-- The neighbours that are lower
function tiles.lower(map, width, height, i)
    local level = map[i] % 8
    return around(map, width, height, i, false, function(cell)
        return cell % 8 < level
    end)
end

-- Which way the water of a cell falls, nil when it does not
function tiles.fall(map, width, height, i)
    if map[i] % 16 < WATER then
        return nil
    end
    return shapes.fallOf(tiles.lower(map, width, height, i))
end

-- A piece keeps what it was when it still is joined to the same: its corners and look may be the player's choice
local function keep(info, was, kind, road, mask)
    local id, _, turns = tiles.unpack(was)
    local old = info[id]
    return old ~= nil and old.kind == kind and old.road == road and shapes.mask(old.shape, turns) == mask
end

local function choose(info, ids, was, kind, road, mask, i)
    mask = shapes.clean(mask)
    if was and keep(info, was, kind, road, mask) then
        return was
    end
    local shape, turns = shapes.of(mask)
    local id = ids[shape]
    return tiles.pack(id, (i * 7 + i // 5) % (info[id].variations + 1), turns)
end

-- The pieces of a cell. was: the pieces there were (unit, road), or nil. Water on an edge it cannot fall from has no
-- piece: nil then, and what is wrong
function tiles.piecesOf(catalog, map, width, height, i, wasUnit, wasRoad)
    local cell, info = map[i], catalog.info
    local level, road = cell % 8, cell // ROAD
    local unit, roadPiece = nil, 0
    if cell % 16 >= WATER then
        local lower = tiles.lower(map, width, height, i)
        local function joined(other)
            local otherLevel = other % 8
            return other % 16 >= WATER and otherLevel >= level -- higher water comes down to it
        end
        if lower == 0 then
            unit = choose(info, catalog.river, wasUnit, "river", nil, around(map, width, height, i, true, joined), i)
        else
            local turns = shapes.fallOf(lower)
            if not turns then
                return nil, "water cannot be on a corner of a cliff"
            end
            local upper = around(map, width, height, i, false, function(other)
                return other % 16 >= WATER and other % 8 == level
            end)
            local below = around(map, width, height, i, false, function(other)
                return other % 16 >= WATER and other % 8 < level
            end)
            local id = catalog.falls[table.concat({ shapes.fallPattern(shapes.turn(upper, 4 - turns), shapes.turn(below, 4 - turns)) }, "/")]
            if not id then
                return nil, "no waterfall fits here"
            end
            unit = tiles.pack(id, 0, turns)
        end
    else
        local same = around(map, width, height, i, true, function(other)
            return other % 8 >= level
        end)
        unit = if same == shapes.ALL
            then tiles.pack(catalog.base, 0, 0)
            else choose(info, catalog.cliff, wasUnit, "cliff", nil, same, i)
        if road > 0 then
            roadPiece = choose(info, catalog.roads[road], wasRoad, "road", road, around(map, width, height, i, false, function(other)
                return other // ROAD == road and other % 8 == level
            end), i)
        end
    end
    return unit, roadPiece
end

return tiles
