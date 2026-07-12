-- ============================================================
--  x_weapons  –  Commands
--  All admin, player and PD commands.
-- ============================================================

-- ── Helpers ──────────────────────────────────────────────────────────────

local function chat(source, msg, color)
    color = color or '#e9edf3'
    TriggerClientEvent('chat:addMessage', source, {
        template = '<span style="color:' .. color .. ';">{0}</span>',
        args     = { msg },
    })
end

local function chatLines(source, lines, color)
    for _, line in ipairs(lines) do
        chat(source, line, color)
    end
end

local function isAdmin(source, level)
    return Bridge.GetAdminLevel(source) >= level
end

-- ── ━━━ ADMIN COMMANDS ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━

--- /giveweapon [targetId] [weaponName] [serialStatus?]
--- serialStatus: clean (default) | scratched | fake | none
RegisterCommand('giveweapon', function(source, args, raw)
    if not isAdmin(source, Config.AdminLevel.GiveWeapon) then
        return chat(source, 'Bu komutu kullanmak için yetkin yok.', '#ff6666')
    end

    local targetId    = tonumber(args[1])
    local weaponName  = args[2] and args[2]:upper()
    local serialStatus = args[3] and args[3]:lower() or 'clean'

    if not targetId or not weaponName then
        return chat(source, 'Kullanım: /giveweapon [oyuncuId] [silahAdı] [serialStatus?]', '#ffaa44')
    end

    if not GetPlayerName(targetId) then
        return chat(source, 'Oyuncu bulunamadı: ' .. targetId, '#ff6666')
    end

    -- Normalise weapon name
    if not weaponName:find('^WEAPON_') then
        weaponName = 'WEAPON_' .. weaponName
    end

    if not Weapons[weaponName] then
        return chat(source, 'Bilinmeyen silah: ' .. weaponName, '#ff6666')
    end

    local validStatuses = { clean=true, scratched=true, fake=true, none=true }
    if not validStatuses[serialStatus] then
        return chat(source, 'Geçersiz serialStatus. Seçenekler: clean, scratched, fake, none', '#ffaa44')
    end

    WeaponRegistry.CreateWeapon({
        weaponHash       = weaponName,
        origin           = 'admin_spawned',
        createdBySource  = source,
        ownerSource      = targetId,
        serialStatus     = serialStatus,
        originDetail     = { admin_source = source, command = 'giveweapon' },
    }, function(weapon, err)
        if not weapon then
            return chat(source, 'Silah oluşturma hatası: ' .. (err or 'unknown'), '#ff6666')
        end
        local targetName = Bridge.GetCharacterName(targetId)
        chat(source,
            string.format('✓ Silah verildi → %s (%d) | UID: %s | Serial: %s',
                targetName, targetId, weapon.weapon_uid,
                weapon.serial_number or 'YOK'),
            '#5ac878')
        chat(targetId,
            string.format('[Admin] Sana %s verildi. Serial: %s',
                Weapons[weaponName].label, weapon.serial_number or 'YOK'),
            '#e6a93c')
    end)
end, false)

