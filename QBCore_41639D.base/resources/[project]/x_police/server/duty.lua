-- ════════════════════════════════════════════════════════════════════════
-- x_police - Görev (duty) durumu
-- On-duty durumu SERVER-side, in-memory tutulur (kısa ömürlü durum); her
-- oturum police_duty_log'a yazılır (kalıcı mesai kaydı). Roster + koordinat
-- yayını yalnız görevdeki polislere gider (harita blip'leri + MDT birim
-- listesi). Disconnect görevden düşürür ve logu kapatır — kayıp mesai yok.
-- ════════════════════════════════════════════════════════════════════════

Duty = {
    onDuty = {},   -- [source] = { charId, name, callsign, callsignType, partnerName,
                   --              factionId, factionLabel, grade, rankLabel, isSupervisor,
                   --              startedAt(os.time), logId }
}

local CallsignTypesByKey = {}
for _, def in ipairs(Config.Duty.CallsignTypes) do
    CallsignTypesByKey[def.key] = def
end

-- [charId] = typeKey — aynı oturumda tekrar /gorev [argümansız] yazınca
-- son kullanılan TİPİ hatırlar (numara her seferinde o anki boşluğa göre
-- yeniden hesaplanır — sabit tutulmaz).
local lastCallsigns = {}

-- 'x-ray' / 'x ray' / 'X-RAY' hepsi 'xray' anahtarına eşlenir.
local function normalizeCallsignType(raw)
    return tostring(raw or ''):lower():gsub('[%s%-]+', '')
end

-- Bu tip için o anda görevde OLMAYAN en küçük numarayı bulur (1'den başlar).
-- Biri görevi bırakınca numarası anında serbest kalır — bir sonraki /gorev
-- (aynı tip) o boşluğu otomatik doldurur.
local function findAvailableNumber(typeLabel)
    local used = {}
    for _, d in pairs(Duty.onDuty) do
        if d.callsignType == typeLabel then
            local n = tonumber(d.callsign:match('%-(%d+)$'))
            if n then used[n] = true end
        end
    end
    for n = 1, Config.Duty.CallsignNumberMax do
        if not used[n] then return n end
    end
    return nil
end

function Duty.IsOnDuty(source)
    return Duty.onDuty[source]
end

function Duty.CountOnDuty()
    local n = 0
    for _ in pairs(Duty.onDuty) do n = n + 1 end
    return n
end

-- MDT / dispatch için birim listesi
function Duty.GetRoster()
    local roster = {}
    for src, d in pairs(Duty.onDuty) do
        roster[#roster + 1] = {
            serverId    = src,
            name        = d.name,
            callsign    = d.callsign,
            rankLabel   = d.rankLabel,
            grade       = d.grade,
            partnerName = d.partnerName,
        }
    end
    table.sort(roster, function(a, b) return a.grade > b.grade end)
    return roster
end

-- Tüm görevdeki polislere event yayını
function Duty.BroadcastToOnDuty(eventName, ...)
    for src in pairs(Duty.onDuty) do
        TriggerClientEvent(eventName, src, ...)
    end
end

-- ── Görev başlat / bitir ─────────────────────────────────────────────────────

-- typeArg: birim tipi (adam/lincoln/mary/.../xray/zebra, "x-ray" da kabul).
-- partnerArg: opsiyonel, çevrimiçi bir oyuncunun sunucu ID'si — yalnız
-- GÖRÜNTÜ amaçlı (partner otomatik göreve alınmaz, kendi çağrı kodunu
-- kendi girmelidir). Birim NUMARASI kullanıcıdan alınmaz — o anki boşluğa
-- göre (o tipte kullanılmayan en küçük sayı) OTOMATİK atanır.
function Duty.Start(source, typeArg, partnerArg)
    if Duty.onDuty[source] then
        return false, 'Zaten görevdesin.'
    end

    local charId = Bridge.GetCharacterId(source)
    if not charId then return false, 'Aktif karakterin yok.' end

    local standing = Bridge.GetPoliceStanding(charId)
    if not standing then
        return false, 'Polis biriminde değilsin.'
    end

    -- Argüman verilmediyse son kullanılan tipi tekrar dene.
    local typeKey = typeArg
    if not typeKey or tostring(typeKey) == '' then
        typeKey = lastCallsigns[charId]
    end

    local normKey = normalizeCallsignType(typeKey)
    local typeDef = CallsignTypesByKey[normKey]
    if not typeDef then
        return false, 'Geçersiz birim tipi. Kullanım: /gorev [tip] [varsa partner ID] — tipler için /gorevtipleri (örn: /gorev adam)'
    end

    local number = findAvailableNumber(typeDef.label)
    if not number then
        return false, ('%s biriminde boş numara kalmadı.'):format(typeDef.label)
    end
    local callsign = ('%s-%d'):format(typeDef.label:upper(), number)

    -- Partner (opsiyonel) — yalnız görüntü, doğrulanmış çevrimiçi oyuncu olmalı.
    local partnerName = nil
    if partnerArg and tostring(partnerArg) ~= '' then
        local partnerSrc = tonumber(partnerArg)
        if not partnerSrc then
            return false, 'Partner ID sayısal olmalı.'
        end
        if partnerSrc == source then
            return false, 'Kendini partner olarak gösteremezsin.'
        end
        if not GetPlayerName(partnerSrc) then
            return false, 'Partner çevrimiçi değil.'
        end
        partnerName = Bridge.GetCharacterName(partnerSrc)
    end

    lastCallsigns[charId] = normKey

    local name = Bridge.GetCharacterName(source)
    local entry = {
        charId       = charId,
        name         = name,
        callsign     = callsign,
        callsignType = typeDef.label,
        partnerName  = partnerName,
        factionId    = standing.factionId,
        factionLabel = standing.factionLabel,
        grade        = standing.grade,
        rankLabel    = standing.rankLabel,
        isSupervisor = standing.isSupervisor,
        startedAt    = os.time(),
        logId        = nil,
    }
    Duty.onDuty[source] = entry

    MySQL.insert(
        [[INSERT INTO police_duty_log (character_id, character_name, callsign, faction_id, started_at)
          VALUES (?,?,?,?, NOW())]],
        { charId, name, callsign, standing.factionId },
        function(insertId)
            if Duty.onDuty[source] == entry then entry.logId = insertId end
        end
    )

    PoliceLogs.Log({
        logType = 'duty', action = 'duty_start',
        actorCharId = charId, actorName = name,
        details = { callsign = callsign, faction = standing.factionLabel, rank = standing.rankLabel, partner = partnerName },
    })

    TriggerClientEvent('x_police:client:dutyState', source, true, {
        callsign = callsign, rankLabel = standing.rankLabel,
        factionLabel = standing.factionLabel, isSupervisor = standing.isSupervisor,
        partnerName = partnerName,
    })

    -- Nametag'in polis rengi/rütbesi anlık güncellensin (x_nametag opsiyonel
    -- bağımlılık — kurulu değilse/kapalıysa sessizce yutulur).
    pcall(function() exports['x_nametag']:RefreshPlayerNametag(source) end)

    return true, ('Göreve başladın. Birim: %s · Çağrı kodu: %s%s'):format(
        standing.factionLabel, callsign, partnerName and (' · Partner: ' .. partnerName) or '')
