-- x_business - Bridge to external systems
-- Ortak identity/admin/chat mantığı x_core'da merkezileşti; bu dosya sadece
-- x_core'a yönlenen ince bir sarmalayıcı (x_bank/server/bridge.lua deseni).

-- oxmysql bu sunucuda tinyint(1) kolonlarını Lua BOOLEAN olarak döndürüyor
-- (sayı 1/0 değil) — `row.xxx == 1` bu yüzden HER ZAMAN false çıkar (Lua'da
-- boolean/number arasında tip zorlaması yok). DB'den okunan HER tinyint(1)
-- alan bu yardımcıdan geçmeli. SQL WHERE'lerindeki `= 1` etkilenmez.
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

function GetAdminLevel(source)
    return exports['x_core']:GetAdminLevel(source)
end

function HasAdminPermission(source, permission)
    return exports['x_core']:HasAdminPermission(source, Config.AdminPermissions, permission)
end

-- ── Chat ──────────────────────────────────────────────────────────────────────

function SendChatMessage(source, messageType, message)
    exports['x_core']:SendChatMessage(source, messageType, message, '[İşletme]')
end

-- ── Hedef çözümleme ───────────────────────────────────────────────────────────
-- x_bank/server/bridge.lua'daki ResolveCharacterTarget'ın portu (hesap
-- numarası dalı olmadan): girdi numericse VE o server id çevrimiçiyse online
-- server id olarak, aksi halde literal citizenid olarak yorumlanır. DB'de var
-- mı diye bakılır ki typo'lar sessizce yutulmasın (çevrimdışı owner ataması
-- desteklenir).
--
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

-- Çevrimdışı hedefler için isim çözümü (players.charinfo JSON'dan) —
-- x_bank/server/bridge.lua'daki aynı desen.
function GetOfflineCharacterName(characterId)
    local row = MySQL.single.await('SELECT charinfo FROM players WHERE citizenid = ?', { characterId })
    if not row or not row.charinfo then return 'Bilinmiyor' end
    local ok, info = pcall(json.decode, row.charinfo)
    if not ok or not info then return 'Bilinmiyor' end
    local name = ((info.firstname or '') .. ' ' .. (info.lastname or '')):match('^%s*(.-)%s*$')
    return (name ~= '') and name or 'Bilinmiyor'
end
