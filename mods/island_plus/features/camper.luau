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
local CAMPSITE = 4 -- a SaveCampSite
local NOBODY = 0xffff
local EMPTY = 2 -- CampSiteLevel: 1 the site, 2 built, 3 with a tent
local CALLED = "AmiiboCampSiteCall" -- the game's "called one today", which setting a camper sets

local types = acnh.define({
    IslandPlusCamp = {
        -- What the event SetAmiiboCamperNPC does with the villager it read: the camper, the furniture in their tent and
        -- the list of those who came. `id` is a villager's three bytes: species, variant, personality
        functions = {
            setVisitor = "0x26c6680 bool(ptr camp, ptr id)",
            forget = "0x26c76f0 void(ptr camp, ptr id)", -- the event of a camper who moves in: off the list of campers
            -- The campsite's part of the day change: with a camper written it pitches the tent
            night = "0x25d6994 void(SaveCampSite* site, DayChange* change)",
        },
    },
})

local active, queue

local function idOf(one)
    local id = mem.temp(4)
    for i, byte in one.bytes do
        mem.write("u8", id + i - 1, byte)
    end
    return id
end

-- The tent goes up or down, as VisitNpcID says
local function night()
    local site = acnh.land().CampSite
    local change = types.DayChange.temp()
    change.days = 1
    types.IslandPlusCamp.night(site, change)
    land_write.changed(site._address, CAMPSITE)
end

-- The camper `one` (villager_picker's) packs up, for a house here. Nothing happens when another or nobody camps
local function leave(one)
    local camp = acnh.land().NpcCamp
    if camp.VisitNpcID ~= one.bytes[1] * 256 + one.bytes[2] then
        return
    end
    types.IslandPlusCamp.forget(camp._address, idOf(one))
    camp.VisitNpcID = NOBODY
    land_write.changed(camp._address, CAMP)
    night()
end

local function invite(one)
    local id = idOf(one)
    local camp = acnh.land().NpcCamp._address
    local before = acnh.flag(CALLED)
    local done = types.IslandPlusCamp.setVisitor(camp, id)
    land_write.changed(camp, CAMP)
    acnh.setFlag(CALLED, before) -- so that it can be done again today
    if done then
        acnh.land().CampSite.CampSiteLevel.Enum = EMPTY -- so that the night sees one arrive, also after another
        night()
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
    leave = leave,
    title = "Campsite",
    settings = {
        { "camper_app", true, name = "Choose the camper", info = "A NookPhone app. A change needs a restart" },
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
