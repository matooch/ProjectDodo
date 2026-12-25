-- The island itself as the editors' picture (terrain_map.luau): a camera from above that is moved as they like, and where on the
-- screen a place of the island is. The game's own camera goes on below and is as it was when this lets go.
--
--   live.look(x, z, wide)   the camera goes to look at that place; wide: how much more it sees than the game's, 1 the same
--   live.leave()            the game's camera again
--   live.point(x, y, z)     its place on a screen of 1920 by 1080, from the middle, up being more
--   live.whenFree(f)        f() once the phone is away and the player could walk
--   live.HEIGHT             of one level of the ground
local acnh = require("@acnh")
local construction = require("./construction")

local live = { HEIGHT = 15 }

local POSITION, TARGET, ANGLE = 0x290, 0x2a8, 0x2cc -- of a camera; ANGLE: how much it sees from top to bottom, in radians
local STATE, PHONE = 0x410, 3 -- the camera's state, and the one of the phone
local UP, BACK = 230, 105 -- from what it looks at. From further away all is blurred, and the sea ends: it sees wider instead
local CALM = 6 -- frames the player has been free
local HALF = 540 -- of the screen's height

local types = acnh.define({
    IslandPlusCamera = {
        functions = {
            apply = "0x7a8414 void(ptr camera, bool isSmooth)", -- its values become the picture's; twice a frame
            -- Its two updates of a frame, which go on from its own values
            update = "0x7c1a70 void(ptr camera)",
            updateLate = "0x7c7c30 void(ptr camera)",
        },
    },
})
local Camera = types.IslandPlusCamera

local wanted, now -- { x, y, z, wide } it goes to, and is at
local own -- { camera, position, target, angle }: the game's values, while ours are in their place
local gameAngle = 0.384

local function read(at)
    return vector.create(mem.read("f32", at), mem.read("f32", at + 4), mem.read("f32", at + 8))
end

local function write(at, value)
    mem.write("f32", at, value.x)
    mem.write("f32", at + 4, value.y)
    mem.write("f32", at + 8, value.z)
end

local function eye()
    return vector.create(now.x, now.y + UP, now.z + BACK)
end

local function angle()
    return 2 * math.atan(math.tan(gameAngle / 2) * now.wide)
end

local function giveBack(camera)
    if own and own.camera == camera then
        write(camera + POSITION, own.position)
        write(camera + TARGET, own.target)
        mem.write("f32", camera + ANGLE, own.angle)
        own = nil
    end
end

local isMine = {} -- by camera: whether it is the game's of the island
local GAME = { [0x4820860] = true, [0x4820870] = true } -- its vtable

-- Ours stay in the camera until its next update: the game asks it what is near enough to be there
Camera.apply:replace(function(original, camera, isSmooth)
    if not now then
        return original(camera, isSmooth)
    end
    if isMine[camera] == nil then
        isMine[camera] = GAME[mem.read("u64", camera) - game.base] == true
    end
    if not isMine[camera] then
        return original(camera, isSmooth)
    end
    giveBack(camera)
    gameAngle = mem.read("f32", camera + ANGLE)
    own = { camera = camera, position = read(camera + POSITION), target = read(camera + TARGET), angle = gameAngle }
    mem.write("f32", camera + ANGLE, angle())
    write(camera + POSITION, eye())
    write(camera + TARGET, vector.create(now.x, now.y, now.z))
    -- The split screen, which looks at it in this call, shows one picture for the phone's state
    local state = mem.read("s32", camera + STATE)
    mem.write("s32", camera + STATE, PHONE)
    original(camera, isSmooth)
    mem.write("s32", camera + STATE, state)
end)
Camera.update:before(giveBack)
Camera.updateLate:before(giveBack)

local free, waiting = 0, nil
game.onFrame(function()
    if waiting then
        free = if construction.wasFree() then free + 1 else 0
        if free >= CALM then
            local f = waiting
            waiting = nil
            f()
        end
    end
    if wanted and now then
        for key, value in wanted do
            now[key] += (value - now[key]) * 0.15
        end
    end
end)

function live.whenFree(f)
    waiting, free = f, 0
end

function live.look(x, z, wide)
    wanted = { x = x, y = 0, z = z, wide = wide }
    now = now or table.clone(wanted)
end

function live.leave()
    wanted, now, isMine = nil, nil, {}
    if own then
        giveBack(own.camera)
    end
end

function live.point(x, y, z)
    local from = eye()
    local length = math.sqrt(UP * UP + BACK * BACK)
    -- It looks down and north: forward is (0, -UP, -BACK), what is up on the screen (0, BACK, -UP)
    local dx, dy, dz = x - from.x, y - from.y, z - from.z
    local depth = (-dy * UP - dz * BACK) / length
    local scale = HALF / math.tan(angle() / 2) / math.max(depth, 1)
    return dx * scale, (dy * BACK - dz * UP) / length * scale
end

-- Units of the island in `pixels` of the screen, at what it looks at
function live.units(pixels, wide)
    return pixels / HALF * math.tan(gameAngle / 2) * math.sqrt(UP * UP + BACK * BACK) * wide
end

return live
