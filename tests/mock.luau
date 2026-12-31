-- A stand-in for the game and VISE. It checks Scout's logic, NOT what the real game does.
local Mock = {}
local function handle(c) return string.rep(c, 16) end
local PED, PHONE, OTHER, NONE = handle("P"), handle("T"), handle("O"), handle("\0")
Mock.PHONE, Mock.OTHER = PHONE, OTHER
local SPRITE = "0x9F47B86CD5A28148"
local BY_HASH = { ["0x42128CC45D5AE796"] = "GRAPHICS::_IS_TEXTURE_IN_DICT", ["0xE374C7EB303387C6"] = "GRAPHICS::SET_SCRIPT_GFX_DRAW_ORDER",
    ["0x030EFF3E882056A7"] = "MISC::GET_FRAME_COUNT" }

function Mock.new(o)
    o = o or {}
    local w = {
        opts = o, t = 0, frame = 0, logs = {}, violations = {}, pad = {}, keys = {},
        x = 100.0, y = 200.0, z = 10.0, hand = PHONE, ped = PED, targets = { [PHONE] = 7, [OTHER] = 0 },
        allocated = {}, drawn = {}, allocs = 0, frees = 0, render = 0, sprites = {}, last = {}, hud_draws = 0, peak = 0,
        blocked = {}, flags = {}, clicks = 0, tiles = {}, tile_adds = 0, cover = false, released = {}, polls = 0,
        way = nil, generation = 1, model = "0xAA", calls = 0, next_target = 20,
    }
    local function bad(t) table.insert(w.violations, t) end
    local N = {}
    N["PLAYER::PLAYER_PED_ID"] = { "->h", function() return w.ped end }
    N["ENTITY::GET_ENTITY_COORDS"] = { "h,b->v3", function() if o.no_coords then return 0, 0, 0 end return w.x, w.y, w.z end }
    N["CLOCK::GET_CLOCK_HOURS"] = { "->i32", function() return 19 end }
    N["CLOCK::GET_CLOCK_MINUTES"] = { "->i32", function() return 42 end }
    N["PAD::DISABLE_CONTROL_ACTION"] = { "i32,u32,b->", function(_, c) w.blocked[c] = w.frame end }
    N["MOBILE::_GET_MOBILE_PHONE_MODEL_FOR_PED"] = { "h->u64", function() return w.model end }
    N["ENTITY::GET_ENTITY_MODEL"] = { "h->u64", function(e) return if e == PHONE then "0xAA" else "0xBB" end }
    N["ENTITY::_GET_ENTITY_ATTACHED_TO_PED_RIGHT_HAND"] = { "h->h", function() return w.hand or NONE end }
    N["ENTITY::_GET_ENTITY_ATTACHED_TO_PED_LEFT_HAND"] = { "h->h", function() return NONE end }
    N["HUD::_GET_ENTITY_RENDER_TARGET_ID"] = { "h,i32->i32", function(e) if e == w.gone then bad("asked a deleted phone") end
        if w.no_answer then error("no answer") end
        if o.blind and w.targets[e] ~= 0 and w.targets[e] ~= 99 then return 7 end -- goes on reporting the old number
        if o.zero and w.targets[e] ~= 7 then return 0 end
        return w.targets[e] or 0 end }
    N["ENTITY::DOES_ENTITY_EXIST"] = { "h->b", function(e) return e ~= w.gone end }
    N["MISC::_GET_PAUSE_STATE_FLAGS"] = { "->b", function() return w.flags.paused == true end }
    N["GRAPHICS::_UPDATE_RENDER_TARGET_ON_ENTITY"] = { "h,i32,i32->i32", function(e, _, id)
        if e == w.gone then bad("changed a deleted phone") end
        if o.stuck and id == 7 then return 1 end
        if id ~= 7 and not w.allocated[id] then bad("a freed target was put on the phone") end
        if id ~= 7 and w.allocated[id] < 3 then bad("shown before it was drawn") end
        w.targets[e] = id return 1 end }
    N["GRAPHICS::_ALLOCATE_RENDER_TARGET"] = { "i32,i32,i32,b->i32", function()
        if o.no_target then return 0 end
        w.next_target += 1 w.allocs += 1 w.allocated[w.next_target] = 0 return w.next_target end }
    N["GRAPHICS::_DEALLOCATE_RENDER_TARGET"] = { "i32->", function(id)
        if not w.allocated[id] then bad("freed twice") end
        if w.frame - (w.drawn[id] or -99) < 4 then bad("freed " .. w.frame - w.drawn[id] .. " frames after drawing in it") end
        if w.hand and w.targets[w.hand] == id then bad("freed while on the phone") end
        w.allocated[id] = nil w.frees += 1 end }
    N["HUD::GET_DEFAULT_SCRIPT_RENDERTARGET_RENDER_ID"] = { "->i32", function() return 0 end }
    N["HUD::SET_TEXT_RENDER_ID"] = { "i32->", function(id) w.render = id if w.allocated[id] then w.drawn[id] = w.frame w.allocated[id] += 1 end end }
    N["HUD::_SET_NEW_WAYPOINT_AT_COORD"] = { "f32,f32,f32,i32->", function(x, y) if not o.no_way then w.way = { x, y } end end }
    N["MAP::IS_WAYPOINT_ACTIVE"] = { "->b", function() return w.way ~= nil end }
    N["MAP::_GET_WAYPOINT_COORDS"] = { "->v3", function() return w.way[1], w.way[2], 0 end }
    N["MISC::GET_FRAME_COUNT"] = { "->i32", function() return w.frame end }
    N["GRAPHICS::_IS_TEXTURE_IN_DICT"] = { "u64,u32->b", function() return true end }
    N["GRAPHICS::SET_SCRIPT_GFX_DRAW_ORDER"] = { "i32->", function() end }
    for name, flag in {
        ["STREAMING::IS_PLAYER_SWITCH_IN_PROGRESS"] = "switch", ["DLC::GET_IS_LOADING_SCREEN_ACTIVE"] = "loading",
        ["CAMERA::IS_SCREEN_FADED_OUT"] = "faded", ["ANIMSCENE::_IS_CUTSCENE_PLAYING"] = "cutscene" } do
        N[name] = { "->b", function() return w.flags[flag] == true end }
    end
    N["ENTITY::IS_ENTITY_DEAD"] = { "h->b", function() return w.flags.dead == true end }
    N["PLAYER::IS_PLAYER_BEING_ARRESTED"] = { "h,b->b", function() return w.flags.arrest == true end }
    N[SPRITE] = { nil, function(...)
        if w.opts.sprite_fault then error("sprite fault") end
        if w.render == 0 then w.hud_draws += 1 end
        table.insert(w.sprites, { ... }) end }

    local vise = {}
    vise.log = function(t) assert(#t <= 256, "log line too long") table.insert(w.logs, t) end
    vise.joaat = function(t) local h = 0
        for i = 1, #t do h = bit32.band(h + string.byte(string.lower(t), i), 0xFFFFFFFF)
            h = bit32.band(h + bit32.lshift(h, 10), 0xFFFFFFFF) h = bit32.bxor(h, bit32.rshift(h, 6)) end
        h = bit32.band(h + bit32.lshift(h, 3), 0xFFFFFFFF) h = bit32.bxor(h, bit32.rshift(h, 11))
        return bit32.band(h + bit32.lshift(h, 15), 0xFFFFFFFF) end
    vise.mm3_64 = function(t) return "0xMM_" .. t end
    vise.native = {
        available = function() return true end,
        handle_valid = function(h) return type(h) == "string" and #h == 16 and h ~= NONE end, -- as VISE: says nothing about existing
        resolve = function() return SPRITE end,
        call = function(name, sig, ...)
            w.calls += 1
            name = BY_HASH[name] or name
            local n = N[name]
            if not n then bad("unexpected native " .. name) error("unexpected native " .. name) end
            if n[1] and n[1] ~= sig then bad(name .. ": wrong signature " .. sig) end
            return n[2](...)
        end,
    }
    w.sandbox = not o.story
    vise.memory = { read = function(at, n) w.reads = (w.reads or 0) + 1 assert(at == "0x5C0700000000")
        return if w.sandbox then buffer.fromstring(string.sub(w.mark or "SCOUT-SANDBOX-MARKER-1", 1, n)) else nil end }
    vise.input = {
        pad_is_down = function(b) return w.pad[b] == true end,
        pad_type = function() return w.pad_kind or "dualsense" end, pad_name = function() return w.pad_label end,
        is_down = function(k) return w.keys[k] == true end,
    }
    vise.ui = { on_hud = function(f) w.hud = f end, available = function() return true end,
        draw_rect = function() w.hud_draws += 1 end, draw_text = function() w.hud_draws += 1 end }
    vise.on_tick = function(f) w.tick = f end
    vise.on_unload = function(f) w.unload = f end
    vise.gameui = {
        available = function() return not o.offline end, generation = function() return w.generation end,
        picture_load = function(path, name)
            if o.no_art and string.find(path, "Scout/", 1, true) then return false, "file not found" end
            if o.named and string.find(path, "Scout/", 1, true) then return false, "already named" end
            return "0xK_" .. name end,
        picture_release = function(k) w.released[k] = true return true end,
        phone = {
            app_add = function(id, label, key) w.tile_adds += 1 w.tiles[55] = { id, label, key } return 55 end,
            app_remove = function(id) w.tiles[id] = nil return true end,
            app_poll = function(id) w.polls += 1
                if not w.tiles[id] then return false, "not_found" end
                if w.clicks > 0 then w.clicks -= 1 return id end return 0 end,
            overlay_set = function(_, on) w.cover = on return true end,
        },
    }
    -- storage as VISE has it: a file per script, copied in and out; a damaged one reads as empty and refuses writes
    w.disk = o.disk or {} w.broken = o.broken or {} w.writes = 0
    local function copy(v, seen)
        local t = type(v)
        if t == "number" then assert(v == v and math.abs(v) < math.huge, "not a JSON number") return v end
        if t ~= "table" then assert(t == "string" or t == "boolean" or t == "nil", "cannot be stored: " .. t) return v end
        local out = {} for k, x in v do out[k] = copy(x) end return out
    end
    local function count(v) if type(v) ~= "table" then return 1 end local n = 1 for _, x in v do n += 1 + count(x) end return n end
    local function storage(file)
        return { get = function(k) if w.broken[file] then return nil end if file == "Scout" and w.saved and w.saved[k] ~= nil then return w.saved[k] end return copy((w.disk[file] or {})[k]) end,
            set = function(k, v) if w.broken[file] or w.read_only then return false end w.writes += 1 w.disk[file] = w.disk[file] or {} w.disk[file][k] = copy(v) return true end }
    end
    local offered = {}
    vise.storage = storage("Scout")
    vise.exports = { provide = function(n, f) offered[n] = f end, has = function(n) return offered[n] ~= nil end,
        call = function(n, ...) local a = 0 for _, x in { ... } do a += count(x) end assert(a <= 1024, "too many values in one call: " .. a)
            local r = offered[n](...) assert(count(r) <= 1024, "too many values in an answer") return copy(r) end }
    w.backup = setmetatable({ storage = storage("ScoutBackup") }, { __index = vise })
    vise.time = { now = function() return 1798660000 + math.floor(w.t) end, date = function(f, t) assert(f == "%d %b %Y, %H:%M") return "30 Dec 2026, 20:22" end }
    N["PATH::GET_STREET_NAME_AT_COORD"] = { "v3,buf,buf->", function(x, y, z, a, b)
        w.streets = (w.streets or 0) + 1 assert(buffer.len(a) >= 16 and buffer.len(b) >= 16) buffer.writeu32(a, 0, if w.street then 0x1234 else 0) end }
    N["VISE::_GET_TEXT_LABEL"] = { "u32,buf,i32->i32", function(k, out, n) assert(k == 0x1234 and n <= buffer.len(out)) buffer.writestring(out, 0, w.street) return #w.street end }
    vise.gameui.phone.screen_state = function() return w.phone_state or { home_active = true, native_overlay_busy = false, focused_app_kind = "vise_app", home_change_generation = 1 } end
    w.vise = vise

    function w.run(s, dt)
        dt = dt or 0.033
        for _ = 1, math.max(1, math.floor(s / dt + 0.5)) do
            w.frame += 1 w.t += dt w.sprites = {} w.render = 0
            w.tick(dt)
            if w.hud then w.hud() end
            if w.render ~= 0 then bad("drawing was left pointing at the phone") end
            if #w.sprites > 0 then w.last = w.sprites w.peak = math.max(w.peak, #w.sprites) end
        end
    end
    function w.key(k) w.keys[k] = true w.run(0.07) w.keys[k] = nil w.run(0.1) end
    function w.press(b, s) w.pad[b] = true w.run(0.07) w.pad[b] = nil w.run(s or 0.1) end
    function w.open() w.pad.A = true w.clicks = 1 w.run(0.1) w.pad.A = nil w.run(0.4) end
    function w.has(t) for _, l in w.logs do if string.find(l, t, 1, true) then return true end end return false end
    function w.shown() return w.targets[PHONE] ~= 7 end
    function w.blocking(name) return w.blocked[vise.joaat(name)] == w.frame end
    function w.live() local n = 0 for _ in w.allocated do n += 1 end return n end
    Mock.current = w
    return w
end
