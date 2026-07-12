-- ════════════════════════════════════════════════════════════════════════
-- x_police - Komutlar
-- Türkçe birincil isimler + İngilizce alias'lar. Saha komutları görev (duty)
-- şartına tabidir (Config.Duty.RequireOnDuty). Hedefli komutların mesafe
-- doğrulaması enforcement.lua'da SERVER-side yapılır.
-- ════════════════════════════════════════════════════════════════════════

local function joinArgs(args, fromIndex)
    local parts = {}
    for i = fromIndex, #args do parts[#parts + 1] = args[i] end
    return table.concat(parts, ' ')
end

-- Görev şartı sarmalayıcısı: officer entry'sini handler'a geçirir
local function policeCommand(name, handler)
    RegisterCommand(name, function(source, args)
        if source == 0 then
            print('[x_police] Bu komut konsoldan kullanılamaz: /' .. name)
            return
        end
        local officer = Duty.IsOnDuty(source)
        if not officer and Config.Duty.RequireOnDuty then
            Bridge.Notify(source, 'Bu komut için görevde olmalısın (/gorev).', 'error')
            return
        end
        handler(source, args, officer)
    end, false)
end

local function reply(source, ok, msg)
    if msg then Bridge.Notify(source, msg, ok and 'success' or 'error') end
end

-- ── Görev ────────────────────────────────────────────────────────────────────
-- /gorev [tip] [varsa partner ID] — örn. /gorev adam 3
-- Birim NUMARASI elle girilmez — o tipte o an boşta olan en küçük numara
-- otomatik atanır (biri görevi bırakınca numarası hemen serbest kalır).
-- Argümansız çağrı (görevdeyken bırakmak İÇİN, ya da aynı oturumda son
-- kullanılan tipi tekrar denemek için) desteklenir.

local function dutyCommand(source, args)
    if source == 0 then return end
    local ok, msg = Duty.Toggle(source, args[1], args[2])
    reply(source, ok, msg)
end
RegisterCommand('gorev', dutyCommand, false)
RegisterCommand('duty',  dutyCommand, false)

