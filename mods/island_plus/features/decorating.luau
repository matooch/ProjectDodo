-- The overview editor of what lies and stands on the island (brief O6): select many things on a map from above, then move, turn,
-- copy or store them at once. Each batch is one step to undo. The game's own editor of rooms cannot do it here
-- (docs/island_plus/DECORATING.md).
--
-- The files: decorating_edit: the rules, pure, with tests in ../tests. decorating_game: the things in the running game.
-- Shared with the terrain editor: terrain_map (the screen), terrain_select, terrain_history, terrain_game (the field).
local acnh = require("@acnh")
local phone = require("@acnh/phone")
local screen = require("@acnh/screen")
local buy = require("./catalog_buy")
local edit = require("./decorating_edit")
local history = require("./terrain_history")
local tiles = require("./terrain_tiles")
local ground = require("./terrain_game")
local index = require("./catalog_index")
local mapView = require("./terrain_map")
local money = require("./money")
local things = require("./decorating_game")

local WIDTH = ground.WIDTH
local WALLET = 99999
local BUILD_SECONDS = 0.008 -- of each frame, while the catalog's list is made

-- Gives `total` bells back: as many as the wallet holds without money bags, the rest into the savings
local function give(me, total)
    local inWallet = me:addBells(math.clamp(WALLET - me:bells(), 0, total))
    me:addSavings(total - inWallet)
end
local AREA = { x = 2, z = 2, across = 108, down = 90 }
local COLORS = {
    land0 = { 104, 168, 92 }, land1 = { 138, 196, 104 }, land2 = { 176, 218, 126 }, land3 = { 212, 238, 160 },
    water0 = { 70, 150, 214 }, water1 = { 96, 176, 230 }, water2 = { 128, 200, 242 }, water3 = { 160, 220, 250 },
    path0 = { 176, 136, 92 }, path1 = { 196, 156, 110 }, path2 = { 212, 176, 130 }, path3 = { 228, 196, 152 },
    blocked = { 206, 196, 170 }, furniture = { 200, 80, 60 }, item = { 240, 190, 50 }, nature = { 50, 110, 70 }, fixed = { 120, 110, 100 }, top = { 250, 240, 230 },
}

