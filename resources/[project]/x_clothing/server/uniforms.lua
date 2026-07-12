-- x_clothing - Faction / business uniform infrastructure

local function safeDecode(str, fallback)
    if not str or str == '' then return fallback end
    local ok, t = pcall(json.decode, str)
    return (ok and type(t) == 'table') and t or fallback
end

-- ── Create uniform ────────────────────────────────────────────────────────────

function CreateUniform(factionId, businessId, outfitName, components, props, cb)
    MySQL.insert(
        [[INSERT INTO character_outfits
            (character_id, outfit_name, components, props, is_uniform, faction_id, business_id)
          VALUES ('0', ?, ?, ?, 1, ?, ?)]],
        {
            outfitName,
            json.encode(components),
            json.encode(props),
            factionId  or nil,
            businessId or nil,
        },
        function(id)
            if cb then cb(id ~= nil, id) end
        end
    )
end

-- ── Get uniforms for faction ──────────────────────────────────────────────────

function GetUniformsForFaction(factionId, cb)
    MySQL.query(
        'SELECT * FROM character_outfits WHERE is_uniform = 1 AND faction_id = ?',
        { factionId },
        function(rows)
            local uniforms = {}
            for _, row in ipairs(rows or {}) do
                uniforms[#uniforms + 1] = {
                    id         = row.id,
                    name       = row.outfit_name,
                    factionId  = row.faction_id,
                    businessId = row.business_id,
                    components = safeDecode(row.components, {}),
                    props      = safeDecode(row.props, {}),
                }
            end
            cb(uniforms)
        end
    )
end

-- ── Apply uniform ─────────────────────────────────────────────────────────────

function ApplyUniform(source, uniformId, cb)
    local charId = GetCharacterId(source)
    if not charId then
        if cb then cb(false, 'no_character') end
        return
    end

    MySQL.single(
        'SELECT * FROM character_outfits WHERE id = ? AND is_uniform = 1',
        { uniformId },
        function(row)
            if not row then
                if cb then cb(false, 'not_found') end
                return
            end

            if row.faction_id and not IsInFaction(source, row.faction_id) then
                if cb then cb(false, 'no_permission') end
                return
            end

            local components = safeDecode(row.components, {})
            local props      = safeDecode(row.props, {})

            local function doApply()
                SaveCharacterClothing(charId, components, props, {
                    source      = 'uniform',
                    reason      = row.outfit_name,
                    actorSource = source,
                }, function(ok, normComps, normProps)
                    if not ok then
                        if cb then cb(false, 'save_failed') end
                        return
                    end

                    TriggerClientEvent('x_clothing:client:applyFinalClothing', source, normComps, normProps)

                    LogClothingAction({
                        action      = 'uniform_applied',
                        actorCharId = charId,
                        actorName   = GetCharacterName(source),
                        targetCharId = charId,
                        details     = {
                            uniformId  = uniformId,
                            outfitName = row.outfit_name,
                            factionId  = row.faction_id,
                        },
                    })

                    if cb then cb(true) end
                end)
            end

            -- If configured, snapshot current state before overwriting with uniform
            if Config.StorePreviousBeforeUniform then
                GetCurrentClothing(charId, function(curComps, curProps)
                    if curComps then
                        local compJson = pcall(json.encode, curComps) and json.encode(curComps) or '{}'
                        local propJson = pcall(json.encode, curProps) and json.encode(curProps) or '{}'
                        MySQL.insert(
                            [[INSERT INTO character_clothing_snapshots
                                (character_id, components, props, source, reason, version)
                              VALUES (?, ?, ?, 'uniform', 'pre_uniform_snapshot',
                                      (SELECT COALESCE(version,1) FROM character_clothing_current WHERE character_id = ?))]],
                            { charId, compJson, propJson, charId }
                        )
                    end
                    doApply()
                end)
            else
                doApply()
            end
        end
    )
end

-- ── Remove uniform (restore last personal snapshot) ───────────────────────────

function RemoveUniform(source, cb)
    local charId = GetCharacterId(source)
    if not charId then
        if cb then cb(false) end
        return
    end

    RestoreLastValidClothing(charId, source, function(ok, comps, props)
        if ok then
            TriggerClientEvent('x_clothing:client:applyFinalClothing', source, comps, props)
            LogClothingAction({
                action      = 'uniform_removed',
                actorCharId = charId,
                actorName   = GetCharacterName(source),
                details     = { method = 'snapshot_restore' },
            })
        end
        if cb then cb(ok) end
    end)
end

-- ── Exports ───────────────────────────────────────────────────────────────────

exports('CreateUniform',         CreateUniform)
exports('ApplyUniform',          ApplyUniform)
exports('RemoveUniform',         RemoveUniform)
exports('GetUniformsForFaction', GetUniformsForFaction)
