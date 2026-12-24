-- Which cells of a map are selected: a set of cell numbers (1 to width * height, a row after another). Pure.
local select = {}
select.__index = select

function select.new(width, height)
    return setmetatable({ width = width, height = height, cells = {}, count = 0 }, select)
end

function select.index(self, x, z)
    if x < 0 or z < 0 or x >= self.width or z >= self.height then
        return nil
    end
    return z * self.width + x + 1
end
function select.at(self, i)
    return (i - 1) % self.width, (i - 1) // self.width
end

function select.has(self, i)
    return self.cells[i] == true
end

function select.put(self, i, on)
    on = on or nil
    if i and self.cells[i] ~= on then
        self.cells[i] = on
        self.count += if on then 1 else -1
    end
end

function select.clear(self)
    self.cells, self.count = {}, 0
end

function select.copy(self)
    local other = select.new(self.width, self.height)
    other.cells, other.count = table.clone(self.cells), self.count
    return other
end

-- Every cell between two corners
function select.rect(self, x1, z1, x2, z2, on)
    for z = math.max(math.min(z1, z2), 0), math.min(math.max(z1, z2), self.height - 1) do
        for x = math.max(math.min(x1, x2), 0), math.min(math.max(x1, x2), self.width - 1) do
            self:put(z * self.width + x + 1, on)
        end
    end
end

-- A round spot `size` cells across (1 is the cell alone)
function select.brush(self, x, z, size, on)
    local reach, middle = size / 2, if size % 2 == 0 then 0.5 else 0
    for dz = -(size // 2), size // 2 do
        for dx = -(size // 2), size // 2 do
            if (dx + middle) ^ 2 + (dz + middle) ^ 2 <= reach * reach + 0.3 then
                self:put(self:index(x + dx, z + dz), on)
            end
        end
    end
end

-- A brush drawn from one cell to another, without gaps
function select.line(self, x1, z1, x2, z2, size, on)
    local steps = math.max(math.abs(x2 - x1), math.abs(z2 - z1), 1)
    for step = 0, steps do
        self:brush(math.round(x1 + (x2 - x1) * step / steps), math.round(z1 + (z2 - z1) * step / steps), size, on)
    end
end

-- The cells joined to one that are alike: same(i)
function select.fill(self, x, z, same, on)
    local first = self:index(x, z)
    if not first or not same(first) then
        return
    end
    local queue, seen = { first }, { [first] = true }
    while #queue > 0 do
        local i = table.remove(queue)
        self:put(i, on)
        local cx, cz = self:at(i)
        for _, way in { { 0, -1 }, { 1, 0 }, { 0, 1 }, { -1, 0 } } do
            local n = self:index(cx + way[1], cz + way[2])
            if n and not seen[n] and same(n) then
                seen[n] = true
                table.insert(queue, n)
            end
        end
    end
end

-- The corners of what is selected, nil when nothing is
function select.bounds(self)
    local minX, minZ, maxX, maxZ = math.huge, math.huge, -1, -1
    for i in self.cells do
        local x, z = self:at(i)
        minX, minZ, maxX, maxZ = math.min(minX, x), math.min(minZ, z), math.max(maxX, x), math.max(maxZ, z)
    end
    if maxX < 0 then
        return nil
    end
    return minX, minZ, maxX, maxZ
end

-- Its cells in order
function select.list(self)
    local all = {}
    for i in self.cells do
        table.insert(all, i)
    end
    table.sort(all)
    return all
end

return select
