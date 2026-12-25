-- The hand while decorating a room: how fast the stick moves it. The game adds a step to its place on every frame, made for
-- 30 of them a second, and the 120 fps patch leaves that alone: at 120 it was four times too fast. Here the step goes by time.
local acnh = require("@acnh")
local types = acnh.define({
    RoomCursor = {
        fields = { x = "0xa3c f32", height = "0xa40 f32", z = "0xa44 f32" }, -- of a FtrEditLayout
        functions = { move = "0x13ce120 void(RoomCursor* layout)" },
    },
})

local GAME_RATE = 30
local LONGEST = 1 / GAME_RATE -- a hitch is not a leap

return {
    title = "Decorating indoors",
    settings = {
        { "room_cursor_speed", 100, name = "Cursor speed",
            info = "In percent, while decorating a room. 100 is the console's", min = 20, max = 300, step = 10 },
    },
    setup = function(ctx)
        local last = 0
        types.RoomCursor.move:replace(function(original, layout)
            local x, z = layout.x, layout.z
            original(layout)
            local now = os.clock()
            local passed = math.clamp(now - last, 0, LONGEST)
            last = now
            if not ctx.active() then
                return
            end
            local by = passed * GAME_RATE * ctx.settings.room_cursor_speed / 100
            layout.x, layout.z = x + (layout.x - x) * by, z + (layout.z - z) * by
        end)
    end,
}
