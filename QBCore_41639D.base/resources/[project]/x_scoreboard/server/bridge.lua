-- x_scoreboard - dış sistem köprüsü
-- Ev deseni: framework/sistem erişimi tek dosyada toplanır, her çağrı
-- pcall'ludur — x_economy gibi opsiyonel bağımlılıklar yoksa liste yine
-- çalışır (level/süre alanları boş kalır).
Bridge = {}

function Bridge.IsPlayerLoaded(source)
    local ok, loaded = pcall(function()
        return exports['x_core']:IsPlayerLoaded(source)
    end)
    return ok and loaded or false
end

function Bridge.GetCharacterId(source)
    local ok, charId = pcall(function()
        return exports['x_core']:GetCharacterId(source)
    end)
    return ok and charId or nil
end

function Bridge.GetCharacterName(source)
    local ok, name = pcall(function()
        return exports['x_core']:GetCharacterName(source)
    end)
    return (ok and name) or 'Bilinmiyor'
end

function Bridge.GetAdminLevel(source)
    local ok, level = pcall(function()
        return exports['x_core']:GetAdminLevel(source)
    end)
    return (ok and type(level) == 'number') and level or 0
end

-- x_economy'nin progression sistemi (character_progression tablosu).
-- Online oyuncular için memory'den okur, DB'ye inmez.
function Bridge.GetCharacterLevel(charId)
    if not charId then return nil end
    local ok, level = pcall(function()
        return exports['x_economy']:GetCharacterLevel(charId)
    end)
    return (ok and type(level) == 'number') and level or nil
end

function Bridge.GetPlaytimeMinutes(charId)
    if not charId then return nil end
    local ok, minutes = pcall(function()
        return exports['x_economy']:GetPlaytimeMinutes(charId)
    end)
    return (ok and type(minutes) == 'number') and minutes or nil
end
