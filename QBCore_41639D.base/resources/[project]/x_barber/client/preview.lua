-- x_barber - Preview / snapshot / revert sistemi
--
-- ÖNEMLİ FARK (clothing'e göre): Clothing'deki HER değerin (drawable/texture/
-- palette) bir GTA getter native'i var, bu yüzden orada ped'den okunarak
-- snapshot alınabiliyor. Saç rengi/vurgu/sakal-kaş rengi ve opacity için
-- GTA'da getter YOK (SetPedHairColor/SetPedHeadOverlay sadece set-only).
-- Bu yüzden burada snapshot ASLA ped'den okunmaz — her zaman server'ın
-- gönderdiği SQL-onaylı state'ten (SetSnapshotFromData) alınır.

local snapshot    = nil  -- UI açıldığındaki onaylı state (cancel/revert için)
local currentState = nil -- o anki preview state (her slider hareketinde güncellenir)

local function deepCopy(t)
    local copy = {}
    for k, v in pairs(t) do copy[k] = v end
    return copy
end

-- ── Native uygulama yardımcıları ─────────────────────────────────────────────

local function applyHairColors(ped)
    SetPedHairColor(ped, currentState.hair_color or 0, currentState.hair_highlight or 0)
end

-- overlayId: 1=sakal, 2=kaş. style/opacity birlikte uygulanmalı (GTA native'i ikisini aynı anda ister).
-- style &lt; 0 (DB sentinel "yok") -> GTA'nın temizleme sentinel'i 255 + opacity 0.0.
local function applyOverlay(ped, overlayId, style, opacity)
    if not style or style < 0 then
        SetPedHeadOverlay(ped, overlayId, 255, 0.0)
    else
        SetPedHeadOverlay(ped, overlayId, style, opacity or 1.0)
    end
end

local function applyOverlayColor(ped, overlayId, colorIndex)
    SetPedHeadOverlayColor(ped, overlayId, 1, colorIndex or 0, colorIndex or 0)
end

-- ── Tam uygulama (final apply / revert / spawn restore ortak yolu) ──────────

function ApplyFullBarber(barberState)
    if not barberState then return end
    local ped = PlayerPedId()

    local hairStyle = barberState.hair_style or 0
    local hairTex   = barberState.hair_texture or 0
    SetPedComponentVariation(ped, 2, hairStyle, hairTex, 0)
    SetPedHairColor(ped, barberState.hair_color or 0, barberState.hair_highlight or 0)

    applyOverlay(ped, 1, barberState.beard_style, barberState.beard_opacity)
    if barberState.beard_style and barberState.beard_style >= 0 then
        applyOverlayColor(ped, 1, barberState.beard_color)
    end

    if Config.EnableEyebrows then
        applyOverlay(ped, 2, barberState.eyebrow_style, barberState.eyebrow_opacity)
        if barberState.eyebrow_style and barberState.eyebrow_style >= 0 then
            applyOverlayColor(ped, 2, barberState.eyebrow_color)
        end
    end
end

-- ── Snapshot ──────────────────────────────────────────────────────────────────

-- Server'ın openShop/applyFinalBarber ile gönderdiği state'i hem snapshot hem
-- currentState olarak set eder. Bu UI açılışındaki TEK doğruluk kaynağıdır.
function SetSnapshotFromData(barberState)
    snapshot    = deepCopy(barberState)
    currentState = deepCopy(barberState)
end

function RevertToSnapshot()
    if not snapshot then return end
    ApplyFullBarber(snapshot)
    currentState = deepCopy(snapshot)
end

function GetCurrentBarberState()
    return currentState and deepCopy(currentState) or nil
end

-- ── Kategori aralığı (NUI categoryChanged callback'i için) ──────────────────
-- Dönen: minValue, maxValue, currentValue

function GetCategoryRange(categoryKey)
    local cat = GetCategoryDef(categoryKey)
    if not cat or not currentState then return 0, 0, 0 end
    local ped = PlayerPedId()

    if cat.type == 'style' then
        local maxV = math.max(0, GetNumberOfPedDrawableVariations(ped, cat.componentId) - 1)
        return 0, maxV, currentState[cat.field] or 0

    elseif cat.type == 'texture' then
        local style = currentState.hair_style or 0
        local maxV  = math.max(0, GetNumberOfPedTextureVariations(ped, cat.componentId, style) - 1)
        return 0, maxV, currentState[cat.field] or 0

    elseif cat.type == 'overlay' then
        local maxV = math.max(-1, GetNumHeadOverlayValues(cat.overlayId) - 1)
        return -1, maxV, currentState[cat.field] or -1

    elseif cat.type == 'opacity' then
        return 0, 1, currentState[cat.field] or 0.0

    elseif cat.type == 'color' then
        return 0, Config.MaxHairColorIndex, currentState[cat.field] or 0
    end

    return 0, 0, 0
end

-- ── Preview dispatcher ───────────────────────────────────────────────────────
-- Tek bir kategori değerini değiştirir, ped'e uygular, currentState'i günceller.
-- SQL'e ASLA yazmaz. Dönen: appliedValue, maxValue

function PreviewValue(categoryKey, newValue)
    local cat = GetCategoryDef(categoryKey)
    if not cat or not currentState then return nil end
    local ped = PlayerPedId()

    if cat.type == 'style' and cat.field == 'hair_style' then
        local maxStyle = math.max(0, GetNumberOfPedDrawableVariations(ped, cat.componentId) - 1)
        local style = math.max(0, math.min(maxStyle, math.floor(tonumber(newValue) or 0)))

        -- Hair style değişince texture güvenli aralığa çekilir (GTA native'i
        -- ikisini birlikte ister, geçersiz texture ile çağrılamaz).
        local maxTex = math.max(0, GetNumberOfPedTextureVariations(ped, cat.componentId, style) - 1)
        local tex    = math.min(currentState.hair_texture or 0, maxTex)

        SetPedComponentVariation(ped, cat.componentId, style, tex, 0)
        currentState.hair_style   = style
        currentState.hair_texture = tex
        return style, maxStyle

    elseif cat.type == 'texture' then
        local style  = currentState.hair_style or 0
        local maxTex = math.max(0, GetNumberOfPedTextureVariations(ped, cat.componentId, style) - 1)
        local tex    = math.max(0, math.min(maxTex, math.floor(tonumber(newValue) or 0)))

        SetPedComponentVariation(ped, cat.componentId, style, tex, 0)
        currentState.hair_texture = tex
        return tex, maxTex

    elseif cat.type == 'color' then
        local v = math.max(0, math.min(Config.MaxHairColorIndex, math.floor(tonumber(newValue) or 0)))
        currentState[cat.field] = v

        if cat.colorTarget == 'hair' then
            applyHairColors(ped)
        elseif cat.colorTarget == 'overlay1' then
            applyOverlayColor(ped, 1, v)
        elseif cat.colorTarget == 'overlay2' then
            applyOverlayColor(ped, 2, v)
        end
        return v, Config.MaxHairColorIndex

    elseif cat.type == 'overlay' then
        local maxV = math.max(-1, GetNumHeadOverlayValues(cat.overlayId) - 1)
        local v    = math.max(-1, math.min(maxV, math.floor(tonumber(newValue) or -1)))
        currentState[cat.field] = v

        local opacityField = cat.overlayId == 1 and 'beard_opacity' or 'eyebrow_opacity'
        applyOverlay(ped, cat.overlayId, v, currentState[opacityField])
        if v >= 0 then
            local colorField = cat.overlayId == 1 and 'beard_color' or 'eyebrow_color'
            applyOverlayColor(ped, cat.overlayId, currentState[colorField])
        end
        return v, maxV

    elseif cat.type == 'opacity' then
        local v = math.max(0.0, math.min(1.0, tonumber(newValue) or 0.0))
        currentState[cat.field] = v

        local styleField = cat.overlayId == 1 and 'beard_style' or 'eyebrow_style'
        applyOverlay(ped, cat.overlayId, currentState[styleField], v)
        return v, 1.0
    end

    return nil
end
