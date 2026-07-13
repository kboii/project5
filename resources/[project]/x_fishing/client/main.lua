-- Simple client-side skeleton for x_fishing
-- Responsible for issuing cast attempts and requesting minigame UI from x_ui

local function GetNearestRegion()
  if not Regions then return nil end
  local ped = PlayerPedId()
  local px, py, pz = table.unpack(GetEntityCoords(ped))
  local bestDist = math.huge
  local best = nil
  for k, r in pairs(Regions) do
    local dx = px - r.x
    local dy = py - r.y
    local d = math.sqrt(dx*dx + dy*dy)
    if d < bestDist then bestDist = d; best = r end
  end
  return best, bestDist
end

RegisterCommand('xfish_cast', function(source, args, raw)
  -- Backwards-compat test: directly ask server to open a minigame with a given fish
  local sample = {
    fishId = args[1] or 'bass',
    size = tonumber(args[2]) or math.random(20,60),
    weight = tonumber(args[3]) or tonumber(string.format('%.2f', (math.random() * 3.5) + 0.5)),
    rarity = 'common'
  }
  TriggerServerEvent('x_fishing:requestOpenMinigame', sample)
end, false)

-- Test cast command: /xfish <region> [bait] [rod]
local function PlayCastAnim(duration)
  local ped = PlayerPedId()
  -- Use fishing scenario; fallback to simple wait
  if IsPedUsingScenario(ped) == false then
    TaskStartScenarioInPlace(ped, 'WORLD_HUMAN_STAND_FISHING', 0, true)
  end
  local t = tonumber(duration) or 1500
  local start = GetGameTimer()
  while GetGameTimer() - start < t do
    DisableControlAction(0, 24, true) -- attack
    DisableControlAction(0, 142, true)
    DisableControlAction(0, 25, true)
    Wait(0)
  end
  ClearPedTasks(ped)
end

local function DoCast(region, bait, rod)
  LastCastRequest = { region = region, bait = bait, rod = rod }
  -- play short cast animation then request server token
  Citizen.CreateThread(function()
    PlayCastAnim(1400)
    TriggerServerEvent('x_fishing:requestCast', { region = region, bait = bait, rod = rod })
    print(('x_fishing: requestCast sent for region=%s bait=%s rod=%s'):format(region, tostring(bait), tostring(rod)))
  end)
end

-- /balik main command with subcommands: tut, magaza, status, help
RegisterCommand('balik', function(source, args, raw)
  local sub = args[1]
  if not sub then
    TriggerEvent('chat:addMessage', { args = { '^5Balıkçılık', '/balik tut | /balik magaza | /balik status | /balik help' } })
    return
  end
  if sub == 'tut' then
    -- start fishing using SelectedLoadout and current region
    local regionObj = GetNearestRegion()
    local region = regionObj and regionObj.id or 'river'
    local bait = SelectedLoadout.bait or ''
    local rod = SelectedLoadout.rod or ''
    DoCast(region, bait, rod)
    return
  elseif sub == 'magaza' then
    -- Open fishing app NUI shop view
    if exports[Config.XUIResource] and exports[Config.XUIResource].OpenApp then
      local inventory = {
        worm = { label = 'Solucan', category = 'bait', description = 'Ekipman listende mevcut.', amount = 2, item = 'worm' },
        bamboo_rod = { label = 'Bambu Olta', category = 'rod', description = 'Ekipman listende mevcut.', amount = 1, item = 'bamboo_rod' },
        basic_reel = { label = 'Ucuz Makara', category = 'reel', description = 'Ekipman listende mevcut.', amount = 1, item = 'basic_reel' },
      }
      exports[Config.XUIResource]:OpenApp('fishing', {
        type = 'openShop',
        items = Config.ShopItems and Config.ShopItems or {},
        inventory = inventory,
        message = 'Balıkçılık mağazası açıldı.'
      })
    else
      TriggerEvent('chat:addMessage', { args = { '^5Balıkçılık', 'UI yüklenemedi: x_ui export mevcut değil.' } })
    end
    return
  elseif sub == 'status' then
    TriggerServerEvent('x_fishing:requestStatus')
    return
  elseif sub == 'help' then
    TriggerEvent('chat:addMessage', { args = { '^5Balıkçılık', '/balik tut (avlan) | /balik magaza (alışveriş) | /balik status (istatistik)' } })
    return
  else
    TriggerEvent('chat:addMessage', { args = { '^5Balıkçılık', 'Bilinmeyen alt komut. /balik help' } })
    return
  end
end, false)

