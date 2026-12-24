-- Unlocks (brief S2): from day 2 every resident has the recipes, the tool ring, full pockets and the permits, and the
-- shops sell what they would only later. Abilities only: tools and licences' items are still made or bought.
--
-- Only "you may" flags are set, none of a story's or a tutorial's (Rco..., Sza..., Owl...), so those still play.
local acnh = require("@acnh")
local tables = require("@acnh/tables")
local personal = require("./personal")

local types = acnh.types

local NO_ITEM = 0xfffe

local GROUPS = {
    { "unlocks_tools", "Tool ring and tools", {
        player = { "ItemRingEnable", "IsToolShortcutManualOpen" },
        land = { "ShopUnlockAxe", "MarketSellRecipeScoopStick" },
    } },
    { "unlocks_recipes", "All DIY and cooking recipes", {
        player = { "MainmenuRecipe", "MainmenuRecipe_v2", "OpenDIYRecipeEtcCategory", "OpenDIYRecipeSeasonCategory" },
    } },
    { "unlocks_permits", "Island Designer and all permits", {
        player = {
            "MainmenuConstructLicense", "GetLicenseRiver", "GetLicenseCliff", "GetLicenseGrdStone", "GetLicenseGrdBrick",
            "GetLicenseGrdDarkSoil", "GetLicenseGrdStonePattern", "GetLicenseGrdSand", "GetLicenseGrdTile",
            "GetLicenseGrdWood", "GetLicenseGrdMydesign",
        },
    } },
    { "unlocks_pockets", "40 pocket slots", {
        player = { "UpgradePocket30", "UpgradePocket40" },
    } },
    { "unlocks_shops", "Everything on sale", {
        player = {
            "UnlockBuyFIXLadderRecipe", "UnlockBuyStoreroom", "UnlockBuyRecipePlus", "UnlockBuyInteriorModePro",
            "UnlockBuyAddBridgeSlope", "UnlockBuyFenceRemake", "UnlockBuyATM", "UnlockBuyMegaphone",
            "UnlockBuyReactionCoolection_v160", "UnlockBuyReactionCollection_v200",
        },
        land = { "UnlockBuyRecipePitfallSeed" },
    } },
}

local function learnRecipes(player)
    local recipes = tables.RecipeCraftParam
    if not recipes then
        return
    end
    local collect = player.other.CraftingRecipeCollect
    personal.write(player.index, collect._address, 0x1400, function()
        for _, recipe in recipes do
            collect.RecipeCollectBit[recipe.UniqueID] = true
        end
    end)
end

-- The bag is the second half of the pockets: 0, 10 or 20 of its slots are in use. Those that open are made empty
local function fullPockets(player)
    local baggage = player.other.ItemBaggage
    local bag = baggage.ItemBag.ItemHolder
    personal.write(player.index, baggage._address, 0x17c, function()
        for i = bag.CurrentUseSize, 19 do
            local slot = bag.Item[i]
            local none = types.SaveItemName.temp()
            none.UniqueID = NO_ITEM
            slot.UniqueID, slot.SystemParam, slot.AdditionalParam, slot.FreeParam =
                none.UniqueID, none.SystemParam, none.AdditionalParam, none.FreeParam
        end
        bag.CurrentUseSize = 20
        baggage.ExpandBaggage = 2
    end)
end

local function apply(settings)
    for _, group in GROUPS do
        local name, flags = group[1], group[3]
        if not settings[name] then
            continue
        end
        for _, key in flags.land or {} do
            acnh.setFlag(key, 1)
        end
        for _, player in acnh.players() do
            for _, key in flags.player do
                player:setFlag(key, 1)
            end
            if name == "unlocks_recipes" then
                learnRecipes(player)
            elseif name == "unlocks_pockets" then
                fullPockets(player)
            end
        end
    end
end

local settings = {}
for _, group in GROUPS do
    table.insert(settings, { group[1], true, name = group[2] })
end

return {
    title = "Unlocks",
    settings = settings,
    setup = function(ctx)
        -- again each new day: for a new resident, and a group switched on since
        local function unlock()
            if ctx.active() then
                apply(ctx.settings)
            end
        end
        ctx.onFirstActive(unlock)
        ctx.onNewDay(unlock)
    end,
}
