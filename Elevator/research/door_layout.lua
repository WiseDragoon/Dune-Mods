-- Read-only: each door's bones relative to its own Root, rotated into the door's local frame, and whether it was rendered.
local M = dofile('Z:/home/wisedragoon/Downloads/Mods/Dune/Dune Launcher/Mods/DevBridge/bridge/door_ops.lua'); M.bind(S)
local function call(f) local ok, v = pcall(f) if ok then return v end end
local function valid(o) return type(o) == 'userdata' and call(function() return o:IsValid() end) == true end
local function mesh(d)
    for _, c in ipairs(FindAllOf('SkeletalMeshComponent') or {}) do
        if valid(c) then
            local o = call(function() return c:GetOuter() end)
            if valid(o) and o:GetAddress() == d:GetAddress() then return c end
        end
    end
end
function layout(name, which)
    local d = M.door(name)
    if not valid(d) then return name .. ' missing' end
    local c = mesh(d)
    if not c then return name .. ' no skeletal mesh' end
    local rot = d:K2_GetActorRotation()
    local yaw = math.rad(rot.Yaw)
    local root = c:GetSocketLocation(c:GetBoneName(0))
    local parts = {}
    for _, b in ipairs(which or { 2, 8, 14 }) do
        local bn = c:GetBoneName(b)
        local l = c:GetSocketLocation(bn)
        local dx, dy, dz = l.X - root.X, l.Y - root.Y, l.Z - root.Z
        -- rotate by -yaw into the door's own frame
        local lx = dx * math.cos(yaw) + dy * math.sin(yaw)
        local ly = -dx * math.sin(yaw) + dy * math.cos(yaw)
        parts[#parts + 1] = string.format('%s(%.0f,%.0f,%.0f)', bn:ToString():gsub('door_panel_', ''), lx, ly, dz)
    end
    return string.format('%-46s yaw %6.1f rendered1s=%s rendered5s=%s  %s', name, rot.Yaw,
        tostring(call(function() return c:WasRecentlyRendered(1.0) end)), tostring(call(function() return c:WasRecentlyRendered(5.0) end)), table.concat(parts, ' '))
end
