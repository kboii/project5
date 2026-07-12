-- x_economy - Main server logic

PlayerState = {}
local bySource = {}
local byCharId = {}

function PlayerState.Get(source)
    return bySource[tonumber(source)]
end

function PlayerState.GetByCharId(charId)
    return byCharId[tostring(charId)]
end

function PlayerState.Set(source, state)
    source = tonumber(source)
    bySource[source]                 = state
    byCharId[tostring(state.charId)] = state
end

function PlayerState.Remove(source)
    source = tonumber(source)
    local st = bySource[source]
    if st then byCharId[tostring(st.charId)] = nil end
    bySource[source] = nil
end

function PlayerState.All()
    return bySource
end

-- Economy helpers
Economy = {}

local function markEconDirty(state)
    state.economyDirty = true
end

-- Yalnız BANKA döner — cash artık burada değil, bkz. money.lua'nın cash
-- dalının x_inventory'ye (money_cash eşyası) yönlendirdiği ayrı yol.
function Economy.GetBalance(charId)
    local st = PlayerState.GetByCharId(charId)
    if st then return { bank = st.bank } end
    local row = MySQL.single.await(
        'SELECT bank FROM character_economy WHERE character_id = ?', { charId }
    )
    return row or { bank = 0 }
end

function Economy.AddBank(charId, amount, reason, adminData)
    amount = math.floor(math.max(0, amount))
    if amount == 0 then return end
    local st = PlayerState.GetByCharId(charId)
    if not st then
        MySQL.update('UPDATE character_economy SET bank = bank + ?, total_earned = total_earned + ? WHERE character_id = ?',
            { amount, amount, charId })
        return
    end
    local before   = st.bank
    st.bank        = st.bank + amount
    st.totalEarned = st.totalEarned + amount
    markEconDirty(st)
    EconLog.BalanceChange({ characterId = charId, license = st.license, name = st.name,
        balanceType = 'bank', amount = amount, before = before, after = st.bank, reason = reason,
        actorLicense = adminData and adminData.license, actorCharId = adminData and adminData.charId, actorName = adminData and adminData.name })
end

function Economy.RemoveBank(charId, amount, reason, adminData)
    amount = math.floor(math.max(0, amount))
    if amount == 0 then return false end
    local st = PlayerState.GetByCharId(charId)
    if not st then return false end
    if st.bank < amount then return false end
    local before  = st.bank
    st.bank       = st.bank - amount
    st.totalSpent = st.totalSpent + amount
    markEconDirty(st)
    EconLog.BalanceChange({ characterId = charId, license = st.license, name = st.name,
        balanceType = 'bank', amount = -amount, before = before, after = st.bank, reason = reason,
        actorLicense = adminData and adminData.license, actorCharId = adminData and adminData.charId, actorName = adminData and adminData.name })
    return true
end

function Economy.SetBank(charId, amount, reason, adminData)
    amount = math.floor(math.max(0, amount))
    local st = PlayerState.GetByCharId(charId)
    if not st then return end
    local before = st.bank
    st.bank = amount
    markEconDirty(st)
    EconLog.BalanceChange({ characterId = charId, license = st.license, name = st.name,
        balanceType = 'bank_set', amount = amount, before = before, after = amount, reason = reason,
        actorLicense = adminData and adminData.license, actorCharId = adminData and adminData.charId, actorName = adminData and adminData.name })
end

