-- x_faction - Üyelik sistemi
-- ÜYELİK YAZAN TEK KAPI: FacMembers.Add — davet kabulü, admin komutu ve
-- export'un ÜÇÜ de buradan geçer; kurallar (aktif faction, limit, çoklu-üyelik,
-- illegal/official çakışması) tek yerde yaşar.
--
-- actor: { charId, name, source, grade, isAdmin } — isAdmin=true yolları
-- Max/çakışma kurallarını UYARI + admin log ile BYPASS eder (review C4;
-- x_property "admin muaf, sadece uyarı" emsali). Oyuncu yolu (davet) tabidir.

FacMembers = FacMembers or {}

-- ── Sorgular ──────────────────────────────────────────────────────────────────

-- Aktif üye satırı (rank bilgisiyle; LEFT JOIN — dangling rank_id'de de döner).
function FacMembers.GetRow(factionId, characterId)
    return MySQL.single.await(
        [[SELECT m.*, r.grade_level, r.label AS rank_label, r.is_leader, r.is_management
          FROM faction_members m
          LEFT JOIN faction_ranks r ON r.id = m.rank_id
          WHERE m.faction_id = ? AND m.character_id = ? AND m.is_active = 1]],
        { tonumber(factionId), characterId })
end

function FacMembers.GetAll(factionId)
    return MySQL.query.await(
        [[SELECT m.character_id, m.character_name, m.joined_at, m.invited_by_name,
                 m.rank_id, r.grade_level, r.label AS rank_label, r.is_leader, r.is_management
          FROM faction_members m
          LEFT JOIN faction_ranks r ON r.id = m.rank_id
          WHERE m.faction_id = ? AND m.is_active = 1
          ORDER BY COALESCE(r.grade_level, 0) DESC, m.joined_at ASC]],
        { tonumber(factionId) }) or {}
end

-- memberDetail ekranı için: GetRow zaten m.* seçtiğinden internal_note ve
-- character_id (citizenid) dahildir — ayrı bir sorgu icat edilmez, aynı
-- fonksiyon "liste" (GetAll, dar kolon seti) ile "detay" (GetRow, tam satır)
-- ayrımını zaten karşılıyor.
FacMembers.GetDetail = FacMembers.GetRow

function FacMembers.SetInternalNote(factionId, actor, characterId, note)
    local def = Fac.Get(factionId)
    if not def then return false, 'Örgüt bulunamadı.' end
    local row = FacMembers.GetRow(factionId, characterId)
    if not row then return false, 'Bu kişi üye değil.' end

    note = tostring(note or ''):sub(1, 2000)
    MySQL.update('UPDATE faction_members SET internal_note = ? WHERE id = ?', { note, row.id })

    FacLog({
        logType = actor.isAdmin and 'admin' or 'action',
        factionId = def.id, action = 'member_note_updated',
        actorCharId = actor.charId, actorName = actor.name, actorSource = actor.source,
        targetCharId = characterId, targetName = row.character_name,
    })
    return true
end

function FacMembers.CountActive(factionId)
    local row = MySQL.single.await(
        'SELECT COUNT(*) AS cnt FROM faction_members WHERE faction_id = ? AND is_active = 1',
        { tonumber(factionId) })
    return row and row.cnt or 0
end

-- Karakterin aktif üyelikleri — SİLİNMİŞ faction'lar HARİÇ (review C5:
-- deleted_at JOIN'i olmadan hayalet üyelik limit kurallarını kilitler).
function FacMembers.GetFactionsOf(characterId)
    return MySQL.query.await(
        [[SELECT m.faction_id, m.rank_id, r.grade_level, r.label AS rank_label,
                 f.name, f.label, f.faction_type, f.status, f.is_legal, f.is_official
          FROM faction_members m
          JOIN factions f ON f.id = m.faction_id AND f.deleted_at IS NULL
          LEFT JOIN faction_ranks r ON r.id = m.rank_id
          WHERE m.character_id = ? AND m.is_active = 1]],
        { characterId }) or {}
end

-- ── Kural kontrolü ────────────────────────────────────────────────────────────
-- Dönüş: true | false, TürkçeHata. adminBypass=true'da ihlaller uyarı listesine
-- yazılır ama engellemez.
local function checkMembershipRules(def, characterId, adminBypass)
    local warnings = {}

    local memberships = FacMembers.GetFactionsOf(characterId)

    if #memberships >= Config.Membership.MaxFactionsPerCharacter then
        local msg = ('Karakter zaten %d örgüte üye (limit %d).'):format(#memberships, Config.Membership.MaxFactionsPerCharacter)
        if not adminBypass then return false, msg end
        warnings[#warnings + 1] = msg
    end

    if Config.Membership.BlockIllegalOfficialMix then
        for _, m in ipairs(memberships) do
            local mLegal    = DbBool(m.is_legal)
            local mOfficial = DbBool(m.is_official)
            -- İKİ YÖN (review): illegal'e katılan official üyesi VE
            -- official'e katılan illegal üyesi.
            if (not def.isLegal and mOfficial) or (def.isOfficial and not mLegal) then
                local msg = ('Illegal/resmi örgüt çakışması: karakter "%s" üyesi.'):format(m.label or m.name)
                if not adminBypass then return false, msg end
                warnings[#warnings + 1] = msg
            end
        end
    end

    return true, nil, warnings
end

-- ── Mutasyonlar ───────────────────────────────────────────────────────────────

-- TEK yazım kapısı. rankRow verilmezse en düşük NON-leader rank kullanılır.
-- Dönüş: true | false, TürkçeHata (+ üçüncü dönüş: uyarı listesi, admin yolu)
function FacMembers.Add(factionId, targetCharId, targetName, rankRow, actor)
    local def = Fac.Get(factionId)
    if not def then return false, 'Örgüt bulunamadı.' end
    if def.status ~= 'active' then return false, 'Bu örgüt şu anda aktif değil — üye eklenemez.' end
    if def.ownerCharId == targetCharId then return false, 'Örgüt sahibi zaten tüm yetkilere sahip.' end

    -- Hedef rank: verilmemişse en düşük non-leader; verilmişse leader OLAMAZ
    -- (davet yolu; admin /facmemberrank ile sonradan leader yapabilir).
    if not rankRow then
        rankRow = FacRanks.GetLowestJoinable(def.id)
        if not rankRow then return false, 'Bu örgütte katılınabilir rank yok — /facrankadd ile ekle.' end
    end

    -- Grade hiyerarşisi: aktör yalnız kendi grade'inin ALTINA ekleyebilir.
    if actor.grade and rankRow.grade_level and actor.grade <= rankRow.grade_level and not actor.isAdmin then
        return false, 'Bu ranka üye ekleme yetkin yok.'
    end

    local okRules, ruleErr, warnings = checkMembershipRules(def, targetCharId, actor.isAdmin == true)
    if not okRules then return false, ruleErr end

    -- max_members (satırsız owner sayıma girmez — belgelenmiş karar)
    if def.maxMembers then
        local cnt = FacMembers.CountActive(def.id)
        if cnt >= def.maxMembers then
            if not actor.isAdmin then
                return false, ('Üye limiti dolu (%d).'):format(def.maxMembers)
            end
            warnings = warnings or {}
            warnings[#warnings + 1] = ('Üye limiti aşıldı (%d) — admin bypass.'):format(def.maxMembers)
        end
    end

    -- is_primary: karakterin başka aktif üyeliği yoksa primary olur.
    local isPrimary = (#FacMembers.GetFactionsOf(targetCharId) == 0) and 1 or 0

    -- Aynı karakter aynı örgüte iki kez eklenemez: aktif satır varsa red,
    -- pasif satır yeniden aktive edilir — rank_id HER ZAMAN ezilir (N9).
    local existing = MySQL.single.await(
        'SELECT id, is_active FROM faction_members WHERE faction_id = ? AND character_id = ?',
        { def.id, targetCharId })
    if existing then
        if DbBool(existing.is_active) then return false, 'Bu kişi zaten üye.' end
        MySQL.update(
            [[UPDATE faction_members SET is_active = 1, rank_id = ?, character_name = ?,
              invited_by_char_id = ?, invited_by_name = ?, joined_at = NOW(),
              last_rank_change_at = NOW(), is_primary = ?, metadata = NULL
              WHERE id = ?]],
            { rankRow.id, targetName, actor.charId, actor.name, isPrimary, existing.id })
    else
        MySQL.insert(
            [[INSERT INTO faction_members
                (faction_id, character_id, character_name, rank_id, is_primary, invited_by_char_id, invited_by_name)
              VALUES (?,?,?,?,?,?,?)]],
            { def.id, targetCharId, targetName, rankRow.id, isPrimary, actor.charId, actor.name })
    end

    FacLog({
        logType = actor.isAdmin and 'admin' or 'action',
        factionId = def.id, action = 'member_added',
        actorCharId = actor.charId, actorName = actor.name, actorSource = actor.source,
        targetCharId = targetCharId, targetName = targetName,
        newValue = { rank = rankRow.label, grade = rankRow.grade_level, warnings = warnings },
    })
    Fac.PushMyFactionsFor(targetCharId)
    return true, nil, warnings
end

function FacMembers.Remove(factionId, targetCharId, actor, reason)
    local def = Fac.Get(factionId)
    if not def then return false, 'Örgüt bulunamadı.' end

    local row = FacMembers.GetRow(factionId, targetCharId)
    if not row then return false, 'Bu kişi üye değil.' end

    local targetGrade = row.grade_level or 0
    if actor.grade and actor.grade <= targetGrade and not actor.isAdmin then
        return false, 'Bu kişiyi çıkarma yetkin yok.'
    end

    MySQL.update('UPDATE faction_members SET is_active = 0 WHERE id = ?', { row.id })

    -- is_primary yeniden seçimi (review N12): primary üyelik düştüyse en eski
    -- kalan aktif üyelik primary yapılır (MaxFactions=1'de fiilen no-op).
    if DbBool(row.is_primary) then
        MySQL.update(
            [[UPDATE faction_members SET is_primary = 1
              WHERE character_id = ? AND is_active = 1
              ORDER BY joined_at ASC LIMIT 1]],
            { targetCharId })
    end

    FacLog({
        logType = actor.isAdmin and 'admin' or 'action',
        factionId = def.id, action = 'member_removed',
        actorCharId = actor.charId, actorName = actor.name, actorSource = actor.source,
        targetCharId = targetCharId, targetName = row.character_name,
        oldValue = { rank = row.rank_label, grade = row.grade_level }, reason = reason,
    })
    Fac.PushMyFactionsFor(targetCharId)
    return true
end

-- Rank değişimi (terfi/tenzil/admin ataması). newRankRow zorunlu.
function FacMembers.SetRank(factionId, targetCharId, newRankRow, actor)
    local def = Fac.Get(factionId)
    if not def then return false, 'Örgüt bulunamadı.' end

    local row = FacMembers.GetRow(factionId, targetCharId)
    if not row then return false, 'Bu kişi üye değil.' end
    if row.rank_id == newRankRow.id then return false, 'Kişi zaten bu rankta.' end

    local oldGrade = row.grade_level or 0
    -- Hem mevcut hem hedef grade aktörün ALTINDA olmalı (admin muaf).
    if not actor.isAdmin and actor.grade then
        if actor.grade <= oldGrade or actor.grade <= (newRankRow.grade_level or 0) then
            return false, 'Bu rank değişikliğini yapma yetkin yok.'
        end
    end

    MySQL.update('UPDATE faction_members SET rank_id = ?, last_rank_change_at = NOW() WHERE id = ?',
        { newRankRow.id, row.id })

    local action = (newRankRow.grade_level or 0) > oldGrade and 'member_promoted' or 'member_demoted'
    FacLog({
        logType = actor.isAdmin and 'admin' or 'action',
        factionId = def.id, action = action,
        actorCharId = actor.charId, actorName = actor.name, actorSource = actor.source,
        targetCharId = targetCharId, targetName = row.character_name,
        oldValue = { rank = row.rank_label, grade = oldGrade },
        newValue = { rank = newRankRow.label, grade = newRankRow.grade_level },
    })
    return true
end

-- Soft delete / temizlik: faction'ın TÜM aktif üyelikleri pasifleştirilir
-- (review C5 — hayalet üyelik limit/çakışma kurallarını kilitleyemez).
function FacMembers.DeactivateAll(factionId, actorSource, reasonAction)
    local affected = MySQL.update.await(
        'UPDATE faction_members SET is_active = 0 WHERE faction_id = ? AND is_active = 1',
        { tonumber(factionId) }) or 0
    if affected > 0 then
        FacLog({
            logType = 'action', factionId = factionId, action = 'members_cleared',
            actorSource = actorSource,
            newValue = { count = affected, trigger = reasonAction },
        })
    end
    return affected
end
