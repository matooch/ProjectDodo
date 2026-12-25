-- Where Timmy and Tommy stand in a room and what they say:
-- luau mods/island_plus/tests/twins_test.luau
local rules = require("../features/twins_rules")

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
                local text, ending = rules.line(hour, isClosed, isDecorated, turn)
                assert(#text > 0 and string.find(ending, "...", 1, true) == 1)
                assert(#rules.units(text, ending) < 200)
            end
        end
    end
end
assert(rules.line(22, true, false, 0) ~= rules.line(3, true, false, 0))
assert(rules.line(22, true, false, 0) ~= rules.line(22, true, false, 1))
assert(rules.line(22, true, true, 0) ~= rules.line(22, true, false, 0))

local units = rules.units("Hi", "yo")
assert(table.concat(units, " ") == "72 105 32 14 0 2 2 75 121 111 14 0 2 2 100 0")

print("ok")
