-- A map from above to edit on, for the terrain and the decorating editor: cells of a grid with a cursor, a selection (box, brush
-- or what is alike) and what is about to be put down. What the cells are and what is done to them is the editor's.
--
-- map.open(options):
--   title, width, height          the grid
--   area = { x, z, across, down } the part of it that shows
--   zooms = { 14, 28 }            the size of a cell in each view; the first shows all of the area
--   colors = { key -> color }     colorOf(i): a cell's key; both asked again after redraw()
--   dotOf(i)                      a color's key for a dot in the cell, or nil (not in the first view)
--   shapes(x, z, across, down)    rectangles over those cells, of any size: { { x, z, across, down, color's key } } (also there)
--   alike(i, j)                   whether two cells are one patch for "Same"
--   about(i)                      lines for the side panel, for the cell under the cursor
--   actions()                     { { text, f, enabled }... } of the menu
--   history                       terrain_history's; onMove() after an undo or redo
--   canClose()                    false while it must not
--   live = { first, cell, level(i) }   there is also the island itself, seen from above, and it comes first: where the grid begins
--                                 and how large a cell is on the island, and how high the ground is
--   plain                         only A, ZL and B: nothing to undo, turn or brush (choosing a place)
local acnh = require("@acnh")
local screen = require("@acnh/screen")
local select = require("./terrain_select")
local mesh = require("./terrain_mesh")
local live = require("./terrain_live")
local phone = require("@acnh/phone")

local map = {}
map.__index = map

local PANE_WIDTH, PANE_HEIGHT, PANE_X, PANE_Y = 1120, 896, -330, 30
local SIDE_X, SIDE_WIDTH = 590, 600
local BASE, MARKS, SHADES = 700, 500, 500 -- rectangles there are room for: the ground, the selection, dots and what is put down
local INK, PAPER, WHITE = { 90, 74, 58 }, { 255, 250, 230 }, { 255, 255, 255 }
local MODES = { "Box", "Brush", "Same" }
local BRUSHES = { 1, 2, 3, 5, 9 }
local FIRST_WAIT, NEXT_WAIT = 0.25, 0.045 -- seconds until a held direction moves again

local LIVE_SIZES = { 1, 1.35 } -- how much the camera sees, in the views of the island itself
local LIVE_ACROSS, LIVE_DOWN = { 21, 29 }, { 17, 24 } -- cells of it that are marked, about what is seen

-- In the views of the island itself, which come after those of the map: which one of them, or nil
local function liveView(self)
    return self.options.live and self.zoom > #self.options.zooms and self.zoom - #self.options.zooms or nil
end

local function look(self)
    local at, size = self.options.live, LIVE_SIZES[liveView(self)]
    -- the cursor is in the middle of what the side panel leaves
    live.look((self.x + at.first + 0.5) * at.cell + live.units(-PANE_X, size), (self.z + at.first + 0.5) * at.cell, size)
end

local function clampView(self)
    local view = liveView(self)
    if view then
        local area = self.options.area
        self.across, self.down = LIVE_ACROSS[view], LIVE_DOWN[view]
        self.viewX = math.clamp(self.x - self.across // 2, area.x, area.x + area.across - self.across)
        self.viewZ = math.clamp(self.z - self.down // 2, area.z, area.z + area.down - self.down)
        return look(self)
    end
    local area, cell = self.options.area, self.options.zooms[self.zoom]
    self.across, self.down = math.min(PANE_WIDTH // cell, area.across), math.min(PANE_HEIGHT // cell, area.down)
    local margin = 3
    self.viewX = math.clamp(self.viewX, self.x - self.across + 1 + margin, self.x - margin)
    self.viewZ = math.clamp(self.viewZ, self.z - self.down + 1 + margin, self.z - margin)
    self.viewX = math.clamp(self.viewX, area.x, area.x + area.across - self.across)
    self.viewZ = math.clamp(self.viewZ, area.z, area.z + area.down - self.down)
end

-- Rectangles of a pool, by cells
local function draw(self, pool, shown, colors, inset)
    local cell = self.options.zooms[self.zoom]
    local left, top = -self.across * cell / 2, self.down * cell / 2
    for n = 1, #pool do
        local node, one = pool[n], shown[n]
        if one then
            local width, height = one[3] * cell - inset, one[4] * cell - inset
            node:set({
                x = left + (one[1] - self.viewX + one[3] / 2) * cell, y = top - (one[2] - self.viewZ + one[4] / 2) * cell,
                width = width, height = height, color = colors[one[5]] or colors.other or WHITE, visible = true,
            })
        elseif n <= (pool.last or #pool) then
            node:set({ visible = false })
        else
            break
        end
    end
    pool.last = math.min(#shown, #pool)
    if #shown > #pool then
        print(`island_plus: the map has {#shown} rectangles, {#pool} fit`)
    end
end

local function marks(self)
    local of, options = {}, self.options
    for i in self.selection.cells do
        of[i] = "selected"
    end
    if self.corner then
        local box = select.new(options.width, options.height)
        box:rect(self.corner[1], self.corner[2], self.x, self.z, true)
        for i in box.cells do
            of[i] = "box"
        end
    end
    if self.placing then
        for _, cell in self.placing.cells do
            local i = self.selection:index(self.x + cell[1], self.z + cell[2])
            if i then
                of[i] = if self.placing.fits == nil or self.placing.fits(cell, self.x, self.z) then "put" else "blocked"
            end
        end
    elseif self.mode == 2 then
        local spot = select.new(options.width, options.height)
        spot:brush(self.x, self.z, BRUSHES[self.brush], true)
        for i in spot.cells do
            of[i] = of[i] or "brush"
        end
    end
    return of
end

local MARK_COLORS = {
    selected = { 250, 60, 170 }, box = { 255, 150, 210 }, put = { 120, 220, 255 }, blocked = { 235, 80, 70 }, brush = WHITE,
}

-- Where a rectangle of cells of one height is on the screen: { x, y, width, height }
local function onScreen(self, x, z, across, down)
    local at = self.options.live
    local y = at.level(self.selection:index(x, z)) * live.HEIGHT
    local west, east = (x + at.first) * at.cell, (x + across + at.first) * at.cell
    local north, south = (z + at.first) * at.cell, (z + down + at.first) * at.cell
    local left, _ = live.point(west, y, (north + south) / 2)
    local right, _ = live.point(east, y, (north + south) / 2)
    local _, top = live.point(west, y, north)
    local _, bottom = live.point(west, y, south)
    return (left + right) / 2, (top + bottom) / 2, right - left, top - bottom
end

-- The marks on the island itself, a row at a time as each is another size on the screen
local function paintLive(self)
    if self.stale.ground or self.stale.marks then
        self.liveMarks = {}
        local of, level = marks(self), self.options.live.level
        for z = self.viewZ, self.viewZ + self.down - 1 do
            local run
            for x = self.viewX, self.viewX + self.across - 1 do
                local i = z * self.options.width + x + 1
                local height = of[i] and level(i)
                if of[i] and run and run[5] == of[i] and run.level == height then
                    run[3] += 1
                elseif of[i] then
                    run = { x, z, 1, 1, of[i], level = height }
                    table.insert(self.liveMarks, run)
                else
                    run = nil
                end
            end
        end
        self.stale = {}
    end
    for n, node in self.onIsland do
        local one = self.liveMarks[n]
        if one then
            local x, y, width, height = onScreen(self, one[1], one[2], one[3], one[4])
            node:set({ x = x, y = y, width = width, height = height, color = MARK_COLORS[one[5]], visible = true })
        elseif n <= (self.onIsland.last or #self.onIsland) then
            node:set({ visible = false })
        else
            break
        end
    end
    self.onIsland.last = math.min(#self.liveMarks, #self.onIsland)
    local x, y, width, height = onScreen(self, self.x, self.z, 1, 1)
    for side, node in self.cursor do
        local flat = side <= 2
        node:set({
            x = if flat then x elseif side == 3 then x - width / 2 else x + width / 2,
            y = if not flat then y elseif side == 1 then y + height / 2 else y - height / 2,
            width = if flat then width + 8 else 8, height = if flat then 8 else height + 8,
        })
    end
end

local function paint(self)
    local options = self.options
    if self.stale.ground then
        local colorOf, of = options.colorOf, {}
        for z = self.viewZ, self.viewZ + self.down - 1 do
            for i = z * options.width + self.viewX + 1, z * options.width + self.viewX + self.across do
                of[i] = colorOf(i)
            end
        end
        draw(self, self.base, mesh.make(of, options.width, self.viewX, self.viewZ, self.across, self.down), options.colors, 0)
        local dots = {}
        if self.zoom > 1 and options.dotOf then
            for z = self.viewZ, self.viewZ + self.down - 1 do
                for x = self.viewX, self.viewX + self.across - 1 do
                    local color = options.dotOf(z * options.width + x + 1)
                    if color and #dots < SHADES then
                        table.insert(dots, { x, z, 1, 1, color })
                    end
                end
            end
        end
        if self.zoom > 1 and options.shapes then
            draw(self, self.dots, options.shapes(self.viewX, self.viewZ, self.across, self.down), options.colors, 4)
        else
            draw(self, self.dots, dots, options.colors, options.zooms[self.zoom] // 2)
        end
    end
    if self.stale.ground or self.stale.marks then
        draw(self, self.marks, mesh.make(marks(self), options.width, self.viewX, self.viewZ, self.across, self.down), MARK_COLORS, 0)
    end
    self.stale = {}
end

function map.redraw(self)
    self.stale.ground = true
end

local function move(self, dx, dz)
    local area, x, z = self.options.area, self.x, self.z
    self.x = math.clamp(x + dx, area.x, area.x + area.across - 1)
    self.z = math.clamp(z + dz, area.z, area.z + area.down - 1)
    if self.x == x and self.z == z then
        return
    end
    if self.painting then
        self.selection:line(x, z, self.x, self.z, BRUSHES[self.brush], not self.taking)
    end
    local viewX, viewZ = self.viewX, self.viewZ
    clampView(self)
    self.stale[if viewX ~= self.viewX or viewZ ~= self.viewZ then "ground" else "marks"] = true
end

local function decide(self)
    self.taking = self.screen:held("zr")
    if self.placing then
        local placing = self.placing
        if placing.put(self.x, self.z) ~= false then
            self.placing = nil
        end
        self:redraw()
    elseif self.mode == 1 then
        if self.corner then
            self.selection:rect(self.corner[1], self.corner[2], self.x, self.z, not self.taking)
            self.corner = nil
        else
            self.corner = { self.x, self.z }
        end
    elseif self.mode == 2 then
        self.selection:brush(self.x, self.z, BRUSHES[self.brush], not self.taking)
        self.painting = true
    else
        local from = self.selection:index(self.x, self.z)
        self.selection:fill(self.x, self.z, function(i)
            return self.options.alike(from, i)
        end, not self.taking)
    end
    self.stale.marks = true
end

-- Undo, redo or to a step of the history
local function step(self, how, at)
    local history = self.options.history
    if self.placing then
        return
    end
    local done, why = history[how](history, at)
    if done then
        self.options.onMove()
        self:redraw()
        if type(done) == "table" then
            screen.toast(`{if how == "undo" then "Undone" else "Done again"}: {done.label}`, 1.5)
        end
    else
        screen.toast(why or `Nothing to {how}`, 1.5)
    end
end

-- A column of buttons over the map; f(false) when it is closed without one
local function menu(title, entries)
    local made, chosen
    made = screen.new({
        fade = 0.1,
        build = function(root)
            root:rect({ width = 1920, height = 1080, color = { 0, 0, 0 }, alpha = 0.35 })
            local panel = root:panel({ width = 1240, height = 940, radius = 48, color = PAPER })
            local column = panel:column({ width = 1140, gap = 18 })
            column:text(title, { size = 40 })
            local grid = column:scroll({ width = 1140, height = 780 }):grid({ columns = 2, gap = 16 })
            for _, entry in entries do
                grid:button({
                    text = entry.text, width = 550, height = 78, size = 30, enabled = entry.enabled ~= false,
                    color = entry.color,
                    onPress = function()
                        chosen = entry
                        made:close()
                    end,
                })
            end
        end,
        onClose = function()
            local menus = acnh.types.MenuSequences.instance()
            if menus then
                menus.cursor.hides = true -- the hand stays otherwise: nothing below takes it
            end
            if chosen then
                chosen.f()
            end
        end,
    })
    made:open()
end
map.menu = menu

-- Nothing is about to be put down any more
local function drop(self)
    if self.placing then
        if self.placing.cancel then
            self.placing.cancel()
        end
        self.placing = nil
        self:redraw()
    end
end

function map.showHistory(self)
    drop(self)
    local history, entries = self.options.history, {}
    if #history.steps == 0 then
        return screen.toast("Nothing was changed yet", 1.5)
    end
    for n = #history.steps, 0, -1 do
        local isNow = n == history.done
        table.insert(entries, {
            text = (if isNow then "Now: " else "") .. (if n == 0 then "As it was at first" else `{n}. {history.steps[n].label}`),
            color = if isNow then { 240, 150, 60 } elseif n > history.done then { 170, 160, 150 } else nil,
            f = function()
                step(self, "jump", n)
            end,
        })
    end
    menu("History: back to after a step", entries)
end

function map.actions(self)
    drop(self)
    local entries = self.options.actions()
    table.insert(entries, { text = `Brush: {BRUSHES[self.brush]} across`, f = function()
        self.brush = self.brush % #BRUSHES + 1
        self.mode = 2
        self.stale.marks = true
    end })
    table.insert(entries, { text = "Select nothing", enabled = self.selection.count > 0, f = function()
        self.selection:clear()
        self.stale.marks = true
    end })
    table.insert(entries, { text = "History", f = function()
        self:showHistory()
    end })
    table.insert(entries, { text = "Leave the editor", f = function()
        self:leave()
    end })
    menu(`{self.options.title}: {self.selection.count} selected`, entries)
end

-- cells: { { x, z, ... } } from the cursor; put(x, z) returns false when it stays; turn() a new `placing`, or nil
function map.place(self, placing)
    self.placing, self.corner, self.painting = placing, nil, false
    self.stale.marks = true
end

function map.leave(self)
    if self.options.canClose and not self.options.canClose() then
        return screen.toast("One moment", 1)
    end
    self.screen:close()
end

local function back(self)
    if self.placing then
        drop(self)
    elseif self.corner then
        self.corner = nil
    elseif self.selection.count > 0 then
        self.selection:clear()
    else
        return self:leave()
    end
    self:redraw()
end

local WAYS = { up = { 0, -1 }, down = { 0, 1 }, left = { -1, 0 }, right = { 1, 0 } }

local function update(self, passed)
    local page = self.screen
    if not page.isOpen then
        return
    end
    self.painting = self.painting and page:held("a")
    local dx, dz = 0, 0
    for name, way in WAYS do
        if page:held(name) then
            dx += way[1]
            dz += way[2]
        end
    end
    local right, up = page:stick("left")
    right, up = right or 0, up or 0
    dx += if right > 0.4 then 1 elseif right < -0.4 then -1 else 0
    dz += if up > 0.4 then -1 elseif up < -0.4 then 1 else 0
    dx, dz = math.sign(dx), math.sign(dz)
    if dx == 0 and dz == 0 then
        self.wait = nil
    elseif self.wait == nil then
        self.wait = FIRST_WAIT
        move(self, dx, dz)
    else
        self.wait -= passed
        while self.wait <= 0 do
            self.wait += NEXT_WAIT
            move(self, dx, dz)
        end
    end
    if self.options.onUpdate then
        self.options.onUpdate(self, passed)
    end
    if self.base and liveView(self) then
        paintLive(self)
    elseif next(self.stale) and self.base then
        paint(self)
    end
end

local PLAIN_HELP = "A  put it here\nZL  closer\nB  back"
local HELP = "A  select / put down\nHold ZR + A  take away\nY  box, brush, same\nX  what to do with it\nL / R  undo, redo\nZL  island or map, near or far\n-  history\nB  back"

local function build(self, root)
    local function isMap()
        return liveView(self) == nil
    end
    root:rect({ width = 1920, height = 1080, color = { 74, 120, 140 }, visible = isMap })
    if self.options.live then
        local island = root:group({ width = 1920, height = 1080, visible = function() return not isMap() end })
        self.onIsland, self.cursor = {}, {}
        for n = 1, MARKS do
            self.onIsland[n] = island:rect({ width = 10, height = 10, visible = false, alpha = 0.5 })
        end
        for side = 1, 4 do
            self.cursor[side] = island:rect({ width = 10, height = 10, color = { 230, 60, 60 } })
        end
    end
    local pane = root:group({ x = PANE_X, y = PANE_Y, width = PANE_WIDTH, height = PANE_HEIGHT, visible = isMap })
    pane:rect({ width = PANE_WIDTH + 12, height = PANE_HEIGHT + 12, color = INK })
    local function pool(count, alpha)
        local all = {}
        for n = 1, count do
            all[n] = pane:rect({ width = 10, height = 10, visible = false, alpha = alpha })
        end
        return all
    end
    self.base = pool(BASE, 1)
    self.dots = pool(SHADES, 0.75)
    self.marks = pool(MARKS, 0.55)
    local function at(axis)
        return function()
            local cell = self.options.zooms[self.zoom] or 0 -- the map is away in the island's own views
            return if axis == "x" then (self.x - self.viewX + 0.5 - self.across / 2) * cell
                else (self.down / 2 - (self.z - self.viewZ) - 0.5) * cell
        end
    end
    local function size()
        return (self.options.zooms[self.zoom] or 0) + 6
    end
    pane:rect({ x = at("x"), y = at("y"), width = size, height = size, color = { 230, 60, 60 } })
    pane:rect({ x = at("x"), y = at("y"), width = function() return size() - 8 end, height = function() return size() - 8 end })

    local side = root:panel({ x = SIDE_X, y = PANE_Y, width = SIDE_WIDTH, height = PANE_HEIGHT + 12, radius = 40, color = PAPER })
    side:text(self.options.title, { y = 390, size = 44, width = 540 })
    side:text(function()
        local lines = self.options.about(self.selection:index(self.x, self.z))
        table.insert(lines, "")
        if os.clock() < (self.saidTill or 0) then
            table.insert(lines, self.said)
        elseif not self.options.plain then
            table.insert(lines, if self.placing then "Put it with A, turn it with L or R" else `{MODES[self.mode]}, {self.selection.count} selected`)
        end
        if not self.options.plain then
            table.insert(lines, `{self.options.history.done} to undo, {#self.options.history.steps - self.options.history.done} to redo`)
        end
        return table.concat(lines, "\n")
    end, { y = 170, size = 32, width = 540, height = 330, align = "left", room = 240 })
    side:text(if self.options.plain then PLAIN_HELP else HELP, { y = -210, size = 30, width = 540, height = 400, align = "left" })
    self.stale = { ground = true }
end

-- What a step did or why it did not: a toast is not seen over the map, so the panel says it for a few seconds
function map:say(text)
    local lines, line = {}, ""
    for word in string.gmatch(text, "%S+") do
        if line ~= "" and #line + #word >= 34 then
            table.insert(lines, line)
            line = word
        else
            line = if line == "" then word else `{line} {word}`
        end
    end
    table.insert(lines, line)
    self.said, self.saidTill = table.concat(lines, "\n"), os.clock() + 4
end

function map.open(options)
    local self = setmetatable({
        options = options, selection = select.new(options.width, options.height), zoom = 1, mode = 1, brush = 3, stale = {},
        x = options.x or options.area.x + options.area.across // 2, z = options.z or options.area.z + options.area.down // 2,
        viewX = options.area.x, viewZ = options.area.z,
    }, map)
    if options.live then
        self.zoom = #options.zooms + 1
    end
    local function turn(by)
        return function()
            if self.placing then
                if self.placing.turn then
                    self.placing = self.placing.turn(by) or self.placing
                    self.stale.marks = true
                end
            else
                step(self, if by < 0 then "undo" else "redo")
            end
        end
    end
    local keys = {
        a = { false, function() decide(self) end }, -- the guides have "Select" already
        x = { "Actions", function() self:actions() end },
        y = { "Box, brush, same", function()
            self.mode, self.corner = self.mode % #MODES + 1, nil
            self.stale.marks = true
        end },
        l = { "Undo", turn(-1) },
        r = { "Redo", turn(1) },
        zl = { false, function()
            self.zoom = self.zoom % (#options.zooms + if options.live then #LIVE_SIZES else 0) + 1
            if options.live and not liveView(self) then
                live.leave()
            end
            clampView(self)
            self:redraw()
        end },
        minus = { false, function() self:showHistory() end },
    }
    if options.plain then -- nothing to undo, turn or brush: only choosing a place
        keys = { a = keys.a, zl = keys.zl }
    end
    self.screen = screen.new({
        keys = keys,
        build = function(root) build(self, root) end,
        onBack = function() back(self) end,
        onUpdate = function(passed) update(self, passed) end,
        onClose = function()
            live.leave()
            if options.onClose then
                options.onClose()
            end
        end,
    })
    if options.live then -- the phone would be in the picture
        phone.close()
        live.whenFree(function()
            clampView(self)
            self.screen:open()
        end)
    else
        clampView(self)
        self.screen:open(options.over)
    end
    return self
end

return map
