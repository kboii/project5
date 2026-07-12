-- x_fishing - DB helper (supports oxmysql and MySQL.Async, graceful fallback)
DB = {}

local db_mode = nil -- 'oxmysql' | 'mysql_async' | nil

if exports['oxmysql'] then
  db_mode = 'oxmysql'
elseif MySQL and MySQL.Async then
  db_mode = 'mysql_async'
end

local function exec(query, params, cb)
  params = params or {}
  cb = cb or function() end
  if db_mode == 'oxmysql' then
    exports.oxmysql:execute(query, params, cb)
    return
  elseif db_mode == 'mysql_async' then
    MySQL.Async.execute(query, params, cb)
    return
  else
    -- No supported DB driver
    print('x_fishing: No supported DB driver found (oxmysql or MySQL.Async). DB operation skipped.')
    cb(nil)
    return
  end
end

-- helper to perform a scalar/select query (returns results via cb)
local function query(queryStr, params, cb)
  params = params or {}
  cb = cb or function() end
  if db_mode == 'oxmysql' then
    exports.oxmysql:execute(queryStr, params, cb)
    return
  elseif db_mode == 'mysql_async' then
    MySQL.Async.fetchAll(queryStr, params, cb)
    return
  else
    print('x_fishing: No supported DB driver found (oxmysql or MySQL.Async). Query skipped.')
    cb(nil)
    return
  end
end

-- Ensure required tables exist (will attempt to create on resource start)
function DB.EnsureTables()
  if db_mode == nil then
    print('x_fishing: No DB driver (oxmysql/MySQL.Async) detected - skipping table auto-create. Please ensure tables exist or install oxmysql/mysql-async.')
    return
  end

  local createPlayerTable = [[
    CREATE TABLE IF NOT EXISTS fishing_players (
      identifier VARCHAR(64) PRIMARY KEY,
      xp BIGINT DEFAULT 0,
      level INT DEFAULT 1,
      updated_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP
    );
  ]]

  local createIndexTable = [[
    CREATE TABLE IF NOT EXISTS fishing_index (
      id INT AUTO_INCREMENT PRIMARY KEY,
      identifier VARCHAR(64),
      fish_id VARCHAR(128),
      caught_count INT DEFAULT 0,
      max_weight FLOAT DEFAULT 0,
      max_size FLOAT DEFAULT 0,
      UNIQUE(identifier, fish_id)
    );
  ]]

  local createGearTable = [[
    CREATE TABLE IF NOT EXISTS fishing_gear (
      id INT AUTO_INCREMENT PRIMARY KEY,
      identifier VARCHAR(64),
      item_name VARCHAR(128),
      durability INT DEFAULT 0
    );
  ]]

  exec(createPlayerTable, {}, function() end)
  exec(createIndexTable, {}, function() end)
  exec(createGearTable, {}, function() end)
  print('x_fishing: EnsureTables called (' .. tostring(db_mode) .. ')')
end

-- Add XP to player (upsert)
function DB.AddPlayerXP(identifier, amount, cb)
  if db_mode == nil then
    print(('x_fishing: DB.AddPlayerXP fallback: %s += %s'):format(identifier, tostring(amount)))
    if cb then cb(false) end
    return
  end
  local q = [[
    INSERT INTO fishing_players (identifier, xp) VALUES (?, ?)
    ON DUPLICATE KEY UPDATE xp = xp + ?
  ]]
  exec(q, {identifier, amount, amount}, function(affected) if cb then cb(true) end end)
end

-- Get player row (xp, level)
function DB.GetPlayerData(identifier, cb)
  if db_mode == nil then if cb then cb(nil) end return end
  local q = 'SELECT xp, level FROM fishing_players WHERE identifier = ? LIMIT 1'
  query(q, {identifier}, function(result)
    if result and result[1] then cb(result[1]) else cb(nil) end
  end)
end

-- Set player level explicitly
function DB.SetPlayerLevel(identifier, level)
  if db_mode == nil then print(('x_fishing: DB.SetPlayerLevel fallback: %s -> level %s'):format(identifier, tostring(level))) return end
  local q = 'INSERT INTO fishing_players (identifier, xp, level) VALUES (?, 0, ?) ON DUPLICATE KEY UPDATE level = ?'
  exec(q, {identifier, level, level}, function() end)
end

-- Update fish index: increment count and update max stats
function DB.UpdateFishIndex(identifier, fishId, size, weight)
  if db_mode == nil then
    print(('x_fishing: DB.UpdateFishIndex fallback: %s caught %s (size=%s weight=%s)'):format(identifier, fishId, tostring(size), tostring(weight)))
    return
  end

  local insert = [[
    INSERT INTO fishing_index (identifier, fish_id, caught_count, max_weight, max_size)
    VALUES (?, ?, 1, ?, ?)
    ON DUPLICATE KEY UPDATE
      caught_count = caught_count + 1,
      max_weight = GREATEST(max_weight, VALUES(max_weight)),
      max_size = GREATEST(max_size, VALUES(max_size))
  ]]
  exec(insert, {identifier, fishId, weight, size}, function() end)
end

-- Get summary: total distinct species caught and total count
function DB.GetFishSummary(identifier, cb)
  if db_mode == nil then if cb then cb({ species = 0, total = 0 }) end return end
  local q = [[
    SELECT COUNT(*) as species, SUM(caught_count) as total FROM fishing_index WHERE identifier = ?
  ]]
  query(q, {identifier}, function(result)
    if result and result[1] then
      cb({ species = tonumber(result[1].species) or 0, total = tonumber(result[1].total) or 0 })
    else
      cb({ species = 0, total = 0 })
    end
  end)
end

-- Gear durability helpers
function DB.GetGearDurability(identifier, item_name, cb)
  if db_mode == nil then if cb then cb(nil) end return end
  local q = 'SELECT durability FROM fishing_gear WHERE identifier = ? AND item_name = ? LIMIT 1'
  query(q, {identifier, item_name}, function(result)
    if result and result[1] then cb(tonumber(result[1].durability) or nil) else cb(nil) end
  end)
end

function DB.SetGearDurability(identifier, item_name, durability)
  if db_mode == nil then print(('x_fishing: DB.SetGearDurability fallback: %s %s -> %s'):format(identifier, item_name, tostring(durability))); return end
  local q = [[
    INSERT INTO fishing_gear (identifier, item_name, durability) VALUES (?, ?, ?)
    ON DUPLICATE KEY UPDATE durability = ?
  ]]
  exec(q, {identifier, item_name, durability, durability}, function() end)
end

function DB.AddOrInitGear(identifier, item_name, durability)
  if db_mode == nil then return end
  local q = [[
    INSERT INTO fishing_gear (identifier, item_name, durability)
    SELECT ?, ?, ? FROM DUAL
    WHERE NOT EXISTS (SELECT 1 FROM fishing_gear WHERE identifier = ? AND item_name = ?)
  ]]
  exec(q, {identifier, item_name, durability, identifier, item_name}, function() end)
end

-- Expose DB as global for FiveM script style
DB = DB
