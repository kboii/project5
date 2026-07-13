-- Framework and DB are expected as globals (exposed by server/framework.lua and server/db.lua)
-- Ensure DB tables (if oxmysql present)
local Framework = nil

local function ResolveFramework(source)
  if Framework then return Framework end
  if exports['x_fishing'] and exports['x_fishing'].GetFramework then
    local ok, result = pcall(function()
      return exports['x_fishing']:GetFramework()
    end)
    if ok and result then
      Framework = result
      return Framework
    end
  end
  -- fallback to global if available
  if _G and _G.Framework then
    Framework = _G.Framework
    return Framework
  end
  if source then
    TriggerClientEvent('chat:addMessage', source, { args = { '[Fishing]', 'Framework yüklenemedi. Lütfen yöneticiyle iletişime geçin.' } })
  end
  return nil
end

Citizen.CreateThread(function()
  if DB and DB.EnsureTables then
    DB.EnsureTables()
  else
    print('x_fishing: DB module not available at start. Ensure server/db.lua is loaded in fxmanifest.')
  end
end)

-- Simple XP calculation helper
local function CalculateXP(fishCfg, size_cm)
  local base = fishCfg.base_xp or 5
  local sizeFactor = 1.0
  local avg = (fishCfg.size_min + fishCfg.size_max) / 2.0
  if size_cm and avg > 0 then
    sizeFactor = 1.0 + ( (size_cm - avg) / avg ) * 0.1
  end
  local rarityMult = 1.0
  if fishCfg.rarity == 'uncommon' then rarityMult = 1.25
  elseif fishCfg.rarity == 'rare' then rarityMult = 1.5
  elseif fishCfg.rarity == 'epic' then rarityMult = 2.0
  elseif fishCfg.rarity == 'legendary' then rarityMult = 5.0 end
  local xp = math.floor(base * sizeFactor * rarityMult * (Config.XP.baseMultiplier or 1.0))
  return math.max(1, xp)
end

-- Simple reward calculation (money)
local function CalculateReward(fishCfg, weight_kg)
  local base = (fishCfg.sell_price and fishCfg.sell_price.base) or 10
  local sizeMult = 1.0
  if weight_kg and weight_kg > 0 then
    sizeMult = 1.0 + (weight_kg / 10.0) -- extra per 10kg
  end
  local rarityMult = 1.0
  if fishCfg.rarity == 'uncommon' then rarityMult = 1.2
  elseif fishCfg.rarity == 'rare' then rarityMult = 1.6
  elseif fishCfg.rarity == 'epic' then rarityMult = 2.5
  elseif fishCfg.rarity == 'legendary' then rarityMult = 6.0 end
  local money = math.floor(base * sizeMult * rarityMult)
  return math.max(1, money)
end

-- Helper: choose a fish candidate by region with weights and filters
local function timeTagFromHour(h)
  if h >= 5 and h < 8 then return 'dawn' end
  if h >= 8 and h < 12 then return 'morning' end
  if h >= 12 and h < 17 then return 'day' end
  if h >= 17 and h < 20 then return 'evening' end
  if h >= 20 or h < 5 then return 'night' end
  return 'day'
end

local rarityMultiplier = { common = 1.0, uncommon = 0.7, rare = 0.35, epic = 0.12, legendary = 0.03 }

