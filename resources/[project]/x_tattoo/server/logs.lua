-- x_tattoo - Loglama
-- x_core'un merkezi system_logs tablosuna yazan ince sarmalayıcı (x_barber/
-- x_clothing'deki LogBarberAction/LogClothingAction ile aynı desen), ARTI
-- kullanıcının açıkça istediği 4 ayrı tablo (tattoo_purchase_logs/
-- tattoo_removal_logs/admin_tattoo_logs/suspicious_tattoo_action_logs) —
-- bu ikinci grup, tattoo'ya özgü yapılandırılmış sorgu ihtiyacı için
-- x_core'un genel JSON-blob log akışının YANINDA durur (barber_purchases'ın
-- x_core log akışının yanında ayrıca durması gibi).

function LogTattooAction(params)
    -- params keys:
    --   action, actorLicense, actorCharId, actorName,
    --   targetCharId, targetName,
    --   oldState (table/nil), newState (table/nil), details (table/nil)

    exports['x_core']:LogAction('x_tattoo', {
        action       = params.action,
        actorLicense = params.actorLicense,
        actorCharId  = params.actorCharId,
        actorName    = params.actorName,
        targetCharId = params.targetCharId,
        targetName   = params.targetName,
        oldState     = params.oldState,
        newState     = params.newState,
        details      = params.details,
    })

    if Config.Debug then
        print(('[x_tattoo] LOG [%s] actor=%s target=%s'):format(
            params.action,
            tostring(params.actorCharId),
            tostring(params.targetCharId)
        ))
    end
end

-- ── Tattoo'ya özgü yapılandırılmış tablolar ──────────────────────────────────

function LogTattooPurchase(characterId, tattooId, tattooKey, shopId, price, paymentMethod, actorLicense)
    MySQL.insert(
        [[INSERT INTO tattoo_purchase_logs
            (character_id, tattoo_id, tattoo_key, shop_id, price, payment_method, actor_license)
          VALUES (?,?,?,?,?,?,?)]],
        { characterId, tattooId, tattooKey, shopId, price, paymentMethod, actorLicense }
    )
end

-- scope: 'single' | 'zone' | 'all'
function LogTattooRemoval(characterId, scope, characterTattooId, bodyZone, removedCount, price, paymentMethod, actorLicense)
    MySQL.insert(
        [[INSERT INTO tattoo_removal_logs
            (character_id, scope, character_tattoo_id, body_zone, removed_count, price_paid, payment_method, actor_license)
          VALUES (?,?,?,?,?,?,?,?)]],
        { characterId, scope, characterTattooId, bodyZone, removedCount or 1, price or 0, paymentMethod, actorLicense }
    )
end

-- reason ZORUNLU — çağıran taraf (commands.lua/tattoo.lua) boşsa zaten
-- işlemi hiç başlatmıyor; burada NOT NULL kolonla ikinci bir garanti var.
function LogAdminTattooAction(action, adminLicense, adminCharId, adminName, targetCharId, tattooId, reason, details)
    MySQL.insert(
        [[INSERT INTO admin_tattoo_logs
            (action, admin_license, admin_character_id, admin_name, target_character_id, tattoo_id, reason, details)
          VALUES (?,?,?,?,?,?,?,?)]],
        {
            action, adminLicense, adminCharId, adminName, targetCharId, tattooId,
            reason,
            details and json.encode(details) or nil,
        }
    )
end

function LogSuspiciousTattooAction(sourcePlayerId, characterId, action, details)
    MySQL.insert(
        [[INSERT INTO suspicious_tattoo_action_logs
            (source_player_id, character_id, action, details)
          VALUES (?,?,?,?)]],
        { sourcePlayerId, characterId, action, details and json.encode(details) or nil }
    )
end
