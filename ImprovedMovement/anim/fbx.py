"""Reads a binary FBX animation: each joint's parent and its position and rotation in the world, frame by frame.
Run on files, it empties the pictures embedded in them, which the build does not read and which are most of their size:
python3 fbx.py motions/*.fbx"""
import pathlib
import struct
import sys
import zlib

import numpy as np

TICKS_PER_SECOND = 46186158000


def _nodes(data):
    """The file as nested (name, properties, children)."""
    wide = struct.unpack_from('<I', data, 23)[0] >= 7500
    head = '<QQQ' if wide else '<III'

    def value(at):
        kind = chr(data[at])
        at += 1
        if kind in 'YCIFDL':
            fmt = {'Y': '<h', 'C': '<?', 'I': '<i', 'F': '<f', 'D': '<d', 'L': '<q'}[kind]
            return struct.unpack_from(fmt, data, at)[0], at + struct.calcsize(fmt)
        if kind in 'fdlib':
            count, encoded, size = struct.unpack_from('<III', data, at)
            at += 12
            raw = data[at:at + size]
            if encoded == 1:
                raw = zlib.decompress(raw)
            fmt = {'f': 'f', 'd': 'd', 'l': 'q', 'i': 'i', 'b': '?'}[kind]
            return list(struct.unpack(f'<{count}{fmt}', raw)), at + size
        assert kind in 'SR', (kind, at)
        size = struct.unpack_from('<I', data, at)[0]
        raw = data[at + 4:at + 4 + size]
        return (raw.decode('utf-8', 'replace') if kind == 'S' else raw), at + 4 + size

    def node(at):
        end, count, size = struct.unpack_from(head, data, at)
        at += struct.calcsize(head)
        length = data[at]
        at += 1
        if end == 0:
            return None, at
        name = data[at:at + length].decode('ascii', 'replace')
        at += length
        properties, cursor = [], at
        for _ in range(count):
            item, cursor = value(cursor)
            properties.append(item)
        at += size
        children = []
        while at < end:
            child, at = node(at)
            if child is None:
                break
            children.append(child)
        return (name, properties, children), end

    at, roots = 27, []
    while at < len(data):
        item, at = node(at)
        if item is None:
            break
        roots.append(item)
    return roots


def without_pictures(data):
    """The same file with the content of its embedded pictures emptied."""
    assert data[:20] == b'Kaydara FBX Binary  ', 'not a binary FBX'
    head = struct.Struct('<QQQ' if struct.unpack_from('<I', data, 23)[0] >= 7500 else '<III')
    empty = bytes(head.size + 1)  # the record that closes a list
    out = bytearray(data[:27])

    def copy(at):
        """Copies the record at `at` of data and what it holds; returns where it ended there, None for a closing one."""
        end, count, size = head.unpack_from(data, at)
        if end == 0:
            return None
        name_end = at + head.size + 1 + data[at + head.size]
        properties = data[name_end:name_end + size]
        if data[at + head.size + 1:name_end] == b'Content' and properties[:1] == b'R':
            properties = b'R' + bytes(4)
        start = len(out)
        out.extend(bytes(head.size) + data[at + head.size:name_end] + properties)
        inner = name_end + size
        if inner < end:
            while (after := copy(inner)) is not None:
                inner = after
            out.extend(empty)
        head.pack_into(out, start, len(out), count, len(properties))  # a record names where it ends in the file
        return end

    at = 27
    while (after := copy(at)) is not None:
        at = after
    # the footer: its id, zeros up to a multiple of 16 (1 to 16 of them), 4 more and the last 140 bytes
    out.extend(empty + data[at + len(empty):at + len(empty) + 16])
    out.extend(bytes(16 - len(out) % 16 + 4) + data[-140:])
    return bytes(out)


def _child(node, name):
    return next((c for c in node[2] if c[0] == name), None)


def _settings(node):
    block = _child(node, 'Properties70')
    return {c[1][0]: c[1][4:] for c in (block[2] if block else [])}


