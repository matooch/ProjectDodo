-- Nook Miles Tickets in bulk (brief S9): a phone app that buys as many as there are Miles and room for.
local acnh = require("@acnh")
local phone = require("@acnh/phone")
local screen = require("@acnh/screen")

local types = acnh.types

local TICKET, PRICE = "MilePlaneTicket", 2000 -- the Nook Stop's price
local COUNTS = { 1, 5, 10, 50 }

-- Buys up to `count`: Miles are taken only for those that went into the pockets
local function buy(count)
    local me = acnh.me()
    count = math.min(count, me:miles() // PRICE)
    if count < 1 then
        screen.toast("Not enough Nook Miles.", 3)
        return
    end
    local given = me:give(TICKET, count)
    if given == 0 then
        screen.toast("Your pockets are full.", 3)
        return
    end
    types.Miles.pay(me.index, given * PRICE)
    screen.toast(`Bought {given} ticket{if given == 1 then "" else "s"} for {given * PRICE} Miles.`, 3)
end

return {
    title = "Tickets",
    settings = {
        { "tickets_app", true, name = "Ticket app", info = "A phone app that buys several Nook Miles Tickets at once." },
    },
    setup = function(ctx)
        local function on()
            return ctx.settings.tickets_app and ctx.active()
        end
        local app
        app = {
            name = "Tickets",
            color = { 46, 134, 193 },
            page = function(column)
                if not on() then
                    column:text("Not open yet.", { wrap = true })
                    return
                end
                column:text(function()
                    local me = acnh.me()
                    return if me then `{me:miles()} Miles` else ""
                end, { size = 56, room = 24 })
                column:text(`{PRICE} Miles each`, { size = 36 })
                for _, count in COUNTS do
                    column:button({ text = `Buy {count}`, onPress = function()
                        if on() then
                            buy(count)
                        end
                    end })
                end
                column:button({ text = "Other amount", onPress = function()
                    local most = math.max(1, math.min(400, acnh.me():miles() // PRICE))
                    screen.prompt({ max = most, title = "How many tickets?" }, function(count)
                        if count and count > 0 and on() then
                            buy(count)
                        end
                    end)
                end })
            end,
        }
        phone.app(app)
        -- the icon is the ticket's own, known once the game's tables are loaded
        game.onFrame(function()
            if not app.icon and types.BcsvMgr.instance() then
                local ticket = require("@acnh/tables").ItemParam and acnh.item(TICKET)
                app.icon = ticket and ticket:icon()
            end
        end)
    end,
}
