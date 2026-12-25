-- The catalog's list of what there is to buy: built from the game's tables, a few milliseconds a frame.
--
-- Left out, by their columns: entries priced 888 (what the game prices its own stand-ins at), the kinds below (quest
-- things, placeholders, what is planted or built and never held, money) and what has no name.
local acnh = require("@acnh")
local tables = require("@acnh/tables")
local types = acnh.types

local STAND_IN_PRICE = 888
local DEFAULT_PRICE = 4980 -- for the few with no price (fake art): a real piece's
local TURNIP_PRICE = 100
local NOT_SEE = acnh.hash("NotSee") -- ItemCatalogType of what catalogs do not list

local EXCLUDED = {}
for kind in
    string.gmatch(
        [[Money BridgeItem SlopeItem LicenseItem HousingKit HousingKitBirdge HousingKitRcoQuest HousePost SequenceOnly
        NnpcRoomMarker PlayerDemoOutfit PhotoStudioList GardenEditList EventObjFtr ShopTorso OneRoomBox NpcOutfit
        TopsDefault BottomsDefault SmartPhone CliffMaker GroundMaker RiverMaker DIYRecipe FlowerBud Bush Tree VegeTree
        Vine TurnipExpired YutaroWisp JohnnyQuest JohnnyQuestDust LostQuest LostQuestDust TreasureQuest TreasureQuestDust
        PirateQuest QuestWrapping QuestChristmasPresentbox MyDesignObject MyDesignTexture RugMyDesign]],
        "%a+"
    )
do
    EXCLUDED[kind] = true
end

local CATEGORIES = {
    { "All", "" },
    { "Furniture", "Ftr DoorDeco Counter Pillar FtrWall Dishes Drink" },
    { "Wall, floor, rug", "RoomWall RoomFloor Rug" },
    { "Tops", "Tops OnePiece MarineSuit" },
    { "Pants and skirts", "Bottoms" },
    { "Socks", "Socks" },
    { "Shoes", "Shoes" },
    { "Headwear", "Cap Helmet" },
    { "Accessories", "Accessory Bag" },
    { "Tools", "" }, -- and every kind whose items are named "Tool..."
    { "Creatures", "Fish DiveFish Insect ShellDrift ShellFish Fossil FossilUnknown" },
    { "Food and plants", "Fruit Flower FlowerSeed Mushroom Vegetable VegeSeedling BushSeedling TreeSeedling Weed WeedLight Turnip CookingMaterial HarvestDish Candy" },
    { "Materials", "CraftMaterial Ore CraftRemake Feather RainbowFeather StarPiece SnowCrystal AutumnLeaf Sakurapetal EasterEgg Honeycomb GyroidScrap Trash" },
    { "Art and music", "Picture PictureFake Sculpture SculptureFake Gyroid Poster Bromide Music MusicMiss" },
    { "Other", "" },
}
local TOOLS, OTHER = 10, #CATEGORIES

local categoryOf = {}
for i, category in CATEGORIES do
    for kind in string.gmatch(category[2], "%a+") do
        categoryOf[kind] = i
    end
end

local index = {
    categories = {},
    entries = {}, -- { name, lower, category, kind, kindName, variants = { { id, group? } }, bodies, fabrics, price, listed }
    done = false,
    progress = 0, -- 0 to 1
}
for i, category in CATEGORIES do
    index.categories[i] = category[1]
end

local at, params, remakes, kinds, groups, byGroup = 0, nil, {}, {}, {}, {}

local function begin()
    params = tables.ItemParam
    local remake, kind, group = tables.ItemRemake, tables.ItemKind, tables.ItemClothGroup
    if not (params and remake and kind and group) then
        params = nil
        return false
    end
    for _, row in remake do
        local bodies, fabrics = row.ReBodyPatternNum, row.ReFabricPatternNum
        bodies, fabrics = if bodies >= 0 and bodies < 8 then bodies + 1 else 1, if fabrics >= 0 and fabrics < 8 then fabrics + 1 else 1
        remakes[row.UniqueID] = { item = row.ItemUniqueID, bodies = bodies, fabrics = fabrics }
    end
    for _, row in kind do
        kinds[acnh.hash(row.Label)] = row.Label
    end
    for _, row in group do
        if row.Label ~= "None" then
            groups[acnh.hash(row.Label)] = row.UniqueID
        end
    end
    return true
end

-- An item of this id, for as long as mem.temp's
function index.item(id, body, fabric)
    local item = types.SaveItemName.temp()
    item.UniqueID = id
    item:init()
    if (body and body > 0) or (fabric and fabric > 0) then
        item.FreeParam.value = (body or 0) + (fabric or 0) * 32
    end
    return item
end

local function add(row)
    local kind = kinds[row.ItemKind]
    local price = row.Price
    if not kind or EXCLUDED[kind] or string.sub(kind, 1, 5) == "Dummy" or price == STAND_IN_PRICE then
        return
    end
    local id = row.UniqueID
    local group = groups[row.ClothGroup]
    local grouped = group and byGroup[group]
    local listed = row.ItemCatalogType ~= NOT_SEE
    if grouped and grouped.price == price then
        table.insert(grouped.variants, { id = id, group = group, listed = listed })
        return
    end
    local name = index.item(id):name()
    if name == "" then
        return
    end
    local category = categoryOf[kind]
    if string.sub(row.Label, 1, 4) == "Tool" and (not category or kind == "Ladder") then
        category = TOOLS
    end
    local remake = remakes[row.RemakeID]
    if price <= 0 then
        price = DEFAULT_PRICE
    end
    local turnips = tonumber(string.match(row.Label, "^Kabu_(%d+)$"))
    if turnips then
        name = `{turnips} {name}` -- the bundles have one name
    end
    local entry = {
        name = name, lower = string.lower(name), category = category or OTHER, kind = kind, price = price,
        turnips = turnips,
        variants = { { id = id, group = group, listed = listed } },
        -- the bromides share a row of one of them: the number of colours is theirs too
        bodies = remake and remake.bodies or 1, fabrics = remake and remake.fabrics or 1,
        named = remake and remake.item or id, -- the id its colours are named under
    }
    table.insert(index.entries, entry)
    if group then
        byGroup[group] = entry
    end
end

-- Works on the list for this long; true once it is whole
function index.step(seconds)
    if index.done then
        return true
    end
    if not params and not begin() then
        return false
    end
    local stop, count = os.clock() + seconds, #params
    while at < count and os.clock() < stop do
        for _ = 1, 20 do
            if at >= count then
                break
            end
            add(params[at])
            at += 1
        end
    end
    index.progress = at / count
    if at >= count then
        table.sort(index.entries, function(a, b)
            if a.lower ~= b.lower then
                return a.lower < b.lower
            end
            return a.variants[1].id < b.variants[1].id
        end)
        index.done = true
    end
    return index.done
end

function index.price(entry)
    if entry.turnips then
        local land = acnh.land()
        local each = land and land.Shop.ShopKabu.KaburibaKabuka or 0
        return entry.turnips * (if each > 0 then each else TURNIP_PRICE)
    end
    return entry.price
end

return index
