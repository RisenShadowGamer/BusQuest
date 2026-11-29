-- BusQuest — local City Bus routes anywhere on BeamNG.Earth (v1.4.0)
-- Where the mod has no real bus lines, a City Bus route is generated from the roads around the
-- player: the game's own road network (map.getMap(), the graph BeamNG's AI traffic uses). The roads
-- are real; the stops are generated (every ~450 m on a stretch between junctions) and are labelled
-- "generated" — they are not real bus stops. Positions are converted to lat/lon with a local
-- inverse of beamngEarth_api.toGame (linear around the player, accurate to a few metres over a few km).
-- Built only when the player asks (button on the phone), never every frame.
-- Loaded as extension 'busQuest_localRoutes'.

local M = {}

M.CFG = {
  stopEveryM = 450,   -- distance between generated stops
  stopJitterM = 150,  -- ± variation
  minStopGapM = 250,  -- never closer than this
  minRadius = 2.5,    -- road half-width (m) a bus can use; narrower roads are avoided
  searchM = 400,      -- start road must be this close to the bus
  minRouteKm = 0.8,   -- shorter → "not enough road loaded here"
  realStopM = 35,     -- a real bus stop this close to the road the route follows becomes one of its stops
  color = '#7a5cf0',
}

local function earth() return rawget(_G, 'beamngEarth_api') end

local function toVec(x, y, z)
  if type(x) == 'number' then return { x = x, y = y or 0, z = z or 0 } end
  if x ~= nil then
    local ok, vx = pcall(function() return x.x end)
    if ok and vx then return { x = x.x, y = x.y, z = x.z or 0 } end
  end
  return nil
end

-- game x/y → lat/lon around (lat0, lon0), built from three toGame() calls (no guessed projection)
local function inverseOf(a, lat0, lon0)
  local function g(la, lo)
    local ok, x, y, z = pcall(a.toGame, la, lo, 0)
    return ok and toVec(x, y, z) or nil
  end
  local d = 0.002
  local p0, pa, pb = g(lat0, lon0), g(lat0 + d, lon0), g(lat0, lon0 + d)
  if not (p0 and pa and pb) then return nil end
  local a11, a21 = (pa.x - p0.x) / d, (pa.y - p0.y) / d
  local a12, a22 = (pb.x - p0.x) / d, (pb.y - p0.y) / d
  local det = a11 * a22 - a12 * a21
  if math.abs(det) < 1e-6 then return nil end
  return function(x, y)
    local dx, dy = x - p0.x, y - p0.y
    return lat0 + (a22 * dx - a12 * dy) / det, lon0 + (-a21 * dx + a11 * dy) / det
  end
end

local function dist2(p, q) return math.sqrt((p.x - q.x) ^ 2 + (p.y - q.y) ^ 2) end

local function countLinks(n) local c = 0 for _ in pairs(n.links or {}) do c = c + 1 end return c end

-- may we drive from node `from` along `link`? (one-way roads only in their direction)
local function allowed(link, from)
  if type(link) ~= 'table' then return true end
  if link.oneWay and link.inNode and link.inNode ~= from then return false end
  if tonumber(link.drivability) and link.drivability < 0.3 then return false end
  return true
end

