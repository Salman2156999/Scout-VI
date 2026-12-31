"""Proves that the test for each fault found so far can see it. Two ways:
1. ORIGINALS: the real earlier versions, kept in tests/originals. The fault's test must fail on them, and with the message the fault gives.
2. FAULTS: the fault is put back in a copy of today's scripts, one at a time, and its test must fail, again with the right message.
Both then want the same test to pass on the scripts as they are.
Usage: python tests/test_regressions.py <path to luau.exe>     (build.ps1 runs it; SCOUT_VISE as for run_tests.py)
For a new fault: keep the version that has it in tests/originals BEFORE fixing it, write the case in cases.luau, add a line to ORIGINALS, and add
(what was wrong, the case, what its failure says, [(file, code now, code with the fault)]) to FAULTS, which still works when the old version no longer fits the tests."""
import concurrent.futures, hashlib, os, pathlib, shutil, subprocess, sys, tempfile
here = pathlib.Path(__file__).resolve().parent; scripts = here.parent / "scripts"
S, B = "Scout.luau", "ScoutBackup.luau"
PAGE = [(S, "    view.toast_time = 0\n", "")]
LOCK = '    Places.locked = "Couldn\'t read locations" -- until the end is reached, whatever stops this\n'
FAULTS = [
 # 0.1.2, seen in the game or by the review
 ("the old display number taken for a lost display", "the game goes on reporting the old display: Scout stays open, and gives it back", "closed by itself",
  [(S, "elseif Screen.confirmed or (current ~= nil and current > 0 and current ~= Screen.original) then", "elseif Screen.confirmed or Screen.age > CONFIG.ATTACH_LIMIT_S then")]),
 ("our picture freed while the phone showed it", "the game goes on reporting the old display: Scout stays open, and gives it back", "freed while on the phone",
  [(S, "current <= 0 or current == Screen.id or current == Screen.original then", "current <= 0 or current == Screen.id then")]),
 ("a display number of 0 not put back", "the game answers 0 for our display: stays, and gives it back", "the phone's own display is not back",
  [(S, "if current == nil or current <= 0 or current == Screen.id", "if current == nil or current == Screen.id")]),
 ("a display number of 0 taken for a call", "the game answers 0 for our display: stays, and gives it back", "closed by itself",
  [(S, "(current ~= nil and current > 0 and current ~= Screen.original) then", "(current ~= nil and current ~= Screen.original) then")]),
 ("a call not noticed", "a call, when the display number tells nothing", "the call was not noticed", [(S, "        if note_phone(nil) then\n", "        if note_phone(nil) and false then\n")]),
 ("Scout's own page taken for a call", "Scout's own page counted as an overlay doesn't close it", "closed by its own page", [(S, "    if app.phone_checks <= 4 then\n", "    if moment ~= nil then\n")]),
 ("asking the phone's state before giving the display back", "Back is kept from the game even if the phone's state can't be asked", "Back reached the phone",
  [(S, '    pcall(note_phone, "at closing")\n', ""), (S, "    Screen.release(false) -- first:", '    phone_api() note_phone("at closing")\n    Screen.release(false) -- first:')]),
 ("A and B on a DualSense known only by its name", "a DualSense handed on as an Xbox pad: by its name, or by the player's setting", "no Cross for a DualSense",
  [(S, 'string.find(name, "dualsense", 1, true)', "false")]),
 ("the phone's own keys not known", "the phone's own keys, Space and Ctrl, even when they also press the pad", "pad names after a key", [(S, 'key2 = "SPACE"', "key2 = nil"), (S, 'key2 = "CTRL"', "key2 = nil")]),
 # 0.2.0, before any install
 ("a library VISE doesn't have", "rename stops at 28 letters, and rubs out whole letters", "nothing was saved", [(S, "    local n = letters_in(text)\n", "    local n = utf8.len(text)\n")]),
 ("a long street name refused after a restart", "a very long street name is still there after a restart", "a street name was lost", [(S, "CONFIG.NAME_KEPT - 6)", "CONFIG.NAME_KEPT)")]),
 ("another place selected when the order changed", "back on a list whose order changed: still on the same place", "now on another place", [(S, "if chosen ~= nil and r.place == chosen then", "if false then")]),
 ("a load that stopped wiped both files", "the check of the places stops with an error: nothing is written, and Scout still opens", "wiped", [(S, LOCK, "")]),
 ("a file that can't be read taken for empty", "the main file can't be asked: not taken for an empty one", "wiped",
  [(S, '        error("Scout.json: " .. tostring(raw), 0) -- can\'t be read is not the same as empty\n', "        raw = nil\n")]),
 ("a backup that didn't answer written over", "main file damaged and the backup's answer fails: nothing is written", "now 30 and 40",
  [(S, '    if failed == "failed" and not (main and main.complete) then\n', "    if false then\n"), (S, "    Places.copying = failed == nil\n", "    Places.copying = true\n"), (B, "kept.seq >= copy.head.seq", "false")]),
 ("half a backup taken for all of it", "the backup's answer breaks off half way: not taken for all of it", "now 100 and 41",
  [(S, '            return nil, trouble or "failed" -- half a copy must not pass for the copy\n', "            break\n")]),
 ("a damaged main file written over a good backup", "a damaged main file doesn't replace a good backup that didn't answer", "now 13 and 13",
  [(S, 'failed == "failed" and not (main and main.complete) then', 'failed == "failed" and main == nil then'), (S, "    Places.copying = failed == nil\n", "    Places.copying = true\n")]),
 ("a late backup written over after some saves", "the backup script comes late, and the player goes on saving", "now 5 and 13", [(S, "    Places.copying = failed == nil\n", "    Places.copying = true\n")]),
 ("a list begun without the old one not marked any more after a second session", "no backup script and a damaged main file: later both lists are kept", "now 14 and 14", [(S, "        data.partial = if copied then nil else true\n", "        data.partial = nil\n")]),
 ("the backup written over a later copy", "the backup script writes only over an earlier copy", "an earlier copy was written over a later one", [(B, "kept.seq >= copy.head.seq", "false")]),
 ("the count of changes not taken from the backup", "joined lists: an older name doesn't come back", "the backup refused the joined list", [(S, "if second then second.seq else 0)", "0)")]),
 ("a list with one bad entry swapped for an old backup", "one bad place in a later main file: not swapped for an old backup", "now 5",
  [(S, "    return if later.complete then later else joined(later, earlier)\n", "    return if later.complete then later else earlier\n")]),
 ("no word when there is no second file", "the backup landing in Scout's own file is noticed", "no warning", [(S, "if fine and here ~= nil then", "if false then")]),
 ("a held Backspace went back twice", "Backspace held while Done is chosen: one page back, not two", "not on the place's page", [(S, "        Input.held.back = { time = 0, next = 0 }", "        --")]),
 ("a mapper's B cancelled the rename", "a mapper that presses B with Backspace, and lets go of it later: erases, doesn't cancel", "Shore Court", [(S, "        if Input.rubbing then\n", "        if ok and yes == nil then\n")]),
 ("a mapper's late B cancelled the rename", "a mapper that presses B with Backspace, and lets go of it later: erases, doesn't cancel", "Shore Court",
  [(S, "        elseif not (pad_ok and pad == true) then\n", "        else\n")]),
 # added when every reported fault got an entry
 ("our picture freed too early", "200 openings leave nothing behind", "frames after drawing in it", [(S, "    SETTLE_FRAMES = 4,", "    SETTLE_FRAMES = 0,")]),
 ("a deleted phone not noticed", "the phone is deleted with its handle still in the hand", "changed a deleted phone", [(S, 'Screen.original ~= nil and native("ENTITY::DOES_ENTITY_EXIST", "h->b", Screen.entity) ~= false then', "Screen.original ~= nil then")]),
 ("no answer about the display taken for restored", "the game doesn't answer about the display: nothing is freed", "freed while on the phone",
  [(S, "if current == nil or current <= 0 or current == Screen.id or current == Screen.original then", "if current ~= nil and (current <= 0 or current == Screen.id or current == Screen.original) then")]),
 ("Back reaches the phone on a slow frame", "slow frames: Back still kept from the game after it is let go", "leaked on frame", [(S, "(app.grace > 0 or app.grace_frames <= CONFIG.BACK_FRAMES)", "app.grace > 0")]),
 ("a message follows to the next page", "a message doesn't follow to another page", "the message is still there", PAGE),
 ("the pause check keeps Scout from opening", "the game always says paused: Scout opens all the same", "did not open", [(S, '    app.trust_pause = native("MISC::_GET_PAUSE_STATE_FLAGS", "->b") ~= true\n', "    app.trust_pause = true\n")]),
 ("a failed sandbox check not logged", "no memory reads in this VISE: stays off", "the failed check is not in the log", [(S, '        log_once("the sandbox check failed: " .. tostring(bytes))\n', "")]),
 ("one of two lists dropped when the backup came back", "main file lost, backup script away, 5 places saved: none of the old or new are dropped", "now 5 and 5",
  [(S, "    elseif main.partial or second.partial then\n", "    elseif false then\n")]),
 ("two places with the same id after joining", "joined lists: the same place once, as in the later list; own ids, names and order", "a place was lost at the next opening", [(S, "            all.made += 1\n            place.id = all.made\n", "")]),
 ("the same place keeps a used id after joining", "joined lists: the same place once, as in the later list; own ids, names and order", "a place was lost at the next opening", [(S, "                place.id = all.list[same].id\n", "")]),
 ("the later name dropped by joining", "joined lists: the same place once, as in the later list; own ids, names and order", "names Location 4,Location 3", [(S, "if begun.seq > old.seq then", "if false then")]),
 ("an older name back after joining", "joined lists: an older name doesn't come back", "Mine", [(S, "if begun.seq > old.seq then", "if true then")]),
 ("the same automatic name twice after joining", "joined lists: the same place once, as in the later list; own ids, names and order", "names Location 1,Mine", [(S, "                while taken[string.lower(place.name)] do", "                while false do")]),
 ("joined lists out of order", "joined lists: the same place once, as in the later list; own ids, names and order", "ids 3,2,1,4", [(S, "    table.sort(all.list, function(a, b)\n        return a.id > b.id\n    end)\n    return all", "    return all")]),
 ("a backup that couldn't be read once taken for an empty one", "the backup can't be read once, and the main file is gone: nothing is dropped later", "now 3", [(S, "        data.partial = if copied then nil else true\n", "        data.partial = nil\n")]),
 ("what only the backup got dropped later", "each file misses a session of its own: both sessions are kept", "now 38 and 38", [(S, "        data.partial = if copied then nil else true\n", "        data.partial = nil\n"), (S, "new_head(Places.main_out)", "new_head(false)"), (S, "send_backup(new_head(true))", "--")]),
 ("a bad entry not taken from the older backup", "a bad entry in the main file that an older backup still has: taken from there", "now 7 and 7", [(S, "    return if later.complete then later else joined(later, earlier)\n", "    return later\n")]),
 ("no word when places are lost", "a bad entry in the main file that the older backup never had: the rest is kept, and it says so", "says nothing of the loss", [(S, "    all.complete = left_out == 0 and old.complete and #old.list - shared >= missing\n", "    all.complete = true\n")]),
 ("an automatic name the player had given", "an automatic name is never one the player gave", "Location 2,Location 2", [(S, 'return free_name(base or "Location " .. place.id, place)', 'return if base then free_name(base, place) else "Location " .. place.id')]),
 ("the player isn't told that nothing was saved", "neither file can be written: it says so", "says it was saved", [(S, "    return kept or copied\n", "    return true\n")]),
 ("a newer Scout's backup ignored", "a newer Scout's backup is left alone too", "now ", [(S, " or (second and second.newer) then", " then")]),
 ("the order not used after a restart", "the order chosen is used again after a restart", "not in the chosen order", [(S, 'Places.sort = if SORTS[best.head.sort] then best.head.sort else "newest"', 'Places.sort = "newest"')]),
 ("the player's own names changed by joining", "joined lists: the player's own names stay, new names are never the same, oldest first", "Location 4,Location 3", [(S, "            if not place.custom then\n", "            if true then\n")]),
 ("two joined places with the same name", "joined lists: the player's own names stay, new names are never the same, oldest first", "Location 2,Location 2", [(S, "            taken[string.lower(place.name)] = true\n", "")]),
 ("joined places in reverse order", "joined lists: the player's own names stay, new names are never the same, oldest first", "location 1,Location", [(S, "    for i = #begun.list, 1, -1 do -- oldest first\n", "    for i = 1, #begun.list do\n")]),
 ("the same id taken twice from a file", "the same id twice in a file: only one is taken, and new ids go on after the highest", "assertion", [(S, "if place and not seen[place.id] and", "if place and")]),
 ("ids used again", "the same id twice in a file: only one is taken, and new ids go on after the highest", "id 2", [(S, "copy.made = math.max(made, if finite(head.made) then head.made else 0)", "copy.made = if finite(head.made) then head.made else 0")]),
 ("half a copy written to the backup", "half a copy is never written to the backup", "half a copy was written", [(B, "copy == nil or #copy.places ~= copy.head.count", "copy == nil")]),
 ("a street that is no street", "street answers that are no street: the save still works", "a save was lost", [(S, "n < 2 or n > 255 then", "n < 2 then")]),
 ("buttons blocked for ever by a stuck pad", "a pad that says Back is held for ever: the game gets its buttons back", "buttons still kept", [(S, "app.grace_total < 5 and ", "")]),
 ("a number after the place's own old name", "an emptied name gives the street again, without a number", "Shore Court 2", [(S, "        if p ~= except then\n", "        if true then\n")]),
 ("a control not kept from the game", "every control on the list is kept from the game while Scout is open", "RELOAD reaches the game", [(S, '"SPRINT", "RELOAD",', '"SPRINT",')]),
]
ORIGINALS = [  # version, what was wrong, the case, what its failure says
 ("0.1.0-draft", "our picture freed while in use, on a reload", "reloaded while open", "freed 0 frames after drawing in it"),
 ("0.1.0-draft", "our picture freed while in use, closed before it was shown", "closed before it was ever shown", "freed 1 frames after drawing in it"),
 ("0.1.0-draft", "Back reaches the phone on a slow frame", "slow frames: Back still kept from the game after it is let go", "leaked on frame"),
 ("0.1.0-draft", "no answer about the display taken for restored", "the game doesn't answer about the display: nothing is freed", "freed while on the phone"),
 ("0.1.0-draft", "a deleted phone not noticed", "the phone is deleted with its handle still in the hand", "asked a deleted phone"),
 ("0.1.0-draft", "a long error text stopped the script", "a long, unexpected error: the phone still gets its display back", "log line too long"),
 ("0.1.2", "the passcode fault: closed by itself, our picture freed on the phone", "the game goes on reporting the old display: Scout stays open, and gives it back", "freed while on the phone"),
 ("0.1.2", "a display number of 0", "the game answers 0 for our display: stays, and gives it back", "the phone's own display is not back"),
 ("0.1.2", "Space and Ctrl shown as pad buttons", "the phone's own keys, Space and Ctrl, even when they also press the pad", "pad names after a key"),
 ("0.1.2", "A and B on a DualSense known only by its name", "a DualSense handed on as an Xbox pad: by its name, or by the player's setting", "no Cross for a DualSense"),
 ("0.1.3-draft", "a display number of 0 not put back", "the game answers 0 for our display: stays, and gives it back", "the phone's own display is not back"),
 ("0.1.3-draft", "a call not noticed", "a call, when the display number tells nothing", "the call was not noticed"),
 ("0.1.3-draft", "asking the phone's state before giving the display back", "Back is kept from the game even if the phone's state can't be asked", "Back reached the phone"),
 ("0.2.0-draft1", "a load that stopped wiped both files", "the check of the places stops with an error: nothing is written, and Scout still opens", "wiped"),
 ("0.2.0-draft1", "a late backup written over", "main file damaged and the backup script late: its copy is not written over", "wiped"),
 ("0.2.0-draft1", "a list with one bad entry swapped for an old backup", "one bad place in a later main file: not swapped for an old backup", "now 5"),
 ("0.2.0-draft1", "a held Backspace went back twice", "Backspace held while Done is chosen: one page back, not two", "not on the place's page"),
 ("0.2.0-draft1", "a mapper's B cancelled the rename", "a mapper that presses B with Backspace, and lets go of it later: erases, doesn't cancel", "Shore Court"),
 ("0.2.0-draft1", "a file that can't be read taken for empty", "the main file can't be asked: not taken for an empty one", "wiped"),
 ("0.2.0-draft2", "a late backup written over after some saves", "the backup script comes late, and the player goes on saving", "now 5 and 13"),
 ("0.2.0-draft2", "half a backup taken for all of it", "the backup's answer breaks off half way: not taken for all of it", "now 100 and 41"),
 ("0.2.0-draft2", "a damaged main file written over a good backup", "a damaged main file doesn't replace a good backup that didn't answer", "now 13 and 13"),
 ("0.2.0-draft3", "one of two lists dropped when the backup came back", "main file lost, backup script away, 5 places saved: none of the old or new are dropped", "now 5 and 5"),
 ("0.2.0-draft4", "the same automatic name twice after joining", "joined lists: the same place once, as in the later list; own ids, names and order", "names Location 1,Mine"),
 ("0.2.0-draft4", "an older name back after joining", "joined lists: an older name doesn't come back", "Mine"),
 ("0.2.0-draft5", "a backup that couldn't be read once taken for an empty one", "the backup can't be read once, and the main file is gone: nothing is dropped later", "now 30 and 30"),
 ("0.2.0-draft5", "what only the backup got dropped later", "each file misses a session of its own: both sessions are kept", "now 38 and 38"),
 ("0.2.0-draft5", "a bad entry not taken from the older backup", "a bad entry in the main file that an older backup still has: taken from there", "now 7 and 7"),
 ("0.2.0-draft5", "an automatic name the player had given", "an automatic name is never one the player gave", "Location 2,Location 2"),
]
# Later renames an old version needs before today's tests can look at it. Names only: never what the code does.
ADAPT = {"0.2.0-draft1": [(B, 'vise.storage.get("scout")', 'vise.storage.get("backup")'), (B, 'vise.storage.set("scout",', 'vise.storage.set("backup",')]}
def run(case, folder):
    r = subprocess.run([sys.executable, str(here / "run_tests.py"), sys.argv[1]], capture_output=True, text=True, encoding="utf8", errors="replace",
                       env={**os.environ, "SCOUT_ONLY": case, "SCOUT_SCRIPTS": str(folder), "PYTHONIOENCODING": "utf8"})
    return "0 passed, 1 failed" in r.stdout and f"FAIL  {case}: " in r.stdout, "1 passed, 0 failed" in r.stdout, r.stdout + r.stderr
