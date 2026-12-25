-- Handing items over (the pockets first, then the home's storage) and paying for what arrived. Shared with orders.
local acnh = require("@acnh")

local NO_VARIANT = 0xffffffff
local NO_ITEM = 0xfffe

local buy = {}

-- How many the item as it is stands for
function buy.quantity(item)
    local accessor = item:accessor()
    return if accessor:isStackable() then accessor:quantity() else 1
end

-- `count` of the item: how many went to the pockets and how many to storage
function buy.deliver(me, item, count)
    local pockets = me:give(item, count)
    local stored = if pockets < count then me:store(item, count - pockets) else 0
    return pockets, stored
end

-- That the player has had it, as catalogs keep it
function buy.collect(me, item)
    if item.UniqueID == NO_ITEM then
        return
    end
    local all, id = me.other.ItemCollectBit.CollectBitFlag, item:resolvedId()
    if id < #all then
        all[id] = true
    end
    local variant = item:variantIndex()
    local variants = me.other.ItemRemakeCollectBit.CollectBitFlag
    if variant ~= NO_VARIANT and variant < #variants then
        variants[variant] = true
    end
end

function buy.money(me)
    return me:bells() + me:savings()
end

-- Takes `total` from the wallet first and then the savings: false when they do not have it
function buy.pay(me, total)
    if total > buy.money(me) then
        return false
    end
    local fromWallet = math.min(total, me:bells())
    if fromWallet > 0 then
        me:addBells(-fromWallet)
    end
    if total > fromWallet then
        me:addSavings(fromWallet - total)
    end
    return true
end

-- Buys `count` for `each` Bells, the wallet first, then savings. Only what arrived is paid for.
-- Returns how many went to the pockets, to storage, and what was paid
function buy.purchase(me, item, count, each, listed)
    if each > 0 then
        count = math.min(count, buy.money(me) // each)
    end
    if count < 1 then
        return 0, 0, 0
    end
    local pockets, stored = buy.deliver(me, item, count)
    local paid = (pockets + stored) * each
    if paid > 0 then
        buy.pay(me, paid)
    end
    if listed and pockets + stored > 0 then
        buy.collect(me, item)
    end
    return pockets, stored, paid
end

return buy
