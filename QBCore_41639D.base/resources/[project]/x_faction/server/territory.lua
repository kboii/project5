-- x_faction - Bölge (territory) sistemi
-- Faz 3: bölge EKLEME artık iki adımlı — üye (territory_manage) TALEP açar,
-- yalnız SERVER ADMIN onaylar/reddeder (kullanıcı kararı: management üyesi
-- onaylayamaz, yalnız admin). Onaylanan bölgenin adı OTOMATİK yazılır: talep
-- anında client'ın çözdüğü cadde ismi (GetStreetNameAtCoord — client-only
-- native, bu yüzden coords SERVER-side yakalanır, yalnız İSİM client'tan gelir
-- — kozmetik veri, fiyat/permission gibi güvenlik-kritik değil). Silme/
-- görünürlük değişimi hâlâ doğrudan territory_manage aksiyonu (onay gerekmez).
--
-- income_display: yalnız GÖSTERGE (kullanıcı kararı — "şimdilik sadece
-- gösterge, sistemi sonra yazacağız"). Otomatik para hareketi YOK.
--
-- Bölge koordinatları TÜM client'lara (görünürlükten bağımsız) broadcast
-- edilir — "haritada gezen HERKES" popup görsün isteniyor (kullanıcı kararı);
-- visibility alanı yalnız panel/ekran verisinde filtre olarak kalır, dünya
-- bildirimini etkilemez.

FacTerritory = FacTerritory or {}

local VALID_ZONE_TYPES = {
    safehouse_area = true, street_area = true, neighborhood = true,
    business_front = true, meeting_area = true, hidden_zone = true, custom = true,
}

function FacTerritory.IsValidZoneType(zoneType)
    return VALID_ZONE_TYPES[zoneType] == true
end

function FacTerritory.GetAll(factionId)
    return MySQL.query.await(
        'SELECT * FROM faction_territories WHERE faction_id = ? ORDER BY created_at ASC',
        { tonumber(factionId) }) or {}
end

function FacTerritory.GetById(territoryId)
    return MySQL.single.await('SELECT * FROM faction_territories WHERE id = ?', { tonumber(territoryId) })
end

-- Görünürlük filtresi: viewer'ın territory_view_hidden yetkisi yoksa hidden
-- bölgeler DETAY olarak dönmez (yalnız "N gizli bölge var" sayısı — client'ta
-- gizleme tek başına güvenlik SAYILMAZ, filtre burada server-side uygulanır).
-- NOT: bu yalnız PANEL/EKRAN verisini filtreler — dünya (harita) bildirimi
-- görünürlükten bağımsızdır (aşağıdaki broadcast fonksiyonlarına bakın).
function FacTerritory.GetForViewer(factionId, canSeeHidden)
    local all = FacTerritory.GetAll(factionId)
    if canSeeHidden then
        return all, 0
    end
    local visible, hiddenCount = {}, 0
    for _, t in ipairs(all) do
        if t.visibility == 'public' then
            visible[#visible + 1] = t
        else
            hiddenCount = hiddenCount + 1
        end
    end
    return visible, hiddenCount
end

-- ── Dünya broadcast'ı (görünürlükten bağımsız — zone-enter popup için) ───────

local function netShape(t, factionLabel)
    return {
        id = t.id, factionId = t.faction_id, factionLabel = factionLabel,
        label = t.label, zoneType = t.zone_type,
        x = t.pos_x, y = t.pos_y, z = t.pos_z, radius = t.radius,
    }
end

function FacTerritory.SyncAll(target)
    local rows = MySQL.query.await('SELECT * FROM faction_territories', {}) or {}
    local list = {}
    for _, t in ipairs(rows) do
        local def = Fac.Get(t.faction_id)
        list[#list + 1] = netShape(t, def and def.label or t.label)
    end
    TriggerClientEvent('x_faction:client:syncTerritories', target or -1, list)
end

function FacTerritory.BroadcastUpsert(territoryId)
    local t = FacTerritory.GetById(territoryId)
    if not t then return end
    local def = Fac.Get(t.faction_id)
    TriggerClientEvent('x_faction:client:upsertTerritory', -1, netShape(t, def and def.label or t.label))
end

function FacTerritory.BroadcastRemove(territoryId)
    TriggerClientEvent('x_faction:client:removeTerritory', -1, tonumber(territoryId))
end

-- ── CRUD (doğrudan — admin komutu veya onaylanmış talep üzerinden) ───────────
-- actor: { charId, name, source, isAdmin } — hem admin komutları (adminActor)
-- hem panel aksiyonu (territory_manage rank yetkisi, co_leader varsayılan)
-- aynı fonksiyonlardan geçer; logType actor.isAdmin'e göre ayrılır.
function FacTerritory.Add(actor, factionId, zoneType, label, coords, incomeDisplay)
    local def = Fac.Get(factionId)
    if not def then return false, 'Örgüt bulunamadı.' end
    if not FacTerritory.IsValidZoneType(zoneType) then
        return false, 'Geçersiz bölge tipi (safehouse_area/street_area/neighborhood/business_front/meeting_area/hidden_zone/custom).'
    end
    label = tostring(label or ''):sub(1, 100)
    if label == '' then return false, 'Bölge adı gerekli.' end

    incomeDisplay = tonumber(incomeDisplay) or 0
    if incomeDisplay < 0 or incomeDisplay > Config.Territory.MaxIncomeDisplay or incomeDisplay ~= math.floor(incomeDisplay) then
        incomeDisplay = 0
    end

    -- Yarıçap DB kolon varsayılanına bırakılmaz — açıkça Config.Territory.
    -- DefaultRadius (kullanıcı kararı: ~3-4 sokak sınırı) yazılır.
    local insertId = MySQL.insert.await(
        [[INSERT INTO faction_territories (faction_id, label, zone_type, pos_x, pos_y, pos_z, radius, income_display, created_by_license, created_by_name)
          VALUES (?,?,?,?,?,?,?,?,?,?)]],
        { def.id, label, zoneType, coords.x, coords.y, coords.z, Config.Territory.DefaultRadius, incomeDisplay,
          GetPlayerLicense(actor.source), actor.name })
    if not insertId then return false, 'DB hatası: bölge eklenemedi.' end

    FacLog({
        logType = actor.isAdmin and 'admin' or 'action', factionId = def.id, action = 'territory_added',
        actorCharId = actor.charId, actorName = actor.name, actorSource = actor.source,
        newValue = { label = label, zoneType = zoneType, incomeDisplay = incomeDisplay },
    })
    FacTerritory.BroadcastUpsert(insertId)
    return true, nil, insertId
end

function FacTerritory.Delete(actor, factionId, territoryId, reason)
    local def = Fac.Get(factionId)
    if not def then return false, 'Örgüt bulunamadı.' end
    local t = FacTerritory.GetById(territoryId)
    if not t or t.faction_id ~= def.id then return false, 'Bölge bulunamadı.' end

    MySQL.update('DELETE FROM faction_territories WHERE id = ?', { t.id })
    FacLog({
        logType = actor.isAdmin and 'admin' or 'action', factionId = def.id, action = 'territory_deleted',
        actorCharId = actor.charId, actorName = actor.name, actorSource = actor.source, reason = reason,
        oldValue = { label = t.label, zoneType = t.zone_type },
    })
    FacTerritory.BroadcastRemove(t.id)
    return true
end

function FacTerritory.SetVisibility(actor, factionId, territoryId, visibility)
    local def = Fac.Get(factionId)
    if not def then return false, 'Örgüt bulunamadı.' end
    if visibility ~= 'public' and visibility ~= 'hidden' then
        return false, 'Geçersiz görünürlük (public/hidden).'
    end
    local t = FacTerritory.GetById(territoryId)
    if not t or t.faction_id ~= def.id then return false, 'Bölge bulunamadı.' end

    local old = t.visibility
    MySQL.update('UPDATE faction_territories SET visibility = ? WHERE id = ?', { visibility, t.id })
    FacLog({
        logType = actor.isAdmin and 'admin' or 'action', factionId = def.id, action = 'territory_visibility_changed',
        actorCharId = actor.charId, actorName = actor.name, actorSource = actor.source,
        oldValue = old, newValue = visibility,
    })
    return true
end

function FacTerritory.SetIncome(actor, factionId, territoryId, incomeDisplay)
    local def = Fac.Get(factionId)
    if not def then return false, 'Örgüt bulunamadı.' end
    incomeDisplay = tonumber(incomeDisplay)
    if not incomeDisplay or incomeDisplay < 0 or incomeDisplay > Config.Territory.MaxIncomeDisplay or incomeDisplay ~= math.floor(incomeDisplay) then
        return false, ('Geçersiz haraç göstergesi (0-%d tam sayı).'):format(Config.Territory.MaxIncomeDisplay)
    end
    local t = FacTerritory.GetById(territoryId)
    if not t or t.faction_id ~= def.id then return false, 'Bölge bulunamadı.' end

    local old = t.income_display
    MySQL.update('UPDATE faction_territories SET income_display = ? WHERE id = ?', { incomeDisplay, t.id })
    FacLog({
        logType = actor.isAdmin and 'admin' or 'action', factionId = def.id, action = 'territory_income_changed',
        actorCharId = actor.charId, actorName = actor.name, actorSource = actor.source,
        oldValue = old, newValue = incomeDisplay,
    })
    return true
end

-- ── Talep akışı (üye açar, YALNIZ admin onaylar/reddeder — kullanıcı kararı) ──
-- Tamamen in-memory (x_faction/server/invites.lua'nın pendingByTarget deseniyle
-- aynı ruh) — resource restart'ında kaybolur, admin'e yeniden talep açtırılır.

local pendingRequests = {}   -- [id] = { id, factionId, factionLabel, requesterCharId, requesterName, requesterSource, zoneType, streetName, coords, incomeDisplay, requestedAt }
local nextRequestId = 0

function FacTerritory.HasPendingRequest(factionId)
    factionId = tonumber(factionId)
    for _, p in pairs(pendingRequests) do
        if p.factionId == factionId then return true end
    end
    return false
end

function FacTerritory.ListPending(factionId)
    factionId = factionId and tonumber(factionId)
    local list = {}
    for _, p in pairs(pendingRequests) do
        if not factionId or p.factionId == factionId then
            list[#list + 1] = p
        end
    end
    table.sort(list, function(a, b) return a.id < b.id end)
    return list
end

function FacTerritory.GetPendingById(reqId)
    return pendingRequests[tonumber(reqId)]
end

-- actor: { charId, name, source } — coords SERVER-side yakalanır (çağıran,
-- panelAction dispatcher'ında GetEntityCoords(GetPlayerPed(source)) okur ve
-- buraya geçirir); streetName client'ın GetStreetNameAtCoord çözümü (kozmetik).
-- Dönüş: true | false, err, requestId
function FacTerritory.RequestAdd(factionId, actor, zoneType, streetName, coords, incomeDisplay)
    local def = Fac.Get(factionId)
    if not def then return false, 'Örgüt bulunamadı.' end
    if not FacTerritory.IsValidZoneType(zoneType) then
        return false, 'Geçersiz bölge tipi (safehouse_area/street_area/neighborhood/business_front/meeting_area/hidden_zone/custom).'
    end
    if FacTerritory.HasPendingRequest(def.id) then
        return false, 'Bu örgütün zaten admin onayı bekleyen bir bölge talebi var.'
    end

    incomeDisplay = tonumber(incomeDisplay) or 0
    if incomeDisplay < 0 or incomeDisplay > Config.Territory.MaxIncomeDisplay or incomeDisplay ~= math.floor(incomeDisplay) then
        return false, ('Geçersiz haraç göstergesi (0-%d tam sayı).'):format(Config.Territory.MaxIncomeDisplay)
    end

    streetName = tostring(streetName or ''):sub(1, 100)
    if streetName == '' then streetName = 'Bilinmeyen Cadde' end

    nextRequestId = nextRequestId + 1
    local reqId = nextRequestId
    pendingRequests[reqId] = {
        id = reqId, factionId = def.id, factionLabel = def.label,
        requesterCharId = actor.charId, requesterName = actor.name, requesterSource = actor.source,
        zoneType = zoneType, streetName = streetName,
        coords = { x = coords.x, y = coords.y, z = coords.z },
        incomeDisplay = incomeDisplay, requestedAt = os.time(),
    }

    FacLog({
        logType = 'action', factionId = def.id, action = 'territory_request_created',
        actorCharId = actor.charId, actorName = actor.name, actorSource = actor.source,
        newValue = { zoneType = zoneType, streetName = streetName, incomeDisplay = incomeDisplay },
    })

    -- Çevrimiçi, facterritoryadd yetkisi olan TÜM adminlere bildirim (spam
    -- riski düşük — bölge talebi sık olmayan bir olay).
    for _, src in ipairs(GetPlayers()) do
        src = tonumber(src)
        if HasAdminPermission(src, 'facterritoryadd') then
            SendChatMessage(src, 'info',
                ('Yeni bölge talebi #%d: "%s" örgütü — %s (%s). Onay: /facterritoryapprove %d | Red: /facterritorydeny %d [sebep]')
                :format(reqId, def.label, streetName, zoneType, reqId, reqId))
        end
    end
    return true, nil, reqId
end

-- Dönüş: true | false, err, territoryId
function FacTerritory.Approve(reqId, adminSource, labelOverride)
    local p = pendingRequests[tonumber(reqId)]
    if not p then return false, 'Bu talep bulunamadı (belki zaten işlendi ya da geçersiz ID).' end

    local label = tostring(labelOverride or p.streetName or ''):sub(1, 100)
    if label == '' then label = 'Bilinmeyen Cadde' end

    local adminActor = {
        charId = GetCharacterId(adminSource), name = GetCharacterName(adminSource),
        source = adminSource, isAdmin = true,
    }
    local ok, err, territoryId = FacTerritory.Add(adminActor, p.factionId, p.zoneType, label, p.coords, p.incomeDisplay)
    if not ok then return false, err end

    pendingRequests[tonumber(reqId)] = nil
    FacLog({
        logType = 'admin', factionId = p.factionId, action = 'territory_request_approved',
        actorSource = adminSource, targetCharId = p.requesterCharId, targetName = p.requesterName,
        newValue = { label = label, zoneType = p.zoneType, incomeDisplay = p.incomeDisplay },
    })

    if p.requesterSource and GetPlayerName(p.requesterSource) then
        SendChatMessage(p.requesterSource, 'success', ('Bölge talebiniz onaylandı: %s'):format(label))
    end
    return true, nil, territoryId
end

function FacTerritory.Deny(reqId, adminSource, reason)
    local p = pendingRequests[tonumber(reqId)]
    if not p then return false, 'Bu talep bulunamadı (belki zaten işlendi ya da geçersiz ID).' end
    pendingRequests[tonumber(reqId)] = nil

    FacLog({
        logType = 'admin', factionId = p.factionId, action = 'territory_request_denied',
        actorSource = adminSource, targetCharId = p.requesterCharId, targetName = p.requesterName,
        reason = reason, oldValue = { zoneType = p.zoneType, streetName = p.streetName },
    })

    if p.requesterSource and GetPlayerName(p.requesterSource) then
        SendChatMessage(p.requesterSource, 'error',
            ('Bölge talebiniz reddedildi.%s'):format(reason and (' Sebep: ' .. reason) or ''))
    end
    return true
end

AddEventHandler('playerDropped', function()
    local src = source
    -- Talep sahibinin bağlantısı koparsa requesterSource geçersizleşir —
    -- talep DB'ye yazılmadığından (henüz onaylanmadı) kaybolması zararsızdır,
    -- yalnız sonuç bildirimi (onay/red) artık kimseye gitmez (silent, sorun değil).
    for id, p in pairs(pendingRequests) do
        if p.requesterSource == src then
            pendingRequests[id].requesterSource = nil
        end
    end
end)
