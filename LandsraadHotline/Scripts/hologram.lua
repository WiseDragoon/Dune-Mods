-- Landsraad Hotline: a representative as a hologram, the look the user chose (2026-12-24): the real character, all its own materials
-- kept, under a thin layer of still blue scan lines. The layer is a second skeletal mesh component on the same actor, the same model
-- following the first one's pose, every slot in the game's blue hologram material with the values below: the ones every slot of the
-- approved hologram really uses, read back from it in game.
--   - The parts inside the head (teeth, lashes, the shadow over the eyes) and the empty helper slot are left out of the layer, or they
--     show through the face. All 23 bodies name these the same way (read from their files); the slots' order differs. The two bodies the
--     game puts together itself have the same slot names, but their materials are nameless copies: their parents' names tell.
--   - `Mesh Normal`, the slot's own relief, is what brings the face and the folds out in the lines; the eyes take the face's.
--   - The values that displace the layer are 0: displaced, it sinks under the skin in patches.
--   - NEVER set EyeAdaptionFresBias and EyeAdaption_Color_Intensity to 0: the whole screen goes white.
local H = {}

H.MATERIAL = '/Game/Dune/Effects/Assets/Solido/Material/LegacyHologram/MI_VFX_BPHologram_Complex_RevMother.MI_VFX_BPHologram_Complex_RevMother'
H.INVISIBLE = '/Game/Dune/Art/Materials/M_SimProxy_Invisible.M_SimProxy_Invisible'
H.VALUES = {
    CheapContrastBright = 100, CheapContrastDark = 50, ClampMaskMax = 0.85, ClampMaskMinFresnel = 0.566, ClampedFresnelsColorLerpAmount = 1.3,
    DisplacementBlurFromGlitchNoise = 0, DisplacementBlurFromVertexNormalOffset = 0.3, DisplacementBlurStrengthFromScanLines = 0,
    EyeAdaptionFresBias = 0.1, EyeAdaption_Color_Intensity = 0.35, FalloffGradMax = 1.8, FalloffGradMin = 0.15, FalloffGradOffset = 0,
    FinalColorMultiplier = 0.5, Fresnel1Strenght = 0.08, Fresnel2Strength = 0.496, GlitchJitterMin = 3, GlitchJitterMultiplier = 0,
    GlitchNoiseScaleX = 0.0001, GlitchNoiseScaleY = 0.0001, GlitchNoiseScaleZ = 0.0001, GlitchNoiseSpeed = 0, GlobalJitterMin = 1,
    HueShiftFinalColorLerp = 2.5, HueshiftAtEndBias = 0, HueshiftOffsetAtEnd = 0, NormalAmp = 7.2, Opacity = 1,
    ScanlineDistanceBetweenLines = 0.03, ScanlineJitter = 0, ScanlineNoise = 0, ScanlineSpeed = 0, StaticNoiseHueShiftStrength = 0,
    WPOGlitchNoiseMultiplier = 0, WPOJitterMax = 1, WPOJitterMin = 1, WPOScanlineMultiplier = 0,
}
H.COLOR = { R = 0.05, r = 0.05, G = 0.2, g = 0.2, B = 1, b = 1, A = 1, a = 1 } -- UE4SS reads the lowercase r only

local IDENTITY = { Translation = { X = 0, Y = 0, Z = 0 }, Rotation = { X = 0, Y = 0, Z = 0, W = 1 }, Scale3D = { X = 1, Y = 1, Z = 1 } }
local HIDDEN = { 'TeethTongue', 'Mouthparts', 'Eyelash', 'Occlusion', 'SimProxy' }

local function call(f) local ok, v = pcall(f) if ok then return v end end
local function valid(o) return o ~= nil and call(function() return o:IsValid() end) == true end
local function nameOf(o) return valid(o) and call(function() return o:GetFName():ToString() end) or '' end
local function asset(path)
    local o = call(function() local a = LoadAsset(path) return a end)
    if valid(o) then return o end
    o = call(function() return StaticFindObject(path) end)
    return valid(o) and o or nil
end

