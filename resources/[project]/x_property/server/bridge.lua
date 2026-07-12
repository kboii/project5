-- x_property - Bridge to external systems
-- Ortak identity/admin/chat mantığı x_core'da; para x_economy'de; konum
-- damgası x_position'da. Bu dosya ince sarmalayıcı katmanıdır
-- (x_business/server/bridge.lua deseni).

-- oxmysql bu sunucuda tinyint(1) kolonlarını Lua BOOLEAN olarak döndürüyor
-- (sayı 1/0 değil) — `row.xxx == 1` bu yüzden HER ZAMAN false çıkar. DB'den
-- okunan HER tinyint(1) alan bu yardımcıdan geçmeli. SQL WHERE'leri etkilenmez.
function DbBool(v) return v == 1 or v == true end

function GetPlayerLicense(source)
    return exports['x_core']:GetPlayerLicense(source)
end

function GetCharacterId(source)
    return exports['x_core']:GetCharacterId(source)
end

function GetCharacterName(source)
    return exports['x_core']:GetCharacterName(source)
end

function IsPlayerLoaded(source)
    return exports['x_core']:IsPlayerLoaded(source)
end

-- ── Admin ─────────────────────────────────────────────────────────────────────

function HasAdminPermission(source, permission)
    return exports['x_core']:HasAdminPermission(source, Config.AdminPermissions, permission)
end

-- ── Chat ──────────────────────────────────────────────────────────────────────

function SendChatMessage(source, messageType, message)
    exports['x_core']:SendChatMessage(source, messageType, message, '[Mülk]')
end

-- ── Money service (x_economy — zengin API, x_dealership bridge'iyle birebir) ──
-- Negatif/NaN/decimal koruması Money.IsValidAmount içinde ZATEN var; yine de
-- fiyat her zaman server-side properties tablosundan gelir, client'tan asla.

function GetBalance(characterId, accountType)
    return exports['x_economy']:GetBalance(characterId, accountType)
end

function HasMoney(characterId, accountType, amount)
    return exports['x_economy']:HasMoney(characterId, accountType, amount)
end

-- Dönüş: ok(boolean), txId
function RemoveMoney(characterId, accountType, amount, reason, metadata)
    return exports['x_economy']:RemoveMoney(characterId, accountType, amount, reason, metadata)
end

function AddMoney(characterId, accountType, amount, reason, metadata)
    return exports['x_economy']:AddMoney(characterId, accountType, amount, reason, metadata)
end

-- ── x_position konum damgası ──────────────────────────────────────────────────
-- Çıkış/tahliye sonrası oyuncunun GÜNCEL (dışarıdaki) konumunu x_position'a
-- damgalatır — hemen ardından gelen crash'te "Son Konum" interior içini değil
-- entrance'ı gösterir. x_position yoksa sessiz geçer.
function StampPosition(source, reason)
    pcall(function()
        exports['x_position']:SavePosition(source, reason or 'property_exit')
    end)
end

-- ── Hedef çözümleme (x_business/server/bridge.lua portu) ─────────────────────
-- Girdi numericse VE o server id çevrimiçiyse online server id olarak, aksi
-- halde literal citizenid olarak yorumlanır (çevrimdışı atama desteklenir).
-- Dönüş: characterId, isOnline, sourceIfOnline, err ('not_found' | nil)
function ResolveCharacterTarget(input)
    if input == nil or input == '' then return nil, false, nil, 'not_found' end

    local asNumber = tonumber(input)
    if asNumber then
        if GetPlayerName(asNumber) then
            local charId = GetCharacterId(asNumber)
            if charId then return charId, true, asNumber, nil end
        end
    end

    local citizenid = tostring(input)

    for _, src in ipairs(GetPlayers()) do
        src = tonumber(src)
        if GetCharacterId(src) == citizenid then
            return citizenid, true, src, nil
        end
    end

    local row = MySQL.single.await('SELECT citizenid FROM players WHERE citizenid = ?', { citizenid })
    if row then return citizenid, false, nil, nil end

    return nil, false, nil, 'not_found'
end

-- Çevrimdışı hedefler için isim çözümü (players.charinfo JSON'dan).
function GetOfflineCharacterName(characterId)
    local row = MySQL.single.await('SELECT charinfo FROM players WHERE citizenid = ?', { characterId })
    if not row or not row.charinfo then return 'Bilinmiyor' end
    local ok, info = pcall(json.decode, row.charinfo)
    if not ok or not info then return 'Bilinmiyor' end
    local name = ((info.firstname or '') .. ' ' .. (info.lastname or '')):match('^%s*(.-)%s*$')
    return (name ~= '') and name or 'Bilinmiyor'
end
