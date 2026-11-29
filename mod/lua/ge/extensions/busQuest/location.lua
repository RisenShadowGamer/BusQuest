-- BusQuest — where is the player? (v1.0.1)
-- Works out the current map and, on BeamNG.Earth, the player's real position, and which of the
-- mod's route areas (City Bus cities, the Bus Tour network) the player is in. Names come from the mod's own data
-- files, from BeamNG.Earth's place() (the street / place / region / country its status bar shows, v1.6.0), from
-- places picked in the start search, or from the bundled world town list ("near <town>"); nothing is guessed.
-- Elsewhere it says "Unknown region" (BeamNG.Earth) or the map's name.
-- Checked about once a second and right after a teleport (BeamNG.Earth 'teleported' event, if it
-- fires). Route data is only refreshed when the map changes or the position moves meaningfully.
-- Loaded as extension 'busQuest_location'.

local M = {}

M.CFG = {
  checkS = 1.0,      -- position check interval (data check only, no gameplay timer)
  movedKm = 3,       -- moving further than this since the last refresh = new location
  cityKm = 15,       -- within this distance of a City Bus city's stops = "in that city"
  areaKm = 40,       -- within this distance of a Bus Tour network place = "in the network area"
  nearRoadKm = 30,   -- within this distance of a challenge road = "near <road>"
}

local function cityRoutes() return rawget(_G, 'busQuest_cityRoutes') end
local function tourRoutes() return rawget(_G, 'busQuest_tourRoutes') end
local function challengeRoutes() return rawget(_G, 'busQuest_challengeRoutes') end

