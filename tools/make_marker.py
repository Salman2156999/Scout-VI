"""Writes ScoutSandbox.asi, a very small Windows library. All it does, once, when it is loaded:
    n = GetEnvironmentVariableW("SANDBOXMODE_STATE", value, 200);  if (n == 0 || n >= 200 || value doesn't start with "sandbox ") stop;
    page = VirtualAlloc(0x5C0700000000, 4096, reserve + commit, read/write);  if (page) copy 32 bytes of text into it;
Sandbox Mode loads the .asi files in its own folder only when the sandbox is opened, after setting that variable to
"sandbox <copy>" (or to "story"). Asking for it too keeps Scout out of the story even if this file is loaded some other way:
ticked for the story, or moved beside ViceHook.dll by Sandbox Mode's uninstall. Scout.luau looks at that address: the
text is there only in a sandbox session, and goes with the game's process. If the address is taken, nothing is written and
Scout stays off. No threads, no hooks, no files, no game functions.
It is assembled here so that no C++ compiler is needed. (A library without any code was tried: Windows 11 won't keep one
at a fixed address.)
Usage: python tools/make_marker.py <output file>      Test it with tests/test_marker.py"""
import pathlib, struct, sys
AT = 0x5C0700000000              # far from where Windows puts programs, libraries and heaps
TEXT = b"SCOUT-SANDBOX-MARKER-1".ljust(32, b"\0")
CODE, DATA = 0x1000, 0x2000      # where the two sections are, from the start of the library
IMPORTS, LOOKUP, IAT, NAME, NAME2, DLL, UNWIND, PDATA, VARIABLE, SANDBOX, VALUE = (
    DATA + o for o in (0x20, 0x50, 0x70, 0x90, 0xA0, 0xC0, 0xD0, 0xE0, 0x100, 0x140, 0x200))   # VALUE: 200 characters, zeros

def code():
    c = b""
    def rip(op, target): return op + struct.pack("<i", target - (CODE + len(c) + len(op) + 4))  # an address relative to the next instruction
    c += bytes.fromhex("4883EC28")                 # sub  rsp, 28h
    c += bytes.fromhex("83FA01")                   # cmp  edx, 1            DLL_PROCESS_ATTACH?
    jump1 = len(c); c += b"\x75\0"                 # jne  done
    c += rip(b"\x48\x8D\x0D", VARIABLE)           # lea  rcx, [variable's name]
    c += rip(b"\x48\x8D\x15", VALUE)              # lea  rdx, [value]
    c += b"\x41\xB8" + struct.pack("<I", 200)     # mov  r8d, 200
    c += rip(b"\xFF\x15", IAT + 8)                 # call [GetEnvironmentVariableW]
    c += bytes.fromhex("FFC8")                     # dec  eax               0 (not set) becomes the largest number
    c += b"\x3D" + struct.pack("<I", 199)          # cmp  eax, 199
    jump3 = len(c); c += b"\x73\0"                 # jae  done             not set, or too long
    c += rip(b"\x0F\x10\x05", VALUE)              # movups xmm0, [value]    its first 8 characters
    c += rip(b"\x0F\x10\x0D", SANDBOX)            # movups xmm1, ["sandbox "]
    c += bytes.fromhex("660F74C1")                 # pcmpeqb xmm0, xmm1
    c += bytes.fromhex("660FD7C0")                 # pmovmskb eax, xmm0
    c += b"\x3D" + struct.pack("<I", 0xFFFF)       # cmp  eax, FFFFh
    jump4 = len(c); c += b"\x75\0"                 # jne  done             some other word
    c += b"\x48\xB9" + struct.pack("<Q", AT)       # mov  rcx, AT
    c += b"\xBA" + struct.pack("<I", 0x1000)       # mov  edx, 4096
    c += b"\x41\xB8" + struct.pack("<I", 0x3000)   # mov  r8d, MEM_RESERVE | MEM_COMMIT
    c += b"\x41\xB9" + struct.pack("<I", 4)        # mov  r9d, PAGE_READWRITE
    c += rip(b"\xFF\x15", IAT)                     # call [VirtualAlloc]
    c += bytes.fromhex("4885C0")                   # test rax, rax
    jump2 = len(c); c += b"\x74\0"                 # jz   done
    c += rip(b"\x0F\x10\x05", DATA)                # movups xmm0, [text]
    c += rip(b"\x0F\x10\x0D", DATA + 16)           # movups xmm1, [text + 16]
    c += bytes.fromhex("0F1100")                   # movups [rax], xmm0
    c += bytes.fromhex("0F114810")                 # movups [rax + 16], xmm1
    done = len(c)
    c += b"\xB8\x01\0\0\0"                         # done: mov eax, 1       TRUE: loaded
    c += bytes.fromhex("4883C428C3")               # add  rsp, 28h / ret
    c = bytearray(c)
    for j in (jump1, jump2, jump3, jump4):
        assert done - j - 2 < 128; c[j + 1] = done - j - 2
    return bytes(c)

