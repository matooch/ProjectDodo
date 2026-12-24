-- Undo and redo, one step per batch, for the terrain and the decorating editor. Pure.
--
-- A step is { label, redo = function(), undo = function() }: each returns false (and why) when it could not be done, and then
-- the step stays where it was.
local history = {}
history.__index = history

function history.new(limit)
    return setmetatable({ limit = limit or 50, steps = {}, done = 0 }, history)
end

-- A step that was just done. What was undone before it is gone
function history.push(self, step)
    for i = #self.steps, self.done + 1, -1 do
        table.remove(self.steps, i)
    end
    table.insert(self.steps, step)
    if #self.steps > self.limit then
        table.remove(self.steps, 1)
    end
    self.done = #self.steps
end

function history.undo(self)
    local step = self.steps[self.done]
    if not step then
        return nil
    end
    local ok, why = step.undo()
    if ok == false then
        return nil, why
    end
    self.done -= 1
    return step
end

function history.redo(self)
    local step = self.steps[self.done + 1]
    if not step then
        return nil
    end
    local ok, why = step.redo()
    if ok == false then
        return nil, why
    end
    self.done += 1
    return step
end

-- To how it was after step `at` (0: before all of them). Stops at one that cannot be done
function history.jump(self, at)
    at = math.clamp(at, 0, #self.steps)
    while self.done ~= at do
        local step, why
        if self.done > at then
            step, why = self:undo()
        else
            step, why = self:redo()
        end
        if not step then
            return false, why
        end
    end
    return true
end

function history.clear(self)
    self.steps, self.done = {}, 0
end

return history