def _euler(degrees):
    x, y, z = np.radians(degrees)
    rx = np.array([[1, 0, 0], [0, np.cos(x), -np.sin(x)], [0, np.sin(x), np.cos(x)]])
    ry = np.array([[np.cos(y), 0, np.sin(y)], [0, 1, 0], [-np.sin(y), 0, np.cos(y)]])
    rz = np.array([[np.cos(z), -np.sin(z), 0], [np.sin(z), np.cos(z), 0], [0, 0, 1]])
    return rz @ ry @ rx


class Motion:
    """joints: names in parent-first order. rest[name] = position with every rotation zero.
    at(seconds) = {name: (rotation 3x3, position)} in the file's world space."""

    def __init__(self, path):
        data = path.read_bytes()
        assert data[:20] == b'Kaydara FBX Binary  ', 'not a binary FBX'
        roots = {n[0]: n for n in _nodes(data)}
        objects = {n[1][0]: n for n in roots['Objects'][2]}
        models = {i: n for i, n in objects.items() if n[0] == 'Model' and n[1][2] in ('LimbNode', 'Null')}
        parents, children = {}, {}
        for link in (c[1] for c in roots['Connections'][2]):
            source, target = link[1], link[2]
            prop = link[3] if len(link) > 3 else None
            parents.setdefault(source, []).append((target, prop))
            children.setdefault(target, []).append((source, prop))
        name = {i: n[1][1].split('\x00')[0] for i, n in models.items()}
        self.parent = {name[i]: name[t] for i in models for t, _ in parents.get(i, []) if t in models}
        self.curves = {}  # (joint, property, axis) -> (seconds, values)
        for i, node in objects.items():
            if node[0] != 'AnimationCurveNode':
                continue
            targets = [(name[t], p) for t, p in parents.get(i, []) if t in models and p]
            for source, axis in children.get(i, []):
                curve = objects.get(source)
                if curve and curve[0] == 'AnimationCurve':
                    seconds = np.array(_child(curve, 'KeyTime')[1][0]) / TICKS_PER_SECOND
                    values = np.array(_child(curve, 'KeyValueFloat')[1][0])
                    for joint, prop in targets:
                        if prop == 'Lcl Rotation':  # so that between 179 and -179 degrees it does not go the long way round
                            values = np.unwrap(values, period=360)
                        self.curves[(joint, prop, 'XYZ'.index(axis[-1]))] = (seconds, values)
        self.settings = {name[i]: _settings(n) for i, n in models.items()}
        self.joints = []

        def walk(joint):
            self.joints.append(joint)
            for other in name.values():
                if self.parent.get(other) == joint:
                    walk(other)
        for joint in name.values():
            if joint not in self.parent:
                walk(joint)
        self.rest = {}
        for joint in self.joints:
            offset = np.array(self.settings[joint].get('Lcl Translation', [0, 0, 0]), dtype=float)
            parent = self.parent.get(joint)
            self.rest[joint] = self.rest[parent] + offset if parent else offset

    def _value(self, joint, prop, default, seconds):
        value = np.array(self.settings[joint].get(prop, default), dtype=float)
        for axis in range(3):
            if (joint, prop, axis) in self.curves:
                value[axis] = np.interp(seconds, *self.curves[(joint, prop, axis)])
        return value

    def at(self, seconds):
        world = {}
        for joint in self.joints:
            settings = self.settings[joint]
            assert not any(settings.get('PreRotation', [0, 0, 0])), 'pre-rotations are not handled'
            rotation = _euler(self._value(joint, 'Lcl Rotation', [0, 0, 0], seconds))
            position = self._value(joint, 'Lcl Translation', [0, 0, 0], seconds)
            parent = self.parent.get(joint)
            if parent:
                turn, origin = world[parent]
                rotation, position = turn @ rotation, origin + turn @ position
            world[joint] = (rotation, position)
        return world


if __name__ == '__main__':
    for path in map(pathlib.Path, sys.argv[1:]):
        before = path.read_bytes()
        after = without_pictures(before)
        if after != before:
            path.write_bytes(after)
        print(f'{path.name}: {len(before) / 1e6:.1f} MB -> {len(after) / 1e6:.1f} MB')
