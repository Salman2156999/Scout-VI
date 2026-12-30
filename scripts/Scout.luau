--!nonstrict
-- Scout 0.1.3: save places from the in-game phone. VISE 0.9.10, offline build 1.0.2.1.
--
-- How it works, top to bottom:
--   Places  the saved locations (this session only)
--   Input   reads the pad itself, and keeps the same buttons from the game while Scout is open
--   Screen  makes a picture of our own (a render target) and puts it on the phone model's display
--   Pages   what is drawn into that picture
--   App     the tile on the phone's home screen, opening, closing and safety
--
-- Only for Sandbox Mode: until its marker is found (see sandbox_open), Scout does nothing at all.
-- Rule for every failure: give the phone its own screen back. Scout never draws on the HUD.

local VERSION = "0.1.3"
local Draw = require("ui_kit_draw")

local CONFIG = {
    MAX_PLACES = 50,
    SAME_PLACE_M = 3, -- saving again this close to a saved place is refused
    TARGET_W = 690, -- the picture's size. The phone's display shows all of it
    TARGET_H = 1206,
    TARGET_FORMAT = 28, -- DXGI_FORMAT_R8G8B8A8_UNORM
    WARM_FRAMES = 3, -- frames drawn before the picture is shown, so the first one seen is complete
    SETTLE_FRAMES = 4, -- frames without drawing before the picture is freed
    BACK_FRAMES = 3, -- frames Back stays kept from the game after it was let go, however slow they are
    ATTACH_LIMIT_S = 1.5, -- give up when the phone's display can't be found by then
    NO_INPUT_LIMIT_S = 20, -- close by itself when no button has ever been read
    SANDBOX_AT = "0x5C0700000000", -- where ScoutSandbox.asi is in memory, in a sandbox session only
    SANDBOX_TEXT = "SCOUT-SANDBOX-MARKER-1",
    PROMPTS = "auto", -- a pad's button names: "auto" (what VISE says it is), "playstation" or "xbox".
    -- scripts/.data/Scout.json can say it too: { "prompts": "playstation" }. The keyboard always shows its own keys.
    OVERLAY_TOKEN = 0x53434F54, -- "SCOT": tells VISE that something covers the home screen
}

local function log(text)
    vise.log(string.sub("Scout: " .. text, 1, 250)) -- VISE takes 256 bytes at most
end

local said = {}
local function log_once(text)
    if not said[text] then
        said[text] = true
        log(text)
    end
end

-- One native call that can't stop the script. Gives nil when the call failed.
local function native(name, sig, ...)
    local ok, a, b, c = pcall(vise.native.call, name, sig, ...)
    if not ok then
        log_once("native failed: " .. name .. ": " .. tostring(a))
        return nil
    end
    return a, b, c
end

local function finite(n)
    return type(n) == "number" and n == n and math.abs(n) < 1e6
end

-- Tells "nothing" from an entity. It does NOT say that the entity still exists.
local function valid(entity)
    if type(entity) ~= "string" then
        return false
    end
    local ok, yes = pcall(vise.native.handle_valid, entity)
    return ok and yes == true
end

local function player_ped()
    local ped = native("PLAYER::PLAYER_PED_ID", "->h")
    return if valid(ped) then ped else nil
end

local function player_position()
    local ped = player_ped()
    if ped == nil then
        return nil
    end
    local x, y, z = native("ENTITY::GET_ENTITY_COORDS", "h,b->v3", ped, true)
    if not (finite(x) and finite(y) and finite(z)) or (x == 0 and y == 0 and z == 0) then
        return nil
    end
    return { x = x, y = y, z = z }
end

local function clock_text()
    local h, m = native("CLOCK::GET_CLOCK_HOURS", "->i32"), native("CLOCK::GET_CLOCK_MINUTES", "->i32")
    return if finite(h) and finite(m) then string.format("%02d:%02d", h, m) else ""
end

-- Places ---------------------------------------------------------------------

local Places = { list = {}, made = 0 }

local function distance(a, b)
    return math.sqrt((a.x - b.x) ^ 2 + (a.y - b.y) ^ 2 + (a.z - b.z) ^ 2)
end

local function distance_text(place, here)
    if here == nil then
        return ""
    end
    local d = distance(place, here)
    return if d < 1000 then string.format("%.0f m", d) else string.format("%.1f km", d / 1000)
end

-- Saves where the player is. Gives the place, or nil and what to tell the player.
function Places.capture()
    if #Places.list >= CONFIG.MAX_PLACES then
        return nil, "Scout is full"
    end
    local here = player_position()
    if here == nil then
        return nil, "Location unavailable"
    end
    for _, p in ipairs(Places.list) do
        if distance(p, here) < CONFIG.SAME_PLACE_M then
            return nil, "Already saved"
        end
    end
    Places.made += 1
    local place = {
        name = "Location " .. Places.made,
        x = here.x, y = here.y, z = here.z,
        time = clock_text(),
        favourite = false,
    }
    table.insert(Places.list, 1, place) -- newest first
    log(string.format("saved %s at %.1f, %.1f, %.1f", place.name, place.x, place.y, place.z))
    return place
