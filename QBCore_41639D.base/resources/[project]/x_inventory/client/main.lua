-- ════════════════════════════════════════════════════════════════════════
-- x_inventory/client/main.lua
-- NUI açma/kapatma + keybind + server event köprüleri.
-- Client SADECE görsel/istek; hiçbir yetki/yerleşim kararı vermez.
-- ════════════════════════════════════════════════════════════════════════

local isOpen = false

-- spawn olunca server'a haber ver (karakter inventory garanti)
CreateThread(function()
    while not NetworkIsPlayerActive(PlayerId()) do Wait(250) end
    Wait(2000)
    TriggerServerEvent('x_inventory:server:playerReady')
end)

-- Equip slot defs + naked değerleri (worn hesaplaması için)
local lastDefs, lastNaked = nil, nil

-- Ped'in mevcut kıyafetinden "worn" durumunu çıkar: { slotId = {worn, kind, gta, drawable} }
local function computeWorn(defs, naked)
    local ped = PlayerPedId()
    local worn = {}
    for _, d in ipairs(defs or {}) do
        if d.kind == 'component' then
            local cur = GetPedDrawableVariation(ped, d.gta)
            local nk = naked and naked[d.gta]
            worn[d.id] = { worn = (nk == nil) and (cur ~= 0) or (cur ~= nk),
                           kind = 'component', gta = d.gta, drawable = cur, naked = nk }
        elseif d.kind == 'prop' then
            local idx = GetPedPropIndex(ped, d.gta)
            worn[d.id] = { worn = (idx ~= -1), kind = 'prop', gta = d.gta, drawable = idx }
        end
    end
    return worn
end

-- Server inventory açtırıyor
RegisterNetEvent('x_inventory:client:open', function(data)
    isOpen = true
    lastDefs, lastNaked = data.equipDefs, data.naked
    SetNuiFocus(true, true)
    SendNUIMessage({ action = 'open', data = data, worn = computeWorn(lastDefs, lastNaked) })
end)

-- NUI: bir base-kıyafet slotunu TOGGLE et. İlk tık çıkarır (eski değeri saklar),
-- ikinci tık geri giydirir. (Envantere equip edilmiş itemlar ayrı; onlar unequip.)
local stripped = {}  -- [slotId] = saklanan eski değer
RegisterNUICallback('toggleSlot', function(d, cb)
    local ped = PlayerPedId()
    local gta = math.floor(d.gta)
    if d.kind == 'component' then
        if stripped[d.slot] then
            local s = stripped[d.slot]
            SetPedComponentVariation(ped, gta, s.d, s.t, s.p)
            stripped[d.slot] = nil
        else
            stripped[d.slot] = { d = GetPedDrawableVariation(ped, gta),
                                 t = GetPedTextureVariation(ped, gta),
                                 p = GetPedPaletteVariation(ped, gta) }
            SetPedComponentVariation(ped, gta, math.floor(d.naked or 0), 0, 0)
        end
    else -- prop
        if stripped[d.slot] then
            local s = stripped[d.slot]
            SetPedPropIndex(ped, gta, s.d, s.t, true)
            stripped[d.slot] = nil
        else
            stripped[d.slot] = { d = GetPedPropIndex(ped, gta), t = GetPedPropTextureIndex(ped, gta) }
            ClearPedProp(ped, gta)
        end
    end
    SendNUIMessage({ action = 'worn', data = computeWorn(lastDefs, lastNaked) })
    cb('ok')
end)

-- İşlem sonrası tazeleme
RegisterNetEvent('x_inventory:client:refresh', function(data)
    SendNUIMessage({ action = 'refresh', data = data })
end)

-- İşlem sonucu (başarı/ret) — UI gerekirse geri alma yapar
RegisterNetEvent('x_inventory:client:actionResult', function(data)
    SendNUIMessage({ action = 'result', data = data })
end)

-- Equipment panel + backpack tazele (NUI)
RegisterNetEvent('x_inventory:client:refreshEquipment', function(data)
    SendNUIMessage({ action = 'refreshEquipment', data = data })
end)

-- ── Kıyafet/aksesuarı ped'e uygula ───────────────────────────────────────
-- Equip edilen component/prop uygulanır; unequip'te ÖNCEKİ değere geri dönülür
-- (multichar appearance'ı bozulmaz).
local savedComp, savedProp = {}, {}
local appliedComp, appliedProp = {}, {}

RegisterNetEvent('x_inventory:client:updateEquipment', function(list)
    local ped = PlayerPedId()
    for _, e in ipairs(list or {}) do
        if e.kind == 'component' then
            local cid = e.gta
            if e.equipped and e.metadata then
                if not appliedComp[cid] then
                    savedComp[cid] = {
                        d = GetPedDrawableVariation(ped, cid),
                        t = GetPedTextureVariation(ped, cid),
                        p = GetPedPaletteVariation(ped, cid),
                    }
                end
                SetPedComponentVariation(ped, cid,
                    math.floor(e.metadata.drawableId or 0),
                    math.floor(e.metadata.textureId or 0),
                    math.floor(e.metadata.paletteId or 0))
                appliedComp[cid] = true
            elseif appliedComp[cid] then
                local s = savedComp[cid]
                if s then SetPedComponentVariation(ped, cid, s.d, s.t, s.p) end
                appliedComp[cid] = nil
            end
        elseif e.kind == 'prop' then
            local pid = e.gta
            if e.equipped and e.metadata then
                SetPedPropIndex(ped, pid,
                    math.floor(e.metadata.drawableId or 0),
                    math.floor(e.metadata.textureId or 0), true)
                appliedProp[pid] = true
            elseif appliedProp[pid] then
                ClearPedProp(ped, pid)
                appliedProp[pid] = nil
            end
        end
    end
    if isOpen and lastDefs then
        SendNUIMessage({ action = 'worn', data = computeWorn(lastDefs, lastNaked) })
    end
end)

RegisterNetEvent('x_inventory:client:dropCreated', function(invId, x, y, z)
    -- İstenirse yere marker konabilir; şimdilik sade.
end)

-- Keybind: I ile inventory aç
RegisterCommand('+openinv', function()
    if isOpen then return end
    TriggerServerEvent('x_inventory:server:requestOpenInventory')
end, false)
RegisterKeyMapping('+openinv', 'Envanteri Aç', 'keyboard', 'I')

-- NUI kapatma
RegisterNUICallback('close', function(_, cb)
    isOpen = false
    SetNuiFocus(false, false)
    cb('ok')
end)

function IsInventoryOpen() return isOpen end
