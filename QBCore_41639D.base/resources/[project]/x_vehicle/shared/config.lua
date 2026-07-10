Config = {}

-- Genel
Config.Debug                    = true
Config.UseExternalLogs          = false
Config.UseInventory             = true
Config.UseEconomy               = true
Config.UseKeysAsItems           = true

-- Varsayilan araç değerleri
Config.DefaultFuel              = 100.0
Config.DefaultEngineHealth      = 1000.0
Config.DefaultBodyHealth        = 1000.0
Config.DefaultTankHealth        = 1000.0

-- Kayıt aralıkları
Config.SaveIntervalSeconds      = 60

-- Mesafe limitleri
Config.VehicleSpawnDistance     = 80.0
Config.KeyUseDistance           = 6.0
Config.LockDistance             = 8.0
Config.TransferDistance         = 5.0

-- Plaka / VIN prefix
Config.PlatePrefix              = 'LS'
Config.VinPrefix                = 'LSVIN'

-- Sistemler
Config.EnableMileage            = true
Config.EnableFuel               = true
Config.EnablePersistentDamage   = false
Config.EnableInsurance          = true
Config.EnableImpound            = true

-- Transfer minimum level (0 = devre dışı)
Config.MinLevelForVehicleTransfer = 3

-- Admin seviyeleri
-- NOT: license fallback listesi artık x_core/shared/config.lua'daki
-- Config.AdminLicenses (dict format) üzerinden tek bir yerden yönetiliyor.
Config.AdminLevel = {
    CreateVehicle   = 2,
    VehInfo         = 2,
    SetOwner        = 4,
    SetPlate        = 4,
    SetVin          = 5,
    DestroyVehicle  = 4,
    FixVehicle      = 3,
    SetFuel         = 3,
    ManageKeys      = 3,
    Impound         = 2,
    ReleaseImpound  = 2,
    MarkStolen      = 2,
    SaveVehPos      = 2,
    VehPos          = 2,
    GotoVehPos      = 3,
    ResetVehPos     = 4,
    FlushVehPos     = 3,
}

-- Insurance ücretleri (aylık)
Config.InsuranceFees = {
    basic    = 500,
    standard = 1200,
    premium  = 2500,
}
-- Insurance süresi (gün)
Config.InsuranceDays = 30

-- Impound varsayılan ücreti
Config.DefaultImpoundFee = 2500

-- Trunk/glovebox grid boyutları (araç sınıfına göre)
Config.TrunkGrid = {
    default    = { width = 10, height = 8, maxWeight = 50.0 },
    compact    = { width = 6,  height = 4, maxWeight = 20.0 },
    sedan      = { width = 8,  height = 6, maxWeight = 35.0 },
    suv        = { width = 10, height = 8, maxWeight = 60.0 },
    van        = { width = 12, height = 10, maxWeight = 100.0 },
    truck      = { width = 12, height = 10, maxWeight = 120.0 },
    motorcycle = { width = 4,  height = 2, maxWeight = 10.0 },
    emergency  = { width = 10, height = 8, maxWeight = 80.0 },
}
Config.GloveboxGrid = {
    default    = { width = 4, height = 3, maxWeight = 5.0 },
    motorcycle = { width = 2, height = 2, maxWeight = 2.0 },
}

-- Fuel tüketimi (km başına litre)
Config.FuelConsumptionPerKm = 0.08

-- Mileage: her state tick'te kaç metre gidilmiş sayılır (client gönderir)
Config.MileageUpdateDistance = 10.0

-- Impound lot koordinatları (ileride genişletilebilir)
Config.ImpoundLots = {
    main = { label = 'Ana Pound', x = 406.8, y = -1643.8, z = 29.3 },
}

-- PD permission
Config.PDPermission = 'pd_officer'

-- Araç pozisyon kalıcılığı / park / GPS locate
Config.VehiclePosition = {
    Enabled                      = true,
    SaveIntervalSeconds          = 60,
    BatchFlushIntervalSeconds    = 30,
    MinMoveDistance              = 5.0,
    MinHeadingChange             = 20.0,
    SaveOnPark                   = true,
    SaveOnDespawn                = true,
    SaveOnPlayerDropped          = true,
    SaveOnResourceStop           = true,
    SaveOccupiedVehicles         = true,
    SaveUnoccupiedVehicles       = true,
    MaxLocateDistance            = nil,
    AllowLocateOnlyOwnedVehicles = true,
    AllowLocateWithKeys          = false,
    UseLastParkingPositionForSpawn = true,
    FallbackToRegistryLastPosition = true,
    Debug                        = false,

    -- Geçerli sayılan Z aralığı; bunun dışı bozuk/eksen-dışı veri kabul edilir.
    MinZ = -200.0,
    MaxZ = 1000.0,

    -- Locate komutu rate limit (saniye) ve retry queue güvenliği
    LocateCooldownSeconds = 3.0,
    MaxRetryQueueSize     = 100,
}