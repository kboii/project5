-- ════════════════════════════════════════════════════════════════════════
-- x_police - Ceza Kanunu (San Andreas Ceza Kanunu, TR yerelleştirme)
-- TEK doğruluk kaynağı: MDT'den gelen tutuklama/ceza istekleri yalnız suç
-- KODLARINI taşır; para/hapis değerleri HER ZAMAN buradan okunur (client'a
-- güvenilmez). fine = $, jail = dakika (0 = yalnız para cezası).
-- ════════════════════════════════════════════════════════════════════════

PenalCode = {
    {
        id    = 'trafik',
        label = 'Trafik İhlalleri',
        charges = {
            { code = 'T-01', label = 'Hız Sınırını Aşma',                    fine = 750,   jail = 0  },
            { code = 'T-02', label = 'Kırmızı Işık İhlali',                  fine = 500,   jail = 0  },
            { code = 'T-03', label = 'Tehlikeli / Dikkatsiz Sürüş',          fine = 1500,  jail = 0  },
            { code = 'T-04', label = 'Ehliyetsiz Araç Kullanma',             fine = 2000,  jail = 0  },
            { code = 'T-05', label = 'Alkollü / Madde Etkisinde Sürüş',      fine = 3500,  jail = 10 },
            { code = 'T-06', label = 'Yasak Yere Park',                      fine = 400,   jail = 0  },
            { code = 'T-07', label = 'Plakasız / Sahte Plakalı Araç',        fine = 2500,  jail = 0  },
            { code = 'T-08', label = 'Polisten Kaçma (Araçla)',              fine = 5000,  jail = 20 },
            { code = 'T-09', label = 'Trafiği Tehlikeye Sokacak Yarış',      fine = 6000,  jail = 15 },
        },
    },
    {
        id    = 'kabahat',
        label = 'Kabahatler',
        charges = {
            { code = 'K-01', label = 'Kamu Düzenini Bozma',                  fine = 800,   jail = 0  },
            { code = 'K-02', label = 'Görevli Memura Hakaret',               fine = 1200,  jail = 5  },
            { code = 'K-03', label = 'Polise Yanlış İhbar / Asılsız 911',    fine = 1000,  jail = 0  },
            { code = 'K-04', label = 'Kimlik İbrazından Kaçınma',            fine = 900,   jail = 0  },
            { code = 'K-05', label = 'Yasak Bölgeye Girme',                  fine = 1500,  jail = 5  },
            { code = 'K-06', label = 'Kamu Malına Zarar Verme',              fine = 2500,  jail = 10 },
            { code = 'K-07', label = 'Polis Talimatına Uymama',              fine = 1500,  jail = 5  },
            { code = 'K-08', label = 'Yaya Olarak Polisten Kaçma',           fine = 2000,  jail = 10 },
        },
    },
    {
        id    = 'suc',
        label = 'Suçlar',
        charges = {
            { code = 'S-01', label = 'Hırsızlık',                            fine = 4000,  jail = 20 },
            { code = 'S-02', label = 'Araç Hırsızlığı',                      fine = 6000,  jail = 25 },
            { code = 'S-03', label = 'Darp / Basit Yaralama',                fine = 5000,  jail = 20 },
            { code = 'S-04', label = 'Tehdit / Şantaj',                      fine = 4500,  jail = 15 },
            { code = 'S-05', label = 'Ruhsatsız Silah Taşıma',               fine = 8000,  jail = 30 },
            { code = 'S-06', label = 'Uyuşturucu Bulundurma',                fine = 6000,  jail = 25 },
            { code = 'S-07', label = 'Uyuşturucu Ticareti',                  fine = 15000, jail = 45 },
            { code = 'S-08', label = 'Delil Karartma',                       fine = 7000,  jail = 25 },
            { code = 'S-09', label = 'Tutuklamaya Direnme',                  fine = 3000,  jail = 15 },
            { code = 'S-10', label = 'Dolandırıcılık',                       fine = 8000,  jail = 30 },
        },
    },
    {
        id    = 'agir',
        label = 'Ağır Suçlar',
        charges = {
            { code = 'A-01', label = 'Silahlı Soygun',                       fine = 20000, jail = 60  },
            { code = 'A-02', label = 'Adam Kaçırma / Rehin Alma',            fine = 25000, jail = 75  },
            { code = 'A-03', label = 'Cinayete Teşebbüs',                    fine = 30000, jail = 90  },
            { code = 'A-04', label = 'Cinayet',                              fine = 50000, jail = 120 },
            { code = 'A-05', label = 'Memura Silahlı Saldırı',               fine = 35000, jail = 90  },
            { code = 'A-06', label = 'Organize Suç Faaliyeti',               fine = 40000, jail = 100 },
            { code = 'A-07', label = 'Silah Kaçakçılığı',                    fine = 30000, jail = 80  },
            { code = 'A-08', label = 'Devlet Kurumuna Saldırı',              fine = 45000, jail = 110 },
        },
    },
}

-- Kod → charge tablosu (server-side hızlı doğrulama için)
PenalCodeByCode = {}
for _, category in ipairs(PenalCode) do
    for _, charge in ipairs(category.charges) do
        PenalCodeByCode[charge.code] = charge
    end
end
