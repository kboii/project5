-- x_property - Mülk entity'si: cache + CRUD + noktalar + broadcast
-- x_business/server/business.lua deseninin housing uyarlaması: DB'den yükle,
-- bellek cache'inde tut, her mutasyonda DB + cache + client broadcast + log.
--
-- Cache'te deleted_at IS NULL olan HER mülk tutulur (inactive/suspended
-- dahil) — zone/panel/blip kararları status'a bakarak verilir.

Prop = Prop or {}
Prop.cache = {}          -- id -> def
Prop.loaded = false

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
        propertyType   = row.property_type,
        street         = row.street,
        building       = row.building,
        aptNo          = row.apt_no,
        district       = row.district,
        addressLabel   = row.address_label,
        description    = row.description,
        ownerCharId    = row.owner_char_id,
        ownerName      = row.owner_name,
        status         = row.status,
        isLocked       = DbBool(row.is_locked),
        salePrice      = row.sale_price,
        rentPrice      = row.rent_price,
        isForSale      = DbBool(row.is_for_sale),
        isForRent      = DbBool(row.is_for_rent),
        publicVisible  = DbBool(row.public_visible),
        blipEnabled    = DbBool(row.blip_enabled),
        blipSprite     = row.blip_sprite,
        blipColor      = row.blip_color,
        blipScale      = row.blip_scale,
        blipShortRange = DbBool(row.blip_short_range),
        interiorType   = row.interior_type,
        interiorId     = row.interior_id,
        useBucket      = DbBool(row.use_bucket),
        metadata       = meta,
        points         = {},   -- pointType -> { x, y, z, heading, radius }
    }
end

