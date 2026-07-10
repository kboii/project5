-- x_barber - Bridge to external systems
-- Ortak identity/admin/economy/chat mantığı artık x_core'da merkezileşti;
-- bu dosya sadece x_core'a yönlenen ince bir sarmalayıcı. İmzalar ve çağrı
-- yerleri (GetCharacterId(source) vb.) değişmedi.

function GetPlayerLicense(source)
    return exports['x_core']:GetPlayerLicense(source)
end

function GetCharacterId(source)
    return exports['x_core']:GetCharacterId(source)
end

function GetCharacterName(source)
    return exports['x_core']:GetCharacterName(source)
end

-- ── Karakter / spawn durumu ──────────────────────────────────────────────────

function IsPlayerLoaded(source)
    return exports['x_core']:IsPlayerLoaded(source)
end

function IsPlayerInCharacterSelect(source)
    return exports['x_core']:IsPlayerInCharacterSelect(source)
end

-- ── Admin ─────────────────────────────────────────────────────────────────────

function GetAdminLevel(source)
    return exports['x_core']:GetAdminLevel(source)
end

function HasAdminPermission(source, permission)
    return exports['x_core']:HasAdminPermission(source, Config.AdminPermissions, permission)
end

-- ── Economy ───────────────────────────────────────────────────────────────────
-- Bu fonksiyonlar characterId alır (source değil) — x_core gerekirse online
-- oyuncuyu citizenid üzerinden tarayarak bulur (QBCore native fallback için).

function GetBankBalance(characterId)
    return exports['x_core']:GetBankBalance(characterId)
end

function GetCash(characterId)
    return exports['x_core']:GetCash(characterId)
end

-- Config.PaymentAccount'a göre doğru hesabın bakiyesini döner — önceden
-- shops.lua her yerde doğrudan GetBankBalance çağırıyordu, Config.PaymentAccount
-- 'cash' olsa bile oyuncuya YANLIŞ (banka) bakiyesi gösteriliyor/kontrol
-- ediliyordu (x_clothing/server/bridge.lua'daki GetBalance ile aynı desen).
function GetBalance(characterId)
    if Config.PaymentAccount == 'cash' then
        return GetCash(characterId)
    end
    return GetBankBalance(characterId)
end

function RemoveBankMoney(characterId, amount, reason)
    return exports['x_core']:RemoveBankMoney(characterId, amount, reason)
end

function RemoveCash(characterId, amount, reason)
    return exports['x_core']:RemoveCash(characterId, amount, reason)
end

function AddBankMoney(characterId, amount, reason)
    return exports['x_core']:AddBankMoney(characterId, amount, reason)
end

function AddCash(characterId, amount, reason)
    return exports['x_core']:AddCash(characterId, amount, reason)
end

-- ── Chat ──────────────────────────────────────────────────────────────────────

function SendChatMessage(source, messageType, message)
    exports['x_core']:SendChatMessage(source, messageType, message, '[Berber]')
end
