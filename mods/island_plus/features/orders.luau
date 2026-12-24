-- What was ordered for the next day arrives at once: Nook Shopping's orders, the Nook Miles items sent by mail and the
-- hotel's catalog. They are taken from the lists the next morning's mail is made of, so they arrive once, and those lists
-- having room again, the day's limit of orders does not hold. The other lists (letters, story) are left alone.
--
-- What is for another player stays in the mail, as does what there is no room for.
local acnh = require("@acnh")
local screen = require("@acnh/screen")
local buy = require("./catalog_buy")

local EVERY = 30 -- frames
local NO_ITEM = 0xfffe

local function empty(slot)
    slot.UniqueID = NO_ITEM
    mem.write("u16", slot._address + 2, 0)
    mem.write("u32", slot._address + 4, 0)
end

-- One entry: its item, and how to mark it taken. Returns its name when it was delivered
local function deliver(me, present, taken)
    if present:isEmpty() then
        return nil
    end
    local accessor = present:accessor()
    local wanted = if accessor:isStackable() then accessor:quantity() else 1
    local pockets, stored = buy.deliver(me, present, nil)
    local got = pockets + stored
    if got == 0 then
        return nil -- no room: it comes by mail
    end
    buy.collect(me, present)
    local name = present:name()
    print(`island_plus: orders: item {present.UniqueID} x{got} of {wanted}, {pockets} to pockets, {stored} to storage`)
    -- a stack is put in whole or one by one, so what did not fit is left in the order
    if got < wanted then
        if accessor:setQuantity(wanted - got) then
            present.FreeParam = accessor.item.FreeParam
        end
    else
        empty(present)
        taken()
    end
    return name
end

local function check(me)
    local list = me.other.PostingReserveList
    local own = me.save.PlayerId.BaseId.Id
    local arrived = {}
    for _, orders in { list.ListCatalog, list.ListHotelCatalog } do
        for i = 0, 4 do
            local order = orders[i]
            local base = order.ReserveBase
            local to = order.ToPlayerId.BaseId.Id
            if base.Reserved and (to == own or to == 0) then
                table.insert(arrived, deliver(me, base.Present, function()
                    base.Reserved = false
                end))
            end
        end
    end
    for i = 0, 4 do
        local order = list.ListMilage[i]
        if order.Reserved then
            table.insert(arrived, deliver(me, order.Present, function()
                order.Reserved = false
            end))
        end
    end
    if #arrived == 1 then
        screen.toast(`Delivered: {arrived[1]}`)
    elseif #arrived > 1 then
        screen.toast(`Delivered {#arrived} orders`)
    end
end

local function setup(ctx)
    local settings = ctx.settings
    local frames = 0
    game.onFrame(function()
        frames += 1
        if frames % EVERY ~= 0 or not settings.orders_instant or not ctx.active() or #acnh.actors("PlayerActor") == 0 then
            return
        end
        local me = acnh.me()
        if me then
            check(me)
        end
    end)
end

return {
    title = "Orders",
    settings = {
        { "orders_instant", true, name = "Orders arrive at once", info = "Nook Shopping, Nook Miles and hotel orders do not wait for the mail" },
    },
    setup = setup,
}
