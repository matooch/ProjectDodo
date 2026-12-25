-- A day in 20 minutes, 14 of them daytime. The island's time is the mod's (game.clock): it is kept with the save, stands
-- still while the game is closed, in menus, conversations and while decorating, and shops never close.
--
-- For other features, require("./clock"): moment() and goTo(moment), dates in seconds as os.time's, nil and nothing while
-- the clock is the player's own; pause(name, on) holds it for as long as name has not let go; mayClose(entry, f): the shop
-- of that entry of the hours keeps the game's own while f() says so.
local acnh = require("@acnh")
local types = acnh.define({
    -- A facility is closed when the hour is not in [opens, closes), unless always is set (the reader is 0xfafca8)
    FacilityHours = {
        size = 3,
        fields = { always = "0x0 u8", opens = "0x1 s8", closes = "0x2 s8" },
        functions = { copy = "0x3f04470 void(FacilityHours* to, FacilityHours* from, u64 size)" }, -- memcpy: the table is read-only
    },
    GameClock = { functions = { update = "0x9818cc void(GameClock* clock)" } }, -- each frame: reads the console's clock into now
    FacilityHoursTable = { fields = { of = "0x0 FacilityHours[16]" } },
})

local hoursTable = types.FacilityHoursTable(game.base + 0x407fb5a)
local KEEP_HOURS = { 0, 5 } -- Nook's Cranny and the Able Sisters; the others never close
local shopsWere = game.keep("shopsWere", {})
local mayClose = {}

local function setShopsOpen(on)
    for _, i in KEEP_HOURS do
        local entry = hoursTable.of[i]
        shopsWere[i] = shopsWere[i] or entry.always
        local wanted = if on and not (mayClose[i] and mayClose[i]()) then 1 else shopsWere[i]
        if entry.always ~= wanted then
            local copy = types.FacilityHours.temp()
            copy.always, copy.opens, copy.closes = wanted, entry.opens, entry.closes
            types.FacilityHours.copy(entry, copy, 3)
        end
    end
end

local clock = {
    title = "Time",
    settings = {
        { "clock_day", true, name = "A day in 20 minutes", info = "14 of them daytime. Off: the clock you chose in Game" },
        { "clock_pause", true, name = "Time waits for you", info = "In menus, conversations and while decorating" },
        { "clock_shops", true, name = "Shops never close", info = "Nook's Cranny and the Able Sisters" },
    },
}

local running -- the speed the mod asked for, nil: the clock is the player's own
local holders = {}
local data

function clock.moment()
    return if running then game.clock() else nil
end

function clock.goTo(moment)
    if running then
        data.moment = game.clock(nil, moment)
    end
end

function clock.pause(name, on)
    holders[name] = on or nil
end

function clock.mayClose(entry, f)
    mayClose[entry] = f
end

local function run(speed, moment)
    if speed ~= running or moment then
        running = speed
        game.clock(speed, moment)
    end
end

local isDecorating = false -- the guide of the decorating mode at home is on the screen

-- Whether the player waits for the game or the game for the player
local function waits()
    local player = acnh.player()
    if not player then
        isDecorating = false
    end
    if not player or isDecorating or next(holders) then
        return true
    end
    local at = mem.temp(1)
    mem.write("u8", at, player.index)
    if types.PlayerControlLockMgr.isPlayerLocked(at, 0) then
        return true
    end
    return false
end

local function online()
    local sessions = types.SessionMgr.instance()
    local session = sessions and sessions.session
    return session ~= nil and session.players > 1
end

function clock.setup(ctx)
    data = ctx.data("clock")
    if not game.clock then
        print("this version of the port has no game.clock: days are as long as before")
        return
    end

    -- Before the game reads its first date
    if data.moment and ctx.settings.clock_day then
        run(0, data.moment)
    end

    types.InteriorGuideSeq.enterAppear:after(function()
        isDecorating = true
    end)
    types.InteriorGuideSeq.enterDisappear:after(function()
        isDecorating = false
    end)

    -- The game asks for the time zone once, as it starts: an island that went from December to June would be an hour behind
    types.GameClock.update:replace(function(original, self)
        original(self)
        if running then
            local zone = math.round((game.clock() - self.deviceTime) / 900) * 900
            if zone ~= self.zone and math.abs(zone) <= 14 * 3600 then
                self.zone = zone
                original(self)
            end
        end
    end)

    local frame = 0
    game.onFrame(function()
        setShopsOpen(ctx.settings.clock_shops and ctx.active())

        if not ctx.settings.clock_day then
            if running then
                running = nil
                data.moment = nil
                game.clock(false)
            end
            return
        end
        frame += 1
        if running and frame % 6 ~= 0 then
            return -- often enough to stop and go on
        end
        if not running and not (ctx.active() and acnh.player()) then
            return -- day 1 is in the player's own time
        end
        if online() then
            run(1) -- as fast as everyone's
        elseif ctx.settings.clock_pause and waits() or not acnh.player() then
            run(0)
        else
            run("curve")
        end
        data.moment = game.clock()
    end)

    game.onUnload(function()
        setShopsOpen(false)
    end)
end

return clock
