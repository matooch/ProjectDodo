-- Timmy and Tommy are in their home (features/special_homes.luau) while Nook's Cranny is closed: the shop closes at night as in
-- the game once they have one. Nothing of it is in the save. docs/island_plus/HOMES.md says how it was found.
local acnh = require("@acnh")
local clock = require("./clock")
local special = require("./special_homes_game")
local rules = require("./twins_rules")

local SLOT, STAGE = 6, "PlayerHouse6" -- the twins' home, and the first room of it
local SHOP = 0 -- Nook's Cranny in clock's table of hours
local TWINS = { "rcm", "rct" } -- Timmy, Tommy
local NPC = 10 -- the profile of every character
local NAME_SIZE = 0x80
local SPACE = 10 -- one place of a room's floor
local CHECK = 30 -- frames between two looks at whether the home stands
-- They walk about as villagers do, and answer with a short conversation of theirs: one message, and what it says is ours
local AT_HOME = {
    StateName = "cBlockWander", TalkEventFlowName = "SNPC_rcm_00_Common", TalkEntryPointName = "rcm_Common_End",
}
local MESSAGE = "TalkSNpc/rcm/SP_rcm_00_common:905"
local STRING, NAME_STRING = 0x4ab2020, 0x4ab2d88 -- where the vtables of the game's strings are
local HOURS_NAME = 0xd0 -- in the question for a shop's hours

local types = acnh.define({
    TwinsMake = { -- what an actor is made from
        size = 0xd8,
        fields = {
            parent = "0x0 u32", profile = "0x4 u32", position = "0x8 vec3", scale = "0x14 f32", angle = "0x18 u32",
            nameVtable = "0x30 ptr", name = "0x38 ptr", nameSize = "0x40 s32", nameText = "0x44 u8[128]", heap = "0xc8 u32",
        },
    },
    TwinsHome = {
        functions = {
            make = "0x6402e0 u32(ptr actorMgr, TwinsMake* from, u32 parent, bool onlyHere)",
            delete = "0x5fb3d0 void(ptr actor)",
            isClosed = "0xfafca8 bool(ptr question)", -- Early Bird and Night Owl counted in
            showText = "0x1aa33e4 void(ptr reader, WideBuffer* text)",
        },
    },
})
local Home = types.TwinsHome

local twins = {
    title = "The twins at home",
    settings = {
        { "twins_home", true, name = "Timmy and Tommy at home", info = "Once they have one: Nook's Cranny closes at night" },
    },
}

local question
local function isShopClosed()
    if not question then
        question = mem.alloc(0xe0)
        mem.write("u64", question + HOURS_NAME, mem.read("u64", game.base + STRING) + 0x10)
        mem.write("u64", question + HOURS_NAME + 8, question)
        for i, byte in { string.byte("Market\0", 1, -1) } do
            mem.write("u8", question + i - 1, byte)
        end
    end
    return Home.isClosed(question)
end

local function make(parent, label, x, z)
    -- The other half of the name is how they behave: AT_HOME, and they look at who comes
    local name = `{label}/AIC:Special/AIF:AI_NPC_Rct`
    local from = types.TwinsMake.temp()
    for at = from._address, from._address + types.TwinsMake.size - 4, 4 do
        mem.write("u32", at, 0)
    end
    from.parent, from.profile, from.scale, from.heap = parent, NPC, 1, 7
    from.position = vector.create(x, 0, z)
    from.nameVtable = mem.read("u64", game.base + NAME_STRING) + 0x10
    from.name, from.nameSize = from._address + 0x44, NAME_SIZE
    for i = 1, #name do
        mem.write("u8", from._address + 0x43 + i, string.byte(name, i))
    end
    return Home.make(types.ActorMgr.instance()._address, from, parent, false)
end

local function theirs()
    local found = {}
    for _, npc in acnh.actors("NpcActor") do
        if table.find(TWINS, string.match(npc.name:text(), "^[^/]+")) then
            table.insert(found, npc)
        end
    end
    return found
end

