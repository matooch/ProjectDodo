-- Building without waiting for tomorrow (brief O2). A paid bridge or incline, a placed move, a demolition and a player's
-- house (built, extended, another outside) are carried out as soon as the player is free, by the game's own overnight steps for that one entry; then the island is loaded
-- again around the player, the same day, which makes the new models, ground and collision. With the order done, its
-- "one at a time" flags are clear, so the next can follow at once.
--
-- For other features, require("./construction"):
--   list()          every entry of the island's structures: { { index, id, x, z, angle, reserved, site, doomed, free }, ... }
--   pending()       those that wait for the night
--   finish(index)   carries out one that waits, without loading the island again: true when it did something
--   finishAll()     all of them, and loads the island again: how many
--   reload()        loads the island again where the player stands: false when it cannot now
--   settle()        once the island is back, buildings that came can be walked against, and those that went no longer (reload does it)
--   wasFree()       the same, looked at once a frame
--   isFree()        whether the player just stands or walks on the island, with nothing else going on
--   housesPending(), finishHouse(index)   the same for the players' houses, by the house's number, 0 to 7
--   room(kind)      free entries left of the 47, how many of BRIDGE or SLOPE stand (sites too)
-- Call them from a hook or an onFrame function, not in an online session (ctx.active()).
local acnh = require("@acnh")
local types = acnh.define({
    -- One structure as the game passes it around
    StructureRow = {
        size = 0x28,
        fields = {
            vtable = "0x0 ptr", flags = "0x8 u8", kind = "0xc s32", cellVtable = "0x10 ptr",
            x = "0x18 s32", z = "0x1c s32", angle = "0x20 s32", free = "0x24 u16",
        },
    },
    -- What the overnight step runs for each entry
    MoveStep = {
        size = 0x10, fields = { vtable = "0x0 ptr", island = "0x8 ptr" },
        methods = { run = "0x29de3f0 void(StructureRow* row)" },
    },
    BuildStep = {
        size = 0x20, fields = { vtable = "0x0 ptr", island = "0x8 ptr", built = "0x10 ptr", change = "0x18 ptr" },
        methods = { run = "0x29df334 bool(StructureRow* row, s32 index)" },
    },
    StageFade = {
        size = 0x18, fields = { out = "0x0 s32", into = "0x4 s32", color = "0x8 u32", outSpeed = "0xc f32", inSpeed = "0x10 f32" },
    },
    Construction = {
        functions = {
            house = "0x26f41d0 void(SavePlayerHouse* house, DayChange* change, u32 index)", -- the night of one house
            houseFlag = "0x263cd90 u32(u32 index, SafeString* key)",
            forgetMove = "0xce3b04 void(ptr action, ptr place)", -- the StructureMoveSaveIndex action's run
            clearOrder = "0x29de1d4 void()", -- the bridge or incline order: its flags, donors and fund
            -- Reads anew which ground is what, and where the buildings are: the game's own, after one is put up (0x298cc40)
            survey = "0x1284d80 void()",
            reenter = "0x2819700 bool(ptr player, vec3* position, ptr angle, StageFade* fade, ptr reason)",
        },
    },
})

local ROW_VTABLE, CELL_VTABLE, MOVE_VTABLE, BUILD_VTABLE = 0x499ce20, 0x47f9750, 0x499fc60, 0x499fcb0
local FIELDS, MAIN_FIELD = 0x509d040, 0x38 -- the field manager; its main island
local PARAMS = 0x5535578 -- the parameter tables; StructureInfoParam's { id u16, index s32 }
local REENTER_AT = 0x54c10d0 + 0xcc
local COUNT = 47
local BRIDGE, SLOPE = 0x1a, 0x1b
local RESERVED, SITE, DOOMED = 1, 2, 4
local HOUSES, LAST_LEVEL = 8, 8
local REFORM = 1 -- in PlayerHouseFlag: another outside was ordered
local FORGET = 2 -- the StructureMoveSaveIndex action's IndexType that forgets which structure moves, at 0xd8
local NO_ANGLE = -0x80000000

local construction = { BRIDGE = BRIDGE, SLOPE = SLOPE, COUNT = COUNT }

