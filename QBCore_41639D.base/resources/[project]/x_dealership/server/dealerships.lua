-- x_dealership - Galeri entity'si: cache + CRUD + noktalar + broadcast
-- x_business/server/business.lua deseninin birebir uygulaması: DB'den yükle,
-- bellek cache'inde tut, her mutasyonda DB + cache + client broadcast + log.

Dlr = Dlr or {}
Dlr.cache = {}          -- id -> def
Dlr.loaded = false

-- ── Def yapısı ────────────────────────────────────────────────────────────────

local function buildDef(row)
    local meta, allowedCats = nil, nil
    if row.metadata then
        local ok, decoded = pcall(json.decode, row.metadata)
        meta = ok and decoded or nil
    end
    if row.allowed_categories then
        local ok, decoded = pcall(json.decode, row.allowed_categories)
        allowedCats = ok and decoded or nil
    end
    return {
        id             = row.id,
        name           = row.name,
        label          = row.label,
        type           = row.type,
        businessId     = row.business_id,
        status         = row.status,
        paymentMethods = row.payment_methods,
        allowedCategories = allowedCats,     -- nil = tüm kategoriler
        blipEnabled    = DbBool(row.blip_enabled),
        blipSprite     = row.blip_sprite,
        blipColor      = row.blip_color,
        blipScale      = row.blip_scale,
        blipShortRange = DbBool(row.blip_short_range),
        metadata       = meta,
        points         = {},   -- pointType -> { x, y, z, heading, radius }
    }
end

-- Client'a giden veri: sadece zone/blip kurmaya yetecek alanlar.
function Dlr.ToNet(def)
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
        paymentMethods = def.paymentMethods,
        blipEnabled    = def.blipEnabled,
        blipSprite     = def.blipSprite,
        blipColor      = def.blipColor,
        blipScale      = def.blipScale,
        blipShortRange = def.blipShortRange,
        points         = points,
    }
end

