local isOpen       = false
previewPed         = nil   -- global: freecam.lua'dan erişilir
local currentMemberId   = nil
local currentMemberName = nil

local PREVIEW_COORDS = vector4(402.8664, -996.4108, -100.0, 0.0)

-- ── Yardımcı: ped görünümünü uygula ─────────────────────────────────────────
local function applyAppearance(ped, app)
    if not app then return end

    local gender  = app.gender or 0
    local model   = gender == 0 and `mp_m_freemode_01` or `mp_f_freemode_01`

    RequestModel(model)
    local t = 0
    while not HasModelLoaded(model) and t < 5000 do
        Wait(10); t = t + 10
    end
    SetPedComponentVariation(ped, 0, 0, 0, 0)

    -- Heritage
    if app.mother ~= nil then
        SetPedHeadBlendData(ped,
            app.mother or 0, app.father or 0, 0,
            app.mother or 0, app.father or 0, 0,
            app.shapeMix or 0.5, app.skinMix or 0.5, app.thirdMix or 0.0,
            false)
    end

    -- Yüz özellikleri
    if app.faceFeatures then
        for idx, val in pairs(app.faceFeatures) do
            SetPedFaceFeature(ped, idx, val)
        end
    end

    -- Saç
    if app.hair ~= nil then
        SetPedComponentVariation(ped, 2, app.hair, 0, 0)
        SetPedHairColor(ped, app.hairColor or 0, app.hairHighlight or 0)
    end

    -- Göz rengi
    if app.eyeColor ~= nil then
        SetPedEyeColor(ped, app.eyeColor)
    end

    -- Head overlays (sakal, kaş, makyaj vs.)
    if app.headOverlays then
        for overlayIdx, data in pairs(app.headOverlays) do
            local idx     = tonumber(overlayIdx)
            local style   = data.style   or 0
            local opacity = data.opacity or 0.0
            SetPedHeadOverlay(ped, idx, style, opacity)
            if data.color ~= nil then
                local colorType = (idx == 1 or idx == 2 or idx == 10) and 1 or 2
                SetPedHeadOverlayColor(ped, idx, colorType, data.color, data.color)
            end
        end
    end

    -- Kıyafet (components)
    if app.components then
        for compIdx, comp in pairs(app.components) do
            SetPedComponentVariation(ped, tonumber(compIdx), comp.drawable or 0, comp.texture or 0, comp.palette or 0)
        end
    end

    -- Props (şapka, gözlük, küpe, saat, bilezik)
    if app.props then
        for propIdx, prop in pairs(app.props) do
            local idx = tonumber(propIdx)
            if prop.drawable ~= nil and prop.drawable >= 0 then
                SetPedPropIndex(ped, idx, prop.drawable, prop.texture or 0, true)
            else
                ClearPedProp(ped, idx)
            end
        end
    end
end

-- ── Multichar ekranını aç ────────────────────────────────────────────────────
RegisterNetEvent('project-multichar:client:Open', function(memberId, memberName)
    if isOpen then return end
    isOpen            = true
    currentMemberId   = memberId
    currentMemberName = memberName

    -- Oyuncuyu gizli preview konuma taşı
    local ped = PlayerPedId()
    SetEntityCoords(ped, PREVIEW_COORDS.x, PREVIEW_COORDS.y, PREVIEW_COORDS.z, false, false, false, false)
    FreezeEntityPosition(ped, true)
    SetEntityVisible(ped, false, false)
    DisplayHud(false)
    DisplayRadar(false)

    -- Karakter listesini sunucudan iste
    TriggerServerEvent('project-multichar:server:GetCharacters', memberId)
end)

-- ── Karakter listesi geldi ───────────────────────────────────────────────────
RegisterNetEvent('project-multichar:client:ReceiveCharacters', function(characters)
    SetNuiFocus(true, true)
    SendNUIMessage({
        type        = 'openSelection',
        characters  = characters,
        memberId    = currentMemberId,
        memberName  = currentMemberName,
    })
end)

-- ── Karakter oluşturuldu (sunucudan onay geldi) ──────────────────────────────
RegisterNetEvent('project-multichar:client:CharacterCreated', function(slot, citizenId)
    SendNUIMessage({ type = 'characterCreated', slot = slot })
end)

-- ── Hata ─────────────────────────────────────────────────────────────────────
RegisterNetEvent('project-multichar:client:CreateError', function(msg)
    SendNUIMessage({ type = 'createError', message = msg })
end)

