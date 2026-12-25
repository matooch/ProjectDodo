-- Unbreakable tools (brief S3): using a tool no longer wears it.
--
-- The game keeps a tool's wear in the item (10 bits, up to 999) and adds to it in one place, ItemAccessor.addDamage
-- (3.0.3, called from the player's actions only). Adding 0 keeps the tool as it is, and everything else as it was.
local acnh = require("@acnh")

local types = acnh.define({
    ItemAccessor = { methods = { addDamage = "0x19e4c0c bool(u32 amount)" } },
})

return {
    title = "Tools",
    settings = {
        { "tools_unbreakable", true, name = "Unbreakable tools", info = "Using a tool does not wear it. Also golden tools." },
    },
    setup = function(ctx)
        types.ItemAccessor.addDamage:replace(function(original, item, amount)
            if ctx.settings.tools_unbreakable and ctx.active() then
                amount = 0
            end
            return original(item, amount)
        end)
    end,
}
