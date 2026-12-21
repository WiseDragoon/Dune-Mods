import re, sys
name, path = sys.argv[1], sys.argv[2]
rows, end = [], ''
for line in open(path):
    if line.startswith('end '):
        end = line.strip()
        continue
    m = re.match(r't ([\d.]+) d (-?\d+) side (-?\d+) h (-?\d+) mode (\S+) climbing (\d) (.*?) canClimb (\d) montage (\S+)', line)
    if m:
        t, d, side, h, mode, climb, flags, can, mont = m.groups()
        rows.append((float(t), int(d), int(side), int(h), mode, climb, flags, can, mont))
    else:
        print('?', line.strip())
if not rows:
    print(name, 'no rows', end)
    sys.exit()
print(f'== {name}: {len(rows)} frames, {end}')
last = None
for r in rows:
    state = r[4:]
    if state != last:
        print(f'   t {r[0]:.2f} d {r[1]} h {r[3]} mode {r[4]} climbing {r[5]} {r[6]} canClimb {r[7]} montage {r[8]}')
        last = state
print(f'   max d {max(r[1] for r in rows)}  max h {max(r[3] for r in rows)}  end d {rows[-1][1]} h {rows[-1][3]} side {rows[-1][2]} mode {rows[-1][4]}')
