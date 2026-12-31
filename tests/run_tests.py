"""Runs Scout against a simulated game, with VISE's real drawing library.
Usage: python run_tests.py <path to luau.exe> [folder for page previews]
A pass means Scout's logic is right. It says nothing about the real game."""
import json, os, pathlib, re, subprocess, sys, tempfile
here = pathlib.Path(__file__).resolve().parent
vise = pathlib.Path(os.environ.get("SCOUT_VISE") or here.parents[1] / "vise")  # a VISE folder; its library is not part of this repository
lib = next((p for p in (vise / "lib", vise / "scripts" / "lib") if (p / "ui_kit_draw.luau").exists()), None)
if lib is None: sys.exit(f"No VISE library in {vise}. Set SCOUT_VISE to a VISE 0.9.10 folder.")
read = lambda p: p.read_text(encoding="utf8").replace("export type", "type")
scripts = pathlib.Path(os.environ.get("SCOUT_SCRIPTS") or here.parent / "scripts")  # other scripts, and one case only: test_regressions.py
only = os.environ.get("SCOUT_ONLY", "")
def module(name, body): return f"local function {name}(vise: any, require: any): any\n{body}\nend\n"
text = "\n".join([module("load_font", read(lib / "ui_kit_font.luau")), module("load_draw", read(lib / "ui_kit_draw.luau")),
    module("load_scout_file", "local utf8, os, debug = nil, nil, nil  -- not in VISE's Luau\n" + read(scripts / "Scout.luau")),
    module("load_areas", read(scripts / "lib" / "scout_areas.luau")), module("load_backup", read(scripts / "ScoutBackup.luau")),
    "local function load_scout(vise: any, areas: any) local d: any; load_scout_file(vise, function(n)"
    " if n == 'scout_areas' then assert(areas, 'module not found') return load_areas(vise, nil) end assert(n == 'ui_kit_draw', n)"
    " d = d or load_draw(vise, function() return load_font(vise, nil) end) return d end) end",
    read(here / "mock.luau").replace("return Mock\n", ""), f"local ONLY = {json.dumps(only)}", read(here / "cases.luau")])
with tempfile.TemporaryDirectory() as d:
    f = pathlib.Path(d) / "all.luau"; f.write_text(text, encoding="utf8")
    r = subprocess.run([str(pathlib.Path(sys.argv[1]).resolve()), str(f)], capture_output=True, text=True, encoding="utf8", errors="replace")
# every native's arguments, against code by other authors (find_signatures.py)
known = json.loads(read(here / "signatures.json")); bad_sigs = []
code = read(here.parent / "scripts" / "Scout.luau"); sigs = dict(re.findall(r'"([A-Z0-9]+::\w+)"\s*,\s*"([^"\s]*->[^"\s]*)"', code))
for name in re.findall(r'"([A-Z0-9]+::\w+)"', code):
    sig = sigs.get(name, "h->h" if "_ATTACHED_TO_PED_" in name else None)
    # the phone's model: other mods read its low half (u32); vise.d.luau says the full answer is u64
    if sig not in known.get(name, {}) and (name, sig) != ("MOBILE::_GET_MOBILE_PHONE_MODEL_FOR_PED", "h->u64"): bad_sigs.append(f"{name} {sig}")
print("FAIL  arguments nobody else uses: " + ", ".join(bad_sigs) if bad_sigs else f"ok    arguments of all {len(known)} natives match other authors' code (the phone's model: VISE's type file)")
lines = r.stdout.splitlines(); print("\n".join(l for l in lines if not l.startswith("SPRITE"))); print(r.stderr[:3000])
if len(sys.argv) > 2:
    from PIL import Image
    out = pathlib.Path(sys.argv[2]); out.mkdir(parents=True, exist_ok=True); W, H = 690, 1206
    art = here.parent / "scripts" / "Scout"
    src = {"0xK_scout_app_glyphs": Image.open(art / "glyphs.png").convert("RGBA")}; kit = Image.open(lib / "ui_kit_atlas.png").convert("RGBA")
    pages = {}
    for l in lines:
        if l.startswith("SPRITE"): _, page, *v = l.split(" "); pages.setdefault(page, []).append(v)
    for page, sprites in pages.items():
        im = Image.new("RGBA", (W, H), (255, 0, 255, 255))
        for key, _, cx, cy, w, h, _, cr, cg, cb, ca, u1, v1, u2, v2 in sprites:
            t = src.get(key, kit); cx, cy, w, h, u1, v1, u2, v2 = map(float, (cx, cy, w, h, u1, v1, u2, v2))
            x0, y0 = round((cx - w / 2) * W), round((cy - h / 2) * H); x1, y1 = round((cx + w / 2) * W), round((cy + h / 2) * H)
            if x1 <= x0 or y1 <= y0: continue
            p = t.resize((x1 - x0, y1 - y0), Image.BILINEAR, box=(u1 * t.width, v1 * t.height, max(u2 * t.width, u1 * t.width + .01), max(v2 * t.height, v1 * t.height + .01)))
            tint = [int(float(c)) for c in (cr, cg, cb, ca)]
            p = Image.merge("RGBA", [ch.point(lambda a, k=k: a * k // 255) for ch, k in zip(p.split(), tint)])
            layer = Image.new("RGBA", (W, H), (0, 0, 0, 0)); layer.paste(p, (x0, y0)); im.alpha_composite(layer)
        im.save(out / f"{page}.png")
    if pages:
        sheet = Image.new("RGB", (len(pages) * 360, 610), (90, 90, 90))
        for i, page in enumerate(pages): sheet.paste(Image.open(out / f"{page}.png").convert("RGB").resize((345, 603)), (i * 360 + 7, 3))
        sheet.save(out / "all.png")
sys.exit(0 if r.returncode == 0 and not bad_sigs and re.search(r", 0 failed", r.stdout) else 1)
