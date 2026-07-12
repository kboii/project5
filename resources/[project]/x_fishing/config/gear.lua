-- Sample gear definitions
GearConfig = {
  rods = {
    ['bamboo_rod'] = {
      id = 'bamboo_rod',
      displayName = 'Bambu Olta',
      type = 'rod',
      level_required = 1,
      stats = {
        durability = 60,
        cast_distance = 1.0,
        control = 0.8,
        miss_chance_reduction = 0.0,
        minigame_ease = 0.9
      },
      repair_item = 'rod_repair_kit',
      price = 50
    },
    ['carbon_rod'] = {
      id = 'carbon_rod',
      displayName = 'Karbon Olta',
      type = 'rod',
      level_required = 10,
      stats = {
        durability = 120,
        cast_distance = 1.5,
        control = 1.2,
        miss_chance_reduction = 0.15,
        minigame_ease = 1.1
      },
      repair_item = 'rod_repair_kit_pro',
      price = 1500
    }
  },
  reels = {
    ['basic_reel'] = {
      id = 'basic_reel',
      displayName = 'Ucuz Makara',
      retrieve_speed = 1.0,
      break_chance_reduction = 0.0,
      minigame_bonus = 1.0,
      price = 100
    }
  },
  lines = {
    ['thin_line'] = {
      id = 'thin_line',
      displayName = 'İnce Misina',
      max_fish_weight = 20.0,
      break_chance_modifier = 1.2,
      price = 30
    }
  },
  hooks = {
    ['small_hook'] = { id = 'small_hook', displayName = 'Küçük Kanca', size = 'small' },
    ['medium_hook'] = { id = 'medium_hook', displayName = 'Orta Kanca', size = 'medium' }
  }
}
