-- What camper and moveout change is done while the island loads, where the game keeps it (a write into the island's
-- data while it runs is lost at the next save), and the island is loaded again for it as soon as the player is free.
local acnh = require("@acnh")
local construction = require("./construction")
local types = acnh.types

local at_load = {}
local CALM = 45 -- frames the player has been free

-- ctx, name: whose data keeps what waits. options.apply(what): writes it, at a load; options.before(what): right
-- before the island is loaded again for it, while it still runs; options.done(what): after, in a frame
function at_load.queue(ctx, name, options)
    local applied
    local function apply()
        local data = ctx.data(name)
        local what = data.pending
        if what then
            data.pending = nil
            options.apply(what)
            applied = what
        end
    end
    -- A new day chooses its own camper in apply: ours comes after it
    types.DayChange.apply:before(function(change)
        if change.days == 0 then
            apply()
        end
    end)
    types.DayChange.apply:after(function(change)
        if change.days > 0 then
            apply()
        end
    end)

    local calm = 0
    game.onFrame(function()
        if not construction.isFree() then
            calm = 0
            return
        end
        calm += 1
        if applied then
            if calm >= CALM then
                local what = applied
                applied = nil
                options.done(what)
            end
        elseif calm == CALM and ctx.data(name).pending and ctx.active() then
            if options.before then
                options.before(ctx.data(name).pending)
            end
            construction.reload()
            calm = 0
        end
    end)

    return function(what)
        ctx.data(name).pending = what
    end
end

return at_load