-- Whether a slot is left out of the layer, by the names of the slot and of its material.
function H.hidden(slot, material)
    for _, word in ipairs(HIDDEN) do
        if slot:find(word, 1, true) or material:find(word, 1, true) then return true end
    end
    return false
end
function H.isFace(material) return material:match('_Char_Skin$') ~= nil or material:find('Char_Head', 1, true) ~= nil end
function H.isEyes(material) return material:find('EyeRefractive', 1, true) ~= nil or material:find('MI_Eye_CC', 1, true) ~= nil end

-- Lays the hologram over `npc`, already wearing its body. True, or false and a reason (he then stands there as he is).
function H.dress(npc)
    local mesh = call(function() return npc.Mesh end)
    local model = valid(mesh) and call(function() return mesh.SkeletalMesh end)
    local class = call(function() return StaticFindObject('/Script/Engine.SkeletalMeshComponent') end)
    local library = call(function() return StaticFindObject('/Script/Engine.Default__KismetMaterialLibrary') end)
    local blue, invisible = asset(H.MATERIAL), asset(H.INVISIBLE)
    if not (valid(model) and valid(class) and valid(library)) then return false, 'he has no body to lay it on' end
    if not (blue and invisible) then return false, 'the hologram\'s material could not be loaded' end
    local function copy(material) return call(function() return library:CreateDynamicMaterialInstance(npc, material, FName('None'), 0) end) end
    -- the slots, by name, and each one's own relief
    local count = call(function() return mesh:GetNumMaterials() end) or 0
    local slots, face = {}, nil
    for i = 1, count do
        local entry = call(function() return model.Materials[i] end)
        entry = entry ~= nil and (call(function() return entry:get() end) or entry) or nil
        local own = call(function() return mesh:GetMaterial(i - 1) end)
        local class = valid(own) and nameOf(call(function() return own:GetClass() end)) or ''
        local made = class:find('Dynamic', 1, true) ~= nil -- a copy already: named after its parent, and read as it is
        local s = { material = nameOf(made and call(function() return own.Parent end) or own), name = entry and call(function() return entry.MaterialSlotName:ToString() end) or '' }
        s.hide = not valid(own) or H.hidden(s.name, s.material)
        if not s.hide then
            local probe = made and own or copy(own)
            local relief = valid(probe) and call(function() return probe:K2_GetTextureParameterValue(FName('Mesh Normal')) end)
            if valid(relief) then s.relief = relief end
            if H.isFace(s.material) then face = face or s end
        end
        slots[i] = s
    end
    if count == 0 then return false, 'his body has no materials' end
    local layer = call(function() return npc:AddComponentByClass(class, true, IDENTITY, false) end)
    if not valid(layer) then return false, 'the layer could not be added' end
    call(function() layer:SetVisibility(false, false) end) -- until it wears the hologram
    call(function() layer:SetCollisionProfileName(FName('NoCollision'), true) end)
    call(function() layer:SetCastShadow(false) end)
    call(function() layer:SetSkeletalMeshAsset(model) end)
    call(function() layer:K2_AttachToComponent(mesh, FName('None'), 2, 2, 2, false) end)
    call(function() layer:SetLeaderPoseComponent(mesh, true, false) end)
    call(function() layer:SetTranslucentSortPriority(10) end)
    for i, s in ipairs(slots) do
        local worn = invisible
        if not s.hide then
            local m = copy(blue)
            if not valid(m) then
                call(function() layer:K2_DestroyComponent(layer) end)
                return false, 'the hologram\'s material could not be copied'
            end
            local relief = H.isEyes(s.material) and face and face.relief or s.relief
            if relief then call(function() m:SetTextureParameterValue(FName('Mesh Normal'), relief) end) end
            for name, value in pairs(H.VALUES) do call(function() m:SetScalarParameterValue(FName(name), value) end) end
            call(function() m:SetVectorParameterValue(FName('Color'), H.COLOR) end)
            worn = m
        end
        call(function() layer:SetMaterial(i - 1, worn) end)
    end
    call(function() layer:SetVisibility(true, false) end)
    return true
end

return H