-- keep legacy xfish command for quick tests
RegisterCommand('xfish', function(source, args, raw)
  local region = args[1] or 'river'
  local bait = args[2] or ''
  local rod = args[3] or ''
  DoCast(region, bait, rod)
end, false)

RegisterNetEvent('x_fishing:startCommandCast')
AddEventHandler('x_fishing:startCommandCast', function()
  local regionObj = GetNearestRegion()
  local region = regionObj and regionObj.id or 'river'
  local bait = SelectedLoadout.bait or ''
  local rod = SelectedLoadout.rod or ''
  DoCast(region, bait, rod)
end)

RegisterNetEvent('x_fishing:openShopUI')
AddEventHandler('x_fishing:openShopUI', function()
  if exports[Config.XUIResource] and exports[Config.XUIResource].OpenApp then
    local inventory = {
      worm = { label = 'Solucan', category = 'bait', description = 'Ekipman listende mevcut.', amount = 2, item = 'worm' },
      bamboo_rod = { label = 'Bambu Olta', category = 'rod', description = 'Ekipman listende mevcut.', amount = 1, item = 'bamboo_rod' },
      basic_reel = { label = 'Ucuz Makara', category = 'reel', description = 'Ekipman listende mevcut.', amount = 1, item = 'basic_reel' },
    }
    exports[Config.XUIResource]:OpenApp('fishing', {
      type = 'openShop',
      items = Config.ShopItems and Config.ShopItems or {},
      inventory = inventory,
      message = 'Balıkçılık mağazası açıldı.'
    })
  else
    TriggerEvent('chat:addMessage', { args = { '^5Balıkçılık', 'UI yüklenemedi: x_ui export mevcut değil.' } })
  end
end)

RegisterNetEvent('x_fishing:promptStatusRequest')
AddEventHandler('x_fishing:promptStatusRequest', function()
  TriggerServerEvent('x_fishing:requestStatus')
end)

-- Listen for server confirm (with token), then send castAttempt including local coords
RegisterNetEvent('x_fishing:confirmCast')
AddEventHandler('x_fishing:confirmCast', function(data)
  local token = data and data.token
  if not token then
    print('x_fishing: no token received')
    return
  end
  -- gather player coords (client-side), then send attempt; include hour and simple weather tag
  local ped = PlayerPedId()
  local x,y,z = table.unpack(GetEntityCoords(ped))
  local hour = GetClockHours()
  -- Simple weather read: try to use GetPrevWeatherTypeHashName fallback; map to tags
  local weatherName = 'clear'
  if (GetPrevWeatherTypeHashName) then
    local w = GetPrevWeatherTypeHashName()
    if w then weatherName = tostring(w) end
  end
  -- map to simpler set (sunny/cloudy/rain/storm/fog)
  local weatherTag = 'sunny'
  if string.find(weatherName, 'RAIN') or string.find(weatherName, 'THUNDER') or string.find(weatherName, 'OVERCAST') then
    weatherTag = 'rain'
  elseif string.find(weatherName, 'FOG') then
    weatherTag = 'fog'
  elseif string.find(weatherName, 'CLEAR') or string.find(weatherName, 'EXTRASUNNY') then
    weatherTag = 'sunny'
  else
    weatherTag = 'cloudy'
  end

  local region = (LastCastRequest and LastCastRequest.region) or data.region or 'river'
  local bait = (LastCastRequest and LastCastRequest.bait) or ''
  local rod = (LastCastRequest and LastCastRequest.rod) or ''
  TriggerServerEvent('x_fishing:castAttempt', { token = token, coords = { x = x, y = y, z = z }, region = region, bait = bait, rod = rod, hour = hour, weather = weatherTag })
  print('x_fishing: castAttempt sent with token')
end)

