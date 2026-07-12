local QBCore = exports['qb-core']:GetCoreObject()

-- Rastgele ve benzersiz citizenid üret
local function generateCitizenId()
    local chars = 'ABCDEFGHIJKLMNOPQRSTUVWXYZ'
    local id = ''
    for i = 1, 3 do
        local r = math.random(1, #chars)
        id = id .. chars:sub(r, r)
    end
    for i = 1, 5 do
        id = id .. math.random(0, 9)
    end
    return id
end

local function uniqueCitizenId()
    local id
    repeat
        id = generateCitizenId()
        local row = MySQL.scalar.await('SELECT citizenid FROM players WHERE citizenid = ?', { id })
    until not row
    return id
end

-- ── Karakter listesini çek ──────────────────────────────────────────────────
RegisterNetEvent('project-multichar:server:GetCharacters', function(memberId)
    local src = source

    -- Sadece doğrulanmış oyuncular devam edebilir
    if not exports['project-auth']:IsAuthenticated(src) then return end

    print('[multichar] GetCharacters smf_id=' .. tostring(memberId) .. ' type=' .. type(memberId))
    local chars = MySQL.query.await(
        'SELECT id, slot, firstname, lastname, country, appearance, last_played FROM project_characters WHERE smf_id = ? ORDER BY slot ASC',
        { memberId }
    )
    print('[multichar] GetCharacters dönen kayıt sayısı=' .. #(chars or {}))
    for _, c in ipairs(chars or {}) do
        print('  -> slot=' .. tostring(c.slot) .. ' (' .. type(c.slot) .. ') isim=' .. tostring(c.firstname))
    end

    TriggerClientEvent('project-multichar:client:ReceiveCharacters', src, chars or {})
end)

-- ── Karakter oluştur ────────────────────────────────────────────────────────
RegisterNetEvent('project-multichar:server:CreateCharacter', function(memberId, slot, charData)
    local src = source
    if not exports['project-auth']:IsAuthenticated(src) then return end

    print('[multichar] CreateCharacter smf_id=' .. tostring(memberId) .. ' type=' .. type(memberId) .. ' slot=' .. tostring(slot) .. ' slottype=' .. type(slot))

    -- Slot dolu mu?
    local existing = MySQL.scalar.await(
        'SELECT id FROM project_characters WHERE smf_id = ? AND slot = ?',
        { memberId, slot }
    )
    if existing then
        TriggerClientEvent('project-multichar:client:CreateError', src, 'Bu slot zaten dolu')
        return
    end

    -- Slot sayısı 3'ü geçmesin
    local count = MySQL.scalar.await(
        'SELECT COUNT(*) FROM project_characters WHERE smf_id = ?',
        { memberId }
    )
    if (count or 0) >= 3 then
        TriggerClientEvent('project-multichar:client:CreateError', src, 'Maksimum 3 karakter hakkın var')
        return
    end

    local citizenId = uniqueCitizenId()
    local license   = GetPlayerIdentifierByType(src, 'license')
                   or GetPlayerIdentifierByType(src, 'fivem')
                   or GetPlayerIdentifierByType(src, 'steam')
                   or ('forum:' .. memberId)

    -- QBCore players tablosuna ekle
    local charInfo = json.encode({
        firstname   = charData.firstname,
        lastname    = charData.lastname,
        nationality = charData.country,
        phone       = '',
        account     = '',
        backstory   = '',
    })

    local money = json.encode({ cash = 500, bank = 2000, crypto = 0 })
    local job   = json.encode({ name = 'unemployed', label = 'İşsiz', grade = { name = 'Freelancer', level = 0 }, payment = 10, type = '' })
    local gang  = json.encode({ name = 'none', label = 'Yok', grade = { name = 'Yok', level = 0 }, payment = 0, type = '' })
    local pos   = json.encode({ x = -258.211, y = -972.523, z = 31.222, w = 0.0 })
    local meta  = json.encode({
        hunger = 100, thirst = 100, stress = 0, armor = 0,
        isdead = false, inlaststand = false, injail = 0, jailtimer = 0,
        licences = { driver = true, business = false, weapon = false },
        bloodtype = 'A+', fingerprint = citizenId:sub(1,4),
        callsign = 'NON', night_vision = false,
    })

    local ok, err = pcall(function()
        MySQL.insert.await(
            'INSERT INTO players (citizenid, license, name, money, charinfo, job, gang, position, metadata) VALUES (?,?,?,?,?,?,?,?,?)',
            { citizenId, license, charData.firstname .. ' ' .. charData.lastname, money, charInfo, job, gang, pos, meta }
        )
        MySQL.insert.await(
            'INSERT INTO project_characters (smf_id, slot, firstname, lastname, country, appearance, citizenid) VALUES (?,?,?,?,?,?,?)',
            { memberId, slot, charData.firstname, charData.lastname, charData.country, json.encode(charData.appearance or {}), citizenId }
        )
    end)

    if not ok then
        print('[project-multichar] CreateCharacter SQL hatası: ' .. tostring(err))
        TriggerClientEvent('project-multichar:client:CreateError', src, 'Karakter oluşturulamadı, konsolu kontrol et')
        return
    end

    -- x_clothing'in KENDİ tablosuna (character_clothing_current) da seçilen
    -- kombin yazılır — LOGIN'DEN ÖNCE, burada. Aksi halde x_clothing bu
    -- citizenid için hiç satır bulamayıp birkaç yüz ms sonra (QBCore:Server:
    -- PlayerLoaded / requestCurrentClothing) kendi sabit varsayılan kombinini
    -- oluşturup az önce seçilen kıyafeti eziyordu (karakter oluşturunca
    -- farklı kıyafetle spawn olma bug'ının kökü). Şemalar farklı (bu ekran
    -- ham GTA component/prop index'i kullanıyor, x_clothing named-slot) —
    -- çeviri x_clothing tarafında (ComponentIdToSlot/PropIdToSlot) yapılıyor.
    local appearance = charData.appearance or {}
    pcall(function()
        exports['x_clothing']:SaveCharacterClothingFromRawIndices(
            citizenId, appearance.components, appearance.props,
            { source = 'default', reason = 'character_created' }
        )
    end)

    TriggerClientEvent('project-multichar:client:CharacterCreated', src, slot, citizenId)
end)

-- ── Karakter sil ────────────────────────────────────────────────────────────
RegisterNetEvent('project-multichar:server:DeleteCharacter', function(memberId, slot)
    local src = source
    if not exports['project-auth']:IsAuthenticated(src) then return end

    local row = MySQL.single.await(
        'SELECT citizenid FROM project_characters WHERE smf_id = ? AND slot = ?',
        { memberId, slot }
    )
    if not row then return end

    MySQL.query.await('DELETE FROM players WHERE citizenid = ?', { row.citizenid })
    MySQL.query.await('DELETE FROM project_characters WHERE smf_id = ? AND slot = ?', { memberId, slot })

    TriggerClientEvent('project-multichar:client:CharacterDeleted', src, slot)
end)

-- ── Karakter seç / oyuna gir ─────────────────────────────────────────────────
RegisterNetEvent('project-multichar:server:SelectCharacter', function(memberId, slot)
    local src = source
    if not exports['project-auth']:IsAuthenticated(src) then return end

    local row = MySQL.single.await(
        'SELECT * FROM project_characters WHERE smf_id = ? AND slot = ?',
        { memberId, slot }
    )
    if not row then
        print('[project-multichar] SelectCharacter: karakter bulunamadı smf_id=' .. tostring(memberId) .. ' slot=' .. tostring(slot))
        return
    end

    -- Last played güncelle
    MySQL.query.await(
        'UPDATE project_characters SET last_played = NOW() WHERE id = ?',
        { row.id }
    )

    -- players tablosundan veriyi çek
    local playerRow = MySQL.single.await(
        'SELECT * FROM players WHERE citizenid = ?',
        { row.citizenid }
    )
    if not playerRow then
        print('[project-multichar] SelectCharacter: players tablosunda bulunamadı citizenid=' .. tostring(row.citizenid))
        TriggerClientEvent('project-multichar:client:CreateError', src, 'Oyuncu verisi bulunamadı')
        return
    end

    -- JSON string alanlarını Lua table'a çevir
    local ok, decodeErr = pcall(function()
        playerRow.money    = json.decode(playerRow.money    or '{}') or {}
        playerRow.job      = playerRow.job      and json.decode(playerRow.job)      or nil
        playerRow.gang     = playerRow.gang      and json.decode(playerRow.gang)     or nil
        playerRow.position = json.decode(playerRow.position or '{}') or {}
        playerRow.metadata = json.decode(playerRow.metadata or '{}') or {}
        playerRow.charinfo = playerRow.charinfo and json.decode(playerRow.charinfo) or {}
    end)
    if not ok then
        print('[project-multichar] SelectCharacter JSON decode hatası: ' .. tostring(decodeErr))
        TriggerClientEvent('project-multichar:client:CreateError', src, 'Veri okuma hatası: ' .. tostring(decodeErr))
        return
    end

    -- QBCore login — citizenid=nil → newData path (license check yok)
    local loginOk, loginErr = pcall(function()
        QBCore.Player.Login(src, nil, playerRow)
    end)
    if not loginOk then
        print('[project-multichar] QBCore.Player.Login hatası: ' .. tostring(loginErr))
        TriggerClientEvent('project-multichar:client:CreateError', src, 'Login hatası: ' .. tostring(loginErr))
        return
    end

    local appearance = row.appearance and json.decode(row.appearance) or {}
    TriggerClientEvent('project-multichar:client:LoadCharacter', src, appearance, row)

    -- x_animations: karakter yüklendi, favori/keybind/settings cache'e al
    TriggerEvent('x_animations:onCharacterLoad', src)
end)

-- ── Görünüm kaydet (oluşturma sırasında preview update) ──────────────────────
RegisterNetEvent('project-multichar:server:SaveAppearance', function(memberId, slot, appearance)
    local src = source
    if not exports['project-auth']:IsAuthenticated(src) then return end

    MySQL.query.await(
        'UPDATE project_characters SET appearance = ? WHERE smf_id = ? AND slot = ?',
        { json.encode(appearance), memberId, slot }
    )
end)
