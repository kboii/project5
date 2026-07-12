Config = {}

Config.Debug = false

-- ── Yetki ─────────────────────────────────────────────────────────────────────
-- exports['x_core']:HasAdminPermission(source, Config.AdminPermissions, key)
Config.AdminPermissions = {
    bizcreate   = 5,
    bizdelete   = 5,
    bizstatus   = 5,
    bizowner    = 5,
    bizname     = 5,
    biztype     = 5,
    bizpoint    = 5,
    bizinterior = 5,
    bizblip     = 5,
    bizpublic   = 5,
    bizlimit    = 5,
    bizfire     = 5,
    bizlist     = 3,
    bizinfo     = 3,
    bizemployee = 3,
}

-- ── İşletme tipleri ───────────────────────────────────────────────────────────
-- Sadece sınıflandırma + varsayılan blip verisi (oluşturma anında). İleride
-- modüller (market/restoran/mekanik...) bu type üzerinden bağlanacak — bu
-- aşamada type'a özel hiçbir davranış yok. Tanınmayan tip 'custom' varsayılanına
-- düşer, crash olmaz.
--
-- markerColor: zemindeki giriş marker'ının rengi (client/zones.lua). Amaç,
-- oyuncu daha yüzen yazıyı okuyacak kadar yaklaşmadan (marker ~20m'den,
-- yazı ~15m'den görünür) türü renkten sezebilsin — düşük opacity (a=45)
-- ile "göze batmayan ama fark edilen" bir işaret olsun.
Config.Types = {
    general_store    = { label = 'Market',            blipSprite = 52,  blipColor = 2,  markerColor = { r = 60,  g = 170, b = 90  } },
    restaurant       = { label = 'Restoran',          blipSprite = 93,  blipColor = 47, markerColor = { r = 220, g = 120, b = 40  } },
    cafe             = { label = 'Kafe',              blipSprite = 93,  blipColor = 21, markerColor = { r = 170, g = 120, b = 70  } },
    bar              = { label = 'Bar',               blipSprite = 93,  blipColor = 5,  markerColor = { r = 150, g = 40,  b = 90  } },
    nightclub        = { label = 'Gece Kulübü',       blipSprite = 121, blipColor = 27, markerColor = { r = 160, g = 50,  b = 200 } },
    mechanic         = { label = 'Mekanik',           blipSprite = 446, blipColor = 5,  markerColor = { r = 90,  g = 130, b = 160 } },
    dealership       = { label = 'Araç Galerisi',     blipSprite = 326, blipColor = 3,  markerColor = { r = 60,  g = 110, b = 200 } },
    pharmacy         = { label = 'Eczane',            blipSprite = 51,  blipColor = 2,  markerColor = { r = 40,  g = 170, b = 160 } },
    law_firm         = { label = 'Hukuk Bürosu',      blipSprite = 498, blipColor = 4,  markerColor = { r = 40,  g = 70,  b = 130 } },
    news_agency      = { label = 'Haber Ajansı',      blipSprite = 459, blipColor = 0,  markerColor = { r = 170, g = 170, b = 170 } },
    taxi_company     = { label = 'Taksi Şirketi',     blipSprite = 198, blipColor = 5,  markerColor = { r = 210, g = 180, b = 40  } },
    security_company = { label = 'Güvenlik Şirketi',  blipSprite = 458, blipColor = 29, markerColor = { r = 150, g = 30,  b = 30  } },
    tattoo_studio    = { label = 'Dövme Stüdyosu',    blipSprite = 75,  blipColor = 4,  markerColor = { r = 90,  g = 40,  b = 90  } },
    barber           = { label = 'Berber',            blipSprite = 71,  blipColor = 0,  markerColor = { r = 200, g = 60,  b = 60  } },
    custom           = { label = 'Diğer',             blipSprite = 374, blipColor = 0,  markerColor = { r = 201, g = 162, b = 39  } },
}

-- ── Roller ve yetkiler ────────────────────────────────────────────────────────
-- Owner, employees tablosunda TUTULMAZ (businesses.owner_character_id tek
-- gerçek kaynak) — owner her permission'a örtük sahiptir.
--
-- Permission kataloğu (future-ready olanlar dahil — storage/register/stock/
-- invoice modülleri gelince bu anahtarlar kullanılacak, şimdilik davranışsız):
--   access_management, manage_employees, edit_business_info, toggle_blip,
--   toggle_public, access_storage, access_register, access_stock, create_invoice
Config.Roles = {
    manager = {
        access_management  = true,
        manage_employees   = true,
        edit_business_info = true,
        toggle_blip        = true,
    },
    employee = {
        access_management = true,   -- paneli salt-görüntüleme
    },
}

-- Rol atama/çıkarma hiyerarşisi: aktör yalnızca kendi rank'inin ALTINDAKİ
-- rolleri yönetebilir (manager, başka bir manager'ı yönetemez; owner=100
-- herkesi yönetir).
Config.RoleRanks = {
    owner    = 100,
    manager  = 50,
    employee = 10,
}

-- Panelden atanabilir roller (owner atanamaz — owner ataması sadece admin
-- komutuyla yapılır).
Config.AssignableRoles = { 'manager', 'employee' }

Config.DefaultEmployeeLimit = 10

-- ── Noktalar / etkileşim ──────────────────────────────────────────────────────
-- İki etkileşim katmanı birlikte çalışır: marker + E tuşu (birincil, berber
-- noktalarıyla aynı UX) ve qb-target (ALT, ikincil). İkisi de kapatılabilir.
Config.Points = {
    DefaultRadius  = 1.5,   -- nokta yarıçapı (marker boyutu + zone yarıçapı)
    TargetDistance = 2.0,   -- qb-target seçeneğinin göründüğü mesafe
    MaxActionDistance = 3.0, -- server-side mesafe doğrulaması (nokta merkezine)
    -- Panel açıkken her aksiyonda management noktasına mesafenin yeniden
    -- doğrulanması (x_bank'ın ReValidateDistancePerAction deseni).
    ReValidateDistancePerAction = true,

    UseMarkers         = true,  -- yerde marker + E tuşu + yüzen işletme adı
    UseTarget          = true,  -- qb-target circle zone'ları (ALT göz ikonu)
    MarkerDrawDistance = 20.0,  -- marker'ın görünmeye başladığı mesafe
    LabelDrawDistance  = 15.0,  -- yüzen işletme adının görünme mesafesi
}

-- ── Giriş/çıkış (yalnız interior_type='teleport') ─────────────────────────────
Config.Entry = {
    BlockWhenInactive  = true,   -- inactive işletmeye giriş engellenir
    BlockWhenSuspended = true,   -- suspended işletmeye giriş engellenir
    LogEntryExit       = true,   -- giriş/çıkış loglansın mı
    EntryLogCooldownSeconds = 300, -- oyuncu+işletme başına log aralığı (spam önleme)
}

-- ── Blip ──────────────────────────────────────────────────────────────────────
Config.Blips = {
    ShowWhenInactive = false,  -- inactive/suspended işletmelerin blipi gizlenir
}

-- ── Oturum / güvenlik ─────────────────────────────────────────────────────────
Config.SessionTimeoutSeconds = 120        -- management paneli azami açık kalma süresi
Config.SuspiciousLogCooldownSeconds = 30  -- aynı oyuncunun art arda yetkisiz denemeleri tek log
Config.ManagementWhenSuspended = false    -- suspended'da owner bile panel açamaz
                                          -- (inactive'de owner/yetkili panel açabilir)

-- ── Discord (qb-smallresources'un mevcut qb-log event'ine bağlanır) ──────────
Config.Discord = {
    Enabled = true,
}

-- ── qb-interior shell haritalama (opsiyonel, gerçek iç mekan için) ────────────
-- Admin /bizinterior [id] teleport [buradaki bir anahtar] ile bir işletmeye
-- shell atarsa, HER oyuncu o işletmeye teleport-tipi entrance'tan girdiğinde
-- KENDİ client'ında bu shell yerel olarak spawn edilir ve içine ışınlanır.
--
-- ÖNEMLİ: qb-interior'ın CreateObject çağrısı ağa yayılmaz (client-local) —
-- bu yüzden merkezi bir "sunucu spawn eder" mantığı YOK; her oyuncu kendi
-- girişinde kendi kopyasını oluşturur (qb-interior'ın kendi tasarım amacı da
-- bu: örn. qb-apartments'ta her ziyaretçi kendi dairesini yerel spawn eder).
-- qb-interior yoksa/hata verirse sessizce düz koordinat teleportuna düşülür,
-- crash olmaz.
--
-- export adı qb-interior/client/main.lua'daki gerçek export fonksiyon adıdır.
-- (x_position/shared/config.lua'daki Config.InteriorShells ile aynı liste —
-- /tpinterior admin önizleme aracı orada bağımsız çalışır; burası CANLI akış
-- için kendi kopyasını tutar, kasıtlı olarak x_business'a x_position bağımlılığı
-- eklenmedi.)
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
