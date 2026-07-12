-- x_nametag - Loglama
-- Bilinçli olarak MİNİMAL: normal render/damage/health-bar akışı HİÇ
-- loglanmaz (spec kuralı — "sürekli render edilen bir sistem sürekli log
-- üretmemeli"). Yalnız spoof denemesi / şüpheli istek / admin override
-- işlemleri loglanır. Kendi SQL tablosu YOK — x_core'un paylaşılan
-- system_logs'una yazılır (bu hacimde ayrı bir tabloya gerek yok).

NametagLogs = {}

function NametagLogs.Suspicious(source, action, details)
    local charId = Bridge.GetCharacterId(source)
    local ok = pcall(function()
        exports['x_core']:LogAction('x_nametag', {
            action      = action,
            actorCharId = charId,
            actorName   = Bridge.GetCharacterName(source) or ('source:' .. tostring(source)),
            details     = details,
        })
    end)
    if not ok then
        print(('[x_nametag] UYARI: log yazılamadı (action=%s)'):format(tostring(action)))
    end
end

function NametagLogs.Admin(source, action, details)
    local charId = Bridge.GetCharacterId(source)
    pcall(function()
        exports['x_core']:LogAction('x_nametag', {
            action      = 'admin_' .. action,
            actorCharId = charId,
            actorName   = Bridge.GetCharacterName(source) or ('source:' .. tostring(source)),
            details     = details,
        })
    end)
end
