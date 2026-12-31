"""Writes scripts/lib/scout_areas.luau: points of the map and the named town or neighbourhood each belongs to.
Usage: python tools/make_areas.py <ViceHook source>/menu/placelist.h
The source list is ViceHook's, MIT licence (docs/LICENSING.md). Its unnamed parts take the name of the place they are in."""
import collections, pathlib, re, sys
if len(sys.argv) != 2: sys.exit(__doc__)
ROW = re.compile(r'\{"((?:[^"\\]|\\.)*)", (?:nullptr|"((?:[^"\\]|\\.)*)"), (\d+), (true|false), (?:true|false), 0x[0-9A-F]+u, (-?[\d.]+)f, (-?[\d.]+)f\}')
TOWN, AREA, PART, WATER = 3, 4, 5, 6
rows = [(m[1], m[2], int(m[3]), m[4] == "true", float(m[5]), float(m[6]))
        for m in ROW.finditer(pathlib.Path(sys.argv[1]).read_text(encoding="utf8"))]
by_name = {}
for r in rows:
    if r[2] <= AREA: by_name.setdefault(r[0], r)
def label(name):
    """The nearest named town or neighbourhood going up, or None at county level."""
    while name in by_name:
        r = by_name[name]
        if r[2] < TOWN: return None
        if r[3] and name[0].isupper(): return name
        name = r[1]
points = collections.defaultdict(set)
for name, parent, kind, named, x, y in rows:
    if kind in (TOWN, AREA, PART, WATER):
        l = label(name if kind <= AREA else parent)
        if l: points[l].add((round(x), round(y)))
out = ["-- Written by tools/make_areas.py: do not edit. Points of the map (x y, in metres) by town or neighbourhood.",
       "-- Adapted from ViceHook's place list, Copyright (c) 2026 Ethan Aldrich, MIT licence: see docs/LICENSING.md.", "return {"]
for name in sorted(points): out.append(f'    ["{name}"] = "' + " ".join(f"{x} {y}" for x, y in sorted(points[name])) + '",')
out += ["}", ""]
target = pathlib.Path(__file__).resolve().parent.parent / "scripts" / "lib" / "scout_areas.luau"
target.write_text("\n".join(out), encoding="utf8", newline="\n")
print(f"{len(points)} areas, {sum(map(len, points.values()))} points, {target.stat().st_size} bytes")
