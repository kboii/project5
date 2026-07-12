Config = {}

Config.Debug = false

-- ── Save cadence ─────────────────────────────────────────────────────────────

-- Her online karakter için periyodik pozisyon kontrolü aralığı (saniye).
-- Cache bu aralıkla tazelenir — crash durumunda kaybolabilecek veri üst sınırı budur.
Config.SaveIntervalSeconds = 60

-- Bu mesafeden (metre) az hareket "önemsiz" sayılır, dirty işaretlenmez.
Config.MinMoveDistance = 2.0

-- Bu açıdan (derece) az heading değişimi tek başına dirty işaretlemez.
Config.MinHeadingChange = 15.0

-- Dirty olan pozisyonların toplu SQL'e yazılma aralığı (saniye).
Config.BatchFlushIntervalSeconds = 30

-- true: dirty pozisyonlar batch flush ile yazılır. false: her dirty anında tek tek yazılır.
Config.UseBatchSave = true

-- 'interval' ve 'spawn_update' sebepli rutin kayıtlar position_logs'a da
-- yazılsın mı. false (varsayılan) ile sadece character_positions güncellenir —
-- log tablosu sadece admin/disconnect/switch/exploit gibi anlamlı olaylarla dolar.
Config.LogRoutineSaves = false

-- ── Kayıt tetikleyicileri ────────────────────────────────────────────────────

Config.SaveOnPlayerDropped = true
Config.SaveOnResourceStop  = true

-- Araçtayken de pozisyon/araç bilgisi yakalansın mı.
Config.SaveWhenInVehicle = true

-- Ölü oyuncunun pozisyonu kaydedilsin mi (EMS sistemi gelene kadar bridge.lua
-- üzerinden QBCore metadata.isdead'e bakılıyor).
Config.SaveWhenDead = false

-- Admin tarafından jail'lenmiş oyuncunun pozisyonu kaydedilsin mi.
Config.SaveWhenJailed = true

-- ── Spawn / fallback ─────────────────────────────────────────────────────────

-- Kayıt hiç yoksa ve canlı pozisyon da okunamıyorsa kullanılacak son çare.
Config.FallbackSpawn = vector4(-1037.7, -2737.8, 20.1, 330.0)

-- Geçerli sayılan Z aralığı; bunun dışı bozuk/eksen-dışı veri kabul edilir.
Config.MinZ = -200.0
Config.MaxZ = 1000.0

-- Geçersiz sayılan dünya kutuları (örn. bilinen void/harita-dışı alanlar).
-- Bu kutulardan biri içine düşen koordinat reddedilir, fallback kullanılır.
Config.BlacklistedZones = {
    -- { min = vector3(x1, y1, z1), max = vector3(x2, y2, z2) },

    -- project-multichar'ın gizli önizleme noktası (PREVIEW_COORDS). Spawn
    -- akışındaki ağ-senkron gecikmesi yüzünden buradan bir kayıt sızarsa
    -- (ışınlama henüz sunucuya yansımadan StartTrackingPosition tetiklenirse)
    -- ikinci bir güvenlik katmanı olarak burada da reddedilsin.
    { min = vector3(397.0, -1001.0, -101.0), max = vector3(408.0, -991.0, -99.0) },
}

-- ── Client raporlama ─────────────────────────────────────────────────────────

-- Client'ın reportPosition event'i en az bu kadar saniyede bir kabul edilir
-- (daha sık gelen istekler spam/exploit sayılıp loglanır).
Config.ClientReportMinInterval = 5.0

-- ── Retry queue ──────────────────────────────────────────────────────────────

Config.MaxRetryQueueSize = 200

-- ── Admin yetkileri ──────────────────────────────────────────────────────────

-- x_admin GetAdminLevel ile karşılaştırılan seviyeler.
Config.AdminPermissions = {
    apos         = 2,
    forcesavepos = 2,
    setlastpos   = 3,
    resetpos     = 4,
    gotolastpos  = 2,
    tppos        = 2,
    tpinterior   = 2,
}

-- NOT: license fallback listesi artık x_core/shared/config.lua'daki
-- Config.AdminLicenses (dict format) üzerinden tek bir yerden yönetiliyor.

-- ── qb-interior shell kısayolları (opsiyonel araç) ────────────────────────────
-- /tpinterior [isim] komutu içindir: bulunduğun konuma bir "shell" (mağaza/
-- ofis/depo görünümlü hazır obje) spawn edip içine ışınlar — x_business gibi
-- sistemlerde teleport-tipi exit noktası aramak için pratik bir kurulum aracı.
-- qb-interior yüklü değilse komut temiz hata verir, crash olmaz.
-- export adı, qb-interior/client/main.lua'daki gerçek export fonksiyon adıdır.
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
