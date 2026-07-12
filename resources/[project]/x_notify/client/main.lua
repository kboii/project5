-- x_notify - Global bildirim sistemi

local nextId = 0
local function newId() nextId = nextId + 1; return nextId end

-- Bildirim goster, id donus deger olarak verir
-- type: 'info' | 'success' | 'warning' | 'error'
-- duration: ms cinsinden sure (nil = otomatik kapanmaz)
function Notify(text, notifyType, duration)
    local id = newId()
    SendNUIMessage({ action = 'show', id = id, text = tostring(text or ''), type = notifyType or 'info' })
    if duration and duration > 0 then
        SetTimeout(duration, function()
            SendNUIMessage({ action = 'hide', id = id })
        end)
    end
    return id
end

-- Mevcut bildirimi guncelle
function NotifyUpdate(id, text)
    if not id then return end
    SendNUIMessage({ action = 'update', id = id, text = tostring(text or '') })
end

-- Bildirimi kapat
function NotifyHide(id)
    if not id then return end
    SendNUIMessage({ action = 'hide', id = id })
end

exports('Notify',       Notify)
exports('NotifyUpdate', NotifyUpdate)
exports('NotifyHide',   NotifyHide)

-- Event API: baska resource'lar exports olmadan da kullanabilir
AddEventHandler('x_notify:show', function(text, type, duration)
    Notify(text, type, duration)
end)