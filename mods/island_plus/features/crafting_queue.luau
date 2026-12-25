-- The queue of things to craft: what the queue needs, how many more of a recipe the materials are for, and how many
-- slots it takes. Nothing here asks the game.
local queue = {}

queue.MOST = 99 -- of one thing in a queue

-- A fresh, empty queue: the order the recipes were asked for, and the count of each recipe in it
function queue.new()
    return { order = {}, counts = {} }
end

-- How many of an item there are in all: the pockets, the storage, and the material store
function queue.total(of)
    return if of then of.pockets + of.storage + of.store else 0
end

-- What the queue needs, by item, in the order it was asked for
function queue.needs(q)
    local sum, order = {}, {}
    for _, recipe in q.order do
        for _, material in recipe.materials do
            if not sum[material.id] then
                sum[material.id] = 0
                table.insert(order, material.id)
            end
            sum[material.id] += material.amount * q.counts[recipe]
        end
    end
    return sum, order
end

-- How many more of a recipe the materials are for, with what the rest of the queue takes
function queue.canMake(q, stock, recipe)
    local sum = queue.needs(q)
    local most = queue.MOST
    for _, material in recipe.materials do
        local mineToo = if q.counts[recipe] then material.amount * q.counts[recipe] else 0
        local left = queue.total(stock[material.id]) - (sum[material.id] or 0) + mineToo
        most = math.min(most, math.max(left // material.amount, 0))
    end
    return most
end

-- Put a recipe in the queue, or take it out again when the count is not more than nothing
function queue.set(q, recipe, count)
    local at = table.find(q.order, recipe)
    if count > 0 then
        q.counts[recipe] = count
        if not at then
            table.insert(q.order, recipe)
        end
    else
        q.counts[recipe] = nil
        if at then
            table.remove(q.order, at)
        end
    end
end

-- How many things the queue makes, and how many slots they take: each craft's stack, rounded up
function queue.slots(q)
    local slots = 0
    for _, recipe in q.order do
        slots += math.ceil(q.counts[recipe] * recipe.made / recipe.stack)
    end
    return slots
end

-- The recipes to show, in the same order: when onlyCraftable, those that can still be made and always
-- those that are in the queue already, for they are there however little is left
function queue.shown(q, stock, recipes, onlyCraftable)
    local shown = {}
    for _, recipe in recipes do
        if not onlyCraftable or q.counts[recipe] or queue.canMake(q, stock, recipe) > 0 then
            table.insert(shown, recipe)
        end
    end
    return shown
end

-- How many crafts the queue asks for in all
function queue.count(q)
    local sum = 0
    for _, recipe in q.order do
        sum += q.counts[recipe]
    end
    return sum
end

return queue