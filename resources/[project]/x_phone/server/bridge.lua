-- ════════════════════════════════════════════════════════════════════════
-- x_phone - Bridge (framework adapter katmanı)
-- Dış dünyaya açılan TEK kapı: kimlik (x_core), envanter (x_inventory),
-- bildirim (x_notify), acil durum (x_police), ses (voice.lua ayrı adapter).
-- Framework değişirse yalnız bu dosya (+ voice.lua) dokunulur; çekirdek
-- telefon mantığı hiçbir framework detayı bilmez. Tüm dış çağrılar pcall'lı.
-- ════════════════════════════════════════════════════════════════════════

Bridge = {}

-- ── Kimlik (x_core) ──────────────────────────────────────────────────────────

function Bridge.GetCharacterId(source)
    local ok, result = pcall(function()
        return exports.x_core:GetCharacterId(source)
    end)
    if ok then return result end
    return nil
end

function Bridge.GetCharacterName(source)
    local ok, result = pcall(function()
        return exports.x_core:GetCharacterName(source)
    end)
    if ok and result then return result end
    return ('Oyuncu #%d'):format(source or 0)
end

function Bridge.GetPlayerLicense(source)
    return GetPlayerIdentifierByType(source, 'license')
end

function Bridge.GetAdminLevel(source)
    local ok, result = pcall(function()
        return exports.x_admin:GetAdminLevel(source)
    end)
    if ok then return tonumber(result) or 0 end
    return 0
end

function Bridge.HasAdminPermission(source, permKey)
    if source == 0 then return true end   -- konsol her zaman yetkili
    local required = Config.AdminPermissions[permKey] or 99
    return Bridge.GetAdminLevel(source) >= required
end

function Bridge.IsOnline(source)
    return source and GetPlayerName(source) ~= nil
end

function Bridge.GetCoords(source)
    local ped = GetPlayerPed(source)
    if not ped or ped == 0 then return nil end
    return GetEntityCoords(ped)
end

-- ── Envanter (x_inventory) ───────────────────────────────────────────────────

-- Oyuncunun karakter envanterinde bu item id gerçekten var mı?
function Bridge.HasItem(source, itemId)
    local ok, result = pcall(function()
        return exports.x_inventory:HasItemById(source, itemId)
    end)
    return ok and result == true
end

-- Item satırı (cache'ten): { id, item_name, amount, metadata, ... } | nil
function Bridge.GetItem(itemId)
    local ok, result = pcall(function()
        return exports.x_inventory:GetItemById(itemId)
    end)
    if ok then return result end
    return nil
end

function Bridge.UpdateItemMetadata(itemId, metadata)
    local ok, result = pcall(function()
        return exports.x_inventory:UpdateItemMetadata(itemId, metadata)
    end)
    return ok and result == true
end

-- Item'ı ŞU AN taşıyan online oyuncunun source'u (yoksa nil) —
-- arama/SMS yönlendirmesinin kalbi. Export'u task kapsamında x_inventory'ye
-- ekliyoruz (FindHolderSourceByItemId).
function Bridge.FindHolderSource(itemId)
    local ok, result = pcall(function()
        return exports.x_inventory:FindHolderSourceByItemId(itemId)
    end)
    if ok then return result end
    return nil
end

-- Oyuncunun envanterindeki TÜM telefon itemları (item satır listesi)
function Bridge.FindPhoneItems(source)
    local out = {}
    local ok, invId = pcall(function()
        return exports.x_inventory:GetCharacterInvId(source)
    end)
    if not ok or not invId then return out end
    local ok2, inv = pcall(function()
        return exports.x_inventory:GetInventoryById(invId)
    end)
    if not ok2 or type(inv) ~= 'table' then return out end
    for _, it in ipairs(inv.items or {}) do
        if it.name == Config.ItemName or it.item_name == Config.ItemName then
            out[#out + 1] = it
        end
    end
    return out
end

-- Karaktere telefon itemi ver (admin /phonegive) — satırı döndürür (id dahil)
function Bridge.GivePhoneItem(characterId)
    local ok, row = pcall(function()
        return exports.x_inventory:AddItemReturnRow('character', characterId, Config.ItemName, 1, {})
    end)
    if ok then return row end
    return nil
end

function Bridge.RefreshInventory(source)
    pcall(function() exports.x_inventory:RefreshCharacterInventory(source) end)
end

-- ── Bildirim (x_notify, client-side export) ─────────────────────────────────

function Bridge.Notify(source, message, notifyType, duration)
    if not source then return end
    TriggerClientEvent('x_phone:client:notify', source, message, notifyType or 'info', duration or 5000)
end

-- ── Acil durum (x_police dispatch) ───────────────────────────────────────────
-- Dönüş: callId | nil, err

function Bridge.CreateDispatch(callType, callerName, message, coords)
    if GetResourceState('x_police') ~= 'started' then
        return nil, 'police_offline'
    end
    local ok, callId = pcall(function()
        return exports.x_police:CreateDispatchCall(callType, callerName, message, coords)
    end)
    if ok and callId then return callId end
    return nil, 'dispatch_failed'
end
