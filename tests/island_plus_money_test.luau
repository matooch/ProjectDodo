-- Island Plus's money maths. Run with a plain luau from the repository: luau tests/island_plus_money_test.luau
local money = require("../mods/island_plus/features/money")

local seed = 12345
local function rand(a, b)
    seed = (seed * 16807) % 2147483647
    return a + seed % (b - a + 1)
end

-- commas: the bells of the bank and the turnip market, written as the phone shows them
assert(money.commas(0) == "0" and money.commas(999) == "999")
assert(money.commas(1000) == "1,000" and money.commas(99999) == "99,999")
assert(money.commas(5000000) == "5,000,000")
assert(money.commas(-1234) == "-1,234")
assert(money.commas(12.7) == "12")

-- loans
assert(money.fee(0) == 0 and money.fee(1) == 1 and money.fee(1000) == 100)
assert(money.borrowable(0) == 5000000)
local paid, owed = money.borrow(0, 5000000)
assert(paid == 5000000 and owed == 5500000 and money.borrowable(owed) == 0)
assert(money.borrow(owed, 1) == 0)
paid, owed = money.borrow(0, 9999999)
assert(paid == 5000000)
paid, owed = money.borrow(0, -5)
assert(paid == 0 and owed == 0)
for _ = 1, 2000 do
    local was = rand(0, 5500000)
    local most = money.borrowable(was)
    assert(was + most + money.fee(most) <= 5500000, "over the limit")
    assert(most == 5000000 or was + most + 1 + money.fee(most + 1) > 5500000, "not all of it")
end
local taken, left = money.repay(1100, 500, 10000)
assert(taken == 500 and left == 600)
taken, left = money.repay(600, 10000, 10000)
assert(taken == 600 and left == 0)
assert(money.affordable(999, 100) == 9 and money.affordable(50, 100) == 0 and money.affordable(5, 0) == 0)
local w, s = money.split(150, 100, 100)
assert(w == 100 and s == 50 and money.split(201, 100, 100) == nil)

-- turnips: the shares of D11
local counts, rolls = { 0, 0, 0 }, 100000
for _ = 1, rolls do
    local buy, am, pm = money.turnipDay(rand)
    assert(buy >= 90 and buy <= 110)
    assert(am >= 50 and am <= 650 and pm >= 50 and pm <= 650)
    local top = math.max(am, pm)
    counts[if top <= 200 then 1 elseif top <= 400 then 2 else 3] += 1
end
assert(math.abs(counts[1] / rolls - 0.6) < 0.02, counts[1])
assert(math.abs(counts[2] / rolls - 0.3) < 0.02, counts[2])
assert(math.abs(counts[3] / rolls - 0.1) < 0.02, counts[3])
local week = money.weekOf(7, 8)
assert(#week == 14 and week[1] == 7 and week[2] == 8 and week[13] == 7 and week[14] == 8)

-- Redd: many days in a row, never the same offer twice running, always a missing genuine one
local genuine, fakes = {}, {}
for work = 1, 40 do
    table.insert(genuine, { id = work, work = work, fake = false })
    if work % 2 == 0 then
        table.insert(fakes, { id = 1000 + work, work = work, fake = true })
    end
end
local previous = {}
for day = 1, 200 do
    local missing = {}
    for i = 1, 1 + day % 7 do
        table.insert(missing, genuine[i])
    end
    local offer = money.artOffer(missing, genuine, fakes, previous, 4, rand)
    assert(#offer == 4)
    local works, sure, next_ = {}, false, {}
    for _, piece in offer do
        assert(not works[piece.work], "the same work twice")
        works[piece.work] = true
        sure = sure or (not piece.fake and piece.work <= 1 + day % 7)
        next_[piece.id] = true
    end
    assert(sure, "no missing genuine piece")
    local same = true
    for id in next_ do
        same = same and previous[id] == true
    end
    assert(not same, "the same offer again")
    previous = next_
end
assert(money.artOffer({}, genuine, fakes, {}, 4, rand) == nil)
-- a museum that lacks one work only still offers it, also when it was offered last time
local one = money.artOffer({ genuine[3] }, genuine, fakes, { [3] = true }, 4, rand)
assert(one ~= nil and #one == 4)

-- Redd in the phone: one artwork a day for each player, cleared by a new day
local data = { date = "day 1", offer = { 11, 22, 33, 44 } }
local sales = money.artSales(data, "day 1")
assert(money.artSales(data, "day 1") == sales, "a new table for the same day")
assert(data.date == "day 1" and data.offer[1] == 11, "the offer moved")
assert(money.artCanBuy(sales, 1, 0) == true and select(2, money.artCanBuy(sales, 1, 0)) == nil)
assert(money.artCanBuy(sales, 0, 0) == false and select(2, money.artCanBuy(sales, 0, 0)) == "no such artwork")
assert(money.artBuy(sales, 2, 0) and money.artSold(sales, 2) and not money.artSold(sales, 1))
local ok, why = money.artCanBuy(sales, 2, 0)
assert(not ok and why == "sold")
ok, why = money.artCanBuy(sales, 3, 0)
assert(not ok and why == "bought", why) -- player 0 has bought one already
ok, why = money.artCanBuy(sales, 3, 1)
assert(ok, why) -- another player may
assert(not money.artBuy(sales, 2, 1), "bought a sold piece")
assert(not money.artCanBuy(sales, 3.5, 1))
-- ctx.data keeps no key but strings and 1..n, so what the app saves must be keyed that way
for key, value in sales.sold do
    assert(type(key) == "number" and key >= 1 and key <= 4 and value == true, "a key ctx.data cannot keep")
end
for key in sales.bought do
    assert(type(key) == "number" and key >= 0 and key <= 7, "a key ctx.data cannot keep")
end
sales = money.artSales(data, "day 2")
assert(money.artSales(data, "day 2") == sales)
assert(not money.artSold(sales, 2) and money.artCanBuy(sales, 1, 0))

print("island_plus money: ok")
