-- GTA V ped prop mapping
-- propId matches SetPedPropIndex's second argument
-- drawable = -1 means "no prop" (cleared)

Props = {
    hat = {
        label         = 'Hat',
        propId        = 0,
        slot          = 'hat',
        cameraFocus   = 'head',
        storeCategory = 'hats',
    },
    glasses = {
        label         = 'Glasses',
        propId        = 1,
        slot          = 'glasses',
        cameraFocus   = 'face',
        storeCategory = 'glasses',
    },
    ears = {
        label         = 'Ears',
        propId        = 2,
        slot          = 'ears',
        cameraFocus   = 'head',
        storeCategory = 'accessories',
    },
    watch = {
        label         = 'Watch',
        propId        = 6,
        slot          = 'watch',
        cameraFocus   = 'hands',
        storeCategory = 'accessories',
    },
    bracelet = {
        label         = 'Bracelet',
        propId        = 7,
        slot          = 'bracelet',
        cameraFocus   = 'hands',
        storeCategory = 'accessories',
    },
}

-- Quick lookup: propId → slot key
PropIdToSlot = {}
for slot, def in pairs(Props) do
    PropIdToSlot[def.propId] = slot
end

-- Canonical head-to-toe display order (admin UI + shop sidebars)
CategoryOrder = {
    'hat', 'glasses', 'ears',            -- baş / yüz
    'mask',                              -- yüz maskesi
    'top', 'undershirt', 'torso',        -- üst gövde
    'accessory',                         -- boyun / zincir
    'armor', 'decals',                   -- taktik / overlay
    'bag',                               -- sırt
    'pants',                             -- alt gövde
    'watch', 'bracelet',                 -- eller
    'shoes',                             -- ayaklar
}
