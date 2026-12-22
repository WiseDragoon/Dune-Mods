"""Draws a vault clip over its obstacle, next to the source motion: a check before anything goes into the game."""
import numpy as np
from PIL import Image, ImageDraw

import roll_clip
import vault_clip as vault

CHAINS = [('pelvis', 'spine_01', 'spine_03', 'spine_05', 'neck_01', 'head'),
          ('spine_05', 'clavicle_l', 'upperarm_l', 'lowerarm_l', 'hand_l', 'middle_01_l', 'middle_03_l'),
          ('spine_05', 'clavicle_r', 'upperarm_r', 'lowerarm_r', 'hand_r', 'middle_01_r', 'middle_03_r'),
          ('pelvis', 'thigh_l', 'calf_l', 'foot_l', 'ball_l'),
          ('pelvis', 'thigh_r', 'calf_r', 'foot_r', 'ball_r')]
SOURCE_CHAINS = [('Pelvis', 'Spine1', 'Spine2', 'Spine3', 'Neck', 'Head'),
                 ('Spine3', 'L_Collar', 'L_Shoulder', 'L_Elbow', 'L_Wrist', 'L_Middle1', 'L_Middle3'),
                 ('Spine3', 'R_Collar', 'R_Shoulder', 'R_Elbow', 'R_Wrist', 'R_Middle1', 'R_Middle3'),
                 ('Pelvis', 'L_Hip', 'L_Knee', 'L_Ankle', 'L_Foot'),
                 ('Pelvis', 'R_Hip', 'R_Knee', 'R_Ankle', 'R_Foot')]
INK = [(30, 30, 30), (210, 50, 50), (40, 90, 210), (210, 50, 50), (40, 90, 210)]
W, H, SCALE, PANELS = 300, 330, 1.05, 7


def view(azimuth):
    """game space (left x, forward y, up z) -> screen: 0 looks from the right side, forward to the right."""
    a = np.radians(azimuth)
    across = np.array([np.sin(a), np.cos(a), 0])
    return lambda p, origin: (origin[0] + SCALE * float(across @ p), origin[1] - SCALE * float(p[2] - 0.18 * np.sin(a) * p[1]))


def figure(draw, at, project, origin, chains):
    for chain, colour in zip(chains, INK):
        draw.line([project(at(n), origin) for n in chain], fill=colour, width=4, joint='curve')
    head = project(at(chains[0][-1]) + np.array([0, 0, 9]), origin)
    draw.ellipse([head[0] - 12, head[1] - 13, head[0] + 12, head[1] + 13], outline=(30, 30, 30), width=3)


def railing(draw, project, origin, face, depth=55, height=108, width=130):
    corner = lambda x, y, z: project(np.array([x, y, z]), origin)
    for x in (-width / 2, width / 2):
        draw.polygon([corner(x, face, 0), corner(x, face + depth, 0), corner(x, face + depth, height), corner(x, face, height)],
                     outline=(130, 120, 100))
    for y in (face, face + depth):
        for z in (0, height):
            draw.line([corner(-width / 2, y, z), corner(width / 2, y, z)], fill=(130, 120, 100), width=2)


def draw(retarget, clip, out):
    """clip = vault.OVER, ONTO, CLIMB_RUN or CLIMB_SPRINT, retarget's motion its own."""
    keys = vault.keys(retarget, clip)
    face, duration, path = vault.path(len(keys), clip.kind, clip.speed, clip.height)
    shown = [int(round(i)) for i in np.linspace(0, len(keys) - 1, PANELS)]
    image = Image.new('RGB', (W * PANELS, H * 3 + 60), 'white')
    pen = ImageDraw.Draw(image)
    rows = ('your file (its own height and travel left out)', "on the game's character, from the side",
            "on the game's character, from behind at an angle")
    bone = retarget.rig.index
    for row, title in enumerate(rows):
        top = row * (H + 20)
        pen.text((12, top + 6), title, fill=(0, 0, 0))
        for column, key in enumerate(shown):
            left = column * W
            if row == 0:
                figure(pen, vault.source_pose(retarget, clip, key), view(35), (left + W / 2, top + H * 0.55), SOURCE_CHAINS)
            else:
                pose, (ahead, up) = keys[key][1], path[key]
                project = view(0 if row == 1 else 55)
                origin = (left + 80, top + H - 40) if row == 1 else (left + 105, top + H - 40)
                pen.line([(left + 10, origin[1]), (left + W - 10, origin[1])], fill=(200, 190, 170), width=2)
                railing(pen, project, origin, face, {'over': 55, 'onto': 250}.get(clip.kind, 30), clip.height)
                figure(pen, lambda n: pose[bone[n]][1] + np.array([0, ahead, up]), project, origin, CHAINS)
            pen.text((left + W / 2 - 20, top + H + 4), f'{duration * key / (len(keys) - 1):.2f} s', fill=(90, 90, 90))
    image.save(out)
    return out


def draw_roll(retarget, roll, out, panels=10, kind=roll_clip):
    """roll = a clip of kind (roll_clip.rolls() or wallkick_clip.kicks()), retarget's motion its own: in place, from the
    side and from behind at an angle."""
    keys = kind.keys(retarget, roll)
    shown = [int(round(i)) for i in np.linspace(0, len(keys) - 1, panels)]
    image = Image.new('RGB', (W * panels, H * 2 + 40), 'white')
    pen = ImageDraw.Draw(image)
    bone = retarget.rig.index
    for row, (title, azimuth) in enumerate((('from the right side, forward is right', 0), ('from behind at an angle', 55))):
        top = row * (H + 20)
        pen.text((12, top + 6), f'{roll.name}: {title}', fill=(0, 0, 0))
        for column, key in enumerate(shown):
            origin = (column * W + W / 2, top + H - 40)
            pen.line([(column * W + 10, origin[1]), (column * W + W - 10, origin[1])], fill=(200, 190, 170), width=2)
            pose = keys[key][1]
            figure(pen, lambda n: pose[bone[n]][1], view(azimuth), origin, CHAINS)
            pen.text((column * W + W / 2 - 20, top + H + 4), f'{key / vault.FPS:.2f} s', fill=(90, 90, 90))
    image.save(out)
    return out
