-- Any villager moves in at once, while fewer than ten live here, or stays as a guest (guests.luau): a phone app. They take a free place among the save's ten
-- as one who said yes in the campsite does, their plot is put on clear ground by the player (or a free plot is taken),
-- and the night that builds their house is run for that house alone.
local acnh = require("@acnh")
local screen = require("@acnh/screen")
local phone = require("@acnh/phone")
local picker = require("./villager_picker")
local when_free = require("./when_free")
local land_write = require("./land_write")
local ground = require("./terrain_game")
local tiles = require("./terrain_tiles")
local camper = require("./camper")
local guests = require("./guests")

local PLACES = 10 -- SaveAnimal and SaveNpcHouse of the save
local VILLAGERS = 0x1e3388 -- SaveNpcVillager
local HOUSE, HOUSE_ID = 0x12e8, 9 -- a SaveNpcHouse; the structure of villager house 0, the others follow
local NPC_MGR = 0x52fe348 -- who is where today
local FAR = 40 -- cells from the player where a plot may be

local types = acnh.define({
    IslandPlusMoveIn = {
        functions = {
            -- What the event of a camper who says yes does: the villager is among the ten, without a house
            settle = "0x26dcf14 void(ptr villagers, ptr id, ptr player, bool camper, s32 leaving)",
            -- What the event of a sold plot does, `index` being the house's: whether it has a plot and nobody; the look
            -- and furniture of who lives in it; the sign
            forSale = "0x25644b0 bool(u32 index)",
            furnish = "0x26cdc30 void(ptr house)",
            sold = "0x2a61a20 void(u32 index)",
            -- The day change's part for one house: the house stands when who lives in it has MoveInCompletion
            night = "0x26caf90 void(ptr house, DayChange* change, u32 index)",
            today = "0x209f990 void(ptr manager, s32 zero)", -- who lives here into who is where today, as on loading
            place = "0x2959250 bool(ptr island, ptr row)",
        },
    },
})
local MoveIn = types.IslandPlusMoveIn

-- A row of the island's structures
local ROW, ROW_VTABLE, CELL_VTABLE = 0x28, 0x499ce20, 0x47f9750

local active, queue, settings

-- Whether villagers can be guests: once the hotel is open the game chooses them
local function allowed()
    return settings.residents_guests and guests.isOurs()
end

local function living()
    local found, count = {}, 0
    for _, villager in acnh.villagers() do
        found[villager.id] = villager
        count += 1
    end
    return found, count
end

-- Where a house can stand: flat grass with nothing on it, 4 by 4 cells and a row before the door, the nearest to the player.
-- Returns the middle in cells of the save's map, or nil
local function clearing()
    local land, fixed, busy, loose = ground.read(), ground.limits()
    local base = ground.catalog().base
    local at = acnh.player().body.position
    local px, pz = at.x // ground.CELL - ground.FIRST, at.z // ground.CELL - ground.FIRST
    local function isClear(x, z)
        local level
        for cz = z - 2, z + 2 do
            for cx = x - 2, x + 1 do
                if cx < 0 or cz < 0 or cx >= ground.WIDTH or cz >= ground.HEIGHT then
                    return false
                end
                local i = cz * ground.WIDTH + cx + 1
                level = level or land.level[i]
                if fixed[i] or busy[i] or loose[i] or land.level[i] ~= level or tiles.unpack(land.unit[i]) ~= base then
                    return false
                end
            end
        end
        return true
    end
    local bestX, bestZ, best
    for z = pz - FAR, pz + FAR do
        for x = px - FAR, px + FAR do
            local distance = (x - px) ^ 2 + (z - pz) ^ 2
            if (not best or distance < best) and isClear(x, z) then
                bestX, bestZ, best = x, z, distance
            end
        end
    end
    return bestX, bestZ
end

-- The house with a plot that waits for somebody, else one whose plot is made now, else nil
local function takePlot()
    for index = 0, PLACES - 1 do
        if MoveIn.forSale(index) then
            return index
        end
    end
    local list = acnh.land().NpcHouseList.HouseList
    for index = 0, PLACES - 1 do
        if list[index].NpcList[0] < 0 then
            local x, z = clearing()
            if not x then
                return nil
            end
            local row = mem.temp(ROW)
            mem.write("u64", row, game.base + ROW_VTABLE)
            mem.write("u8", row + 0x8, 0)
            mem.write("s32", row + 0xc, HOUSE_ID + index)
            mem.write("u64", row + 0x10, game.base + CELL_VTABLE)
            mem.write("s32", row + 0x18, (x + ground.FIRST) * 2) -- half cells
            mem.write("s32", row + 0x1c, (z + ground.FIRST) * 2)
            mem.write("s32", row + 0x20, 0)
            mem.write("u16", row + 0x24, 0)
            return if MoveIn.place(ground.field() + 0x148, row) then index else nil
        end
    end
    return nil
