-- The overview editor of the island's terrain (brief O5): a map from above to select cells on (box, brush, what is alike) and
-- raise, lower, water, pave, clear, copy or move them all at once. Each batch is one step to undo, on buttons and in a history
-- menu. The steps are gone on a new day and when the editor is left.
--
-- The files: terrain_shapes, terrain_tiles (which piece a cell needs), terrain_edit (the rules), terrain_select,
-- terrain_history, terrain_mesh: pure, with tests in ../tests. terrain_game: the save and the field. terrain_map: the screen.
local acnh = require("@acnh")
local phone = require("@acnh/phone")
local screen = require("@acnh/screen")
local edit = require("./terrain_edit")
local history = require("./terrain_history")
local tiles = require("./terrain_tiles")
local ground = require("./terrain_game")
local mapView = require("./terrain_map")

local WIDTH = ground.WIDTH
local AREA = { x = 10, z = 10, across = 92, down = 74 } -- of the map: the rest is the sea
local LEAVES = {
    fixed = "Coast, building or person", beside = "Too near to a building", busy = "Furniture or a design is here",
}
local COLORS = {
    land0 = { 104, 168, 92 }, land1 = { 138, 196, 104 }, land2 = { 176, 218, 126 }, land3 = { 212, 238, 160 },
    water0 = { 70, 150, 214 }, water1 = { 96, 176, 230 }, water2 = { 128, 200, 242 }, water3 = { 160, 220, 250 },
    path0 = { 176, 136, 92 }, path1 = { 196, 156, 110 }, path2 = { 212, 176, 130 }, path3 = { 228, 196, 152 },
    fixed = { 206, 196, 170 }, fixedWater = { 120, 160, 180 }, thing = { 70, 60, 50 }, plant = { 50, 110, 70 },
}
local ROADS = { Soil = "Dirt", Stone = "Stone", Brick = "Brick", DarkSoil = "Dark dirt", FanPattern = "Arched tile", Sand = "Sand",
    Tile = "Terra-cotta", Wood = "Wood" }

