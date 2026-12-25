-- Where the first part of a catch's message ends: "Yes! I caught a sea bass! No, wait..." keeps what it is, not the joke.
-- Without the game: tests/fish_text_test.luau.
local START_TAG, END_TAG = 0xe, 0xf -- of the message format: 0xe group type size, then size bytes; 0xf group type
local LETTERS = 15 -- of the shortest "I caught a ray!": a shorter sentence comes before the one that says it
local ENDINGS = { [0x21] = true, [0x2e] = true, [0x3f] = true, [0x3002] = true, [0xff01] = true, [0xff1f] = true } -- ! . ? 。 ！ ？
local SPACES = { [0x20] = true, [0xa] = true, [0x3000] = true }

-- unit(i) is the message's UTF-16 unit i (from 0), 0 at its end. The unit to end it at, or nil to leave it whole. What parts
-- two sentences is a space, or only a tag, which begins a new page: neither is kept.
return function(unit, capacity)
    local at, letters = 0, 0
    local ended -- where the sentence did, until the next begins
    while at < capacity do
        local u = unit(at)
        if u == 0 then
            return nil
        elseif u == START_TAG then
            at += 4 + unit(at + 3) // 2
        elseif u == END_TAG then
            at += 3
        else
            if ENDINGS[u] then
                ended, letters = at + 1, letters + 1
            elseif ended and (at > ended or SPACES[u]) then
                if letters >= LETTERS then
                    return ended
                end
                ended, letters = nil, if SPACES[u] then 0 else 1
            else
                ended, letters = nil, letters + 1
            end
            at += 1
        end
    end
    return nil
end
