-- The island's terrain in the running game (3.0.3): what is there, what may be changed, and changing it while it shows.
--
-- The save keeps a piece per cell (10 a side, 112 by 96 of them), and the field reads it there. It is only changed with the game's
-- own function: that also notes what changed, and a save writes nothing else (what is just written there shows, and is gone or
-- half there after loading). After a change the game's own
-- steps for a dug or built cell are run for the 3 by 3 cells around: the collision, the ground's look, the grass, the models.
local acnh = require("@acnh")
local tables = require("@acnh/tables")
local tiles = require("./terrain_tiles")
local types = acnh.types

local ground = {}

local WIDTH, HEIGHT, CELL = 112, 96, 10
ground.WIDTH, ground.HEIGHT, ground.CELL = WIDTH, HEIGHT, CELL
-- A cell is 14 bytes: two parts of an id, a variation (u16 each) and turns (u8 and a gap), then the level
local EMPTY, FILLER = 0xfffe, 0xfffd -- an item's id for none, and for a cell of another's space
local NO_DESIGN = 63488
local FIRST = 16 -- the field's cell where the save's map starts, both ways: around it is the sea
ground.FIRST = FIRST

local FIELD_MGR = 0x509d040
local STEPS = { 0x11ee4e0, 0x11ee6e0, 0x11eeba8, 0x11eed50 } -- in the game's order (0x21e6a40)
local READ_PATCH, SET_CELL = 0x120a960, 0x1209ff0
local CELL_VTABLE = 0x47f9720 + 0x10 -- of a cell's place

-- The field the player is on, nil when it is not the island's
local function field()
    if acnh.stage() ~= "MainField" then
        return nil
    end
    local manager = mem.read("u64", game.base + FIELD_MGR)
    local current = if manager ~= 0 then mem.read("u64", manager + 0x1f8) else 0
    return if current ~= 0 then current else nil
end
ground.field = field

-- Where the cell in the north-west is, and how far the next to the east and to the south are, in the map the field reads: the
-- save's own
local function mapOf()
    local grid = types.FieldItemCells(mem.read("u64", field() + 0xa8) + 0x38):grid()
    local function at(x, z)
        return tonumber(grid:offset(x, z))
    end
    local first = at(0, 0)
    return tonumber(grid.save) + first, at(1, 0) - first, at(0, 1) - first
end
ground.mapOf = mapOf

-- ---- the pieces ----

local catalog

-- The game's table of pieces, by what they are
function ground.catalog()
    if catalog then
        return catalog
    end
    local rows = tables.FieldLandMakingUnitModelParam
    if not rows then
        return nil
    end
    local made = { base = 0, river = {}, cliff = {}, roads = {}, falls = {}, info = {} }
    for _, row in rows do
        local id, name = row.UniqueID, row.ModelName
        local kind, shape = string.match(name, "^(%a-)(%d%u?)$")
        local info
        if name == "Base" then
            made.base = id
            info = { kind = "land", shape = "8A" }
        elseif string.sub(name, 1, 4) == "Fall" then
            local letters = {}
            for layer = 0, 1 do
                for a = 0, 3 do
                    for b = 0, 3 do
                        table.insert(letters, string.format("%x", row[`InnerType{layer}{a}{b}`] % 16))
                    end
                end
            end
            local all = table.concat(letters)
            made.falls[string.sub(all, 2, 16) .. "/" .. string.sub(all, 17)] = id
            info = { kind = "fall" }
        elseif kind == "River" or kind == "Cliff" then
            kind = string.lower(kind)
            made[kind][shape] = made[kind][shape] or id
            info = { kind = kind, shape = shape }
        elseif kind and string.sub(kind, 1, 4) == "Road" then
            local at
            for n, road in made.roads do
                at = if road.name == string.sub(kind, 5) then n else at
            end
            if not at then
                table.insert(made.roads, { name = string.sub(kind, 5) })
                at = #made.roads
            end
            made.roads[at][shape] = id
            info = { kind = "road", road = at, shape = shape }
        end
        if info then
            info.variations = row.Variation
            made.info[id] = info
        end
    end
    catalog = made
    return made
end

-- As terrain_tiles.luau has them
function ground.read()
    local start, east, south = mapOf()
    local unit, road, level = table.create(WIDTH * HEIGHT), table.create(WIDTH * HEIGHT), table.create(WIDTH * HEIGHT)
    for i = 1, WIDTH * HEIGHT do
        local at = start + (i - 1) % WIDTH * east + (i - 1) // WIDTH * south
        unit[i] = tiles.pack(mem.read("u16", at), mem.read("u16", at + 2), mem.read("u8", at + 4))
        road[i] = tiles.pack(mem.read("u16", at + 6), mem.read("u16", at + 8), mem.read("u8", at + 10))
        level[i] = mem.read("u8", at + 12)
    end
    return { unit = unit, road = road, level = level }
end

