-- Homes that belong to no resident and no villager, in the player-house places of the save that nobody uses (3.0.3).
-- docs/island_plus/HOMES.md says how it was found.
--
-- The save has eight player houses, all of them made, with nobody as owner until a resident moves in; the game gives a new
-- resident one that has no structure on the map. Here the last ones get a structure on the map, a level and an outside. Nothing else is
-- needed: the game shows them, lets them be entered and saves them like any house, also without this mod.
--
--   list()                    those that stand: { slot, x, z }
--   find(slot)                the one, or nil
--   isFree(slot)              whether no resident owns that place
--   build(slot, x, z, outside) false when something is in the way. Load the island again after (homes_game's go)
--   move(slot, x, z)          the same house, inside and all, elsewhere
--   remove(slot)              the house and what is in it
--   outside(slot)             { wall, roof, door }; change(slot, outside) puts others
--   show(slot, outside)       the house that stands there looks so at once, for a look: nothing of it is saved
--   fits(x, z)                a structure's place: across it needs an odd and down an even one
--   needsRoom()               whether a new resident finds no place for the tent because of these
--   openUp(isOn)              call it while the mod loads: decorating inside
local acnh = require("@acnh")
local homes = require("./homes_game")
local construction = require("./construction")

local SLOTS = 8
local FIRST_ID = 1 -- the structure of player house 0, the others follow
-- The trackers of the player houses in the land's save
local HOUSES, HOUSE_STEP, HOUSE_SIZE = 0x119228, 0xfa08, 0x28a28
local LEVEL, OUTSIDE, ORDER = 0x0, 0x4, 0xa -- in a SavePlayerHouse
local NOBODY = -1
local LARGEST = 8 -- all six rooms
local FIRST_HOUSE = 2 -- 1 is the tent
local ROW_VTABLE, CELL_VTABLE = 0x499ce20, 0x47f9750
local FIELDS, MAIN_FIELD = 0x509d040, 0x38 -- the field manager; its main island

-- A building is an actor of this profile, made from its row's number and what it is: kind, row, wall, roof, door
local BUILDING, WHAT, WHAT_SIZE, ROW = 0xd, 0x280, 0x40, 0x174
local WHAT_KIND, WHAT_LOOK = 0x8, 0x10
local PLACE = 0x68 -- of an actor: its body, with the position at +0x278
local NAME_STRING = 0x4ab2d88 -- where the vtable of the game's string of 0x80 is
local GONE = 2 -- frames until a building that was taken away is

local types = acnh.define({
    SpecialHomeMake = { -- what an actor is made from
        size = 0xd8,
        fields = {
            parent = "0x0 u32", profile = "0x4 u32", position = "0x8 vec3", scale = "0x14 f32", row = "0x1c u32",
            nameVtable = "0x30 ptr", name = "0x38 ptr", nameSize = "0x40 s32", heap = "0xc8 u32", what = "0xd0 ptr",
        },
    },
    SpecialHomeRow = { -- one structure as the game passes it around
        size = 0x28,
        fields = {
            vtable = "0x0 ptr", flags = "0x8 u8", kind = "0xc s32", cellVtable = "0x10 ptr",
            x = "0x18 s32", z = "0x1c s32", angle = "0x20 s32", free = "0x24 u16",
        },
    },
    SpecialHome = {
        functions = {
            add = "0x2959250 bool(ptr island, SpecialHomeRow* row)", -- false when it would overlap; saved by itself
            take = "0x1261f00 void(ptr structures, u32 index)",
            fill = "0x3f04450 ptr(ptr to, s32 value, u64 size)",
            construct = "0x26f3760 void(ptr house)", -- an empty one
            make = "0x6402e0 u32(ptr actorMgr, ptr from, u32 parent, bool onlyHere)",
            delete = "0x5fb3d0 void(ptr actor)",
            whoPlays = "0x242d29c u32()", -- as the owner of a house is noted
            houseOf = "0x2a5e950 bool(ptr slot, u32 resident)",
            ownLevel = "0x256c940 u32(PlayerIndex* player)", -- of the house that is the player's, wherever they are
        },
    },
})
local Home = types.SpecialHome

local special = {}

local function island()
    local fields = mem.read("u64", game.base + FIELDS)
    local field = if fields ~= 0 then mem.read("u64", fields + MAIN_FIELD) else 0
    return if field ~= 0 then field + 0x148 else nil
end

local function houseOf(slot)
    local land = acnh.land()
    return land and land.PlayerHouseList.HouseList[slot]
end

function special.isFree(slot)
    local house = houseOf(slot)
    return house ~= nil and house.PlayerList[0] == NOBODY and house.PlayerList[1] == NOBODY
end

function special.list()
    local found = {}
    for _, one in construction.list() do
        local slot = one.id - FIRST_ID
        if slot >= 0 and slot < SLOTS and special.isFree(slot) then
            table.insert(found, { slot = slot, x = one.x, z = one.z, index = one.index })
        end
    end
    return found
end

function special.find(slot)
    for _, one in special.list() do
        if one.slot == slot then
            return one
        end
    end
    return nil
end

function special.fits(x, z)
    return x % 2 == 1 and z % 2 == 0
end

local function write(slot, change)
    local land = homes.parts()
    if not land then
        return false
    end
    homes.write(land + HOUSES + slot * HOUSE_STEP, HOUSE_SIZE, change)
    return true
end

local function add(slot, x, z)
    local row = types.SpecialHomeRow.temp()
    row.vtable, row.cellVtable = game.base + ROW_VTABLE, game.base + CELL_VTABLE
    row.kind, row.x, row.z = slot + FIRST_ID, x, z
    return Home.add(island(), row)
end

local function take(one)
    Home.take(mem.read("u64", island() + 8), one.index)
end

local function put(at, outside)
    for _, where in { OUTSIDE, ORDER } do
        for i, part in { "wall", "roof", "door" } do
            mem.write("u16", at + where + i * 2 - 2, outside[part])
        end
    end
end

function special.build(slot, x, z, outside)
    if not special.isFree(slot) or special.find(slot) or not island() or not homes.parts() or not add(slot, x, z) then
        return false
    end
    return write(slot, function(at)
        mem.write("s32", at + LEVEL, LARGEST)
        put(at, outside)
    end)
end

function special.move(slot, x, z)
    local one = special.find(slot)
    if not one or not island() or not homes.parts() then
        return false
    end
    take(one)
    if add(slot, x, z) then
        return true
    end
    add(slot, one.x, one.z)
    return false
end

function special.remove(slot)
    local one = special.find(slot)
    if not one or not island() or not homes.parts() then
        return false
    end
    take(one)
    return write(slot, function(at)
        Home.fill(at, 0, HOUSE_SIZE)
        Home.construct(at)
    end)
end

function special.outside(slot)
    local house = houseOf(slot)
    return { wall = house.WallUniqueID, roof = house.RoofUniqueID, door = house.DoorUniqueID }
end

function special.change(slot, outside)
    return special.find(slot) ~= nil and write(slot, function(at)
        put(at, outside)
    end)
end

local what -- WHAT_SIZE bytes: what the building is
local shown -- { position, row, look, frames } while one is made again

local function makeAgain(of)
    local from = types.SpecialHomeMake.temp()
    for at = from._address, from._address + types.SpecialHomeMake.size - 4, 4 do
        mem.write("u32", at, 0)
    end
    from.profile, from.position, from.scale, from.row, from.heap = BUILDING, of.position, 1, of.row, 7
    from.nameVtable = mem.read("u64", game.base + NAME_STRING) + 0x10
    from.name, from.nameSize, from.what = from._address + 0x44, 0x80, what
    for i, part in { "wall", "roof", "door" } do
        mem.write("u16", what + WHAT_LOOK + i * 2 - 2, of.look[part])
    end
    Home.make(types.ActorMgr.instance()._address, from._address, 0, false)
end

function special.show(slot, outside)
    if shown then
        shown.look = outside -- not made yet: like this, then
        return true
    end
    for _, building in acnh.actors("StructureActor") do
        local at, place = building._address, mem.read("u64", building._address + PLACE)
        if place ~= 0 and mem.read("u32", at + WHAT + WHAT_KIND) == slot + FIRST_ID then
            what = what or mem.alloc(WHAT_SIZE)
            mem.copy(what, at + WHAT, WHAT_SIZE)
            shown = {
                position = vector.create(mem.read("f32", place + 0x278), mem.read("f32", place + 0x27c), mem.read("f32", place + 0x280)),
                row = mem.read("u32", at + ROW), look = outside, frames = GONE,
            }
            Home.delete(at)
            return true
        end
    end
    return false
end

game.onFrame(function()
    if shown then
        shown.frames -= 1
        if shown.frames <= 0 then
            local one = shown
            shown = nil
            makeAgain(one)
        end
    end
end)

-- The place of the house the player is in, when it is one of these
function special.inside()
    local slot = tonumber(string.match(acnh.stage() or "", "^PlayerHouse(%d)"))
    return if slot and special.isFree(slot) then slot else nil
end

function special.openUp(isOn)
    -- Decorating, the storage and the rest are for who lives there
    types.House.isPlayersOwn:replace(function(original, player)
        return original(player) or isOn() and special.inside() ~= nil
    end)
    -- Who still lives in a tent is not offered the decorating mode, in no home
    Home.ownLevel:replace(function(original, player)
        local level = original(player)
        return if level < FIRST_HOUSE and isOn() and special.inside() then FIRST_HOUSE else level
    end)
end

-- Whether who plays now has no house yet and no place is left for one: with these homes standing, the game would take the
-- tent from the pockets and put it nowhere
function special.needsRoom()
    if not homes.parts() then
        return false
    end
    for slot = 0, SLOTS - 1 do
        if special.isFree(slot) and not special.find(slot) then
            return false
        end
    end
    return not Home.houseOf(mem.temp(4), Home.whoPlays())
end

return special