def build():
    text = code(); data = bytearray(0x200)
    def put(at, b): data[at - DATA:at - DATA + len(b)] = b
    put(DATA, TEXT)
    put(IMPORTS, struct.pack("<IIIII", LOOKUP, 0, 0, DLL, IAT))         # one library, then an empty entry
    put(LOOKUP, struct.pack("<QQQ", NAME, NAME2, 0)); put(IAT, struct.pack("<QQQ", NAME, NAME2, 0))
    put(NAME, b"\0\0VirtualAlloc\0"); put(NAME2, b"\0\0GetEnvironmentVariableW\0"); put(DLL, b"KERNEL32.dll\0")
    put(UNWIND, bytes.fromhex("0104010004420000"))                      # how to undo "sub rsp, 28h"
    put(PDATA, struct.pack("<III", CODE, CODE + len(text), UNWIND))
    put(VARIABLE, "SANDBOXMODE_STATE\0".encode("utf-16le")); put(SANDBOX, "sandbox ".encode("utf-16le"))
    dirs = [(0, 0)] * 16; dirs[1] = (IMPORTS, 40); dirs[3] = (PDATA, 12); dirs[12] = (IAT, 24)
    dos = b"MZ".ljust(0x3C, b"\0") + struct.pack("<I", 0x40)
    coff = struct.pack("<HHIIIHH", 0x8664, 2, 0, 0, 0, 240, 0x0002 | 0x0020 | 0x2000)                       # image, >2 GB, DLL
    opt = struct.pack("<HBBIIIII", 0x20B, 1, 0, 0x200, 0x200, 0, CODE, CODE)
    opt += struct.pack("<QIIHHHHHHIIIIHH", 0x180000000, 0x1000, 0x200, 6, 0, 0, 0, 6, 0, 0, 0x3000, 0x200, 0, 2, 0x0160)  # may be moved, NX
    opt += struct.pack("<QQQQII", 0x100000, 0x1000, 0x100000, 0x1000, 0, 16) + b"".join(struct.pack("<II", *d) for d in dirs)
    assert len(opt) == 240
    sections = struct.pack("<8sIIIIIIHHI", b".text", len(text), CODE, 0x200, 0x200, 0, 0, 0, 0, 0x60000020)
    sections += struct.pack("<8sIIIIIIHHI", b".data", 0x400, DATA, 0x200, 0x400, 0, 0, 0, 0, 0xC0000040)
    return (dos + b"PE\0\0" + coff + opt + sections).ljust(0x200, b"\0") + text.ljust(0x200, b"\0") + bytes(data)

if __name__ == "__main__":
    out = pathlib.Path(sys.argv[1]); out.parent.mkdir(parents=True, exist_ok=True); out.write_bytes(build()); print("wrote", out)
