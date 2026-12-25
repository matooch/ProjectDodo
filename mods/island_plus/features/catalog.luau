-- A phone app that sells every item in every colour: categories, search, variants and a quantity.
-- catalog_index has the list, catalog_buy the handing over.
local acnh = require("@acnh")
local screen = require("@acnh/screen")
local phone = require("@acnh/phone")
local index = require("./catalog_index")
local buy = require("./catalog_buy")

local COLOR = { 70, 150, 110 }
local PAPER, INK, PANEL, PICKED = { 250, 245, 228 }, { 90, 70, 50 }, { 238, 230, 205 }, { 255, 205, 80 }
local COLUMNS, ROWS, CELL = 6, 5, 140
local BUILD_SECONDS = 0.008 -- of each frame, while the list is made
local MOST = 99

local settings
local closed = nil -- why the app does not sell now, or nil

local category, search = 1, nil
local shown = {} -- the entries of the category and search
local picked = nil -- an entry
local variant, body, fabric, count = 1, 0, 0, 1
local note = "" -- what the last purchase did: a toast does not show over the screen
local pictures, texts = {}, {}

local function filter()
    shown = {}
    for _, entry in index.entries do
        if (category == 1 or entry.category == category) and (not search or string.find(entry.lower, search, 1, true)) then
            table.insert(shown, entry)
        end
    end
end

local function pick(entry)
    if entry ~= picked then
        picked, variant, body, fabric, count, note = entry, 1, 0, 0, 1, ""
    end
end

-- The texture of an item's own picture, else of its icon
local function pictureOf(id, ofBody, ofFabric)
    local key = id * 64 + (ofBody or 0) + (ofFabric or 0) * 8
    local name = pictures[key]
    if not name then
        local item = index.item(id, ofBody, ofFabric)
        name = item:picture()
        if name == "" then
            name = item:icon() or ""
        end
        pictures[key] = name
    end
    return if name ~= "" then name else nil
end

-- A text of the game's for a colour, or nil
local function message(file, label)
    local key = `{file} {label}`
    local text = texts[key]
    if text == nil then
        text = acnh.message(file, label) or false
        texts[key] = text
    end
    return text or nil
end

local function colorName()
    local entry = picked
    if not entry then
        return ""
    end
    local one = entry.variants[variant]
    if #entry.variants > 1 then
        local label = string.format("%03d_%s_%05d", one.group, entry.kind, one.id)
        return message(`STR_OutfitGroupColor_{entry.kind}`, label) or `Colour {variant}`
    end
    local names = {}
    if entry.bodies > 1 then
        local label = string.format("%s_%05d_%d", entry.kind, entry.named, body)
        table.insert(names, message("STR_Remake_BodyColor", label) or `Colour {body + 1}`)
    end
    if entry.fabrics > 1 then
        local label = string.format("%s_%05d_%d", entry.kind, entry.named, fabric)
        table.insert(names, message("STR_Remake_FabricColor", label) or `Pattern {fabric + 1}`)
    end
    return table.concat(names, ", ")
end

local function colorCount()
    local entry = picked
    if not entry then
        return ""
    end
    local parts = {}
    if #entry.variants > 1 then
        table.insert(parts, `colour {variant} of {#entry.variants}`)
    end
    if entry.bodies > 1 and #entry.variants <= 1 then
        table.insert(parts, `colour {body + 1} of {entry.bodies}`)
    end
    if entry.fabrics > 1 then
        table.insert(parts, `pattern {fabric + 1} of {entry.fabrics}`)
    end
    return table.concat(parts, ", ")
end

local function turnColor(by)
    local entry = picked
    if not entry then
        return
    end
    if #entry.variants > 1 then
        variant = (variant - 1 + by) % #entry.variants + 1
    else
        body = (body + by) % entry.bodies
    end
end

local function turnPattern(by)
    if picked then
        fabric = (fabric + by) % picked.fabrics
    end
end

local function priceOf()
    return if picked and not settings.catalog_free then index.price(picked) else 0
end

local function order()
    local me, entry = acnh.me(), picked
    if not me or not entry then
        return
    end
    local one = entry.variants[variant]
    local item = index.item(one.id, body, fabric)
    local each, wanted = priceOf(), count
    local pockets, stored, paid = buy.purchase(me, item, wanted, each, one.listed)
    local got = pockets + stored
    if got == 0 then
        note = if each > buy.money(me) then "Not enough Bells" else "No room in your pockets or storage"
        return
    end
    print(`island_plus: catalog: item {one.id} ({body},{fabric}) x{got}, {pockets} to pockets, {stored} to storage, {paid} Bells`)
    note = `{pockets} to your pockets`
    if stored > 0 then
        note ..= `, {stored} to storage`
    end
    if got < wanted then
        note ..= `, {wanted - got} not bought`
    end
end

-- The list as it is now, with the cursor on its first item
local function show(of, grid)
    filter()
    if #shown > 0 then
        pick(shown[1])
        of:focus(grid, 1)
    else
        picked = nil
    end
end

