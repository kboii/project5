-- x_faction - Faction entity'si: cache + CRUD + görünürlük-filtreli broadcast
-- x_business/server/business.lua deseninin faction uyarlaması. İki kritik fark:
--
--   1. GÖRÜNÜRLÜK: genel broadcast YALNIZ visibility='public' faction'ları
--      taşır (status'tan bağımsız — kapalı public faction'ın "Durum: Kapalı"
--      etiketi yabancıya da görünsün). hidden/admin_only client'lara HİÇ
--      yayınlanmaz; üyeler/owner kendi faction'larını kişiye özel myFactions
--      push'uyla görür. Public→hidden geçişinde yabancı client'lardaki bayat
--      kopya removeFaction ile SİLİNİR (Fac.BroadcastVisibility tek kapı).
--
--   2. OWNER MODELİ (x_business ile birebir): owner ASLA üyelik satırına
--      bağımlı değildir — factions.owner_char_id tek gerçek kaynak, permission
--      çözümünde grade 999 + tüm yetkiler (ranks.lua). /facowner yalnız owner
--      kolonunu yazar.

Fac = Fac or {}
Fac.cache = {}          -- id -> def
Fac.byName = {}         -- name -> id (Resolve için)
Fac.loaded = false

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
        description    = row.description,
        factionType    = row.faction_type,
        status         = row.status,
        visibility     = row.visibility,
        isLegal        = DbBool(row.is_legal),
        isOfficial     = DbBool(row.is_official),
        whitelisted    = DbBool(row.whitelisted),
        stageId        = row.stage_id,
        stageUpdatedAt = row.stage_updated_at,
        ownerCharId    = row.owner_char_id,
        ownerName      = row.owner_name,
        maxMembers     = row.max_members,
        blipEnabled    = DbBool(row.blip_enabled),
        blipSprite     = row.blip_sprite,
        blipColor      = row.blip_color,
        blipScale      = row.blip_scale,
        blipShortRange = DbBool(row.blip_short_range),
        color          = row.color,
        metadata       = meta,
        points         = {},   -- pointType -> { x, y, z, heading, radius, label }
    }
end

