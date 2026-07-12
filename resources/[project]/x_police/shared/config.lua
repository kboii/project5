-- ════════════════════════════════════════════════════════════════════════
-- x_police - Konfigürasyon
-- Polis "kimliği" x_faction'dan gelir: faction TİPİ Config.PoliceTypes
-- içindeyse o faction'ın üyeleri (ve sahibi) polis sayılır. Ayrı bir üye
-- listesi/rütbe sistemi TUTULMAZ — tek doğruluk kaynağı x_faction.
-- ════════════════════════════════════════════════════════════════════════

Config = {}

Config.Debug = false

-- Bu tiplerdeki factionların üyeleri polis yetkisi taşır (x_faction Config.Types)
Config.PoliceTypes = {
    police  = true,
    sheriff = true,
}

-- Amir (supervisor) eşiği: bu grade ve üstü — VEYA is_management/is_leader/owner —
-- hassas MDT işlemlerini yapabilir (emir kapatma, kayıt silme, /sal).
-- Varsayılan R1-R20 şablonunda grade = N*10 → 150 = R15 ve üzeri.
Config.SupervisorMinGrade = 150

Config.Duty = {
    -- true iken tüm polis komutları + MDT yalnız görevdeyken (/gorev) çalışır
    RequireOnDuty      = true,
    -- Çağrı kodu = TİP-NUMARA (örn. "ADAM-15"). Numara bu üst sınırı aşamaz.
    CallsignNumberMax  = 999,
    -- Görevdeki polisler birbirini haritada görür
    Blip = {
        Sprite = 1, Color = 38, Scale = 0.85,
        UpdateIntervalMs = 5000,   -- server → on-duty roster+koordinat yayını
    },
    -- Birim tipleri (LAPD fonetik alfabesi geleneği — kullanıcı kararı).
    -- /gorev [tip] [varsa partner ID] ile seçilir (örn. /gorev adam) — numara
    -- o an o tipte boşta olan en küçük sayı olarak OTOMATİK atanır.
    -- key: komutta yazılacak kısa ad (x-ray → 'xray' olarak normalize edilir).
    CallsignTypes = {
        { key = 'adam',    label = 'Adam',    meaning = 'Normal devriye birimi (2 memurlu)' },
        { key = 'lincoln', label = 'Lincoln', meaning = 'Tek memurlu devriye aracı' },
        { key = 'mary',    label = 'Mary',    meaning = 'Motorize polis / motor birimi' },
        { key = 'david',   label = 'David',   meaning = 'SWAT / taktik birim' },
        { key = 'edward',  label = 'Edward',  meaning = 'Eğitim birimi / trainee' },
        { key = 'frank',   label = 'Frank',   meaning = 'FTO / eğitim sorumlusu birimi' },
        { key = 'george',  label = 'George',  meaning = 'Gang unit / çete birimi' },
        { key = 'henry',   label = 'Henry',   meaning = 'Helikopter / hava birimi' },
        { key = 'air',     label = 'Air',     meaning = 'Hava destek birimi' },
        { key = 'ocean',   label = 'Ocean',   meaning = 'Deniz birimi' },
        { key = 'king',    label = 'King',    meaning = 'Dedektif / komuta / özel birim' },
        { key = 'paul',    label = 'Paul',    meaning = 'Genel polis devriye birimi' },
        { key = 'tom',     label = 'Tom',     meaning = 'Trafik birimi' },
        { key = 'sam',     label = 'Sam',     meaning = 'Supervisor / sergeant birimi' },
        { key = 'william', label = 'William', meaning = 'Warrant / aranan şahıs birimi' },
        { key = 'xray',    label = 'X-Ray',   meaning = 'Sivil / gizli birim' },
        { key = 'zebra',   label = 'Zebra',   meaning = 'Özel trafik / supervisor / hızlı müdahale birimi' },
    },
}

-- IC cezaevi (Bolingbroke avlusu). Admin jail'den (x_admin) TAMAMEN ayrı.
Config.Prison = {
    Coords        = vector3(1679.05, 2513.71, 45.56),
    Radius        = 150.0,                              -- bu yarıçapın dışına çıkan içeri ışınlanır
    ReleaseCoords = vector3(1848.5, 2585.9, 45.67),     -- kapı önü
    MinMinutes    = 1,
    MaxMinutes    = 600,
}

Config.Fine = {
    MinAmount = 1,
    MaxAmount = 1000000,
    -- Ceza parası oyuncudan x_economy ledger'ı üzerinden DÜŞÜLÜR (reason:
    -- police_fine / police_arrest_fine) — devlete gider, faction kasasına
    -- GİRMEZ (gerçekçilik kararı). Ledger'da tam izlidir, sessiz yok ediş yok.
}