--- /weaponinfo [weaponUid | serialNumber]
RegisterCommand('weaponinfo', function(source, args, raw)
    if not isAdmin(source, Config.AdminLevel.WeaponInfo) then
        return chat(source, 'Bu komutu kullanmak için yetkin yok.', '#ff6666')
    end

    local query = args[1]
    if not query then
        return chat(source, 'Kullanım: /weaponinfo [weapon_uid veya serial_no]', '#ffaa44')
    end

    local function printWeapon(w)
        if not w then
            return chat(source, 'Silah bulunamadı.', '#ff6666')
        end
        chatLines(source, {
            '══════════ SİLAH BİLGİSİ ══════════',
            'UID       : ' .. tostring(w.weapon_uid),
            'ID        : ' .. tostring(w.id),
            'Hash      : ' .. tostring(w.weapon_hash),
            'Label     : ' .. tostring(w.weapon_label),
            'Kalibr    : ' .. tostring(w.caliber),
            'Serial    : ' .. (tostring(w.serial_number) or 'YOK') .. ' [' .. tostring(w.serial_status) .. ']',
            'Köken     : ' .. tostring(w.origin),
            'Sahibi    : ' .. (tostring(w.current_owner_name) or 'YOK') .. ' (charId: ' .. tostring(w.current_owner_character_id) .. ')',
            'Kayıtlı   : ' .. (w.is_registered == 1 and 'EVET' or 'HAYIR'),
            'Çalıntı   : ' .. (w.is_stolen == 1 and 'EVET' or 'HAYIR'),
            'İmha      : ' .. (w.is_destroyed == 1 and 'EVET' or 'HAYIR'),
            'Dayanıklılık: ' .. tostring(w.durability) .. '/' .. Config.MaxDurability,
            'Oluşturulma : ' .. tostring(w.created_at),
            '════════════════════════════════════',
        }, '#c7cedb')
    end

    if query:sub(1,4) == 'WPN-' then
        WeaponRegistry.GetByUID(query, printWeapon)
    else
        WeaponRegistry.GetBySerial(query, printWeapon)
    end
end, false)

--- /setweaponserial [weaponUid] [newSerial]
RegisterCommand('setweaponserial', function(source, args, raw)
    if not isAdmin(source, Config.AdminLevel.SetSerial) then
        return chat(source, 'Bu komutu kullanmak için yetkin yok.', '#ff6666')
    end

    local uid       = args[1]
    local newSerial = args[2]
    if not uid or not newSerial then
        return chat(source, 'Kullanım: /setweaponserial [weapon_uid] [yeniSerial]', '#ffaa44')
    end

    WeaponRegistry.GetByUID(uid, function(w)
        if not w then return chat(source, 'Silah bulunamadı.', '#ff6666') end
        MySQL.update('UPDATE weapon_registry SET serial_number = ? WHERE id = ?',
            { newSerial, w.id }, function()
                WeaponLogs.Log({
                    weaponId = w.id, weaponUid = w.weapon_uid,
                    actorLic = Bridge.GetPlayerLicense(source),
                    actorName = Bridge.GetCharacterName(source),
                    action = 'serial_set_admin',
                    details = { old = w.serial_number, new = newSerial },
                })
                chat(source, '✓ Serial güncellendi: ' .. newSerial, '#5ac878')
            end)
    end)
end, false)

--- /setserialstatus [weaponUid] [clean|scratched|fake|none]
RegisterCommand('setserialstatus', function(source, args, raw)
    if not isAdmin(source, Config.AdminLevel.SetSerialStatus) then
        return chat(source, 'Bu komutu kullanmak için yetkin yok.', '#ff6666')
    end

    local uid    = args[1]
    local status = args[2] and args[2]:lower()
    local validStatuses = { clean=true, scratched=true, fake=true, none=true }
    if not uid or not status or not validStatuses[status] then
        return chat(source, 'Kullanım: /setserialstatus [weapon_uid] [clean|scratched|fake|none]', '#ffaa44')
    end

    WeaponRegistry.GetByUID(uid, function(w)
        if not w then return chat(source, 'Silah bulunamadı.', '#ff6666') end
        MySQL.update('UPDATE weapon_registry SET serial_status = ? WHERE id = ?',
            { status, w.id }, function()
                WeaponLogs.Log({
                    weaponId = w.id, weaponUid = w.weapon_uid,
                    actorName = Bridge.GetCharacterName(source),
                    action = 'serial_status_changed',
                    details = { old = w.serial_status, new = status },
                })
                chat(source, '✓ Serial durumu değiştirildi: ' .. status, '#5ac878')
            end)
    end)
end, false)