end

function Places.favourites()
    local out = {}
    for _, p in ipairs(Places.list) do
        if p.favourite then
            table.insert(out, p)
        end
    end
    return out
end

-- Input ----------------------------------------------------------------------

-- Scout reads the pad directly, so it still sees the buttons after telling the game to ignore them.
local BUTTONS = {
    up = { pad = "DPAD_UP", key = "UP", repeats = true },
    down = { pad = "DPAD_DOWN", key = "DOWN", repeats = true },
    accept = { pad = "A", key = "ENTER", key2 = "SPACE" }, -- Space and Ctrl: the phone's own keys
    back = { pad = "B", key = "BACKSPACE", key2 = "CTRL" },
}

-- What the game must not see while Scout is open: the phone's own controls, and whatever else
-- sits on the d-pad and the face buttons (jump, sprint, melee, handbrake, headlights, radio).
-- Walking, steering, throttle, brake and the camera stay free.
local BLOCKED = {}
for _, name in ipairs({
    "PHONE", "PHONE_UP", "PHONE_DOWN", "PHONE_LEFT", "PHONE_RIGHT", "PHONE_ACCEPT", "PHONE_SELECT", "PHONE_CANCEL",
    "CELLPHONE_UP", "CELLPHONE_DOWN", "CELLPHONE_LEFT", "CELLPHONE_RIGHT", "CELLPHONE_SELECT", "CELLPHONE_CANCEL",
    "CELLPHONE_OPTION", "CELLPHONE_EXTRA_OPTION",
    "GAME_MENU_UP", "GAME_MENU_DOWN", "GAME_MENU_LEFT", "GAME_MENU_RIGHT", "GAME_MENU_ACCEPT", "GAME_MENU_CANCEL",
    "FRONTEND_UP", "FRONTEND_DOWN", "FRONTEND_LEFT", "FRONTEND_RIGHT", "FRONTEND_ACCEPT", "FRONTEND_CANCEL",
    "FRONTEND_AXIS_X", "FRONTEND_AXIS_Y", "FRONTEND_RIGHT_AXIS_X", "FRONTEND_RIGHT_AXIS_Y",
    "SCRIPT_PAD_UP", "SCRIPT_PAD_DOWN", "SCRIPT_PAD_LEFT", "SCRIPT_PAD_RIGHT", "SCRIPT_RDOWN", "SCRIPT_RRIGHT",
    "SCRIPT_LEFT_AXIS_X", "SCRIPT_LEFT_AXIS_Y",
    "JUMP", "SPRINT", "RELOAD", "DUCK", "DIVE", "TALK", "CONTEXT", "CONTEXT_SECONDARY",
    "MELEE_ATTACK", "MELEE_ATTACK_LIGHT", "MELEE_ATTACK_HEAVY",
    "CURSOR_ACCEPT", "CURSOR_CANCEL", "SELECT_NEXT_WEAPON", "SELECT_PREV_WEAPON", "VEH_NEXT_RADIO", "VEH_PREV_RADIO",
    "CHARACTER_WHEEL", "MULTIPLAYER_INFO", "HUD_SPECIAL", "VEH_HANDBRAKE", "VEH_HEADLIGHT",
}) do
    table.insert(BLOCKED, vise.joaat("INPUT_" .. name))
end

local Input = { held = {}, pressed = {}, seen = false, device = nil }

-- Is it held, and on what? The keyboard is asked first: a keyboard-to-pad mapper presses both.
local function down(action)
    local b = BUTTONS[action]
    local ok, yes = pcall(vise.input.is_down, b.key)
    if not (ok and yes == true) and b.key2 then
        ok, yes = pcall(vise.input.is_down, b.key2)
    end
    if ok and yes == true then
        return true, "keyboard"
    end
    ok, yes = pcall(vise.input.pad_is_down, b.pad)
    return ok and yes == true, "pad"
end

-- What VISE says about the pad. A runner can hand a DualSense on as an Xbox pad, so the name is asked too.
local function pad_facts()
    local function ask(name)
        local ok, answer = pcall(function()
            return vise.input[name]()
        end)
        return if ok and answer ~= nil then tostring(answer) else "none"
    end
    return ask("pad_type"), ask("pad_name"), ask("pad_backend")
end

-- Which button names to show: the keyboard's when it was used last, or else those of the pad.
function Input.prompts()
    if Input.device == "keyboard" then
        return "keyboard"
    elseif Input.setting == nil then -- asked when Scout opens
        Input.setting = CONFIG.PROMPTS
        local ok, saved = pcall(function()
            return vise.storage.get("prompts")
        end)
        if ok and (saved == "playstation" or saved == "xbox") then
            Input.setting = saved
        end
    end
    local kind, name = pad_facts()
    if Input.device == nil and kind == "none" then
        return "keyboard"
    elseif Input.setting ~= "auto" then
        return Input.setting
    end
    name = string.lower(name)
    local sony = kind == "dualsense" or kind == "dualshock" or string.find(name, "dualsense", 1, true)
        or string.find(name, "dualshock", 1, true) or string.find(name, "playstation", 1, true)
    return if sony then "playstation" else "xbox"
