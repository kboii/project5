Config = {}

Config.Debug = false

-- ── Yetki ─────────────────────────────────────────────────────────────────────
-- exports['x_core']:HasAdminPermission(source, Config.AdminPermissions, key)
Config.AdminPermissions = {
    bankgive      = 5,
    bankremove    = 5,
    bankset       = 5,
    bankbal       = 3,
    accountnumber = 3,
    atmcreate     = 5,
    atmremove     = 5,
    atmmove       = 5,
    atmlist       = 3,
    branchcreate  = 5,
    branchremove  = 5,
    branchlist    = 3,
}

-- ── ATM / target ──────────────────────────────────────────────────────────────
Config.UseTarget          = true          -- qb-target ile etkileşim (kapatılırsa sadece /atm komutu kalır)
Config.ATMModel            = 'prop_atm_01'
Config.ATMTargetDistance  = 2.5           -- qb-target seçeneğinin göründüğü mesafe
Config.ATMCommandDistance = 3.0           -- /atm komutunun sunucu-taraf mesafe kontrolü
Config.ATMCooldownSeconds = 3             -- /atm ve target action'ı ORTAK cooldown (TryOpenAtm tek giriş noktası)

-- ── İşlem limitleri ───────────────────────────────────────────────────────────
Config.MinTransactionAmount = 1
Config.MaxTransactionAmount = 500000      -- tek deposit/withdraw işleminde üst sınır
Config.MaxTransferAmount    = 100000      -- tek transferde üst sınır
Config.DailyTransferLimit   = 0           -- 0 = sınırsız; >0 ise rolling 24h toplam (bank_transactions'tan hesaplanır)
Config.TransferFeePercent   = 0           -- 0 = komisyon yok. >0 olursa komisyon gönderenden düşülür ve HİÇBİR hesaba yatmaz.
Config.TransferCooldownSeconds  = 5
Config.DepositCooldownSeconds  = 2        -- ÖNCEDEN YOKTU — sadece ATM-açma ve transfer'de cooldown vardı
Config.WithdrawCooldownSeconds = 2        -- ÖNCEDEN YOKTU

-- Para hareketi callback'lerinde (sadece ATM-açılışında değil) mesafenin
-- yeniden doğrulanıp doğrulanmayacağı. Açık (varsayılan) — oturum boyunca
-- ATM'den fiziksel olarak uzaklaşan biri işlem yapamaz.
Config.ReValidateDistancePerAction = true

-- ── Oturum ────────────────────────────────────────────────────────────────────
Config.SessionTimeoutSeconds = 120        -- ATM UI'si açık kalabileceği azami süre (ValidateSession)

-- ── Banka şubeleri ────────────────────────────────────────────────────────────
Config.Branches = {
    UseTarget      = true,   -- qb-target'ın AddCircleZone'u ile etkileşim
    DefaultRadius  = 2.0,
    TargetDistance = 2.5,
}

-- ── Discord webhook (qb-smallresources'un mevcut event'ine bağlanır) ─────────
Config.Discord = {
    Enabled = true,
}
