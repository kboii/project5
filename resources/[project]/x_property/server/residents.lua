-- x_property - Resident / rol / permission sistemi
-- Owner, residents tablosunda TUTULMAZ: properties.owner_char_id tek gerçek
-- kaynak, owner her permission'a örtük sahiptir. Diğer herkes
-- property_residents satırı + Config.Roles rol haritası (+ satır bazlı JSON
-- permission override) üzerinden yetkilenir.
-- (x_business/server/employees.lua motorunun housing uyarlaması.)
--
-- TÜM yetki kararları server-side'dır — client'ın "ben residentım" demesinin
-- hiçbir hükmü yoktur.

PropResidents = PropResidents or {}

-- ── Sorgular ──────────────────────────────────────────────────────────────────

-- Aktif resident satırı (yoksa nil). is_active=0 satırlar "eski resident"dır.
function PropResidents.GetRow(propertyId, characterId)
    return MySQL.single.await(
        'SELECT * FROM property_residents WHERE property_id = ? AND character_id = ? AND is_active = 1',
        { tonumber(propertyId), characterId })
end

function PropResidents.GetAll(propertyId)
    return MySQL.query.await(
        'SELECT character_id, character_name, role, added_by_name, added_at FROM property_residents WHERE property_id = ? AND is_active = 1 ORDER BY added_at ASC',
        { tonumber(propertyId) }) or {}
end

