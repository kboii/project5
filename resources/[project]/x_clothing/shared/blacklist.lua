-- Blacklisted clothing items.
-- Server checks this before allowing purchase; client never sees them removed
-- from sliders, but the purchase will be rejected server-side.
--
-- Structure:  Blacklist[category][drawable] = { reason, adminOnly, shopRestriction }
-- shopRestriction: nil = blocked everywhere, 'tactical_shop' = only allowed in that shop

Blacklist = {}

-- ── Body armor ───────────────────────────────────────────────────────────────
-- Armor drawable 3+ are police vests — only buyable at tactical_shop
Blacklist['armor'] = {}
for i = 3, 20 do
    Blacklist['armor'][i] = { reason = 'police_armor', shopRestriction = 'tactical_shop' }
end

-- ── Police/EMS uniform tops (component 11) ───────────────────────────────────
-- Drawables 55–62 on male FreeModeCharacter are LSPD/government uniform tops
Blacklist['top'] = {}
for i = 55, 62 do
    Blacklist['top'][i] = { reason = 'police_uniform', adminOnly = true }
end

-- ── Mask — clown/panic mask blocked in regular stores ────────────────────────
-- These can only be bought at mask_shop
Blacklist['mask'] = {}
for i = 60, 70 do
    Blacklist['mask'][i] = { reason = 'restricted_mask', shopRestriction = 'mask_shop' }
end

-- ── Admin-only items ─────────────────────────────────────────────────────────
-- Example: hat drawable 100+ are dev/admin hats
Blacklist['hat'] = {}
for i = 100, 200 do
    Blacklist['hat'][i] = { reason = 'admin_only', adminOnly = true }
end

-- ── Helper ───────────────────────────────────────────────────────────────────

-- Returns blacklist entry or nil.
-- `shopType`  — the shop where the purchase is attempted (string)
-- `isAdmin`   — whether the buyer has admin rights
function CheckBlacklist(category, drawable, shopType, isAdmin)
    local catList = Blacklist[category]
    if not catList then return nil end

    local entry = catList[drawable]
    if not entry then return nil end

    -- Admins can bypass adminOnly items
    if entry.adminOnly and isAdmin then return nil end

    -- shopRestriction: allowed if buying at the restricted shop
    if entry.shopRestriction and entry.shopRestriction == shopType then return nil end

    return entry  -- blocked
end
