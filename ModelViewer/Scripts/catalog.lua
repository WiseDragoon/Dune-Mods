-- The game's models (from its asset registry) and the viewer's ways through them. Pure Lua: no game access.
local C = {}

-- Entries from the registry's { package, asset, kind } records: { path (what LoadAsset and an NBS part take), name,
-- folder, kind ('static' | 'skeletal'), low (the path in lower case, for searching; skeletal meshes also carry the
-- word "skeletal", so a search for it lists them all) }. Sorted by folder, then name, so each folder's models are
-- together and before its subfolders'.
function C.build(list)
    local entries = {}
    for _, a in ipairs(list) do
        local folder = a.package:match('^(.*)/[^/]*$') or ''
        local path = a.package .. '.' .. a.asset
        local kind = a.kind or 'static'
        entries[#entries + 1] = { path = path, name = a.asset, folder = folder, kind = kind,
            low = (kind == 'skeletal' and (path .. ' skeletal') or path):lower(), order = (folder .. '\0' .. a.asset):lower() }
    end
    table.sort(entries, function(x, y) return x.order < y.order end)
    return entries
end

-- The entries (as indices) whose path holds every word of text, in any case and any order; all of them for no words.
function C.search(entries, text)
    local words = {}
    for w in (text or ''):lower():gmatch('%S+') do words[#words + 1] = w end
    local found = {}
    for i, e in ipairs(entries) do
        local all = true
        for _, w in ipairs(words) do
            if not e.low:find(w, 1, true) then all = false break end
        end
        if all then found[#found + 1] = i end
    end
    return found
end

-- Position `at` (1..count) moved by n, wrapping round.
function C.step(at, n, count)
    if count == 0 then return 0 end
    return (at - 1 + n) % count + 1
end

-- The first result of the next (dir > 0) or previous folder, wrapping round. Results keep the entries' order, so
-- each folder's results are together.
function C.folderStep(entries, results, at, dir)
    local count = #results
    if count == 0 then return 0 end
    local function folder(k) return entries[results[k]].folder end
    local function first(k)
        while k > 1 and folder(k - 1) == folder(k) do k = k - 1 end
        return k
    end
    if dir > 0 then
        local k = at
        while k < count and folder(k + 1) == folder(at) do k = k + 1 end
        return k < count and k + 1 or 1
    end
    local start = first(at)
    return first(start > 1 and start - 1 or count)
end

-- Where a model stands beside a console (piece = { x, y, z, yaw } as placed; bounds = the mesh's { min, max } in cm):
-- on the console's right, which is the player's left as they face it, `gap` cm from the console's middle to the
-- model's nearest side (for any turn of the model), its bottom on the floor, turned like the console so its front
-- (+X) faces the player. Returns { x, y, z } for the model's pivot, and its yaw.
function C.spot(piece, bounds, gap)
    local r = math.rad(piece.yaw)
    local c, s = math.cos(r), math.sin(r)
    local sx, sy = bounds.max.x - bounds.min.x, bounds.max.y - bounds.min.y
    local reach = gap + math.sqrt(sx * sx + sy * sy) / 2
    local tx, ty = piece.x - s * reach, piece.y + c * reach -- the console's right: (-sin, cos)
    local mx, my = (bounds.min.x + bounds.max.x) / 2, (bounds.min.y + bounds.max.y) / 2
    return { x = tx - (mx * c - my * s), y = ty - (mx * s + my * c), z = piece.z - bounds.min.z }, piece.yaw
end

-- The scale (at most 1, the same on every axis) that brings bounds within limit = { x, y, z } (cm).
function C.fit(bounds, limit)
    local s = 1
    for _, a in ipairs({ 'x', 'y', 'z' }) do
        local size = bounds.max[a] - bounds.min[a]
        if size > limit[a] then s = math.min(s, limit[a] / size) end
    end
    return s
end

-- Bounds scaled by s around the pivot (as an actor scale does).
function C.scaled(bounds, s)
    return { min = { x = bounds.min.x * s, y = bounds.min.y * s, z = bounds.min.z * s },
        max = { x = bounds.max.x * s, y = bounds.max.y * s, z = bounds.max.z * s } }
end

-- "53 x 90 x 133 cm" from bounds.
function C.size(bounds)
    return string.format('%.0f x %.0f x %.0f cm', bounds.max.x - bounds.min.x, bounds.max.y - bounds.min.y,
        bounds.max.z - bounds.min.z)
end

return C
