-- ════════════════════════════════════════════════════════════════════════
-- x_police - Saha uygulamaları: kelepçe / yakalama / araca koyma / üst arama /
-- para cezası / tutuklama + hapis / salıverme.
--
-- Güvenlik modeli:
--  · Her aksiyon SERVER'da doğrulanır: görev durumu + hedef mesafesi
--    (GetEntityCoords sunucudan okunur — client mesafesine güvenilmez).
--  · Tutuklamada para/hapis değerleri YALNIZ PenalCodeByCode'dan gelir;
--    NUI/komut yalnız suç KODU gönderir.
--  · Hapis DB-persist'tir (police_jail): disconnect → reconnect'te devam.
--  · Ceza parası x_economy ledger'ından reason'lı düşülür (izli), kasaya girmez.
-- ════════════════════════════════════════════════════════════════════════

Enf = {
    cuffed   = {},   -- [targetSrc] = { byName, at }
    escorted = {},   -- [targetSrc] = officerSrc
}

-- ── Yardımcılar ──────────────────────────────────────────────────────────────

local function distanceBetween(srcA, srcB)
    local pedA, pedB = GetPlayerPed(srcA), GetPlayerPed(srcB)
    if not pedA or pedA == 0 or not pedB or pedB == 0 then return math.huge end
    return #(GetEntityCoords(pedA) - GetEntityCoords(pedB))
end

-- Hedef doğrulaması: geçerli oyuncu + mesafe. Dönüş: ok, errMsg
local function validateTarget(officerSrc, targetSrc)
    targetSrc = tonumber(targetSrc)
    if not targetSrc or targetSrc == officerSrc then return nil, 'Geçersiz hedef.' end
    if not GetPlayerName(targetSrc) then return nil, 'Oyuncu bulunamadı.' end
    if distanceBetween(officerSrc, targetSrc) > Config.Enforcement.MaxTargetDistance then
        return nil, 'Hedef çok uzakta.'
    end
    return targetSrc
end

-- Para tahsili: önce banka, yetmezse nakit, o da yetmezse tahsil edilmedi.
-- Kısmi tahsil YAPILMAZ (geri alınabilirlik basitliği). Dönüş: paidBool, methodOrNil
local function collectFine(charId, amount, reason, metadata)
    if amount <= 0 then return true, nil end
    if Bridge.GetBalance(charId, 'bank') >= amount then
        local ok = Bridge.RemoveMoney(charId, 'bank', amount, reason, metadata)
        if ok then return true, 'bank' end
    end
    if Bridge.GetBalance(charId, 'cash') >= amount then
        local ok = Bridge.RemoveMoney(charId, 'cash', amount, reason, metadata)
        if ok then return true, 'cash' end
    end
    return false, nil
end

-- Sabıka kaydı ekleme (fine/arrest/warning ortak)
local function insertRecord(officer, targetCharId, targetName, recordType, charges, totalFine, finePaid, jailMinutes, notes)
    local chargesJson = nil
    if charges and #charges > 0 then
        local ok, encoded = pcall(json.encode, charges)
        chargesJson = ok and encoded or nil
    end
    return MySQL.insert.await(
        [[INSERT INTO police_records
          (character_id, character_name, record_type, charges, total_fine, fine_paid,
           total_jail_minutes, notes, officer_char_id, officer_name)
          VALUES (?,?,?,?,?,?,?,?,?,?)]],
        { targetCharId, targetName, recordType, chargesJson, totalFine or 0,
          finePaid and 1 or 0, jailMinutes or 0, notes, officer.charId, officer.name })
end

-- ── Kelepçe / yakalama / araca koyma ─────────────────────────────────────────