end

function Input.reset()
    table.clear(Input.held)
    table.clear(Input.pressed)
end

-- A press counts once. Up and down repeat when held.
function Input.sample(dt)
    table.clear(Input.pressed)
    for action, b in pairs(BUTTONS) do
        local held, device = down(action)
        if not held then
            Input.held[action] = nil
        else
            Input.seen = true
            local h = Input.held[action]
            if h == nil then
                Input.held[action] = { time = 0, next = 0.38 }
                Input.pressed[action] = true
                Input.device = device
            else
                h.time += dt
                if b.repeats and h.time >= h.next then
                    h.next = h.time + 0.11
                    Input.pressed[action] = true
                end
            end
        end
    end
end

-- Lasts one frame, so the game has its buttons back as soon as Scout stops asking.
function Input.block()
    for _, control in ipairs(BLOCKED) do
        native("PAD::DISABLE_CONTROL_ACTION", "i32,u32,b->", 0, control, false)
    end
end

-- Screen ---------------------------------------------------------------------

-- A render target is a picture the game can draw into and then use as a texture. The phone model's
-- display shows one, by number. Scout makes a second one, changes the number, and changes it back.
-- states: "off", "warming" (drawn, not shown yet), "shown", "restoring" (number put back, waiting to free ours)
local Screen = { state = "off", id = nil, entity = nil, original = nil, frames = 0, age = 0, settle = 0, tries = 0 }

local function target_of(entity)
    local id = native("HUD::_GET_ENTITY_RENDER_TARGET_ID", "h,i32->i32", entity, 0)
    return if type(id) == "number" then id else nil
end

local function set_target(entity, id)
    native("GRAPHICS::_UPDATE_RENDER_TARGET_ON_ENTITY", "h,i32,i32->i32", entity, 0, id)
end

-- The phone in the player's hand: the held object with the phone's model or, when the models
-- can't be compared, the held object that has a display.
local HAND_NATIVES = {
    "ENTITY::_GET_ENTITY_ATTACHED_TO_PED_RIGHT_HAND",
    "ENTITY::_GET_ENTITY_ATTACHED_TO_PED_LEFT_HAND",
}
local function find_phone()
    local ped = player_ped()
    if ped == nil then
        return nil
    end
    local model = native("MOBILE::_GET_MOBILE_PHONE_MODEL_FOR_PED", "h->u64", ped)
    local with_display = nil
    for _, name in ipairs(HAND_NATIVES) do
        local held = native(name, "h->h", ped)
        if valid(held) then
            if model ~= nil and native("ENTITY::GET_ENTITY_MODEL", "h->u64", held) == model then
                return held
            end
            if with_display == nil and (target_of(held) or 0) > 0 then
                with_display = held
            end
        end
    end
    return with_display
end

local function forget_target()
    Screen.state, Screen.id, Screen.entity, Screen.original = "off", nil, nil, nil
end

-- Leaves our picture in memory. Losing 3 MB can't crash the game; freeing one still in use could.
local function abandon_target(why)
    log("left a 3 MB picture allocated: " .. why)
    forget_target()
end

-- Gives the phone its own display back, then frees ours. Called every frame until it answers true.
-- The graphics card works a few frames behind, so nothing is freed until SETTLE_FRAMES have passed
-- without drawing in it, whatever the reason for closing.
-- `now` (the script is going away, there is no next frame): restore, and free only if already settled.
function Screen.release(now)
    if Screen.state == "off" then
        return true
    end
    if Screen.state ~= "restoring" then
        Screen.state, Screen.settle, Screen.tries = "restoring", 0, 0
    end
    -- Only a display that was swapped needs restoring, and only on a phone that still exists.
    -- The number the game reports may still be the phone's own while ours is shown, so it proves nothing here:
    -- the phone's own display is always put back, unless a third one is there (a call), which is the game's business.
    if Screen.original ~= nil and native("ENTITY::DOES_ENTITY_EXIST", "h->b", Screen.entity) ~= false then
        local current = target_of(Screen.entity)
        if current == nil or current <= 0 or current == Screen.id or current == Screen.original then
            if Screen.tries < 2 or current ~= Screen.original then
                set_target(Screen.entity, Screen.original)
                Screen.settle = 0
                Screen.tries += 1
                if now or Screen.tries > 30 then
                    abandon_target(if now then "the script is closing" else "the phone kept Scout's display")
                    return true
                end
                return false
            end
        end
    end
    Screen.settle += 1
    if Screen.settle > CONFIG.SETTLE_FRAMES then
        native("GRAPHICS::_DEALLOCATE_RENDER_TARGET", "i32->", Screen.id)
        forget_target()
        return true
    elseif now then
        abandon_target("the script is closing")
        return true
    end
    return false
end

