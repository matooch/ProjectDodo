-- One screen to choose a villager, for the campsite and for saying goodbye: every villager with icon, name, species and
-- personality, filtered by species, personality and name.
local acnh = require("@acnh")
local screen = require("@acnh/screen")
local tables = require("@acnh/tables")

local picker = {}

-- The species as the game numbers them (main+4869138 + 0xb0, a text each): the first byte of a villager's id
local SPECIES = {
    { "ant", "Anteater" }, { "bea", "Bear" }, { "brd", "Bird" }, { "bul", "Bull" }, { "cat", "Cat" }, { "cbr", "Cub" },
    { "chn", "Chicken" }, { "cow", "Cow" }, { "crd", "Alligator" }, { "der", "Deer" }, { "dog", "Dog" },
    { "duk", "Duck" }, { "elp", "Elephant" }, { "flg", "Frog" }, { "goa", "Goat" }, { "gor", "Gorilla" },
    { "ham", "Hamster" }, { "hip", "Hippo" }, { "hrs", "Horse" }, { "kal", "Koala" }, { "kgr", "Kangaroo" },
    { "lon", "Lion" }, { "mnk", "Monkey" }, { "mus", "Mouse" }, { "ocp", "Octopus" }, { "ost", "Ostrich" },
    { "pbr", "Eagle" }, { "pgn", "Penguin" }, { "pig", "Pig" }, { "rbt", "Rabbit" }, { "rhn", "Rhino" },
    { "shp", "Sheep" }, { "squ", "Squirrel" }, { "tig", "Tiger" }, { "wol", "Wolf" },
}
-- A villager's NpcLooks is the hash of one of these, in the order of NpcLooksParam's rows, the third byte of their id
local LOOKS = {
    { "Boy_normal", "Lazy" }, { "Boy_active", "Jock" }, { "Boy_pride", "Cranky" }, { "Boy_snobby", "Smug" },
    { "Girl_normal", "Normal" }, { "Girl_active", "Peppy" }, { "Girl_pride", "Snooty" }, { "Girl_big_sis", "Sisterly" },
}

local speciesOf = {}
for i, one in SPECIES do
    speciesOf[one[1]] = { index = i - 1, name = one[2] }
end

local all

-- Every villager of the game: { id = "cat23", name, species, personality, bytes = { species, variant, looks } },
-- by name
function picker.all()
    if all then
        return all
    end
    local found, looks = {}, {}
    for i, one in LOOKS do
        looks[acnh.hash(one[1])] = { index = i - 1, name = one[2] }
    end
    local rows = tables.NmlNpcParam
    for i = 0, #rows - 1 do
        local row = rows[i]
        local id = row.Label
        local species = speciesOf[string.sub(id, 1, 3)]
        local variant = tonumber(string.sub(id, 4))
        local personality = looks[row.NpcLooks]
        if species and variant and personality then
            table.insert(found, {
                id = id,
                name = acnh.message("STR_NNpcName", id) or id,
                species = species.name,
                personality = personality.name,
                bytes = { species.index, variant, personality.index },
            })
        end
    end
    table.sort(found, function(a, b)
        return a.name < b.name
    end)
    all = found
    return all
end

-- The entry of an id
function picker.find(id)
    for _, one in picker.all() do
        if one.id == id then
            return one
        end
    end
    return nil
end

function picker.icon(id)
    return `Layout_NpcIcon_{id}`
end

local COLUMNS = 6

-- options: title, list (entries, default all), onPick(entry, screen), empty (text when the list has none)
function picker.open(options)
    local entries = options.list or picker.all()
    local species, personality, search = "All", "All", ""

    local speciesNames, seen = { "All" }, {}
    for _, one in SPECIES do
        table.insert(speciesNames, one[2])
    end
    table.sort(speciesNames, function(a, b)
        return a == "All" or (b ~= "All" and a < b)
    end)
    local personalityNames = { "All" }
    for _, one in LOOKS do
        table.insert(personalityNames, one[2])
    end

    local shown, key = {}, nil
    local function list()
        local now = `{species}|{personality}|{search}`
        if now ~= key then
            key, shown = now, {}
            local wanted = string.lower(search)
            for _, one in entries do
                if (species == "All" or one.species == species)
                    and (personality == "All" or one.personality == personality)
                    and (wanted == "" or string.find(string.lower(one.name), wanted, 1, true)) then
                    table.insert(shown, one)
                end
            end
        end
        return shown
    end

    local mine
    local function at(index)
        return list()[index]
    end
    mine = screen.new({
        title = options.title,
        build = function(root)
            root:rect({ width = 1920, height = 1080, color = { 0, 0, 0 }, alpha = 0.4 })
            root:panel({ width = 1780, height = 900, y = -50, radius = 56, color = { 255, 250, 230 } })
            root:text(options.title or "", { y = 450, size = 52, color = { 255, 255, 255 }, width = 1600 })
            -- one below the other, so that left and right change what a row says
            local filters = root:column({ y = 270, width = 900, gap = 10 })
            filters:choice("Species", speciesNames, function()
                return species
            end, function(value)
                species = value
            end, { valueWidth = 500, left = false, right = false })
            filters:choice("Personality", personalityNames, function()
                return personality
            end, function(value)
                personality = value
            end, { valueWidth = 500, left = false, right = false })
            filters:button({
                text = function()
                    return if search == "" then "Search by name" else `Name: {search}`
                end,
                onPress = function()
                    screen.prompt({ text = search, letters = 12 }, function(said)
                        if said ~= nil then
                            search = said
                        end
                    end)
                end,
            })
            root:text(function()
                return if #list() == 0 then options.empty or "Nobody matches." else ""
            end, { y = -150, size = 48 })
            root:list({
                y = -205, width = 1700, height = 560, columns = COLUMNS, rowHeight = 190, gap = 14,
                count = function()
                    return #list()
                end,
                cell = function(cell, index)
                    cell:panel({ width = 260, height = 186, radius = 28, color = { 240, 232, 208 } })
                    cell:image({
                        y = 24, width = 120, height = 120,
                        texture = function()
                            local one = at(index())
                            return one and picker.icon(one.id)
                        end,
                    })
                    cell:text(function()
                        local one = at(index())
                        return one and one.name or ""
                    end, { y = -46, size = 28, width = 250, room = 20 })
                    cell:text(function()
                        local one = at(index())
                        return one and `{one.personality} {one.species}` or ""
                    end, { y = -76, size = 20, width = 250, room = 30 })
                end,
                onPress = function(index)
                    local one = at(index)
                    if one then
                        options.onPick(one, mine)
                    end
                end,
            })
        end,
    })
    mine:open(options.over)
    return mine
end

return picker