function Enf.Cuff(officerSrc, officer, targetId)
    local targetSrc, err = validateTarget(officerSrc, targetId)
    if not targetSrc then return false, err end
    if Enf.cuffed[targetSrc] then return false, 'Hedef zaten kelepçeli.' end

    Enf.cuffed[targetSrc] = { byName = officer.name, at = os.time() }
    TriggerClientEvent('x_police:client:setCuffed', targetSrc, true)
    Bridge.Notify(targetSrc, ('%s (%s) seni kelepçeledi.'):format(officer.name, officer.callsign), 'warning')

    PoliceLogs.Log({
        logType = 'enforcement', action = 'cuff',
        actorCharId = officer.charId, actorName = officer.name,
        targetCharId = Bridge.GetCharacterId(targetSrc), targetName = Bridge.GetCharacterName(targetSrc),
    })
    return true, 'Hedef kelepçelendi.'
end

function Enf.Uncuff(officerSrc, officer, targetId)
    local targetSrc, err = validateTarget(officerSrc, targetId)
    if not targetSrc then return false, err end
    if not Enf.cuffed[targetSrc] then return false, 'Hedef kelepçeli değil.' end

    Enf.cuffed[targetSrc] = nil
    if Enf.escorted[targetSrc] then
        Enf.escorted[targetSrc] = nil
        TriggerClientEvent('x_police:client:setEscort', targetSrc, nil)
    end
    TriggerClientEvent('x_police:client:setCuffed', targetSrc, false)
    Bridge.Notify(targetSrc, 'Kelepçen çözüldü.', 'info')

    PoliceLogs.Log({
        logType = 'enforcement', action = 'uncuff',
        actorCharId = officer.charId, actorName = officer.name,
        targetCharId = Bridge.GetCharacterId(targetSrc), targetName = Bridge.GetCharacterName(targetSrc),
    })
    return true, 'Kelepçe çözüldü.'
end

function Enf.ToggleEscort(officerSrc, officer, targetId)
    local targetSrc, err = validateTarget(officerSrc, targetId)
    if not targetSrc then return false, err end
    if not Enf.cuffed[targetSrc] then return false, 'Önce kelepçelemelisin.' end

    if Enf.escorted[targetSrc] == officerSrc then
        Enf.escorted[targetSrc] = nil
        TriggerClientEvent('x_police:client:setEscort', targetSrc, nil)
        return true, 'Hedefi bıraktın.'
    end
    Enf.escorted[targetSrc] = officerSrc
    TriggerClientEvent('x_police:client:setEscort', targetSrc, officerSrc)
    return true, 'Hedefi yakaladın (tekrar /yakala bırakır).'
end

function Enf.SeatInVehicle(officerSrc, officer, targetId)
    local targetSrc, err = validateTarget(officerSrc, targetId)
    if not targetSrc then return false, err end
    if not Enf.cuffed[targetSrc] then return false, 'Önce kelepçelemelisin.' end

    if Enf.escorted[targetSrc] then
        Enf.escorted[targetSrc] = nil
        TriggerClientEvent('x_police:client:setEscort', targetSrc, nil)
    end
    TriggerClientEvent('x_police:client:seatNearestVehicle', targetSrc, Config.Enforcement.SeatDistance)
    return true, 'Hedef en yakın araca oturtuluyor.'
end

function Enf.UnseatFromVehicle(officerSrc, officer, targetId)
    local targetSrc, err = validateTarget(officerSrc, targetId)
    if not targetSrc then return false, err end
    TriggerClientEvent('x_police:client:unseatFromVehicle', targetSrc)
    return true, 'Hedef araçtan indiriliyor.'
end

-- ── Üst arama ────────────────────────────────────────────────────────────────

function Enf.Search(officerSrc, officer, targetId)
    local targetSrc, err = validateTarget(officerSrc, targetId)
    if not targetSrc then return false, err end

    local targetInvId = nil
    pcall(function()
        targetInvId = exports.x_inventory:GetCharacterInvId(targetSrc)
    end)
    if not targetInvId then return false, 'Hedefin envanteri yüklü değil.' end

    local opened = false
    pcall(function()
        opened = exports.x_inventory:OpenInventoryFor(officerSrc, targetInvId) ~= false
    end)
    if not opened then return false, 'Envanter açılamadı.' end

    Bridge.Notify(targetSrc, ('%s (%s) üstünü arıyor.'):format(officer.name, officer.callsign), 'warning')
    PoliceLogs.Log({
        logType = 'enforcement', action = 'search',
        actorCharId = officer.charId, actorName = officer.name,
        targetCharId = Bridge.GetCharacterId(targetSrc), targetName = Bridge.GetCharacterName(targetSrc),
    })
    return true, 'Üst araması başladı (envanter açıldı).'