-- Listen for server telling client to open minigame. The actual UI is hosted under x_ui resource.
RegisterNetEvent('x_fishing:openMinigame')
AddEventHandler('x_fishing:openMinigame', function(fishData)
  local success, err = pcall(function()
    if exports[Config.XUIResource] and exports[Config.XUIResource].OpenApp then
      exports[Config.XUIResource]:OpenApp('fishing', {
        type = 'openMinigame',
        data = fishData,
      })
    else
      TriggerEvent('chat:addMessage', { args = { '^5Balıkçılık', 'UI yüklenemedi: x_ui export mevcut değil.' } })
    end
  end)
  if not success then
    print('x_fishing: failed to open minigame via x_ui export - ' .. tostring(err))
  end
end)

-- Client-side state for selected loadout
SelectedLoadout = SelectedLoadout or { bait = '', rod = '' }
FishingNpcEntities = FishingNpcEntities or {}

local function RequestNpcModel(modelHash)
  if not modelHash then return false end
  RequestModel(modelHash)
  local attempts = 0
  while not HasModelLoaded(modelHash) and attempts < 50 do
    Wait(10)
    attempts = attempts + 1
  end
  return HasModelLoaded(modelHash)
end

local function SpawnFishingNpc(region)
  if not region or not region.npc then return nil end
  local npcCfg = region.npc
  local modelHash = GetHashKey(npcCfg.model or 's_m_y_fisher_01')
  if not RequestNpcModel(modelHash) then return nil end

  local ped = CreatePed(4, modelHash, npcCfg.x, npcCfg.y, npcCfg.z, npcCfg.h or 0.0, false, true)
  if not ped or ped == 0 then return nil end
  SetEntityAsMissionEntity(ped, true, true)
  SetBlockingOfNonTemporaryEvents(ped, true)
  SetPedCanBeTargetted(ped, false)
  SetPedCanRagdoll(ped, false)
  FreezeEntityPosition(ped, true)
  SetEntityInvincible(ped, true)
  if npcCfg.scenario then
    TaskStartScenarioInPlace(ped, npcCfg.scenario, 0, true)
  end
  return ped
end

local function CreateFishingNpcs()
  if not Regions then return end
  for regionId, region in pairs(Regions) do
    if not FishingNpcEntities[regionId] then
      local ped = SpawnFishingNpc(region)
      if ped then
        FishingNpcEntities[regionId] = ped
      end
    end
  end

  if Config and Config.ShopNPC then
    local shopModel = GetHashKey(Config.ShopNPC.model or 's_m_y_fisher_01')
    if RequestNpcModel(shopModel) then
      local shopPed = CreatePed(4, shopModel, Config.ShopNPC.x, Config.ShopNPC.y, Config.ShopNPC.z, Config.ShopNPC.h or 0.0, false, true)
      if shopPed and shopPed ~= 0 then
        SetEntityAsMissionEntity(shopPed, true, true)
        SetBlockingOfNonTemporaryEvents(shopPed, true)
        SetPedCanBeTargetted(shopPed, false)
        FreezeEntityPosition(shopPed, true)
        SetEntityInvincible(shopPed, true)
        if Config.ShopNPC.scenario then
          TaskStartScenarioInPlace(shopPed, Config.ShopNPC.scenario, 0, true)
        end
        FishingNpcEntities.shop = shopPed
      end
    end
  end
end

