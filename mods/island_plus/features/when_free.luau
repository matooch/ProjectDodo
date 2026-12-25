-- What camper and moveout do waits until the player is free (the phone is put away), and the island is then loaded
-- again where they stand, so that it shows.
local screen = require("@acnh/screen")
local construction = require("./construction")

local CALM = 45 -- frames the player has been free, so no scene is about to go on

-- act(what) does it and returns what to tell the player, or nil. Returns queue(what)
return function(ctx, act)
    local pending, told
    local calm = 0
    game.onFrame(function()
        calm = if construction.wasFree() then calm + 1 else 0
        if calm < CALM or not ctx.active() then
            return
        end
        if pending then
            local what = pending
            pending, calm = nil, 0
            told = act(what)
            construction.reload()
        elseif told then
            screen.toast(told, 4)
            told = nil
        end
    end)
    return function(what)
        pending = what
    end
end
