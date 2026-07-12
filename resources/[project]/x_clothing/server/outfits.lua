-- x_clothing - Outfit save / load / delete / list

local function safeDecode(str, fallback)
    if not str or str == '' then return fallback end
    local ok, t = pcall(json.decode, str)
    return (ok and type(t) == 'table') and t or fallback
end

-- ── List outfits ──────────────────────────────────────────────────────────────

function GetCharacterOutfits(characterId, cb)
    MySQL.query(
        [[SELECT id, outfit_name, is_favorite, is_uniform, faction_id, business_id,
                 components, props, created_at
          FROM character_outfits
          WHERE character_id = ?
          ORDER BY is_favorite DESC, id ASC]],
        { characterId },
        function(rows)
            local outfits = {}
            for _, row in ipairs(rows or {}) do
                outfits[#outfits + 1] = {
                    id         = row.id,
                    name       = row.outfit_name,
                    isFavorite = row.is_favorite == 1,
                    isUniform  = row.is_uniform  == 1,
                    factionId  = row.faction_id,
                    businessId = row.business_id,
                    components = safeDecode(row.components, {}),
                    props      = safeDecode(row.props, {}),
                    createdAt  = row.created_at,
                }
            end
            cb(outfits)
        end
    )
end

-- ── Save outfit (does NOT change current clothing) ────────────────────────────

function SaveOutfit(characterId, outfitName, components, props, options, cb)
    options = options or {}

    MySQL.scalar(
        'SELECT COUNT(*) FROM character_outfits WHERE character_id = ?',
        { characterId },
        function(count)
            if (count or 0) >= Config.MaxOutfitsPerCharacter then
                if cb then cb(false, 'limit') end
                return
            end

            MySQL.insert(
                [[INSERT INTO character_outfits
                    (character_id, outfit_name, components, props, is_uniform, faction_id, business_id)
                  VALUES (?,?,?,?,?,?,?)]],
                {
                    characterId,
                    outfitName,
                    json.encode(components),
                    json.encode(props),
                    options.isUniform  and 1 or 0,
                    options.factionId  or nil,
                    options.businessId or nil,
                },
                function(id)
                    if id then
                        LogClothingAction({
                            action      = 'outfit_saved',
                            actorCharId = characterId,
                            details     = { outfitId = id, outfitName = outfitName },
                        })
                    end
                    if cb then cb(id ~= nil, id) end
                end
            )
        end
    )
end

-- ── Load / wear outfit ────────────────────────────────────────────────────────

function LoadOutfit(source, outfitId, cb)
    local charId = GetCharacterId(source)
    if not charId then
        if cb then cb(false, 'no_character') end
        return
    end

    MySQL.single(
        'SELECT * FROM character_outfits WHERE id = ? AND character_id = ?',
        { outfitId, charId },
        function(row)
            if not row then
                if cb then cb(false, 'not_found') end
                return
            end

            local components = safeDecode(row.components, {})
            local props      = safeDecode(row.props, {})

            SaveCharacterClothing(charId, components, props, {
                source      = 'outfit',
                reason      = row.outfit_name,
                actorSource = source,
                outfitId    = row.id,
            }, function(ok, normComps, normProps)
                if not ok then
                    if cb then cb(false, 'save_failed') end
                    return
                end

                TriggerClientEvent('x_clothing:client:applyFinalClothing', source, normComps, normProps)

                LogClothingAction({
                    action      = 'outfit_loaded',
                    actorCharId = charId,
                    actorName   = GetCharacterName(source),
                    targetCharId = charId,
                    details     = { outfitId = outfitId, outfitName = row.outfit_name },
                })

                if cb then cb(true, row.outfit_name) end
            end)
        end
    )
end

-- ── Delete outfit ─────────────────────────────────────────────────────────────

function DeleteOutfit(characterId, outfitId, cb)
    MySQL.scalar(
        'SELECT id FROM character_outfits WHERE id = ? AND character_id = ?',
        { outfitId, characterId },
        function(id)
            if not id then
                if cb then cb(false, 'not_found') end
                return
            end

            MySQL.execute(
                'DELETE FROM character_outfits WHERE id = ?',
                { outfitId },
                function(affected)
                    if cb then cb(affected and affected > 0) end
                end
            )
        end
    )
end

-- ── Rename outfit ─────────────────────────────────────────────────────────────

function RenameOutfit(characterId, outfitId, newName, cb)
    MySQL.execute(
        'UPDATE character_outfits SET outfit_name = ? WHERE id = ? AND character_id = ?',
        { newName, outfitId, characterId },
        function(affected)
            if cb then cb(affected and affected > 0) end
        end
    )
end

-- ── Favorite toggle ───────────────────────────────────────────────────────────

function ToggleOutfitFavorite(characterId, outfitId, cb)
    MySQL.execute(
        'UPDATE character_outfits SET is_favorite = NOT is_favorite WHERE id = ? AND character_id = ?',
        { outfitId, characterId },
        function(affected)
            if cb then cb(affected and affected > 0) end
        end
    )
end
