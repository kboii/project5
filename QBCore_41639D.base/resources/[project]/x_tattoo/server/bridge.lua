-- x_tattoo - Bridge to external systems
-- Ortak identity/admin/economy/chat mantığı x_core'da merkezileşti; bu dosya
-- sadece x_core'a yönelen ince bir sarmalayıcı (x_barber/server/bridge.lua
-- BİREBİR deseni). İmzalar ve çağrı yerleri (GetCharacterId(source) vb.)
-- diğer x_* sistemleriyle aynı.

function DbBool(v) return v == 1 or v == true end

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
-- characterId alır (source değil) — x_core gerekirse online oyuncuyu
-- citizenid üzerinden tarayarak bulur (QBCore native fallback için).

function GetBankBalance(characterId)
    return exports['x_core']:GetBankBalance(characterId)
end

function GetCash(characterId)
    return exports['x_core']:GetCash(characterId)
end

-- Config.PaymentAccount'a göre doğru hesabın bakiyesini döner (x_clothing/
-- x_barber'daki GetBalance ile aynı desen). 'both' modunda paymentMethod
-- parametresi ile hangi hesap sorgulanacağı belirlenir.
function GetBalance(characterId, paymentMethod)
    local method = paymentMethod or Config.PaymentAccount
    if method == 'cash' then return GetCash(characterId) end
    if method == 'bank' then return GetBankBalance(characterId) end
    -- 'both' + method verilmemiş: cash öncelikli göster (yalnız bilgi amaçlı)
    return GetCash(characterId)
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

-- Config.PaymentAccount 'both' ise resolvedMethod client'ın seçtiği
-- 'cash'/'bank' olmalı; 'cash'/'bank' sabitse o zorunlu kılınır (client'ın
-- gönderdiği paymentMethod YOK SAYILIR — tek hesap modunda manipülasyon riski
-- olmasın diye).
function ResolvePaymentMethod(clientChoice)
    if Config.PaymentAccount == 'both' then
        return (clientChoice == 'bank') and 'bank' or 'cash'
    end
    return Config.PaymentAccount
end

function RemoveMoney(characterId, amount, reason, paymentMethod)
    if paymentMethod == 'bank' then
        return RemoveBankMoney(characterId, amount, reason)
    end
    return RemoveCash(characterId, amount, reason)
end

function AddMoney(characterId, amount, reason, paymentMethod)
    if paymentMethod == 'bank' then
        local ok = AddBankMoney(characterId, amount, reason)
        return ok, amount
    end
    return AddCash(characterId, amount, reason)
end

-- ── Chat ──────────────────────────────────────────────────────────────────────

function SendChatMessage(source, messageType, message)
    exports['x_core']:SendChatMessage(source, messageType, message, '[Dövme]')
end
