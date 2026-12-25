-- The places an island's structures still keep for the buildings to come, on made-up lists:
-- luau mods/island_plus/tests/structures_test.luau
local rules = require("../features/structures_rules")

-- The kinds of a bridge and an incline, as construction gives them; a house or a shop has any other kind
local BRIDGE, SLOPE, PLAIN = 0x1a, 0x1b, 0x1
local VILLAGERS = { 9, 18 } -- the ids of the villagers' houses
local FACILITIES = 7 -- shop, tailor, museum, office, airport, campsite, hotel

-- An entry of the list, as construction.list() gives it: only the id and the kind are asked for here
local function entry(id, kind)
    return { id = id, kind = kind or PLAIN }
end
local function kept(entries)
    return rules.kept(entries, BRIDGE, SLOPE)
end

-- An empty island: all ten houses, all seven shops and the one of a move are still to come
assert(kept({}) == 18)

-- An early island with tents: three tents up, one shop, and a bridge over the river
do
    local tents, shop = { entry(9), entry(10), entry(11) }, entry(19)
    assert(kept(tents) == 10 - 3 + FACILITIES + 1, "the tents were not counted as houses")
    assert(kept({ shop }) == 10 + FACILITIES - 1 + 1)
    assert(kept({ entry(26, BRIDGE) }) == 18, "a bridge was counted as a shop")
    local early = { tents[1], tents[2], tents[3], shop, entry(26, BRIDGE), entry(27, SLOPE) }
    assert(kept(early) == 7 + 6 + 1 and kept(early) >= 0)
end

-- A full island: every house, every shop, and crossings that keep nothing
do
    local houses, shops = {}, {}
    for id = VILLAGERS[1], VILLAGERS[2] do
        table.insert(houses, entry(id))
    end
    for n = 1, FACILITIES do
        table.insert(shops, entry(VILLAGERS[2] + n))
    end
    local full = {}
    for _, one in shops do
        table.insert(full, one)
    end
    for _, one in houses do
        table.insert(full, one)
    end
    assert(kept(full) == 1, "a full island keeps more than the entry of a move")
    table.insert(full, entry(26, BRIDGE))
    table.insert(full, entry(27, SLOPE))
    assert(kept(full) == 1 and kept(full) >= 0, "a crossing was counted as a shop")
    -- One shop more than the seven: the seventh was the last, so the number falls no further
    local eighth = table.clone(shops)
    table.insert(eighth, entry(30))
    assert(kept(eighth) == 10 + 1, "an eighth shop was counted")
end

-- More than ten houses in the list: the extra ones take nothing from the shops that are still to come
do
    local many = {}
    for id = VILLAGERS[1], VILLAGERS[2] do
        table.insert(many, entry(id))
    end
    table.insert(many, entry(17)) -- a plot counted twice, as a move in the making can leave it
    table.insert(many, entry(18))
    assert(#many == 12 and kept(many) == 10 - 12 + FACILITIES + 1 and kept(many) >= 0)
end

-- Never a place taken away: however the list is filled, tents and houses and shops alike, the number stays at none or above
do
    for villagers = 0, 10 do
        for facilities = 0, 9 do
            local entries = {}
            for n = 1, villagers do
                table.insert(entries, entry(VILLAGERS[1] + n - 1))
            end
            for n = 1, facilities do
                table.insert(entries, entry(VILLAGERS[2] + n))
            end
            table.insert(entries, entry(26, BRIDGE))
            local left = kept(entries)
            assert(left >= 0, "a number below none, with " .. villagers .. " houses and " .. facilities .. " shops")
            assert(left == 10 - villagers + math.max(FACILITIES - facilities, 0) + 1)
        end
    end
end

print("structures: all good")