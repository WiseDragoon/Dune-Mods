#!/usr/bin/env python3
"""Says what a native class of the game really has, from the exe's own tables, without the game running.

    python3 tools/exe_class.py SetJustification m_IconBrush ButtonWidget:SetText

For each name: the functions declared beside it (one line per class that declares a function of that name) and the fields declared beside it.
The tables do not name the class, but its other functions and fields tell which one it is; a class's parents are not listed with it. Nothing
printed for a name means no native class has it. Check every field and function here before the first try of code that drives a widget: a field
that is not there reads as an empty stand-in in Lua, and writing that into a struct crashes the game.
DUNE_EXE names another exe than the installed one.
"""
import mmap
import os
import struct
import sys

EXE = os.environ.get('DUNE_EXE') or os.path.expanduser(
    '~/Games/Steam/steamapps/common/DuneAwakening/DuneSandbox/Binaries/Win64/DuneSandbox-Win64-Shipping.exe')


class Exe:
    def __init__(self, path):
        with open(path, 'rb') as f:
            self.b = mmap.mmap(f.fileno(), 0, access=mmap.ACCESS_READ)
        pe = struct.unpack_from('<I', self.b, 0x3C)[0]
        count, optional = struct.unpack_from('<H', self.b, pe + 6)[0], struct.unpack_from('<H', self.b, pe + 20)[0]
        self.base = struct.unpack_from('<Q', self.b, pe + 48)[0]
        self.sections = []  # name, address, size in memory, place in the file, size in the file
        for i in range(count):
            o = pe + 24 + optional + 40 * i
            size, address, raw, place = struct.unpack_from('<IIII', self.b, o + 8)
            self.sections.append((self.b[o:o + 8].rstrip(b'\0').decode(), address, size, place, raw))
        self.data = [s for s in self.sections if s[0] in ('.rdata', '.data')]
        self.code = next(s for s in self.sections if s[0] == '.text')

    def place(self, pointer):
        rva = pointer - self.base
        for _, address, _, place, raw in self.sections:
            if address <= rva < address + raw:
                return place + rva - address
        return None

    def pointer(self, place):
        return next(self.base + s[1] + place - s[3] for s in self.sections if s[3] <= place < s[3] + s[4])

    def q(self, place):
        return struct.unpack_from('<Q', self.b, place)[0]

    def is_code(self, pointer):
        return self.code[1] <= pointer - self.base < self.code[1] + self.code[2]

    def name(self, pointer):
        o = self.place(pointer)
        end = self.b.find(b'\0', o, o + 200) if o is not None else -1
        s = self.b[o:end] if end > 0 else b''
        return s.decode() if s and s.isascii() and s.replace(b'_', b'').isalnum() else None

    def find(self, pattern):
        for s in self.data:
            at = self.b.find(pattern, s[3], s[3] + s[4])
            while at >= 0:
                yield at
                at = self.b.find(pattern, at + 1, s[3] + s[4])

    def pointers_to(self, place):
        return (p for p in self.find(struct.pack('<Q', self.pointer(place))) if p % 8 == 0)

    def strings(self, name):
        return (at + 1 for at in self.find(b'\0' + name.encode() + b'\0'))

    def functions(self, name):
        """FClassFunctionLinkInfo[]: { constructor, name } pairs."""
        def entry(o):
            return self.name(self.q(o + 8)) if self.is_code(self.q(o)) else None
        for s in self.strings(name):
            for p in self.pointers_to(s):
                yield self.run(p - 8, 16, entry)

    def fields(self, name):
        """FPropertyParamsBase*[]: each points to a struct that starts with the name."""
        def entry(o):
            params = self.place(self.q(o))
            return self.name(self.q(params)) if params is not None else None
        for s in self.strings(name):
            for params in self.pointers_to(s):
                for p in self.pointers_to(params):
                    yield self.run(p, 8, entry)

    @staticmethod
    def run(o, step, entry):
        """The whole list the entry at `o` is in."""
        if not entry(o):
            return ()
        while entry(o - step):
            o -= step
        names = []
        while entry(o):
            names.append(entry(o))
            o += step
        return tuple(names)


def main():
    if len(sys.argv) < 2:
        sys.exit(__doc__)
    exe = Exe(EXE)
    for name in sys.argv[1:]:
        name = name.split(':')[-1]
        print(name)
        for kind, found in (('function of', exe.functions(name)), ('field of', exe.fields(name))):
            for names in sorted(set(found) - {()}, key=len):
                print(f'  {kind} the class with: {" ".join(names)}')


main()
