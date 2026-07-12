-- x_nametag - Server main
-- Boot hook'ları, tam-senkron (fullSync) isteği, admin komutları.
-- Senkron deseni x_business/x_property/x_dealership ile aynı: broadcast
-- (updatePlayer/clearPlayer) + hedefe özel tam anlık görüntü (fullSync).

-- ── Karakter yüklendiğinde ─────────────────────────────────────────────────────
-- QBCore'un standart event'i (x_economy/x_clothing'in de zaten dinlediği) —
-- Login sonrası (multichar seçiminden hemen sonra) ateşlenir.
AddEventHandler('QBCore:Server:PlayerLoaded', function(player)
    local src = player and player.PlayerData and player.PlayerData.source
    if not src then return end
    -- Hafif bir gecikme: x_police/x_faction'ın kendi PlayerLoaded işleyicileri
    -- de aynı tick'te çalışıyor olabilir, bir sonraki tick'te okumak daha güvenli.
    SetTimeout(500, function()
        ResolveAndBroadcast(src, true)
    end)
end)

-- Resource yeniden başlarsa (oyun ortasında) o an online olan herkesi baştan
-- çözüp yayınla — restart sonrası eski/eksik data kalmaz.
AddEventHandler('onResourceStart', function(resourceName)
    if resourceName ~= GetCurrentResourceName() then return end
    SetTimeout(1000, function()
        RefreshAllNametags()
    end)
end)

-- ── Client'ın ilk katılımda istediği tam anlık görüntü ────────────────────────
local lastSyncRequestAt = {}

RegisterNetEvent('x_nametag:server:requestSync', function(...)
    local src = source
    local extraArgs = { ... }
    if #extraArgs > 0 then
        -- Gerçek client hiçbir zaman parametre göndermez — bu, event'i elle
        -- (değiştirilmiş bir client'tan) tetiklemeye çalışmanın işareti.
        NametagLogs.Suspicious(src, 'unexpected_requestSync_args', { argCount = #extraArgs })
        return
    end

    local now = GetGameTimer()
    if lastSyncRequestAt[src] and (now - lastSyncRequestAt[src]) < Config.RequestSyncMinIntervalMs then
        return -- sessizce düşür, spam log gerekmez (bkz. proje konvansiyonu)
    end
    lastSyncRequestAt[src] = now

    local snapshot = {}
    for _, data in pairs(NametagCache) do
        snapshot[#snapshot + 1] = data
    end

    -- Admin-tüm-nametag-görsün ayrıcalığı yalnız BU client'ın kendi render
    -- kararını etkiler (başkalarının ekranında değişiklik yapmaz) — bu yüzden
    -- source-özel bir bayrak olarak fullSync ile birlikte gönderiliyor.
    local isAdminViewer = Config.AdminSeeAllNametags and Bridge.GetAdminLevel(src) > 0

    TriggerClientEvent('x_nametag:client:fullSync', src, snapshot, isAdminViewer)
end)

AddEventHandler('playerDropped', function()
    lastSyncRequestAt[source] = nil
end)

-- ── Admin komutları ────────────────────────────────────────────────────────────

RegisterCommand('nametagdebug', function(source, args)
    if source == 0 then return end -- konsoldan değil, oyuncudan çalıştırılmalı
    if not Bridge.HasAdminPermission(source, 'nametagdebug') then
        exports['x_core']:SendChatMessage(source, 'error', 'Bu komutu kullanma yetkin yok.', '[Nametag]')
        return
    end

    local targetId = tonumber(args[1])
    if not targetId then
        exports['x_core']:SendChatMessage(source, 'error', 'Kullanım: /nametagdebug [id]', '[Nametag]')
        return
    end

    local data = NametagCache[targetId]
    if not data then
        exports['x_core']:SendChatMessage(source, 'error', ('#%d için veri bulunamadı (yüklü değil olabilir).'):format(targetId), '[Nametag]')
        return
    end

    exports['x_core']:SendChatMessage(source, 'info', ('#%d: %s | polis=%s (nöbet=%s) rütbe=%s süpervizör=%s maskeli=%s'):format(
        targetId, data.name, tostring(data.isPolice), tostring(data.onDuty),
        tostring(data.rankLabel), tostring(data.isSupervisor), tostring(data.isMasked)
    ), '[Nametag]')

    NametagLogs.Admin(source, 'debug_inspect', { targetSource = targetId })
end, false)

RegisterCommand('nametagrefreshall', function(source)
    if source == 0 then return end
    if not Bridge.HasAdminPermission(source, 'nametagdebug') then
        exports['x_core']:SendChatMessage(source, 'error', 'Bu komutu kullanma yetkin yok.', '[Nametag]')
        return
    end
    RefreshAllNametags()
    exports['x_core']:SendChatMessage(source, 'success', 'Tüm nametag verileri yeniden çözüldü.', '[Nametag]')
    NametagLogs.Admin(source, 'refresh_all', {})
end, false)
