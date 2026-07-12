-- x_animations - Server Bridge
-- Ortak identity/admin/chat mantığı artık x_core'da merkezileşti; bu dosya
-- sadece x_core'a yönlenen ince bir sarmalayıcı. İmzalar/çağrı yerleri
-- (Bridge.GetCharacterId(source) vb.) değişmedi. Inventory/police/EMS
-- köprüleri x_core kapsamı dışında, aynen kalıyor.

Bridge = {}

function Bridge.GetPlayerLicense(source)
    return exports['x_core']:GetPlayerLicense(source)
end

function Bridge.GetCharacterId(source)
    return exports['x_core']:GetCharacterId(source)
end

function Bridge.GetCharacterName(source)
    return exports['x_core']:GetCharacterName(source)
end

function Bridge.GetAdminLevel(source)
    return exports['x_core']:GetAdminLevel(source)
end

-- ----------------------------------------------------------------
-- Inventory
-- ----------------------------------------------------------------

function Bridge.HasItem(source, itemName, amount)
    amount = amount or 1
    local charId = Bridge.GetCharacterId(source)
    local ok, result = pcall(function()
        return exports['x_inventory']:HasItem('character', charId, itemName, amount)
    end)
    if ok and type(result) == 'boolean' then return result end
    return true  -- inventory sistemi baglı değilse geçir
end

function Bridge.RemoveItem(source, itemName, amount)
    amount = amount or 1
    local charId = Bridge.GetCharacterId(source)
    pcall(function()
        exports['x_inventory']:RemoveItem('character', charId, itemName, amount)
    end)
end

-- ----------------------------------------------------------------
-- State kontrolleri (Police / EMS bridge)
-- ----------------------------------------------------------------

function Bridge.IsPlayerCuffed(source)
    local ok, result = pcall(function() return exports['x_police']:IsPlayerCuffed(source) end)
    return ok and result == true
end

function Bridge.IsPlayerInjured(source)
    local ok, result = pcall(function() return exports['x_ems']:IsPlayerInjured(source) end)
    return ok and result == true
end

function Bridge.IsPlayerDead(source)
    local ok, result = pcall(function() return exports['x_ems']:IsPlayerDead(source) end)
    return ok and result == true
end

function Bridge.CanPlayerBeCarried(source)
    return Bridge.IsPlayerInjured(source) or Bridge.IsPlayerCuffed(source)
end

function Bridge.CanPlayerBeDragged(source)
    return Bridge.IsPlayerInjured(source) or Bridge.IsPlayerCuffed(source)
end

-- ----------------------------------------------------------------
-- Chat
-- ----------------------------------------------------------------
-- NOT: renk paleti x_core'unkiyle (error/warning tonları) tam eşleşmiyor,
-- görünür bir renk değişikliği olmaması için burada yerel bırakıldı.

function Bridge.SendChatMessage(source, msgType, message)
    local colors = {
        success = { 100, 255, 100 },
        error   = { 255, 100, 100 },
        info    = { 100, 200, 255 },
        warning = { 255, 200, 100 },
    }
    TriggerClientEvent('chat:addMessage', source, {
        color = colors[msgType] or { 200, 200, 200 },
        args  = { '[Animasyon]', message },
    })
end

-- Yakın oyunculara /me benzeri mesaj (client-side mesafe filtresi yapar)
function Bridge.SendNearbyMe(source, text)
    TriggerClientEvent('x_animations:client:nearbyText', -1, source, text, 'me')
end

function Bridge.SendNearbyDo(source, text)
    TriggerClientEvent('x_animations:client:nearbyText', -1, source, text, 'do')
end
