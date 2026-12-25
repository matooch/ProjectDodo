-- The crafting queue's sums, on made-up recipes: luau mods/island_plus/tests/crafting_test.luau
local q = require("../features/crafting_queue")

local wood, iron, leaf = 10, 20, 30

-- A recipe: its materials, how many of the product one craft makes, and how many fit in a stack
local function recipe(id, materials, made, stack)
    return { id = id, materials = materials, made = made or 1, stack = stack or 1 }
end
local function stockOf(pockets, storage, store)
    return { pockets = pockets or 0, storage = storage or 0, store = store or 0 }
end

-- The total of an item is the pockets, the storage and the material store together
do
    assert(q.total(stockOf(2, 3, 4)) == 9)
    assert(q.total(stockOf()) == 0)
    assert(q.total(nil) == 0)
end

-- Several recipes share a material: the queue needs the sum of them all, in the order it was asked for
do
    local a = recipe(1, { { id = wood, amount = 2 } })
    local b = recipe(2, { { id = wood, amount = 3 }, { id = iron, amount = 1 } })
    local queue = q.new()
    q.set(queue, b, 1)
    q.set(queue, a, 2)
    assert(queue.order[1] == b and queue.order[2] == a)
    local sum, order = q.needs(queue)
    assert(#order == 2 and order[1] == wood and order[2] == iron)
    assert(sum[wood] == 3 + 2 * 2 and sum[iron] == 1)
    assert(q.count(queue) == 3)
end

-- Setting the queue: a recipe joins at the end, its count can be changed where it stands, and zero takes it out
do
    local a = recipe(1, { { id = wood, amount = 1 } })
    local b = recipe(2, { { id = iron, amount = 1 } })
    local queue = q.new()
    q.set(queue, a, 1)
    q.set(queue, b, 2)
    q.set(queue, a, 3)
    assert(#queue.order == 2 and queue.order[1] == a and queue.order[2] == b and queue.counts[a] == 3)
    q.set(queue, b, 0)
    assert(#queue.order == 1 and queue.order[1] == a and queue.counts[b] == nil)
    q.set(queue, a, 0)
    assert(#queue.order == 0 and queue.counts[a] == nil)
    local sum, order = q.needs(queue)
    assert(next(sum) == nil and #order == 0)
end

-- A recipe that makes several at once, and stacks: the slots each craft takes, rounded up per stack
do
    local many = recipe(1, { { id = wood, amount = 1 } }, 3, 10) -- one craft gives three, and ten fit in a stack
    local one = recipe(2, { { id = wood, amount = 1 } }) -- one at a time, and not stacked: a slot each
    local queue = q.new()
    q.set(queue, many, 4) -- twelve things, two stacks
    q.set(queue, one, 5)
    assert(q.slots(queue) == 2 + 5)
    q.set(queue, many, 3) -- nine things, one stack
    assert(q.slots(queue) == 1 + 5)
    q.set(queue, one, 30)
    assert(q.slots(queue) == 1 + 30)
end

-- A missing material: no more of that recipe can be made
do
    local a = recipe(1, { { id = wood, amount = 2 }, { id = iron, amount = 1 } })
    local queue = q.new()
    q.set(queue, a, 1)
    assert(q.canMake(queue, { [wood] = stockOf(5), [iron] = stockOf(0) }, a) == 0)
end

-- What is already in the queue is not missing: its materials are given back when asking for more
do
    local a = recipe(1, { { id = wood, amount = 2 } })
    local queue = q.new()
    q.set(queue, a, 2)
    local stock = { [wood] = stockOf(4) }
    assert(q.canMake(queue, stock, a) == 2) -- the two in the queue take the four there are
    stock[wood] = stockOf(5)
    assert(q.canMake(queue, stock, a) == 2) -- one more would take two, and one is left over
    stock[wood] = stockOf(6)
    assert(q.canMake(queue, stock, a) == 3) -- six wood, two at a craft, is room for three in all
    stock[wood] = stockOf(1)
    assert(q.canMake(queue, stock, a) == 0) -- not enough for one craft
end

-- Nothing in the queue: nothing is needed, no slot is taken, and any recipe is asked for what the stock is for
do
    local queue = q.new()
    local sum, order = q.needs(queue)
    assert(next(sum) == nil and #order == 0)
    assert(q.slots(queue) == 0 and q.count(queue) == 0)
    local stock = { [wood] = stockOf(2, 3, 4) }
    assert(q.canMake(queue, stock, recipe(1, { { id = wood, amount = 2 } })) == 4) -- nine wood, two at a craft
end

-- The most of one thing: ninety-nine, however many materials there are
do
    local a = recipe(1, { { id = wood, amount = 2 }, { id = leaf, amount = 1 } })
    local queue = q.new()
    local stock = { [wood] = stockOf(1000), [leaf] = stockOf(0, 0, 1000) }
    assert(q.MOST == 99 and q.canMake(queue, stock, a) == q.MOST)
end

-- The recipes to show: all of them, or only those that can still be made
do
    local a = recipe(1, { { id = wood, amount = 1 } })
    local b = recipe(2, { { id = iron, amount = 1 } })
    local c = recipe(3, { { id = wood, amount = 1 }, { id = leaf, amount = 1 } })
    local all = { a, b, c }
    local queue = q.new()
    local stock = { [wood] = stockOf(2), [iron] = stockOf(0), [leaf] = stockOf(1) }
    local shown = q.shown(queue, stock, all, false)
    assert(#shown == 3 and shown[1] == a and shown[2] == b and shown[3] == c)
    shown = q.shown(queue, stock, all, true)
    assert(#shown == 2 and shown[1] == a and shown[2] == c) -- b wants iron, and there is none
    q.set(queue, b, 1) -- b is in the queue, so it stays however little is left
    shown = q.shown(queue, stock, all, true)
    assert(#shown == 3 and shown[2] == b) -- and they stay in the same order
    stock[wood] = stockOf(0) -- a and c want wood, and there is none now
    shown = q.shown(queue, stock, all, true)
    assert(#shown == 1 and shown[1] == b)
end

print("crafting queue: all good")