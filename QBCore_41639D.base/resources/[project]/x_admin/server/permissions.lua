-- ════════════════════════════════════════════════════════════════════════
-- x_admin/server/permissions.lua
-- Görev: SADECE yetki kontrolü + paylaşılan server yardımcıları.
-- ════════════════════════════════════════════════════════════════════════

-- Global namespace (server tarafı state). Diğer server dosyaları buna ekler.
Admin = {
    levelCache = {},  -- [src] = { level, name, license }
    duty       = {},  -- [src] = { license, name, sessionId, startedAt }
    reports    = {},  -- [id]  = report row (open/claimed cache) -> reports.lua doldurur
    jail       = {},  -- [license] = { until, reason, name } -> commands.lua doldurur
}

QBCore = exports['qb-core']:GetCoreObject()

-- ────────────────────────────────────────────────────────────────────────
-- PAYLAŞILAN YARDIMCILAR
-- ────────────────────────────────────────────────────────────────────────

-- Oyuncunun license identifier'ı
function GetLicense(src)
    return GetPlayerIdentifierByType(src, 'license')
        or GetPlayerIdentifierByType(src, 'fivem')
        or GetPlayerIdentifierByType(src, 'steam')
end

function GetDiscord(src)
    local id = GetPlayerIdentifierByType(src, 'discord')
    return id and id:gsub('discord:', '') or nil
end

-- Aktif QBCore karakteri (varsa)
function GetQBPlayer(src)
    return QBCore.Functions.GetPlayer(src)
end

-- Okunabilir karakter adı: charinfo -> player name fallback
function GetCharName(src)
    local p = GetQBPlayer(src)
    if p and p.PlayerData and p.PlayerData.charinfo and p.PlayerData.charinfo.firstname then
        return p.PlayerData.charinfo.firstname .. ' ' .. (p.PlayerData.charinfo.lastname or '')
    end
    return GetPlayerName(src) or ('Player ' .. tostring(src))
end

function GetCharacterId(src)
    local p = GetQBPlayer(src)
    return p and p.PlayerData and p.PlayerData.citizenid or nil
end

-- Oyuncu online mı? (server id geçerli mi)
function IsPlayerOnline(serverId)
    serverId = tonumber(serverId)
    if not serverId then return false end
    return GetPlayerName(serverId) ~= nil
end

-- ────────────────────────────────────────────────────────────────────────
-- CHAT BİLDİRİMİ
-- Renk yalnızca per-message template ile garanti uygulanır (gtao teması
-- color alanını yok sayabiliyor). Bu yüzden inline renkli template basıyoruz.
-- ────────────────────────────────────────────────────────────────────────
local function colorTpl(rgb)
    return ('<span style="color: rgb(%d, %d, %d);">{0}</span>'):format(rgb[1], rgb[2], rgb[3])
end

-- Ham renkli satır gönder
function SendLine(target, rgb, line)
    TriggerClientEvent('chat:addMessage', target, {
        template = colorTpl(rgb), multiline = true, args = { line }
    })
end

-- Prefix'li bildirim (Config.Prefix anahtarı ile)
function Notify(target, prefixKey, text)
    local p = Config.Prefix[prefixKey] or Config.Prefix.info
    SendLine(target, p.color, ('%s %s'):format(p.tag, text))
end

function NotifyError(target, text)   Notify(target, 'error', text) end
function NotifySuccess(target, text) Notify(target, 'success', text) end

-- ────────────────────────────────────────────────────────────────────────
-- YETKİ ÇEKİRDEĞİ
-- ────────────────────────────────────────────────────────────────────────

