-- Homes for Isabelle and for Timmy and Tommy (brief O8): an app in the NookPhone. The player chooses a plot on the map, walks
-- in and decorates as at home, and chooses the outside. No villager and no resident gives up a place for them: they are
-- player houses that nobody owns (special_homes_game.luau).
local acnh = require("@acnh")
local screen = require("@acnh/screen")
local phone = require("@acnh/phone")
local tables = require("@acnh/tables")
local mapView = require("./terrain_map")
local ground = require("./terrain_game")
local tiles = require("./terrain_tiles")
local things = require("./decorating_game")
local history = require("./terrain_history")
local construction = require("./construction")
local homes = require("./homes_game")
local special = require("./special_homes_game")

local OWNERS = {
    -- outside: how it looks at first, as the villagers' houses do
    { slot = 7, name = "Isabelle", whose = "Isabelle's home", outside = { wall = 16, roof = 21, door = 0 } }, -- stucco, tiles
    { slot = 6, name = "Timmy and Tommy", whose = "The twins' home", outside = { wall = 25, roof = 27, door = 0 } }, -- log, shingles
}
local CALM = 30 -- frames the player has been free, so that the phone is put away and no scene is about to go on
local AREA = { x = 10, z = 10, across = 92, down = 74 } -- of the map: the rest is the sea
local COLORS = {
    land0 = { 104, 168, 92 }, land1 = { 138, 196, 104 }, land2 = { 176, 218, 126 }, land3 = { 212, 238, 160 },
    water = { 96, 176, 230 }, fixed = { 206, 196, 170 }, thing = { 120, 100, 80 }, plant = { 60, 128, 76 },
}
-- The cells of a house from its middle, and the row before its door
local WEST, EAST, NORTH, SOUTH, DOORSTEP = -2, 2, -2, 1, 2
-- Where one stands to read the sign, from the middle of a house, and how often that is looked at, in frames
local SIGN = { west = -32, east = -8, north = 16, south = 38 }
local SIGN_EVERY = 10
-- Where the player stands while the outside is chosen, beside what is seen of the house
local BEFORE = { x = -28, z = 8 }
-- The walls and roofs of the villagers' houses, and the doors, by the names of their models
local PARTS = {
    { key = "wall", title = "Walls", param = "StructureHouseWallParam", style = "^HouseWallN%u(%u%l%a-)%u?$" },
    { key = "roof", title = "Roof", param = "StructureHouseRoofParam", style = "^HouseRoofN%u(%u%l%a-)%u?$" },
    { key = "door", title = "Door", param = "StructureHouseDoorParam", style = "^HouseDoor(%a-)%u%u$" },
}
local NAMES = { Woodsidng = "Woodsiding", Westerntile = "Western tile", CercleWindow = "Round window" }

local function nameOf(style)
    local words = string.lower((string.gsub(style, "(%l)(%u)", "%1 %2")))
    return NAMES[style] or string.upper(string.sub(words, 1, 1)) .. string.sub(words, 2)
end

-- A part's styles: { { name, ids = { one of each color } } }
local function stylesOf(part)
    local styles, byName = {}, {}
    local rows = tables[part.param]
    for i = 0, #rows - 1 do
        local row = rows[i]
        local style = string.match(row.ModelName, part.style)
        if style and style ~= "" then
            local name = nameOf(style)
            if part.key == "door" then
                name ..= if string.sub(row.ModelName, -1) == "R" then ", round" else ", square"
            end
            if not byName[name] then
                byName[name] = { name = name, ids = {} }
                table.insert(styles, byName[name])
            end
            table.insert(byName[name].ids, row.UniqueID)
        end
    end
    table.sort(styles, function(a, b)
        return a.name < b.name
    end)
    return styles
end

-- Whose home's sign is right before somebody who stands at a position
local function signBefore(at)
    for _, one in special.list() do
        local x, z = at.x - one.x * 5, at.z - one.z * 5
        if x > SIGN.west and x < SIGN.east and z > SIGN.north and z < SIGN.south then
            for _, owner in OWNERS do
                if owner.slot == one.slot then
                    return owner
                end
            end
        end
    end
    return nil
end