-- /gorevtipleri — birim tiplerinin anlamlarını listeler
RegisterCommand('gorevtipleri', function(source)
    local lines = {}
    for _, def in ipairs(Config.Duty.CallsignTypes) do
        lines[#lines + 1] = ('%s — %s'):format(def.label, def.meaning)
    end
    if source == 0 then
        print(table.concat(lines, '\n'))
        return
    end
    TriggerClientEvent('chat:addMessage', source, {
        color = { 80, 140, 220 }, multiline = true,
        args = { '[BİRİM TİPLERİ]', table.concat(lines, '\n') },
    })
end, false)

-- ── MDC ──────────────────────────────────────────────────────────────────────
-- Açılış güvenliği: polis değil → şüpheli log; görevde değil → yönlendirme;
-- access yetkisi yok → şüpheli log. Client kendi kendine açamaz (event yok,
-- açılış YALNIZ bu server komutundan tetiklenir).

-- Global: PA (action menüsü) MDC profil köprüsü için de aynı güvenli akışı kullanır.
function PoliceOpenMdc(source)
    if source == 0 then return end

    local officer = Duty.IsOnDuty(source)
    if not officer then
        local charId = Bridge.GetCharacterId(source)
        local standing = charId and Bridge.GetPoliceStanding(charId) or nil
        if standing then
            Bridge.Notify(source, 'MDC için görevde olmalısın (/gorev).', 'error')
        else
            MDC.LogSuspicious(source, 'mdc_open_denied', { reason = 'not_police' })
            Bridge.Notify(source, 'Bu terminale erişim yetkin yok.', 'error')
        end
        return
    end

    if not MDC.HasPermission(officer, 'access') then
        MDC.LogSuspicious(source, 'mdc_open_denied', { reason = 'no_access_perm', charId = officer.charId })
        Bridge.Notify(source, 'MDC erişim yetkin yok.', 'error')
        return
    end

    PoliceLogs.Log({
        logType = 'mdt', action = 'mdc_open',
        actorCharId = officer.charId, actorName = officer.name,
        details = { callsign = officer.callsign },
    })

    TriggerClientEvent('x_police:client:openMdc', source, {
        officer = {
            name = officer.name, callsign = officer.callsign,
            rankLabel = officer.rankLabel, factionLabel = officer.factionLabel,
            isSupervisor = officer.isSupervisor, partnerName = officer.partnerName,
        },
        perms      = MDC.PermissionSnapshot(officer),
        adminLevel = Bridge.GetAdminLevel(source),
        penalCode  = PenalCode,
    })
end

RegisterCommand('mdc', PoliceOpenMdc, false)
RegisterCommand('mdt', PoliceOpenMdc, false)

-- ── Police Action menüsü (/police) ───────────────────────────────────────────
-- Açılış YALNIZ bu server komutundan tetiklenir; polis olmayan deneme
-- şüpheli loga düşer. Hedef listesi client'ta toplanmaz — server verir.

local function openPoliceActions(source)
    if source == 0 then return end

    local officer = Duty.IsOnDuty(source)
    if not officer then
        local charId = Bridge.GetCharacterId(source)
        local standing = charId and Bridge.GetPoliceStanding(charId) or nil
        if standing then
            Bridge.Notify(source, 'Polis aksiyonları için görevde olmalısın (/gorev).', 'error')
        else
            MDC.LogSuspicious(source, 'paction_open_denied', { reason = 'not_police' })
            Bridge.Notify(source, 'Bu menüye erişim yetkin yok.', 'error')
        end
        return
    end

    if not PA.HasPermission(officer, 'access') then
        MDC.LogSuspicious(source, 'paction_open_denied', { reason = 'no_access_perm', charId = officer.charId })
        Bridge.Notify(source, 'Polis aksiyon menüsü yetkin yok.', 'error')
        return
    end

    PoliceLogs.Log({
        logType = 'action', action = 'paction_open',
        actorCharId = officer.charId, actorName = officer.name,
        details = { callsign = officer.callsign },
    })

    TriggerClientEvent('x_police:client:openPa', source, {
        officer = {
            name = officer.name, callsign = officer.callsign,
            rankLabel = officer.rankLabel, isSupervisor = officer.isSupervisor,
        },
        perms = PA.PermissionSnapshot(officer),
    })
end

RegisterCommand('police',       openPoliceActions, false)
RegisterCommand('polis',        openPoliceActions, false)
RegisterCommand('pa',           openPoliceActions, false)

-- ── Saha komutları ───────────────────────────────────────────────────────────

policeCommand('kelepce', function(source, args, officer)
    local ok, msg = Enf.Cuff(source, officer, args[1]); reply(source, ok, msg)
end)
policeCommand('cuff', function(source, args, officer)
    local ok, msg = Enf.Cuff(source, officer, args[1]); reply(source, ok, msg)
end)

policeCommand('kelepceac', function(source, args, officer)
    local ok, msg = Enf.Uncuff(source, officer, args[1]); reply(source, ok, msg)
end)
policeCommand('uncuff', function(source, args, officer)
    local ok, msg = Enf.Uncuff(source, officer, args[1]); reply(source, ok, msg)
end)

policeCommand('yakala', function(source, args, officer)
    local ok, msg = Enf.ToggleEscort(source, officer, args[1]); reply(source, ok, msg)
end)
policeCommand('escort', function(source, args, officer)
    local ok, msg = Enf.ToggleEscort(source, officer, args[1]); reply(source, ok, msg)
end)

policeCommand('araca', function(source, args, officer)
    local ok, msg = Enf.SeatInVehicle(source, officer, args[1]); reply(source, ok, msg)
end)
policeCommand('aracdan', function(source, args, officer)
    local ok, msg = Enf.UnseatFromVehicle(source, officer, args[1]); reply(source, ok, msg)
end)

policeCommand('ust', function(source, args, officer)
    local ok, msg = Enf.Search(source, officer, args[1]); reply(source, ok, msg)
end)
policeCommand('search', function(source, args, officer)
    local ok, msg = Enf.Search(source, officer, args[1]); reply(source, ok, msg)
end)

policeCommand('ceza', function(source, args, officer)
    local targetId, amount = args[1], args[2]
    local reason = joinArgs(args, 3)
    if not targetId or not amount or reason == '' then
        Bridge.Notify(source, 'Kullanım: /ceza [id] [tutar] [sebep]', 'error')
        return
    end
    local ok, msg = Enf.Fine(source, officer, targetId, amount, reason)
    reply(source, ok, msg)
end)

-- Komutla hızlı tutuklama: suç kodları virgülle (/tutukla 12 S-01,T-05 [not])
policeCommand('tutukla', function(source, args, officer)
    local targetId, codesArg = args[1], args[2]
    if not targetId or not codesArg then
        Bridge.Notify(source, 'Kullanım: /tutukla [id] [kod1,kod2,...] [not] — kodlar için MDT > Ceza Kanunu', 'error')
        return
    end
    local codes = {}
    for code in tostring(codesArg):gmatch('[^,]+') do
        codes[#codes + 1] = code:gsub('%s+', '')
    end
    local note = joinArgs(args, 3)
    local ok, msg = Enf.Arrest(source, officer, targetId, codes, note ~= '' and note or nil)
    reply(source, ok, msg)
end)

-- Salıverme: yalnız amir (veya /policesal admin komutu)
policeCommand('sal', function(source, args, officer)
    if not officer.isSupervisor then
        Bridge.Notify(source, 'Bu komut amir yetkisi gerektirir.', 'error')
        return
    end
    local targetSrc = tonumber(args[1])
    if not targetSrc or not GetPlayerName(targetSrc) then
        Bridge.Notify(source, 'Kullanım: /sal [id] — oyuncu çevrimiçi olmalı', 'error')
        return
    end
    local targetCharId = Bridge.GetCharacterId(targetSrc)
    if not targetCharId then
        Bridge.Notify(source, 'Hedefin aktif karakteri yok.', 'error')
        return
    end
    local ok, err = Enf.ReleaseCharacter(targetCharId, officer.name)
    if ok then
        PoliceLogs.Log({
            logType = 'enforcement', action = 'jail_release_manual',
            actorCharId = officer.charId, actorName = officer.name,
            targetCharId = targetCharId, targetName = Bridge.GetCharacterName(targetSrc),
        })
    end
    reply(source, ok, ok and 'Salıverildi.' or err)
end)

-- ── Dispatch ─────────────────────────────────────────────────────────────────

-- /911 — HERKES (görev şartı yok)
RegisterCommand('911', function(source, args)
    if source == 0 then return end
    local ok, msg = Dispatch.Citizen911(source, joinArgs(args, 1))
    reply(source, ok, msg)
end, false)

policeCommand('panik', function(source, args, officer)
    local ok, msg = Dispatch.Panic(source, officer); reply(source, ok, msg)
end)

policeCommand('destek', function(source, args, officer)
    local ok, msg = Dispatch.Backup(source, officer, joinArgs(args, 1)); reply(source, ok, msg)
end)

policeCommand('911r', function(source, args, officer)
    local ok, msg = Dispatch.Respond(officer, args[1]); reply(source, ok, msg)
end)

policeCommand('911kapat', function(source, args, officer)
    local ok, msg = Dispatch.Close(officer, args[1]); reply(source, ok, msg)
end)

policeCommand('r', function(source, args, officer)
    local ok, msg = Dispatch.Radio(source, officer, joinArgs(args, 1))
    if not ok then reply(source, false, msg) end
end)

-- ── Admin zorlamaları (x_admin seviyesi, görev şartı YOK) ────────────────────

RegisterCommand('policesal', function(source, args)
    if source ~= 0 and Bridge.GetAdminLevel(source) < Config.AdminPermissions.policeforcesal then
        Bridge.Notify(source, 'Yetkin yok.', 'error')
        return
    end
    local targetCharId = args[1]
    if not targetCharId or targetCharId == '' then
        if source ~= 0 then Bridge.Notify(source, 'Kullanım: /policesal [citizenid]', 'error') end
        return
    end
    local ok, err = Enf.ReleaseCharacter(targetCharId, source == 0 and 'KONSOL' or ('ADMIN:' .. Bridge.GetCharacterName(source)))
    if ok then
        PoliceLogs.Log({
            logType = 'admin', action = 'jail_release_admin',
            actorCharId = source ~= 0 and Bridge.GetCharacterId(source) or nil,
            actorName = source ~= 0 and Bridge.GetCharacterName(source) or 'KONSOL',
            targetCharId = targetCharId,
        })
    end
    if source ~= 0 then reply(source, ok, ok and 'Salıverildi.' or err) end
end, false)

RegisterCommand('policeduty', function(source, args)
    if source ~= 0 and Bridge.GetAdminLevel(source) < Config.AdminPermissions.policeforceduty then
        Bridge.Notify(source, 'Yetkin yok.', 'error')
        return
    end
    local targetSrc = tonumber(args[1])
    if not targetSrc or not Duty.IsOnDuty(targetSrc) then
        if source ~= 0 then Bridge.Notify(source, 'Hedef görevde değil.', 'error') end
        return
    end
    Duty.End(targetSrc, 'admin_force')
    PoliceLogs.Log({
        logType = 'admin', action = 'duty_force_end',
        actorName = source ~= 0 and Bridge.GetCharacterName(source) or 'KONSOL',
        targetName = Bridge.GetCharacterName(targetSrc),
    })
    if source ~= 0 then Bridge.Notify(source, 'Görevden düşürüldü.', 'success') end
end, false)
