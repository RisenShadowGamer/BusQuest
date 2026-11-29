-- BusQuest — Bus Challenge: real-world difficult roads
-- Data: gameplay/busQuest/challenges.json (separate from this logic).
--
-- * Only real roads: every playable route has start, finish and checkpoints that are points
--   on the road (OSRM / OpenStreetMap). Routes whose road could not be matched are
--   'unverified' and never offered.
-- * Map compatibility: real roads exist only on BeamNG.Earth ('beamng_earth'). On any other
--   map nothing real is offered and the phone explains why (no fake "Trollstigen").
-- * Difficulty first: every route gets a score from its sourced facts + measured shape.
--   Routes that are too straight / too easy are rejected and never generated.
-- Loaded as extension 'busQuest_challengeRoutes'.

local M = {}

local LOG = 'busQuest.challenge'
local FILE = '/gameplay/busQuest/challenges.json'
local COLOR = '#d9534f'
local MAX_LAPS = 30
local MIN_SCORE = 4.0          -- below this a route is "too easy"
local MAX_STRAIGHT = 0.6       -- more than this share of long straight segments = "mostly straight"
local DIST_OK = 0.35           -- a route within ±35 % of the chosen km counts as a reasonable match

M.KIND_LABEL = { terminal = 'bus terminal', station = 'station (bus + train)', open = 'open area', stop = 'road / bus stop' }
M.TYPES = {
  { id = 'any', name = 'Any' },
  { id = 'hairpin', name = 'Mountain Hairpin' },
  { id = 'narrow', name = 'Narrow Road' },
  { id = 'cliff', name = 'Cliffside' },
  { id = 'extreme', name = 'Extreme Mountain' },
  { id = 'long', name = 'Long Mountain' },
}
local TYPE_NAME = {}
for _, t in ipairs(M.TYPES) do TYPE_NAME[t.id] = t.name end

local routes, byId = {}, {}

local function readJson(path)
  local ok, t = pcall(jsonReadFile, path)
  if ok and type(t) == 'table' then return t end
  return nil
end
local function validPoint(p) return type(p) == 'table' and tonumber(p.lat) and tonumber(p.lon) end
local function round1(x) return math.floor(x * 10 + 0.5) / 10 end
local function round05(x) return math.floor(x * 2 + 0.5) / 2 end

-- ---------------------------------------------------------------- difficulty
-- Score 0..10 from facts (as stated by the sources) and the measured road outline.
-- Returns score, list of reasons (only things the data supports), components.
function M.score(r)
  local f, m = r.facts or {}, r.measured or {}
  local km = math.max(0.1, r.km or 1)
  local reasons, s = {}, 0
  local hp = math.max(f.hairpins or 0, m.reversals or 0)
  s = s + math.min(3, hp / 6)
  if f.hairpins then table.insert(reasons, ('%d hairpin bends'):format(f.hairpins))
  elseif (m.reversals or 0) >= 3 then table.insert(reasons, ('at least %d hairpin-like bends (measured)'):format(m.reversals)) end
  s = s + math.min(1.5, ((m.turns90 or 0) / km) * 1.5)
  if m.sinuosity then
    s = s + math.min(1.5, math.max(0, m.sinuosity - 1) * 1.5)
    if m.sinuosity >= 1.5 then table.insert(reasons, ('winding: %.1f× longer than the straight line'):format(m.sinuosity)) end
  end
  local g = f.maxGradePct
  if g then
    s = s + (g >= 25 and 2.5 or g >= 12 and 1 or g >= 8 and 0.5 or 0)
    table.insert(reasons, ('gradients up to %g %%'):format(g))
  end
  if f.singleTrack then s = s + 1.5 table.insert(reasons, 'single-track / one lane')
  elseif f.narrow then s = s + 1 table.insert(reasons, 'narrow road') end
  if f.limitedPassing then table.insert(reasons, 'limited passing space') end
  if f.cliff then s = s + 0.5 table.insert(reasons, 'cliffside drops') end
  if f.surface == 'unpaved' then s = s + 0.5 table.insert(reasons, 'unpaved surface') end
  if f.busTraffic then s = s + 0.5 table.insert(reasons, 'oncoming buses and coaches') end
  local alt = f.maxAltitudeM
  if alt then
    s = s + (alt >= 4000 and 1 or alt >= 3000 and 0.5 or 0)
    table.insert(reasons, ('up to %d m above sea level'):format(alt))
  end
  if f.tunnelHairpin then table.insert(reasons, 'a hairpin inside a tunnel') end
  if f.loop270 then table.insert(reasons, '270° loop under itself') end
  if f.waterCrossings then table.insert(reasons, 'water crossings') end
  local straight = m.straightShare or 0
  if straight > 0.4 then s = s - (straight - 0.4) * 5 end
  s = math.max(0, math.min(10, s))
  return round05(s), reasons, hp