Config.Dispatch = {
    CallBlipSeconds  = 300,   -- 911/destek blip'i haritada bu kadar kalır
    PanicBlipSeconds = 600,   -- panik daha uzun ve kırmızı
    CitizenCooldown  = 30,    -- aynı oyuncu 30 sn'de bir /911 atabilir (spam)
    KeepClosedDays   = 14,    -- kapalı çağrılar bu süreden sonra temizlenebilir (manuel)
}

Config.Enforcement = {
    MaxTargetDistance = 4.0,   -- kelepçe/üst arama/yakalama için hedef mesafesi
    SeatDistance      = 8.0,   -- /araca için araç arama yarıçapı
}

-- ── Police Action Core (/police saha menüsü) ─────────────────────────────────
Config.PoliceActions = {
    -- Menüde listelenecek yakın hedef yarıçapları (client toplar, server HER
    -- aksiyonda kendi mesafe doğrulamasını AYRICA yapar — liste yalnız kolaylık)
    TargetRadius        = 8.0,
    VehicleRadius       = 8.0,
    -- Aksiyon rate limiti (MDC'ninkinden bağımsız sayaç, aynı mantık)
    RateLimit = { WindowSeconds = 10, MaxActions = 20, BlockSeconds = 30 },
    -- Kimlik kontrolünde hedefe "kimliğiniz kontrol edildi" bildirimi gitsin mi
    NotifyTargetOnIdCheck = true,
    -- Yetki haritası (MDC deseniyle aynı: 'member' | 'supervisor' | grade sayısı)
    Permissions = {
        access          = 'member',   -- /police menüsünü açma
        identity_check  = 'member',
        cuff            = 'member',
        uncuff          = 'member',
        escort          = 'member',
        vehicle_seat    = 'member',   -- araca bindir / araçtan indir
        search_person   = 'member',   -- üst arama (envanter görüntüleme)
        confiscate      = 'member',   -- eşya el koyma (sebep zorunlu)
        check_weapon    = 'member',   -- silah kontrolü (seri/sahip metadata)
        search_vehicle  = 'member',   -- plaka sorgu + araç dosyası
        view_mdc        = 'member',   -- menüden MDC kişi/araç profili açma
    },
}

-- ── MDC (Mobile Data Computer) ───────────────────────────────────────────────
Config.MDT = {
    CitizenSearchLimit = 20,
    RecordsPerProfile  = 50,
    ReportListLimit    = 50,
    NoteListLimit      = 30,
    LogListLimit       = 100,
    ReportNumberPrefix = 'RPT',
}

-- MDC yetki haritası: anahtar → gereken kademe.
--   'member'     : polis-tipli faction'ın HER görevdeki üyesi
--   'supervisor' : Config.SupervisorMinGrade+ / is_management / is_leader / owner
--   sayı         : en az bu grade (özel eşik istenirse)
-- Tüm kontroller SERVER-side yapılır; UI yalnız görünürlük için kopyasını alır.
Config.MDC = {
    Permissions = {
        access          = 'member',      -- MDC'yi açma
        search_citizen  = 'member',
        search_vehicle  = 'member',
        view_records    = 'member',
        create_report   = 'member',
        edit_own_report = 'member',
        edit_any_report = 'supervisor',  -- başkasının raporunu düzenleme/arşivleme
        create_bolo     = 'member',
        manage_bolo     = 'supervisor',  -- resolve/cancel
        create_warrant  = 'member',
        manage_warrant  = 'supervisor',  -- infaz/iptal
        create_note     = 'member',
        manage_note     = 'supervisor',  -- not kaldırma + supervisor-görünürlüklü notlar
        issue_fine      = 'member',      -- araç durdurma / vatandaş sorgusundan ceza kesme
        delete_record   = 'supervisor',  -- sabıka kaydı silme (gerekçeli)
        view_audit      = 'supervisor',  -- denetim logları sekmesi
    },
    -- Aksiyon rate limiti: pencere içinde fazlası → istek yutulur + şüpheli log
    RateLimit = {
        WindowSeconds = 10,
        MaxActions    = 25,
        BlockSeconds  = 30,   -- ihlal sonrası geçici blok
    },
}

-- x_admin seviye eşikleri (yalnız komutla zorlamalar)
Config.AdminPermissions = {
    policeforcesal  = 3,   -- /policesal — amir olmadan da hapisten çıkarma (admin)
    policeforceduty = 3,   -- /policeduty [id] off — birini görevden düşürme (admin)
}
