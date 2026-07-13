-- Define fishing regions with center coordinates, radius, NPC placement, and blip metadata
Regions = {
  river = {
    id = 'river',
    label = 'Nehir',
    x = -1500.0,
    y = 500.0,
    z = 10.0,
    radius = 800.0,
    npc = { x = -1490.0, y = 485.0, z = 10.0, h = 120.0, model = 's_m_y_fisher_01', scenario = 'WORLD_HUMAN_STAND_FISHING' },
    blip = { sprite = 68, color = 3, scale = 0.7 },
    prompt = 'E ile balık tut'
  },
  lake = {
    id = 'lake',
    label = 'Göl',
    x = 450.0,
    y = -1000.0,
    z = 28.0,
    radius = 400.0,
    npc = { x = 465.0, y = -1000.0, z = 28.0, h = 250.0, model = 's_m_y_fisher_01', scenario = 'WORLD_HUMAN_STAND_FISHING' },
    blip = { sprite = 68, color = 3, scale = 0.65 },
    prompt = 'E ile balık tut'
  },
  coast = {
    id = 'coast',
    label = 'Sahil',
    x = -2000.0,
    y = -500.0,
    z = 10.0,
    radius = 1200.0,
    npc = { x = -1980.0, y = -490.0, z = 10.0, h = 300.0, model = 's_m_y_fisher_01', scenario = 'WORLD_HUMAN_STAND_FISHING' },
    blip = { sprite = 68, color = 3, scale = 0.7 },
    prompt = 'E ile balık tut'
  },
  deep_sea = {
    id = 'deep_sea',
    label = 'Açık Deniz',
    x = 3500.0,
    y = 2500.0,
    z = 0.0,
    radius = 4000.0,
    npc = { x = 3490.0, y = 2480.0, z = 0.0, h = 90.0, model = 's_m_y_fisher_01', scenario = 'WORLD_HUMAN_STAND_FISHING' },
    blip = { sprite = 68, color = 3, scale = 0.6 },
    prompt = 'E ile balık tut'
  }
}
