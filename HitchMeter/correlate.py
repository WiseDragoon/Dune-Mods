#!/usr/bin/env python3
"""Lists each HitchMeter HITCH in UE4SS.log with the other log lines within +-WINDOW seconds, then counts which
tags appear near hitches. Usage: correlate.py [UE4SS.log] [window_s]"""
import re, sys, datetime, collections
path = sys.argv[1] if len(sys.argv) > 1 else '/home/wisedragoon/Downloads/Mods/Dune/Dune Launcher/UE4SS.log'
window = float(sys.argv[2]) if len(sys.argv) > 2 else 1.0
rx = re.compile(r'^\[(\d{4}-\d\d-\d\d \d\d:\d\d:\d\d\.\d{6})\d*\] (.*)')
rows = []
for line in open(path, encoding='utf-8', errors='replace'):
    m = rx.match(line.rstrip('\n'))
    if m: rows.append((datetime.datetime.strptime(m[1], '%Y-%m-%d %H:%M:%S.%f').timestamp(), m[2]))
tags = collections.Counter()
for t, text in rows:
    if 'HITCH' not in text: continue
    near = [(u - t, x) for u, x in rows if abs(u - t) <= window and 'HitchMeter' not in x]
    print(datetime.datetime.fromtimestamp(t).strftime('%H:%M:%S.%f')[:-3], text.split('] ', 1)[-1])
    for d, x in near: print(f'   {d:+.2f}s {x[:160]}')
    for tag in {re.sub(r' [\d.]+\]', ']', ' '.join(re.findall(r'\[[^\]]+\]', x)[:2])) for _, x in near}: tags[tag] += 1
for t, text in rows:
    if 'HitchMeter' in text and 'last ' in text: print(datetime.datetime.fromtimestamp(t).strftime('%H:%M:%S'), text.split('] ', 1)[-1])
print('\ntags near hitches:'); [print(f'{n:5} {tag}') for tag, n in tags.most_common(15)]