end

-- ── Para cezası (citation) ───────────────────────────────────────────────────

function Enf.Fine(officerSrc, officer, targetId, amount, reason)
    local targetSrc, err = validateTarget(officerSrc, targetId)
    if not targetSrc then return false, err end

    amount = math.floor(tonumber(amount) or 0)
    if amount < Config.Fine.MinAmount or amount > Config.Fine.MaxAmount then
        return false, ('Tutar %d-%d aralığında olmalı.'):format(Config.Fine.MinAmount, Config.Fine.MaxAmount)
    end
    reason = tostring(reason or ''):gsub('^%s+', ''):gsub('%s+$', '')
    if reason == '' then return false, 'Sebep zorunlu.' end

    local targetCharId = Bridge.GetCharacterId(targetSrc)
    if not targetCharId then return false, 'Hedefin aktif karakteri yok.' end
    local targetName = Bridge.GetCharacterName(targetSrc)

    local paid, method = collectFine(targetCharId, amount, 'police_fine', {
        transactionType = 'police_fine', initiatedByResource = 'x_police',
        officer = officer.name, note = reason,
    })

    insertRecord(officer, targetCharId, targetName, 'citation', nil, amount, paid, 0, reason)

    if paid then
        Bridge.Notify(targetSrc, ('$%d para cezası kesildi (%s): %s'):format(amount, method == 'bank' and 'banka' or 'nakit', reason), 'error', 8000)
    else
        Bridge.Notify(targetSrc, ('$%d para cezası kesildi ancak bakiyen yetersiz — borç kaydedildi: %s'):format(amount, reason), 'error', 8000)
    end

    PoliceLogs.Log({
        logType = 'enforcement', action = 'fine',
        actorCharId = officer.charId, actorName = officer.name,
        targetCharId = targetCharId, targetName = targetName,
        details = { amount = amount, paid = paid, method = method, reason = reason },
    })
    return true, paid and ('Ceza kesildi: $%d (%s).'):format(amount, method == 'bank' and 'banka' or 'nakit')
                or ('Ceza kesildi: $%d — bakiye yetersiz, ödenmedi olarak kaydedildi.'):format(amount)
end

-- ── Hapis çekirdeği ──────────────────────────────────────────────────────────

-- Karakteri hapse yazar; hedef çevrimiçiyse ışınlar. Dönüş: ok, err
function Enf.JailCharacter(officer, targetSrc, targetCharId, targetName, minutes, reason, charges)
    minutes = math.floor(tonumber(minutes) or 0)
    if minutes < Config.Prison.MinMinutes or minutes > Config.Prison.MaxMinutes then
        return false, ('Hapis süresi %d-%d dk aralığında olmalı.'):format(Config.Prison.MinMinutes, Config.Prison.MaxMinutes)
    end

    -- Aktif hapis varken yenisi açılmaz (üst üste bindirme karmaşası yerine net kural)
    local existing = MySQL.query.await(
        "SELECT id FROM police_jail WHERE character_id = ? AND status = 'active' LIMIT 1",
        { targetCharId }) or {}
    if existing[1] then return false, 'Bu karakter zaten hapiste.' end

    local chargesJson = nil
    if charges and #charges > 0 then
        local ok, encoded = pcall(json.encode, charges)
        chargesJson = ok and encoded or nil
    end

    MySQL.insert.await(
        [[INSERT INTO police_jail
          (character_id, character_name, minutes_total, release_at, reason, charges, jailed_by_char_id, jailed_by_name)
          VALUES (?,?,?, DATE_ADD(NOW(), INTERVAL ? MINUTE), ?,?,?,?)]],
        { targetCharId, targetName, minutes, minutes, reason, chargesJson, officer.charId, officer.name })

    if targetSrc then
        -- Kelepçe/escort temizliği: hapisteki oyuncu kelepçeli kalmasın
        if Enf.cuffed[targetSrc] then
            Enf.cuffed[targetSrc] = nil
            TriggerClientEvent('x_police:client:setCuffed', targetSrc, false)
        end
        if Enf.escorted[targetSrc] then
            Enf.escorted[targetSrc] = nil
            TriggerClientEvent('x_police:client:setEscort', targetSrc, nil)
        end
        TriggerClientEvent('x_police:client:jailState', targetSrc, true, {
            x = Config.Prison.Coords.x, y = Config.Prison.Coords.y, z = Config.Prison.Coords.z,
            radius = Config.Prison.Radius, minutes = minutes,
        })
        Bridge.Notify(targetSrc, ('%d dakika hapse gönderildin. Sebep: %s'):format(minutes, reason or '-'), 'error', 10000)
    end
    return true
