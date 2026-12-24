-- Put all away (brief S16): in storage (at home, the shed, wherever its page opens), one button moves everything in the
-- pockets into it, tools staying. Inside your own home storage opens from anywhere, so this does too.
local acnh = require("@acnh")
local screen = require("@acnh/screen")
local ui = require("@acnh/ui")

local types = acnh.types

local NO_ITEM = 0xfffe
local BUTTON = "zr"

local kinds -- ItemKind's rows by the hash of their Label

-- Whether the game lets it into storage (ItemKind's CanSetChest)
local function storable(item)
    local all = require("@acnh/tables").ItemKind
    local row = item:row()
    if not all or not row then
        return false
    end
    if not kinds then
        kinds = {}
        for _, kind in all do
            kinds[acnh.hash(kind.Label)] = kind
        end
    end
    local kind = kinds[row.ItemKind]
    return kind ~= nil and kind.CanSetChest ~= 0
end

local function empty(slot)
    local none = types.SaveItemName.temp()
    none.UniqueID = NO_ITEM
    slot.UniqueID, slot.SystemParam, slot.AdditionalParam, slot.FreeParam =
        none.UniqueID, none.SystemParam, none.AdditionalParam, none.FreeParam
end

-- Moves the pockets of a player into their storage: how many slots went, and how many stayed that should have gone
local function putAway(player, keepTools)
    local moved, stayed = 0, 0
    for i = 0, types.Pockets.capacity(player) - 1 do
        local item = types.Pockets.item(player, i)
        if not item or item:isEmpty() or (keepTools and item:accessor():toolKind() ~= 0) then
            continue
        end
        -- what is in the hands or worn stays. A slot is emptied only once its item is in storage
        if types.Pockets.isEquipped(player, item, i) or not storable(item) or not types.Storage.put(player, item) then
            stayed += 1
        else
            empty(item)
            moved += 1
        end
    end
    return moved, stayed
end

return {
    title = "Storage",
    settings = {
        { "storage_putall", true, name = "Put all away", info = "A button (ZR) in storage: everything in the pockets goes in." },
        { "storage_keeptools", true, name = "Keep tools", info = "Tools stay in the pockets." },
    },
    setup = function(ctx)
        ui.pages.StoragePage.onBuilt(function(page)
            local function on(storage)
                return ctx.settings.storage_putall and ctx.active() and types.House.isPlayersOwn(storage.player)
            end
            page:key(BUTTON, function(storage)
                return if on(storage) then "Put all away" else nil
            end, function(storage)
                if not on(storage) or storage:state() ~= "play" or storage:hasRequest() or storage.events ~= 0 then
                    return
                end
                local moved, stayed = putAway(storage.player, ctx.settings.storage_keeptools)
                if moved > 0 then
                    page:sound("UB_Decide")
                    storage:requestState("appear") -- to list what was put in it
                end
                local text = if moved > 0 then `Put {moved} away.` else "Nothing to put away."
                if stayed > 0 then
                    text ..= ` {stayed} stayed.`
                end
                screen.toast(text, 3)
            end)
        end)
    end,
}
