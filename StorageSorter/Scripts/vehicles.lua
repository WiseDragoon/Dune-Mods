-- Storage Sorter: vehicles parked in a base are unloaded after a trip. A vehicle's cargo (its storage module; every
-- vehicle but the treadwheel can carry one, and the Carrier Ornithopter's Cargo Container is a vehicle of its own) is
-- emptied into the base's storage like a refinery's output, ONCE after each trip: when it stands in a base with a
-- sorter, nobody in it, still and set down, after someone sat in it or it moved (nobody sits in a Cargo Container: it
-- is carried). What is loaded into a parked vehicle for the next trip stays (the user's choice, 2026-12-02; the mod
-- that did this before, bene gasoline, broke with the game's update). Rockets are an inventory of their own (the
-- ornithopters' ammo module), never touched: only the cargo is.
-- Pure Lua (no game calls): tests/vehicles_test.lua. Vehicles are known by their entity id, which a vehicle keeps when
-- the game unloads it and makes it again (walking away from the base and back), so that is no trip.
local V = {}

V.TRIP_CM = 1000     -- moved this far from where it was last settled: a trip (or carried in)
V.STILL_CM = 50      -- moved less than this since the last look: standing still
V.SETTLE_LOOKS = 3   -- looks (one a second) parked, nobody in it and still, before it is unloaded

-- vehicles: [key] = { at (where it settled: { x, y, z }), armed (a trip since), still (looks parked), last }
function V.newState() return { vehicles = {} } end

local function dist(a, b) return math.sqrt((a.x - b.x) ^ 2 + (a.y - b.y) ^ 2 + (a.z - b.z) ^ 2) end

-- Whether the point is in one of a base's areas. boxes: { { x, y, z, yaw, ex, ey, ez } }: the totem's base-area boxes
-- (one per claimed plot), their middles, turns and half sizes along their own axes.
function V.inside(boxes, x, y, z)
    for _, b in ipairs(boxes or {}) do
        local r = math.rad(b.yaw or 0)
        local dx, dy = x - b.x, y - b.y
        local lx, ly = dx * math.cos(r) + dy * math.sin(r), -dx * math.sin(r) + dy * math.cos(r)
        if math.abs(lx) <= b.ex and math.abs(ly) <= b.ey and math.abs(z - b.z) <= b.ez then return true end
    end
    return false
end

-- One look at the vehicles (every second). list: { { key, x, y, z, seated (someone in it), attached (carried),
-- base (the totem of the base with a sorter whose area it stands in, or nil) } }. Returns { [key] = base } for the
-- vehicles due to be unloaded now. Vehicles out of sight keep their state (out of the game's loaded range).
function V.look(state, list)
    local due = {}
    for _, v in ipairs(list) do
        local s = state.vehicles[v.key]
        if not s then
            -- seen for the first time: settled where it stands (what is in it may be packed for a trip), unless someone
            -- sits in it or a carrier carries it (it arrives). Not "at the first look after loading": the game makes a
            -- world's vehicles seconds after the world, and 0.7.0, taking them for arrivals, unloaded the user's parked
            -- buggy at load (2026-12-02). A vehicle the game remakes (walking back to the base) or just built: settled.
            s = { at = { x = v.x, y = v.y, z = v.z }, armed = v.seated or v.attached, still = 0 }
            state.vehicles[v.key] = s
        end
        if v.seated or dist(s.at, v) > V.TRIP_CM then s.armed = true end
        local moved = s.last and dist(s.last, v) or 0
        if v.seated or v.attached or moved > V.STILL_CM then s.still = 0 else s.still = s.still + 1 end
        s.last = { x = v.x, y = v.y, z = v.z }
        if s.armed and v.base and not v.seated and not v.attached and s.still >= V.SETTLE_LOOKS then due[v.key] = v.base end
    end
    return due
end

-- The vehicle was unloaded (or what is left in it has nowhere to go): settled where it stands until its next trip.
function V.unloaded(state, key, x, y, z)
    local s = state.vehicles[key]
    if not s then return end
    s.armed, s.still, s.at = false, 0, { x = x, y = y, z = z }
end

-- Whether a vehicle class has a fuel tank to refuel: the Cargo Container (the box a Carrier Ornithopter carries) has none, and
-- the service waited for fuel cells for it (live 2026-12-08).
function V.hasTank(className) return not className:find('ContainerVehicle', 1, true) end

-- The name shown for a vehicle class (other factions' variants share the stem), or the class name without its
-- prefix and suffix.
local NAMES = {
    { 'ContainerVehicle', 'Cargo Container' }, { 'TransportOrnithopter', 'Carrier Ornithopter' },
    { 'MediumOrnithopter', 'Assault Ornithopter' }, { 'LightOrnithopter', 'Light Ornithopter' },
    { 'SandCrawler', 'Sandcrawler' }, { 'Sandbike', 'Sandbike' }, { 'Buggy', 'Buggy' }, { 'TreadWheel', 'Treadwheel' },
    { 'Tank', 'Regis Tank' },
}
function V.label(className)
    for _, n in ipairs(NAMES) do if className:find(n[1], 1, true) then return n[2] end end
    return (className:gsub('^BP_', ''):gsub('_C$', ''))
end

return V