-- opts: { km = target km, lat, lon (player), pos = player game position {x,y,z}, seed }
-- returns plan (same format as cityRoutes plans) or nil, reason
function M.build(opts)
  local a = (opts and opts.api) or earth()
  if not a or type(a.toGame) ~= 'function' then return nil, 'No map position functions available.' end
  local mp = rawget(_G, 'map')
  local okM, data = false, nil
  if mp and type(mp.getMap) == 'function' then okM, data = pcall(mp.getMap) end
  local nodes = okM and type(data) == 'table' and data.nodes or nil
  if type(nodes) ~= 'table' or next(nodes) == nil then
    return nil, 'The game has no road network data for this area yet. Wait until the area has loaded, or try another place.'
  end
  if not (opts and opts.pos and opts.lat) then return nil, 'Your position is not known yet.' end
  local inv = inverseOf(a, opts.lat, opts.lon)
  if not inv then return nil, 'Could not convert positions with BeamNG.Earth.' end
  local rnd = opts.rnd or math.random
  local C = M.CFG

  -- starts: the road nodes wide enough for a bus nearest to you (several: one start can be a short dead end,
  -- a cut-off piece of the loaded roads or a slip road); the longest walk wins
  local cands = {}
  for name, n in pairs(nodes) do
    if n.pos and (tonumber(n.radius) or 0) >= C.minRadius then
      local d = dist2(n.pos, opts.pos)
      if d < C.searchM * 2 then cands[#cands + 1] = { name = name, d = d } end
    end
  end
  if #cands == 0 then return nil, ('No road wide enough for a bus within %d m of you.'):format(C.searchM * 2) end
  table.sort(cands, function(x, y) return x.d < y.d end)

  local target = math.max(1, opts.km or 10) * 1000
  -- relax: 0 = bus roads only, no sharp turns; 1 = narrower roads (≥ 60 %) and sharper turns allowed when stuck
  local function walk(start, relax)
    local path, visited, usedEdge = { start }, { [start] = true }, {}
    local total, prev, cur = 0, nil, start
    local guard = 0
    while total < target and guard < 20000 do
      guard = guard + 1
      local cn = nodes[cur]
      local inDir
      if prev then
        local pp = nodes[prev].pos
        local l = dist2(cn.pos, pp)
        if l > 0 then inDir = { x = (cn.pos.x - pp.x) / l, y = (cn.pos.y - pp.y) / l } end
      end
      local function pick(minR, minStraight)
        local choice, cs = nil, -math.huge
        for other, link in pairs(cn.links or {}) do
          local on = nodes[other]
          local key = cur < other and (cur .. '|' .. other) or (other .. '|' .. cur)
          if on and on.pos and other ~= prev and not usedEdge[key] and allowed(link, cur) and (tonumber(on.radius) or 0) >= minR then
            local l = dist2(on.pos, cn.pos)
            local straight = 0
            if inDir and l > 0 then straight = ((on.pos.x - cn.pos.x) * inDir.x + (on.pos.y - cn.pos.y) * inDir.y) / l end
            if straight > minStraight then
              local score = straight * 2 + (tonumber(on.radius) or 0) / 5 + rnd() * 0.8 - (visited[other] and 3 or 0)
              if score > cs then choice, cs = other, score end
            end
          end
        end
        return choice
      end
      local choice = pick(C.minRadius * 0.8, -0.3)
      if not choice and relax >= 1 then choice = pick(C.minRadius * 0.6, -0.85) end
      if not choice then break end -- dead end / end of the loaded roads
      local key = cur < choice and (cur .. '|' .. choice) or (choice .. '|' .. cur)
      usedEdge[key] = true
      total = total + dist2(nodes[choice].pos, cn.pos)
      prev, cur = cur, choice
      visited[cur] = true
      table.insert(path, cur)
    end
    return path, total
  end
  local path, total = nil, -1
  for relax = 0, 1 do
    for i = 1, math.min(#cands, 12) do
      local p2, t2 = walk(cands[i].name, relax)
      if t2 > total then path, total = p2, t2 end
      if total >= target * 0.8 then break end
    end
    if total >= target * 0.8 then break end
  end
  if total < C.minRouteKm * 1000 then
    return nil, ('Only %.1f km of connected road is loaded around you. Drive a little (the roads load as BeamNG.Earth builds the area) or move to a bigger road, then generate again.'):format(total / 1000)
  end

  -- real bus stops (named, from OpenStreetMap through the BusQuest helper) along the road: use them when there are
  -- at least 3, spaced like real stops; the route then runs from the first to the last of them
  if type(opts.realStops) == 'table' and #opts.realStops >= 3 then
    local cum = { 0 }
    for i = 2, #path do cum[i] = cum[i - 1] + dist2(nodes[path[i]].pos, nodes[path[i - 1]].pos) end
    local hits = {}
    for _, rs in ipairs(opts.realStops) do
      local name, la, lo = rs[1] or rs.name, tonumber(rs[2] or rs.lat), tonumber(rs[3] or rs.lon)
      if type(name) == 'string' and la and lo then
        local okG, gx, gy, gz = pcall(a.toGame, la, lo, 0)
        local g = okG and toVec(gx, gy, gz) or nil
        if g then
          local bi, bd = nil, C.realStopM
          for i = 1, #path do
            local d = dist2(nodes[path[i]].pos, g)
            if d < bd then bi, bd = i, d end
          end
          if bi then hits[#hits + 1] = { i = bi, at = cum[bi], name = name, lat = la, lon = lo } end
        end
      end
    end
    table.sort(hits, function(x, y) return x.at < y.at end)
    local picked = {}
    for _, h in ipairs(hits) do
      local last = picked[#picked]
      if not last or (h.at - last.at >= C.minStopGapM and h.name ~= last.name) then picked[#picked + 1] = h end
    end
    if #picked >= 3 then
      local rstops = {}
      for k, h in ipairs(picked) do
        rstops[k] = { name = h.name, lat = h.lat, lon = h.lon, legKm = k == 1 and 0 or (h.at - picked[k - 1].at) / 1000, ref = 'L',
          weight = (k % 4 == 0) and 2 or 1 }
      end
      local last = rstops[#rstops]
      for _, st in ipairs(rstops) do st.headsign = last.name end
      local km = (picked[#picked].at - picked[1].at) / 1000
      return {
        mode = 'city', routeId = ('local:%.4f,%.4f:%d:real'):format(opts.lat, opts.lon, math.floor(km * 10)), ref = 'L', color = C.color,
        routeName = ('Local route · %d real stops'):format(#rstops - 1), cityId = 'local', cityName = 'Local area',
        start = { name = rstops[1].name, lat = rstops[1].lat, lon = rstops[1].lon },
        destination = { name = last.name, lat = last.lat, lon = last.lon, id = 'local-end' },
        stops = rstops, nStops = #rstops - 1, targetKm = opts.km, distanceKm = km, endOfLine = false, realStops = true,
        description = ('On the real roads around you, stopping at real bus stops (OpenStreetMap): %s → %s, %.1f km, %d stops.'):format(
          rstops[1].name, last.name, km, #rstops - 1)
          .. (km < (opts.km or 0) * 0.8 and (' (Shorter than the %d km you chose: the loaded roads or the stops end here.)'):format(opts.km) or ''),
        generated = true,
      }
    end
  end

  -- stops: on stretches between junctions (nodes with 2 links), about every stopEveryM
  local stops, sinceStop, nextGap = {}, 0, C.stopEveryM
  local function addStop(name)
    local n = nodes[name]
    local lat, lon = inv(n.pos.x, n.pos.y)
    table.insert(stops, { name = ('Local stop %d'):format(#stops + 1), lat = lat, lon = lon, legKm = sinceStop / 1000,
      ref = 'L', weight = (#stops % 4 == 3) and 2 or 1 })
    sinceStop = 0
    nextGap = C.stopEveryM + (rnd() * 2 - 1) * C.stopJitterM
  end
  addStop(path[1])
  for i = 2, #path do
    sinceStop = sinceStop + dist2(nodes[path[i]].pos, nodes[path[i - 1]].pos)
    local isLast = i == #path
    if isLast then
      if sinceStop >= C.minStopGapM or #stops < 2 then addStop(path[i]) else
        -- too close to the previous stop: move that stop to the end instead
        local n = nodes[path[i]]
        local lat, lon = inv(n.pos.x, n.pos.y)
        stops[#stops].lat, stops[#stops].lon = lat, lon
        stops[#stops].legKm = stops[#stops].legKm + sinceStop / 1000
      end
    elseif sinceStop >= nextGap and countLinks(nodes[path[i]]) == 2 then
      addStop(path[i])
    end
  end
  if #stops < 2 then return nil, 'Not enough road here for a route with stops.' end
  local last = stops[#stops]
  last.name = 'Local stop ' .. #stops .. ' (end)'
  for _, s in ipairs(stops) do s.headsign = last.name end
  local km = total / 1000
  local id = ('local:%.4f,%.4f:%d'):format(opts.lat, opts.lon, math.floor(km * 10))
  return {
    mode = 'city', routeId = id, ref = 'L', color = C.color,
    routeName = ('Local route · %d stops'):format(#stops - 1), cityId = 'local', cityName = 'Local area',
    start = { name = stops[1].name, lat = stops[1].lat, lon = stops[1].lon },
    destination = { name = last.name, lat = last.lat, lon = last.lon, id = 'local-end' },
    stops = stops, nStops = #stops - 1, targetKm = opts.km, distanceKm = km, endOfLine = false,
    description = ('Generated from the real roads around you: %.1f km, %d stops. The stops are generated, not real bus stops.'):format(km, #stops - 1)
      .. (km < (opts.km or 0) * 0.8 and (' (Shorter than the %d km you chose: the loaded roads end here.)'):format(opts.km) or ''),
    generated = true,
  }
end

return M