local function StartFishingInteractions()
  Citizen.CreateThread(function()
    while true do
      local ped = PlayerPedId()
      local px, py, pz = table.unpack(GetEntityCoords(ped))
      local target = nil
      local targetType = nil
      local targetDist = math.huge

      if Config and Config.ShopNPC then
        local shopDist = Vdist(px, py, pz, Config.ShopNPC.x, Config.ShopNPC.y, Config.ShopNPC.z)
        local shopRadius = (Config.ShopInteractionRadius or 10.0)
        if shopDist <= shopRadius and shopDist < targetDist then
          target = Config.ShopNPC
          targetType = 'shop'
          targetDist = shopDist
        end
      end

      if not target and Regions then
        for _, region in pairs(Regions) do
          local dist = Vdist(px, py, pz, region.x, region.y, region.z)
          local proximity = math.max(18.0, math.min(40.0, (region.radius or 200.0) * (Config and Config.RegionInteractionRadiusMultiplier or 0.04)))
          if dist <= proximity and dist < targetDist then
            target = region
            targetType = 'region'
            targetDist = dist
          end
        end
      end

      if target then
        local prompt = targetType == 'shop' and (target.prompt or 'E ile mağazaya gir') or (target.prompt or 'E ile balık tut')
        local markerZ = targetType == 'shop' and (target.z or Config.ShopNPC.z) or (target.z or 0.0)
        DrawMarker(1, target.x, target.y, markerZ - 0.95, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 1.2, 1.2, 0.7, 15, 180, 150, 120, false, true, 2, false, nil, nil, false)
        DrawText3D(target.x, target.y, markerZ + 0.95, prompt)
        if IsControlJustReleased(0, 38) then
          if targetType == 'shop' then
            TriggerEvent('x_fishing:openShopUI')
          else
            TriggerEvent('x_fishing:startCommandCast')
          end
        end
      end

      Wait(0)
    end
  end)
end

-- For debugging: print message when script loads
Citizen.CreateThread(function()
  print('x_fishing client loaded. Use /xfish_cast [fishId] [size_cm] [weight_kg] to test.')
  if TriggerEvent then
    TriggerEvent('chat:addSuggestion', '/balik', 'Balıkçılık komutu', {
      { name = 'tut', help = 'Balık tutmak için kullanın' },
      { name = 'magaza', help = 'Balıkçılık mağazasını aç' },
      { name = 'status', help = 'Balıkçılık durumunu göster' },
      { name = 'help', help = 'Yardım metnini göster' },
    })
  end

  -- Create configured blips
  if Config and Config.Blips then
    for _, b in ipairs(Config.Blips) do
      local blip = AddBlipForCoord(b.x, b.y, b.z)
      SetBlipSprite(blip, b.sprite or 68)
      SetBlipColour(blip, b.color or 3)
      SetBlipScale(blip, 0.8)
      SetBlipAsShortRange(blip, true)
      BeginTextCommandSetBlipName('STRING')
      AddTextComponentSubstringPlayerName(b.name or 'Fishing')
      EndTextCommandSetBlipName(blip)
    end
  end

  -- Create region blips and spawn NPCs
  if Regions then
    for k, r in pairs(Regions) do
      local blip = AddBlipForCoord(r.x, r.y, r.z)
      local blipCfg = r.blip or {}
      SetBlipSprite(blip, blipCfg.sprite or 68)
      SetBlipColour(blip, blipCfg.color or 3)
      SetBlipScale(blip, blipCfg.scale or 0.6)
      SetBlipAsShortRange(blip, true)
      BeginTextCommandSetBlipName('STRING')
      AddTextComponentSubstringPlayerName('Balık Bölgesi — ' .. (r.label or k))
      EndTextCommandSetBlipName(blip)
    end
  end

end)

-- DrawText3D helper
function DrawText3D(x,y,z, text)
  local onScreen,_x,_y = World3dToScreen2d(x,y,z)
  local px,py,pz = table.unpack(GetGameplayCamCoords())
  local distance = Vdist(px,py,pz,x,y,z)
  local scale = math.max(0.38, math.min(0.7, 0.38 + (distance * 0.004)))
  if onScreen then
    SetTextScale(0.0 * scale, 0.45 * scale)
    SetTextFont(4)
    SetTextProportional(1)
    SetTextColour(255, 255, 255, 235)
    SetTextDropshadow(0, 0, 0, 0, 255)
    SetTextEdge(2, 0, 0, 0, 150)
    SetTextDropShadow()
    SetTextOutline()
    SetTextCentre(true)
    BeginTextCommandDisplayText('STRING')
    AddTextComponentSubstringPlayerName(text)
    EndTextCommandDisplayText(_x, _y)
  end
