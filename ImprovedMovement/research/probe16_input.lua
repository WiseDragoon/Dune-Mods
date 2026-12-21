-- Read-only: the game's jump/climb/move input actions and whether the input subsystem can inject them.
for _, a in ipairs(FindAllOf('InputAction') or {}) do
    if valid(a) then
        local n = a:GetFName():ToString()
        local l = n:lower()
        if l:find('jump') or l:find('climb') or l:find('move') or l:find('sprint') or l:find('vault') then
            print(full(a))
        end
    end
end
for _, s in ipairs(FindAllOf('EnhancedInputLocalPlayerSubsystem') or {}) do
    if valid(s) then print('subsystem', full(s)) end
end
print('== inject functions')
funcs('/Script/EnhancedInput.EnhancedInputLocalPlayerSubsystem', 'inject')
