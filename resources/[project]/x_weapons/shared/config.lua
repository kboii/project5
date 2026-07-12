-- ============================================================
--  x_weapons  –  Shared Configuration
-- ============================================================

Config = {}

-- ── General ──────────────────────────────────────────────
Config.Debug              = true
Config.ResourceName       = GetCurrentResourceName()

-- ── External log bridge ──────────────────────────────────
-- When true, action logs are forwarded to exports.x_logs:LogWeapon.
-- Falls back to DB log on failure.
Config.UseExternalLogs    = false

-- ── Firing logs ──────────────────────────────────────────
Config.EnableFiringLogs        = true
-- Batch-write interval in milliseconds (reduces DB write frequency)
Config.FiringLogBatchInterval  = 5000

-- ── Weapon durability ────────────────────────────────────
Config.MaxDurability = 100

-- ── Serial / UID generation ───────────────────────────────
-- Prefix used in weapon_uid and clean serial numbers (e.g. "LS")
Config.DefaultSerialPrefix = 'LS'

-- NOT: license fallback listesi artık x_core/shared/config.lua'daki
-- Config.AdminLicenses (dict format) üzerinden tek bir yerden yönetiliyor.

-- ── Admin levels required per action ─────────────────────
-- Bridge.GetAdminLevel(source) must return >= this value for the action.
Config.AdminLevel = {
    GiveWeapon        = 2,
    WeaponInfo        = 2,
    SetSerial         = 4,
    SetSerialStatus   = 4,
    DestroyWeapon     = 4,
    WeaponHistory     = 2,
    ManageEvidence    = 3,
}

-- ── Rate-limit: max server-validated shots per second per weapon category ─
-- 50 % tolerance is applied server-side before exploit flag is raised.
Config.MaxShotsPerSecond = {
    handgun  = 6,
    smg      = 15,
    rifle    = 12,
    shotgun  = 2,
    sniper   = 1,
    melee    = 3,
    heavy    = 10,
    thrown   = 2,
    default  = 8,
}

-- ── Client ammo sync ─────────────────────────────────────
-- How often (ms) the client polls and reports current ammo to the server.
Config.AmmoSyncInterval = 1000

-- ── PD permission ────────────────────────────────────────
-- Permission string passed to Bridge.HasPolicePermission for evidence commands.
Config.PDPermission = 'pd_officer'

-- ── Server-side event rate limits ────────────────────────
Config.RateLimit = {
    EquipCooldownMs  = 3000,   -- minimum ms between equip events per source
    ReloadCooldownMs = 2000,   -- minimum ms between reload events per source
}

-- ── AllowedWeaponHashes ───────────────────────────────────
-- Populated automatically on resource start from the Weapons table.
-- Do not fill manually unless you want to override the auto-population.
Config.AllowedWeaponHashes = {}