-- Cash artık PlayerState'te ayrı bir alan (st.cash) değil — money_cash eşyasının
-- envanterdeki adedi GERÇEK bakiyedir (bkz. money.lua, x_inventory'ye yönlenir).
-- Bu fonksiyon SADECE toplam kazanç/harcama istatistiğini (totalEarned/totalSpent)
-- ve eski EconLog.BalanceChange denetim logunu sürdürür — Economy'nin kendisi
-- x_inventory'ye hiç dokunmaz, before/after ÇAĞIRANDAN (money.lua, zaten kendi
-- Ledger.Record'u için hesaplıyor) parametre olarak gelir.
function Economy.TrackCashStat(charId, delta, isEarned, before, after, reason, adminData)
    delta = math.floor(math.max(0, delta))
    if delta == 0 then return end
    local st = PlayerState.GetByCharId(charId)
    if not st then
        local col = isEarned and 'total_earned' or 'total_spent'
        MySQL.update(('UPDATE character_economy SET %s = %s + ? WHERE character_id = ?'):format(col, col),
            { delta, charId })
        return
    end
    if isEarned then st.totalEarned = st.totalEarned + delta
    else             st.totalSpent  = st.totalSpent  + delta end
    markEconDirty(st)
    EconLog.BalanceChange({ characterId = charId, license = st.license, name = st.name,
        balanceType = 'cash', amount = isEarned and delta or -delta, before = before, after = after, reason = reason,
        actorLicense = adminData and adminData.license, actorCharId = adminData and adminData.charId, actorName = adminData and adminData.name })
end

-- DB save / load
local function saveState(state, useAwait)
    if state.progressionDirty then
        local fn = useAwait and MySQL.update.await or MySQL.update
        fn([[UPDATE character_progression SET
              level = ?, experience = ?, total_playtime_minutes = ?,
              active_playtime_minutes = ?, payday_minutes = ?, updated_at = NOW()
            WHERE character_id = ?]],
          { state.level, state.experience, state.totalPlaytime,
            state.activePlaytime, state.paydayMinutes, state.charId })
        state.progressionDirty = false
    end
    if state.economyDirty then
        -- 'cash' kolonu artık burada YAZILMIYOR (cash = money_cash eşya adedi,
        -- x_inventory'nin kendi DB'sinde tutuluyor) — yalnız bank + istatistik.
        local fn = useAwait and MySQL.update.await or MySQL.update
        fn([[UPDATE character_economy SET
              bank = ?, total_earned = ?, total_spent = ?, updated_at = NOW()
            WHERE character_id = ?]],
          { state.bank, state.totalEarned, state.totalSpent, state.charId })
        state.economyDirty = false
    end
end

local function loadPlayerData(source, charId, license, name)
    local eRow = MySQL.single.await('SELECT * FROM character_economy WHERE character_id = ?', { charId })
    if not eRow then
        MySQL.insert.await('INSERT IGNORE INTO character_economy (character_id, cash, bank) VALUES (?,?,?)',
            { charId, Config.StartingCash, Config.StartingBank })
        eRow = { cash = Config.StartingCash, bank = Config.StartingBank, total_earned = 0, total_spent = 0 }
    end
    local pRow = MySQL.single.await('SELECT * FROM character_progression WHERE character_id = ?', { charId })
    if not pRow then
        MySQL.insert.await('INSERT IGNORE INTO character_progression (character_id) VALUES (?)', { charId })
        pRow = { level = 1, experience = 0, total_playtime_minutes = 0, active_playtime_minutes = 0, payday_minutes = 0 }
    end

    -- Hesap no: QBCore:Server:PlayerLoaded hem yeni hem mevcut karakterde aynı
    -- şekilde ateşlendiği için (ayrı bir "yeni karakter" event'i yok),
    -- EnsureAccountNumber HER login'de çağrılır — doğası gereği idempotent.
    local accountNumber = Accounts.EnsureAccountNumber(charId)

    local ped          = GetPlayerPed(source)
    local initialCoords = ped and ped ~= 0 and GetEntityCoords(ped) or vector3(0, 0, 0)

    local state = {
        source              = source,
        charId              = charId,
        license             = license,
        name                = name,
        accountNumber       = accountNumber,
        -- 'cash' KASITLI OLARAK burada YOK — cash artık money_cash eşya adedi
        -- (bkz. money.lua). character_economy.cash kolonu hâlâ INSERT'te
        -- Config.StartingCash ile tohumlanıyor (yukarıda, değişmedi) — sürekli
        -- migrasyon sweep'i (bkz. dosyanın altı) bunu otomatik eşyaya çevirir.
        bank                = tonumber(eRow.bank)         or Config.StartingBank,
        totalEarned         = tonumber(eRow.total_earned) or 0,
        totalSpent          = tonumber(eRow.total_spent)  or 0,
        level               = tonumber(pRow.level)        or 1,
        experience          = tonumber(pRow.experience)   or 0,
        totalPlaytime       = tonumber(pRow.total_playtime_minutes)  or 0,
        activePlaytime      = tonumber(pRow.active_playtime_minutes) or 0,
        paydayMinutes       = tonumber(pRow.payday_minutes) or 0,
        lastPaydayAt        = nil,
        lastAfkCheckCoords  = initialCoords,
        afkStrikeCount      = 0,
        progressionDirty    = false,
        economyDirty        = false,
    }
    PlayerState.Set(source, state)
end

-- Active tick — AFK sertleştirme: sadece bağlı olmak (GetPlayerPing >= 0)
-- yeterli sayılmıyor, server-side pozisyon deltası da kontrol ediliyor
-- (client'a güvenilmez, GetEntityCoords sunucudan alınır). Config.AfkPositionThreshold
-- daha önce tanımlıydı ama HİÇ kullanılmıyordu — bu döngü onu gerçek hale getiriyor.
CreateThread(function()
    local tickMs = Config.ActiveTickIntervalSeconds * 1000
    while true do
        Wait(tickMs)
        for src, state in pairs(PlayerState.All()) do
            if GetPlayerPing(src) >= 0 then
                state.totalPlaytime = state.totalPlaytime + 1

                local ped    = GetPlayerPed(src)
                local coords = (ped and ped ~= 0) and GetEntityCoords(ped) or state.lastAfkCheckCoords
                local moved  = #(coords - state.lastAfkCheckCoords) >= Config.AfkPositionThreshold
                state.lastAfkCheckCoords = coords

                if moved then
                    state.afkStrikeCount = 0
                    state.activePlaytime   = state.activePlaytime + 1
                    state.paydayMinutes    = state.paydayMinutes + 1
                    state.progressionDirty = true
                    Exp.Add(state.charId, Config.ExpPerActiveMinute, 'active_playtime')
                else
                    state.afkStrikeCount = state.afkStrikeCount + 1
                    if state.afkStrikeCount <= Config.AfkMaxStillTicks then
                        -- İlk birkaç hareketsiz tick yine de aktif sayılır (RP sahnesi/
                        -- diyalog gibi meşru duruşları anında cezalandırmamak için).
                        state.activePlaytime   = state.activePlaytime + 1
                        state.paydayMinutes    = state.paydayMinutes + 1
                        state.progressionDirty = true
                        Exp.Add(state.charId, Config.ExpPerActiveMinute, 'active_playtime')
                    end
                end

                if state.paydayMinutes >= Config.PaydayIntervalMinutes then
                    local s = src
                    CreateThread(function() Payday.Process(s) end)
                end
            end
        end
    end
end)

-- DB save loop — oyunculari 10 dilime boler, her dilimi ayri tick'te kaydeder.
-- Toplam flush suresi Config.DbSaveIntervalMinutes olarak korunur,
-- ama 300 sorgu tek anda degil kademeli ateşlenir.
-- Veri kaybi yok: playerDropped ve onResourceStop'ta aninda await ile kayit yapilir.
CreateThread(function()
    local slotCount  = 10
    local slotWaitMs = math.floor(Config.DbSaveIntervalMinutes * 60000 / slotCount)
    local tick       = 0
    while true do
        Wait(slotWaitMs)
        tick = (tick % slotCount) + 1
        for src, state in pairs(PlayerState.All()) do
            if (tonumber(src) % slotCount) + 1 == tick then
                saveState(state, false)
            end
        end
    end
end)

-- QBCore entegrasyonu
AddEventHandler('QBCore:Server:PlayerLoaded', function(player)
    local src     = player.PlayerData.source
    local charId  = player.PlayerData.citizenid
    local license = Bridge.GetPlayerLicense(src)
    local name    = Bridge.GetCharacterName(src)
    if charId and license then
        CreateThread(function()
            loadPlayerData(src, charId, license, name)
        end)
    end
end)

AddEventHandler('playerDropped', function()
    local src   = source
    local state = PlayerState.Get(src)
    if state then
        saveState(state, true)
        PlayerState.Remove(src)
    end
end)

AddEventHandler('onResourceStop', function(res)
    if res ~= GetCurrentResourceName() then return end
    for _, state in pairs(PlayerState.All()) do
        saveState(state, true)
    end
end)

-- ── Nakit migrasyon/tohumlama sweep'i ────────────────────────────────────────
-- character_economy.cash kolonu artık SADECE geçici bir "henüz eşyaya
-- çevrilmemiş bakiye" havuzu — yeni karakter INSERT'i hâlâ Config.StartingCash
-- yazıyor (bkz. loadPlayerData, DEĞİŞMEDİ), eski karakterlerin geçmiş
-- bakiyeleri de burada duruyor. Bu döngü periyodik olarak cash>0 satırları
-- tarayıp money_cash eşyasına çevirir, TAM başarılıysa kolonu sıfırlar.
-- Boot'ta TEK SEFERLİK değil SÜREKLİ çalışır çünkü x_inventory'nin karakter
-- envanteri client round-trip'iyle GECİKMELİ oluşuyor (server-side
-- PlayerLoaded anında henüz hazır olmayabilir) — 'no_inventory'/kısmi
-- sonuçlar bir sonraki taramada tekrar denenir. Doğal olarak idempotent
-- (satır sıfırlanınca bir daha hiç eşleşmez), kalıcı olarak açık bırakılabilir.
CreateThread(function()
    while true do
        Wait(5000)
        local queryOk, rows = pcall(function()
            return MySQL.query.await('SELECT character_id, cash FROM character_economy WHERE cash > 0', {})
        end)
        if queryOk and rows then
            for _, row in ipairs(rows) do
                local charId = row.character_id
                local amount = tonumber(row.cash) or 0
                if amount > 0 then
                    local pOk, invOk, _, added = pcall(function()
                        return exports.x_inventory:AddItem('character', charId, Config.CashItemName, amount)
                    end)
                    if pOk and invOk then
                        MySQL.update('UPDATE character_economy SET cash = 0 WHERE character_id = ?', { charId })
                    elseif pOk and added and added > 0 then
                        -- Kısmi eklendi (envanter kısmen doldu) — kalanı kolonda
                        -- bırak, sonraki taramada tekrar denenir.
                        MySQL.update('UPDATE character_economy SET cash = cash - ? WHERE character_id = ?', { added, charId })
                    end
                    -- Aksi halde ('no_inventory'/'no_space'/pcall hatası): kolon
                    -- olduğu gibi kalır, bir sonraki taramada tekrar denenir.
                end
            end
        end
    end
end)

-- Exports
exports('GetCharacterLevel', function(charId)
    local st = PlayerState.GetByCharId(charId)
    return st and st.level or nil
end)

exports('GetCharacterExperience', function(charId)
    local st = PlayerState.GetByCharId(charId)
    return st and st.experience or nil
end)

exports('AddExperience', function(charId, amount, reason)
    Exp.Add(charId, amount, reason or 'external')
end)

exports('RemoveExperience', function(charId, amount)
    Exp.Remove(charId, amount, nil)
end)

exports('SetLevel', function(charId, level)
    level = math.max(1, math.min(Config.MaxLevel, math.floor(tonumber(level) or 1)))
    local st = PlayerState.GetByCharId(charId)
    if not st then return false end
    local old = st.level
    st.level  = level
    st.experience = 0
    st.progressionDirty = true
    EconLog.AdminAction({ action = 'set_level', targetCharId = charId, amount = level,
        details = { oldLevel = old, newLevel = level } })
    return true
end)

exports('GetPlaytimeMinutes', function(charId)
    local st = PlayerState.GetByCharId(charId)
    return st and st.totalPlaytime or nil
end)

exports('GetActivePlaytimeMinutes', function(charId)
    local st = PlayerState.GetByCharId(charId)
    return st and st.activePlaytime or nil
end)

exports('GetPaydayProgress', function(src)
    return Payday.GetProgress(src)
end)

exports('ForcePayday', function(src)
    local st = PlayerState.Get(src)
    if not st then return false end
    CreateThread(function() Payday.Process(src) end)
    return true
end)

exports('IsEligibleForWelfare', function(src)
    local st = PlayerState.Get(src)
    if not st then return false end
    local ok, _ = Welfare.CheckEligibility(src, st)
    return ok
end)

exports('GetWelfareStatus', function(src)
    return Welfare.GetStatus(src)
end)

-- ── Eski 6 export — imza AYNI, x_core/x_barber/x_clothing hiç etkilenmez ────
-- Artık ham Economy.*'ı değil, ledger-farkında Money.*'ı çağırıyorlar.
exports('GetBankBalance', function(charId)
    return Money.GetBalance(charId, 'bank')
end)

exports('GetCash', function(charId)
    return Money.GetBalance(charId, 'cash')
end)

exports('AddBankMoney', function(charId, amount, reason)
    return Money.AddMoney(charId, 'bank', amount, reason or 'external', {})
end)

exports('RemoveBankMoney', function(charId, amount, reason)
    return Money.RemoveMoney(charId, 'bank', amount, reason or 'external', {})
end)

exports('AddCash', function(charId, amount, reason)
    return Money.AddMoney(charId, 'cash', amount, reason or 'external', {})
end)

exports('RemoveCash', function(charId, amount, reason)
    return Money.RemoveMoney(charId, 'cash', amount, reason or 'external', {})
end)

-- ── Yeni merkezi API — ileride diğer sistemlerin (market, galeri, benzinlik,
-- fatura, ceza, vergi, kira, işletme, illegal satış) kullanacağı asıl yüzey ──
exports('GetBalance', function(characterId, accountType)
    return Money.GetBalance(characterId, accountType)
end)

exports('HasMoney', function(characterId, accountType, amount)
    return Money.HasMoney(characterId, accountType, amount)
end)

exports('AddMoney', function(characterId, accountType, amount, reason, metadata)
    return Money.AddMoney(characterId, accountType, amount, reason, metadata)
end)

exports('RemoveMoney', function(characterId, accountType, amount, reason, metadata)
    return Money.RemoveMoney(characterId, accountType, amount, reason, metadata)
end)

exports('TransferMoney', function(fromCharId, toCharId, fromAccountType, toAccountType, amount, reason, metadata)
    return Money.TransferMoney(fromCharId, toCharId, fromAccountType, toAccountType, amount, reason, metadata)
end)

exports('GetTransactionHistory', function(characterId, filters)
    return Money.GetTransactionHistory(characterId, filters)
end)

exports('GetRolling24hTransferTotal', function(characterId)
    return Ledger.GetRolling24hTransferTotal(characterId)
end)