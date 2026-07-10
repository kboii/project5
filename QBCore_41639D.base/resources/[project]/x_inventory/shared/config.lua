Config = {}
Config.Debug = true   -- set false in production

-- ════════════════════════════════════════════════════════════════════════
-- VARSAYILAN INVENTORY BOYUTLARI  { genişlik, yükseklik, maxWeight(kg) }
-- container boyutu item tanımından (containerGridWidth/Height) gelir.
-- ════════════════════════════════════════════════════════════════════════
Config.DefaultSizes = {
    character        = { w = 10, h = 7,  weight = 40.0 },
    vehicle_trunk    = { w = 10, h = 8,  weight = 120.0 },
    vehicle_glovebox = { w = 4,  h = 3,  weight = 8.0 },
    property         = { w = 12, h = 10, weight = 500.0 },
    business         = { w = 12, h = 10, weight = 500.0 },
    faction          = { w = 12, h = 10, weight = 500.0 },
    evidence         = { w = 8,  h = 8,  weight = 200.0 },
    container        = { w = 5,  h = 5,  weight = 25.0 },  -- item def ezer
    drop             = { w = 4,  h = 4,  weight = 50.0 },
    pockets          = { w = 4,  h = 3,  weight = 5.0 },
}

-- ════════════════════════════════════════════════════════════════════════
-- EKİPMAN SLOTLARI  (UI sırası + GTA mapping + tip doğrulama)
--   kind: 'component' | 'prop' | 'weapon'
--   gta : component index ya da prop index (weapon'da yok)
-- ════════════════════════════════════════════════════════════════════════
Config.EquipSlots = {
    -- üst gövde / aksesuar
    { id = 'hat',        label = 'Şapka',     kind = 'prop',      gta = 0 },
    { id = 'glasses',    label = 'Gözlük',    kind = 'prop',      gta = 1 },
    { id = 'mask',       label = 'Maske',     kind = 'component', gta = 1 },
    { id = 'ears',       label = 'Kulaklık',  kind = 'prop',      gta = 2 },
    { id = 'neck',       label = 'Kolye',     kind = 'component', gta = 7 },
    { id = 'top',        label = 'Üst/Ceket', kind = 'component', gta = 11 },
    { id = 'undershirt', label = 'İç Giyim',  kind = 'component', gta = 8 },
    { id = 'armor',      label = 'Zırh',      kind = 'component', gta = 9 },
    { id = 'gloves',     label = 'Eldiven',   kind = 'component', gta = 3 },
    { id = 'bag',        label = 'Çanta',     kind = 'component', gta = 5 },
    { id = 'pants',      label = 'Pantolon',  kind = 'component', gta = 4 },
    { id = 'shoes',      label = 'Ayakkabı',  kind = 'component', gta = 6 },
    { id = 'watch',      label = 'Saat',      kind = 'prop',      gta = 6 },
    { id = 'bracelet',   label = 'Bileklik',  kind = 'prop',      gta = 7 },
    -- silahlar
    { id = 'primary_weapon',   label = 'Primary',   kind = 'weapon' },
    { id = 'secondary_weapon', label = 'Secondary', kind = 'weapon' },
    { id = 'melee_weapon',     label = 'Melee',     kind = 'weapon' },
}

-- slot id -> tanım (hızlı erişim)
Config.EquipSlotById = {}
for _, s in ipairs(Config.EquipSlots) do Config.EquipSlotById[s.id] = s end

-- Kıyafet çıkarılınca (strip) component'e uygulanacak "çıplak" drawable değeri.
-- Bir component'in mevcut drawable'ı bu değilse "üstünde bir şey var" kabul edilir.
-- (Değerler freemode için makul varsayılanlar; istersen ayarla.)
Config.NakedComponent = {
    [1]  = 0,    -- mask
    [3]  = 15,   -- arms/gloves
    [4]  = 21,   -- pants (iç çamaşır)
    [5]  = 0,    -- bag
    [6]  = 34,   -- shoes (çıplak ayak)
    [7]  = 0,    -- neck
    [8]  = 15,   -- undershirt (çıplak göğüs)
    [9]  = 0,    -- armor
    [11] = 15,   -- top/jacket (çıplak)
}

-- Geçerli owner tipleri
Config.OwnerTypes = {
    'character', 'vehicle_trunk', 'vehicle_glovebox', 'property',
    'business', 'faction', 'evidence', 'container', 'drop',
}

-- ════════════════════════════════════════════════════════════════════════
-- MESAFE KONTROLLERİ (metre)
-- ════════════════════════════════════════════════════════════════════════
Config.Distances = {
    giveItem    = 3.0,
    dropPickup  = 3.0,
    openExternal = 3.0,  -- vehicle/property/drop gibi dış inventory açma
}

-- ════════════════════════════════════════════════════════════════════════
-- DROP
-- ════════════════════════════════════════════════════════════════════════
Config.Drop = {
    despawnMinutes = 30,  -- boş/eski droplar bu süre sonra pasifleşir (0 = kapalı)
}

-- ════════════════════════════════════════════════════════════════════════
-- ADMIN
-- NOT: license fallback listesi artık x_core/shared/config.lua'daki
-- Config.AdminLicenses (dict format) üzerinden tek bir yerden yönetiliyor.
-- ════════════════════════════════════════════════════════════════════════

Config.CommandPerms = {
    ainv            = 2,
    giveadminitem   = 4,
    removeadminitem = 4,
    clearinv        = 6,
    iteminfo        = 2,
}

-- ════════════════════════════════════════════════════════════════════════
-- LOGGING — ileride x_logs aktif olunca true yap
-- ════════════════════════════════════════════════════════════════════════
Config.UseExternalLogs = false  -- true -> exports.x_logs:LogInventory(data)

-- ════════════════════════════════════════════════════════════════════════
-- DİĞER
-- ════════════════════════════════════════════════════════════════════════
Config.Settings = {
    lockTimeoutMs   = 3000,  -- inventory lock alma üst beklemesi
    saveDebounceMs  = 0,     -- 0 = anında yaz (her mutasyonda)
    maxAmountPerOp  = 100000,
}
