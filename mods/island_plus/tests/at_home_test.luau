-- Where Timmy, Tommy and Isabelle stand in a room and what they say:
-- luau mods/island_plus/tests/at_home_test.luau
local rules = require("../features/at_home_rules")

-- A room as a picture: "." is free, "#" is furniture, "D" where one comes in
local function room(...)
    local rows = { ... }
    local doorX, doorZ
    for z, row in rows do
        local x = string.find(row, "D", 1, true)
        if x then
            doorX, doorZ = x, z
        end
    end
    local function isFree(x, z)
        return string.sub(rows[z], x, x) ~= "#"
    end
    local a, b = rules.spots(#rows[1], #rows, isFree, doorX, doorZ)
    if a then
        assert(isFree(a.x, a.z) and isFree(b.x, b.z))
        assert(math.abs(a.x - b.x) + math.abs(a.z - b.z) >= 2, "not on top of each other")
        assert(a.x <= b.x)
        for _, one in { a, b } do
            assert(math.abs(one.x - doorX) + math.abs(one.z - doorZ) >= 2, "not at the door")
        end
    end
    return a, b
end

-- An empty room: side by side in the middle
local a, b = room("........", "........", "........", "........", "........", "........", "........", "...D....")
assert(a.z == b.z and b.x - a.x == 3 and (a.z == 4 or a.z == 5))

-- Behind furniture nobody can walk past: they stand on this side
a, b = room("........", "........", "........", "########", "........", "........", "........", "...D....")
assert(a.z > 4 and b.z > 4)

-- A full room, one with a single free place, and a door that is blocked: nobody
assert(room("######", "######", "######", "######", "######", "..D...") == nil)
assert(room("######", "##.###", "##.###", "##.###", "##.###", "##D###") ~= nil)
assert(room("######", "######", "######", "##.###", "##.###", "##D###") == nil)
assert(rules.spots(6, 6, function() return false end, 3, 6) == nil)

-- Every hour has something to say, whatever came before, and the other ends it
for hour = 0, 23 do
    for _, isClosed in { true, false } do
        for _, isDecorated in { true, false } do
            for turn = 0, 9 do
                local text, ending = rules.twinsLine(hour, isClosed, isDecorated, turn)
                assert(#text > 0 and string.find(ending, "...", 1, true) == 1)
                assert(#rules.units(text, ending) < 200)
            end
        end
    end
end
assert(rules.twinsLine(22, true, false, 0) ~= rules.twinsLine(3, true, false, 0))
assert(rules.twinsLine(22, true, false, 0) ~= rules.twinsLine(22, true, false, 1))
assert(rules.twinsLine(22, true, true, 0) ~= rules.twinsLine(22, true, false, 0))

local units = rules.units("Hi", "yo")
assert(table.concat(units, " ") == "72 105 32 14 0 2 2 75 121 111 14 0 2 2 100 0")

assert(table.concat(rules.units("Hi"), " ") == "72 105 0")

-- One alone: in the middle, on this side of what blocks the way, or nowhere
local function free(...)
    local rows = { ... }
    return #rows[1], #rows, function(x, z) return string.sub(rows[z], x, x) == "." end
end
local width, height, isFree = free("......", "......", "......", "......", "......", "......")
local one = rules.spot(width, height, isFree, 3, 6)
assert((one.x == 3 or one.x == 4) and (one.z == 3 or one.z == 4))
width, height, isFree = free("......", "......", "######", "......", "......", "......")
assert(rules.spot(width, height, isFree, 3, 6).z > 3)
width, height, isFree = free("######", "######", "######", "######", "######", "##.###")
assert(rules.spot(width, height, isFree, 3, 6) == nil)

-- Isabelle: at home from 21 to 6, with something to say at any time
for hour = 0, 23 do
    assert(rules.isNight(hour) == (hour >= 21 or hour <= 5))
    for _, isDecorated in { true, false } do
        for _, wasCalled in { true, false } do
            for turn = 0, 9 do
                assert(#rules.units(rules.isabelleLine(hour, isDecorated, wasCalled, turn)) < 200)
            end
        end
    end
end
assert(rules.isabelleLine(22, false, true, 0) ~= rules.isabelleLine(22, false, false, 0))
assert(rules.isabelleLine(22, true, true, 0) ~= rules.isabelleLine(22, false, true, 0))
assert(rules.isabelleLine(22, false, false, 0) ~= rules.isabelleLine(3, false, false, 0))
assert(rules.isabelleLine(5, false, false, 0) ~= rules.isabelleLine(6, false, false, 0))

print("ok")
