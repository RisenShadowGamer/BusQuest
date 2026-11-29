-- BusQuest — passengers visible in the seats (v1.9.0)
-- Uses BeamNG's own seat system (BeamNG 0.40+: extension gameplay_seatOccupants): seats are the 'occupant_generic' parts
-- in a vehicle's seat_occupant slots, and the game can put a seated dummy person (real weight) in them.
-- Functions used: usesSeatSystem(vehId), getSeats(vehId) → { {seatId, isDriver, occupantType}, ... },
-- setDummyOccupant(vehId, seatId, kg), clearDummyOccupant(vehId, seatId), getPlayerPresence(0), requestEnterBestSeat(vehId, 0).
-- How these are used, and the stock city bus's seat slot names, follow Cargo Earth (themazzy/cargo-earth, MIT), which
-- drives the same system. Without the seat system (older BeamNG, most mod buses) nothing is shown and nothing breaks.
-- Loaded as extension 'busQuest_seats'.

local M = {}

M.PASSENGER_KG = 75
-- The stock city bus (vehicles/citybus, BeamNG 0.40, citybus_seats.jbeam): most of its passenger seat slots are empty by
-- default, so a seat occupant part is put into each before the bus spawns. Unknown slot names are ignored by the game.
M.CITYBUS_SEATS = {
  '1LA', '1LB', '1RA', '1RB', '2LW', '2LA', '2RW', '2RA', '3LW', '3LA', '3RW', '3RA', '4LW', '4LA', '4RW', '4RA',
  '5LA', '5LB', '5LC', '6LW', '6LA', '6RW', '6RA', '7LA', '7LB', '7LC', '7RA', '7RB', '7RC', '8LW', '8LA', '8RW',
  '8RA', '8C' }

local function ext(name)
  local e = (extensions and extensions[name]) or rawget(_G, name)
  if not e and extensions and extensions.load then
    pcall(extensions.load, name)
    e = (extensions and extensions[name]) or rawget(_G, name)
  end
  return e
end
local function sys()
  local so = ext('gameplay_seatOccupants')
  if so and so.getSeats and so.setDummyOccupant and so.clearDummyOccupant then return so end
  return nil
end
function M.available() return sys() ~= nil end