end

local function moveIn(id)
    local one = picker.find(id)
    local here, count = living()
    if not one or here[id] or count >= PLACES then
        return nil
    end
    local index = takePlot()
    if not index then
        return `There is no clear, flat ground for {one.name}'s house.`
    end
    local npcs = acnh.land().Npc.NpcVillager._address
    local bytes, player = mem.temp(4), mem.temp(4)
    for i, byte in one.bytes do
        mem.write("u8", bytes + i - 1, byte)
    end
    mem.write("u8", player, acnh.player().index)
    MoveIn.settle(npcs, bytes, player, false, 0)
    local villager = living()[id]
    if not villager then
        return `{one.name} could not come.`
    end
    local house = acnh.land().NpcHouseList.HouseList[index]
    house.NpcList[0] = villager.index
    MoveIn.furnish(house._address)
    MoveIn.sold(index)
    villager:setFlag("MoveInCompletion", 1)
    villager:setFlag("MoveInOrder", 0)
    local change = types.DayChange.temp()
    change.days = 1
    MoveIn.night(house._address, change, index)
    land_write.changed(npcs, VILLAGERS)
    land_write.changed(house._address, HOUSE)
    camper.leave(one)
    guests.sendHome(one)
    MoveIn.today(game.base + NPC_MGR, 0)
    return `{one.name} lives here now.`
end

-- What the player chose for a villager, once they are free: { what, id }
local function act(chosen)
    local what, id = table.unpack(chosen)
    local one = picker.find(id)
    if what == "live" then
        return moveIn(id)
    elseif what == "visit" then
        return if guests.invite(one) then `{one.name} is on the island as your guest.` else `{one.name} could not come.`
    end
    guests.sendHome(one)
    return `{one.name} has gone home.`
end

-- What can be done with `one`: buttons and what each does
local function choices(one)
    local _, count = living()
    local visiting, visitors = guests.list()
    local texts, what = {}, {}
    local function add(text, name)
        table.insert(texts, text)
        table.insert(what, name)
    end
    if count < PLACES then
        add("Move in", "live")
    end
    if allowed() then
        if visiting[one.id] then
            add("Send home", "home")
        elseif visitors < guests.LIMIT then
            add("Be a guest", "visit")
        end
    end
    add("Cancel", nil)
    return texts, what
end

-- The phone's `page`: what the app shows is over it
local function open(page)
    local here, count = living()
    local visiting, visitors = guests.list()
    local problem = if not active() then "Island Plus starts on your island's second day."
        elseif acnh.stage() ~= "MainField" then "Go outside first, to where the house shall stand."
        elseif count >= PLACES and not allowed() then "Ten villagers live here. One has to leave first."
        else nil
    if problem then
        phone.close()
        screen.toast(problem)
        return
    end
    local first, others = {}, {}
    for _, one in picker.all() do
        if not here[one.id] then
            table.insert(if visiting[one.id] then first else others, one)
        end
    end
    table.move(others, 1, #others, #first + 1, first) -- the guests who are here come first
    picker.open({
        over = page,
        title = `Residents {count} of {PLACES}` .. if allowed() then `, guests {visitors} of {guests.LIMIT}` else "",
        list = first,
        onPick = function(one, mine)
            local texts, what = choices(one)
            local text = if #texts == 1 then "There is no place left. Somebody has to leave first."
                elseif what[1] == "live" then `{one.name}'s house goes on the nearest clear ground. A guest only walks about by day.`
                elseif what[1] == "home" then `{one.name} is your guest. Ten villagers live here, so there is no house to give.`
                else `Ten villagers live here, but {one.name} can be a guest who walks about by day.`
            screen.choose({ text = text, choices = texts }, function(index)
                if index and what[index] then
                    mine:close()
                    phone.close()
                    queue({ what[index], one.id })
                end
            end)
        end,
    })
end

return {
    title = "Residents",
    settings = {
        { "residents_app", true, name = "Choose who moves in", info = "A NookPhone app. A change needs a restart" },
        { "residents_guests", true, name = "Guests beside the ten residents",
            info = "Up to 8 who walk about by day. Until your hotel is open, which has its own guests" },
    },
    setup = function(ctx)
        active, settings = ctx.active, ctx.settings
        guests.setup(ctx)
        queue = when_free(ctx, act)
        if ctx.settings.residents_app then
            phone.app({ name = "Residents", icon = picker.icon("rbt19"), color = { 110, 150, 210 }, open = open })
        end
    end,
}
