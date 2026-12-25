-- When Island Plus acts: from the island's second day, and never in an online session.
-- The second day is read from the save: the island's flag that the first day's story is over. So an island that is
-- already past it when the mod is installed counts at once, and nothing has to be counted.
local acnh = require("@acnh")
local types = acnh.types

local gate = {}
local settings
local newDay, firstActive = {}, {}

-- More in the session than play here: someone is visiting, or we are. Players on one console are not "online".
local function online()
    local sessions = types.SessionMgr.instance()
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

local started = false -- the first frame has run: before it the game has no flags yet, and reading one crashes it

-- Land flag "FinishiPC1Prologue" is set once the first player's first day is over. False before a save is loaded.
local function secondDay()
    if not started then
        return false
    end
    local ok, done = pcall(acnh.flag, "FinishiPC1Prologue")
    return ok and done ~= 0
end

function gate.active()
    return (settings.force_start or secondDay()) and not online()
end

function gate.onNewDay(f)
    table.insert(newDay, f)
end

function gate.onFirstActive(f)
    table.insert(firstActive, f)
end

function gate.start(chosen)
    settings = chosen
    -- The day that began, seen to in a frame, once the island runs. The game's day change can run more than once for
    -- one day, so it is kept by its date.
    local due
    types.DayChange.apply:after(function(change)
        if change.days > 0 then
            local today = change.today
            due = today.year * 10000 + today.month * 100 + today.day
        end
    end)
    local players = acnh.watch("PlayerActor")
    local frame = 0
    game.onFrame(function()
        started = true
        frame += 1
        if frame % 30 ~= 0 or next(players()) == nil or not gate.active() then
            return
        end
        if not game.data.active then
            game.data.active = true
            game.data.day = game.data.day or 2
            for _, f in firstActive do
                game.run(f)
            end
        end
        if due and due ~= game.data.lastDay then
            game.data.lastDay = due
            game.data.day += 1
            for _, f in newDay do
                game.run(f)
            end
        end
        due = nil
    end)
end

return gate
