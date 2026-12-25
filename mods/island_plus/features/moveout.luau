-- Ask a villager to leave: the island is loaded again and they are gone, taken away as the game's own day change takes
-- one, with the island's memory of them kept, their house empty and its plot free. An app in the NookPhone.
local acnh = require("@acnh")
local screen = require("@acnh/screen")
local phone = require("@acnh/phone")
local picker = require("./villager_picker")
local when_free = require("./when_free")
local land_write = require("./land_write")

local ANIMAL = 0x13230 -- a SaveAnimal
local VILLAGERS = 0x1e3388 -- SaveNpcVillager
local VOLUNTARY = 1 -- the archive's reason for one who chose to go
local HOUSE, HOUSES = 0x12e8, 10 -- a SaveNpcHouse
local HOUSE_ID = 9 -- the structure of villager house 0, the others follow
local FIELDS, MAIN_FIELD = 0x509d040, 0x38 -- the field manager; its main island

local types = acnh.define({
    IslandPlusMoveOut = {
        -- What DayChange.apply (main+26d5814 on) calls for a villager who leaves, `villagers` being SaveNpcVillager
        functions = {
            remember = "0x26dc85c void(ptr villagers, ptr animal)", -- into MoveOutAnimal, for letters and visits
            archive = "0x26e0740 void(ptr villagers, ptr animal, u32 reason)", -- NpcArchive: date, reason, players
            construct = "0x258abb0 void(ptr animal)", -- an empty one
            removeStructure = "0x1261f00 void(ptr structures, u32 index)", -- of the island that runs; it is saved
        },
    },
})

local active, queue
local blank -- ANIMAL zeros

local function houseOf(index)
    local list = acnh.land().NpcHouseList.HouseList
    for h = 0, HOUSES - 1 do
        if list[h].NpcList[0] == index then
            return h
        end
    end
    return nil
end

-- The plot of villager house `house` becomes free ground: its structure goes. The one place to swap for another way
local function clearPlot(house)
    local structures = acnh.land().MainField.MainFieldStructure.StructureList
    local fields = mem.read("u64", game.base + FIELDS)
    local field = mem.read("u64", fields + MAIN_FIELD)
    for i = 0, 46 do
        if structures[i].StructureIndexUniqueID == HOUSE_ID + house then
            types.IslandPlusMoveOut.removeStructure(mem.read("u64", field + 0x148 + 8), i)
            return
        end
    end
end

-- An unused house over the one they leave
local function emptyHouse(house)
    local list = acnh.land().NpcHouseList.HouseList
    local left = list[house]
    for h = 0, HOUSES - 1 do
        if h ~= house and list[h].NpcList[0] < 0 and list[h].HouseStatus.Enum == 0 then
            mem.copy(left._address, list[h]._address, HOUSE)
            return
        end
    end
    -- all ten are lived in: only nobody's
    left.NpcList[0], left.NpcList[1], left.HouseStatus.Enum = -1, -1, 0
end

local function find(id)
    for _, villager in acnh.villagers() do
        if villager.id == id then
            return villager
        end
    end
    return nil
end

local function remove(id)
    local villager = find(id)
    if not villager then
        return
    end
    local npcs = acnh.land().Npc.NpcVillager
    local animal, index = villager.save._address, villager.index
    local house = houseOf(index)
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
    if house then
        emptyHouse(house)
    end
    land_write.changed(npcs._address, VILLAGERS)
    land_write.changed(acnh.land().NpcHouseList._address, HOUSE * HOUSES)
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
                queue(one.id)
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
        queue = when_free(ctx, function(id)
            local villager = find(id)
            if not villager then
                return nil
            end
            local house = houseOf(villager.index)
            if house then
                clearPlot(house)
            end
            remove(id)
            local one = picker.find(id)
            return `{one and one.name or id} has left the island.`
        end)
        if ctx.settings.moveout_app then
            phone.app({ name = "Goodbyes", icon = picker.icon("dog00"), color = { 220, 130, 90 }, open = open })
        end
    end,
}
