-- x_clothing - Player and admin commands

local function requireAdmin(source, permission)
    if not HasAdminPermission(source, permission) then
        SendErrorMessage(source, 'Bu komutu kullanma yetkin yok.')
        return false
    end
    return true
end

local function findTarget(idStr)
    local targetId = tonumber(idStr)
    if not targetId then return nil end
    if GetPlayerName(targetId) then return targetId end
    return nil
end

-- ── Player commands ───────────────────────────────────────────────────────────

-- /outfits — open wardrobe UI
RegisterCommand('outfits', function(source)
    local charId = GetCharacterId(source)
    if not charId then return end

    if Config.RequireWardrobeForOutfitChange and not IsPlayerNearWardrobe(source) then
        SendErrorMessage(source, 'Bir gardırop noktasına git.')
        return
    end

    GetCharacterOutfits(charId, function(outfits)
        TriggerClientEvent('x_clothing:client:loadOutfits', source, outfits)
        TriggerClientEvent('x_clothing:client:openWardrobe', source, outfits)
    end)
end, false)

-- /saveoutfit [name]
RegisterCommand('saveoutfit', function(source, args)
    local charId = GetCharacterId(source)
    if not charId then return end

    local name = table.concat(args, ' '):match('^%s*(.-)%s*$')
    if #name < 1 or #name > 64 then
        SendErrorMessage(source, 'Outfit ismi 1-64 karakter arası olmalı.')
        return
    end

    GetCurrentClothing(charId, function(components, props)
        SaveOutfit(charId, name, components, props, {}, function(ok, id)
            if ok then
                SendSystemMessage(source, ('Outfit "%s" kaydedildi.'):format(name))
                LogClothingAction({
                    action      = 'outfit_saved',
                    actorCharId = charId,
                    actorName   = GetCharacterName(source),
                    details     = { outfitId = id, outfitName = name },
                })
            else
                SendErrorMessage(source, 'Outfit kaydedilemedi. Limit aşılmış olabilir.')
            end
        end)
    end)
end, false)

-- /wearoutfit [id]
RegisterCommand('wearoutfit', function(source, args)
    local charId = GetCharacterId(source)
    if not charId then return end

    if Config.RequireWardrobeForOutfitChange and not IsPlayerNearWardrobe(source) then
        SendErrorMessage(source, 'Kıyafet değiştirmek için bir gardırop noktasına git.')
        return
    end

    local outfitId = tonumber(args[1])
    if not outfitId then
        SendErrorMessage(source, 'Kullanım: /wearoutfit [id]')
        return
    end

    LoadOutfit(source, outfitId, function(ok, nameOrErr)
        if ok then
            SendSystemMessage(source, ('Outfit "%s" giyildi.'):format(tostring(nameOrErr)))
        else
            SendErrorMessage(source, 'Outfit bulunamadı.')
        end
    end)
end, false)

-- /deleteoutfit [id]
RegisterCommand('deleteoutfit', function(source, args)
    local charId = GetCharacterId(source)
    if not charId then return end

    local outfitId = tonumber(args[1])
    if not outfitId then
        SendErrorMessage(source, 'Kullanım: /deleteoutfit [id]')
        return
    end

    DeleteOutfit(charId, outfitId, function(ok)
        if ok then
            SendSystemMessage(source, 'Outfit silindi.')
        else
            SendErrorMessage(source, 'Outfit bulunamadı.')
        end
    end)
end, false)

-- /renameoutfit [id] [newName]
RegisterCommand('renameoutfit', function(source, args)
    local charId = GetCharacterId(source)
    if not charId then return end

    local outfitId = tonumber(args[1])
    if not outfitId then
        SendErrorMessage(source, 'Kullanım: /renameoutfit [id] [yeni isim]')
        return
    end

    local newName = table.concat(args, ' ', 2):match('^%s*(.-)%s*$')
    if #newName < 1 then
        SendErrorMessage(source, 'Geçersiz isim.')
        return
    end

    RenameOutfit(charId, outfitId, newName, function(ok)
        if ok then
            SendSystemMessage(source, ('Outfit "%s" olarak yeniden adlandırıldı.'):format(newName))
        else
            SendErrorMessage(source, 'Outfit bulunamadı.')
        end
    end)
end, false)

