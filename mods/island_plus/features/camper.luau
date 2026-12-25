-- Choose who is at the campsite, from every villager, without amiibo. An app in the NookPhone.
-- Off by default: the choice is written and saved (seen after a restart), but no tent or camper showed on the test
-- save, whose campsite was set up by hand. Staying on and choosing another could not be tried.
local acnh = require("@acnh")
local screen = require("@acnh/screen")
local phone = require("@acnh/phone")
local picker = require("./villager_picker")
local when_free = require("./when_free")
local land_write = require("./land_write")

local BUILT = "CampSiteBuilt" -- EventFlagsLandParam
local CAMP = 0x114 -- a SaveNpcCamp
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
    local camp = acnh.land().NpcCamp._address
    local before = acnh.flag(CALLED)
    local done = types.IslandPlusCamp.setVisitor(camp, id)
    land_write.changed(camp, CAMP)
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
        { "camper_app", false, name = "Choose the camper (unfinished)",
            info = "A NookPhone app. The camper has not been seen to appear yet. A change needs a restart" },
    },
    setup = function(ctx)
        active = ctx.active
        queue = when_free(ctx, function(id)
            local one = picker.find(id)
            local came = one and invite(one)
            return one and (if came then `{one.name} is at the campsite.` else `{one.name} could not come.`)
        end)
        if ctx.settings.camper_app then
            phone.app({ name = "Campers", icon = picker.icon("cat23"), color = { 90, 170, 110 }, open = open })
        end
    end,
}