end

-- Client-side state for selected loadout
SelectedLoadout = SelectedLoadout or { bait = '', rod = '' }
FishingNpcEntities = FishingNpcEntities or {}

local function RequestNpcModel(modelHash)
  if not modelHash then return false end
  RequestModel(modelHash)
  local attempts = 0
  while not HasModelLoaded(modelHash) and attempts < 50 do
    Wait(10)
    attempts = attempts + 1
  end
  return HasModelLoaded(modelHash)
end

local function SpawnFishingNpc(region)
  if not region or not region.npc then return nil end
  local npcCfg = region.npc
  local modelHash = GetHashKey(npcCfg.model or 's_m_y_fisher_01')
  if not RequestNpcModel(modelHash) then return nil end

  local ped = CreatePed(4, modelHash, npcCfg.x, npcCfg.y, npcCfg.z, npcCfg.h or 0.0, false, true)
  if not ped or ped == 0 then return nil end
  SetEntityAsMissionEntity(ped, true, true)
  SetBlockingOfNonTemporaryEvents(ped, true)
  SetPedCanBeTargetted(ped, false)
  SetPedCanRagdoll(ped, false)
  FreezeEntityPosition(ped, true)
  SetEntityInvincible(ped, true)
  if npcCfg.scenario then
    TaskStartScenarioInPlace(ped, npcCfg.scenario, 0, true)
  end
  return ped
end

local function CreateFishingNpcs()
  if not Regions then return end
  for regionId, region in pairs(Regions) do
    if not FishingNpcEntities[regionId] then
      local ped = SpawnFishingNpc(region)
      if ped then
        FishingNpcEntities[regionId] = ped
      end
    end
  end

  if Config and Config.ShopNPC then
    local shopModel = GetHashKey(Config.ShopNPC.model or 's_m_y_fisher_01')
    if RequestNpcModel(shopModel) then
      local shopPed = CreatePed(4, shopModel, Config.ShopNPC.x, Config.ShopNPC.y, Config.ShopNPC.z, Config.ShopNPC.h or 0.0, false, true)
      if shopPed and shopPed ~= 0 then
        SetEntityAsMissionEntity(shopPed, true, true)
        SetBlockingOfNonTemporaryEvents(shopPed, true)
        SetPedCanBeTargetted(shopPed, false)
        FreezeEntityPosition(shopPed, true)
        SetEntityInvincible(shopPed, true)
        if Config.ShopNPC.scenario then
          TaskStartScenarioInPlace(shopPed, Config.ShopNPC.scenario, 0, true)
        end
        FishingNpcEntities.shop = shopPed
      end
    end
  end
end

local function StartFishingInteractions()
  Citizen.CreateThread(function()
    while true do
      local ped = PlayerPedId()
      local px, py, pz = table.unpack(GetEntityCoords(ped))
      local target = nil
      local targetType = nil
      local targetDist = math.huge

      if Config and Config.ShopNPC then
        local shopDist = Vdist(px, py, pz, Config.ShopNPC.x, Config.ShopNPC.y, Config.ShopNPC.z)
        local shopRadius = (Config.ShopInteractionRadius or 10.0)
        if shopDist <= shopRadius and shopDist < targetDist then
          target = Config.ShopNPC
          targetType = 'shop'
          targetDist = shopDist
        end
      end

      if not target and Regions then
        for _, region in pairs(Regions) do
          local dist = Vdist(px, py, pz, region.x, region.y, region.z)
          local proximity = math.max(18.0, math.min(40.0, (region.radius or 200.0) * (Config and Config.RegionInteractionRadiusMultiplier or 0.04)))
          if dist <= proximity and dist < targetDist then
            target = region
            targetType = 'region'
            targetDist = dist
          end
        end
      end

      if target then
        local prompt = targetType == 'shop' and (target.prompt or 'E ile mağazaya gir') or (target.prompt or 'E ile balık tut')
        local markerZ = targetType == 'shop' and (target.z or Config.ShopNPC.z) or (target.z or 0.0)
        DrawMarker(1, target.x, target.y, markerZ - 0.95, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 1.2, 1.2, 0.7, 15, 180, 150, 120, false, true, 2, false, nil, nil, false)
        DrawText3D(target.x, target.y, markerZ + 0.95, prompt)
        if IsControlJustReleased(0, 38) then
          if targetType == 'shop' then
            TriggerEvent('x_fishing:openShopUI')
          else
            TriggerEvent('x_fishing:startCommandCast')
          end
        end
      end

      Wait(0)
    end
  end)