-- ── Karakter silindi ─────────────────────────────────────────────────────────
RegisterNetEvent('project-multichar:client:CharacterDeleted', function(slot)
    SendNUIMessage({ type = 'characterDeleted', slot = slot })
end)

-- ── Karakter yüklendi → spawn ekranına geç ───────────────────────────────────
RegisterNetEvent('project-multichar:client:LoadCharacter', function(appearance, charRow)
    -- Kamerayı kapat, preview pedi temizle
    CloseAppearanceCamera()
    if previewPed and DoesEntityExist(previewPed) then
        DeleteEntity(previewPed)
        previewPed = nil
    end

    SendNUIMessage({ type = 'close' })
    SetNuiFocus(false, false)
    isOpen = false

    -- Oyuncu modelini doğru freemode modele çevir (SetPlayerModel sonrası yeni ped entity oluşur)
    local gender = (appearance and appearance.gender) or 0
    local model  = gender == 0 and `mp_m_freemode_01` or `mp_f_freemode_01`
    RequestModel(model)
    local t = 0
    while not HasModelLoaded(model) and t < 5000 do Wait(10); t = t + 10 end
    SetPlayerModel(PlayerId(), model)
    SetModelAsNoLongerNeeded(model)

    local ped = PlayerPedId()  -- model değişince yeni ped entity gelir, PlayerPedId() tekrar çağrılmalı
    SetEntityVisible(ped, true, false)
    FreezeEntityPosition(ped, false)
    applyAppearance(ped, appearance)

    -- Spawn seçimine geç (appearance'ı da ilet — spawn sonrası yeniden uygulanır)
    TriggerEvent('project-spawn:client:Open', charRow, appearance)
end)

-- ────────────────────────────────────────────────────────────────────────────
-- NUI CALLBACKS
-- ────────────────────────────────────────────────────────────────────────────

-- Karakter seç
RegisterNUICallback('selectCharacter', function(data, cb)
    TriggerServerEvent('project-multichar:server:SelectCharacter', data.memberId, data.slot)
    cb({})
end)

-- Karakter oluştur (isim adımı)
RegisterNUICallback('startCreate', function(data, cb)
    -- Boş bir preview ped oluştur
    local gender = data.gender or 0
    local model  = gender == 0 and `mp_m_freemode_01` or `mp_f_freemode_01`
    RequestModel(model)
    while not HasModelLoaded(model) do Wait(10) end

    if previewPed and DoesEntityExist(previewPed) then DeleteEntity(previewPed) end
    previewPed = CreatePed(4, model, PREVIEW_COORDS.x, PREVIEW_COORDS.y, PREVIEW_COORDS.z, PREVIEW_COORDS.w, false, true)
    SetEntityVisible(previewPed, true, false)
    FreezeEntityPosition(previewPed, true)
    SetBlockingOfNonTemporaryEvents(previewPed, true)
    SetPedDefaultComponentVariation(previewPed)

    OpenAppearanceCamera(previewPed)
    cb({ ok = true })
end)

-- Görünüm güncelle (real-time preview)
RegisterNUICallback('updateAppearance', function(data, cb)
    if previewPed and DoesEntityExist(previewPed) then
        applyAppearance(previewPed, data.appearance)
    end

    local result = {}
    if data.queryComponent ~= nil and previewPed then
        local comp = data.queryComponent
        result.maxDrawable = GetNumberOfPedDrawableVariations(previewPed, comp) - 1
        result.maxTexture  = GetNumberOfPedTextureVariations(previewPed, comp, data.currentDrawable or 0) - 1
    end
    if data.queryProp ~= nil and previewPed then
        local prop = data.queryProp
        result.maxPropDrawable = GetNumberOfPedPropDrawableVariations(previewPed, prop) - 1
        result.maxPropTexture  = GetNumberOfPedPropTextureVariations(previewPed, prop, data.currentPropDrawable or 0) - 1
    end

    cb(result)
end)

-- Karakter oluşturma tamamla
RegisterNUICallback('confirmCreate', function(data, cb)
    TriggerServerEvent('project-multichar:server:CreateCharacter', data.memberId, data.slot, data)
    cb({})
end)

-- Karakter sil
RegisterNUICallback('deleteCharacter', function(data, cb)
    TriggerServerEvent('project-multichar:server:DeleteCharacter', data.memberId, data.slot)
    cb({})
end)

-- NUI kapatma (geri git)
RegisterNUICallback('close', function(data, cb)
    cb({})
end)
