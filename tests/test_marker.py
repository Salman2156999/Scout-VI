"""Loads ScoutSandbox.asi in this Python process the way Sandbox Mode does, and reads it the way Scout does. No game.
Usage: python tests/test_marker.py <ScoutSandbox.asi>"""
import ctypes, os, pathlib, re, subprocess, sys
from ctypes import wintypes as w
path = str(pathlib.Path(sys.argv[1]).resolve()); here = pathlib.Path(__file__).resolve().parent
code = (here.parent / "scripts" / "Scout.luau").read_text(encoding="utf8")
AT = int(re.search(r'SANDBOX_AT = "(0x[0-9A-F]+)"', code)[1], 16); TEXT = re.search(r'SANDBOX_TEXT = "([^"]+)"', code)[1].encode()
k = ctypes.WinDLL("kernel32", use_last_error=True)
k.LoadLibraryExW.restype = ctypes.c_void_p; k.LoadLibraryExW.argtypes = [w.LPCWSTR, w.HANDLE, w.DWORD]
k.GetCurrentProcess.restype = w.HANDLE; k.FreeLibrary.argtypes = [ctypes.c_void_p]
k.ReadProcessMemory.argtypes = [w.HANDLE, ctypes.c_void_p, ctypes.c_void_p, ctypes.c_size_t, ctypes.c_void_p]
k.VirtualAlloc.restype = ctypes.c_void_p; k.VirtualAlloc.argtypes = [ctypes.c_void_p, ctypes.c_size_t, w.DWORD, w.DWORD]
def read():
    b = ctypes.create_string_buffer(len(TEXT))
    return b.raw if k.ReadProcessMemory(k.GetCurrentProcess(), AT, b, len(TEXT), None) else None
def load(): return k.LoadLibraryExW(path, None, 8)  # LOAD_WITH_ALTERED_SEARCH_PATH, as Sandbox Mode
def run(what, value):  # each case in a process of its own, as each game session is
    env = {k_: v for k_, v in os.environ.items() if k_ != "SANDBOXMODE_STATE"}
    if value is not None: env["SANDBOXMODE_STATE"] = value
    return subprocess.run([sys.executable, __file__, path, what], env=env).returncode
if len(sys.argv) == 2:
    good = "sandbox 20261230-195531"  # as Sandbox Mode writes it
    codes = [run("on", good), run("taken", good)] + [run("off", v) for v in (None, "story", "sandbox", "Sandbox 1", "sandboxes", "sandbox " + "9" * 300)]
    sys.exit(1 if any(codes) else 0)
what = sys.argv[2]; state = str(os.environ.get("SANDBOXMODE_STATE"))[:30]
if what == "taken":
    assert k.VirtualAlloc(AT, 0x1000, 0x3000, 4) == AT; assert load() and read() == b"\0" * len(TEXT)
    print("ok    address taken: nothing written over it, so Scout stays off"); sys.exit()
assert read() is None
m = load(); assert m, f"Windows error {ctypes.get_last_error()}"
if what == "off":
    assert read() is None; print(f"ok    state {state}: loaded, writes nothing"); sys.exit()
assert read() == TEXT; print(f"ok    state {state}: the text is at {AT:#x}")
assert load() == m and read() == TEXT; k.FreeLibrary(m); k.FreeLibrary(m)
assert load() and read() == TEXT; print("ok    loaded twice, unloaded, loaded again: still right")
