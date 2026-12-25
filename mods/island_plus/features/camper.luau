-- Choose who is at the campsite, from every villager, without amiibo. An app in the NookPhone. The island is loaded
-- again, and they are in the tent.
local acnh = require("@acnh")
local screen = require("@acnh/screen")
local phone = require("@acnh/phone")
local picker = require("./villager_picker")
local at_load = require("./at_load")

local BUILT = "CampSiteBuilt" -- EventFlagsLandParam
local CALLED = "AmiiboCampSiteCall" -- the game's "called one today", which setting a camper sets

local types = acnh.define({
    IslandPlusCamp = {
        -- What the event SetAmiiboCamperNPC does with the villager it read: the camper, the furniture in their tent and
        -- the list of those who came. `id` is a villager's three bytes: species, variant, personality
        functions = { setVisitor = "0x26c6680 bool(ptr camp, ptr id)" },
    },
})

local active, queue

local function invite(one)
    local id = mem.temp(4)
    for i, byte in one.bytes do
        mem.write("u8", id + i - 1, byte)
    end
    local before = acnh.flag(CALLED)
    local done = types.IslandPlusCamp.setVisitor(acnh.land().NpcCamp._address, id)
    acnh.setFlag(CALLED, before) -- so that it can be done again today
    if done then
        for _, resident in acnh.players() do
            resident:setFlag("CampFirstTalk", 0) -- a new face: as the amiibo call does
        end
    end
    return done
end

-- The phone's `page`: what the app shows is over it
local function open(page)
    if not active() then
        phone.close()
        screen.toast("Island Plus starts on your island's second day.")
    elseif acnh.flag(BUILT) == 0 then
        phone.close()
        screen.toast("Your island has no campsite yet.")
    else
        local living = {}
        for _, villager in acnh.villagers() do
            living[villager.id] = true
        end
        local guests = {}
        for _, one in picker.all() do
            if not living[one.id] then
                table.insert(guests, one)
            end
        end
        picker.open({
            over = page,
            title = "Who comes to the campsite?",
            list = guests,
            onPick = function(one, mine)
                screen.confirm({ text = `Invite {one.name} to your campsite?` }, function(yes)
                    if not yes then
                        return
                    end
                    mine:close()
                    phone.close()
                    queue(one.id)
                end)
            end,
        })
    end
end

return {
    title = "Campsite",
    settings = {
        { "camper_app", true, name = "Choose the camper", info = "A NookPhone app. A change needs a restart" },
    },
    setup = function(ctx)
        active = ctx.active
        local came
        queue = at_load.queue(ctx, "camper", {
            apply = function(id)
                local one = picker.find(id)
                came = one and invite(one)
            end,
            done = function(id)
                local one = picker.find(id)
                if one then
                    screen.toast(if came then `{one.name} is at the campsite.` else `{one.name} could not come.`, 4)
                end
            end,
        })
        if ctx.settings.camper_app then
            phone.app({ name = "Campers", icon = picker.icon("cat23"), color = { 90, 170, 110 }, open = open })
        end
    end,
}
