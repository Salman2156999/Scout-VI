"""Looks up, in code Scout's author did not write, which argument types each native Scout uses is called with.
Writes tests/signatures.json, which build.ps1 compares Scout with. VISE's validator checks names, NOT arguments.
The number is how many other files use that form (at most 3 were counted in the first version).
Usage: python tests/find_signatures.py <VISE folder> [folder with other scripts ...]   (only when Scout uses a new native)"""
import collections, json, pathlib, re, sys
here = pathlib.Path(__file__).resolve().parent
if len(sys.argv) < 2: sys.exit(__doc__)
places = [pathlib.Path(a) for a in sys.argv[1:]]
CALL = re.compile(r'"([A-Z0-9]+::\w+)"\s*,\s*"([^"\s]*->[^"\s]*)"')
seen = collections.defaultdict(lambda: collections.defaultdict(set))
for place in places:
    for f in place.rglob("*.luau"):
        if f.name.startswith("Scout"): continue
        for name, sig in CALL.findall(f.read_text(encoding="utf8", errors="replace")): seen[name][sig].add(f.name)
# natives other mods call by a variable name, read by hand
seen["ENTITY::_GET_ENTITY_ATTACHED_TO_PED_RIGHT_HAND"]["h->h"].add("discord_rpc.luau (by hand)")
seen["ENTITY::_GET_ENTITY_ATTACHED_TO_PED_LEFT_HAND"]["h->h"].add("discord_rpc.luau (by hand)")
code = (here.parent / "scripts" / "Scout.luau").read_text(encoding="utf8")
used = sorted(set(re.findall(r'"([A-Z0-9]+::\w+)"', code)))
out = {n: {s: len(fs) for s, fs in sorted(seen[n].items())} for n in used}
(here / "signatures.json").write_text(json.dumps(out, indent=1), encoding="utf8")
for n in used: print(n, "|", "  ;  ".join(f"{s} ({len(seen[n][s])})" for s in out[n]) or "NOWHERE")