local function island()
    local fields = mem.read("u64", game.base + FIELDS)
    local field = fields ~= 0 and mem.read("u64", fields + MAIN_FIELD) or 0
    return if field ~= 0 then field + 0x148 else nil
end

-- What the game calls a structure in its lists, by its UniqueID
local kinds
local function kindOf(id)
    if not kinds then
        local tables = mem.read("u64", game.base + PARAMS)
        local count, at = mem.read("u32", tables + 0x1df8), mem.read("u64", tables + 0x1e00)
        kinds = {}
        for i = 0, count - 1 do
            kinds[mem.read("u16", at + i * 8)] = mem.read("s32", at + i * 8 + 4)
        end
    end
    return kinds[id]
end

local function saved()
    local land = acnh.land()
    return land and land.MainField.MainFieldStructure.StructureList
end

local function entry(list, index)
    local s = list[index]
    local flags = s.Bit
    return {
        index = index, id = s.StructureIndexUniqueID, x = s.BaseUnitX, z = s.BaseUnitZ, angle = s.Angle, free = s.FreeData,
        flags = flags, kind = kindOf(s.StructureIndexUniqueID), reserved = bit32.btest(flags, RESERVED),
        site = bit32.btest(flags, SITE), doomed = bit32.btest(flags, DOOMED),
    }
end

function construction.list()
    local list, found = saved(), {}
    if list then
        for i = 0, COUNT - 1 do
            if list[i].StructureIndexUniqueID ~= 0 then
                table.insert(found, entry(list, i))
            end
        end
    end
    return found
end

local function isCrossing(one)
    return one.kind == BRIDGE or one.kind == SLOPE
end

-- Whether the night would change this one
local function waits(one)
    if one.reserved then
        return acnh.flag("RcoMoveReservedAnyone") == 2
    elseif not isCrossing(one) then
        return false
    end
    local status = acnh.flag("RcoBuildBridgeSlopeStatusCounter")
    return one.doomed or one.site and (status == 3 or status == 4)
end

function construction.pending()
    local found = {}
    for _, one in construction.list() do
        if waits(one) then
            table.insert(found, one)
        end
    end
    return found
end

function construction.room(kind)
    local all, standing = construction.list(), 0
    for _, one in all do
        standing += if one.kind == kind then 1 else 0
    end
    return COUNT - #all, standing
end

function construction.finish(index)
    local list, holder = saved(), island()
    if not list or not holder or index < 0 or index >= COUNT or list[index].StructureIndexUniqueID == 0 then
        return false
    end
    local one = entry(list, index)
    if not waits(one) then
        return false
    end
    local row = types.StructureRow.temp()
    row.vtable, row.cellVtable = game.base + ROW_VTABLE, game.base + CELL_VTABLE
    row.flags, row.kind, row.x, row.z, row.angle, row.free = one.flags, one.kind, one.x, one.z, one.angle, one.free
    if one.reserved then
        local step = types.MoveStep.temp()
        step.vtable, step.island = game.base + MOVE_VTABLE, holder
        step:run(row)
        -- What the morning does after a move
        for _, resident in acnh.players() do
            resident:setFlag("RcoMoveHouseReserved", 0)
        end
        acnh.setFlag("RcoMoveReservedKind", 0)
        acnh.setFlag("RcoMoveReservedAnyone", 0)
        local action = mem.temp(0xe0)
        mem.write("s32", action + 0xd8, FORGET)
        types.Construction.forgetMove(action, 0)
        return true
    end
    local built, change = types.StructureRow.temp(), types.DayChange.temp()
    change.days = 1 -- a ceremony can be held for what was built
    local step = types.BuildStep.temp()
    step.vtable, step.island = game.base + BUILD_VTABLE, holder
    step.built, step.change = built._address, change._address
    step:run(row, index)
    if one.site then
        if acnh.flag("RcoBuildBridgeSlopeStatusCounter") == 3 then
            for _, resident in acnh.players() do
                resident:setFlag("ContributedTodaysCeremonyBridgeorSlope", resident:flag("ContributedBuildBridgeorSlope"))
            end
        end
        types.Construction.clearOrder()
    end
    if one.doomed then
        acnh.setFlag("RcoDeleteBridgeSlopeReservedAnyone", 0)
    end
    return true
