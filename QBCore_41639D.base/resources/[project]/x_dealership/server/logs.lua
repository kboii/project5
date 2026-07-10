-- x_dealership - Loglama
-- Genel olaylar: dealership_logs (log_type ile action/admin/suspicious) +
-- x_core system_logs yansıması; admin/suspicious Discord'a da düşer.
-- Satın almalar: dealership_purchase_logs (zengin, başarısız denemeler dahil).

local function enc(v)
    if v == nil then return nil end
    if type(v) == 'string' then return v end
    local ok, s = pcall(json.encode, v)
    return ok and s or tostring(v)
end

-- params: logType('action'|'admin'|'suspicious'), dealershipId, action,
--         actorSource (kimlik otomatik doldurulur) veya actorCharId/Name/License,
--         oldValue, newValue, reason
function DlrLog(params)
    local dlr = params.dealershipId and Dlr and Dlr.cache and Dlr.cache[tonumber(params.dealershipId)] or nil

    local actorCharId  = params.actorCharId
    local actorLicense = params.actorLicense
    local actorName    = params.actorName
    if params.actorSource then
        actorCharId  = actorCharId  or GetCharacterId(params.actorSource)
        actorLicense = actorLicense or GetPlayerLicense(params.actorSource)
        actorName    = actorName    or GetCharacterName(params.actorSource)
    end

    local dealershipName = params.dealershipName or (dlr and dlr.name) or nil

    MySQL.insert(
        [[INSERT INTO dealership_logs
            (log_type, dealership_id, dealership_name, action,
             actor_character_id, actor_license, actor_name,
             old_value, new_value, reason, source_id)
          VALUES (?,?,?,?,?,?,?,?,?,?,?)]],
        {
            params.logType or 'action',
            params.dealershipId and tonumber(params.dealershipId) or nil,
            dealershipName,
            params.action or 'unknown',
            actorCharId, actorLicense, actorName,
            enc(params.oldValue), enc(params.newValue),
            params.reason,
            params.actorSource and tonumber(params.actorSource) or nil,
        }
    )

    exports['x_core']:LogAction('x_dealership', {
        action       = ((params.logType == 'suspicious') and 'suspicious_' or '') .. (params.action or 'unknown'),
        actorLicense = actorLicense,
        actorCharId  = actorCharId,
        actorName    = actorName,
        oldState     = params.oldValue,
        newState     = params.newValue,
        details      = {
            dealershipId   = params.dealershipId,
            dealershipName = dealershipName,
            reason         = params.reason,
            logType        = params.logType or 'action',
        },
    })

    if params.logType == 'admin' then
        FireDiscordWebhook('adminactions', 'Galeri Admin İşlemi', 'orange',
            ('%s | galeri #%s (%s) | %s%s'):format(
                params.action, tostring(params.dealershipId), tostring(dealershipName),
                tostring(actorName), params.reason and (' | sebep: ' .. params.reason) or ''))
    elseif params.logType == 'suspicious' then
        FireDiscordWebhook('anticheat', 'Şüpheli Galeri Denemesi', 'red',
            ('%s | galeri #%s | %s (%s)'):format(
                params.action, tostring(params.dealershipId), tostring(actorName), tostring(actorCharId)))
    end

    if Config.Debug then
        print(('[x_dealership] LOG [%s/%s] dlr=%s actor=%s'):format(
            params.logType or 'action', tostring(params.action),
            tostring(params.dealershipId), tostring(actorCharId)))
    end
end

-- ── Suspicious spam koruması ─────────────────────────────────────────────────
local suspiciousCooldowns = {}

function DlrLogSuspicious(source, action, dealershipId, details)
    local now = GetGameTimer()
    if suspiciousCooldowns[source] and (now - suspiciousCooldowns[source]) < (Config.SuspiciousLogCooldownSeconds * 1000) then
        return
    end
    suspiciousCooldowns[source] = now
    DlrLog({
        logType = 'suspicious', dealershipId = dealershipId, action = action,
        actorSource = source, newValue = details,
    })
end

AddEventHandler('playerDropped', function()
    suspiciousCooldowns[source] = nil
end)

-- ── Satın alma logu ──────────────────────────────────────────────────────────
-- params: dealershipId, dealershipName, buyerSource, buyerCharId, buyerName,
--         model, displayName, vehicleUid, plate, vin, price, paymentMethod,
--         balanceBefore, balanceAfter, stockBefore, stockAfter, result
function LogPurchase(params)
    MySQL.insert(
        [[INSERT INTO dealership_purchase_logs
            (dealership_id, dealership_name, buyer_character_id, buyer_name, source_id,
             model, display_name, vehicle_uid, plate, vin, price, payment_method,
             balance_before, balance_after, stock_before, stock_after, result)
          VALUES (?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?)]],
        {
            params.dealershipId, params.dealershipName,
            params.buyerCharId, params.buyerName,
            params.buyerSource and tonumber(params.buyerSource) or nil,
            params.model, params.displayName, params.vehicleUid,
            params.plate, params.vin, params.price, params.paymentMethod,
            params.balanceBefore, params.balanceAfter,
            params.stockBefore, params.stockAfter,
            params.result or 'success',
        }
    )

    if params.result == 'success' then
        FireDiscordWebhook('playermoney', 'Araç Satın Alındı', 'green',
            ('%s (%s) | %s | $%s (%s) | plaka %s | galeri #%s'):format(
                tostring(params.buyerName), tostring(params.buyerCharId),
                tostring(params.displayName or params.model), tostring(params.price),
                tostring(params.paymentMethod), tostring(params.plate), tostring(params.dealershipId)))
    end
end

-- Son satın almalar (/dlrlogs)
function GetRecentPurchases(dealershipId, limit)
    return MySQL.query.await(
        [[SELECT * FROM dealership_purchase_logs WHERE dealership_id = ?
          ORDER BY id DESC LIMIT ?]],
        { tonumber(dealershipId), math.min(tonumber(limit) or 10, 50) }) or {}
end

-- ── Discord webhook ───────────────────────────────────────────────────────────
function FireDiscordWebhook(category, title, color, message)
    if not Config.Discord or not Config.Discord.Enabled then return end
    if GetResourceState('qb-smallresources') ~= 'started' then return end
    pcall(function()
        TriggerEvent('qb-log:server:CreateLog', category, title, color, message)
    end)
end
