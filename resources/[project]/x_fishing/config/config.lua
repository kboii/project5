-- x_fishing config
Config = {}

-- Framework used by this server. Keep as 'QBCore'.
Config.Framework = 'QBCore'

-- Resource name of the UI framework used for NUI rendering (as requested)
Config.XUIResource = 'x_ui'

-- XP and reward multipliers
Config.XP = {
  baseMultiplier = 1.0
}

-- Min/Max sane bounds for server-side validation
Config.Sanity = {
  maxFishWeight = 500.0, -- kg
  maxFishSize = 500.0, -- cm
}

-- Debug mode for verbose server-side logs
Config.Debug = false

-- Blip definitions for fishing hubs / shops (displayed on client)
Config.Blips = {
  { name = 'Balıkçılık Mağazası', x = -1834.0, y = -1226.0, z = 13.0, sprite = 68, color = 3 }
}

-- Shop NPC interaction metadata
Config.ShopNPC = {
  x = -1834.0,
  y = -1226.0,
  z = 13.0,
  h = 150.0,
  model = 's_m_y_fisher_01',
  prompt = 'E ile mağazaya gir',
  scenario = 'WORLD_HUMAN_STAND_MOBILE'
}

-- Interaction distance tuning for the fishing shop and region prompts
Config.ShopInteractionRadius = 10.0
Config.RegionInteractionRadiusMultiplier = 0.04

-- Basic fishing shop catalog (used by /balik magaza and NUI purchase flow)
Config.ShopItems = {
  worm = { label = 'Solucan', price = 25, amount = 5, category = 'bait', description = 'Canlı solucan, levrek ve yayın balıkları için.' },
  shrimp = { label = 'Karides', price = 45, amount = 4, category = 'bait', description = 'Yağmur ve sisli hava için karides.' },
  squid = { label = 'Kalamar', price = 80, amount = 3, category = 'bait', description = 'Derin su balıkları için etkili kalamar yem.' },
  fish_meat = { label = 'Balık Eti', price = 60, amount = 4, category = 'bait', description = 'Ağır balıklar için güçlü yem.' },
  bamboo_rod = { label = 'Bambu Olta', price = 350, amount = 1, category = 'rod', description = 'Yeni başlayanlar için dayanıklı olta.' },
  carbon_rod = { label = 'Karbon Olta', price = 1500, amount = 1, category = 'rod', description = 'Daha iyi kontrol ve daha uzun atış mesafesi.' },
  basic_reel = { label = 'Ucuz Makara', price = 180, amount = 1, category = 'reel', description = 'Temel makara, çekiş hızını artırır.' },
  thin_line = { label = 'İnce Misina', price = 80, amount = 1, category = 'line', description = 'Daha hafif balıklar için ince misina.' },
  small_hook = { label = 'Küçük Kanca', price = 35, amount = 1, category = 'hook', description = 'Küçük balıklar için uygun kanca.' },
  medium_hook = { label = 'Orta Kanca', price = 65, amount = 1, category = 'hook', description = 'En popüler orta boy kanca.' },
  rod_repair_kit = { label = 'Olta Tamir Kiti', price = 220, amount = 1, category = 'kit', description = 'Olta/yem ekipmanını tamir etmek için.' },
  rod_repair_kit_pro = { label = 'Profesyonel Tamir Kiti', price = 420, amount = 1, category = 'kit', description = 'Daha hızlı ve yüksek kalite tamir.' },
}

-- Server-side anti-spam: cooldown between casts (seconds)
Config.Cooldown = {
  cast_seconds = 5
}

-- Default gear durability values (used when creating gear entries)
Config.Defaults = {
  rod_durability = 100,
  reel_durability = 100,
  line_durability = 100,
  hook_durability = 100
}
