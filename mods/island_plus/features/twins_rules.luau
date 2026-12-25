-- What Timmy and Tommy do at home, without the game: where they stand and what they say.
-- Tested by mods/island_plus/tests/twins_test.luau
local rules = {}

local NEAR_DOOR = 2 -- spaces from where one comes in
local APART = 3 -- spaces between them: room for a player who talks to one
local STEPS = { { 1, 0 }, { -1, 0 }, { 0, 1 }, { 0, -1 } }

-- A room of width by height spaces (1, 1 is back left), where isFree(x, z) says whether nothing stands on one and one comes
-- in at (doorX, doorZ). Two spaces that can be walked to, { x, z } each, away from the door and not in the way of a
-- doorway in the middle of a wall; nil when there are none
function rules.spots(width, height, isFree, doorX, doorZ)
    local seen, open = {}, { { x = doorX, z = doorZ } }
    if not isFree(doorX, doorZ) then
        return nil
    end
    seen[doorZ * 100 + doorX] = true
    local found = {}
    local at = 1
    while open[at] do
        local one = open[at]
        at += 1
        local atSide = one.x == 1 or one.x == width or one.z == 1 or one.z == height
        if not atSide and math.abs(one.x - doorX) + math.abs(one.z - doorZ) >= NEAR_DOOR then
            table.insert(found, one)
        end
        for _, step in STEPS do
            local x, z = one.x + step[1], one.z + step[2]
            if x >= 1 and z >= 1 and x <= width and z <= height and not seen[z * 100 + x] and isFree(x, z) then
                seen[z * 100 + x] = true
                table.insert(open, { x = x, z = z })
            end
        end
    end
    local best, first, second = nil, nil, nil
    for i, a in found do
        for j = i + 1, #found do
            local b = found[j]
            local apart = math.abs(a.x - b.x) + math.abs(a.z - b.z)
            if apart >= 2 then
                local left, right = a, b
                if a.x > b.x then
                    left, right = b, a
                end
                local bad = math.abs(apart - APART) * 4 + math.abs(a.z - b.z) * 2
                    + math.abs(a.x + b.x - width - 1) + math.abs(a.z + b.z - height - 1)
                if not best or bad < best then
                    best, first, second = bad, left, right
                end
            end
        end
    end
    return first, second
end

-- One says the first part, the other's voice ends it
local LINES = {
    decorated = {
        { "You changed our room! It looks wonderful now.", "...wonderful now!" },
        { "We moved nothing. We like it just like this.", "...just like this!" },
    },
    evening = {
        { "The shop is closed for today. Come in, come in!", "...come in!" },
        { "We counted every turnip twice. Now we rest.", "...now we rest!" },
        { "At home we sell nothing at all. That is our rule.", "...our rule!" },
    },
    night = {
        { "Still awake? So are we. Please do not tell Mr. Nook.", "...not Mr. Nook!" },
        { "It is so quiet here at night. You can hear the sea.", "...the sea!" },
        { "One of us should be asleep by now. It is not me.", "...not me!" },
    },
    morning = {
        { "Good morning! First breakfast, then the shop.", "...then the shop!" },
        { "Our aprons are clean and ready. We open soon!", "...open soon!" },
    },
    open = {
        { "Is it that late? The shop must be open by now!", "...by now!" },
    },
}

-- What is said at an hour (0 to 23) by one who was asked `turn` times before: the line and how the other ends it
function rules.line(hour, isClosed, isDecorated, turn)
    local lines = if isDecorated then LINES.decorated
        elseif not isClosed then LINES.open
        elseif hour >= 12 then LINES.evening
        elseif hour < 5 then LINES.night
        else LINES.morning
    local line = lines[turn % #lines + 1]
    return line[1], line[2]
end

-- The 16-bit units of it as the game's messages have them: the second part in small letters, and a 0 at the end
local TAG, SIZE, NORMAL, SMALL = 0xe, 2, 100, 75
function rules.units(text, ending)
    local units = {}
    local function size(percent)
        for _, unit in { TAG, 0, SIZE, 2, percent } do
            table.insert(units, unit)
        end
    end
    local function add(part)
        for _, code in utf8.codes(part) do
            table.insert(units, code)
        end
    end
    add(text .. " ")
    size(SMALL)
    add(ending)
    size(NORMAL)
    table.insert(units, 0)
    return units
end

return rules
