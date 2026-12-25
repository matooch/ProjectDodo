-- Writes into the island's own save while it runs (3.0.3). The game saves only what it was told changed: a plain write
-- there is undone by the next save. So this tells it, as the game's own code does; personal.luau is the same for a
-- resident's save.
local TRACKER, MAIN_FIELD = 0x5474040, 0xe7628 -- in the land's data: base, and its callbacks at +0x20

local function read(address)
    return mem.read("u64", address)
end

local function virtual(object, slot, signature, ...)
    return game.call(read(read(object) + slot), signature, object, ...)
end

local function accessor()
    local g = read(game.base + TRACKER)
    local holder = read(g + 0x10)
    local land
    if mem.read("u8", g + 0x453) % 2 == 1 then
        land = virtual(read(holder + 0x130), 0x38, "p(p)")
    else
        land = virtual(read(holder), 0x38, "p(p)") + 0x70
    end
    return land + MAIN_FIELD
end

local land_write = {}

-- The `size` bytes at `address` of the island's save were changed
function land_write.changed(address, size)
    local tracker = accessor()
    local base, callbacks = read(tracker), read(tracker + 0x20)
    assert(base ~= 0 and address >= base and callbacks ~= 0, "the save cannot be told of a change")
    local begin, record, done = read(callbacks + 0x10), read(callbacks + 0x20), read(callbacks + 0x18)
    local opened = begin ~= 0 and virtual(begin, 0, "b(p)")
    if record ~= 0 then
        local change = mem.temp(24)
        mem.write("u64", change, base)
        mem.write("u64", change + 8, address - base)
        mem.write("u64", change + 16, size)
        virtual(record, 0x20, "v(pp)", change)
    end
    if opened and done ~= 0 then
        virtual(done, 0, "v(p)")
    end
end

return land_write
