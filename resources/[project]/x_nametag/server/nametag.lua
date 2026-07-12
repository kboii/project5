-- x_nametag - Sunucu-otoriter veri çözümü + cache + broadcast
-- Client KENDİ nametag verisini asla belirleyemez: her şey burada, source'tan
-- (never trusting client input) çözülüp TÜM client'lara push edilir. Client
-- sadece mesafe/LOS'a göre bu cache'i render eder (bkz. client/main.lua).

NametagCache = {}   -- [source] = { serverId, name, isPolice, onDuty, showsAsPolice, rankLabel, isSupervisor, isMasked }
local Overrides = {} -- [source] = { ...kısmi alanlar... } admin/future-ready (mask vb.)

local function shallowEqual(a, b)
    if a == b then return true end
    if type(a) ~= 'table' or type(b) ~= 'table' then return false end
    for k, v in pairs(a) do
        if b[k] ~= v then return false end
    end
    for k, v in pairs(b) do
        if a[k] ~= v then return false end
    end
    return true
end

-- Ham veriyi (override UYGULANMADAN) server-authoritative kaynaklardan çözer.
local function resolveRaw(source)
    local charId = Bridge.GetCharacterId(source)
    if not charId then return nil end

    local name = Bridge.GetCharacterName(source) or ('Oyuncu #' .. tostring(source))

    local isPolice, onDuty, rankLabel, isSupervisor = false, false, nil, false
    local isPoliceOk, isPoliceRes = pcall(Bridge.IsPoliceCharacter, charId)
    if isPoliceOk then isPolice = isPoliceRes end

    if isPolice then
        onDuty = Bridge.IsPlayerOnDuty(source)
        local info = Bridge.GetPoliceRankInfo(charId)
        if info then
            rankLabel    = info.rankLabel
            isSupervisor = info.isSupervisor or false
        end
    end

    local showsAsPolice = isPolice and (onDuty or not Config.PoliceOnlyOnDuty)

    return {
        serverId      = source,
        name          = name,
        isPolice      = isPolice,
        onDuty        = onDuty,
        showsAsPolice = showsAsPolice,
        rankLabel     = showsAsPolice and (rankLabel or 'Memur') or nil,
        isSupervisor  = showsAsPolice and isSupervisor or false,
        isMasked      = false,
    }
end

local function applyOverride(data, source)
    local ov = Overrides[source]
    if not ov then return data end
    local merged = {}
    for k, v in pairs(data) do merged[k] = v end
    for k, v in pairs(ov) do merged[k] = v end
    return merged
end

-- Tek bir oyuncunun verisini yeniden çözer; DEĞİŞTİYSE (ya da force) tüm
-- client'lara broadcast eder. Değişmediyse HİÇBİR ŞEY göndermez — periyodik
-- uzlaşma turlarının spam sync'e dönüşmemesinin garantisi budur.
function ResolveAndBroadcast(source, force)
    local raw = resolveRaw(source)
    if not raw then return end
    local data = applyOverride(raw, source)

    local prev = NametagCache[source]
    if not force and prev and shallowEqual(prev, data) then
        return
    end

    NametagCache[source] = data
    TriggerClientEvent('x_nametag:client:updatePlayer', -1, source, data)
end

function RefreshAllNametags()
    for _, s in ipairs(GetPlayers()) do
        local src = tonumber(s)
        if src and Bridge.IsPlayerLoaded(src) then
            ResolveAndBroadcast(src, false)
        end
    end
end

function ClearNametagData(source)
    NametagCache[source] = nil
    Overrides[source]    = nil
    TriggerClientEvent('x_nametag:client:clearPlayer', -1, source)
end

