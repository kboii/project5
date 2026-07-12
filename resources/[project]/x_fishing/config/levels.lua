-- Levels configuration: XP thresholds (cumulative) and unlocks
Levels = Levels or {}

-- xp needed to reach next level from current
function Levels.XPForLevel(level)
  -- quadratic curve, tuned for slower late progression
  if level <= 1 then return 0 end
  local base = 200
  local val = math.floor(base * (level ^ 2.05))
  return val
end

-- Compute level from total XP (iterative)
function Levels.LevelFromXP(xp)
  local lvl = 1
  while true do
    local need = Levels.XPForLevel(lvl)
    if xp < need then return math.max(1, lvl-1) end
    lvl = lvl + 1
    if lvl > 200 then return 200 end
  end
end

-- Unlocks per level (sample)
LevelUnlocks = {
  [1] = { 'basic_baits' },
  [5] = { 'new_baits' },
  [10] = { 'carbon_rod' },
  [15] = { 'river_zones' },
  [20] = { 'sea_rods' },
  [30] = { 'boat_small' },
  [40] = { 'live_bait' },
  [50] = { 'open_sea_zones' },
}

-- Rank titles (for flavor). These map notable levels to rank names.
RankTitles = {
  [1]  = 'Çaylak',
  [5]  = 'Denizci Adayı',
  [10] = 'Profesyonel Balıkçı',
  [15] = 'Nehir Ustası',
  [20] = 'Açık Deniz Balıkçısı',
  [30] = 'Küçük Tekne Sahibi',
  [40] = 'Master Fisher',
  [50] = 'Kıyı Şampiyonu',
  [60] = 'Derin Deniz Uzmanı',
  [70] = 'Efsanevi Balıkçı',
  [80] = 'Profesyonel Kaptan'
}

-- Helper: get rank title for a level (best-match lower or equal threshold)
function Levels.GetRankTitle(level)
  local bestLevel = 1
  for lvl, title in pairs(RankTitles) do
    if lvl <= level and lvl > bestLevel then bestLevel = lvl end
  end
  return RankTitles[bestLevel] or 'Çaylak'
end

-- Rewards given on level up (money/items). Define sensible defaults.
LevelRewards = {
  [5] = { money = 200, items = { { name = 'worm', amount = 10 } } },
  [10] = { money = 1000, items = { { name = 'carbon_rod', amount = 1 }, { name = 'basic_reel', amount = 1 } } },
  [15] = { money = 1500, items = { { name = 'rod_repair_kit', amount = 1 } } },
  [20] = { money = 3000, items = { { name = 'rod_repair_kit_pro', amount = 1 }, { name = 'thin_line', amount = 1 } } },
  [30] = { money = 8000, items = { { name = 'boat_license', amount = 1 } } },
  [40] = { money = 15000, items = { { name = 'basic_reel', amount = 1 } } },
  [50] = { money = 30000, items = { { name = 'rod_repair_kit_pro', amount = 1 } } },
}

return Levels