-- /clothingreload — yeniden SQL'den kıyafet uygula
RegisterCommand('clothingreload', function(source)
    ApplySavedClothing(source)
    SendSystemMessage(source, 'Kıyafetin yeniden yüklendi.')
end, false)

-- /clothingfix — ped buglandıysa son SQL state'ini tekrar uygula
RegisterCommand('clothingfix', function(source)
    ApplySavedClothing(source)
    SendSystemMessage(source, 'Kıyafet düzeltildi.')
end, false)

-- ── Admin commands ────────────────────────────────────────────────────────────

-- /clothinginfo [playerId]
RegisterCommand('clothinginfo', function(source, args)
    if not requireAdmin(source, 'clothinginfo') then return end

    local target = findTarget(args[1])
    if not target then
        SendErrorMessage(source, 'Kullanım: /clothinginfo [playerId]')
        return
    end

    local charId = GetCharacterId(target)
    if not charId then
        SendErrorMessage(source, 'Hedef oyuncunun karakteri yok.')
        return
    end

    MySQL.single(
        'SELECT source, version, current_outfit_id, last_saved_reason, updated_by_character_id, updated_at FROM character_clothing_current WHERE character_id = ?',
        { charId },
        function(row)
            if not row then
                SendSystemMessage(source, ('[%s] DB kaydı yok.'):format(charId))
                return
            end
            local cached = ClothingCache[charId]
            SendSystemMessage(source, ('[%s] v%d | src=%s | outfit=%s | reason=%s | by=%s | cache=%s'):format(
                charId,
                row.version or 0,
                tostring(row.source),
                tostring(row.current_outfit_id),
                tostring(row.last_saved_reason),
                tostring(row.updated_by_character_id),
                cached and 'HIT' or 'MISS'
            ))
        end
    )
end, false)

-- /resetclothing [playerId]
RegisterCommand('resetclothing', function(source, args)
    if not requireAdmin(source, 'resetclothing') then return end

    local target = findTarget(args[1])
    if not target then
        SendErrorMessage(source, 'Kullanım: /resetclothing [playerId]')
        return
    end

    local charId = GetCharacterId(target)
    if not charId then return end

    ResetCharacterClothing(charId, 'admin_reset', source, function(ok, comps, props)
        if ok then
            TriggerClientEvent('x_clothing:client:applyFinalClothing', target, comps, props)
            SendSystemMessage(source, 'Kıyafet sıfırlandı.')
        else
            SendErrorMessage(source, 'Kıyafet sıfırlanamadı.')
        end
    end)
end, false)

-- /aclothing [playerId] — admin clothing editor
RegisterCommand('aclothing', function(source, args)
    if not requireAdmin(source, 'aclothing') then return end

    local target = findTarget(args[1]) or source
    local charId = GetCharacterId(target)
    if not charId then
        SendErrorMessage(source, 'Hedef karakteri yok.')
        return
    end

    LoadCharacterClothing(charId, function(components, props)
        TriggerClientEvent('x_clothing:client:openAdminClothing', source, {
            targetSource = target,
            targetCharId = charId,
            targetName   = GetCharacterName(target),
            components   = components,
            props        = props,
        })
    end)
end, false)

-- /aclothingreload [playerId] — SQL'den yeniden yükle
RegisterCommand('aclothingreload', function(source, args)
    if not requireAdmin(source, 'aclothing') then return end

    local target = findTarget(args[1])
    if not target then
        SendErrorMessage(source, 'Kullanım: /aclothingreload [playerId]')
        return
    end

    ApplySavedClothing(target)
    SendSystemMessage(source, 'Hedef oyuncunun kıyafeti yeniden yüklendi.')
    SendSystemMessage(target, 'Kıyafetin admin tarafından yeniden yüklendi.')
end, false)

