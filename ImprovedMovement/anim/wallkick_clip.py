"""The wall kick (Scripts/wallkick.lua): a window of a generated motion, its pose only. The capsule flies on its own, so
the pelvis stays at its standing place in it: the motion's travel, rise and fall are dropped. The motion starts towards
the wall and ends facing away from it; the character is turned away at the kick, so the clip is turned half round, to end
facing ahead. While the capsule is held on the wall (PLANT seconds) the clip plants a foot on it, turns and stretches
back towards it; from the push on it runs at the source's own pace."""
from roll_clip import Roll, posed
from vault_clip import FPS, MOD, lua, rest, smooth

FIRST = 1.08   # s of the source: in the air facing the wall, one foot planted high on it
PUSH = 1.45    # s of the source: turned away, a leg stretched back: the push off
TURN = 180.0
SWING = 15.0   # degrees more at the push, so that the stretched leg points back at the wall rather than along it
SWING_OUT = 0.3  # s after the push over which that goes


class Kick(Roll):
    def __init__(self, name, length, plant):
        super().__init__('kick', name, length, 'wall-kick.fbx', FIRST, turn=TURN)
        self.plant = plant

    def time(self, key):
        return self.length * key / (self.keys - 1)

    def seconds(self, key):
        t = self.time(key)
        return FIRST + (PUSH - FIRST) * t / self.plant if t < self.plant else PUSH + t - self.plant

    def turned(self, key):
        t = self.time(key)
        swing = smooth(t / self.plant) if t < self.plant else 1 - smooth((t - self.plant) / SWING_OUT)
        return TURN + SWING * swing


def kicks():
    (name, length, plant), = lua(f"""local k = dofile('{MOD}/Scripts/wallkick.lua')
print(k.CLIP.name, k.CLIP.length, k.PLANT)""", str)
    return [Kick(name, float(length), float(plant))]


def keys(retarget, clip):
    """[(local transforms, component space pose)] for every key of the clip; retarget's motion is clip.motion."""
    standing = rest(retarget.rig, 'pelvis')[2]
    return [posed(retarget, clip, clip.seconds(k), standing, clip.turned(k)) for k in range(clip.keys)]
