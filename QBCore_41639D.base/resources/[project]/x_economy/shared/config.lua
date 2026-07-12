Config = {}

-- Tick / intervals
Config.ActiveTickIntervalSeconds = 60
Config.AfkTimeoutMinutes         = 10
Config.AfkPositionThreshold      = 2.0  -- artik gercekten kullaniliyor (bkz. main.lua aktif-tick donguesu)
Config.AfkMaxStillTicks          = 3    -- bu kadar ust uste hareketsiz tick sonra o tick payday/EXP'ye sayilmaz
Config.DbSaveIntervalMinutes     = 5

-- Payday
Config.PaydayIntervalMinutes = 60
Config.BasePaydayAmount      = 250

-- Level / EXP
-- Level N -> N+1 icin: 500 + (N-1)*250 + (N-1)^2 * 25
-- Level 1->2: 500   2->3: 775   3->4: 1100   5->6: 1850 ...
Config.MaxLevel                 = 100
Config.ExpPerActiveMinute       = 2
Config.LevelPaydayBonusPerLevel = 10
Config.MaxLevelPaydayBonus      = 500

-- Welfare
Config.Welfare = {
    Enabled                      = true,
    Amount                       = 350,
    MaxLevel                     = 10,
    RequireNoJob                 = true,
    RequireNoFactionSalary       = true,
    RequireLowBankBalance        = true,
    MaxBankBalance               = 5000,
    MaxCashBalance               = 1500,
    DailyAccountLimit            = 2500,
    DailyAccountClaimLimit       = 6,
    NewCharacterBoostEnabled     = true,
    NewCharacterMaxPlaytimeHours = 10,
    NewCharacterBonusAmount      = 150,
}

-- İş/maaş
-- QBCore'un unemployed job'u bile grades['0'].payment = 10 taşıdığı için
-- "gerçek işi var mı" kontrolü job adının bu değere eşit OLMAMASINA bakar
-- (bkz. bridge.lua'daki GetJobName/HasJob, payday.lua'daki karşılıklı dışlama).
Config.UnemployedJobName = 'unemployed'

-- Hesap numarası (IBAN benzeri)
Config.AccountNumber = {
    ServerCode = '01',  -- 'TR' + ServerCode + 12 haneli sifir-dolgulu id -> TR01000000000042
}

-- Merkezi ledger / işlem limitleri
Config.Ledger = {
    MaxSingleTransactionAmount = 500000,   -- tek Add/RemoveMoney çağrısında üst sınır (bank için geçerli)
    MaxTransferAmount          = 100000,
}

-- Fiziksel "nakit" eşya (x_inventory'deki money_cash item'ı) — cash artık
-- sanal bir ledger sayısı DEĞİL, bu eşyanın envanterdeki GERÇEK adedidir
-- (bkz. x_economy/server/money.lua). "Banka" (bank) dokunulmadı, o hâlâ
-- sanal ledger.
Config.CashItemName = 'money_cash'

-- x_inventory'nin tek çağrıda kabul ettiği üst sınır (Config.Settings.maxAmountPerOp,
-- x_inventory/shared/config.lua) 100000 — cash işlemleri Config.Ledger.MaxSingleTransactionAmount'ın
-- (500000, bank için) ÜSTÜNE asla çıkmamalı, yoksa x_economy kendi doğrulamasından
-- geçip x_inventory'de sessizce reddediliyor. Cash-tipi Money.AddMoney/RemoveMoney
-- çağrılarında varsayılan maxCap olarak bu kullanılır.
Config.CashMaxSingleTransactionAmount = 100000

-- Discord webhook (qb-smallresources'un mevcut qb-log:server:CreateLog event'ine bağlanır,
-- yeni HTTP kodu YAZILMAZ). 'playermoney'/'banking'/'anticheat' kategorileri
-- qb-smallresources/server/logs.lua'da zaten tanımlı (URL'leri sunucu sahibi doldurmalı).
Config.Discord = {
    Enabled                = true,
    LargeTransferThreshold = 50000,  -- bu ve üstü transferler 'banking' kanalına düşer
}

-- Logging
Config.UseExternalLogs = false

-- NOT: license fallback listesi artık x_core/shared/config.lua'daki
-- Config.AdminLicenses (dict format) üzerinden tek bir yerden yönetiliyor.

Config.AdminPermissions = {
    setlevel      = 5,
    givexp        = 4,
    takexp        = 4,
    setxp         = 5,
    forcepayday   = 4,
    moneyinfo     = 3,
    setbank       = 5,
    givebank      = 5,
    takebank      = 5,
    setcash       = 5,
    givecash      = 5,
    takecash      = 5,
    welfareinfo   = 3,
    resetwelfare  = 5,
    accountnumber = 3,
}

-- Yeni karakter baslangic bakiyesi
Config.StartingCash = 500
Config.StartingBank = 0
