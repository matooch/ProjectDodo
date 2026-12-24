-- The bank (brief S8): starter bells once, and loans (D9, D10), in a phone app. The ledger is the mod's own (ctx.data),
-- not the house's loan, so the house story is untouched. What is paid out goes to the wallet (up to what it holds
-- without money bags), the rest into the savings; what is paid comes from the wallet first.
local acnh = require("@acnh")
local phone = require("@acnh/phone")
local screen = require("@acnh/screen")
local money = require("./money")

local WALLET, SAVINGS_MAX = 99999, 999999999

local function commas(n)
    local text = tostring(math.floor(n))
    local done
    repeat
        text, done = string.gsub(text, "^(-?%d+)(%d%d%d)", "%1,%2")
    until done == 0
    return text
end

-- Puts bells in the wallet and the savings: how many there was room for
local function receive(me, amount)
    local inWallet = me:addBells(math.max(math.min(amount, WALLET - me:bells()), 0))
    return inWallet + me:addSavings(amount - inWallet)
end

-- Takes `total` from the wallet and then the savings: false when they do not have it
local function pay(me, total)
    local first, second = money.split(total, me:bells(), me:savings())
    if not first then
        return false
    end
    me:addBells(-first)
    me:addSavings(-second)
    return true
end

return {
    title = "Bank",
    settings = {
        { "bank_on", true, name = "Bank app", info = "Loans and starter bells, in the phone" },
        { "bank_starter", 500000, name = "Starter bells", info = "Paid once per island; 0 for none", min = 0, max = 1000000,
            step = 50000 },
    },
    setup = function(ctx)
        local function ledger()
            local data = ctx.data("bank")
            data.owed = data.owed or 0
            return data
        end

        local function on()
            return ctx.settings.bank_on and ctx.active()
        end

        -- Once per island
        local function starter()
            local data, me = ledger(), acnh.me()
            if not on() or data.starter or not me or ctx.settings.bank_starter <= 0 then
                return
            end
            data.starter = true
            local amount = receive(me, math.floor(ctx.settings.bank_starter))
            screen.toast(`{commas(amount)} starter bells arrived`, 4)
        end

        ctx.islandSetup({
            id = "bank_starter",
            name = "Starter money",
            info = "Bells to begin with, once (the amount is in the mod's settings)",
            apply = starter,
        })

        local function borrow(amount)
            local data, me = ledger(), acnh.me()
            amount = math.min(amount, math.max(WALLET - me:bells(), 0) + SAVINGS_MAX - me:savings())
            local paid, owed = money.borrow(data.owed, amount)
            if paid > 0 then
                data.owed = owed
                receive(me, paid)
                screen.toast(`Borrowed {commas(paid)} bells`, 3)
            end
        end

        local function repay(amount)
            local data, me = ledger(), acnh.me()
            local taken, owed = money.repay(data.owed, me:bells() + me:savings(), amount)
            if taken > 0 and pay(me, taken) then
                data.owed = owed
                screen.toast(`Repaid {commas(taken)} bells`, 3)
            end
        end

        local function ask(title, most, done)
            if most <= 0 then
                screen.toast("Nothing to do that with", 3)
                return
            end
            screen.prompt({ max = most, title = title, unit = "bells" }, function(amount)
                if amount and amount > 0 and on() then
                    done(amount)
                end
            end)
        end

        phone.app({
            name = "Bank",
            icon = "Layout_MenuIcon_MoneyBag039",
            color = { 70, 140, 90 },
            page = function(column)
                if not on() then
                    column:text("The bank opens on your island's second day.", { wrap = true, size = 30 })
                    return
                end
                local function line(name, amount)
                    column:text(function()
                        return `{name}: {commas(amount())}`
                    end, { size = 30 })
                end
                line("Wallet", function() return acnh.me():bells() end)
                line("Savings", function() return acnh.me():savings() end)
                line("Loan to repay", function() return ledger().owed end)
                line("Can borrow", function() return money.borrowable(ledger().owed) end)
                column:button({ text = "Borrow (10% fee)", onPress = function()
                    ask("Borrow", money.borrowable(ledger().owed), function(amount)
                        screen.confirm({ text = `Borrow {commas(amount)} and repay {commas(amount + money.fee(amount))}?` },
                            function(yes)
                                if yes then
                                    borrow(amount)
                                end
                            end)
                    end)
                end })
                column:button({ text = "Repay", onPress = function()
                    local me = acnh.me()
                    ask("Repay", math.min(ledger().owed, me:bells() + me:savings()), repay)
                end })
                column:button({ text = "Withdraw savings", onPress = function()
                    local me = acnh.me()
                    ask("Withdraw", math.min(me:savings(), math.max(WALLET - me:bells(), 0)), function(amount)
                        local who = acnh.me()
                        local moved = who:addBells(math.min(amount, who:savings()))
                        who:addSavings(-moved)
                    end)
                end })
                column:button({
                    text = "Get starter bells",
                    visible = function()
                        return not ledger().starter and ctx.settings.bank_starter > 0
                    end,
                    onPress = starter,
                })
            end,
        })
    end,
}