return {
    title = "Terrain editor",
    settings = {
        { "terrain_editor", true, name = "Terrain editor", info = "An app in the phone: change much of the island at once" },
        { "terrain_highest", 3, name = "Highest level", info = "Of cliffs made in the editor", min = 1, max = 3, step = 1 },
        { "terrain_steps", 50, name = "Steps to undo", min = 20, max = 200, step = 10 },
    },
    setup = function(ctx)
        local open -- the map that is, nil when there is none

        local function on()
            return ctx.settings.terrain_editor and ctx.active()
        end

        local function start(over)
            if not on() then
                return screen.toast("From your island's second day", 2)
            end
            local catalog = ground.catalog()
            if not ground.field() or not catalog then
                return screen.toast("Only outside, on your island", 2)
            end
            local steps = history.new(ctx.settings.terrain_steps)
            local pieces, cells, site, people, clip
            local function read()
                pieces = ground.read()
                cells = tiles.read(catalog, pieces)
                local fixed, busy, loose
                fixed, busy, loose, people = ground.limits()
                site = { width = WIDTH, height = ground.HEIGHT, highest = ctx.settings.terrain_highest, fixed = fixed, busy = busy,
                    loose = loose }
            end
            read()

            local function change(label, want)
                read() -- somebody may have walked
                local after, touched, left = edit.apply(site, cells, want)
                local changes, why
                if after then
                    changes, why = edit.diff(site, catalog, pieces, cells, after, touched)
                end
                if changes and edit.traps(site, cells, after, people) then
                    changes, why = nil, "Somebody or a door would be shut in"
                end
                if not changes or #changes == 0 then
                    open:say(why or "Nothing here can be changed so")
                    return false
                end
                local function put(which)
                    return function()
                        read()
                        local now = { unit = table.clone(pieces.unit), road = table.clone(pieces.road), level = table.clone(pieces.level) }
                        local changed = {}
                        for _, one in changes do
                            changed[one.i] = true
                            now.unit[one.i], now.road[one.i], now.level[one.i] = table.unpack(one[which])
                        end
                        for _, i in people do -- villagers walk on meanwhile
                            if changed[i] then
                                return false, "Somebody is in the way"
                            end
                        end
                        if edit.traps(site, cells, tiles.read(catalog, now), people) then
                            return false, "Somebody or a door would be shut in"
                        end
                        return ground.write(changes, which)
                    end
                end
                local ok, reason = put("after")()
                if not ok then
                    open:say(reason)
                    return false
                end
                steps:push({ label = label, redo = put("after"), undo = put("before") })
                read()
                open:redraw()
                local kept = 0
                for _ in left do
                    kept += 1
                end
                open:say(if kept > 0 then `{label}. {kept} cells stay as they were` else label)
                return true
            end

            local function paste(what, label, from)
                open:place({
                    cells = what.cells,
                    fits = function(cell, x, z)
                        local i = open.selection:index(x + cell[1], z + cell[2])
                        return i ~= nil and not site.fixed[i] and not site.busy[i] and not (site.loose[i] and tiles.isWater(cell[3]))
                    end,
                    put = function(x, z)
                        return change(label, edit.paste(what, site, cells, x, z, from and edit.clear(from, cells)))
                    end,
                    turn = function(by)
                        for _ = 1, if by > 0 then 1 else 3 do
                            what = edit.turnCopy(what)
                        end
                        paste(what, label, from)
                        return open.placing
                    end,
                })
            end

            local function paths()
                local entries = {}
                for n, road in catalog.roads do
                    table.insert(entries, { text = ROADS[road.name] or road.name, f = function()
                        change(`Path: {ROADS[road.name] or road.name}`, edit.path(open.selection, cells, n))
                    end })
                end
                mapView.menu("Which path?", entries)
            end

            local function actions()
                local selection = open.selection
                local some = selection.count > 0
                local function one(text, f)
                    return { text = text, enabled = some, f = f }
                end
                return {
                    one("Raise", function() change("Raise", edit.raise(selection, cells, 1)) end),
                    one("Lower", function() change("Lower", edit.raise(selection, cells, -1)) end),
                    one("As high as the cursor", function()
                        local level = tiles.level(cells[selection:index(open.x, open.z)])
                        change(`Level {level}`, edit.level(selection, cells, level))
                    end),
                    one("Water", function() change("Water", edit.water(selection, cells, true)) end),
                    one("Fill water in", function() change("Water filled in", edit.water(selection, cells, false)) end),
                    one("Path...", paths),
                    one("Take paths away", function() change("Paths away", edit.path(selection, cells, 0)) end),
                    one("Clear to flat land", function() change("Clear", edit.clear(selection, cells)) end),
                    one("Copy", function()
                        clip = edit.copy(selection, cells)
                        paste(clip, "Copy")
                    end),
                    one("Move", function()
                        clip = edit.copy(selection, cells)
                        paste(clip, "Move", selection:copy())
                    end),
                    { text = "Put the copy again", enabled = clip ~= nil, f = function() paste(clip, "Copy") end },
                }
            end

            local me = acnh.player()
            local at = me and me.body.position
            open = mapView.open({
                title = "Terrain", over = over, width = WIDTH, height = ground.HEIGHT,
                area = AREA, zooms = { 12, 28 }, colors = COLORS, history = steps,
                live = { first = ground.FIRST, cell = ground.CELL, level = function(i) return tiles.level(cells[i]) end },
                x = at and math.clamp(at.x // 10 - ground.FIRST, AREA.x, AREA.x + AREA.across - 1),
                z = at and math.clamp(at.z // 10 - ground.FIRST, AREA.z, AREA.z + AREA.down - 1),
                colorOf = function(i)
                    local cell = cells[i]
                    if site.fixed[i] then
                        return if tiles.isWater(cell) then "fixedWater" else "fixed"
                    end
                    local kind = if tiles.isWater(cell) then "water" elseif tiles.road(cell) > 0 then "path" else "land"
                    return kind .. math.min(tiles.level(cell), 3)
                end,
                dotOf = function(i)
                    return if site.fixed[i] then nil elseif site.busy[i] then "thing" elseif site.loose[i] then "plant" else nil
                end,
                alike = function(i, j)
                    return cells[i] == cells[j] and site.fixed[i] == site.fixed[j]
                end,
                about = function(i)
                    local cell = cells[i]
                    local road = catalog.roads[tiles.road(cell)]
                    return {
                        `Level {tiles.level(cell)}, ` .. (if tiles.isWater(cell) then "water" elseif road then string.lower(ROADS[road.name] or road.name) else "grass"),
                        if site.fixed[i] then LEAVES.fixed elseif site.busy[i] then LEAVES.busy elseif site.loose[i] then "Something grows or lies here" else "Free",
                    }
                end,
                actions = actions,
                onMove = read,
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

        phone.app({ name = "Terrain", icon = "Layout_MenuIcon_Scoop", open = start })
    end,
}
