-- x_property - Boot + exportlar + oyuncu senkronu

-- ── Boot ──────────────────────────────────────────────────────────────────────

CreateThread(function()
    Wait(500)  -- oxmysql hazırlığı
    Prop.LoadAll()
    PropPurchase.BootReconcile()
    print('[x_property] Mülk sistemi hazır.')
end)

-- Client bağlanınca güncel listeyi ister (zones.lua 2 sn sonra çağırır).
RegisterNetEvent('x_property:server:requestSync', function()
    local src = source
    Prop.SyncAll(src)
    Prop.PushMyProperties(src)
end)

-- Karakter yüklenince kişisel mülk listesi gönderilir (kendi-evim blip'i).
-- (İçeride-relog kurtarması access.lua'daki PlayerLoaded handler'ında.)
AddEventHandler('QBCore:Server:PlayerLoaded', function(player)
    local src = player and player.PlayerData and player.PlayerData.source
    if src then
        Wait(1000)
        Prop.PushMyProperties(src)
    end
end)

-- ── Exportlar (spec bölüm 17) ─────────────────────────────────────────────────

-- Tam def döndürmek yerine dış tüketiciye güvenli düz kopya.
local function plainProperty(def)
    if not def then return nil end
    return {
        id            = def.id,
        name          = def.name,
        label         = def.label,
        propertyType  = def.propertyType,
        address       = Prop.AddressOf(def),
        description   = def.description,
        ownerCharId   = def.ownerCharId,
        ownerName     = def.ownerName,
        status        = def.status,
        isLocked      = def.isLocked,
        salePrice     = def.salePrice,
        rentPrice     = def.rentPrice,
        isForSale     = def.isForSale,
        isForRent     = def.isForRent,
        publicVisible = def.publicVisible,
        interiorType  = def.interiorType,
        interiorId    = def.interiorId,
        useBucket     = def.useBucket,
        points        = def.points,
    }
end

exports('GetProperty', function(propertyId)
    return plainProperty(Prop.Get(propertyId))
end)

exports('GetActiveProperties', function()
    local list = {}
    for _, def in pairs(Prop.cache) do
        if def.status ~= 'inactive' and def.status ~= 'suspended' then
            list[#list + 1] = plainProperty(def)
        end
    end
    return list
end)

-- Karakterin SAHİP olduğu + resident olduğu mülkler.
exports('GetCharacterProperties', function(characterId)
    local owned, residentOf = {}, {}
    for _, def in pairs(Prop.cache) do
        if def.ownerCharId == characterId then
            owned[#owned + 1] = plainProperty(def)
        end
    end
    for _, r in ipairs(PropResidents.GetPropertiesOf(characterId)) do
        residentOf[#residentOf + 1] = {
            propertyId = r.property_id, role = r.role,
            name = r.name, propertyType = r.property_type, status = r.status,
        }
    end
    return { owned = owned, residentOf = residentOf }
end)

exports('IsPropertyOwner', function(characterId, propertyId)
    local def = Prop.Get(propertyId)
    return def ~= nil and def.ownerCharId == characterId
end)

exports('IsPropertyResident', function(characterId, propertyId)
    return PropResidents.GetRow(propertyId, characterId) ~= nil
end)

exports('HasPropertyPermission', function(characterId, propertyId, permission)
    return PropResidents.HasPermission(characterId, propertyId, permission)
end)

exports('GetPropertyResidents', function(propertyId)
    return PropResidents.GetAll(propertyId)
end)

-- Programatik owner ataması (via='export' loglanır; sebep zorunluluğu admin
-- komut katmanına aittir — export tüketicisi kendi gerekçesini geçebilir).
exports('SetPropertyOwner', function(propertyId, characterId, reason)
    local targetName = characterId and GetOfflineCharacterName(characterId) or nil
    return Prop.SetOwner(nil, propertyId, characterId, targetName, reason or 'export', 'admin')
end)

exports('AddPropertyResident', function(propertyId, characterId, role)
    local name = GetOfflineCharacterName(characterId)
    return PropResidents.Add(propertyId, characterId, name, role or 'resident',
        { charId = 'system', name = 'export', rank = 999, isAdmin = true })
end)

exports('RemovePropertyResident', function(propertyId, characterId)
    return PropResidents.Remove(propertyId, characterId,
        { charId = 'system', name = 'export', rank = 999, isAdmin = true }, 'export')
end)

exports('SetPropertyStatus', function(propertyId, status, reason)
    if status == 'inactive' or status == 'suspended' then
        PropAccess.EjectOccupants(propertyId, 'Mülk kapatıldı — dışarı alındın.')
    end
    return Prop.SetStatus(nil, propertyId, status, reason or 'export', 'admin')
end)

exports('SetPropertyLocked', function(propertyId, locked)
    return Prop.SetLocked(nil, propertyId, locked == true, 'action', nil)
end)

exports('GetPropertyPoints', function(propertyId)
    local def = Prop.Get(propertyId)
    return def and def.points or nil
end)

exports('UpdatePropertyBlip', function(propertyId, blipData)
    if type(blipData) ~= 'table' then return false, 'blipData tablosu gerekli.' end
    if blipData.enabled ~= nil then
        Prop.SetBlipEnabled(nil, propertyId, blipData.enabled == true, 'admin')
    end
    if blipData.sprite and blipData.color and blipData.scale then
        return Prop.SetBlipData(nil, propertyId, blipData.sprite, blipData.color, blipData.scale, 'export')
    end
    return true
end)

exports('PurchaseProperty', function(characterId, propertyId, paymentMethod)
    return PropPurchase.ExportPurchase(characterId, propertyId, paymentMethod)
end)

exports('CanEnterProperty', function(characterId, propertyId)
    return PropAccess.CanEnter(characterId, Prop.Get(propertyId))
end)

-- Occupancy: diğer sistemler için (örn. x_vehicle /spawncar guard'ı —
-- içerideyken "yanına spawn" aracı z-altı void'e düşürmesin).
exports('IsInsideProperty', function(source)
    return PropAccess.IsInside(tonumber(source))
end)
