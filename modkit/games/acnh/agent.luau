-- What the agent link can ask by name (runtime/src/agent_link.cpp, docs/agent_link.md): verbs of a request
-- { do = "give", args = {...} }. An error that starts with "busy:" may pass when it is asked again.
local acnh = require("@acnh")
local types = acnh.types

local agent, verbs = {}, {}

local FREE = { wait = true, move = true, turn = true } -- a player's states in which nothing else goes on

local function fail(text)
    error(text, 0)
end

-- More in the session than play here: someone is visiting, or we are
local function online()
    local sessions = types.SessionMgr.instance()
    local session = sessions and sessions.session
    if not session or session.players <= 1 then
        return false
    end
    local here = 0
    for _, player in acnh.actors("PlayerActor") do
        here += if player:isLocal() then 1 else 0
    end
    return session.players > math.max(here, 1)
end

-- Why nothing can be changed now, or nil
local function busy()
    local player = acnh.player()
    if not player or not player.states or not acnh.me() then
        return "no island is being played, or it is loading"
    end
    local state = player:state()
    return if FREE[state] then nil else `the player is not free ({state})`
end

-- An error when the game may not be changed now. anytime: also while the player is busy; never online
function agent.check(anytime)
    if online() then
        fail("not in an online session")
    end
    local why = if anytime then nil else busy()
    if why then
        fail(`busy: {why}`)
    end
end

-- ---- items by name -------------------------------------------------------------------------------------------------

local EXCLUDED = {} -- never held, or of the game's own scenes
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

local STAND_IN_PRICE = 888 -- what the game prices its own stand-ins at
local SLICE = 0.003 -- seconds a frame for reading the names

local items, reading = nil, false -- { id, label, name, lower }

local function readItems()
    if items then
        return items
    end
    if not reading then
        reading = true
        local tables = require("@acnh/tables")
        local found, at, kinds, stopped = {}, 0, nil, false
        game.onFrame(function()
            local rows, kindRows = tables.ItemParam, tables.ItemKind
            if stopped or not rows or not kindRows then
                return
            end
            if not kinds then
                kinds = {}
                for _, row in kindRows do
                    kinds[acnh.hash(row.Label)] = row.Label
                end
            end
            local stop = os.clock() + SLICE
            while at < #rows and os.clock() < stop do
                local row = rows[at]
                at += 1
                local kind = kinds[row.ItemKind]
                if kind and not EXCLUDED[kind] and string.sub(kind, 1, 5) ~= "Dummy" and row.Price ~= STAND_IN_PRICE then
                    local name = acnh.item(row.UniqueID):name()
                    if name ~= "" then
                        table.insert(found, { id = row.UniqueID, label = row.Label, name = name, lower = string.lower(name) })
                    end
                end
            end
            if at >= #rows then
                items, stopped = found, true
            end
        end)
    end
    return fail("busy: reading the names of the items, a few seconds the first time")
end

local function shown(item)
    return { id = item.id, label = item.label, name = item.name }
end

-- By id, label or whole name. Only what can be held
local function itemOf(wanted)
    local all, number, lower = readItems(), tonumber(wanted), string.lower(tostring(wanted or ""))
    local found = {}
    for _, item in all do
        if item.id == number or item.label == wanted then
            return item
        elseif item.lower == lower then
            table.insert(found, item)
        end
    end
    if #found == 0 then
        fail(`no item "{wanted}": look for it with find`)
    elseif #found > 1 then
        local labels = {}
        for k = 1, math.min(#found, 12) do
            labels[k] = found[k].label
        end
        fail(`{#found} items are named "{wanted}": give one of their labels, {table.concat(labels, ", ")}`)
    end
    return found[1]
end

-- ---- the verbs -----------------------------------------------------------------------------------------------------

-- Who plays, or args.player: a resident's name, or number from 0
local function residentOf(args)
    if args.player == nil then
        return acnh.me()
    end
    for _, resident in acnh.players() do
        if resident.index == tonumber(args.player) or resident.name == args.player then
            return resident
        end
    end
    return fail(`no resident {args.player}`)
end

local function whole(value, name, least, most)
    local number = tonumber(value)
    if not number or number % 1 ~= 0 or number < least or number > most then
        fail(`{name} is a whole number from {least} to {most}`)
    end
    return number
end

local function moneyOf(resident)
    return { bells = resident:bells(), savings = resident:savings(), miles = resident:miles(), tickets = resident:tickets() }
end

function verbs.status()
    local status = { version = game.version, stage = acnh.stage(), online = online(), busy = busy() }
    local me = acnh.me()
    status.playing = me ~= nil
    if not me then
        return status
    end
    status.time = os.date("!%Y-%m-%d %H:%M", game.clock())
    status.me = moneyOf(me)
    status.me.name, status.me.number = me.name, me.index
    local position = acnh.player().body.position
    status.me.position = { x = position.x, y = position.y, z = position.z }
    status.residents, status.villagers = {}, {}
    for _, resident in acnh.players() do
        table.insert(status.residents, { number = resident.index, name = resident.name })
    end
    for _, villager in acnh.villagers() do
        table.insert(status.villagers, { id = villager.id, name = villager.name })
    end
    return status
end

-- args.text: a part of the name; args.limit: how many at most, 30
function verbs.find(args)
    local text = string.lower(tostring(args.text or ""))
    if text == "" then
        fail("find needs a text")
    end
    local limit, found, count = whole(args.limit or 30, "limit", 1, 200), {}, 0
    for _, item in readItems() do
        if string.find(item.lower, text, 1, true) then
            count += 1
            if #found < limit then
                table.insert(found, shown(item))
            end
        end
    end
    return { items = found, count = count }
end

function verbs.pockets(args)
    local resident = residentOf(args)
    if not resident then
        fail("busy: no island is being played")
    end
    local found = {}
    for slot, item in resident:pockets() do
        if not item:isEmpty() then
            local accessor = item:accessor()
            table.insert(found, {
                slot = slot, id = item.UniqueID, name = item:name(),
                count = if accessor:isStackable() then accessor:quantity() else 1,
            })
        end
    end
    return found
end

local function putter(method)
    return function(args)
        local item, count = itemOf(args.item), whole(args.count or 1, "count", 1, 2000)
        return { item = shown(item), put = residentOf(args)[method](residentOf(args), item.id, count), asked = count }
    end
end
verbs.give, verbs.store = putter("give"), putter("store")

local MONEY = { bells = "addBells", savings = "addSavings", miles = "addMiles", tickets = "addTickets" }

-- args.what: bells, savings, miles or tickets (the hotel's); args.count: negative takes
function verbs.add(args)
    local method = MONEY[args.what] or fail("what is bells, savings, miles or tickets")
    local resident, count = residentOf(args), whole(args.count, "count", -999999999, 999999999)
    return { changed = resident[method](resident, count), now = moneyOf(resident) }
end

-- A line at the top of the screen
function verbs.say(args)
    local text = tostring(args.text or "")
    if text == "" or #text > 200 then
        fail("text is 1 to 200 letters")
    end
    require("@acnh/screen").toast(text, 4)
    return true
end

function agent.ask(request)
    local verb = verbs[request["do"]] or fail(`no verb {request["do"]}`)
    return verb(request.args or {})
end

return agent
