-- x_faction - Rank sistemi + permission çözümü
-- x_business employees motorunun DB-RANK uyarlaması: permission seti config'te
-- sabit DEĞİL, her faction'ın kendi rank satırlarında (permissions JSON).
--
-- OWNER MODELİ (review C1): factions.owner_char_id → grade 999 + TÜM
-- permissionlar, üyelik satırından bağımsız. Eşit-grade kilidi owner'a işlemez.
--
-- TÜM yetki kararları server-side'dır — client'ın "ben leaderım" demesinin
-- hiçbir hükmü yoktur.

FacRanks = FacRanks or {}

local OWNER_GRADE = 999

-- 'faction.invite_member' → 'invite_member' (spec önekini kabul et, sade sakla)
local function stripPrefix(perm)
    if type(perm) == 'string' then
        return perm:gsub('^faction%.', '')
    end
    return perm
end
FacRanks.StripPrefix = stripPrefix

local function allPermissions()
    local perms = {}
    for _, p in ipairs(Config.PermissionCatalog) do perms[p] = true end
    return perms
end

-- ── Sorgular ──────────────────────────────────────────────────────────────────

function FacRanks.GetAll(factionId)
    return MySQL.query.await(
        'SELECT * FROM faction_ranks WHERE faction_id = ? ORDER BY grade_level DESC',
        { tonumber(factionId) }) or {}
end

function FacRanks.GetByGrade(factionId, gradeLevel)
    return MySQL.single.await(
        'SELECT * FROM faction_ranks WHERE faction_id = ? AND grade_level = ?',
        { tonumber(factionId), tonumber(gradeLevel) })
end

function FacRanks.GetById(rankId)
    return MySQL.single.await('SELECT * FROM faction_ranks WHERE id = ?', { tonumber(rankId) })
end

-- Davet/eklemenin indiği hedef: en düşük NON-leader grade (review N3 —
-- rank listesi leader'a kadar budanmış olsa bile yeni üye leader'a düşmez).
function FacRanks.GetLowestJoinable(factionId)
    return MySQL.single.await(
        'SELECT * FROM faction_ranks WHERE faction_id = ? AND is_leader = 0 ORDER BY grade_level ASC LIMIT 1',
        { tonumber(factionId) })
end

-- En üst (is_leader=1) rank satırı — birden fazlaysa en yüksek grade kazanır.
-- Owner'ın GÖRÜNEN rütbesi burada belirlenir (kullanıcı kararı: "sahip" diye
-- teknik bir etiket YOK, owner de faction'ın gerçek en üst rütbesini taşır —
-- gerçekçi suç örgütü tasviri, ör. R20 veya lider tarafından ne şekilde
-- yeniden adlandırıldıysa o).
function FacRanks.GetLeaderRank(factionId)
    return MySQL.single.await(
        'SELECT * FROM faction_ranks WHERE faction_id = ? AND is_leader = 1 ORDER BY grade_level DESC LIMIT 1',
        { tonumber(factionId) })
end

