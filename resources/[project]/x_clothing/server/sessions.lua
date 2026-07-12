-- x_clothing - Shop session tokens
-- Artık x_core'un genel session store'una yönlenen ince bir sarmalayıcı
-- ('x_clothing' resourceName'i ile namespace'lenir, x_barber'ın kendi
-- oturumlarıyla çakışmaz). Çağrı yerleri değişmedi.

-- Creates (or replaces) a session for this player and returns the token.
function CreateShopSession(source, shopId, charId)
    return exports['x_core']:CreateSession('x_clothing', source, { shopId = shopId, charId = charId })
end

-- Returns true + session meta, or false + reason string.
function ValidateShopSession(source, sessionId, shopId)
    return exports['x_core']:ValidateSession('x_clothing', source, sessionId, function(meta)
        return meta.shopId == shopId
    end, Config.SessionTimeoutSeconds)
end

function DestroyShopSession(source)
    exports['x_core']:DestroySession('x_clothing', source)
end
