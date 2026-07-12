-- x_animations - Client main

local localData = {
    favorites  = {},
    binds      = {},
    walkstyle  = nil,
    expression = nil,
}
local nuiOpen = false

-- ----------------------------------------------------------------
-- Önceden kayıtlı keybind slotları (sabit key listesi)
-- /bindanim komutuyla bu slotlara animasyon atanır.
-- Keymapping bir kez kaydedilir; içerik localData.binds'dan okunur.
-- ----------------------------------------------------------------

local BINDABLE_KEYS = {
    'F5','F6','F7','F8','F9','F10','F11','F12',
    'NUMPAD0','NUMPAD1','NUMPAD2','NUMPAD3','NUMPAD4',
    'NUMPAD5','NUMPAD6','NUMPAD7','NUMPAD8','NUMPAD9',
}

for _, key in ipairs(BINDABLE_KEYS) do
    local k = key
    RegisterCommand('x_anim_bind_' .. k, function()
        local animKey = localData.binds[k]
        if animKey then
            TriggerServerEvent('x_animations:server:play', animKey)
        end
    end, false)
    RegisterKeyMapping('x_anim_bind_' .. k, 'Animasyon Tuşu: ' .. k, 'keyboard', k:lower())
end

-- ----------------------------------------------------------------
-- Veri yükleme (karakterle birlikte server'dan gelir)
-- ----------------------------------------------------------------

RegisterNetEvent('x_animations:client:loadData', function(data)
    localData.favorites  = data.favorites  or {}
    localData.binds      = data.binds      or {}
    localData.walkstyle  = data.walkstyle
    localData.expression = data.expression

    if localData.walkstyle  then ApplyWalkStyle(localData.walkstyle)   end
    if localData.expression then ApplyExpression(localData.expression)  end

    if nuiOpen then SendNUIMessage({ type = 'updateData', data = localData }) end
end)

-- ----------------------------------------------------------------
-- Animasyon oynat / durdur
-- ----------------------------------------------------------------

RegisterNetEvent('x_animations:client:play', function(animKey)
    PlayLocalAnimation(animKey)
end)

RegisterNetEvent('x_animations:client:stop', function()
    StopLocalAnimation()
end)

-- ----------------------------------------------------------------
-- Favori / Bind güncellemeleri
-- ----------------------------------------------------------------

RegisterNetEvent('x_animations:client:favoriteAdded', function(animKey)
    localData.favorites[animKey] = true
    if nuiOpen then SendNUIMessage({ type = 'favoriteAdded', animKey = animKey }) end
end)

RegisterNetEvent('x_animations:client:favoriteRemoved', function(animKey)
    localData.favorites[animKey] = nil
    if nuiOpen then SendNUIMessage({ type = 'favoriteRemoved', animKey = animKey }) end
end)

RegisterNetEvent('x_animations:client:bindSet', function(key, animKey)
    localData.binds[key] = animKey
    if nuiOpen then SendNUIMessage({ type = 'bindSet', key = key, animKey = animKey }) end
end)

RegisterNetEvent('x_animations:client:bindRemoved', function(key)
    localData.binds[key] = nil
    if nuiOpen then SendNUIMessage({ type = 'bindRemoved', key = key }) end
end)

-- ----------------------------------------------------------------
-- Walkstyle / Expression
-- ----------------------------------------------------------------

RegisterNetEvent('x_animations:client:applyWalkstyle', function(styleName)
    localData.walkstyle = styleName
    if styleName then ApplyWalkStyle(styleName) else ResetWalkStyle() end
end)

RegisterNetEvent('x_animations:client:applyExpression', function(exprName)
    localData.expression = exprName
    if exprName then ApplyExpression(exprName) else ResetExpression() end
end)

-- ----------------------------------------------------------------
-- Yakın oyunculara RP metin (broadcast -1, client filtreler)
-- ----------------------------------------------------------------

RegisterNetEvent('x_animations:client:nearbyText', function(serverId, text, kind)
    local player = GetPlayerFromServerId(serverId)
    if player == -1 then return end
    local srcPed = GetPlayerPed(player)
    local myPed  = PlayerPedId()
    if not srcPed or srcPed == 0 or not DoesEntityExist(srcPed) then return end
    local dist = #(GetEntityCoords(srcPed) - GetEntityCoords(myPed))
    if dist > Config.NearbyTextDistance then return end
    local color = (kind == 'me') and { 180, 180, 255 } or { 180, 255, 180 }
    TriggerEvent('chat:addMessage', { color = color, args = { '[RP]', text } })
end)

-- ----------------------------------------------------------------
-- Emote menüsü
-- ----------------------------------------------------------------

local function buildAnimData()
    local animList = {}
    local catSet   = {}
    local cats     = {}
    for key, def in pairs(Animations) do
        animList[key] = {
            label        = def.label,
            category     = def.category,
            description  = def.description or '',
            loop         = def.loop,
            moving       = def.moving,
            upperBody    = def.upperBody,
            requiredItem = def.requiredItem,
        }
        if def.category and not catSet[def.category] then
            catSet[def.category] = true
            cats[#cats + 1]      = def.category
        end
    end
    table.sort(cats)
    return animList, cats
end

local function openMenu()
    if nuiOpen then return end
    nuiOpen = true
    SetNuiFocus(true, true)
    local animList, cats = buildAnimData()
    SendNUIMessage({
        type       = 'openMenu',
        animations = animList,
        categories = cats,
        favorites  = localData.favorites,
        binds      = localData.binds,
    })
end

local function closeMenu()
    if not nuiOpen then return end
    nuiOpen = false
    SetNuiFocus(false, false)
    SendNUIMessage({ type = 'closeMenu' })
end

-- NUI → Lua callback'ler
RegisterNUICallback('playAnim', function(data, cb)
    TriggerServerEvent('x_animations:server:play', data.animKey)
    cb({})
end)

RegisterNUICallback('stopAnim', function(_, cb)
    TriggerServerEvent('x_animations:server:stop')
    cb({})
end)

RegisterNUICallback('toggleFavorite', function(data, cb)
    local key = data.animKey
    if localData.favorites[key] then
        TriggerServerEvent('x_animations:server:removeFavorite', key)
    else
        TriggerServerEvent('x_animations:server:addFavorite', key)
    end
    cb({})
end)

RegisterNUICallback('bindAnim', function(data, cb)
    if data.key and data.animKey then
        TriggerServerEvent('x_animations:server:setBind', data.key, data.animKey)
    end
    cb({})
end)

RegisterNUICallback('closeMenu', function(_, cb)
    closeMenu()
    cb({})
end)

-- Emote menüsü komutları
RegisterCommand('emotes', function()
    openMenu()
end, false)

RegisterCommand('x_anim_menu', function()
    if nuiOpen then closeMenu() else openMenu() end
end, false)

RegisterKeyMapping('x_anim_menu', 'Emote Menüsü Aç/Kapat', 'keyboard', Config.EmoteMenuKey)

-- ----------------------------------------------------------------
-- ESC ile animasyon iptali (NUI kapalıyken)
-- GTA V control 200 = INPUT_FRONTEND_PAUSE (ESC tuşu)
-- ----------------------------------------------------------------
CreateThread(function()
    while true do
        if IsAnimationPlaying() and not nuiOpen then
            -- Pause menüyü engelle ve ESC'yi yakala
            DisableControlAction(0, 199, true)
            DisableControlAction(0, 200, true)
            if IsDisabledControlJustReleased(0, 200) or
               IsDisabledControlJustReleased(0, 199) then
                TriggerServerEvent('x_animations:server:stop')
                StopLocalAnimation()
            end
            Wait(0)
        else
            Wait(100)
        end
    end
end)

-- ----------------------------------------------------------------
-- Client Exports
-- ----------------------------------------------------------------

exports('PlayLocalAnimation',   PlayLocalAnimation)
exports('StopLocalAnimation',   StopLocalAnimation)
exports('AttachAnimationProps', AttachAnimationProps)
exports('ClearAnimationProps',  ClearAnimationProps)
exports('ApplyWalkstyle',       ApplyWalkStyle)
exports('ApplyExpression',      ApplyExpression)