-- Island Plus: the clock of the mod Short Days (mods/short_days), when it is on. Not a feature: main.luau does not load it.
--   moment(), goTo(moment)   the island's date in seconds as os.time's; nil and nothing without it
--   now()                    what the mod offers, or nil
--   with(f)                  f(what the mod offers), now or once it is loaded
local shared = require("@shared")

local clock = {}

function clock.moment()
    local days = clock.now()
    return days and days.moment()
end

function clock.goTo(moment)
    local days = clock.now()
    if days then
        days.goTo(moment)
    end
end

function clock.with(f)
    game.onUnload(shared.with("short_days", f))
end

-- What the mod offers now, or nil
function clock.now()
    return shared.of("short_days")
end

return clock
