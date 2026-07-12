-- ════════════════════════════════════════════════════════════════════════
-- x_inventory/shared/items.lua  —  item tanımları (client + server ortak)
-- Alanlar:
--   label, width, height, weight
--   stackable, maxStack, unique, usable, rotatable, transferable, droppable
--   container, containerGridWidth, containerGridHeight
--   metaFields (oluşturmada beklenen metadata anahtarları — bilgi amaçlı)
-- ════════════════════════════════════════════════════════════════════════
Items = {}

Items.List = {
    vehicle_key = {
        label = 'Araç Anahtarı', width = 1, height = 1, weight = 0.1,
        stackable = false, unique = false, rotatable = false,
        usable = false, transferable = true, droppable = true,
        metaFields = { 'vehicleUid', 'plate' },
    },
    money_cash = {
        label = 'Cash', width = 1, height = 1, weight = 0,
        stackable = true, maxStack = 10000, rotatable = false,
        -- Bu eşyanın adedinin KENDİSİ artık gerçek nakit bakiyesidir (bkz.
        -- x_economy/server/money.lua) — "kullanma" diye bir adım yok,
        -- dükkanlar/ATM/admin komutları doğrudan bu eşyanın miktarını
        -- okur/değiştirir. usable=false (elle tetiklenecek bir aksiyon yok).
        usable = false, transferable = true, droppable = true,
    },
    id_card = {
        label = 'ID Card', width = 2, height = 1, weight = 0.1,
        stackable = false, unique = true, rotatable = true,
        metaFields = { 'character_id', 'firstname', 'lastname', 'birthdate' },
    },
    phone = {
        label = 'Telefon', width = 1, height = 2, weight = 0.3,
        stackable = false, unique = true, rotatable = true, usable = true,
        -- device_id/phone_number x_phone provision'ında server tarafından yazılır;
        -- metadata yalnız GÖSTERİMDİR, otorite phone_devices tablosudur.
        metaFields = { 'device_id', 'phone_number', 'brand' },
    },
    radio = {
        label = 'Radio', width = 1, height = 2, weight = 0.5,
        stackable = false, rotatable = true, usable = true,
    },
    water = {
        label = 'Water Bottle', width = 1, height = 2, weight = 0.5,
        stackable = true, maxStack = 4, usable = true, rotatable = true,
    },
    sandwich = {
        label = 'Sandwich', width = 2, height = 1, weight = 0.4,
        stackable = true, maxStack = 3, usable = true, rotatable = true,
    },
    cigarette = {
        label = 'Cigarette', width = 1, height = 1, weight = 0.01,
        stackable = true, maxStack = 20, usable = true, rotatable = false,
    },
    lighter = {
        label = 'Lighter', width = 1, height = 1, weight = 0.1,
        stackable = false, rotatable = false, usable = true,
    },
    -- ── Tabancalar ────────────────────────────────────────────────────────
    weapon_pistol = {
        label = 'Tabanca', width = 3, height = 2, weight = 2.0,
        stackable = false, unique = true, rotatable = true, usable = true,
        equip = { slot = 'secondary_weapon', kind = 'weapon' },
    },
    weapon_combatpistol = {
        label = 'Combat Tabanca', width = 3, height = 2, weight = 2.1,
        stackable = false, unique = true, rotatable = true, usable = true,
        equip = { slot = 'secondary_weapon', kind = 'weapon' },
    },
    weapon_appistol = {
        label = 'AP Tabanca', width = 3, height = 2, weight = 1.8,
        stackable = false, unique = true, rotatable = true, usable = true,
        equip = { slot = 'secondary_weapon', kind = 'weapon' },
    },
    weapon_heavypistol = {
        label = 'Heavy Tabanca', width = 3, height = 2, weight = 2.3,
        stackable = false, unique = true, rotatable = true, usable = true,
        equip = { slot = 'secondary_weapon', kind = 'weapon' },
    },
    weapon_revolver = {
        label = 'Revolver', width = 3, height = 2, weight = 2.5,
        stackable = false, unique = true, rotatable = true, usable = true,
        equip = { slot = 'secondary_weapon', kind = 'weapon' },
    },
    weapon_snspistol = {
        label = 'SNS Tabanca', width = 3, height = 2, weight = 1.5,
        stackable = false, unique = true, rotatable = true, usable = true,
        equip = { slot = 'secondary_weapon', kind = 'weapon' },
    },
    weapon_pistol50 = {
        label = '.50 Tabanca', width = 3, height = 2, weight = 2.4,
        stackable = false, unique = true, rotatable = true, usable = true,
        equip = { slot = 'secondary_weapon', kind = 'weapon' },
    },
    -- ── SMG ──────────────────────────────────────────────────────────────
    weapon_microsmg = {
        label = 'Micro SMG', width = 4, height = 2, weight = 2.8,
        stackable = false, unique = true, rotatable = true, usable = true,
        equip = { slot = 'secondary_weapon', kind = 'weapon' },
    },
    weapon_smg = {
        label = 'SMG', width = 5, height = 2, weight = 3.2,
        stackable = false, unique = true, rotatable = true, usable = true,
        equip = { slot = 'primary_weapon', kind = 'weapon' },
    },
    weapon_machinepistol = {
        label = 'Makinalı Tabanca', width = 4, height = 2, weight = 2.6,
        stackable = false, unique = true, rotatable = true, usable = true,
        equip = { slot = 'secondary_weapon', kind = 'weapon' },
    },
    -- ── Tüfekler ─────────────────────────────────────────────────────────
    weapon_assaultrifle = {
        label = 'Otomatik Tüfek', width = 6, height = 2, weight = 4.0,
        stackable = false, unique = true, rotatable = true, usable = true,
        equip = { slot = 'primary_weapon', kind = 'weapon' },
    },
    weapon_carbinerifle = {
        label = 'Carbine Tüfek', width = 6, height = 2, weight = 3.8,
        stackable = false, unique = true, rotatable = true, usable = true,
        equip = { slot = 'primary_weapon', kind = 'weapon' },
    },
    weapon_rifle = {
        label = 'Tüfek', width = 5, height = 2, weight = 4.0,
        stackable = false, unique = true, rotatable = true, usable = true,
        equip = { slot = 'primary_weapon', kind = 'weapon' },
    },
    -- ── Av Tüfekleri ─────────────────────────────────────────────────────
    weapon_pumpshotgun = {
        label = 'Pompalı', width = 5, height = 2, weight = 4.5,
        stackable = false, unique = true, rotatable = true, usable = true,
        equip = { slot = 'primary_weapon', kind = 'weapon' },
    },
    weapon_sawnoffshotgun = {
        label = 'Kısa Namlulu Pompalı', width = 3, height = 2, weight = 3.2,
        stackable = false, unique = true, rotatable = true, usable = true,
        equip = { slot = 'secondary_weapon', kind = 'weapon' },
    },
    -- ── Keskin Nişancı ────────────────────────────────────────────────────
    weapon_sniperrifle = {
        label = 'Keskin Nişancı Tüfeği', width = 7, height = 2, weight = 6.5,
        stackable = false, unique = true, rotatable = true, usable = true,
        equip = { slot = 'primary_weapon', kind = 'weapon' },
    },
    -- ── Yakın Dövüş ───────────────────────────────────────────────────────
    weapon_knife = {
        label = 'Bıçak', width = 1, height = 3, weight = 0.6,
        stackable = false, unique = true, rotatable = true, usable = true,
        equip = { slot = 'melee_weapon', kind = 'weapon' },
    },
    weapon_bat = {
        label = 'Beyzbol Sopası', width = 1, height = 4, weight = 1.0,
        stackable = false, unique = true, rotatable = true, usable = true,
        equip = { slot = 'melee_weapon', kind = 'weapon' },
    },
    weapon_crowbar = {
        label = 'Levye', width = 1, height = 4, weight = 1.5,
        stackable = false, unique = true, rotatable = true, usable = true,
        equip = { slot = 'melee_weapon', kind = 'weapon' },
    },
    -- ── Mermi ─────────────────────────────────────────────────────────────
    ammo_9mm = {
        label = '9mm Mermi', width = 1, height = 1, weight = 0.02,
        stackable = true, maxStack = 50, rotatable = false,
    },
    ammo_45acp = {
        label = '.45 ACP Mermi', width = 1, height = 1, weight = 0.025,
        stackable = true, maxStack = 50, rotatable = false,
    },
    ammo_357 = {
        label = '.357 Mermi', width = 1, height = 1, weight = 0.025,
        stackable = true, maxStack = 50, rotatable = false,
    },
    ammo_12g = {
        label = '12 Gauge Saçma', width = 1, height = 1, weight = 0.05,
        stackable = true, maxStack = 30, rotatable = false,
    },
    ammo_556 = {
        label = '5.56mm Mermi', width = 1, height = 1, weight = 0.015,
        stackable = true, maxStack = 60, rotatable = false,
    },
    ammo_762 = {
        label = '7.62mm Mermi', width = 1, height = 1, weight = 0.02,
        stackable = true, maxStack = 60, rotatable = false,
    },
    evidence_bag = {
        label = 'Evidence Bag', width = 2, height = 2, weight = 0.1,
        stackable = false, unique = true, rotatable = true,
        container = true, containerGridWidth = 4, containerGridHeight = 4,
        metaFields = { 'case_id', 'sealed_by', 'contents' },
    },
    note = {
        label = 'Note', width = 1, height = 1, weight = 0.01,
        stackable = false, unique = true, usable = true,
        metaFields = { 'text', 'author' },
    },
    key = {
        label = 'Key', width = 1, height = 1, weight = 0.05,
        stackable = false, unique = true, usable = true,
        metaFields = { 'key_type', 'target_id' },
    },
    backpack_small = {
        label = 'Small Backpack', width = 3, height = 3, weight = 1.2,
        stackable = false, unique = true, rotatable = true,
        container = true, containerGridWidth = 5, containerGridHeight = 4,
        equip = { slot = 'bag', kind = 'component', gta = 5 },
        defaultMetadata = { drawableId = 1, textureId = 0, paletteId = 0 },
    },
    backpack_large = {
        label = 'Large Backpack', width = 4, height = 4, weight = 2.0,
        stackable = false, unique = true, rotatable = true,
        container = true, containerGridWidth = 7, containerGridHeight = 6,
        equip = { slot = 'bag', kind = 'component', gta = 5 },
        defaultMetadata = { drawableId = 44, textureId = 0, paletteId = 0 },
    },

    -- ── Giyilebilir kıyafetler (equip + GTA component/prop) ───────────────
    -- metadata: component için drawableId/textureId/paletteId, prop için drawableId/textureId
    clothing_cap = {
        label = 'Cap', width = 2, height = 1, weight = 0.15,
        stackable = false, unique = true, rotatable = true,
        equip = { slot = 'hat', kind = 'prop', gta = 0 },
        defaultMetadata = { drawableId = 5, textureId = 0 },
    },
    clothing_glasses = {
        label = 'Sunglasses', width = 2, height = 1, weight = 0.05,
        stackable = false, unique = true, rotatable = true,
        equip = { slot = 'glasses', kind = 'prop', gta = 1 },
        defaultMetadata = { drawableId = 5, textureId = 0 },
    },
    clothing_mask = {
        label = 'Mask', width = 1, height = 1, weight = 0.1,
        stackable = false, unique = true,
        equip = { slot = 'mask', kind = 'component', gta = 1 },
        defaultMetadata = { drawableId = 52, textureId = 0, paletteId = 0 },
    },
    clothing_chain = {
        label = 'Chain', width = 1, height = 1, weight = 0.1,
        stackable = false, unique = true,
        equip = { slot = 'neck', kind = 'component', gta = 7 },
        defaultMetadata = { drawableId = 1, textureId = 0, paletteId = 0 },
    },
    clothing_jacket = {
        label = 'Jacket', width = 3, height = 3, weight = 0.8,
        stackable = false, unique = true,
        equip = { slot = 'top', kind = 'component', gta = 11 },
        defaultMetadata = { drawableId = 16, textureId = 0, paletteId = 0 },
    },
    clothing_tshirt = {
        label = 'T-Shirt', width = 2, height = 2, weight = 0.3, rotatable = true,
        stackable = false, unique = true,
        equip = { slot = 'undershirt', kind = 'component', gta = 8 },
        defaultMetadata = { drawableId = 15, textureId = 0, paletteId = 0 },
    },
    clothing_armor = {
        label = 'Body Armor', width = 3, height = 3, weight = 3.0,
        stackable = false, unique = true,
        equip = { slot = 'armor', kind = 'component', gta = 9 },
        defaultMetadata = { drawableId = 1, textureId = 0, paletteId = 0 },
    },
    clothing_gloves = {
        label = 'Gloves', width = 1, height = 1, weight = 0.1,
        stackable = false, unique = true,
        equip = { slot = 'gloves', kind = 'component', gta = 3 },
        defaultMetadata = { drawableId = 25, textureId = 0, paletteId = 0 },
    },
    clothing_pants = {
        label = 'Pants', width = 2, height = 3, weight = 0.5, rotatable = true,
        stackable = false, unique = true,
        equip = { slot = 'pants', kind = 'component', gta = 4 },
        defaultMetadata = { drawableId = 10, textureId = 0, paletteId = 0 },
    },
    clothing_shoes = {
        label = 'Shoes', width = 2, height = 1, weight = 0.6, rotatable = true,
        stackable = false, unique = true,
        equip = { slot = 'shoes', kind = 'component', gta = 6 },
        defaultMetadata = { drawableId = 10, textureId = 0, paletteId = 0 },
    },
    clothing_watch = {
        label = 'Watch', width = 1, height = 1, weight = 0.1,
        stackable = false, unique = true,
        equip = { slot = 'watch', kind = 'prop', gta = 6 },
        defaultMetadata = { drawableId = 5, textureId = 0 },
    },
    clothing_bracelet = {
        label = 'Bracelet', width = 1, height = 1, weight = 0.05,
        stackable = false, unique = true,
        equip = { slot = 'bracelet', kind = 'prop', gta = 7 },
        defaultMetadata = { drawableId = 2, textureId = 0 },
    },
}

-- Tanım getir (yoksa nil)
function Items.Get(name)
    return Items.List[name]
end

-- Varsayılanlarla normalize edilmiş tanım (eksik alanlar için güvenli okuma)
function Items.GetSafe(name)
    local d = Items.List[name]
    if not d then return nil end
    return {
        name        = name,
        label       = d.label or name,
        width       = d.width or 1,
        height      = d.height or 1,
        weight      = d.weight or 0,
        stackable   = d.stackable or false,
        maxStack    = d.maxStack or 1,
        unique      = d.unique or false,
        usable      = d.usable or false,
        rotatable   = d.rotatable or false,
        transferable = (d.transferable ~= false),
        droppable   = (d.droppable ~= false),
        container   = d.container or false,
        containerGridWidth  = d.containerGridWidth or 0,
        containerGridHeight = d.containerGridHeight or 0,
        metaFields  = d.metaFields or {},
        equip       = d.equip,                       -- { slot, kind, gta } veya nil
        defaultMetadata = d.defaultMetadata,         -- equip oluşturmada metadata yoksa
    }
end
