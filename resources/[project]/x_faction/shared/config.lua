Config = {}

Config.Debug = false

-- ── Yetki ─────────────────────────────────────────────────────────────────────
-- exports['x_core']:HasAdminPermission(source, Config.AdminPermissions, key)
Config.AdminPermissions = {
    faccreate       = 5,
    facdelete       = 5,
    facstatus       = 5,
    faclabel        = 5,
    factype         = 5,
    faclegal        = 5,
    facofficial     = 5,
    facwhitelist    = 5,
    facvisibility   = 5,
    facowner        = 5,
    facmaxmembers   = 5,
    facpoint        = 5,
    facblip         = 5,
    facrankadd      = 5,
    facrankdel      = 5,
    facrankperm     = 5,
    facrankflag     = 5,
    facmemberadd    = 5,
    facmemberdel    = 5,
    facmemberrank   = 5,
    -- Faz 2 ekleri:
    facrankgrade      = 5,
    facranklabel      = 5,
    facrankreset      = 5,
    factreasuryadjust = 5,
    facterritoryadd   = 5,
    facterritorydel   = 5,
    facterritoryvis   = 5,
    facstage          = 5,
    facinfo         = 3,
    faclist         = 3,
    facmembers      = 3,
    facranks        = 3,
    faclogs         = 3,
}

