-- The decorating editor's rules: which things a selection takes, turning a group, whether a group fits somewhere, and what a
-- copy costs. Pure.
--
-- Everything is in half cells: two of the items' cells (5 a side) to one of the land's, x to the east and z to the south.
-- A thing: { x, z, layer, areas, dir, turns, ... }
--   x, z     its own half cell        layer   0 on the ground, 1 on top of another
--   areas    the space it takes around that, by its direction (0 to 3): { minX, minZ, maxX, maxZ }
--   turns    whether it can face another way (furniture)
-- What else is in one is the caller's, and goes along.
local edit = {}

-- The corners of the space it takes
function edit.rect(thing)
    local area = thing.areas[thing.dir]
    return thing.x + area[1], thing.z + area[2], thing.x + area[3], thing.z + area[4]
end

local function overlap(a, b)
    local ax1, az1, ax2, az2 = edit.rect(a)
    local bx1, bz1, bx2, bz2 = edit.rect(b)
    return ax1 <= bx2 and bx1 <= ax2 and az1 <= bz2 and bz1 <= az2
end

-- The cells of the land a thing is on: f(x, z)
local function eachCell(thing, f)
    local x1, z1, x2, z2 = edit.rect(thing)
    for z = z1 // 2, z2 // 2 do
        for x = x1 // 2, x2 // 2 do
            f(x, z)
        end
    end
end
edit.eachCell = eachCell

-- The things on the selected cells, with all that stands on them; and what is below one of those
function edit.find(things, selection, wanted)
    local taken, all = {}, {}
    local function take(thing)
        if not taken[thing] then
            taken[thing] = true
            table.insert(all, thing)
        end
    end
    for _, thing in things do
        if thing.layer == 0 and wanted(thing) then
            eachCell(thing, function(x, z)
                local i = selection:index(x, z)
                if i and selection:has(i) then
                    take(thing)
                end
            end)
        end
    end
    local below = table.clone(all)
    for _, thing in things do
        if thing.layer == 1 then
            for _, base in below do
                if overlap(thing, base) then
                    take(thing)
                    break
                end
            end
        end
    end
    return all
end

-- A copy of a group, moved by half cells
function edit.moved(group, dx, dz)
    local all = {}
    for n, thing in group do
        local other = table.clone(thing)
        other.x += dx
        other.z += dz
        all[n] = other
    end
    return all
end

-- A copy of a group, a quarter turn around the land's cell at 0, 0: clockwise seen from above, or the other way
function edit.turned(group, clockwise)
    local all = {}
    for n, thing in group do
        local x1, z1, x2, z2 = edit.rect(thing)
        local other = table.clone(thing)
        if thing.turns then
            other.dir = (thing.dir + (if clockwise then edit.CLOCKWISE else -edit.CLOCKWISE)) % 4
        end
        -- the half cells of the middle cell are 0 and 1: around 0.5
        local left, top
        if clockwise then
            left, top = 1 - z2, x1
        else
            left, top = z1, 1 - x2
        end
        local area = other.areas[other.dir]
        other.x, other.z = left - area[1], top - area[2]
        all[n] = other
    end
    return all
end
edit.CLOCKWISE = 3 -- how a direction changes by a quarter turn clockwise: 0 is south, 1 east, 2 north, 3 west

-- A copy of a group where each thing turns on its own spot. What stands on another turns with that one
function edit.turnedEach(group, clockwise)
    local all = {}
    for _, base in group do
        if base.layer == 0 then
            local set = { base }
            for _, thing in group do
                if thing.layer == 1 and overlap(thing, base) then
                    table.insert(set, thing)
                end
            end
            local x1, z1 = edit.rect(base)
            local turned = edit.turned(edit.moved(set, -x1, -z1), clockwise)
            local left, top = edit.rect(turned[1])
            for _, thing in edit.moved(turned, x1 - left, z1 - top) do
                table.insert(all, thing)
            end
        end
    end
    return all
end

-- Whether `add` can be put down once `away` is gone. world: { width, height (land cells), things, level = { by cell },
-- blocked = { cell -> why } }. True, or false, why, and the things that do not fit
function edit.fits(world, away, add)
    local gone, taken = {}, { [0] = {}, [1] = {} }
    for _, thing in away do
        gone[thing] = true
    end
    local across = world.width * 2
    local function each(thing, f)
        local x1, z1, x2, z2 = edit.rect(thing)
        for z = z1, z2 do
            for x = x1, x2 do
                f(z * across + x, x, z)
            end
        end
    end
    for _, thing in world.things do
        if not gone[thing] then
            each(thing, function(at)
                taken[thing.layer][at] = thing
            end)
        end
    end
    local bad, why = {}, nil
    local function refuse(thing, reason)
        if not bad[thing] then
            bad[thing] = true
            why = why or reason
        end
    end
    for layer = 0, 1 do -- what others stand on first
        for _, thing in add do
            if thing.layer == layer then
                local level, base
                each(thing, function(at, x, z)
                    if x < 0 or z < 0 or x >= across or z >= world.height * 2 then
                        return refuse(thing, "Past the edge of the map")
                    end
                    local i = z // 2 * world.width + x // 2 + 1
                    level = level or world.level[i]
                    if taken[layer][at] then
                        refuse(thing, "Something is in the way")
                    elseif layer == 0 then
                        if world.blocked[i] then
                            refuse(thing, world.blocked[i])
                        elseif world.level[i] ~= level then
                            refuse(thing, "The ground is not even here")
                        elseif taken[1][at] then
                            refuse(thing, "Something is in the way")
                        end
                    else
                        base = base or taken[0][at]
                        if not base or taken[0][at] ~= base then
                            refuse(thing, "It has nothing to stand on")
                        end
                    end
                    taken[layer][at] = taken[layer][at] or thing
                end)
            end
        end
    end
    return next(bad) == nil, why, bad
end

-- What a copy of `pieces` costs: the Bells of all of them added, and how many more are missing (0 when there is enough).
-- `price` gives one piece's price, nil when the list does not know it; then nil and the piece's name come back.
function edit.cost(pieces, price, money)
    local total = 0
    for _, piece in pieces do
        local each = price(piece.id)
        if not each then
            return nil, piece.name
        end
        total += each
    end
    return total, math.max(total - money, 0)
end

return edit