end

local function houseWaits(house, index)
    if bit32.btest(house.PlayerHouseFlag, REFORM) then
        return true
    end
    local level = house.HouseLevel.Enum
    return level < LAST_LEVEL and types.Construction.houseFlag(index, `HouseOrder{level}`) ~= 0
end

local function houses()
    local land = acnh.land()
    return land and land.PlayerHouseList.HouseList
end

function construction.housesPending()
    local list, found = houses(), {}
    for index = 0, if list then HOUSES - 1 else -1 do
        if houseWaits(list[index], index) then
            table.insert(found, index)
        end
    end
    return found
end

function construction.finishHouse(index)
    local list = houses()
    if not list or index < 0 or index >= HOUSES or not houseWaits(list[index], index) then
        return false
    end
    local house, change = list[index], types.DayChange.temp()
    change.days = 1
    types.Construction.house(house, change, index)
    for i = 0, 1 do
        local number = house.PlayerList[i]
        local resident = number >= 0 and acnh.resident(number)
        if resident then
            resident:setFlag("RcoOrderedHouseBuilt", 0)
            resident:setFlag("RcoChangeHouseDesignReserved", 0)
        end
    end
    return true
end

function construction.isFree()
    local me = acnh.player()
    -- While the island loads the player is there before what holds its state is
    if not me or not me.states or acnh.stage() ~= "MainField" then
        return false
    end
    local state = me:state()
    return state == "wait" or state == "move" or state == "turn"
end

-- The same, looked at once a frame however many ask: for what waits until the player has been free for a while
local isKnownFree
game.onFrame(function()
    isKnownFree = nil
end)

function construction.wasFree()
    if isKnownFree == nil then
        isKnownFree = construction.isFree()
    end
    return isKnownFree
end

function construction.reload()
    local me = acnh.player()
    if not me or acnh.stage() ~= "MainField" then
        return false
    end
    local player, angle, fade, reason = types.StructureRow.temp(), types.StructureRow.temp(), types.StageFade.temp(), types.StructureRow.temp()
    mem.write("u8", player._address, me.index)
    mem.write("s32", angle._address, NO_ANGLE)
    fade.outSpeed, fade.inSpeed = 1, 1
    local ok = types.Construction.reenter(player._address, me.body.position, angle._address, fade, reason._address)
    if ok then
        mem.write("s32", game.base + REENTER_AT, 0)
        construction.settle()
    end
    return ok
end

-- What can be walked on is kept from the island's first load of the day, also when it is loaded again
local toSettle, wasAway, free = false, false, 0
local SETTLE_AFTER = 10 -- frames the player has been free

function construction.settle()
    toSettle, wasAway, free = true, false, 0
end

game.onFrame(function()
    if not toSettle then
        return
    elseif not construction.isFree() then
        wasAway, free = true, 0
        return
    end
    free += 1
    if free >= (if wasAway then SETTLE_AFTER else 20 * SETTLE_AFTER) then -- it may not have left, or not yet
        toSettle = false
        types.Construction.survey()
    end
end)

function construction.finishAll()
    local done = 0
    -- A move changes other entries too: look again after each
    for _ = 1, COUNT do
        local one = construction.pending()[1]
        if not one or not construction.finish(one.index) then
            break
        end
        done += 1
    end
    for _, index in construction.housesPending() do
        done += if construction.finishHouse(index) then 1 else 0
    end
    if done > 0 then
        construction.reload()
    end
    return done
end

construction.title = "Construction"
construction.settings = {
    { "construction_instant", true, name = "Instant construction",
        info = "Paid bridges and inclines, moves and demolitions are done at once, as many a day as you like" },
}

local CALM = 45 -- frames the player has been free, so no scene is about to go on

function construction.setup(ctx)
    local calm = 0
    game.onFrame(function()
        if not ctx.settings.construction_instant or not construction.wasFree() or not ctx.active() then
            calm = 0
            return
        end
        calm += 1
        if calm >= CALM and calm % CALM == 0 and construction.finishAll() > 0 then
            calm = 0
        end
    end)
end

return construction
