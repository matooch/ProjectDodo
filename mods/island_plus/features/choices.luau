-- One more line in a question of the game's ("Put something away. / Get something out. / Never mind."), before its last.
--   choices.add(file, label, text, chosen)
--     file, label: the message the answers are in and the first answer's label there, e.g. "FTR_Storeroom", "011_a"
--     text():      what the line says (up to 63 letters), nil: no line now
--     chosen():    called in the frame after it was; the game goes on as if the last answer had been given
-- The game asks for up to seven answers in one window; each has its place in the talk whether it is used or not.
local acnh = require("@acnh")
local types = acnh.define({
    TalkAnswer = {
        size = 0x180,
        fields = {
            file = "0x4c char[32]", label = "0xa4 char[32]", text = "0xe8 u16[64]",
            index = "0x168 s32", color = "0x170 s32", isLast = "0x174 u8",
        },
    },
    TalkAnswers = {
        fields = { list = "0x8 TalkAnswer[7]", count = "0xa88 s32", cancel = "0xa8c s32", state = "0x22e8 s32" },
        functions = {
            begin = "0x1b056a0 void(TalkAnswers* answers)", -- hands the texts to the window
            result = "0x1b05a7c s32(TalkAnswers* answers)", -- the answer given: its place in the list
        },
    },
})

local ANSWERS = 7
local LETTERS = 64
local choices = {}
local added = {}
local shown -- { answers' address, place, one }
local toCall

function choices.add(file, label, text, chosen)
    table.insert(added, { file = file, label = label, text = text, chosen = chosen })
end

local function nameAt(address)
    local out = {}
    for i = 0, 31 do
        local c = mem.read("u8", address + i)
        if c == 0 then
            break
        end
        table.insert(out, string.char(c))
    end
    return table.concat(out)
end

-- What an answer says and is, not the rest of it: that points into itself
local function copy(from, to)
    for _, part in { { 0x4c, 0x20 }, { 0xa4, 0x20 }, { 0xe8, 0x80 }, { 0x170, 8 } } do
        for i = part[1], part[1] + part[2] - 4, 4 do
            mem.write("u32", to._address + i, mem.read("u32", from._address + i))
        end
    end
end

local function write(answer, text)
    local at = answer._address + 0xe8
    local n = 0
    for _, code in utf8.codes(text) do
        if n == LETTERS - 1 then
            break
        end
        mem.write("u16", at + 2 * n, code)
        n += 1
    end
    mem.write("u16", at + 2 * n, 0)
end

types.TalkAnswers.begin:before(function(answers)
    if answers.state ~= 0 then
        return
    end
    shown = nil
    local count = answers.count
    if count < 2 or count >= ANSWERS then
        return
    end
    local first = answers.list[0]._address
    local file, label = nameAt(first + 0x4c), nameAt(first + 0xa4)
    for _, one in added do
        local text = if one.file == file and one.label == label then one.text() else nil
        if text then
            local place = count - 1
            copy(answers.list[place], answers.list[count])
            copy(answers.list[0], answers.list[place])
            write(answers.list[place], text)
            answers.list[place].index, answers.list[count].index = place, count
            answers.count = count + 1
            if answers.cancel >= place then
                answers.cancel += 1
            end
            shown = { at = answers._address, place = place, one = one }
            return
        end
    end
end)

types.TalkAnswers.result:replace(function(original, answers)
    local given = original(answers)
    if not shown or shown.at ~= answers._address or given < shown.place then
        return given
    end
    -- Asked more than once for the same answer. With none given yet it is the count: past the last also without this
    if given == shown.place and not shown.isChosen then
        shown.isChosen = true
        toCall = shown.one.chosen
    end
    return if given == shown.place then given else given - 1
end)

game.onFrame(function()
    if toCall then
        local f = toCall
        toCall = nil
        f()
    end
end)

return choices