local grid, buyButton
local app
app = screen.new({
    color = COLOR,
    build = function(root)
        root:rect({ width = 1920, height = 1080, color = PAPER })
        if closed then -- always a screen: the phone waits for one
            root:text(closed, { size = 44, color = INK, width = 1600 })
            return
        end
        root:text(function()
            if not index.done then
                return `Opening the catalog... {math.floor(index.progress * 100)}%`
            end
            local title = if search then `"{search}" in {index.categories[category]}` else index.categories[category]
            return `{title}: {#shown}`
        end, { x = -90, y = 470, size = 44, color = INK, room = 64, width = 900 })

        local tabs = root:column({ x = -780, y = -10, width = 300, gap = 6 })
        for i, name in index.categories do
            tabs:button({
                text = name, height = 52, size = 27,
                onPress = function()
                    category = i
                    if index.done then
                        show(app, grid)
                    end
                end,
            })
        end

        grid = root:list({
            x = -130, y = -20, width = COLUMNS * (CELL + 10), height = ROWS * (CELL + 10), columns = COLUMNS,
            rowHeight = CELL, gap = 10, around = 1,
            count = function()
                return #shown
            end,
            onFocus = function(i)
                if shown[i] then
                    pick(shown[i])
                end
            end,
            onPress = function(i)
                if shown[i] then
                    pick(shown[i])
                    app:focus(buyButton)
                end
            end,
            cell = function(cell, i)
                cell:panel({
                    width = CELL, height = CELL, radius = 24,
                    color = function()
                        return if shown[i()] == picked then PICKED else PANEL
                    end,
                })
                cell:image({
                    width = CELL - 20, height = CELL - 20,
                    texture = function()
                        local entry = shown[i()]
                        return entry and pictureOf(entry.variants[1].id)
                    end,
                })
            end,
        })

        local side = root:column({ x = 660, y = -20, width = 520, gap = 14 })
        side:image({
            width = 260, height = 260,
            texture = function()
                return picked and pictureOf(picked.variants[variant].id, body, fabric) or nil
            end,
        })
        side:text(function()
            return picked and picked.name or ""
        end, { size = 40, color = INK, room = 64, width = 520 })
        side:text(colorName, { size = 30, color = INK, room = 64, width = 520 })
        side:text(colorCount, { size = 24, color = INK, room = 48, width = 520 })
        side:text(function()
            if not picked then
                return ""
            end
            return if settings.catalog_free then "Free" else `{priceOf() * count} Bells`
        end, { size = 36, color = INK, room = 32, width = 520 })
        side:text(function()
            local me = acnh.me()
            return me and `You have {buy.money(me)} Bells` or ""
        end, { size = 24, color = INK, room = 48, width = 520 })
        side:text(function()
            return note
        end, { size = 26, color = INK, room = 64, width = 520 })
        side:number("Quantity", function()
            return count
        end, function(value)
            count = value
        end, { min = 1, max = MOST, size = 32, width = 90 })
        local turns = side:row({ gap = 12, visible = function()
            return picked ~= nil and (#picked.variants > 1 or picked.bodies > 1) -- variants first: see turnColor
        end })
        turns:button({ text = "Colour -", width = 250, height = 60, size = 28, onPress = function() turnColor(-1) end })
        turns:button({ text = "Colour +", width = 250, height = 60, size = 28, onPress = function() turnColor(1) end })
        local patterns = side:row({ gap = 12, visible = function()
            return picked ~= nil and picked.fabrics > 1
        end })
        patterns:button({ text = "Pattern -", width = 250, height = 60, size = 28, onPress = function() turnPattern(-1) end })
        patterns:button({ text = "Pattern +", width = 250, height = 60, size = 28, onPress = function() turnPattern(1) end })
        buyButton = side:button({ text = "Buy", width = 512, height = 76, onPress = order })

        app:key("x", "Search", function()
            screen.prompt({ text = search or "" }, function(typed)
                if typed == nil then
                    return
                end
                search = if typed == "" then nil else string.lower(typed)
                show(app, grid)
            end)
            if app.root then
                app.root:tween({ alpha = 1 }, 0.01) -- not faded under the keyboard: the phone would show through
            end
        end)
        app:key("zr", "Colour", function() turnColor(1) end, { repeats = true })
        app:key("zl", "Colour back", function() turnColor(-1) end, { repeats = true })
        app:key("y", "More", function() count = count % MOST + 1 end, { repeats = true })
        app:key("plus", "Buy", order)
    end,
    onUpdate = function()
        if not closed and not index.done and index.step(BUILD_SECONDS) then
            print(`island_plus: catalog: {#index.entries} entries`)
            show(app, grid)
        end
    end,
    onOpen = function()
        search, note = nil, ""
        if index.done then
            show(app, grid) -- not what was found and picked last time
        end
    end,
})

local function setup(ctx)
    settings = ctx.settings
    phone.app({
        name = "Catalog",
        icon = "Layout_MenuIcon_Bag",
        open = function(page)
            closed = if not settings.catalog_app
                then "The catalog is off in the settings"
                elseif not ctx.active() then "The catalog opens on your island's second day"
                else nil
            app:open(page)
        end,
    })
end

return {
    title = "Catalog",
    settings = {
        { "catalog_app", true, name = "Catalog app", info = "A phone app that sells every item in every colour" },
        { "catalog_free", false, name = "Everything is free" },
    },
    setup = setup,
}
