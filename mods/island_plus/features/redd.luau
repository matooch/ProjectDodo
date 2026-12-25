-- Redd every day (brief S17, D18). On each new day his four artworks are filled again from what the museum lacks
-- (fakes stay, at least one genuine), the count left, the sold marks and each player's purchase of the day are reset.
-- redd_visit is off: the flag brings Redd on foot beside the day's visitor, but he cannot be talked to (A does nothing
-- where it talks to a villager), so nothing is sold. His ship takes the week's one visitor slot (10 in
-- SaveVisitorNpc), so it cannot stand beside another visitor.
local acnh = require("@acnh")
local tables = require("@acnh/tables")
local phone = require("@acnh/phone")
local screen = require("@acnh/screen")
local money = require("./money")
local date = require("./gamedate")
local buy = require("./catalog_buy")
local land_write = require("./land_write")

local types = acnh.types

-- ItemParam.ItemKind of paintings and statues, and of their fakes
local GENUINE = { [3647370773] = true, [1571818996] = true }
local FAKE = { [2532068175] = true, [2638008067] = true }
local ARTWORKS = 4 -- of SaveShopGallery's six; the other two are furniture, left as the game has them
local BOUGHT = { "FoxBuyTodayFlag", "FoxBuyArtTodayFlag" } -- of each player
-- A slot nobody bought: its SavePlayerId is zero but this word, as a new island has it
local NOBODY_AT, NOBODY_WORD = 0x18, 2
local PRICE = 4980 -- of each artwork in the phone, whichever it is, fake or not
local shown = {} -- of an artwork's name and picture, as the catalog caches theirs

-- What the phone shows of an artwork: its name, and its own picture's texture or, without one, of its icon
local function shownOf(id)
    local one = shown[id]
    if not one then
        local item = acnh.item(id)
        local name = item:picture()
        if name == "" then
            name = item:icon() or ""
        end
        one = { name = item:name(), picture = if name ~= "" then name else nil }
        shown[id] = one
    end
    return one
end

-- Buying place `place` of the day's offer: as the catalog buys, and marked sold for the game's gallery as well.
-- `sales` is ctx.data("redd")'s sales of today, which money.artBuy marks and a new day clears
local function sell(place, id, sales)
    local me = acnh.me()
    if not me then
        return
    end
    local player = me.index
    local allowed, why = money.artCanBuy(sales, place, player)
    if not allowed then
        screen.toast(if why == "bought" then "You have bought one of Redd's art today" else "That one is sold", 3)
        return
    end
    local item = acnh.item(id)
    local pockets, stored = buy.purchase(me, item, 1, PRICE)
    if pockets + stored < 1 then
        screen.toast(if PRICE > buy.money(me) then "Not enough bells" else "No room in your pockets or storage", 3)
        return
    end
    money.artBuy(sales, place, player)
    local land = acnh.land()
    if land then
        local gallery = land.Shop.ShopGallery
        gallery.SoldOut[place - 1] = true
        land_write.changed(gallery._address, types.SaveShopGallery.size) -- or the next save undoes it
    end
    screen.toast(`Bought {item:name()} for {money.commas(PRICE)} bells`, 3)
end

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
        { "redd_app", true, name = "Redd in the phone", info = "Buy one of his four artworks each day" },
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

        -- His artworks in the phone (redd_app): the day's four, one of them a day for each player, and no word of
        -- which is a fake. The offer is read, never changed: only its sales are written here
        phone.app({
            name = "Redd",
            icon = "Layout_MenuIcon_Bag", -- no fox among the game's; tools/icon.py makes one of a picture
            color = { 178, 110, 64 },
            page = function(column)
                if not ctx.settings.redd_app then
                    column:text("Redd is off in the settings.", { wrap = true, size = 30 })
                    return
                end
                if not ctx.active() then
                    column:text("Redd comes to your island on its second day.", { wrap = true, size = 30 })
                    return
                end
                local data = ctx.data("redd")
                local offer = data.offer
                if not offer or #offer == 0 then
                    -- No offer of today at all: either the museum has them all, or redd_art has not run today
                    column:text(if data.date == date.today()
                        then "Redd has no art today: the museum has them all."
                        else "Redd has no art of his own today.", { wrap = true, size = 30 })
                    return
                end
                column:text("Some may be fakes. No refunds.", { wrap = true, size = 26 })
                local me = acnh.me()
                local player = if me then me.index else nil
                for place, id in offer do
                    local row = column:row({ gap = 12, align = "center" })
                    row:image({ width = 76, height = 76, texture = function() return shownOf(id).picture end })
                    local about = row:column({ gap = 2, grow = 1 })
                    about:text(shownOf(id).name, { size = 26, wrap = true })
                    about:text(`{money.commas(PRICE)} bells`, { size = 22, room = 32 })
                    -- Its word as the day goes, so a sale shows at once; then the button takes no press
                    row:button({
                        text = function()
                            return if money.artSold(money.artSales(data, date.today()), place) then "Sold" else "Buy"
                        end,
                        size = 30,
                        width = 120, -- the rest of the row is the painting's name
                        enabled = function()
                            return money.artCanBuy(money.artSales(data, date.today()), place, player)
                        end,
                        onPress = function()
                            sell(place, id, money.artSales(data, date.today()))
                        end,
                    })
                end
            end,
        })
    end,
}
