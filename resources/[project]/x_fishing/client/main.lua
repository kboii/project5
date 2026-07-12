-- Simple client-side skeleton for x_fishing
-- Responsible for issuing cast attempts and requesting minigame UI from x_ui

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
      exports[Config.XUIResource]:OpenApp('fishing', { type = 'shop' })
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
    exports[Config.XUIResource]:OpenApp('fishing', { type = 'shop' })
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
  -- Try to use x_ui export function if available. If x_ui doesn't implement, fallback to sending raw NUI (not expected as per project rules).
  local success, err = pcall(function()
    if exports[Config.XUIResource] and exports[Config.XUIResource].OpenApp then
      exports[Config.XUIResource]:OpenApp('fishing', fishData)
    else
      TriggerEvent('chat:addMessage', { args = { '^5Balıkçılık', 'UI yüklenemedi: x_ui export mevcut değil.' } })
    end
  end)
  if not success then
    print('x_fishing: failed to open minigame via x_ui export - ' .. tostring(err))
    -- As a last resort, send raw NUI message to resource owning NUI (not preferred)
    -- SendNUIMessage({type = 'x_fishing_open', data = fishData})
  end
end)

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

  -- Create region blips
  if Regions then
    for k, r in pairs(Regions) do
      local blip = AddBlipForCoord(r.x, r.y, r.z)
      SetBlipSprite(blip, 68)
      SetBlipColour(blip, 3)
      SetBlipScale(blip, 0.6)
      SetBlipAsShortRange(blip, true)
      BeginTextCommandSetBlipName('STRING')
      AddTextComponentSubstringPlayerName('Balık Bölgesi — ' .. (r.label or k))
      EndTextCommandSetBlipName(blip)
    end
  end

  -- Info text and marker loop (3D text when near regions)
  Citizen.CreateThread(function()
    local notified = {}
    while true do
      local ped = PlayerPedId()
      local px,py,pz = table.unpack(GetEntityCoords(ped))
      local sleep = 800
      if Regions then
        for k, r in pairs(Regions) do
          local dist = Vdist(px,py,pz, r.x, r.y, r.z)
          if dist < 200.0 then
            sleep = 200
            -- draw simple marker near center
            if dist < 60.0 then
              DrawMarker(1, r.x, r.y, r.z - 1.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 1.0, 1.0, 0.5, 0, 120, 180, 120, false, true, 2, false, nil, nil, false)
            end
            if dist < 8.0 then
              DrawText3D(r.x, r.y, r.z + 0.5, r.label .. '/balik tut ile avlan')
              -- notify once when entering
              if not notified[k] then
                notified[k] = true
                if exports['x_notify'] and exports['x_notify'].SendNotification then
                  exports['x_notify']:SendNotification({ title = 'Balıkçılık', text = 'Bölge: ' .. (r.label or k) .. ' — /balik tut', type = 'info' })
                else
                  TriggerEvent('chat:addMessage', { args = { 'Balıkçılık', 'Bölge: ' .. (r.label or k) .. ' — /balik tut' } })
                end
              end
            else
              -- reset notification when leaving
              if notified[k] and dist > 12.0 then notified[k] = false end
            end
          end
        end
      end
      Wait(sleep)
    end
  end)
end)

-- DrawText3D helper
function DrawText3D(x,y,z, text)
  local onScreen,_x,_y = World3dToScreen2d(x,y,z)
  local px,py,pz = table.unpack(GetGameplayCamCoords())
  local scale = 0.35
  if onScreen then
    SetTextScale(0.0 * scale, 0.45 * scale)
    SetTextFont(4)
    SetTextProportional(1)
    SetTextColour(255, 255, 255, 215)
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

-- Helper: nearest region detection (client has access to Regions from shared config)
local function GetNearestRegion()
  if not Regions then return nil end
  local ped = PlayerPedId()
  local px,py,pz = table.unpack(GetEntityCoords(ped))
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

-- Handle NUI callbacks dispatched from x_ui (export expected by x_ui)
exports('HandleNuiCallback', function(event, data, cb)
  if event == 'submit' then
    -- Minigame submit: forward to server for validation
    -- data: { success = bool, fishId = id, size = number, weight = number }
    TriggerServerEvent('x_fishing:minigameResult', data)
    cb({ ok = true })
    return
  elseif event == 'cancel' or event == 'giveup' then
    -- Player closed or gave up; notify server if needed
    TriggerServerEvent('x_fishing:minigameCancelled', event, data)
    cb({ ok = true })
    return
  elseif event == 'start' then
    -- UI requested to start fishing with provided loadout
    local bait = data.bait or ''
    local rod = data.rod or ''
    SelectedLoadout.bait = bait
    SelectedLoadout.rod = rod
    -- Start cast using nearest region
    local region = GetNearestRegion()
    local regionId = region and region.id or 'river'
    DoCast(regionId, bait, rod)
    cb({ ok = true })
    return
  elseif event == 'purchase' then
    -- Shop purchase request
    TriggerServerEvent('x_fishing:buyItem', data)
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
