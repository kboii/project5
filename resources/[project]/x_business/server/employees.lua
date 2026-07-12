-- x_business - Çalışan / rol / permission sistemi
-- Owner, employees tablosunda TUTULMAZ: businesses.owner_character_id tek
-- gerçek kaynak, owner her permission'a örtük sahiptir. Diğer herkes
-- business_employees satırı + Config.Roles rol haritası (+ satır bazlı JSON
-- permission override, future-ready) üzerinden yetkilenir.
--
-- TÜM yetki kararları server-side'dır — client'ın "ben managerım" demesinin
-- hiçbir hükmü yoktur (management.lua her aksiyonda buradaki
-- BizEmployees.HasPermission'ı çağırır).

BizEmployees = BizEmployees or {}

-- ── Sorgular ──────────────────────────────────────────────────────────────────

-- Aktif çalışan satırı (yoksa nil). is_active=0 satırlar "eski çalışan"dır.
function BizEmployees.GetRow(businessId, characterId)
    return MySQL.single.await(
        'SELECT * FROM business_employees WHERE business_id = ? AND character_id = ? AND is_active = 1',
        { tonumber(businessId), characterId })
end

function BizEmployees.GetAll(businessId)
    return MySQL.query.await(
        'SELECT character_id, character_name, role, hired_by_name, hired_at FROM business_employees WHERE business_id = ? AND is_active = 1 ORDER BY hired_at ASC',
        { tonumber(businessId) }) or {}
end

function BizEmployees.CountActive(businessId)
    local row = MySQL.single.await(
        'SELECT COUNT(*) AS cnt FROM business_employees WHERE business_id = ? AND is_active = 1',
        { tonumber(businessId) })
    return row and row.cnt or 0
end

-- Karakterin çalıştığı işletmeler (export'lar için).
function BizEmployees.GetBusinessesOf(characterId)
    return MySQL.query.await(
        [[SELECT e.business_id, e.role, b.name, b.type, b.status
          FROM business_employees e
          JOIN businesses b ON b.id = e.business_id AND b.deleted_at IS NULL
          WHERE e.character_id = ? AND e.is_active = 1]],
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

-- Owner → her permission true. Diğerleri: aktif çalışan satırının çözülmüş seti.
function BizEmployees.HasPermission(characterId, businessId, permission)
    if not characterId then return false end
    local def = Biz.Get(businessId)
    if not def then return false end
    if def.ownerCharId == characterId then return true end

    local row = BizEmployees.GetRow(businessId, characterId)
    if not row then return false end
    return permsForRow(row)[permission] == true
end

-- Panel için: aktörün tüm permission seti (+ rolü). Owner'a katalogdaki her
-- şey verilir — UI buton görünürlüğü bunun üzerinden çizilir (asıl karar yine
-- her aksiyonda server'da).
local ALL_PERMISSIONS = {
    'access_management', 'manage_employees', 'edit_business_info',
    'toggle_blip', 'toggle_public',
    'access_storage', 'access_register', 'access_stock', 'create_invoice',
}

function BizEmployees.ResolvePermissions(characterId, businessId)
    local def = Biz.Get(businessId)
    if not def then return nil, nil end
    if def.ownerCharId == characterId then
        local perms = {}
        for _, p in ipairs(ALL_PERMISSIONS) do perms[p] = true end
        return 'owner', perms
    end
    local row = BizEmployees.GetRow(businessId, characterId)
    if not row then return nil, nil end
    return row.role, permsForRow(row)
end

-- Rank: aktör yalnızca kendi rank'inin ALTINDAKİ rolleri yönetebilir.
function BizEmployees.RankOf(role)
    return Config.RoleRanks[role] or 0
end

local function isAssignableRole(role)
    for _, r in ipairs(Config.AssignableRoles) do
        if r == role then return true end
    end
    return false
end

-- ── Mutasyonlar ───────────────────────────────────────────────────────────────
-- actor: { charId, name, rank } — panel yolunda gerçek aktör; admin/export
-- yolunda rank=999 (her rolü yönetebilir).
-- Dönüş: true | false, Türkçe hata mesajı

function BizEmployees.Hire(businessId, targetCharId, targetName, role, actor)
    local def = Biz.Get(businessId)
    if not def then return false, 'İşletme bulunamadı.' end
    role = role or 'employee'
    if not isAssignableRole(role) then return false, 'Geçersiz rol.' end
    if actor.rank <= BizEmployees.RankOf(role) then return false, 'Bu rolü atama yetkin yok.' end
    if def.ownerCharId == targetCharId then return false, 'İşletme sahibi zaten tüm yetkilere sahip.' end

    local limit = def.employeeLimit or Config.DefaultEmployeeLimit
    if BizEmployees.CountActive(businessId) >= limit then
        return false, ('Çalışan limiti dolu (%d).'):format(limit)
    end

    -- Aynı karakter aynı işletmeye iki kez eklenemez: aktif satır varsa red,
    -- pasif (eski çalışan) satır varsa yeniden aktive edilir.
    local existing = MySQL.single.await(
        'SELECT id, is_active FROM business_employees WHERE business_id = ? AND character_id = ?',
        { def.id, targetCharId })
    if existing then
        if DbBool(existing.is_active) then return false, 'Bu kişi zaten çalışan.' end
        MySQL.update(
            [[UPDATE business_employees SET is_active = 1, role = ?, character_name = ?,
              hired_by_character_id = ?, hired_by_name = ?, hired_at = NOW(), permissions = NULL
              WHERE id = ?]],
            { role, targetName, actor.charId, actor.name, existing.id })
    else
        MySQL.insert(
            [[INSERT INTO business_employees
                (business_id, character_id, character_name, role, hired_by_character_id, hired_by_name)
              VALUES (?,?,?,?,?,?)]],
            { def.id, targetCharId, targetName, role, actor.charId, actor.name })
    end

    BizLog({
        logType = actor.isAdmin and 'admin' or 'action',
        businessId = def.id, action = 'employee_hired',
        actorCharId = actor.charId, actorName = actor.name, actorSource = actor.source,
        targetCharId = targetCharId, targetName = targetName,
        newValue = { role = role },
    })
    return true
end

function BizEmployees.Fire(businessId, targetCharId, actor, reason)
    local def = Biz.Get(businessId)
    if not def then return false, 'İşletme bulunamadı.' end

    local row = BizEmployees.GetRow(businessId, targetCharId)
    if not row then return false, 'Bu kişi çalışan değil.' end
    if actor.rank <= BizEmployees.RankOf(row.role) then return false, 'Bu kişiyi çıkarma yetkin yok.' end

    MySQL.update('UPDATE business_employees SET is_active = 0 WHERE id = ?', { row.id })
    BizLog({
        logType = actor.isAdmin and 'admin' or 'action',
        businessId = def.id, action = 'employee_fired',
        actorCharId = actor.charId, actorName = actor.name, actorSource = actor.source,
        targetCharId = targetCharId, targetName = row.character_name,
        oldValue = { role = row.role }, reason = reason,
    })
    return true
end

function BizEmployees.SetRole(businessId, targetCharId, newRole, actor)
    local def = Biz.Get(businessId)
    if not def then return false, 'İşletme bulunamadı.' end
    if not isAssignableRole(newRole) then return false, 'Geçersiz rol.' end

    local row = BizEmployees.GetRow(businessId, targetCharId)
    if not row then return false, 'Bu kişi çalışan değil.' end
    if row.role == newRole then return false, 'Kişi zaten bu rolde.' end
    -- Hem mevcut rolü hem hedef rolü yönetebilmeli.
    if actor.rank <= BizEmployees.RankOf(row.role) or actor.rank <= BizEmployees.RankOf(newRole) then
        return false, 'Bu rol değişikliğini yapma yetkin yok.'
    end

    MySQL.update('UPDATE business_employees SET role = ? WHERE id = ?', { newRole, row.id })
    BizLog({
        logType = actor.isAdmin and 'admin' or 'action',
        businessId = def.id, action = 'employee_role_changed',
        actorCharId = actor.charId, actorName = actor.name, actorSource = actor.source,
        targetCharId = targetCharId, targetName = row.character_name,
        oldValue = row.role, newValue = newRole,
    })
    return true
end
