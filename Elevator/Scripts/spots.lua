-- The mod's own files that keep something per elevator (tiles.txt, parked.txt, shapes.txt): one line per elevator, keyed
-- by where its platform stands. The launcher keeps files a mod writes itself when it updates the mod. Each file's module
-- (styles.lua, parked.lua, shapes.lua) says what its lines hold; reading, writing and finding the elevator are here. Pure
-- Lua: no game access.
local S = {}

S.SAME = 5 -- cm: a platform this close to a saved place is that elevator (placed positions are saved exactly)

-- Every line of the file that parse(line) gives an entry for ({ x, y, z, ... } of the platform), in order; '#' starts a
-- comment line. An empty list when the file is not there.
function S.load(path, parse)
    local list = {}
    local f = io.open(path, 'r')
    if not f then return list end
    for line in f:lines() do
        if not line:match('^%s*#') then
            local e = parse(line)
            if e then list[#list + 1] = e end
        end
    end
    f:close()
    return list
end

-- Writes the file: the header's comment lines, then format(entry) for each entry. Returns true, or nil and the reason.
function S.save(path, header, list, format)
    local f, err = io.open(path, 'w')
    if not f then return nil, err end
    for _, line in ipairs(header) do f:write(line, '\n') end
    for _, e in ipairs(list) do f:write(format(e), '\n') end
    f:close()
    return true
end

-- The entry of the elevator whose platform stands at p, or nil, and its place in the list.
function S.entry(list, p)
    for i, e in ipairs(list) do
        if math.abs(e.x - p.x) < S.SAME and math.abs(e.y - p.y) < S.SAME and math.abs(e.z - p.z) < S.SAME then return e, i end
    end
    return nil
end

return S
