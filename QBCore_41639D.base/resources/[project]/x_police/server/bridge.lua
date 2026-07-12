-- ════════════════════════════════════════════════════════════════════════
-- x_police - Bridge (x_core kimlik + x_faction üyelik + x_economy para +
-- x_admin seviye). Tüm dış resource çağrıları pcall'lıdır; polis kimliği
-- kararının tek kaynağı x_faction'dır.
-- ════════════════════════════════════════════════════════════════════════

Bridge = {}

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

-- ── Para (x_economy ledger üzerinden — sessiz para yok edilmez) ──────────────

function Bridge.GetBalance(charId, accountType)
    local ok, result = pcall(function()
        return exports.x_economy:GetBalance(charId, accountType)
    end)
    if ok then return tonumber(result) or 0 end
    return 0
end

-- Dönüş: ok(boolean), txId
function Bridge.RemoveMoney(charId, accountType, amount, reason, metadata)
    local ok, success, txId = pcall(function()
        return exports.x_economy:RemoveMoney(charId, accountType, amount, reason, metadata)
    end)
    if ok then return success == true, txId end
    return false, nil
end

-- ── Polis kimliği (x_faction) ────────────────────────────────────────────────
-- Karakterin polis-tipli (Config.PoliceTypes) AKTİF bir faction'daki durumu.
-- Dönüş: nil | { factionId, factionName, factionLabel, grade, rankLabel,
--                isSupervisor, isLeader }
function Bridge.GetPoliceStanding(characterId)
    if not characterId then return nil end

    local ok, data = pcall(function()
        return exports.x_faction:GetCharacterFactions(characterId)
    end)
    if not ok or type(data) ~= 'table' then return nil end

    -- Üyelikler
    for _, m in ipairs(data.memberOf or {}) do
        if Config.PoliceTypes[m.factionType] and m.status == 'active' then
            local rank = nil
            pcall(function()
                rank = exports.x_faction:GetFactionRank(characterId, m.factionId)
            end)
            local grade  = (rank and rank.grade) or m.grade or 0
            local isLead = rank and (rank.isLeader or rank.role == 'owner') or false
            local isMgmt = rank and rank.isManagement or false
            return {
                factionId    = m.factionId,
                factionName  = m.name,
                factionLabel = m.label,
                grade        = grade,
                rankLabel    = (rank and rank.rankLabel) or m.rankLabel or '?',
                isLeader     = isLead,
                isSupervisor = isLead or isMgmt or (grade >= Config.SupervisorMinGrade),
            }
        end
    end

    -- Sahiplikler (owner üye satırı taşımaz — proje kuralı)
    for _, f in ipairs(data.owned or {}) do
        if Config.PoliceTypes[f.factionType] and f.status == 'active' then
            local rank = nil
            pcall(function()
                rank = exports.x_faction:GetFactionRank(characterId, f.id)
            end)
            return {
                factionId    = f.id,
                factionName  = f.name,
                factionLabel = f.label,
                grade        = (rank and rank.grade) or 999,
                rankLabel    = (rank and rank.rankLabel) or 'Lider',
                isLeader     = true,
                isSupervisor = true,
            }
        end
    end

    return nil
end

-- ── Bildirim ─────────────────────────────────────────────────────────────────

function Bridge.Notify(source, message, notifyType, duration)
    if not source then return end
    TriggerClientEvent('x_police:client:notify', source, message, notifyType or 'info', duration or 5000)
end
