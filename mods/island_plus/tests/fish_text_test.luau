-- luau mods/island_plus/tests/fish_text_test.luau
local endOf = require("../features/fish_text")

-- A text as units; {n, ...} stands for those units themselves
local function units(...)
    local all = {}
    for _, part in { ... } do
        if type(part) == "table" then
            table.move(part, 1, #part, #all + 1, all)
        else
            for _, code in utf8.codes(part) do
                table.insert(all, code)
            end
        end
    end
    return all
end

local function kept(...)
    local all = units(...)
    local to = endOf(function(i)
        return all[i + 1] or 0
    end, 512)
    return to or "all"
end

local COLOR, PAUSE, CLOSE = { 0xe, 0, 3, 2, 0x2e21 }, { 0xe, 1, 0, 0 }, { 0xf, 0, 3 } -- the first carries "!." as data

local ONE = "I caught a test fish!"
assert(kept(ONE) == "all")
assert(kept(ONE, " Something funny.") == #ONE)
assert(kept(ONE, "\nSomething funny.") == #ONE)
assert(kept("Yes! ", ONE, " Funny.") == 5 + #ONE)
assert(kept("Whoa! Yes! ", ONE, "\nFunny! Very.") == 11 + #ONE)
assert(kept("I caught a ", COLOR, "test fish", CLOSE, "!", PAUSE, " Funny.") == 11 + 5 + 9 + 3 + 1)
assert(kept(COLOR, "Yes!", PAUSE, "I caught a ", COLOR, "test fish", CLOSE, "!", PAUSE, "Funny!") == 5 + 4 + 4 + 11 + 5 + 9 + 3 + 1)
assert(kept("Yes!", PAUSE, ONE) == "all")
assert(kept("I caught a test fish... No, wait!") == #"I caught a test fish...")
assert(kept("") == "all")
print("fish text: all good")