-- Bir oyuncunun admin seviyesini döndürür (cache + lazy DB load). Staff
-- değilse 0. Cache playerDropped'ta ve /setadmin sonrası temizlenir.
function GetAdminLevel(src)
    src = tonumber(src)
    if not src then return 0 end
    if Admin.levelCache[src] ~= nil then
        return Admin.levelCache[src].level
    end

    local license = GetLicense(src)
    local row = nil
    if license then
        row = MySQL.single.await(
            'SELECT admin_level, admin_name FROM staff_permissions WHERE license = ? AND is_active = 1',
            { license })
    end

    Admin.levelCache[src] = {
        level   = row and tonumber(row.admin_level) or 0,
        name    = (row and row.admin_name) or GetPlayerName(src) or ('Player ' .. src),
        license = license,
    }
    return Admin.levelCache[src].level
end

-- Cache yardımcıları
function GetAdminData(src)
    GetAdminLevel(src)             -- cache'i garanti et
    return Admin.levelCache[src]
end

function ClearAdminCache(src)
    Admin.levelCache[src] = nil
end

function GetLevelName(level)
    return Config.Levels[level] or ('Lvl ' .. tostring(level))
end

-- Staff mı? (level >= 1)
function IsStaff(src)
    return GetAdminLevel(src) >= 1
end

-- Duty açık mı?
function IsAdminOnDuty(src)
    return Admin.duty[tonumber(src)] ~= nil
end

-- ────────────────────────────────────────────────────────────────────────
-- KOMUT İZNİ
-- ok=true ise yetkili. Aksi halde ok=false, reason ∈ {'level','duty'}.
-- ────────────────────────────────────────────────────────────────────────
function CanUseCommand(src, cmdName)
    local cfg = Config.Commands[cmdName]
    if not cfg then return false, 'level' end

    local level = GetAdminLevel(src)
    if level < cfg.level then
        return false, 'level'
    end
    if cfg.duty and not IsAdminOnDuty(src) and level < Config.DutyBypassLevel then
        return false, 'duty'
    end
    return true
end

-- ────────────────────────────────────────────────────────────────────────
-- ORTAK KOMUT YARDIMCILARI  (tüm server/*.lua dosyaları kullanır)
-- ────────────────────────────────────────────────────────────────────────

-- args[startIdx..] birleştir
function JoinArgs(args, startIdx)
    local t = {}
    for i = (startIdx or 1), #args do t[#t + 1] = args[i] end
    return table.concat(t, ' ')
end

-- Hedef server id'yi çöz + online doğrula
function ResolveTarget(src, idArg)
    local target = tonumber(idArg)
    if not target then
        NotifyError(src, 'Geçerli bir oyuncu ID gir.')
        return nil
    end
    if not IsPlayerOnline(target) then
        NotifyError(src, ('ID %s için online oyuncu yok.'):format(tostring(idArg)))
        return nil
    end
    return target
end

-- Yetki + duty kontrolü yapan komut kaydedici
function RegisterAdminCommand(name, handler)
    RegisterCommand(name, function(src, args, raw)
        if src == 0 then
            print('[x_admin] Konsoldan kullanılamaz (license gerekir): ' .. name)
            return
        end
        local ok, reason = CanUseCommand(src, name)
        if not ok then
            if reason == 'duty' then
                NotifyError(src, 'Bu komut için duty açık olmalı: /aduty')
            else
                NotifyError(src, 'Bu komutu kullanma yetkin yok.')
            end
            return
        end
        handler(src, args, raw)
    end, false)
end

-- Tüm online staff'ın yetki cache'ini DB'den tazele (/reloadpermissions)
function ReloadAllPermissions()
    for _, pid in ipairs(GetPlayers()) do
        ClearAdminCache(tonumber(pid))
    end
end

-- ────────────────────────────────────────────────────────────────────────
-- EXPORTLAR
-- ────────────────────────────────────────────────────────────────────────
exports('GetAdminLevel',  function(source) return GetAdminLevel(source) end)
exports('IsStaff',        function(source) return IsStaff(source) end)
exports('IsAdminOnDuty',  function(source) return IsAdminOnDuty(source) end)

-- Temizlik
AddEventHandler('playerDropped', function()
    local src = source
    ClearAdminCache(src)
end)
