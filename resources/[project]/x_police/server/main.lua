-- ════════════════════════════════════════════════════════════════════════
-- x_police - Boot + MDC dispatcher + exportlar
-- Her MDC isteğinde: (1) görev durumu yeniden doğrulanır, (2) rate limit
-- uygulanır (ihlal → şüpheli log + geçici blok), (3) yetki veri katmanında
-- AYRICA kontrol edilir (çift kilit). Bilinmeyen aksiyon → şüpheli log.
-- ════════════════════════════════════════════════════════════════════════

-- ── Rate limiter (kayan pencere + geçici blok) ───────────────────────────────

local rateState = {}   -- [source] = { windowStart, count, blockedUntil }

local function rateLimited(src)
    local now = os.time()
    local st = rateState[src]
    if not st then
        st = { windowStart = now, count = 0, blockedUntil = 0 }
        rateState[src] = st
    end
    if now < st.blockedUntil then return true, false end
    if (now - st.windowStart) >= Config.MDC.RateLimit.WindowSeconds then
        st.windowStart, st.count = now, 0
    end
    st.count = st.count + 1
    if st.count > Config.MDC.RateLimit.MaxActions then
        st.blockedUntil = now + Config.MDC.RateLimit.BlockSeconds
        return true, true   -- limited, yeni ihlal (logla)
    end
    return false, false
end

AddEventHandler('playerDropped', function() rateState[source] = nil end)

-- ── MDC aksiyon yönlendirici ─────────────────────────────────────────────────

