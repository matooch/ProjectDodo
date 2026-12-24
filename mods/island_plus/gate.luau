-- When Island Plus acts: from the island's second day, and never in an online session.
local acnh = require("@acnh")
local types = acnh.types

local gate = {}
local settings
local newDay, firstActive = {}, {}

local function online()
    local sessions = types.SessionMgr.instance()
    local session = sessions and sessions.session
    return session ~= nil and session.players > 1
end

function gate.active()
    return (settings.force_start or (game.data.day or 1) >= 2) and not online()
end

function gate.onNewDay(f)
    table.insert(newDay, f)
end

function gate.onFirstActive(f)
    table.insert(firstActive, f)
end

function gate.start(chosen)
    settings = chosen
    local due -- days that began; handled in a frame, once the island runs
    types.DayChange.apply:after(function(change)
        if change.days > 0 then
            due = true
        end
    end)
    game.onFrame(function()
        if due and types.PlayerActor and #acnh.actors("PlayerActor") > 0 then
            due = false
            game.data.day = (game.data.day or 1) + 1
            for _, f in newDay do
                game.run(f)
            end
        end
        if not game.data.active and #acnh.actors("PlayerActor") > 0 and gate.active() then
            game.data.active = true
            for _, f in firstActive do
                game.run(f)
            end
        end
    end)
end

return gate
