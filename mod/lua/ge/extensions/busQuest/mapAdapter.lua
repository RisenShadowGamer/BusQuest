-- BusQuest — map adapter (v1.6.0)
-- The jobs (stops, distances, GPS, saving) work in lat/lon, which BeamNG.Earth provides. On every
-- other map (West Coast USA, Italy, map mods …) this adapter offers the same small interface using
-- the map's own coordinates: a flat local grid where 1 m east/north = the matching fraction of a
-- degree around (0, 0). These are NOT real-world coordinates — they only let the existing job code
-- run on the map's real roads (City Bus local routes, generated from map.getMap()).
-- Real-world modes (real city lines, tour network, scenic tours, challenge roads, worldwide search
-- starts) stay BeamNG.Earth-only; the main extension checks M.isEarth() for those.
-- Loaded as extension 'busQuest_mapAdapter'.

local M = {}

local M_PER_DEG_LAT, M_PER_DEG_LON = 110540, 111320

local function earthApi()
  local a = rawget(_G, 'beamngEarth_api')
  if a and type(a.version) == 'function' then
    local okV, v = pcall(a.version)
    if okV and v == 1 then return a end
  end
  return nil
end

function M.mapId()
  local ok, f = pcall(getMissionFilename)
  if not ok or type(f) ~= 'string' or f == '' then return nil end
  return f:match('levels/([^/]+)/')
end

-- BeamNG.Earth level loaded and its world active
function M.isEarth()
  local a = earthApi()
  if not a then return false end
  local ok, w = pcall(a.inWorld)
  return ok and w == true
end

local function playerVeh() return be and be:getPlayerVehicle(0) or nil end

local function groundZ(x, y, zHint)
  if be and be.getSurfaceHeightBelow then
    local ok, z = pcall(function() return be:getSurfaceHeightBelow(vec3(x, y, (zHint or 0) + 500)) end)
    if ok and type(z) == 'number' and z > -1e6 then return z end
  end
  return zHint or 0
end

-- nearest road node (any width) to a game position, from the map's road network
local function nearestRoadNode(x, y)
  local mp = rawget(_G, 'map')
  local okM, data = false, nil
  if mp and type(mp.getMap) == 'function' then okM, data = pcall(mp.getMap) end
  local nodes = okM and type(data) == 'table' and data.nodes or nil
  if type(nodes) ~= 'table' then return nil end
  local best, bestD = nil, 60
  for _, n in pairs(nodes) do
    if n.pos and (tonumber(n.radius) or 0) >= 2.5 then
      local d = math.sqrt((n.pos.x - x) ^ 2 + (n.pos.y - y) ^ 2)
      if d < bestD then best, bestD = n, d end
    end
  end
  return best
end

local adapter = {
  isAdapter = true,
  version = function() return 1 end,
  inWorld = function() return M.mapId() ~= nil and playerVeh() ~= nil end,
  ready = function() return true end,
  pose = function()
    local veh = playerVeh()
    if not veh then return nil end
    local p = veh:getPosition()
    local okV, vel = pcall(function() return veh:getVelocity() end)
    local speed = 0
    if okV and vel then speed = math.sqrt(vel.x ^ 2 + vel.y ^ 2 + vel.z ^ 2) end
    return { lat = p.y / M_PER_DEG_LAT, lon = p.x / M_PER_DEG_LON, speed = speed }
  end,
  toGame = function(lat, lon, h)
    local x, y = lon * M_PER_DEG_LON, lat * M_PER_DEG_LAT
    return vec3(x, y, groundZ(x, y, h))
  end,
  -- move the player's vehicle onto the road at that point (used by "Spawn bus at first stop")
  teleport = function(lat, lon, name)
    local veh = playerVeh()
    if not veh then return false, 'no vehicle' end
    local x, y = lon * M_PER_DEG_LON, lat * M_PER_DEG_LAT
    local n = nearestRoadNode(x, y)
    local pos = n and vec3(n.pos.x, n.pos.y, n.pos.z) or vec3(x, y, groundZ(x, y))
    local okR, rot = pcall(function() return quat(veh:getRotation()) end)
    if spawn and spawn.safeTeleport and okR and rot then
      spawn.safeTeleport(veh, pos + vec3(0, 0, 0.5), rot)
    else
      veh:setPositionRotation(pos.x, pos.y, pos.z + 0.5, 0, 0, 0, 1)
    end
    return true
  end,
  -- the game's own ground arrows, if this BeamNG version has them; the stop markers work regardless
  gpsSet = function(lat, lon, name)
    local gm = rawget(_G, 'core_groundMarkers')
    if gm and type(gm.setFocus) == 'function' then
      local x, y = lon * M_PER_DEG_LON, lat * M_PER_DEG_LAT
      pcall(gm.setFocus, vec3(x, y, groundZ(x, y)))
    end
    return true
  end,
  gpsClear = function()
    local gm = rawget(_G, 'core_groundMarkers')
    if gm and type(gm.setFocus) == 'function' then pcall(gm.setFocus, nil) end
  end,
  notify = function() end,
  on = function() return nil end,
  off = function() end,
}

-- the interface the jobs use: BeamNG.Earth when its world is active, else the adapter for this map
function M.get()
  if M.isEarth() then return earthApi() end
  if M.mapId() and M.mapId() ~= 'beamng_earth' then return adapter end
  return earthApi() -- BeamNG.Earth level still loading: its own messages apply
end

return M
