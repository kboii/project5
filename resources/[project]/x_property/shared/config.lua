Config = {}

Config.Debug = false

-- ── Yetki ─────────────────────────────────────────────────────────────────────
-- exports['x_core']:HasAdminPermission(source, Config.AdminPermissions, key)
Config.AdminPermissions = {
    propcreate      = 5,
    propdelete      = 5,
    propstatus      = 5,
    propname        = 5,
    propaddress     = 5,
    proptype        = 5,
    propowner       = 5,
    propprice       = 5,
    propforsale     = 5,
    proppoint       = 5,
    propinterior    = 5,
    propblip        = 5,
    proppublic      = 5,
    proplock        = 5,
    propresidentadd = 5,
    propresidentdel = 5,
    propresidents   = 3,
    propinfo        = 3,
    proplist        = 3,
    proplogs        = 3,
}

-- ── Property tipleri ──────────────────────────────────────────────────────────
-- Sadece sınıflandırma + varsayılan blip verisi (oluşturma anında). İleride
-- modüller bu type üzerinden bağlanacak — bu aşamada type'a özel davranış YOK.
-- Tanınmayan tip 'custom' varsayılanına düşer, crash olmaz.
Config.Types = {
    apartment        = { label = 'Apartman Dairesi', blipSprite = 475, blipColor = 3  },
    house            = { label = 'Müstakil Ev',      blipSprite = 40,  blipColor = 0  },
    villa            = { label = 'Villa',            blipSprite = 417, blipColor = 5  },
    motel_room       = { label = 'Motel Odası',      blipSprite = 475, blipColor = 21 },
    penthouse        = { label = 'Çatı Katı',        blipSprite = 417, blipColor = 46 },
    office_residence = { label = 'Ofis Rezidans',    blipSprite = 475, blipColor = 4  },
    warehouse_living = { label = 'Depo Yaşam Alanı', blipSprite = 473, blipColor = 0  },
    custom           = { label = 'Mülk',             blipSprite = 40,  blipColor = 0  },
}

-- ── Roller ve yetkiler ────────────────────────────────────────────────────────
-- Owner, property_residents tablosunda TUTULMAZ (properties.owner_char_id tek
-- gerçek kaynak) — owner her permission'a örtük sahiptir.
--
-- Permission kataloğu (F = future-ready; stash/wardrobe/furniture/garage
-- modülleri gelince bu anahtarlar kullanılacak, şimdilik davranışsız):
--   enter_property, lock_unlock, manage_residents,
--   access_stash(F), access_wardrobe(F), place_furniture(F),
--   remove_furniture(F), access_garage(F)
Config.Roles = {
    co_owner = {
        enter_property   = true,
        lock_unlock      = true,
        manage_residents = true,
        access_stash     = true,
        access_wardrobe  = true,
        place_furniture  = true,
        remove_furniture = true,
        access_garage    = true,
    },
    resident = {
        enter_property  = true,
        lock_unlock     = true,
        access_stash    = true,
        access_wardrobe = true,
        access_garage   = true,
    },
    guest = {
        enter_property = true,
    },
}

-- Rol hiyerarşisi: aktör yalnızca kendi rank'inin ALTINDAKİ rolleri yönetebilir.
Config.RoleRanks = {
    owner    = 100,
    co_owner = 75,
    resident = 25,
    guest    = 5,
}

-- Panelden atanabilir roller (owner atanamaz — owner satın alma veya admin ile).
Config.AssignableRoles = { 'co_owner', 'resident', 'guest' }

-- Bir karakterin sahip olabileceği azami mülk (satın almada kontrol edilir;
-- admin /propowner ataması muaf — sadece uyarı verir).
Config.MaxPropertiesPerCharacter = 3

-- ── Noktalar / etkileşim ──────────────────────────────────────────────────────
Config.Points = {
    DefaultRadius     = 1.5,
    TargetDistance    = 2.0,
    MaxActionDistance = 3.0,   -- server-side mesafe doğrulaması (nokta merkezine)
    ReValidateDistancePerAction = true,

    UseMarkers         = true,
    UseTarget          = true,
    MarkerDrawDistance = 20.0,
    LabelDrawDistance  = 15.0,
}