local cur = { version = 0, mapId = nil, label = 'Locating…' }
-- places the player picked in the start search (names from OpenStreetMap / the mod's data), newest first
local known = {}
M.KNOWN_KM = 20
function M.addKnownPlace(p)
  if not p or not tonumber(p.lat) or not tonumber(p.lon) or type(p.name) ~= 'string' then return end
  table.insert(known, 1, { name = p.name, region = p.region, country = p.country, lat = tonumber(p.lat), lon = tonumber(p.lon) })
  while #known > 20 do table.remove(known) end
end
local lastPos, lastMap, timer, pending = nil, nil, 0, true
local levelNames = {}

local function havKm(la1, lo1, la2, lo2)
  local r = math.pi / 180
  local dla, dlo = (la2 - la1) * r, (lo2 - lo1) * r
  local h = math.sin(dla / 2) ^ 2 + math.cos(la1 * r) * math.cos(la2 * r) * math.sin(dlo / 2) ^ 2
  return 12742 * math.asin(math.min(1, math.sqrt(h)))
end

local function mapId()
  local ok, f = pcall(getMissionFilename)
  if not ok or type(f) ~= 'string' or f == '' then return nil end
  return f:match('levels/([^/]+)/') or f
end

-- Readable map name: the level's info.json title, unless it is a translation key; else the folder name.
local function mapName(id)
  if not id then return 'No map loaded' end
  if id == 'beamng_earth' then return 'BeamNG.Earth' end
  if levelNames[id] then return levelNames[id] end
  local name
  local ok, info = pcall(jsonReadFile, '/levels/' .. id .. '/info.json')
  if ok and type(info) == 'table' and type(info.title) == 'string' and info.title ~= '' and not info.title:find('^levels%.') then
    name = info.title
  else
    name = (id:gsub('_', ' '):gsub('(%a)([%w]*)', function(a, b) return a:upper() .. b end))
  end
  levelNames[id] = name
  return name
end

local function earthPose()
  local a = rawget(_G, 'beamngEarth_api')
  if not a then return nil end
  local okW, inWorld = pcall(a.inWorld)
  if not okW or not inWorld then return nil end
  local okP, p = pcall(a.pose)
  if okP and type(p) == 'table' and tonumber(p.lat) and tonumber(p.lon) then return p end
  return nil
end

-- distance from a position to the nearest of a list of points
-- BeamNG.Earth's own name for where the player is (status bar), or nil
local function earthPlace()
  local a = rawget(_G, 'beamngEarth_api')
  if not a or type(a.place) ~= 'function' then return nil end
  local ok, p = pcall(a.place)
  if not ok or type(p) ~= 'table' then return nil end
  local function s(v) return type(v) == 'string' and v ~= '' and v or nil end
  local out = { place = s(p.place), region = s(p.region), country = s(p.country), street = s(p.street) }
  if not out.place and not out.region and not out.country then return nil end
  return out
end
M._earthPlace = earthPlace

local function placeLabel(ep)
  local t = {}
  if ep.region and ep.region ~= ep.place then t[#t + 1] = ep.region end
  if ep.country then t[#t + 1] = ep.country end
  local tail = table.concat(t, ', ')
  if ep.place then return tail ~= '' and (ep.place .. ' · ' .. tail) or ep.place end
  return tail
end

local function nearestKm(lat, lon, pts)
  local best = math.huge
  for _, p in ipairs(pts or {}) do
    if tonumber(p.lat) and tonumber(p.lon) then best = math.min(best, havKm(lat, lon, p.lat, p.lon)) end
  end
  return best
end

local function compute(id, pose)
  local loc = { mapId = id, mapName = mapName(id), onEarth = pose ~= nil, cities = {} }
  if not pose then
    -- not on BeamNG.Earth (or no position yet): the mod's real-world areas do not apply here
    loc.label = loc.mapName
    loc.region, loc.country = nil, nil
    loc.tour = { inside = false }
    return loc
  end
  loc.lat, loc.lon = pose.lat, pose.lon
  -- City Bus cities
  local C = cityRoutes()
  local cityHere
  if C and C.cityIds then
    for _, cid in ipairs(C.cityIds()) do
      local area = C.cityArea(cid)
      if area then
        local km = nearestKm(pose.lat, pose.lon, area.points)
        local e = { id = cid, name = area.name, region = area.region, country = area.country, km = km, inside = km <= M.CFG.cityKm }
        table.insert(loc.cities, e)
        if e.inside and (not cityHere or km < cityHere.km) then cityHere = e end
      end
    end
  end
  loc.city = cityHere
  -- Bus Tour / Scenic network
  local T = tourRoutes()
  if T and T.nearestNode then
    local nodeId, km = T.nearestNode(pose.lat, pose.lon)
    local townId = T.nearestNode(pose.lat, pose.lon, true)
    local area = T.area and T.area() or {}
    local n = nodeId and T.getNode(nodeId)
    loc.tour = { inside = km <= M.CFG.areaKm, km = km, nearest = n and n.name or nil, nearestTown = townId,
      region = area.region, country = area.country }
  else
    loc.tour = { inside = false }
  end
  -- nearest challenge road (gives a country / region from challenges.json)
  local CH = challengeRoutes()
  if CH and CH.nearestRoad then
    local r, km = CH.nearestRoad(pose.lat, pose.lon)
    if r and km <= M.CFG.nearRoadKm then loc.road = { id = r.id, name = r.name, region = r.region, country = r.country, km = km } end
  end
  -- label: the mod's data, BeamNG.Earth's place name, a searched place, a nearby bundled town; otherwise "Unknown region"
  local ep = earthPlace()
  loc.earthPlace = ep
  if cityHere and cityHere.country then
    loc.region, loc.country = cityHere.region, cityHere.country
    loc.label = ('%s, %s'):format(cityHere.name, cityHere.country)
  elseif ep then
    loc.region, loc.country, loc.fromPlace = ep.region, ep.country, true
    loc.label = placeLabel(ep)
  elseif loc.tour.inside and loc.tour.country then
    loc.region, loc.country = loc.tour.region, loc.tour.country
    loc.label = ('%s · %s, %s'):format(loc.tour.nearest or '', loc.tour.region or '', loc.tour.country)
  elseif loc.road then
    loc.region, loc.country = loc.road.region, loc.road.country
    loc.label = ('Near %s · %s'):format(loc.road.name, loc.road.country)
  elseif (function()
      for _, k in ipairs(known) do
        if havKm(pose.lat, pose.lon, k.lat, k.lon) <= M.KNOWN_KM then loc.knownPlace = k return true end
      end
      return false
    end)() then
    local k = loc.knownPlace
    loc.region, loc.country = k.region, k.country
    loc.label = k.name .. ((k.region or k.country) and (' · ' .. table.concat((function() local t = {} if k.region then t[#t + 1] = k.region end if k.country then t[#t + 1] = k.country end return t end)(), ', ')) or '')
  else
    local SL = rawget(_G, 'busQuest_startLocations')
    local town = SL and SL.nearestCity and SL.nearestCity(pose.lat, pose.lon, 25)
    if town then
      loc.country = town.country
      loc.label = ('Near %s%s'):format(town.name, town.country and (' · ' .. town.country) or '')
    else
      loc.label = ('Unknown region (%.3f, %.3f)'):format(pose.lat, pose.lon)
    end
  end
  return loc
end

-- Call every frame; does real work about once a second or right after a teleport.
-- Returns true when the location changed meaningfully (new map / moved far / position appeared).
function M.update(dt, teleported)
  timer = timer + (dt or 0)
  if teleported then pending = true end
  if not pending and timer < M.CFG.checkS then return false end
  timer = 0
  if not pending and cur.onEarth and not cur.fromPlace and not cur.city then
    local ep = earthPlace()
    if ep then cur.earthPlace, cur.region, cur.country, cur.fromPlace, cur.label = ep, ep.region, ep.country, true, placeLabel(ep) end
  end
  local id = mapId()
  local pose = earthPose()
  local changed = pending or id ~= lastMap or ((pose ~= nil) ~= (lastPos ~= nil))
  if not changed and pose and lastPos and havKm(pose.lat, pose.lon, lastPos.lat, lastPos.lon) > M.CFG.movedKm then changed = true end
  if not changed then return false end
  -- BeamNG.Earth can report the old position for a moment after a teleport: keep checking until stable
  if pending and pose and lastPos and havKm(pose.lat, pose.lon, lastPos.lat, lastPos.lon) < 0.05 and teleported then return false end
  pending = false
  lastMap = id
  lastPos = pose and { lat = pose.lat, lon = pose.lon } or nil
  local v = cur.version + 1
  cur = compute(id, pose)
  cur.version = v
  return true
end

function M.get() return cur end
function M.force() pending = true end

function M.onClientStartMission() pending = true levelNames = {} end
function M.onClientEndMission() pending = true end
function M.onExtensionLoaded() pending = true end

return M
