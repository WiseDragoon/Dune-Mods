#!/usr/bin/env python3
"""Every item's name in every language of the game, read from its files (2026-12-23), for check.lua. The game does not need to run.

    python3 -I StorageSorter/research/languages/extract.py <DuneAwakening folder> <retoc folder> <empty output folder>

Writes <out>/<language>.lua: { { row name, item name, start of its description, { tags } }, ... } from CDT_BaseItems, and
<out>/<language>.categories.txt: the names of the categories (Scripts/languages.lua). The output is the game's text: keep it out of
the repository.
retoc's folder must hold its Oodle library (liboo2corelinux64.so.9; retoc downloads it on its first run)."""
import ctypes, os, struct, subprocess, sys

GAME, RETOC, OUT = (os.path.abspath(p) for p in sys.argv[1:4])
PAKS = GAME + '/DuneSandbox/Content/Paks'
LANGUAGES = ['en', 'de', 'fr', 'es', 'it', 'pl', 'uk', 'ru', 'pt-BR', 'tr', 'zh-CN', 'zh-TW', 'ko', 'ja']


class Reader:
    def __init__(self, data, at=0):
        self.d, self.o = data, at

    def get(self, fmt):
        v = struct.unpack_from(fmt, self.d, self.o)[0]
        self.o += struct.calcsize(fmt)
        return v

    def text(self):
        n = self.get('<i')
        size = -2 * n if n < 0 else n
        raw = self.d[self.o:self.o + size]
        self.o += size
        return raw.decode('utf-16le' if n < 0 else 'latin-1', 'replace').rstrip('\0')


class Pak:
    """The one .pak that holds the .locres files (unencrypted, Oodle)."""

    def __init__(self, path):
        self.oodle = ctypes.CDLL(RETOC + '/liboo2corelinux64.so.9')
        self.oodle.OodleLZ_Decompress.restype = ctypes.c_ssize_t
        self.f = open(path, 'rb')
        # The footer's index offset is some kilobytes off in this game: the index is found by its mount point instead.
        tail = os.path.getsize(path) - 4_000_000
        self.f.seek(max(0, tail))
        data = self.f.read()
        r = Reader(data, data.index(b'\x0a\0\0\0../../../\0'))
        r.text(), r.get('<I'), r.get('<Q')
        r.get('<I')
        r.o += 36
        r.get('<I')
        at, size = r.get('<Q'), r.get('<Q')
        r.o += 20
        n = r.get('<I')
        self.entries = data[r.o:r.o + n]
        self.f.seek(at)
        q, self.files = Reader(self.f.read(size)), {}
        for _ in range(q.get('<I')):
            folder = q.text()
            for _ in range(q.get('<I')):
                name = q.text()
                self.files[folder + name] = q.get('<i')

    def read(self, path):
        e = Reader(self.entries, self.files[path])
        bits = e.get('<I')
        block = e.get('<I') if bits & 0x3F == 0x3F else (bits & 0x3F) << 11
        field = lambda bit: e.get('<I') if bits >> bit & 1 else e.get('<Q')
        method, count = bits >> 23 & 0x3F, bits >> 6 & 0xFFFF
        assert not bits >> 22 & 1, 'encrypted'
        at, size = field(31), field(30)
        packed = field(29) if method else size
        sizes = [packed] if count == 1 else [e.get('<I') for _ in range(count)]
        self.f.seek(at + 48 + (4 + 16 * len(sizes) if method else 0) + 5)
        if not method:
            return self.f.read(size)
        out = b''
        for n in sizes:
            want = min(block, size - len(out))
            buf = ctypes.create_string_buffer(want)
            got = self.oodle.OodleLZ_Decompress(self.f.read(n), ctypes.c_ssize_t(n), buf, ctypes.c_ssize_t(want), 1, 0, 0, None,
                                                ctypes.c_ssize_t(0), None, None, None, ctypes.c_ssize_t(0), 3)
            assert got == want, path
            out += buf.raw
        return out


