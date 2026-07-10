Config = {}

Config.Debug = false

-- 'bank' | 'cash'
-- Berber hizmeti elden/nakit ödenir — bankadan değil cepteki nakitten düşülmeli
-- (kullanıcı: "envanterinde parası olsa bile yetersiz para diyor").
Config.PaymentAccount = 'cash'

-- Saniye — bu süre dolan session ile satın alma reddedilir.
Config.SessionTimeoutSeconds = 300

-- false ise kaş kategorileri hiç UI'da gösterilmez, SQL'de NULL kalır.
Config.EnableEyebrows = true

-- Satın alma anında shop mesafesi tekrar kontrol edilsin mi (açma anında
-- mesafe her zaman kontrol edilir; bu sadece purchase'daki YENİDEN kontrolü).
Config.RequireShopDistanceForPurchase = true
Config.ShopPurchaseDistance = 4.0

-- Yeni karakter / reset için varsayılan berber state.
Config.DefaultBarber = {
    hair_style      = 0,
    hair_texture    = 0,
    hair_color      = 0,
    hair_highlight  = 0,
    beard_style     = -1,
    beard_opacity   = 0.0,
    beard_color     = 0,
    eyebrow_style   = 0,
    eyebrow_opacity = 1.0,
    eyebrow_color   = 0,
}

-- Alan başına temel fiyat. hair_texture/beard_opacity/eyebrow_opacity burada
-- yok = ince ayar, ücretsiz (sadece stil/renk parayla).
Config.Prices = {
    hair_style     = 150,
    hair_color     = 75,
    hair_highlight = 75,
    beard_style    = 100,
    beard_color    = 50,
    eyebrow_style  = 50,
    eyebrow_color  = 30,
}

Config.ShopTypeMultiplier = {
    regular = 1.0,
    premium = 2.0,
    cheap   = 0.75,
}

-- GTA MP freemode saç/sakal/kaş renk paleti boyutu (0-63).
Config.MaxHairColorIndex = 63

-- Kamera smooth lerp faktörü (düşük = daha yumuşak ama yavaş).
Config.CameraSmoothing = 0.08

Config.CameraPresets = {
    head_front    = { offset = { x = 0.0,  y = -0.60, z = 0.65 }, fov = 30, headingOffset = 0.0   },
    hair_side     = { offset = { x = 0.35, y = -0.55, z = 0.65 }, fov = 28, headingOffset = -55.0 },
    beard_face    = { offset = { x = 0.0,  y = -0.50, z = 0.52 }, fov = 26, headingOffset = 0.0   },
    eyebrows_face = { offset = { x = 0.0,  y = -0.45, z = 0.68 }, fov = 22, headingOffset = 0.0   },
}

-- Karakter başına saklanacak maksimum snapshot sayısı (eskiler otomatik silinir).
Config.MaxSnapshotsPerCharacter = 20

-- JSON alan boyutu güvenlik sınırı (64 KB).
Config.MaxJsonBytes = 65536

-- Satın alma istekleri arası minimum süre (saniye, spam engeli).
Config.PurchaseCooldown = 2.0

-- Admin yetki seviyeleri (x_admin GetAdminLevel ile karşılaştırılır).
Config.AdminPermissions = {
    abarber        = 3,
    barberreload   = 2,
    barberinfo     = 2,
    resetbarber    = 4,
    sethair        = 5,
    setbeard       = 5,
    barberrollback = 4,
    tesberber      = 3,
}

-- NOT: license fallback listesi artık x_core/shared/config.lua'daki
-- Config.AdminLicenses (dict format) üzerinden tek bir yerden yönetiliyor.
