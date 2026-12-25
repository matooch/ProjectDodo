-- Fishing: a year has only so many of each fish, and a catch is told without its joke.
--
-- The game chooses what swims by where, when and how rare. What has been caught often enough this year is drawn again here,
-- so other fish take its place. The count is the island's, for all its residents, and begins again with the year.
local acnh = require("@acnh")
local endOf = require("./fish_text")
local gamedate = require("./gamedate")
local types = acnh.define({
    -- Puts fish in the water around the player. choose: what is to swim there, by `kind` of water (0 rivers and ponds, 1 the
    -- sea); false for nothing
    FishComponentFieldCreate = { functions = { choose = "0x12d141c bool(ptr self, ptr item, s32 kind)" } },
    FishText = { functions = { show = "0x1aa33e4 void(ptr reader, WideBuffer* text)" } },
})

-- How often a fish is drawn again before the place stays empty for now
local TRIES = 12
local TOLD = 60 -- seconds from the catch to what it is, at most: the page before waits for the player

return {
    title = "Fishing",
    settings = {
        { "fish_limit", 5, name = "Fish of a kind in a year", info = "Then others bite, until the new year. 0: no limit",
            min = 0, max = 50 },
        { "fish_no_jokes", true, name = "No jokes on a catch", info = "Only says what it is" },
    },
    setup = function(ctx)
        local function caught()
            local data, year = ctx.data("fish"), gamedate.today() // 10000
            if data.year ~= year then
                data.year, data.caught = year, {}
            end
            return data.caught
        end

        local function isGone(id)
            local most = ctx.settings.fish_limit
            return most > 0 and (caught()[tostring(id)] or 0) >= most
        end

        types.FishComponentFieldCreate.choose:replace(function(original, self, item, kind)
            local isFound = original(self, item, kind)
            if not (isFound and ctx.active()) then
                return isFound
            end
            for _ = 1, TRIES do
                if not isGone(mem.read("u16", item)) then
                    return true
                end
                if not original(self, item, kind) then
                    return false
                end
            end
            return not isGone(mem.read("u16", item))
        end)

        local catchUntil = 0 -- on os.clock: a catch is told by then, on the first page with a second sentence
        types.FishActionFieldActor.enterCaptured:before(function(action)
            local fish = action.fish
            catchUntil = if ctx.settings.fish_no_jokes and ctx.active() then os.clock() + TOLD else 0
            if ctx.active() and fish then
                local all, key = caught(), tostring(fish.item)
                all[key] = (all[key] or 0) + 1
                print(`island_plus: fish {key}: {all[key]} this year`)
            end
        end)

        -- The words of a catch are one message: what it is, then the joke
        types.FishText.show:before(function(_, text)
            if os.clock() > catchUntil then
                return
            end
            local units = mem.read("u64", text._address + 8)
            local to = endOf(function(i)
                return mem.read("u16", units + i * 2)
            end, text.capacity)
            if to then
                mem.write("u16", units + to * 2, 0)
                catchUntil = 0
            end
        end)
    end,
}
