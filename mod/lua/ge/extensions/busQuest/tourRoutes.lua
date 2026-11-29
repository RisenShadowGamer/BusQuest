-- BusQuest — Bus Tour routes (city to city)
-- Loads the tour road network (gameplay/busQuest/tours_*.json) and plans tours:
--   * to a chosen destination town, or
--   * in a direction (N/E/S/W) for a chosen distance.
-- Loaded as extension 'busQuest_tourRoutes'.
--
-- The network is a graph of real stops on real roads. Every edge carries the driving
-- distance by road (OSRM / OpenStreetMap), so tour distances are road km, not straight
-- lines. In the game the bus is guided from stop to stop with BeamNG.Earth's GPS.

local M = {}

local LOG = 'busQuest.tour'
local FILES = { '/gameplay/busQuest/tours_nordland.json' }
local SECTOR = 60          -- degrees either side of N/E/S/W that count as "that direction"
local COLOR = '#7b4fd6'

M.DIRECTIONS = {
  { id = 'N', name = 'North', bearing = 0 },
  { id = 'E', name = 'East',  bearing = 90 },
  { id = 'S', name = 'South', bearing = 180 },
  { id = 'W', name = 'West',  bearing = 270 },
}
local dirById = {}
for _, d in ipairs(M.DIRECTIONS) do dirById[d.id] = d end

local nodes, nodeOrder, adj = {}, {}, {}

-- ---------------------------------------------------------------- helpers
local function readJson(path)
  local ok, t = pcall(jsonReadFile, path)
  if ok and type(t) == 'table' then return t end
  return nil
end

local function bearing(a, b) -- initial great-circle bearing a → b, 0..360
  local p1, p2 = math.rad(a.lat), math.rad(b.lat)
  local dl = math.rad(b.lon - a.lon)
  local y = math.sin(dl) * math.cos(p2)
  local x = math.cos(p1) * math.sin(p2) - math.sin(p1) * math.cos(p2) * math.cos(dl)
  return (math.deg(math.atan2 and math.atan2(y, x) or math.atan(y, x)) + 360) % 360
end

local function angleDiff(a, b)
  local d = math.abs(a - b) % 360
  return d > 180 and 360 - d or d
end

local function round1(x) return math.floor(x * 10 + 0.5) / 10 end

M.KIND_LABEL = { terminal = 'bus terminal', station = 'station (bus + train)', open = 'open area', stop = 'bus stop' }

-- ---------------------------------------------------------------- loading
local area = { name = nil, region = nil, country = nil } -- from the network file (data, not guessed)