end

Citizen.CreateThread(function()
  CreateFishingNpcs()
  StartFishingInteractions()
end)

-- Handle NUI callbacks dispatched from x_ui (export expected by x_ui)
exports('HandleNuiCallback', function(event, data, cb)
  if event == 'submit' then
    TriggerServerEvent('x_fishing:minigameResult', data)
    cb({ ok = true })
    return
  elseif event == 'cancel' or event == 'giveup' then
    TriggerServerEvent('x_fishing:minigameCancelled', event, data)
    if exports[Config.XUIResource] and exports[Config.XUIResource].CloseApp then
      exports[Config.XUIResource]:CloseApp('fishing')
    end
    cb({ ok = true })
    return
  elseif event == 'start' then
    local bait = data.bait or ''
    local rod = data.rod or ''
    SelectedLoadout.bait = bait
    SelectedLoadout.rod = rod
    local region = GetNearestRegion()
    local regionId = region and region.id or 'river'
    DoCast(regionId, bait, rod)
    cb({ ok = true })
    return
  elseif event == 'purchase' then
    TriggerServerEvent('x_fishing:buyItem', data)
    cb({ ok = true })
    return
  elseif event == 'shop' then
    if exports[Config.XUIResource] and exports[Config.XUIResource].SendAppMessage then
      local inventory = {
        worm = { label = 'Solucan', category = 'bait', description = 'Ekipman listende mevcut.', amount = 2, item = 'worm' },
        bamboo_rod = { label = 'Bambu Olta', category = 'rod', description = 'Ekipman listende mevcut.', amount = 1, item = 'bamboo_rod' },
        basic_reel = { label = 'Ucuz Makara', category = 'reel', description = 'Ekipman listende mevcut.', amount = 1, item = 'basic_reel' },
      }
      exports[Config.XUIResource]:SendAppMessage('fishing', { type = 'openShop', items = Config.ShopItems and Config.ShopItems or {}, inventory = inventory, message = 'Balıkçılık mağazası açıldı.' })
    end
    cb({ ok = true })
    return
  elseif event == 'status' then
    TriggerServerEvent('x_fishing:requestStatus')
    cb({ ok = true })
    return
  elseif event == 'setLoadout' then
    SelectedLoadout.bait = data.bait or SelectedLoadout.bait
    SelectedLoadout.rod = data.rod or SelectedLoadout.rod
    cb({ ok = true })
    return
  end
  cb({})
end)

RegisterNetEvent('x_fishing:buyResult')
AddEventHandler('x_fishing:buyResult', function(result)
  if exports[Config.XUIResource] and exports[Config.XUIResource].SendAppMessage then
    exports[Config.XUIResource]:SendAppMessage('fishing', { type = 'shopResult', result = result })
    return
  end
  if result and result.message then
    TriggerEvent('chat:addMessage', { args = { '^5Balıkçılık', result.message } })
  end
end)

RegisterNetEvent('x_fishing:statusReply')
AddEventHandler('x_fishing:statusReply', function(msg)
  if exports[Config.XUIResource] and exports[Config.XUIResource].SendAppMessage then
    exports[Config.XUIResource]:SendAppMessage('fishing', { type = 'status', message = msg })
  end
end)
