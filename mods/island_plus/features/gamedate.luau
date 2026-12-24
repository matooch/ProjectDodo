-- Island Plus: the game's date, whose day begins at 5 in the morning. Not a feature: main.luau does not load it.
local acnh = require("@acnh")

local gamedate = {}

-- A CalendarTime as year * 10000 + month * 100 + day
function gamedate.of(time)
    return time.year * 10000 + time.month * 100 + time.day
end

local function seconds()
    local now = acnh.types.GameClock.instance().now
    return os.time({ year = now.year, month = now.month, day = now.day, hour = now.hour }) - 5 * 3600
end

function gamedate.today()
    return tonumber(os.date("!%Y%m%d", seconds()))
end

-- Sunday is 0
function gamedate.weekday()
    return tonumber(os.date("!%w", seconds()))
end

return gamedate