def changed():
    """Kept versions that are not what they were, or not on the list."""
    old = here / "originals"; sums = dict(reversed(l.split(" *")) for l in (old / "SHA256SUMS.txt").read_text().splitlines())
    now = {p.relative_to(old).as_posix(): hashlib.sha256(p.read_bytes()).hexdigest() for p in old.rglob("*.luau")}
    return sorted(n for n in set(sums) | set(now) if sums.get(n) != now.get(n))
if changed(): sys.exit("FAIL  kept versions changed, missing or not listed: " + ", ".join(changed()))
def verdict(case, says, failed, out):
    line = next((l for l in out.splitlines() if l.startswith("FAIL  ")), "")[len(case) + 6:]
    if not failed: return "its test does NOT see the fault\n" + out[-600:]
    if says not in line: return "its test fails, but not because of the fault: " + line
    return None if run(case, scripts)[1] else "its test fails on the scripts as they are"
def original(entry):
    version, what, case, says = entry; old = here / "originals" / version
    with tempfile.TemporaryDirectory() as d:
        folder = pathlib.Path(d) / "scripts"; shutil.copytree(scripts, folder); shutil.copytree(old, folder, dirs_exist_ok=True)
        for name, a, b in ADAPT.get(version, []):
            text = (folder / name).read_text(encoding="utf8"); assert a in text, f"{version}: nothing to rename"; (folder / name).write_text(text.replace(a, b), encoding="utf8", newline="\n")
        failed, _, out = run(case, folder)
    return verdict(case, says, failed, out)
