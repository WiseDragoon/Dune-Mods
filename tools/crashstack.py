#!/usr/bin/env python3
"""Names the UE4SS.dll frames of the game's last crash, from DuneSandbox.log.

    python3 -I tools/crashstack.py [DuneSandbox.log] [UE4SS.dll]

The game logs a crash's call stack as bare addresses ("UE4SS.dll!0x00006FFFEE183DF9"). Wine loads UE4SS.dll away from
its preferred base, so the base is found from the stack itself: the 64 KB-aligned base at which the most return
addresses directly follow a call instruction. Each frame is then shown with the nearest exported symbol at or below
it (demangled when llvm-undname is installed). Internal functions are not exported, so a far offset (or a "next
export" just above) means the frame is inside an unexported function after that symbol. The first frame is the
faulting instruction itself.
"""
import bisect, glob, os, re, shutil, struct, subprocess, sys

HOME = os.path.expanduser('~')
LOG = sys.argv[1] if len(sys.argv) > 1 else HOME + '/Games/Steam/steamapps/compatdata/1172710/pfx/drive_c/users/steamuser/AppData/Local/DuneSandbox/Saved/Logs/DuneSandbox.log'
DLL = sys.argv[2] if len(sys.argv) > 2 else HOME + '/Downloads/Mods/Dune/Dune Launcher/Runtime/ue4ss/UE4SS.dll'

text = open(LOG, encoding='utf-8', errors='replace').read()
crash = text.rfind('=== Critical error: ===')
if crash < 0:
    sys.exit('no crash in ' + LOG)
block = text[crash:crash + 20000]
reason = re.search(r'Unhandled Exception: [^\n]*', block)
frames = [int(a, 16) for a in re.findall(r'\[Callstack\] 0x([0-9a-fA-F]+) UE4SS\.dll!', block)]
print(reason.group(0) if reason else 'crash', '-', len(frames), 'UE4SS.dll frame(s)')
if not frames:
    sys.exit(0)

data = open(DLL, 'rb').read()
pe = struct.unpack_from('<I', data, 0x3c)[0]
nsec = struct.unpack_from('<H', data, pe + 6)[0]
opt = pe + 24
size_of_image = struct.unpack_from('<I', data, opt + 56)[0]
sections = [struct.unpack_from('<8sIIII', data, opt + struct.unpack_from('<H', data, pe + 20)[0] + i * 40) for i in range(nsec)]

def offset(rva):
    for _, vsize, va, rsize, raw in sections:
        if va <= rva < va + max(vsize, rsize) and rva - va < rsize:
            return raw + rva - va
    return None

def after_call(rva):
    at = offset(rva - 7)
    if at is None:
        return False
    b = data[at:at + 7]
    return (b[2] == 0xE8                                    # call rel32
            or (b[1] == 0xFF and (b[2] & 0x38) == 0x10)     # call [rip/reg + disp32]
            or (b[0] == 0xFF and (b[1] & 0x38) == 0x10)     # call [reg + sib + disp32]
            or (b[4] == 0xFF and (b[5] & 0x38) == 0x10)     # call [reg + disp8]
            or (b[5] == 0xFF and (b[6] & 0xF8) == 0xD0))    # call reg

low = max(frames) - size_of_image
bases = range((max(low, 0) + 0xffff) & ~0xffff, min(frames) + 1, 0x10000)
score, base = max((sum(after_call(f - b) for f in frames[1:]), b) for b in bases)
print('UE4SS.dll base %#x (%d of %d return addresses follow a call)' % (base, score, len(frames) - 1))

exports = offset(struct.unpack_from('<I', data, opt + 112)[0])
nfun, nnames, afun, anames, aords = struct.unpack_from('<IIIII', data, exports + 20)
funcs = struct.unpack_from('<%dI' % nfun, data, offset(afun))
symbols = []
for i in range(nnames):
    name_at = offset(struct.unpack_from('<I', data, offset(anames) + 4 * i)[0])
    ordinal = struct.unpack_from('<H', data, offset(aords) + 2 * i)[0]
    symbols.append((funcs[ordinal], data[name_at:data.index(b'\0', name_at)].decode()))
symbols.sort()
keys = [s[0] for s in symbols]
undname = shutil.which('llvm-undname') or next(iter(sorted(glob.glob('/usr/bin/llvm-undname*'))), None)

def demangle(name):
    if not undname or not name.startswith('?'):
        return name
    out = subprocess.run([undname, name], capture_output=True, text=True).stdout.splitlines()
    return out[1].strip() if len(out) > 1 else name

for n, f in enumerate(frames):
    rva = f - base
    i = bisect.bisect_right(keys, rva) - 1
    following = keys[i + 1] if i + 1 < len(keys) else 0
    print('%2d  rva %#08x  +%#x (next export %#x)  %s' % (n, rva, rva - keys[i], following, demangle(symbols[i][1])))
