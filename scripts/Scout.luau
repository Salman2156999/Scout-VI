--!nonstrict
-- Scout 0.2.0: save places from the in-game phone. VISE 0.9.10, offline build 1.0.2.1.
--
-- How it works, top to bottom:
--   Places  the saved locations, their file and its backup, and their names
--   Input   reads the pad itself, and keeps the same buttons from the game while Scout is open
--   Screen  makes a picture of our own (a render target) and puts it on the phone model's display
--   Pages   what is drawn into that picture
--   App     the tile on the phone's home screen, opening, closing and safety
--
-- Only for Sandbox Mode: until its marker is found (see sandbox_open), Scout does nothing at all.
-- Rule for every failure: give the phone its own screen back. Scout never draws on the HUD.

local VERSION = "0.2.0"
local Draw = require("ui_kit_draw")

local CONFIG = {
    MAX_HELD = 400, -- what a file may hold: two lists joined can be longer than MAX_PLACES
    MAX_PLACES = 200,
    NAME_TYPED = 28, -- letters in a name the player types
    NAME_KEPT = 48, -- letters in any name kept: a street's can be longer than a typed one
    AREA_LIMIT_M = 2000, -- further than this from any known point, a place has no area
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

local CATEGORIES = {
    { id = "general", label = "General", icon = "spot" },
    { id = "properties", label = "Properties", icon = "house" },
    { id = "shops", label = "Shops", icon = "bag" },
    { id = "vehicles", label = "Vehicles", icon = "car" },
    { id = "hideouts", label = "Hideouts", icon = "hide" },
    { id = "scenic", label = "Scenic", icon = "scenic" },
    { id = "activities", label = "Activities", icon = "flag" },
    { id = "custom", label = "Custom", icon = "tag" },
}
local SORTS = { newest = "Newest", nearest = "Nearest", oldest = "Oldest" }
local NEXT_SORT = { newest = "nearest", nearest = "oldest", oldest = "newest" }

local function category_of(place)
    for _, c in ipairs(CATEGORIES) do
        if c.id == place.category then
            return c
        end
    end
    return CATEGORIES[1]
end

-- locked: why nothing may be saved, or nil. Until the files have been read to the end, saving would wipe them.
-- copying: the backup answered when the files were read, so it may be replaced. main_out: Scout.json couldn't be written.
-- In a file, "partial" says that the other file missed what is in it. Such files are joined when both can be read.
-- list: newest first. made: how many were ever saved; a place's id is its number, so ids also give the order.
local Places = { list = {}, made = 0, sort = "newest", seq = 0, loaded = false, locked = nil,
    copying = false, main_out = false }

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

-- Storage: Scout's own file, scripts/.data/Scout.json, and a second copy that ScoutBackup.luau keeps. The
-- game's saves are never touched. VISE replaces a file in one step, and stops writing to a damaged one.

local FORMAT = 1 -- of the saved data. A newer one is left alone
local PART = 40 -- places sent to the backup in one call

-- Asks ScoutBackup.luau. Gives its answer, and "failed" or "absent" when there was none.
local function backup(name, ...)
    local full = "scout_backup." .. name
    local there = false
    local ok, answer = pcall(function(...)
        there = vise.exports.has(full) == true
        return if there then vise.exports.call(full, ...) else nil
    end, ...)
    if not ok then
        log_once("the backup failed: " .. tostring(answer))
        return nil, "failed"
    end
    return answer, if there then nil else "absent"
end

-- How many letters, or nil when it isn't proper UTF-8. VISE's Luau has no utf8 library.
local function letters_in(text)
    if not string.find(text, "[\128-\255]") then
        return #text
    end
    local n, i = 0, 1
    while i <= #text do
        local b = string.byte(text, i)
        local size = if b < 0x80 then 1 elseif b >= 0xC2 and b < 0xE0 then 2 elseif b >= 0xE0 and b < 0xF0 then 3 elseif b >= 0xF0 and b < 0xF5 then 4 else 0
        if size == 0 or i + size - 1 > #text then
            return nil
        end
        for k = i + 1, i + size - 1 do
            local c = string.byte(text, k)
            if c < 0x80 or c > 0xBF then
                return nil
            end
        end
        n, i = n + 1, i + size
    end
    return n
end

local function clean_text(text, limit)
    if type(text) ~= "string" or #text > limit * 4 or string.find(text, "%c") then
        return nil
    end
    local n = letters_in(text)
    text = string.match(text, "^%s*(.-)%s*$") :: string
    return if n and n <= limit and text ~= "" then text else nil
end

-- One place as read from a file, or nil when it makes no sense.
local function checked(p)
    if type(p) ~= "table" or not (finite(p.x) and finite(p.y) and finite(p.z) and finite(p.id)) then
        return nil
    end
    local name = clean_text(p.name, CONFIG.NAME_KEPT)
    if name == nil then
        return nil
    end
    return {
        id = p.id, name = name, custom = p.custom == true, street = clean_text(p.street, CONFIG.NAME_KEPT),
        area = clean_text(p.area, CONFIG.NAME_KEPT), category = category_of(p).id, favourite = p.favourite == true,
        x = p.x, y = p.y, z = p.z, time = if type(p.time) == "number" and p.time > 0 then p.time else nil,
    }
end

-- What a file held: its good places, and whether that was all of it.
local function read_copy(head, raw)
    if type(head) ~= "table" or type(head.format) ~= "number" then
        return nil
    end
    local copy = { head = head, list = {}, newer = head.format > FORMAT, seq = if finite(head.seq) then head.seq else 0 }
    local seen, made = {}, 0
    for _, p in ipairs(if type(raw) == "table" then raw else {}) do
        local place = checked(p)
        if place and not seen[place.id] and #copy.list < CONFIG.MAX_HELD then
            seen[place.id] = true
            made = math.max(made, place.id)
            table.insert(copy.list, place)
        end
    end
    table.sort(copy.list, function(a, b)
        return a.id > b.id
    end)
    copy.made = math.max(made, if finite(head.made) then head.made else 0)
    copy.complete = head.count == #copy.list
    copy.partial = head.partial == true
    return copy
end

local function read_backup()
    local head, failed = backup("head")
    if type(head) ~= "table" then
        return nil, failed
    end
    local raw = {}
    for from = 1, CONFIG.MAX_HELD, PART do
        local part, trouble = backup("read", from, PART)
        if type(part) ~= "table" then
            return nil, trouble or "failed" -- half a copy must not pass for the copy
        elseif #part == 0 then
            break
        end
        for _, p in ipairs(part) do
            table.insert(raw, p)
        end
    end
    return read_copy(head, raw)
end

-- Two copies that each have something the other lacks: both are kept. What only `begun` has comes after the
-- places of `old`, with new ids. A place in both is taken from the later copy.
local function joined(begun, old)
    local all = { head = begun.head, list = table.clone(old.list), made = math.max(begun.made, old.made), seq = begun.seq }
    local function spot(p)
        return p.x .. " " .. p.y .. " " .. p.z
    end
    local at, taken, left_out, shared = {}, {}, 0, 0
    for i, p in ipairs(all.list) do
        at[spot(p)], taken[string.lower(p.name)] = i, true
    end
    for i = #begun.list, 1, -1 do -- oldest first
        local place = begun.list[i]
        local same = at[spot(place)]
        if same then
            shared += 1
            if begun.seq > old.seq then
                place.id = all.list[same].id
                all.list[same] = place
            end
        elseif #all.list < CONFIG.MAX_HELD then
            all.made += 1
            place.id = all.made
            if not place.custom then
                local base, n = place.street or place.area or "Location", 1
                while taken[string.lower(place.name)] do
                    n += 1
                    place.name = base .. " " .. n
                end
            end
            taken[string.lower(place.name)] = true
            table.insert(all.list, place)
        else
            left_out += 1
        end
    end
    if left_out > 0 then
        log("no room for " .. left_out .. " of the places")
    end
    -- Bad entries of `begun` may be among what `old` still has. That can't be told when each went its own way.
    local missing = if begun.complete then 0 elseif begun.partial or old.partial then math.huge else begun.head.count - #begun.list
    all.complete = left_out == 0 and old.complete and #old.list - shared >= missing
    table.sort(all.list, function(a, b)
        return a.id > b.id
    end)
    return all
end

-- Which list to go on with.
local function choose(main, second)
    if main == nil or second == nil then
        return main or second
    elseif main.partial or second.partial then
        return if main.partial then joined(main, second) else joined(second, main)
    elseif main.seq == second.seq and (main.complete or second.complete) then
        return if main.complete then main else second
    end
    local later, earlier = if main.seq >= second.seq then main else second, if main.seq >= second.seq then second else main
    return if later.complete then later else joined(later, earlier)
end

local function new_head(partial)
    Places.seq += 1
    return { format = FORMAT, seq = Places.seq, made = Places.made, sort = Places.sort, count = #Places.list,
        prompts = Places.prompts, partial = if partial then true else nil }
end

local function send_backup(head)
    local copied = Places.copying and backup("begin", head) == true
    for from = 1, #Places.list, PART do
        copied = copied and backup("add", table.move(Places.list, from, math.min(#Places.list, from + PART - 1), 1, {})) == true
    end
    return copied and backup("commit") == true
end

-- Writes both copies. Gives false when neither could be written. The backup goes first, so that the main file can
-- say whether the backup has it too.
function Places.save()
    if Places.locked then
        return false
    end
    local head = new_head(Places.main_out)
    local copied = send_backup(head)
    if not copied then
        log_once("no backup copy was written (is ScoutBackup.luau installed?)")
    else
        -- The copy must be in the other script's file. Its key showing up in Scout's own would mean it isn't.
        local fine, here = pcall(function()
            return vise.storage.get("backup")
        end)
        if fine and here ~= nil then
            log_once("the backup went into Scout's own file: there is no second copy")
        end
    end
    local ok, kept = pcall(function()
        local data = table.clone(head)
        data.partial = if copied then nil else true
        data.places = Places.list
        return vise.storage.set("scout", data)
    end)
    kept = ok and kept == true
    if not kept then
        log_once("scripts/.data/Scout.json could not be written: the backup is used")
        if copied and not Places.main_out then
            send_backup(new_head(true)) -- once more, now saying that the main file missed it
        end
    end
    Places.main_out = not kept
    return kept or copied
end

-- Reads both copies, once, the first time Scout is opened. Gives what to tell the player, if anything.
function Places.load()
    if Places.loaded then
        return Places.locked
    end
    Places.loaded = true
    Places.locked = "Couldn't read locations" -- until the end is reached, whatever stops this
    local ok, raw, prompts = pcall(function()
        return vise.storage.get("scout"), vise.storage.get("prompts")
    end)
    if not ok then
        error("Scout.json: " .. tostring(raw), 0) -- can't be read is not the same as empty
    end
    Places.prompts = prompts
    raw = if type(raw) == "table" then raw else nil
    local main = if raw then read_copy(raw, raw.places) else nil
    local second, failed = read_backup()
    if failed == "failed" and not (main and main.complete) then
        error("the main file is no complete list, and the backup doesn't answer", 0)
    end
    Places.copying = failed == nil
    if (main and main.newer) or (second and second.newer) then
        Places.locked = "Saved by a newer Scout"
        log("the saved locations are from a newer Scout: left alone, and nothing is saved")
        return Places.locked
    end
    local best = choose(main, second)
    if best == nil then
        Places.locked = nil
        log("the list is empty so far")
        return nil
    end
    Places.list, Places.made, Places.seq = best.list, best.made,
        math.max(best.seq, if main then main.seq else 0, if second then second.seq else 0)
    Places.sort = if SORTS[best.head.sort] then best.head.sort else "newest"
    Places.prompts = if Places.prompts ~= nil then Places.prompts else best.head.prompts
    log(string.format("%d saved locations read (%s)", #best.list, if best == main then "main file" elseif best == second then "backup" else "both files joined"))
    Places.locked = nil
    if best == main and best.complete then
        if Places.copying and (second == nil or not second.complete or second.seq < main.seq) then
            Places.save() -- the backup was missing or behind
        end
        return nil
    end
    Places.save()
    return if not best.complete then "Some locations were lost" elseif best == main then nil else "Restored from backup"
end

-- Names ----------------------------------------------------------------------

local areas = nil -- { { name, x, y }, ... }, read the first time a place is saved

-- The town or neighbourhood whose point of the map is nearest. About 9 in 10 right when
-- measured (see docs/ENGINEERING.md); wrong mostly near a border.
local function area_at(here)
    if areas == nil then
        areas = {}
        local ok, points = pcall(require, "scout_areas")
        if not ok or type(points) ~= "table" then
            log_once("no list of areas: " .. tostring(points))
            points = {}
        end
        for name, text in pairs(points) do
            for x, y in string.gmatch(text, "(%-?%d+) (%-?%d+)") do
                table.insert(areas, { name, tonumber(x), tonumber(y) })
            end
        end
    end
    local best, name = CONFIG.AREA_LIMIT_M ^ 2, nil
    for _, p in ipairs(areas) do
        local d = (p[2] - here.x) ^ 2 + (p[3] - here.y) ^ 2
        if d < best then
            best, name = d, p[1]
        end
    end
    return name
end

-- The street's name in the game's language, or nil.
local function street_at(here)
    local street, crossing, text = buffer.create(16), buffer.create(16), buffer.create(256)
    native("PATH::GET_STREET_NAME_AT_COORD", "v3,buf,buf->", here.x, here.y, here.z, street, crossing)
    local key = buffer.readu32(street, 0)
    if key == 0 or key == 0xFFFFFFFF then
        return nil
    end
    local n = native("VISE::_GET_TEXT_LABEL", "u32,buf,i32->i32", key, text, 256)
    if type(n) ~= "number" or n < 2 or n > 255 then
        log_once(string.format("street %08X has no text", key))
        return nil
    end
    local name = string.match(buffer.readstring(text, 0, n), "^[^%z]*") :: string
    name = string.gsub(name, "~[^~]*~", "")
    if not string.find(name, "%a") or string.find(name, "[~_<>]") or string.find(name, "^0[xX]") or string.upper(name) == "NULL" then
        log_once(string.format("street %08X: \"%s\" is not used as a name", key, name))
        return nil
    end
    return clean_text(name, CONFIG.NAME_KEPT - 6) -- leaves room for a number
end

-- The name as it is, or with the first free number: "Shore Court", "Shore Court 2", ...
local function free_name(base, except)
    local taken = {}
    for _, p in ipairs(Places.list) do
        if p ~= except then
            taken[string.lower(p.name)] = true
        end
    end
    local name, n = base, 1
    while taken[string.lower(name)] do
        n += 1
        name = base .. " " .. n
    end
    return name
end

local function auto_name(place)
    local base = place.street or place.area
    return free_name(base or "Location " .. place.id, place)
end

-- Saves where the player is. Gives the place, or nil and what to tell the player.
function Places.capture()
    if Places.locked then
        return nil, Places.locked
    elseif #Places.list >= CONFIG.MAX_PLACES then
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
    local ok, now = pcall(function()
        return vise.time.now()
    end)
    Places.made += 1
    local place = {
        id = Places.made, name = "", custom = false, street = street_at(here), area = area_at(here),
        category = "general", favourite = false,
        x = math.round(here.x * 100) / 100, y = math.round(here.y * 100) / 100, z = math.round(here.z * 100) / 100,
        time = if ok and type(now) == "number" then now else nil,
    }
    place.name = auto_name(place)
    table.insert(Places.list, 1, place)
    log(string.format("saved %s (street %s, area %s) at %.1f, %.1f, %.1f", place.name, tostring(place.street),
        tostring(place.area), place.x, place.y, place.z))
    return place, if Places.save() then nil else "Not saved to disk"
end

-- An empty name gives the place its automatic one back.
function Places.rename(place, text)
    local name = clean_text(text, CONFIG.NAME_KEPT)
    place.custom = name ~= nil
    place.name = name or auto_name(place)
    return Places.save()
end

function Places.remove(place)
    local i = table.find(Places.list, place)
    if i then
        table.remove(Places.list, i)
    end
    return Places.save()
end

-- A new list in the order chosen. Without a position, "nearest" falls back to newest first.
function Places.sorted(favourites, here)
    local out = {}
    for _, p in ipairs(Places.list) do
        if p.favourite or not favourites then
            table.insert(out, p)
        end
    end
    if Places.sort == "oldest" then
        table.sort(out, function(a, b)
            return a.id < b.id
        end)
    elseif Places.sort == "nearest" and here then
        local far = {}
        for _, p in ipairs(out) do
            far[p] = distance(p, here)
        end
        table.sort(out, function(a, b)
            return if far[a] == far[b] then a.id > b.id else far[a] < far[b]
        end)
    end
    return out
end

function Places.favourite_count()
    local n = 0
    for _, p in ipairs(Places.list) do
        n += if p.favourite then 1 else 0
    end
    return n
end

-- Input ----------------------------------------------------------------------

-- Scout reads the pad directly, so it still sees the buttons after telling the game to ignore them.
local BUTTONS = {
    up = { pad = "DPAD_UP", key = "UP", repeats = true },
    down = { pad = "DPAD_DOWN", key = "DOWN", repeats = true },
    left = { pad = "DPAD_LEFT", key = "LEFT", repeats = true },
    right = { pad = "DPAD_RIGHT", key = "RIGHT", repeats = true },
    accept = { pad = "A", key = "ENTER", key2 = "SPACE" }, -- Space and Ctrl: the phone's own keys
    back = { pad = "B", key = "BACKSPACE", key2 = "CTRL" },
    erase = { pad = "X", key = "BACKSPACE", repeats = true }, -- used while typing a name; Backspace is not Back then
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

local Input = { held = {}, pressed = {}, seen = false, device = nil, typing = false, rubbing = false }

-- Is it held, and on what? The keyboard is asked first: a keyboard-to-pad mapper presses both.
local function down(action)
    local b = BUTTONS[action]
    local ok, yes = pcall(vise.input.is_down, b.key)
    if Input.typing and action == "back" then
        local pad_ok, pad = pcall(vise.input.pad_is_down, b.pad)
        if ok and yes == true then
            Input.rubbing = true
        elseif not (pad_ok and pad == true) then
            Input.rubbing = false
        end
        if Input.rubbing then
            return false, "keyboard" -- Backspace erases here, even if a mapper also presses the pad's B, and lets go later
        end
        ok, yes = false, false
    end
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
        if not ok or saved == nil then
            saved = Places.prompts -- the file is damaged: the backup knows it too
        end
        if (saved == "playstation" or saved == "xbox") then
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
    Input.typing = false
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
    red = { 226, 92, 84 }, red_back = { 62, 32, 32 },
}
-- The cell of each picture in glyphs.png: two rows of 16 (tools/make_art.py)
local GLYPH = { pin = 0, add = 1, list = 2, star = 3, star_line = 4, chevron = 5, nav = 6, check = 7, cross = 8, circle = 9,
    house = 10, bag = 11, car = 12, hide = 13, scenic = 14, flag = 15,
    tag = 16, pencil = 17, trash = 18, sort = 19, spot = 20, erase = 21, shift = 22, square = 23 }
local MARGIN, CARD_H, CARD_STEP, TOP, BOTTOM = 32, 94, 108, 178, 914
local PLACE_H, PLACE_STEP = 110, 126 -- a saved place in a list; on the home page they are a little lower

local art = { icon = nil, glyphs = nil }
local view = { stack = {}, slide = 0, slide_from = 1, toast = nil, toast_time = 0, check = nil }

local function toast(text, good)
    view.toast, view.toast_good, view.toast_time = text, good, 2.2
end

-- After a change: "good" when it is on the disk, or else a warning. The change itself stays for the session.
local function toast_saved(text, saved)
    toast(if saved then text else "Not saved to disk", saved)
end

local function page()
    return view.stack[#view.stack]
end

local function go(new)
    new.row, new.top = new.row or 1, 0
    table.insert(view.stack, new)
    view.slide, view.slide_from = 1, 1
    view.toast_time = 0
    Input.typing = new.kind == "rename"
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

local open_list, open_place, back

-- The rows of a page, made once and kept in p.rows until something changes them (p.rows = nil).
-- A row with .place is a saved location; .h and .step are its height and the way to the next one.
local function rows_of(p)
    if p.rows then
        return p.rows
    end
    local rows = {}
    if p.kind == "home" then
        rows = {
            { icon = "add", label = "Save Location", main = true, act = function()
                local place, why = Places.capture()
                toast(if place and not why then place.name .. " saved" else why, place ~= nil and why == nil)
                p.rows = nil
            end },
            { icon = "list", label = "Saved Locations", side = tostring(#Places.list), act = function()
                open_list("Saved Locations", false)
            end },
            { icon = "star", label = "Favourites", side = tostring(Places.favourite_count()), act = function()
                open_list("Favourites", true)
            end },
        }
        for i = 1, math.min(3, #Places.list) do
            local place = Places.list[i]
            table.insert(rows, { place = place, h = 102, step = 116, title = if i == 1 then "Recently saved" else nil,
                act = function()
                    open_place(place)
                end })
        end
    elseif p.kind == "list" then
        local places = Places.sorted(p.favourites, view.here)
        if #places > 0 then
            table.insert(rows, { icon = "sort", label = "Sort", side = SORTS[Places.sort], act = function()
                Places.sort = NEXT_SORT[Places.sort]
                Places.save()
                p.rows = nil
            end })
        end
        for _, place in ipairs(places) do
            table.insert(rows, { place = place, short = true, h = PLACE_H, step = PLACE_STEP, act = function()
                open_place(place)
            end })
        end
    elseif p.kind == "place" then
        local place = p.place
        local category = category_of(place)
        rows = {
            { icon = "nav", label = "Set Waypoint", main = true, act = function()
                set_waypoint(place)
            end },
            { icon = if place.favourite then "star" else "star_line",
                label = if place.favourite then "Remove Favourite" else "Add to Favourites",
                act = function()
                    place.favourite = not place.favourite
                    toast_saved(if place.favourite then "Added to Favourites" else "Removed", Places.save())
                    p.rows = nil
                end },
            { icon = "pencil", label = "Rename", act = function()
                go({ kind = "rename", title = "Rename", place = place, text = place.name, line = 2, column = 1 })
            end },
            { icon = category.icon, label = "Category", side = category.label, act = function()
                go({ kind = "category", title = "Category", place = place, row = table.find(CATEGORIES, category) })
            end },
            { icon = "trash", label = "Delete", act = function()
                go({ kind = "delete", title = "Delete location?", place = place })
            end },
        }
    elseif p.kind == "category" then
        for _, c in ipairs(CATEGORIES) do
            table.insert(rows, { category = c, act = function()
                p.place.category = c.id
                local saved = Places.save()
                back(1)
                toast_saved(c.label, saved)
            end })
        end
    elseif p.kind == "delete" then
        rows = {
            { icon = "check", label = "Keep it", act = function()
                back(1)
            end },
            { icon = "trash", label = "Delete", danger = true, act = function()
                local saved = Places.remove(p.place)
                log("deleted " .. p.place.name)
                back(2)
                toast_saved("Location deleted", saved)
            end },
        }
    end
    p.rows = rows
    return rows
end

-- The y of each row in sight, by number. Turns the list until the selected row is among them.
local function layout(p, rows)
    local top = if p.kind == "place" then TOP + 194 elseif p.kind == "delete" then TOP + 230 else TOP
    p.top = math.clamp(p.top, 0, math.max(0, p.row - 1))
    while true do
        local at, y = {}, top
        for i = p.top + 1, #rows do
            local r = rows[i]
            y += if r.title then 66 else 0
            if y + (r.h or CARD_H) > BOTTOM then
                break
            end
            at[i] = y
            y += r.step or CARD_STEP
        end
        if at[p.row] or p.top >= p.row - 1 then
            return at
        end
        p.top += 1
    end
end

-- Back by so many pages. What is on the page returned to may have changed.
back = function(pages)
    for _ = 1, math.min(pages, #view.stack - 1) do
        table.remove(view.stack)
    end
    view.slide, view.slide_from = 1, -1
    view.toast_time = 0
    if Input.typing then
        Input.typing = false
        Input.held.back = { time = 0, next = 0 } -- a Backspace still held from erasing is not a new Back
    end
    local p = page()
    local chosen = p.rows and p.rows[p.row] and p.rows[p.row].place
    p.rows = nil
    local rows = rows_of(p)
    p.row = math.clamp(p.row, 1, math.max(1, #rows))
    for i, r in ipairs(rows) do
        if chosen ~= nil and r.place == chosen then
            p.row = i -- the order may be another now: stay on the same place
        end
    end
end

-- A list starts on its first place, not on Sort.
open_list = function(title, favourites)
    local p = { kind = "list", title = title, favourites = favourites, row = 2 }
    p.row = math.min(2, math.max(1, #rows_of(p)))
    go(p)
end
open_place = function(place)
    go({ kind = "place", place = place })
end

local function glyph(name, x, y, size, color)
    local i = GLYPH[name]
    local u, v = i % 16, i // 16
    Draw.image(art.glyphs, x, y, size, size, color, { u / 16, v / 2, (u + 1) / 16, (v + 1) / 2 })
end

-- One look for whatever is selected: bright teal (red for Delete), and a light outline set off by a dark
-- gap. Nothing else on a page is filled and bright, so it can't be mistaken.
local function plate(x, y, w, h, r, focused, fill, bright)
    if focused then
        Draw.round_rect(x - 9, y - 9, w + 18, h + 18, r + 9, COLOR.ink)
        Draw.round_rect(x - 4, y - 4, w + 8, h + 8, r + 4, COLOR.back)
    end
    Draw.round_rect(x, y, w, h, r, if focused then bright or COLOR.teal else fill)
end

local function draw_row(r, x, y, w, focused)
    plate(x, y, w, CARD_H, 18, focused, if r.danger then COLOR.red_back elseif r.main then COLOR.main else COLOR.card,
        if r.danger then COLOR.red else nil)
    local soft = if focused then COLOR.dark else COLOR.soft
    glyph(r.icon, x + 24, y + 27, 42, if focused then COLOR.dark elseif r.danger then COLOR.red elseif r.main then COLOR.teal else COLOR.soft)
    Draw.text(r.label, x + 86, y + 33, { size = 29, color = if focused then COLOR.dark elseif r.danger then COLOR.red else COLOR.ink,
        face = "bold", max_width = w - 220 })
    if r.side then
        Draw.text(r.side, x + w - 58, y + 36, { size = 24, color = soft, align = "right" })
        glyph("chevron", x + w - 48, y + 34, 28, soft)
    end
end

-- Its area and category, without saying the name twice.
local function about(place, short)
    local area = if place.area ~= place.name then place.area else nil
    local category = category_of(place).label
    return if area == nil then category elseif short then area else area .. "  ·  " .. category
end

local function draw_place(place, x, y, w, h, focused, short)
    plate(x, y, w, h, 18, focused, COLOR.card)
    local b = h - 28
    local tx, tw = x + b + 32, w - b - 170
    local soft = if focused then COLOR.dark else COLOR.soft
    Draw.round_rect(x + 14, y + 14, b, b, 15, if focused then COLOR.dark else COLOR.main)
    glyph(category_of(place).icon, x + b / 2 - 5, y + h / 2 - 19, 38, COLOR.teal)
    Draw.text(place.name, tx, y + h / 2 - 32, { size = 27, color = if focused then COLOR.dark else COLOR.ink, face = "bold", max_width = tw })
    Draw.text(about(place, short), tx, y + h / 2 + 5, { size = 21, color = soft, max_width = tw })
    Draw.text(distance_text(place, view.here), x + w - 24, y + h / 2 - 13, { size = 23, color = soft, align = "right" })
    if place.favourite then
        glyph("star", x + b + 1, y + 7, 24, if focused then COLOR.ink else COLOR.teal)
    end
end

local PROMPTS = {
    playstation = { accept = "cross", back = "circle", erase = "square" },
    xbox = { accept = "btn_a", back = "btn_b", erase = "btn_x" },
    keyboard = { accept = "Space", back = "Ctrl", erase = "Backspace" }, -- as the game's own phone; Enter works too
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

-- The phone's keyboard -------------------------------------------------------

-- The game has no known text box, so Scout draws its own keys. One plate a row, not one a key: the drawing
-- library puts at most 360 pieces on the screen in a frame, and every letter is one.
local KEYS = { "1234567890", "qwertyuiop", "asdfghjkl'", "zxcvbnm,.-" }
local WIDE = { { id = "shift", from = 1, to = 2 }, { id = "space", from = 3, to = 6 }, { id = "erase", from = 7, to = 8 }, { id = "done", from = 9, to = 10 } }

local function wide_key(column)
    for _, k in ipairs(WIDE) do
        if column <= k.to then
            return k
        end
    end
    return WIDE[#WIDE]
end

local function erase(p)
    p.text = string.gsub(p.text, "[^\128-\191][\128-\191]*$", "") -- the last letter, all its bytes
end

local function write(p, letter)
    if (letters_in(p.text) or 0) < CONFIG.NAME_TYPED then
        p.text ..= letter
        p.shift = nil
    end
end

-- Capitals: when Shift was chosen, and for the first letter unless it was chosen there.
local function capital(p)
    return if p.shift ~= nil then p.shift else p.text == ""
end

local function press_key(p)
    if p.line <= #KEYS then
        local letter = string.sub(KEYS[p.line], p.column, p.column)
        write(p, if capital(p) then string.upper(letter) else letter)
        return
    end
    local id = wide_key(p.column).id
    if id == "shift" then
        p.shift = not capital(p)
    elseif id == "space" then
        if p.text ~= "" then
            write(p, " ")
        end
    elseif id == "erase" then
        erase(p)
    else
        local saved = Places.rename(p.place, p.text)
        log("renamed to " .. p.place.name)
        back(1)
        toast_saved("Renamed", saved)
    end
end

local function type_input(p)
    local pressed = Input.pressed
    if pressed.erase then
        erase(p)
    elseif pressed.up then
        p.line = (p.line - 2) % (#KEYS + 1) + 1
    elseif pressed.down then
        p.line = p.line % (#KEYS + 1) + 1
    elseif pressed.left or pressed.right then
        local from, to = p.column, p.column
        if p.line > #KEYS then
            local k = wide_key(p.column)
            from, to = k.from, k.to
        end
        p.column = if pressed.left then (from - 2) % 10 + 1 else to % 10 + 1
    elseif pressed.accept and Screen.state == "shown" then
        press_key(p)
    end
end

local function draw_keyboard(p, x, w)
    Draw.round_rect(x, 190, w, 100, 18, COLOR.card)
    local tw = Draw.text(p.text, x + 28, 222, { size = 33, color = COLOR.ink, face = "bold", max_width = w - 60 })
    Draw.rect(x + 32 + tw, 218, 3, 44, COLOR.teal)
    Draw.text(string.format("%d / %d", letters_in(p.text) or 0, CONFIG.NAME_TYPED), x + w - 24, 302, { size = 21, color = COLOR.soft, align = "right" })
    local key_w, upper = w / 10, capital(p)
    for line, letters in ipairs(KEYS) do
        local y = 372 + (line - 1) * 92
        Draw.round_rect(x, y, w, 82, 14, COLOR.card)
        for column = 1, 10 do
            local kx, focused = x + (column - 1) * key_w, line == p.line and column == p.column
            if focused then
                plate(kx + 2, y + 4, key_w - 4, 74, 12, true)
            end
            local letter = string.sub(letters, column, column)
            Draw.text(if upper then string.upper(letter) else letter, kx + key_w / 2, y + 22,
                { size = 31, color = if focused then COLOR.dark else COLOR.ink, face = "bold", align = "center" })
        end
    end
    local y = 740
    for _, k in ipairs(WIDE) do
        local kx, kw = x + (k.from - 1) * key_w, (k.to - k.from + 1) * key_w
        local focused = p.line > #KEYS and wide_key(p.column) == k
        local done = k.id == "done"
        plate(kx + 3, y + 3, kw - 6, 76, 14, focused, if done then COLOR.main else COLOR.card)
        local color = if focused then COLOR.dark elseif done or (k.id == "shift" and upper) then COLOR.teal else COLOR.soft
        if k.id == "shift" or k.id == "erase" then
            glyph(k.id, kx + kw / 2 - 20, y + 21, 40, color)
        else
            Draw.text(if done then "Done" else "space", kx + kw / 2, y + 26, { size = 26, color = color, face = "bold", align = "center" })
        end
    end
    Draw.text("Leave it empty for the automatic name", x + w / 2, 862, { size = 23, color = COLOR.soft, align = "center" })
end

local function draw_categories(p, rows, x, w)
    local cw, ch = (w - 18) / 2, 170
    for i, r in ipairs(rows) do
        local cx, cy, focused = x + (i - 1) % 2 * (cw + 18), TOP + (i - 1) // 2 * (ch + 18), i == p.row
        plate(cx, cy, cw, ch, 20, focused, COLOR.card)
        glyph(r.category.icon, cx + cw / 2 - 34, cy + 26, 68, if focused then COLOR.dark else COLOR.teal)
        Draw.text(r.category.label, cx + cw / 2, cy + 112, { size = 26, color = if focused then COLOR.dark else COLOR.ink, face = "bold", align = "center" })
        if r.category == category_of(p.place) then
            glyph("check", cx + cw - 46, cy + 14, 30, if focused then COLOR.dark else COLOR.teal)
        end
    end
end

local function saved_text(place)
    if place.time == nil then
        return nil
    end
    local ok, text = pcall(function()
        return vise.time.date("%d %b %Y, %H:%M", place.time)
    end)
    return if ok and type(text) == "string" then "Saved " .. text else nil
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
    Draw.text(p.title or p.place.name, x + 10, 88, { size = 42, color = COLOR.ink, face = "bold", max_width = w - 20 })

    if p.kind == "place" then
        local place = p.place
        local category = category_of(place)
        Draw.round_rect(x, TOP, w, 170, 18, COLOR.card)
        Draw.round_rect(x + 24, TOP + 32, 106, 106, 22, COLOR.main)
        glyph(category.icon, x + 47, TOP + 55, 60, COLOR.teal)
        Draw.text(place.area or category.label, x + 156, TOP + 30, { size = 31, color = COLOR.ink, face = "bold", max_width = w - 180 })
        local far = distance_text(place, view.here)
        Draw.text((if far == "" then "Distance unavailable" else far .. " away") .. (if place.area then "  ·  " .. category.label else ""),
            x + 156, TOP + 73, { size = 24, color = COLOR.soft, max_width = w - 180 })
        local when = saved_text(place)
        if when then
            Draw.text(when, x + 156, TOP + 108, { size = 22, color = COLOR.soft })
        end
    elseif p.kind == "delete" then
        draw_place(p.place, x, TOP + 12, w, PLACE_H, false)
        Draw.text("This can't be undone.", x + 10, TOP + 158, { size = 26, color = COLOR.soft })
    elseif p.kind == "list" and #rows == 0 then
        glyph(if p.favourites then "star_line" else "pin", W / 2 - 48, 420, 96, COLOR.card)
        Draw.text(if p.favourites then "No favourites yet" else "No saved locations", W / 2, 540,
            { size = 27, color = COLOR.soft, align = "center" })
    end
    if p.kind == "rename" then
        draw_keyboard(p, x, w)
    elseif p.kind == "category" then
        draw_categories(p, rows, x, w)
    else
        for i, y in pairs(layout(p, rows)) do
            local r = rows[i]
            if r.title then
                Draw.text(r.title, x + 10, y - 44, { size = 25, color = COLOR.soft, face = "bold" })
            end
            if r.place then
                draw_place(r.place, x, y, w, r.h, i == p.row, r.short)
            else
                draw_row(r, x, y, w, i == p.row)
            end
        end
    end
    Draw.set_alpha(1)

    if view.toast_time > 0 and view.toast then
        local a = math.min(1, view.toast_time / 0.25)
        local icon_w = if view.toast_good then 42 else 0
        local tw = math.min(Draw.measure(view.toast, 25, "bold"), W - 80 - icon_w - 56)
        local bw = tw + icon_w + 56
        local bx = (W - bw) / 2
        Draw.set_alpha(a)
        Draw.round_rect(bx, 934, bw, 62, 31, { 52, 60, 65 })
        if view.toast_good then
            glyph("check", bx + 24, 949, 32, COLOR.teal)
        end
        Draw.text(view.toast, bx + 28 + icon_w, 949, { size = 25, color = COLOR.ink, face = "bold", max_width = tw + 2 })
        Draw.set_alpha(1)
    end

    if p.kind == "rename" then
        hint("erase", "Erase", hint("back", "Cancel", hint("accept", "Type", 40)))
    else
        hint("back", if #view.stack > 1 then "Back" else "Close", if #rows > 0 then hint("accept", "Select", 40) else 40)
    end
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
    view.here = player_position()
    local read, news = pcall(Places.load)
    if not read then
        log("the saved locations could not be read, so nothing is saved: " .. tostring(news))
        news = Places.locked
    end
    go({ kind = "home", title = "Scout" })
    view.slide = 0
    if news then
        log(news)
        toast(news, news == "Restored from backup")
    end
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
    local p, pressed = page(), Input.pressed
    if pressed.back then
        if #view.stack == 1 then
            close_app("back", true)
        else
            back(1)
        end
        return
    elseif p.kind == "rename" then
        type_input(p)
        return
    end
    local rows = rows_of(p)
    if #rows == 0 then
        return
    end
    local n = #rows
    if p.kind == "category" then -- two columns
        if pressed.up or pressed.down then
            p.row = (p.row - 1 + (if pressed.up then -2 else 2)) % n + 1
        elseif pressed.left or pressed.right then
            p.row = if p.row % 2 == 1 then p.row + 1 else p.row - 1
        end
    elseif pressed.up then
        p.row = if p.row > 1 then p.row - 1 else n
    elseif pressed.down then
        p.row = if p.row < n then p.row + 1 else 1
    end
    if pressed.accept and Screen.state == "shown" then
        rows[p.row].act()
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
