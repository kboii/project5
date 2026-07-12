-- x_business - Boot + oyuncu senkronu + dış API (exportlar)
-- Diğer sistemler (market/restoran/POS/stok... modülleri) işletme omurgasına
-- SADECE buradaki exportlar üzerinden bağlanır.

-- ── Boot ──────────────────────────────────────────────────────────────────────

AddEventHandler('onResourceStart', function(res)
    if res ~= GetCurrentResourceName() then return end
    -- MySQL.query.await kullanan LoadAll bir thread içinde çağrılmalı.
    CreateThread(function()
        Biz.LoadAll()
    end)
end)

-- Oyuncu karaktere girince mevcut işletmeleri gönder (branches.lua deseni).
AddEventHandler('QBCore:Server:PlayerLoaded', function(player)
    if not Biz.loaded then return end
    Biz.SyncAll(player.PlayerData.source)
end)

RegisterNetEvent('x_business:server:requestSync', function()
    if not Biz.loaded then return end
    Biz.SyncAll(source)
end)

-- ── Exportlar (spec bölüm 12 birebir) ────────────────────────────────────────
-- Okuma exportları cache/DB'den; yazma exportları loglanır (details.via='export',
-- aktör 'system'). Yazma exportları reason parametresi kabul eder (opsiyonel).

local function systemActor()
    return { charId = nil, name = 'system(export)', source = nil, rank = 999, isAdmin = true }
end

-- Dışarıya cache referansı DEĞİL sade kopya tablo verilir (dış resource'un
-- cache'i bozmasını engeller).
local function businessPlain(def)
    if not def then return nil end
    return {
        id = def.id, name = def.name, label = def.label, type = def.type,
        description = def.description, status = def.status,
        ownerCharacterId = def.ownerCharId, ownerName = def.ownerName,
        publicVisible = def.publicVisible, blipEnabled = def.blipEnabled,
        interiorType = def.interiorType, interiorId = def.interiorId,
        employeeLimit = def.employeeLimit or Config.DefaultEmployeeLimit,
        metadata = def.metadata,
    }
end

exports('GetBusiness', function(businessId)
    return businessPlain(Biz.Get(businessId))
end)

-- Sahibi characterId olan ilk işletme (nil = yok).
exports('GetBusinessByOwner', function(characterId)
    for _, def in pairs(Biz.cache) do
        if def.ownerCharId == characterId then
            return businessPlain(def)
        end
    end
    return nil
end)

-- Karakterin bağlı olduğu TÜM işletmeler (sahiplik + çalışanlık).
exports('GetCharacterBusinesses', function(characterId)
    local list = {}
    for id, def in pairs(Biz.cache) do
        if def.ownerCharId == characterId then
            list[#list + 1] = { businessId = id, name = def.name, type = def.type, status = def.status, role = 'owner' }
        end
    end
    for _, row in ipairs(BizEmployees.GetBusinessesOf(characterId)) do
        list[#list + 1] = { businessId = row.business_id, name = row.name, type = row.type, status = row.status, role = row.role }
    end
    return list
end)

exports('IsBusinessOwner', function(characterId, businessId)
    local def = Biz.Get(businessId)
    return (def and characterId and def.ownerCharId == characterId) or false
end)

exports('IsBusinessEmployee', function(characterId, businessId)
    if not characterId then return false end
    return BizEmployees.GetRow(businessId, characterId) ~= nil
end)

exports('HasBusinessPermission', function(characterId, businessId, permission)
    return BizEmployees.HasPermission(characterId, businessId, permission)
end)

exports('GetBusinessEmployees', function(businessId)
    return BizEmployees.GetAll(businessId)
end)

exports('SetBusinessOwner', function(businessId, characterId, reason)
    local targetName = characterId and GetOfflineCharacterName(characterId) or nil
    local ok, err = Biz.SetOwner(nil, businessId, characterId, targetName,
        reason or 'export', 'action')
    return ok, err
end)

exports('AddBusinessEmployee', function(businessId, characterId, role, reason)
    local targetName = GetOfflineCharacterName(characterId)
    local actor = systemActor()
    local ok, err = BizEmployees.Hire(businessId, characterId, targetName, role or 'employee', actor)
    return ok, err
end)

exports('RemoveBusinessEmployee', function(businessId, characterId, reason)
    local ok, err = BizEmployees.Fire(businessId, characterId, systemActor(), reason or 'export')
    return ok, err
end)

exports('SetBusinessStatus', function(businessId, status, reason)
    local ok, err = Biz.SetStatus(nil, businessId, status, reason or 'export', 'action')
    return ok, err
end)

exports('GetActiveBusinesses', function()
    local list = {}
    for _, def in pairs(Biz.cache) do
        if def.status == 'active' then
            list[#list + 1] = businessPlain(def)
        end
    end
    return list
end)

exports('GetBusinessPoints', function(businessId)
    local def = Biz.Get(businessId)
    if not def then return nil end
    local points = {}
    for pType, p in pairs(def.points) do
        points[pType] = { x = p.x, y = p.y, z = p.z, heading = p.heading, radius = p.radius }
    end
    return points
end)

-- blipData: { sprite, color, scale, enabled } — verilen alanlar güncellenir.
exports('UpdateBusinessBlip', function(businessId, blipData)
    local def = Biz.Get(businessId)
    if not def or type(blipData) ~= 'table' then return false, 'İşletme bulunamadı.' end
    if blipData.enabled ~= nil then
        local ok, err = Biz.SetBlipEnabled(nil, businessId, blipData.enabled and true or false, 'action')
        if not ok then return false, err end
    end
    if blipData.sprite or blipData.color or blipData.scale then
        local ok, err = Biz.SetBlipData(nil, businessId,
            blipData.sprite or def.blipSprite,
            blipData.color or def.blipColor,
            blipData.scale or def.blipScale, 'export')
        if not ok then return false, err end
    end
    return true
end)
