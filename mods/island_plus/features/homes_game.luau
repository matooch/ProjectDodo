-- The game's own remodelling of a villager's home (Tom Nook inside the house, the furniture catalogue, walls, floor, the
-- outside), which it has for those who finished the add-on. This opens it for any villager, comes back to where the
-- player stood, and moves in what the game would move in overnight. docs/island_plus/HOMES.md says how it was found.
--
--   list()                 the villagers with a house: { index, id, name, tent }
--   enter(index)           goes to that villager's home to edit it; false when the game cannot change the stage now
--   leave(position)        goes back to the island
--   finish(index)          what was planned becomes the house: returns inside, outside (what changed)
--   go(stage, position, kind, way)   any stage change; homes.ROOM, FIELD and DOOR are the kinds and the way
--   parts()                the parts of the land's save, for trackers; nil on somebody else's island
--   write(tracker, size, change)     change(address) of a part of the save, with the save told of it
local acnh = require("@acnh")

local STAGE_READY = 0x5594de0 -- the game's usual fade, 22 bytes
local STRING_VTABLE = 0x4ab2020
local LAND = 0x4ab46b0
local CARDS, PICKED = 0x4ab2230, 0x80 -- what the screens chose last; in it the villager's number
-- Per villager's house and per villager's planned room: the tracker of that part of the save { .., base, offset, .., callbacks }
local HOUSES, HOUSE_STEP, HOUSE_SIZE = 0x1962d8, 0x10d8, 0x12e8
local PLANS, PLAN_STEP, PLAN_SIZE = 0x27f8b0, 0x888, 0x1104
-- In a SaveNpcHouse
local LEVEL, WALL, ORDER, DOOR_ITEM, ROOM, ORDER_ITEM, FLAG = 0x0, 0x8, 0xe, 0x1c8, 0x1d4, 0x12dc, 0x12e4
local TENT = 1
local INSIDE, OUTSIDE = "TodayReserveCoordinateHouseInterior", "TodayReserveCoordinateHouseExterior"

local types = acnh.define({
    IslandPlusHome = {
        functions = {
            getFlag = "0x2643000 s32(ptr key)",
            setFlag = "0x2643234 void(ptr key, s32 value)",
            nameHash = "0xbf7430 void(ptr out, u32 hash)",
            go = "0x2817ecc bool(ptr stage, ptr position, ptr kind, ptr way, ptr player, ptr fade)",
            houseOf = "0x2a67a30 bool(ptr out, u32 villager)",
            moveIn = "0x26c94e0 void(ptr room, ptr plan, ptr villager)",
            clearPlan = "0x26ca620 void(ptr plan)",
        },
    },
})
local Home = types.IslandPlusHome

local homes = {
    ROOM = 0x4ab2cf0, FIELD = 0x4ab2ce8, -- how the player comes in
    DOOR = 0x2ec94ec5, -- which way they look
}

local function read(address)
    return mem.read("u64", address)
end

local function virtual(object, slot, signature, ...)
    return game.call(read(read(object) + slot), signature, object, ...)
end

