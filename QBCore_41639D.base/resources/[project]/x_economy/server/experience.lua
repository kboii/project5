Exp = {}

function Exp.Add(charId, amount, reason)
    amount = math.floor(math.max(0, amount))
    if amount == 0 then return end

    local state = PlayerState.GetByCharId(charId)
    if not state then
        return Exp.AddOffline(charId, amount, reason)
    end

    local oldLevel       = state.level
    state.experience     = state.experience + amount
    state.level, state.experience = Level.CheckLevelUp(state.level, state.experience)
    state.progressionDirty = true

    -- Rutin playtime exp'i loglamiyoruz (150 oyuncu x dakika = cok fazla satir)
    if reason ~= 'active_playtime' then
        EconLog.ExpAdded(charId, amount, reason, state.experience, state.level)
    end

    local gained = state.level - oldLevel
    if gained > 0 and state.source then
        EconLog.LevelUp(charId, state.license, state.name, oldLevel, state.level)
        local msg
        if gained == 1 then
            msg = string.format('Tebrikler! Karakteriniz Level %d\'e ulasti.', state.level)
        else
            msg = string.format('Tebrikler! %d level atladiniz! Artik Level %d.', gained, state.level)
        end
        Bridge.SendChatMessage(state.source, 'success', msg)
    end
end

function Exp.Remove(charId, amount, adminData)
    amount = math.floor(math.max(0, amount))
    if amount == 0 then return end
    local state = PlayerState.GetByCharId(charId)
    if not state then return end
    state.experience = math.max(0, state.experience - amount)
    state.progressionDirty = true
    EconLog.AdminAction({
        action      = 'take_xp',
        adminLicense = adminData and adminData.license,
        adminCharId = adminData and adminData.charId,
        adminName   = adminData and adminData.name,
        targetCharId = charId,
        amount      = amount,
    })
end

function Exp.Set(charId, amount, adminData)
    amount = math.floor(math.max(0, amount))
    local state = PlayerState.GetByCharId(charId)
    if not state then return end
    state.experience = amount
    state.progressionDirty = true
    EconLog.AdminAction({
        action      = 'set_xp',
        adminLicense = adminData and adminData.license,
        adminCharId = adminData and adminData.charId,
        adminName   = adminData and adminData.name,
        targetCharId = charId,
        amount      = amount,
    })
end

function Exp.AddOffline(charId, amount, reason)
    MySQL.update(
        'UPDATE character_progression SET experience = experience + ? WHERE character_id = ?',
        { math.floor(amount), charId }
    )
end
