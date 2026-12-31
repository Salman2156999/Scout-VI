"""Makes the ZIP for players from dist/Scout-<version>, which build.ps1 has checked. The same files always give the same ZIP.
Usage: python tools/make_release.py 0.2.0-beta.1        writes release/Scout-0.2.0-beta.1.zip and its .sha256
It stops if there is no LICENSE file, unless --candidate is given: then the ZIP's name and LICENSE.txt say that it isn't to be shared."""
import hashlib, pathlib, re, sys, zipfile
root = pathlib.Path(__file__).resolve().parent.parent; name = sys.argv[1]; candidate = "--candidate" in sys.argv
version = re.search(r'VERSION = "([\d.]+)"', (root / "scripts/Scout.luau").read_text(encoding="utf8"))[1]; dist = root / f"dist/Scout-{version}"
if name.split("-")[0] != version: sys.exit(f"The scripts are {version}, not {name}.")
PLAY = {"Scout.luau": "scripts/", "ScoutBackup.luau": "scripts/", "lib/scout_areas.luau": "scripts/", "Scout/icon.png": "scripts/", "Scout/glyphs.png": "scripts/",
        "ScoutSandbox.asi": "mods/SandboxMode/mods/"}
files = {}
for f, to in PLAY.items():
    data = (dist / f).read_bytes()
    if not f.endswith(".asi") and data != (root / "scripts" / f).read_bytes(): sys.exit(f"{f} in dist is not the one in scripts. Run build.ps1 again.")
    files["copy into the runner/" + to + f] = data
extra = {p.relative_to(dist).as_posix() for p in dist.rglob("*") if p.is_file()} - set(PLAY) - {"SHA256SUMS.txt"}
if extra: sys.exit(f"Not expected in dist: {extra}")
text = lambda p: (root / p).read_text(encoding="utf8").replace("\r\n", "\n").replace("\n", "\r\n").encode("utf8")
files["INSTALL.txt"], files["CHANGELOG.md"], files["COMPATIBILITY.md"] = text("docs/INSTALL.txt"), text("CHANGELOG.md"), text("docs/COMPATIBILITY.md")
notice = re.search(r"```text\n(MIT License.*?)```", (root / "docs/LICENSING.md").read_text(encoding="utf8"), re.S)[1]
files["THIRD-PARTY-NOTICES.txt"] = ("scripts/lib/scout_areas.luau holds positions and place names adapted from ViceHook's\nmenu/placelist.h, under this licence:\n\n" + notice).replace("\n", "\r\n").encode("utf8")
if (root / "LICENSE").exists(): files["LICENSE.txt"] = text("LICENSE")
elif candidate: files["LICENSE.txt"] = b"RELEASE CANDIDATE, NOT TO BE SHARED.\r\nScout's licence has not been chosen yet. Until then all rights are reserved.\r\n"
else: sys.exit("No LICENSE file: choose the licence first (docs/LICENSING.md), or use --candidate.")
files["SHA256SUMS.txt"] = "".join(f"{hashlib.sha256(d).hexdigest()} *{n}\n" for n, d in sorted(files.items())).encode()
for n, d in files.items():
    if n.endswith((".asi", ".png")): continue
    if re.search(rb"[A-Za-z]:\\Users\\|/Users/|/home/", d): sys.exit(f"A personal path in {n}.")
top = f"Scout-{name}"; out = root / "release" / (top + ("-CANDIDATE" if candidate and not (root / "LICENSE").exists() else "") + ".zip"); out.parent.mkdir(exist_ok=True)
with zipfile.ZipFile(out, "w", zipfile.ZIP_DEFLATED, compresslevel=9) as z:
    for n in sorted(files):
        i = zipfile.ZipInfo(f"{top}/{n}", (2026, 12, 30, 0, 0, 0)); i.compress_type = zipfile.ZIP_DEFLATED; i.external_attr = 0o644 << 16; z.writestr(i, files[n])
digest = hashlib.sha256(out.read_bytes()).hexdigest(); out.with_suffix(".zip.sha256").write_text(f"{digest} *{out.name}\n", newline="\n"); print(out.name, out.stat().st_size, digest)