-- Komşu grade (terfi/tenzil): aritmetik ±1 DEĞİL — listedeki bir üst/alt
-- MEVCUT grade_level (review N1; varsayılan grade'ler 10/20/40/60/80/100).
function FacRanks.GetNeighbor(factionId, currentGrade, direction)
    if direction == 'up' then
        return MySQL.single.await(
            'SELECT * FROM faction_ranks WHERE faction_id = ? AND grade_level > ? ORDER BY grade_level ASC LIMIT 1',
            { tonumber(factionId), tonumber(currentGrade) })
    end
    return MySQL.single.await(
        'SELECT * FROM faction_ranks WHERE faction_id = ? AND grade_level < ? ORDER BY grade_level DESC LIMIT 1',
        { tonumber(factionId), tonumber(currentGrade) })
end

-- ── Permission çözümü ─────────────────────────────────────────────────────────

local function permsForRankRow(rankRow)
    if DbBool(rankRow.is_leader) then
        return allPermissions()
    end
    local perms = {}
    if rankRow.permissions then
        local ok, decoded = pcall(json.decode, rankRow.permissions)
        if ok and type(decoded) == 'table' then
            for k, v in pairs(decoded) do perms[stripPrefix(k)] = v end
        end
    end
    return perms
end

-- Aktörün faction içi kimliği. Dönüş: nil (ilgisiz) VEYA
-- { role='owner'|'member', grade, rankId?, rankLabel, isLeader, isManagement, perms }
function FacRanks.ResolveFor(characterId, factionId)
    if not characterId then return nil end
    local def = Fac.Get(factionId)
    if not def then return nil end

    if def.ownerCharId == characterId then
        -- Owner gerçek en üst rütbeyi taşır — "Sahip" gibi teknik bir etiket
        -- YOK (kullanıcı kararı: gerçekçi suç örgütü tasviri, rütbesi neyse o).
        local leaderRank = FacRanks.GetLeaderRank(def.id)
        return {
            role = 'owner', grade = OWNER_GRADE, rankId = leaderRank and leaderRank.id or nil,
            rankLabel = leaderRank and leaderRank.label or 'Lider', isLeader = true, isManagement = true,
            perms = allPermissions(),
        }
    end

    local row = MySQL.single.await(
        [[SELECT m.rank_id, r.grade_level, r.label AS rank_label, r.is_leader, r.is_management, r.permissions
          FROM faction_members m
          LEFT JOIN faction_ranks r ON r.id = m.rank_id
          WHERE m.faction_id = ? AND m.character_id = ? AND m.is_active = 1]],
        { def.id, characterId })
    if not row then return nil end

    -- Dangling rank_id savunması (review N9): rank satırı yoksa yetki YOK.
    if not row.grade_level then
        return {
            role = 'member', grade = 0, rankId = row.rank_id,
            rankLabel = 'Tanımsız Rank', isLeader = false, isManagement = false,
            perms = {},
        }
    end

    return {
        role = 'member', grade = row.grade_level, rankId = row.rank_id,
        rankLabel = row.rank_label,
        isLeader = DbBool(row.is_leader), isManagement = DbBool(row.is_management),
        perms = permsForRankRow({ is_leader = row.is_leader, permissions = row.permissions }),
    }
end

function FacRanks.HasPermission(characterId, factionId, permission)
    local resolved = FacRanks.ResolveFor(characterId, factionId)
    if not resolved then return false end
    return resolved.perms[stripPrefix(permission)] == true
end

-- ── Varsayılan şablon (faccreate) ─────────────────────────────────────────────
-- Dönüş: true | false (çağıran faction'ı geri alır — ranksız faction kalmaz).

function FacRanks.CreateDefaults(factionId)
    for _, tpl in ipairs(Config.DefaultRanks) do
        local ok = pcall(function()
            MySQL.insert.await(
                [[INSERT INTO faction_ranks (faction_id, grade_level, name, label, is_leader, is_management, permissions)
                  VALUES (?,?,?,?,?,?,?)]],
                { factionId, tpl.grade, tpl.name, tpl.label,
                  tpl.isLeader and 1 or 0, tpl.isManagement and 1 or 0,
                  json.encode(tpl.perms or {}) })
        end)
        if not ok then return false end
    end
    return true
end

-- YIKICI, admin-only (kullanıcı kararı: eski 6-kademeli şablonu yeni R1-R20
-- şablonuna sıfırlama aracı). Mevcut TÜM ranklar SİLİNİR, Config.DefaultRanks'
-- ten taze kurulur; rank_id'si artık dangling kalan aktif üyeler EN DÜŞÜK yeni
-- ranka (R1) taşınır — admin/lider sonrasında /facmemberrank veya panelden
-- terfi ile doğru ranklara yeniden dağıtır. Owner etkilenmez (satırsız model).
function FacRanks.ResetToDefaults(source, factionId, reason)
    local def = Fac.Get(factionId)
    if not def then return false, 'Örgüt bulunamadı.' end

    local oldCount = #FacRanks.GetAll(def.id)
    MySQL.update('DELETE FROM faction_ranks WHERE faction_id = ?', { def.id })

    if not FacRanks.CreateDefaults(def.id) then
        return false, 'DB hatası: yeni rank şablonu kurulamadı — örgüt RANKSIZ kaldı, elle düzelt (/facrankadd).'
    end

    local lowest = MySQL.single.await(
        'SELECT id FROM faction_ranks WHERE faction_id = ? ORDER BY grade_level ASC LIMIT 1', { def.id })
    local movedMembers = 0
    if lowest then
        movedMembers = MySQL.update.await(
            'UPDATE faction_members SET rank_id = ? WHERE faction_id = ? AND is_active = 1',
            { lowest.id, def.id }) or 0
    end

    FacLog({
        logType = 'admin', factionId = def.id, action = 'ranks_reset_to_default',
        actorSource = source, reason = reason,
        oldValue = { rankCount = oldCount },
        newValue = { rankCount = #Config.DefaultRanks, movedMembersToLowest = movedMembers },
    })
    return true
end

-- ── Rank CRUD (admin) ────────────────────────────────────────────────────────

function FacRanks.Add(source, factionId, gradeLevel, label, reason)
    local def = Fac.Get(factionId)
    if not def then return false, 'Örgüt bulunamadı.' end
    gradeLevel = tonumber(gradeLevel)
    if not gradeLevel or gradeLevel < 1 or gradeLevel > 998 or gradeLevel ~= math.floor(gradeLevel) then
        return false, 'Geçersiz grade (1-998 tam sayı; 999 owner için ayrılmıştır).'
    end
    -- Dostane duplicate ön-kontrolü (review N4)
    if FacRanks.GetByGrade(def.id, gradeLevel) then
        return false, ('Grade %d zaten tanımlı. Mevcut ranklar: /facranks %d'):format(gradeLevel, def.id)
    end

    local name = tostring(label):lower():gsub('[^a-z0-9_]', ''):sub(1, 50)
    if name == '' then name = 'rank' .. gradeLevel end

    local insertId = MySQL.insert.await(
        [[INSERT INTO faction_ranks (faction_id, grade_level, name, label, permissions)
          VALUES (?,?,?,?,?)]],
        { def.id, gradeLevel, name, label, json.encode({ view_panel = true }) })
    if not insertId then return false, 'DB hatası: rank eklenemedi.' end

    FacLog({
        logType = 'admin', factionId = def.id, action = 'rank_created',
        actorSource = source, reason = reason,
        newValue = { grade = gradeLevel, label = label },
    })
    return true
end

function FacRanks.Delete(source, factionId, gradeLevel, reason)
    local def = Fac.Get(factionId)
    if not def then return false, 'Örgüt bulunamadı.' end
    local rank = FacRanks.GetByGrade(def.id, gradeLevel)
    if not rank then return false, 'Bu grade tanımlı değil.' end

    -- Güvenli seçenek (spec 3): üyesi olan rank SİLİNEMEZ — sessiz toplu
    -- rank kayması yerine admin önce üyeleri taşır.
    if DbBool(rank.is_leader) then return false, 'Lider rank silinemez.' end
    local cnt = MySQL.single.await(
        'SELECT COUNT(*) AS cnt FROM faction_members WHERE rank_id = ? AND is_active = 1', { rank.id })
    if cnt and cnt.cnt > 0 then
        return false, ('Bu rankta %d aktif üye var — önce taşı: /facmemberrank %d [citizenid] [grade]'):format(cnt.cnt, def.id)
    end

    MySQL.update('DELETE FROM faction_ranks WHERE id = ?', { rank.id })
    FacLog({
        logType = 'admin', factionId = def.id, action = 'rank_deleted',
        actorSource = source, reason = reason,
        oldValue = { grade = rank.grade_level, label = rank.label },
    })
    return true
end

-- Rütbe sırası değiştirme (spec 24). Hedef grade boşsa basit UPDATE; doluysa
-- SWAP — geçici değer `-grade` DEĞİL (iki eşzamanlı swap aynı işareti seçip
-- çakışabilir, review #4): os.time()+math.random ile türetilmiş benzersiz bir
-- negatif değere taşınır, sonra iki rank karşılıklı yerleştirilir. Nadir/
-- admin-only bir komut olduğundan tam MySQL.transaction yerine bu teknik
-- yeterli kabul edilir.
function FacRanks.ChangeGrade(source, factionId, oldGrade, newGrade, reason)
    local def = Fac.Get(factionId)
    if not def then return false, 'Örgüt bulunamadı.' end
    newGrade = tonumber(newGrade)
    if not newGrade or newGrade < 1 or newGrade > 998 or newGrade ~= math.floor(newGrade) then
        return false, 'Geçersiz hedef grade (1-998 tam sayı; 999 owner için ayrılmıştır).'
    end

    local rank = FacRanks.GetByGrade(def.id, oldGrade)
    if not rank then return false, 'Bu grade tanımlı değil.' end
    if rank.grade_level == newGrade then return false, 'Rank zaten bu grade\'de.' end

    local occupant = FacRanks.GetByGrade(def.id, newGrade)
    if occupant then
        -- Swap: benzersiz geçici negatif değer üzerinden takas.
        local tempGrade = -(100000 + math.random(1, 99999))
        MySQL.update('UPDATE faction_ranks SET grade_level = ? WHERE id = ?', { tempGrade, rank.id })
        MySQL.update('UPDATE faction_ranks SET grade_level = ? WHERE id = ?', { rank.grade_level, occupant.id })
        MySQL.update('UPDATE faction_ranks SET grade_level = ? WHERE id = ?', { newGrade, rank.id })
    else
        MySQL.update('UPDATE faction_ranks SET grade_level = ? WHERE id = ?', { newGrade, rank.id })
    end

    FacLog({
        logType = 'admin', factionId = def.id, action = 'rank_grade_changed',
        actorSource = source, reason = reason,
        oldValue = { grade = oldGrade, label = rank.label },
        newValue = { grade = newGrade, swappedWith = occupant and occupant.label or nil },
    })
    return true
end

-- Rütbe adı değişikliği (kullanıcı kararı: R1-R20 varsayılan şablonu somut
-- isimlerle özelleştirilebilmeli). actor: { charId, name, source, isAdmin } —
-- hem /facranklabel admin komutu hem panelin manage_ranks yetkili aksiyonu
-- (ACTIONS.renameRank) aynı fonksiyondan geçer; logType actor.isAdmin'e göre.
function FacRanks.SetLabel(actor, factionId, gradeLevel, newLabel)
    local def = Fac.Get(factionId)
    if not def then return false, 'Örgüt bulunamadı.' end
    local rank = FacRanks.GetByGrade(def.id, gradeLevel)
    if not rank then return false, 'Bu grade tanımlı değil.' end

    newLabel = tostring(newLabel or ''):sub(1, 50)
    if newLabel == '' then return false, 'Rütbe adı boş olamaz.' end

    local old = rank.label
    MySQL.update('UPDATE faction_ranks SET label = ? WHERE id = ?', { newLabel, rank.id })
    FacLog({
        logType = actor.isAdmin and 'admin' or 'action', factionId = def.id, action = 'rank_label_changed',
        actorCharId = actor.charId, actorName = actor.name, actorSource = actor.source,
        oldValue = { grade = gradeLevel, label = old }, newValue = { grade = gradeLevel, label = newLabel },
    })
    return true
end

function FacRanks.SetPermission(source, factionId, gradeLevel, permission, enabled)
    local def = Fac.Get(factionId)
    if not def then return false, 'Örgüt bulunamadı.' end
    local rank = FacRanks.GetByGrade(def.id, gradeLevel)
    if not rank then return false, 'Bu grade tanımlı değil.' end

    permission = stripPrefix(tostring(permission))
    local valid = false
    for _, p in ipairs(Config.PermissionCatalog) do
        if p == permission then valid = true break end
    end
    if not valid then
        return false, 'Geçersiz permission. Katalog: ' .. table.concat(Config.PermissionCatalog, ', ')
    end

    local perms = {}
    if rank.permissions then
        local ok, decoded = pcall(json.decode, rank.permissions)
        if ok and type(decoded) == 'table' then perms = decoded end
    end
    local old = perms[permission] == true
    perms[permission] = enabled and true or nil

    MySQL.update('UPDATE faction_ranks SET permissions = ? WHERE id = ?',
        { json.encode(perms), rank.id })
    FacLog({
        logType = 'admin', factionId = def.id, action = 'rank_permission_changed',
        actorSource = source,
        oldValue = { grade = gradeLevel, perm = permission, value = old },
        newValue = { grade = gradeLevel, perm = permission, value = enabled == true },
    })
    return true
end

function FacRanks.SetFlag(source, factionId, gradeLevel, flag, enabled)
    local def = Fac.Get(factionId)
    if not def then return false, 'Örgüt bulunamadı.' end
    local rank = FacRanks.GetByGrade(def.id, gradeLevel)
    if not rank then return false, 'Bu grade tanımlı değil.' end
    if flag ~= 'leader' and flag ~= 'management' then
        return false, 'Geçersiz bayrak (leader/management).'
    end

    -- Son is_leader bayrağı KALDIRILAMAZ (review N3 — lidersiz faction kalmaz).
    if flag == 'leader' and not enabled and DbBool(rank.is_leader) then
        local leaders = MySQL.single.await(
            'SELECT COUNT(*) AS cnt FROM faction_ranks WHERE faction_id = ? AND is_leader = 1', { def.id })
        if leaders and leaders.cnt <= 1 then
            return false, 'Son lider rankının bayrağı kaldırılamaz.'
        end
    end

    local col = (flag == 'leader') and 'is_leader' or 'is_management'
    local old = (flag == 'leader') and DbBool(rank.is_leader) or DbBool(rank.is_management)
    MySQL.update(('UPDATE faction_ranks SET %s = ? WHERE id = ?'):format(col),
        { enabled and 1 or 0, rank.id })
    FacLog({
        logType = 'admin', factionId = def.id, action = 'rank_flag_changed',
        actorSource = source,
        oldValue = { grade = gradeLevel, flag = flag, value = old },
        newValue = { grade = gradeLevel, flag = flag, value = enabled == true },
    })
    return true
end
