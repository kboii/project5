local AuthedPlayers = {}
local AuthTimers    = {}  -- [source] = { active = bool }

exports('IsAuthenticated', function(src)
    return AuthedPlayers[src] ~= nil
end)

exports('GetMemberData', function(src)
    return AuthedPlayers[src]
end)

local function cancelTimer(src)
    if AuthTimers[src] then
        AuthTimers[src].active = false
        AuthTimers[src] = nil
    end
end

-- ── Yerel hesap yardımcıları ─────────────────────────────────────────────────
-- Forum kaydı olmayan arkadaşlar için geçici, sunucu-içi kayıt sistemi.
-- Şifre hash'i her zaman MySQL'in SHA2()'si ile hesaplanır (Lua tarafında
-- şifre asla çözülebilir/loglanabilir bir biçimde tutulmaz); salt + sabit
-- sunucu pepper'ı (Config.Pepper) birlikte hashlenir.

local SALT_CHARS = '0123456789abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ'

local function generateSalt()
    local out = {}
    for i = 1, 16 do
        local idx = math.random(1, #SALT_CHARS)
        out[i] = SALT_CHARS:sub(idx, idx)
    end
    return table.concat(out)
end

local function isValidUsername(username)
    if type(username) ~= 'string' then return false end
    local len = #username
    if len < Config.LocalAccounts.MinUsernameLength or len > Config.LocalAccounts.MaxUsernameLength then
        return false
    end
    return username:match('^[%w_]+$') ~= nil
end

RegisterNetEvent('project-auth:server:PlayerReady', function()
    local src = source
    if AuthedPlayers[src] then return end

    local timer = { active = true }
    AuthTimers[src] = timer

    SetTimeout(Config.AuthTimeout * 1000, function()
        if timer.active and not AuthedPlayers[src] then
            DropPlayer(src, 'Giriş zaman aşımına uğradı. Lütfen tekrar bağlanın.')
        end
    end)
end)

-- Aynı hesapla ikinci bir oturum var mı kontrolü + AuthedPlayers kaydı +
-- multichar'a devir — hem yerel hem forum girişi bu ORTAK kapıdan geçer.
local function finalizeLogin(src, memberId, memberName)
    for activeSrc, authData in pairs(AuthedPlayers) do
        if authData.memberId == memberId and activeSrc ~= src then
            TriggerClientEvent('project-auth:client:LoginResult', src, false, 'Bu hesapla zaten bağlı bir oyuncu var')
            return
        end
    end

    AuthedPlayers[src] = { memberId = memberId, memberName = memberName }
    cancelTimer(src)

    TriggerClientEvent('project-auth:client:LoginResult', src, true)
    TriggerClientEvent('project-multichar:client:Open', src, memberId, memberName)
end

RegisterNetEvent('project-auth:server:TryLogin', function(username, password)
    local src = source
    if AuthedPlayers[src] then return end
    if type(username) ~= 'string' or type(password) ~= 'string' or username == '' or password == '' then
        TriggerClientEvent('project-auth:client:LoginResult', src, false, 'Kullanıcı adı ve şifre gerekli')
        return
    end

    -- 1) Yerel hesap (forum kaydı olmayan arkadaşlar) — önce burada bakılır,
    -- hash MySQL'in SHA2()'siyle hesaplanır, salt her satırın kendi kolonu.
    local localRow = MySQL.single.await(
        'SELECT id, username FROM project_local_accounts WHERE username = ? AND password_hash = SHA2(CONCAT(?, salt, ?), 256) LIMIT 1',
        { username, Config.Pepper, password })

    if localRow then
        -- ÖNEMLİ: memberId burada project_characters.smf_id (INT kolonu) ile
        -- karşılaştırılıyor/kaydediliyor. Önceden 'local_' .. id (bir STRING)
        -- kullanılıyordu — MySQL harfle başlayan bir string'i INT'e çevirirken
        -- SESSİZCE 0'a yuvarlıyor (CAST('local_1' AS SIGNED) = 0), yani TÜM
        -- yerel hesapların karakterleri smf_id=0 tek havuzunda birikiyordu ve
        -- birbirlerinin karakter listesini görüyorlardı (hatta seçip
        -- oynayabiliyorlardı). Forum member_id'leri her zaman pozitiftir, bu
        -- yüzden yerel hesaplar için NEGATİF bir tamsayı kullanmak (id'nin
        -- kendisi yerine) hem INT kolonuna sorunsuz yazılır hem forum
        -- hesaplarıyla asla çakışmaz.
        finalizeLogin(src, -localRow.id, localRow.username)
        return
    end

    -- 2) Yerelde eşleşme yoksa mevcut forum akışı DEĞİŞMEDEN devam eder
    PerformHttpRequest(Config.VerifyUrl, function(statusCode, response, headers)
        if statusCode ~= 200 then
            TriggerClientEvent('project-auth:client:LoginResult', src, false, 'Sunucu hatası, tekrar dene')
            return
        end

        local data = json.decode(response)
        if not data then
            TriggerClientEvent('project-auth:client:LoginResult', src, false, 'Yanıt hatası')
            return
        end

        if not data.success then
            TriggerClientEvent('project-auth:client:LoginResult', src, false, data.error or 'Giriş başarısız')
            return
        end

        finalizeLogin(src, data.member_id, data.member_name)
    end, 'POST',
    'api_key=' .. Config.ApiKey ..
    '&username=' .. url_encode(username) ..
    '&password=' .. url_encode(password),
    { ['Content-Type'] = 'application/x-www-form-urlencoded' })
