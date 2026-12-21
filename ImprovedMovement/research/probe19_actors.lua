-- Read-only: where the two containers stand (bearing and distance from S.origin, their yaw and size).
local O = S.origin
for _, class in ipairs({ 'BP_ItemContainerBase_C', 'BP_ComponentsContainer_Placeable_C' }) do
    for _, a in ipairs(FindAllOf(class) or {}) do
        if valid(a) then
            local p = a:K2_GetActorLocation()
            local dx, dy = p.X - O.x, p.Y - O.y
            local d = math.sqrt(dx * dx + dy * dy)
            if d < 800 then
                local centre, extent = {}, {}
                a:GetActorBounds(true, centre, extent, false)
                print(class, string.format('at %.1f %.1f %.1f  bearing %.1f distance %.0f yaw %.1f', p.X, p.Y, p.Z,
                    math.deg(math.atan(dy, dx)) % 360, d, a:K2_GetActorRotation().Yaw))
                print('    colliding bounds centre', centre.X, centre.Y, centre.Z, 'half size', extent.X, extent.Y, extent.Z)
            end
        end
    end
end