def check(fault):
    what, case, says, edits = fault
    with tempfile.TemporaryDirectory() as d:
        folder = pathlib.Path(d) / "scripts"; shutil.copytree(scripts, folder)
        for name, now, before in edits:
            text = (folder / name).read_text(encoding="utf8")
            if text.count(now) != (2 if edits is PAGE else 1): return f"can't put it back, the code has changed: {now.strip()[:70]}"
            (folder / name).write_text(text.replace(now, before), encoding="utf8", newline="\n")
        failed, _, out = run(case, folder)
    return verdict(case, says, failed, out)
def marker():
    """The marker without its check of what was picked would let Scout run in the story: test_marker.py must see that."""
    make = here.parent / "tools" / "make_marker.py"; text = make.read_text(encoding="utf8"); a, b = "for j in (jump1, jump2, jump3, jump4):", "for j in (jump1, jump2, jump3, jump4)[:2]:"
    if text.count(a) != 1: return "can't put it back, the code has changed"
    with tempfile.TemporaryDirectory(ignore_cleanup_errors=True) as d:
        def made(name, code):
            script, lib = pathlib.Path(d) / (name + ".py"), pathlib.Path(d) / (name + ".asi"); script.write_text(code, encoding="utf8")
            subprocess.run([sys.executable, str(script), str(lib)], check=True, capture_output=True)
            return subprocess.run([sys.executable, str(here / "test_marker.py"), str(lib)], capture_output=True, text=True)
        bad, good = made("bad", text.replace(a, b)), made("good", text)
    if bad.returncode == 0 or "state None: loaded" in bad.stdout or "state story: loaded" in bad.stdout or "ok    state sandbox 2" not in bad.stdout: return "its test does NOT see the fault\n" + bad.stdout + bad.stderr
    return None if good.returncode == 0 else "its test fails on the marker as it is"
