Config = {}

-- ════════════════════════════════════════════════════════════════════════
-- x_phone — item-bağlı unique telefon sistemi
-- Tüm veri karaktere değil CİHAZA bağlıdır (bkz. sql/phone.sql başlığı).
-- ════════════════════════════════════════════════════════════════════════

-- ── Marka / kimlik ────────────────────────────────────────────────────────────
Config.Brand      = 'NOVA'          -- UI'da görünen telefon markası (özgün — Apple değil)
Config.ItemName   = 'phone'         -- x_inventory item adı (shared/items.lua'da tanımlı)
Config.DevicePrefix = 'NV-'         -- device_id öneki (NV-8HEXHANE)

-- ── Admin komut yetkileri (x_admin 0-7 kademesi) ─────────────────────────────
Config.AdminPermissions = {
    phonegive          = 4,
    phoneinfo          = 3,
    phonelogs          = 3,
    phonenumberset     = 5,
    phonedisable       = 5,
    phonepasscodereset = 5,
    phonearchive       = 6,
}

-- ── Numara üretimi ────────────────────────────────────────────────────────────
-- Pattern'deki her # rastgele rakamla değişir. Çakışmada yeniden denenir.
Config.Number = {
    Pattern    = '555-####',
    MaxRetries = 50,
}

-- ── Kilit / passcode ─────────────────────────────────────────────────────────
Config.Lock = {
    MinDigits       = 4,
    MaxDigits       = 6,
    MaxAttempts     = 5,       -- bu kadar yanlış denemeden sonra cooldown
    CooldownSeconds = 60,
    -- Hash'e katılan sabit sunucu sırrı (salt'a ek katman). DB'ye yazılmaz,
    -- client'a gitmez. project-auth Pepper deseniyle aynı.
    Pepper          = 'X_PHONE_PEPPER_CHANGE_ME',
}

-- ── Arama / ses ──────────────────────────────────────────────────────────────
Config.Call = {
    RingTimeoutSeconds = 25,
    HistoryLimit       = 40,
}

-- Voice adapter: 'auto' → pma-voice çalışıyorsa onu kullanır, yoksa sessiz
-- (state makinesi aynı çalışır, yalnız ses bağlanmaz — voice resource'u
-- sonradan eklenince hiçbir kod değişikliği gerekmez).
Config.Voice = {
    Adapter         = 'auto',      -- 'auto' | 'pma-voice' | 'none'
    CallChannelBase = 70000,       -- pma-voice çağrı kanal aralığı (çakışmasın)
    Speaker = {
        Enabled   = true,
        Range     = 8.0,           -- hoparlör açıkken sesin duyulduğu yarıçap (m)
        RefreshMs = 2500,          -- yakın oyuncu taraması periyodu (yalnız hoparlör açıkken)
    },
}

-- ── Mesajlar ─────────────────────────────────────────────────────────────────
Config.Messages = {
    MaxLength      = 500,
    ThreadPageSize = 30,
    ThreadListSize = 50,
}

-- ── Rehber / galeri sınırları ────────────────────────────────────────────────
Config.MaxContacts    = 100
Config.MaxGalleryItems = 200
Config.GalleryPageSize = 24

-- ── Fotoğraf upload sağlayıcısı ──────────────────────────────────────────────
-- 'none' iken Kamera app'i nazik bir "yapılandırılmamış" hatası verir; galeri
-- yine tam çalışır. Fivemanage/custom için Url+Headers doldurulur; dönen
-- URL'nin domain'i AllowedDomains'te değilse kayıt REDDEDİLİR (güvenlik).
Config.Upload = {
    Provider       = 'none',        -- 'none' | 'fivemanage' | 'custom'
    Url            = '',            -- ör. https://api.fivemanage.com/api/image
    Field          = 'file',
    Headers        = {},            -- ör. { Authorization = 'TOKEN' }
    AllowedDomains = { 'fivemanage.com', 'r2.fivemanage.com', 'cdn.discordapp.com' },
    Quality        = 0.7,           -- screenshot-basic jpg kalitesi
}

-- ── AirShare (yakın paylaşım) ────────────────────────────────────────────────
Config.AirShare = {
    Range          = 6.0,           -- metre (server-side doğrulanır)
    RequestTimeout = 30,            -- sn — kabul edilmezse düşer
}

-- ── Acil durum (911) ─────────────────────────────────────────────────────────
-- police tipi x_police CreateDispatchCall export'una bağlanır (görevdeki
-- polislere MDT+blip düşer). Diğer tipler future-ready: log + kibar mesaj.
Config.Emergency = {
    CooldownSeconds = 30,
    Types = {
        police   = { label = 'Polis (911)',  enabled = true  },
        ems      = { label = 'Ambulans',     enabled = false },
        fire     = { label = 'İtfaiye',      enabled = false },
        mechanic = { label = 'Çekici',       enabled = false },
        taxi     = { label = 'Taksi',        enabled = false },
    },
}

-- ── Rate limitler ────────────────────────────────────────────────────────────
-- window sn içinde max istek; aşınca block sn engel + şüpheli log.
Config.RateLimits = {
    action   = { window = 10, max = 40, block = 15 },   -- genel NUI dispatcher koruması
    open     = { window = 30, max = 10, block = 15 },
    sms      = { window = 10, max = 5,  block = 30 },
    call     = { window = 15, max = 4,  block = 30 },
    airshare = { window = 60, max = 4,  block = 60 },
    upload   = { window = 60, max = 3,  block = 60 },
    emergency= { window = 60, max = 2,  block = 60 },
}

-- ── App registry ─────────────────────────────────────────────────────────────
-- UI home grid bu listeden kurulur; enabled=false olan app hiç GÖNDERİLMEZ
-- (client'a sızmaz). dock=true olanlar alt dock'ta durur. Custom app eklemek:
-- buraya satır + (server verisi gerekiyorsa) dispatcher'a action + UI'da ekran.
-- future=true → UI "yakında" rozetiyle bile göstermez; sadece kayıt burada
-- hazır dursun diye (RegisterPhoneApp export'u da runtime ekleme yapabilir).
Config.Apps = {
    { id = 'dialer',    label = 'Telefon',   icon = 'dialer',    enabled = true,  dock = true  },
    { id = 'messages',  label = 'Mesajlar',  icon = 'messages',  enabled = true,  dock = true  },
    { id = 'contacts',  label = 'Kişiler',   icon = 'contacts',  enabled = true,  dock = true  },
    { id = 'gallery',   label = 'Galeri',    icon = 'gallery',   enabled = true,  dock = true  },
    { id = 'camera',    label = 'Kamera',    icon = 'camera',    enabled = true,  dock = false },
    { id = 'settings',  label = 'Ayarlar',   icon = 'settings',  enabled = true,  dock = false },
    { id = 'emergency', label = 'Acil',      icon = 'emergency', enabled = true,  dock = false },
    -- Future-ready (kapalı — UI'a hiç gitmez):
    { id = 'bank',      label = 'Banka',     icon = 'bank',      enabled = false, future = true },
    { id = 'garage',    label = 'Garaj',     icon = 'garage',    enabled = false, future = true },
    { id = 'property',  label = 'Evim',      icon = 'property',  enabled = false, future = true },
    { id = 'instapic',  label = 'InstaPic',  icon = 'instapic',  enabled = false, future = true },
}

-- ── Loglama ──────────────────────────────────────────────────────────────────
Config.Logs = {
    DiscordWebhook = '',   -- boş = kapalı; dolu ise suspicious+admin loglar buraya da düşer
}

-- ── Diğer ────────────────────────────────────────────────────────────────────
Config.Debug = false
