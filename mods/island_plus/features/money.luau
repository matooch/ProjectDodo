-- Island Plus: the money maths of the bank, the turnip market and Redd's offer. Nothing of the game in here, so
-- tests/island_plus_money_test.luau can run it with a plain `luau`. Not a feature: main.luau does not load it.
-- rand(a, b) is an integer from a to b, as math.random.
local money = {}

-- ---- figures: bells as the phone writes them, for the bank and the turnip market ----------------------------------

-- `n` rounded down with a comma every three figures from the right: 12345 as "12,345", -1234 as "-1,234"
function money.commas(n)
    local sign, text = if n < 0 then "-" else "", tostring(math.abs(math.floor(n)))
    local groups = {}
    while #text > 3 do
        local cut = #text - 3
        table.insert(groups, 1, text:sub(cut + 1))
        text = text:sub(1, cut)
    end
    table.insert(groups, 1, text)
    return sign .. table.concat(groups, ",")
end

-- ---- loans (D10): up to 5,000,000 borrowed, a flat 10% fee, repaid any time -------------------------------------

money.MAX_PRINCIPAL = 5000000

-- The fee of a loan, rounded up
function money.fee(amount)
    return (amount + 9) // 10
end

-- What may be borrowed while `owed` (fees too) is open
function money.borrowable(owed)
    local room = money.MAX_PRINCIPAL + money.fee(money.MAX_PRINCIPAL) - owed
    local most = math.max(room * 10 // 11, 0)
    while most + 1 + money.fee(most + 1) <= room do
        most += 1
    end
    while most > 0 and most + money.fee(most) > room do
        most -= 1
    end
    return math.min(most, money.MAX_PRINCIPAL)
end

-- Borrowing `amount`: what is paid out, and what is owed after
function money.borrow(owed, amount)
    local paid = math.max(math.min(math.floor(amount), money.borrowable(owed)), 0)
    return paid, owed + paid + money.fee(paid)
end

-- Repaying up to `amount` with `cash` to hand: what is taken, and what is owed after
function money.repay(owed, cash, amount)
    local taken = math.max(math.min(math.floor(amount), owed, cash), 0)
    return taken, owed - taken
end

-- How many of `price` bells each can be paid for with `cash`
function money.affordable(cash, price)
    return if price > 0 then math.max(cash // price, 0) else 0
end

-- Paying `total`: from the wallet first, then the savings. nil when they do not have it
function money.split(total, wallet, savings)
    if total > wallet + savings then
        return nil
    end
    local first = math.min(total, wallet)
    return first, total - first
end

-- ---- turnips (D11) ------------------------------------------------------------------------------------------------

money.BUY = { 90, 110 }
money.SELL = { { share = 60, 50, 200 }, { share = 30, 200, 400 }, { share = 10, 400, 650 } }

-- A day's prices: what to buy for, and what the shop pays in the morning and in the afternoon
function money.turnipDay(rand)
    local buy = rand(money.BUY[1], money.BUY[2])
    local roll, range = rand(1, 100), money.SELL[#money.SELL]
    for _, one in money.SELL do
        if roll <= one.share then
            range = one
            break
        end
        roll -= one.share
    end
    return buy, rand(range[1], range[2]), rand(range[1], range[2])
end

-- The shop's 14 prices (a week's mornings and afternoons): today's in all, whichever day the game reads
function money.weekOf(am, pm)
    local week = {}
    for half = 1, 14 do
        week[half] = if half % 2 == 1 then am else pm
    end
    return week
end

-- ---- Redd (D18) ---------------------------------------------------------------------------------------------------

-- A piece: { id = the item, work = the artwork (a fake and its original share it), fake = boolean }
local function take(list, rand, used, avoid)
    local can = {}
    for _, piece in list do
        if not used[piece.work] and not (avoid and avoid[piece.id]) then
            table.insert(can, piece)
        end
    end
    if #can == 0 then
        return nil
    end
    local piece = can[rand(1, #can)]
    used[piece.work] = true
    return piece
end

-- `count` pieces for a day: first a genuine one the museum lacks, then any, some fake. Nothing that was offered last
-- time (`previous`, item ids as keys) while there is something else. nil when the museum has all: the game's choice
function money.artOffer(missing, genuine, fakes, previous, count, rand)
    if #missing == 0 then
        return nil
    end
    local used, offer = {}, {}
    local first = take(missing, rand, used, previous) or take(missing, rand, used)
    if first then
        table.insert(offer, first)
    end
    while #offer < count do
        local from = if rand(1, 2) == 1 then fakes else genuine
        local other = if from == fakes then genuine else fakes
        local piece = take(from, rand, used, previous) or take(other, rand, used, previous)
            or take(from, rand, used) or take(other, rand, used)
        if not piece then
            break
        end
        table.insert(offer, piece)
    end
    for i = #offer, 2, -1 do -- the sure one is not always first
        local j = rand(1, i)
        offer[i], offer[j] = offer[j], offer[i]
    end
    return offer
end

-- The phone's Redd app: one artwork a day for each player. `data` is ctx.data("redd"), where the offer also lives;
-- `sold` is by the offer's place and `bought` by the player, both as text: game.data keeps no list with gaps.
-- The offer's own date and offer are left as they are: only `sales`, and a new day clears them.
function money.artSales(data, today)
    local sales = data.sales
    if type(sales) ~= "table" or sales.date ~= today then
        sales = { date = today, sold = {}, bought = {} }
        data.sales = sales
    end
    return sales
end

function money.artSold(sales, place)
    return sales.sold[tostring(place)] == true
end

-- May `player` (a resident number, or nil for no one) buy place `place` today: no, and why not
function money.artCanBuy(sales, place, player)
    if place < 1 or math.floor(place) ~= place then
        return false, "no such artwork"
    end
    if money.artSold(sales, place) then
        return false, "sold"
    end
    if player ~= nil and sales.bought[tostring(player)] then
        return false, "bought"
    end
    return true
end

-- Marks it sold for `player`, as the game's one a day does: false when that was not allowed, and then nothing changes
function money.artBuy(sales, place, player)
    if not money.artCanBuy(sales, place, player) then
        return false
    end
    sales.sold[tostring(place)] = true
    if player ~= nil then
        sales.bought[tostring(player)] = true
    end
    return true
end

return money
