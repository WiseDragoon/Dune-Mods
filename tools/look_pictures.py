#!/usr/bin/env python3
"""Makes the pictures of the looks of the Storage Sorter and the ATM from the game's real models (the game has none of its own).

    tools/look_pictures.py shoot [WORD ...]    photographs them in the running game (those with a WORD in their file name; without one, all not photographed yet)
    tools/look_pictures.py finish [WORD ...]   makes the pictures out of the photographs (all without a WORD): <mod>/Icons/Looks/<model>.png
    tools/look_pictures.py sheet FILE.png      all the finished pictures on one sheet, to look at

shoot needs the game in a world with DevBridge on, and the player's leave to use it: it stands each model 60 m over the player for some 3
seconds (tools/look_capture.lua says how). The photographs go to .shots/looks (not in git). finish needs only them: it
cuts the model out by its depth and gives every picture the same light, whatever the hour in the game was.
Needs lua5.4, Pillow, numpy and scipy.
"""
import json
import pathlib
import struct
import subprocess
import sys
import time
import zlib
from concurrent.futures import ProcessPoolExecutor

import numpy as np
from PIL import Image, ImageDraw
from scipy.ndimage import gaussian_filter

ROOT = pathlib.Path(__file__).resolve().parent.parent
SHOTS = ROOT / '.shots' / 'looks'
WIDTH, HEIGHT = 1024, 2048  # px of a photograph
SIDE = 192                  # px of a picture: a tile is 104 to 144 px of the window, more on a screen higher than 1080
TURN = 20                   # degrees the camera stands to the side (look_capture.lua)
FAR = 2000                  # cm: anything beyond is the empty background
EMPTY = -3 ** -0.5          # each part of the direction where there is no surface
# cm across a photograph, and how high its middle is over the model's foot
FIELD = {'character': (110, 100), 'static': (190, 105)}
# The own colour of a paint that BaseColor leaves pure white, measured in the game's picture of the model (2026-12-25)
PAINT = {'SM_Env_Prop_BeneT_LootContainer_BodyParts': (0.06, 0.13, 0.12)}
# Bare dark metal: black in the game, where it mirrors a dark room, and grey under a painted light (the user, 2026-12-25). The share of that light
# it gets here; its edges and what shines by itself keep theirs.
BLACK = {f'SM_Env_Prop_Hark_Terminal_Comms0{i}': 0.13 for i in (1, 2, 3)}
LAMP = 67                   # what the lamp at the camera makes of a white surface that faces it (look_capture.lua: 10000 candela at 6 m)
VEIL = 0.012                # and the grey its shine puts over dark cloth
BUST = 58                   # cm of a character on its picture, from over the head down

LIST = r'''
local function row(mod, kind, path) print(mod, kind, path) end
for _, path in ipairs(dofile('StorageSorter/Scripts/characters.lua')) do row('StorageSorter', 'character', path) end
for _, piece in ipairs(dofile('StorageSorter/WiseCore/pieces.lua')) do
    if piece.row == 'WC_StorageSorter' then row('StorageSorter', 'static', piece.model.mesh) end
end
for _, model in ipairs(dofile('ATM/Scripts/models.lua').LIST) do row('ATM', model.kind, model.path) end
'''


def models(words):
    out = subprocess.run(['lua5.4', '-e', LIST], cwd=ROOT, check=True, capture_output=True, text=True).stdout
    found = []
    for line in out.splitlines():
        mod, kind, path = line.split('\t')
        file = path.rsplit('.', 1)[1]
        if not words or any(w.lower() in file.lower() for w in words):
            found.append({'mod': mod, 'kind': kind, 'path': path, 'file': file})
    return found


def bridge(*args):
    return subprocess.run([ROOT / 'tools' / 'bridge.sh', *args], check=True, capture_output=True, text=True).stdout


def shoot(chosen):
    SHOTS.mkdir(parents=True, exist_ok=True)
    rows = []
    for m in chosen:
        field, middle = FIELD[m['kind']]
        rows.append(f"{{ file = {json.dumps(m['file'])}, path = {json.dumps(m['path'])}, kind = '{m['kind']}', field = {field}, middle = {middle} }}")
    job = f"local JOB = {{ dir = {json.dumps('Z:' + str(SHOTS))}, width = {WIDTH}, height = {HEIGHT}, models = {{\n" + ',\n'.join(rows) + '\n} }\n'
    chunk = SHOTS / 'job.lua'
    chunk.write_text(job + (ROOT / 'tools' / 'look_capture.lua').read_text())
    print(bridge(chunk).strip(), flush=True)
    silent = 0
    while True:
        time.sleep(5)
        try:
            said = bridge('-e', "local j = S.looks print(j.over and 'over' or 'busy', #j.done, #j.failed, table.concat(j.failed, ' | '))").split('\n')[0]
        except subprocess.CalledProcessError:  # the game is busy loading; it goes on by itself
            silent += 1
            if silent == 4:
                sys.exit('the game does not answer any more')
            continue
        silent = 0
        print(said, flush=True)
        if said.startswith('over'):
            return


