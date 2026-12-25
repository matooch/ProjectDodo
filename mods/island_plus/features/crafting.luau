-- Craft many at once, and several things in one go, asked for at the workbench's list of recipes. The materials come from the
-- pockets, then the home's storage, as the game's own crafting takes them.
local acnh = require("@acnh")
local ui = require("@acnh/ui")
local screen = require("@acnh/screen")
local tables = require("@acnh/tables")
local personal = require("./personal")

local EMPTY = 0xfffe
local COOKING = 2311512054 -- RecipeDataType of the kitchen's recipes, which are not offered
local MOST = 99 -- of one thing in a queue
local PER_FRAME = 4 -- crafts a frame: a long queue does not hold up the game
local LINES = 9 -- of the queue and the materials, as many as the panel has room for

-- The game's own: one of an item out of the pockets or the storage, the material store's count, a craft's stack size
local types = acnh.define({
    Pockets = { functions = { takeOne = "0x25774c0 bool(PlayerIndex* player, SaveItemName* item)" } },
    Storage = { functions = { takeOne = "0x257dbb0 bool(PlayerIndex* player, SaveItemName* item)" } },
    MaterialStore = { functions = { add = "0x257f470 void(PlayerIndex* player, SaveItemName* item, s32 count)" } },
    CraftUtil = {
        functions = {
            madeCount = "0x2526b24 u32(SaveItemName* product)",
            count = "0x269b044 void(PlayerIndex* player, SafeString* name, s32 count)",
        },
    },
})

local mine

local function itemName(id)
    local item = acnh.item(id)
    return item and item:name() or `item {id}`
end

-- What can be taken from, by item: how many
local function stock(me)
    local found = {}
    local function add(where, item, count)
        local id = item.UniqueID
        local of = found[id]
        if not of then
            of = { pockets = 0, storage = 0, store = 0 }
            found[id] = of
        end
        of[where] += count
    end
    local function slot(where, item)
        if item.UniqueID == EMPTY or mem.read("u8", item._address + 3) ~= 0 then
            return -- empty, or wrapped as a present
        end
        local accessor = item:accessor()
        add(where, item, if accessor:isStackable() then accessor:quantity() else 1)
    end
    for i, item in me:pockets() do
        if not types.Pockets.isEquipped(me.index, item, i - 1) then
            slot("pockets", item)
        end
    end
    local chest = me.other.ItemChest.ItemHolder
    local items = chest.Item
    for i = 0, math.min(chest.CurrentUseSize, 9000) - 1 do
        local item = items[i]
        if item.UniqueID ~= EMPTY then
            slot("storage", item)
        end
    end
    local store = me.other.ItemMaterial
    for i = 0, 31 do
        if store.Item[i].UniqueID ~= EMPTY and store.Count[i] > 0 then
            add("store", store.Item[i], store.Count[i])
        end
    end
    return found
end

local function total(of)
    return if of then of.pockets + of.storage + of.store else 0
end

-- The DIY recipes the player has learned
local function recipes(me)
    local learned = {}
    for _, row in tables.RecipeCraftParam do
        if type(row) ~= "table" or row.UniqueID > 0x7ff or row.RecipeDataType == COOKING or not me.other:hasLearned(row.UniqueID) then
            continue
        end
        local product = acnh.item(row.Item)
        if not product then
            continue
        end
        local materials = {}
        for i = 1, 6 do
            local id, amount = row[`Material{i}`], row[`Amount{i}`]
            if amount > 0 and acnh.item(id) then
                table.insert(materials, { id = id, amount = amount })
            end
        end
        if #materials > 0 then
            local accessor = product:accessor()
            local stacks = accessor:isStackable()
            table.insert(learned, {
                id = row.UniqueID,
                product = product.UniqueID,
                name = product:name(),
                icon = product:icon(),
                materials = materials,
                made = if stacks then math.max(types.CraftUtil.madeCount(product), 1) else 1,
                stack = if stacks then accessor:stackLimit() else 1,
                furniture = accessor:isFurniture(),
            })
        end
    end
    table.sort(learned, function(a, b)
        return a.name < b.name
    end)
    return learned
end

local state = { recipes = {}, stock = {}, queue = {}, order = {}, job = nil, asked = nil }

-- What the queue needs, by item, in the order it was asked for
local function needs()
    local sum, order = {}, {}
    for _, recipe in state.order do
        for _, material in recipe.materials do
            if not sum[material.id] then
                sum[material.id] = 0
                table.insert(order, material.id)
            end
            sum[material.id] += material.amount * state.queue[recipe]
        end
    end
    return sum, order
