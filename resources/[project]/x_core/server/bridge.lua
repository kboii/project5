-- x_core - Merkezi framework köprüsü
-- x_position/x_vehicle/x_barber/x_clothing (ve ileride taşınacak diğerleri)
-- kendi bridge.lua'larında bu fonksiyonlara ince sarmalayıcılarla yönlenir.
-- Burada framework'e (QBCore) özel TEK bir yer var — framework değişirse
-- tek dokunulacak dosya burasıdır.

local _QBCore = nil
local function QBCore()
    if not _QBCore then _QBCore = exports['qb-core']:GetCoreObject() end
    return _QBCore
end

-- ── Identity ─────────────────────────────────────────────────────────────────

function GetPlayerLicense(source)
    for _, id in ipairs(GetPlayerIdentifiers(source)) do
        if id:sub(1, 8) == 'license:' then return id end
    end
    return nil
end

-- Returns QBCore citizenid (e.g. "ABC12345") — used as character_id everywhere
function GetCharacterId(source)
    local ok, result = pcall(function()
        local Player = QBCore().Functions.GetPlayer(source)
        return Player and Player.PlayerData.citizenid or nil
    end)
    return ok and result or nil
end

function GetCharacterName(source)
    local ok, result = pcall(function()
        local Player = QBCore().Functions.GetPlayer(source)
        if Player then
            local ci = Player.PlayerData.charinfo or {}
            return ((ci.firstname or '') .. ' ' .. (ci.lastname or '')):gsub('^%s+', ''):gsub('%s+$', '')
        end
    end)
    return (ok and result and result ~= '') and result or GetPlayerName(source) or 'Unknown'
end

function IsPlayerLoaded(source)
    local ok, result = pcall(function()
        local Player = QBCore().Functions.GetPlayer(source)
        return Player ~= nil and Player.PlayerData.citizenid ~= nil
    end)
    return ok and result or false
end

-- Multichar/character-select aşamasında QBCore Player objesi henüz yoktur,
-- bu yüzden "yüklü değil" = "seçim ekranında" kabul edilir.
function IsPlayerInCharacterSelect(source)
    return not IsPlayerLoaded(source)
end

-- ── Admin ─────────────────────────────────────────────────────────────────────

-- Returns numeric admin level (0 = not admin).
-- Falls back to Config.AdminLicenses (dict: license -> level) if x_admin yoksa.
function GetAdminLevel(source)
    local ok, level = pcall(function()
        return exports['x_admin']:GetAdminLevel(source)
    end)
    if ok and type(level) == 'number' then return level end

    local lic = GetPlayerLicense(source)
    if lic and Config.AdminLicenses[lic] then
        return Config.AdminLicenses[lic]
    end
    return 0
end

-- Genel yetki karşılaştırıcı — permTable, ÇAĞIRAN resource'un kendi
-- Config.AdminPermissions (komut adı -> gerekli seviye) tablosudur.
-- x_core tek bir permission şeması dayatmaz, sadece karşılaştırmayı yapar.
function HasAdminPermission(source, permTable, permKey)
    local required = (permTable and permTable[permKey]) or 99
    return GetAdminLevel(source) >= required
end

-- ── Economy ───────────────────────────────────────────────────────────────────
-- characterId bazlı (source değil) — gerekirse online oyuncuyu citizenid
-- üzerinden tarayarak bulur. playerSource opsiyoneldir: verilirse tam taramayı
-- atlayıp doğrudan o kaynağı dener (ve citizenid eşleşmesini doğrular).
-- NOT: Config.UseEconomy gibi açma/kapama bayrakları burada DEĞİL, çağıran
-- resource'un kendi bridge sarmalayıcısında kalır (her sistem kendi economy
-- gereksinimini bağımsız açıp kapatabilsin diye — global bir anahtar bunu bozar).

local function getQBPlayerByCharId(characterId, playerSource)
    if playerSource then
        local ok, p = pcall(function() return QBCore().Functions.GetPlayer(playerSource) end)
        if ok and p and (not characterId or p.PlayerData.citizenid == characterId) then return p end
    end
    if not characterId then return nil end
    for _, src in ipairs(GetPlayers()) do
        local ok, p = pcall(function() return QBCore().Functions.GetPlayer(tonumber(src)) end)
        if ok and p and p.PlayerData.citizenid == characterId then return p end
    end
    return nil
end

