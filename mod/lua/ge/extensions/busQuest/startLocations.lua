-- BusQuest — starting locations for the welcome menu (v1.1.0, worldwide list v1.6.0)
-- Two kinds of places, each marked so the menu can say where it can be played:
--  * Real-world places (earth = true), playable on BeamNG.Earth: the places the mod has road-checked
--    coordinates for — City Bus terminals (cities.json), the Bus Tour network (tours_nordland.json), the start
--    points of the verified challenge roads (challenges.json) — and every town and city of 30 000+ people in the
--    bundled Natural Earth list (world_cities.json, public domain). On another map they are listed as
--    "needs BeamNG.Earth"; their coordinates are never used on a normal map.
--  * The current map's own spawn points (levels/<map>/info.json "spawnPoints", only those whose object
--    exists in the loaded level): playable on this map.
-- Places found by the BusQuest helper's online search are added with addOnline.
-- The list is built once per map; searching is a cheap filter, run only when the text changes.
-- Loaded as extension 'busQuest_startLocations'.

local M = {}

local function cityRoutes() return rawget(_G, 'busQuest_cityRoutes') end
local function tourRoutes() return rawget(_G, 'busQuest_tourRoutes') end
local function challengeRoutes() return rawget(_G, 'busQuest_challengeRoutes') end
local function location() return rawget(_G, 'busQuest_location') end

local list, byId, builtFor = {}, {}, nil
local WORLD_FILE = '/gameplay/busQuest/world_cities.json'
local world -- bundled Natural Earth towns and cities (30 000+ people), loaded once
M.LIMIT = 8

-- lower case, accents and special letters folded, so "andalsnes" finds "Åndalsnes" and "transfagarasan" finds "Transfăgărășan"
local FOLD = { ['ø'] = 'o', ['Ø'] = 'o', ['å'] = 'a', ['Å'] = 'a', ['æ'] = 'ae', ['Æ'] = 'ae', ['ä'] = 'a', ['Ä'] = 'a',
  ['ö'] = 'o', ['Ö'] = 'o', ['ü'] = 'u', ['Ü'] = 'u', ['é'] = 'e', ['è'] = 'e', ['ê'] = 'e', ['á'] = 'a', ['à'] = 'a',
  ['â'] = 'a', ['í'] = 'i', ['ó'] = 'o', ['ò'] = 'o', ['ú'] = 'u', ['ñ'] = 'n', ['ç'] = 'c', ['ă'] = 'a', ['â'] = 'a',
  ['î'] = 'i', ['ș'] = 's', ['ş'] = 's', ['ț'] = 't', ['ţ'] = 't', ['ß'] = 'ss' }
local function fold(s)
  s = tostring(s or '')
  s = s:gsub('[%z\1-\127\194-\244][\128-\191]*', function(ch) return FOLD[ch] or ch end)
  return s:lower()
end
M.fold = fold

local function nearKm(a, b)
  local r = math.pi / 180
  local dla, dlo = (b.lat - a.lat) * r, (b.lon - a.lon) * r
  local h = math.sin(dla / 2) ^ 2 + math.cos(a.lat * r) * math.cos(b.lat * r) * math.sin(dlo / 2) ^ 2
  return 12742 * math.asin(math.min(1, math.sqrt(h)))
end

local function add(e)
  local key = fold(e.name) .. '|' .. string.format('%.3f,%.3f', e.lat or e.x or 0, e.lon or e.y or 0)
  if byId[key] then return end -- no duplicates (same name at the same place)
  -- the same spot under another name (e.g. a town and a challenge starting at its station): one suggestion
  if e.lat and not e.snap then
    for _, o in ipairs(list) do
      if o.lat and nearKm(o, e) < 0.3 then
        if e.modes and o.modes and not o.modes:find(e.modes, 1, true) then o.modes = o.modes .. ' · ' .. e.modes
        elseif e.modes and not o.modes then o.modes = e.modes end
        return
      end
    end
  end
  e.id = key
  e.keyName, e.keyRegion, e.keyCountry, e.keySpot = fold(e.name), fold(e.region), fold(e.country), fold(e.spot)
  byId[key] = e
  table.insert(list, e)
end

local function mapId()
  local ok, f = pcall(getMissionFilename)
  if not ok or type(f) ~= 'string' then return nil end
  return f:match('levels/([^/]+)/')
end

local function earthReady()
  local a = rawget(_G, 'beamngEarth_api')
  if not a then return false end
  local ok, w = pcall(a.inWorld)
  return ok and w == true
end

local function prettify(s)
  return (tostring(s):gsub('^spawns?_', ''):gsub('_', ' '):gsub('(%a)([%w]*)', function(a, b) return a:upper() .. b end))
