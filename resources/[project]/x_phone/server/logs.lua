-- ════════════════════════════════════════════════════════════════════════
-- x_phone - Loglama
-- Tek tablo (phone_logs), log_type + action ile ayrışır; suspicious=1
-- kayıtlar exploit/brute-force denetim izidir. Discord webhook opsiyonel:
-- yalnız suspicious + admin logları gönderilir (spam yok).
-- ════════════════════════════════════════════════════════════════════════

PhoneLogs = {}

local function fireDiscord(entry)
    local hook = Config.Logs.DiscordWebhook
    if not hook or hook == '' then return end
    local color = entry.suspicious and 15158332 or 3447003   -- kırmızı / mavi
    PerformHttpRequest(hook, function() end, 'POST', json.encode({
        embeds = {{
            title = ('[x_phone] %s / %s'):format(entry.log_type, entry.action),
            color = color,
            description = ('Cihaz: %s | No: %s | Aktör: %s (%s)%s'):format(
                entry.device_id or '-', entry.phone_number or '-',
                entry.actor_name or '-', entry.actor_character_id or '-',
                entry.details and ('\n```json\n' .. json.encode(entry.details) .. '\n```') or ''),
        }},
    }), { ['Content-Type'] = 'application/json' })
end

-- entry = { logType, action, suspicious?, deviceId?, number?, actorSource?,
--           actorCharId?, actorName?, targetNumber?, targetCharId?, details? }
function PhoneLogs.Log(entry)
    local actorCharId = entry.actorCharId
    local actorName   = entry.actorName
    if entry.actorSource and not actorCharId then
        actorCharId = Bridge.GetCharacterId(entry.actorSource)
        actorName   = actorName or Bridge.GetCharacterName(entry.actorSource)
    end

    local row = {
        log_type            = entry.logType or 'general',
        action              = entry.action or '?',
        suspicious          = entry.suspicious and 1 or 0,
        device_id           = entry.deviceId,
        phone_number        = entry.number,
        actor_character_id  = actorCharId,
        actor_name          = actorName,
        target_number       = entry.targetNumber,
        target_character_id = entry.targetCharId,
        details             = entry.details and json.encode(entry.details) or nil,
    }

    MySQL.insert(
        [[INSERT INTO phone_logs
          (log_type, action, suspicious, device_id, phone_number, actor_character_id,
           actor_name, target_number, target_character_id, details)
          VALUES (?,?,?,?,?,?,?,?,?,?)]],
        { row.log_type, row.action, row.suspicious, row.device_id, row.phone_number,
          row.actor_character_id, row.actor_name, row.target_number,
          row.target_character_id, row.details })

    if row.suspicious == 1 or row.log_type == 'admin' then
        row.suspicious = entry.suspicious
        row.details = entry.details
        fireDiscord(row)
    end
end

-- Kısayol: şüpheli aksiyon (exploit denemesi, brute force, spam bloğu)
function PhoneLogs.Suspicious(source, action, details)
    PhoneLogs.Log({
        logType = 'suspicious', action = action, suspicious = true,
        actorSource = source, details = details,
    })
end

-- Kısayol: admin işlemi
function PhoneLogs.Admin(source, action, details)
    PhoneLogs.Log({
        logType = 'admin', action = action,
        actorSource = source, details = details,
    })
end