-- ── Faction tipleri ───────────────────────────────────────────────────────────
-- Sadece sınıflandırma + varsayılan blip/marker verisi. Type'a özel gameplay
-- YOK (police/EMS/mekanik modülleri ileride bu type üzerinden bağlanacak).
-- Tanınmayan tip 'custom' varsayılanına düşer, crash olmaz.
--
-- markerColor: HQ kimlik marker'ının rengi (düşük opacity a=45 — x_business
-- kararıyla aynı dil: oyuncu yazıyı okuyacak kadar yaklaşmadan türü sezsin).
--
-- variant: /faction dashboard'ının hangi görsel/dil setiyle çizileceği
-- (official/business/legal_org/illegal/custom — x_ui apps/faction/style.css'te
-- fac-variant-{variant} class'ı olarak kullanılır).
Config.Types = {
    police    = { label = 'Polis Departmanı',     blipSprite = 60,  blipColor = 29, variant = 'official',  markerColor = { r = 40,  g = 90,  b = 200 } },
    sheriff   = { label = 'Şerif Departmanı',     blipSprite = 60,  blipColor = 56, variant = 'official',  markerColor = { r = 120, g = 90,  b = 40  } },
    ems       = { label = 'Acil Sağlık (EMS)',    blipSprite = 61,  blipColor = 1,  variant = 'official',  markerColor = { r = 200, g = 50,  b = 50  } },
    government= { label = 'Hükümet',              blipSprite = 419, blipColor = 31, variant = 'official',  markerColor = { r = 90,  g = 110, b = 140 } },
    mechanic  = { label = 'Mekanik',              blipSprite = 446, blipColor = 5,  variant = 'business',  markerColor = { r = 90,  g = 130, b = 160 } },
    news      = { label = 'Haber Ajansı',         blipSprite = 459, blipColor = 0,  variant = 'business',  markerColor = { r = 170, g = 170, b = 170 } },
    taxi      = { label = 'Taksi Şirketi',        blipSprite = 198, blipColor = 5,  variant = 'business',  markerColor = { r = 210, g = 180, b = 40  } },
    security  = { label = 'Güvenlik Şirketi',     blipSprite = 458, blipColor = 29, variant = 'business',  markerColor = { r = 150, g = 30,  b = 30  } },
    law_firm  = { label = 'Hukuk Bürosu',         blipSprite = 498, blipColor = 4,  variant = 'business',  markerColor = { r = 40,  g = 70,  b = 130 } },
    legal_org = { label = 'Yasal Organizasyon',   blipSprite = 84,  blipColor = 2,  variant = 'legal_org', markerColor = { r = 60,  g = 170, b = 90  } },
    gang      = { label = 'Sokak Çetesi',         blipSprite = 84,  blipColor = 1,  variant = 'illegal',   markerColor = { r = 150, g = 40,  b = 90  } },
    mafia     = { label = 'Mafya',                blipSprite = 84,  blipColor = 40, variant = 'illegal',   markerColor = { r = 60,  g = 60,  b = 70  } },
    cartel    = { label = 'Kartel',               blipSprite = 84,  blipColor = 6,  variant = 'illegal',   markerColor = { r = 130, g = 90,  b = 30  } },
    crew      = { label = 'Ekip',                 blipSprite = 84,  blipColor = 26, variant = 'illegal',   markerColor = { r = 100, g = 60,  b = 160 } },
    custom    = { label = 'Organizasyon',         blipSprite = 84,  blipColor = 0,  variant = 'custom',    markerColor = { r = 201, g = 162, b = 39  } },
}

-- ── Permission kataloğu ───────────────────────────────────────────────────────
-- DB'de 'faction.' öneki SAKLANMAZ (anahtar sade); export çağrılarında
-- 'faction.invite_member' biçimi de kabul edilir (önek soyulur).
-- F işaretliler FUTURE-READY: bu fazda hiçbir davranışa bağlı değiller,
-- ileriki modüller (stash/garage/locker/armory/finans/duyuru) tüketecek.
Config.PermissionCatalog = {
    'view_panel',
    'invite_member',
    'remove_member',
    'promote_member',
    'demote_member',
    'manage_ranks',
    'edit_info',
    'toggle_blip',
    'manage_hq',
    -- FUTURE:
    'access_stash',
    'access_garage',
    'access_locker',
    'access_armory',
    'manage_finance',
    'create_announcement',
    -- Faz 2 (spec 20-28 — kasa/bölge/notlar/aşama): spec'in `faction.treasury.view`
    -- vb. önekli isimleri bu anahtarlara 1:1 eşlenir (stripPrefix zaten `faction.`
    -- önekini soyuyor). `treasury_admin_adjust` ve `manage_stage` HİÇBİR rank
    -- şablonuna verilmez — ikisi de yalnız admin komutuyla kullanılır
    -- (rank-permission sisteminin dışında, isAdmin bayrağıyla kapılı);
    -- manage_stage ayrıca Config.Stage.LeaderCanSet=true iken is_leader için
    -- panelden de (rank kataloğundan bağımsız, doğrudan is_leader kontrolüyle) açılır.
    'manage_stage',
    'treasury_view',
    'treasury_deposit',
    'treasury_withdraw',
    'treasury_admin_adjust',
    'territory_view',
    'territory_manage',
    'territory_view_hidden',
    'notes_view',
    'notes_create',
    'notes_edit',
    'notes_delete',
}

-- ── Varsayılan rank şablonu ───────────────────────────────────────────────────
-- faccreate'te her faction'a otomatik kurulur; sonrasında faction bazlı
-- düzenlenir (/facrankadd, /facrankperm, /facrankflag, /facrankdel, /facrankgrade,
-- /facranklabel — veya panelde "Rütbeler" bölümünden manage_ranks yetkisiyle
-- isim değişikliği). Kullanıcı kararı: 20 düz numaralı rütbe (R1-R20), R20 en
-- yüksek — yalnız R20 leader (tüm permissionlar örtük); R1-R19 baseline
-- view_panel ile başlar, admin/leader sonradan /facrankperm ile özelleştirir.
-- Grade'ler R{n} → n*10 (10..200) — aralıklı, araya rank eklemek kolay olsun.
Config.DefaultRanks = {}
for i = 20, 1, -1 do
    Config.DefaultRanks[#Config.DefaultRanks + 1] = {
        grade = i * 10, name = 'r' .. i, label = 'R' .. i,
        isLeader = (i == 20), isManagement = (i == 20),
        perms = (i == 20) and {} or { view_panel = true },  -- is_leader → tüm permissionlar örtük
    }
end

-- ── Üyelik kuralları ──────────────────────────────────────────────────────────
Config.Membership = {
    -- Bir karakterin aynı anda üye olabileceği azami faction sayısı.
    MaxFactionsPerCharacter = 1,
    -- true: illegal faction üyesi official faction'a (ve tersi) katılamaz.
    BlockIllegalOfficialMix = true,
}

-- ── Davet ─────────────────────────────────────────────────────────────────────
Config.Invite = {
    TimeoutSeconds        = 60,   -- davetin geçerlilik süresi
    InviterCooldownSeconds = 15,  -- davet gönderen başına bekleme (spam)
}

-- ── Noktalar / etkileşim ──────────────────────────────────────────────────────
-- Faz 2: management noktasının E/qb-target aksiyonu KALDIRILDI (panel artık
-- YALNIZ /faction ile açılır, konum-bağımsız) — ReValidateDistancePerAction
-- ve management noktasına karşı mesafe kontrolü bilerek KALDIRILDI (client/
-- zones.lua + server/management.lua'da artık hiç referans yok). Nokta verisi
-- yalnız dashboard'da "HQ/Management point bilgisi" olarak bilgi amaçlı kalır.
Config.Points = {
    DefaultRadius     = 1.5,
    TargetDistance    = 2.0,
    MaxActionDistance = 3.0,   -- future point-tabanlı etkileşimler için (hq vb.) saklı

    UseMarkers         = true,
    UseTarget          = true,
    MarkerDrawDistance = 20.0,
    LabelDrawDistance  = 15.0,
}

-- ── Oturum / güvenlik ─────────────────────────────────────────────────────────
Config.SessionTimeoutSeconds = 120
Config.SuspiciousLogCooldownSeconds = 30
Config.ManagementWhenSuspended = false  -- suspended'da owner bile panel açamaz
Config.ManagementWhenInactive  = true   -- inactive'de yetkili panel açabilir

-- ── /faction komutu ───────────────────────────────────────────────────────────
Config.Command = {
    FactionCooldownSeconds        = 4,    -- rate limit (spam komut engeli, sessizce yutulur)
    FactionOpenLogCooldownSeconds = 300,  -- başarılı açılış logu spam koruması
}

-- ── Birlik aşaması (config-tabanlı katalog — ayrı tablo YOK) ─────────────────
-- factions.stage_id bu listeden bir id tutar. level yalnız gösterim/sıralama
-- amaçlıdır — otomatik ilerleme/gereksinim YOK (future-ready, spec 25).
Config.Stages = {
    { id = 'kurulum',             label = 'Kurulum',              level = 1 },
    { id = 'sokak_ekibi',         label = 'Sokak Ekibi',          level = 2 },
    { id = 'yerlesik_ekip',       label = 'Yerleşik Ekip',        level = 3 },
    { id = 'organize_birlik',     label = 'Organize Birlik',      level = 4 },
    { id = 'bolgesel_guc',        label = 'Bölgesel Güç',         level = 5 },
    { id = 'etkili_organizasyon', label = 'Etkili Organizasyon',  level = 6 },
    { id = 'gizli_ag',            label = 'Gizli Ağ',             level = 7 },
}
Config.Stage = {
    -- false: aşama SADECE /facstage admin komutuyla değişir (dashboard salt-okunur).
    -- true: is_leader (veya owner) panelden de aşama değiştirebilir.
    LeaderCanSet = false,
}

-- ── Kasa ──────────────────────────────────────────────────────────────────────
Config.Treasury = {
    MinAmount = 1,
    MaxAmount = 5000000,
}

-- ── Bölge (Faz 3: talep+onay + hood haraç göstergesi + dünya bildirimi) ──────
Config.Territory = {
    MaxIncomeDisplay = 250000,  -- yalnız gösterge (para hareketi YOK, kullanıcı kararı)
    -- ~3-4 sokak sınırına denk gelen yarıçap (kullanıcı kararı) — talep onayı
    -- ile oluşan HER bölge bu yarıçapla kaydedilir.
    DefaultRadius    = 500.0,
    -- Zaman bazlı cooldown YOK (kullanıcı kararı): oyuncu bölgeden çıkıp
    -- tekrar girdiğinde bildirim HER SEFERİNDE tekrar çıkar — yalnız client'ın
    -- kendi "içeri/dışarı" kenar-geçiş takibi (insideState) tekrar tetikler,
    -- sürekli içerideyken spam yapmaz.
}

-- ── Blip ──────────────────────────────────────────────────────────────────────
Config.Blips = {
    ShowWhenInactive = false,  -- inactive/suspended faction blipi herkese gizlenir
    MemberSeesOwn    = true,   -- üye/owner kendi faction blipini her zaman görür
}

-- ── Discord ───────────────────────────────────────────────────────────────────
Config.Discord = {
    Enabled = true,
}
