-- ════════════════════════════════════════════════════════════════════════
-- x_police - Client dispatch: görevdeki polis blip'leri (roster yayını) +
-- çağrı blip'leri (911/panik/destek, süreli). Yalnız görevdeyken çizilir;
-- görev bitince hepsi temizlenir.
-- ════════════════════════════════════════════════════════════════════════

local officerBlips = {}   -- [serverId] = blipHandle
local callBlips    = {}   -- [callId]  = { blip, removeAt }

local function clearOfficerBlips()
    for _, blip in pairs(officerBlips) do RemoveBlip(blip) end
    officerBlips = {}
end

local function clearCallBlips()
    for _, entry in pairs(callBlips) do RemoveBlip(entry.blip) end
    callBlips = {}
end

-- ── Roster (memur blip'leri) ─────────────────────────────────────────────────

RegisterNetEvent('x_police:client:rosterUpdate', function(units)
    if not OnDutyState then return end

    local myServerId = GetPlayerServerId(PlayerId())
    local present = {}

    for _, u in ipairs(units or {}) do
        if u.serverId ~= myServerId then
            present[u.serverId] = true
            local blip = officerBlips[u.serverId]
            if not blip or not DoesBlipExist(blip) then
                blip = AddBlipForCoord(u.x, u.y, u.z)
                SetBlipSprite(blip, Config.Duty.Blip.Sprite)
                SetBlipColour(blip, Config.Duty.Blip.Color)
                SetBlipScale(blip, Config.Duty.Blip.Scale)
                SetBlipAsShortRange(blip, false)
                officerBlips[u.serverId] = blip
            end
            SetBlipCoords(blip, u.x, u.y, u.z)
            BeginTextCommandSetBlipName('STRING')
            AddTextComponentSubstringPlayerName(('%s · %s'):format(u.callsign or '?', u.name or ''))
            EndTextCommandSetBlipName(blip)
        end
    end

    for serverId, blip in pairs(officerBlips) do
        if not present[serverId] then
            RemoveBlip(blip)
            officerBlips[serverId] = nil
        end
    end
end)

-- ── Çağrı blip'leri ──────────────────────────────────────────────────────────

local CALL_SPRITES = {
    ['911']  = { sprite = 280, color = 3 },   -- mavi
    backup   = { sprite = 161, color = 5 },   -- sarı
    panic    = { sprite = 161, color = 1 },   -- kırmızı
}

RegisterNetEvent('x_police:client:dispatchCall', function(call)
    if not OnDutyState then return end

    local style = CALL_SPRITES[call.callType] or CALL_SPRITES['911']
    local blip = AddBlipForCoord(call.x, call.y, call.z)
    SetBlipSprite(blip, style.sprite)
    SetBlipColour(blip, style.color)
    SetBlipScale(blip, 1.1)
    SetBlipAsShortRange(blip, false)
    if call.callType == 'panic' then SetBlipFlashes(blip, true) end
    BeginTextCommandSetBlipName('STRING')
    AddTextComponentSubstringPlayerName(('#%d %s'):format(call.id, call.label or 'Çağrı'))
    EndTextCommandSetBlipName(blip)

    -- Aynı çağrının eski blip'i varsa değiştir
    if callBlips[call.id] then RemoveBlip(callBlips[call.id].blip) end
    callBlips[call.id] = { blip = blip, removeAt = GetGameTimer() + (call.blipSeconds or 300) * 1000 }

    pcall(function()
        exports['x_notify']:Notify(
            ('%s — %s%s'):format(call.label or 'Çağrı', call.callerName or '?',
                call.message and (': ' .. call.message) or ''),
            call.callType == 'panic' and 'error' or 'warning', 8000)
    end)
end)

-- Süresi dolan çağrı blip'lerini temizle
CreateThread(function()
    while true do
        Wait(5000)
        if next(callBlips) ~= nil then
            local now = GetGameTimer()
            for callId, entry in pairs(callBlips) do
                if now >= entry.removeAt or not DoesBlipExist(entry.blip) then
                    RemoveBlip(entry.blip)
                    callBlips[callId] = nil
                end
            end
        end
    end
end)

-- ── Görev bitişinde temizlik ─────────────────────────────────────────────────

RegisterNetEvent('x_police:client:dutyState', function(isOnDuty)
    if not isOnDuty then
        clearOfficerBlips()
        clearCallBlips()
    end
end)

AddEventHandler('onResourceStop', function(res)
    if res ~= GetCurrentResourceName() then return end
    clearOfficerBlips()
    clearCallBlips()
end)
