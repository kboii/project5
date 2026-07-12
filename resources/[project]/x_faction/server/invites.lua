-- x_faction - Davet akışı
-- Davetler TAMAMEN in-memory yaşar (faction_invites tablosu yok — spec'te
-- opsiyonel); sonuçları (sent/accepted/declined/expired) faction_logs'a düşer.
--
-- GÜVENLİK (review C2): pending kayıt hedefin charId SNAPSHOT'ını taşır —
-- multichar karakter değişimi playerDropped TETİKLEMEZ, aynı source yeni
-- citizenid'yle /fkabul yazamamalı. Kabulde charId eşleşmesi ŞART.
-- playerDropped temizliği source yeniden kullanımına karşı ikinci katman.
--
-- Üyelik yazımı TEK yoldan: FacMembers.Add (kabul anında faction hâlâ aktif
-- mi, limit, çakışma otomatik yeniden doğrulanır — N6). Inviter'ın yetkisi
-- kabul anında YENİDEN kontrol edilmez (bilinçli karar: davet anı yeterli).

FacInvites = FacInvites or {}

local pendingByTarget = {}   -- [targetSource] = { factionId, targetCharId, inviterCharId, inviterName, inviterSource, expiresAt }
local inviterCooldown = {}   -- [inviterCharId] = os.clock()

local function isExpired(p)
    return GetGameTimer() > p.expiresAt
end

-- ── Gönderim ──────────────────────────────────────────────────────────────────
-- inviter: { charId, name, source, grade } (perm kontrolü ÇAĞIRANDA yapılmıştır:
-- panel dispatcher'ı veya /finvite komutu invite_member'ı doğrular).
-- Dönüş: true | false, TürkçeHata
function FacInvites.Send(factionId, targetSource, inviter)
    local def = Fac.Get(factionId)
    if not def then return false, 'Örgüt bulunamadı.' end
    if def.status ~= 'active' then return false, 'Örgüt aktif değil — davet gönderilemez.' end

    targetSource = tonumber(targetSource)
    if not targetSource or not GetPlayerName(targetSource) then
        return false, 'Oyuncu çevrimiçi değil.'
    end

    local targetCharId = GetCharacterId(targetSource)
    if not targetCharId then return false, 'Oyuncu henüz karakter seçmemiş.' end
    if targetCharId == inviter.charId then return false, 'Kendini davet edemezsin.' end

    if FacMembers.GetRow(def.id, targetCharId) then
        return false, 'Bu kişi zaten üye.'
    end
    if def.ownerCharId == targetCharId then
        return false, 'Örgüt sahibi zaten tüm yetkilere sahip.'
    end

    -- Spam koruması: inviter cooldown + hedefte bekleyen davet kilidi.
    local now = os.clock()
    if inviterCooldown[inviter.charId] and (now - inviterCooldown[inviter.charId]) < Config.Invite.InviterCooldownSeconds then
        return false, 'Çok hızlı davet gönderiyorsun — birkaç saniye bekle.'
    end
    local existing = pendingByTarget[targetSource]
    if existing and not isExpired(existing) then
        return false, 'Bu oyuncunun bekleyen bir daveti zaten var.'
    end

    -- Ön kontroller (kabulde FacMembers.Add yine doğrular — burada erken,
    -- kibar red için): limit + kurallar.
    if def.maxMembers and FacMembers.CountActive(def.id) >= def.maxMembers then
        return false, ('Üye limiti dolu (%d).'):format(def.maxMembers)
    end

    inviterCooldown[inviter.charId] = now
    pendingByTarget[targetSource] = {
        factionId     = def.id,
        targetCharId  = targetCharId,   -- C2 snapshot
        inviterCharId = inviter.charId,
        inviterName   = inviter.name,
        inviterSource = inviter.source,
        expiresAt     = GetGameTimer() + (Config.Invite.TimeoutSeconds * 1000),
    }

    SendChatMessage(targetSource, 'info',
        ('%s, seni "%s" örgütüne davet etti. %d sn içinde: /fkabul veya /fret')
        :format(inviter.name, def.label, Config.Invite.TimeoutSeconds))
    if inviter.source then
        SendChatMessage(inviter.source, 'success', 'Davet gönderildi.')
    end

    FacLog({
        logType = 'action', factionId = def.id, action = 'invite_sent',
        actorCharId = inviter.charId, actorName = inviter.name, actorSource = inviter.source,
        targetCharId = targetCharId, targetName = GetCharacterName(targetSource),
    })
    return true
