-- x_barber - Berber lokasyonları
-- Bunlar statik/koddaki mağazalar. DB tabanlı (barber_shop_zones) ek
-- mağazalar resource start'ta server/shops.lua tarafından buraya merge edilir.
--
-- NOT: Koordinatlar örnek/placeholder'dır — gerçek sunucu lokasyonlarına göre
-- güncelle.

Config.Shops = {
    {
        id     = 'barber_1',
        label  = 'Herr Kutz',
        type   = 'regular',
        coords = vector3(-815.99, -183.31, 37.66),
        radius = 2.0,
        allowedCategories = {
            'hair_style', 'hair_texture', 'hair_color', 'hair_highlight',
            'beard_style', 'beard_opacity', 'beard_color',
        },
    },
    {
        id     = 'barber_premium_1',
        label  = 'Beverly Barber & Co.',
        type   = 'premium',
        coords = vector3(-1281.0, -1116.0, 6.95),
        radius = 2.0,
        -- Premium: tüm kategorilere erişim (kaş dahil).
        allowedCategories = GetAllCategoryKeys(),
    },
    {
        id     = 'barber_cheap_1',
        label  = 'Hızlı Tıraş',
        type   = 'cheap',
        coords = vector3(124.7, -1290.0, 29.27),
        radius = 2.0,
        allowedCategories = {
            'hair_style', 'hair_texture', 'hair_color', 'beard_style', 'beard_opacity',
        },
    },
}
