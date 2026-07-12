-- x_vehicle - Bridge (framework köprüsü)
-- Ortak identity/admin/economy/chat mantığı artık x_core'da merkezileşti;
-- VehicleBridge.* namespace'i ve çağrı yerleri değişmedi, sadece gövdeler
-- x_core'a yönlenen ince sarmalayıcılar oldu.

VehicleBridge = {}

-- x_vehicle tarihsel olarak license'ı 'license:' prefix'i OLMADAN kullanıyor
-- (VehicleBridge.GetAdminLevel dışında bu formatı okuyan başka yer yoksa da,
-- mevcut davranışı bozmamak için burada strip ediliyor).
function VehicleBridge.GetPlayerLicense(source)
    local full = exports['x_core']:GetPlayerLicense(source)
    return full and full:sub(9) or nil
end

function VehicleBridge.GetCharacterId(source)
    return exports['x_core']:GetCharacterId(source)
end

function VehicleBridge.GetCharacterName(source)
    return exports['x_core']:GetCharacterName(source)
end

function VehicleBridge.GetAdminLevel(source)
    return exports['x_core']:GetAdminLevel(source)
end

-- PD yetki kontrolu — x_core kapsamı dışında (generic admin level değil,
-- doğrudan x_admin permission string'i kontrolü).
function VehicleBridge.HasPDPermission(source)
    local ok, result = pcall(function()
        return exports['x_admin']:HasPermission(source, Config.PDPermission)
    end)
    return ok and result == true
end

-- x_economy entegrasyonu
function VehicleBridge.RemoveBankMoney(charId, amount, reason)
    if not Config.UseEconomy then return true end
    return exports['x_core']:RemoveBankMoney(charId, amount, reason)
end

function VehicleBridge.AddBankMoney(charId, amount, reason)
    if not Config.UseEconomy then return end
    exports['x_core']:AddBankMoney(charId, amount, reason)
end

function VehicleBridge.GetBankBalance(charId)
    if not Config.UseEconomy then return 0 end
    return exports['x_core']:GetBankBalance(charId)
end

-- x_inventory entegrasyonu
-- Başarılı olursa true, envanter doluysa false döner
function VehicleBridge.GiveKeyItem(source, vehicleUid, plate)
    if not Config.UseInventory or not Config.UseKeysAsItems then return true end
    local charId = VehicleBridge.GetCharacterId(source)
    if not charId then return false end
    local ok, result = pcall(function()
        return exports['x_inventory']:AddItem('character', charId, 'vehicle_key', 1, {
            vehicleUid = vehicleUid,
            plate      = plate,
        })
    end)
    return ok and result ~= false
end

function VehicleBridge.RemoveKeyItem(source, vehicleUid)
    if not Config.UseInventory or not Config.UseKeysAsItems then return end
    local charId = VehicleBridge.GetCharacterId(source)
    if not charId then return end
    pcall(function()
        exports['x_inventory']:RemoveItem('character', charId, 'vehicle_key', 1, function(meta)
            return meta and meta.vehicleUid == vehicleUid
        end)
    end)
end

function VehicleBridge.HasKeyItem(source, vehicleUid)
    if not Config.UseInventory or not Config.UseKeysAsItems then return false end
    local charId = VehicleBridge.GetCharacterId(source)
    if not charId then return false end
    local ok, result = pcall(function()
        return exports['x_inventory']:HasItem('character', charId, 'vehicle_key', 1, function(meta)
            return meta and meta.vehicleUid == vehicleUid
        end)
    end)
    return ok and result == true
end

-- Trunk / glovebox
function VehicleBridge.OpenTrunk(source, vehicleUid, plate, grid)
    if not Config.UseInventory then return end
    local charId = VehicleBridge.GetCharacterId(source)
    if not charId then return end
    pcall(function()
        exports['x_inventory']:OpenInventoryFor(source, 'vehicle_trunk_' .. vehicleUid)
    end)
end

function VehicleBridge.OpenGlovebox(source, vehicleUid, plate, grid)
    if not Config.UseInventory then return end
    local charId = VehicleBridge.GetCharacterId(source)
    if not charId then return end
    pcall(function()
        exports['x_inventory']:OpenInventoryFor(source, 'vehicle_glovebox_' .. vehicleUid)
    end)
end

function VehicleBridge.SendChatMessage(source, msgType, message)
    exports['x_core']:SendChatMessage(source, msgType, message, '[Araç]')
end
