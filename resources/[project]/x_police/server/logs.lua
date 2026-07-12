-- ════════════════════════════════════════════════════════════════════════
-- x_police - Denetim logları (police_logs)
-- Her hassas polis aksiyonu (görev, MDT yazma işlemleri, kelepçe/tutuklama,
-- dispatch, admin zorlaması) buradan geçer. Asenkron insert — oyun akışını
-- bloklamaz; başarısızlık konsola düşer, aksiyonu geri almaz.
-- ════════════════════════════════════════════════════════════════════════

PoliceLogs = {}

-- data: { logType, action, actorCharId, actorName, targetCharId, targetName, details(table) }
function PoliceLogs.Log(data)
    local detailsJson = nil
    if data.details ~= nil then
        local ok, encoded = pcall(json.encode, data.details)
        detailsJson = ok and encoded or tostring(data.details)
    end

    MySQL.insert(
        [[INSERT INTO police_logs (log_type, action, actor_char_id, actor_name, target_char_id, target_name, details)
          VALUES (?,?,?,?,?,?,?)]],
        {
            data.logType or 'misc',
            data.action or 'unknown',
            data.actorCharId, data.actorName,
            data.targetCharId, data.targetName,
            detailsJson,
        },
        function(insertId)
            if not insertId and Config.Debug then
                print(('[x_police] UYARI: log yazılamadı (%s/%s)'):format(
                    tostring(data.logType), tostring(data.action)))
            end
        end
    )
end
