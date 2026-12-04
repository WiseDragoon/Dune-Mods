-- Hitch Meter: logs long game frames to UE4SS.log so stutters line up (by timestamp) with other mods' log lines.
-- LoopInGameThreadWithDelay(1) runs once per engine tick; os.clock() is wall-clock time under the MSVC/Wine CRT.
-- It measures the game thread's frame time, which includes waits on the render thread and GPU (shader compiles).
local TAG = '[HitchMeter] '
local HITCH_S = 0.1     -- a frame at least this long is logged on its own
local SUMMARY_S = 60    -- a summary line this often

local function log(text) print(TAG .. text .. '\n') end

local last = os.clock()
local windowStart = last
local frames, over50, over100, worst, total = 0, 0, 0, 0, 0
local times = {}

LoopInGameThreadWithDelay(1, function()
    local now = os.clock()
    local dt = now - last
    last = now
    frames = frames + 1
    total = total + dt
    times[frames] = dt
    if dt > worst then worst = dt end
    if dt >= 0.05 then over50 = over50 + 1 end
    if dt >= HITCH_S then
        over100 = over100 + 1
        log(string.format('HITCH %.0f ms', dt * 1000))
    end
    if now - windowStart >= SUMMARY_S then
        table.sort(times)
        local p99 = times[math.max(1, math.floor(frames * 0.99))] or 0
        log(string.format('last %.0f s: %d frames, avg %.1f fps, 99th pct %.1f ms, worst %.0f ms, >=50 ms: %d, >=100 ms: %d',
            now - windowStart, frames, frames / total, p99 * 1000, worst * 1000, over50, over100))
        windowStart, frames, over50, over100, worst, total, times = now, 0, 0, 0, 0, 0, {}
    end
end)

log(string.format('ready: logs frames >= %d ms and a summary every %d s', HITCH_S * 1000, SUMMARY_S))
