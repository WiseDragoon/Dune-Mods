-- DragBuild: flying, for building out of reach (roofs, upper floors), only inside land claims the player may use.
-- The engine's own flight (CheatManager:Fly does the same): bCheatFlying + MOVE_Flying on the player's
-- CharacterMovementComponent. Tried in game (feasibility.md §13): the game never took the mode back.
-- The fly key (F7 unless set) toggles it. Rise and sink are the flying vehicles' Ascend and Descend from the game's
-- Controls (the user, 2026-12-03: "should follow what is bound in the game for flying vehicles"; G.vehicleKeys), read
-- again at take-off and every second; the game's keys move horizontally; the fast key (Left Shift) goes faster. Speed,
-- acceleration and braking are the mod's while flying (settings; the game's 6 m/s is slower than walking feels, the
-- user 2026-12-02) and the game's again on landing.
-- Inside claims only (the user, 2026-12-02: "so it can't be used to cheat"), with the game's 3D claim test (height
-- included): taking off outside one is refused, and a flyer reaching the edge is put back where they last were inside.
-- Turning it off brings the player down at flying speed until the ground is close, then lets them land.
return function(G)
    local call, valid, vec, V = G.call, G.valid, G.vec, G.V
    local F = {}
    -- Settings (F.configure): the keys, and the speeds in m/s.
    local cfg = { flyKey = 'F7', fastKey = 'LeftShift', flySpeed = 15, fastSpeed = 30 }
    -- While flying (cm/s, cm/s²). The game has MaxFlySpeed 600, MaxAcceleration 2048 (shared by every movement mode),
    -- BrakingDecelerationFlying 0 (the player drifts). Acceleration and braking: at least 6000, and enough to reach or
    -- leave the top speed in a quarter of a second.
    local function flyingValues(fast)
        local speed = (fast and cfg.fastSpeed or cfg.flySpeed) * 100
        local brisk = math.max(6000, speed * 4)
        return { MaxFlySpeed = speed, MaxAcceleration = brisk, BrakingDecelerationFlying = brisk }
    end
    local keys = { up = { 'SpaceBar' }, down = { 'LeftControl' }, at = -1 } -- the vehicles' ascend and descend keys
    local LAND_CM = 60        -- the ground this close under the feet: land
    local LAND_S = 15         -- give up bringing the player down after this long (and let them fall)
    local STUCK_S = 0.4       -- descending this long without going down (on a preview, a ledge): land there

    local s = { on = false }  -- on, landing, saved (the game's values), ours (what we wrote), lastInside, ...

    function F.configure(c)
        for k in pairs(cfg) do if c[k] ~= nil then cfg[k] = c[k] end end
    end

    -- The vehicles' keys, read again when older than a second (or now, with force).
    local function refreshKeys(force)
        local now = os.clock()
        if not force and now - keys.at < 1 then return end
        local k = G.vehicleKeys()
        keys.up, keys.down, keys.at = k.up, k.down, now
    end

    local function anyDown(st, list)
        for _, k in ipairs(list) do if G.keyDown(st, k) then return true end end
        return false
    end

    local function keyList(list)
        local t = {}
        for _, k in ipairs(list) do t[#t + 1] = G.keyText(k) end
        return table.concat(t, ' or ')
    end

    local function movement(st) local m = call(function() return st.pawn.CharacterMovement end) return valid(m) and m or nil end

    -- Distance from the feet to the ground below, or nil when nothing is within 50 m.
    local function clearance(st)
        local p = G.pawnAt(st)
        local cap = call(function() return st.pawn.CapsuleComponent end)
        local half = valid(cap) and call(function() return cap:GetScaledCapsuleHalfHeight() end) or 90
        local below = p and G.groundBelow(st, p, 5000)
        return below and (below - half) or nil
    end

    -- Writes the flying values (speed: normal or fast), remembering the game's the first time.
    local function tune(m, fast)
        s.saved = s.saved or {}
        s.ours = s.ours or {}
        for field, value in pairs(flyingValues(fast)) do
            local now = call(function() return m[field] end)
            if s.saved[field] == nil then s.saved[field] = now end
            if now ~= value then call(function() m[field] = value end) end
            s.ours[field] = value
        end
    end

    -- The game's values back, except where the game changed one since (then its own value stays).
    local function untune(m)
        for field, value in pairs(s.saved or {}) do
            if type(value) == 'number' and call(function() return m[field] end) == s.ours[field] then
                call(function() m[field] = value end)
            end
        end
        s.saved, s.ours = nil, nil
    end

    local function set(st, flying)
        local m = movement(st)
        if not m then return end
        if flying then
            call(function() m.bCheatFlying = true end)
            tune(m, false)
            call(function() m:SetMovementMode(5, 0) end) -- MOVE_Flying
        else
            call(function() m.bCheatFlying = false end)
            untune(m)
            call(function() m:SetMovementMode(3, 0) end) -- MOVE_Falling: the game lands the player
        end
        s.on, s.landing = flying, false
    end

    function F.update(st)
        local t = G.keyDown(st, cfg.flyKey)
        local pressed = t and not s.toggleWas
        s.toggleWas = t
        local m = movement(st)
        if not m then return end
        if pressed then
            if s.on and not s.landing then
                s.landing, s.landingSince = true, os.clock()
                s.stuck = { z = G.pawnAt(st) and G.pawnAt(st).z, since = os.clock() }
            elseif not s.on then
                local p = G.pawnAt(st)
                if p and G.claimAt(st, p) then
                    set(st, true)
                    s.lastInside = p
                    refreshKeys(true)
                    G.say(string.format('DragBuild: flying. Hold %s to rise, %s to sink, %s for speed; %s to land.',
                        keyList(keys.up), keyList(keys.down), G.keyText(cfg.fastKey), G.keyText(cfg.flyKey)))
                else
                    G.say('DragBuild: you can only fly inside your own land claim.')
                end
            end
        end
        if not s.on then return end
        -- The game should leave the mode alone (it did in the test); put it back if it ever does not.
        if call(function() return m.MovementMode end) ~= 5 then call(function() m:SetMovementMode(5, 0) end) end
        -- Speed every frame: the fast key held or not, a setting changed, or the game resetting a value.
        tune(m, not s.landing and G.keyDown(st, cfg.fastKey))
        local p = G.pawnAt(st)
        if not p then return end
        if G.claimAt(st, p) then
            s.lastInside = p
        elseif s.lastInside then
            call(function() st.pawn:K2_SetActorLocation(V(s.lastInside), false, {}, true) end)
            call(function() m:StopMovementImmediately() end)
            return
        else
            set(st, false) -- outside with nowhere to go back to (a teleport, the claim removed)
            return
        end
        if s.landing then
            local gap = clearance(st)
            local now = os.clock()
            if s.stuck.z and p.z < s.stuck.z - 5 then s.stuck = { z = p.z, since = now } end
            if (gap and gap <= LAND_CM) or now - s.landingSince > LAND_S or now - s.stuck.since > STUCK_S then
                set(st, false)
                G.say('DragBuild: landed.')
            else
                call(function() st.pawn:AddMovementInput({ X = 0, Y = 0, Z = -1 }, 1.0, false) end)
            end
            return
        end
        refreshKeys(false) -- a key changed in the game's Controls while flying
        if anyDown(st, keys.up) then call(function() st.pawn:AddMovementInput({ X = 0, Y = 0, Z = 1 }, 1.0, false) end) end
        if anyDown(st, keys.down) then call(function() st.pawn:AddMovementInput({ X = 0, Y = 0, Z = -1 }, 1.0, false) end) end
    end

    -- The world changed or the pawn was replaced: nothing to undo on the old one.
    function F.forget() s = { on = false } end

    -- DragBuild stops: let a flying player land (fall) rather than stay stuck in the air.
    function F.stop(st)
        if s.on and st then set(st, false) end
        F.forget()
    end

    function F.flying() return s.on end

    return F
end
