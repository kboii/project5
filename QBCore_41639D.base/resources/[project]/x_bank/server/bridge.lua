-- x_bank - Bridge to external systems
-- Ortak identity/admin/economy/chat mantığı x_core'da merkezileşti; bu dosya
-- sadece x_core'a yönlenen ince bir sarmalayıcı (x_barber/x_clothing'deki
-- desenin aynısı).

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

function IsPlayerInCharacterSelect(source)
    return exports['x_core']:IsPlayerInCharacterSelect(source)
end

-- ── Admin ─────────────────────────────────────────────────────────────────────

function GetAdminLevel(source)
    return exports['x_core']:GetAdminLevel(source)
end

function HasAdminPermission(source, permission)
    return exports['x_core']:HasAdminPermission(source, Config.AdminPermissions, permission)
end

-- ── Economy ───────────────────────────────────────────────────────────────────
-- characterId bazlı (source değil) — x_core gerekirse online oyuncuyu
-- citizenid üzerinden tarayarak bulur (QBCore native fallback için).

function GetBankBalance(characterId)
    return exports['x_core']:GetBankBalance(characterId)
end

function GetCash(characterId)
    return exports['x_core']:GetCash(characterId)
end

function RemoveBankMoney(characterId, amount, reason)
    return exports['x_core']:RemoveBankMoney(characterId, amount, reason)
end

function RemoveCash(characterId, amount, reason)
    return exports['x_core']:RemoveCash(characterId, amount, reason)
end

function AddBankMoney(characterId, amount, reason)
    return exports['x_core']:AddBankMoney(characterId, amount, reason)
end

function AddCash(characterId, amount, reason)
    return exports['x_core']:AddCash(characterId, amount, reason)
end

-- Zengin ledger API'si (TransferMoney/HasMoney/GetTransactionHistory) x_core'un
-- 6 export'luk donmuş sözleşmesinde YOK (x_core bilerek dokunulmadı — bu
-- rebuild'in kapsam kararı). x_bank bunları x_economy'den DOĞRUDAN çağırır;
-- x_barber/x_clothing gibi diğer tüketiciler hâlâ sadece x_core'un eski 6
-- fonksiyonunu kullanıyor, hiç etkilenmiyorlar.
function TransferMoney(fromCharId, toCharId, fromAccountType, toAccountType, amount, reason, metadata)
    return exports['x_economy']:TransferMoney(fromCharId, toCharId, fromAccountType, toAccountType, amount, reason, metadata)
end

function HasMoney(characterId, accountType, amount)
    return exports['x_economy']:HasMoney(characterId, accountType, amount)
end

function GetTransactionHistory(characterId, filters)
    return exports['x_economy']:GetTransactionHistory(characterId, filters)
end

function GetAccountNumber(characterId)
    return exports['x_economy']:GetAccountNumber(characterId)
end

function GetRolling24hTransferTotal(characterId)
    return exports['x_economy']:GetRolling24hTransferTotal(characterId)
end

-- ── Chat ──────────────────────────────────────────────────────────────────────

function SendChatMessage(source, messageType, message)
    exports['x_core']:SendChatMessage(source, messageType, message, '[Banka]')
end

-- ── Hedef çözümleme ───────────────────────────────────────────────────────────
-- Transfer ve admin komutlarının HEPSİ aynı hedefi çözümleyiciyi kullanır:
-- girdi numericse VE o server id çevrimiçiyse online server id olarak,
-- aksi halde literal citizenid olarak yorumlanır (kullanıcının "ikisini de
-- destekle" talebi). DB'de var mı diye bakılır ki typo'lar sessizce
-- yutulmasın.
--
-- Dönüş: characterId, isOnline, sourceIfOnline, err
--   err: nil | 'not_found'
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

    -- 3. çözümleme dalı: hesap numarası (IBAN benzeri, x_economy'nin
    -- character_accounts tablosunda). Diğer ikisi başarısız olduğunda denenir.
    local ok, accCharId = pcall(function() return exports['x_economy']:GetCharacterIdByAccountNumber(citizenid) end)
    if ok and accCharId then
        for _, src in ipairs(GetPlayers()) do
            src = tonumber(src)
            if GetCharacterId(src) == accCharId then
                return accCharId, true, src, nil
            end
        end
        return accCharId, false, nil, nil
    end

    return nil, false, nil, 'not_found'
end

-- Çevrimdışı hedefler için isim çözümü (players.charinfo JSON'dan) —
-- x_vehicle/server/main.lua'nın requestVehicleInfo'sundaki aynı desen.
function GetOfflineCharacterName(characterId)
    local row = MySQL.single.await('SELECT charinfo FROM players WHERE citizenid = ?', { characterId })
    if not row or not row.charinfo then return 'Bilinmiyor' end
    local ok, info = pcall(json.decode, row.charinfo)
    if not ok or not info then return 'Bilinmiyor' end
    local name = ((info.firstname or '') .. ' ' .. (info.lastname or '')):match('^%s*(.-)%s*$')
    return (name ~= '') and name or 'Bilinmiyor'
end