local function writeCell(at, piece)
    for part = 1, 2 do
        local id, variation, turns = tiles.unpack(piece[part])
        mem.write("u16", at, id)
        mem.write("u16", at + 2, variation)
        mem.write("u8", at + 4, turns)
        at += 6
    end
    mem.write("u8", at, piece[3])
end

-- ---- what may be changed ----

-- The game's own flags of the map's cells (its records of the field's attributes)
local FLAGS, RECORD = 0xc, 0x68
local function readFlags()
    local attributes = mem.read("u64", field() + 0xb0)
    local across = mem.read("s32", attributes + 0x18)
    local at = mem.read("u64", attributes + 0x38) + FLAGS
        + ((FIRST - mem.read("s32", attributes + 0x2c)) * across + FIRST - mem.read("s32", attributes + 0x28)) * RECORD
    local all = table.create(WIDTH * HEIGHT)
    for z = 0, HEIGHT - 1 do
        for x = 0, WIDTH - 1 do
            all[z * WIDTH + x + 1] = mem.read("u32", at + (z * across + x) * RECORD)
        end
    end
    return all
end
ground.flags = readFlags

-- Whether the game lets a cell be dug or built, as it asks (0x11ee938): grass and rivers, not the coast nor the plaza
local function isLand(flags)
    return bit32.btest(flags, 0x100) and bit32.band(flags, 0x2a00) ~= 0x2a00
end

-- Whether what is on a cell goes up and down with it: what grows there, stones and drops. Not furniture (nor, below, what is
-- larger than its cell)
local furniture = {} -- by id
local function isLoose(id, address)
    if id == FILLER then
        return false
    end
    if furniture[id] == nil then
        furniture[id] = types.SaveItemName(address):accessor():isFurniture()
    end
    return not furniture[id]
end

local AROUND = 4 -- cells around a building's own that stay

-- Where buildings and people are, as a set of cells with what is there, and a list of their own cells. around(structure): how
-- many cells from its middle a building takes. beside: how many around a person
function ground.taken(around, beside)
    local taken, people = {}, {}
    local function add(x, z)
        if x >= 0 and z >= 0 and x < WIDTH and z < HEIGHT then
            table.insert(people, z * WIDTH + x + 1)
        end
    end
    local function take(x1, z1, x2, z2, what)
        for z = math.max(z1, 0), math.min(z2, HEIGHT - 1) do
            for x = math.max(x1, 0), math.min(x2, WIDTH - 1) do
                taken[z * WIDTH + x + 1] = what
            end
        end
    end
    local save = acnh.land().MainField
    for _, structure in save.MainFieldStructure.StructureList do
        if structure.BaseUnitX > 0 and structure.BaseUnitZ > 0 then
            local x, z = structure.BaseUnitX // 2 - FIRST, structure.BaseUnitZ // 2 - FIRST
            local reach = around(structure)
            take(x - reach, z - reach, x + reach, z + reach, "A building is here")
            add(x, z)
        end
    end
    local plazaX, plazaZ = save.EventPlazaLeftUpX // 2 - FIRST, save.EventPlazaLeftUpZ // 2 - FIRST
    take(plazaX - 1, plazaZ - 1, plazaX + 12, plazaZ + 10, "The plaza is here")
    for _, class in { "PlayerActor", "NpcActor" } do
        for _, actor in acnh.actors(class) do
            local at = actor.body and actor.body.position
            if at then
                local x, z = at.x // CELL - FIRST, at.z // CELL - FIRST
                take(x - beside, z - beside, x + beside, z + beside, "Somebody is in the way")
                add(x, z)
            end
        end
    end
    return taken, people
end

-- fixed, busy and loose as terrain_edit.luau takes them, and the cells of everybody and of the buildings, not to shut in
function ground.limits()
    local busy, loose = {}, {}
    local fixed, people = ground.taken(function()
        return AROUND
    end, 1)
    for i, flags in readFlags() do
        if not isLand(flags) then
            fixed[i] = true
        end
    end

    -- Four of the items' cells (5 a side) are in one of the land's
    local layers = types.FieldItemMgr.instance().field.layers
    for index = 0, 1 do
        local layer = layers[index].layer
        local grid = layer.cells:grid()
        local start, across = grid.save, grid:width()
        local row = tonumber(grid:offset(0, 1)) - tonumber(grid:offset(0, 0))
        local size = tonumber(grid:offset(1, 0)) - tonumber(grid:offset(0, 0))
        start += grid:offset(0, 0)
        for z = 0, HEIGHT * 2 - 1 do
            local at = start + (z + FIRST * 2 - layer.originZ) * row + (FIRST * 2 - layer.originX) * size
            for x = 0, WIDTH * 2 - 1 do
                local id = if x + FIRST * 2 - layer.originX < across then mem.read("u16", at + x * size) else EMPTY
                local i = z // 2 * WIDTH + x // 2 + 1
                if id == FILLER then -- how far its owner is (0x11e4f58): a tree's are in its own cell
                    local from = mem.read("u32", at + x * size + 4)
                    local ownX, ownZ = (x - bit32.extract(from, 16, 8)) // 2, (z - bit32.extract(from, 24, 8)) // 2
                    local owner = ownZ * WIDTH + ownX + 1
                    if owner ~= i then
                        busy[i], busy[owner] = true, true
                    end
                elseif id ~= EMPTY then
                    local into = if index == 0 and isLoose(id, at + x * size) then loose else busy
                    into[i] = true
                end
            end
        end
    end

    local designs = mem.read("u64", field() + 0xc0) -- those the player paved with
    local grid = types.FieldItemCells(designs + 0x10):grid()
    local left, top = mem.read("s32", designs + 0x40), mem.read("s32", designs + 0x44)
    local start = grid.save + grid:offset(FIRST - left, FIRST - top)
    local east = tonumber(grid:offset(1, 0)) - tonumber(grid:offset(0, 0))
    local south = tonumber(grid:offset(0, 1)) - tonumber(grid:offset(0, 0))
    for z = 0, HEIGHT - 1 do
        for x = 0, WIDTH - 1 do
            if mem.read("u16", start + x * east + z * south) ~= NO_DESIGN then
                busy[z * WIDTH + x + 1] = true
            end
        end
    end
    return fixed, busy, loose, people
end

-- ---- changing it ----

local AT_ONCE = 6 -- 3 by 3 patches a frame: the game's lists of what to make again have limited room
local waiting = {} -- the patches' middles
local moved = {} -- cells of another height now: what stands there is drawn again once the ground is
local REDRAWS = 30 -- a frame

function ground.isBusy()
    return #waiting > 0 or #moved > 0
end

local function refresh(x, z)
    local current = field()
    if not current then
        return
    end
    local grid = mem.read("u64", current + 0xa8)
    local patch, apply = mem.temp(0x90), mem.temp(0x30)
    for n, value in { x, z, x - 1, z - 1, x + 1, z + 1 } do
        mem.write("s16", patch + (n - 1) * 2, value)
    end
    game.call(game.base + READ_PATCH, "v(pp)", grid, patch)
    mem.write("u64", apply, grid)
    mem.write("u64", apply + 8, 0) -- no change to the custom designs
    mem.write("u64", apply + 0x10, mem.read("u64", current + 0xb0))
    mem.write("u64", apply + 0x18, patch)
    mem.write("s32", apply + 0x20, 1) -- all of the patch
    mem.write("u8", apply + 0x24, 0)
    mem.write("u8", apply + 0x25, 1)
    for _, step in STEPS do
        if not game.call(game.base + step, "b(pp)", apply, apply) then
            break
        end
    end
end

game.onFrame(function()
    for _ = 1, math.min(AT_ONCE, #waiting) do
        local one = table.remove(waiting)
        refresh(one[1], one[2])
    end
    if #waiting == 0 and #moved > 0 and field() then
        local layer = types.FieldItemMgr.instance().field.layers[0].layer
        local grid, at = layer.cells:grid(), types.FieldCell.temp()
        for _ = 1, math.min(REDRAWS, #moved) do
            local i = table.remove(moved)
            for n = 0, 3 do
                at.x = ((i - 1) % WIDTH + FIRST) * 2 + n % 2
                at.z = ((i - 1) // WIDTH + FIRST) * 2 + n // 2
                local item = grid.save + grid:offset(at.x - layer.originX, at.z - layer.originZ)
                local id = mem.read("u16", item)
                if id ~= EMPTY and isLoose(id, item) then
                    at:redraw(0)
                end
            end
        end
    elseif #moved > 0 and not field() then
        table.clear(moved)
        table.clear(waiting)
    end
end)

-- Puts pieces in the save at once, and has them shown over the next frames. changes: terrain_edit.diff's, which: "after" or
-- "before". False when the player is not on the island, or it is not as it was when the changes were made
function ground.write(changes, which)
    if not field() then
        return false, "Only on the island"
    end
    local grid, blocks = mem.read("u64", field() + 0xa8), {}
    local piece, at = mem.temp(16), mem.temp(16)
    mem.write("u64", at, game.base + CELL_VTABLE)
    for _, change in changes do
        local x, z = (change.i - 1) % WIDTH, (change.i - 1) // WIDTH
        writeCell(piece, change[which])
        mem.write("s32", at + 8, x + FIRST)
        mem.write("s32", at + 0xc, z + FIRST)
        game.call(game.base + SET_CELL, "v(ppp)", grid, piece, at)
        blocks[(z // 3) * 64 + x // 3] = true
        if change.before[3] ~= change.after[3] then
            table.insert(moved, change.i)
        end
    end
    for block in blocks do
        table.insert(waiting, { block % 64 * 3 + 1 + FIRST, block // 64 * 3 + 1 + FIRST })
    end
    return true
end

return ground
