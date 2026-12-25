-- Which piece of river, cliff or path a cell needs, from its neighbours. Nothing here asks the game: the numbers of the
-- pieces come from its table when the editor opens (terrain_game.luau).
--
-- Neighbours are bits, clockwise from the north: north 1, north-east 2, east 4 ... north-west 128. A corner only counts when
-- both sides beside it do. A piece is a shape and how often it is turned by 90 degrees counterclockwise.
local shapes = {}

local N, NE, E, SE, S, SW, W, NW = 1, 2, 4, 8, 16, 32, 64, 128
shapes.N, shapes.E, shapes.S, shapes.W = N, E, S, W
shapes.DIRECTIONS = { -- dx, dz (z is to the south), its bit
    { 0, -1, N }, { 1, -1, NE }, { 1, 0, E }, { 1, 1, SE }, { 0, 1, S }, { -1, 1, SW }, { -1, 0, W }, { -1, -1, NW },
}
shapes.ALL = 255

-- What each shape is joined to when it is not turned, by the names the game's models have
local BASE = {
    ["0A"] = 0,
    ["1A"] = S,
    ["2A"] = N + S,
    ["2B"] = E + S,
    ["3A"] = N + E + S,
    ["3B"] = E + SE + S,
    ["4A"] = N + E + SE + S,
    ["4B"] = N + NE + E + S,
    ["4C"] = N + E + S + W,
    ["5A"] = N + E + S + SW + W,
    ["5B"] = N + NE + E + SE + S,
    ["6A"] = N + NE + E + S + SW + W,
    ["6B"] = N + NE + E + S + W + NW,
    ["7A"] = N + NE + E + SE + S + W + NW,
    ["8A"] = 255,
}
-- Other corners of the same joins
local ALIKE = { ["0B"] = "0A", ["1B"] = "1A", ["1C"] = "1A", ["2C"] = "2B", ["3C"] = "3B", ["8"] = "8A" }

-- A mask turned counterclockwise: the north becomes the west
function shapes.turn(mask, times)
    times = times % 4
    return bit32.band(bit32.bor(bit32.rshift(mask, 2 * times), bit32.lshift(mask, 8 - 2 * times)), 255)
end

-- Without the corners that do not count
function shapes.clean(mask)
    for i = 2, 8, 2 do
        local before, after = 2 ^ (i - 2), 2 ^ (i % 8)
        if not (bit32.btest(mask, before) and bit32.btest(mask, after)) then
            mask = bit32.band(mask, 255 - 2 ^ (i - 1))
        end
    end
    return mask
end

local byMask = {}
for _, name in { "0A", "1A", "2A", "2B", "3A", "3B", "4A", "4B", "4C", "5A", "5B", "6A", "6B", "7A", "8A" } do
    for turns = 0, 3 do
        local mask = shapes.turn(BASE[name], turns)
        byMask[mask] = byMask[mask] or { name, turns }
    end
end

-- The shape for these joins, and its turns
function shapes.of(mask)
    local found = byMask[shapes.clean(mask)]
    return found[1], found[2]
end

-- What a shape is joined to; nil for a name that is none
function shapes.mask(name, turns)
    local base = BASE[ALIKE[name] or name]
    return base and shapes.turn(base, turns)
end

-- A waterfall's side view: which way it falls (0 south, 1 east, 2 north, 3 west) for the cells around that are lower, or nil
local FALLS = {}
for turns = 0, 3 do
    FALLS[shapes.turn(SE + S + SW, turns)] = turns
end
function shapes.fallOf(lower)
    return FALLS[lower]
end

-- The 4 by 4 pattern of the game's table for a waterfall, seen as it falls to the south: `upper` is the water around at its
-- own height, `below` the water at its foot. Rows are from the west, letters in them from the north. The first letter of the
-- lower part is left out (it always is 0)
function shapes.fallPattern(upper, below)
    local function has(mask, bit)
        return bit32.btest(mask, bit)
    end
    local function low(side, corner)
        return if not side then "0000" elseif corner and has(below, S) then "0111" else "0110"
    end
    local function high(side, corner)
        return if not side then "3330" elseif corner and has(upper, N) then "1110" else "3110"
    end
    local west, east = has(upper, W), has(upper, E)
    local middle = if has(below, S) then "0111" else "0110"
    local top = if has(upper, N) then "1110" else "3110"
    return string.sub(low(west, has(below, SW)), 2) .. middle .. middle .. low(east, has(below, SE)),
        high(west, has(upper, NW)) .. top .. top .. high(east, has(upper, NE))
end

return shapes
