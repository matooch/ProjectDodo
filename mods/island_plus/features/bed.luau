-- "Rest until the morning": one more answer when you lie in your bed at home. The time goes to the next 6 AM, and with it
-- comes all that a new day brings.
local acnh = require("@acnh")
local choices = require("./choices")
local clock = require("./clock")

local MORNING = 6

-- The next 6 o'clock after a moment, both in seconds as os.time's
local function nextMorning(now)
    local at = os.date("!*t", now)
    at.hour, at.min, at.sec = MORNING, 0, 0
    local morning = os.time(at)
    if morning <= now then
        at.day += 1
        morning = os.time(at)
    end
    return morning
end

return {
    title = "Bed",
    settings = {
        { "bed_rest", true, name = "Rest until the morning", info = "One more answer in your bed: on to 6 AM of the next day." },
    },
    setup = function(ctx)
        local resting -- frames until the time goes on
        local function text()
            return if ctx.settings.bed_rest and ctx.active() and clock.moment() then "Rest until the morning." else nil
        end
        local function rest()
            resting = 60
        end
        choices.add("OBJ_Bed", "001_a", text, rest)
        choices.add("OBJ_Bed", "011_a", text, rest)

        game.onFrame(function()
            if not resting then
                return
            end
            resting -= 1
            if resting <= 0 then
                resting = nil
                local now = clock.moment()
                if now then
                    clock.goTo(nextMorning(now))
                end
            end
        end)
    end,
}
