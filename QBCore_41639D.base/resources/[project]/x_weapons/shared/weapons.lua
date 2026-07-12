-- ============================================================
--  x_weapons  –  Weapon Definitions
-- ============================================================
-- Each key is the GTA V weapon hash string (uppercase).
-- Fields:
--   label                  – Human-readable name
--   category               – handgun / smg / rifle / shotgun / sniper / melee / heavy / thrown
--   caliber                – Ammo caliber string (matches serial prefix & ammo items)
--   ammoItem               – Inventory item name for ammo (nil for melee)
--   inventoryItem          – Inventory item name for the weapon itself
--   width / height         – Inventory grid size
--   weight                 – Item weight (kg)
--   durabilityLossPerShot  – Durability subtracted per shot/use
--   allowed                – Whether this weapon can be created via x_weapons
-- ============================================================

Weapons = {}

-- ── Handguns ─────────────────────────────────────────────

Weapons['WEAPON_PISTOL'] = {
    label                 = 'Pistol',
    category              = 'handgun',
    caliber               = '9mm',
    ammoItem              = 'ammo_9mm',
    inventoryItem         = 'weapon_pistol',
    width                 = 3,
    height                = 2,
    weight                = 2.0,
    durabilityLossPerShot = 0.02,
    allowed               = true,
}

Weapons['WEAPON_COMBATPISTOL'] = {
    label                 = 'Combat Pistol',
    category              = 'handgun',
    caliber               = '9mm',
    ammoItem              = 'ammo_9mm',
    inventoryItem         = 'weapon_combatpistol',
    width                 = 3,
    height                = 2,
    weight                = 2.1,
    durabilityLossPerShot = 0.02,
    allowed               = true,
}

Weapons['WEAPON_APPISTOL'] = {
    label                 = 'AP Pistol',
    category              = 'handgun',
    caliber               = '9mm',
    ammoItem              = 'ammo_9mm',
    inventoryItem         = 'weapon_appistol',
    width                 = 3,
    height                = 2,
    weight                = 1.8,
    durabilityLossPerShot = 0.025,
    allowed               = true,
}

Weapons['WEAPON_HEAVYPISTOL'] = {
    label                 = 'Heavy Pistol',
    category              = 'handgun',
    caliber               = '.45acp',
    ammoItem              = 'ammo_45acp',
    inventoryItem         = 'weapon_heavypistol',
    width                 = 3,
    height                = 2,
    weight                = 2.3,
    durabilityLossPerShot = 0.03,
    allowed               = true,
}

Weapons['WEAPON_REVOLVER'] = {
    label                 = 'Revolver',
    category              = 'handgun',
    caliber               = '.357',
    ammoItem              = 'ammo_357',
    inventoryItem         = 'weapon_revolver',
    width                 = 3,
    height                = 2,
    weight                = 2.5,
    durabilityLossPerShot = 0.015,
    allowed               = true,
}

Weapons['WEAPON_SNSPISTOL'] = {
    label                 = 'SNS Pistol',
    category              = 'handgun',
    caliber               = '9mm',
    ammoItem              = 'ammo_9mm',
    inventoryItem         = 'weapon_snspistol',
    width                 = 2,
    height                = 2,
    weight                = 1.5,
    durabilityLossPerShot = 0.025,
    allowed               = true,
}

Weapons['WEAPON_PISTOL50'] = {
    label                 = '.50 Pistol',
    category              = 'handgun',
    caliber               = '.50ae',
    ammoItem              = 'ammo_50ae',
    inventoryItem         = 'weapon_pistol50',
    width                 = 3,
    height                = 2,
    weight                = 2.6,
    durabilityLossPerShot = 0.03,
    allowed               = true,
}

-- ── SMGs ──────────────────────────────────────────────────

