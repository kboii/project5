-- x_position - Server main
-- Character switch detection, restart re-apply, disconnect/resource-stop flows,
-- client report intake, and the public export surface.

-- [source] = os.time() of last accepted client report (rate limit / anti-spam)
lastClientReport = {}
-- lastClientPosition[source] is declared in server/position.lua (consulted
-- only when server-side ped resolution fails).

-- ── Character switch detection ──────────────────────────────────────────────
-- QBCore:Server:PlayerLoaded fires on first login AND on an in-session
-- character switch (multichar re-runs QBCore.Player.Login for the same
-- source). We diff against our own cache rather than QBCore's player object
-- so this works regardless of handler registration order.

AddEventHandler('QBCore:Server:PlayerLoaded', function(player)
    local src       = player.PlayerData.source
    local newCharId = player.PlayerData.citizenid
    if not newCharId then return end

    local existing = PositionCache[src]
    if existing and existing.characterId and existing.characterId ~= newCharId then
        local oldCharId = existing.characterId
        SaveCharacterPosition(oldCharId, {
            coords          = existing.coords,
            heading         = existing.heading,
            dimension       = existing.dimension,
            interiorId      = existing.interiorId,
            lastVehicleId   = existing.lastVehicleId,
            lastVehicleSeat = existing.lastVehicleSeat,
            isDead          = existing.isDead,
        }, 'character_switch')

        LogPositionAction({
            action       = 'position_saved',
            targetCharId = oldCharId,
            reason       = 'character_switch',
        })

        PositionCache[src] = nil
    end

    -- Restore burada TETİKLENMEZ: hangi spawn noktasının kullanılacağı artık
    -- tamamen kullanıcının seçimi. project-spawn ekranında "Son Konum" dışındaki
    -- bir nokta seçilirse x_position'ın buna karışmaması gerekir — bkz.
    -- requestApplyPosition (sadece "Son Konum" seçilince tetiklenir) ve
    -- startTracking (diğer 3 sabit nokta seçilince tetiklenir) aşağıda.
end)

-- ── Client'ın restore isteği ("Son Konum" seçildi) ───────────────────────────
-- SADECE project-spawn ekranında kullanıcı "Son Konum" kartına bastığında
-- tetiklenir. SQL'deki kayıtlı pozisyonu yükler ve oraya ışınlar.

RegisterNetEvent('x_position:server:requestApplyPosition', function()
    local src = source
    if not IsPlayerLoaded(src) then return end
    ApplyLastPosition(src)
end)

-- ── Takibi başlat (sabit bir spawn noktası seçildi) ──────────────────────────
-- Kullanıcı 3 sabit noktadan birini seçtiğinde tetiklenir. SQL'den hiçbir şey
-- yüklemez/ışınlamaz — sadece o andan itibaren pozisyonun takip/kayıt
-- edilmesini sağlar (aksi halde o oturum boyunca hiç kaydedilmez).

RegisterNetEvent('x_position:server:startTracking', function()
    local src = source
    if not IsPlayerLoaded(src) then return end
    StartTrackingPosition(src)
end)

-- ── Resource restart re-sync ─────────────────────────────────────────────────
-- x_position restart olduğunda online oyuncuların cache'i kaybolur. Burada
-- ApplyLastPosition DEĞİL StartTrackingPosition kullanılır: amaç oyuncuları
-- SQL'deki eski kayda geri ışınlamak değil, zaten bulundukları (oturum
-- içinde hareket etmiş olabilecekleri) konumdan takibi yeniden kurmaktır.

AddEventHandler('onResourceStart', function(resource)
    if resource ~= GetCurrentResourceName() then return end

    SetTimeout(2000, function()
        local ok, QBCore = pcall(function() return exports['qb-core']:GetCoreObject() end)
        if not ok or not QBCore then return end

        for _, playerId in pairs(QBCore.Functions.GetPlayers()) do
            local src = tonumber(playerId)
            if IsPlayerLoaded(src) then
                StartTrackingPosition(src)
            end
        end
    end)
end)

-- ── Resource stop: herkesi flush et ──────────────────────────────────────────

