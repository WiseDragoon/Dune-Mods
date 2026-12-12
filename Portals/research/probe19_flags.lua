-- Portals research probe 19 (DevBridge, READS ONLY): the physics flags of every vehicle side by side, to see whether the Carrier or the Assault (the pair that went through
-- portals with the old build) differs from vehicles that never did (2026-12-12: the dropped Assault is "tugged" by the Carrier even after a plain drop on the sand).
-- Named reads only, no property walks.
--   tools/bridge.sh Portals/research/probe19_flags.lua
-- RULE: IsValid() before any method call, also on lookups.
local function valid(o) if type(o) ~= 'userdata' then return false end local ok, v = pcall(function() return o:IsValid() end) return ok and v == true end
local function try(f) local ok, v = pcall(f) if ok then return v end end
local function fname(o) return valid(o) and try(function() return o:GetFName():ToString() end) or 'none' end
local function vec(l) if not l then return '?' end local x = try(function() return l.X end) if type(x) ~= 'number' then return '?' end return string.format('%.0f, %.0f, %.0f', x, l.Y, l.Z) end
local function s(v) if type(v) == 'number' then return string.format('%.3g', v) end return tostring(v) end
for _, v in ipairs(FindAllOf('DuneVehicle') or {}) do
    if valid(v) and fname(v):sub(1, 9) ~= 'Default__' then
        print('== ' .. fname(v) .. ' at ' .. vec(try(function() return v:K2_GetActorLocation() end)) .. ' velocity ' .. vec(try(function() return v:GetVelocity() end)))
        print('   actor: collision enabled ' .. s(try(function() return v:GetActorEnableCollision() end)) .. ', tick ' .. s(try(function() return v:IsActorTickEnabled() end))
            .. ', replicates movement ' .. s(try(function() return v:IsReplicatingMovement() end)) .. ', hidden ' .. s(try(function() return v:IsHidden() end))
            .. ', awake ' .. s(try(function() return v.m_bIsImmediatePhysicsAwake end)) .. ', keep awake ' .. s(try(function() return v.m_KeepImmediatePhysicsAwake end)))
        local root = try(function() return v:K2_GetRootComponent() end)
        if valid(root) then
            print('   root ' .. fname(root) .. ': simulating ' .. s(try(function() return root:IsSimulatingPhysics() end)) .. ', gravity ' .. s(try(function() return root:IsGravityEnabled() end))
                .. ', collision ' .. s(try(function() return root:GetCollisionEnabled() end)) .. ', profile ' .. s(try(function() return root:GetCollisionProfileName():ToString() end))
                .. ', linear damping ' .. s(try(function() return root:GetLinearDamping() end)) .. ', angular damping ' .. s(try(function() return root:GetAngularDamping() end))
                .. ', mass ' .. s(try(function() return root:GetMass() end)) .. ', awake ' .. s(try(function() return root:RigidBodyIsAwake() end))
                .. ', mobility ' .. s(try(function() return root.Mobility end)))
            print('   root attach parent: ' .. fname(try(function() return root:GetAttachParent() end)) .. ', children: ' .. s(try(function() return #root:GetChildrenComponents(false) end)))
        end
    end
end
return 'done'
