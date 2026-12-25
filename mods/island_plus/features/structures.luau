-- More bridges and inclines (brief O3): the resident's office stops at 8 (10 with the licence) of each; here the limit is
-- the player's. All structures of an island share 47 entries in the save, so a crossing is also refused when the entries
-- left are the ones that houses, shops and a move still need.
local acnh = require("@acnh")
local screen = require("@acnh/screen")
local construction = require("./construction")
local rules = require("./structures_rules")

local GAME_LIMITS = { [8] = true, [10] = true } -- what the office asks for; other numbers are other questions
local FULL = 0

-- Entries that buildings still to come need
local function kept()
    return rules.kept(construction.list(), construction.BRIDGE, construction.SLOPE)
end

return {
    title = "Bridges and inclines",
    settings = {
        { "structures_more", true, name = "More bridges and inclines", info = "The office takes orders beyond its 8 or 10" },
        { "structures_bridges", 15, name = "Most bridges", min = 8, max = 30 },
        { "structures_slopes", 15, name = "Most inclines", min = 8, max = 30 },
        { "structures_keep", true, name = "Keep room for buildings",
            info = "All buildings, bridges and inclines share 47 places; keeps those for villagers' houses, shops and moves" },
    },
    setup = function(ctx)
        local settings = ctx.settings
        local function raise(query, limit)
            query.ask:replace(function(original, self, place)
                local asked = self:get("Num")
                if not GAME_LIMITS[asked] or not settings.structures_more or not ctx.active() then
                    return original(self, place)
                end
                local free, bridges = construction.room(construction.BRIDGE)
                local _, slopes = construction.room(construction.SLOPE)
                local left = math.max(free - if settings.structures_keep then kept() else 0, 0)
                screen.toast(`Bridges {bridges} of {settings.structures_bridges}, inclines {slopes} of {
                    settings.structures_slopes}. Places left: {left}`, 5)
                if left == 0 then
                    return FULL
                end
                self:set("Num", settings[limit])
                local result = original(self, place)
                self:set("Num", asked)
                return result
            end)
        end
        raise(acnh.queries.BridgeNum, "structures_bridges")
        raise(acnh.queries.SlopeNum, "structures_slopes")
    end,
}
