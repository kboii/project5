Config = {}

Config.Debug = false

-- ── Yetki ─────────────────────────────────────────────────────────────────────
-- exports['x_core']:HasAdminPermission(source, Config.AdminPermissions, key)
Config.AdminPermissions = {
    dlrcreate    = 5,
    dlrdelete    = 5,
    dlrstatus    = 5,
    dlrname      = 5,
    dlrtype      = 5,
    dlrpoint     = 5,
    dlrblip      = 5,
    dlrpayment   = 5,
    dlrbusiness  = 5,
    dlraddveh    = 5,
    dlrimport    = 5,
    dlrremoveveh = 5,
    dlrprice     = 5,
    dlrstock     = 5,
    dlrvehactive = 5,
    dlrcatalog   = 3,
    dlrlist      = 3,
    dlrinfo      = 3,
    dlrlogs      = 3,
}

-- ── Galeri tipleri ────────────────────────────────────────────────────────────
-- Sadece sınıflandırma + varsayılan blip verisi. Type'a özel davranış YOK
-- (future-ready). Tanınmayan tip 'custom' varsayılanına düşer.
Config.Types = {
    economy    = { label = 'Ekonomi Galerisi',   blipSprite = 523, blipColor = 3  },
    luxury     = { label = 'Lüks Galeri',        blipSprite = 523, blipColor = 5  },
    motorcycle = { label = 'Motosiklet Bayisi',  blipSprite = 522, blipColor = 1  },
    commercial = { label = 'Ticari Araçlar',     blipSprite = 477, blipColor = 21 },
    emergency  = { label = 'Kamu Araçları',      blipSprite = 526, blipColor = 29 }, -- future-ready
    boats      = { label = 'Tekne Bayisi',       blipSprite = 410, blipColor = 3  }, -- future-ready
    custom     = { label = 'Galeri',             blipSprite = 523, blipColor = 0  },
}

-- ── Noktalar / etkileşim (x_business ile aynı çift katman) ───────────────────
Config.Points = {
    DefaultRadius     = 1.5,
    TargetDistance    = 2.0,
    MaxActionDistance = 5.0,   -- server-side mesafe doğrulaması (interaction noktasına)
    -- Panel açıkken her satın almada mesafenin yeniden doğrulanması.
    ReValidateDistancePerAction = true,

    UseMarkers         = true,
    UseTarget          = true,
    MarkerDrawDistance = 20.0,
    LabelDrawDistance  = 15.0,
}

-- ── Renk paleti ───────────────────────────────────────────────────────────────
-- Showroom'daki renk seçici bu sabit listeden okur; satın alma isteğinde
-- gelen renk SUNUCUDA bu listeye karşı doğrulanır (client keyfi GTA renk
-- index'i gönderemez). gtaIndex değerleri GTA'nın ~160'lık resmi renk
-- enum'undan yaygın/iyi bilinen birkaçı — tam eşleşmiyorsa (GTA'nın tam
-- listesi offline doğrulanamadı) buradan kolayca düzeltilebilir.
Config.Colors = {
    { id = 'black',  label = 'Siyah',   hex = '#0b0b0d', gtaIndex = 0   },
    { id = 'white',  label = 'Beyaz',   hex = '#e6e6e6', gtaIndex = 111 },
    { id = 'silver', label = 'Gümüş',   hex = '#9a9a9a', gtaIndex = 3   },
    { id = 'red',    label = 'Kırmızı', hex = '#b91c1c', gtaIndex = 27  },
    { id = 'navy',   label = 'Lacivert',hex = '#1c2b4a', gtaIndex = 38  },
    { id = 'blue',   label = 'Mavi',    hex = '#1d5fa8', gtaIndex = 64  },
    { id = 'green',  label = 'Yeşil',   hex = '#1f5c3a', gtaIndex = 83  },
    { id = 'yellow', label = 'Sarı',    hex = '#d4b106', gtaIndex = 88  },
    { id = 'orange', label = 'Turuncu', hex = '#d2691e', gtaIndex = 98  },
    { id = 'purple', label = 'Mor',     hex = '#5b2c8a', gtaIndex = 145 },
}

-- ── Satın alma ────────────────────────────────────────────────────────────────
Config.SessionTimeoutSeconds  = 300   -- galeri paneli açık kalabileceği süre (araç seçmek zaman alır)
Config.PurchaseCooldownSeconds = 3    -- iki satın alma arası bekleme (busy-latch'e ek katman)
Config.MinPrice = 1
Config.MaxPrice = 50000000            -- katalog fiyatı üst sınırı (admin yanlışlıkla saçma değer girmesin)

-- ── Önizleme ──────────────────────────────────────────────────────────────────
Config.Preview = {
    Enabled          = true,
    CooldownSeconds  = 1.5,   -- iki önizleme isteği arası (spam koruması)
}

-- ── Test sürüşü (FUTURE-READY — bu aşamada davranış YOK) ─────────────────────
Config.TestDrive = {
    Enabled         = false,
    DurationSeconds = 120,
    Deposit         = 0,
}

-- ── Güvenlik / loglama ────────────────────────────────────────────────────────
Config.SuspiciousLogCooldownSeconds = 30
Config.Discord = {
    Enabled = true,
}