end

local function label(score)
  if score >= 8 then return 'Extreme' elseif score >= 6.5 then return 'Very hard'
  elseif score >= 5 then return 'Hard' else return 'Moderate' end
end

local function typesOf(r)
  local f = r.facts or {}
  local t = {}
  if r.hairpins >= 10 then table.insert(t, 'hairpin') end
  if f.narrow or f.singleTrack then table.insert(t, 'narrow') end
  if f.cliff then table.insert(t, 'cliff') end
  if r.difficulty >= 6.5 and (f.singleTrack or f.narrow or (f.maxAltitudeM or 0) >= 3000 or (f.maxGradePct or 0) >= 12) then
    table.insert(t, 'extreme')
  end
  if r.km >= 60 then table.insert(t, 'long') end
  return t
end

-- ---------------------------------------------------------------- map compatibility
-- Which map is loaded, and is it BeamNG.Earth (where the real roads exist)?
function M.mapInfo()
  local level = nil
  local ok, path = pcall(function() return getMissionFilename() end)
  if ok and type(path) == 'string' then level = path:match('levels/([^/]+)/') end
  local a = rawget(_G, 'beamngEarth_api')
  local earth = level == 'beamng_earth'
  if not earth and a and type(a.inWorld) == 'function' then
    local ok2, inWorld = pcall(a.inWorld)
    earth = ok2 and inWorld == true
  end
  return { level = level or 'unknown', earth = earth }
end

local function onMap(r, map)
  for _, mp in ipairs(r.maps or {}) do
    if mp == map.level or (mp == 'beamng_earth' and map.earth) then return true end
  end
  return false
end