-- Karakterin resident olduğu mülkler (export'lar için).
function PropResidents.GetPropertiesOf(characterId)
    return MySQL.query.await(
        [[SELECT r.property_id, r.role, p.name, p.property_type, p.status
          FROM property_residents r
          JOIN properties p ON p.id = r.property_id AND p.deleted_at IS NULL
          WHERE r.character_id = ? AND r.is_active = 1]],
        { characterId }) or {}
end

-- ── Permission çözümü ─────────────────────────────────────────────────────────

-- Rolün permission seti + satır bazlı JSON override birleşimi.
local function permsForRow(row)
    local perms = {}
    for k, v in pairs(Config.Roles[row.role] or {}) do perms[k] = v end
    if row.permissions then
        local ok, extra = pcall(json.decode, row.permissions)
        if ok and type(extra) == 'table' then
            for k, v in pairs(extra) do perms[k] = v end
        end
    end
    return perms
end

-- Owner → her permission true. Diğerleri: aktif resident satırının çözülmüş seti.
function PropResidents.HasPermission(characterId, propertyId, permission)
    if not characterId then return false end
    local def = Prop.Get(propertyId)
    if not def then return false end
    if def.ownerCharId == characterId then return true end

    local row = PropResidents.GetRow(propertyId, characterId)
    if not row then return false end
    return permsForRow(row)[permission] == true
end

-- Panel için: aktörün tüm permission seti (+ rolü). Owner'a katalogdaki her
-- şey verilir — UI buton görünürlüğü bunun üzerinden çizilir (asıl karar yine
-- her aksiyonda server'da).
local ALL_PERMISSIONS = {
    'enter_property', 'lock_unlock', 'manage_residents',
    'access_stash', 'access_wardrobe', 'place_furniture',
    'remove_furniture', 'access_garage',
}

function PropResidents.ResolvePermissions(characterId, propertyId)
    local def = Prop.Get(propertyId)
    if not def then return nil, nil end
    if def.ownerCharId == characterId then
        local perms = {}
        for _, p in ipairs(ALL_PERMISSIONS) do perms[p] = true end
        return 'owner', perms
    end
    local row = PropResidents.GetRow(propertyId, characterId)
    if not row then return nil, nil end
    return row.role, permsForRow(row)
end

-- Rank: aktör yalnızca kendi rank'inin ALTINDAKİ rolleri yönetebilir.
function PropResidents.RankOf(role)
    return Config.RoleRanks[role] or 0
end

local function isAssignableRole(role)
    for _, r in ipairs(Config.AssignableRoles) do
        if r == role then return true end
    end
    return false
end

-- ── Mutasyonlar ───────────────────────────────────────────────────────────────
-- actor: { charId, name, rank, source, isAdmin } — panel yolunda gerçek aktör;
-- admin/export yolunda rank=999.
-- Dönüş: true | false, Türkçe hata mesajı

function PropResidents.Add(propertyId, targetCharId, targetName, role, actor)
    local def = Prop.Get(propertyId)
    if not def then return false, 'Mülk bulunamadı.' end
    role = role or 'resident'
    if not isAssignableRole(role) then return false, 'Geçersiz rol (co_owner/resident/guest).' end
    if actor.rank <= PropResidents.RankOf(role) then return false, 'Bu rolü atama yetkin yok.' end
    if def.ownerCharId == targetCharId then return false, 'Mülk sahibi zaten tüm yetkilere sahip.' end

    -- Aynı karakter aynı mülke iki kez eklenemez: aktif satır varsa red,
    -- pasif (eski resident) satır varsa yeniden aktive edilir.
    local existing = MySQL.single.await(
        'SELECT id, is_active FROM property_residents WHERE property_id = ? AND character_id = ?',
        { def.id, targetCharId })
    if existing then
        if DbBool(existing.is_active) then return false, 'Bu kişi zaten resident.' end
        MySQL.update(
            [[UPDATE property_residents SET is_active = 1, role = ?, character_name = ?,
              added_by_char_id = ?, added_by_name = ?, added_at = NOW(), permissions = NULL
              WHERE id = ?]],
            { role, targetName, actor.charId, actor.name, existing.id })
    else
        MySQL.insert(
            [[INSERT INTO property_residents
                (property_id, character_id, character_name, role, added_by_char_id, added_by_name)
              VALUES (?,?,?,?,?,?)]],
            { def.id, targetCharId, targetName, role, actor.charId, actor.name })
    end

    PropLog({
        logType = actor.isAdmin and 'admin' or 'action',
        propertyId = def.id, action = 'resident_added',
        actorCharId = actor.charId, actorName = actor.name, actorSource = actor.source,
        targetCharId = targetCharId, targetName = targetName,
        newValue = { role = role },
    })
    return true
end

function PropResidents.Remove(propertyId, targetCharId, actor, reason)
    local def = Prop.Get(propertyId)
    if not def then return false, 'Mülk bulunamadı.' end

    local row = PropResidents.GetRow(propertyId, targetCharId)
    if not row then return false, 'Bu kişi resident değil.' end
    if actor.rank <= PropResidents.RankOf(row.role) then return false, 'Bu kişiyi çıkarma yetkin yok.' end

    MySQL.update('UPDATE property_residents SET is_active = 0 WHERE id = ?', { row.id })
    PropLog({
        logType = actor.isAdmin and 'admin' or 'action',
        propertyId = def.id, action = 'resident_removed',
        actorCharId = actor.charId, actorName = actor.name, actorSource = actor.source,
        targetCharId = targetCharId, targetName = row.character_name,
        oldValue = { role = row.role }, reason = reason,
    })
    return true
end

function PropResidents.SetRole(propertyId, targetCharId, newRole, actor)
    local def = Prop.Get(propertyId)
    if not def then return false, 'Mülk bulunamadı.' end
    if not isAssignableRole(newRole) then return false, 'Geçersiz rol.' end

    local row = PropResidents.GetRow(propertyId, targetCharId)
    if not row then return false, 'Bu kişi resident değil.' end
    if row.role == newRole then return false, 'Kişi zaten bu rolde.' end
    -- Hem mevcut rolü hem hedef rolü yönetebilmeli.
    if actor.rank <= PropResidents.RankOf(row.role) or actor.rank <= PropResidents.RankOf(newRole) then
        return false, 'Bu rol değişikliğini yapma yetkin yok.'
    end

    MySQL.update('UPDATE property_residents SET role = ? WHERE id = ?', { newRole, row.id })
    PropLog({
        logType = actor.isAdmin and 'admin' or 'action',
        propertyId = def.id, action = 'resident_role_changed',
        actorCharId = actor.charId, actorName = actor.name, actorSource = actor.source,
        targetCharId = targetCharId, targetName = row.character_name,
        oldValue = row.role, newValue = newRole,
    })
    return true
end

-- Sahiplik değişiminde household sıfırlama (satın alma + /propowner çağırır).
-- Review bulgusu C7: eski ev halkının satırları yeni sahibin evine taşınmaz.
function PropResidents.DeactivateAll(propertyId, actorSource, reasonAction)
    local affected = MySQL.update.await(
        'UPDATE property_residents SET is_active = 0 WHERE property_id = ? AND is_active = 1',
        { tonumber(propertyId) }) or 0
    if affected > 0 then
        PropLog({
            logType = 'action', propertyId = propertyId, action = 'residents_cleared',
            actorSource = actorSource,
            newValue = { count = affected, trigger = reasonAction },
        })
    end
    return affected
end
