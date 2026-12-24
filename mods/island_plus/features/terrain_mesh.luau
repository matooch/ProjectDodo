-- Few rectangles for many cells of the same color, to draw a map with. Pure.
local mesh = {}

-- of: a color's number for each cell of a map `width` wide (nil: nothing there). Rectangles { x, z, width, height, color }
-- of its part from x, z on, `across` by `down`
function mesh.make(of, width, x, z, across, down)
    local taken, made = {}, {}
    for cz = z, z + down - 1 do
        for cx = x, x + across - 1 do
            local i = cz * width + cx + 1
            local color = of[i]
            if color and not taken[i] then
                local right = 1
                while cx + right < x + across and of[i + right] == color and not taken[i + right] do
                    right += 1
                end
                local low = 1
                while cz + low < z + down do
                    local row, same = i + low * width, true
                    for n = 0, right - 1 do
                        if of[row + n] ~= color or taken[row + n] then
                            same = false
                            break
                        end
                    end
                    if not same then
                        break
                    end
                    low += 1
                end
                for dz = 0, low - 1 do
                    for n = 0, right - 1 do
                        taken[i + dz * width + n] = true
                    end
                end
                table.insert(made, { cx, cz, right, low, color })
            end
        end
    end
    return made
end

-- As layers: each color is drawn over all those with a lower number, so that a hole in a large one costs nothing.
-- order: the colors' numbers, from the lowest layer up. Cells above a layer count as its own while it is made
function mesh.layers(of, width, x, z, across, down, order)
    local rank, all = {}, {}
    for n, color in order do
        rank[color] = n
    end
    for n, color in order do
        local part = {}
        for cz = z, z + down - 1 do
            for i = cz * width + x + 1, cz * width + x + across do
                if of[i] and rank[of[i]] >= n then
                    part[i] = color
                end
            end
        end
        for _, one in mesh.make(part, width, x, z, across, down) do
            table.insert(all, one)
        end
    end
    return all
end

return mesh
