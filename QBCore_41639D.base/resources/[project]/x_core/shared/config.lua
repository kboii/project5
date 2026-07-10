Config = {}

Config.Debug = false

-- x_admin export'u yoksa (veya çağrısı başarısız olursa) kullanılan fallback
-- admin listesi. DICT format: her license'ın kendi seviyesi var (array değil)
-- — böylece "bu license şu seviyede admin" esnekliği sağlanır.
-- Örnek: ['license:xxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxx'] = 5,
Config.AdminLicenses = {
    -- ['license:xxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxx'] = 5,
}

-- CreateSession/ValidateSession çağrısında timeoutSeconds verilmezse kullanılır.
Config.DefaultSessionTimeoutSeconds = 1800