end

local function loadWorld()
  if not world then
    local ok, w = pcall(jsonReadFile, WORLD_FILE)
    world = (ok and type(w) == 'table' and type(w.rows) == 'table') and w or { rows = {}, countries = {} }
  end
  return world
end

local function buildEarth()
  local C, T, CH = cityRoutes(), tourRoutes(), challengeRoutes()
  -- City Bus terminals
  if C and C.cityIds then
    for _, cid in ipairs(C.cityIds()) do
      local c = C.getCity(cid)
      if c and c.terminal then
        add({ name = c.name, spot = c.terminal.name, region = c.region, country = c.country, lat = c.terminal.lat,
          lon = c.terminal.lon, kind = 'terminal', modes = 'City Bus · Bus Tour', map = 'BeamNG.Earth', earth = true })
      end
    end
  end
  -- Bus Tour network
  if T and T.places then
    local area = T.area and T.area() or {}
    for _, p in ipairs(T.places()) do
      add({ name = p.name, spot = p.spot, region = area.region, country = area.country, lat = p.lat, lon = p.lon,
        kind = p.town and 'town' or 'place', modes = 'Bus Tour', map = 'BeamNG.Earth', earth = true })
    end
  end
  -- every town and city of 30 000+ people worldwide (Natural Earth, bundled: works offline). The start is moved to
  -- the nearest road a bus can use when you arrive.
  loadWorld()
  local cn = world.countries or {}
  M._world = world
  -- challenge road starts
  if CH and CH.starts then
    for _, r in ipairs(CH.starts()) do
      add({ name = r.spot, spot = 'Start of ' .. r.name, region = r.region, country = r.country, lat = r.lat, lon = r.lon,
        kind = 'challenge', modes = r.playable and 'Bus Challenge' or nil, map = 'BeamNG.Earth', earth = true, road = r.name })
    end
  end
  local checked = {} -- checked places by folded name
  for _, o in ipairs(list) do if o.lat then checked[o.keyName] = checked[o.keyName] or {} table.insert(checked[o.keyName], o) end end
  for _, r in ipairs(world.rows) do
    if type(r) == 'table' and type(r[1]) == 'string' and tonumber(r[3]) and tonumber(r[4]) then
      local e = { name = r[1], country = cn[r[2]] or nil, lat = r[3], lon = r[4], pop = tonumber(r[5]) or 0, kind = 'city',
        modes = 'City Bus · Bus Tour · Sightseeing', map = 'BeamNG.Earth', earth = true, snap = true, spot = 'Natural Earth' }
      -- same town as a checked place (within 5 km, same name): keep the checked, road-safe one
      local dup = false
      for _, o in ipairs(checked[fold(e.name)] or {}) do
        if nearKm(o, e) < 5 then dup = true break end
      end
      if not dup then add(e) end
    end
  end
end

local function buildLevel(id)
  local mapName = location() and location().get().mapName or prettify(id)
  local ok, info = pcall(jsonReadFile, '/levels/' .. id .. '/info.json')
  if not ok or type(info) ~= 'table' or type(info.spawnPoints) ~= 'table' then return end
  for _, sp in ipairs(info.spawnPoints) do
    local name = type(sp) == 'table' and sp.objectname
    local obj = name and scenetree and scenetree.findObject and scenetree.findObject(name)
    if obj then -- only spawn points that exist in the loaded level
      local okP, pos = pcall(function() return obj:getPosition() end)
      if okP and pos then
        local title = type(sp.translationId) == 'string' and not sp.translationId:find('%.') and sp.translationId or prettify(name)
        add({ name = title, spot = 'Spawn point', region = nil, country = nil, map = mapName, kind = 'spawn',
          object = name, x = pos.x, y = pos.y, z = pos.z, earth = false })
      end
    end
  end
end

-- Build (once per map) the list of usable starting places.
function M.build(force)
  local id = mapId()
  local key = tostring(id) .. (earthReady() and '|earth' or '')
  if not force and builtFor == key then return end
  list, byId, builtFor = {}, {}, key
  M.onEarth = id == 'beamng_earth'
  if id and not M.onEarth then buildLevel(id) end -- this map's own spawn points first
  buildEarth() -- real-world places (playable on BeamNG.Earth)
end

-- can this place be started from here? Real-world places only on BeamNG.Earth, spawn points only on their own map
function M.playable(e)
  if not e then return false end
  if e.earth then return mapId() == 'beamng_earth' end
  return e.kind == 'spawn'
