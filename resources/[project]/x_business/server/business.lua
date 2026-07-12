-- x_business - İşletme entity'si: cache + CRUD + broadcast
-- x_bank/server/branches.lua deseninin çok-noktalı genellemesi: DB'den yükle,
-- bellek cache'inde tut, her mutasyonda DB + cache + client broadcast + log.
--
-- Cache'te deleted_at IS NULL olan HER işletme tutulur (inactive/suspended
-- dahil) — zone/panel/blip kararları status'a bakarak verilir.

Biz = Biz or {}
Biz.cache = {}          -- id -> def
Biz.loaded = false

-- ── Def yapısı ────────────────────────────────────────────────────────────────

local function buildDef(row)
    local meta = nil
    if row.metadata then
        local ok, decoded = pcall(json.decode, row.metadata)
        meta = ok and decoded or nil
    end
    return {
        id             = row.id,
        name           = row.name,
        label          = row.label,
        type           = row.type,
        description    = row.description,
        ownerCharId    = row.owner_character_id,
        ownerName      = row.owner_name,
        status         = row.status,
        publicVisible  = DbBool(row.public_visible),
        blipEnabled    = DbBool(row.blip_enabled),
        blipSprite     = row.blip_sprite,
        blipColor      = row.blip_color,
        blipScale      = row.blip_scale,
        blipShortRange = DbBool(row.blip_short_range),
        interiorType   = row.interior_type,
        interiorId     = row.interior_id,
        employeeLimit  = row.employee_limit,
        metadata       = meta,
        points         = {},   -- pointType -> { x, y, z, heading, radius } (points.lua doldurur)
    }
end