-- A column of buttons, over the phone's page
local function choose(title, entries, over)
    local mine, chosen
    mine = screen.new({
        build = function(root)
            root:rect({ width = 1920, height = 1080, color = { 0, 0, 0 }, alpha = 0.4 })
            root:panel({ width = 1040, height = 820, radius = 56, color = { 255, 250, 230 } })
            local column = root:column({ width = 900, gap = 18 })
            column:text(title, { size = 44 })
            for _, entry in entries do
                column:button({ text = entry.text, width = 860, height = 78, size = 34, enabled = entry.enabled ~= false,
                    color = entry.color, onPress = function()
                        local function take(yes)
                            if yes then
                                chosen = entry
                                mine:close()
                            end
                        end
                        if entry.ask then -- while this is open: a question alone does not show over the phone
                            screen.confirm({ text = entry.ask }, take)
                        else
                            take(true)
                        end
                    end })
            end
        end,
        onClose = function()
            if chosen then
                chosen.f()
            end
        end,
    })
    mine:open(over)
end

local function clear(gone)
    return #gone == 0 or things.change(gone, {}) ~= nil
end

return {
    title = "Homes for Isabelle and the twins",
    settings = {
        { "special_homes", true, name = "Homes for Isabelle and the twins",
            info = "A phone app. The homes use player houses nobody has; they stay when this is off" },
    },
    setup = function(ctx)
        local wanted, told, calm = nil, nil, 0
        local looksAt -- the owner of the home whose outside is chosen next
        local away = false

        local function on()
            return ctx.settings.special_homes and ctx.active()
        end

        -- Once the phone is away: act() does it and says what to tell the player; then the island is loaded again
        local function later(act)
            phone.close()
            wanted = act
        end

        -- A new home: how it looks is chosen next
        local function built(owner)
            looksAt = owner
            return true
        end

        -- put(x, z) with the structure's place, when the player has chosen one. Trees and plants there are taken away
        local function choosePlot(owner, over, put)
            local catalog = ground.catalog()
            if not ground.field() or not catalog then
                return screen.toast("Only outside, on your island", 2)
            end
            local cells, fixed, busy
            local plants -- by cell, those in it
            local function read()
                cells = tiles.read(catalog, ground.read())
                fixed, busy = ground.limits()
                plants = {}
                for _, thing in things.read() do
                    local i = thing.z // 2 * ground.WIDTH + thing.x // 2 + 1
                    if thing.sort == "nature" and thing.layer == 0 then
                        plants[i] = plants[i] or {}
                        table.insert(plants[i], thing)
                    else
                        busy[i] = true
                    end
                end
            end
            read()
            local open
            local at = acnh.player().body.position
            open = mapView.open({
                title = owner.whose, over = over, width = ground.WIDTH, height = ground.HEIGHT, area = AREA, zooms = { 12, 28 },
                colors = COLORS, history = history.new(1), plain = true,
                x = math.clamp(at.x // ground.CELL - ground.FIRST, AREA.x, AREA.x + AREA.across - 1),
                z = math.clamp(at.z // ground.CELL - ground.FIRST, AREA.z, AREA.z + AREA.down - 1),
                colorOf = function(i)
                    return if fixed[i] then "fixed" elseif tiles.isWater(cells[i]) then "water"
                        else "land" .. math.min(tiles.level(cells[i]), 3)
                end,
                dotOf = function(i)
                    return if fixed[i] then nil elseif busy[i] then "thing" elseif plants[i] then "plant" else nil
                end,
                alike = function(i, j)
                    return cells[i] == cells[j]
                end,
                about = function(i)
                    return {
                        "Move the house and press A",
                        if fixed[i] then "Coast, building or person" elseif busy[i] then "Something is here"
                            elseif tiles.isWater(cells[i]) then "Water"
                            elseif plants[i] then "A plant or a stone: it would go" else "Free",
                    }
                end,
                actions = function()
                    return {}
                end,
                onMove = read,
            })
            local shape = {}
            for z = NORTH, DOORSTEP do
                for x = WEST, EAST do
                    if z <= SOUTH or x == 0 then
                        table.insert(shape, { x, z })
                    end
                end
            end
            local function fits(cell, x, z)
                local i = open.selection:index(x + cell[1], z + cell[2])
                return i ~= nil and not fixed[i] and not busy[i] and not tiles.isWater(cells[i])
                    and tiles.level(cells[i]) == tiles.level(cells[open.selection:index(x, z)])
            end
            open:place({
                cells = shape,
                fits = fits,
                cancel = function()
                    open.screen:close()
                end,
                put = function(x, z)
                    read() -- somebody may have walked
                    for _, cell in shape do
                        if not fits(cell, x, z) then
                            screen.toast("The house needs level ground without furniture, and a free cell before the door", 3)
                            return false
                        end
                    end
                    local gone = {}
                    for _, cell in shape do
                        for _, thing in plants[open.selection:index(x + cell[1], z + cell[2])] or {} do
                            table.insert(gone, thing)
                        end
                    end
                    screen.confirm({ text = `{owner.whose} here?` .. if #gone == 0 then ""
                        else ` {#gone} plants or stones on the plot are taken away.` }, function(yes)
                        if yes then
                            open.placing = nil
                            open.screen:close()
                            -- its cells are 5 across, with a middle one, and 4 down
                            put((x + ground.FIRST) * 2 + 1, (z + ground.FIRST) * 2, gone)
                        end
                    end)
                    return false
                end,
            })
        end

        -- The outside is chosen in front of the home itself, which shows each choice at once
        local function chooseOutside(owner)
            local one = special.find(owner.slot)
            if not one then
                return
            end
            local now, look = special.outside(owner.slot), nil
            local rows = {}
            for _, part in PARTS do
                local row = { part = part, styles = stylesOf(part), names = {}, style = 1, color = 1 }
                for i, style in row.styles do
                    table.insert(row.names, style.name)
                    local color = table.find(style.ids, now[part.key])
                    if color then
                        row.style, row.color = i, color
                    end
                end
                table.insert(rows, row)
            end
            local function show()
                look = {}
                for _, row in rows do
                    look[row.part.key] = row.styles[row.style].ids[row.color]
                end
                special.show(owner.slot, look)
            end
            local body = acnh.player().body
            local from, isDone = body.position, false
            body.position = vector.create(one.x * 5 + BEFORE.x, from.y, one.z * 5 + BEFORE.z)
            local mine
            mine = screen.new({
                build = function(root)
                    local panel = { x = -560, width = 720, height = 860 }
                    root:panel({ x = panel.x, width = panel.width, height = panel.height, radius = 56, color = { 255, 250, 230 } })
                    local column = root:column({ x = panel.x, width = panel.width - 60, gap = 12 })
                    column:text(owner.whose, { size = 44 })
                    for _, row in rows do
                        column:choice(row.part.title, row.names, function()
                            return row.names[row.style]
                        end, function(value)
                            row.style, row.color = table.find(row.names, value), 1
                            show()
                        end, { valueWidth = 440, left = false, right = false })
                        local numbers = {}
                        for i = 1, 8 do
                            numbers[i] = `Look {i}`
                        end
                        column:choice("", numbers, function()
                            return numbers[row.color]
                        end, function(value)
                            local count = #row.styles[row.style].ids
                            local wished = table.find(numbers, value)
                            -- round at both ends of those there are
                            row.color = if wished <= count then wished elseif row.color == 1 then count else 1
                            show()
                        end, { valueWidth = 440, left = false, right = false })
                    end
                    column:button({ text = "Keep it so", onPress = function()
                        isDone = true
                        if look and special.change(owner.slot, look) then
                            told = `{owner.whose} looks new.`
                        end
                        mine:close()
                    end })
                end,
                onClose = function()
                    if look and not isDone then
                        special.show(owner.slot, now)
                    end
                    body.position = from
                end,
            })
            mine:open()
        end

        local function entriesOf(owner, over)
            if special.find(owner.slot) then
                return {
                    { text = `{owner.name}: another outside`, f = function()
                        phone.close()
                        looksAt = owner
                    end },
                    { text = `{owner.name}: move the home`, f = function()
                        choosePlot(owner, over, function(x, z, gone)
                            later(function()
                                return if clear(gone) and special.move(owner.slot, x, z) then `{owner.whose} has moved.` else "Something is in the way there."
                            end)
                        end)
                    end },
                    { text = `{owner.name}: take the home away`, color = { 225, 110, 90 },
                        ask = `Take {owner.whose} away? Everything in it is gone, too.`, f = function()
                            later(function()
                                return if special.remove(owner.slot) then `{owner.whose} is gone.` else nil
                            end)
                        end },
                }
            end
            return {
                { text = `{owner.name}: build a home`, enabled = special.isFree(owner.slot), f = function()
                    choosePlot(owner, over, function(x, z, gone)
                        later(function()
                            return if clear(gone) and special.build(owner.slot, x, z, owner.outside) and built(owner) then `{owner.whose} is ready. Walk in and decorate it.`
                                else "Something is in the way there."
                        end)
                    end)
                end },
            }
        end

        local function open(over)
            if not on() then
                phone.close()
                return screen.toast("Island Plus starts on your island's second day.")
            elseif not ground.field() then
                phone.close()
                return screen.toast("Only outside, on your island", 2)
            end
            local entries = {}
            for _, owner in OWNERS do
                for _, entry in entriesOf(owner, over) do
                    table.insert(entries, entry)
                end
            end
            choose("Homes for Isabelle and the twins", entries, over)
        end

        -- A new resident for whose tent no place is left: one of these homes can make room, but only when they say so. Also
        -- with the app switched off, as the game would take the tent and put it nowhere
        local asking = false -- or answered with no, until the game is started again
        local function askForRoom()
            for i = #OWNERS, 1, -1 do
                local owner = OWNERS[i]
                if special.find(owner.slot) then
                    asking = true
                    -- keeping it is the first answer: a press too many takes nothing away
                    screen.choose({
                        text = `No house is left for your tent. {owner.whose} could make room: it goes, with everything in it.`,
                        choices = { "Keep the home", "Take it away" },
                    }, function(answer)
                        if answer == 2 then
                            asking = false
                            wanted = function()
                                return if special.remove(owner.slot) then `{owner.whose} made room for your tent.` else nil
                            end
                        else
                            told = "Do not set up your tent yet: it would be lost. Take a home away first."
                        end
                    end)
                    return
                end
            end
        end

        -- Homes from before they looked like the villagers' have a resident's walls and roof: a villager's instead
        local villagers -- the ids of the villagers' walls
        local function renew()
            if not villagers then
                villagers = {}
                for _, style in stylesOf(PARTS[1]) do
                    for _, id in style.ids do
                        villagers[id] = true
                    end
                end
            end
            for _, owner in OWNERS do
                if special.find(owner.slot) and not villagers[special.outside(owner.slot).wall] then
                    return function()
                        return if special.change(owner.slot, owner.outside) then `{owner.whose} looks like a villager's now.` else nil
                    end
                end
            end
            return nil
        end

        local asked = 0
        game.onFrame(function()
            calm = if construction.wasFree() then calm + 1 else 0
            away = away and calm > 0 -- until the island is loaded again
            if calm < CALM then
                return
            end
            asked = (asked + 1) % CALM
            if asked == 0 and not wanted and not told and not asking and ctx.active() and special.needsRoom() then
                askForRoom()
            end
            if asked == 0 and not wanted and not told and on() and construction.isFree() then
                wanted = renew()
            end
            if wanted and ctx.active() then
                local act = wanted
                wanted, calm = nil, 0
                told = act()
                if told then
                    away = homes.leave(acnh.player().body.position) -- as if one came in, which shows the new building
                    construction.settle()
                end
            elseif looksAt and not told and not away and construction.isFree() then
                local owner = looksAt
                looksAt = nil
                chooseOutside(owner)
            elseif told and not away then
                screen.toast(told, 4)
                told = nil
            end
        end)

        -- The sign by the door. The game's own words for it need a villager who lives there: it says whose home it is as one
        -- stops before it, once each time
        local frame, stood, isRead = 0, 0, false
        game.onFrame(function()
            frame += 1
            if frame % SIGN_EVERY ~= 0 then
                return
            end
            local owner = if construction.wasFree() and on() then signBefore(acnh.player().body.position) else nil
            if not owner then
                stood, isRead = 0, false
            elseif not isRead then
                stood = if acnh.player():state() == "wait" then stood + 1 else 0
                if stood >= 3 then
                    isRead = true
                    screen.toast(owner.whose, 3)
                end
            end
        end)

        special.openUp(on)

        if ctx.settings.special_homes then
            phone.app({ name = "New homes", icon = "Layout_NpcIcon_sza", color = { 240, 190, 90 }, open = open })
        end
    end,
}