end

-- How many more of a recipe the materials are for, with what the rest of the queue takes
local function canMake(recipe)
    local sum = needs()
    local most = MOST
    for _, material in recipe.materials do
        local mineToo = if state.queue[recipe] then material.amount * state.queue[recipe] else 0
        local left = total(state.stock[material.id]) - (sum[material.id] or 0) + mineToo
        most = math.min(most, math.max(left // material.amount, 0))
    end
    return most
end

local function setQueue(recipe, count)
    local at = table.find(state.order, recipe)
    if count > 0 then
        state.queue[recipe] = count
        if not at then
            table.insert(state.order, recipe)
        end
    else
        state.queue[recipe] = nil
        if at then
            table.remove(state.order, at)
        end
    end
end

-- Why the queue cannot be made, nil when it can
local function whyNot(me)
    if #state.order == 0 then
        return "Nothing to make yet: choose a recipe first."
    end
    local sum, order = needs()
    for _, id in order do
        local have = total(state.stock[id])
        if have < sum[id] then
            return `{sum[id] - have} more {itemName(id)} needed.`
        end
    end
    local slots = 0
    for _, recipe in state.order do
        slots += math.ceil(state.queue[recipe] * recipe.made / recipe.stack)
    end
    local free = types.Storage.freeSlots(me.index)
    for _, item in me:pockets() do
        if item.UniqueID == EMPTY then
            free += 1
        end
    end
    if slots > free then
        return `There is room for {free} more things, this makes {slots}.`
    end
    return nil
end

-- One of an item from where there is one; false when none could be taken. The item is made here each time: what
-- acnh.item gives is gone after the frame, and the game takes as many as the item it is given says
local function takeOne(me, id, stockOf)
    if stockOf.pockets > 0 and types.Pockets.takeOne(me.index, acnh.item(id)) then
        stockOf.pockets -= 1
        return true
    elseif stockOf.storage > 0 and types.Storage.takeOne(me.index, acnh.item(id)) then
        stockOf.storage -= 1
        return true
    elseif stockOf.store > 0 then
        types.MaterialStore.add(me.index, acnh.item(id), -1)
        stockOf.store -= 1
        return true
    end
    return false
end

-- One craft. false with a reason when it could not be done: what was taken for it is given back
local function craft(me, recipe)
    local taken = {}
    local function giveBack()
        for id, count in taken do
            me:give(id, count)
        end
    end
    for _, material in recipe.materials do
        for _ = 1, material.amount do
            local of = state.stock[material.id]
            if not of or not takeOne(me, material.id, of) then
                giveBack()
                return false, `{itemName(material.id)} ran out.`
            end
            taken[material.id] = (taken[material.id] or 0) + 1
        end
    end
    local got = me:give(recipe.product, recipe.made)
    got += me:store(recipe.product, recipe.made - got)
    if got < recipe.made then
        print(`island_plus: crafting: only {got} of {recipe.made} {recipe.name} found room`)
        return false, "There is no more room."
    end
    local known = me.other.CraftingRecipeCollect
    personal.write(me.index, known._address, 0x1400, function()
        known.RecipeMadeBit[recipe.id] = true
        known.RecipeNewBit[recipe.id] = false
    end)
    -- what the game counts for the Nook Miles of a craft
    types.CraftUtil.count(me.index, "DIYItem", 1)
    if recipe.furniture then
        types.Achievements.add(me.index, "DIYFurniture", 1)
    end
    return true
end

local function finish(job, why)
    state.job = nil
    state.stock = stock(job.me)
    if why then
        screen.toast(`Stopped after {job.done}: {why}`, 5)
    else
        screen.toast(`Made {job.done} of {job.total}.`, 4)
    end
    if mine and mine.isOpen then
        mine:rebuild()
    end
end

local function work()
    local job = state.job
    if not job then
        return
    end
    for _ = 1, PER_FRAME do
        local recipe = state.order[1]
        if not recipe then
            return finish(job)
        end
        local ok, why = craft(job.me, recipe)
        if not ok then
            return finish(job, why)
        end
        job.done += 1
        setQueue(recipe, state.queue[recipe] - 1)
    end
end

local function start()
    if state.job then
        return
    end
    local me = acnh.me()
    state.stock = stock(me)
    local why = whyNot(me)
    if why then
        screen.toast(why, 5)
        return
    end
    local sum = 0
    for _, recipe in state.order do
        sum += state.queue[recipe]
    end
    state.job = { me = me, done = 0, total = sum }
end

local function ask(recipe)
    if state.job then
        return
    end
    local most = canMake(recipe)
    screen.prompt({ max = MOST, title = `How many? (materials for {most})`, unit = "x" }, function(count)
        if count then
            setQueue(recipe, count)
        end
    end)
end

local function lines(all)
    if #all > LINES then
        local more = #all - LINES + 1
        all = table.move(all, 1, LINES - 1, 1, {})
        table.insert(all, `... and {more} more`)
    end
    return table.concat(all, "\n")
end

local function build(root)
    root:rect({ width = 1920, height = 1080, color = { 0, 0, 0 }, alpha = 0.55 })
    local panel = root:panel({ width = 1700, height = 860, radius = 48, color = { 255, 250, 230 } })
    local ink = { 110, 90, 60 }
    panel:text("Craft many", { size = 56, y = 370, color = ink })

    local left = panel:group({ x = -400, y = -40 })
    local found = state.recipes
    if #found == 0 then
        left:text("No DIY recipes learned yet.", { size = 40, color = ink })
    else
        left:list({
            width = 800, height = 700, columns = 1, rowHeight = 100,
            count = function()
                return #found
            end,
            cell = function(cell, index)
                cell:panel({ width = 780, height = 92, radius = 24, color = { 243, 232, 205 } })
                cell:image({
                    x = -330, width = 80, height = 80,
                    texture = function()
                        return found[index()].icon or ""
                    end,
                })
                cell:text(function()
                    local recipe = found[index()]
                    local queued = state.queue[recipe]
                    return if queued then `{recipe.name}  x{queued}` else recipe.name
                end, { size = 36, x = -10, width = 520, align = "left", color = ink, room = 96 })
                cell:text(function()
                    return tostring(canMake(found[index()]))
                end, { size = 36, x = 330, width = 100, color = ink, room = 8 })
            end,
            onPress = function(index)
                ask(found[index])
            end,
        })
    end

    local right = panel:group({ x = 430, y = -40 })
    right:text(function()
        if state.job then
            return `Making... {state.job.done} of {state.job.total}`
        end
        return "To make"
    end, { size = 40, y = 340, color = ink, room = 40 })
    right:text(function()
        local all = {}
        for _, recipe in state.order do
            local count = state.queue[recipe]
            table.insert(all, `{count * recipe.made} x {recipe.name}`)
        end
        return if #all > 0 then lines(all) else "Press A on a recipe."
    end, { size = 32, y = 140, width = 760, color = ink, room = 512 })
    right:text("Materials (need / have)", { size = 36, y = -40, color = ink })
    right:text(function()
        local sum, order = needs()
        local all = {}
        for _, id in order do
            local have = total(state.stock[id])
            table.insert(all, `{itemName(id)}  {sum[id]} / {have}{if have < sum[id] then "  missing" else ""}`)
        end
        return lines(all)
    end, { size = 32, y = -210, width = 760, color = ink, room = 512 })
end

-- Over the list of recipes a screen gets no buttons and is drawn under the cards: it opens over the game, as soon as the
-- player is out of the list
local WAIT = 60 -- seconds it is waited for
local EVERY = 15 -- frames between two tries: each looks at all recipes and materials
local frames = 0

local function askOpen()
    if not state.job then
        state.asked = os.clock()
    end
end

local function openWhenFree()
    frames += 1
    if not state.asked or mine.isOpen or frames % EVERY ~= 0 then
        return
    end
    if os.clock() - state.asked > WAIT then
        state.asked = nil
        return
    end
    local me = acnh.me()
    state.recipes = recipes(me)
    state.stock = stock(me)
    state.queue, state.order = {}, {}
    mine:open() -- gives up by itself while the player is busy, and is asked again
end

return {
    title = "Crafting",
    settings = {
        { "crafting_many", true, name = "Craft many at once", info = "Minus at a workbench's recipe list, then leave the list" },
    },
    setup = function(ctx)
        local function on()
            return ctx.settings.crafting_many and ctx.active()
        end
        mine = screen.new({
            sounds = "MenuRecipe",
            keys = { x = { "Make all", start } },
            build = build,
            onOpen = function()
                state.asked = nil
            end,
        })
        game.onFrame(work)
        game.onFrame(openWhenFree)
        ui.pages.WorkCraftListPage.onBuilt(function(page)
            page:key("minus", function()
                return if on() then "Craft many, then Back" else ""
            end, function()
                if on() then
                    askOpen()
                end
            end)
        end)
    end,
}