-- The floor of the room: its back left corner and its size in spaces
local function floor()
    for _, part in acnh.actors("IndoorActorParts") do
        local x, z = string.match(part.name:text(), "^RoomMdlFloor(%d+)x(%d+)/FLOOR:")
        if x then
            local width, height = tonumber(x), tonumber(z)
            local middle = part.spawnPosition
            return middle.x - width * SPACE / 2, middle.z - height * SPACE / 2, width, height
        end
    end
    return nil
end

local function isEmpty(x, z)
    for _, dx in { 1, 6 } do
        for _, dz in { 1, 6 } do
            local item = acnh.itemAt(vector.create(x + dx, 0, z + dz))
            if item and not string.find(item:kind() or "", "^Rug") then
                return false
            end
        end
    end
    return true
end

local function arrive()
    local left, back, width, height = floor()
    local mgr = acnh.actors("NpcActorMgr")[1]
    if not left or not mgr then
        return false
    end
    local doorX, me = width // 2, acnh.player().body.position
    local a, b = rules.spots(width, height, function(x, z)
        local cornerX, cornerZ = left + (x - 1) * SPACE, back + (z - 1) * SPACE
        local isMe = me.x >= cornerX and me.x < cornerX + SPACE and me.z >= cornerZ and me.z < cornerZ + SPACE
        return isEmpty(cornerX, cornerZ) and (not isMe or x == doorX and z == height)
    end, doorX, height)
    if a then
        for i, at in { a, b } do
            make(mgr.handle, TWINS[i], left + (at.x - 0.5) * SPACE, back + (at.z - 0.5) * SPACE)
        end
    end
    return true
end

function twins.setup(ctx)
    local stands = false
    local function isOn()
        return ctx.settings.twins_home and ctx.active()
    end
    local function isHere()
        return isOn() and stands and acnh.stage() == STAGE
    end

    clock.mayClose(SHOP, function()
        return stands and isOn()
    end)

    local isDecorating, isDecorated = false, false
    local wereHere = false -- before the decorating mode
    local decided = false -- who is home was decided for this visit
    local turn, saying = 0, false

    local function begin()
        isDecorating = true
        if isHere() then
            local both = theirs()
            wereHere = #both > 0
            for _, one in both do
                Home.delete(one._address)
            end
        end
    end
    local function finish()
        if isDecorating and isHere() then
            decided, isDecorated = false, true
        end
        isDecorating = false
    end
    types.InteriorGuideSeq.enterAppear:after(begin)
    types.InteriorGuideSeq.enterDisappear:after(finish)

    -- At home their words are ours, and nothing is sold
    acnh.actions.NpcChangeAIState.run:replace(function(original, action, place)
        if not isHere() or action:get("TalkEventFlowName") ~= "SNPC_rct" then
            return original(action, place)
        end
        -- The flow is the game's own copy, which it reads again elsewhere: what was there goes back
        local were = {}
        for name, value in AT_HOME do
            were[name] = action:get(name)
            action:set(name, value)
        end
        original(action, place)
        for name, value in were do
            action:set(name, value)
        end
    end)
    acnh.actions.OpenMessageWindow.start:before(function(action)
        saying = isHere() and action:get("MessageID") == MESSAGE
    end)
    Home.showText:before(function(_, text)
        if not saying then
            return
        end
        saying = false
        local units = rules.units(rules.line(types.GameClock.instance().now.hour, isShopClosed(), isDecorated, turn))
        turn += 1
        isDecorated = false
        for i, unit in units do
            if i <= text.capacity then
                mem.write("u16", mem.read("u64", text._address + 8) + (i - 1) * 2, unit)
            end
        end
    end)

    local frame = 0
    game.onFrame(function()
        frame += 1
        if frame % CHECK == 0 then
            local did = stands
            stands = acnh.land() ~= nil and special.find(SLOT) ~= nil
            if stands ~= did then
                return -- the clock has to let the shop close first
            end
        end
        if acnh.stage() ~= STAGE or not acnh.player() then
            decided, isDecorating, wereHere = false, false, false
            return
        end
        if decided or isDecorating or not isHere() then
            return
        end
        local areHome = wereHere or acnh.flag("MarketBuilt") ~= 0 and isShopClosed()
        decided = not areHome or #theirs() > 0 or arrive()
    end)
end

return twins