local MDC_ACTIONS = {
    dashboard        = function(officer, p) return MDC.Dashboard(officer) end,
    citizenSearch    = function(officer, p) return MDC.CitizenSearch(officer, p.query, p.offset) end,
    citizenProfile   = function(officer, p) return MDC.CitizenProfile(officer, p.citizenid) end,
    vehicleSearch    = function(officer, p) return MDC.VehicleSearch(officer, p.plate) end,

    warrantAdd       = function(officer, p) return MDC.WarrantAdd(officer, p) end,
    warrantClose     = function(officer, p) return MDC.WarrantClose(officer, p.id, p.status) end,
    warrantList      = function(officer, p) return MDC.WarrantList(officer) end,

    boloAdd          = function(officer, p) return MDC.BoloAdd(officer, p) end,
    boloClose        = function(officer, p) return MDC.BoloClose(officer, p.id, p.status) end,
    boloList         = function(officer, p) return MDC.BoloList(officer) end,

    reportList       = function(officer, p) return MDC.ReportList(officer, p.query, p.page) end,
    reportGet        = function(officer, p) return MDC.ReportGet(officer, p.id) end,
    reportAdd        = function(officer, p) return MDC.ReportAdd(officer, p) end,
    reportUpdate     = function(officer, p) return MDC.ReportUpdate(officer, p) end,
    reportLinkAdd    = function(officer, p) return MDC.ReportLinkAdd(officer, p) end,
    reportLinkRemove = function(officer, p) return MDC.ReportLinkRemove(officer, p.id) end,

    noteAdd          = function(officer, p) return MDC.NoteAdd(officer, p) end,
    noteRemove       = function(officer, p) return MDC.NoteRemove(officer, p.id) end,

    chargeList       = function(officer, p) return MDC.ChargeList(officer) end,
    recordDelete     = function(officer, p) return MDC.RecordDelete(officer, p.id, p.reason) end,

    auditList        = function(officer, p, src) return MDC.AuditList(officer, p.page) end,
    suspiciousList   = function(officer, p, src)
        return MDC.SuspiciousList(officer, Bridge.GetAdminLevel(src))
    end,

    -- Hızlı durum: telsizden durum yayını (screenshot'taki Quick Status kutusu)
    quickStatus      = function(officer, p, src)
        local code = tostring(p.code or ''):sub(1, 20)
        if code == '' then return false, 'Geçersiz durum.' end
        return Dispatch.Radio(src, officer, ('Durum: %s'):format(code))
    end,

    -- Saha: MDC vatandaş profilinden tutuklama (yalnız çevrimiçi hedef)
    arrestOnline     = function(officer, p, src)
        return Enf.Arrest(src, officer, p.targetServerId, p.chargeCodes, p.note)
    end,

    -- Saha: MDC araç sorgu ekranından ceza kesme (araç durdurma senaryosu —
    -- yalnız çevrimiçi + yakındaki hedef; Enf.Fine zaten /ceza komutuyla aynı
    -- doğrulama+tahsil akışını kullanır, burada yalnız MDC yetkisi eklenir).
    vehicleFine      = function(officer, p, src)
        if not MDC.HasPermission(officer, 'issue_fine') then return false, 'Ceza kesme yetkin yok.' end
        return Enf.Fine(src, officer, p.targetServerId, p.amount, p.reason)
    end,
}

RegisterNetEvent('x_police:server:mdcAction', function(action, payload)
    local src = source
    local officer = Duty.IsOnDuty(src)
    if not officer then
        MDC.LogSuspicious(src, 'action_offduty', { action = tostring(action) })
        Bridge.Notify(src, 'Görevde değilsin — MDC kapatıldı.', 'error')
        TriggerClientEvent('x_police:client:forceCloseMdc', src)
        return
    end

    local limited, freshViolation = rateLimited(src)
    if limited then
        if freshViolation then
            MDC.LogSuspicious(src, 'rate_limit', { action = tostring(action) })
            Bridge.Notify(src, 'Çok hızlı istek atıyorsun — MDC geçici olarak yavaşlatıldı.', 'error')
        end
        return
    end

    local handler = MDC_ACTIONS[tostring(action or '')]
    if not handler then
        MDC.LogSuspicious(src, 'unknown_action', { action = tostring(action) })
        return
    end

    payload = type(payload) == 'table' and payload or {}
    local ok, dataOrErr = handler(officer, payload, src)

    TriggerClientEvent('x_police:client:mdcData', src, {
        action  = action,
        ok      = ok == true,
        data    = ok and dataOrErr or nil,
        error   = (not ok) and dataOrErr or nil,
        request = payload._req,
    })
end)

-- ── Police Action dispatcher (kendi rate limiter'ıyla) ───────────────────────

local paRate = {}   -- [source] = { windowStart, count, blockedUntil }

local function paRateLimited(src)
    local now = os.time()
    local st = paRate[src]
    if not st then
        st = { windowStart = now, count = 0, blockedUntil = 0 }
        paRate[src] = st
    end
    if now < st.blockedUntil then return true, false end
    if (now - st.windowStart) >= Config.PoliceActions.RateLimit.WindowSeconds then
        st.windowStart, st.count = now, 0
    end
    st.count = st.count + 1
    if st.count > Config.PoliceActions.RateLimit.MaxActions then
        st.blockedUntil = now + Config.PoliceActions.RateLimit.BlockSeconds
        return true, true
    end
    return false, false
end

AddEventHandler('playerDropped', function() paRate[source] = nil end)

-- Enf.* sarmalayıcıları: PA yetki anahtarı kontrolü + mevcut çekirdek
local function paEnfWrap(permKey, fn)
    return function(officer, p, src)
        if not PA.HasPermission(officer, permKey) then return false, 'Yetkin yok.' end
        return fn(src, officer, p.targetServerId)
    end
end

local PA_ACTIONS = {
    getTargets     = function(officer, p, src) return PA.GetTargets(officer, src, p.vehicleNetId) end,
    identityCheck  = function(officer, p, src) return PA.IdentityCheck(officer, src, p.targetServerId) end,
    weaponCheck    = function(officer, p, src) return PA.WeaponCheck(officer, src, p.targetServerId) end,
    listItems      = function(officer, p, src) return PA.ListItems(officer, src, p.targetServerId) end,
    confiscate     = function(officer, p, src) return PA.Confiscate(officer, src, p) end,
    searchPerson   = function(officer, p, src) return PA.SearchPerson(officer, src, p.targetServerId) end,
    vehicleLookup  = function(officer, p, src) return PA.VehicleLookup(officer, src, p.netId) end,
    openMdcCitizen = function(officer, p, src) return PA.OpenMdcCitizen(officer, src, p.citizenid) end,
    openMdcVehicle = function(officer, p, src) return PA.OpenMdcVehicle(officer, src, p.netId) end,

    cuff           = paEnfWrap('cuff',         Enf.Cuff),
    uncuff         = paEnfWrap('uncuff',       Enf.Uncuff),
    escortToggle   = paEnfWrap('escort',       Enf.ToggleEscort),
    seatVehicle    = paEnfWrap('vehicle_seat', Enf.SeatInVehicle),
    unseatVehicle  = paEnfWrap('vehicle_seat', Enf.UnseatFromVehicle),
}

RegisterNetEvent('x_police:server:paAction', function(action, payload)
    local src = source
    local officer = Duty.IsOnDuty(src)
    if not officer then
        MDC.LogSuspicious(src, 'paction_offduty', { action = tostring(action) })
        TriggerClientEvent('x_police:client:forceClosePa', src)
        return
    end

    local limited, freshViolation = paRateLimited(src)
    if limited then
        if freshViolation then
            MDC.LogSuspicious(src, 'paction_rate_limit', { action = tostring(action) })
            Bridge.Notify(src, 'Çok hızlı istek atıyorsun — menü geçici olarak yavaşlatıldı.', 'error')
        end
        return
    end

    local handler = PA_ACTIONS[tostring(action or '')]
    if not handler then
        MDC.LogSuspicious(src, 'paction_unknown_action', { action = tostring(action) })
        return
    end

    payload = type(payload) == 'table' and payload or {}
    local ok, dataOrErr = handler(officer, payload, src)

    TriggerClientEvent('x_police:client:paData', src, {
        action = action,
        ok     = ok == true,
        data   = ok and dataOrErr or nil,
        error  = (not ok) and dataOrErr or nil,
    })
end)

-- ── Programatik memur bağlamı (exportlar için) ───────────────────────────────
-- Çevrimdışı/dış çağrılarda charId'den officer görünümü kurar.
local function officerFromCharId(characterId)
    if not characterId then return nil end
    local standing = Bridge.GetPoliceStanding(characterId)
    if not standing then return nil end
    local name = 'SYSTEM'
    local row = MySQL.query.await(
        'SELECT firstname, lastname FROM project_characters WHERE citizenid = ? LIMIT 1',
        { characterId }) or {}
    if row[1] then name = row[1].firstname .. ' ' .. row[1].lastname end
    return {
        charId = characterId, name = name, callsign = 'SYS',
        factionId = standing.factionId, factionLabel = standing.factionLabel,
        grade = standing.grade, rankLabel = standing.rankLabel,
        isSupervisor = standing.isSupervisor,
    }
end

-- ── Exportlar ────────────────────────────────────────────────────────────────

-- Görev / kimlik
exports('IsPlayerOnDuty',     function(source) return Duty.IsOnDuty(source) ~= nil end)
exports('GetOnDutyCount',     function() return Duty.CountOnDuty() end)
exports('GetOnDutyOfficers',  function() return Duty.GetRoster() end)
exports('IsPoliceCharacter',  function(characterId) return Bridge.GetPoliceStanding(characterId) ~= nil end)

-- x_nametag (ve ileride benzer dış sistemler) için: TEK çağrıda rütbe
-- gösterim bilgisi. Bridge.GetPoliceStanding zaten dışarıya kapalıydı — bu
-- export o iç hesaplamanın dar, salt-okunur bir görünümü (yalnız nametag'in
-- ihtiyaç duyduğu alanlar).
exports('GetPoliceRankInfo', function(characterId)
    local standing = Bridge.GetPoliceStanding(characterId)
    if not standing then return nil end
    return {
        rankLabel    = standing.rankLabel,
        grade        = standing.grade,
        isSupervisor = standing.isSupervisor,
        factionLabel = standing.factionLabel,
    }
end)

exports('CanAccessMDC', function(characterId)
    local officer = officerFromCharId(characterId)
    return officer ~= nil and MDC.HasPermission(officer, 'access')
end)

-- MDC veri API'si (dış sistemler — hepsi officerCharacterId yetkisiyle çalışır)
exports('SearchCitizens', function(query, officerCharacterId)
    local officer = officerFromCharId(officerCharacterId)
    if not officer then return false, 'Yetkisiz.' end
    return MDC.CitizenSearch(officer, query, 0)
end)

exports('GetCitizenProfile', function(characterId, officerCharacterId)
    local officer = officerFromCharId(officerCharacterId)
    if not officer then return false, 'Yetkisiz.' end
    return MDC.CitizenProfile(officer, characterId)
end)

exports('SearchVehicles', function(plate, officerCharacterId)
    local officer = officerFromCharId(officerCharacterId)
    if not officer then return false, 'Yetkisiz.' end
    return MDC.VehicleSearch(officer, plate)
end)
exports('GetVehicleProfile', function(plate, officerCharacterId)
    local officer = officerFromCharId(officerCharacterId)
    if not officer then return false, 'Yetkisiz.' end
    return MDC.VehicleSearch(officer, plate)
end)

exports('CreateBOLO', function(data, officerCharacterId)
    local officer = officerFromCharId(officerCharacterId)
    if not officer then return false, 'Yetkisiz.' end
    return MDC.BoloAdd(officer, data or {})
end)
exports('UpdateBOLO', function(boloId, status, officerCharacterId)
    local officer = officerFromCharId(officerCharacterId)
    if not officer then return false, 'Yetkisiz.' end
    return MDC.BoloClose(officer, boloId, status)
end)
exports('GetActiveBOLOs', function(officerCharacterId)
    local officer = officerFromCharId(officerCharacterId)
    if not officer then return false, 'Yetkisiz.' end
    return MDC.BoloList(officer)
end)

exports('CreateWarrant', function(data, officerCharacterId)
    local officer = officerFromCharId(officerCharacterId)
    if not officer then return false, 'Yetkisiz.' end
    return MDC.WarrantAdd(officer, data or {})
end)
exports('UpdateWarrant', function(warrantId, status, officerCharacterId)
    local officer = officerFromCharId(officerCharacterId)
    if not officer then return false, 'Yetkisiz.' end
    return MDC.WarrantClose(officer, warrantId, status)
end)
exports('GetActiveWarrants', function(officerCharacterId)
    local officer = officerFromCharId(officerCharacterId)
    if not officer then return false, 'Yetkisiz.' end
    return MDC.WarrantList(officer)
end)

-- Aktif emir var mı? (dış hızlı kontrol — memur bağlamı istemez, veri sızdırmaz)
exports('HasActiveWarrant', function(characterId)
    local rows = MySQL.query.await(
        "SELECT id FROM police_warrants WHERE character_id = ? AND status = 'active' LIMIT 1",
        { characterId }) or {}
    return rows[1] ~= nil
end)

exports('CreateMDCReport', function(data, officerCharacterId)
    local officer = officerFromCharId(officerCharacterId)
    if not officer then return false, 'Yetkisiz.' end
    return MDC.ReportAdd(officer, data or {})
end)
exports('UpdateMDCReport', function(reportId, data, officerCharacterId)
    local officer = officerFromCharId(officerCharacterId)
    if not officer then return false, 'Yetkisiz.' end
    data = data or {}; data.id = reportId
    return MDC.ReportUpdate(officer, data)
end)
exports('GetMDCReport', function(reportId, officerCharacterId)
    local officer = officerFromCharId(officerCharacterId)
    if not officer then return false, 'Yetkisiz.' end
    return MDC.ReportGet(officer, reportId)
end)
exports('SearchMDCReports', function(query, officerCharacterId)
    local officer = officerFromCharId(officerCharacterId)
    if not officer then return false, 'Yetkisiz.' end
    return MDC.ReportList(officer, query, 1)
end)

exports('AddMDCNote', function(data, officerCharacterId)
    local officer = officerFromCharId(officerCharacterId)
    if not officer then return false, 'Yetkisiz.' end
    return MDC.NoteAdd(officer, data or {})
end)

exports('AddMDCAuditLog', function(data)
    PoliceLogs.Log(data or {})
    return true
end)

-- Dispatch / hapis (v1'den — dış sistemler kullanmaya devam edebilir)
exports('CreateDispatchCall', function(callType, callerName, message, coords)
    if type(coords) == 'table' and coords.x then
        coords = vector3(coords.x + 0.0, coords.y + 0.0, (coords.z or 0.0) + 0.0)
    end
    return Dispatch.Create(callType or '911', callerName or 'Sistem', message, coords)
end)

exports('JailCharacter', function(officerData, targetSource, minutes, reason)
    local targetCharId = Bridge.GetCharacterId(targetSource)
    if not targetCharId then return false, 'Hedefin aktif karakteri yok.' end
    local officer = {
        charId = officerData and officerData.charId or 'SYSTEM',
        name   = officerData and officerData.name or 'SYSTEM',
    }
    return Enf.JailCharacter(officer, targetSource, targetCharId,
        Bridge.GetCharacterName(targetSource), minutes, reason, nil)
end)

exports('ReleaseCharacterFromJail', function(targetCharId, releasedByName)
    return Enf.ReleaseCharacter(targetCharId, releasedByName or 'SYSTEM')
end)

exports('AddPoliceRecord', function(officerData, targetCharId, targetName, recordType, notes)
    if recordType ~= 'warning' and recordType ~= 'citation' then recordType = 'warning' end
    local officer = {
        charId = officerData and officerData.charId or 'SYSTEM',
        name   = officerData and officerData.name or 'SYSTEM',
    }
    return MySQL.insert.await(
        [[INSERT INTO police_records
          (character_id, character_name, record_type, total_fine, fine_paid, total_jail_minutes, notes, officer_char_id, officer_name)
          VALUES (?,?,?,0,1,0,?,?,?)]],
        { targetCharId, targetName, recordType, notes, officer.charId, officer.name })
end)

-- ── Police Action exportları ─────────────────────────────────────────────────

exports('CanUsePoliceAction', function(characterId, actionName)
    local officer = officerFromCharId(characterId)
    return officer ~= nil and PA.HasPermission(officer, tostring(actionName or 'access'))
end)

exports('HasPoliceActionPermission', function(characterId, permission)
    local officer = officerFromCharId(characterId)
    return officer ~= nil and PA.HasPermission(officer, tostring(permission or ''))
end)

-- Saha durumu (source tabanlı — kelepçe/escort kısa ömürlü in-memory state'tir)
exports('GetPoliceActionState', function(targetSource)
    local cuff = Enf.cuffed[targetSource]
    return {
        isCuffed   = cuff ~= nil,
        cuffedBy   = cuff and cuff.byName or nil,
        isEscorted = Enf.escorted[targetSource] ~= nil,
        escortedBy = Enf.escorted[targetSource],
    }
end)

exports('IsPlayerCuffed', function(targetSource)
    return Enf.cuffed[targetSource] ~= nil
end)

exports('ClearPoliceActionState', function(targetSource)
    if Enf.escorted[targetSource] then
        Enf.escorted[targetSource] = nil
        TriggerClientEvent('x_police:client:setEscort', targetSource, nil)
    end
    if Enf.cuffed[targetSource] then
        Enf.cuffed[targetSource] = nil
        TriggerClientEvent('x_police:client:setCuffed', targetSource, false)
    end
    return true
end)

-- Programatik saha aksiyonları (dış sistemler — officer GÖREVDE olmalı)
local function dutyOfficerOrNil(officerSource)
    return Duty.IsOnDuty(officerSource)
end

exports('CuffPlayer', function(officerSource, targetSource)
    local officer = dutyOfficerOrNil(officerSource)
    if not officer then return false, 'Memur görevde değil.' end
    return Enf.Cuff(officerSource, officer, targetSource)
end)

exports('UncuffPlayer', function(officerSource, targetSource)
    local officer = dutyOfficerOrNil(officerSource)
    if not officer then return false, 'Memur görevde değil.' end
    return Enf.Uncuff(officerSource, officer, targetSource)
end)

exports('StartEscort', function(officerSource, targetSource)
    local officer = dutyOfficerOrNil(officerSource)
    if not officer then return false, 'Memur görevde değil.' end
    if Enf.escorted[tonumber(targetSource)] then return false, 'Zaten escort ediliyor.' end
    return Enf.ToggleEscort(officerSource, officer, targetSource)
end)

exports('StopEscort', function(officerSource, targetSource)
    local officer = dutyOfficerOrNil(officerSource)
    if not officer then return false, 'Memur görevde değil.' end
    if not Enf.escorted[tonumber(targetSource)] then return false, 'Escort edilmiyor.' end
    return Enf.ToggleEscort(officerSource, officer, targetSource)
end)

exports('SearchPlayer', function(officerSource, targetSource)
    local officer = dutyOfficerOrNil(officerSource)
    if not officer then return false, 'Memur görevde değil.' end
    return PA.SearchPerson(officer, officerSource, targetSource)
end)

exports('ConfiscateItem', function(officerSource, targetSource, itemId, amount, reason)
    local officer = dutyOfficerOrNil(officerSource)
    if not officer then return false, 'Memur görevde değil.' end
    return PA.Confiscate(officer, officerSource, {
        targetServerId = targetSource, itemId = itemId, amount = amount, reason = reason,
    })
end)

exports('CheckIdentity', function(officerSource, targetSource)
    local officer = dutyOfficerOrNil(officerSource)
    if not officer then return false, 'Memur görevde değil.' end
    return PA.IdentityCheck(officer, officerSource, targetSource)
end)

exports('SearchVehicle', function(officerSource, vehicleNetId)
    local officer = dutyOfficerOrNil(officerSource)
    if not officer then return false, 'Memur görevde değil.' end
    return PA.VehicleLookup(officer, officerSource, vehicleNetId)
end)

-- ── Boot ─────────────────────────────────────────────────────────────────────

AddEventHandler('onResourceStart', function(res)
    if res ~= GetCurrentResourceName() then return end
    MDC.SyncChargesFromPenalCode()
    print('[x_police] Polis sistemi aktif — görev: /gorev · MDC: /mdc · ihbar: /911')
end)
