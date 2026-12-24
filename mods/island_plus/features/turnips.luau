-- The turnip market every day (brief S7, D11): new prices each day, written where the game's shop and Daisy Mae read
-- them; turnips are bought in a phone app any day (the shop takes them as ever, the app too, on Sundays also); and they
-- do not spoil.
local acnh = require("@acnh")
local phone = require("@acnh/phone")
local screen = require("@acnh/screen")
local money = require("./money")
local date = require("./gamedate")

local dateOf, today = date.of, date.today

local types = acnh.types

-- Turnips are items by the bunch: 2632 is ten of them, 2641 a hundred
local FIRST_BUNCH, BUNCH, BUNCHES = 2632, 10, 10
local SPOIL = 0x2d -- in DayChange: set when a new week began, and only the turnips' rot reads it
local EMPTY = 0xfffe
local WALLET, SAVINGS_MAX = 99999, 999999999

local function commas(n)
    local text = tostring(math.floor(n))
    local done
    repeat
        text, done = string.gsub(text, "^(-?%d+)(%d%d%d)", "%1,%2")
    until done == 0
    return text
end

local function turnipsIn(item)
    local bunches = item.UniqueID - FIRST_BUNCH + 1
    return if bunches >= 1 and bunches <= BUNCHES then bunches * BUNCH else 0
end

return {
    title = "Turnips",
    settings = {
        { "turnips_on", true, name = "Daily turnip market", info = "New prices each day, bought any day in the phone; no spoiling" },
    },
    setup = function(ctx)
        local function on()
            return ctx.settings.turnips_on and ctx.active()
        end

        local function prices()
            return ctx.data("turnips")
        end

        local function write()
            local land, data = acnh.land(), prices()
            if not land or not data.buy then
                return
            end
            local kabu = land.Shop.ShopKabu
            kabu.KaburibaKabuka = data.buy
            for half, price in money.weekOf(data.am, data.pm) do
                kabu.ShopKabuka[half - 1] = price
            end
        end

        -- The prices of a date of the game's (year * 10000 + month * 100 + day), rolled once, and written
        local function pricesOf(date)
            local data = prices()
            if data.date ~= date or not data.buy then
                data.date = date
                data.buy, data.am, data.pm = money.turnipDay(math.random)
                print(`island_plus: turnips of {date}: buy {data.buy}, sell {data.am} and {data.pm}`)
            end
            write()
        end

        -- A plain write into the land while the island runs is undone by the next save: what counts is written as the
        -- island loads, also for the same day again. Before the day change, and after it, which may roll its own
        types.DayChange.apply:before(function(change)
            if on() then
                mem.write("u8", change._address + SPOIL, 0)
                pricesOf(dateOf(change.today))
            end
        end)
        types.DayChange.apply:after(function()
            if on() then
                write()
            end
        end)

        -- Turned on while the island runs: written now, and again at the next load
        ctx.onFirstActive(function()
            if on() then
                pricesOf(today())
            end
        end)

        -- What the shop pays now: the afternoon's from noon to 5 in the morning
        local function sellPrice()
            local hour = types.GameClock.instance().now.hour
            local data = prices()
            return if hour >= 5 and hour < 12 then data.am else data.pm
        end

        local function held()
            local count = 0
            for _, item in acnh.me():pockets() do
                count += turnipsIn(item)
            end
            return count
        end

        -- `turnips` in hundreds and tens into the pockets, paid for as they arrive
        local function buy(turnips)
            local me, data = acnh.me(), prices()
            local left = math.min(turnips // BUNCH, money.affordable(me:bells() + me:savings(), data.buy * BUNCH))
            local bought = 0
            while left > 0 do
                local bunches = math.min(left, BUNCHES)
                if me:give(FIRST_BUNCH + bunches - 1, 1) < 1 then
                    break
                end
                bought += bunches * BUNCH
                left -= bunches
            end
            if bought == 0 then
                screen.toast("No turnips bought: no bells or no room", 3)
                return
            end
            local first, second = money.split(bought * data.buy, me:bells(), me:savings())
            me:addBells(-first)
            me:addSavings(-second)
            screen.toast(`{bought} turnips for {commas(bought * data.buy)} bells`, 3)
        end

        local function sellAll()
            local me, price, count, slots = acnh.me(), sellPrice(), 0, {}
            for _, item in me:pockets() do
                local here = turnipsIn(item)
                if here > 0 then
                    table.insert(slots, item)
                    count += here
                end
            end
            if count == 0 then
                return
            end
            local total = count * price
            -- the wallet as far as it goes without money bags, the rest into the savings
            local first = math.max(math.min(total, WALLET - me:bells()), 0)
            if total - first > SAVINGS_MAX - me:savings() then
                screen.toast("Not sold: the savings have no room for the money", 3)
                return
            end
            for _, item in slots do
                mem.write("u64", item._address, EMPTY)
            end
            me:addSavings(total - me:addBells(first))
            screen.toast(`{count} turnips sold for {commas(total)} bells`, 3)
        end

        phone.app({
            name = "Turnips",
            icon = "Layout_MenuIcon_Kabu",
            color = { 190, 110, 150 },
            page = function(column)
                if not on() then
                    column:text("The turnip market opens on your island's second day.", { wrap = true, size = 30 })
                    return
                end
                if not prices().buy then
                    pricesOf(today())
                end
                local function line(text)
                    column:text(text, { size = 30, room = 48 })
                end
                line(function() return `Buy at {prices().buy} each` end)
                line(function() return `Shop pays {sellPrice()} now` end)
                line(function() return `You hold {held()} turnips` end)
                for _, turnips in { 10, 100, 500 } do
                    column:button({
                        text = function() return `Buy {turnips} ({commas(turnips * prices().buy)})` end,
                        onPress = function()
                            if on() then
                                buy(turnips)
                            end
                        end,
                    })
                end
                column:button({ text = "Sell all", onPress = function()
                    if on() then
                        screen.confirm({ text = `Sell {held()} turnips at {sellPrice()} each?` }, function(yes)
                            if yes then
                                sellAll()
                            end
                        end)
                    end
                end })
            end,
        })
    end,
}