function M.load()
  nodes, nodeOrder, adj = {}, {}, {}
  for _, file in ipairs(FILES) do
    local data = readJson(file)
    if not data or type(data.nodes) ~= 'table' or type(data.edges) ~= 'table' then
      log('E', LOG, 'could not read ' .. file)
    else
      area = { name = data.name, region = type(data.region) == 'string' and data.region or nil,
        country = type(data.country) == 'string' and data.country or nil }
      for _, n in ipairs(data.nodes) do
        if n.id and n.name and tonumber(n.lat) and tonumber(n.lon) and not nodes[n.id] then
          local st = n.start
          if type(st) == 'table' and st.name and tonumber(st.lat) and tonumber(st.lon) then
            st = { name = st.name, kind = st.kind or 'stop', lat = st.lat, lon = st.lon, accessKm = tonumber(st.accessKm) or 0 }
          else
            st = nil
          end
          nodes[n.id] = { id = n.id, name = n.name, town = n.town == true, lat = n.lat, lon = n.lon, note = n.note, start = st }
          adj[n.id] = {}
          table.insert(nodeOrder, n.id)
        end
      end
      for _, e in ipairs(data.edges) do
        local km = tonumber(e.km)
        if nodes[e.a] and nodes[e.b] and km and km > 0 then
          table.insert(adj[e.a], { to = e.b, km = km, road = e.road })
          table.insert(adj[e.b], { to = e.a, km = km, road = e.road })
        else
          log('W', LOG, ('skipped edge %s–%s'):format(tostring(e.a), tostring(e.b)))
        end
      end
    end
  end
  log('I', LOG, ('tour network: %d stops'):format(#nodeOrder))
end

-- ---------------------------------------------------------------- graph
-- Shortest road distance from start to every stop (Dijkstra; the network is small).
local function shortest(startId)
  local dist, prev, prevRoad, done = { [startId] = 0 }, {}, {}, {}
  while true do
    local u, best = nil, math.huge
    for id, d in pairs(dist) do
      if not done[id] and d < best then u, best = id, d end
    end
    if not u then break end
    done[u] = true
    for _, e in ipairs(adj[u]) do
      local nd = best + e.km
      if not dist[e.to] or nd < dist[e.to] then
        dist[e.to], prev[e.to], prevRoad[e.to] = nd, u, e.road
      end
    end
  end
  return dist, prev, prevRoad
end

local function pathTo(prev, startId, destId)
  local path = { destId }
  local cur = destId
  while cur ~= startId do
    cur = prev[cur]
    if not cur then return nil end
    table.insert(path, 1, cur)
  end
  return path
end

local function edgeBetween(a, b)
  for _, e in ipairs(adj[a]) do if e.to == b then return e end end
  return nil
end

-- ---------------------------------------------------------------- plan
local function buildPlan(path, roundTrip, targetKm)
  local ids = {}
  for _, id in ipairs(path) do table.insert(ids, id) end
  if roundTrip then
    for i = #path - 1, 1, -1 do table.insert(ids, path[i]) end
  end
  local first, turn, last = nodes[ids[1]], nodes[path[#path]], nodes[ids[#ids]]
  local stops, total, roads, roadSeen = {}, 0, {}, {}
  for i, id in ipairs(ids) do
    local n = nodes[id]
    local leg = 0
    if i > 1 then
      local e = edgeBetween(ids[i - 1], id)
      leg = e and e.km or 0
      if e and e.road and not roadSeen[e.road] then roadSeen[e.road] = true table.insert(roads, e.road) end
    end
    -- the tour starts and ends at the town's terminal / station / open area (if known)
    local st = (i == 1 or i == #ids) and n.start or nil
    if i == 2 and nodes[ids[1]].start then leg = leg + nodes[ids[1]].start.accessKm end
    if st and i == #ids and i > 1 then leg = leg + st.accessKm end
    total = total + leg
    local headsign = last.name
    if roundTrip and i <= #path - 1 then headsign = turn.name end
    table.insert(stops, { name = st and st.name or n.name, lat = st and st.lat or n.lat, lon = st and st.lon or n.lon,
      ref = 'T', headsign = headsign, legKm = leg, nodeId = id, kind = st and st.kind or nil,
      weight = n.town and 2 or 1 }) -- towns get more passengers than small stops
  end
  local via = {}
  for i = 2, #path - 1 do
    if nodes[path[i]].town and #via < 3 then table.insert(via, nodes[path[i]].name) end
  end
  local name = roundTrip and ('%s → %s → %s'):format(first.name, turn.name, last.name) or ('%s → %s'):format(first.name, last.name)
  local desc = name
  if #via > 0 then desc = desc .. ' via ' .. table.concat(via, ', ') end
  desc = desc .. ('. %d stops, %.0f km by road'):format(#stops - 1, total)
  if #roads > 0 then desc = desc .. ' (' .. table.concat(roads, ', ') .. ')' end
  desc = desc .. '.'
  if turn.note then desc = desc .. ' ' .. turn.name .. ': ' .. turn.note .. '.' end
  return {
    mode = 'tour', routeId = 'tour:' .. table.concat(ids, '-'), ref = 'T', color = COLOR, routeName = name,
    cityName = first.name, start = { name = first.name, lat = first.lat, lon = first.lon, id = first.id },
    destination = { name = last.name, lat = last.lat, lon = last.lon, id = last.id },
    turnaround = roundTrip and { name = turn.name, id = turn.id } or nil,
    stops = stops, nStops = #stops - 1, targetKm = targetKm, distanceKm = total,
    spawn = { name = stops[1].name, lat = stops[1].lat, lon = stops[1].lon, kind = stops[1].kind or 'stop',
      label = M.KIND_LABEL[stops[1].kind or 'stop'] },
    description = desc, roads = roads, roundTrip = roundTrip == true, endOfLine = false,
  }
end

-- A plan along a fixed chain of node ids (used by Scenic Tours). Every pair must be a road edge.
function M.planFromPath(path)
  if type(path) ~= 'table' or #path < 2 then return nil, 'a route needs at least 2 places' end
  for i, id in ipairs(path) do
    if not nodes[id] then return nil, 'unknown place ' .. tostring(id) end
    if i > 1 and not edgeBetween(path[i - 1], id) then return nil, ('no road %s–%s in the tour network'):format(path[i - 1], id) end
  end
  return buildPlan(path, false, nil)
end

-- ---------------------------------------------------------------- queries
function M.getNode(id) return nodes[id] end

-- Every place of the network with its road position (start point = terminal / station / open area if known).
function M.places()
  local out = {}
  for _, id in ipairs(nodeOrder) do
    local n = nodes[id]
    local st = n.start
    table.insert(out, { id = id, name = n.name, town = n.town, lat = st and st.lat or n.lat, lon = st and st.lon or n.lon,
      spot = st and st.name or n.name, kind = st and st.kind or 'stop' })
  end
  return out
end

-- Network area (region / country as stated in the data file) and the nearest place to a position.
function M.area() return area end
local function havKm(la1, lo1, la2, lo2)
  local r = math.pi / 180
  local dla, dlo = (la2 - la1) * r, (lo2 - lo1) * r
  local h = math.sin(dla / 2) ^ 2 + math.cos(la1 * r) * math.cos(la2 * r) * math.sin(dlo / 2) ^ 2
  return 12742 * math.asin(math.min(1, math.sqrt(h)))
end
function M.nearestNode(lat, lon, townsOnly)
  local best, bestKm = nil, math.huge
  for _, id in ipairs(nodeOrder) do
    local n = nodes[id]
    if not townsOnly or n.town then
      local km = havKm(lat, lon, n.lat, n.lon)
      if km < bestKm then best, bestKm = id, km end
    end
  end
  return best, bestKm
end

function M.towns()
  local out = {}
  for _, id in ipairs(nodeOrder) do
    local n = nodes[id]
    if n.town then
      table.insert(out, { id = n.id, name = n.name, startName = n.start and n.start.name or n.name,
        startKind = n.start and n.start.kind or 'stop', startLabel = M.KIND_LABEL[n.start and n.start.kind or 'stop'] })
    end
  end
  return out
end

-- first town in the data file (no place is hard-coded; the location check picks the nearest town anyway)
function M.defaultStart()
  for _, id in ipairs(nodeOrder) do if nodes[id].town then return id end end
  return nodeOrder[1]
end

-- stops in a direction from start, with their road distance
local function inDirection(startId, dirId, dist)
  local d = dirById[dirId]
  local out = {}
  if not d then return out end
  local s = nodes[startId]
  for id, km in pairs(dist) do
    if id ~= startId and angleDiff(bearing(s, nodes[id]), d.bearing) <= SECTOR then
      table.insert(out, { id = id, km = km })
    end
  end
  table.sort(out, function(a, b) return a.km < b.km end)
  return out
end

-- For the phone: which directions have roads, the farthest tour in each, and towns by road km.
function M.optionsFrom(startId)
  if not nodes[startId] then return nil end
  local dist = shortest(startId)
  local dirs = {}
  for _, d in ipairs(M.DIRECTIONS) do
    local c = inDirection(startId, d.id, dist)
    dirs[d.id] = { available = #c > 0, maxKm = #c > 0 and round1(c[#c].km) or 0, minKm = #c > 0 and round1(c[1].km) or 0 }
  end
  local dests = {}
  for id, km in pairs(dist) do
    if id ~= startId and nodes[id].town then
      -- include the short drives from / to the terminals, like the generated tour
      local acc = (nodes[startId].start and nodes[startId].start.accessKm or 0) + (nodes[id].start and nodes[id].start.accessKm or 0)
      table.insert(dests, { id = id, name = nodes[id].name, km = round1(km + acc),
        startName = nodes[id].start and nodes[id].start.name or nodes[id].name })
    end
  end
  table.sort(dests, function(a, b) return a.km < b.km end)
  return { directions = dirs, destinations = dests }
end

-- ---------------------------------------------------------------- generate
-- opts: start, mode = 'direction'|'destination', dir, dest, km, roundTrip, minKm, maxKm (selected category)
-- Returns { ok, plan, notes = {...}, alternatives = { {label, params}, ... }, reason }
function M.generate(opts)
  local start = nodes[opts.start]
  if not start then return { ok = false, reason = 'Choose a starting town.', alternatives = {} } end
  local target = tonumber(opts.km) or 0
  local tol = math.max(5, target * 0.15)
  local minKm, maxKm = tonumber(opts.minKm) or 0, tonumber(opts.maxKm) or math.huge
  -- closest to the target, preferring tours that stay inside the selected category
  local function pickClosest(list, factor)
    local best, bestD, bestIn, bestInD = nil, math.huge, nil, math.huge
    for _, c in ipairs(list) do
      local km = c.km * factor
      local diff = math.abs(km - target)
      if diff < bestD then best, bestD = c, diff end
      if km >= minKm and km <= maxKm and diff < bestInD then bestIn, bestInD = c, diff end
    end
    if bestIn then return bestIn, bestInD end
    return best, bestD
  end
  local dist, prev = shortest(start.id)
  local notes, alts = {}, {}

  if opts.mode == 'destination' then
    local dest = nodes[opts.dest]
    if not dest or dest.id == start.id then return { ok = false, reason = 'Choose a destination.', alternatives = {} } end
    local path = pathTo(prev, start.id, dest.id)
    if not path then
      return { ok = false, reason = ('There is no road from %s to %s in the tour network.'):format(start.name, dest.name), alternatives = {} }
    end
    local plan = buildPlan(path, opts.roundTrip, target)
    if math.abs(plan.distanceKm - target) > tol then
      table.insert(notes, ('%s by road is %.0f km; you chose %d km. The tour goes to %s anyway.'):format(
        plan.routeName, plan.distanceKm, target, opts.roundTrip and 'the destination and back' or dest.name))
      -- alternative 1: stop on the way, near the chosen distance
      local bestI, bestD = nil, math.huge
      for i = 2, #path - 1 do
        local d = math.abs(dist[path[i]] - target)
        if d < bestD then bestI, bestD = i, d end
      end
      if bestI and bestD < math.abs(plan.distanceKm - target) then
        local n = nodes[path[bestI]]
        table.insert(alts, { label = ('Shorter: %s → %s (%.0f km, towards %s)'):format(start.name, n.name, dist[n.id], dest.name),
          params = { mode = 'destination', dest = n.id, roundTrip = false } })
      end
      -- alternative 2: there and back if the chosen distance is longer
      if not opts.roundTrip and target > plan.distanceKm + tol then
        table.insert(alts, { label = ('Return trip: %s → %s → %s (%.0f km)'):format(start.name, dest.name, start.name, plan.distanceKm * 2),
          params = { mode = 'destination', dest = dest.id, roundTrip = true } })
      end
    end
    return { ok = true, plan = plan, notes = notes, alternatives = alts }
  end

  -- direction
  local d = dirById[opts.dir]
  if not d then return { ok = false, reason = 'Choose a direction.', alternatives = {} } end
  local cands = inDirection(start.id, d.id, dist)
  if #cands == 0 then
    local avail = {}
    for _, o in ipairs(M.DIRECTIONS) do
      if #inDirection(start.id, o.id, dist) > 0 then
        table.insert(avail, o.name)
        table.insert(alts, { label = 'Go ' .. o.name, params = { mode = 'direction', dir = o.id } })
      end
    end
    return { ok = false, alternatives = alts,
      reason = ('No roads lead %s from %s in the tour network (sea, mountains or the border). Possible: %s.'):format(
        d.name:lower(), start.name, #avail > 0 and table.concat(avail, ', ') or 'none') }
  end

  local best, bestD = pickClosest(cands, 1)
  local far = cands[#cands]
  local plan

  if target > far.km + tol then
    -- one way is too short: out and back to the stop nearest half the distance
    local turn = pickClosest(cands, 2)
    table.insert(notes, ('The longest tour %s from %s is to %s (%.0f km by road), so this is a return trip.'):format(
      d.name:lower(), start.name, nodes[far.id].name, far.km))
    plan = buildPlan(pathTo(prev, start.id, turn.id), true, target)
    table.insert(alts, { label = ('One way: %s → %s (%.0f km)'):format(start.name, nodes[far.id].name, far.km),
      params = { mode = 'destination', dest = far.id, roundTrip = false } })
  else
    plan = buildPlan(pathTo(prev, start.id, best.id), false, target)
    if bestD > tol then
      if target < cands[1].km then
        table.insert(notes, ('The first stop %s of %s is %s, %.0f km away. For shorter trips use City Bus.'):format(
          d.name:lower(), start.name, nodes[cands[1].id].name, cands[1].km))
      else
        table.insert(notes, ('No stop %s of %s is exactly %d km away; the closest is %s (%.0f km).'):format(
          d.name:lower(), start.name, target, nodes[best.id].name, best.km))
      end
    end
    -- offer the nearest town further on if the plan ends at a small stop
    if not nodes[best.id].town then
      for _, c in ipairs(cands) do
        if nodes[c.id].town and c.km > best.km then
          table.insert(alts, { label = ('Town instead: %s → %s (%.0f km)'):format(start.name, nodes[c.id].name, c.km),
            params = { mode = 'destination', dest = c.id, roundTrip = false } })
          break
        end
      end
    end
  end
  if plan.distanceKm < minKm or plan.distanceKm > maxKm then
    table.insert(notes, ('This tour (%.0f km) is outside the selected range of %d–%d km; it is the closest the roads allow.'):format(
      plan.distanceKm, minKm, maxKm))
  end
  return { ok = true, plan = plan, notes = notes, alternatives = alts }
end

-- Short summary for the phone (no coordinates).
function M.previewOf(res)
  if not res then return nil end
  local out = { ok = res.ok, reason = res.reason, notes = res.notes or {}, alternatives = {} }
  for i, a in ipairs(res.alternatives or {}) do out.alternatives[i] = { label = a.label, i = i } end
  local p = res.plan
  if p then
    local names = {}
    for _, s in ipairs(p.stops) do table.insert(names, s.name) end
    out.plan = { routeName = p.routeName, start = p.start.name, destination = p.destination.name,
      turnaround = p.turnaround and p.turnaround.name or nil, nStops = p.nStops,
      distanceKm = round1(p.distanceKm), targetKm = p.targetKm, description = p.description, stopNames = names,
      roundTrip = p.roundTrip, spawnName = p.spawn.name, spawnLabel = p.spawn.label,
      endName = p.stops[#p.stops].name }
  end
  return out
end

function M.onExtensionLoaded() M.load() end

return M