-- Client'a giden veri: owner/çalışan bilgisi YAYINLANMAZ (panel verisi
-- açılışta server'dan gelir) — sadece zone/blip kurmaya yetecek alanlar.
function Biz.ToNet(def)
    local points = {}
    for pType, p in pairs(def.points) do
        points[pType] = { x = p.x, y = p.y, z = p.z, heading = p.heading, radius = p.radius }
    end
    return {
        id             = def.id,
        name           = def.name,
        label          = def.label,
        type           = def.type,
        status         = def.status,
        -- Görünen sahip ADI (owner_character_id DEĞİL) — dünya etiketinde
        -- "Sahip: X" göstermek için (x_property'deki aynı kararla tutarlı).
        ownerName      = def.ownerName,
        publicVisible  = def.publicVisible,
        blipEnabled    = def.blipEnabled,
        blipSprite     = def.blipSprite,
        blipColor      = def.blipColor,
        blipScale      = def.blipScale,
        blipShortRange = def.blipShortRange,
        interiorType   = def.interiorType,
        points         = points,
    }
end

local function allNetDefs()
    local list = {}
    for _, def in pairs(Biz.cache) do
        list[#list + 1] = Biz.ToNet(def)
    end
    return list
end

-- ── Broadcast ─────────────────────────────────────────────────────────────────

function Biz.SyncAll(target)
    TriggerClientEvent('x_business:client:syncBusinesses', target or -1, allNetDefs())
end

function Biz.BroadcastUpsert(businessId)
    local def = Biz.cache[tonumber(businessId)]
    if def then
        TriggerClientEvent('x_business:client:upsertBusiness', -1, Biz.ToNet(def))
    end
end

function Biz.BroadcastRemove(businessId)
    TriggerClientEvent('x_business:client:removeBusiness', -1, tonumber(businessId))
end

-- ── Yükleme ───────────────────────────────────────────────────────────────────

function Biz.LoadAll()
    local rows = MySQL.query.await('SELECT * FROM businesses WHERE deleted_at IS NULL', {}) or {}
    Biz.cache = {}
    for _, row in ipairs(rows) do
        Biz.cache[row.id] = buildDef(row)
    end

    local points = MySQL.query.await(
        'SELECT p.* FROM business_points p JOIN businesses b ON b.id = p.business_id AND b.deleted_at IS NULL', {}) or {}
    for _, p in ipairs(points) do
        local def = Biz.cache[p.business_id]
        if def then
            def.points[p.point_type] = {
                x = p.pos_x, y = p.pos_y, z = p.pos_z,
                heading = p.heading, radius = p.radius,
            }
        end
    end

    Biz.loaded = true
    Biz.SyncAll()
    if Config.Debug then
        print(('[x_business] %d işletme yüklendi.'):format(#rows))
    end
end

-- ── Yardımcılar ───────────────────────────────────────────────────────────────

function Biz.Get(businessId)
    return Biz.cache[tonumber(businessId)]
end

function Biz.TypeDef(typeName)
    return Config.Types[typeName] or Config.Types.custom
end

function Biz.IsValidType(typeName)
    return Config.Types[typeName] ~= nil
end

function Biz.IsValidStatus(status)
    return status == 'active' or status == 'inactive' or status == 'suspended'
end

-- ── CRUD ──────────────────────────────────────────────────────────────────────

-- Oluşturma: admin'in bulunduğu konum entrance + management başlangıç noktası
-- olur (branchcreate emsali); blip verisi tip varsayılanlarından gelir.
-- Dönüş: businessId | nil, errMsg
function Biz.Create(source, typeName, name)
    if not Biz.IsValidType(typeName) then typeName = 'custom' end
    local typeDef = Biz.TypeDef(typeName)

    local ped     = GetPlayerPed(source)
    local coords  = GetEntityCoords(ped)
    local heading = GetEntityHeading(ped)

    local insertId = MySQL.insert.await(
        [[INSERT INTO businesses (name, type, blip_sprite, blip_color, created_by_license, created_by_name)
          VALUES (?,?,?,?,?,?)]],
        { name, typeName, typeDef.blipSprite, typeDef.blipColor,
          GetPlayerLicense(source), GetCharacterName(source) })
    if not insertId then return nil, 'DB hatası: işletme kaydedilemedi.' end

    local row = MySQL.single.await('SELECT * FROM businesses WHERE id = ?', { insertId })
    if not row then return nil, 'DB hatası: kayıt okunamadı.' end
    Biz.cache[insertId] = buildDef(row)

    -- Başlangıç noktaları (Points modülü points.lua'da)
    BizPoints.Set(insertId, 'entrance', coords, heading)
    BizPoints.Set(insertId, 'management', coords, heading)

    Biz.BroadcastUpsert(insertId)
    BizLog({
        logType = 'admin', businessId = insertId, action = 'business_created',
        actorSource = source, newValue = { name = name, type = typeName },
    })
    return insertId, nil
end

-- Soft delete: deleted_at damgalanır, cache'ten ve client'lardan kaldırılır.
function Biz.SoftDelete(source, businessId, reason)
    local def = Biz.Get(businessId)
    if not def then return false, 'İşletme bulunamadı.' end

    MySQL.update('UPDATE businesses SET deleted_at = NOW() WHERE id = ?', { def.id })
    BizLog({
        logType = 'admin', businessId = def.id, action = 'business_deleted',
        actorSource = source, reason = reason,
        oldValue = { name = def.name, type = def.type, owner = def.ownerCharId },
    })
    Biz.cache[def.id] = nil
    Biz.BroadcastRemove(def.id)
    return true
end

-- Genel alan güncelleyici: DB update → cache update → broadcast → log.
-- fields: { kolonAdi = deger }, cacheApply(def) cache'i günceller.
local function updateBusiness(source, def, action, fields, cacheApply, reason, logType, oldValue, newValue)
    local sets, vals = {}, {}
    for col, val in pairs(fields) do
        sets[#sets + 1] = ('`%s` = ?'):format(col)
        vals[#vals + 1] = val
    end
    vals[#vals + 1] = def.id
    MySQL.update(('UPDATE businesses SET %s WHERE id = ?'):format(table.concat(sets, ', ')), vals)

    cacheApply(def)
    Biz.BroadcastUpsert(def.id)
    BizLog({
        logType = logType or 'admin', businessId = def.id, action = action,
        actorSource = source, reason = reason,
        oldValue = oldValue, newValue = newValue,
    })
end

function Biz.SetStatus(source, businessId, status, reason, logType)
    local def = Biz.Get(businessId)
    if not def then return false, 'İşletme bulunamadı.' end
    if not Biz.IsValidStatus(status) then return false, 'Geçersiz durum (active/inactive/suspended).' end
    local old = def.status
    updateBusiness(source, def, 'status_changed', { status = status },
        function(d) d.status = status end, reason, logType, old, status)
    return true
end

-- Owner atama/değiştirme/silme (targetCharId=nil → owner kaldırılır).
-- Tek log satırı üretir: old_value/new_value eski-yeni sahibi taşır.
function Biz.SetOwner(source, businessId, targetCharId, targetName, reason, logType)
    local def = Biz.Get(businessId)
    if not def then return false, 'İşletme bulunamadı.' end
    local old = { charId = def.ownerCharId, name = def.ownerName }
    updateBusiness(source, def, 'owner_changed',
        { owner_character_id = targetCharId, owner_name = targetName },
        function(d) d.ownerCharId = targetCharId; d.ownerName = targetName end,
        reason, logType, old, { charId = targetCharId, name = targetName })
    return true
end

function Biz.SetName(source, businessId, newName, reason)
    local def = Biz.Get(businessId)
    if not def then return false, 'İşletme bulunamadı.' end
    local old = def.name
    updateBusiness(source, def, 'name_changed', { name = newName },
        function(d) d.name = newName end, reason, 'admin', old, newName)
    return true
end

function Biz.SetType(source, businessId, typeName, reason)
    local def = Biz.Get(businessId)
    if not def then return false, 'İşletme bulunamadı.' end
    if not Biz.IsValidType(typeName) then return false, 'Geçersiz tip. Geçerli tipler için: /bizinfo' end
    local old = def.type
    updateBusiness(source, def, 'type_changed', { type = typeName },
        function(d) d.type = typeName end, reason, 'admin', old, typeName)
    return true
end

-- Owner panelinden açıklama güncelleme (admin değil action logu).
function Biz.SetDescription(source, businessId, description)
    local def = Biz.Get(businessId)
    if not def then return false, 'İşletme bulunamadı.' end
    description = tostring(description or ''):sub(1, 500)
    local old = def.description
    updateBusiness(source, def, 'description_changed', { description = description },
        function(d) d.description = description end, nil, 'action', old, description)
    return true
end

function Biz.SetInterior(source, businessId, interiorType, interiorId, reason)
    local def = Biz.Get(businessId)
    if not def then return false, 'İşletme bulunamadı.' end
    if interiorType ~= 'none' and interiorType ~= 'mlo' and interiorType ~= 'teleport' then
        return false, 'Geçersiz interior tipi (none/mlo/teleport).'
    end
    local old = { type = def.interiorType, id = def.interiorId }
    updateBusiness(source, def, 'interior_changed',
        { interior_type = interiorType, interior_id = interiorId },
        function(d) d.interiorType = interiorType; d.interiorId = interiorId end,
        reason, 'admin', old, { type = interiorType, id = interiorId })
    return true
end

function Biz.SetBlipData(source, businessId, sprite, color, scale, reason)
    local def = Biz.Get(businessId)
    if not def then return false, 'İşletme bulunamadı.' end
    sprite = tonumber(sprite); color = tonumber(color); scale = tonumber(scale)
    if not sprite or sprite < 1 or sprite > 900 then return false, 'Geçersiz sprite (1-900).' end
    if not color or color < 0 or color > 85 then return false, 'Geçersiz renk (0-85).' end
    if not scale or scale <= 0 or scale > 2.0 then return false, 'Geçersiz scale (0-2.0).' end
    local old = { sprite = def.blipSprite, color = def.blipColor, scale = def.blipScale }
    updateBusiness(source, def, 'blip_changed',
        { blip_sprite = sprite, blip_color = color, blip_scale = scale },
        function(d) d.blipSprite = sprite; d.blipColor = color; d.blipScale = scale end,
        reason, 'admin', old, { sprite = sprite, color = color, scale = scale })
    return true
end

-- Blip aç/kapat — hem admin komutu hem owner paneli kullanır (logType ile ayrışır).
function Biz.SetBlipEnabled(source, businessId, enabled, logType)
    local def = Biz.Get(businessId)
    if not def then return false, 'İşletme bulunamadı.' end
    local old = def.blipEnabled
    updateBusiness(source, def, enabled and 'blip_enabled' or 'blip_disabled',
        { blip_enabled = enabled and 1 or 0 },
        function(d) d.blipEnabled = enabled end, nil, logType or 'action', old, enabled)
    return true
end

function Biz.SetPublicVisible(source, businessId, visible, logType)
    local def = Biz.Get(businessId)
    if not def then return false, 'İşletme bulunamadı.' end
    local old = def.publicVisible
    updateBusiness(source, def, visible and 'public_visible_on' or 'public_visible_off',
        { public_visible = visible and 1 or 0 },
        function(d) d.publicVisible = visible end, nil, logType or 'action', old, visible)
    return true
end

function Biz.SetEmployeeLimit(source, businessId, limit, reason)
    local def = Biz.Get(businessId)
    if not def then return false, 'İşletme bulunamadı.' end
    limit = tonumber(limit)
    if not limit or limit < 0 or limit > 200 or limit ~= math.floor(limit) then
        return false, 'Geçersiz limit (0-200 tam sayı).'
    end
    local old = def.employeeLimit
    updateBusiness(source, def, 'employee_limit_changed', { employee_limit = limit },
        function(d) d.employeeLimit = limit end, reason, 'admin', old, limit)
    return true
end
