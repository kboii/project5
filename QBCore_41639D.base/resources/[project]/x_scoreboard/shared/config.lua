-- x_scoreboard - TAB oyuncu listesi (SA-MP tarzı, basılı tutunca görünür)
Config = {}

-- Açma tuşu (basılı tut = açık, bırak = kapalı). Oyuncu kendi tuşunu
-- FiveM Ayarlar > Key Bindings üzerinden değiştirebilir.
Config.Key = 'TAB'

-- Liste açıkken sunucudan yenileme aralığı (ms)
Config.RefreshMs = 3000

-- Sunucu tarafı liste cache süresi (ms) — kaç kişi TAB'a basarsa bassın
-- liste bu aralıkta en fazla 1 kez yeniden kurulur.
Config.CacheMs = 2000

-- Kaynak başına iki istek arasındaki alt sınır (ms) — spam event koruması.
-- RefreshMs'ten küçük olmalı ki normal yenileme akışı takılmasın.
Config.MinRequestMs = 1500

-- Yetkili rozeti: bu seviye ve üstündeki adminlerin isminin yanında
-- "YETKİLİ" rozeti görünür. Kapatmak için ShowAdminBadge = false.
Config.ShowAdminBadge = true
Config.AdminBadgeMinLevel = 3

-- Ping renk eşikleri (ms): <= Good yeşil, <= Mid sarı, üstü kırmızı
Config.Ping = { Good = 80, Mid = 150 }