-- Client'a giden veri: owner_char_id YAYINLANMAZ (yalnız görünen ad); üyelik
-- verisi hiç gitmez (panel verisi açılışta server'dan gelir).
function Fac.ToNet(def)
    local points = {}
    for pType, p in pairs(def.points) do
        points[pType] = { x = p.x, y = p.y, z = p.z, heading = p.heading, radius = p.radius, label = p.label }
    end
    return {
        id             = def.id,
        name           = def.name,
        label          = def.label,
        factionType    = def.factionType,
        status         = def.status,
        isLegal        = def.isLegal,
        ownerName      = def.ownerName,
        blipEnabled    = def.blipEnabled,
        blipSprite     = def.blipSprite,
        blipColor      = def.blipColor,
        blipScale      = def.blipScale,
        blipShortRange = def.blipShortRange,
        points         = points,
    }
end

local function isPubliclyVisible(def)
    return def.visibility == 'public'
end

local function allPublicNetDefs()
    local list = {}
    for _, def in pairs(Fac.cache) do
        if isPubliclyVisible(def) then
            list[#list + 1] = Fac.ToNet(def)
        end
    end
    return list
end

-- ── Broadcast (görünürlük tek kapıdan) ────────────────────────────────────────

function Fac.SyncAll(target)
    TriggerClientEvent('x_faction:client:syncFactions', target or -1, allPublicNetDefs())
end

-- HER mutasyondan sonra çağrılır: public ise upsert, değilse REMOVE —
-- public→hidden/delete geçişinde yabancı client'lardaki kopya anında silinir.
function Fac.BroadcastVisibility(factionId)
    local def = Fac.cache[tonumber(factionId)]
    if def and isPubliclyVisible(def) then
        TriggerClientEvent('x_faction:client:upsertFaction', -1, Fac.ToNet(def))
    else
        TriggerClientEvent('x_faction:client:removeFaction', -1, tonumber(factionId))
    end
end

-- Kişiye özel: karakterin ÜYE olduğu + SAHİBİ olduğu faction'ların tam net
-- def'i (hidden gang üyesi kendi HQ marker/blip'ini bununla görür; owner
-- satırsız olabileceğinden owner-by-column ayrıca taranır).
function Fac.PushMyFactions(source)
    local charId = GetCharacterId(source)
    if not charId then return end

    local mine, seen = {}, {}
    for _, m in ipairs(FacMembers.GetFactionsOf(charId)) do
        local def = Fac.cache[m.faction_id]
        if def and not seen[def.id] then
            seen[def.id] = true
            mine[#mine + 1] = Fac.ToNet(def)
        end
    end
    for id, def in pairs(Fac.cache) do
        if def.ownerCharId == charId and not seen[id] then
            seen[id] = true
            mine[#mine + 1] = Fac.ToNet(def)
        end
    end
    TriggerClientEvent('x_faction:client:myFactions', source, mine)
end

function Fac.PushMyFactionsAll()
    for _, src in ipairs(GetPlayers()) do
        Fac.PushMyFactions(tonumber(src))
    end
end

-- Tek karakteri hedefleyen push (üye ekleme/çıkarmada ucuz yol).
function Fac.PushMyFactionsFor(characterId)
    local src = FindSourceByCharId(characterId)
    if src then Fac.PushMyFactions(src) end
end

-- ── Yükleme ───────────────────────────────────────────────────────────────────

function Fac.LoadAll()
    local rows = MySQL.query.await('SELECT * FROM factions WHERE deleted_at IS NULL', {}) or {}
    Fac.cache, Fac.byName = {}, {}
    for _, row in ipairs(rows) do
        Fac.cache[row.id] = buildDef(row)
        Fac.byName[row.name] = row.id
    end

    local points = MySQL.query.await(
        'SELECT p.* FROM faction_points p JOIN factions f ON f.id = p.faction_id AND f.deleted_at IS NULL WHERE p.is_active = 1', {}) or {}
    for _, p in ipairs(points) do
        local def = Fac.cache[p.faction_id]
        if def then
            def.points[p.point_type] = {
                x = p.pos_x, y = p.pos_y, z = p.pos_z,
                heading = p.heading, radius = p.radius, label = p.label,
            }
        end
    end

    Fac.loaded = true
    Fac.SyncAll()
    Fac.PushMyFactionsAll()
    if Config.Debug then
        print(('[x_faction] %d örgüt yüklendi.'):format(#rows))
    end
end

-- ── Yardımcılar ───────────────────────────────────────────────────────────────

-- id VEYA internal name kabul eder (spec 16: GetFaction(factionId or name)).
function Fac.Resolve(idOrName)
    if idOrName == nil then return nil end
    local asNum = tonumber(idOrName)
    if asNum then return Fac.cache[asNum] end
    local id = Fac.byName[tostring(idOrName)]
    return id and Fac.cache[id] or nil
end

function Fac.Get(factionId)
    return Fac.cache[tonumber(factionId)]
end

function Fac.TypeDef(typeName)
    return Config.Types[typeName] or Config.Types.custom
end

function Fac.IsValidType(typeName)
    return Config.Types[typeName] ~= nil
end

function Fac.IsValidStatus(status)
    return status == 'active' or status == 'inactive' or status == 'suspended'
end

function Fac.IsValidVisibility(v)
    return v == 'public' or v == 'hidden' or v == 'admin_only'
end

-- Config.Stages'ten stage tanımı (bulunamazsa ilk/varsayılan stage'e düşer —
-- config-tabanlı katalog, ayrı tablo yok).
function Fac.StageDef(stageId)
    for _, s in ipairs(Config.Stages) do
        if s.id == stageId then return s end
    end
    return Config.Stages[1]
end

function Fac.IsValidStage(stageId)
    for _, s in ipairs(Config.Stages) do
        if s.id == stageId then return true end
    end
    return false
end

-- ── CRUD ──────────────────────────────────────────────────────────────────────

-- Oluşturma: admin'in konumu HQ + management noktası olur; varsayılan rank
-- şablonu otomatik kurulur. Rank insert'i patlarsa faction GERİ ALINIR
-- (ranksız faction bırakılmaz — davet kabulünün rank hedefi olmalı).
-- Dönüş: factionId | nil, errMsg
function Fac.Create(source, typeName, name, label)
    if not Fac.IsValidType(typeName) then typeName = 'custom' end
    local typeDef = Fac.TypeDef(typeName)

    name = tostring(name or ''):lower():gsub('[^a-z0-9_]', '')
    if name == '' or #name < 2 then return nil, 'Geçersiz iç ad (en az 2 karakter, a-z/0-9/_).' end
    -- Dostane duplicate kontrolü (UNIQUE'e çarpmadan)
    local existing = MySQL.single.await('SELECT id FROM factions WHERE name = ?', { name })
    if existing then return nil, ('Bu iç ad kullanımda: %s (silinen örgütler dahil benzersiz olmalı).'):format(name) end

    local insertId = MySQL.insert.await(
        [[INSERT INTO factions (name, label, faction_type, blip_sprite, blip_color, created_by_license, created_by_name)
          VALUES (?,?,?,?,?,?,?)]],
        { name, label, typeName, typeDef.blipSprite, typeDef.blipColor,
          GetPlayerLicense(source), GetCharacterName(source) })
    if not insertId then return nil, 'DB hatası: örgüt kaydedilemedi.' end

    -- Varsayılan rank şablonu — herhangi biri patlarsa tamamen geri al.
    local okRanks = FacRanks.CreateDefaults(insertId)
    if not okRanks then
        MySQL.update('DELETE FROM faction_ranks WHERE faction_id = ?', { insertId })
        MySQL.update('DELETE FROM factions WHERE id = ?', { insertId })
        return nil, 'DB hatası: rank şablonu kurulamadı, örgüt geri alındı.'
    end

    local row = MySQL.single.await('SELECT * FROM factions WHERE id = ?', { insertId })
    if not row then return nil, 'DB hatası: kayıt okunamadı.' end
    Fac.cache[insertId] = buildDef(row)
    Fac.byName[name] = insertId

    local ped     = GetPlayerPed(source)
    local coords  = GetEntityCoords(ped)
    local heading = GetEntityHeading(ped)
    FacPoints.Set(insertId, 'hq', coords, heading, nil)
    FacPoints.Set(insertId, 'management', coords, heading, nil)

    Fac.BroadcastVisibility(insertId)
    FacLog({
        logType = 'admin', factionId = insertId, action = 'faction_created',
        actorSource = source, newValue = { name = name, label = label, type = typeName },
    })
    return insertId, nil
end

-- Soft delete: üyelikler pasifleştirilir (hayalet üyelik limit kilitlemesin),
-- yabancı client kopyaları removeFaction ile silinir.
function Fac.SoftDelete(source, factionId, reason)
    local def = Fac.Get(factionId)
    if not def then return false, 'Örgüt bulunamadı.' end

    MySQL.update('UPDATE factions SET deleted_at = NOW() WHERE id = ?', { def.id })
    FacMembers.DeactivateAll(def.id, source, 'faction_deleted')
    -- Kasa artığı (review #8): owner çözümlenebiliyorsa tam iade, aksi halde
    -- konsola görünür uyarı — para asla sessizce yok edilmez.
    pcall(FacTreasury.RefundOnDelete, def.id, def.ownerCharId, source)
    FacLog({
        logType = 'admin', factionId = def.id, action = 'faction_deleted',
        actorSource = source, reason = reason,
        oldValue = { name = def.name, label = def.label, type = def.factionType, owner = def.ownerCharId },
    })
    Fac.cache[def.id] = nil
    Fac.byName[def.name] = nil
    TriggerClientEvent('x_faction:client:removeFaction', -1, def.id)
    Fac.PushMyFactionsAll()
    return true
end

-- Genel alan güncelleyici: DB → cache → BroadcastVisibility → log.
local function updateFaction(source, def, action, fields, cacheApply, reason, logType, oldValue, newValue)
    local sets, vals = {}, {}
    for col, val in pairs(fields) do
        sets[#sets + 1] = ('`%s` = ?'):format(col)
        vals[#vals + 1] = val
    end
    vals[#vals + 1] = def.id
    MySQL.update(('UPDATE factions SET %s WHERE id = ?'):format(table.concat(sets, ', ')), vals)

    cacheApply(def)
    Fac.BroadcastVisibility(def.id)
    FacLog({
        logType = logType or 'admin', factionId = def.id, action = action,
        actorSource = source, reason = reason,
        oldValue = oldValue, newValue = newValue,
    })
end

function Fac.SetStatus(source, factionId, status, reason, logType)
    local def = Fac.Get(factionId)
    if not def then return false, 'Örgüt bulunamadı.' end
    if not Fac.IsValidStatus(status) then return false, 'Geçersiz durum (active/inactive/suspended).' end
    local old = def.status
    updateFaction(source, def, 'status_changed', { status = status },
        function(d) d.status = status end, reason, logType, old, status)
    Fac.PushMyFactionsAll()
    return true
end

function Fac.SetVisibility(source, factionId, visibility, reason)
    local def = Fac.Get(factionId)
    if not def then return false, 'Örgüt bulunamadı.' end
    if not Fac.IsValidVisibility(visibility) then return false, 'Geçersiz görünürlük (public/hidden/admin_only).' end
    local old = def.visibility
    updateFaction(source, def, 'visibility_changed', { visibility = visibility },
        function(d) d.visibility = visibility end, reason, 'admin', old, visibility)
    Fac.PushMyFactionsAll()
    return true
end

function Fac.SetLabel(source, factionId, newLabel, reason)
    local def = Fac.Get(factionId)
    if not def then return false, 'Örgüt bulunamadı.' end
    local old = def.label
    updateFaction(source, def, 'label_changed', { label = newLabel },
        function(d) d.label = newLabel end, reason, 'admin', old, newLabel)
    return true
end

function Fac.SetType(source, factionId, typeName, reason)
    local def = Fac.Get(factionId)
    if not def then return false, 'Örgüt bulunamadı.' end
    if not Fac.IsValidType(typeName) then return false, 'Geçersiz tip. Tipler için: /facinfo' end
    local old = def.factionType
    updateFaction(source, def, 'type_changed', { faction_type = typeName },
        function(d) d.factionType = typeName end, reason, 'admin', old, typeName)
    return true
end

function Fac.SetLegal(source, factionId, isLegal, reason)
    local def = Fac.Get(factionId)
    if not def then return false, 'Örgüt bulunamadı.' end
    local old = def.isLegal
    updateFaction(source, def, isLegal and 'set_legal' or 'set_illegal',
        { is_legal = isLegal and 1 or 0 },
        function(d) d.isLegal = isLegal end, reason, 'admin', old, isLegal)
    return true
end

function Fac.SetOfficial(source, factionId, isOfficial, reason)
    local def = Fac.Get(factionId)
    if not def then return false, 'Örgüt bulunamadı.' end
    local old = def.isOfficial
    updateFaction(source, def, isOfficial and 'set_official' or 'unset_official',
        { is_official = isOfficial and 1 or 0 },
        function(d) d.isOfficial = isOfficial end, reason, 'admin', old, isOfficial)
    return true
end

function Fac.SetWhitelisted(source, factionId, whitelisted, reason)
    local def = Fac.Get(factionId)
    if not def then return false, 'Örgüt bulunamadı.' end
    local old = def.whitelisted
    updateFaction(source, def, whitelisted and 'whitelist_on' or 'whitelist_off',
        { whitelisted = whitelisted and 1 or 0 },
        function(d) d.whitelisted = whitelisted end, reason, 'admin', old, whitelisted)
    return true
end

-- Owner ataması: YALNIZ owner kolonu yazılır — üye satırlarına dokunulmaz
-- (review C1: owner-asla-satır-değil modeli; hedefin satırı varsa kalır,
-- çözüm owner-öncelikli olduğundan zararsız; eski owner'ın satırı varsa
-- sıradan üyeliğe döner).
function Fac.SetOwner(source, factionId, targetCharId, targetName, reason, logType)
    local def = Fac.Get(factionId)
    if not def then return false, 'Örgüt bulunamadı.' end
    local old = { charId = def.ownerCharId, name = def.ownerName }
    updateFaction(source, def, 'owner_changed',
        { owner_char_id = targetCharId, owner_name = targetName },
        function(d) d.ownerCharId = targetCharId; d.ownerName = targetName end,
        reason, logType or 'admin', old, { charId = targetCharId, name = targetName })
    Fac.PushMyFactionsAll()
    return true
end

function Fac.SetMaxMembers(source, factionId, maxMembers, reason)
    local def = Fac.Get(factionId)
    if not def then return false, 'Örgüt bulunamadı.' end
    if maxMembers ~= nil then
        maxMembers = tonumber(maxMembers)
        if not maxMembers or maxMembers < 1 or maxMembers > 500 or maxMembers ~= math.floor(maxMembers) then
            return false, 'Geçersiz limit (1-500 tam sayı veya none).'
        end
    end
    local old = def.maxMembers
    updateFaction(source, def, 'max_members_changed', { max_members = maxMembers },
        function(d) d.maxMembers = maxMembers end, reason, 'admin', old, maxMembers)
    return true
end

function Fac.SetDescription(source, factionId, description)
    local def = Fac.Get(factionId)
    if not def then return false, 'Örgüt bulunamadı.' end
    description = tostring(description or ''):sub(1, 500)
    local old = def.description
    updateFaction(source, def, 'description_changed', { description = description },
        function(d) d.description = description end, nil, 'action', old, description)
    return true
end

function Fac.SetBlipData(source, factionId, sprite, color, scale, reason)
    local def = Fac.Get(factionId)
    if not def then return false, 'Örgüt bulunamadı.' end
    sprite = tonumber(sprite); color = tonumber(color); scale = tonumber(scale)
    if not sprite or sprite < 1 or sprite > 900 then return false, 'Geçersiz sprite (1-900).' end
    if not color or color < 0 or color > 85 then return false, 'Geçersiz renk (0-85).' end
    if not scale or scale <= 0 or scale > 2.0 then return false, 'Geçersiz scale (0-2.0).' end
    local old = { sprite = def.blipSprite, color = def.blipColor, scale = def.blipScale }
    updateFaction(source, def, 'blip_changed',
        { blip_sprite = sprite, blip_color = color, blip_scale = scale },
        function(d) d.blipSprite = sprite; d.blipColor = color; d.blipScale = scale end,
        reason, 'admin', old, { sprite = sprite, color = color, scale = scale })
    return true
end

-- Blip aç/kapat — hem admin komutu hem yetkili panel kullanır (logType ayrımı).
function Fac.SetBlipEnabled(source, factionId, enabled, logType)
    local def = Fac.Get(factionId)
    if not def then return false, 'Örgüt bulunamadı.' end
    local old = def.blipEnabled
    updateFaction(source, def, enabled and 'blip_enabled' or 'blip_disabled',
        { blip_enabled = enabled and 1 or 0 },
        function(d) d.blipEnabled = enabled end, nil, logType or 'action', old, enabled)
    Fac.PushMyFactionsAll()
    return true
end

-- Birlik aşaması (spec 25): config-tabanlı katalog, davranışsız (otomatik
-- ilerleme/gereksinim YOK). logType admin komutu ile panel-üzeri leader
-- talebini (Config.Stage.LeaderCanSet=true) ayırt eder.
function Fac.SetStage(source, factionId, stageId, reason, logType)
    local def = Fac.Get(factionId)
    if not def then return false, 'Örgüt bulunamadı.' end
    if not Fac.IsValidStage(stageId) then
        local ids = {}
        for _, s in ipairs(Config.Stages) do ids[#ids + 1] = s.id end
        return false, 'Geçersiz aşama. Geçerliler: ' .. table.concat(ids, ', ')
    end
    local old = def.stageId
    updateFaction(source, def, 'stage_changed',
        { stage_id = stageId, stage_updated_at = os.date('%Y-%m-%d %H:%M:%S') },
        function(d) d.stageId = stageId end, reason, logType or 'admin', old, stageId)
    return true
end