function GetBankBalance(characterId, playerSource)
    local ok, bal = pcall(function() return exports['x_economy']:GetBankBalance(characterId) end)
    if ok and type(bal) == 'number' then return bal end
    local Player = getQBPlayerByCharId(characterId, playerSource)
    if Player then return Player.Functions.GetMoney('bank') or 0 end
    return 0
end

function GetCash(characterId, playerSource)
    local ok, bal = pcall(function() return exports['x_economy']:GetCash(characterId) end)
    if ok and type(bal) == 'number' then return bal end
    local Player = getQBPlayerByCharId(characterId, playerSource)
    if Player then return Player.Functions.GetMoney('cash') or 0 end
    return 0
end

function RemoveBankMoney(characterId, amount, reason, playerSource)
    if amount <= 0 then return true end
    local ok, res = pcall(function() return exports['x_economy']:RemoveBankMoney(characterId, amount, reason) end)
    if ok and res then return true end
    local Player = getQBPlayerByCharId(characterId, playerSource)
    if Player then
        local ok2, result = pcall(function() return Player.Functions.RemoveMoney('bank', amount, reason) end)
        return ok2 and (result ~= false)
    end
    return false
end

-- Cash artık x_economy'de money_cash eşyasına yönleniyor (bkz. x_economy/
-- server/money.lua) — bu, MEŞRU bir 'yetersiz nakit' cevabı olarak `false`
-- dönebilir hale geldi (eskiden ledger sayısı asla başarısız olmuyordu). Bu
-- yüzden QBCore-native fallback'i ARTIK yalnız pcall GERÇEKTEN hata
-- fırlatırsa (export/resource yok) çalışır — export çalışıp meşru bir
-- false dönerse ASLA tetiklenmez (aksi halde para, hiçbir dükkanın/UI'nin
-- okumadığı görünmez bir ikinci sisteme sessizce düşerdi — split-brain
-- para kaybı).
function RemoveCash(characterId, amount, reason, playerSource)
    if amount <= 0 then return true end
    local pOk, invOk = pcall(function() return exports['x_economy']:RemoveCash(characterId, amount, reason) end)
    if pOk then return invOk == true end
    local Player = getQBPlayerByCharId(characterId, playerSource)
    if Player then
        local ok2, result = pcall(function() return Player.Functions.RemoveMoney('cash', amount, reason) end)
        return ok2 and (result ~= false)
    end
    return false
end

function AddBankMoney(characterId, amount, reason, playerSource)
    if amount <= 0 then return true end
    local ok, res = pcall(function() return exports['x_economy']:AddBankMoney(characterId, amount, reason) end)
    if ok and res then return true end
    local Player = getQBPlayerByCharId(characterId, playerSource)
    if Player then
        pcall(function() Player.Functions.AddMoney('bank', amount, reason) end)
        return true
    end
    return false
end

-- İkinci dönüş değeri: gerçekten eklenen miktar (cash artık envanterde bir
-- eşya olduğu için kısmi ekleme mümkün — envanter doluysa Inv.AddItem
-- rollback yapmadan bir kısmını ekleyip durur). Çağıran (ör. x_bank'ın ATM
-- withdraw'ı) tam eklenmediyse kendi telafi mantığını buna göre kurar.
function AddCash(characterId, amount, reason, playerSource)
    if amount <= 0 then return true, amount end
    local pOk, invOk, _, added = pcall(function() return exports['x_economy']:AddCash(characterId, amount, reason) end)
    if pOk then return invOk == true, tonumber(added) or (invOk and amount or 0) end
    -- pcall GERÇEKTEN hata fırlattı (x_economy export'u yok/resource kapalı)
    -- — SADECE bu durumda QBCore native money'ye düş.
    local Player = getQBPlayerByCharId(characterId, playerSource)
    if Player then
        pcall(function() Player.Functions.AddMoney('cash', amount, reason) end)
        return true, amount
    end
    return false, 0
end

-- ── Chat ──────────────────────────────────────────────────────────────────────
-- prefix opsiyoneldir çünkü her sistem kendi tag'ini kullanmak ister
-- (örn. '[Berber]', '[Araç]', '[Kıyafet]').

function SendChatMessage(source, messageType, message, prefix)
    local colors = {
        info    = { 100, 200, 255 },
        success = { 100, 255, 100 },
        error   = { 255, 80,  80  },
        warning = { 255, 200, 50  },
    }
    TriggerClientEvent('chat:addMessage', source, {
        color = colors[messageType] or colors.info,
        args  = { prefix or '[Sistem]', message },
    })
end
