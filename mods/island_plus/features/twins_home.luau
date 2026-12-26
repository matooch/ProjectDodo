-- Timmy and Tommy are in their home (features/special_homes.luau) while Nook's Cranny is closed: the shop closes at night as in
-- the game once they have one. features/at_home.luau has them there.
local acnh = require("@acnh")
local atHome = require("./at_home")
local clock = require("./clock")
local rules = require("./at_home_rules")

local SLOT = 6 -- the twins' home
local SHOP = 0 -- Nook's Cranny in Short Days' table of hours
local STRING, HOURS_NAME = 0x4ab2020, 0xd0 -- where the vtable of the game's string is; the name in the question for a shop's hours

local types = acnh.define({
    TwinsHome = { functions = { isClosed = "0xfafca8 bool(ptr question)" } }, -- Early Bird and Night Owl counted in
})

local question
local function isShopClosed()
    if not question then
        question = mem.alloc(0xe0)
        mem.write("u64", question + HOURS_NAME, mem.read("u64", game.base + STRING) + 0x10)
        mem.write("u64", question + HOURS_NAME + 8, question)
        for i, byte in { string.byte("Market\0", 1, -1) } do
            mem.write("u8", question + i - 1, byte)
        end
    end
    return types.TwinsHome.isClosed(question)
end

return {
    title = "The twins at home",
    settings = {
        { "twins_home", true, name = "Timmy and Tommy at home", info = "Once they have one: Nook's Cranny closes at night" },
    },
    setup = function(ctx)
        clock.with(function(days)
            days.mayClose(SHOP, function()
                return atHome.stands(SLOT) and ctx.settings.twins_home and ctx.active()
            end)
        end)
        game.onUnload(function()
            local days = clock.now()
            if days then
                days.mayClose(SHOP, nil)
            end
        end)
        atHome.add(ctx, {
            slot = SLOT,
            labels = { "rcm", "rct" }, -- Timmy, Tommy
            isOn = function()
                return ctx.settings.twins_home
            end,
            areHome = function()
                return acnh.flag("MarketBuilt") ~= 0 and isShopClosed()
            end,
            line = function(turn, isDecorated)
                return rules.twinsLine(types.GameClock.instance().now.hour, isShopClosed(), isDecorated, turn)
            end,
        })
    end,
}
