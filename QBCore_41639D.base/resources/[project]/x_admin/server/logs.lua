-- ════════════════════════════════════════════════════════════════════════
-- x_admin/server/logs.lua
-- Görev: SADECE database loglama (admin aksiyonları + exploit denemeleri).
-- Tüm sorgular oxmysql parametreli — SQL injection'a kapalı.
-- ════════════════════════════════════════════════════════════════════════

-- ────────────────────────────────────────────────────────────────────────
-- ADMIN AKSİYON LOGU
-- adminSource : komutu kullanan staff (server id)
-- action      : kısa anahtar (kick, goto, freeze, warn, ...)
-- targetSource: hedef oyuncu server id (opsiyonel)
-- details     : string ya da table (table ise json'a çevrilir)
-- ────────────────────────────────────────────────────────────────────────
function LogAdminAction(adminSource, action, targetSource, details)
    local admin = GetAdminData(adminSource) or {}
    local detailStr = details
    if type(details) == 'table' then
        detailStr = json.encode(details)
    end

    local targetLicense, targetCharId, targetName = nil, nil, nil
    if targetSource and IsPlayerOnline(targetSource) then
        targetLicense = GetLicense(targetSource)
        targetCharId  = GetCharacterId(targetSource)
        targetName    = GetCharName(targetSource)
    end

    MySQL.insert(
        [[INSERT INTO admin_action_logs
            (admin_license, admin_name, admin_level, action,
             target_license, target_character_id, target_name, details)
          VALUES (?, ?, ?, ?, ?, ?, ?, ?)]],
        {
            admin.license, admin.name, admin.level, action,
            targetLicense, targetCharId, targetName, detailStr
        })
end

-- ────────────────────────────────────────────────────────────────────────
-- EXPLOIT LOGU — yetkisiz/şüpheli event tetikleme
-- ────────────────────────────────────────────────────────────────────────
function CreateExploitLog(src, eventName, details)
    local license = src and GetLicense(src) or nil
    local detailStr = type(details) == 'table' and json.encode(details) or details

    MySQL.insert(
        [[INSERT INTO exploit_logs (license, source, event_name, details)
          VALUES (?, ?, ?, ?)]],
        { license, tonumber(src), eventName, detailStr })

    print(('[x_admin] ^1EXPLOIT^7 src=%s license=%s event=%s details=%s'):format(
        tostring(src), tostring(license), tostring(eventName), tostring(detailStr)))
end

-- ────────────────────────────────────────────────────────────────────────
-- GÜVENLİ NET EVENT KAYDEDİCİ
-- Admin yetkisi gerektiren net event'leri bununla kaydet. Yetkisi yetmeyen
-- biri tetiklerse handler ÇALIŞMAZ ve exploit_logs'a yazılır.
--
-- Kullanım:
--   SecureAdminEvent('x_admin:server:birsey', 2, function(src, ...) ... end)
-- ────────────────────────────────────────────────────────────────────────
function SecureAdminEvent(eventName, minLevel, handler)
    RegisterNetEvent(eventName, function(...)
        local src = source
        if GetAdminLevel(src) < minLevel then
            CreateExploitLog(src, eventName, ('yetkisiz erişim denemesi (gereken lvl %d)'):format(minLevel))
            NotifyError(src, 'Yetkisiz işlem reddedildi.')
            return
        end
        handler(src, ...)
    end)
end

-- ────────────────────────────────────────────────────────────────────────
-- EXPORTLAR
-- ────────────────────────────────────────────────────────────────────────
exports('LogAdminAction',  function(adminSource, action, targetSource, details)
    LogAdminAction(adminSource, action, targetSource, details)
end)
exports('CreateExploitLog', function(source, eventName, details)
    CreateExploitLog(source, eventName, details)
end)
