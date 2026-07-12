-- x_barber - Fiyat hesaplama
-- Shared: hem client (UI'da gösterim) hem server (asıl doğrulama) kullanır.
-- Client'ın gösterdiği fiyat sadece UX'tir — server purchase anında bunu
-- kendi başına yeniden hesaplar, client'a güvenmez.

function GetFinalPrice(category, shopType)
    local base = Config.Prices[category]
    if not base then return 0 end
    local mult = Config.ShopTypeMultiplier[shopType] or 1.0
    return math.floor(base * mult + 0.5)
end