-- ---------------------------------------------------------------- loading
function M.load()
  routes, byId = {}, {}
  local data = readJson(FILE)
  if not data or type(data.challenges) ~= 'table' then log('E', LOG, 'could not read ' .. FILE) return end
  for _, c in ipairs(data.challenges) do
    if c.id and c.name and not byId[c.id] then
      local r = { id = c.id, name = c.name, road = c.road or '', country = c.country or '', region = c.region or '',
        status = c.status or 'unverified', reason = c.reason, maps = c.maps or {}, facts = c.facts or {},
        measured = c.measured or {}, km = tonumber(c.km) or 0, busSuitability = c.busSuitability,
        description = c.description or '', source = c.source or '', checkpoints = {} }
      if r.status == 'verified' then
        if validPoint(c.start) and validPoint(c.finish) and r.km > 0 then
          r.start = { name = c.start.name or 'Start', kind = c.start.kind or 'stop', lat = c.start.lat, lon = c.start.lon }
          r.finish = { name = c.finish.name or 'Finish', lat = c.finish.lat, lon = c.finish.lon }
          for _, cp in ipairs(c.checkpoints or {}) do
            if validPoint(cp) and tonumber(cp.km) and cp.km > 0 and cp.km < r.km then table.insert(r.checkpoints, cp) end
          end
          table.sort(r.checkpoints, function(a, b) return a.km < b.km end)
        else
          r.status, r.reason = 'unverified', 'Start, finish or distance missing in the data.'
        end
      end
      r.difficulty, r.reasons, r.hairpins = M.score(r)
      r.label = label(r.difficulty)
      r.types = typesOf(r)
      -- reject boring routes
      if r.status == 'verified' then
        if (r.measured.straightShare or 0) > MAX_STRAIGHT then
          r.rejected = 'mostly straight road'
        elseif r.difficulty < MIN_SCORE then
          r.rejected = ('too easy (difficulty %.1f / 10)'):format(r.difficulty)
        end
      end
      table.insert(routes, r)
      byId[r.id] = r
    end
  end
  table.sort(routes, function(a, b) return a.difficulty > b.difficulty end)
  local nOk = 0
  for _, r in ipairs(routes) do if r.status == 'verified' and not r.rejected then nOk = nOk + 1 end end
  log('I', LOG, ('%d challenge roads, %d playable'):format(#routes, nOk))
end

function M.get(id) return byId[id] end

-- availability: 'available' | 'rejected' | 'unverified' | 'needs_map'
local function availability(r, map)
  if r.status ~= 'verified' then return 'unverified', r.reason end
  if not onMap(r, map) then return 'needs_map', 'Needs BeamNG.Earth (real-world roads)' end
  if r.rejected then return 'rejected', 'Not used: ' .. r.rejected end
  return 'available'
end

-- km from a position to the nearest point of a road (start, checkpoints, finish)
local function havKm(la1, lo1, la2, lo2)
  local rad = math.pi / 180
  local dla, dlo = (la2 - la1) * rad, (lo2 - lo1) * rad
  local h = math.sin(dla / 2) ^ 2 + math.cos(la1 * rad) * math.cos(la2 * rad) * math.sin(dlo / 2) ^ 2
  return 12742 * math.asin(math.min(1, math.sqrt(h)))
end
function M.distanceKm(r, lat, lon)
  if not r or not r.start or not lat then return nil end
  local best = havKm(lat, lon, r.start.lat, r.start.lon)
  if r.finish then best = math.min(best, havKm(lat, lon, r.finish.lat, r.finish.lon)) end
  for _, c in ipairs(r.checkpoints or {}) do
    if tonumber(c.lat) and tonumber(c.lon) then best = math.min(best, havKm(lat, lon, c.lat, c.lon)) end
  end
  return best
end
-- Start points of the playable (verified) roads, for the starting-location search.
function M.starts()
  local out = {}
  for _, r in ipairs(routes) do
    if r.status == 'verified' and r.start then
      table.insert(out, { id = r.id, name = r.name, country = r.country, region = r.region,
        spot = r.start.name, lat = r.start.lat, lon = r.start.lon, playable = not r.rejected })
    end
  end
  return out
end

-- The road nearest to a position: road, km
function M.nearestRoad(lat, lon)
  local best, bestKm = nil, math.huge
  for _, r in ipairs(routes) do
    local km = M.distanceKm(r, lat, lon)
    if km and km < bestKm then best, bestKm = r, km end
  end
  return best, bestKm
end

-- opts.lat/lon (optional): the player's position, to give each road its distance
function M.list(pos)
  local map = M.mapInfo()
  local out = {}
  for _, r in ipairs(routes) do
    local av, why = availability(r, map)
    local tnames = {}
    for _, t in ipairs(r.types) do table.insert(tnames, TYPE_NAME[t]) end
    table.insert(out, { id = r.id, name = r.name, road = r.road, country = r.country, region = r.region,
      km = r.km, difficulty = r.difficulty, label = r.label, types = r.types, typeNames = tnames,
      availability = av, why = why,
      distKm = (function() local d = pos and pos.lat and M.distanceKm(r, pos.lat, pos.lon) return d and math.floor(d + 0.5) or nil end)() })
  end
  return out, map
end

-- ---------------------------------------------------------------- plans
local function hairpinsIn(r, fromKm, toKm)
  local n = 0
  for _, k in ipairs(r.measured.reversalsAtKm or {}) do if k >= fromKm and k <= toKm then n = n + 1 end end
  return n
end

-- variant: 'full' | 'part' (start → checkpoint) | 'laps' (start ⇄ finish ×n)
local function buildPlan(r, variant, n, cpIdx, targetKm)
  local stops, lastKm = {}, 0
  local function add(name, p, km, pass, headsign, kind)
    local leg = math.abs(km - lastKm)
    lastKm = km
    table.insert(stops, { name = name, lat = p.lat, lon = p.lon, ref = 'C', headsign = headsign,
      legKm = #stops == 0 and 0 or leg, pass = pass, kind = kind })
  end
  local function outward(endIdx, headsign)
    for i = 1, endIdx do
      local cp = r.checkpoints[i]
      add(('Checkpoint · km %.0f'):format(cp.km), cp, cp.km, true, headsign)
    end
  end
  local function back(headsign)
    for i = #r.checkpoints, 1, -1 do
      local cp = r.checkpoints[i]
      add(('Checkpoint · km %.0f back'):format(r.km - cp.km), cp, cp.km, true, headsign)
    end
  end
  local total
  add(r.start.name, r.start, 0, false, r.finish.name, r.start.kind)
  if variant == 'part' then
    local cp = r.checkpoints[cpIdx]
    outward(cpIdx - 1, 'Finish at km ' .. math.floor(cp.km + 0.5))
    add(('Finish · km %.0f on %s'):format(cp.km, r.road), cp, cp.km, false, 'Finish')
    total = cp.km
  elseif variant == 'laps' then
    for lap = 1, n do
      outward(#r.checkpoints, r.finish.name)
      add(r.finish.name .. (n > 1 and (' (lap %d)'):format(lap) or ''), r.finish, r.km, true, r.finish.name)
      back(r.start.name)
      add(r.start.name .. (lap < n and (' (lap %d)'):format(lap) or ''), r.start, 0, lap < n, r.start.name)
    end
    total = r.km * 2 * n
  else
    outward(#r.checkpoints, r.finish.name)
    add(r.finish.name, r.finish, r.km, false, r.finish.name)
    total = r.km
  end
  stops[#stops].pass = false

  local name = r.name
  if variant == 'part' then name = r.name .. (' (first %.0f km)'):format(total)
  elseif variant == 'laps' then name = r.name .. (n > 1 and (' (there and back ×%d)'):format(n) or ' (there and back)') end
  local last = stops[#stops]
  local tnames = {}
  for _, t in ipairs(r.types) do table.insert(tnames, TYPE_NAME[t]) end
  return {
    mode = 'challenge', challengeId = r.id, routeId = 'challenge:' .. r.id, ref = 'C', color = COLOR, routeName = name,
    cityName = r.start.name,
    start = { name = r.start.name, lat = r.start.lat, lon = r.start.lon },
    destination = { name = last.name, lat = last.lat, lon = last.lon },
    spawn = { name = r.start.name, lat = r.start.lat, lon = r.start.lon, kind = r.start.kind, label = M.KIND_LABEL[r.start.kind] or 'road' },
    stops = stops, nStops = #stops - 1, targetKm = targetKm, distanceKm = total, endOfLine = false,
    description = r.description, reasons = r.reasons, difficulty = r.difficulty, label = r.label,
    types = tnames, road = r.road, country = r.country, region = r.region, source = r.source,
    busSuitability = r.busSuitability, surface = r.facts.surface, variant = variant, realRoad = true,
  }
end

-- opts: km, minKm, maxKm, exclude, id (force a road), nearOnly, type ('any'|'hairpin'|...)
-- Difficulty first: only accepted roads, picked at random with harder roads more likely,
-- among those that reasonably match the distance. Roads are never padded with straight bits:
-- longer distances drive the same difficult road there and back.
function M.generate(opts)
  local map = M.mapInfo()
  local target = tonumber(opts.km) or 30
  local minKm, maxKm = tonumber(opts.minKm) or 0, tonumber(opts.maxKm) or math.huge
  local wantType = opts.type and opts.type ~= 'any' and opts.type or nil
  local cands, notes = {}, {}
  local nAvail = 0

  for _, r in ipairs(routes) do
    local av = availability(r, map)
    local forced = opts.id == r.id
    local typeOk = not wantType or (function() for _, t in ipairs(r.types) do if t == wantType then return true end end return false end)()
    -- "near me": within opts.nearKm of the player's position (needs a position; else nothing is near)
    local near = not opts.nearOnly or (opts.lat and (M.distanceKm(r, opts.lat, opts.lon) or math.huge) <= (opts.nearKm or 500))
    if (av == 'available' or (forced and av == 'rejected')) and (forced or (typeOk and near))
       and (not opts.id or forced) then
      nAvail = nAvail + 1
      local function consider(variant, d, n, cpIdx)
        local off = math.abs(d - target) / math.max(1, target)
        local inRange = d >= minKm and d <= maxKm
        table.insert(cands, { r = r, variant = variant, d = d, n = n, cpIdx = cpIdx, off = off, inRange = inRange })
      end
      consider('full', r.km)
      local base = target / (2 * r.km)
      for _, n in ipairs({ math.floor(base), math.ceil(base) }) do
        n = math.max(1, math.min(MAX_LAPS, n))
        consider('laps', 2 * r.km * n, n)
      end
      -- part of a road only if it keeps most of the difficult bends
      if target < r.km then
        for i, cp in ipairs(r.checkpoints) do
          local keep = hairpinsIn(r, 0, cp.km)
          local all = math.max(1, #(r.measured.reversalsAtKm or {}))
          if keep >= 0.6 * all or keep >= 6 then consider('part', cp.km, nil, i) end
        end
      end
    end
  end

  if #cands == 0 then
    if not map.earth then
      return { ok = false, map = map, reason = ('The loaded map (%s) has none of the real-world challenge roads. Load BeamNG.Earth to play them; '
        .. 'Real-World Inspired routes for other maps can be added to challenges.json.'):format(map.level) }
    end
    if opts.nearOnly then
      return { ok = false, map = map, reason = ('No challenge road within %d km of you. Turn off "Near me" to see all roads.'):format(opts.nearKm or 500) }
    end
    return { ok = false, map = map, reason = wantType and ('No playable %s challenge with these settings.'):format(TYPE_NAME[wantType])
      or 'No playable challenge road with these settings.' }
  end

  -- best variant per road: in the category if possible, then closest to the target
  local best = {}
  for _, c in ipairs(cands) do
    local b = best[c.r.id]
    local better = not b or (c.inRange and not b.inRange) or (c.inRange == b.inRange and c.off < b.off - 1e-9)
      or (c.inRange == b.inRange and math.abs(c.off - b.off) < 1e-9 and c.variant == 'full')
    if better then best[c.r.id] = c end
  end
  local pool, fallback = {}, nil
  for _, c in pairs(best) do
    if c.r.id ~= opts.exclude or opts.id then
      if c.off <= DIST_OK and c.inRange then table.insert(pool, c) end
      if not fallback or (c.inRange and not fallback.inRange) or (c.inRange == fallback.inRange and c.off < fallback.off) then fallback = c end
    end
  end
  local pick
  if #pool > 0 then
    -- weighted by difficulty: harder roads are more likely
    -- weight: difficulty first, then how close the distance is (full road preferred over laps)
    local function weight(c)
      return c.r.difficulty ^ 2 * (1 - 0.7 * c.off / DIST_OK) * (c.variant == 'full' and 1.2 or 1)
    end
    local total = 0
    for _, c in ipairs(pool) do total = total + weight(c) end
    local x = math.random() * total
    for _, c in ipairs(pool) do x = x - weight(c) if x <= 0 then pick = c break end end
    pick = pick or pool[#pool]
  else
    pick = fallback or cands[1]
    table.insert(notes, ('No difficult road matches %d km. Closest suitable challenge: %.0f km. Distance was not padded with easy roads.'):format(target, pick.d))
  end
  local plan = buildPlan(pick.r, pick.variant, pick.n, pick.cpIdx, target)
  if plan.distanceKm < minKm or plan.distanceKm > maxKm then
    table.insert(notes, ('%.0f km is outside the selected range of %d–%d km.'):format(plan.distanceKm, minKm, maxKm))
  end
  if pick.variant == 'laps' then
    table.insert(notes, ('The road is %.0f km one way: you drive it there and back to reach your distance.'):format(pick.r.km))
  elseif pick.variant == 'part' then
    table.insert(notes, ('The first %.0f km of this %.0f km road, which contains most of its difficult bends.'):format(plan.distanceKm, pick.r.km))
  end
  if pick.r.rejected then table.insert(notes, 'You picked this road yourself; the generator does not use it because it is ' .. pick.r.rejected .. '.') end
  return { ok = true, plan = plan, notes = notes, matches = #pool, map = map }
end

function M.previewOf(res)
  if not res then return nil end
  local out = { ok = res.ok, reason = res.reason, notes = res.notes or {}, matches = res.matches }
  local p = res.plan
  if p then
    out.plan = { id = p.challengeId, routeName = p.routeName, road = p.road, country = p.country, region = p.region,
      start = p.spawn.name, startLabel = p.spawn.label, destination = p.destination.name,
      distanceKm = round1(p.distanceKm), checkpoints = p.nStops - 1, description = p.description,
      reasons = p.reasons, difficulty = p.difficulty, label = p.label, types = p.types,
      busSuitability = p.busSuitability, surface = p.surface, source = p.source, realRoad = p.realRoad }
  end
  return out
end

function M.onExtensionLoaded() M.load() end

return M