AddEventHandler('onResourceStop', function(resource)
    if resource ~= GetCurrentResourceName() then return end
    if not Config.SaveOnResourceStop then return end

    local count = ForceFlushAllPositions('resource_stop')
    print(('[x_position] Resource durduruluyor: %d karakterin pozisyonu kaydedildi.'):format(count))
end)

-- ── Disconnect ────────────────────────────────────────────────────────────────

AddEventHandler('playerDropped', function()
    local src = source
    lastClientReport[src] = nil

    if not Config.SaveOnPlayerDropped then
        lastClientPosition[src] = nil
        PositionCache[src] = nil
        return
    end

    local cache  = PositionCache[src]
    local charId = cache and cache.characterId or GetCharacterId(src)

    if charId then
        -- Önce CANLI konumu yakalamayı dene (ped bu noktada genelde hâlâ
        -- resolve edilebilir) — SADECE bu başarısız olursa cache'e düş.
        -- Önceki davranış HER ZAMAN cache'e güveniyordu; CanSavePosition
        -- (IsPlayerInCharacterSelect/IsPlayerSpectating/vb.) periyodik
        -- check'i birkaç tick üst üste atlarsa cache dakikalarca bayatlayabilir
        -- ve disconnect'te tam da o bayat konum kaydedilirdi.
        local positionData = captureServerPosition(src)
        if not positionData and cache then
            positionData = {
                coords          = cache.coords,
                heading         = cache.heading,
                dimension       = cache.dimension,
                interiorId      = cache.interiorId,
                lastVehicleId   = cache.lastVehicleId,
                lastVehicleSeat = cache.lastVehicleSeat,
                isDead          = cache.isDead,
            }
        end

        if positionData and IsValidPosition(positionData.coords) then
            SaveCharacterPosition(charId, positionData, 'disconnect', function(ok)
                if ok then
                    LogPositionAction({ action = 'disconnect_save', targetCharId = charId, reason = 'disconnect' })
                end
            end)
        end
    end

    lastClientPosition[src] = nil
    PositionCache[src] = nil
end)

-- ── Client raporu (non-authoritative, rate-limited) ─────────────────────────
-- Client kendi pozisyon kaydı oluşturamaz ve hiçbir kontrolü tetiklemez —
-- sadece lastClientPosition'ı günceller. Server kendi sweep'inde her zaman
-- kendi GetEntityCoords okumasını esas alır; bu değer sadece server-side ped
-- çözülemediğinde (captureServerPosition içinde) fallback olarak okunur.

RegisterNetEvent('x_position:server:reportPosition', function(clientData)
    local src = source
    if not IsPlayerLoaded(src) then return end

    local now = os.time()
    if lastClientReport[src] and (now - lastClientReport[src]) < Config.ClientReportMinInterval then
        LogPositionAction({
            action       = 'exploit_attempt',
            actorLicense = GetPlayerLicense(src),
            actorCharId  = GetCharacterId(src),
            actorName    = GetCharacterName(src),
            reason       = 'report_rate_limit',
        })
        return
    end

    if type(clientData) ~= 'table'
    or type(clientData.x) ~= 'number' or type(clientData.y) ~= 'number' or type(clientData.z) ~= 'number' then
        LogPositionAction({
            action       = 'exploit_attempt',
            actorLicense = GetPlayerLicense(src),
            actorCharId  = GetCharacterId(src),
            actorName    = GetCharacterName(src),
            reason       = 'bad_report_payload',
        })
        return
    end

    lastClientReport[src] = now
    lastClientPosition[src] = {
        coords  = { x = clientData.x, y = clientData.y, z = clientData.z },
        heading = clientData.heading,
    }
end)

-- ── Exportlar ─────────────────────────────────────────────────────────────────

exports('SavePosition',            SavePosition)
exports('SaveCharacterPosition',   SaveCharacterPosition)
exports('LoadCharacterPosition',   LoadCharacterPosition)
exports('ApplyLastPosition',       ApplyLastPosition)
exports('StartTrackingPosition',   StartTrackingPosition)
exports('GetCachedPosition',       GetCachedPosition)
exports('GetLastSavedPosition',    GetLastSavedPosition)
exports('ResetCharacterPosition',  ResetCharacterPosition)
exports('ForceFlushAllPositions',  ForceFlushAllPositions)