-- ---------------------------------------------------------------- the stock city bus with every seat fitted
-- Returns a config TABLE (as BeamNG's vehicle spawn accepts) for model 'citybus' with an occupant part in every
-- passenger seat slot, from the chosen config (key or .pc path, '' = the model's default). nil if anything is unknown.
function M.citybusConfig(chosen)
  if not sys() then return nil end
  local V = rawget(_G, 'core_vehicles')
  local file
  if type(chosen) == 'string' and chosen ~= '' then
    file = chosen:find('%.pc$') and chosen or ('vehicles/citybus/' .. chosen .. '.pc')
  else
    local ok, info = pcall(function() return V and V.getModel and V.getModel('citybus') end)
    if not ok or type(info) ~= 'table' then return nil end
    local m = type(info.model) == 'table' and info.model or {}
    local def = type(m.default_pc) == 'string' and m.default_pc or nil
    if def then
      file = def:find('%.pc$') and def or ('vehicles/citybus/' .. def .. '.pc')
    else
      -- no default named: a city configuration (not a coach / highway one), like Cargo Earth
      local keys = {}
      for k in pairs(type(info.configs) == 'table' and info.configs or {}) do keys[#keys + 1] = k end
      table.sort(keys)
      local pick
      for _, k in ipairs(keys) do local l = k:lower() if l:find('city', 1, true) and not l:find('coach', 1, true) and not l:find('highway', 1, true) then pick = k break end end
      pick = pick or keys[1]
      if not pick then return nil end
      local entry = info.configs[pick]
      file = type(entry) == 'table' and type(entry.pcFilename) == 'string' and entry.pcFilename or ('vehicles/citybus/' .. pick .. '.pc')
    end
  end
  local ok, cfg = pcall(jsonReadFile, file)
  if not ok or type(cfg) ~= 'table' or type(cfg.parts) ~= 'table' then return nil end
  for _, id in ipairs(M.CITYBUS_SEATS) do
    if cfg.parts['seat_occupant_' .. id] == nil or cfg.parts['seat_occupant_' .. id] == '' then cfg.parts['seat_occupant_' .. id] = 'occupant_generic' end
  end
  return cfg
end

-- ---------------------------------------------------------------- who sits where (pure)
local function hash(s)
  local h = 5381
  for i = 1, #s do h = (h * 33 + s:byte(i)) % 2147483647 end
  return h
end

-- passenger seats in a fixed, scattered order for this route (people keep their seats as others get on and off)
function M.order(seats, seed)
  local out = {}
  for _, s in ipairs(type(seats) == 'table' and seats or {}) do
    if type(s) == 'table' and s.seatId ~= nil and not s.isDriver and s.occupantType ~= 'player' then
      out[#out + 1] = { id = s.seatId, key = hash(tostring(seed or '') .. ':' .. tostring(s.seatId)), dummy = s.occupantType == 'dummy' }
    end
  end
  table.sort(out, function(a, b) if a.key ~= b.key then return a.key < b.key end return tostring(a.id) < tostring(b.id) end)
  return out
end

-- what to change so that n people sit: { add = {seatId...}, remove = {seatId...}, shown, seats }
function M.plan(seats, n, seed)
  local order = M.order(seats, seed)
  n = math.max(0, math.floor(tonumber(n) or 0))
  local add, remove = {}, {}
  for i, s in ipairs(order) do
    if i <= n and not s.dummy then add[#add + 1] = s.id
    elseif i > n and s.dummy then remove[#remove + 1] = s.id end
  end
  return { add = add, remove = remove, shown = math.min(n, #order), seats = #order }
end

-- ---------------------------------------------------------------- the game calls
-- Seat n passengers in vehicle vehId. Returns { shown, seats } or nil when the vehicle has no seat system.
function M.sync(vehId, n, seed)
  local so = sys()
  if not so or not vehId then return nil end
  if so.usesSeatSystem then
    local okU, uses = pcall(so.usesSeatSystem, vehId)
    if not okU or not uses then return nil end
  end
  local okS, seats = pcall(so.getSeats, vehId)
  if not okS or type(seats) ~= 'table' then return nil end
  local p = M.plan(seats, n, seed)
  for _, id in ipairs(p.remove) do pcall(so.clearDummyOccupant, vehId, id) end
  for _, id in ipairs(p.add) do pcall(so.setDummyOccupant, vehId, id, M.PASSENGER_KG) end
  return { shown = p.shown, seats = p.seats }
end

-- After the mod spawned a bus: once the game knows its seats, sit the player in the driver's seat (as Cargo Earth does),
-- tried for a few seconds once; a vehicle that refuses is left alone.
local watch
function M.watchSeat(vehId) watch = vehId and { id = vehId, t = 0 } or nil end
function M.tick(dt)
  if not watch then return end
  watch.t = watch.t + (dt or 0)
  if watch.t > 8 then watch = nil return end
  if watch.t < 1 then return end
  local so = sys()
  if not (so and so.requestEnterBestSeat) then watch = nil return end
  local okU, uses = pcall(function() return so.usesSeatSystem and so.usesSeatSystem(watch.id) end)
  if not okU then watch = nil return end
  if not uses then return end -- maybe still loading: try again until the time is up
  local okP, pres = pcall(function() return so.getPlayerPresence and so.getPlayerPresence(0) end)
  local seated = okP and type(pres) == 'table' and pres.vehicleId == watch.id and pres.seatId ~= nil
  local id = watch.id
  watch = nil
  if not seated then pcall(so.requestEnterBestSeat, id, 0) end
end

return M