-- A text as the game passes it around
local function text(value)
    local at = mem.temp(17 + #value)
    mem.write("u64", at, read(game.base + STRING_VTABLE) + 0x10)
    mem.write("u64", at + 8, at + 16)
    for i = 1, #value do
        mem.write("u8", at + 15 + i, string.byte(value, i))
    end
    mem.write("u8", at + 16 + #value, 0)
    return at
end

function homes.flag(name)
    return Home.getFlag(text(name))
end

local function setFlag(name, value)
    Home.setFlag(text(name), value)
end

-- change(address) with the save told of it, as the game's own code does
function homes.write(tracker, size, change)
    local callbacks = read(tracker + 0x28)
    assert(callbacks ~= 0, "the save cannot be told of a change")
    local begin, record, done = read(callbacks + 0x10), read(callbacks + 0x20), read(callbacks + 0x18)
    local opened = begin ~= 0 and virtual(begin, 0, "b(p)")
    local base, offset = read(tracker + 8), read(tracker + 16)
    if record ~= 0 then
        local what = mem.temp(24)
        mem.write("u64", what, base)
        mem.write("u64", what + 8, offset)
        mem.write("u64", what + 16, size)
        virtual(record, 0x20, "v(pp)", what)
    end
    change(base + offset)
    if opened and done ~= 0 then
        virtual(done, 0, "v(p)")
    end
end

function homes.parts()
    local land = read(game.base + LAND)
    local global = land ~= 0 and read(land) or 0
    if global == 0 then
        return nil
    end
    local holder, online = read(global + 0x10), mem.read("u8", global + 0x453) % 2 == 1
    if online then
        return nil -- somebody else's island, or a visit
    end
    local object = read(holder)
    return virtual(object, 0x38, "p(p)") + 0x70, virtual(object, 0x30, "p(p)")
end

local function houseIndex(villager)
    local out = mem.temp(4)
    mem.write("u32", out, 0)
    return if Home.houseOf(out, villager) then mem.read("u32", out) else nil
end

local function houseOf(villager)
    local index, land = houseIndex(villager), acnh.land()
    return index and index < 10 and land and land.NpcHouseList.HouseList[index]._address, index
end

function homes.list()
    local found = {}
    for _, villager in acnh.villagers() do
        local house = houseOf(villager.index)
        if house then
            table.insert(found, {
                index = villager.index, id = villager.id, name = villager.name,
                tent = mem.read("s32", house + LEVEL) == TENT,
            })
        end
    end
    return found
end

function homes.go(stage, position, kind, way)
    local at, look, player = mem.temp(12), mem.temp(8), mem.temp(4)
    mem.write("f32", at, position.x)
    mem.write("f32", at + 4, position.y)
    mem.write("f32", at + 8, position.z)
    Home.nameHash(look, way)
    mem.write("u8", player, acnh.me().index)
    return Home.go(text(stage), at, read(game.base + kind), look, player, game.base + STAGE_READY)
end

local function forget()
    for _, name in { "NpcInteriorCoordinate", "NpcInteriorCoordinateDone", "NpcHouseCoordinateIsRetake",
        "NpcHouseCoordinateHouseDesignChanged" } do
        setFlag(name, 0)
    end
end

-- The planner of the outside is for whom was chosen on the residents' cards
local function pick(villager)
    local screens = read(read(game.base + CARDS))
    local chosen = screens ~= 0 and read(screens + 0x28) or 0
    if chosen == 0 then
        return false
    end
    mem.write("u32", chosen + PICKED, villager)
    return true
end

function homes.enter(villager)
    local index = houseIndex(villager)
    if not index or not homes.parts() or not pick(villager) then
        return false
    end
    forget()
    setFlag("UISelectedNpcVillagerIndex", villager + 1)
    setFlag("NpcInteriorCoordinate", 1)
    if not homes.go(`NpcHouse{index}`, vector.create(155, 0, 195), homes.ROOM, homes.DOOR) then
        forget()
        return false
    end
    return true
end

function homes.leave(position)
    return homes.go("MainField", position, homes.FIELD, homes.DOOR)
end

-- What the game does on the next day (0x25aa560 for the inside, 0x26caf90 for the outside), now
function homes.finish(villager)
    local me, who = acnh.me(), nil
    forget()
    for _, one in acnh.villagers() do
        if one.index == villager then
            who = one
        end
    end
    local index = houseIndex(villager)
    local landParts, otherParts = homes.parts()
    if not who or not index or not landParts then
        return false, false
    end
    local inside, outside = who:memory(me, INSIDE) ~= 0, who:memory(me, OUTSIDE) ~= 0
    local house = landParts + HOUSES + index * HOUSE_STEP
    if inside then
        local plan = otherParts + PLANS + villager * PLAN_STEP
        homes.write(house, HOUSE_SIZE, function(at)
            local number = mem.temp(4)
            mem.write("s32", number, villager)
            Home.moveIn(at + ROOM, read(plan + 8) + read(plan + 16), number)
        end)
        homes.write(plan, PLAN_SIZE, function(at)
            Home.clearPlan(at)
        end)
        who:setMemory(me, INSIDE, 0)
    end
    if outside then
        homes.write(house, HOUSE_SIZE, function(at)
            for i = 0, 4, 2 do
                mem.write("u16", at + WALL + i, mem.read("u16", at + ORDER + i))
            end
            mem.write("u64", at + DOOR_ITEM, read(at + ORDER_ITEM))
            mem.write("u8", at + FLAG, bit32.band(mem.read("u8", at + FLAG), 0xfe))
        end)
        who:setMemory(me, OUTSIDE, 0)
    end
    return inside, outside
end

return homes