--- /destroyweapon [weaponUid] [reason...]
RegisterCommand('destroyweapon', function(source, args, raw)
    if not isAdmin(source, Config.AdminLevel.DestroyWeapon) then
        return chat(source, 'Bu komutu kullanmak için yetkin yok.', '#ff6666')
    end

    local uid    = args[1]
    local reason = table.concat(args, ' ', 2)
    if not uid then
        return chat(source, 'Kullanım: /destroyweapon [weapon_uid] [sebep...]', '#ffaa44')
    end

    WeaponRegistry.GetByUID(uid, function(w)
        if not w then return chat(source, 'Silah bulunamadı.', '#ff6666') end
        WeaponRegistry.Destroy(w.id, source, reason ~= '' and reason or 'Admin komutu', function(ok)
            if ok then
                chat(source, '✓ Silah imha edildi: ' .. uid, '#5ac878')
            else
                chat(source, 'Güncelleme başarısız.', '#ff6666')
            end
        end)
    end)
end, false)

--- /weaponhistory [weaponUid]
RegisterCommand('weaponhistory', function(source, args, raw)
    if not isAdmin(source, Config.AdminLevel.WeaponHistory) then
        return chat(source, 'Bu komutu kullanmak için yetkin yok.', '#ff6666')
    end

    local uid = args[1]
    if not uid then
        return chat(source, 'Kullanım: /weaponhistory [weapon_uid]', '#ffaa44')
    end

    WeaponRegistry.GetByUID(uid, function(w)
        if not w then return chat(source, 'Silah bulunamadı.', '#ff6666') end
        WeaponOwnership.GetHistory(w.id, function(rows)
            rows = rows or {}
            chat(source, '══════ SAHİPLİK GEÇMİŞİ: ' .. uid .. ' (' .. #rows .. ' kayıt) ══════', '#e6a93c')
            if #rows == 0 then
                chat(source, '  (kayıt yok)', '#9aa3b1')
            else
                for i, r in ipairs(rows) do
                    chat(source, string.format(
                        ' %d. %s → %s | Tür: %s | %s',
                        i,
                        tostring(r.previous_owner_name) or 'YOK',
                        tostring(r.new_owner_name) or 'YOK',
                        tostring(r.transfer_type),
                        tostring(r.created_at)
                    ), '#c7cedb')
                end
            end
            chat(source, '═══════════════════════════════════════════════', '#e6a93c')
        end)
    end)
end, false)

--- /registerweapon [weaponUid] [characterId] [adSoyad...]
--- PD: Register a weapon to a character legally
RegisterCommand('registerweapon', function(source, args, raw)
    if not isAdmin(source, Config.AdminLevel.ManageEvidence) and not Bridge.HasPolicePermission(source, Config.PDPermission) then
        return chat(source, 'Bu komutu kullanmak için yetkin yok.', '#ff6666')
    end

    local uid     = args[1]
    local charId  = tonumber(args[2])
    local name    = table.concat(args, ' ', 3)

    if not uid or not charId or name == '' then
        return chat(source, 'Kullanım: /registerweapon [weapon_uid] [characterId] [Ad Soyad]', '#ffaa44')
    end

    WeaponRegistry.GetByUID(uid, function(w)
        if not w then return chat(source, 'Silah bulunamadı.', '#ff6666') end
        WeaponRegistry.RegisterToCharacter(w.id, charId, name, function(ok)
            if ok then
                WeaponLogs.Log({
                    weaponId = w.id, weaponUid = w.weapon_uid,
                    actorName = Bridge.GetCharacterName(source),
                    action = 'weapon_registered',
                    details = { charId = charId, charName = name },
                })
                chat(source, '✓ Silah kayıt altına alındı: ' .. name .. ' (charId: ' .. charId .. ')', '#5ac878')
            else
                chat(source, 'Kayıt işlemi başarısız.', '#ff6666')
            end
        end)
    end)
end, false)

-- ── ━━━ PLAYER COMMANDS ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━

--- /equipweapon [itemId]
RegisterCommand('equipweapon', function(source, args, raw)
    local itemId = tonumber(args[1])
    if not itemId then
        return chat(source, 'Kullanım: /equipweapon [envanterItemId]', '#ffaa44')
    end
    WeaponEquip.Equip(source, itemId, function(ok, err)
        if not ok then
            local msgs = {
                already_equipped  = 'Önce elindeki silahı bırak.',
                not_owner         = 'Bu eşya sana ait değil.',
                item_not_found    = 'Eşya bulunamadı.',
                registry_not_found = 'Silah kaydı bulunamadı.',
                weapon_destroyed  = 'Bu silah artık kullanılamaz.',
                weapon_not_allowed = 'Bu silah türüne izin verilmiyor.',
                invalid_metadata  = 'Eşya verisi bozuk.',
                rate_limited      = 'Çok hızlı deniyorsun.',
            }
            chat(source, msgs[err] or ('Hata: ' .. (err or 'bilinmeyen')), '#ff6666')
        end
    end)
end, false)

--- /unequipweapon
RegisterCommand('unequipweapon', function(source, args, raw)
    local state = WeaponEquip.GetEquipped(source)
    if not state then
        return chat(source, 'Elde silah yok.', '#ffaa44')
    end
    -- Request client to send final ammo before unequipping
    TriggerClientEvent('x_weapons:client:requestUnequip', source)
end, false)

--- /reload
RegisterCommand('reload', function(source, args, raw)
    WeaponAmmo.Reload(source)
end, false)

--- /weaponserial [itemId?]  — shows serial of held/specified weapon
RegisterCommand('weaponserial', function(source, args, raw)
    local state = WeaponEquip.GetEquipped(source)
    if not state then
        return chat(source, 'Elde bir silah tutmuyorsun.', '#ffaa44')
    end

    WeaponRegistry.GetById(state.weaponId, function(w)
        if not w then return chat(source, 'Silah kaydı bulunamadı.', '#ff6666') end
        local status = w.serial_status
        if status == 'scratched' then
            chat(source, 'Seri numarası kazınmış görünüyor.', '#9aa3b1')
        elseif status == 'fake' then
            chat(source, 'Seri numarası: ' .. tostring(w.serial_number), '#ffaa44')
        elseif status == 'clean' then
            chat(source, 'Seri numarası: ' .. tostring(w.serial_number), '#5ac878')
        else
            chat(source, 'Bu silahın seri numarası yok.', '#9aa3b1')
        end
    end)
end, false)

-- ── ━━━ PD COMMANDS ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━

--- /checkserial [serialNumber]  — PD forensics
RegisterCommand('checkserial', function(source, args, raw)
    if not Bridge.IsPolice(source) and not isAdmin(source, Config.AdminLevel.WeaponInfo) then
        return chat(source, 'Bu komutu kullanmak için yetkin yok.', '#ff6666')
    end

    local serial = args[1]
    if not serial then
        return chat(source, 'Kullanım: /checkserial [serialNo]', '#ffaa44')
    end

    WeaponRegistry.GetBySerial(serial, function(w)
        if not w then
            return chat(source, 'Bu seri numarasına ait kayıt bulunamadı.', '#ffaa44')
        end
        chatLines(source, {
            '══ SERİ SORGU: ' .. serial .. ' ══',
            'Silah     : ' .. tostring(w.weapon_label),
            'UID       : ' .. tostring(w.weapon_uid),
            'Durum     : ' .. tostring(w.serial_status),
            'Kayıtlı   : ' .. (w.is_registered == 1 and 'EVET' or 'HAYIR'),
            'Kayıt sahibi: ' .. (tostring(w.registered_owner_name) or 'YOK'),
            'Mevcut sahibi: ' .. (tostring(w.current_owner_name) or 'YOK'),
            'Çalıntı   : ' .. (w.is_stolen == 1 and 'EVET' or 'HAYIR'),
            '═══════════════════════════════',
        }, '#c7cedb')
    end)
end, false)

--- /seizeweapon [itemId] [caseId?]  — PD seizes a weapon
RegisterCommand('seizeweapon', function(source, args, raw)
    if not Bridge.IsPolice(source) and not isAdmin(source, Config.AdminLevel.ManageEvidence) then
        return chat(source, 'Bu komutu kullanmak için yetkin yok.', '#ff6666')
    end

    local itemId = tonumber(args[1])
    local caseId = args[2] or nil
    if not itemId then
        return chat(source, 'Kullanım: /seizeweapon [itemId] [davaId?]', '#ffaa44')
    end

    local item = Bridge.GetInventoryItemById(itemId)
    if not item then return chat(source, 'Eşya bulunamadı.', '#ff6666') end

    local meta = type(item.metadata) == 'table' and item.metadata
              or (item.metadata and json.decode(item.metadata)) or {}

    if not meta.weapon_id then
        return chat(source, 'Bu eşya bir silah kaydına sahip değil.', '#ff6666')
    end

    WeaponEvidence.Seize(meta.weapon_id, source, caseId, {
        notes       = 'El koyma komutu ile alındı',
        item_id     = itemId,
    }, function(ok, evidenceId)
        if ok then
            chat(source, '✓ Silaha el konuldu. Delil kaydı: #' .. tostring(evidenceId), '#5ac878')
        else
            chat(source, 'El koyma başarısız.', '#ff6666')
        end
    end)
end, false)

--- /evidenceweapon [weaponUid]  — view evidence records for a weapon
RegisterCommand('evidenceweapon', function(source, args, raw)
    if not Bridge.IsPolice(source) and not isAdmin(source, Config.AdminLevel.ManageEvidence) then
        return chat(source, 'Bu komutu kullanmak için yetkin yok.', '#ff6666')
    end

    local uid = args[1]
    if not uid then
        return chat(source, 'Kullanım: /evidenceweapon [weapon_uid]', '#ffaa44')
    end

    WeaponRegistry.GetByUID(uid, function(w)
        if not w then return chat(source, 'Silah bulunamadı.', '#ff6666') end
        WeaponEvidence.GetRecords(w.id, function(rows)
            rows = rows or {}
            chat(source, '══ DELİL KAYITLARI: ' .. uid .. ' (' .. #rows .. ' kayıt) ══', '#e6a93c')
            if #rows == 0 then
                chat(source, '  (kayıt yok)', '#9aa3b1')
            else
                for _, r in ipairs(rows) do
                    chat(source, string.format(
                        ' Dava: %s | Toplayan: %s | %s',
                        tostring(r.case_id) or '-',
                        tostring(r.collected_by_name) or '-',
                        tostring(r.created_at)
                    ), '#c7cedb')
                end
            end
        end)
    end)
end, false)

--- /markstolen [weaponUid] [0|1]
RegisterCommand('markstolen', function(source, args, raw)
    if not Bridge.IsPolice(source) and not isAdmin(source, Config.AdminLevel.WeaponInfo) then
        return chat(source, 'Bu komutu kullanmak için yetkin yok.', '#ff6666')
    end

    local uid   = args[1]
    local state = args[2] == '1' or args[2] == 'true'
    if not uid then
        return chat(source, 'Kullanım: /markstolen [weapon_uid] [1|0]', '#ffaa44')
    end

    WeaponRegistry.GetByUID(uid, function(w)
        if not w then return chat(source, 'Silah bulunamadı.', '#ff6666') end
        WeaponRegistry.SetStolen(w.id, state, function(ok)
            if ok then
                chat(source, '✓ Çalıntı durumu: ' .. (state and 'ÇALINMIŞ' or 'TEMİZ'), '#5ac878')
                WeaponLogs.Log({
                    weaponId = w.id, weaponUid = w.weapon_uid,
                    actorName = Bridge.GetCharacterName(source),
                    action = state and 'marked_stolen' or 'unmarked_stolen',
                })
            else
                chat(source, 'Güncelleme başarısız.', '#ff6666')
            end
        end)
    end)
end, false)
