#!/usr/bin/env python3
"""After a game update: the UE4SS log lines seen on the new build and never on the old one.

  log_diff.py OLD_EXE_BYTES NEW_EXE_BYTES [REGEX]

Each log's header names the game exe's size, which is how a session is matched to a build (file names are not: they are
the launcher's). Numbers and addresses are ignored when comparing lines.
"""
import re, sys

sys.dont_write_bytecode = True
import game


def norm(line):
    line = re.sub(r'^\[[0-9\- :.]+\] ', '', line.rstrip('\n'))
    line = re.sub(r'0x[0-9A-Fa-f]+|\b[0-9A-F]{8,16}\b', 'H', line)
    return re.sub(r'\d+(\.\d+)?', 'N', line)[:300]


if len(sys.argv) < 3:
    raise SystemExit(__doc__)
sizes = [f'({s} bytes)' for s in sys.argv[1:3]]
logs = ([], [])
for path in sorted((game.LAUNCHER / 'State/logs').glob('*.log')) + [game.LOG]:
    head = path.read_text(errors='replace')[:200000]
    for size, found in zip(sizes, logs):
        if size in head:
            found.append(path)
print(f'old build sessions: {len(logs[0])}, new build sessions: {len(logs[1])}')
seen = {norm(l) for p in logs[0] for l in p.open(errors='replace')}
only = {}
for p in logs[1]:
    for l in p.open(errors='replace'):
        key = norm(l)
        if key not in seen and (len(sys.argv) < 4 or re.search(sys.argv[3], l, re.I)):
            only.setdefault(key, l.rstrip()[:260])
print(f'lines only on the new build: {len(only)}')
print('\n'.join(only.values()))
