-- BusQuest — City Bus routes
-- Loads cities (gameplay/busQuest/cities.json) and their line files, describes the
-- lines, and builds a stop plan for a chosen distance.
-- Loaded as extension 'busQuest_cityRoutes'.
--
-- Only real stop positions from the data files are used (NSR / OSM). The road between
-- stops is driven with BeamNG.Earth's GPS, so routes follow real roads.
-- Distances are estimates: straight line between stops × ROAD_FACTOR.

local M = {}

local LOG = 'busQuest.city'
local CITIES_FILE = '/gameplay/busQuest/cities.json'
local ROAD_FACTOR = 1.35       -- roads are longer than straight lines
local SAME_STOP_M = 150        -- terminus of one direction ≈ first stop of the other
local MAX_STEPS = 100000       -- loop guard

local cities, cityOrder, defaultCity = {}, {}, nil

-- ---------------------------------------------------------------- helpers
local function hav(lat1, lon1, lat2, lon2)
  local r = 6371000
  local p1, p2 = math.rad(lat1), math.rad(lat2)
  local dp, dl = p2 - p1, math.rad(lon2 - lon1)
  local h = math.sin(dp / 2) ^ 2 + math.cos(p1) * math.cos(p2) * math.sin(dl / 2) ^ 2
  return 2 * r * math.asin(math.min(1, math.sqrt(h)))
end

local function legM(a, b) return hav(a.lat, a.lon, b.lat, b.lon) * ROAD_FACTOR end

local function readJson(path)
  local ok, t = pcall(jsonReadFile, path)
  if ok and type(t) == 'table' then return t end
  return nil
end

local function validStop(s)
  return type(s) == 'table' and type(s.name) == 'string' and tonumber(s.lat) and tonumber(s.lon)
    and math.abs(s.lat) <= 90 and math.abs(s.lon) <= 180
end

local function lineLengthM(route)
  local d = 0
  for i = 2, #route.stops do d = d + legM(route.stops[i - 1], route.stops[i]) end
  return d
end

