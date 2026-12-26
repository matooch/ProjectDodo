-- A year of 20 days, five in each season: at 5 AM the island goes to the next of them. The four holidays among them stay,
-- other events do not take place, birthdays do, and each night counts as one.
local acnh = require("@acnh")
local tables = require("@acnh/tables")
local clock = require("./clock")

local types = acnh.define({
    EventFlowActionState = { fields = { done = "0xb0 u32" } }, -- done = 1 ends an action
    GameClock = { functions = { update = "0x9818cc void(GameClock* clock)" } }, -- each frame: reads the console's clock into now
    -- The two dates the save has of its last day, and how long ago they were
    DayChange = { fields = { daysB = "0x8 s64", lastB = "0x20 CalendarTime" } },
    -- "The system is set to a date outside the supported range": true past the end of 2060
    DateRange = { functions = { isOutside = "0xf3f708 bool()" } },
    -- Whether the island has come far enough for an event of CalendarEventParam: all that looks for the day's events asks it
    CalendarGate = { functions = { isOpen = "0x779630 bool(void* mgr, SafeString* label, s32 any)" } },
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
        { "calendar_quiet", true, name = "Quiet mornings", info = "The announcement says nothing, except on the four holidays" },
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
local wereBirthdays = game.keep("calendarBirthdays", {})

local closed = {} -- the events that are switched off, by LabelLong
local function isClosed(label)
    if closed[label] == nil then
        closed[label] = false
        for _, row in tables.CalendarEventParam or {} do
            closed[row.LabelLong] = not KEPT[row.LabelShort]
        end
    end
    return closed[label]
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

-- Dates of the save (year, month and day: 16, 8 and 8 bits) or of the clock, as their midnight; nil: none
local function midnight(date)
    date = types.CalendarTime(date._address)
    return if date.year > 0 and date.month > 0 and date.day > 0 then at(date.year, date.month, date.day) else nil
end

local function setDate(date, day)
    local new = os.date("!*t", day)
    date = types.CalendarTime(date._address)
    date.year, date.month, date.day = new.year, new.month, new.day
end

-- Lists of letters that are to come, and how long they are
local LETTERS = { ListTomorrowNpc = 30, ListTomorrowSystem = 24, ListInScene = 8, ListMilage = 5, ListCatalog = 5,
    ListCommune = 8, unknown_0b19f47f = 5, ListHotelCatalog = 5 }

-- The last day of the island was so long ago for the game; with its dates moved along, it is yesterday, and what was
-- before keeps its distance. Turned back to the first year, everything the island remembers goes with it.
local function mover(last, by)
    return function(date)
        local day = midnight(date)
        if day and (day <= last or by < 0) then
            setDate(date, math.max(day + by, at(2000, 1, 1)))
        end
    end
end

local function moveIsland(last, by)
    local land = acnh.land()
    local isBack = by < 0
    local move = mover(last, by)

    local villagers = land.Npc.NpcVillager
    local function moveOf(list, count)
        for i = 0, count - 1 do
            for j = 0, 7 do
                local memory = list[i].Memory[j]
                move(memory.LastTalkDate)
                move(memory.LastMailSendDate)
                move(memory.GreetingSetDate)
                if isBack then
                    move(memory.HandleNameUpdateDate)
                end
            end
            if isBack then
                move(list[i].PhraseSetDate)
                move(list[i].BirthDate) -- the day it came
                for j = 0, 159 do
                    move(list[i].LightMemory[j].LastTalkDate)
                    move(list[i].LightMemory[j].HandleNameUpdateDate)
                end
            end
        end
    end
    moveOf(villagers.Animal, 10)
    if isBack then
        moveOf(villagers.MoveInAnimal, 4)
        moveOf(villagers.MoveOutAnimal, 10)
        for i = 0, 419 do
            move(villagers.NpcArchive[i].MoveoutDate)
        end
        for i = 0, 1023 do
            move(land.Museum.DonationDate[i])
        end
        move(villagers.LastSurpriseDate)
        move(land.LandTime.CreateDate)
        move(land.BulletinBoard.BuiltDate)
        for i = 0, 29 do
            move(land.BulletinBoard.Stock.Buffer[i].Date)
        end
        move(land.NpcCamp.LastVisitTime)
        move(villagers.Quest.Sick.CureDate)
    end

end

-- The players' saves load after the island's first day change, and the game counts then how long they were away
local waiting -- { last, by }
local tooMany -- days that were counted and not played

local function movePlayers(last, by)
    local players = acnh.players()
    waiting = if #players == 0 then { last, by } else nil
    local isBack = by < 0
    local move = mover(last, by)
    for _, player in players do
        move(player.save.LastPlayDate)
        if isBack then
            move(player.save.BirthdayLiveDate)
            move(player.save.ProfileMain.TimeStamp)
            for i = 0, 99 do
                move(player.other.LatestCatalogInfo.LatestTime[i])
            end
            for i = 0, 4 do
                move(player.other.Memories.Memories[i].Date)
            end
            -- Letters that are to come, and the one to yourself
            for list, count in LETTERS do
                for i = 0, count - 1 do
                    local letter = player.other.PostingReserveList[list][i]
                    move(if list == "ListMilage" then letter.Date else letter.ReserveBase.Date)
                end
            end
            local mail = player.other.MailUserInfo
            move(mail.TemporaryMail.MailText.MailPackage.Date)
            move(mail.FutureMail.MailText.MailPackage.Date)
            move(mail.FutureMailDate)
            move(player.other.MoveOutBoxMoney)
            for _, unknown in { "unknown_b58743fe", "unknown_a4e58b58", "unknown_bbfb1a0c" } do
                move(player.other[unknown])
            end
        end
    end
end

local function moveDates(last, by)
    moveIsland(last, by)
    movePlayers(last, by)
end

-- The last day the island began, nil before a save loads
local function lastDay()
    local land = acnh.land()
    return land and midnight(land.LandTime.LastGrowUpTime)
end

-- The island goes on at an earlier date, with all dates of the save: its last day becomes the day before
local function turnBack(today)
    local last = lastDay()
    local by = today - DAY - last
    moveDates(last, by)
    local time = acnh.land().LandTime
    setDate(time.LastGrowUpTime, last + by)
    setDate(time.unknown_a8cbefd7, last + by) -- the same, for the other count of days
end

function calendar.setup(ctx)
    local data = ctx.data("calendar") -- day: the island's, as its midnight
    local started = false
    local function isOn()
        -- Not before the first frame: the clock's first update is before the flags that active() reads, and crashed
        return started and ctx.settings.calendar_year and clock.moment() ~= nil and ctx.active()
    end

    local checked -- the hour looked at last
    -- An earlier date to go to, from the last year to the first or because the player chose it. The game begins no day
    -- that is before its last one: it begins the one after it, and once the island is gone from the screen the date turns
    local turnTo, indoors
    types.GameClock.update:replace(function(original, self)
        original(self)
        if waiting then
            tooMany = waiting[2] // DAY
            movePlayers(waiting[1], waiting[2])
        end
        -- Out of a building the island is gone from the screen before the game has seen that a day is over
        local stage = if turnTo and not acnh.player() then acnh.stage() else nil
        if stage == "MainField" and not indoors or stage == "GrowUp" then
            data.day = turnTo
            turnTo = nil
            turnBack(data.day)
            clock.goTo(data.day + NEW_DAY)
            local locked = self.locked
            self.locked = false
            original(self)
            self.locked = locked
        end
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
            local last = lastDay()
            data.day = firstFrom(day, playedDays(ctx.settings.calendar_birthdays))
            if last and data.day <= last and acnh.player() then
                turnTo = data.day
                indoors = acnh.stage() ~= "MainField"
                data.day = last + DAY
                clock.goTo(data.day + NEW_DAY)
                original(self)
            elseif data.day ~= day then
                clock.goTo(data.day + moment - day)
                original(self)
            end
        end
    end)

    -- The days between were not lived: no weeds, cockroaches or letters of weeks, and no villager who missed you
    types.DayChange.apply:before(function(change)
        if not isOn() then
            return
        end
        change = types.DayChange(change._address) -- with our fields
        local today, last = midnight(change.today), midnight(change.last)
        if change.days ~= 0 and change.days ~= 1 then
            moveDates(last, today - DAY - last)
        end
        for days, field in { days = "last", daysB = "lastB" } do
            if change[days] ~= 0 and change[days] ~= 1 then
                change[days] = 1
                setDate(change[field], today - DAY)
            end
        end
    end)

    -- The morning announcement stays, as it gives the day's letters and counts what was built, but nobody speaks
    acnh.actions.OpenMessageWindow.start:replace(function(original, action, place)
        local day = os.date("!*t", data.day or 0)
        if
            ctx.settings.calendar_quiet
            and isOn()
            and not HOLIDAYS[`{day.month}/{day.day}`]
            and string.find(action:get("MessageID"), "TalkSNpc/PublicAnnouncement/", 1, true) == 1
        then
            types.EventFlowActionState(action._address).done = 1
        else
            original(action, place)
        end
    end)

    local isPlayed = false -- isOn() in this frame: the game asks many times in each
    types.CalendarGate.isOpen:after(function(_, label, _, open)
        return if open and isPlayed and isClosed(label:text()) then false else nil
    end)

    types.DateRange.isOutside:replace(function(original)
        local now = types.GameClock.instance().now
        return original() and not (clock.moment() and now.year > 2060 and now.year <= LAST_YEAR)
    end)

    local birthdaysOf = 0 -- how many residents the villagers' birthdays were set for; 0: they are the game's
    local frame = 0
    game.onFrame(function()
        started = true
        isPlayed = isOn()
        frame += 1
        if frame % 8 ~= 1 then
            return -- it takes a while to look at every resident
        end
        if tooMany and acnh.player() then
            local me = acnh.me()
            local away = me:flag("PastDaysFromLastPlay")
            if tooMany > 0 and away > tooMany then
                me:setFlag("PastDaysFromLastPlay", away - tooMany)
            end
            tooMany = nil
        end
        -- Also while a day loads and nobody is on the screen: that is when the game sees whose birthday it is
        local wanted = isOn() and ctx.settings.calendar_birthdays
        local residents = if wanted then #acnh.players() else 0
        if residents ~= birthdaysOf and not (wanted and residents == 0) and setBirthdays(wanted) then
            birthdaysOf = residents
        end
    end)

    game.onUnload(function()
        setBirthdays(false)
    end)
end

return calendar
