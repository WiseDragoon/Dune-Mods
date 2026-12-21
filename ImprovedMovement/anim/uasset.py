"""Reads a cooked Unreal Engine 5.2 package as retoc unpacks it (.uasset header + .uexp data, tagged properties)."""
import struct


class Reader:
    def __init__(self, data, at=0):
        self.data, self.at = data, at

    def unpack(self, fmt):
        values = struct.unpack_from('<' + fmt, self.data, self.at)
        self.at += struct.calcsize('<' + fmt)
        return values if len(values) > 1 else values[0]

    def int32(self):
        return self.unpack('i')

    def string(self):
        n = self.int32()
        size = n if n >= 0 else -2 * n
        raw = self.data[self.at:self.at + size]
        self.at += size
        return raw[:-1].decode('latin-1') if n >= 0 else raw[:-2].decode('utf-16-le')


class Package:
    def __init__(self, path):
        self.head = path.with_suffix('.uasset').read_bytes()
        self.body = path.with_suffix('.uexp').read_bytes()
        r = Reader(self.head)
        assert r.unpack('I') == 0x9E2A83C1, 'not a package'
        r.at += 5 * 4
        custom_versions = r.int32()
        r.at += 20 * custom_versions
        self.header_size = r.int32()
        r.string()
        r.at += 4  # package flags
        count, offset = r.unpack('ii')
        _, _, _, _, export_count, export_at, import_count, import_at, depends_at = struct.unpack_from('<9i', self.head, r.at)
        names = Reader(self.head, offset)
        self.names = []
        for _ in range(count):
            self.names.append(names.string())
            names.at += 4  # hashes
        imports = []
        for k in range(import_count):
            r = Reader(self.head, import_at + 32 * k)
            r.at += 16
            r.int32()
            imports.append(self.name(r))
        size = (depends_at - export_at) // export_count
        self.exports = []  # (object name, class name, start in body, size, position of the entry in head)
        for k in range(export_count):
            entry = export_at + size * k
            r = Reader(self.head, entry)
            cls, _, _, _ = r.unpack('iiii')
            name = self.name(r)
            r.at += 4
            length, offset = r.unpack('qq')
            kind = imports[-cls - 1] if cls < 0 else 'Class'
            self.exports.append((name, kind, offset - self.header_size, length, entry))

    def name(self, r):
        index, number = r.unpack('ii')
        return self.names[index] if number == 0 else f'{self.names[index]}_{number - 1}'

    def export(self, kind):
        return next(e for e in self.exports if e[1] == kind)

    def tags(self, r):
        """The tagged properties at r, to the closing None: {name: (type, extra, start of value, size)}."""
        out = {}
        while True:
            name = self.name(r)
            if name == 'None':
                return out
            kind = self.name(r)
            size, _ = r.unpack('ii')
            extra = None
            if kind == 'StructProperty':
                extra = self.name(r)
                r.at += 16
            elif kind == 'BoolProperty':
                extra = r.unpack('B')
            elif kind in ('ByteProperty', 'EnumProperty', 'ArrayProperty', 'SetProperty'):
                extra = self.name(r)
            elif kind == 'MapProperty':
                extra = (self.name(r), self.name(r))
            if r.unpack('B'):
                r.at += 16
            out[name] = (kind, extra, r.at, size)
            r.at += size

    def structs(self, tag):
        """The elements of an array of structs, each as its tags."""
        r = Reader(self.body, tag[2])
        count = r.int32()
        r.at += 49  # the inner property's own tag
        return [self.tags(r) for _ in range(count)]

    def numbers(self, tag, fmt):
        return Reader(self.body, tag[2]).unpack(fmt)


def transform(package, tags):
    """(rotation xyzw, translation, scale) from a tagged FTransform."""
    return (package.numbers(tags['Rotation'], '4d'), package.numbers(tags['Translation'], '3d'),
            package.numbers(tags['Scale3D'], '3d') if 'Scale3D' in tags else (1.0, 1.0, 1.0))