-- If the kit ever gave up on game sprites it would draw on the HUD. Empty that list and stop it.
local function keep_off_hud()
    Draw.use("overlay")
    Draw.begin_frame(0)
    Draw.begin_frame(0)
    Draw.use("record")
end

-- Draws one frame. Answers false and why when the screen is lost.
function Screen.draw(dt, paint)
    Screen.age += dt
    local phone = find_phone()
    if phone == nil then
        if Screen.state == "off" and Screen.age < CONFIG.ATTACH_LIMIT_S then
            return true -- the hand may still be coming up
        end
        return false, "no phone in hand"
    end
    if Screen.entity ~= nil and Screen.entity ~= phone then
        return false, "the phone changed"
    end
    if Screen.state == "off" then
        local id = native("GRAPHICS::_ALLOCATE_RENDER_TARGET", "i32,i32,i32,b->i32",
            CONFIG.TARGET_W, CONFIG.TARGET_H, CONFIG.TARGET_FORMAT, false)
        if type(id) ~= "number" or id <= 0 then
            return false, "no render target (" .. tostring(id) .. ")"
        end
        Screen.state, Screen.id, Screen.entity, Screen.original, Screen.frames = "warming", id, phone, nil, 0
    end

    local current = target_of(phone)
    if Screen.state == "shown" then
        if current ~= Screen.reported then
            Screen.reported = current
            log("the phone now reports display " .. tostring(current))
        end
        -- Lost only if our number was seen and is gone, or a third one is there. The phone's old number
        -- alone means nothing: the game may go on reporting it while it shows ours.
        if current == Screen.id then
            Screen.confirmed = true
        elseif Screen.confirmed or (current ~= nil and current > 0 and current ~= Screen.original) then
            return false, "the game took its display back (" .. tostring(current) .. ")"
        end
    elseif Screen.frames >= CONFIG.WARM_FRAMES then
        if current ~= nil and current > 0 and current ~= Screen.id then
            Screen.original, Screen.confirmed, Screen.state = current, false, "shown"
            set_target(phone, Screen.id)
            log(string.format("display %d replaced by %d, read back at once: %s", current, Screen.id, tostring(target_of(phone))))
        elseif Screen.age > CONFIG.ATTACH_LIMIT_S then
            return false, "the phone has no display (" .. tostring(current) .. ")"
        end
    end

    local hud = native("HUD::GET_DEFAULT_SCRIPT_RENDERTARGET_RENDER_ID", "->i32")
    if type(hud) ~= "number" or hud < 0 or hud == Screen.id then
        return false, "no HUD target to go back to (" .. tostring(hud) .. ")"
    end
    Draw.begin_frame(dt)
    if Draw.backend() ~= "game" then
        keep_off_hud()
        return false, "game sprites unavailable (reload Scout to try again)"
    end
    local w, h = Draw.width(), Draw.height() -- the HUD's shape, for whatever draws next
    Draw.set_screen(CONFIG.TARGET_W, CONFIG.TARGET_H)
    native("HUD::SET_TEXT_RENDER_ID", "i32->", Screen.id)
    local ok, why = pcall(paint, dt)
    native("HUD::SET_TEXT_RENDER_ID", "i32->", hud) -- always, or the HUD would land on the phone
    local drew = Draw.count() > 0 -- nothing is drawn when two ticks share a game frame
    Draw.set_alpha(1)
    Draw.clip(nil)
    Draw.set_screen(w, h)
    Draw.end_frame()
    if Draw.backend() ~= "game" then
        keep_off_hud()
        return false, "game sprites failed (reload Scout to try again)"
    end
    if not ok then
        return false, "drawing failed: " .. tostring(why)
    end
    if drew then
        Screen.frames += 1
    end
    return true
end

-- Pages ----------------------------------------------------------------------

-- Units: the screen is 1080 high and about 618 wide.
local COLOR = {
    back = { 18, 21, 24 }, card = { 30, 35, 39 }, main = { 25, 66, 64 },
    ink = { 238, 242, 242 }, soft = { 148, 158, 162 }, teal = { 45, 196, 182 }, dark = { 14, 30, 30 },
}
local GLYPH = { pin = 0, add = 1, list = 2, star = 3, star_line = 4, chevron = 5, nav = 6, check = 7, cross = 8, circle = 9 }
local GLYPH_CELLS = 16
local MARGIN, CARD_H, CARD_STEP, LIST_TOP, LIST_ROWS = 32, 94, 108, 178, 7

local art = { icon = nil, glyphs = nil }
local view = { stack = {}, slide = 0, slide_from = 1, toast = nil, toast_time = 0, check = nil }

local function toast(text, good)
    view.toast, view.toast_good, view.toast_time = text, good, 2.2
end

