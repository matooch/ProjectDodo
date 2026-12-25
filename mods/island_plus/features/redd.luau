-- Redd every day (brief S17, D18). On each new day his four artworks are filled again from what the museum lacks
-- (fakes stay, at least one genuine), the count left, the sold marks and each player's purchase of the day are reset.
-- redd_visit is off: the flag brings Redd on foot beside the day's visitor, but he cannot be talked to (A does nothing
-- where it talks to a villager), so nothing is sold. His ship takes the week's one visitor slot (10 in
-- SaveVisitorNpc), so it cannot stand beside another visitor.
local acnh = require("@acnh")
local tables = require("@acnh/tables")
local money = require("./money")
local date = require("./gamedate")

local types = acnh.types

-- ItemParam.ItemKind of paintings and statues, and of their fakes
local GENUINE = { [3647370773] = true, [1571818996] = true }
local FAKE = { [2532068175] = true, [2638008067] = true }
local ARTWORKS = 4 -- of SaveShopGallery's six; the other two are furniture, left as the game has them
local BOUGHT = { "FoxBuyTodayFlag", "FoxBuyArtTodayFlag" } -- of each player
-- A slot nobody bought: its SavePlayerId is zero but this word, as a new island has it
local NOBODY_AT, NOBODY_WORD = 0x18, 2

local genuine, fakes -- every piece: { id, work, fake }

local function pieces()
    if not genuine and tables.ItemParam then
        genuine, fakes = {}, {}
        for _, row in tables.ItemParam do
            local kind = row.ItemKind
            if GENUINE[kind] then
                table.insert(genuine, { id = row.UniqueID, work = row.UniqueID, fake = false })
            elseif FAKE[kind] then
                table.insert(fakes, { id = row.UniqueID, work = row.FakeArtConvertId, fake = true })
            end
        end
    end
    return genuine
end

return {
    title = "Redd",
    settings = {
        { "redd_art", true, name = "New art every day", info = "Redd's four artworks change daily; one the museum lacks" },
        { "redd_visit", false, name = "Redd walks the island (no talking)",
            info = "Daily, beside the day's visitor. He cannot be talked to and his ship does not come" },
    },
    setup = function(ctx)
        -- The offer of a date of the game's: picked once, written each time
        local function offerOf(today)
            local land = acnh.land()
            if not land or not pieces() then
                return
            end
            local data = ctx.data("redd")
            local new = data.date ~= today
            if new then
                local missing = {}
                for _, piece in genuine do
                    if not land.Museum:isDonated(acnh.item(piece.id)) then
                        table.insert(missing, piece)
                    end
                end
                local previous = {}
                for _, id in data.offer or {} do
                    previous[id] = true
                end
                local offer = money.artOffer(missing, genuine, fakes, previous, ARTWORKS, math.random)
                data.date = today
                if not offer then -- the museum has them all: the game's own choice
                    data.offer = nil
                    return
                end
                data.offer = {}
                for i, piece in offer do
                    data.offer[i] = piece.id
                end
                print(`island_plus: Redd's art of {today}: {table.concat(data.offer, " ")}`)
            end
            local gallery = land.Shop.ShopGallery
            for i, id in data.offer or {} do
                mem.copy(gallery.ShopItem[i - 1]._address, acnh.item(id)._address, 8)
            end
            if not new then
                return
            end
            acnh.setFlag("FoxArtStockCount", ARTWORKS) -- artworks left, which his talk counts down
            for i = 0, 5 do
                gallery.SoldOut[i] = false
                local buyer = gallery.PlayerId[i]._address
                for at = 0, 0x30, 8 do
                    mem.write("u64", buyer + at, if at == NOBODY_AT then NOBODY_WORD else 0)
                end
            end
            for index = 0, 7 do
                local player = acnh.resident(index)
                if player then
                    for _, flag in BOUGHT do
                        player:setFlag(flag, 0)
                    end
                end
            end
        end

        local function on()
            return ctx.settings.redd_art and ctx.active()
        end

        -- As the turnips' prices: written as the island loads, or the next save would undo it
        types.DayChange.apply:before(function(change)
            if on() then
                offerOf(date.of(change.today))
            end
        end)
        types.DayChange.apply:after(function(change)
            if on() then
                offerOf(date.of(change.today))
            end
        end)
        ctx.onFirstActive(function()
            if on() then
                offerOf(date.today())
            end
        end)

        -- Redd on foot beside the day's visitor: the flag his walking spawner reads. No ship: that is the visitor itself
        types.DayChange.apply:after(function(change)
            if change.days > 0 and ctx.settings.redd_visit and ctx.active() then
                acnh.setFlag("FoxPreVisitToday", 1)
            end
        end)
    end,
}