end

-- ── Tutuklama (ceza kanunu kodlarıyla) ───────────────────────────────────────

-- chargeCodes: { 'S-01', 'T-05', ... } — değerler HER ZAMAN PenalCodeByCode'dan
function Enf.Arrest(officerSrc, officer, targetId, chargeCodes, note)
    local targetSrc, err = validateTarget(officerSrc, targetId)
    if not targetSrc then return false, err end
    if type(chargeCodes) ~= 'table' or #chargeCodes == 0 then return false, 'En az bir suç seç.' end
    if #chargeCodes > 10 then return false, 'En fazla 10 suç seçilebilir.' end

    local targetCharId = Bridge.GetCharacterId(targetSrc)
    if not targetCharId then return false, 'Hedefin aktif karakteri yok.' end
    local targetName = Bridge.GetCharacterName(targetSrc)

    -- Suçları doğrula + topla (mükerrer kod tek sayılır)
    local seen, charges, totalFine, totalJail = {}, {}, 0, 0
    for _, code in ipairs(chargeCodes) do
        code = tostring(code):upper()
        local def = PenalCodeByCode[code]
        if not def then return false, ('Tanımsız suç kodu: %s'):format(code) end
        if not seen[code] then
            seen[code] = true
            charges[#charges + 1] = { code = code, label = def.label, fine = def.fine, jail = def.jail }
            totalFine = totalFine + def.fine
            totalJail = totalJail + def.jail
        end
    end
    totalJail = math.min(totalJail, Config.Prison.MaxMinutes)

    note = note and tostring(note):sub(1, 500) or nil
    local reasonText = {}
    for _, c in ipairs(charges) do reasonText[#reasonText + 1] = c.code end
    reasonText = table.concat(reasonText, ', ')

    -- Hapis önce (varsa) — "zaten hapiste" durumunda para da alınmaz, kayıt da düşülmez
    if totalJail > 0 then
        local ok, jailErr = Enf.JailCharacter(officer, targetSrc, targetCharId, targetName,
            totalJail, reasonText, charges)
        if not ok then return false, jailErr end
    end

    -- Para tahsili (banka → nakit → ödenmedi)
    local paid, method = true, nil
    if totalFine > 0 then
        paid, method = collectFine(targetCharId, totalFine, 'police_arrest_fine', {
            transactionType = 'police_arrest_fine', initiatedByResource = 'x_police',
            officer = officer.name, charges = reasonText,
        })
    end

    insertRecord(officer, targetCharId, targetName, 'arrest', charges, totalFine, paid, totalJail, note)

    -- Bu karakterin aktif arama emirleri infaz edildi sayılır
    MySQL.update(
        [[UPDATE police_warrants SET status = 'executed', closed_by_name = ?
          WHERE character_id = ? AND status = 'active']],
        { officer.name, targetCharId })

    PoliceLogs.Log({
        logType = 'enforcement', action = 'arrest',
        actorCharId = officer.charId, actorName = officer.name,
        targetCharId = targetCharId, targetName = targetName,
        details = { charges = reasonText, fine = totalFine, finePaid = paid,
                    method = method, jailMinutes = totalJail, note = note },
    })
    Duty.BroadcastToOnDuty('x_police:client:notify',
        ('%s, %s adlı şahsı tutukladı (%s).'):format(officer.callsign, targetName, reasonText), 'info', 7000)

    local msg = ('Tutuklama tamam: %s · $%d%s · %d dk hapis.'):format(
        reasonText, totalFine, paid and '' or ' (ödenmedi)', totalJail)
    return true, msg
end

-- ── Salıverme ────────────────────────────────────────────────────────────────

-- Aktif hapis satırını kapatır; hedef çevrimiçiyse dışarı ışınlar.
function Enf.ReleaseCharacter(targetCharId, releasedByName)
    local affected = MySQL.update.await(
        [[UPDATE police_jail SET status = 'released', released_at = NOW(), released_by_name = ?
          WHERE character_id = ? AND status = 'active']],
        { releasedByName, targetCharId })
    if not affected or affected == 0 then return false, 'Bu karakterin aktif hapsi yok.' end

    -- Çevrimiçiyse bul ve çıkar
    for _, playerId in ipairs(GetPlayers()) do
        local src = tonumber(playerId)
        if src and Bridge.GetCharacterId(src) == targetCharId then
            TriggerClientEvent('x_police:client:jailState', src, false, {
                x = Config.Prison.ReleaseCoords.x, y = Config.Prison.ReleaseCoords.y, z = Config.Prison.ReleaseCoords.z,
            })
            Bridge.Notify(src, 'Serbest bırakıldın.', 'success')
            break
        end
    end
    return true
end

-- Süresi dolanları salıver (60 sn'de bir)
CreateThread(function()
    while true do
        Wait(60000)
        local due = MySQL.query.await(
            "SELECT character_id, character_name FROM police_jail WHERE status = 'active' AND release_at <= NOW()",
            {}) or {}
        for _, row in ipairs(due) do
            Enf.ReleaseCharacter(row.character_id, 'SÜRE DOLDU')
            PoliceLogs.Log({
                logType = 'enforcement', action = 'jail_auto_release',
                targetCharId = row.character_id, targetName = row.character_name,
            })
        end
    end
end)

-- Reconnect: client spawn sonrası sorar — aktif hapis varsa yeniden içeri alınır
RegisterNetEvent('x_police:server:checkJailState', function()
    local src = source
    local charId = Bridge.GetCharacterId(src)
    if not charId then return end

    local rows = MySQL.query.await(
        [[SELECT GREATEST(0, TIMESTAMPDIFF(MINUTE, NOW(), release_at)) AS remaining
          FROM police_jail WHERE character_id = ? AND status = 'active' LIMIT 1]],
        { charId }) or {}
    if not rows[1] then return end

    local remaining = tonumber(rows[1].remaining) or 0
    if remaining <= 0 then
        -- Süre bağlantı yokken dolmuş — thread'i beklemeden hemen salıver
        Enf.ReleaseCharacter(charId, 'SÜRE DOLDU')
        return
    end
    TriggerClientEvent('x_police:client:jailState', src, true, {
        x = Config.Prison.Coords.x, y = Config.Prison.Coords.y, z = Config.Prison.Coords.z,
        radius = Config.Prison.Radius, minutes = remaining,
    })
    Bridge.Notify(src, ('Hapis cezan devam ediyor. Kalan: ~%d dk.'):format(remaining), 'warning', 8000)
end)

-- ── Kaçış / disconnect temizliği ─────────────────────────────────────────────

AddEventHandler('playerDropped', function()
    local src = source
    if Enf.cuffed[src] then
        PoliceLogs.Log({
            logType = 'enforcement', action = 'cuffed_disconnect',
            targetCharId = Bridge.GetCharacterId(src), targetName = GetPlayerName(src),
            details = { cuffedBy = Enf.cuffed[src].byName },
        })
        Enf.cuffed[src] = nil
    end
    Enf.escorted[src] = nil
    -- Hapis DB-persist: hiçbir şey yapmaya gerek yok, reconnect'te devam eder.
end)
