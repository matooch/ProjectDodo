-- A year of 20 days, five in each season: at 5 AM the island goes to the next of them. The four holidays among them stay,
-- other events do not take place, birthdays do, and each night counts as one.
local acnh = require("@acnh")
local tables = require("@acnh/tables")
local clock = require("./clock")

local types = acnh.define({
    GameClock = { functions = { update = "0x9818cc void(GameClock* clock)" } }, -- each frame: reads the console's clock into now
    -- The two dates the save has of its last day, and how long ago they were
    DayChange = { fields = { daysB = "0x8 s64", lastB = "0x20 CalendarTime" } },
    -- "The system is set to a date outside the supported range": true past the end of 2060
    DateRange = { functions = { isOutside = "0xf3f708 bool()" } },
})

local HOUR, DAY = 3600, 86400
local NEW_DAY = 5 * HOUR
local LAST_YEAR, BACK_TO = 2099, 2027 -- the last year the game's clock takes, and the one after it
local PLAYED = { -- month, day
    { 1, 1 }, { 1, 20 }, { 2, 14 }, { 3, 12 }, { 4, 3 }, { 4, 20 }, { 5, 10 }, { 5, 25 }, { 6, 10 }, { 7, 5 },
    { 7, 18 }, { 8, 10 }, { 8, 18 }, { 9, 10 }, { 10, 5 }, { 10, 31 }, { 11, 10 }, { 11, 20 }, { 12, 12 }, { 12, 24 },
}
local KEPT = { Halloween = true, XmasEve = true, XmasReady1 = true, XmasReady2 = true, Valentine = true, NewYear = true,
    PlayerBirthday = true, NpcBirthday = true, TotakekeLive = true, FirstLive = true, RegionEvent = true, EventNone = true }

local calendar = {
    title = "Calendar",
    settings = {
        { "calendar_year", true, name = "A year of 20 days", info = "With the four holidays. Needs days of 20 minutes" },
        { "calendar_birthdays", true, name = "Birthdays on played days", info = "A villager's on the nearest one; yours is played" },
    },
}

local function at(year, month, day)
    return os.time({ year = year, month = month, day = day, hour = 0 })
end

local HOLIDAYS = { ["1/1"] = true, ["2/14"] = true, ["10/31"] = true, ["12/24"] = true }

-- Which of the days is nearest to a day of the year
local function nearest(days, month, day, free)
    local wanted, best, apart = at(2027, month, day), nil, math.huge
    for i, date in days do
        local off = math.abs(at(2027, date[1], date[2]) - wanted) / DAY
        off = math.min(off, 365 - off)
        if off < apart and not (free and HOLIDAYS[`{date[1]}/{date[2]}`]) then
            best, apart = i, off
        end
    end
    return best
end

-- The year's days: the game reads a player's birthday from the save in many places, so the island plays that day in
-- place of the one nearest to it
local function playedDays(birthdays)
    local days = table.clone(PLAYED)
    for _, player in if birthdays then acnh.players() else {} do
        local date = player.save.BirthDay
        if date.Month >= 1 and date.Month <= 12 and date.Day >= 1 and not HOLIDAYS[`{date.Month}/{date.Day}`] then
            days[nearest(days, date.Month, date.Day, true)] = { date.Month, date.Day }
        end
    end
    table.sort(days, function(a, b)
        return a[1] * 100 + a[2] < b[1] * 100 + b[2]
    end)
    return days
end

-- The first played day from a day on (both as their midnight)
local function firstFrom(day, days)
    local year = os.date("!*t", day).year
    for y = year, math.min(year + 1, LAST_YEAR) do
        for _, date in days do
            local found = at(y, date[1], date[2])
            if found >= day then
                return found
            end
        end
    end
    return at(BACK_TO, 1, 1)
end

-- What the tables had, by row, to put it back
local wereEvents, wereBirthdays = game.keep("calendarEvents", {}), game.keep("calendarBirthdays", {})

local function setEvents(on)
    local events = tables.CalendarEventParam
    if not events then
        return false
    end
    for i, row in events do
        if not KEPT[row.LabelShort] then
            local were = wereEvents[i]
            if on and not were then
                were = {}
                for _, column in { "MonthNorth", "MonthSouth" } do
                    were[column] = row[column]
                end
                for year = 2000, 2060 do
                    were["Month" .. year] = row["Month" .. year]
                end
                wereEvents[i] = were
            end
            for column, month in were or {} do
                row[column] = if on then 0 else month
            end
        end
    end
    return true
end

local function setBirthdays(on)
    local villagers = tables.NmlNpcParam
    if not villagers then
        return false
    end
    local days = playedDays(true)
    for i, row in villagers do
        if row.BirthMonth > 0 then
            wereBirthdays[i] = wereBirthdays[i] or { row.BirthMonth, row.BirthMDay }
            local month, day = wereBirthdays[i][1], wereBirthdays[i][2]
            if on then
                local date = days[nearest(days, month, day)]
                month, day = date[1], date[2]
            end
            row.BirthMonth, row.BirthMDay = month, day
        end
    end
    return true
end

function calendar.setup(ctx)
    local data = ctx.data("calendar") -- day: the island's, as its midnight
    local function isOn()
        return ctx.settings.calendar_year and clock.moment() ~= nil and ctx.active()
    end

    local checked -- the hour looked at last
    types.GameClock.update:replace(function(original, self)
        original(self)
        local now = self.now
        local hour = now.day * 24 + now.hour
        if hour == checked and data.day or not isOn() then
            return
        end
        checked = hour
        local moment = clock.moment()
        local day = (moment - NEW_DAY) // DAY * DAY
        if not data.day then
            data.day = day -- the year begins with the next one
        elseif day ~= data.day then
            data.day = firstFrom(day, playedDays(ctx.settings.calendar_birthdays))
            if data.day ~= day then
                clock.goTo(data.day + moment - day)
                original(self)
            end
        end
    end)

    -- The days between were not lived: no weeds, cockroaches or letters of weeks
    types.DayChange.apply:before(function(change)
        if not isOn() then
            return
        end
        local today = change.today
        local before = os.date("!*t", at(today.year, today.month, today.day) - DAY)
        for days, last in { days = "last", daysB = "lastB" } do
            if change[days] ~= 0 and change[days] ~= 1 then
                change[days] = 1
                change[last].year, change[last].month, change[last].day = before.year, before.month, before.day
            end
        end
    end)

    types.DateRange.isOutside:replace(function(original)
        local now = types.GameClock.instance().now
        return original() and not (clock.moment() and now.year > 2060 and now.year <= LAST_YEAR)
    end)

    local events, birthdays = false, false
    game.onFrame(function()
        local on = isOn()
        if events ~= on and setEvents(on) then
            events = on
        end
        on = on and ctx.settings.calendar_birthdays and acnh.player() ~= nil
        if birthdays ~= on and setBirthdays(on) then
            birthdays = on
        end
    end)

    game.onUnload(function()
        setEvents(false)
        setBirthdays(false)
    end)
end

return calendar
