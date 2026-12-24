-- The things on the island's ground in the running game (3.0.3): reading them, and taking away and putting down many at once.
--
-- All of it goes through the game's own functions (the layers' put and clear, the furniture manager's taking away, the storage's
-- put and its writing of a slot): they note what changed for the save, and the field shows it.
local acnh = require("@acnh")
local ground = require("./terrain_game")
local types = acnh.types

local things = {}

local EMPTY, FILLER = 0xfffe, 0xfffd
local FIRST = ground.FIRST * 2 -- the layers' cell where the map starts
local SET_SLOT = 0x257c820 -- of the storage: (player, slot, item, nil), as its page takes one out
local TURN = 3 -- the bits of an item's third byte that say where it faces
local ITEM = types.SaveItemName.size

-- ---- what an item is ----

local kinds = {} -- by id: { name, areas, turns, sort }

-- An item of two words, for as long as mem.temp's
local function itemOf(first, second)
    local item = types.SaveItemName.temp()
    mem.write("u32", item._address, first)
    mem.write("u32", item._address + 4, second)
    return item
end
things.itemOf = itemOf

local function turnedTo(first, dir)
    return bit32.bor(bit32.band(first, bit32.bnot(bit32.lshift(TURN, 16))), bit32.lshift(dir, 16))
end

-- sort: "furniture", "item" (what can be dropped), "nature" (what grows, stones and the like: no item of a pocket) or "fixed"
local function kindOf(first, second)
    local id = bit32.band(first, 0xffff)
    local kind = kinds[id]
    if kind then
        return kind
    end
    local item = itemOf(first, second)
    local furniture = item:accessor():isFurniture()
    kind = { areas = {}, turns = furniture, sort = if furniture then "furniture" elseif item:row() then "item" else "nature" }
    if item:kind() == "HousePost" then -- a home's mailbox
        kind.sort = "fixed"
    end
    local space = types.ItemArea.temp()
    for dir = 0, 3 do
        if furniture then
            mem.write("u32", item._address, turnedTo(first, dir))
        end
        space.minX, space.minZ, space.maxX, space.maxZ = 0, 0, 0, 0
        space:measure(item)
        kind.areas[dir] = { space.minX, space.minZ, space.maxX, space.maxZ }
    end
    local ok, name = pcall(function()
        return itemOf(first, second):name()
    end)
    kind.name = if ok and name ~= "" and kind.sort ~= "nature" then name else "Something that grows or stands here"
    kinds[id] = kind
    return kind
end

-- ---- reading ----

local function layerOf(index)
    return types.FieldItemMgr.instance().field.layers[index].layer
end

local function thingOf(first, second, x, z, layer)
    local kind = kindOf(first, second)
    return {
        x = x, z = z, layer = layer, first = first, second = second, id = bit32.band(first, 0xffff),
        areas = kind.areas, turns = kind.turns, sort = kind.sort, name = kind.name,
        dir = if kind.turns then bit32.extract(first, 16, 2) else 0,
    }
end

-- Every thing on the ground and on top of another
function things.read()
    local all = {}
    for index = 0, 1 do
        local layer = layerOf(index)
        local grid = layer.cells:grid()
        local zero = tonumber(grid:offset(0, 0))
        local row, size = tonumber(grid:offset(0, 1)) - zero, tonumber(grid:offset(1, 0)) - zero
        local start = grid.save + zero
        local left, top = FIRST - layer.originX, FIRST - layer.originZ
        local across, down = math.min(ground.WIDTH * 2, grid:width() - left), math.min(ground.HEIGHT * 2, grid:height() - top)
        for z = math.max(-top, 0), down - 1 do
            local at = start + (z + top) * row + left * size
            for x = math.max(-left, 0), across - 1 do
                local first = mem.read("u32", at + x * size)
                if bit32.band(first, 0xffff) < FILLER then
                    table.insert(all, thingOf(first, mem.read("u32", at + x * size + 4), x, z, index))
                end
            end
        end
    end
    return all
end

local WATER = 0x1 -- of the field's flags
local HOMES, HOME, OTHER = 18, 3, 4 -- a building's ids up to there are homes; cells kept free from a home's middle, and another's

-- What decorating_edit.fits takes
function things.world(all)
    local blocked = ground.taken(things.reach, 0)
    for i, flags in ground.flags() do
        if bit32.btest(flags, WATER) then
            blocked[i] = "Water"
        elseif not things.isGround(flags) then
            blocked[i] = blocked[i] or "Nothing can stand here"
        end
    end
    return { width = ground.WIDTH, height = ground.HEIGHT, things = all, level = ground.read().level, blocked = blocked }
end

function things.reach(structure)
    return if structure.StructureIndexUniqueID <= HOMES then HOME else OTHER
end

function things.isGround(flags)
    return bit32.btest(flags, 0x100) and bit32.band(flags, 0x2a00) ~= 0x2a00
end

-- ---- changing ----

local function cellOf(thing)
    local at = types.FieldCell.temp()
    at.x, at.z = thing.x + FIRST, thing.z + FIRST
    return at
end

local function wordsAt(thing)
    local layer = layerOf(thing.layer)
    local grid = layer.cells:grid()
    local at = grid.save + grid:offset(thing.x + FIRST - layer.originX, thing.z + FIRST - layer.originZ)
    return mem.read("u32", at), mem.read("u32", at + 4)
end

local function isThere(thing)
    local first, second = wordsAt(thing)
    return first == thing.first and second == thing.second
end

