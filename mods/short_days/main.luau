-- Short Days: a day in 20 minutes and a year of 20 days, from the island's second day on. For a game that is otherwise as it
-- was, and for Island Plus.
--
-- For other mods, require("@shared").of("short_days") (Island Plus's features/clock.luau does so):
--   moment(), goTo(moment)   the island's date in seconds as os.time's; nil and nothing while the clock is the player's own
--   mayClose(entry, f)       the shop of that entry of the table of hours keeps the game's own while f() says so; nil: no more
--   adopt(old)               { moment, day } of an island whose time another mod kept until now. While mods load only
local shared = require("@shared")
local acnh = require("@acnh")
local clock = require("./clock")
local calendar = require("./calendar")

local entries = {}
for _, part in { clock, calendar } do
    table.insert(entries, part.title)
    for _, entry in part.settings do
        table.insert(entries, entry)
    end
end

local started = false -- the first frame has run: before it the game has no flags yet, and reading one crashes it
game.onFrame(function()
    started = true
end)

-- More in the session than play here: someone is visiting, or we are. Players on one console are not "online".
local function online()
    local sessions = acnh.types.SessionMgr.instance()
    local session = sessions and sessions.session
    if not session or session.players <= 1 then
        return false
    end
    local here = 0
    for _, player in acnh.actors("PlayerActor") do
        if player:isLocal() then
            here += 1
        end
    end
    return session.players > math.max(here, 1)
end

local ctx = {
    settings = game.settings(entries),
    -- The island's first day is the game's own: its story waits for a morning. False before a save is loaded
    active = function()
        if not started then
            return false
        end
        local ok, done = pcall(acnh.flag, "FinishiPC1Prologue")
        return ok and done ~= 0 and not online()
    end,
    data = function(name)
        local all = game.data
        all[name] = all[name] or {}
        return all[name]
    end,
}

for _, part in { clock, calendar } do -- the calendar's hook goes around the clock's
    local ok, why = pcall(part.setup, ctx)
    if not ok then
        print(`short_days: {part.title} is off: {why}`)
    end
end

shared.offer("short_days", {
    moment = clock.moment,
    goTo = clock.goTo,
    mayClose = clock.mayClose,
    adopt = function(old)
        if old.moment and not game.data.clock.moment then
            game.data.calendar.day = old.day
            clock.adopt(old.moment)
            print("short_days: the island's time goes on from where it was")
        end
    end,
})
game.onUnload(function()
    shared.offer("short_days", nil)
end)
