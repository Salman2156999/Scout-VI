--!nonstrict
-- Scout photo probe 0.1: an experiment, NOT part of Scout and not packed with it.
-- Question: does the game's count of stored photos go up when the player takes one on the phone?
-- It only reads. When the count changes it writes to vise.log where the player stood, where the camera
-- was, and the first solid point in front of the camera (the place that was photographed).
-- Unverified: the count's meaning (its name is a third-party guess), and that the camera is still
-- the phone's camera when the count changes. That is what this probe is for.

local RANGE_M = 300
local EVERY_S = 0.25

local function log(text)
    vise.log("ScoutPhoto: " .. text)
end

local function native(name, sig, ...)
    local ok, a, b, c = pcall(vise.native.call, name, sig, ...)
    if ok then
        return a, b, c
    end
    return nil
end

local hit, at, slope, entity = buffer.create(16), buffer.create(32), buffer.create(32), buffer.create(32)

-- The first solid point from the camera forwards. nil: the test failed. false: nothing in range.
local function looked_at(ped, x, y, z, pitch, heading)
    local flat = math.cos(pitch)
    local dx, dy, dz = -math.sin(heading) * flat, math.cos(heading) * flat, math.sin(pitch)
    local id = native("SHAPETEST::START_EXPENSIVE_SYNCHRONOUS_SHAPE_TEST_LOS_PROBE", "v3,v3,u32,h,u32->i32",
        x, y, z, x + dx * RANGE_M, y + dy * RANGE_M, z + dz * RANGE_M, 0xFFFFFFFF, ped, 0)
    if type(id) ~= "number" or id == 0 then
        return nil
    end
    buffer.writei32(hit, 0, 0)
    local state = native("SHAPETEST::GET_SHAPE_TEST_RESULT", "i32,buf,buf,buf,buf,b->u32", id, hit, at, slope, entity, false)
    if state ~= 2 then
        return nil
    end
    if buffer.readi32(hit, 0) == 0 then
        return false
    end
    return { buffer.readf32(at, 0), buffer.readf32(at, 4), buffer.readf32(at, 8) }
end

local last, wait_s = nil, 5

vise.on_tick(function(dt)
    wait_s -= dt
    if wait_s > 0 or not vise.native.available() then
        return
    end
    wait_s = EVERY_S
    local count = native("GRAPHICS::_GET_CURRENT_NUMBER_OF_LOCAL_PHOTOS", "->i32")
    if type(count) ~= "number" or count == last then
        return
    end
    if last == nil then
        log("photos stored: " .. count .. ". Take one with the phone's camera now")
    else
        log(string.format("photos stored: %d, was %d", count, last))
        local ped = native("PLAYER::PLAYER_PED_ID", "->h")
        local x, y, z = native("CAMERA::GET_FINAL_RENDERED_CAM_COORD", "->v3")
        local pitch, _, heading = native("CAMERA::GET_FINAL_RENDERED_CAM_ROT", "i32->v3", 2)
        if type(ped) == "string" and x and pitch then
            local px, py, pz = native("ENTITY::GET_ENTITY_COORDS", "h,b->v3", ped, true)
            log(string.format("player %.1f %.1f %.1f, camera %.1f %.1f %.1f, turned %.3f %.3f",
                px or 0, py or 0, pz or 0, x, y, z, pitch, heading))
            local p = looked_at(ped, x, y, z, pitch, heading)
            log(if p then string.format("photographed point %.1f %.1f %.1f", p[1], p[2], p[3])
                elseif p == false then "nothing within " .. RANGE_M .. " m" else "the ray test failed")
        end
    end
    last = count
end)

log("0.1 loaded")