end

-- ── Kabul / Ret ───────────────────────────────────────────────────────────────

function FacInvites.Accept(source)
    local p = pendingByTarget[source]
    if not p then
        SendChatMessage(source, 'error', 'Bekleyen bir davetin yok.')
        return
    end
    pendingByTarget[source] = nil  -- her sonuçta düşür (tek kullanımlık)

    if isExpired(p) then
        SendChatMessage(source, 'error', 'Davetin süresi dolmuş.')
        FacLog({
            logType = 'action', factionId = p.factionId, action = 'invite_expired',
            actorCharId = p.targetCharId, actorSource = source,
        })
        return
    end

    -- C2: karakter değişimi kontrolü — davet KARAKTERE gönderildi, source'a değil.
    local charId = GetCharacterId(source)
    if charId ~= p.targetCharId then
        SendChatMessage(source, 'error', 'Bu davet başka bir karaktere gönderilmişti.')
        FacLog({
            logType = 'suspicious', factionId = p.factionId, action = 'invite_char_mismatch',
            actorCharId = charId, actorSource = source,
            newValue = { invitedCharId = p.targetCharId },
        })
        return
    end

    local def = Fac.Get(p.factionId)
    if not def then
        SendChatMessage(source, 'error', 'Örgüt artık mevcut değil.')
        return
    end

    -- TEK yazım kapısı — tüm kurallar (aktiflik/limit/çakışma) burada yeniden doğrulanır.
    local ok, err = FacMembers.Add(def.id, charId, GetCharacterName(source), nil, {
        charId = p.inviterCharId, name = p.inviterName, source = source,
        grade = nil, isAdmin = false,
    })
    if not ok then
        SendChatMessage(source, 'error', 'Katılım başarısız: ' .. (err or 'bilinmeyen hata'))
        return
    end

    SendChatMessage(source, 'success', ('"%s" örgütüne katıldın!'):format(def.label))
    local inviterSrc = FindSourceByCharId(p.inviterCharId)
    if inviterSrc then
        SendChatMessage(inviterSrc, 'success', ('%s daveti kabul etti.'):format(GetCharacterName(source)))
    end
    FacLog({
        logType = 'action', factionId = def.id, action = 'invite_accepted',
        actorCharId = charId, actorSource = source,
        targetCharId = p.inviterCharId, targetName = p.inviterName,
    })
end

function FacInvites.Decline(source)
    local p = pendingByTarget[source]
    if not p then
        SendChatMessage(source, 'error', 'Bekleyen bir davetin yok.')
        return
    end
    pendingByTarget[source] = nil

    if isExpired(p) then
        SendChatMessage(source, 'info', 'Davetin süresi zaten dolmuştu.')
        return
    end

    SendChatMessage(source, 'info', 'Davet reddedildi.')
    local inviterSrc = FindSourceByCharId(p.inviterCharId)
    if inviterSrc then
        SendChatMessage(inviterSrc, 'error', ('%s daveti reddetti.'):format(GetCharacterName(source)))
    end
    FacLog({
        logType = 'action', factionId = p.factionId, action = 'invite_declined',
        actorCharId = p.targetCharId, actorSource = source,
        targetCharId = p.inviterCharId, targetName = p.inviterName,
    })
end

-- Export yolu: CreateFactionInvite(factionId, targetCharId, invitedByCharId)
-- charId'yi online source'a çözer, aynı pending akışına düşer. Davet eden
-- çevrimdışıysa source=nil kalır (bildirim yalnız hedefe gider).
function FacInvites.CreateByCharId(factionId, targetCharId, invitedByCharId)
    local targetSrc = FindSourceByCharId(targetCharId)
    if not targetSrc then return false, 'Hedef karakter çevrimiçi değil.' end
    local inviterSrc = invitedByCharId and FindSourceByCharId(invitedByCharId) or nil
    local inviterName = inviterSrc and GetCharacterName(inviterSrc) or GetOfflineCharacterName(invitedByCharId)
    return FacInvites.Send(factionId, targetSrc, {
        charId = invitedByCharId, name = inviterName,
        source = inviterSrc, grade = nil,
    })
end

AddEventHandler('playerDropped', function()
    local src = source
    pendingByTarget[src] = nil
end)