def photograph(file, name):
    """One photograph (OpenEXR, whole lines, plain or zipped) as height x width x (r, g, b, a). Read here because ffmpeg and ImageMagick cut the
    depth, which is in the alpha, down to 1."""
    data = (SHOTS / f'{file}.{name}.exr').read_bytes()
    if struct.unpack_from('<I', data)[0] != 20000630 or data[5] & 0x1A:  # tiled, deep or of several parts
        raise ValueError(f'{name}: not a plain EXR')
    at, head = 8, {}
    while data[at]:
        key, kind, rest = data[at:at + 512].split(b'\0', 2)
        at += len(key) + len(kind) + 2
        size = struct.unpack_from('<I', data, at)[0]
        head[key.decode()] = data[at + 4:at + 4 + size]
        at += 4 + size
    at += 1
    channels, c = [], head['channels']
    while c[0]:
        label, c = c.split(b'\0', 1)
        channels.append((label.decode(), {1: '<f2', 2: '<f4'}[struct.unpack_from('<I', c)[0]]))
        c = c[16:]
    x0, y0, x1, y1 = struct.unpack('<4i', head['dataWindow'])
    width, height = x1 - x0 + 1, y1 - y0 + 1
    packing = head['compression'][0]
    lines = {0: 1, 2: 1, 3: 16}.get(packing)  # none, ZIPS, ZIP
    if not lines:
        raise ValueError(f'{name}: EXR packing {packing} is not read here')
    out = np.zeros((height, width, 4), 'f4')
    row = sum(np.dtype(kind).itemsize for _, kind in channels) * width
    for place in struct.unpack_from(f'<{-(-height // lines)}Q', data, at):
        y, size = struct.unpack_from('<iI', data, place)
        y -= y0
        count = min(lines, height - y)
        block = data[place + 8:place + 8 + size]
        if size < row * count:
            steps = np.frombuffer(zlib.decompress(block), 'u1').astype('i8')
            steps[1:] -= 128
            both = (np.cumsum(steps) & 255).astype('u1')
            half = (len(both) + 1) // 2
            plain = np.empty(len(both), 'u1')
            plain[0::2], plain[1::2] = both[:half], both[half:]
            block = plain.tobytes()
        start = 0
        for i in range(count):
            for label, kind in channels:
                if label in 'RGBA':
                    out[y + i, :, 'RGBA'.index(label)] = np.frombuffer(block, kind, width, start)
                start += np.dtype(kind).itemsize * width
    return np.nan_to_num(out, nan=0, posinf=1e6, neginf=0)


def frame(solid, kind):
    """The square of a photograph that becomes the picture (left, top, side; px): a character from the chest up, a terminal whole."""
    rows, columns = np.flatnonzero(solid.any(1)), np.flatnonzero(solid.any(0))
    if kind == 'static':
        side = max(rows[-1] - rows[0], columns[-1] - columns[0]) * 1.05
        return (columns[0] + columns[-1] - side) / 2, (rows[0] + rows[-1] - side) / 2, side
    cm = WIDTH / FIELD[kind][0]
    side = BUST * cm
    head = np.flatnonzero(solid[rows[0]:rows[0] + int(25 * cm)].any(0))
    return (head[0] + head[-1] - side) / 2, rows[0] - 3 * cm, side


