-- Put all away (brief S16): in storage (at home, the shed, wherever its page opens), one button moves everything in the
-- pockets into it, tools staying. Inside your own home storage opens from anywhere, so this does too.
local acnh = require("@acnh")
local ui = require("@acnh/ui")
local personal = require("./personal")

local types = acnh.types

local NO_ITEM = 0xfffe
local BAGGAGE_SIZE = 0x17c
local BUTTON = "minus" -- ZL and ZR also turn the categories

local kinds -- ItemKind's rows by the hash of their Label

local function kindOf(item)
    local all = require("@acnh/tables").ItemKind
    local row = item:row()
    if not all or not row then
        return nil
    end
    if not kinds then
        kinds = {}
        for _, kind in all do
            kinds[acnh.hash(kind.Label)] = kind
        end
    end
    return kinds[row.ItemKind]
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
        if not item or item:isEmpty() then
            continue
        end
        -- of a wrapped item, its paper's row: a wrapped tool is a present and goes
        local kind = kindOf(item)
        if keepTools and kind and (kind.ToolCategory ~= 0 or kind.Label == "Umbrella") then
            continue
        end
        -- what is in the hands or worn stays. A slot is emptied only once its item is in storage
        if types.Pockets.isEquipped(player, item, i) or not kind or kind.CanSetChest == 0 -- the game's "may be stored"
            or not types.Storage.put(player, item) then
            stayed += 1
        else
            local resident = acnh.resident(player)
            personal.write(player, resident.other.ItemBaggage._address, BAGGAGE_SIZE, function()
                empty(item)
            end)
            moved += 1
        end
    end
    return moved, stayed
end

return {
    title = "Storage",
    settings = {
        { "storage_putall", true, name = "Put all away", info = "A button (Minus) in storage: everything in the pockets goes in." },
        { "storage_keeptools", true, name = "Keep tools", info = "Tools stay in the pockets." },
    },
    setup = function(ctx)
        ui.pages.StoragePage.onBuilt(function(page)
            local function on(storage)
                return ctx.settings.storage_putall and ctx.active() and types.House.isPlayersOwn(storage.player)
            end
            -- a toast is not seen over this page: what happened is said on the button for a few seconds
            local said, till = "", 0
            page:key(BUTTON, function(storage)
                if not on(storage) then
                    return nil
                end
                return if os.clock() < till then said else "Put all away"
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
                said, till = text, os.clock() + 4
            end)
        end)
    end,
}
