-- x_faction - Bridge to external systems
-- Kimlik/admin/chat x_core'a yönlenen ince sarmalayıcılar (x_business deseni).
-- x_faction QBCore players.job/gang'a ASLA dokunmaz — üyelik tamamen
-- faction_members tablosunda yaşar.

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
    exports['x_core']:SendChatMessage(source, messageType, message, '[Örgüt]')
end

-- ── Hedef çözümleme (x_business/server/bridge.lua portu) ─────────────────────
-- Girdi numericse VE o server id çevrimiçiyse online server id olarak, aksi
-- halde literal citizenid olarak yorumlanır (çevrimdışı hedef desteklenir).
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

-- Online source → charId eşlemesi (davet/panel akışları sık kullanır).
function FindSourceByCharId(characterId)
    for _, src in ipairs(GetPlayers()) do
        src = tonumber(src)
        if GetCharacterId(src) == characterId then return src end
    end
    return nil
end

-- ── Money service (x_economy — x_dealership/x_property bridge'iyle birebir) ──
-- Kasa deposit/withdraw bu sarmalayıcılar üzerinden gerçek parayı hareket
-- ettirir; fiyat/miktar her zaman server-side (Config.Treasury sınırları)
-- doğrulanır, client'tan asla alınmaz.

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
