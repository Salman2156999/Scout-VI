"""Runs install.ps1 on a made-up runner in a temporary folder. The real game is never looked at.
Usage: python tests/test_install.py [another install.ps1]"""
import pathlib, shutil, subprocess, sys, tempfile
here = pathlib.Path(__file__).resolve().parent; source = pathlib.Path(sys.argv[1]) if len(sys.argv) > 1 else here.parent / "install.ps1"
FILES = ["ScoutSandbox.asi", "Scout/icon.png", "Scout/glyphs.png", "lib/scout_areas.luau", "ScoutBackup.luau", "Scout.luau"]
def put(p, text): p.parent.mkdir(parents=True, exist_ok=True); p.write_text(text)
with tempfile.TemporaryDirectory() as d:
    d = pathlib.Path(d); runner = d / "runner"; put(d / "install.ps1", ""); shutil.copy(source, d / "install.ps1")
    for f in FILES: put(d / "dist/Scout-9.9.9" / f, "new " + f)
    other = {"scripts/lib/ui_kit_draw.luau": "lib", "scripts/Other.luau": "another mod", "mods/SandboxMode.asi": "sm", "mods/SandboxMode/mods/Other.asi": "x"}
    for f, t in other.items(): put(runner / f, t)
    at = lambda f: runner / ("mods/SandboxMode/mods" if f.endswith(".asi") else "scripts") / f
    def run(*a):
        r = subprocess.run(["powershell", "-NoProfile", "-ExecutionPolicy", "Bypass", "-File", str(d / "install.ps1"), "-Runner", str(runner), *a], capture_output=True, text=True)
        assert r.returncode == 0, r.stdout + r.stderr; assert all((runner / f).read_text() == t for f, t in other.items()), "another mod's file changed"; return r.stdout
    def order(out, *words): p = [out.find(w) for w in words]; assert -1 not in p and p == sorted(p), f"wrong order: {words}\n{out}"
    out = run("-Prompts", "playstation"); assert all(at(f).read_text() == "new " + f for f in FILES)
    order(out, "Setting written", "Installed: " + str(at("Scout.luau"))); order(out, str(at("lib/scout_areas.luau")), str(at("ScoutBackup.luau")), str(at("Scout.luau")))
    print("ok    the setting and the other files are there before the script that reads them")
    data = {"Scout.json": '{"scout":1}', "ScoutBackup.json": '{"backup":1}'}
    for f, t in data.items(): put(runner / "scripts/.data" / f, t)
    whole = lambda: all((runner / "scripts/.data" / f).read_text() == t for f, t in data.items())
    run(); kept = [p for p in (d / "backups").glob("*") if (p / "data").exists()]
    assert whole() and kept and all((kept[-1] / "data" / f).read_text() == t for f, t in data.items()) and (kept[-1] / "Scout.luau").exists()
    print("ok    an update copies the saved locations and the old files first")
    run("-Remove"); assert whole() and not any(at(f).exists() for f in FILES); print("ok    removing takes out Scout's files only, and leaves the saved locations")
