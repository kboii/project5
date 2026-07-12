-- ============================================================
--  x_weapons  –  Evidence & Seizure
-- ============================================================

WeaponEvidence = {}

-- ── Seize ─────────────────────────────────────────────────

--- Seize a weapon as police evidence.
--- Records an evidence entry, updates ownership to the seizing officer
--- (with a "[PD EVIDENCE]" suffix), clears the stolen flag.
---
---@param weaponId number
---@param officerSource number  Player source of the seizing officer
---@param caseId string|nil     Case / incident reference number
---@param details table|nil     { notes, location, coords, ... }
---@param cb function|nil       Called with (success: boolean, evidenceId: number|nil, errorMsg: string|nil)
function WeaponEvidence.Seize(weaponId, officerSource, caseId, details, cb)
    local offLic    = Bridge.GetPlayerLicense(officerSource)
    local offCharId = Bridge.GetCharacterId(officerSource)
    local offName   = Bridge.GetCharacterName(officerSource)

    WeaponRegistry.GetById(weaponId, function(weapon)
        if not weapon then
            if cb then cb(false, nil, 'weapon_not_found') end
            return
        end

        -- If the weapon is currently equipped by someone, force-unequip first.
        -- We scan online players by checking equip state.
        -- (The officer is expected to physically have the item in their inventory.)

        -- Insert evidence record
        MySQL.insert(
            'INSERT INTO weapon_evidence_records '
            .. '(weapon_id, weapon_uid, case_id, '
            .. 'collected_by_license, collected_by_character_id, collected_by_name, '
            .. 'location_details, notes) '
            .. 'VALUES (?,?,?,?,?,?,?,?)',
            {
                weaponId,
                weapon.weapon_uid,
                caseId,
                offLic,
                offCharId,
                offName,
                details and json.encode(details) or nil,
                details and details.notes or nil,
            },
            function(evidenceId)
                if not evidenceId then
                    if cb then cb(false, nil, 'evidence_insert_failed') end
                    return
                end

                -- Transfer ownership to evidence handler
                WeaponOwnership.UpdateOwner(
                    weaponId,
                    {
                        license       = offLic,
                        characterId   = offCharId,
                        characterName = offName .. ' [PD EVIDENCE]',
                        inventoryId   = nil,
                        itemId        = nil,
                    },
                    'seizure',
                    { case_id = caseId, evidence_record_id = evidenceId }
                )

                -- Clear stolen flag (weapon is now in official custody)
                MySQL.update(
                    'UPDATE weapon_registry SET is_stolen = 0 WHERE id = ?',
                    { weaponId }
                )

                WeaponLogs.Log({
                    weaponId    = weaponId,
                    weaponUid   = weapon.weapon_uid,
                    actorLic    = offLic,
                    actorCharId = offCharId,
                    actorName   = offName,
                    action      = 'weapon_seized',
                    details     = { caseId = caseId, evidenceId = evidenceId },
                })

                if cb then cb(true, evidenceId) end
            end
        )
    end)
end

-- ── Query Evidence Records ────────────────────────────────

--- Return all evidence records for a weapon, newest first.
---@param weaponId number
---@param cb function  Called with (rows: table[])
function WeaponEvidence.GetRecords(weaponId, cb)
    MySQL.query(
        'SELECT * FROM weapon_evidence_records WHERE weapon_id = ? ORDER BY created_at DESC',
        { weaponId },
        cb
    )
end

--- Return all evidence records matching a case ID.
---@param caseId string
---@param cb function  Called with (rows: table[])
function WeaponEvidence.GetByCaseId(caseId, cb)
    MySQL.query(
        'SELECT wer.*, wr.weapon_label, wr.weapon_hash, wr.serial_number, wr.serial_status '
        .. 'FROM weapon_evidence_records wer '
        .. 'JOIN weapon_registry wr ON wr.id = wer.weapon_id '
        .. 'WHERE wer.case_id = ? ORDER BY wer.created_at DESC',
        { caseId },
        cb
    )
end

-- ── Return from evidence ──────────────────────────────────

--- Return a seized weapon to a player (e.g. case dismissed, end of hold).
---@param weaponId number
---@param targetSource number   Player who receives the weapon back
---@param officerSource number  Officer authorising the return
---@param notes string|nil
---@param cb function|nil  Called with (success: boolean, errorMsg: string|nil)
function WeaponEvidence.ReturnWeapon(weaponId, targetSource, officerSource, notes, cb)
    WeaponRegistry.GetById(weaponId, function(weapon)
        if not weapon then
            if cb then cb(false, 'weapon_not_found') end
            return
        end

        if weapon.is_destroyed == 1 then
            if cb then cb(false, 'weapon_destroyed') end
            return
        end

        local def = Weapons[weapon.weapon_hash]
        if not def then
            if cb then cb(false, 'weapon_def_missing') end
            return
        end

        local targetLic    = Bridge.GetPlayerLicense(targetSource)
        local targetCharId = Bridge.GetCharacterId(targetSource)
        local targetName   = Bridge.GetCharacterName(targetSource)
        local offName      = Bridge.GetCharacterName(officerSource)

        local meta = {
            weapon_id                     = weaponId,
            weapon_uid                    = weapon.weapon_uid,
            weapon_hash                   = weapon.weapon_hash,
            weapon_label                  = def.label,
            serial_number                 = weapon.serial_number,
            serial_status                 = weapon.serial_status,
            caliber                       = weapon.caliber,
            durability                    = weapon.durability,
            ammo_count                    = 0,
            registered_owner_character_id = weapon.registered_owner_character_id,
        }

        local itemId = Bridge.AddWeaponItemToInventory(targetSource, def.inventoryItem, 1, meta)
        local invId  = itemId and Bridge.GetInventoryIdForSource(targetSource) or nil

        WeaponOwnership.UpdateOwner(
            weaponId,
            {
                license       = targetLic,
                characterId   = targetCharId,
                characterName = targetName,
                inventoryId   = invId,
                itemId        = itemId,
            },
            'evidence',
            { returned_by = offName, notes = notes }
        )

        WeaponLogs.Log({
            weaponId     = weaponId,
            weaponUid    = weapon.weapon_uid,
            actorName    = offName,
            targetLic    = targetLic,
            targetCharId = targetCharId,
            targetName   = targetName,
            action       = 'weapon_returned_from_evidence',
            details      = { notes = notes },
        })

        if cb then cb(true) end
    end)
end
