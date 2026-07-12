-- x_nametag - Dış sistem köprüsü
-- Ev deseni: her dış çağrı pcall'lu — x_police/x_faction o an başlamamışsa
-- bile nametag sistemi çökmez (yalnız polis rengi/rütbesi gösterilmez).

Bridge = {}

function Bridge.GetCharacterId(source)
    local ok, result = pcall(function()
        return exports['x_core']:GetCharacterId(source)
    end)
    return ok and result or nil
end

-- x_core zaten "Ad Soyad" birleşik döndürüyor (bkz. x_core/server/bridge.lua) —
-- burada tekrar firstname/lastname ayrıştırmaya gerek yok.
function Bridge.GetCharacterName(source)
    local ok, result = pcall(function()
        return exports['x_core']:GetCharacterName(source)
    end)
    return (ok and result and result ~= '') and result or nil
end

function Bridge.IsPlayerLoaded(source)
    local ok, result = pcall(function()
        return exports['x_core']:IsPlayerLoaded(source)
    end)
    return ok and result or false
end

function Bridge.GetAdminLevel(source)
    local ok, result = pcall(function()
        return exports['x_core']:GetAdminLevel(source)
    end)
    return (ok and type(result) == 'number') and result or 0
end

function Bridge.HasAdminPermission(source, permKey)
    local ok, result = pcall(function()
        return exports['x_core']:HasAdminPermission(source, Config.AdminPermissions, permKey)
    end)
    return ok and result or false
end

-- ── Polis (x_police) ─────────────────────────────────────────────────────────
-- x_police'in TEK gerçek kaynak olduğu polis kimliği/rütbe sorgusu. İkisi de
-- x_police'e YENİ eklenen (bkz. teslim raporu) export'lar.

function Bridge.IsPoliceCharacter(characterId)
    if not characterId then return false end
    local ok, result = pcall(function()
        return exports['x_police']:IsPoliceCharacter(characterId)
    end)
    return ok and result or false
end

-- Dönüş: nil | { rankLabel, grade, isSupervisor, factionLabel }
function Bridge.GetPoliceRankInfo(characterId)
    if not characterId then return nil end
    local ok, result = pcall(function()
        return exports['x_police']:GetPoliceRankInfo(characterId)
    end)
    if ok and type(result) == 'table' then return result end
    return nil
end

function Bridge.IsPlayerOnDuty(source)
    local ok, result = pcall(function()
        return exports['x_police']:IsPlayerOnDuty(source)
    end)
    return ok and result or false
end
