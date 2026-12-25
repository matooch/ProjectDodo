-- The island's looks, chosen in Island Setup (brief S11): the airport's colour and the native fruit.
-- Writes to these while the island runs do not last: the next save brings the old values back. So the choice is kept in
-- game.data and written as the island loads (the day change), before it is built, which saves and shows.
local acnh = require("@acnh")
local types = acnh.types

-- By fruit: its item, and its tree from sapling to grown
local FRUITS = {
    { name = "Apple", item = 2213, trees = { 60371, 60368, 60369, 60370, 60001 } },
    { name = "Orange", item = 2214, trees = { 60360, 60361, 60362, 60363, 60002 } },
    { name = "Pear", item = 2285, trees = { 60364, 60365, 60366, 60367, 60104 } },
    { name = "Peach", item = 2286, trees = { 60356, 60357, 60358, 60359, 60106 } },
    { name = "Cherry", item = 2287, trees = { 60354, 60355, 60353, 60352, 60105 } },
}
-- SaveLand.AirportThemeColor from 0, as seen in the game. 4 is not a colour: the island crashed loading with it.
local COLOURS = { "Blue", "Yellow", "Red", "Green" }

local function byItem(item)
    for _, fruit in FRUITS do
        if fruit.item == item then
            return fruit
        end
    end
    return nil
end

local function byName(name)
    for _, fruit in FRUITS do
        if fruit.name == name then
            return fruit
        end
    end
    return nil
end

-- The island's own fruit becomes another: what shops pay, and every tree of the old one. A tree keeps the rest of its
-- cell (how far it has grown, its fruit).
local function setFruit(name)
    local land = acnh.land()
    local old, new = byItem(land.Fg.SpecialityFruit), byName(name)
    if not old or not new or old == new then
        return
    end
    local becomes = {}
    for stage, tree in old.trees do
        becomes[tree] = new.trees[stage]
    end
    local cells = land.MainField.ItemLayer0.ItemArray
    local changed = 0
    for i = 0, #cells - 1 do
        local row = cells[i]
        for j = 0, #row - 1 do
            local cell = row[j]
            local to = becomes[cell.UniqueID]
            if to then
                cell.UniqueID = to
                changed += 1
            end
        end
    end
    if land.Fg.SisterFruit == new.item then
        land.Fg.SisterFruit = old.item
    end
    land.Fg.SpecialityFruit = new.item
    print(`island_plus: native fruit {old.name} -> {new.name}, {changed} trees`)
end

local function setup(ctx)
    local function choice()
        return ctx.data("look")
    end

    types.DayChange.apply:before(function()
        if not ctx.active() then
            return
        end
        local chosen = choice()
        if chosen.fruit then
            setFruit(chosen.fruit)
        end
        local colour = chosen.airport and table.find(COLOURS, chosen.airport)
        if colour then
            acnh.land().AirportThemeColor = colour - 1
        end
    end)

    local names = {}
    for _, fruit in FRUITS do
        table.insert(names, fruit.name)
    end
    ctx.islandSetup({
        id = "fruit",
        name = "Native fruit",
        info = "Your fruit trees change with it. Save, then continue, to see it.",
        options = names,
        current = function()
            local fruit = byItem(acnh.land().Fg.SpecialityFruit)
            return choice().fruit or fruit and fruit.name
        end,
        apply = function(name)
            choice().fruit = name
        end,
    })
    ctx.islandSetup({
        id = "airport",
        name = "Airport colour",
        info = "Save, then continue, to see it.",
        options = COLOURS,
        current = function()
            return choice().airport or COLOURS[acnh.land().AirportThemeColor + 1]
        end,
        apply = function(colour)
            choice().airport = colour
        end,
    })
end

return { title = "Island look", settings = {}, setup = setup }
