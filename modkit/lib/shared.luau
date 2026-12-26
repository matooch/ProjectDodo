-- What one mod offers another: require("@shared") is the same for all of them, in whatever order they load.
--
--   shared.offer(name, api)   as `name`, a table of functions for others; nil takes it back (when the mod is unloaded)
--   shared.of(name)           what is offered as that now, or nil
--   shared.with(name, f)      f(api) now or once it is offered, and again when it is offered anew. Returns a function that
--                             ends this: for the game.onUnload of the mod that asks
local shared = {}

local offers = {}
local waiting = {} -- by name: { [key] = f }

function shared.offer(name, api)
    offers[name] = api
    if api then
        for _, f in table.clone(waiting[name] or {}) do
            f(api)
        end
    end
end

function shared.of(name)
    return offers[name]
end

function shared.with(name, f)
    local all = waiting[name] or {}
    waiting[name] = all
    local key = {}
    all[key] = f
    if offers[name] then
        f(offers[name])
    end
    return function()
        all[key] = nil
    end
end

return shared