return {
    title = "Island decorating",
    settings = {
        { "decorating_editor", true, name = "Island decorating", info = "An app in the phone: move many things at once" },
        { "decorating_nature", false, name = "Plants and stones too", info = "The editor also moves what grows there" },
        { "decorating_copy", true, name = "Copy furniture", info = "Copies cost nothing" },
        { "decorating_copy_price", false, name = "Copies cost their price", info = "Copying furniture is paid like in the Catalog app" },
        { "decorating_steps", 50, name = "Steps to undo", min = 20, max = 200, step = 10 },
    },
    setup = function(ctx)
        local open -- the map that is, nil when there is none

        local function start(over)
            if not ctx.settings.decorating_editor or not ctx.active() then
                return screen.toast("From your island's second day", 2)
            end
            if not ground.field() or not ground.catalog() then
                return screen.toast("Only outside, on your island", 2)
            end
            local steps = history.new(ctx.settings.decorating_steps)
            local me = acnh.player()
            local payer = acnh.me()
            local all, world, cells, on, clip
            local nature = ctx.settings.decorating_nature
            -- What each item costs, as the catalog's list has it: nothing while the list is still being made
            local prices
            local function priceOf(id)
                return prices and prices[id]
            end
            local function listed()
                if prices or not index.done then
                    return
                end
                prices = {}
                for _, entry in index.entries do
                    local each = index.price(entry)
                    for _, variant in entry.variants do
                        prices[variant.id] = each
                    end
                end
            end
            listed()
            local function wanted(thing)
                return thing.sort == "furniture" or thing.sort == "item" or nature and thing.sort == "nature"
            end
            local function read()
                cells = tiles.read(ground.catalog(), ground.read())
                all = things.read()
                world = things.world(all)
                on = {} -- by cell: what shows of it
                for _, thing in all do
                    edit.eachCell(thing, function(x, z)
                        local i = z * WIDTH + x + 1
                        on[i] = on[i] or {}
                        table.insert(on[i], thing)
                    end)
                end
            end
            read()

            -- Things of an older reading as this one has them, nil when one is gone
            local function again(list)
                local now = {}
                for n, thing in list do
                    for _, other in on[(thing.z // 2) * WIDTH + thing.x // 2 + 1] or {} do
                        if other.x == thing.x and other.z == thing.z and other.layer == thing.layer and other.id == thing.id then
                            now[n] = other
                        end
                    end
                    if not now[n] then
                        return nil, "Something is not there any more"
                    end
                end
                return now
            end

            -- Takes `away` and puts `add` when it fits: the things as they are now, or nil and why
            local function replace(away, add)
                read()
                local now, why = again(away)
                if not now then
                    return nil, why
                end
                local fits
                fits, why = edit.fits(world, now, add)
                if not fits then
                    return nil, why
                end
                return things.change(now, add)
            end

            local function shown(label, ok, why)
                read()
                if open then
                    open:redraw()
                end
                if open then
                    open:say(if ok then label else why)
                end
                return ok ~= nil
            end

            -- Has `away` be gone and `add` be there, as one step. When `costs`, what is put down is paid for, the
            -- bells come back on the undo, and the redo takes them again and is refused when there are not enough
            local function change(label, away, add, costs)
                local paid
                if costs then
                    if not index.done then
                        return shown(label, nil, "The catalog's list is still being made")
                    end
                    local total, missing = edit.cost(add, priceOf, buy.money(payer))
                    if not total then
                        return shown(label, nil, `The catalog does not know what {missing} costs`)
                    elseif missing > 0 then
                        return shown(label, nil, `{money.commas(missing)} more Bells are needed`)
                    end
                    paid = total
                end
                local after, why = replace(away, add)
                if not after then
                    return shown(label, nil, why)
                end
                if paid then
                    buy.pay(payer, paid) -- asked above: there are enough bells
                end
                local before = away
                steps:push({
                    label = label,
                    undo = function()
                        local made, reason = replace(after, before)
                        if made and paid then
                            give(payer, paid)
                        end
                        before = made or before
                        return made ~= nil, reason
                    end,
                    redo = function()
                        if paid then
                            local have = buy.money(payer)
                            if have < paid then
                                return false, `{money.commas(paid - have)} more Bells are needed`
                            end
                        end
                        local made, reason = replace(before, after)
                        if made and paid then
                            buy.pay(payer, paid)
                        end
                        after = made or after
                        return made ~= nil, reason
                    end,
                })
                return shown(label, true)
            end

            local function store(label, list)
                read()
                local take, left = {}, 0
                for _, thing in list do
                    if things.canStore(thing) then
                        table.insert(take, thing)
                    else
                        left += 1
                    end
                end
                if #take == 0 then
                    return shown(label, nil, "Nothing here goes into the storage")
                end
                local stored, why, done = things.store(take)
                if not stored then
                    return shown(label, nil, why)
                end
                steps:push({
                    label = label,
                    undo = function()
                        read()
                        local fits, reason = edit.fits(world, {}, done)
                        if not fits then
                            return false, reason
                        end
                        local back
                        back, reason = things.unstore(stored, done)
                        if not back then
                            return false, reason
                        end
                        done = back
                        return true
                    end,
                    redo = function()
                        local again, reason, list = things.store(done)
                        if not again then
                            return false, reason
                        end
                        stored, done = again, list
                        return true
                    end,
                })
                return shown(why or (if left > 0 then `{label}. {left} stay` else label), true)
            end

            -- What is selected, as it is now
            local function group()
                read()
                return edit.find(all, open.selection, wanted)
            end

            -- group: around the cursor's cell. away: what goes when it is put down
            local function put(label, group, away, costs)
                local cellsOf, checked = {}, nil
                for _, thing in group do
                    if thing.layer == 0 then
                        edit.eachCell(thing, function(x, z)
                            table.insert(cellsOf, { x, z, thing })
                        end)
                    end
                end
                open:place({
                    cells = cellsOf,
                    fits = function(cell, x, z)
                        if not checked or checked.x ~= x or checked.z ~= z then
                            local add = edit.moved(group, x * 2, z * 2)
                            local _, _, bad = edit.fits(world, away, add)
                            checked = { x = x, z = z, bad = {} }
                            for n, thing in add do
                                checked.bad[group[n]] = bad[thing]
                            end
                        end
                        return not checked.bad[cell[3]]
                    end,
                    put = function(x, z)
                        local done = change(label, away, edit.moved(group, x * 2, z * 2), costs)
                        checked = nil
                        if done then
                            open.selection:clear()
                        end
                        return done
                    end,
                    turn = function(by)
                        put(label, edit.turned(group, by > 0), away, costs)
                        return open.placing
                    end,
                })
            end

            local function furniture(list)
                local some = {}
                for _, thing in list do
                    if thing.sort == "furniture" then
                        table.insert(some, thing)
                    end
                end
                return some
            end

            local function actions()
                local list = group()
                local function one(text, enabled, f)
                    return { text = text, enabled = enabled, f = f }
                end
                local some, pieces = #list > 0, furniture(list)
                local around = edit.moved(list, -open.x * 2, -open.z * 2)
                local here = on[open.selection:index(open.x, open.z)]
                return {
                    one(if #list == 1 then "Move 1 thing" else `Move {#list} things`, some, function() put("Move", around, list) end),
                    one("Turn each", some, function() change("Turn each", list, edit.turnedEach(list, true)) end),
                    one(if #pieces == 1 then "Copy 1 piece of furniture" else `Copy {#pieces} pieces of furniture`, #pieces > 0 and ctx.settings.decorating_copy, function()
                        clip = furniture(around)
                        put("Copy", clip, {}, ctx.settings.decorating_copy_price)
                    end),
                    one("Put the copy again", clip ~= nil and ctx.settings.decorating_copy, function()
                        put("Copy", clip, {}, ctx.settings.decorating_copy_price)
                    end),
                    one("Store them", some, function() store("Stored", list) end),
                    one("Select all like this one", here ~= nil, function()
                        for _, thing in all do
                            if thing.id == here[#here].id then
                                edit.eachCell(thing, function(x, z)
                                    open.selection:put(open.selection:index(x, z), true)
                                end)
                            end
                        end
                        open:redraw()
                    end),
                    one(`Plants and stones: {if nature then "yes" else "no"}`, true, function()
                        nature = not nature
                    end),
                }
            end

            local at = me and me.body.position
            open = mapView.open({
                title = "Decorating", over = over, width = WIDTH, height = ground.HEIGHT,
                area = AREA, zooms = { 10, 28 }, colors = COLORS, history = steps,
                live = { first = ground.FIRST, cell = ground.CELL, level = function(i) return world.level[i] end },
                x = at and math.clamp(at.x // 10 - ground.FIRST, AREA.x, AREA.x + AREA.across - 1),
                z = at and math.clamp(at.z // 10 - ground.FIRST, AREA.z, AREA.z + AREA.down - 1),
                colorOf = function(i)
                    local cell, has = cells[i], on[i]
                    if has and (has[1].sort == "furniture" or has[1].sort == "item") and open and open.zoom == 1 then
                        return has[1].sort
                    end
                    local kind = if tiles.isWater(cell) then "water" elseif world.blocked[i] then "blocked"
                        elseif tiles.road(cell) > 0 then "path" else "land"
                    return if kind == "blocked" then kind else kind .. math.min(tiles.level(cell), 3)
                end,
                shapes = function(x, z, across, down)
                    local shapes = {}
                    for layer = 0, 1 do
                        for _, thing in all do
                            local x1, z1, x2, z2 = edit.rect(thing)
                            if thing.layer == layer and x1 // 2 >= x and z1 // 2 >= z and x2 // 2 < x + across and z2 // 2 < z + down then
                                table.insert(shapes, { x1 / 2, z1 / 2, (x2 - x1 + 1) / 2, (z2 - z1 + 1) / 2,
                                    if layer == 1 then "top" else thing.sort })
                            end
                        end
                    end
                    return shapes
                end,
                alike = function(i, j)
                    return (on[i] and on[i][1].id) == (on[j] and on[j][1].id)
                end,
                about = function(i)
                    local lines = { world.blocked[i] or `Level {world.level[i]}` }
                    for n, thing in on[i] or {} do
                        if n < 4 then
                            table.insert(lines, thing.name)
                        end
                    end
                    if not on[i] then
                        table.insert(lines, "Nothing lies here")
                    end
                    return lines
                end,
                actions = actions,
                onMove = read,
                onUpdate = function()
                    if ctx.settings.decorating_copy_price then
                        index.step(BUILD_SECONDS)
                        listed()
                    end
                end,
                canClose = function() return not ground.isBusy() end,
                onClose = function()
                    steps:clear()
                    open = nil
                end,
            })
        end

        ctx.onNewDay(function()
            if open then
                open.options.history:clear()
                open.screen:close()
            end
        end)

        phone.app({ name = "Decorating", icon = "Layout_MenuIcon_DIYRecipeFtr", open = start })
    end,
}