-- Görünen adres: address_label doluysa o; değilse parçalardan derlenir.
function Prop.AddressOf(def)
    if def.addressLabel and def.addressLabel ~= '' then return def.addressLabel end
    local parts = {}
    if def.street   and def.street   ~= '' then parts[#parts + 1] = def.street end
    if def.building and def.building ~= '' then parts[#parts + 1] = def.building end
    if def.aptNo    and def.aptNo    ~= '' then parts[#parts + 1] = 'No: ' .. def.aptNo end
    if def.district and def.district ~= '' then parts[#parts + 1] = '(' .. def.district .. ')' end
    if #parts == 0 then return def.label or def.name end
    return table.concat(parts, ' ')
end

-- Client'a giden veri: owner_char_id YAYINLANMAZ (kendi mülk listesi ayrı,
-- kişiye özel myPropertyIds push'uyla gider) — zone/blip kurmaya yetecek alanlar.
function Prop.ToNet(def)
    local points = {}
    for pType, p in pairs(def.points) do
        points[pType] = { x = p.x, y = p.y, z = p.z, heading = p.heading, radius = p.radius }
    end
    return {
        id             = def.id,
        name           = def.name,
        label          = def.label,
        propertyType   = def.propertyType,
        address        = Prop.AddressOf(def),
        description    = def.description,
        -- Görünen sahip ADI (owner_char_id DEĞİL) — dünya etiketinde "Sahip: X"
        -- göstermek için; kimliğe indirgenebilir bir veri değil, gizlilik
        -- endişesi taşımaz (owner_char_id hâlâ hiçbir yerde yayınlanmıyor).
        ownerName      = def.ownerName,
        status         = def.status,
        isLocked       = def.isLocked,
        isForSale      = def.isForSale,
        salePrice      = def.salePrice,
        publicVisible  = def.publicVisible,
        blipEnabled    = def.blipEnabled,
        blipSprite     = def.blipSprite,
        blipColor      = def.blipColor,
        blipScale      = def.blipScale,
        blipShortRange = def.blipShortRange,
        interiorType   = def.interiorType,
        hasInterior    = def.interiorType ~= 'none',
        points         = points,
    }
end

local function allNetDefs()
    local list = {}
    for _, def in pairs(Prop.cache) do
        list[#list + 1] = Prop.ToNet(def)
    end
    return list
end

-- ── Broadcast ─────────────────────────────────────────────────────────────────

function Prop.SyncAll(target)
    TriggerClientEvent('x_property:client:syncProperties', target or -1, allNetDefs())
end

function Prop.BroadcastUpsert(propertyId)
    local def = Prop.cache[tonumber(propertyId)]
    if def then
        TriggerClientEvent('x_property:client:upsertProperty', -1, Prop.ToNet(def))
    end
end

function Prop.BroadcastRemove(propertyId)
    TriggerClientEvent('x_property:client:removeProperty', -1, tonumber(propertyId))
end

-- Oyuncuya kendi mülk id listesini gönder (kendi-evim blip'i bunun üzerinden;
-- owner_char_id genel broadcast'e hiç girmez).
function Prop.PushMyProperties(source)
    local charId = GetCharacterId(source)
    if not charId then return end
    local ids = {}
    for id, def in pairs(Prop.cache) do
        if def.ownerCharId == charId then ids[#ids + 1] = id end
    end
    TriggerClientEvent('x_property:client:myProperties', source, ids)
end

function Prop.PushMyPropertiesAll()
    for _, src in ipairs(GetPlayers()) do
        Prop.PushMyProperties(tonumber(src))
    end
end

-- ── Yükleme ───────────────────────────────────────────────────────────────────

function Prop.LoadAll()
    local rows = MySQL.query.await('SELECT * FROM properties WHERE deleted_at IS NULL', {}) or {}
    Prop.cache = {}
    for _, row in ipairs(rows) do
        Prop.cache[row.id] = buildDef(row)
    end

    local points = MySQL.query.await(
        'SELECT p.* FROM property_points p JOIN properties pr ON pr.id = p.property_id AND pr.deleted_at IS NULL', {}) or {}
    for _, p in ipairs(points) do
        local def = Prop.cache[p.property_id]
        if def then
            def.points[p.point_type] = {
                x = p.pos_x, y = p.pos_y, z = p.pos_z,
                heading = p.heading, radius = p.radius,
            }
        end
    end

    Prop.loaded = true
    Prop.SyncAll()
    Prop.PushMyPropertiesAll()
    if Config.Debug then
        print(('[x_property] %d mülk yüklendi.'):format(#rows))
    end
end

-- ── Yardımcılar ───────────────────────────────────────────────────────────────

function Prop.Get(propertyId)
    return Prop.cache[tonumber(propertyId)]
end

function Prop.TypeDef(typeName)
    return Config.Types[typeName] or Config.Types.custom
end

function Prop.IsValidType(typeName)
    return Config.Types[typeName] ~= nil
end

local VALID_STATUSES = { available = true, owned = true, rented = true, inactive = true, suspended = true }
function Prop.IsValidStatus(status)
    return VALID_STATUSES[status] == true
end

-- Shell auto-anchor: entrance'ın altında, her koşulda deniz tabanı/metro
-- çarpışmalarının ALTINDA (plan: z = min(entrance.z - Drop, MaxZ)).
function Prop.ShellAnchorOf(def)
    local e = def.points.entrance
    if not e then return nil end
    local z = math.min(e.z - Config.Bucket.ShellAnchorDrop, Config.Bucket.ShellAnchorMaxZ)
    return { x = e.x, y = e.y, z = z, heading = e.heading or 0.0 }
end

-- Mülkün routing bucket'ı (use_bucket kapalıysa 0).
function Prop.BucketOf(def)
    if not def.useBucket then return 0 end
    return Config.Bucket.Base + def.id
end

-- Interior'un "iç nokta"sı: shell'de auto-anchor, teleport/mlo'da exit noktası.
-- Dönüş: { x, y, z, heading } | nil (giriş yapılamaz).
function Prop.InteriorAnchorOf(def)
    if def.interiorType == 'none' then return nil end
    if def.interiorId and Config.InteriorShells[def.interiorId] then
        return Prop.ShellAnchorOf(def)
    end
    local p = def.points.exit
    if not p then return nil end
    return { x = p.x, y = p.y, z = p.z, heading = p.heading or 0.0 }
end

-- ── Nokta CRUD ────────────────────────────────────────────────────────────────

local VALID_POINT_TYPES = {
    entrance = true, exit = true, management = true,
    -- future-ready (bu aşamada davranışsız):
    stash = true, wardrobe = true, garage = true,
    furniture = true, mailbox = true, doorbell = true,
}

function Prop.IsValidPointType(pointType)
    return VALID_POINT_TYPES[pointType] == true
end

function Prop.SetPoint(propertyId, pointType, coords, heading)
    local def = Prop.Get(propertyId)
    if not def then return false, 'Mülk bulunamadı.' end
    if not Prop.IsValidPointType(pointType) then return false, 'Geçersiz nokta tipi.' end

    MySQL.insert.await(
        [[INSERT INTO property_points (property_id, point_type, pos_x, pos_y, pos_z, heading, radius)
          VALUES (?,?,?,?,?,?,?)
          ON DUPLICATE KEY UPDATE pos_x = VALUES(pos_x), pos_y = VALUES(pos_y),
            pos_z = VALUES(pos_z), heading = VALUES(heading)]],
        { def.id, pointType, coords.x, coords.y, coords.z, heading or 0.0, Config.Points.DefaultRadius })

    def.points[pointType] = {
        x = coords.x, y = coords.y, z = coords.z,
        heading = heading or 0.0, radius = Config.Points.DefaultRadius,
    }
    Prop.BroadcastUpsert(def.id)
    return true
end

function Prop.ClearPoint(propertyId, pointType)
    local def = Prop.Get(propertyId)
    if not def then return false, 'Mülk bulunamadı.' end
    if not def.points[pointType] then return false, 'Bu nokta zaten tanımlı değil.' end

    MySQL.update('DELETE FROM property_points WHERE property_id = ? AND point_type = ?',
        { def.id, pointType })
    def.points[pointType] = nil
    Prop.BroadcastUpsert(def.id)
    return true
end

-- Oyuncu noktaya yeterince yakın mı? (nokta tanımsızsa false, 'no_point')
function Prop.IsNearPoint(source, def, pointType, maxDistance)
    local p = def.points[pointType]
    if not p then return false, 'no_point' end
    local pcoords = GetEntityCoords(GetPlayerPed(source))
    if #(pcoords - vector3(p.x, p.y, p.z)) > (maxDistance or Config.Points.MaxActionDistance) then
        return false, 'too_far'
    end
    return true, nil
end

-- ── CRUD ──────────────────────────────────────────────────────────────────────

-- Oluşturma: admin'in bulunduğu konum entrance + management başlangıç noktası.
-- Dönüş: propertyId | nil, errMsg
function Prop.Create(source, typeName, name)
    if not Prop.IsValidType(typeName) then typeName = 'custom' end
    local typeDef = Prop.TypeDef(typeName)

    local ped     = GetPlayerPed(source)
    local coords  = GetEntityCoords(ped)
    local heading = GetEntityHeading(ped)

    local insertId = MySQL.insert.await(
        [[INSERT INTO properties (name, property_type, blip_sprite, blip_color, created_by_license, created_by_name)
          VALUES (?,?,?,?,?,?)]],
        { name, typeName, typeDef.blipSprite, typeDef.blipColor,
          GetPlayerLicense(source), GetCharacterName(source) })
    if not insertId then return nil, 'DB hatası: mülk kaydedilemedi.' end

    local row = MySQL.single.await('SELECT * FROM properties WHERE id = ?', { insertId })
    if not row then return nil, 'DB hatası: kayıt okunamadı.' end
    Prop.cache[insertId] = buildDef(row)

    Prop.SetPoint(insertId, 'entrance', coords, heading)
    Prop.SetPoint(insertId, 'management', coords, heading)

    Prop.BroadcastUpsert(insertId)
    PropLog({
        logType = 'admin', propertyId = insertId, action = 'property_created',
        actorSource = source, newValue = { name = name, type = typeName },
    })
    return insertId, nil
end

-- Soft delete. ÖNEMLİ: çağıran (commands.lua) önce EjectOccupants yapar.
function Prop.SoftDelete(source, propertyId, reason)
    local def = Prop.Get(propertyId)
    if not def then return false, 'Mülk bulunamadı.' end

    MySQL.update('UPDATE properties SET deleted_at = NOW() WHERE id = ?', { def.id })
    PropLog({
        logType = 'admin', propertyId = def.id, action = 'property_deleted',
        actorSource = source, reason = reason,
        oldValue = { name = def.name, type = def.propertyType, owner = def.ownerCharId },
    })
    Prop.cache[def.id] = nil
    Prop.BroadcastRemove(def.id)
    Prop.PushMyPropertiesAll()
    return true
end

-- Genel alan güncelleyici: DB update → cache update → broadcast → log.
local function updateProperty(source, def, action, fields, cacheApply, reason, logType, oldValue, newValue)
    local sets, vals = {}, {}
    for col, val in pairs(fields) do
        sets[#sets + 1] = ('`%s` = ?'):format(col)
        vals[#vals + 1] = val
    end
    vals[#vals + 1] = def.id
    MySQL.update(('UPDATE properties SET %s WHERE id = ?'):format(table.concat(sets, ', ')), vals)

    cacheApply(def)
    Prop.BroadcastUpsert(def.id)
    PropLog({
        logType = logType or 'admin', propertyId = def.id, action = action,
        actorSource = source, reason = reason,
        oldValue = oldValue, newValue = newValue,
    })
end

function Prop.SetStatus(source, propertyId, status, reason, logType)
    local def = Prop.Get(propertyId)
    if not def then return false, 'Mülk bulunamadı.' end
    if not Prop.IsValidStatus(status) then
        return false, 'Geçersiz durum (available/owned/rented/inactive/suspended).'
    end
    local old = def.status
    updateProperty(source, def, 'status_changed', { status = status },
        function(d) d.status = status end, reason, logType, old, status)
    return true
end

-- Owner atama/değiştirme/kaldırma. Sahiplik DEĞİŞİMİNDE önceki household
-- sıfırlanır (resident satırları pasifleştirilir) — review bulgusu C7:
-- eski ev halkı yeni sahibin evine giremez.
function Prop.SetOwner(source, propertyId, targetCharId, targetName, reason, logType)
    local def = Prop.Get(propertyId)
    if not def then return false, 'Mülk bulunamadı.' end
    local old = { charId = def.ownerCharId, name = def.ownerName }

    local newStatus = targetCharId and 'owned' or 'available'
    updateProperty(source, def, 'owner_changed',
        { owner_char_id = targetCharId, owner_name = targetName, status = newStatus },
        function(d) d.ownerCharId = targetCharId; d.ownerName = targetName; d.status = newStatus end,
        reason, logType, old, { charId = targetCharId, name = targetName })

    if old.charId ~= targetCharId then
        PropResidents.DeactivateAll(def.id, source, 'owner_changed')
    end
    Prop.PushMyPropertiesAll()
    return true
end

function Prop.SetName(source, propertyId, newName, reason)
    local def = Prop.Get(propertyId)
    if not def then return false, 'Mülk bulunamadı.' end
    local old = def.name
    updateProperty(source, def, 'name_changed', { name = newName },
        function(d) d.name = newName end, reason, 'admin', old, newName)
    return true
end

-- Adres güncelleme: tek serbest metin girdisi address_label'a yazılır
-- (parçalı alanlar metadata gibi ileri kullanım için ayrıca setlenebilir).
function Prop.SetAddress(source, propertyId, addressLabel, reason)
    local def = Prop.Get(propertyId)
    if not def then return false, 'Mülk bulunamadı.' end
    addressLabel = tostring(addressLabel or ''):sub(1, 150)
    if addressLabel == '' then return false, 'Adres boş olamaz.' end
    local old = def.addressLabel
    updateProperty(source, def, 'address_changed', { address_label = addressLabel },
        function(d) d.addressLabel = addressLabel end, reason, 'admin', old, addressLabel)
    return true
end

function Prop.SetType(source, propertyId, typeName, reason)
    local def = Prop.Get(propertyId)
    if not def then return false, 'Mülk bulunamadı.' end
    if not Prop.IsValidType(typeName) then return false, 'Geçersiz tip. Geçerli tipler için: /propinfo' end
    local old = def.propertyType
    updateProperty(source, def, 'type_changed', { property_type = typeName },
        function(d) d.propertyType = typeName end, reason, 'admin', old, typeName)
    return true
end

function Prop.SetDescription(source, propertyId, description)
    local def = Prop.Get(propertyId)
    if not def then return false, 'Mülk bulunamadı.' end
    description = tostring(description or ''):sub(1, 500)
    local old = def.description
    updateProperty(source, def, 'description_changed', { description = description },
        function(d) d.description = description end, nil, 'action', old, description)
    return true
end

function Prop.SetSalePrice(source, propertyId, price, reason)
    local def = Prop.Get(propertyId)
    if not def then return false, 'Mülk bulunamadı.' end
    price = tonumber(price)
    if not price or price < Config.MinPrice or price > Config.MaxPrice or price ~= math.floor(price) then
        return false, ('Geçersiz fiyat (%d - %d arası tam sayı).'):format(Config.MinPrice, Config.MaxPrice)
    end
    local old = def.salePrice
    updateProperty(source, def, 'sale_price_changed', { sale_price = price },
        function(d) d.salePrice = price end, reason, 'admin', old, price)
    return true
end

function Prop.SetForSale(source, propertyId, forSale, reason)
    local def = Prop.Get(propertyId)
    if not def then return false, 'Mülk bulunamadı.' end
    if forSale and not def.salePrice then
        return false, 'Önce fiyat belirle: /propprice ' .. def.id .. ' [fiyat]'
    end
    if forSale and def.ownerCharId then
        return false, 'Sahipli mülk satışa çıkarılamaz. Önce /propowner ' .. def.id .. ' none [sebep]'
    end
    local old = def.isForSale
    updateProperty(source, def, forSale and 'for_sale_on' or 'for_sale_off',
        { is_for_sale = forSale and 1 or 0 },
        function(d) d.isForSale = forSale end, reason, 'admin', old, forSale)
    return true
end

function Prop.SetInterior(source, propertyId, interiorType, interiorId, reason)
    local def = Prop.Get(propertyId)
    if not def then return false, 'Mülk bulunamadı.' end
    if interiorType ~= 'none' and interiorType ~= 'mlo' and interiorType ~= 'teleport' then
        return false, 'Geçersiz interior tipi (none/mlo/teleport).'
    end
    if interiorId and not Config.InteriorShells[interiorId] then
        return false, 'Tanınmayan shell anahtarı. Geçerliler: ' .. table.concat((function()
            local keys = {}
            for k in pairs(Config.InteriorShells) do keys[#keys + 1] = k end
            table.sort(keys)
            return keys
        end)(), ', ')
    end

    -- Shell kullanımı bucket'ı ZORUNLU kılar (aynı anchor derinliği — izolasyon
    -- bucket'tan gelir); plan kararı.
    local useBucket = def.useBucket
    if interiorId then useBucket = true end

    local old = { type = def.interiorType, id = def.interiorId, bucket = def.useBucket }
    updateProperty(source, def, 'interior_changed',
        { interior_type = interiorType, interior_id = interiorId, use_bucket = useBucket and 1 or 0 },
        function(d) d.interiorType = interiorType; d.interiorId = interiorId; d.useBucket = useBucket end,
        reason, 'admin', old, { type = interiorType, id = interiorId, bucket = useBucket })
    return true
end

function Prop.SetUseBucket(source, propertyId, useBucket, reason)
    local def = Prop.Get(propertyId)
    if not def then return false, 'Mülk bulunamadı.' end
    if def.interiorId and not useBucket then
        return false, 'Shell atanmış mülkte bucket kapatılamaz (izolasyon shell için zorunlu).'
    end
    local old = def.useBucket
    updateProperty(source, def, useBucket and 'bucket_on' or 'bucket_off',
        { use_bucket = useBucket and 1 or 0 },
        function(d) d.useBucket = useBucket end, reason, 'admin', old, useBucket)
    return true
end

function Prop.SetBlipData(source, propertyId, sprite, color, scale, reason)
    local def = Prop.Get(propertyId)
    if not def then return false, 'Mülk bulunamadı.' end
    sprite = tonumber(sprite); color = tonumber(color); scale = tonumber(scale)
    if not sprite or sprite < 1 or sprite > 900 then return false, 'Geçersiz sprite (1-900).' end
    if not color or color < 0 or color > 85 then return false, 'Geçersiz renk (0-85).' end
    if not scale or scale <= 0 or scale > 2.0 then return false, 'Geçersiz scale (0-2.0).' end
    local old = { sprite = def.blipSprite, color = def.blipColor, scale = def.blipScale }
    updateProperty(source, def, 'blip_changed',
        { blip_sprite = sprite, blip_color = color, blip_scale = scale },
        function(d) d.blipSprite = sprite; d.blipColor = color; d.blipScale = scale end,
        reason, 'admin', old, { sprite = sprite, color = color, scale = scale })
    return true
end

function Prop.SetBlipEnabled(source, propertyId, enabled, logType)
    local def = Prop.Get(propertyId)
    if not def then return false, 'Mülk bulunamadı.' end
    local old = def.blipEnabled
    updateProperty(source, def, enabled and 'blip_enabled' or 'blip_disabled',
        { blip_enabled = enabled and 1 or 0 },
        function(d) d.blipEnabled = enabled end, nil, logType or 'action', old, enabled)
    return true
end

function Prop.SetPublicVisible(source, propertyId, visible, logType)
    local def = Prop.Get(propertyId)
    if not def then return false, 'Mülk bulunamadı.' end
    local old = def.publicVisible
    updateProperty(source, def, visible and 'public_visible_on' or 'public_visible_off',
        { public_visible = visible and 1 or 0 },
        function(d) d.publicVisible = visible end, nil, logType or 'action', old, visible)
    return true
end

-- Kilit: is_locked DB'de persist (restart-safe, spec 9).
function Prop.SetLocked(source, propertyId, locked, logType, actorCharId)
    local def = Prop.Get(propertyId)
    if not def then return false, 'Mülk bulunamadı.' end
    local old = def.isLocked
    updateProperty(source, def, locked and 'property_locked' or 'property_unlocked',
        { is_locked = locked and 1 or 0 },
        function(d) d.isLocked = locked end, nil, logType or 'action', old, locked)
    return true
end