-- Has the furniture outdoors made again from what the layers have
local function rescan()
    for _, manager in acnh.actors("FtrActorMgr") do
        for _, child in manager.children:items() do
            if acnh.is(child._address, "FtrActorMgrModeOutdoor") then
                local outdoor = types.FtrActorMgrModeOutdoor(child._address)
                outdoor.rescanAsked, outdoor.rescanSeen = true, true
            end
        end
    end
end

local function takeAway(thing)
    local at, layer = cellOf(thing), mem.temp(4)
    if thing.sort == "furniture" then
        mem.write("u32", layer, thing.layer)
        for _, manager in acnh.actors("FtrActorMgr") do
            types.FtrActorMgr(manager._address):remove(layer, at, mem.temp(4))
        end
    else
        layerOf(thing.layer):clear(at)
        at:redraw(0)
    end
    return bit32.band((wordsAt(thing)), 0xffff) == EMPTY
end

-- The thing as the game then has it, nil when it did not take it
local function putDown(thing)
    local first = if thing.turns then turnedTo(thing.first, thing.dir) else thing.first
    local at = cellOf(thing)
    if not layerOf(thing.layer):put(itemOf(first, thing.second), at) then
        return nil
    end
    if thing.sort ~= "furniture" then
        at:redraw(0)
    end
    local other = table.clone(thing)
    other.first, other.second = wordsAt(thing)
    return other
end

local function inOrder(list, first)
    local sorted = {}
    for layer = first, 1 - first, 1 - 2 * first do
        for _, thing in list do
            if thing.layer == layer then
                table.insert(sorted, thing)
            end
        end
    end
    return sorted
end

-- Takes `away` from the ground and puts `add` there: all or nothing. The things as they are now, or nil and why
function things.change(away, add)
    if not ground.field() then
        return nil, "Only on the island"
    end
    for _, thing in away do
        if not isThere(thing) then
            return nil, "Something is not there any more"
        end
    end
    local gone, put = {}, {}
    local function fail(why)
        for n = #put, 1, -1 do
            takeAway(put[n])
        end
        for n = #gone, 1, -1 do
            if not putDown(gone[n]) then
                print(`island_plus: could not put {gone[n].name} back at {gone[n].x}, {gone[n].z}`)
            end
        end
        rescan()
        return nil, why
    end
    for _, thing in inOrder(away, 1) do -- what stands on others first
        if not takeAway(thing) then
            return fail(`{thing.name} cannot be taken`)
        end
        table.insert(gone, thing)
    end
    for _, thing in inOrder(add, 0) do
        local made = putDown(thing)
        if not made then
            return fail(`{thing.name} does not fit`)
        end
        table.insert(put, made)
    end
    rescan()
    return put
end

-- ---- the storage ----

local function player()
    local me = acnh.me()
    local number = me and mem.temp(4)
    if number then
        mem.write("u32", number, me.index)
    end
    return me, number
end

-- Its slots' items, by slot: two words each
local function slots(me)
    local number = me.index
    local first = types.Storage.item(number, 0)
    local all = {}
    for slot = 0, things.SLOTS - 1 do
        local at = first._address + slot * ITEM
        all[slot] = { mem.read("u32", at), mem.read("u32", at + 4) }
    end
    return all
end
things.SLOTS = 9000

function things.canStore(thing)
    return thing.sort == "furniture"
        or thing.sort == "item" and bit32.extract(thing.first, 16, 8) == 0 -- not one that is buried or the like
end

-- Puts things from the ground in the storage: { { slot, first, second } }, why not all of them, and which. Or nil and why
function things.store(list)
    local me = player()
    if not me then
        return nil, "Nobody to store it for"
    end
    if types.Storage.freeSlots(me.index) < #list then
        return nil, "The storage is full"
    end
    local before = slots(me)
    local ok, why = things.change(list, {})
    if not ok then
        return nil, why
    end
    local done = {}
    for n, thing in list do
        local first = if thing.turns then turnedTo(thing.first, 0) else thing.first
        if types.Storage.put(me.index, itemOf(first, thing.second)) then
            table.insert(done, thing)
        else
            for back = n, #list do -- those that are not in go back where they were
                putDown(list[back])
            end
            rescan()
            why = "The storage does not take all of it"
            break
        end
    end
    local stored = {}
    for slot, now in slots(me) do
        local old = before[slot]
        if (now[1] ~= old[1] or now[2] ~= old[2]) and bit32.band(old[1], 0xffff) == EMPTY then
            table.insert(stored, { slot = slot, first = now[1], second = now[2] })
        end
    end
    return stored, why, done
end

-- Takes those out again and puts the things back where they were. Nothing is done unless all of them are still there
function things.unstore(stored, list)
    local me, number = player()
    if not me then
        return nil, "Nobody to take it from"
    end
    if #stored ~= #list then
        return nil, "They are on stacks in the storage now"
    end
    local now, used, from = slots(me), {}, {}
    for _, one in stored do
        local found
        local function look(slot)
            local has = now[slot]
            if not found and not used[slot] and has[1] == one.first and has[2] == one.second then
                found = slot
            end
        end
        look(one.slot)
        for slot = 0, things.SLOTS - 1 do -- the storage was sorted
            if found then
                break
            end
            look(slot)
        end
        if not found then
            return nil, "Something is not in the storage any more"
        end
        used[found] = true
        table.insert(from, found)
    end
    local put, why = things.change({}, list)
    if not put then
        return nil, why
    end
    for _, slot in from do
        game.call(game.base + SET_SLOT, "b(pupp)", number, slot, itemOf(EMPTY, 0), 0)
    end
    return put
end

return things