-- ── Periyodik uzlaşma ──────────────────────────────────────────────────────────
-- bkz. shared/config.lua'daki Config.ServerReconcileIntervalMs açıklaması:
-- duty/karakter-yükleme anlık tetiklenir, bu döngü yalnız rank/faction gibi
-- daha seyrek/dolaylı değişimler için bir güvenlik ağıdır.
CreateThread(function()
    while true do
        Wait(Config.ServerReconcileIntervalMs)
        local ok, err = pcall(RefreshAllNametags)
        if not ok then
            print('[x_nametag] Periyodik uzlaşma hatası: ' .. tostring(err))
        end
    end
end)

AddEventHandler('playerDropped', function()
    ClearNametagData(source)
end)

-- ── Exports ───────────────────────────────────────────────────────────────────

exports('GetPlayerNametagData', function(source)
    local d = NametagCache[source]
    if not d then return nil end
    local copy = {}
    for k, v in pairs(d) do copy[k] = v end
    return copy
end)

exports('RefreshPlayerNametag', function(source)
    ResolveAndBroadcast(source, true)
end)

exports('RefreshAllNametags', RefreshAllNametags)

-- data: kısmi alan tablosu (ör. { isMasked = true, name = 'Bilinmeyen Kişi' }).
-- Sadece verilen alanlar override edilir, geri kalanı normal çözümlemeden gelir.
exports('SetNametagOverride', function(source, data)
    if type(data) ~= 'table' then return false end
    Overrides[source] = data
    ResolveAndBroadcast(source, true)
    return true
end)

exports('ClearNametagOverride', function(source)
    Overrides[source] = nil
    ResolveAndBroadcast(source, true)
end)

exports('IsPoliceForNametag', function(characterId)
    return Bridge.IsPoliceCharacter(characterId)
end)

exports('GetPoliceRankForNametag', function(characterId)
    return Bridge.GetPoliceRankInfo(characterId)
end)

-- Health bar görünürlük kararı CLIENT-lokal (hasar algılama client'ta olur,
-- bkz. client/healthbar.lua) — bu export API tamlığı için var, sadece
-- global açık/kapalı bilgisini döner.
exports('ShouldShowHealthBar', function(_)
    return Config.HealthBar.Enabled
end)

-- Başka bir sistemin (ör. ileride bir tedavi/canlandırma eylemi) belirli bir
-- can yüzdesiyle health bar'ı ANLIK göstermesini istediği future-hook.
exports('TriggerHealthBarForPlayer', function(targetSource, healthPercent)
    local pct = tonumber(healthPercent)
    if not pct then return false end
    pct = math.max(0, math.min(1, pct))
    TriggerClientEvent('x_nametag:client:forceHealthBar', -1, targetSource, pct)
    return true
end)

-- Yalnız güvenli, düz (nested olmayan) Config alanlarını runtime'da değiştirir.
-- Yetki kontrolü ÇAĞIRANIN sorumluluğundadır (bkz. server/main.lua'daki
-- /nametagdebug komut sarmalayıcısı — projede WeaponEquip.ForceUnequip vb. de
-- aynı desende, export kendisi izin kontrolü yapmaz).
local CONFIGURABLE_KEYS = {
    Enabled = true, RenderDistance = true, RequireLineOfSight = true,
    ShowServerId = true, ShowPoliceRank = true, ShowPoliceColor = true,
    PoliceOnlyOnDuty = true, FontScale = true, RankFontScale = true,
    AdminSeeAllNametags = true,
}
exports('SetNametagConfigValue', function(key, value)
    if not CONFIGURABLE_KEYS[key] then return false, 'not_configurable' end
    Config[key] = value
    TriggerClientEvent('x_nametag:client:configChanged', -1, key, value)
    -- Nadir/admin-tetiklemeli bir aksiyon olduğu için maliyet önemsiz: bazı
    -- anahtarlar (ör. PoliceOnlyOnDuty) çözümlenmiş veriyi de etkiliyor,
    -- güncel kalması için tam uzlaşmayı hemen tetikle (45sn beklemeye gerek yok).
    RefreshAllNametags()
    return true
end)