end)

RegisterNetEvent('project-auth:server:TryRegister', function(username, password)
    local src = source
    if AuthedPlayers[src] then return end

    if not isValidUsername(username) then
        TriggerClientEvent('project-auth:client:RegisterResult', src, false,
            ('Kullanıcı adı %d-%d karakter olmalı, yalnız harf/rakam/alt çizgi içerebilir.')
                :format(Config.LocalAccounts.MinUsernameLength, Config.LocalAccounts.MaxUsernameLength))
        return
    end
    if type(password) ~= 'string' or #password < Config.LocalAccounts.MinPasswordLength then
        TriggerClientEvent('project-auth:client:RegisterResult', src, false,
            ('Şifre en az %d karakter olmalı.'):format(Config.LocalAccounts.MinPasswordLength))
        return
    end

    local existing = MySQL.scalar.await('SELECT id FROM project_local_accounts WHERE username = ?', { username })
    if existing then
        TriggerClientEvent('project-auth:client:RegisterResult', src, false, 'Bu kullanıcı adı zaten alınmış.')
        return
    end

    local salt = generateSalt()
    local ok, insertId = pcall(MySQL.insert.await,
        'INSERT INTO project_local_accounts (username, salt, password_hash) VALUES (?, ?, SHA2(CONCAT(?, ?, ?), 256))',
        { username, salt, Config.Pepper, salt, password })

    if not ok or not insertId or insertId == 0 then
        -- Race condition: iki kişi aynı anda aynı kullanıcı adını kaydetmeye
        -- çalıştıysa UNIQUE KEY burada patlar, kullanıcıya nazik hata döner.
        TriggerClientEvent('project-auth:client:RegisterResult', src, false, 'Kayıt başarısız, farklı bir kullanıcı adı dene.')
        return
    end

    TriggerClientEvent('project-auth:client:RegisterResult', src, true, nil, username)
end)

AddEventHandler('playerDropped', function()
    local src = source
    AuthedPlayers[src] = nil
    cancelTimer(src)
end)

function url_encode(str)
    if not str then return '' end
    str = string.gsub(str, '\n', '\r\n')
    str = string.gsub(str, '([^%w%-%.%_%~ ])', function(c)
        return string.format('%%%02X', string.byte(c))
    end)
    return string.gsub(str, ' ', '+')
end