local function allNetDefs()
    local list = {}
    for _, def in pairs(Dlr.cache) do
        list[#list + 1] = Dlr.ToNet(def)
    end
    return list
end

-- ── Broadcast ─────────────────────────────────────────────────────────────────

function Dlr.SyncAll(target)
    TriggerClientEvent('x_dealership:client:syncDealerships', target or -1, allNetDefs())
end

function Dlr.BroadcastUpsert(dealershipId)
    local def = Dlr.cache[tonumber(dealershipId)]
    if def then
        TriggerClientEvent('x_dealership:client:upsertDealership', -1, Dlr.ToNet(def))
    end
end

function Dlr.BroadcastRemove(dealershipId)
    TriggerClientEvent('x_dealership:client:removeDealership', -1, tonumber(dealershipId))
end

-- ── Yükleme ───────────────────────────────────────────────────────────────────

function Dlr.LoadAll()
    local rows = MySQL.query.await('SELECT * FROM dealerships WHERE deleted_at IS NULL', {}) or {}
    Dlr.cache = {}
    for _, row in ipairs(rows) do
        Dlr.cache[row.id] = buildDef(row)
    end

    local points = MySQL.query.await(
        'SELECT p.* FROM dealership_points p JOIN dealerships d ON d.id = p.dealership_id AND d.deleted_at IS NULL', {}) or {}
    for _, p in ipairs(points) do
        local def = Dlr.cache[p.dealership_id]
        if def then
            def.points[p.point_type] = {
                x = p.pos_x, y = p.pos_y, z = p.pos_z,
                heading = p.heading, radius = p.radius,
            }
        end
    end

    Dlr.loaded = true
    Dlr.SyncAll()
    if Config.Debug then
        print(('[x_dealership] %d galeri yüklendi.'):format(#rows))
    end
end

-- ── Yardımcılar ───────────────────────────────────────────────────────────────

function Dlr.Get(dealershipId)
    return Dlr.cache[tonumber(dealershipId)]
end

function Dlr.TypeDef(typeName)
    return Config.Types[typeName] or Config.Types.custom
end

function Dlr.IsValidType(typeName)
    return Config.Types[typeName] ~= nil
end

-- Galeri bu ödeme yöntemini kabul ediyor mu?
function Dlr.AcceptsPayment(def, method)
    if method ~= 'cash' and method ~= 'bank' then return false end
    return def.paymentMethods == 'both' or def.paymentMethods == method
end

-- ── CRUD ──────────────────────────────────────────────────────────────────────

-- Oluşturma: bulunduğun konum = interaction noktası. preview/purchase_spawn
-- ayrıca /dlrpoint ile tanımlanmalı (komut bunu hatırlatır).
function Dlr.Create(source, typeName, name)
    if not Dlr.IsValidType(typeName) then typeName = 'custom' end
    local typeDef = Dlr.TypeDef(typeName)

    local ped     = GetPlayerPed(source)
    local coords  = GetEntityCoords(ped)
    local heading = GetEntityHeading(ped)

    local insertId = MySQL.insert.await(
        [[INSERT INTO dealerships (name, type, blip_sprite, blip_color, created_by_license, created_by_name)
          VALUES (?,?,?,?,?,?)]],
        { name, typeName, typeDef.blipSprite, typeDef.blipColor,
          GetPlayerLicense(source), GetCharacterName(source) })
    if not insertId then return nil, 'DB hatası: galeri kaydedilemedi.' end

    local row = MySQL.single.await('SELECT * FROM dealerships WHERE id = ?', { insertId })
    if not row then return nil, 'DB hatası: kayıt okunamadı.' end
    Dlr.cache[insertId] = buildDef(row)

    Dlr.SetPoint(insertId, 'interaction', coords, heading)

    Dlr.BroadcastUpsert(insertId)
    DlrLog({
        logType = 'admin', dealershipId = insertId, action = 'dealership_created',
        actorSource = source, newValue = { name = name, type = typeName },
    })
    return insertId, nil
end

function Dlr.SoftDelete(source, dealershipId, reason)
    local def = Dlr.Get(dealershipId)
    if not def then return false, 'Galeri bulunamadı.' end

    MySQL.update('UPDATE dealerships SET deleted_at = NOW() WHERE id = ?', { def.id })
    DlrLog({
        logType = 'admin', dealershipId = def.id, action = 'dealership_deleted',
        actorSource = source, reason = reason,
        oldValue = { name = def.name, type = def.type },
    })
    Dlr.cache[def.id] = nil
    Dlr.BroadcastRemove(def.id)
    return true
end

-- Genel alan güncelleyici: DB → cache → broadcast → log (x_business deseni).
local function updateDealership(source, def, action, fields, cacheApply, reason, logType, oldValue, newValue)
    local sets, vals = {}, {}
    for col, val in pairs(fields) do
        sets[#sets + 1] = ('`%s` = ?'):format(col)
        vals[#vals + 1] = val
    end
    vals[#vals + 1] = def.id
    MySQL.update(('UPDATE dealerships SET %s WHERE id = ?'):format(table.concat(sets, ', ')), vals)

    cacheApply(def)
    Dlr.BroadcastUpsert(def.id)
    DlrLog({
        logType = logType or 'admin', dealershipId = def.id, action = action,
        actorSource = source, reason = reason,
        oldValue = oldValue, newValue = newValue,
    })
end

function Dlr.SetStatus(source, dealershipId, status, reason, logType)
    local def = Dlr.Get(dealershipId)
    if not def then return false, 'Galeri bulunamadı.' end
    if status ~= 'active' and status ~= 'inactive' then return false, 'Geçersiz durum (active/inactive).' end
    local old = def.status
    updateDealership(source, def, 'status_changed', { status = status },
        function(d) d.status = status end, reason, logType, old, status)
    return true
end

function Dlr.SetName(source, dealershipId, newName)
    local def = Dlr.Get(dealershipId)
    if not def then return false, 'Galeri bulunamadı.' end
    local old = def.name
    updateDealership(source, def, 'name_changed', { name = newName },
        function(d) d.name = newName end, nil, 'admin', old, newName)
    return true
end

function Dlr.SetType(source, dealershipId, typeName)
    local def = Dlr.Get(dealershipId)
    if not def then return false, 'Galeri bulunamadı.' end
    if not Dlr.IsValidType(typeName) then return false, 'Geçersiz tip.' end
    local old = def.type
    updateDealership(source, def, 'type_changed', { type = typeName },
        function(d) d.type = typeName end, nil, 'admin', old, typeName)
    return true
end

function Dlr.SetPaymentMethods(source, dealershipId, methods)
    local def = Dlr.Get(dealershipId)
    if not def then return false, 'Galeri bulunamadı.' end
    if methods ~= 'cash' and methods ~= 'bank' and methods ~= 'both' then
        return false, 'Geçersiz ödeme yöntemi (cash/bank/both).'
    end
    local old = def.paymentMethods
    updateDealership(source, def, 'payment_methods_changed', { payment_methods = methods },
        function(d) d.paymentMethods = methods end, nil, 'admin', old, methods)
    return true
end

function Dlr.SetBusinessId(source, dealershipId, businessId)
    local def = Dlr.Get(dealershipId)
    if not def then return false, 'Galeri bulunamadı.' end
    local old = def.businessId
    updateDealership(source, def, 'business_linked', { business_id = businessId },
        function(d) d.businessId = businessId end, nil, 'admin', old, businessId)
    return true
end

function Dlr.SetBlipData(source, dealershipId, sprite, color, scale)
    local def = Dlr.Get(dealershipId)
    if not def then return false, 'Galeri bulunamadı.' end
    sprite = tonumber(sprite); color = tonumber(color); scale = tonumber(scale)
    if not sprite or sprite < 1 or sprite > 900 then return false, 'Geçersiz sprite (1-900).' end
    if not color or color < 0 or color > 85 then return false, 'Geçersiz renk (0-85).' end
    if not scale or scale <= 0 or scale > 2.0 then return false, 'Geçersiz scale (0-2.0).' end
    local old = { sprite = def.blipSprite, color = def.blipColor, scale = def.blipScale }
    updateDealership(source, def, 'blip_changed',
        { blip_sprite = sprite, blip_color = color, blip_scale = scale },
        function(d) d.blipSprite = sprite; d.blipColor = color; d.blipScale = scale end,
        nil, 'admin', old, { sprite = sprite, color = color, scale = scale })
    return true
end

function Dlr.SetBlipEnabled(source, dealershipId, enabled, logType)
    local def = Dlr.Get(dealershipId)
    if not def then return false, 'Galeri bulunamadı.' end
    local old = def.blipEnabled
    updateDealership(source, def, enabled and 'blip_enabled' or 'blip_disabled',
        { blip_enabled = enabled and 1 or 0 },
        function(d) d.blipEnabled = enabled end, nil, logType or 'admin', old, enabled)
    return true
end

-- ── Noktalar ──────────────────────────────────────────────────────────────────

local VALID_POINT_TYPES = {
    interaction = true, preview = true, purchase_spawn = true,
    -- future-ready:
    test_drive_spawn = true, test_drive_return = true,
}

function Dlr.IsValidPointType(pointType)
    return VALID_POINT_TYPES[pointType] == true
end

function Dlr.SetPoint(dealershipId, pointType, coords, heading)
    local def = Dlr.Get(dealershipId)
    if not def then return false, 'Galeri bulunamadı.' end
    if not Dlr.IsValidPointType(pointType) then return false, 'Geçersiz nokta tipi.' end

    MySQL.insert.await(
        [[INSERT INTO dealership_points (dealership_id, point_type, pos_x, pos_y, pos_z, heading, radius)
          VALUES (?,?,?,?,?,?,?)
          ON DUPLICATE KEY UPDATE pos_x = VALUES(pos_x), pos_y = VALUES(pos_y),
            pos_z = VALUES(pos_z), heading = VALUES(heading)]],
        { def.id, pointType, coords.x, coords.y, coords.z, heading or 0.0, Config.Points.DefaultRadius })

    def.points[pointType] = {
        x = coords.x, y = coords.y, z = coords.z,
        heading = heading or 0.0, radius = Config.Points.DefaultRadius,
    }
    Dlr.BroadcastUpsert(def.id)
    return true
end

function Dlr.ClearPoint(dealershipId, pointType)
    local def = Dlr.Get(dealershipId)
    if not def then return false, 'Galeri bulunamadı.' end
    if not def.points[pointType] then return false, 'Bu nokta zaten tanımlı değil.' end

    MySQL.update('DELETE FROM dealership_points WHERE dealership_id = ? AND point_type = ?',
        { def.id, pointType })
    def.points[pointType] = nil
    Dlr.BroadcastUpsert(def.id)
    return true
end

-- Oyuncu noktaya yeterince yakın mı? (purchase.lua ve export'lar kullanır)
function Dlr.IsNearPoint(source, def, pointType, maxDistance)
    local p = def.points[pointType]
    if not p then return false, 'no_point' end
    local pcoords = GetEntityCoords(GetPlayerPed(source))
    if #(pcoords - vector3(p.x, p.y, p.z)) > (maxDistance or Config.Points.MaxActionDistance) then
        return false, 'too_far'
    end
    return true, nil
end