end

function Duty.End(source, endReason)
    local d = Duty.onDuty[source]
    if not d then return false, 'Zaten görevde değilsin.' end
    Duty.onDuty[source] = nil

    local minutes = math.floor((os.time() - d.startedAt) / 60)
    if d.logId then
        MySQL.update(
            'UPDATE police_duty_log SET ended_at = NOW(), minutes = ?, end_reason = ? WHERE id = ?',
            { minutes, endReason or 'manual', d.logId })
    end

    PoliceLogs.Log({
        logType = 'duty', action = 'duty_end',
        actorCharId = d.charId, actorName = d.name,
        details = { callsign = d.callsign, minutes = minutes, reason = endReason or 'manual' },
    })

    -- Oyuncu hâlâ bağlıysa client durumunu temizle
    if endReason ~= 'disconnect' then
        TriggerClientEvent('x_police:client:dutyState', source, false, nil)
    end

    -- Nametag: nöbet bitince polis rengi/rütbesi de (Config.PoliceOnlyOnDuty
    -- açıksa) hemen kaybolsun. Disconnect'te zaten x_nametag kendi
    -- playerDropped temizliğini yapıyor, ekstra çağrıya gerek yok ama
    -- zararsız (pcall'lu, kısa devre).
    pcall(function() exports['x_nametag']:RefreshPlayerNametag(source) end)

    return true, ('Görevi bıraktın. Mesai: %d dk.'):format(minutes)
end

function Duty.Toggle(source, typeArg, partnerArg)
    if Duty.onDuty[source] then
        return Duty.End(source, 'manual')
    end
    return Duty.Start(source, typeArg, partnerArg)
end

-- ── Roster + koordinat yayını (yalnız görevde biri varken çalışır) ───────────

CreateThread(function()
    while true do
        Wait(Config.Duty.Blip.UpdateIntervalMs)
        if next(Duty.onDuty) ~= nil then
            local units = {}
            for src, d in pairs(Duty.onDuty) do
                local ped = GetPlayerPed(src)
                if ped and ped ~= 0 then
                    local c = GetEntityCoords(ped)
                    units[#units + 1] = {
                        serverId = src, callsign = d.callsign, name = d.name,
                        x = c.x, y = c.y, z = c.z,
                    }
                end
            end
            Duty.BroadcastToOnDuty('x_police:client:rosterUpdate', units)
        end
    end
end)

-- ── Disconnect / resource stop ───────────────────────────────────────────────

AddEventHandler('playerDropped', function()
    local src = source
    if Duty.onDuty[src] then
        Duty.End(src, 'disconnect')
    end
end)

AddEventHandler('onResourceStop', function(res)
    if res ~= GetCurrentResourceName() then return end
    for src in pairs(Duty.onDuty) do
        Duty.End(src, 'resource_stop')
    end
end)
