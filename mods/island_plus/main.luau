-- Island Plus: more freedom on your island from its second day. Day 1 is the game's own.
--
-- Each feature is a file in features/, which returns
--   { title = "Tools", settings = { ...entries of game.settings... }, setup = function(ctx) ... end }
-- setup runs while the mod loads (where hooks can be made). ctx has:
--   ctx.settings   what the player chose, by the entries' names (all features share it: prefix them, "tools_unbreakable")
--   ctx.active()   whether features may act now: day 2 or later, and not online. Ask it in every hook
--   ctx.data(name) the feature's own table, kept with the save
--   ctx.onNewDay(f), ctx.onFirstActive(f)   f() after a new day began; once, when the mod starts to act on an island
--   ctx.islandSetup(entry)   something to choose once in the Island Setup screen (features/island_setup.luau). entry is
--       { id = "bank_starter", name = "Starter money", info = "One line under it" (or nil), apply = function() end }
--     apply() is called once per island, when the player confirms; again when it returned false. For a choice add
--       options = { "Red", "Blue" }, label = function(value) return value end (or nil), current = function() end (or nil)
--     then apply(value) is called when the player confirms another value than current() (without current: than the one
--     applied last, at first options[1]). The screen opens by itself once, and again from the phone's Island Plus app.
--     Keep what apply does in the save or in ctx.data: it must survive a reload.
local gate = require("./gate")

local FEATURES = {
    "island_setup", "unlocks", "tools", "catalog", "orders", "turnips", "bank", "tickets",
    "crafting", "island_look", "camper", "moveout", "tailor", "wardrobe", "storage", "redd", "construction", "structures",
    "residents", "decorating", "terrain", "homes", "special_homes",
    "twins_home", "isabelle_home", "fish", "room_cursor", "bed",
}

local loaded, entries = {}, { "Island Plus", { "force_start", false, name = "Start now", info = "Does not wait for the island's second day" } }
for _, name in FEATURES do
    local ok, feature = pcall(require, "./features/" .. name)
    if not ok then
        print(`island_plus: {name} is off: {feature}`)
    elseif type(feature) == "table" and feature.setup then
        table.insert(loaded, { name = name, feature = feature })
        if feature.settings and #feature.settings > 0 then
            table.insert(entries, feature.title or name)
            for _, entry in feature.settings do
                table.insert(entries, entry)
            end
        end
    end
end

local settings = game.settings(entries)
gate.start(settings)

-- Until 26 December 2026 the island's time was kept here
if game.data.clock then
    require("./features/clock").with(function(days)
        local old = game.data.clock
        if old then
            days.adopt({ moment = old.moment, day = game.data.calendar and game.data.calendar.day })
            game.data.clock, game.data.calendar = nil, nil
        end
    end)
end

local setupEntries = {}
local ctx = {
    settings = settings,
    active = gate.active,
    onNewDay = gate.onNewDay,
    onFirstActive = gate.onFirstActive,
    setupEntries = setupEntries,
    islandSetup = function(entry)
        table.insert(setupEntries, entry)
    end,
    data = function(name)
        local all = game.data
        all[name] = all[name] or {}
        return all[name]
    end,
}

for _, one in loaded do
    local ok, why = pcall(one.feature.setup, ctx)
    if not ok then
        print(`island_plus: {one.name} is off: {why}`)
    end
end
