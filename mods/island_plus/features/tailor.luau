-- A basket in the Able Sisters' fitting room: add what is tried on, then pay for all of it at once.
local acnh = require("@acnh")
local ui = require("@acnh/ui")
local screen = require("@acnh/screen")

local MOST = 40
local KINDS = 10 -- of clothes worn at once: the game's list of what a fitting buys is this long

local types = acnh.define({
    ShopBuyTailorSeq = {
        functions = {
            -- what is tried on and would be bought, into a sead list of items (buyList below)
            listBought = "0x311ca40 void(ptr seq, ptr list, bool wears)",
        },
    },
    Wallet = {
        functions = {
            -- what the fitting room counts for each thing bought
            countBought = "0x25772d0 void(PlayerIndex* player, ptr counter, s32 count)",
        },
    },
})
local BOUGHT_COUNTER = 0x5621738

local basket = {} -- { item = its 8 bytes, name, icon, price }, until bought or taken out; not saved
local mine
-- When the basket was asked for. It opens over the game once the player is out of the fitting room: a screen over a
-- page like this one can get no buttons (the workbench's list of recipes, crafting.luau)
local asked
local WAIT = 60 -- seconds it is waited for

local function total()
    local sum = 0
    for _, entry in basket do
        sum += entry.price
    end
    return sum
end

-- The list the game fills: count, room, the pointers, then a free list of as many items (8 bytes each)
local function buyList()
    local list = mem.temp(0x20 + KINDS * 16)
    local nodes, pointers = list + 0x20, list + 0x20 + KINDS * 8
    mem.write("s32", list + 4, KINDS)
    mem.write("u64", list + 8, pointers)
    mem.write("u64", list + 0x10, nodes)
    mem.write("u64", list + 0x18, nodes)
    for i = 0, KINDS - 2 do
        mem.write("u64", nodes + i * 8, nodes + (i + 1) * 8)
    end
    return list, pointers
end

local function triedOn(sequence)
    local list, pointers = buyList()
    types.ShopBuyTailorSeq.listBought(sequence._address, list, false)
    local found = {}
    for i = 0, mem.read("s32", list) - 1 do
        local item = types.SaveItemName(mem.read("u64", pointers + i * 8))
        if not item:isEmpty() then
            table.insert(found, item)
        end
    end
    return found
end

-- An item kept as its 8 bytes, and made again where it is used: what the game or acnh.item gives is gone after the frame
local function itemOf(bytes)
    local item = types.SaveItemName.temp()
    mem.write("u64", item._address, bytes)
    return item
end

local function add(sequence)
    local added = 0
    for _, item in triedOn(sequence) do
        local bytes = mem.read("u64", item._address)
        local there = false
        for _, entry in basket do
            there = there or entry.item == bytes
        end
        local row = item:row()
        if not there and row and row.Price > 0 and #basket < MOST then
            table.insert(basket, { item = bytes, name = item:name(), icon = item:icon(), price = row.Price })
            added += 1
        end
    end
    screen.toast(
        if added > 0 then `Added {added}. Basket: {#basket}, {total()} Bells.` else "Nothing new to add.",
        3
    )
end

local function buy()
    local me = acnh.me()
    if #basket == 0 then
        return
    end
    local sum, count = total(), #basket
    if me:bells() < sum then
        screen.toast(`{sum - me:bells()} more Bells needed.`, 4)
        return
    end
    local paid, bought = 0, 0
    for i = #basket, 1, -1 do
        local entry = basket[i]
        -- pockets first, then the home's storage, as the fitting room does; paid only for what arrived
        if me:give(itemOf(entry.item), 1) == 1 or me:store(itemOf(entry.item), 1) == 1 then
            paid += entry.price
            bought += 1
            table.remove(basket, i)
        end
    end
    if bought > 0 then
        me:addBells(-paid)
        types.Wallet.countBought(me.index, game.base + BOUGHT_COUNTER, bought)
    end
    screen.toast(
        if bought == count
            then `Bought {bought} for {paid} Bells.`
            else `Bought {bought} of {count} for {paid} Bells: no room for the rest.`,
        4
    )
    mine:rebuild()
end

local function openWhenFree()
    if not asked or mine.isOpen then
        return
    end
    if os.clock() - asked > WAIT then
        asked = nil
        return
    end
    mine:open() -- gives up by itself while the player is busy, and is asked again
end

local function build(root)
    root:rect({ width = 1920, height = 1080, color = { 0, 0, 0 }, alpha = 0.55 })
    local panel = root:panel({ width = 1100, height = 860, radius = 48, color = { 255, 250, 230 } })
    local ink = { 110, 90, 60 }
    panel:text("Basket", { size = 56, y = 370, color = ink })
    panel:text(function()
        return `{#basket} {if #basket == 1 then "thing" else "things"}, {total()} Bells`
    end, { size = 40, y = 290, color = ink, room = 64 })
    if #basket == 0 then
        panel:text("Nothing in it yet.", { size = 40, color = ink })
        return
    end
    panel:list({
        width = 900, height = 580, y = -70, columns = 1, rowHeight = 100,
        count = function()
            return #basket
        end,
        cell = function(cell, index)
            cell:panel({ width = 880, height = 92, radius = 24, color = { 243, 232, 205 } })
            cell:image({
                x = -370, width = 80, height = 80,
                texture = function()
                    return basket[index()] and basket[index()].icon or ""
                end,
            })
            cell:text(function()
                return basket[index()] and basket[index()].name or ""
            end, { size = 36, x = -20, width = 560, align = "left", color = ink, room = 96 })
            cell:text(function()
                return basket[index()] and tostring(basket[index()].price) or ""
            end, { size = 36, x = 350, width = 160, color = ink, room = 16 })
        end,
        onPress = function(index)
            table.remove(basket, index) -- A takes it out
            mine:rebuild()
        end,
    })
end

return {
    title = "Able Sisters",
    settings = {
        { "tailor_basket", true, name = "Basket", info = "Minus in the fitting room adds; X, then Cancel, to pay" },
    },
    setup = function(ctx)
        -- TEST (remove)
        local once = 0
        game.onFrame(function()
            if once > 60 or not acnh.player() then
                return
            end
            once += 1
            if once ~= 60 then return end
            acnh.player().body.position = vector.create(862, 0, 962)
        end)
        local function on()
            return ctx.settings.tailor_basket and ctx.active()
        end
        mine = screen.new({
            keys = { x = { "Buy all", buy } },
            build = build,
            onOpen = function()
                asked = nil
            end,
        })
        game.onFrame(openWhenFree)
        ui.pages.ShopBuyTailorPage.onBuilt(function(page)
            page:key("minus", function()
                return if on() then "Add to basket" else ""
            end, function(sequence)
                if on() then
                    add(sequence)
                end
            end)
            -- not Plus: that buys
            page:key("x", function()
                return if on() then "Basket, after Cancel" else ""
            end, function()
                if on() then
                    asked = os.clock()
                end
            end)
        end)
    end,
}