local function page()
    return view.stack[#view.stack]
end

local function go(new)
    new.row, new.top = 1, 0
    table.insert(view.stack, new)
    view.slide, view.slide_from = 1, 1
    view.toast_time = 0
end

local function set_waypoint(place)
    native("HUD::_SET_NEW_WAYPOINT_AT_COORD", "f32,f32,f32,i32->", place.x, place.y, place.z, 0)
    view.check = { place = place, time = 0.6 } -- only says so once the map agrees
end

local function check_waypoint(dt)
    local c = view.check
    if c == nil then
        return
    end
    c.time -= dt
    if native("MAP::IS_WAYPOINT_ACTIVE", "->b") == true then
        local x, y = native("MAP::_GET_WAYPOINT_COORDS", "->v3")
        if finite(x) and finite(y) and math.abs(x - c.place.x) < 5 and math.abs(y - c.place.y) < 5 then
            view.check = nil
            log("waypoint set to " .. c.place.name)
            toast("Waypoint set", true)
            return
        end
    end
    if c.time <= 0 then
        view.check = nil
        log("the map did not take the waypoint for " .. c.place.name)
        toast("Couldn't set waypoint", false)
    end
end

local open_list, open_place

local function rows_of(p)
    if p.kind == "home" then
        return {
            { icon = "add", label = "Save Location", main = true, act = function()
                local place, why = Places.capture()
                toast(if place then place.name .. " saved" else why, place ~= nil)
            end },
            { icon = "list", label = "Saved Locations", side = tostring(#Places.list), act = function()
                open_list("Saved Locations", false)
            end },
            { icon = "star", label = "Favourites", side = tostring(#Places.favourites()), act = function()
                open_list("Favourites", true)
            end },
        }
    elseif p.kind == "list" then
        local rows = {}
        for _, place in ipairs(if p.favourites then Places.favourites() else Places.list) do
            table.insert(rows, {
                icon = if place.favourite then "star" else "pin",
                label = place.name,
                side = distance_text(place, view.here),
                act = function()
                    open_place(place)
                end,
            })
        end
        return rows
    end
    local place = p.place
    return {
        { icon = "nav", label = "Set Waypoint", main = true, act = function()
            set_waypoint(place)
        end },
        { icon = if place.favourite then "star" else "star_line",
            label = if place.favourite then "Remove Favourite" else "Add to Favourites",
            act = function()
                place.favourite = not place.favourite
                toast(if place.favourite then "Added to Favourites" else "Removed", true)
            end },
    }
end

open_list = function(title, favourites)
    go({ kind = "list", title = title, favourites = favourites })
end
open_place = function(place)
    go({ kind = "place", title = place.name, place = place })
end

local function glyph(name, x, y, size, color)
    local i = GLYPH[name]
    Draw.image(art.glyphs, x, y, size, size, color, { i / GLYPH_CELLS, 0, (i + 1) / GLYPH_CELLS, 1 })
end

-- One look for the selected button, whichever it is: bright teal, dark text, and a light outline
-- set off by a dark gap. Nothing else on a page is bright teal and filled, so it can't be mistaken.
local function draw_row(r, x, y, w, focused)
    local fill = if focused then COLOR.teal elseif r.main then COLOR.main else COLOR.card
    local ink = if focused then COLOR.dark else COLOR.ink
    local soft = if focused then COLOR.dark else COLOR.soft
    if focused then
        Draw.round_rect(x - 9, y - 9, w + 18, CARD_H + 18, 27, COLOR.ink)
        Draw.round_rect(x - 4, y - 4, w + 8, CARD_H + 8, 22, COLOR.back)
    end
    Draw.round_rect(x, y, w, CARD_H, 18, fill)
    glyph(r.icon, x + 24, y + 27, 42, if focused then COLOR.dark elseif r.main then COLOR.teal else COLOR.soft)
    Draw.text(r.label, x + 86, y + 33, { size = 29, color = ink, face = "bold", max_width = w - 220 })
    if r.side then
        Draw.text(r.side, x + w - 58, y + 36, { size = 24, color = soft, align = "right" })
        glyph("chevron", x + w - 48, y + 34, 28, soft)
    end
end

local PROMPTS = {
    playstation = { accept = "cross", back = "circle" },
    xbox = { accept = "btn_a", back = "btn_b" },
    keyboard = { accept = "Space", back = "Ctrl" }, -- as the game's own phone; Enter and Backspace work too
}

local function hint(action, text, x)
    local y, size = 1018, 36
    local kind = Input.prompts()
    local name = (PROMPTS[kind] or PROMPTS.xbox)[action]
    if kind == "playstation" then
        Draw.shape("circle", x, y, size, size, COLOR.ink)
        glyph(name, x + 7, y + 7, size - 14, COLOR.back)
        x += size
    elseif kind == "keyboard" then
        local w = Draw.measure(name, 20, "bold") + 24
        Draw.round_rect(x, y, w, size, 8, COLOR.ink)
        Draw.text(name, x + 12, y + 8, { size = 20, color = COLOR.back, face = "bold" })
        x += w
    elseif Draw.has_icon(name) then
        local w = Draw.button_size(name, size)
        Draw.icon(name, x, y, w, size)
        x += w
    end
    return x + 10 + Draw.text(text, x + 10, y + 6, { size = 23, color = COLOR.ink }) + 34
end

local function paint(dt)
    local W, p = Draw.width(), page()
    local rows = rows_of(p)
    view.slide = math.max(0, view.slide - dt / 0.16)
    view.toast_time = math.max(0, view.toast_time - dt)

    Draw.rect(0, 0, W, 1080, COLOR.back)
    Draw.text(clock_text(), 40, 24, { size = 23, color = COLOR.ink, face = "bold" })

    -- A new page slides in a little and fades, as the phone's own pages do.
    local eased = view.slide * view.slide
    local x, w = MARGIN + eased * 46 * view.slide_from, W - MARGIN * 2
    Draw.set_alpha(1 - eased)
    Draw.text(p.title, x + 10, 88, { size = 42, color = COLOR.ink, face = "bold", max_width = w - 20 })

    -- The home page is left empty below its three buttons, for a recent-location card with a photo.
    local top = LIST_TOP
    if p.kind == "place" then
        Draw.round_rect(x, top, w, 170, 18, COLOR.card)
        glyph("pin", x + 26, top + 45, 80, COLOR.teal)
        local far = distance_text(p.place, view.here)
        Draw.text(if far == "" then "Distance unavailable" else far .. " away", x + 130, top + 44,
            { size = 31, color = COLOR.ink, face = "bold", max_width = w - 150 })
        if p.place.time ~= "" then
            Draw.text("Saved at " .. p.place.time, x + 130, top + 90, { size = 24, color = COLOR.soft })
        end
        top += 194
    elseif p.kind == "list" and #rows == 0 then
        glyph(if p.favourites then "star_line" else "pin", W / 2 - 48, 420, 96, COLOR.card)
        Draw.text(if p.favourites then "No favourites yet" else "No saved locations", W / 2, 540,
            { size = 27, color = COLOR.soft, align = "center" })
    end
    for i = p.top + 1, math.min(#rows, p.top + LIST_ROWS) do
        draw_row(rows[i], x, top + (i - p.top - 1) * CARD_STEP, w, i == p.row)
    end
    Draw.set_alpha(1)

    if view.toast_time > 0 and view.toast then
        local a = math.min(1, view.toast_time / 0.25)
        local tw = Draw.measure(view.toast, 25, "bold")
        local icon_w = if view.toast_good then 42 else 0
        local bw = tw + icon_w + 56
        local bx = (W - bw) / 2
        Draw.set_alpha(a)
        Draw.round_rect(bx, 934, bw, 62, 31, { 52, 60, 65 })
        if view.toast_good then
            glyph("check", bx + 24, 949, 32, COLOR.teal)
        end
        Draw.text(view.toast, bx + 28 + icon_w, 949, { size = 25, color = COLOR.ink, face = "bold" })
        Draw.set_alpha(1)
    end

    local next_x = if #rows > 0 then hint("accept", "Select", 40) else 40
    hint("back", if #view.stack > 1 then "Back" else "Close", next_x)
end

-- App ------------------------------------------------------------------------

local app = {
    allowed = false, -- this is a sandbox session
    gate_wait = 0,
    id = nil, generation = nil, retry = 1, tries = 0,
    open = false, -- Scout is on the phone's display
    wait_accept = false, -- the press that opened Scout is still held
    grace = nil, -- after closing: seconds left of keeping Back from the game
    grace_total = 0,
    grace_frames = 0, -- frames since Back was last seen held
    trust_pause = true, -- see open_app
    cover = false, -- told VISE that the home screen is covered
}

local function phone_api()
    local g = vise.gameui
    if type(g) == "table" and type(g.phone) == "table" and type(g.phone.app_add) == "function" then
        return g, g.phone
    end
    return nil, nil
end

local function cover_home(on)
    if app.cover == on then
        return
    end
    app.cover = on
    local _, phone = phone_api()
    if phone and type(phone.overlay_set) == "function" then
        pcall(phone.overlay_set, CONFIG.OVERLAY_TOKEN, on, if on then "Scout" else nil)
    end
end

-- What the phone itself is doing under Scout. Only written to the log, and only when it changes:
-- it tells a phone that really locks or changes page from a display that shows the wrong picture.
-- Answers true when a call or an alert has come up since Scout was opened.
local function note_phone(moment)
    local busy = false
    local ok, text = pcall(function()
        local _, phone = phone_api()
        local s = phone.screen_state()
        busy = s.native_overlay_busy == true
        return string.format("home %s, call or alert %s, focus %s, home changes %s", tostring(s.home_active),
            tostring(s.native_overlay_busy), tostring(s.focused_app_kind), tostring(s.home_change_generation))
    end)
    text = if ok then text else "not known"
    if moment ~= nil or text ~= app.phone_text then
        log("phone " .. (moment or "changed under Scout") .. ": " .. text)
    end
    app.phone_text = text
    -- VISE may count Scout's own page as an overlay, so what is there in the first second is taken as normal.
    app.phone_checks = if moment ~= nil then 0 else (app.phone_checks or 0) + 1
    if app.phone_checks <= 4 then
        app.busy_before = busy
    end
    return busy and not app.busy_before
end

-- Moments when Scout must be off the screen. Each answers true or false in the game.
local function interrupted()
    if native("STREAMING::IS_PLAYER_SWITCH_IN_PROGRESS", "->b") == true then
        return "character switch"
    elseif native("DLC::GET_IS_LOADING_SCREEN_ACTIVE", "->b") == true then
        return "loading"
    elseif native("CAMERA::IS_SCREEN_FADED_OUT", "->b") == true then
        return "faded screen"
    elseif native("ANIMSCENE::_IS_CUTSCENE_PLAYING", "->b") == true then
        return "cutscene"
    end
    if app.trust_pause and native("MISC::_GET_PAUSE_STATE_FLAGS", "->b") == true then
        return "pause menu"
    end
    local ped = player_ped()
    if ped == nil then
        return "no player"
    elseif native("ENTITY::IS_ENTITY_DEAD", "h->b", ped) == true then
        return "death"
    elseif native("PLAYER::IS_PLAYER_BEING_ARRESTED", "h,b->b", ped, true) == true then
        return "arrest"
    end
    return nil
end

-- Loads one of Scout's pictures. After a reload the game may still have it under the same name.
local function load_picture(g, file, name)
    local ok, key, why = pcall(g.picture_load, "Scout/" .. file, name)
    if ok and type(key) == "string" then
        return { key = key, name = name }
    end
    why = tostring(if ok then why else key)
    if string.find(why, "already named", 1, true) then
        return { key = vise.mm3_64(name), name = name }
    end
    log_once("picture " .. file .. " not loaded: " .. why)
    return nil
end

local function register(dt)
    app.retry -= dt
    if app.retry > 0 or app.tries >= 30 then
        return
    end
    app.retry = 2
    local g, phone = phone_api()
    if phone == nil then
        app.tries = 30
        log("this VISE has no phone apps: Scout stays off")
        return
    end
    local ok, ready = pcall(g.available)
    if not (ok and ready == true) then
        return
    end
    app.tries += 1
    art.icon = art.icon or load_picture(g, "icon.png", "scout_app_icon")
    art.glyphs = art.glyphs or load_picture(g, "glyphs.png", "scout_app_glyphs")
    if art.icon == nil or art.glyphs == nil then
        return
    end
    local ok_add, id, why = pcall(phone.app_add, "scout_app", "Scout", art.icon.key)
    if ok_add and type(id) == "number" then
        app.id = id
        log("on the phone's home screen (app " .. id .. ")")
    else
        log_once("the phone refused the app: " .. tostring(if ok_add then why else id))
    end
end

local function open_app()
    -- An app can't be chosen on the phone while the game is paused. So a "paused" at this moment means
    -- something else, and must not keep Scout from opening.
    app.trust_pause = native("MISC::_GET_PAUSE_STATE_FLAGS", "->b") ~= true
    if not app.trust_pause then
        log_once("the game says paused with the phone in use: pause is not watched")
    end
    local why = interrupted()
    if why then
        log("not opened: " .. why)
        return
    end
    log("opened")
    app.phone_time = 0
    note_phone("at opening")
    log_once(string.format("pad: %s, \"%s\", through %s", pad_facts()))
    Input.setting = nil
    app.open, app.wait_accept, app.grace = true, true, nil
    Screen.age, Screen.frames, Screen.confirmed, Screen.reported = 0, 0, false, nil
    Input.reset()
    Input.seen = false
    table.clear(view.stack)
    view.toast_time, view.check = 0, nil
    go({ kind = "home", title = "Scout" })
    view.slide = 0
    cover_home(true)
end

-- by_player: back to the phone's home screen, so Back must not reach the game and put the phone away.
local function close_app(why, by_player)
    if not app.open then
        return
    end
    log("closed: " .. why)
    app.open = false
    view.check = nil
    Input.reset()
    Screen.release(false) -- first: whatever fails after this, the phone gets its display back
    pcall(note_phone, "at closing")
    if by_player then
        app.grace, app.grace_total, app.grace_frames = 0.2, 0, 0
    else
        app.grace = nil
        cover_home(false)
    end
end

local function handle_input()
    if app.wait_accept then
        app.wait_accept = down("accept")
        return
    end
    local p = page()
    local rows = rows_of(p)
    if Input.pressed.back then
        if #view.stack == 1 then
            close_app("back", true)
            return
        end
        table.remove(view.stack)
        view.slide, view.slide_from = 1, -1
        view.toast_time = 0
        local before = page()
        local count = #rows_of(before) -- a favourite may have gone from the list
        before.row = math.clamp(before.row, 1, math.max(1, count))
        before.top = math.clamp(before.top, 0, math.max(0, count - LIST_ROWS))
        return
    end
    if #rows == 0 then
        return
    end
    if Input.pressed.up then
        p.row = if p.row > 1 then p.row - 1 else #rows
    elseif Input.pressed.down then
        p.row = if p.row < #rows then p.row + 1 else 1
    elseif Input.pressed.accept and Screen.state == "shown" then
        rows[p.row].act()
    end
    if p.row <= p.top then
        p.top = p.row - 1
    elseif p.row > p.top + LIST_ROWS then
        p.top = p.row - LIST_ROWS
    end
end

local function poll_open()
    local _, phone = phone_api()
    if phone == nil then
        return false
    end
    local ok, opened, why = pcall(phone.app_poll, app.id)
    if ok and why == "not_found" then
        log("the phone lost the app: adding it again")
        app.id, app.retry, app.tries = nil, 1, 0
        return false
    end
    return ok and type(opened) == "number" and opened > 0
end

local function check_generation()
    local g = vise.gameui
    if type(g) ~= "table" or type(g.generation) ~= "function" then
        return
    end
    local ok, n = pcall(g.generation)
    if not ok or type(n) ~= "number" then
        return
    end
    if app.generation ~= nil and n ~= app.generation then
        log("VISE's phone support restarted")
        close_app("phone support restarted", false)
        app.id, app.retry, app.tries = nil, 1, 0
        art.icon, art.glyphs = nil, nil
    end
    app.generation = n
end

local since_check = 0

-- VISE runs its scripts in the story too, and has no way to ask which one was picked. Sandbox Mode does load the
-- .asi files of its own folder only when the sandbox is opened, so ScoutSandbox.asi is put there. It
-- writes a text at one address, and only if Sandbox Mode says "sandbox" (tools\make_marker.py).
-- VISE checks the read: with nothing there it answers nil.
local function sandbox_open()
    local ok, bytes = pcall(function()
        return vise.memory.read(CONFIG.SANDBOX_AT, #CONFIG.SANDBOX_TEXT)
    end)
    if not ok then
        log_once("the sandbox check failed: " .. tostring(bytes))
        return false
    end
    return type(bytes) == "buffer" and buffer.tostring(bytes) == CONFIG.SANDBOX_TEXT
end

-- In the story this is all Scout does: one read of 22 bytes a second. The answer can't go back to "story"
-- without restarting the game, so it is not asked again after a yes.
local function allowed(dt)
    if app.allowed then
        return true
    end
    app.gate_wait -= dt
    if app.gate_wait > 0 then
        return false
    end
    app.gate_wait = 1
    app.allowed = sandbox_open()
    log_once(if app.allowed then "Sandbox Mode is open: starting" else "off: this is not a Sandbox Mode session (yet)")
    return app.allowed
end

local function tick(dt)
    if not allowed(dt) then
        return
    end
    since_check += dt
    if since_check >= 1 then
        since_check = 0
        check_generation()
    end
    if not app.open and Screen.state ~= "off" then
        Screen.release(false)
    end
    if app.grace ~= nil then
        app.grace -= dt
        app.grace_total += dt
        app.grace_frames = if down("back") then 0 else app.grace_frames + 1
        if app.grace_total < 5 and (app.grace > 0 or app.grace_frames <= CONFIG.BACK_FRAMES) then
            Input.block()
        else
            app.grace = nil
            cover_home(false)
        end
    end
    if app.id == nil then
        register(dt)
        return
    end
    if not app.open then
        -- All that happens while Scout is closed: one question to VISE each frame. Not asked while the
        -- last closing finishes, so a quick press on the icon waits in VISE instead of being lost.
        if app.grace == nil and Screen.state == "off" and poll_open() then
            open_app()
        end
        if not app.open then
            return
        end
    end

    local why = interrupted()
    if why then
        close_app(why, false)
        return
    end
    Input.block()
    Input.sample(dt)
    if not Input.seen and Screen.age > CONFIG.NO_INPUT_LIMIT_S then
        close_app("no buttons could be read", false)
        return
    end
    app.phone_time += dt
    if app.phone_time >= 0.25 then
        app.phone_time = 0
        if note_phone(nil) then
            close_app("a call or an alert", false)
            return
        end
    end
    view.here = player_position()
    handle_input()
    if not app.open then
        return
    end
    check_waypoint(dt)
    local ok, lost = Screen.draw(dt, paint)
    if not ok then
        close_app(lost, false)
    end
end

vise.on_tick(function(dt)
    if not vise.native.available() then
        return
    end
    dt = if finite(dt) then math.clamp(dt, 0, 0.25) else 0.033
    local ok, why = pcall(tick, dt)
    if not ok then
        pcall(close_app, "error", false)
        pcall(log_once, "error: " .. tostring(why))
    end
end)

vise.on_unload(function(reason)
    log("unloading: " .. tostring(reason))
    if reason == "shutdown" then
        return -- the game is closing: nothing can be called any more
    end
    app.open = false
    pcall(Screen.release, true)
    pcall(cover_home, false)
    local g, phone = phone_api()
    if phone and app.id ~= nil then
        pcall(phone.app_remove, app.id)
    end
    if g and type(g.picture_release) == "function" then
        for _, picture in pairs(art) do
            pcall(g.picture_release, picture.key)
        end
    end
end)

log(VERSION .. " loaded")
