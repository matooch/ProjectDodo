return {
    title = "homes",
    settings = {},
    setup = function(ctx)
        pcall(function() require("./dbg_homes")(ctx) end) -- TEMP
    end,
}
