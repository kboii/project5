-- x_business - Noktalar (entrance/exit/management) + giriş/çıkış + panel açma
-- Tüm etkileşimler server-side mesafe doğrulamasından geçer: client'ın zone
-- action'ı sadece bir İSTEK gönderir, kararı burası verir.

BizPoints = BizPoints or {}

local VALID_POINT_TYPES = {
    entrance = true, exit = true, management = true,
    -- future-ready (bu aşamada davranışsız, ileriki modüller kullanacak):
    storage = true, service_counter = true, locker = true,
}

-- ── Nokta CRUD ────────────────────────────────────────────────────────────────

function BizPoints.IsValidType(pointType)
    return VALID_POINT_TYPES[pointType] == true
end

-- UPSERT: aynı işletme+tip için tek satır (UNIQUE uq_business_point).
function BizPoints.Set(businessId, pointType, coords, heading)
    local def = Biz.Get(businessId)
    if not def then return false, 'İşletme bulunamadı.' end
    if not BizPoints.IsValidType(pointType) then return false, 'Geçersiz nokta tipi.' end

    MySQL.insert.await(
        [[INSERT INTO business_points (business_id, point_type, pos_x, pos_y, pos_z, heading, radius)
          VALUES (?,?,?,?,?,?,?)
          ON DUPLICATE KEY UPDATE pos_x = VALUES(pos_x), pos_y = VALUES(pos_y),
            pos_z = VALUES(pos_z), heading = VALUES(heading)]],
        { def.id, pointType, coords.x, coords.y, coords.z, heading or 0.0, Config.Points.DefaultRadius })

    def.points[pointType] = {
        x = coords.x, y = coords.y, z = coords.z,
        heading = heading or 0.0, radius = Config.Points.DefaultRadius,
    }
    Biz.BroadcastUpsert(def.id)
    return true
end

function BizPoints.Clear(businessId, pointType)
    local def = Biz.Get(businessId)
    if not def then return false, 'İşletme bulunamadı.' end
    if not def.points[pointType] then return false, 'Bu nokta zaten tanımlı değil.' end

    MySQL.update('DELETE FROM business_points WHERE business_id = ? AND point_type = ?',
        { def.id, pointType })
    def.points[pointType] = nil
    Biz.BroadcastUpsert(def.id)
    return true
end

-- ── Ortak doğrulama ───────────────────────────────────────────────────────────

-- Oyuncu noktaya yeterince yakın mı? (nokta tanımsızsa false, 'no_point')
local function nearPoint(source, def, pointType)
    local p = def.points[pointType]
    if not p then return false, 'no_point' end
    local pcoords = GetEntityCoords(GetPlayerPed(source))
    if #(pcoords - vector3(p.x, p.y, p.z)) > Config.Points.MaxActionDistance then
        return false, 'too_far'
    end
    return true, nil
end

-- ── Giriş / çıkış (yalnız interior_type='teleport') ───────────────────────────
-- Giriş/çıkış logu oyuncu+işletme başına cooldown'ludur (spam önleme).

local entryLogCooldowns = {}  -- [source .. ':' .. bizId] = lastLogTime

local function logEntryExit(source, businessId, action)
    if not Config.Entry.LogEntryExit then return end
    local key = source .. ':' .. businessId
    local now = GetGameTimer()
    if entryLogCooldowns[key] and (now - entryLogCooldowns[key]) < (Config.Entry.EntryLogCooldownSeconds * 1000) then
        return
    end
    entryLogCooldowns[key] = now
    BizLog({ logType = 'action', businessId = businessId, action = action, actorSource = source })
end

local function entryBlocked(def)
    if def.status == 'inactive' and Config.Entry.BlockWhenInactive then return true end
    if def.status == 'suspended' and Config.Entry.BlockWhenSuspended then return true end
    return false
end

