-- Guests who walk about the island by day without a house, up to eight beside the ten residents. They are the game's own
-- hotel guests: their list in the save, their walks and what they say. The game has them only once the island's hotel is
-- open; this shows them before. Nothing in the save is new to the game: without the mod nobody of the list is seen.
--   guests.LIMIT          how many
--   guests.list()         { id = place in the list, 0 to 7 }, and how many
--   guests.isOurs()       false once the hotel is open: then the game fills the list itself, each day
--   guests.invite(one), guests.sendHome(one)    villager_picker's; the island is to be loaded again after it
local acnh = require("@acnh")
local picker = require("./villager_picker")
local land_write = require("./land_write")

local LIMIT = 8
local ID = 3 -- bytes of an entry of the list
local NOBODY = { 0x23, 0, 8 }
local OPEN = "HotelOpend"
local OUTSIDE = 0 -- a guest's Place: about the island. The others are in the hotel
local MORNING, NIGHT = 7, 23 -- hours between which they are outside
local NPC_MGR = 0x52fe348 -- who is where today

local types = acnh.define({
    IslandPlusGuests = {
        functions = {
            -- How a guest is put on the island that is being loaded, 0 for not at all: always 0 without an open hotel
            place = "0x1f3c800 s32(ptr self, s32 guest)",
            go = "0x20dc210 void(ptr guest, ptr where, u32 how, bool tell)", -- a guest goes to another Place
            -- As the day change does: the list of the save into today's, and what each does today
            read = "0x20c9ab0 void(ptr manager)",
            plan = "0x20c9dac void(ptr manager, s32 zero)",
        },
    },
})

local guests = { LIMIT = LIMIT }

local function address()
    return acnh.land().Hotel.VisitorsData._address
end

function guests.isOurs()
    return acnh.flag(OPEN) == 0
end

function guests.list()
    local byBytes, found, count = {}, {}, 0
    for _, one in picker.all() do
        byBytes[one.bytes[1] * 256 + one.bytes[2]] = one.id
    end
    for i = 0, LIMIT - 1 do
        local at = address() + i * ID
        local id = byBytes[mem.read("u8", at) * 256 + mem.read("u8", at + 1)]
        if id then
            found[id] = i
            count += 1
        end
    end
    return found, count
end

local function put(place, bytes)
    for i, byte in bytes do
        mem.write("u8", address() + place * ID + i - 1, byte)
    end
    land_write.changed(address(), LIMIT * ID)
    types.IslandPlusGuests.read(game.base + NPC_MGR)
    types.IslandPlusGuests.plan(game.base + NPC_MGR, 0)
end

function guests.invite(one)
    local found, count = guests.list()
    if found[one.id] or count >= LIMIT then
        return false
    end
    local taken = {}
    for _, place in found do
        taken[place] = true
    end
    for place = 0, LIMIT - 1 do
        if not taken[place] then
            put(place, one.bytes)
            return true
        end
    end
    return false
end

function guests.sendHome(one)
    local place = guests.list()[one.id]
    if place then
        put(place, NOBODY)
    end
end

local function isDay()
    local hour = os.date("!*t", game.clock()).hour
    return hour >= MORNING and hour < NIGHT
end

function guests.setup(ctx)
    local function isOn()
        return ctx.settings.residents_guests and ctx.active() and guests.isOurs()
    end
    types.IslandPlusGuests.place:replace(function(original, self, guest)
        if guest >= LIMIT or not isOn() then
            return original(self, guest)
        end
        if isDay() then
            local who, where = mem.temp(4), mem.temp(4)
            mem.write("s32", who, guest)
            mem.write("s32", where, OUTSIDE)
            types.IslandPlusGuests.go(who, where, 0, false)
        end
        acnh.setFlag(OPEN, 1)
        local how = original(self, guest)
        acnh.setFlag(OPEN, 0)
        return how
    end)
    types.IslandPlusGuests.go:replace(function(original, guest, where, how, tell)
        if mem.read("s32", guest) < LIMIT and isDay() and isOn() then
            mem.write("s32", where, OUTSIDE)
        end
        return original(guest, where, how, tell)
    end)
end

return guests
