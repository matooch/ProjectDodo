-- A phone app to dress a villager of the island: the catalog's list of what there is to wear, and what they wear of it.
-- wardrobe_game puts it on and keeps the choice; the picker chooses who it is for.
local acnh = require("@acnh")
local screen = require("@acnh/screen")
local phone = require("@acnh/phone")
local picker = require("./villager_picker")
local index = require("./catalog_index")
local wardrobe = require("./wardrobe_game")

local COLOR = { 70, 150, 110 }
local PAPER, INK, PANEL, PICKED = { 250, 245, 228 }, { 90, 70, 50 }, { 238, 230, 205 }, { 255, 205, 80 }
local COLUMNS, ROWS, CELL = 6, 5, 140
local BUILD_SECONDS = 0.008 -- of each frame, while the list is made

local categoryOf = {}
for i, name in index.categories do
    categoryOf[name] = i
end

-- Each part of what they wear, with the catalog's category that lists it
local TABS = {}
for i, one in { { "Tops", "tops" }, { "Headwear", "cap" }, { "Accessories", "accessory" } } do
    TABS[i] = { name = one[1], part = one[2], category = categoryOf[one[1]] }
end

local tab, search = 1, nil
local active -- ctx.active, from setup
local who -- the villager it is for
local shown = {} -- the entries of the tab and search
local picked = nil -- an entry
local variant = 1
local note = "" -- what was done last: a toast does not show over the screen
local pictures, texts = {}, {}

local function filter()
    shown = {}
    local category = TABS[tab].category
    for _, entry in index.entries do
        if entry.category == category and (not search or string.find(entry.lower, search, 1, true)) then
            table.insert(shown, entry)
        end
    end
end

local function pick(entry)
    if entry ~= picked then
        picked, variant, note = entry, 1, ""
    end
end

-- The texture of an item's own picture, else of its icon
local function pictureOf(id)
    local name = pictures[id]
    if not name then
        local item = index.item(id)
        name = item:picture()
        if name == "" then
            name = item:icon() or ""
        end
        pictures[id] = name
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
    if not entry or #entry.variants <= 1 then
        return ""
    end
    local one = entry.variants[variant]
    local label = string.format("%03d_%s_%05d", one.group, entry.kind, one.id)
    return message(`STR_OutfitGroupColor_{entry.kind}`, label) or `Colour {variant}`
end

local function colorCount()
    local entry = picked
    if not entry or #entry.variants <= 1 then
        return ""
    end
    return `colour {variant} of {#entry.variants}`
end

local function turnColor(by)
    local entry = picked
    if entry and #entry.variants > 1 then
        variant = (variant - 1 + by) % #entry.variants + 1
    end
end

-- They wear it from now on: item an id, wardrobe.NOTHING, or nil for their own choice
local function put(item, said)
    if not who then
        return
    end
    wardrobe.choose(who.id, TABS[tab].part, item)
    note = `{who.name} {said}`
end

local function wear()
    if picked then
        put(picked.variants[variant].id, "wears it")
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

local grid
local app
app = screen.new({
    color = COLOR,
    build = function(root)
        root:rect({ width = 1920, height = 1080, color = PAPER })
        root:text(function()
            if not index.done then
                return `Opening the catalog... {math.floor(index.progress * 100)}%`
            end
            return `{who and who.name or ""}: {TABS[tab].name}, {#shown}`
        end, { x = -90, y = 470, size = 44, color = INK, room = 64, width = 900 })

        local tabs = root:column({ x = -780, y = -10, width = 300, gap = 6 })
        for i, one in TABS do
            tabs:button({
                text = one.name, height = 52, size = 27,
                onPress = function()
                    tab = i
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
                    wear()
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
                return picked and pictureOf(picked.variants[variant].id) or nil
            end,
        })
        side:text(function()
            return picked and picked.name or ""
        end, { size = 40, color = INK, room = 64, width = 520 })
        side:text(colorName, { size = 30, color = INK, room = 64, width = 520 })
        side:text(colorCount, { size = 24, color = INK, room = 48, width = 520 })
        local turns = side:row({ gap = 12, visible = function()
            return picked ~= nil and #picked.variants > 1
        end })
        turns:button({ text = "Colour -", width = 250, height = 60, size = 28, onPress = function() turnColor(-1) end })
        turns:button({ text = "Colour +", width = 250, height = 60, size = 28, onPress = function() turnColor(1) end })
        side:button({ text = "Put it on", width = 512, height = 64, onPress = wear })
        side:button({
            text = "Take it off", width = 512, height = 64,
            onPress = function()
                put(wardrobe.NOTHING, "wears nothing")
            end,
        })
        side:button({
            text = "Their own choice", width = 512, height = 64,
            onPress = function()
                put(nil, "chooses again")
            end,
        })
        side:text(function()
            return note
        end, { size = 26, color = INK, room = 64, width = 520 })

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
        app:key("plus", "Put it on", wear)
    end,
    onUpdate = function()
        if not index.done and index.step(BUILD_SECONDS) then
            print(`island_plus: wardrobe: {#index.entries} entries`)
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

-- The phone's `page`: the picker is under the screen, and B comes back to it
local function open(page)
    if not active() then
        phone.close()
        screen.toast("Island Plus starts on your island's second day.")
        return
    end
    local living = {}
    for _, villager in acnh.villagers() do
        local one = picker.find(villager.id)
        if one then
            table.insert(living, one)
        end
    end
    picker.open({
        over = page,
        title = "Who do you dress?",
        list = living,
        empty = "No villager lives here.",
        onPick = function(one, mine)
            who = one
            app:open(mine)
        end,
    })
end

return {
    title = "Wardrobe",
    settings = {
        { "wardrobe_app", true, name = "Wardrobe app", info = "A phone app to choose what your villagers wear" },
    },
    setup = function(ctx)
        active = ctx.active
        isActive = ctx.active
        wardrobe.setup(ctx)
        if ctx.settings.wardrobe_app then
            phone.app({ name = "Wardrobe", icon = picker.icon("rbt04"), color = { 200, 120, 160 }, open = open })
        end
    end,
}