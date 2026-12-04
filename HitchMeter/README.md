# Hitch Meter (UE4SS Lua mod, diagnostics)

Logs every long game frame to `UE4SS.log` as `[HitchMeter] HITCH <n> ms`, and once a minute a summary: frames, average
fps, 99th-percentile frame time, worst frame, and frames >= 50 ms and >= 100 ms. The timestamps line up with other
mods' log lines, so a stutter can be matched to what a mod was doing.

- It measures the game thread's frame time with `LoopInGameThreadWithDelay(1)` (once per engine tick) and `os.clock()`
  (wall clock under the MSVC/Wine CRT). That includes waits on the render thread and GPU, so shader-compile stutters
  (vkd3d-proton building new pipelines) show up too. Those happen with or without mods and fade as the cache fills.
- Cost: one Lua call per frame.
- `correlate.py [UE4SS.log] [window_s]` prints each hitch with the log lines within +-1 s and counts the mod tags seen
  near hitches.

Finding the mod behind a stutter: play the same thing (same place, same activity) for a few minutes per run and compare
the summaries, disabling half of the suspects each run. Note the `>= 100 ms` count and the worst frame.

Package: `cd ~/Git/dune-mods && zip -qr ~/Downloads/Mods/Dune/HitchMeter.zip HitchMeter`