Weapons['WEAPON_MICROSMG'] = {
    label                 = 'Micro SMG',
    category              = 'smg',
    caliber               = '9mm',
    ammoItem              = 'ammo_9mm',
    inventoryItem         = 'weapon_microsmg',
    width                 = 4,
    height                = 2,
    weight                = 2.8,
    durabilityLossPerShot = 0.015,
    allowed               = true,
}

Weapons['WEAPON_SMG'] = {
    label                 = 'SMG',
    category              = 'smg',
    caliber               = '9mm',
    ammoItem              = 'ammo_9mm',
    inventoryItem         = 'weapon_smg',
    width                 = 5,
    height                = 2,
    weight                = 3.2,
    durabilityLossPerShot = 0.015,
    allowed               = true,
}

Weapons['WEAPON_MACHINEPISTOL'] = {
    label                 = 'Machine Pistol',
    category              = 'smg',
    caliber               = '9mm',
    ammoItem              = 'ammo_9mm',
    inventoryItem         = 'weapon_machinepistol',
    width                 = 3,
    height                = 2,
    weight                = 2.4,
    durabilityLossPerShot = 0.018,
    allowed               = true,
}

-- ── Rifles ────────────────────────────────────────────────

Weapons['WEAPON_ASSAULTRIFLE'] = {
    label                 = 'Assault Rifle',
    category              = 'rifle',
    caliber               = '7.62mm',
    ammoItem              = 'ammo_762',
    inventoryItem         = 'weapon_assaultrifle',
    width                 = 6,
    height                = 2,
    weight                = 4.0,
    durabilityLossPerShot = 0.01,
    allowed               = true,
}

Weapons['WEAPON_CARBINERIFLE'] = {
    label                 = 'Carbine Rifle',
    category              = 'rifle',
    caliber               = '5.56mm',
    ammoItem              = 'ammo_556',
    inventoryItem         = 'weapon_carbinerifle',
    width                 = 6,
    height                = 2,
    weight                = 3.8,
    durabilityLossPerShot = 0.01,
    allowed               = true,
}

Weapons['WEAPON_SPECIALCARBINE'] = {
    label                 = 'Special Carbine',
    category              = 'rifle',
    caliber               = '5.56mm',
    ammoItem              = 'ammo_556',
    inventoryItem         = 'weapon_specialcarbine',
    width                 = 6,
    height                = 2,
    weight                = 3.9,
    durabilityLossPerShot = 0.01,
    allowed               = true,
}

Weapons['WEAPON_BULLPUPRIFLE'] = {
    label                 = 'Bullpup Rifle',
    category              = 'rifle',
    caliber               = '5.56mm',
    ammoItem              = 'ammo_556',
    inventoryItem         = 'weapon_bullpuprifle',
    width                 = 5,
    height                = 2,
    weight                = 3.5,
    durabilityLossPerShot = 0.012,
    allowed               = true,
}

-- ── Shotguns ──────────────────────────────────────────────

Weapons['WEAPON_PUMPSHOTGUN'] = {
    label                 = 'Pump Shotgun',
    category              = 'shotgun',
    caliber               = '12g',
    ammoItem              = 'ammo_12g',
    inventoryItem         = 'weapon_pumpshotgun',
    width                 = 5,
    height                = 2,
    weight                = 4.5,
    durabilityLossPerShot = 0.05,
    allowed               = true,
}

Weapons['WEAPON_SAWNOFFSHOTGUN'] = {
    label                 = 'Sawn-Off Shotgun',
    category              = 'shotgun',
    caliber               = '12g',
    ammoItem              = 'ammo_12g',
    inventoryItem         = 'weapon_sawnoffshotgun',
    width                 = 3,
    height                = 2,
    weight                = 3.2,
    durabilityLossPerShot = 0.06,
    allowed               = true,
}

Weapons['WEAPON_BULLPUPSHOTGUN'] = {
    label                 = 'Bullpup Shotgun',
    category              = 'shotgun',
    caliber               = '12g',
    ammoItem              = 'ammo_12g',
    inventoryItem         = 'weapon_bullpupshotgun',
    width                 = 4,
    height                = 2,
    weight                = 4.0,
    durabilityLossPerShot = 0.04,
    allowed               = true,
}

