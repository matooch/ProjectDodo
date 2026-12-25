-- Edit every villager's home, inside and outside, at any time (brief O7): an app in the NookPhone. It opens the game's own
-- remodelling, and what was decided stands at once instead of the next morning.
local acnh = require("@acnh")
local screen = require("@acnh/screen")
local phone = require("@acnh/phone")
local picker = require("./villager_picker")
local construction = require("./construction")
local game_homes = require("./homes_game")

local CALM = 30 -- frames the player has been free, so that the phone is put away and no scene is about to go on
local OFFICE = "cIdrOffice01" -- where the game's remodelling ends: the building may not be there yet

local function isHome()
    return string.match(acnh.stage() or "", "^NpcHouse%d$") ~= nil
end

return {
    title = "Homes",
    settings = {
        { "homes_app", true, name = "Homes app", info = "A phone app to edit any villager's house, inside and outside" },
    },
    setup = function(ctx)
        local wanted, calm = nil, 0
        local visit = {} -- villager, name, from: whose home is being edited, and where the player stood; there: was in it

        local function open(over)
            if not ctx.active() then
                phone.close()
                screen.toast("Island Plus starts on your island's second day.")
                return
            end
            local entries, tents = {}, 0
            for _, home in game_homes.list() do
                local one = picker.find(home.id)
                if home.tent then
                    tents += 1
                elseif one then
                    table.insert(entries, one)
                end
            end
            picker.open({
                title = "Whose home?",
                list = entries,
                over = over,
                empty = if tents > 0 then "Tents cannot be changed. The house is there tomorrow." else "Nobody with a house here.",
                onPick = function(one, mine)
                    mine:close()
                    phone.close()
                    for _, home in game_homes.list() do
                        if home.id == one.id then
                            wanted = home
                        end
                    end
                end,
            })
        end

        -- The remodelling goes to Resident Services when it is over: back to where the player stood instead
        acnh.actions.SystemRequestChangeStage.update:replace(function(original, self)
            if not visit.villager or not ctx.active() or not isHome() or self:get("TargetStage") ~= OFFICE then
                original(self)
                return
            end
            mem.write("u8", self._address + 0xb4, if game_homes.leave(visit.from) then 1 else 0)
        end)

        game.onFrame(function()
            calm = if construction.wasFree() then calm + 1 else 0
            if visit.villager and isHome() then
                visit.there = true
            end
            if calm < CALM or not ctx.active() then
                return
            end
            if wanted then
                local home = wanted
                wanted, calm = nil, 0
                visit.villager, visit.name, visit.from = home.index, home.name, acnh.player().body.position
                visit.there = false
                if not game_homes.enter(home.index) then
                    visit.villager = nil
                    screen.toast("That is not possible right now.", 4)
                end
            elseif visit.villager and visit.there then
                local villager, name = visit.villager, visit.name
                visit.villager, calm = nil, 0
                local inside, outside = game_homes.finish(villager)
                if outside then
                    construction.reload() -- the outside is built when the island loads
                end
                visit.told = if inside or outside then `{name}'s home is done.` else `{name}'s home stays as it was.`
            elseif visit.told then
                screen.toast(visit.told, 4)
                visit.told = nil
            end
        end)

        if ctx.settings.homes_app then
            phone.app({ name = "Homes", icon = "Layout_FtrIcon_FtrCrsDollhouse_Remake_0_0", color = { 120, 170, 210 }, open = open })
        end
    end,
}
