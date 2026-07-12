-- Register missing QBCore items used by x_fishing at resource start
local coreObject = nil
-- Try to get core object safely via exports; use pcall to avoid "No such export" errors
local ok, obj = pcall(function() return exports['qb-core']:GetCoreObject() end)
if ok and obj then coreObject = obj end

local function safeSetItem(key, def)
  if not coreObject or not coreObject.Shared then
    print('x_fishing: QBCore object not available to register items.')
    return false
  end
  local items = coreObject.Shared and coreObject.Shared.Items
  if not items then
    print('x_fishing: QBCore.Shared.Items not found; cannot register items.')
    return false
  end
  if items[key] then
    -- already exists
    return false
  end
  items[key] = def
  print(('x_fishing: registered item %s'):format(key))
  return true
end

-- List of required items inferred from config
local needed = {
  -- rods
  bamboo_rod = { label = 'Bambu Olta', weight = 1500, description = 'Basit bambu olta.', type = 'item', unique = false, useable = false, image = 'bamboo_rod.png' },
  carbon_rod = { label = 'Karbon Olta', weight = 1200, description = 'Gelişmiş karbon olta.', type = 'item', unique = true, useable = false, image = 'carbon_rod.png' },
  -- reels/lines/hooks
  basic_reel = { label = 'Ucuz Makara', weight = 800, description = 'Temel makara.', type = 'item', unique = false, useable = false, image = 'basic_reel.png' },
  thin_line = { label = 'İnce Misina', weight = 200, description = 'İnce misina, hafif balıklar için.', type = 'item', unique = false, useable = false, image = 'thin_line.png' },
  small_hook = { label = 'Küçük Kanca', weight = 50, description = 'Küçük kanca.', type = 'item', unique = false, useable = false, image = 'small_hook.png' },
  medium_hook = { label = 'Orta Kanca', weight = 80, description = 'Orta boy kanca.', type = 'item', unique = false, useable = false, image = 'medium_hook.png' },
  -- repair kits
  rod_repair_kit = { label = 'Olta Tamir Kiti', weight = 500, description = 'Temel tamir kiti.', type = 'item', unique = false, useable = false, image = 'rod_repair_kit.png' },
  rod_repair_kit_pro = { label = 'Profesyonel Tamir Kiti', weight = 700, description = 'Gelişmiş tamir kiti.', type = 'item', unique = false, useable = false, image = 'rod_repair_kit_pro.png' },
  -- baits
  worm = { label = 'Solucan', weight = 50, description = 'Canlı solucan.', type = 'item', unique = false, useable = false, image = 'worm.png' },
  shrimp = { label = 'Karides', weight = 70, description = 'Karides yem.', type = 'item', unique = false, useable = false, image = 'shrimp.png' },
  squid = { label = 'Kalamar', weight = 150, description = 'Kalamar yem.', type = 'item', unique = false, useable = false, image = 'squid.png' },
  fish_meat = { label = 'Balık Eti', weight = 200, description = 'Balık eti yem.', type = 'item', unique = false, useable = false, image = 'fish_meat.png' },
  fish_generic = { label = 'Balık', weight = 1000, description = 'Genel balık eşyası. İçerikte tür ve boy bilgisi bulunmaktadır.', type = 'item', unique = false, useable = false, image = 'fish_generic.png' },
  -- boat/license placeholder
  boat_license = { label = 'Tekne Ruhsatı', weight = 10, description = 'Küçük tekne kullanma ruhsatı.', type = 'item', unique = true, useable = false, image = 'boat_license.png' }
}

-- Add fish items from FishConfig if present
if FishConfig then
  for id, cfg in pairs(FishConfig) do
    local key = 'fish_' .. id
    if not needed[key] then
      needed[key] = { label = (cfg.displayName or id) .. ' (Balık)', weight = 1000, description = 'Yakalanan balık.', type = 'item', unique = false, useable = false, image = 'fish_generic.png' }
    end
  end
end

-- Try to register
if coreObject and coreObject.Shared and coreObject.Shared.Items then
  for k, v in pairs(needed) do
    safeSetItem(k, v)
  end
else
  print('x_fishing: Could not register items automatically - QBCore object not available at resource start. Items will be suggested for manual add in core items config.')
end

-- End of items.lua