def finish(m):
    color, normal = photograph(m['file'], 'color'), photograph(m['file'], 'normal')
    # The outline is the last photograph's: the first can show a terminal or the container before its fine geometry has come in (it was 7% off
    # for the container, without the handle on its top, 2026-12-25).
    depth, solid = color[..., 3], (abs(normal[..., :3] - EMPTY) > 0.004).any(-1)
    if not solid.any():
        raise ValueError('nothing on the photograph')
    known = solid & (depth > 1) & (depth < FAR)
    # The surface's direction as the camera sees it: to its right, up, and toward it.
    yaw = np.radians(TURN)
    n = normal[..., :3]
    if m['kind'] == 'character':  # (the photograph has the fine drawing already, and strands of hair look every way)
        n = np.stack([gaussian_filter(n[..., i] * solid, 12) for i in range(3)], -1)
    n = n / np.maximum(np.linalg.norm(n, axis=-1, keepdims=True), 1e-3)
    right = n[..., 0] * np.sin(yaw) - n[..., 1] * np.cos(yaw)
    up, toward = n[..., 2], n[..., 0] * np.cos(yaw) + n[..., 1] * np.sin(yaw)
    seen = np.clip(color[..., :3], 0, None)

    def lamp(x, y, z, wrap):
        length = np.sqrt(x * x + y * y + z * z)
        return np.clip(((right * x + up * y + toward * z) / length + wrap) / (1 + wrap), 0, None)[..., None]

    key, side = lamp(-0.7, 0.6, 0.6, 0.15) * np.array([1.45, 1.34, 1.15]), lamp(0.9, 0.1, 0.35, 0.1) * np.array([0.26, 0.32, 0.42])
    if m['kind'] == 'character':  # lit by the lamp already, as the game draws skin, hair and eyes: only shaped by a light from the side
        own, light = np.clip(seen / LAMP - VEIL, 0, 1) / (1 - VEIL), 0.45 + key + side
    else:
        own, light = np.clip(photograph(m['file'], 'base')[..., :3], 0, 1), np.array([0.16, 0.17, 0.20]) + key + side
        if m['file'] in PAINT:
            own[(own >= 0.999).all(-1)] = PAINT[m['file']]
    # Folds and hollows: what lies deeper than its surroundings gets less light.
    filled = np.where(known, depth, 0)
    weight = known.astype('f4')
    for blur in (6, 24):
        around = gaussian_filter(filled, blur) / np.maximum(gaussian_filter(weight, blur), 1e-3)
        light *= np.where(known, np.clip(1 - 0.10 * np.clip(depth - around, 0, 5), 0.4, 1), 1)[..., None]
    edge = np.clip(1 - toward, 0, 1) ** 3 * np.clip(0.35 + up * 0.65, 0, 1)
    lit = own * (light * BLACK.get(m['file'], 1) + 0.8 * edge[..., None])
    if m['kind'] == 'static':
        # What shines by itself (a screen) is far brighter in the light of the moment than its own colour explains.
        share = np.percentile(seen[known].sum(-1) / (own[known].sum(-1) + 0.1), 75)
        glow = np.clip(seen - 3 * share * (own + 0.1), 0, None) * known[..., None]
        if m['file'] in BLACK:  # the low sun on the metal is orange; the screens are red and the lamps white
            glow *= ((seen[..., 1] < 0.15 * seen[..., 0]) | (seen[..., 2] > 0.6 * seen[..., 0]))[..., None]
        if glow.max() > 0:
            lit += 1.2 * np.clip(glow / np.percentile(glow[glow.max(-1) > 0], 90), 0, 1.5)
    # The square of the picture, made small in linear light, the colours weighed by what is solid.
    left, top, side = frame(solid, m['kind'])
    cut = np.dstack([lit * solid[..., None], solid]).astype('f4')
    small = np.stack([np.asarray(Image.fromarray(cut[..., i]).transform((SIDE * 4, SIDE * 4), Image.EXTENT, (left, top, left + side, top + side),
                                 Image.BILINEAR).resize((SIDE, SIDE), Image.BOX)) for i in range(4)], -1)
    alpha = np.clip(small[..., 3], 0, 1)
    rgb = small[..., :3] / np.maximum(alpha, 1e-3)[..., None]
    # Dark clothes on the window's dark ground: brighter, up to a point.
    grey = np.average(rgb @ np.array([0.2126, 0.7152, 0.0722]), weights=alpha)
    if m['file'] not in BLACK:
        rgb = rgb * np.clip((0.12 if m['kind'] == 'character' else 0.17) / max(grey, 1e-3), 0.75, 2.2)
    rgb = 1.35 * rgb * (1 + rgb / 6) / (1 + rgb)  # the brightest parts keep their drawing
    srgb = np.where(rgb <= 0.0031308, rgb * 12.92, 1.055 * np.clip(rgb, 1e-6, 1) ** (1 / 2.4) - 0.055)
    out = np.dstack([np.clip(srgb, 0, 1), alpha])
    path = ROOT / m['mod'] / 'Icons' / 'Looks' / f"{m['file']}.png"
    path.parent.mkdir(parents=True, exist_ok=True)
    Image.fromarray((out * 255 + 0.5).astype('u1'), 'RGBA').save(path, optimize=True)


def attempt(m):
    try:
        finish(m)
    except (OSError, ValueError) as e:
        return str(e)


def sheet(chosen, to):
    tile, across = 150, 12
    have = [m for m in chosen if (ROOT / m['mod'] / 'Icons' / 'Looks' / f"{m['file']}.png").exists()]
    page = Image.new('RGB', (tile * across, (tile + 14) * -(-len(have) // across)), (24, 22, 20))
    draw = ImageDraw.Draw(page)
    for i, m in enumerate(have):
        x, y = i % across * tile, i // across * (tile + 14)
        im = Image.open(ROOT / m['mod'] / 'Icons' / 'Looks' / f"{m['file']}.png").resize((tile, tile), Image.LANCZOS)
        page.paste(im, (x, y), im)
        draw.text((x + 3, y + tile), m['file'][3:][-24:], fill=(200, 160, 100))
    page.save(to)
    print(len(have), 'pictures on', to)


def main():
    if len(sys.argv) < 2 or sys.argv[1] not in ('shoot', 'finish', 'sheet'):
        sys.exit(__doc__)
    what, words = sys.argv[1], sys.argv[2:]
    if what == 'sheet':
        return sheet(models([]), words[0])
    chosen = models(words)
    if what == 'shoot':
        return shoot([m for m in chosen if words or not (SHOTS / f"{m['file']}.normal.exr").exists()])
    with ProcessPoolExecutor(6) as many:
        wrong = [f"{m['file']}: {why}" for m, why in zip(chosen, many.map(attempt, chosen)) if why]
    print(len(chosen) - len(wrong), 'pictures made,', len(wrong), 'not', *wrong, sep='\n')


if __name__ == '__main__':
    main()