local function PickFishForAttempt(region, bait, hour, depth, weather)
  local timeTag = timeTagFromHour(tonumber(hour) or 12)
  local candidates = {}
  for id, cfg in pairs(FishConfig) do
    -- habitat check
    local okHab = false
    for _, h in ipairs(cfg.habitat or {}) do if h == region then okHab = true break end end
    if not okHab then goto continue end

    -- depth check if present
    if cfg.preferred_depth then
      local dmin, dmax = cfg.preferred_depth[1], cfg.preferred_depth[2]
      if depth and (depth < dmin or depth > dmax) then goto continue end
    end

    -- time check (if fish has preferred_time, boost weight if matches)
    local weight = (cfg.spawn_weight or 1.0) * (rarityMultiplier[cfg.rarity] or 1.0)
    if cfg.preferred_time then
      local matched = false
      for _, t in ipairs(cfg.preferred_time) do if t == timeTag then matched = true break end end
      if matched then weight = weight * 1.6 end
    end

    -- weather check
    if cfg.preferred_weather and weather then
      for _, w in ipairs(cfg.preferred_weather) do if w == weather then weight = weight * 1.4 break end end
    end

    -- bait preference
    if bait and bait ~= '' and cfg.preferred_baits then
      for _, b in ipairs(cfg.preferred_baits) do if b == bait then weight = weight * 2.0 break end end
    end

    candidates[#candidates+1] = { cfg = cfg, weight = weight }
    ::continue::
  end
  if #candidates == 0 then return nil end

  -- Weighted random selection
  local total = 0
  for _, c in ipairs(candidates) do total = total + (c.weight or 0) end
  local pick = math.random() * total
  local acc = 0
  for _, c in ipairs(candidates) do
    acc = acc + (c.weight or 0)
    if pick <= acc then
      -- determine size and weight within ranges, possibly biased by size_tiers
      local cfg = c.cfg
      local size = math.random(cfg.size_min, cfg.size_max)
      local weight = tonumber(string.format('%.2f', (math.random() * (cfg.weight_max - cfg.weight_min)) + cfg.weight_min))
      return cfg, size, weight
    end
  end
  -- fallback
  local fallback = candidates[math.random(1,#candidates)].cfg
  local s = math.random(fallback.size_min, fallback.size_max)
  local w = tonumber(string.format('%.2f', (math.random() * (fallback.weight_max - fallback.weight_min)) + fallback.weight_min))
  return fallback, s, w
end

-- Cast request/handshake flow
local activeCasts = {}
local function genToken()
  local t = ''
  for i=1,12 do t = t .. string.char(math.random(97,122)) end
  return t
end

-- Per-player cooldowns and active engagements
local lastCastTimes = {}
local activeEngagements = {}

-- Helper to check if an item is in GearConfig and return default durability
local function GetGearDefaultDurability(itemName)
  if not GearConfig then return nil end
  for _, cat in pairs({'rods','reels','lines','hooks'}) do
    if GearConfig[cat] and GearConfig[cat][itemName] then
      if cat == 'rods' then return Config.Defaults.rod_durability end
      if cat == 'reels' then return Config.Defaults.reel_durability end
      if cat == 'lines' then return Config.Defaults.line_durability end
      if cat == 'hooks' then return Config.Defaults.hook_durability end
    end
  end
  return nil
end

-- Step 1: client requests to begin a cast (server responds with nonce)
RegisterNetEvent('x_fishing:requestCast')
AddEventHandler('x_fishing:requestCast', function(payload)
  local src = source
  local Framework = ResolveFramework(src)
  if not Framework then return end
  payload = payload or {}
  local region = payload.region or 'river'
  local bait = payload.bait
  local rod = payload.rod

  -- server-side validation uses x_core/x_inventory, not direct QBCore player object
  local charId = Framework.GetCharacterId(src)
  if not charId then
    Framework.Notify(src, 'Fishing', 'Oyuncu kimliği alınamadı.', 'error')
    return
  end

  -- cooldown check
  local now = os.time()
  local last = lastCastTimes[src] or 0
  if Config.Cooldown and Config.Cooldown.cast_seconds and (now - last) < Config.Cooldown.cast_seconds then
    Framework.Notify(src, 'Fishing', 'Beklemeden önce tekrar deneme: ' .. tostring(Config.Cooldown.cast_seconds - (now-last)) .. ' saniye', 'error')
    return
  end

  -- Validate required gear/bait server-side to prevent exploits
  if bait and bait ~= '' then
    if not Framework.HasItem(src, bait) then
      Framework.Notify(src, 'Fishing', 'Yem yok: ' .. tostring(bait), 'error')
      return
    end
  end
  if rod and rod ~= '' then
    if not Framework.HasItem(src, rod) then
      Framework.Notify(src, 'Fishing', 'Olta bulunamadı: ' .. tostring(rod), 'error')
      return
    end
  end

  -- Consume bait immediately (one unit)
  if bait and bait ~= '' then
    local removed = Framework.RemoveItem(src, bait, 1)
    if not removed then
      Framework.Notify(src, 'Fishing', 'Yem tüketilemedi.', 'error')
      return
    end
  end

  -- store last cast time
  lastCastTimes[src] = now

  local token = genToken()
  activeCasts[src] = { token = token, expires = os.time() + 10, region = region }
  TriggerClientEvent('x_fishing:confirmCast', src, { token = token })
end)

-- Step 2: client sends actual castAttempt with token and coords
RegisterNetEvent('x_fishing:castAttempt')
AddEventHandler('x_fishing:castAttempt', function(payload)
  local src = source
  local Framework = ResolveFramework(src)
  if not Framework then return end
  if type(payload) ~= 'table' then
    Framework.Notify(src, 'Fishing', 'Invalid cast payload.', 'error')
    return
  end
  local token = payload.token
  local coords = payload.coords -- { x,y,z }
  local region = payload.region or (activeCasts[src] and activeCasts[src].region) or 'river'

  local record = activeCasts[src]
  if not record or record.token ~= token or os.time() > (record.expires or 0) then
    Framework.Notify(src, 'Fishing', 'Cast validation failed (token).', 'error')
    return
  end
  -- token used, drop it
  activeCasts[src] = nil

  -- Basic coords/region validation
  local regionDef = Regions[region]
  if not regionDef then
    Framework.Notify(src, 'Fishing', 'Geçersiz bölge.', 'error')
    return
  end
  if not coords or not coords.x then
    Framework.Notify(src, 'Fishing', 'Koordinat bilgisi eksik.', 'error')
    return
  end
  local dx = coords.x - regionDef.x
  local dy = coords.y - regionDef.y
  local dist2 = dx*dx + dy*dy
  if dist2 > (regionDef.radius * regionDef.radius) then
    Framework.Notify(src, 'Fishing', 'Bu konum seçilen bölgenin dışında.', 'error')
    return
  end

  -- Choose fish based on region and weighted logic (consider bait/hour/depth/weather)
  local hour = tonumber(payload.hour) or nil
  local weather = payload.weather or nil
  local depth = nil
  if coords and coords.z then depth = tonumber(coords.z) end

  local fishCfg, fsize, fweight = PickFishForAttempt(region, payload.bait, hour, depth, weather)
  if not fishCfg then
    Framework.Notify(src, 'Fishing', 'Burada balık bulunamadı.', 'error')
    return
  end

  local fishData = {
    fishId = fishCfg.id,
    displayName = fishCfg.displayName,
    size = fsize,
    weight = fweight,
    rarity = fishCfg.rarity,
    -- include loadout info for client UI / server tracking
    bait = payload.bait,
    rod = payload.rod
  }

  -- Track active engagement for durability and auditing until minigame result arrives
  activeEngagements[src] = { rod = payload.rod, bait = payload.bait, started = os.time() }

  -- Send to client to open minigame (include loadout)
  TriggerClientEvent('x_fishing:openMinigame', src, fishData)
  if Config.Debug then
    print(('x_fishing: src=%s cast validated region=%s -> fish=%s size=%s weight=%s'):format(src, tostring(region), fishCfg.id, tostring(size), tostring(weight)))
  end
end)

-- Minigame result processing
RegisterNetEvent('x_fishing:minigameResult')
AddEventHandler('x_fishing:minigameResult', function(result)
  local src = source
  local Framework = ResolveFramework(src)
  if not Framework then return end
  if not result or type(result) ~= 'table' then
    Framework.Notify(src, 'Fishing', 'Invalid minigame result.', 'error')
    return
  end

  -- Basic server-side sanity checks
  local fishId = result.fishId
  local size = tonumber(result.size) or 0
  local weight = tonumber(result.weight) or 0
  local success = result.success and true or false

  if not success then
    Framework.Notify(src, 'Fishing', 'Balık kaçtı...', 'error')
    -- slight durability loss on failed fight
    local engagementFail = activeEngagements[src]
    if engagementFail and engagementFail.rod then
      local identifierFail = Framework.GetIdentifier(src)
      if identifierFail then
        DB.GetGearDurability(identifierFail, engagementFail.rod, function(dur)
          local cur = dur or GetGearDefaultDurability(engagementFail.rod) or Config.Defaults.rod_durability
          local degrade = 1 -- small wear on fail
          local newDur = math.max(0, cur - degrade)
          DB.SetGearDurability(identifierFail, engagementFail.rod, newDur)
          if newDur <= 0 then
            Framework.RemoveItem(src, engagementFail.rod, 1)
            Framework.Notify(src, 'Ekipman', ('%s kırıldı.'):format(engagementFail.rod), 'error')
          end
        end)
      end
    end
    activeEngagements[src] = nil
    return
  end

  local fishCfg = FishConfig[fishId]
  if not fishCfg then
    Framework.Notify(src, 'Fishing', 'Bilinmeyen balık (server).', 'error')
    return
  end

  -- sanity bounds
  if weight < 0 or weight > Config.Sanity.maxFishWeight or size < 0 or size > Config.Sanity.maxFishSize then
    Framework.Notify(src, 'Fishing', 'Anormal balık verisi tespit edildi. İşlem reddedildi.', 'error')
    print(('x_fishing: possible exploit: src=%s fish=%s size=%s weight=%s'):format(src, tostring(fishId), tostring(size), tostring(weight)))
    return
  end

  -- XP and reward
  local xp = CalculateXP(fishCfg, size)
  local money = CalculateReward(fishCfg, weight)

  -- Give reward via framework
  local identifier = Framework.GetIdentifier(src)
  if not identifier then
    Framework.Notify(src, 'Fishing', 'Oyuncu kimliği alınamadı.', 'error')
    activeEngagements[src] = nil
    return
  end

  local gaveMoney = Framework.AddMoney(src, money)
  if not gaveMoney then
    Framework.Notify(src, 'Fishing', 'Para verilemedi (server).', 'error')
  end

  local itemMeta = { fish = fishId, size = size, weight = weight }
  if not Framework.AddItem(src, 'fish_generic', 1, itemMeta) then
    Framework.Notify(src, 'Fishing', 'Balık envantere eklenemedi.', 'error')
  end

    -- handle durability for used gear (if we have an active engagement)
    local engagement = activeEngagements[src]
    if engagement and engagement.rod then
      DB.GetGearDurability(identifier, engagement.rod, function(dur)
        local cur = dur or GetGearDefaultDurability(engagement.rod) or Config.Defaults.rod_durability
        -- degrade durability: bigger fish cause more wear
        local degrade = math.max(1, math.floor((size/50) + (weight/10)))
        local newDur = math.max(0, cur - degrade)
        DB.SetGearDurability(identifier, engagement.rod, newDur)
        if newDur <= 0 then
          -- remove item from inventory if durability exhausted
          Framework.RemoveItem(src, engagement.rod, 1)
          Framework.Notify(src, 'Ekipman', ('%s kırıldı ve envanterden kaldırıldı.'):format(engagement.rod), 'error')
        else
          Framework.Notify(src, 'Ekipman', ('%s dayanıklılığı azaldı: %s%%'):format(engagement.rod, tostring(newDur)), 'info')
        end
      end)
    end

    -- Persist XP and index via DB helper and handle level progression
    if identifier then
        DB.AddPlayerXP(identifier, xp, function(ok)
          -- After XP added, fetch player data to determine level
          DB.GetPlayerData(identifier, function(row)
            local totalXP = 0
            local currentLevel = 1
            if row then
              totalXP = tonumber(row.xp) or 0
              currentLevel = tonumber(row.level) or 1
            end
            -- Determine new level from XP
            local newLevel = Levels.LevelFromXP(totalXP)
            if newLevel > currentLevel then
              -- set level and notify player
              DB.SetPlayerLevel(identifier, newLevel)
              Framework.Notify(src, 'Fishing', ('Tebrikler! Seviye atladın: %s → %s'):format(tostring(currentLevel), tostring(newLevel)), 'success')

              -- Give rewards for each level crossed if configured
              for lvl = currentLevel + 1, newLevel do
                local rew = LevelRewards and LevelRewards[lvl]
                if rew then
                  -- money
                  if rew.money and rew.money > 0 then
                    Framework.AddMoney(src, rew.money)
                    Framework.Notify(src, 'Level Ödülü', ('Seviye %s için $%s kazandın.'):format(tostring(lvl), tostring(rew.money)), 'info')
                  end
                  -- items
                  if rew.items then
                    for _, it in ipairs(rew.items) do
                      Framework.AddItem(src, it.name, it.amount or 1, {})
                      Framework.Notify(src, 'Level Ödülü', ('%s x%s verildi.'):format(it.name, tostring(it.amount or 1)), 'info')
                      -- if item is a gear, initialize durability in DB
                      local defDur = GetGearDefaultDurability(it.name)
                      if defDur then
                        DB.AddOrInitGear(identifier, it.name, defDur)
                      end
                    end
                  end
                end

                -- Rank title notification
                local oldRank = Levels.GetRankTitle(currentLevel)
                local newRank = Levels.GetRankTitle(newLevel)
                if oldRank ~= newRank then
                  Framework.Notify(src, 'Rütbe', ('Rütben yükseldi: %s → %s'):format(tostring(oldRank), tostring(newRank)), 'success')
                end
              end
            end
          end)
        end)

        DB.UpdateFishIndex(identifier, fishId, size, weight)

        -- For now notify and print XP
        Framework.Notify(src, 'Fishing', ('%s yakaladın! Para: $%s XP: %s'):format(fishCfg.displayName or fishId, tostring(money), tostring(xp)), 'success')

        if Config.Debug then
          print(('x_fishing: src=%s caught %s (size=%s cm weight=%s kg) reward=%s xp=%s'):format(src, fishId, tostring(size), tostring(weight), tostring(money), tostring(xp)))
        end

        -- clear engagement
        activeEngagements[src] = nil
    else
        Framework.Notify(src, 'Fishing', 'Oyuncu bulunamadı (server).', 'error')
    end
end)

-- Server-side endpoint to open minigame for player (legacy/test)
RegisterNetEvent('x_fishing:requestOpenMinigame')
AddEventHandler('x_fishing:requestOpenMinigame', function(fishData)
  local src = source
  -- Server may choose fish candidate and send to client
  TriggerClientEvent('x_fishing:openMinigame', src, fishData)
end)

-- Player status request
RegisterNetEvent('x_fishing:requestStatus')
AddEventHandler('x_fishing:requestStatus', function()
  local src = source
  local Framework = ResolveFramework(src)
  if not Framework then return end
  local identifier = Framework.GetIdentifier(src)
  if not identifier then Framework.Notify(src, 'Fishing', 'Oyuncu kimliği alınamadı.', 'error') return end
  DB.GetPlayerData(identifier, function(row)
    DB.GetFishSummary(identifier, function(summary)
      local xp = 0; local lvl = 1
      if row then xp = tonumber(row.xp) or 0; lvl = tonumber(row.level) or 1 end
      -- send to client as notification
      local msg = ('Seviye: %s | XP: %s | Türler: %s | Toplam yakalanan: %s'):format(tostring(lvl), tostring(xp), tostring(summary.species), tostring(summary.total))
      Framework.Notify(src, 'Fishing Durum', msg, 'info')
      TriggerClientEvent('x_fishing:statusReply', src, msg)
    end)
  end)
end)

RegisterNetEvent('x_fishing:buyItem')
AddEventHandler('x_fishing:buyItem', function(data)
  local src = source
  local Framework = ResolveFramework(src)
  if not Framework then return end
  if type(data) ~= 'table' or not data.item then
    Framework.Notify(src, 'Fishing', 'Geçersiz satın alma talebi.', 'error')
    return
  end

  local itemKey = tostring(data.item)
  local shopItem = Config.ShopItems and Config.ShopItems[itemKey]
  if not shopItem then
    Framework.Notify(src, 'Fishing', 'Bu ürün mağazada bulunamadı.', 'error')
    return
  end

  local identifier = Framework.GetIdentifier(src)
  if not identifier then
    Framework.Notify(src, 'Fishing', 'Oyuncu kimliği alınamadı.', 'error')
    return
  end

  if shopItem.price and shopItem.price > 0 then
    local paid = Framework.RemoveMoney(src, shopItem.price)
    if not paid then
      Framework.Notify(src, 'Fishing', 'Yeterli nakit yok.', 'error')
      TriggerClientEvent('x_fishing:buyResult', src, { ok = false, item = itemKey, message = 'Yeterli nakit yok.' })
      return
    end
  end

  local added = Framework.AddItem(src, itemKey, shopItem.amount or 1, {})
  if not added then
    Framework.Notify(src, 'Fishing', 'Ürün envantere eklenemedi.', 'error')
    if shopItem.price and shopItem.price > 0 then
      Framework.AddMoney(src, shopItem.price)
    end
    TriggerClientEvent('x_fishing:buyResult', src, { ok = false, item = itemKey, message = 'Envantere sığmadı. Para geri verildi.' })
    return
  end

  Framework.Notify(src, 'Fishing', ('%s satın alındı.'):format(shopItem.label or itemKey), 'success')
  TriggerClientEvent('x_fishing:buyResult', src, { ok = true, item = itemKey, message = ('%s satın alındı.'):format(shopItem.label or itemKey) })
end)