local function describe(city, route)
  local from, to = route.stops[1].name, route.stops[#route.stops].name
  local via, hubs = {}, {}
  for _, h in ipairs(city.hubs or {}) do hubs[h] = true end
  for i = 2, #route.stops - 1 do
    local n = route.stops[i].name
    if hubs[n] and #via < 2 then table.insert(via, n) end
  end
  if #via == 0 and #route.stops > 4 then
    table.insert(via, route.stops[math.floor(#route.stops / 2)].name)
  end
  local txt = ('From %s to %s'):format(from, to)
  if #via > 0 then txt = txt .. ' via ' .. table.concat(via, ' and ') end
  return txt .. ('. %d stops, about %.0f km one way.'):format(#route.stops, route.lengthKm)
end

-- ---------------------------------------------------------------- loading
function M.load()
  cities, cityOrder, defaultCity = {}, {}, nil
  local idx = readJson(CITIES_FILE)
  if not idx or type(idx.cities) ~= 'table' then
    log('E', LOG, 'could not read ' .. CITIES_FILE)
    return
  end
  for _, c in ipairs(idx.cities) do
    local data = c.file and readJson(c.file)
    if not data or type(data.routes) ~= 'table' then
      log('E', LOG, ('city %s: could not read %s'):format(tostring(c.id), tostring(c.file)))
    else
      local city = { id = c.id, name = c.name or data.city or c.id, area = c.area or '', description = c.description or '',
        operator = data.operator or '', hubs = c.hubs, routes = {}, byId = {},
        country = type(c.country) == 'string' and c.country or nil, region = type(c.region) == 'string' and c.region or nil }
      local t = c.terminal
      if type(t) == 'table' and t.name and tonumber(t.lat) and tonumber(t.lon) then
        city.terminal = { name = t.name, kind = t.kind or 'terminal', lat = t.lat, lon = t.lon }
      end
      for _, r in ipairs(data.routes) do
        local stops = {}
        for _, s in ipairs(r.stops or {}) do
          if validStop(s) then table.insert(stops, { name = s.name, lat = s.lat, lon = s.lon }) end
        end
        if #stops >= 2 and r.id then
          local route = { id = r.id, ref = tostring(r.ref or '?'), destination = r.destination or stops[#stops].name,
            color = r.color or '#555555', stops = stops }
          route.lengthKm = lineLengthM(route) / 1000
          route.name = r.name or ('Line %s %s – %s'):format(route.ref, stops[1].name, stops[#stops].name)
          route.description = r.description or describe(city, route)
          table.insert(city.routes, route)
          city.byId[route.id] = route
        else
          log('W', LOG, ('city %s: skipped route %s (needs an id and 2+ valid stops)'):format(city.id, tostring(r.id)))
        end
      end
      if #city.routes > 0 then
        cities[city.id] = city
        table.insert(cityOrder, city.id)
        log('I', LOG, ('%s: %d lines'):format(city.name, #city.routes))
      end
    end
  end
  defaultCity = (idx.default and cities[idx.default]) and idx.default or cityOrder[1]
  if #cityOrder == 0 then log('I', LOG, 'no bundled city lines: City Bus uses the real lines around you (helper) or local routes') end
end

-- ---------------------------------------------------------------- real lines near the player (v1.6.0)
-- Bus lines from OpenStreetMap around where you are, given by the BusQuest helper (route=bus relations with their
-- stops in order). They become one extra "city" (id M.NEARBY) so the City Bus screen, previews, both directions of a
-- line and the job work exactly as for the bundled lines. Not part of cityIds(): the location check uses only the
-- bundled cities. lines: { {id, ref, name, from, to, colour, operator, km, stops = {{name, lat, lon}, ...}}, ... }
M.NEARBY = 'nearby'
M.NEARBY_MAX = 24
-- ---------------------------------------------------------------- one direction only (v1.10.6)
-- Some lines (older OpenStreetMap mapping, e.g. Durham Region Transit in Oshawa) list the stops of both directions in
-- one line: "Simcoe NB @ Beatrice", "Simcoe SB @ Beatrice", "Centre SB @ Gibb" (a one-way pair) ... Driving it took
-- you down side streets to the other direction's stops and back. When stop names carry a direction (NB/SB/EB/WB,
-- Northbound/Southbound/Eastbound/Westbound), a stop whose direction points against the way the line goes there is
-- dropped. The way the line goes = from the stop two before to the stop two after. Lines without these words are
-- left as they are; nothing is dropped if fewer than two stops carry a direction or too few stops would be left.
local DIR_WORDS = { northbound = 0, eastbound = 90, southbound = 180, westbound = 270 }
local DIR_ABBR = { NB = 0, EB = 90, SB = 180, WB = 270 }
local function stopDirection(name)
  if type(name) ~= 'string' then return nil end
  local low = name:lower()
  for w, b in pairs(DIR_WORDS) do if low:find('%f[%a]' .. w .. '%f[%A]') then return b end end
  for w, b in pairs(DIR_ABBR) do
    if name:find('%f[%w]' .. w .. '%f[%W]') or name:find('%f[%w]' .. w:sub(1, 1) .. '/' .. w:sub(2, 2) .. '%f[%W]') then return b end
  end
  return nil
end
local function bearing(a, b)
  local dx = (b.lon - a.lon) * math.cos(math.rad((a.lat + b.lat) / 2)) * 111320
  local dy = (b.lat - a.lat) * 110540
  return math.deg(math.atan2(dx, dy)) % 360, math.sqrt(dx * dx + dy * dy)
end
local function angleDiff(a, b) local d = math.abs(a - b) % 360 return d > 180 and 360 - d or d end
local function oneDirection(stops)
  local n, tagged = #stops, 0
  local dir = {}
  for i, st in ipairs(stops) do dir[i] = stopDirection(st.name) if dir[i] then tagged = tagged + 1 end end
  if tagged < 2 or n < 4 then return stops, 0 end
  local drop = {}
  for i = 1, n do
    if dir[i] then
      local a, b = stops[math.max(1, i - 2)], stops[math.min(n, i + 2)]
      local brg, len = bearing(a, b)
      if len > 100 and angleDiff(brg, dir[i]) > 120 then drop[i] = true end
    end
  end
  local out = {}
  for i, st in ipairs(stops) do if not drop[i] then out[#out + 1] = st end end
  if #out < 2 or #out < n * 0.4 then return stops, 0 end -- not a both-directions list after all: keep it as mapped
  return out, n - #out
end
M._oneDirection, M._stopDirection = oneDirection, stopDirection -- tests

function M.setNearby(name, lines, info)
  for i = #cityOrder, 1, -1 do if cityOrder[i] == M.NEARBY then table.remove(cityOrder, i) end end
  cities[M.NEARBY] = nil
  if type(lines) ~= 'table' or #lines == 0 then return 0 end
  local entur = info and info.source == 'entur'
  local city = { id = M.NEARBY, name = name or 'Nearby', area = entur and 'real lines · Entur' or 'real lines · OpenStreetMap',
    description = entur and 'Bus lines around you from Entur (Norway’s national timetable data).' or 'Bus lines around you from OpenStreetMap.',
    operator = '', hubs = {}, routes = {}, byId = {}, dynamic = true, country = info and info.country, region = info and info.region,
    source = entur and 'entur' or 'osm' }
  -- Big networks have far more lines in the area than the phone shows (NEARBY_MAX). Keep the ones that come closest
  -- to you (nearest stop to info.lat/lon), not the first ones by number: in Oshawa the first 24 by number were
  -- Durham's regional and night lines, and the town's own lines were left out (v1.10.2).
  local plat, plon = info and tonumber(info.lat), info and tonumber(info.lon)
  local ranked = {}
  for i, l in ipairs(lines) do
    local near = math.huge
    if plat and plon and type(l) == 'table' and type(l.stops) == 'table' then
      for _, st in ipairs(l.stops) do
        local la, lo = type(st) == 'table' and tonumber(st[2] or st.lat), type(st) == 'table' and tonumber(st[3] or st.lon)
        if la and lo then near = math.min(near, hav(plat, plon, la, lo)) end
      end
    end
    ranked[#ranked + 1] = { l = l, near = near, i = i }
  end
  if plat and plon then
    table.sort(ranked, function(a, b) if a.near ~= b.near then return a.near < b.near end return a.i < b.i end)
  end
  local picked = {}
  for _, r in ipairs(ranked) do picked[#picked + 1] = r.l end
  for _, l in ipairs(picked) do
    if #city.routes >= M.NEARBY_MAX then break end
    local stops = {}
    for _, st in ipairs(type(l.stops) == 'table' and l.stops or {}) do
      local s = type(st) == 'table' and { name = st[1] or st.name, lat = tonumber(st[2] or st.lat), lon = tonumber(st[3] or st.lon) }
      if s and validStop(s) then table.insert(stops, s) end
    end
    local dropped
    stops, dropped = oneDirection(stops)
    if #stops >= 2 and l.id then
      local colour = type(l.colour) == 'string' and l.colour:match('^#%x%x%x%x?%x?%x?$') and l.colour or '#2a7fc0'
      local route = { id = (entur and 'entur:' or 'osm:') .. tostring(l.id), ref = tostring(l.ref ~= nil and l.ref ~= '' and l.ref or '?'),
        destination = (type(l.to) == 'string' and l.to ~= '' and l.to) or stops[#stops].name, color = colour, stops = stops,
        operator = type(l.operator) == 'string' and l.operator or nil }
      route.lengthKm = lineLengthM(route) / 1000
      route.name = (type(l.name) == 'string' and l.name ~= '' and l.name) or ('Line %s %s – %s'):format(route.ref, stops[1].name, stops[#stops].name)
      route.description = describe(city, route) .. (route.operator and (' ' .. route.operator .. '.') or '')
      if not city.byId[route.id] then
        table.insert(city.routes, route)
        city.byId[route.id] = route
      end
    end
  end
  if #city.routes == 0 then return 0 end
  -- shown by line number (natural order: 2, 10, 401, 900, 900B, N1)
  local function key(r)
    local n, rest = tostring(r.ref):match('^(%d+)(.*)$')
    return n and tonumber(n) or math.huge, n and rest or tostring(r.ref)
  end
  table.sort(city.routes, function(a, b)
    local an, ar = key(a)
    local bn, br = key(b)
    if an ~= bn then return an < bn end
    if ar ~= br then return ar < br end
    return a.id < b.id
  end)
  cities[M.NEARBY] = city
  table.insert(cityOrder, 1, M.NEARBY)
  return #city.routes
end

function M.setNearbyName(name)
  local c = cities[M.NEARBY]
  if c and type(name) == 'string' and name ~= '' then c.name = name end
end

-- distance in km from a position to the nearest stop of the nearby lines (math.huge without them)
function M.nearbyKm(lat, lon)
  local c = cities[M.NEARBY]
  local best = math.huge
  if not c or not tonumber(lat) or not tonumber(lon) then return best end
  for _, r in ipairs(c.routes) do for _, st in ipairs(r.stops) do best = math.min(best, hav(lat, lon, st.lat, st.lon) / 1000) end end
  return best
end

-- ---------------------------------------------------------------- queries
function M.defaultCity() return defaultCity end
function M.getCity(id) return cities[id] end

-- All stop positions of a city (for "where is the player?") and its country / region from cities.json.
function M.cityArea(id)
  local c = cities[id]
  if not c then return nil end
  local pts = {}
  for _, r in ipairs(c.routes) do for _, s in ipairs(r.stops or {}) do table.insert(pts, { lat = s.lat, lon = s.lon }) end end
  if c.terminal then table.insert(pts, { lat = c.terminal.lat, lon = c.terminal.lon }) end
  return { id = c.id, name = c.name, region = c.region, country = c.country, points = pts }
end
function M.cityIds() local t = {} for _, id in ipairs(cityOrder) do if not cities[id].dynamic then table.insert(t, id) end end return t end

function M.cityList()
  local out = {}
  for _, id in ipairs(cityOrder) do
    local c = cities[id]
    table.insert(out, { id = c.id, name = c.name, area = c.area, description = c.description, nRoutes = #c.routes,
      terminal = c.terminal and c.terminal.name or nil, nearby = c.dynamic or false })
  end
  return out
end

function M.routeList(cityId)
  local c = cities[cityId]
  local out = {}
  if not c then return out end
  for _, r in ipairs(c.routes) do
    table.insert(out, { id = r.id, ref = r.ref, name = r.name, description = r.description, color = r.color,
      from = r.stops[1].name, destination = r.destination, nStops = #r.stops,
      lengthKm = math.floor(r.lengthKm * 10 + 0.5) / 10 })
  end
  return out
end

function M.getRoute(cityId, routeId)
  local c = cities[cityId]
  return c and c.byId[routeId] or nil
end

function M.pickRoute(cityId, routeId)
  local c = cities[cityId]
  if not c then return nil end
  if routeId and routeId ~= '' and routeId ~= 'random' then return c.byId[routeId] end
  return c.routes[math.random(1, #c.routes)]
end

-- Index of the stop nearest to lat/lon (only up to maxIdx), and its distance in m.
function M.nearestStop(route, lat, lon, maxIdx)
  local best, bestD = 1, math.huge
  for i = 1, math.min(maxIdx or #route.stops, #route.stops) do
    local s = route.stops[i]
    local d = hav(lat, lon, s.lat, s.lon)
    if d < bestD then best, bestD = i, d end
  end
  return best, bestD
end

-- Return direction of the same line: same ref, other id, starting nearest to where we are.
local function opposite(city, route)
  local term = route.stops[#route.stops]
  local best, bestD
  for _, r in ipairs(city.routes) do
    if r.ref == route.ref and r.id ~= route.id then
      local _, d = M.nearestStop(r, term.lat, term.lon, #r.stops - 1)
      if not best or d < bestD then best, bestD = r, d end
    end
  end
  return best
end

-- ---------------------------------------------------------------- plan
-- Builds the stop list for a trip of about targetKm, starting at stop startIdx.
-- At the end of the line it continues on the return direction (same line), like a real
-- city bus. Stops where the planned distance is closest to the target.
function M.buildPlan(cityId, routeId, targetKm, startIdx)
  local city = cities[cityId]
  if not city then return nil, 'Unknown city' end
  local route = city.byId[routeId]
  if not route then return nil, 'Unknown line' end
  targetKm = tonumber(targetKm)
  if not targetKm or targetKm <= 0 then return nil, 'Choose a distance' end
  local target = targetKm * 1000
  startIdx = math.max(1, math.min(tonumber(startIdx) or 1, #route.stops - 1))

  local stops = {}
  local hubSet = {}
  for _, h in ipairs(city.hubs or {}) do hubSet[h] = true end
  local function push(s, r, leg)
    table.insert(stops, { name = s.name, lat = s.lat, lon = s.lon, ref = r.ref, headsign = r.destination,
      legKm = leg / 1000, weight = hubSet[s.name] and 2 or 1 }) -- hubs (from cities.json) get more passengers
  end
  -- true when adding a leg of d metres would end further from the target than stopping now
  local function overshoots(dist, d) return #stops > 1 and (dist + d - target) > (target - dist) end

  push(route.stops[startIdx], route, 0)
  local dist, cur, i, endOfLine, steps = 0, route, startIdx, false, 0
  local directions = { [route.id] = true }
  while dist < target and steps < MAX_STEPS do
    steps = steps + 1
    if i < #cur.stops then
      local b = cur.stops[i + 1]
      local d = legM(cur.stops[i], b)
      if overshoots(dist, d) then break end
      dist = dist + d
      i = i + 1
      push(b, cur, d)
    else
      local back = opposite(city, cur)
      if not back then endOfLine = true break end
      directions[back.id] = true
      local term = cur.stops[#cur.stops]
      local j, dj = M.nearestStop(back, term.lat, term.lon, #back.stops - 1)
      cur, i = back, j
      if dj > SAME_STOP_M then -- the return direction starts at a different stop: drive there
        local d = dj * ROAD_FACTOR
        if overshoots(dist, d) then break end
        dist = dist + d
        stops[#stops].turnAfter = true -- end of the line: the phone says so when you leave it (v1.10.8)
        push(back.stops[j], back, d)
      else
        stops[#stops].headsign = back.destination -- same stop, bus now shows the new destination
        stops[#stops].turnAfter = true
      end
    end
  end
  if #stops < 2 then return nil, 'Distance too short for this line' end

  local nDir = 0
  for _ in pairs(directions) do nDir = nDir + 1 end
  local first, last = stops[1], stops[#stops]
  local plan = {
    cityId = city.id, cityName = city.name,
    routeId = route.id, ref = route.ref, color = route.color, routeName = route.name,
    start = { name = first.name, lat = first.lat, lon = first.lon },
    destination = { name = last.name, lat = last.lat, lon = last.lon },
    stops = stops, nStops = #stops - 1,
    targetKm = targetKm, distanceKm = dist / 1000,
    endOfLine = endOfLine,
  }
  plan.description = ('Line %s from %s to %s: %d stops, about %.1f km%s.'):format(
    route.ref, first.name, last.name, plan.nStops, plan.distanceKm,
    nDir > 1 and ' (both directions of the line)' or '')
  if endOfLine then plan.description = plan.description .. ' The line ends before the chosen distance.' end
  return plan
end

-- Short summary for the phone (no stop list).
function M.previewOf(plan)
  if not plan then return nil end
  return { routeName = plan.routeName, ref = plan.ref, color = plan.color, start = plan.start.name,
    destination = plan.destination.name, nStops = plan.nStops, targetKm = plan.targetKm,
    distanceKm = math.floor(plan.distanceKm * 10 + 0.5) / 10, description = plan.description, endOfLine = plan.endOfLine }
end

M.ROAD_FACTOR = ROAD_FACTOR

function M.onExtensionLoaded() M.load() end

return M
