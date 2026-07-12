Config = {}

Config.Debug = false

-- 'bank' | 'cash' | 'both'
-- 'both' ise client satın alma isteğinde paymentMethod seçer, server o
-- hesaptan düşer (x_clothing/x_barber'daki Config.PaymentAccount deseni).
Config.PaymentAccount = 'cash'

-- false ise ekonomi bypass edilir (test).
Config.UseEconomy = true

-- Açılış anında marker radius'u (E/Y tuşu bu mesafede tetiklenir).
Config.ShopMarkerRadius   = 2.0
-- Satın alma/kaldırma anında server'ın tekrar kontrol ettiği tolerans mesafesi.
Config.ShopPurchaseDistance = 4.0

-- Saniye — bu süre dolan session ile satın alma reddedilir.
Config.SessionTimeoutSeconds = 300

-- Satın alma istekleri arası minimum süre (saniye, spam engeli).
Config.PurchaseCooldown = 2.0

-- Aynı body_zone'da birden fazla dövmeye izin verilsin mi.
Config.AllowMultipleTattoosSameZone = true

-- Karakter başına maksimum aktif dövme (0 = sınırsız).
Config.MaxTattoosPerCharacter = 0

-- true: cinsiyet uyuşmazlığında satın alma KESİN reddedilir (admin hariç).
-- false: sadece uyarı loglanır, engellenmez (test/gevşek sunucular için).
Config.GenderStrictMode = true

-- Preview sırasında kamera odaklama açık mı.
Config.PreviewCameraEnabled = true

-- Tek dövme kaldırma ücreti.
Config.TattooRemovalPrice = 250
-- Bir body_zone'un TÜMÜNÜ kaldırma ücreti (sabit — zone'daki adet sayısına göre çarpılmaz).
Config.TattooRemovalPriceByZone = 600

-- Oyuncu kendi TÜM dövmelerini tek seferde kaldırabilir mi (yüksek ücretli).
-- false ise bu işlem SADECE admin (AdminClearAllTattoos) ile yapılabilir.
Config.AllowPlayerRemoveAll = true
Config.RemoveAllPrice       = 2500

-- 'database' — katalog SQL'den okunur (tek doğruluk kaynağı, admin komutlarıyla yönetilir).
Config.CatalogSource = 'database'

-- Kamera smooth lerp faktörü (x_barber ile aynı yaklaşım).
Config.CameraSmoothing = 0.08

-- body_zone anahtarlı kamera presetleri — x_barber/shared/config.lua'daki
-- Config.CameraPresets deseniyle aynı offset/fov/headingOffset şeması.
Config.CameraPresets = {
    head       = { offset = { x = 0.0,  y = -0.70, z = 0.62 }, fov = 32, headingOffset = 0.0   },
    left_arm   = { offset = { x = -0.55,y = -0.75, z = 0.35 }, fov = 30, headingOffset = 60.0  },
    right_arm  = { offset = { x = 0.55, y = -0.75, z = 0.35 }, fov = 30, headingOffset = -60.0 },
    left_leg   = { offset = { x = -0.45,y = -1.1,  z = -0.55}, fov = 35, headingOffset = 35.0  },
    right_leg  = { offset = { x = 0.45, y = -1.1,  z = -0.55}, fov = 35, headingOffset = -35.0 },
    torso      = { offset = { x = 0.0,  y = -1.1,  z = 0.15 }, fov = 40, headingOffset = 0.0   },
    full_body  = { offset = { x = 0.0,  y = -2.5,  z = 0.15 }, fov = 50, headingOffset = 0.0   },
    custom     = { offset = { x = 0.0,  y = -1.3,  z = 0.2  }, fov = 45, headingOffset = 0.0   },
}

-- JSON alan boyutu güvenlik sınırı (64 KB) — metadata alanları için.
Config.MaxJsonBytes = 65536

-- In-world statik dövmeci lokasyonları (opsiyonel — boş bırakılabilir,
-- /dovmenoktasi ile canlı olarak dinamik nokta eklenebilir).
Config.Shops = {}

-- Admin yetki seviyeleri (x_core GetAdminLevel ile karşılaştırılır).
Config.AdminPermissions = {
    atattoo         = 3,  -- /dovmenoktasi, /tesdovme
    tattoogive      = 4,  -- /dovme ver
    tattooremove    = 4,  -- /dovme sil
    tattooclear     = 5,  -- /dovme temizle (tüm dövmeler)
    tattooinfo      = 2,  -- /dovme liste
    tattoocatalog   = 5,  -- /dovmekatalog
}
