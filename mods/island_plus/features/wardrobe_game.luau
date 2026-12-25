-- What villagers wear. The game chooses an outfit of the moment for each, and has one routine that puts it on who is
-- there; what was chosen in the Wardrobe app (features/wardrobe.luau) is put in its place again whenever it chose anew.
local acnh = require("@acnh")
local construction = require("./construction")
local land_write = require("./land_write")

local wardrobe = {}

wardrobe.NOTHING = 0xfffe -- the game's "no item"
wardrobe.parts = { "tops", "cap", "accessory" }

-- Of a SaveAnimal: what is worn now, and what they like best
local NOW = { tops = "TopsData", cap = "CapData", accessory = "AccessoryData" }
local USUAL = { tops = "UsuallyTops", cap = "UsuallyCap", accessory = "UsuallyAccessory" }
local ITEM = 8 -- a SaveItemName
local PLACE = 0x508 -- of an NpcActor: which villager of the island, -1 for anybody else
local EVERY = 30 -- frames between two looks

local types = acnh.define({
    IslandPlusWardrobe = {
        functions = { dress = "0x1d3e328 void(ptr npc)" }, -- takes off and puts on what differs from the save
    },
})

local chosen -- by villager id: { tops?, cap?, accessory? } item ids, kept with the save

local function find(id)
    for _, villager in acnh.villagers() do
        if villager.id == id then
            return villager
        end
    end
    return nil
end

-- The save's outfit as it was chosen. Whether something had to change
local function settle(villager, wanted)
    local isNew = false
    for part, id in wanted do
        local now = villager.save[NOW[part]].ItemName
        if now.UniqueID ~= id then
            if id == wardrobe.NOTHING then
                now:init()
            else
                mem.copy(now._address, acnh.item(id)._address, ITEM)
            end
            land_write.changed(now._address, ITEM)
            isNew = true
        end
    end
    return isNew
end

local function dress(villager)
    for _, npc in acnh.actors("NpcActor") do
        if mem.read("s32", npc._address + PLACE) == villager.index then
            types.IslandPlusWardrobe.dress(npc._address)
        end
    end
end

-- The item somebody wears now
function wardrobe.now(id, part)
    local villager = find(id)
    return if villager then villager.save[NOW[part]].ItemName.UniqueID else wardrobe.NOTHING
end

-- What was chosen for them, or nil when it is their own choice
function wardrobe.chosen(id, part)
    return chosen()[id] and chosen()[id][part]
end

-- They wear it from now on. item: an id, wardrobe.NOTHING, or nil for their own choice
function wardrobe.choose(id, part, item)
    local villager, all = find(id), chosen()
    if not villager then
        return
    end
    local wanted = all[id] or {}
    wanted[part] = item
    all[id] = if next(wanted) then wanted else nil
    if settle(villager, { [part] = item or villager.save[USUAL[part]].UniqueID }) then
        dress(villager)
    end
end

function wardrobe.setup(ctx)
    chosen = function()
        return ctx.data("wardrobe")
    end
    local frame = 0
    game.onFrame(function()
        frame += 1
        if frame % EVERY ~= 0 or not construction.wasFree() or not ctx.active() or not next(chosen()) then
            return
        end
        for _, villager in acnh.villagers() do
            local wanted = chosen()[villager.id]
            if wanted and settle(villager, wanted) then
                dress(villager)
            end
        end
    end)
end

return wardrobe
