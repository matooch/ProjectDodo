-- Ask a villager to leave: they are gone at once, as the game's own day change takes one away, with the island's memory
-- of them kept. An app in the NookPhone.
local acnh = require("@acnh")
local screen = require("@acnh/screen")
local phone = require("@acnh/phone")
local picker = require("./villager_picker")

local ANIMAL = 0x13230 -- a SaveAnimal
local VOLUNTARY = 1 -- the archive's reason for one who chose to go

local types = acnh.define({
    IslandPlusMoveOut = {
        -- What DayChange.apply (main+26d5814 on) calls for a villager who leaves, `villagers` being SaveNpcVillager
        functions = {
            remember = "0x26dc85c void(ptr villagers, ptr animal)", -- into MoveOutAnimal, for letters and visits
            archive = "0x26e0740 void(ptr villagers, ptr animal, u32 reason)", -- NpcArchive: date, reason, players
            construct = "0x258abb0 void(ptr animal)", -- an empty one
        },
    },
})

local active
local blank -- ANIMAL zeros

-- The plot of the villager at `index` after they left. The one place to swap for another way of clearing it
local function clearPlot(index)
    print(`island_plus: the plot of villager {index} is left to the game`)
end

-- Their actor stays until the place they are in is loaded again, with nothing saved behind it: put out of the way
-- until then, so that nobody talks to it
local gone, goneIn = {}, nil
local function hide()
    if next(gone) == nil then
        return
    elseif acnh.stage() ~= goneIn then
        table.clear(gone)
        return
    end
    for _, npc in acnh.actors("NpcActor") do
        if gone[string.match(npc.name:text(), "^[^/]+")] then
            npc.body.position = vector.create(0, -10000, 0)
        end
    end
end

local function remove(villager)
    local npcs = acnh.land().Npc.NpcVillager
    local animal, index = villager.save._address, villager.index
    types.IslandPlusMoveOut.remember(npcs._address, animal)
    types.IslandPlusMoveOut.archive(npcs._address, animal, VOLUNTARY)
    blank = blank or mem.alloc(ANIMAL)
    mem.copy(animal, blank, ANIMAL)
    types.IslandPlusMoveOut.construct(animal)
    -- As the game does for the one who was going
    if npcs.MoveOutVillagerIndex == index then
        npcs.MoveOutVillagerIndex, npcs.MoveOutSkipCount, npcs.MoveOutFixedFlag = -1, 15, 0
    end
    if npcs.MoveStopVillagerIndex == index then
        npcs.MoveStopVillagerIndex = -1
    end
    if npcs.NewestVillagerIndex == index then
        npcs.NewestVillagerIndex = -1
    end
    clearPlot(index)
    if acnh.stage() ~= goneIn then
        table.clear(gone)
    end
    gone[villager.id], goneIn = true, acnh.stage()
end

-- The phone's `page`: what the app shows is over it
local function open(page)
    if not active() then
        phone.close()
        return screen.toast("Island Plus starts on your island's second day.")
    end
    local living = {}
    for _, villager in acnh.villagers() do
        local one = picker.find(villager.id)
        if one then
            table.insert(living, one)
        end
    end
    picker.open({
        over = page,
        title = "Who do you ask to leave?",
        list = living,
        empty = "No villager lives here.",
        onPick = function(one, mine)
            screen.confirm({ text = `Ask {one.name} to leave your island? They go at once.` }, function(yes)
                if not yes then
                    return
                end
                mine:close()
                phone.close()
                -- who lives there now, not when the list was made
                for _, villager in acnh.villagers() do
                    if villager.id == one.id then
                        remove(villager)
                        return screen.toast(`{one.name} has left the island.`, 4)
                    end
                end
            end)
        end,
    })
end

return {
    title = "Villagers",
    settings = {
        { "moveout_app", true, name = "Ask villagers to leave", info = "A NookPhone app. A change needs a restart" },
    },
    setup = function(ctx)
        active = ctx.active
        game.onFrame(hide)
        if ctx.settings.moveout_app then
            phone.app({ name = "Goodbyes", icon = picker.icon("dog00"), color = { 220, 130, 90 }, open = open })
        end
    end,
}
