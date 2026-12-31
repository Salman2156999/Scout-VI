local passed, failed = 0, 0
local function case(name, opts, body)
    if ONLY ~= "" and name ~= ONLY then return end
    local w = Mock.new(opts)
    local ok, e = pcall(function() if not w.opts.no_backup then load_backup(w.backup, nil) end load_scout(w.vise, w.opts.areas) w.run(1.3) body(w) end)
    local why = if ok then nil else tostring(e)
    if w.hud_draws > 0 then why = (why or "") .. " | drew " .. w.hud_draws .. " pieces on the HUD" end
    if #w.violations > 0 then why = (why or "") .. " | " .. table.concat(w.violations, "; ") end
    if why then failed += 1 print("FAIL  " .. name .. ": " .. why)
        for i = math.max(1, #w.logs - 10), #w.logs do print("        " .. w.logs[i]) end
    else passed += 1 print("ok    " .. name) end
end
-- everything given back: the phone's display, the picture, the buttons, the home screen
local function clean(w)
    assert(not w.shown(), "the phone's own display is not back") assert(w.live() == 0, "a render target was left")
    assert(not w.cover, "home screen still covered") assert(not w.blocking("INPUT_PHONE"), "buttons still kept from the game")
end
local function dump(w, page)
    for _, s in w.last do local t = {} for i = 1, 15 do t[i] = tostring(s[i]) end print("SPRITE " .. page .. " " .. table.concat(t, " ")) end
end
local function save(w, x) w.x = x w.press("A") end

case("the tile is added once, with Scout's own icon", {}, function(w)
    w.run(5) assert(w.tile_adds == 1) assert(w.tiles[55][2] == "Scout" and w.tiles[55][3] == "0xK_scout_app_icon") end)
case("closed: one question a frame, nothing drawn, nothing blocked", {}, function(w)
    w.run(1) local c, p, f = w.calls, w.polls, w.frame w.run(3)
    assert(w.calls == c, "native calls while closed") assert(w.polls - p == w.frame - f) assert(w.allocs == 0) end)
case("opens on the phone's display and closes back to the phone", {}, function(w)
    w.open() assert(w.shown() and w.cover and w.blocking("INPUT_PHONE_CANCEL")) w.press("B", 1) clean(w) assert(w.frees == 1) end)
case("the press that opens Scout doesn't press Save Location", {}, function(w)
    w.pad.A = true w.clicks = 1 w.run(2) assert(not w.has("saved")) w.pad.A = nil w.run(0.1) w.press("A") assert(w.has("saved Location 1")) end)
case("Back is kept from the game until it is let go", {}, function(w)
    w.open() w.pad.B = true w.run(1.5) assert(not w.shown() and w.blocking("INPUT_CELLPHONE_CANCEL"), "Back reached the phone")
    w.pad.B = nil w.run(0.5) clean(w) end)
case("walking, steering, throttle, brake and camera stay free", {}, function(w)
    w.open() for _, n in { "INPUT_MOVE_LR", "INPUT_MOVE_UD", "INPUT_LOOK_LR", "INPUT_VEH_ACCELERATE", "INPUT_VEH_BRAKE" } do assert(not w.blocking(n), n) end end)
case("saves, lists newest first, views, sets the waypoint", {}, function(w)
    w.open() save(w, 100) save(w, 500) w.press("DPAD_DOWN") w.press("A", 0.4) w.press("DPAD_DOWN") w.press("A", 0.4) w.press("A", 0.3)
    assert(w.way and w.way[1] == 100 and w.way[2] == 200, "wrong place") assert(w.has("waypoint set to Location 1")) end)
case("a waypoint the map refuses is not reported as set", { no_way = true }, function(w)
    w.open() save(w, 100) w.press("DPAD_DOWN") w.press("A", 0.4) w.press("A", 0.4) w.press("A", 1) assert(w.has("did not take") and not w.has("waypoint set")) end)
case("a waypoint already there doesn't count as ours", { no_way = true }, function(w)
    w.way = { 9, 9 } w.open() save(w, 100) w.press("DPAD_DOWN") w.press("A", 0.4) w.press("A", 0.4) w.press("A", 1) assert(not w.has("waypoint set")) end)
case("favourites: add, find, remove, and the list shrinks under it", {}, function(w)
    w.open() save(w, 100) w.press("DPAD_DOWN") w.press("A", 0.4) w.press("A", 0.4) w.press("DPAD_DOWN") w.press("A") assert(w.disk.Scout.scout.places[1].favourite) w.press("B", 0.3) w.press("B", 0.3)
    w.press("DPAD_DOWN") w.press("A", 0.4) w.press("A", 0.4) w.press("DPAD_DOWN") w.press("A") assert(not w.disk.Scout.scout.places[1].favourite) w.press("B", 0.3) w.press("A", 0.3) w.press("DPAD_UP")
    assert(w.shown()) assert(not w.has("error")) end)
case("the same place isn't saved twice", {}, function(w) w.open() save(w, 100) save(w, 101) assert(not w.has("Location 2")) end)
case("no position: says so, saves nothing", { no_coords = true }, function(w) w.open() w.press("A") assert(not w.has("saved")) end)
case("full at 200, and the piece budget holds on a full list", {}, function(w)
    w.open() for i = 1, 203 do save(w, i * 1000) end assert(w.has("Location 200 ") and not w.has("Location 201"))
    w.press("DPAD_DOWN") w.press("A", 0.4) for _ = 1, 60 do w.press("DPAD_DOWN", 0.04) end w.press("DPAD_UP") w.run(0.3)
    print("info  most sprites in one frame: " .. w.peak) assert(w.peak <= 300, "too many: " .. w.peak) end)
case("places are still there after closing and opening again", {}, function(w)
    w.open() save(w, 100) w.press("B", 1) w.open() w.press("DPAD_DOWN") w.press("A", 0.4) w.press("A", 0.4) w.press("A", 0.3) assert(w.way and w.way[1] == 100) end)
case("200 openings leave nothing behind", {}, function(w)
    for _ = 1, 200 do w.open() assert(w.shown()) w.press("B", 0.6) end clean(w) assert(w.allocs == 200 and w.frees == 200) end)
case("opened again at once", {}, function(w) w.open() w.pad.B = true w.run(0.04) w.pad.B = nil w.clicks = 1 w.run(1.5) assert(w.shown()) w.press("B", 1) clean(w) end)
for _, f in { "switch", "loading", "faded", "cutscene", "dead", "arrest", "paused" } do
    case("interrupted by " .. f, {}, function(w) w.open() w.flags[f] = true w.run(0.5) clean(w)
        if f ~= "paused" then w.clicks = 1 w.run(0.3) assert(not w.shown(), "opened during it") end w.flags[f] = nil w.open() assert(w.shown(), "never opens again") end)
end
case("the phone is put away or deleted", {}, function(w) w.open() w.gone = Mock.PHONE w.hand = nil w.targets[Mock.PHONE] = 7 w.run(0.5) clean(w) end)
case("the player is another ped with another phone", {}, function(w) w.open() w.hand = Mock.OTHER w.model = "0xBB" w.run(0.5) assert(w.live() == 0 and not w.shown()) end)
case("a call takes the display: Scout steps aside and doesn't fight it", {}, function(w)
    w.open() w.targets[Mock.PHONE] = 99 w.run(0.5) assert(w.targets[Mock.PHONE] == 99 and w.live() == 0 and w.has("took its display back")) end)
case("the phone comes up late", {}, function(w) w.hand = nil w.open() w.hand = Mock.PHONE w.run(0.5) assert(w.shown()) end)
case("no phone at all", {}, function(w) w.hand = nil w.open() w.run(2) clean(w) assert(w.has("no phone in hand")) end)
case("no render target to be had", { no_target = true }, function(w) w.open() clean(w) assert(w.has("no render target")) end)
case("sprites fail: closes, and nothing lands on the HUD", { sprite_fault = true }, function(w) w.open() w.run(3) clean(w) end)
case("the phone won't give our display up: left alone, not freed", { stuck = true }, function(w)
    w.open() w.press("B", 3) assert(w.live() == 1 and w.has("left a 3 MB picture")) end)
case("nothing can be read from the pad: closes by itself", {}, function(w) w.clicks = 1 w.run(25) clean(w) assert(w.has("no buttons")) end)
case("keyboard works too", {}, function(w) w.open() w.keys.ENTER = true w.run(0.1) w.keys.ENTER = nil w.run(0.1) assert(w.has("saved")) end)
case("reloaded while open", {}, function(w) w.open() w.unload("reload") assert(not w.shown() and w.live() == 1 and not w.cover and not w.tiles[55] and w.released["0xK_scout_app_icon"]) end)
case("reloaded just after closing", {}, function(w) w.open() w.pad.B = true w.run(0.04) w.unload("removed") assert(not w.shown() and w.live() == 1 and not w.cover) end)
case("the game closes: no calls at all", {}, function(w) w.open() local c = w.calls w.unload("shutdown") assert(w.calls == c) w.targets[Mock.PHONE] = 7 end)
case("pictures already in the game after a reload", { named = true }, function(w) assert(w.tiles[55] and w.tiles[55][3] == "0xMM_scout_app_icon") end)
case("pictures missing: no tile, said once", { no_art = true }, function(w) w.run(90) assert(not w.tiles[55]) local n = 0 for _, l in w.logs do if string.find(l, "icon.png", 1, true) then n += 1 end end assert(n == 1) end)
case("phone support not ready yet: waits", { offline = true }, function(w) w.run(120) assert(w.tile_adds == 0) w.opts.offline = false w.run(3) assert(w.tile_adds == 1) end)
case("phone support restarts while open", {}, function(w) w.open() w.generation = 2 w.tiles = {} w.run(4) clean(w) assert(w.tile_adds == 2) w.open() assert(w.shown()) end)
case("reloaded long after closing: nothing left", {}, function(w) w.open() w.press("B", 1) w.unload("reload") assert(w.live() == 0) end)
case("closed before it was ever shown", {}, function(w) w.clicks = 1 w.run(0.066) assert(not w.shown() and w.live() == 1) w.flags.switch = true w.run(0.5) clean(w) end)
case("slow frames: Back still kept from the game after it is let go", {}, function(w)
    for _, dt in { 0.05, 0.1, 0.15, 0.25 } do w.open() w.pad.B = true w.run(1, dt) w.pad.B = nil
        for i = 1, 3 do w.run(dt, dt) assert(w.blocking("INPUT_CELLPHONE_CANCEL"), "leaked on frame " .. i .. " at " .. dt) end w.run(1) clean(w) end end)
case("the game doesn't answer about the display: nothing is freed", {}, function(w)
    w.open() w.no_answer = true w.run(3) assert(w.live() == 1 and w.has("left a 3 MB picture")) w.targets[Mock.PHONE] = 7 end)
case("the phone is deleted with its handle still in the hand", {}, function(w) w.open() w.hand = nil w.gone = Mock.PHONE w.run(1) assert(w.live() == 0 and not w.cover) end)
case("a long, unexpected error: the phone still gets its display back", {}, function(w)
    w.open() w.vise.gameui = setmetatable({}, { __index = function() error(string.rep("x", 400)) end }) w.run(3)
    assert(not w.shown() and w.live() == 0 and w.has("error: ") and not w.blocking("INPUT_PHONE")) end)
case("the game goes on reporting the old display: Scout stays open, and gives it back", { blind = true }, function(w)
    w.open() w.run(10) assert(w.shown(), "closed by itself") w.press("A") assert(w.has("saved Location 1")) w.press("B", 1) clean(w)
    for _ = 1, 20 do w.open() w.run(2) assert(w.shown()) w.press("B", 0.6) clean(w) end assert(w.allocs == w.frees) end)
case("the same, reloaded while open", { blind = true }, function(w) w.open() w.run(2) w.unload("reload") assert(not w.shown() and w.live() == 1) end)
case("the same, and a call takes the display", { blind = true }, function(w)
    w.open() w.run(2) w.targets[Mock.PHONE] = 99 w.run(1) assert(w.targets[Mock.PHONE] == 99 and w.has("took its display back (99)") and w.live() == 0) end)
case("a call, when the display number tells nothing", { blind = true }, function(w)
    w.open() w.run(2) assert(w.shown()) w.phone_state = { home_active = true, native_overlay_busy = true } w.run(1) assert(w.has("a call or an alert"), "the call was not noticed") clean(w) end)
case("an alert that was there before Scout opened doesn't close it", {}, function(w)
    w.phone_state = { home_active = true, native_overlay_busy = true } w.open() w.run(2) assert(w.shown()) w.press("B", 1) clean(w) end)
case("the game answers 0 for our display: stays, and gives it back", { zero = true }, function(w) w.open() w.run(3) assert(w.shown(), "closed by itself") w.press("B", 1) clean(w) end)
case("the game puts its own display back after showing ours", {}, function(w)
    w.open() w.targets[Mock.PHONE] = 7 w.run(1) assert(w.has("took its display back (7)")) clean(w) end)
case("Scout's own page counted as an overlay doesn't close it", {}, function(w)
    w.open() w.phone_state = { home_active = true, native_overlay_busy = true } w.run(4) assert(w.shown(), "closed by its own page") w.press("B", 1) clean(w) end)
-- the story: no tile, no picture, no native, no button, and one read a second
local function inert(w) assert(w.tile_adds == 0 and w.polls == 0 and w.calls == 0 and w.allocs == 0 and next(w.blocked) == nil and not w.cover) end
case("in the story Scout does nothing", { story = true }, function(w)
    w.clicks = 1 w.pad.A = true w.run(60) inert(w) assert(w.reads <= 63, w.reads .. " reads") assert(#w.logs == 2, "log lines: " .. #w.logs) w.unload("reload") inert(w) end)
case("the sandbox is picked later: Scout starts then, and stays on", { story = true }, function(w)
    w.run(5) inert(w) w.sandbox = true w.run(3) assert(w.tile_adds == 1) w.open() assert(w.shown()) w.press("B", 1) clean(w)
    local r = w.reads w.run(5) assert(w.reads == r, "still asking") end)
case("something else at that address: stays off", { story = true }, function(w) w.sandbox = true w.mark = "SOMETHING-ELSE-AT-THIS" w.run(5) inert(w) end)
case("no memory reads in this VISE: stays off", { story = true }, function(w) w.vise.memory = nil w.run(5) inert(w) assert(w.has("sandbox check failed"), "the failed check is not in the log") end)
-- what is drawn on the last frame: the picture, its colour and its slice of the glyph sheet
local function cells(w) local t = {} for _, s in w.last do if s[1] == "0xK_scout_app_glyphs" then t[math.floor(s[12] * 16 + 0.5) + (if s[13] > 0.25 then 16 else 0)] = true end end return t end
case("button names follow the device in use", {}, function(w)
    w.open() local c = cells(w) assert(c[8] and c[9], "no Cross and Circle on a DualSense")
    w.key("DOWN") c = cells(w) assert(not c[8] and not c[9], "pad names after a key")
    w.press("DPAD_DOWN") assert(cells(w)[8], "not back after the pad")
    w.pad_kind = "xbox" w.run(0.1) assert(not cells(w)[8]) w.pad_kind = "dualshock" w.run(0.1) assert(cells(w)[8]) end)
case("a DualSense handed on as an Xbox pad: by its name, or by the player's setting", {}, function(w)
    w.pad_kind = "xbox" w.open() assert(not cells(w)[8]) w.pad_label = "DualSense Wireless Controller" w.run(0.1) assert(cells(w)[8], "no Cross for a DualSense")
    w.pad_label = nil w.press("B", 1) w.saved = { prompts = "playstation" } w.open() assert(cells(w)[8] and cells(w)[9], "no Cross and Circle by the setting")
    w.key("DOWN") assert(not cells(w)[8], "keyboard keeps its own keys") w.press("DPAD_UP") assert(cells(w)[8]) end)
case("the phone's own keys, Space and Ctrl, even when they also press the pad", {}, function(w)
    w.open() w.keys.SPACE = true w.pad.A = true w.run(0.07) w.keys.SPACE = nil w.run(0.07) w.pad.A = nil w.run(0.1)
    assert(w.has("saved Location 1") and #w.logs > 0) local n = 0 for _, l in w.logs do if string.find(l, "saved Loc", 1, true) then n += 1 end end assert(n == 1, "pressed twice")
    assert(not cells(w)[8], "pad names after a key") w.keys.CTRL = true w.pad.B = true w.run(0.5) assert(w.blocking("INPUT_PHONE_CANCEL")) w.keys.CTRL = nil w.pad.B = nil w.run(1) clean(w) end)
case("what the phone does under Scout is logged once per change", {}, function(w)
    w.open() w.run(3) assert(not w.has("changed under Scout")) w.phone_state = { home_active = false } w.run(3)
    local n = 0 for _, l in w.logs do if string.find(l, "changed under Scout", 1, true) then n += 1 end end assert(n == 1 and w.shown(), n) end)
case("no phone state in this VISE: still works", {}, function(w) w.vise.gameui.phone.screen_state = nil w.vise.storage = nil w.open() w.run(1) assert(w.shown()) w.press("B", 1) clean(w) end)
case("no way to ask the pad's kind: still opens", {}, function(w) w.vise.input.pad_type = nil w.open() assert(w.shown() and not cells(w)[8]) w.press("B", 1) clean(w) end)
case("every selected button looks the same, and only one is selected", {}, function(w)
    -- outline and filled button: the two wide middle pieces in those colours
    local function look() local ring, fill = 0, 0 for _, s in w.last do if s[5] > 0.7 and s[6] > 0.05 then
        if s[8] == 238 and s[9] == 242 then ring += 1 elseif s[8] == 45 and s[9] == 196 then fill += 1 end end end return ring, fill end
    w.open() for _ = 1, 3 do local r, f = look() assert(r == 1 and f == 1, r .. " outlines, " .. f .. " filled") w.press("DPAD_DOWN") end
    save(w, 100) w.press("DPAD_DOWN") w.press("A", 0.5) for _ = 1, 2 do local r, f = look() assert(r == 1 and f == 1) w.press("A", 0.5) w.press("DPAD_DOWN") end end)
case("a message doesn't follow to another page", {}, function(w)
    w.open() save(w, 100) assert(cells(w)[7]) w.press("DPAD_DOWN") w.press("A", 0.3) assert(not cells(w)[7], "the message is still there") end)
case("the game always says paused: Scout opens all the same", {}, function(w) w.flags.paused = true w.open() assert(w.shown(), "did not open") assert( w.has("pause is not watched")) w.press("B", 1) clean(w) end)
-- 0.2: saved to disk, backup, names, categories, managing
local function again(w, o) o = o or {} o.disk = o.disk or w.disk local n = Mock.new(o) if not o.no_backup then load_backup(n.backup, nil) end
    load_scout(n.vise, o.areas) n.run(1.3) n.open() assert(#n.violations == 0, table.concat(n.violations, "; ")) return n end
local function kept(w, file) return if file then w.disk[file].backup else w.disk.Scout.scout end
local function names(w) local t = {} for _, p in kept(w).places do table.insert(t, p.name) end return table.concat(t, ",") end
local function to_place(w) w.press("DPAD_DOWN") w.press("A", 0.4) w.press("A", 0.4) end -- from home, one row down: the list's first place
local function row(w, n) for _ = 1, n do w.press("DPAD_DOWN") end w.press("A", 0.4) end
case("kept over a restart, with favourite, category and order", {}, function(w)
    w.open() save(w, 100) save(w, 500) to_place(w) row(w, 1) w.press("DPAD_DOWN") row(w, 1) w.press("DPAD_DOWN") w.press("DPAD_RIGHT") w.press("A", 0.4)
    local p = kept(w).places[1] assert(p.favourite and p.category == "vehicles", p.category) assert(names(w) == "Location 2,Location 1" and names(w, "ScoutBackup"))
    local n = again(w) assert(n.has("2 saved locations read (main file)")) save(n, 900) assert(names(n) == "Location 3,Location 2,Location 1") assert(kept(n).places[2].category == "vehicles") end)
case("nothing is read or written until Scout is opened, nor while it is just looked at", {}, function(w)
    w.run(5) assert(w.writes == 0) w.open() w.press("DPAD_DOWN") w.press("A", 0.4) w.run(3) w.press("B", 0.4) w.press("B", 1) assert(w.writes == 0) w.open() save(w, 100) assert(w.writes == 2, w.writes) w.run(5) assert(w.writes == 2) end)
case("the main file is damaged: read from the backup, and still saved", {}, function(w)
    w.open() save(w, 100) save(w, 500) local n = again(w, { disk = w.disk, broken = { Scout = true } }) assert(n.has("Restored from backup") and n.has("2 saved locations read (backup)"))
    save(n, 900) assert(#n.disk.ScoutBackup.backup.places == 3) local m = again(n, { disk = n.disk, broken = { Scout = true } }) assert(m.has("3 saved locations read (backup)"))
    local k = again(n, { disk = n.disk }) assert(k.has("3 saved locations read (both files joined)") and #k.disk.Scout.scout.places == 3, "the later copy wins") end)
case("the main file is gone: written again from the backup", {}, function(w)
    w.open() save(w, 100) w.disk.Scout = nil local n = again(w) assert(n.has("Restored") and #kept(n).places == 1) end)
case("the backup is damaged or gone: Scout goes on, and makes it again", {}, function(w)
    w.open() save(w, 100) local n = again(w, { disk = w.disk, broken = { ScoutBackup = true } }) assert(n.has("(main file)") and not n.has("Restored")) save(n, 500) assert(n.has("no backup copy"))
    w.disk.ScoutBackup = nil local m = again(w) assert(#m.disk.ScoutBackup.backup.places == #kept(m).places) end)
case("both damaged: says it isn't saved, and keeps working", { broken = { Scout = true, ScoutBackup = true } }, function(w)
    w.open() save(w, 100) assert(w.has("saved Location 1") and w.has("could not be written")) to_place(w) assert(w.shown() and not w.has("error")) end)
case("no backup script: works with one file", { no_backup = true }, function(w)
    w.open() save(w, 100) assert(#kept(w).places == 1 and w.has("no backup copy")) local n = again(w, { no_backup = true }) assert(n.has("1 saved locations read (main file)")) end)
case("nonsense inside the file: the good places are kept, or the whole backup", {}, function(w)
    w.open() save(w, 100) save(w, 500) local s = kept(w) s.places[1].x = "here" local n = again(w) assert(n.has("(backup)") and #kept(n).places == 2)
    kept(n).places[1] = 7 n.disk.ScoutBackup = nil local m = again(n, { disk = n.disk, no_backup = true }) assert(m.has("Some locations were lost") and #kept(m).places == 1)
    for _, bad in { "text", 5, {}, { format = "x" }, { format = 1 }, { format = 1, places = 3 }, { format = 1, places = { { x = 0 / 1, y = 1, z = 1, id = 1 } }, count = 1 } } do
        local k = again(w, { disk = { Scout = { scout = bad } } }) save(k, 100) assert(k.has("saved Location") and not k.has("error"), "stopped by bad data") end end)
local function thirty(w) w.open() for i = 1, 30 do save(w, i * 100) end end
local function fresh(w, o) o = o or {} o.disk = w.disk local n = Mock.new(o) if not o.no_backup then load_backup(n.backup, nil) end load_scout(n.vise) n.run(1.3) return n end
local function both(n, main, second) assert(#n.disk.Scout.scout.places == main and #n.disk.ScoutBackup.backup.places == second, "now " .. #n.disk.Scout.scout.places .. " and " .. #n.disk.ScoutBackup.backup.places) end
case("the main file can't be asked: not taken for an empty one", {}, function(w)
    thirty(w) w.disk.ScoutBackup = nil local n = fresh(w) local get = n.vise.storage.get n.vise.storage.get = function() error("stopped") end n.open() n.vise.storage.get = get
    save(n, 9000) n.press("B", 1) n.open() save(n, 9500) assert(#kept(n).places == 30, "wiped") assert(n.shown() and n.has("could not be read") and n.writes == 0) end)
case("main file damaged and the backup's answer fails: nothing is written", {}, function(w)
    thirty(w) local n = fresh(w, { broken = { Scout = true } }) local call, first = n.vise.exports.call, true n.vise.exports.call = function(...) if first then first = false error("stopped") end return call(...) end
    n.open() for i = 1, 40 do save(n, 9000 + i * 10) end both(n, 30, 30) end)
case("the backup's answer breaks off half way: not taken for all of it", {}, function(w)
    w.open() for i = 1, 100 do save(w, i * 100) end local n = fresh(w, { broken = { Scout = true } }) local call = n.vise.exports.call
    n.vise.exports.call = function(name, from, ...) if name == "scout_backup.read" and from > 40 then error("stopped") end return call(name, from, ...) end n.open() n.vise.exports.call = call save(n, 90000) both(n, 100, 100) end)
case("a damaged main file doesn't replace a good backup that didn't answer", {}, function(w)
    thirty(w) for i = 1, 20 do kept(w).places[i].x = "bad" end local n = fresh(w) local call, first = n.vise.exports.call, true n.vise.exports.call = function(...) if first then first = false error("stopped") end return call(...) end
    n.open() for i = 1, 3 do save(n, 9000 + i * 100) end both(n, 30, 30) end)
case("the backup script comes late, and the player goes on saving", {}, function(w)
    w.open() for i = 1, 5 do save(w, i * 100) end local n = fresh(w, { broken = { Scout = true }, no_backup = true }) n.open() save(n, 9000) load_backup(n.backup, nil)
    for i = 1, 12 do save(n, 9000 + i * 100) end both(n, 5, 5) end)
case("no backup script and a damaged main file: later both lists are kept", {}, function(w)
    thirty(w) for i = 1, 20 do kept(w).places[i].x = "bad" end local n = fresh(w, { no_backup = true }) n.open() assert(n.has("Some locations were lost")) for i = 1, 3 do save(n, 9000 + i * 100) end
    local again_without = fresh(n, { no_backup = true }) again_without.open() assert(not again_without.has("Some locations were lost"), "says it every time") save(again_without, 9500)
    local m = fresh(n) m.open() both(m, 34, 34) assert(m.has("34 saved locations read (both files joined)")) assert(not kept(m).partial) save(m, 9900) both(m, 35, 35) end)
for _, new in { 2, 5 } do case("main file lost, backup script away, " .. new .. " places saved: none of the old or new are dropped", {}, function(w)
    w.open() for i = 1, 3 do save(w, i * 100) end w.disk.Scout = nil local n = fresh(w, { no_backup = true }) n.open() for i = 1, new do save(n, 9000 + i * 100) end
    local m = fresh(n) m.open() both(m, 3 + new, 3 + new) local ids = {} for _, p in kept(m).places do assert(not ids[p.id], "same id twice") ids[p.id] = true end
    local last = fresh(m) last.open() assert(last.has((3 + new) .. " saved locations read (main file)")) end) end
local function two_lists(w, seq) -- the backup has three; the main file has the third at the same spot, renamed, and a new one with a used id and name
    w.open() for i = 1, 3 do save(w, i * 100) end local m = w.disk.Scout.scout local new = table.clone(m.places[3])
    new.id, new.x = 3, 9000 local mine = table.clone(m.places[1]) mine.id, mine.name, mine.custom = 2, "Mine", true
    m.places, m.count, m.seq, m.partial = { new, mine }, 2, seq, true local n = fresh(w) n.open() local ids = {} for _, p in kept(n).places do table.insert(ids, p.id) end
    assert(#n.disk.ScoutBackup.backup.places == 4, "the backup refused the joined list")
    local again_same = fresh(n) again_same.open() assert(again_same.has("4 saved locations read (main file)"), "a place was lost at the next opening: ids " .. table.concat(ids, ",")) assert(table.concat(ids, ",") == "4,3,2,1", "ids " .. table.concat(ids, ",")) return names(n) end
case("joined lists: the same place once, as in the later list; own ids, names and order", {}, function(w) local n = two_lists(w, 50) assert(n == "Location 4,Mine,Location 2,Location 1", "names " .. n) end)
case("joined lists: an older name doesn't come back", {}, function(w) local n = two_lists(w, 1) assert(not string.find(n, "Mine"), "names " .. n) end)
case("joining more places than Scout takes: all kept, but no new ones", {}, function(w)
    w.open() for i = 1, 198 do save(w, i * 100) end w.disk.Scout = nil local n = fresh(w, { no_backup = true }) n.open() for i = 1, 4 do save(n, 90000 + i * 100) end
    local m = fresh(n) m.open() both(m, 202, 202) save(m, 99999) both(m, 202, 202) local k = fresh(m) k.open() assert(k.has("202 saved locations read (main file)")) end)
case("the backup can't be read once, and the main file is gone: nothing is dropped later", {}, function(w)
    for _, new in { 3, 40 } do local a = Mock.new({}) load_backup(a.backup, nil) load_scout(a.vise) a.run(1.3) thirty(a) a.disk.Scout = nil
        local n = fresh(a, { broken = { ScoutBackup = true } }) n.open() for i = 1, new do save(n, 9000 + i * 100) end n.broken.ScoutBackup = nil
        local m = fresh(n) m.open() both(m, 30 + new, 30 + new) assert(not kept(m).partial and not m.disk.ScoutBackup.backup.partial) end end)
case("each file misses a session of its own: both sessions are kept", {}, function(w)
    thirty(w) local a = fresh(w, { broken = { Scout = true } }) a.open() for i = 1, 5 do save(a, 9000 + i * 100) end assert(#a.disk.ScoutBackup.backup.places == 35)
    local b = fresh(a, { no_backup = true }) b.open() for i = 1, 8 do save(b, 20000 + i * 100) end local m = fresh(b) m.open() both(m, 43, 43) end)
local function behind(w, bad) -- the main file has eight, one of them bad; the backup only the first five
    w.open() for i = 1, 8 do save(w, i * 100) end local b = w.disk.ScoutBackup.backup for _ = 1, 3 do table.remove(b.places, 1) end b.count, b.seq, kept(w).places[bad].x = 5, 5, "bad" local n = fresh(w) n.open() return n end
case("a bad entry in the main file that an older backup still has: taken from there", {}, function(w) local n = behind(w, 8) both(n, 8, 8) assert(n.has("Restored from backup")) end)
case("a bad entry in the main file that the older backup never had: the rest is kept, and it says so", {}, function(w) local n = behind(w, 1) both(n, 7, 7) assert(n.has("Some locations were lost"), "says nothing of the loss") end)
case("the backup fails every session: Scout still saves", {}, function(w)
    thirty(w) local x = w for i = 1, 3 do local n = fresh(x) local call = n.vise.exports.call n.vise.exports.call = function() error("stopped") end n.open() save(n, 9000 + i * 100) assert(#kept(n).places == 30 + i, "not saved") x = n end end)
case("neither file can be written: it says so", {}, function(w)
    w.open() save(w, 100) assert(cells(w)[7], "no tick for a good save") w.read_only = true w.run(3) save(w, 900) assert(w.shown() and not cells(w)[7], "says it was saved") end)
case("a newer Scout's backup is left alone too", {}, function(w) w.open() save(w, 100) w.disk.ScoutBackup.backup.format = 2 local n = fresh(w) n.open() save(n, 900) both(n, 1, 1) assert(n.has("newer Scout") and n.writes == 0) end)
case("the order chosen is used again after a restart", {}, function(w)
    w.open() save(w, 100) save(w, 5000) w.press("DPAD_DOWN") w.press("A", 0.4) w.press("DPAD_UP") w.press("A") w.press("A") assert(kept(w).sort == "oldest", kept(w).sort)
    local n = fresh(w) n.open() n.press("DPAD_DOWN") n.press("A", 0.4) n.press("A", 0.4) n.press("A", 0.4) assert(n.way and n.way[1] == 100, "not in the chosen order") end)
case("joined lists: the player's own names stay, new names are never the same, oldest first", {}, function(w)
    w.open() save(w, 100) local m = w.disk.Scout.scout local function at(id, x, name, custom) local p = table.clone(m.places[1]) p.id, p.x, p.name, p.custom = id, x, name, custom return p end
    m.places, m.count, m.seq, m.partial = { at(4, 9400, "Location 1", false), at(3, 9300, "Location 1", false), at(2, 9200, "location 1", true) }, 3, 50, true
    local n = fresh(w) n.open() assert(names(n) == "Location 3,Location 2,location 1,Location 1", names(n)) assert(kept(n).places[1].x == 9400, "wrong order") end)
case("the same id twice in a file: only one is taken, and new ids go on after the highest", {}, function(w)
    w.open() save(w, 100) save(w, 500) local s = kept(w) s.places[1].id = 7 s.places[2].id = 7 s.made = 1 w.disk.ScoutBackup = nil local n = fresh(w) n.open() assert(#kept(n).places == 1) save(n, 900) assert(kept(n).places[1].id == 8, "id " .. kept(n).places[1].id) end)
case("half a copy is never written to the backup", {}, function(w)
    thirty(w) local call = w.vise.exports.call call("scout_backup.begin", { format = 1, seq = 99, count = 3 }) call("scout_backup.add", { { id = 1 } }) assert(call("scout_backup.commit") == false, "half a copy was written") both(w, 30, 30) end)
case("street answers that are no street: the save still works", {}, function(w)
    local real = w.vise.native.call for _, bad in { "key", "long", "none" } do w.street = "Shore Court" w.vise.native.call = function(name, sig, ...)
        if bad == "key" and string.find(name, "GET_STREET_NAME") then local a = { ... } buffer.writeu32(a[4], 0, 0xFFFFFFFF) return nil end
        if bad ~= "key" and string.find(name, "GET_TEXT_LABEL") then return if bad == "long" then 5000 else nil end return real(name, sig, ...) end
        if not w.shown() then w.open() end w.x = (w.x or 0) + 500 w.press("A") end assert(w.shown() and #kept(w).places == 3, "a save was lost") assert(not string.find(names(w), "Shore")) end)
case("a pad that says Back is held for ever: the game gets its buttons back", {}, function(w)
    w.open() w.pad.B = true w.run(7) assert(not w.shown() and not w.blocking("INPUT_PHONE"), "buttons still kept from the game") end)
case("an emptied name gives the street again, without a number", {}, function(w)
    w.street = "Shore Court" w.open() save(w, 100) to_place(w) row(w, 2) for _ = 1, 12 do w.press("X") end w.press("DPAD_UP") w.press("DPAD_UP") w.press("DPAD_LEFT") w.press("A", 0.4) assert(names(w) == "Shore Court", names(w)) end)
case("an automatic name is never one the player gave", {}, function(w)
    w.open() save(w, 100) kept(w).places[1].name, kept(w).places[1].custom = "Location 2", true w.disk.ScoutBackup = nil local n = fresh(w) n.open() save(n, 900) assert(names(n) == "Location 2 2,Location 2", names(n)) end)
case("every control on the list is kept from the game while Scout is open", {}, function(w)
    w.open() w.run(0.2) for _, name in { "PHONE_CANCEL", "CELLPHONE_SELECT", "CELLPHONE_CANCEL", "FRONTEND_ACCEPT", "JUMP", "SPRINT", "RELOAD", "DUCK", "DIVE", "CONTEXT", "MELEE_ATTACK", "SELECT_NEXT_WEAPON", "CHARACTER_WHEEL", "VEH_HANDBRAKE", "VEH_HEADLIGHT" } do
        assert(w.blocking("INPUT_" .. name), name .. " reaches the game") end end)
case("the count of changes goes on from the later copy, even a damaged one", {}, function(w)
    w.open() for i = 1, 5 do save(w, i * 100) end w.disk.ScoutBackup.backup.seq = 50 w.disk.ScoutBackup.backup.places[1].x = "bad" local n = fresh(w) n.open() save(n, 900) both(n, 6, 6) end)
case("a first run with only the button setting: not locked, both files written", { disk = { Scout = { prompts = "xbox" } } }, function(w)
    w.open() save(w, 100) both(w, 1, 1) assert(w.disk.Scout.prompts == "xbox" and not kept(w).partial) end)
case("the backup script writes only over an earlier copy", {}, function(w)
    thirty(w) local call = w.vise.exports.call local function send(seq, format) call("scout_backup.begin", { format = format or 1, seq = seq, count = 0 }) return call("scout_backup.commit") end
    assert(send(30) == false and send(3) == false, "an earlier copy was written over a later one") both(w, 30, 30) w.disk.ScoutBackup.backup.format = 2 assert(send(99) == false) both(w, 30, 30) end)
case("the check of the places stops with an error: nothing is written, and Scout still opens", {}, function(w)
    thirty(w) local n = Mock.new({ disk = w.disk }) load_backup(n.backup, nil) load_scout(n.vise) n.run(1.3) local get = n.vise.storage.get
    n.vise.storage.get = function(k) local v = get(k) if k == "scout" then return setmetatable({}, { __index = function(_, x) if x == "seq" then error("too many steps") end return v[x] end }) end return v end
    n.open() save(n, 9000) n.vise.storage.get = get n.press("B", 1) n.open() save(n, 9500) assert(#kept(n).places == 30 and #n.disk.ScoutBackup.backup.places == 30, "wiped") assert(n.shown() and n.has("could not be read") and n.writes == 0) end)
case("main file damaged and the backup script late: its copy is not written over", {}, function(w)
    thirty(w) local n = Mock.new({ disk = w.disk, broken = { Scout = true } }) load_scout(n.vise) n.run(1.3) n.open() save(n, 9000) load_backup(n.backup, nil) save(n, 9500) assert(#n.disk.ScoutBackup.backup.places == 30, "wiped")
    local m = again(n, { disk = n.disk, broken = { Scout = true } }) assert(m.has("30 saved locations read (backup)")) save(m, 9900) assert(#m.disk.ScoutBackup.backup.places == 31) end)
case("one bad place in a later main file: not swapped for an old backup", {}, function(w)
    w.open() for i = 1, 5 do save(w, i * 100) end local old = w.disk.ScoutBackup for i = 6, 30 do save(w, i * 100) end w.disk.ScoutBackup = old
    local n5 = w.disk.ScoutBackup.backup while #n5.places > 5 do table.remove(n5.places, 1) end n5.count = 5 n5.seq = 5 kept(w).places[3].x = "bad"
    local n = again(w) assert(#kept(n).places == 29 and #n.disk.ScoutBackup.backup.places == 29 and n.has("Some locations were lost"), "now " .. #kept(n).places) end)
case("the backup landing in Scout's own file is noticed", { no_backup = true }, function(w) load_backup(w.vise, nil) w.open() save(w, 100) assert(w.has("there is no second copy"), "no warning") end)
case("the backup has its own file, and no warning", {}, function(w) w.open() save(w, 100) assert(w.disk.Scout.backup == nil and w.disk.ScoutBackup.backup and not w.has("no second copy")) end)
case("Backspace held while Done is chosen: one page back, not two", {}, function(w)
    w.street = "Shore Court" w.open() save(w, 100) w.press("DPAD_DOWN") w.press("A", 0.4) w.press("A", 0.4) w.press("DPAD_DOWN") w.press("DPAD_DOWN") w.press("A", 0.4) w.press("DPAD_UP") w.press("DPAD_UP") w.press("DPAD_LEFT")
    w.keys.BACKSPACE = true w.run(0.1) w.press("A", 0.5) assert(w.has("renamed to")) w.keys.BACKSPACE = nil w.run(0.1) w.press("DPAD_UP") w.press("DPAD_UP") w.press("A", 0.4) assert(w.way, "not on the place's page") end)
case("a mapper that presses B with Backspace, and lets go of it later: erases, doesn't cancel", {}, function(w)
    w.street = "Shore Court" w.open() save(w, 100) w.press("DPAD_DOWN") w.press("A", 0.4) w.press("A", 0.4) w.press("DPAD_DOWN") w.press("DPAD_DOWN") w.press("A", 0.4)
    for _ = 1, 2 do w.keys.BACKSPACE = true w.pad.B = true w.run(0.07) w.keys.BACKSPACE = nil w.run(0.07) w.pad.B = nil w.run(0.07) end w.press("DPAD_UP") w.press("DPAD_UP") w.press("DPAD_LEFT") w.press("A", 0.4) assert(kept(w).places[1].name == "Shore Cou", kept(w).places[1].name) end)
case("back on a list whose order changed: still on the same place", { }, function(w)
    w.open() save(w, 100) save(w, 5000) w.x = 5100 w.press("DPAD_DOWN") w.press("A", 0.4) w.press("DPAD_UP") w.press("A") w.press("DPAD_DOWN") w.press("A", 0.4) w.x = 90 w.press("B", 0.4) w.press("A", 0.4) w.press("A", 0.4) assert(w.way[1] == 5000, "now on another place") end)
case("Back is kept from the game even if the phone's state can't be asked", {}, function(w)
    w.open() w.vise.gameui.phone.overlay_set = nil local g = w.vise.gameui w.pad.B = true w.vise.gameui = setmetatable({}, { __index = function() error("no answer") end }) w.run(0.033) w.vise.gameui = g
    for _ = 1, 5 do w.run(0.033) assert(w.blocking("INPUT_CELLPHONE_CANCEL"), "Back reached the phone") end w.pad.B = nil w.run(1) end)
case("data from a newer Scout is left alone", { disk = { Scout = { scout = { format = 2, places = { 1, 2 } } } } }, function(w)
    w.open() save(w, 100) assert(w.writes == 0 and w.has("newer Scout") and not w.has("saved Location 1")) assert(w.disk.Scout.scout.format == 2) end)
case("the button setting survives beside the locations, and is in the backup", { disk = { Scout = { prompts = "playstation" } } }, function(w)
    w.pad_kind = "generic" w.open() assert(cells(w)[8]) save(w, 100) assert(w.disk.Scout.prompts == "playstation")
    local n = again(w, { disk = w.disk, broken = { Scout = true } }) n.pad_kind = "generic" n.press("B", 1) n.open() assert(cells(n)[8]) end)
case("street and neighbourhood, and numbers for the same name", { areas = true }, function(w)
    w.x = -1212 w.y = 16.7 w.street = "Persistence Road" w.open() w.press("A") w.x -= 50 w.press("A") w.street = "~s~Shore Court" w.x -= 50 w.press("A") w.street = nil w.x -= 50 w.press("A") w.x -= 50 w.press("A")
    assert(names(w) == "Little Cuba 2,Little Cuba,Shore Court,Persistence Road 2,Persistence Road", names(w)) for _, p in kept(w).places do assert(p.area == "Little Cuba", p.area) end end)
case("out at sea, or a street with no proper text: a plain name", { areas = true }, function(w)
    w.open() save(w, 30000) for i, s in { "0xAB12", "NULL", "<x>", "a\255b", " ", "12" } do w.street = s save(w, 30000 + i * 100) end assert(w.has("saved Location 7") and w.shown()) end)
case("a very long street name is still there after a restart", {}, function(w)
    w.street = string.rep("Long ", 9) .. "Rd" w.open() save(w, 100) save(w, 500) local n = again(w) assert(n.has("2 saved locations read (main file)") and not n.has("lost"), "a street name was lost") end)
case("streets are asked for only when saving", {}, function(w) w.open() w.run(5) assert(not w.streets) save(w, 100) w.run(3) assert(w.streets == 1) end)
local function type_text(w, moves) for _, m in moves do w.press(m) end end
case("rename on the phone's keys: capital first, then small; numbered names stay out", {}, function(w)
    w.open() save(w, 100) to_place(w) row(w, 2) for _ = 1, 12 do w.press("X") end assert(cells(w)[23], "no Square hint")
    w.press("A") w.press("DPAD_RIGHT") w.press("A") w.press("DPAD_LEFT") w.press("DPAD_LEFT") w.press("DPAD_DOWN") w.press("DPAD_DOWN") w.press("DPAD_DOWN") w.press("A", 0.4)
    assert(names(w) == "Qw", names(w)) assert(kept(w).places[1].custom) assert(again(w).disk.Scout.scout.places[1].name == "Qw") end)
case("rename: Backspace rubs out, Ctrl leaves it as it was, empty gives the automatic name", {}, function(w)
    w.street = "Shore Court" w.open() save(w, 100) to_place(w) row(w, 2) w.key("BACKSPACE") w.key("BACKSPACE") w.key("CTRL") w.run(0.3) assert(w.shown() and names(w) == "Shore Court" and w.writes == 2)
    w.press("A", 0.4) for _ = 1, 3 do w.key("BACKSPACE") end w.press("DPAD_UP") w.press("DPAD_UP") w.press("DPAD_LEFT") w.press("A", 0.4) assert(names(w) == "Shore Co", names(w))
    w.press("A", 0.4) for _ = 1, 15 do w.key("BACKSPACE") end w.press("DPAD_UP") w.press("DPAD_UP") w.press("DPAD_LEFT") w.press("A", 0.4) assert(names(w) == "Shore Court" and not kept(w).places[1].custom, names(w)) end)
case("rename stops at 28 letters, and rubs out whole letters", {}, function(w)
    w.street = "Orquídeé" w.open() save(w, 100) assert(w.disk.Scout and kept(w), "nothing was saved") to_place(w) row(w, 2) w.press("X") w.press("X") for _ = 1, 40 do w.press("A", 0.04) end
    w.press("DPAD_UP") w.press("DPAD_UP") w.press("DPAD_LEFT") w.press("A", 0.4) local n = names(w) assert(utf8.len(n) == 28 and string.sub(n, 1, 7) == "Orquíd", n) end)
case("delete asks first, and Keep it is chosen", {}, function(w)
    w.open() save(w, 100) save(w, 500) to_place(w) row(w, 4) w.press("A", 0.4) assert(#kept(w).places == 2, "deleted without being told to")
    w.press("A", 0.4) row(w, 1) assert(names(w) == "Location 1" and w.has("deleted Location 2")) assert(#w.disk.ScoutBackup.backup.places == 1)
    w.press("A", 0.4) row(w, 4) row(w, 1) assert(#kept(w).places == 0) w.run(1) w.press("B", 0.4) w.press("DPAD_UP") save(w, 1300) assert(names(w) == "Location 3", names(w)) assert(#again(w).disk.Scout.scout.places == 1) end)
case("deleted from the home page's recent ones: back to the home page", {}, function(w)
    w.open() for i = 1, 4 do save(w, i * 400) end row(w, 3) row(w, 4) row(w, 1) assert(names(w) == "Location 3,Location 2,Location 1") w.press("B", 1) clean(w) end)
case("sorts by nearest, oldest, newest, and remembers it", {}, function(w)
    w.open() save(w, 100) save(w, 5000) save(w, 900) w.x = 4000 local function first() w.press("A", 0.4) w.press("A", 0.3) local x = w.way[1] w.press("B", 0.4) return x end
    w.press("DPAD_DOWN") w.press("A", 0.4) assert(first() == 900) w.press("DPAD_UP") w.press("A") w.press("DPAD_DOWN") assert(first() == 5000) w.press("DPAD_UP") w.press("A") w.press("DPAD_DOWN") assert(first() == 100)
    local n = again(w) assert(kept(n).sort == "oldest") end)
case("no more than 330 pieces on any page, with the longest names", { areas = true }, function(w)
    w.x = -4093 w.y = 1121 w.street = "Wwwwwwwwww Mmmmmmmmmm Wwwwwwwwww Mmmmm" w.open() for i = 1, 9 do w.x += 60 w.press("A") end
    local most = 0 local function look(what) w.run(0.3) most = math.max(most, #w.last) assert(#w.last <= 330, what .. ": " .. #w.last) end
    look("home") w.press("DPAD_DOWN") w.press("A") look("list") for _ = 1, 5 do w.press("DPAD_DOWN") end look("list, turned") w.press("A") look("place") row(w, 2) look("rename") w.press("B", 0.4) w.press("DPAD_DOWN") w.press("A") look("category") w.press("B", 0.4) w.press("DPAD_DOWN") w.press("A") look("delete")
    print("info  most pieces with the longest names: " .. most) end)
case("the selected row is always in sight, up and down a long list", {}, function(w)
    w.open() for i = 1, 23 do save(w, i * 300) end w.press("DPAD_DOWN") w.press("A", 0.4)
    local function seen() for _, s in w.last do if s[5] > 0.7 and s[8] == 45 and s[9] == 196 then return true end end return false end
    for _ = 1, 30 do w.press("DPAD_DOWN") assert(seen()) end for _ = 1, 30 do w.press("DPAD_UP") assert(seen()) end end)
case("pictures of the pages", { areas = true }, function(w)
    local function at(x, y, street) w.x, w.y, w.street = x, y, street w.press("A", 0.1) end
    w.open() at(-2685, -6150, "Scuttlebutt Drive") at(-28.6, -939.3, "Shore Court") at(1740, 1050, "Ocean Drive") at(-1212, 16.7, "Persistence Road") at(-1330, 60, "Persistence Road") at(-1300, -20, nil)
    w.x = -1250 w.y = 0 w.run(3) dump(w, "1home") w.press("DPAD_DOWN") w.press("A", 0.4) w.press("DPAD_DOWN") w.press("A", 0.4) row(w, 1) w.press("DPAD_DOWN") row(w, 1) row(w, 2) w.run(3) dump(w, "2place")
    w.press("A", 0.4) dump(w, "3category") w.press("B", 0.4) w.press("DPAD_DOWN") w.press("A", 0.4) dump(w, "4delete") w.press("A", 0.4) w.press("DPAD_UP") w.press("DPAD_UP") w.press("A", 0.4) dump(w, "5rename") w.press("B", 0.4) w.press("B", 0.4) dump(w, "6list")
    w.key("UP") w.run(0.3) dump(w, "7keyboard") end)
print(passed .. " passed, " .. failed .. " failed")
