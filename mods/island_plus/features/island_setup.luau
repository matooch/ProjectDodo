-- The Island Setup screen: what the features have to be chosen once (ctx.islandSetup, see main.luau). It opens by itself
-- the first time Island Plus acts on an island, and again from the phone's "Island Plus" app.
local acnh = require("@acnh")
local screen = require("@acnh/screen")
local phone = require("@acnh/phone")

local INK, PAPER, WARN = { 90, 70, 50 }, { 255, 250, 230 }, { 200, 80, 40 }

local function setup(ctx)
    local chosen = {} -- by an entry's id: what is picked in the screen, not applied yet
    local function state()
        local data = ctx.data("setup")
        data.done = data.done or {} -- by id: true, or the choice that was applied
        return data
    end

    -- What an entry with options has now: what its current() says, else what was applied, else its first
    local function current(entry)
        local now = if entry.current then entry.current() else nil
        if now == nil then
            now = state().done[entry.id]
        end
        return if now == nil or now == true then entry.options[1] else now
    end

    local view
    local function confirm()
        local done = state().done
        for _, entry in ctx.setupEntries do
            if entry.options then
                local pick = chosen[entry.id]
                if pick ~= nil and pick ~= current(entry) then
                    local ok, why = pcall(entry.apply, pick)
                    if ok then
                        done[entry.id] = pick
                    else
                        print(`island_plus: setup {entry.id}: {why}`)
                    end
                end
            elseif not done[entry.id] then
                local ok, why = pcall(entry.apply)
                if ok then
                    done[entry.id] = why ~= false or nil
                else
                    print(`island_plus: setup {entry.id}: {why}`)
                end
            end
        end
        state().shown = true
        view:close()
    end

    local seen = false -- since it was asked to open: a screen also closes when the player was too busy for it to open
    local confirmButton
    view = screen.new({
        onOpen = function()
            table.clear(chosen)
            -- The cursor starts on Confirm: the screen opens by itself, maybe under a player who is still pressing A
            -- through the game's messages, and A on a choice would change the island
            if confirmButton and ctx.active() then
                view:focus(confirmButton)
            end
        end,
        -- closed with B: it does not come back by itself
        onClose = function()
            if seen and ctx.active() then
                state().shown = true
            end
            seen = false
        end,
        build = function(root)
            seen = true
            root:rect({ width = 1920, height = 1080, color = { 0, 0, 0 }, alpha = 0.5 })
            local panel = root:panel({ width = 1300, height = 940, radius = 48, color = PAPER })
            local column = panel:column({ width = 1200, gap = 18, align = "center" })
            column:text("Island Setup", { size = 58, color = INK })
            if not ctx.active() then
                column:text("Island Plus starts on your island's second day, and is off with visitors.",
                    { size = 34, color = INK, width = 1100, wrap = true })
                column:button({ text = "Close", width = 400, onPress = function() view:close() end })
                return
            end
            column:text("Island Plus changes your save. Back it up first.", { size = 34, color = WARN })
            local list = column:scroll({ width = 1200, height = 560 })
            for _, entry in ctx.setupEntries do
                if entry.options then
                    list:choice(entry.name, entry.options, function()
                        return if chosen[entry.id] ~= nil then chosen[entry.id] else current(entry)
                    end, function(value)
                        chosen[entry.id] = value
                    end, { name = entry.label })
                else
                    list:text(function()
                        return if state().done[entry.id] then `{entry.name}: done` else entry.name
                    end, { size = 36, color = INK })
                end
                if entry.info then
                    list:text(entry.info, { size = 28, color = INK, alpha = 0.7, width = 1100, wrap = true })
                end
            end
            confirmButton = column:button({ text = "Confirm", width = 400, onPress = confirm })
        end,
    })

    phone.app({
        name = "Island Plus",
        icon = "Layout_NpcIcon_rco",
        open = function(page)
            view:open(page)
        end,
    })

    -- Once per island, when the player is free. game.data says whether it was: not saved, it comes again.
    local players = acnh.watch("PlayerActor")
    local frame = 0
    game.onFrame(function()
        frame += 1
        if frame % 60 == 0 and not view.isOpen and next(players()) ~= nil and ctx.active() and not state().shown then
            view:open()
        end
    end)
end

return { title = "Island Setup", settings = {}, setup = setup }