-- fromType noktasında doğrula, toType noktasına ışınla.
local function doTeleport(source, businessId, fromType, toType, action)
    local def = Biz.Get(businessId)
    if not def then
        SendChatMessage(source, 'error', 'Geçersiz işletme.')
        return
    end
    if def.interiorType ~= 'teleport' then
        SendChatMessage(source, 'error', 'Bu işletmede ışınlanmalı giriş yok.')
        return
    end
    if entryBlocked(def) then
        SendChatMessage(source, 'error', 'Bu işletme şu anda kapalı.')
        return
    end

    local okNear, nearErr = nearPoint(source, def, fromType)
    if not okNear then
        if nearErr == 'too_far' then
            BizLogSuspicious(source, 'remote_' .. action, def.id, { point = fromType })
        end
        SendChatMessage(source, 'error', 'Kapıya yeterince yakın değilsin.')
        return
    end

    local target = def.points[toType]
    if not target then
        -- Nokta eksik/hatalı: crash yok, temiz hata (spec kuralı).
        SendChatMessage(source, 'error', 'Bu işletmenin iç/dış noktası tanımlı değil. Bir yetkiliye bildir.')
        return
    end

    local payload = { x = target.x, y = target.y, z = target.z, heading = target.heading }
    -- Sadece İÇERİ giriş (toType='exit') shell taşır — dışarı çıkışta
    -- (toType='entrance') gerçek dünyaya dönülüyor, shell gerekmiyor.
    if toType == 'exit' and def.interiorId then
        local shellDef = Config.InteriorShells[def.interiorId]
        if shellDef then payload.shellExport = shellDef.export end
    end

    TriggerClientEvent('x_business:client:teleport', source, payload)
    logEntryExit(source, def.id, action)
end

function BizPoints.TryEnter(source, businessId)
    doTeleport(source, businessId, 'entrance', 'exit', 'business_entered')
end

function BizPoints.TryExit(source, businessId)
    doTeleport(source, businessId, 'exit', 'entrance', 'business_exited')
end

RegisterNetEvent('x_business:server:tryEnter', function(businessId)
    BizPoints.TryEnter(source, tonumber(businessId))
end)

RegisterNetEvent('x_business:server:tryExit', function(businessId)
    BizPoints.TryExit(source, tonumber(businessId))
end)

-- ── Management panel açma ─────────────────────────────────────────────────────
-- Zone herkese görünür; gerçek kapı burası: mesafe + status + permission.
-- Başarılıysa x_core session'ı oluşturulur ve panel verisi gönderilir.

function BizPoints.TryOpenManagement(source, businessId)
    local def = Biz.Get(businessId)
    if not def then
        SendChatMessage(source, 'error', 'Geçersiz işletme.')
        return
    end

    local charId = GetCharacterId(source)
    if not charId then return end

    if def.status == 'suspended' and not Config.ManagementWhenSuspended then
        SendChatMessage(source, 'error', 'Bu işletme askıya alınmış durumda.')
        return
    end

    local okNear, nearErr = nearPoint(source, def, 'management')
    if not okNear then
        if nearErr == 'too_far' then
            BizLogSuspicious(source, 'remote_management_attempt', def.id, {})
        end
        SendChatMessage(source, 'error', 'Yönetim noktasına yeterince yakın değilsin.')
        return
    end

    local role, perms = BizEmployees.ResolvePermissions(charId, def.id)
    if not role or not perms.access_management then
        BizLogSuspicious(source, 'unauthorized_management_attempt', def.id, { charId = charId })
        SendChatMessage(source, 'error', 'Bu işletmenin yönetimine erişimin yok.')
        return
    end

    local sessionId = exports['x_core']:CreateSession('x_business', source, {
        businessId = def.id, charId = charId,
    })

    TriggerClientEvent('x_business:client:openPanel', source, {
        sessionId = sessionId,
        panel     = BuildPanelData(def, role, perms),
    })

    BizLog({ logType = 'action', businessId = def.id, action = 'management_opened', actorSource = source })
end

RegisterNetEvent('x_business:server:openManagement', function(businessId)
    BizPoints.TryOpenManagement(source, tonumber(businessId))
end)

-- Panel verisi — points.lua ve management.lua ortak kullanır (aksiyon
-- sonrası taze panel de bununla üretilir).
function BuildPanelData(def, viewerRole, viewerPerms)
    local typeDef = Biz.TypeDef(def.type)
    local interiorLabels = { none = 'Dış Mekân', mlo = 'MLO İç Mekân', teleport = 'Teleport İç Mekân' }
    return {
        id            = def.id,
        name          = def.name,
        typeLabel     = typeDef.label,
        status        = def.status,
        description   = def.description or '',
        ownerName     = def.ownerName or 'Sahipsiz',
        interiorLabel = interiorLabels[def.interiorType] or 'Dış Mekân',
        blipEnabled   = def.blipEnabled,
        publicVisible = def.publicVisible,
        employeeLimit = def.employeeLimit or Config.DefaultEmployeeLimit,
        employees     = BizEmployees.GetAll(def.id),
        viewerRole    = viewerRole,
        viewerPerms   = viewerPerms,
        assignableRoles = Config.AssignableRoles,
    }
end

AddEventHandler('playerDropped', function()
    local src = source
    for key in pairs(entryLogCooldowns) do
        if key:match('^' .. src .. ':') then entryLogCooldowns[key] = nil end
    end
end)