end
-- 'here' (this map's own place), 'earth' (real world, and you are on BeamNG.Earth), 'needsEarth'
function M.category(e)
  if not e then return nil end
  if not e.earth then return 'here' end
  return mapId() == 'beamng_earth' and 'earth' or 'needsEarth'
end

-- bundled towns near a real-world position (for regional tours without the helper, and "near <town>" labels)
function M.nearCities(lat, lon, km)
  local w, out = loadWorld(), {}
  lat, lon = tonumber(lat), tonumber(lon)
  if not lat or not lon then return out end
  local p = { lat = lat, lon = lon }
  local dLat = km / 111
  for _, r in ipairs(w.rows) do
    if type(r) == 'table' and tonumber(r[3]) and math.abs(r[3] - lat) <= dLat then
      local e = { lat = r[3], lon = r[4] }
      local d = nearKm(p, e)
      if d <= km then
        local pop = tonumber(r[5]) or 0
        table.insert(out, { name = r[1], lat = r[3], lon = r[4], km = d, population = pop * 1000,
          kind = pop >= 100 and 'city' or 'town', country = (w.countries or {})[r[2]] })
      end
    end
  end
  table.sort(out, function(a, b) return a.km < b.km end)
  return out
end
function M.nearestCity(lat, lon, km) return M.nearCities(lat, lon, km or 25)[1] end

function M.count() M.build() return #list end

-- A place picked from the worldwide online search (OpenStreetMap via Photon, asked by the BusQuest helper).
-- Only real numbers within valid ranges are accepted; the start is moved to the nearest bus road later.
local online = {}
function M.addOnline(name, region, country, lat, lon, kind)
  lat, lon = tonumber(lat), tonumber(lon)
  if type(name) ~= 'string' or name == '' or not lat or not lon or lat < -85 or lat > 85 or lon < -180 or lon > 180 then return nil end
  local id = ('online|%s|%.4f,%.4f'):format(fold(name), lat, lon)
  online[id] = { id = id, name = name, region = type(region) == 'string' and region ~= '' and region or nil,
    country = type(country) == 'string' and country ~= '' and country or nil, lat = lat, lon = lon, kind = kind or 'town',
    map = 'BeamNG.Earth', earth = true, online = true, snap = true, spot = 'OpenStreetMap', modes = 'City Bus · Bus Tour · Sightseeing' }
  return id
end
function M.onlineEntry(id)
  local e = online[id]
  return e and { id = e.id, name = e.name, region = e.region, country = e.country, map = e.map, kind = 'town', modes = e.modes,
    earth = true, online = true, spot = e.spot, playable = M.playable(e), category = M.category(e) } or nil
end

function M.get(id) M.build() return byId[id] or online[id] end

local KIND_RANK = { terminal = 0, town = 1, spawn = 1, city = 2, place = 3, challenge = 4 }

-- Case-insensitive, partial matching on name, spot, region and country. At most M.LIMIT results.
function M.search(text)
  M.build()
  local q = fold(text):gsub('^%s+', ''):gsub('%s+$', '')
  if q == '' then return { query = text, results = {}, total = 0 } end
  local hits = {}
  for _, e in ipairs(list) do
    local score
    if e.keyName:sub(1, #q) == q then score = 100
    elseif e.keyName:find('[%s%-%(]' .. q:gsub('%p', '%%%0')) then score = 85
    elseif e.keyName:find(q, 1, true) then score = 70
    elseif e.keyCountry ~= '' and e.keyCountry:sub(1, #q) == q then score = 50
    elseif e.keyRegion ~= '' and e.keyRegion:find(q, 1, true) then score = 40
    elseif e.keySpot ~= '' and e.keySpot:find(q, 1, true) then score = 30 end
    if score then table.insert(hits, { e = e, s = score, p = M.playable(e) }) end
  end
  table.sort(hits, function(a, b)
    if a.s ~= b.s then return a.s > b.s end
    if a.p ~= b.p then return a.p end -- places you can start from here first
    local pa, pb = a.e.pop or 0, b.e.pop or 0
    if (pa > 0 or pb > 0) and pa ~= pb then return pa > pb end -- bigger towns first
    local ra, rb = KIND_RANK[a.e.kind] or 5, KIND_RANK[b.e.kind] or 5
    if ra ~= rb then return ra < rb end
    return a.e.keyName < b.e.keyName
  end)
  local out = {}
  for i = 1, math.min(M.LIMIT, #hits) do
    local e = hits[i].e
    table.insert(out, { id = e.id, name = e.name, spot = e.spot, region = e.region, country = e.country, map = e.map,
      kind = e.kind, modes = e.modes, earth = e.earth or false, playable = M.playable(e), category = M.category(e) })
  end
  return { query = text, results = out, total = #hits }
end

function M.onClientStartMission() builtFor = nil end
function M.onExtensionLoaded() builtFor = nil end

return M