def locres(data):
    r = Reader(data, 16)
    assert r.get('<B') == 3, 'locres version'
    r2 = Reader(data, r.get('<q'))
    strings = []
    for _ in range(r2.get('<i')):
        strings.append(r2.text())
        r2.get('<i')
    r.get('<I')
    out = {}
    for _ in range(r.get('<I')):
        r.get('<I')
        space = r.text()
        for _ in range(r.get('<I')):
            r.get('<I')
            key = r.text()
            r.get('<I')
            out[space, key] = strings[r.get('<i')]
    return out


def item_table(base):
    """row name -> { Name, ShortDesc (texts), ItemTags }, from a data table with tagged properties."""
    asset = open(base + '.uasset', 'rb').read()
    names = None
    for o in range(20, 200):
        count, at = struct.unpack_from('<ii', asset, o)
        if not (20 < count < 200000 and 100 < at < 2000):
            continue
        try:
            r, found = Reader(asset, at), []
            for _ in range(count):
                assert abs(struct.unpack_from('<i', asset, r.o)[0]) < 400
                found.append(r.text())
                r.o += 4
            names = found
            break
        except (AssertionError, struct.error):
            continue
    x = Reader(open(base + '.uexp', 'rb').read())

    def name():
        i, n = x.get('<i'), x.get('<i')
        return names[i] + ('_%d' % (n - 1) if n else '')

    def text():
        x.get('<I')
        kind = x.get('<b')
        if kind == 11:
            return name().split('.')[-1], x.text()
        if kind == 0:
            return None, [x.text() for _ in range(3)][2]
        return None, x.text() if x.get('<i') else ''

    def properties(wanted):
        out = {}
        while True:
            n = name()
            if n == 'None':
                return out
            kind, size = name(), x.get('<i')
            x.get('<i')
            struct_name = None
            if kind == 'StructProperty':
                struct_name = name()
                x.o += 16
            elif kind == 'BoolProperty':
                x.o += 1
            elif kind in ('ByteProperty', 'EnumProperty', 'ArrayProperty', 'SetProperty'):
                name()
            elif kind == 'MapProperty':
                name(), name()
            if x.get('<B'):
                x.o += 16
            end = x.o + size
            if n in wanted:
                if kind == 'TextProperty':
                    out[n] = text()
                elif struct_name == 'GameplayTagContainer':
                    out[n] = [name() for _ in range(x.get('<i'))]
                elif kind == 'StructProperty':
                    out[n] = properties(wanted)
            x.o = end

    properties(())
    x.get('<i')
    return {name(): properties(('StaticData', 'Name', 'ShortDesc', 'ItemTags')).get('StaticData', {}) for _ in range(x.get('<i'))}


def quoted(s):
    return "'" + s.replace('\\', '\\\\').replace("'", "\\'").replace('\n', '\\n').replace('\r', '') + "'"


os.makedirs(OUT, exist_ok=True)
subprocess.run([RETOC + '/retoc', 'to-legacy', '--filter', 'Systems/Items/CDT_BaseItems', PAKS, OUT + '/assets'], cwd=RETOC, check=True,
               stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
items = item_table(OUT + '/assets/DuneSandbox/Content/Dune/Systems/Items/CDT_BaseItems')
pak = Pak(PAKS + '/pakchunk0-Windows.pak')
texts = {l: locres(pak.read('DuneSandbox/Content/Localization/Game/%s/Game.locres' % l)) for l in LANGUAGES}
for l in LANGUAGES:
    def said(value):
        if not value:
            return ''
        return value[1] if value[0] is None else texts[l].get(value) or texts['en'].get(value) or ''
    with open('%s/%s.lua' % (OUT, l), 'w', encoding='utf-8') as f:
        f.write('return {\n')
        for row, v in items.items():
            if said(v.get('Name')):
                f.write('{%s,%s,%s,{%s}},\n' % (quoted(row), quoted(said(v['Name'])), quoted(said(v.get('ShortDesc'))[:40]),
                                                ','.join(map(quoted, v.get('ItemTags', [])))))
        f.write('}\n')
    with open('%s/%s.categories.txt' % (OUT, l), 'w', encoding='utf-8') as f:
        for key in sorted(texts['en']):
            if 'GameItemCategory_' in key[1] or 'ExchangeCategory_' in key[1]:
                f.write('%s = %s\n' % (key[1], texts[l].get(key) or texts['en'][key]))
print('%d items in %d languages: %s' % (len(items), len(LANGUAGES), OUT))
