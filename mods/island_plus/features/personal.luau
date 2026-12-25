-- Writes into a resident's own save (3.0.3). The game saves only what it was told changed: a plain write there is
-- undone by the next save. So this tells it, around the write, as the game's own code does around the pockets.
local acnh = require("@acnh")

local SAVE_MANAGER, PLAYER_DATA = 0x54021a0, 0x2483354
local FALLBACK = 0x5474040 -- where the tracker is when the player's own data has none
local TRACKER = 0x194b0 -- in the player's data: base at +0x78, offset at +0x80, callbacks at +0x98

local function read(address)
    return mem.read("u64", address)
end

-- The virtual at `slot` of an object
local function virtual(object, slot, signature, ...)
    return game.call(read(read(object) + slot), signature, object, ...)
end

local personal = {}

-- f() writes `size` bytes at `address` of the save of the resident at `index`
function personal.write(index, address, size, f)
    local number = mem.temp(1)
    mem.write("u8", number, index)
    local data = game.call(game.base + PLAYER_DATA, "p(ppu)", read(game.base + SAVE_MANAGER), number, 1)
    assert(data ~= 0, "no save of that resident")
    local tracker = data + TRACKER
    if read(tracker + 8) == 0 then
        tracker = read(read(game.base + FALLBACK) + 0x20)
    end
    local base, callbacks = read(tracker + 0x78), read(tracker + 0x98)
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
    f()
    if opened and done ~= 0 then
        virtual(done, 0, "v(p)")
    end
end

return personal
