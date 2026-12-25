-- Isabelle is at home (features/special_homes.luau) from 21:00 to 6:00, in pajamas, and not at the desk in Resident Services.
-- Who stands at the telephone on the empty desk can call: the room is loaded again, with Isabelle there until the player leaves.
-- features/at_home.luau has Isabelle at home. Brief O13.
local acnh = require("@acnh")
local screen = require("@acnh/screen")
local atHome = require("./at_home")
local homes = require("./homes_game")
local rules = require("./at_home_rules")
local types = acnh.types

local SLOT = 7 -- Isabelle's home
local LABEL = "sza"
local OFFICE = "IdrOffice01"
local DOOR = vector.create(160, 0, 200) -- where one comes in there
local DESKS = 160 -- between the two desks: Isabelle's is on the right
local PHONE_LEFT, PHONE_RIGHT, PHONE_FRONT = 176, 192, 174 -- where one stands at the telephone on it: x from, to, z up to
local CHECK = 30 -- frames between two looks at who is outdoors
local EVERY = 5 -- frames between two looks at where the player is
local STAYS = 6 -- of those looks a player stands or sits there first

-- The game has no pajamas for Isabelle, and the players' do not fit. These do: loungewear in four colors, and sandals to go
-- with them. No lace shorts (BottomsTexPantsHotLace): Isabelle has no model for that shape and would have no bottoms on
local OUTFITS = { 0, 1 } -- summer and winter at the office, in NpcSpClothSetParam
local PAJAMAS = { Tops = "TopsTexTopTshirtsHRoomwear", Bottoms = "BottomsTexPantsHalfRoomwear", Shoes = "ShoesSandalRoomborder" }
local NO_CAP = 65534
local COLORS = 4 -- of the shirt and the shorts
local SANDALS = { [0] = 0, 2, 5, 0 } -- the sandals' color for each: gray, pink, blue, gray with the black shirt
local own = game.keep("isabelleOwn", {})

-- Both outfits as they are in the game, or both the pajamas. The game reads them for the announcement and events too, so this
-- is decided each time an Isabelle is made
local function dress(inPajamas)
    local tables = require("@acnh/tables")
    local sets, items = tables.NpcSpClothSetParam, tables.ItemParam
    if not sets or not items then
        return
    end
    local color = types.GameClock.instance().now.day % COLORS
    for _, id in OUTFITS do
        local row = sets:find("UniqueID", id)
        if row then
            own[id] = own[id] or { Tops = row.Tops, Bottoms = row.Bottoms, Cap = row.Cap, Shoes = row.Shoes }
            row.Cap = if inPajamas then NO_CAP else own[id].Cap
            for part, item in PAJAMAS do
                local one = inPajamas and items:find("Label", item .. (if part == "Shoes" then SANDALS[color] else color))
                row[part] = if one then one.UniqueID else own[id][part]
            end
        end
    end
end

return {
    title = "Isabelle at home",
    settings = {
        { "isabelle_home", true, name = "Isabelle at home", info = "Once there is one: at night. Call from the phone on the desk" },
        { "isabelle_pajamas", true, name = "Isabelle in pajamas", info = "At home, and when called at night" },
    },
    setup = function(ctx)
        local isOutdoors = false -- at the countdown or the fireworks
        local isCalled = false -- to the office, until the player leaves it
        local wasCalled = false -- this night

        -- Tom Nook has two talks with Isabelle beside them: the introduction, for everyone, and before the island is first
        -- judged, for who founded it. Looked at while the players are there: they are not yet when the office is made
        local isNeeded = true
        local function lookAtPlayers()
            isNeeded = false
            for _, actor in acnh.actors("PlayerActor") do
                local who = acnh.resident(actor.index)
                if not who or who:flag("RcoFirstTalkNewOffice") == 0 or who:flag("OfficeSzaIntroduction") == 0
                    or who:flag("SzaTaled1stTime") == 0
                    or who:flag("MakeVillagePlayerFlag") ~= 0 and acnh.flag("RcoMeetFirstVisitorComplete") ~= 0
                    and who:flag("RcoHeardAboutEvaluationStart") == 0 then
                    isNeeded = true
                end
            end
        end

        -- Whether the night is Isabelle's own: at home, or in the office because of a call
        local function isFree()
            return ctx.settings.isabelle_home and ctx.active() and atHome.stands(SLOT) and not isOutdoors
                and rules.isNight(types.GameClock.instance().now.hour) and acnh.flag("SzaTaled1stTimeAnyPlayer") ~= 0
                and not isNeeded
        end

        atHome.make:replace(function(original, actorMgr, from, parent, onlyHere)
            if from.profile ~= atHome.NPC or mem.read("u32", from.name) ~= 0x2f617a73 then -- "sza/"
                return original(actorMgr, from, parent, onlyHere)
            end
            local stage = acnh.stage()
            local isOffice = stage == OFFICE
            local isNight = (isOffice or stage == `PlayerHouse{SLOT}`) and isFree()
            if isOffice and isNight and not isCalled then
                return 0
            end
            dress(isNight and ctx.settings.isabelle_pajamas)
            return original(actorMgr, from, parent, onlyHere)
        end)

        atHome.add(ctx, {
            slot = SLOT,
            labels = { LABEL },
            isOn = function()
                return ctx.settings.isabelle_home
            end,
            areHome = isFree,
            dress = function()
                dress(ctx.settings.isabelle_pajamas)
            end,
            line = function(turn, isDecorated)
                local line = rules.isabelleLine(types.GameClock.instance().now.hour, isDecorated, wasCalled, turn)
                wasCalled = false
                return line
            end,
        })

        local function call()
            isCalled = true
            if homes.go(OFFICE, DOOR, homes.ROOM, homes.DOOR) then
                wasCalled = true
                screen.toast("Isabelle is on the way.")
            else
                isCalled = false
            end
        end

        local frame, stayed, place = 0, 0, nil
        game.onFrame(function()
            frame += 1
            if frame % EVERY ~= 0 then
                return
            end
            local player = acnh.player()
            if not player then
                return
            end
            if frame % CHECK == 0 then
                lookAtPlayers()
            end
            local stage = acnh.stage()
            if stage == "MainField" then
                isCalled, place = false, nil
                if frame % CHECK == 0 then
                    isOutdoors = #atHome.present({ LABEL }) > 0
                    wasCalled = wasCalled and rules.isNight(types.GameClock.instance().now.hour)
                end
                return
            end
            if stage ~= OFFICE or isCalled then
                return
            end
            -- Once each time one comes there. A question does not open for who sits: those are told where the telephone is
            local state, at = player:state(), player.body.position
            local isSitting = state == "chairSitdownWait"
            local now = if isSitting and at.x > DESKS then "stool"
                elseif at.x > PHONE_LEFT and at.x < PHONE_RIGHT and at.z < PHONE_FRONT then "phone"
                else nil
            if now ~= place then
                place, stayed = now, 0
            end
            if not place or stayed >= STAYS or not isSitting and state ~= "wait" then
                return
            end
            stayed += 1
            if stayed < STAYS or not isFree() or #atHome.present({ LABEL }) > 0 then
                return
            end
            if place == "stool" then
                screen.toast("Isabelle is at home. The phone on the desk reaches them.", 4)
                return
            end
            screen.confirm({ text = "Isabelle is at home. Call now?", yes = "Call", no = "Not now" }, function(yes)
                if yes then
                    call()
                end
            end)
        end)
    end,
}