-- ── Giriş/çıkış ───────────────────────────────────────────────────────────────
Config.Entry = {
    BlockWhenInactive  = true,   -- inactive mülke giriş engellenir
    BlockWhenSuspended = true,   -- suspended mülke giriş engellenir
    LogEntryExit       = true,
    EntryLogCooldownSeconds = 300,
    EnterCooldownSeconds    = 1.5,  -- E spam koruması (giriş latch'ine ek)
}

-- ── Instancing (routing bucket) ───────────────────────────────────────────────
-- bucket = BucketBase + propertyId. 50000+ tabanı x_vehicle'ın küçük dimension
-- değerleriyle çakışmaz (keşifle doğrulandı: projede başka bucket yazarı yok).
-- Watchdog "bucket >= BucketBase ama içeride görünmüyor" durumlarını sıfırlar.
Config.Bucket = {
    Base = 50000,
    -- Shell auto-anchor: entrance'ın altına, ama her koşulda deniz tabanı /
    -- metro tüneli çarpışmalarının ALTINDA kalacak derinliğe iner.
    ShellAnchorDrop  = 60.0,   -- entrance.z - Drop
    ShellAnchorMaxZ  = -50.0,  -- anchor z asla bundan yüksek olamaz
    -- Interior içi doğrulama yarıçapı (çıkış/watchdog "anchor yakınında mı"):
    InteriorRadius = 60.0,
    WatchdogIntervalSeconds = 15,
}

-- ── Satın alma ────────────────────────────────────────────────────────────────
Config.SessionTimeoutSeconds   = 120
Config.PurchaseCooldownSeconds = 3
Config.MinPrice = 1
Config.MaxPrice = 100000000

-- ── Güvenlik / loglama ────────────────────────────────────────────────────────
Config.SuspiciousLogCooldownSeconds = 30
Config.ManagementWhenSuspended = false  -- suspended'da owner bile panel açamaz
Config.Discord = {
    Enabled = true,
}

-- ── Blip ──────────────────────────────────────────────────────────────────────
Config.Blips = {
    ShowWhenInactive = false,  -- inactive/suspended mülklerin blipi gizlenir
    ShowForSale      = true,   -- satılık mülkler (public_visible+blip_enabled ise) haritada
    ForSaleColor     = 2,      -- satılık blip rengi (yeşil)
    OwnedHideNonOwner = false, -- true: owned özel mülkler yalnız sahibine görünür
    OwnColor         = 5,      -- oyuncunun KENDİ mülkünün blip rengi (sarı)
}

-- ── qb-interior shell haritalama ──────────────────────────────────────────────
-- Admin /propinterior [id] teleport [buradaki bir anahtar] ile mülke shell
-- atarsa: giriş yapan HER oyuncunun client'ında shell, mülkün kendi routing
-- bucket'ındaki auto-anchor noktasında YEREL olarak spawn edilir (qb-interior
-- CreateObject'i ağa yayılmaz — her oyuncu kendi kopyasını görür; aynı evdeki
-- iki resident'ın shell'leri birbirinden bağımsızdır).
-- Shell kullanımı use_bucket'ı ZORUNLU kılar (komut otomatik açar) — aynı
-- anchor derinliğini kullanan farklı mülkler bucket izolasyonuyla karışmaz.
-- (x_business/x_position'daki listeyle aynı — kasıtlı bağımsız kopya.)
Config.InteriorShells = {
    market    = { label = 'Market / Dükkan', export = 'CreateStore1' },
    ofis      = { label = 'Ofis / Büro',     export = 'CreateOffice1' },
    depo      = { label = 'Depo / Antrepo',  export = 'CreateWarehouse1' },
    garaj     = { label = 'Orta Garaj',      export = 'CreateGarageMed' },
    motel     = { label = 'Motel Odası',     export = 'CreateFurniMotelModern' },
    konteyner = { label = 'Konteyner',       export = 'CreateContainer' },
    daire     = { label = 'Küçük Daire',     export = 'CreateApartmentShell' },
    ev        = { label = 'Orta Ev',         export = 'CreateTier1House' },
    karavan   = { label = 'Karavan',         export = 'CreateCaravanShell' },
    ciftlik   = { label = 'Çiftlik Evi',     export = 'CreateRanchShell' },
}
