-- x_clothing - Bridge to external systems
-- Ortak identity/admin/economy mantığı artık x_core'da merkezileşti; bu dosya
-- sadece x_core'a yönlenen ince bir sarmalayıcı. İmzalar ve çağrı yerleri
-- (GetCharacterId(source) vb.) değişmedi.

-- ── Identity ─────────────────────────────────────────────────────────────────

function GetPlayerLicense(source)
    return exports['x_core']:GetPlayerLicense(source)
end

function GetCharacterId(source)
    return exports['x_core']:GetCharacterId(source)
end

function GetCharacterName(source)
    return exports['x_core']:GetCharacterName(source)
end

-- ── Admin ─────────────────────────────────────────────────────────────────────

function GetAdminLevel(source)
    return exports['x_core']:GetAdminLevel(source)
end

function HasAdminPermission(source, permission)
    return exports['x_core']:HasAdminPermission(source, Config.AdminPermissions, permission)
end

-- ── Economy ───────────────────────────────────────────────────────────────────
-- Primary: x_core (kendi içinde x_economy export'unu dener, sonra QBCore
-- native Player.Functions money API'sine düşer). Config.UseEconomy false ise
-- (test modu) hiç çağrılmaz.

-- GetBalance(characterId, playerSource)
-- playerSource is optional but strongly recommended; skipping it forces a full player scan.
function GetBalance(characterId, playerSource)
    if not Config.UseEconomy then return 999999 end
    if Config.PaymentAccount == 'cash' then
        return exports['x_core']:GetCash(characterId, playerSource)
    end
    return exports['x_core']:GetBankBalance(characterId, playerSource)
end

-- DeductMoney(characterId, amount, reason, playerSource)
function DeductMoney(characterId, amount, reason, playerSource)
    if not Config.UseEconomy then return true end
    if amount <= 0 then return true end
    if Config.PaymentAccount == 'cash' then
        return exports['x_core']:RemoveCash(characterId, amount, reason, playerSource)
    end
    return exports['x_core']:RemoveBankMoney(characterId, amount, reason, playerSource)
end

-- RefundMoney(characterId, amount, reason, playerSource)
function RefundMoney(characterId, amount, reason, playerSource)
    if not Config.UseEconomy then return true end
    if amount <= 0 then return true end
    if Config.PaymentAccount == 'cash' then
        return exports['x_core']:AddCash(characterId, amount, reason, playerSource)
    end
    return exports['x_core']:AddBankMoney(characterId, amount, reason, playerSource)
end

-- ── Inventory ─────────────────────────────────────────────────────────────────

function AddInventoryItem(source, itemName, amount, metadata)
    if not Config.UseInventoryClothingItems then return true end
    local ok, result = pcall(function()
        return exports['x_inventory']:AddItem(source, itemName, amount, metadata)
    end)
    return ok and result or false
end

function EquipClothingItem(source, slot, metadata)
    if not Config.UseEquipmentSlots then return true end
    local ok, result = pcall(function()
        return exports['x_inventory']:EquipItem(source, slot, metadata)
    end)
    return ok and result or false
end

function UnequipClothingSlot(source, slot)
    if not Config.UseEquipmentSlots then return true end
    local ok, result = pcall(function()
        return exports['x_inventory']:UnequipSlot(source, slot)
    end)
    return ok and result or false
end

-- ── Faction ───────────────────────────────────────────────────────────────────

function IsInFaction(source, factionId)
    local ok, result = pcall(function()
        return exports['x_faction']:IsInFaction(source, factionId)
    end)
    return ok and result or false
end

function HasFactionPermission(source, permission)
    local ok, result = pcall(function()
        return exports['x_faction']:HasPermission(source, permission)
    end)
    return ok and result or false
end

-- ── Chat ──────────────────────────────────────────────────────────────────────
-- SendSystemMessage kendi gri rengini korur (x_core'un paylaşılan paletinde
-- karşılığı yok) — SendErrorMessage kırmızısı paletle birebir aynı olduğu
-- için x_core'a yönlendirildi.

function SendSystemMessage(source, message)
    TriggerClientEvent('chat:addMessage', source, {
        color = { 200, 200, 200 },
        args  = { '[Kıyafet]', message },
    })
end

function SendErrorMessage(source, message)
    exports['x_core']:SendChatMessage(source, 'error', message, '[Kıyafet]')
end
