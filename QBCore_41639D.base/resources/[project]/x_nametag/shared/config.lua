-- x_nametag - Ayarlar
-- Tüm görsel/mesafe/performans değerleri buradan ayarlanır. Renkler {r,g,b,a}
-- (0-255) formatında — GTA native metin/rect renkleriyle doğrudan uyumlu.

Config = {}

Config.Enabled = true

-- ── Mesafe / görünürlük ──────────────────────────────────────────────────────
Config.RenderDistance      = 20.0   -- metre — bunun ötesindeki oyuncular hiç işlenmez
Config.RequireLineOfSight  = true   -- duvar arkasındaki oyuncu nametag'i gizlensin mi
-- LOS raycast'i pahalı olduğu için her karede değil, bu aralıkla yeniden
-- kontrol edilir (aradaki karelerde son sonuç kullanılır).
Config.LosRecheckMs        = 250

-- ── İçerik ────────────────────────────────────────────────────────────────────
Config.ShowServerId          = true
Config.ShowPoliceRank        = true
Config.ShowPoliceColor       = true
-- true: yalnız NÖBETTEYKEN polis rengi/rütbesi görünür (off-duty = sıradan
-- oyuncu gibi görünür — RP'ye daha uygun varsayılan). false: nöbet dışında da
-- polis rengi/rütbesi görünmeye devam eder.
Config.PoliceOnlyOnDuty      = true

-- ── Yazı tipi / renkler ───────────────────────────────────────────────────────
Config.FontScale     = 0.32
Config.RankFontScale = 0.28

Config.Colors = {
    normalName = { r = 235, g = 235, b = 240, a = 235 },  -- soft white
    normalId   = { r = 150, g = 154, b = 165, a = 210 },  -- muted gray
    policeName = { r = 90,  g = 150, b = 235, a = 245 },  -- polis mavisi
    policeRank = { r = 150, g = 195, b = 245, a = 235 },  -- daha açık polis mavisi
    -- Future-ready: admin özel rengi (şu an hiçbir yerde otomatik uygulanmıyor,
    -- yalnız SetNametagOverride ile elle set edilirse kullanılır).
    admin      = { r = 235, g = 190, b = 90,  a = 245 },
}

-- ── Konumlandırma ─────────────────────────────────────────────────────────────
-- GetPedBoneCoords'un offset parametreleri DÜNYA eksenine göre değil, kemiğin
-- kendi (dönen) lokal eksenine göre uygulanıyor — karakter döndükçe/eğildikçe/
-- nişan aldıkça "yukarı" ofseti de kemikle birlikte dönüp nametag'i kafanın
-- üzerinden kaydırıyordu. Bu yüzden ham kemik noktası alınıp DÜNYA Z eksenine
-- sabit bir değer eklenir (bkz. client/main.lua) — rotasyondan etkilenmez.
Config.Position = {
    HeadOffsetZ     = 0.35,  -- SKEL_HEAD kemiğinden dünya-Z'de yukarı (metre) — kafanın üzerine
    HealthBarGapZ   = 0.13,  -- nametag çapasından dünya-Z'de aşağı (metre) — bar, isim yazısının hemen altında
}

-- ── Health bar ────────────────────────────────────────────────────────────────
Config.HealthBar = {
    Enabled            = true,
    Width              = 0.052,   -- ekran genişliği oranı (DrawRect birimi)
    Height             = 0.0038,
    VisibleDurationMs  = 5000,    -- son hasardan sonra görünür kalma süresi
    FadeInMs           = 250,
    FadeOutMs           = 450,
    LerpSpeed          = 6.0,     -- yüksek = dolum/boşalma daha hızlı takip eder
    -- Hasar algılama: nearby oyuncuların health'i bu aralıkla karşılaştırılır
    -- (tüm hasar türlerini — mermi/yumruk/araç/düşme/patlama — kapsayan genel
    -- bir "can düştü" kontrolü; tek tek olay türü dinlemeye gerek bırakmaz).
    PollIntervalMs     = 250,
    -- Arka plan / dolgu — x_notify'ın paletiyle bilerek aynı (tutarlı görsel dil).
    Background         = { r = 10,  g = 11,  b = 16,  a = 165 },
    Border              = { r = 0,   g = 0,   b = 0,   a = 120 },
    -- Eşiklere göre renk (x_notify: success/warning/error ile birebir aynı tonlar).
    ColorHigh          = { r = 62,  g = 207, b = 122, a = 235 },  -- can > HighThreshold
    ColorMid           = { r = 245, g = 166, b = 35,  a = 235 },  -- can > LowThreshold
    ColorLow           = { r = 224, g = 82,  b = 82,  a = 235 },  -- can <= LowThreshold
    HighThreshold      = 0.6,
    LowThreshold       = 0.3,
}

-- ── Performans ────────────────────────────────────────────────────────────────
-- Sunucu tarafı periyodik uzlaşma (reconciliation): duty toggle + karakter
-- yükleme anlık tetiklenir (bkz. server/nametag.lua), ama rank/faction
-- değişimi gibi x_faction'ın onlarca farklı aksiyon noktasına tek tek hook
-- koymak yerine, bu periyot TÜM online karakterleri ucuza (yalnız bellek içi
-- tablo bakışı, DB yok) yeniden çözüp farkları broadcast eder — birkaç
-- saniyelik gecikme RP açısından kabul edilebilir, kod karmaşıklığı/kırılganlık
-- riskini büyük ölçüde azaltır.
Config.ServerReconcileIntervalMs = 45000

-- ── Admin / future-ready ──────────────────────────────────────────────────────
Config.AdminPermissions = {
    nametagdebug   = 3,
    togglenametag  = 3,
    nametagoverride = 4,
}
-- Açıkken adminler mesafe/LOS kısıtlaması olmadan (yalnız kendi ekranlarında)
-- tüm nametag'leri görebilir. Varsayılan kapalı — RP dengesini bozmasın.
Config.AdminSeeAllNametags = false

-- Maske/gizlilik — future-ready. Şu an hiçbir kod yolu isMasked=true üretmiyor
-- (x_clothing'in 'mask' kategorisiyle ileride entegre edilebilir); alan/config
-- burada hazır duruyor ki ileride tek bir yerden açılabilsin.
Config.Mask = {
    Enabled      = false,
    UnknownLabel = 'Bilinmeyen Kişi',
}

-- ── Rate limit (client -> server tek event: requestSync) ─────────────────────
Config.RequestSyncMinIntervalMs = 3000
