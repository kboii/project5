-- ════════════════════════════════════════════════════════════════════════
-- x_inventory/server/bridge.lua
-- Ortak identity/admin mantığı artık x_core'da merkezileşti; bu dosya sadece
-- x_core'a yönlenen ince bir sarmalayıcı. Başka bir framework'e geçerken
-- x_core/server/bridge.lua düzenlenir.
-- ════════════════════════════════════════════════════════════════════════

Bridge = {}

function Bridge.GetPlayerLicense(source)
    return exports['x_core']:GetPlayerLicense(source)
end

-- Aktif karakter kimliği (citizenid). Inventory owner_id = bu değer.
function Bridge.GetCharacterId(source)
    return exports['x_core']:GetCharacterId(source)
end

-- Okunabilir karakter adı
function Bridge.GetCharacterName(source)
    return exports['x_core']:GetCharacterName(source)
end

-- Admin seviyesi: x_core (o da x_admin varsa onu, yoksa Config.AdminLicenses'ı kullanır)
function Bridge.GetAdminLevel(source)
    return exports['x_core']:GetAdminLevel(source)
end

-- Oyuncu ped koordinatı (mesafe kontrolleri için)
function Bridge.GetCoords(source)
    local ped = GetPlayerPed(source)
    if ped == 0 then return nil end
    return GetEntityCoords(ped)
end

function Bridge.IsOnline(serverId)
    serverId = tonumber(serverId)
    return serverId ~= nil and GetPlayerName(serverId) ~= nil
end
