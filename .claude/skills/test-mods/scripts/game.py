#!/usr/bin/env python3
"""What the live tests share: running Lua in the game through DevBridge, and reading the UE4SS log.

  game.py 'LUA'        runs a chunk with lib.lua in front of it and prints what it printed
  game.py position()   for example: where the character is
"""
import pathlib, re, subprocess, sys, tempfile, time

sys.dont_write_bytecode = True
HERE = pathlib.Path(__file__).resolve().parent
ROOT = HERE.parents[3]                 # the checkout this skill sits in
GAME_ROOT = f'Z:{ROOT}/'               # the same folder as the game sees it (Wine)
LAUNCHER = pathlib.Path.home() / 'Downloads/Mods/Dune/Dune Launcher'
LOG = LAUNCHER / 'UE4SS.log'
LIB = (HERE / 'lib.lua').read_text()


def lua(code, lib=True):
    with tempfile.NamedTemporaryFile('w', suffix='.lua', delete=False) as f:
        f.write((LIB if lib else '') + code + '\n')
    try:
        run = subprocess.run([str(ROOT / 'tools/bridge.sh'), f.name], capture_output=True, text=True, timeout=90)
    finally:
        pathlib.Path(f.name).unlink()
    if run.returncode or re.search(r'^ERROR', run.stdout, re.M) or 'NOT ON FOOT' in run.stdout:
        raise SystemExit(run.stdout + run.stderr)
    return '\n'.join(l for l in run.stdout.splitlines() if not l.startswith('-- done in'))


def position():
    """(x, y, z, yaw, pitch, pawn class)"""
    out = lua('position()')
    found = re.search(r'AT (\S+) (\S+) (\S+) (\S+) (\S+) (\S+)', out)
    if not found:
        raise SystemExit(out)
    return tuple(float(v) for v in found.groups()[:5]) + (found[6],)


def move(x, y, z, yaw=None, pitch=None):
    args = [x, y, z] + ([] if yaw is None else [yaw, pitch or 0])
    lua(f"move({', '.join(str(a) for a in args)})")


def mark():
    return len(LOG.read_text(errors='replace').splitlines())


def since(start, pattern):
    """The log lines after `start` (a mark()) that match, without their date."""
    lines = LOG.read_text(errors='replace').splitlines()[start:]
    return [re.sub(r'^\[\S+ ([\d:]{8})[^\]]*\] (\[Lua\] )?', r'\1 ', l) for l in lines if re.search(pattern, l)]


def wait_for(start, pattern, seconds):
    """Waits for a log line, touching nothing but the log: safe while a map loads."""
    end = time.time() + seconds
    while time.time() < end:
        found = since(start, pattern)
        if found:
            return found
        if subprocess.run(['pgrep', '-f', 'DuneSandbox-Win64'], capture_output=True).returncode:
            raise SystemExit('the game process is gone')
        time.sleep(2)
    return []


if __name__ == '__main__':
    if len(sys.argv) != 2:
        raise SystemExit(__doc__)
    print(lua(sys.argv[1]))
