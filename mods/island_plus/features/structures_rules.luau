-- The entries of the save that the buildings still to come need, from the island's structures as they stand. Nothing here
-- asks the game: the entries come from construction.list() and the two kinds of crossing from it too.
--
-- All 47 entries are shared. An entry whose id is one of the villagers' houses takes one of the ten kept for them, a tent or
-- a house alike; one above those ids that is not a bridge or an incline is one of the seven kept for the shops and the rest;
-- a crossing takes none of the kept ones. One entry more is kept for a building that is moving.
local rules = {}

local VILLAGERS = { 9, 18 } -- the ids of the villagers' houses
local FACILITIES = 7 -- shop, tailor, museum, office, airport, campsite, hotel; the tents before them take the same entries
local MOVE = 1 -- a building that moves has two entries until it is done

-- How many entries later buildings still need
function rules.kept(entries, bridge, slope)
    local villagers, facilities = 0, 0
    for _, one in entries do
        if one.id >= VILLAGERS[1] and one.id <= VILLAGERS[2] then
            villagers += 1
        elseif one.id > VILLAGERS[2] and one.kind ~= bridge and one.kind ~= slope then
            facilities += 1
        end
    end
    return VILLAGERS[2] - VILLAGERS[1] + 1 - villagers + math.max(FACILITIES - facilities, 0) + MOVE
end

return rules