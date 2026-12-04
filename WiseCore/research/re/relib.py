"""Small static-RE helpers for DuneSandbox-Win64-Shipping.exe (no game execution).

Usage from other scripts:  from relib import Image;  img = Image()
All addresses handled here are RVAs (image base excluded) unless noted.
"""
import os, struct, bisect
import numpy as np
import pefile
from capstone import Cs, CS_ARCH_X86, CS_MODE_64

EXE = os.environ.get('DUNE_EXE', '/home/wisedragoon/Games/Steam/steamapps/common/DuneAwakening/'
                     'DuneSandbox/Binaries/Win64/DuneSandbox-Win64-Shipping.exe')


class Image:
    def __init__(self, path=EXE):
        self.pe = pefile.PE(path, fast_load=True)
        self.base = self.pe.OPTIONAL_HEADER.ImageBase
        raw = open(path, 'rb').read()
        size = self.pe.OPTIONAL_HEADER.SizeOfImage
        mem = bytearray(size)
        self.secs = {}
        for s in self.pe.sections:
            name = s.Name.rstrip(b'\0').decode()
            n = min(s.SizeOfRawData, s.Misc_VirtualSize)
            mem[s.VirtualAddress:s.VirtualAddress + n] = raw[s.PointerToRawData:s.PointerToRawData + n]
            self.secs[name] = (s.VirtualAddress, s.Misc_VirtualSize)
        self.mem = bytes(mem)
        self.np = np.frombuffer(self.mem, dtype=np.uint8)
        self.md = Cs(CS_ARCH_X86, CS_MODE_64)
        self.md.detail = False
        self._load_pdata()

    # ---- .pdata (RUNTIME_FUNCTION: begin, end, unwind) ----
    def _load_pdata(self):
        d = self.pe.OPTIONAL_HEADER.DATA_DIRECTORY[3]
        arr = np.frombuffer(self.mem[d.VirtualAddress:d.VirtualAddress + d.Size], dtype='<u4').reshape(-1, 3)
        arr = arr[arr[:, 0] != 0]
        order = np.argsort(arr[:, 0], kind='stable')
        self.rf = arr[order]
        self.rf_begin = self.rf[:, 0]

    def func_of(self, rva):
        """Return (begin, end) of the .pdata entry covering rva, walking chained unwind
        info (UNW_FLAG_CHAININFO) back to the primary function start."""
        i = int(np.searchsorted(self.rf_begin, rva, side='right')) - 1
        if i < 0:
            return None
        b, e, u = (int(x) for x in self.rf[i])
        if not (b <= rva < e):
            return None
        start, end = b, e
        # follow chain to the primary entry
        for _ in range(16):
            flags = self.mem[u] >> 3
            if not (flags & 4):
                break
            cnt = self.mem[u + 2]
            off = u + 4 + ((cnt + 1) & ~1) * 2
            b, e, u = struct.unpack_from('<III', self.mem, off)
            start = b
        return start, end

    def u8(self, rva): return self.mem[rva]
    def u32(self, rva): return struct.unpack_from('<I', self.mem, rva)[0]
    def u64(self, rva): return struct.unpack_from('<Q', self.mem, rva)[0]

    def va2rva(self, va): return va - self.base

    # ---- strings ----
    def find_utf16(self, s, exact=True):
        pat = s.encode('utf-16-le') + (b'\0\0' if exact else b'')
        out, i = [], self.mem.find(pat)
        while i != -1:
            if i % 2 == 0:
                out.append(i)
            i = self.mem.find(pat, i + 1)
        return out

    def find_ascii(self, s, exact=True):
        pat = s.encode() + (b'\0' if exact else b'')
        out, i = [], self.mem.find(pat)
        while i != -1:
            out.append(i)
            i = self.mem.find(pat, i + 1)
        return out

    # ---- RIP-relative references into a target RVA (any instruction) ----
    def _scan_disp(self, targets_fn, chunk=1 << 24):
        """Yield positions p in .text whose int32 at p, d, satisfies targets_fn(p, d) (vectorised)."""
        tb, ts = self.secs['.text']
        for c0 in range(tb, tb + ts - 4, chunk):
            c1 = min(c0 + chunk, tb + ts - 4)
            seg = self.np[c0:c1 + 3].astype(np.int64)
            d = seg[:-3] | (seg[1:-2] << 8) | (seg[2:-1] << 16) | (seg[3:] << 24)
            d = np.where(d >= 2**31, d - 2**32, d)
            pos = np.arange(c0, c1, dtype=np.int64)
            for h in np.nonzero(targets_fn(pos, d))[0]:
                yield int(pos[h])

    def rip_refs(self, target):
        """Instruction addresses in .text that reference target via [rip+disp]."""
        res = set()
        for p in self._scan_disp(lambda pos, d: ((pos + 4 + d) <= target) & ((pos + 8 + d) >= target)):
            a = self.insn_with_disp_at(p, target)
            if a is not None:
                res.add(a)
        return sorted(res)

    def insn_with_disp_at(self, p, target):
        """Find an instruction starting at p-1..p-7 that decodes with its disp at p and
        references target via rip."""
        for back in range(1, 8):
            a = p - back
            for ins in self.md.disasm(self.mem[a:a + 16], a, 1):
                if ins.size > back and '[rip' in ins.op_str:
                    # compute target
                    try:
                        d = int(ins.op_str.split('[rip')[1].split(']')[0].replace(' ', ''), 16)
                    except Exception:
                        continue
                    if a + ins.size + d == target:
                        return a
        return None

    # ---- disassembly ----
    def dis(self, start, end=None, count=None, maxlen=0x4000):
        if end is None:
            f = self.func_of(start)
            end = f[1] if f else start + maxlen
        out = []
        for ins in self.md.disasm(self.mem[start:end], start):
            out.append(ins)
            if count and len(out) >= count:
                break
        return out

    def fmt(self, ins, annotate=True):
        s = f'{ins.address:#010x}: {ins.mnemonic:6} {ins.op_str}'
        if annotate and '[rip' in ins.op_str:
            try:
                d = int(ins.op_str.split('[rip')[1].split(']')[0].replace(' ', ''), 16)
                t = ins.address + ins.size + d
                s += f'    ; -> {t:#x}' + self.describe(t)
            except Exception:
                pass
        elif annotate and ins.mnemonic in ('call', 'jmp') and ins.op_str.startswith('0x'):
            s += f'    ; {self.describe(int(ins.op_str, 16))}'
        return s

    def describe(self, t):
        # try utf16 string
        if 0 <= t < len(self.mem) - 4:
            b = self.mem[t:t + 160]
            try:
                j = b.find(b'\0\0')
                while j != -1 and j % 2:
                    j = b.find(b'\0\0', j + 1)
                if j > 4:
                    s = b[:j].decode('utf-16-le')
                    if s.isprintable():
                        return f' u"{s[:70]}"'
            except Exception:
                pass
        return ''

    def vtable(self, rva, n=120):
        return [self.u64(rva + 8 * i) - self.base for i in range(n)]

    def callers(self, target):
        """Direct E8 call / E9 jmp rel32 sites to target in .text."""
        res = []
        for p in self._scan_disp(lambda pos, d: pos + 4 + d == target):
            op = self.mem[p - 1]
            if op in (0xE8, 0xE9):
                res.append((p - 1, 'call' if op == 0xE8 else 'jmp'))
        return sorted(res)

    def qword_refs(self, va_target, sec='.rdata'):
        b, s = self.secs[sec]
        pat = struct.pack('<Q', va_target)
        out, i = [], self.mem.find(pat, b, b + s)
        while i != -1:
            if i % 8 == 0:
                out.append(i)
            i = self.mem.find(pat, i + 1, b + s)
        return out