-- ── Snipers ───────────────────────────────────────────────

Weapons['WEAPON_SNIPERRIFLE'] = {
    label                 = 'Sniper Rifle',
    category              = 'sniper',
    caliber               = '7.62mm',
    ammoItem              = 'ammo_762',
    inventoryItem         = 'weapon_sniperrifle',
    width                 = 7,
    height                = 2,
    weight                = 6.5,
    durabilityLossPerShot = 0.008,
    allowed               = true,
}

Weapons['WEAPON_HEAVYSNIPER'] = {
    label                 = 'Heavy Sniper',
    category              = 'sniper',
    caliber               = '.50bmg',
    ammoItem              = 'ammo_50bmg',
    inventoryItem         = 'weapon_heavysniper',
    width                 = 8,
    height                = 2,
    weight                = 8.0,
    durabilityLossPerShot = 0.006,
    allowed               = true,
}

-- ── Melee ─────────────────────────────────────────────────

Weapons['WEAPON_KNIFE'] = {
    label                 = 'Knife',
    category              = 'melee',
    caliber               = 'none',
    ammoItem              = nil,
    inventoryItem         = 'weapon_knife',
    width                 = 1,
    height                = 3,
    weight                = 0.6,
    durabilityLossPerShot = 0.01,
    allowed               = true,
}

Weapons['WEAPON_BAT'] = {
    label                 = 'Baseball Bat',
    category              = 'melee',
    caliber               = 'none',
    ammoItem              = nil,
    inventoryItem         = 'weapon_bat',
    width                 = 1,
    height                = 4,
    weight                = 1.0,
    durabilityLossPerShot = 0.02,
    allowed               = true,
}

Weapons['WEAPON_CROWBAR'] = {
    label                 = 'Crowbar',
    category              = 'melee',
    caliber               = 'none',
    ammoItem              = nil,
    inventoryItem         = 'weapon_crowbar',
    width                 = 1,
    height                = 4,
    weight                = 1.5,
    durabilityLossPerShot = 0.01,
    allowed               = true,
}

Weapons['WEAPON_NIGHTSTICK'] = {
    label                 = 'Nightstick',
    category              = 'melee',
    caliber               = 'none',
    ammoItem              = nil,
    inventoryItem         = 'weapon_nightstick',
    width                 = 1,
    height                = 3,
    weight                = 0.8,
    durabilityLossPerShot = 0.008,
    allowed               = true,
}

-- ── Heavy ─────────────────────────────────────────────────

Weapons['WEAPON_GRENADELAUNCHER'] = {
    label                 = 'Grenade Launcher',
    category              = 'heavy',
    caliber               = '40mm',
    ammoItem              = 'ammo_40mm',
    inventoryItem         = 'weapon_grenadelauncher',
    width                 = 6,
    height                = 3,
    weight                = 7.0,
    durabilityLossPerShot = 0.08,
    allowed               = false,   -- admin-only by default
}

-- ──────────────────────────────────────────────────────────
--  Helper Functions (shared, available on both sides)
-- ──────────────────────────────────────────────────────────

--- Return the hash key and definition for a weapon by its inventory item name.
---@param itemName string
---@return string|nil weaponHash, table|nil def
function GetWeaponByItemName(itemName)
    for hash, def in pairs(Weapons) do
        if def.inventoryItem == itemName then
            return hash, def
        end
    end
    return nil, nil
end

--- Return whether a weapon hash is registered and allowed.
---@param weaponHash string
---@return boolean
function IsWeaponAllowed(weaponHash)
    local def = Weapons[weaponHash]
    return def ~= nil and def.allowed == true
end

--- Return the caliber for a weapon hash, or 'none'.
---@param weaponHash string
---@return string
function GetWeaponCaliber(weaponHash)
    local def = Weapons[weaponHash]
    return (def and def.caliber) or 'none'
end
