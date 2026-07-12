Config = {}

-- ─────────────────────────────────────────────────────────────────────────
-- Genel chat ayarları
-- ─────────────────────────────────────────────────────────────────────────
Config.Chat = {
    maxMessageLength    = 180,    -- bir mesajın maksimum karakter sayısı
    minMessageLength    = 1,      -- boş mesaj engeli
    cooldownMs          = 750,    -- normal IC komutları için spam cooldown
    pmCooldownMs        = 1000,   -- /pm için cooldown
    bCooldownMs         = 2500,   -- /b (OOC) için daha sıkı cooldown
    ameCooldownMs       = 2000,   -- /ame için cooldown

    enableNormalICChat  = true,   -- komutsuz yazılan mesaj IC "say" olur
    enableBChat         = true,   -- /b açık/kapalı
    enableAme           = true,   -- /ame açık/kapalı

    logMessages         = true,   -- LogChatMessage çağrılsın mı
    useRoutingBucketCheck = true, -- aynı routing bucket dışındakiler görmesin
    enablePowergameFlag = true,   -- /me ve /do içinde powergaming flag taraması
}

-- ─────────────────────────────────────────────────────────────────────────
-- Mesafe ayarları (metre)
-- ─────────────────────────────────────────────────────────────────────────
Config.ChatDistances = {
    say           = 15.0,
    me            = 15.0,
    ["do"]        = 15.0,
    low           = 7.0,
    shout         = 30.0,
    whisper       = 3.0,   -- mesajı tam okuyanlar
    whisperNotice = 6.0,   -- "bir şeyler fısıldar" görenler
    b             = 15.0,
    ame           = 10.0,
}

-- ─────────────────────────────────────────────────────────────────────────
-- Renkler {r, g, b}
-- ─────────────────────────────────────────────────────────────────────────
-- SA-MP klasik paleti
Config.Colors = {
    say     = { 255, 255, 255 },   -- beyaz, normal IC konuşma
    me      = { 194, 162, 218 },   -- #C2A2DA  klasik SA-MP me/do moru
    ["do"]  = { 194, 162, 218 },   -- #C2A2DA  me ile aynı mor
    low     = { 193, 193, 193 },   -- soluk gri (alçak ses)
    shout   = { 255, 255, 255 },   -- beyaz (bağırma)
    whisper = { 178, 178, 178 },   -- gri (fısıltı)
    b       = { 158, 158, 158 },   -- OOC gri
    pm      = { 233, 233, 0 },     -- sarı (PM)
    info    = { 200, 200, 200 },
    error   = { 255, 80, 80 },
}

-- ─────────────────────────────────────────────────────────────────────────
-- /ame 3D text
-- ─────────────────────────────────────────────────────────────────────────
Config.Ame = {
    durationMs = 5000,   -- 3D text kaç ms görünsün
    maxLength  = 60,     -- ame kısa olmalı
}

-- ─────────────────────────────────────────────────────────────────────────
-- Powergaming flag kelimeleri (küçük harfe çevrilip aranır)
-- Mesaj ENGELLENMEZ; sadece staff loguna possible_powergaming flag düşer.
-- ─────────────────────────────────────────────────────────────────────────
Config.PowergameWords = {
    "öldürür", "bayıltır", "kaçmasına izin vermez", "zorla",
    "başarılı olur", "engeller", "vurur ve öldürür", "hiçbir şekilde",
}

-- ─────────────────────────────────────────────────────────────────────────
-- Karakter adı entegrasyonu
-- GetCharacterName burada tanımlı export'u dener, başarısız olursa QBCore
-- charinfo'ya, o da yoksa GetPlayerName'e düşer. Kendi sistemine göre
-- resource/method değerlerini değiştir ya da server.lua'daki GetCharacterName
-- fonksiyonunu doğrudan düzenle.
-- ─────────────────────────────────────────────────────────────────────────
Config.CharacterExport = {
    enabled  = false,             -- kendi export'unu kullanacaksan true yap
    resource = "my-character",    -- exports["my-character"]
    method   = "GetCharacter",    -- :GetCharacter(source) -> { firstname, lastname }
}

-- ─────────────────────────────────────────────────────────────────────────
-- Log servisi: ileride Discord webhook / DB buradan bağlanır
-- ─────────────────────────────────────────────────────────────────────────
Config.Logging = {
    printToConsole = false,   -- true yaparsan SERVER KONSOLUNA log basar (chat'e DEĞİL)
    discordWebhook = "",      -- "" ise webhook gönderilmez
}