def installer():
    """The script put in before what it reads: test_install.py must see that."""
    text = (here.parent / "install.ps1").read_text(encoding="utf8"); a, b = "foreach ($f in $files) {\n    if (Test-Path $f.to) {", "foreach ($f in $files[5..0]) {\n    if (Test-Path $f.to) {"
    if text.count(a) != 1: return "can't put it back, the code has changed"
    with tempfile.TemporaryDirectory() as d:
        f = pathlib.Path(d) / "install.ps1"; f.write_text(text.replace(a, b), encoding="utf8"); r = subprocess.run([sys.executable, str(here / "test_install.py"), str(f)], capture_output=True, text=True)
    return None if r.returncode and "wrong order" in r.stderr else "its test does NOT see the fault\n" + r.stdout + r.stderr[-400:]
def report(title, names, results):
    for name, why in zip(names, results): print(f"FAIL  {name}: {why}" if why else f"ok    {name}")
    bad = sum(r is not None for r in results); print(f"{len(names) - bad} of {len(names)} {title}"); return bad
cases = (here / "cases.luau").read_text(encoding="utf8").replace('" .. new .. "', "5")
gone = [c for c in {e[2] for e in ORIGINALS} | {f[1] for f in FAULTS} if f'case("{c}"' not in cases]
if gone: sys.exit("FAIL  no such case any more: " + "; ".join(gone))
with concurrent.futures.ThreadPoolExecutor(6) as pool: olds, faults = pool.map(original, ORIGINALS), pool.map(check, FAULTS); olds, faults = list(olds), list(faults)
bad = report("faults are seen in the real earlier versions, and gone", [f"{v}: {w}" for v, w, _, _ in ORIGINALS], olds)
bad += report("faults are seen when put back, and gone", [f[0] for f in FAULTS], faults)
bad += report("faults outside the script are seen when put back", ["the marker writes in the story too", "the script installed before the files it reads"], [marker(), installer()])
sys.exit(1 if bad else 0)
