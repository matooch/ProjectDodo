-- The decorating editor's rules, on made-up things: luau mods/island_plus/tests/decorating_test.luau
local edit = require("../features/decorating_edit")
local select = require("../features/terrain_select")

local W, H = 30, 20
local ONE = { [0] = { 0, 0, 1, 1 }, { 0, 0, 1, 1 }, { 0, 0, 1, 1 }, { 0, 0, 1, 1 } }
local LONG = { [0] = { 0, 0, 3, 1 }, { 0, 0, 1, 3 }, { 0, 0, 3, 1 }, { 0, 0, 1, 3 } } -- a bench of two cells
local ODD = { [0] = { -2, 0, 3, 1 }, { 0, -2, 1, 3 }, { -2, 0, 3, 1 }, { 0, -2, 1, 3 } } -- its own cell is in its middle
local SMALL = { [0] = { 0, 0, 0, 0 }, { 0, 0, 0, 0 }, { 0, 0, 0, 0 }, { 0, 0, 0, 0 } }

local function thing(x, z, areas, layer, dir, turns)
    return { x = x, z = z, areas = areas, layer = layer or 0, dir = dir or 0, turns = turns ~= false }
end
local function any()
    return true
end
local function same(a, b, what)
    assert(#a == #b, what)
    for n, one in a do
        for _, key in { "x", "z", "layer", "dir" } do
            assert(one[key] == b[n][key], `{what}: {key} of {n} is {b[n][key]}, not {one[key]}`)
        end
    end
end
local function world(things)
    local level = {}
    for i = 1, W * H do
        level[i] = 0
    end
    return { width = W, height = H, things = things, level = level, blocked = {} }
end

-- what a selection takes: all of a thing it touches, with what stands on it, and nothing beside
local bench, vase, stool, lamp = thing(4, 4, LONG), thing(7, 5, SMALL, 1), thing(10, 4, ONE), thing(10, 4, SMALL, 1)
local all = { bench, vase, stool, lamp }
local selection = select.new(W, H)
selection:put(selection:index(2, 2), true)
local found = edit.find(all, selection, any)
assert(#found == 2 and found[1] == bench and found[2] == vase, "the bench and its vase")
assert(#edit.find(all, selection, function(one) return one ~= bench end) == 0, "only what is wanted")

-- four quarters are none, a quarter and one back too, whatever the space; things stay on whole cells and on their base
for _, group in { all, { thing(-3, 7, ODD), thing(6, 6, ODD, 0, 1), thing(1, 1, ONE, 0, 0, false) } } do
    local turned = group
    for _ = 1, 4 do
        turned = edit.turned(turned, true)
    end
    same(group, turned, "four quarters")
    same(group, edit.turned(edit.turned(group, true), false), "there and back")
end
local quarter = edit.turned(all, true)
local x1, z1, x2, z2 = edit.rect(quarter[1])
assert(x2 - x1 == 1 and z2 - z1 == 3 and x1 % 2 == 0 and z1 % 2 == 0, "a turned bench is on whole cells")
assert(quarter[1].dir == edit.CLOCKWISE % 4, "it faces another way")
local fixed = edit.turned({ thing(4, 4, ONE, 0, 0, false) }, true)[1]
assert(fixed.dir == 0, "what cannot turn does not")

-- each on its own spot
local each = edit.turnedEach(all, true)
assert(#each == 4, "nothing is lost")
local ex, ez = edit.rect(each[1])
assert(ex == 4 and ez == 4 and each[1].dir == edit.CLOCKWISE % 4, "the bench stays at its corner")
assert(edit.fits(world(all), all, each), "tops stay on what they are on")

-- fitting
local place = world(all)
assert(edit.fits(place, all, all), "where it was")
assert(edit.fits(place, all, edit.moved(all, 2, 0)), "over its own old place")
local ok, why, bad = edit.fits(place, {}, all)
assert(not ok and why == "Something is in the way" and bad[bench], "a copy on itself")
assert(edit.fits(place, {}, edit.moved(all, 0, 8)), "a copy beside")
assert(not edit.fits(place, all, edit.moved(all, -6, 0)), "past the edge")
place.level[8 * W + 3 + 1] = 1
ok, why, bad = edit.fits(place, {}, edit.moved(all, 0, 12))
assert(not ok and why == "The ground is not even here" and bad and #all == 4, "a bench over a cliff")
place.blocked[8 * W + 5 + 1] = "Water"
ok, why = edit.fits(place, {}, { thing(10, 16, ONE) })
assert(not ok and why == "Water", "in the river")
ok, why = edit.fits(place, {}, { thing(20, 20, SMALL, 1) })
assert(not ok and why == "It has nothing to stand on", "in the air")
ok = edit.fits(place, {}, { thing(20, 20, ONE), thing(21, 21, ONE) })
assert(not ok, "two of a group in one place")

-- what a copy costs: every piece's price added, and what is missing of it
local function priced(id, name)
    local one = thing(0, 0, ONE)
    one.id, one.name = id, name
    return one
end
local LISTED = { [11] = 1200, [12] = 800 }
local function priceOf(id)
    return LISTED[id]
end
local bench2, lamp = priced(11, "A bench"), priced(12, "A lamp")
local total, missing = edit.cost({ bench2, lamp }, priceOf, 1500)
assert(total == 2000 and missing == 500, `2000 with 500 missing, not {total} with {missing}`)
total, missing = edit.cost({ bench2, lamp }, priceOf, 2000)
assert(total == 2000 and missing == 0, "just enough")
total, missing = edit.cost({}, priceOf, 0)
assert(total == 0 and missing == 0, "nothing to copy")
total, missing = edit.cost({ bench2, priced(13, "A stool") }, priceOf, 0)
assert(total == nil and missing == "A stool", `no price for a stool, not {missing}`)

-- many at random: turned and moved groups never lose their places among themselves
math.randomseed(7)
for _ = 1, 300 do
    local things = {}
    for _ = 1, 25 do
        local one = thing(math.random(0, W - 3) * 2, math.random(0, H - 3) * 2, ({ ONE, LONG, ODD })[math.random(1, 3)], 0, math.random(0, 3))
        if edit.fits(world(things), {}, { one }) then
            table.insert(things, one)
        end
    end
    local wide = { width = 90, height = 90, things = {}, level = {}, blocked = {} }
    for i = 1, 90 * 90 do
        wide.level[i] = 0
    end
    local turned = things
    for _ = 1, math.random(1, 3) do
        turned = edit.turned(turned, math.random() < 0.5)
    end
    assert(edit.fits(wide, {}, edit.moved(turned, 90, 90)), "a turned group fits itself")
end
print("decorating: all good")