-- /clothingrollback [playerId] — son geçerli snapshot'a döndür
RegisterCommand('clothingrollback', function(source, args)
    if not requireAdmin(source, 'resetclothing') then return end

    local target = findTarget(args[1])
    if not target then
        SendErrorMessage(source, 'Kullanım: /clothingrollback [playerId]')
        return
    end

    local charId = GetCharacterId(target)
    if not charId then
        SendErrorMessage(source, 'Hedef karakteri yok.')
        return
    end

    RestoreLastValidClothing(charId, source, function(ok, comps, props)
        if ok then
            TriggerClientEvent('x_clothing:client:applyFinalClothing', target, comps, props)
            SendSystemMessage(source, 'Kıyafet son geçerli snapshot\'a döndürüldü.')
            SendSystemMessage(target, 'Kıyafetin admin tarafından önceki versiyona döndürüldü.')
        else
            SendErrorMessage(source, 'Snapshot bulunamadı veya rollback başarısız.')
        end
    end)
end, false)

-- /setclothingcomponent [playerId] [componentId] [drawable] [texture]
RegisterCommand('setclothingcomponent', function(source, args)
    if not requireAdmin(source, 'setclothingcomponent') then return end

    local target      = findTarget(args[1])
    local componentId = tonumber(args[2])
    local drawable    = tonumber(args[3])
    local texture     = tonumber(args[4]) or 0

    if not target or not componentId or not drawable then
        SendErrorMessage(source, 'Kullanım: /setclothingcomponent [playerId] [componentId] [drawable] [texture]')
        return
    end

    local slot = ComponentIdToSlot[componentId]
    if not slot then
        SendErrorMessage(source, 'Geçersiz componentId.')
        return
    end

    local charId = GetCharacterId(target)
    if not charId then return end

    GetCurrentClothing(charId, function(components, props)
        components[slot] = { drawable = drawable, texture = texture, palette = 0 }
        SaveCharacterClothing(charId, components, props, {
            source      = 'admin',
            reason      = 'set_component:' .. slot,
            actorSource = source,
        }, function(ok, normComps, normProps)
            if ok then
                TriggerClientEvent('x_clothing:client:applyFinalClothing', target, normComps, normProps)
                SendSystemMessage(source, ('Component "%s" uygulandı.'):format(slot))
            else
                SendErrorMessage(source, 'Kaydetme başarısız.')
            end
        end)
    end)
end, false)

-- /setclothingprop [playerId] [propId] [drawable] [texture]
RegisterCommand('setclothingprop', function(source, args)
    if not requireAdmin(source, 'setclothingprop') then return end

    local target   = findTarget(args[1])
    local propId   = tonumber(args[2])
    local drawable = tonumber(args[3])
    local texture  = tonumber(args[4]) or 0

    if not target or not propId or not drawable then
        SendErrorMessage(source, 'Kullanım: /setclothingprop [playerId] [propId] [drawable] [texture]')
        return
    end

    local slot = PropIdToSlot[propId]
    if not slot then
        SendErrorMessage(source, 'Geçersiz propId.')
        return
    end

    local charId = GetCharacterId(target)
    if not charId then return end

    GetCurrentClothing(charId, function(components, props)
        props[slot] = { drawable = drawable, texture = texture }
        SaveCharacterClothing(charId, components, props, {
            source      = 'admin',
            reason      = 'set_prop:' .. slot,
            actorSource = source,
        }, function(ok, normComps, normProps)
            if ok then
                TriggerClientEvent('x_clothing:client:applyFinalClothing', target, normComps, normProps)
                SendSystemMessage(source, ('Prop "%s" uygulandı.'):format(slot))
            else
                SendErrorMessage(source, 'Kaydetme başarısız.')
            end
        end)
    end)
end, false)

-- /giveoutfit [playerId] [outfitId]
RegisterCommand('giveoutfit', function(source, args)
    if not requireAdmin(source, 'giveoutfit') then return end

    local target   = findTarget(args[1])
    local outfitId = tonumber(args[2])

    if not target or not outfitId then
        SendErrorMessage(source, 'Kullanım: /giveoutfit [playerId] [outfitId]')
        return
    end

    LoadOutfit(target, outfitId, function(ok, nameOrErr)
        if ok then
            SendSystemMessage(source, ('Outfit "%s" uygulandı.'):format(tostring(nameOrErr)))
        else
            SendErrorMessage(source, 'Outfit bulunamadı.')
        end
    end)
end, false)
