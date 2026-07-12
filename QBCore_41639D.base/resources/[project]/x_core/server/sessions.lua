-- x_core - Genel session (oturum token) sistemi
-- x_clothing'in sessions.lua'sı ve x_barber'ın shops.lua içindeki oturum
-- mantığının ortak hali. Replay saldırılarına karşı: satın alma isteği,
-- mağaza/panel açılırken üretilen sessionId'yi taşımalı.
--
-- ÖNEMLİ: session'lar resourceName + source ikilisiyle namespace'lenir
-- (Sessions[resourceName][source]) — TEK bir düz "Sessions[source]" tablosu
-- olsaydı, bir oyuncu aynı anda x_clothing VE x_barber açtığında ikincisi
-- birincisinin session'ını sessizce ezerdi. Her resource kendi bucket'ında
-- izole kalır, bu bugünkü (resource başına ayrı yerel tablo) davranışla
-- birebir aynı izolasyonu korur.

local Sessions = {}  -- Sessions[resourceName][source] = { sessionId, meta, openedAt }

local function randHex(n)
    local parts = {}
    for i = 1, n do parts[i] = ('%02x'):format(math.random(0, 255)) end
    return table.concat(parts)
end

-- Yeni bir session oluşturur (varsa aynı resource+source için eskisinin yerini alır).
-- meta: resource'a özel serbest tablo (shopId, charId, allowedCategories, ...).
function CreateSession(resourceName, source, meta)
    Sessions[resourceName] = Sessions[resourceName] or {}
    local sessionId = randHex(16)
    Sessions[resourceName][source] = {
        sessionId = sessionId,
        meta      = meta or {},
        openedAt  = GetGameTimer(),
    }
    return sessionId
end

-- ValidateSession(resourceName, source, sessionId, matchFn, timeoutSeconds)
-- matchFn(meta) -> bool, opsiyonel (nil ise sadece token+timeout kontrolü yapılır).
-- Dönüş: true, meta  |  false, reasonString ('no_session'|'invalid_token'|'shop_mismatch'|'session_expired')
function ValidateSession(resourceName, source, sessionId, matchFn, timeoutSeconds)
    local bucket = Sessions[resourceName]
    local s = bucket and bucket[source]
    if not s then return false, 'no_session' end
    if not sessionId or s.sessionId ~= sessionId then return false, 'invalid_token' end
    if matchFn and not matchFn(s.meta) then return false, 'shop_mismatch' end

    local elapsed = (GetGameTimer() - s.openedAt) / 1000
    if elapsed > (timeoutSeconds or Config.DefaultSessionTimeoutSeconds) then
        bucket[source] = nil
        return false, 'session_expired'
    end
    return true, s.meta
end

function DestroySession(resourceName, source)
    local bucket = Sessions[resourceName]
    if bucket then bucket[source] = nil end
end

AddEventHandler('playerDropped', function()
    local src = source
    for _, bucket in pairs(Sessions) do
        bucket[src] = nil
    end
end)
