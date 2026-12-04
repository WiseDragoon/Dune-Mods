#!/usr/bin/env python3
"""Frame times from the game's own log, to find stutters and what happened then.

The game logs "Failed to find console variable 'BattlEye.Enabled'" about once per frame (from its own Blueprints,
BattlEye being off), and every log line carries a timestamp and the frame counter (mod 1000). So consecutive lines
give each frame's duration, for the whole session, with no mod running. HitchMeter only timestamps frames of 100 ms
and more; a few seconds at 15 fps (frames of 50 to 90 ms) shows up only here.

  python3 tools/frametimes.py                       slow stretches of the current session (UTC times)
  python3 tools/frametimes.py --at 05:57:30 --span 40
                                                    every slow frame and every event of both logs around then
  python3 tools/frametimes.py --sessions            slow frames per minute for each session log kept by the game
Options: --log PATH (a game log), --ms N (what counts as slow, 50).
"""
import argparse, glob, os, re

LOGS = os.path.expanduser('~/Games/Steam/steamapps/compatdata/1172710/pfx/drive_c/users/steamuser/AppData/Local/'
                          'DuneSandbox/Saved/Logs')
UE4SS = os.path.expanduser('~/Downloads/Mods/Dune/Dune Launcher/UE4SS.log')
GAME_LINE = re.compile(rb'^\[\d{4}\.\d\d\.\d\d-(\d\d)\.(\d\d)\.(\d\d):(\d{3})\]\[\s*(\d+)\]\[\d+\]\[\d+\](.*)')
MOD_LINE = re.compile(rb'^\[\d{4}-\d\d-\d\d (\d\d):(\d\d):(\d\d)\.(\d{3})\d*\] (.*)')
NOISE = (b'BattlEye', b'SLOTNODE', b'PowerIK', b'Job Stacks#')


def seconds(h, m, s, ms): return int(h) * 3600 + int(m) * 60 + int(s) + int(ms) / 1000


def hms(t): return '%02d:%02d:%06.3f' % (t // 3600, t % 3600 // 60, t % 60)


def read_game(path):
    """(frames: [(t, counter)], events: [(t, text)], menus, loaded_at)"""
    frames, events, last, menus, loaded = [], [], None, 0, None
    for raw in open(path, 'rb'):
        m = GAME_LINE.match(raw)
        if not m:
            continue
        h, mi, s, ms, f, rest = m.groups()
        t, f = seconds(h, mi, s, ms), int(f)
        if loaded is None and b'BattlEye' in rest:
            loaded = t
        if b'LockOnCapture -> LockInFullscreen' in rest:
            menus += 1
        if f != last:
            frames.append((t, f))
            last = f
        if not any(n in rest for n in NOISE):
            events.append((t, 'game', rest.decode('latin-1').strip()[:120]))
    return frames, events, menus, loaded


def read_mods(path):
    events = []
    if not os.path.exists(path):
        return events
    for raw in open(path, 'rb'):
        m = MOD_LINE.match(raw)
        if m and not any(n in raw for n in NOISE):
            h, mi, s, ms, rest = m.groups()
            events.append((seconds(h, mi, s, ms), 'mods', rest.decode('latin-1').strip()[:120]))
    return events


def steps(frames):
    """[(start, end, frames run, seconds per frame)]; gaps over 2 s (no logging) are skipped"""
    out = []
    for (t1, f1), (t2, f2) in zip(frames, frames[1:]):
        n = (f2 - f1) % 1000
        if n and 0 <= t2 - t1 <= 2:
            out.append((t1, t2, n, (t2 - t1) / n))
    return out


def stretches(series, after, slow):
    """[(start, end, slow frames, their time)]: slow frames less than 0.5 s apart make one stretch"""
    groups = []
    for a, b, n, ft in series:
        if a < after or ft < slow:
            continue
        if groups and a - groups[-1][1] <= 0.5:
            g = groups[-1]
            groups[-1] = (g[0], b, g[2] + n, g[3] + (b - a))
        else:
            groups.append((a, b, n, b - a))
    return groups


def main():
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument('--log', default=os.path.join(LOGS, 'DuneSandbox.log'))
    ap.add_argument('--ms', type=float, default=50)
    ap.add_argument('--at', help='HH:MM[:SS] UTC: show slow frames and events around then')
    ap.add_argument('--span', type=float, default=30, help='seconds shown with --at (default 30)')
    ap.add_argument('--sessions', action='store_true')
    a = ap.parse_args()
    slow = a.ms / 1000
    if a.sessions:
        files = sorted(glob.glob(os.path.join(LOGS, 'DuneSandbox-backup-*.log'))) + [os.path.join(LOGS, 'DuneSandbox.log')]
        print('%-22s %7s %9s %8s %6s' % ('session (UTC end)', 'minutes', 'slow', 'per min', 'menus'))
        for fn in files:
            frames, _, menus, loaded = read_game(fn)
            if loaded is None:
                continue
            series = [s for s in steps(frames) if s[0] >= loaded + 90]
            if not series:
                continue
            mins = (series[-1][1] - series[0][0]) / 60
            n_slow = sum(n for _, _, n, ft in series if ft >= slow)
            name = os.path.basename(fn)[19:38] or 'current'
            print('%-22s %7.1f %9d %8.1f %6d' % (name, mins, n_slow, n_slow / max(mins, 0.01), menus))
        return
    frames, events, _, loaded = read_game(a.log)
    series = steps(frames)
    if a.at:
        parts = [int(p) for p in a.at.split(':')] + [0]
        t0 = parts[0] * 3600 + parts[1] * 60 + parts[2]
        lo, hi = t0 - a.span / 2, t0 + a.span / 2
        rows = [(t, 'SLOW', '%.0f ms x %d' % (ft * 1000, n)) for t, _, n, ft in series if lo <= t <= hi and ft >= slow * 0.9]
        rows += [e for e in events + read_mods(UE4SS) if lo <= e[0] <= hi]
        for t, kind, text in sorted(rows):
            print('%s %-4s %s' % (hms(t), kind, text))
        return
    groups = stretches(series, (loaded or 0) + 90, slow)
    print('slow stretches (frames >= %.0f ms) after the world loaded, longest first (UTC):' % a.ms)
    for s, e, n, slow_t in sorted(groups, key=lambda g: -(g[1] - g[0]))[:15]:
        print('  %s - %s: %4.1f s, %3d slow frames, %.0f ms each' % (hms(s), hms(e), e - s, n, slow_t / n * 1000))


if __name__ == '__main__':
    main()
