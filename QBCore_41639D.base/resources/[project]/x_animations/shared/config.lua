Config = {}

-- Rate limiting (ms arasi minimum animasyon suresi)
Config.RateLimitMs = 1000

-- Interaction mesafe limitleri (metre)
Config.CarryDistance = 3.0
Config.DragDistance  = 3.0

-- Limit: favori ve keybind
Config.MaxFavorites = 50
Config.MaxKeybinds  = 10

-- Yakindaki oyunculara RP metin gonder
Config.EnableRoleplayFeedback = true

-- Harici log sistemi (x_logs aktif olunca true yap)
Config.UseExternalLogs = false

-- Animasyonu iptal etme tusu
Config.CancelKey = 'X'

-- Emote menu acma tusu
Config.EmoteMenuKey = 'F3'

-- Carry request timeout (saniye)
Config.CarryRequestTimeout = 30

-- NOT: license fallback listesi artık x_core/shared/config.lua'daki
-- Config.AdminLicenses (dict format) üzerinden tek bir yerden yönetiliyor.

-- Admin komut yetki seviyeleri
Config.AdminPermissions = {
    astopanim = 2,  -- animasyon durdur
    forceanim = 5,  -- zorla animasyon oynat
    animinfo  = 2,  -- animasyon bilgisi goruntule
}

-- Animasyon dict yukleme timeout (100ms * bu deger = max bekleme)
Config.DictLoadTimeout = 30

-- Prop model yukleme timeout
Config.PropLoadTimeout = 30

-- Nearby RP mesaj mesafesi (metre)
Config.NearbyTextDistance = 20.0
