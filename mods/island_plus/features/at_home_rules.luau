-- What Timmy, Tommy and Isabelle do at home, without the game: when, where they stand and what they say.
-- Tested by mods/island_plus/tests/at_home_test.luau
local rules = {}

local NEAR_DOOR = 2 -- spaces from where one comes in
local APART = 3 -- spaces between them: room for a player who talks to one
local STEPS = { { 1, 0 }, { -1, 0 }, { 0, 1 }, { 0, -1 } }

-- The spaces of a room one can stand on, { x, z } each: walked to from the door, away from it and not in the way of a doorway in
-- the middle of a wall. The room is width by height spaces (1, 1 is back left), isFree(x, z) says whether nothing stands on
-- one, and one comes in at (doorX, doorZ)
local function reachable(width, height, isFree, doorX, doorZ)
    local seen, open, found = {}, { { x = doorX, z = doorZ } }, {}
    if not isFree(doorX, doorZ) then
        return found
    end
    seen[doorZ * 100 + doorX] = true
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
    return found
end

-- Two of them, side by side where that goes; nil when there are none
function rules.spots(width, height, isFree, doorX, doorZ)
    local found = reachable(width, height, isFree, doorX, doorZ)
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

-- The same for one character: the space nearest to the middle
function rules.spot(width, height, isFree, doorX, doorZ)
    local best, at = nil, nil
    for _, one in reachable(width, height, isFree, doorX, doorZ) do
        local bad = math.abs(2 * one.x - width - 1) + math.abs(2 * one.z - height - 1)
        if not best or bad < best then
            best, at = bad, one
        end
    end
    return at
end

-- One says the first part, the other's voice ends it
local TWINS = {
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

local ISABELLE = {
    decorated = {
        "Is this my room? It is lovely! I may never go to work again. I am joking, of course.",
        "I like what you did here. I will write it down as an island improvement.",
    },
    called = {
        "That was a late one! Do not worry, I was awake. Mostly.",
        "Everything in order at the office? Good. Then it is back to my blanket.",
    },
    evening = {
        "Oh, hello! You caught me in my pajamas. Office hours are over for me.",
        "If you need anything tonight, sit down at my desk and call me.",
        "I have a cup of tea and a good book. A perfect evening.",
    },
    night = {
        "I was just practicing tomorrow's announcement. Quietly.",
        "Can you not sleep either? The sea is so calm tonight.",
        "I count villagers when I cannot sleep. I always end up planning a party.",
    },
    morning = {
        "Good morning! Five more minutes, then I will find my other shoe.",
        "You are up early! I still have to comb my ears.",
    },
    day = {
        "Is it that late? I should be at my desk!",
    },
}

local function part(hour)
    return if hour >= 12 then "evening" elseif hour < 5 then "night" else "morning"
end

-- What is said at an hour (0 to 23) by one who was asked `turn` times before: the line and how the other ends it
function rules.twinsLine(hour, isClosed, isDecorated, turn)
    local lines = if isDecorated then TWINS.decorated elseif not isClosed then TWINS.open else TWINS[part(hour)]
    local line = lines[turn % #lines + 1]
    return line[1], line[2]
end

-- wasCalled: to the office, earlier that night
function rules.isabelleLine(hour, isDecorated, wasCalled, turn)
    local lines = if isDecorated then ISABELLE.decorated
        elseif not rules.isNight(hour) then ISABELLE.day
        elseif wasCalled then ISABELLE.called
        else ISABELLE[part(hour)]
    return lines[turn % #lines + 1]
end

-- Isabelle's hours at home: from 21:00 to 6:00
function rules.isNight(hour)
    return hour >= 21 or hour < 6
end

-- The 16-bit units of a line as the game's messages have them, with a 0 at the end: `ending`, when there is one, in small letters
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
    add(text)
    if ending then
        add(" ")
        size(SMALL)
        add(ending)
        size(NORMAL)
    end
    table.insert(units, 0)
    return units
end

return rules
