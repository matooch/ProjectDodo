-- Characters of the game at home in the homes of features/special_homes.luau: made as the player comes in, gone with the room,
-- walking about and saying lines of ours. Nothing of it is in the save. docs/island_plus/HOMES.md says how it was found.
--
-- While the mod loads, add(ctx, one) with
--   slot        the player house they live in; they are in its first room
--   labels      who: one or two of the game's labels ("rcm")
--   isOn()      the settings
--   areHome()   asked once a visit: whether they are in
--   line(turn, isDecorated)     what the one who is spoken to says, and how the other ends it (or nil)
--   dress()     before they are made (or nil)
-- stands(slot): whether that home is on the island, looked at twice a second
local acnh = require("@acnh")
local special = require("./special_homes_game")
local rules = require("./at_home_rules")

local NPC = 10 -- the profile of every character
local NAME_SIZE = 0x80
local SPACE = 10 -- one place of a room's floor
local CHECK = 30 -- frames between two looks at which homes stand
-- They walk about as villagers do, and answer with a short conversation: one message, and what it says is ours
local FLOW = "SNPC_rct" -- the one of how they behave, AI_NPC_Rct: it waits, and looks at who comes
local AT_HOME = {
    StateName = "cBlockWander", TalkEventFlowName = "SNPC_rcm_00_Common", TalkEntryPointName = "rcm_Common_End",
}
local MESSAGE = "TalkSNpc/rcm/SP_rcm_00_common:905"
local NAME_STRING = 0x4ab2d88 -- where the vtable of the game's string of 0x80 is

local types = acnh.define({
    AtHomeMake = { -- what an actor is made from
        size = 0xd8,
        fields = {
            parent = "0x0 u32", profile = "0x4 u32", position = "0x8 vec3", scale = "0x14 f32", angle = "0x18 u32",
            nameVtable = "0x30 ptr", name = "0x38 ptr", nameSize = "0x40 s32", nameText = "0x44 u8[128]", heap = "0xc8 u32",
        },
    },
    AtHome = {
        functions = {
            make = "0x6402e0 u32(ptr actorMgr, AtHomeMake* from, u32 parent, bool onlyHere)",
            delete = "0x5fb3d0 void(ptr actor)",
            showText = "0x1aa33e4 void(ptr reader, WideBuffer* text)",
        },
    },
})
local Home = types.AtHome

local atHome = { NPC = NPC, make = Home.make }
local all, standing = {}, {}

function atHome.stands(slot)
    return standing[slot] == true
end

local function make(parent, label, x, z)
    -- The other half of the name is how they behave
    local name = `{label}/AIC:Special/AIF:AI_NPC_Rct`
    local from = types.AtHomeMake.temp()
    for at = from._address, from._address + types.AtHomeMake.size - 4, 4 do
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

-- The characters with one of these labels who are where the player is
function atHome.present(labels)
    local found = {}
    for _, npc in acnh.actors("NpcActor") do
        if table.find(labels, string.match(npc.name:text(), "^[^/]+")) then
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

local function arrive(one)
    local left, back, width, height = floor()
    local mgr = acnh.actors("NpcActorMgr")[1]
    if not left or not mgr then
        return false
    end
    local doorX, me = width // 2, acnh.player().body.position
    local find = if #one.labels == 1 then rules.spot else rules.spots
    local places = { find(width, height, function(x, z)
        local cornerX, cornerZ = left + (x - 1) * SPACE, back + (z - 1) * SPACE
        local isMe = me.x >= cornerX and me.x < cornerX + SPACE and me.z >= cornerZ and me.z < cornerZ + SPACE
        return isEmpty(cornerX, cornerZ) and (not isMe or x == doorX and z == height)
    end, doorX, height) }
    if #places == #one.labels then
        if one.dress then
            one.dress()
        end
        for i, at in places do
            make(mgr.handle, one.labels[i], left + (at.x - 0.5) * SPACE, back + (at.z - 0.5) * SPACE)
        end
    end
    return true
end

local function setup(ctx)
    -- Whose home the player is in, when they may be there
    local function here()
        local stage = acnh.stage()
        for _, one in all do
            if stage == one.stage and standing[one.slot] and one.isOn() and ctx.active() then
                return one
            end
        end
        return nil
    end

    local isDecorating, isDecorated = false, false
    local wereHere = false -- before the decorating mode
    local decided = nil -- the home where who is in was decided for this visit
    local turn, speaker = 0, nil

    types.InteriorGuideSeq.enterAppear:after(function()
        isDecorating = true
        local one = here()
        if one then
            local present = atHome.present(one.labels)
            wereHere = #present > 0
            for _, npc in present do
                Home.delete(npc._address)
            end
        end
    end)
    types.InteriorGuideSeq.enterDisappear:after(function()
        if isDecorating and here() then
            decided, isDecorated = nil, true
        end
        isDecorating = false
    end)

    -- At home their words are ours, and nothing is sold
    acnh.actions.NpcChangeAIState.run:replace(function(original, action, place)
        if not here() or action:get("TalkEventFlowName") ~= FLOW then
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
        local one = here()
        speaker = if one and action:get("MessageID") == MESSAGE then one else nil
    end)
    Home.showText:before(function(_, text)
        local one = speaker
        if not one then
            return
        end
        speaker = nil
        local units = rules.units(one.line(turn, isDecorated))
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
            local isNew = false
            for _, one in all do
                local now = acnh.land() ~= nil and special.find(one.slot) ~= nil
                isNew = isNew or now ~= atHome.stands(one.slot)
                standing[one.slot] = now
            end
            if isNew then
                return -- the clock has to let the shop close first
            end
        end
        if frame % 5 ~= 0 then
            return -- who is home changes with the hour and with the doors
        end
        local one = if acnh.player() then here() else nil
        if not one then
            decided, isDecorating, wereHere, isDecorated = nil, false, false, false
            return
        end
        if decided == one or isDecorating then
            return
        end
        if not (wereHere or one.areHome()) or #atHome.present(one.labels) > 0 or arrive(one) then
            decided = one
        end
    end)
end

function atHome.add(ctx, one)
    one.stage = `PlayerHouse{one.slot}`
    table.insert(all, one)
    if #all == 1 then
        setup(ctx)
    end
end

return atHome
