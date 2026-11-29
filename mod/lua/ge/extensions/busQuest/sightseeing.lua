-- BusQuest — sightseeing tours anywhere on BeamNG.Earth (v1.6.0)
-- The sights are real places around the player: from the BusQuest helper (OpenStreetMap: viewpoints, attractions,
-- castles, monuments, ruins, forts, memorials, waterfalls, capes, beaches) or, without the helper, from
-- BeamNG.Earth's own places() (Overture: the 'culture' and 'park' groups). This module only chains them into a round
-- trip of the chosen length: tourists board at the start, the sights are drive-through checkpoints (Scenic mode),
-- and everyone gets off back at the start. Driving follows BeamNG.Earth's GPS on real roads; road km are ESTIMATED
-- as 1.3 × the straight line. A sight counts when the bus passes within 300 m of its point (sights are often off the
-- road: a castle on a hill, a beach behind the dunes); one that cannot be reached can be skipped on the phone.
-- Loaded as extension 'busQuest_sightseeing'.

local M = {}

M.CFG = { roadFactor = 1.3, passRadius = 300, minLegKm = 0.8, maxSights = 7, color = '#2e9e6a', startRadius = 60 }

local KIND_NAMES = {
  viewpoint = 'Viewpoint', attraction = 'Attraction', castle = 'Castle', monument = 'Monument', ruins = 'Ruins',
  fort = 'Fort', memorial = 'Memorial', waterfall = 'Waterfall', cape = 'Cape', beach = 'Beach',
  culture = 'Sight', park = 'Park',
}
-- a little preference for the classic tour stops
local KIND_SCORE = { viewpoint = 1, castle = 1, waterfall = 1, attraction = 0.8, fort = 0.8, ruins = 0.7, cape = 0.7,
  monument = 0.5, beach = 0.5, culture = 0.6, park = 0.4, memorial = 0.2 }

local function hav(la1, lo1, la2, lo2)
  local r = math.pi / 180
  local dla, dlo = (la2 - la1) * r, (lo2 - lo1) * r
  local h = math.sin(dla / 2) ^ 2 + math.cos(la1 * r) * math.cos(la2 * r) * math.sin(dlo / 2) ^ 2
  return 12742 * math.asin(math.min(1, math.sqrt(h)))
end

-- usable sights only: a real name, valid coordinates, no duplicates (same name, or closer than 150 m to another)
function M.clean(list)
  local out = {}
  for _, p in ipairs(type(list) == 'table' and list or {}) do
    local lat, lon = tonumber(p.lat), tonumber(p.lon)
    local name = type(p.name) == 'string' and p.name:gsub('^%s+', ''):gsub('%s+$', '') or ''
    if name ~= '' and lat and lon and math.abs(lat) <= 85 and math.abs(lon) <= 180 then
      local dup = false
      for _, o in ipairs(out) do
        if o.name == name or hav(o.lat, o.lon, lat, lon) < 0.15 then dup = true break end
      end
      if not dup then
        local kind = KIND_NAMES[p.kind] and p.kind or 'attraction'
        table.insert(out, { name = name, lat = lat, lon = lon, kind = kind })
      end
    end
  end
  return out
end

-- BeamNG.Earth places() rows → sights ('culture' / 'park' groups were asked; closed places left out)
function M.fromEarthPlaces(rows)
  local out = {}
  for _, p in ipairs(type(rows) == 'table' and rows or {}) do
    if p.open ~= 'permanently_closed' and p.open ~= 'temporarily_closed' then
      local c = tostring(p.category or '')
      local kind = (c:find('park') or c:find('garden') or c:find('beach')) and 'park' or 'culture'
      table.insert(out, { name = p.name, lat = p.lat, lon = p.lon, kind = kind })
    end
  end
  return M.clean(out)
end

-- opts: { lat, lon (bus position), startName, km, minKm, maxKm, sights (cleaned), source, rnd }
function M.build(opts)
  local C = M.CFG
  local sights = opts.sights or {}
  local target = math.max(4, tonumber(opts.km) or 30)
  local maxKm = opts.maxKm or target * 1.3
  if #sights < 2 then
    return nil, 'Not enough sights were found around you. Try a longer distance or another place.'
  end
  local rnd = opts.rnd or math.random
  local start = { name = opts.startName or 'Tour start', lat = opts.lat, lon = opts.lon }
  -- a sight is only worth it if you can get there and back within the distance
  local cand = {}
  for _, s in ipairs(sights) do
    local d = hav(start.lat, start.lon, s.lat, s.lon) * C.roadFactor
    if d >= C.minLegKm and d * 2 <= maxKm then table.insert(cand, s) end
  end
  if #cand < 2 then
    return nil, ('Only %d sight%s within reach for %d km. Choose a longer distance.'):format(#cand, #cand == 1 and '' or 's', target)
  end
  local wantStops = math.max(2, math.min(C.maxSights, math.floor(target / 8 + 0.5), #cand))
  local idealLeg = target / (wantStops + 1)

  local stops, used, total = {}, {}, 0
  table.insert(stops, { name = start.name, lat = start.lat, lon = start.lon, legKm = 0, weight = 2, radius = C.startRadius })
  local cur = start
  while #stops - 1 < wantStops do
    local best, bestScore = nil, -math.huge
    for _, s in ipairs(cand) do
      if not used[s] then
        local leg = hav(cur.lat, cur.lon, s.lat, s.lon) * C.roadFactor
        local back = hav(s.lat, s.lon, start.lat, start.lon) * C.roadFactor
        if leg >= C.minLegKm and total + leg + back <= maxKm then
          -- legs near the ideal length, the way home not growing too long near the end, a bit of variety
          local remaining = target - total - leg
          local score = -math.abs(leg - idealLeg) / idealLeg - math.max(0, back - remaining) / idealLeg
            + (KIND_SCORE[s.kind] or 0.5) * 0.5 + rnd() * 0.3
          if score > bestScore then best, bestScore = { s = s, leg = leg }, score end
        end
      end
    end
    if not best then break end
    used[best.s] = true
    total = total + best.leg
    cur = best.s
    table.insert(stops, { name = best.s.name, lat = best.s.lat, lon = best.s.lon, legKm = best.leg, pass = true,
      kind = best.s.kind, radius = C.passRadius, ref = 'S' })
    if total + hav(cur.lat, cur.lon, start.lat, start.lon) * C.roadFactor >= target * 0.9 then break end
  end
  local nSights = #stops - 1
  if nSights < 2 then return nil, 'Could not link two sights into a tour of this length. Try another distance.' end
  local back = hav(cur.lat, cur.lon, start.lat, start.lon) * C.roadFactor
  total = total + back
  if total < (opts.minKm or target * 0.5) * 0.85 then
    return nil, ('The sights around you only make a tour of about %.0f km. Choose a shorter distance.'):format(total)
  end
  table.insert(stops, { name = start.name, lat = start.lat, lon = start.lon, legKm = back, weight = 2, radius = C.startRadius })
  local names = {}
  for i = 2, #stops - 1 do names[#names + 1] = stops[i].name end
  for _, s in ipairs(stops) do s.headsign = 'Sightseeing' s.ref = 'S' end
  local name = ('Sightseeing from %s'):format(start.name)
  return {
    mode = 'scenic', routeId = ('sights:%.3f,%.3f'):format(start.lat, start.lon), ref = 'S', color = C.color,
    routeName = name, cityName = start.name,
    start = { name = start.name, lat = start.lat, lon = start.lon },
    destination = { name = start.name, lat = start.lat, lon = start.lon, id = 'sights-end' },
    stops = stops, nStops = #stops - 1, nSights = nSights, targetKm = target, distanceKm = total, endOfLine = false,
    stopRadius = C.startRadius, generated = true, sightNames = names,
    description = ('%s past %s, and back. %d sights, about %.0f km (estimated). Sights from %s: drive past each one (within %d m), skip one on the phone if it cannot be reached.')
      :format(name, table.concat(names, ', '), nSights, total, opts.source or 'OpenStreetMap', C.passRadius),
  }
end

-- ---------------------------------------------------------------- scenic routes for wherever you are (v1.6.0)
-- A choice of ready-made scenic routes from the sights and towns around you (any city, any country):
--  * a city sights loop (castles, monuments, attractions… close by),
--  * a nature and viewpoints loop (viewpoints, waterfalls, capes, beaches, parks, further out),
--  * scenic drives to nearby towns 12–50 km away (one way, past the sights along the way), up to 3 in different directions.
-- Each one is an ordinary scenic plan (drive-through sights). Routes that cannot be made are left out.
local CULTURE = { castle = true, monument = true, ruins = true, fort = true, memorial = true, attraction = true, culture = true }
local NATURE = { viewpoint = true, waterfall = true, cape = true, beach = true, park = true }

local function bearing(la1, lo1, la2, lo2)
  local r = math.pi / 180
  local y = math.sin((lo2 - lo1) * r) * math.cos(la2 * r)
  local x = math.cos(la1 * r) * math.sin(la2 * r) - math.sin(la1 * r) * math.cos(la2 * r) * math.cos((lo2 - lo1) * r)
  return (math.atan2 and math.atan2(y, x) or math.atan(y, x)) / r % 360
end
local function angDiff(a, b) local d = math.abs(a - b) % 360 return d > 180 and 360 - d or d end
local function filter(list, set) local out = {} for _, s in ipairs(list) do if set[s.kind] then out[#out + 1] = s end end return out end

-- one way from the start to a town, past sights in a corridor along the way, in order
function M.buildDrive(opts)
  local C = M.CFG
  local st, dest = { lat = opts.lat, lon = opts.lon }, opts.dest
  local straight = hav(st.lat, st.lon, dest.lat, dest.lon)
  local corridor = math.max(2.5, straight * 0.25)
  local picked = {}
  for _, s in ipairs(opts.sights or {}) do
    local a, b = hav(st.lat, st.lon, s.lat, s.lon), hav(s.lat, s.lon, dest.lat, dest.lon)
    -- detour over the straight line ≈ how far off the way the sight is
    if a > 1 and b > 1 and (a + b - straight) <= corridor then picked[#picked + 1] = { s = s, along = a } end
  end
  table.sort(picked, function(x, y) return x.along < y.along end)
  -- at most 6, spread along the way, at least 1.5 km apart
  local chosen, lastAlong = {}, -math.huge
  local gap = math.max(1.5, straight / 10)
  for _, p in ipairs(picked) do
    if #chosen < 6 and p.along - lastAlong >= gap then chosen[#chosen + 1] = p.s lastAlong = p.along end
  end
  if #chosen < 2 then return nil end
  local stops = { { name = opts.startName, lat = st.lat, lon = st.lon, legKm = 0, weight = 2, radius = C.startRadius } }
  local total, cur = 0, st
  for _, s in ipairs(chosen) do
    local leg = hav(cur.lat, cur.lon, s.lat, s.lon) * C.roadFactor
    total = total + leg
    stops[#stops + 1] = { name = s.name, lat = s.lat, lon = s.lon, legKm = leg, pass = true, kind = s.kind, radius = C.passRadius }
    cur = s
  end
  local last = hav(cur.lat, cur.lon, dest.lat, dest.lon) * C.roadFactor
  total = total + last
  stops[#stops + 1] = { name = dest.name, lat = dest.lat, lon = dest.lon, legKm = last, weight = 2, radius = 250 }
  local names = {}
  for i = 2, #stops - 1 do names[#names + 1] = stops[i].name end
  for _, x in ipairs(stops) do x.headsign = dest.name x.ref = 'S' end
  local name = ('Scenic drive %s → %s'):format(opts.startName, dest.name)
  return {
    mode = 'scenic', routeId = ('scenicdrive:%.3f,%.3f:%s'):format(st.lat, st.lon, dest.name), ref = 'S', color = C.color,
    routeName = name, cityName = opts.startName,
    start = { name = opts.startName, lat = st.lat, lon = st.lon },
    destination = { name = dest.name, lat = dest.lat, lon = dest.lon, id = 'scenic-end' },
    stops = stops, nStops = #stops - 1, nSights = #chosen, targetKm = total, distanceKm = total, endOfLine = false,
    stopRadius = C.startRadius, generated = true, sightNames = names, kind = 'drive',
    description = ('From %s to %s past %s. %d sights, about %.0f km (estimated). Drive past each sight (within %d m); everyone gets off in %s centre.')
      :format(opts.startName, dest.name, table.concat(names, ', '), #chosen, total, C.passRadius, dest.name),
  }
end

-- opts: { lat, lon, startName, sights (cleaned), towns ({name, lat, lon}), source, rnd }
function M.buildRoutes(opts)
  local out = {}
  local function add(plan, id, title, kindName)
    if not plan then return end
    plan.routeId = plan.routeId .. ':' .. id
    plan.scenicTitle, plan.kindName, plan.listId = title, kindName, id
    out[#out + 1] = plan
  end
  local base = { lat = opts.lat, lon = opts.lon, startName = opts.startName, source = opts.source, rnd = opts.rnd or function() return 0.5 end }
  local function loop(set, km, id, title, kindName)
    local o = {} for k, v in pairs(base) do o[k] = v end
    o.sights, o.km, o.minKm, o.maxKm = filter(opts.sights or {}, set), km, km * 0.4, km * 1.4
    local plan = M.build(o)
    if plan then plan.routeName = title .. ' · ' .. opts.startName end
    add(plan, id, title, kindName)
  end
  loop(CULTURE, 18, 'city', 'City sights', 'Sights loop')
  loop(NATURE, 45, 'nature', 'Nature & viewpoints', 'Viewpoint loop')
  if #out == 0 then -- few of each: one loop with everything
    local all = {} for k in pairs(CULTURE) do all[k] = true end for k in pairs(NATURE) do all[k] = true end
    loop(all, 25, 'all', 'Sights around ' .. opts.startName, 'Sights loop')
  end
  -- drives to towns 12–70 km away, in different directions
  local towns = {}
  for _, t in ipairs(opts.towns or {}) do
    local d = hav(opts.lat, opts.lon, t.lat, t.lon)
    if d >= 12 and d <= 50 and type(t.name) == 'string' and t.name ~= opts.startName then
      towns[#towns + 1] = { name = t.name, lat = t.lat, lon = t.lon, d = d, b = bearing(opts.lat, opts.lon, t.lat, t.lon),
        pop = tonumber(t.population) or 0 }
    end
  end
  table.sort(towns, function(a, b) if a.pop ~= b.pop then return a.pop > b.pop end return a.d < b.d end)
  local usedDirs, drives = {}, 0
  for _, t in ipairs(towns) do
    if drives >= 3 then break end
    local clash = false
    for _, b in ipairs(usedDirs) do if angDiff(b, t.b) < 60 then clash = true break end end
    if not clash then
      local plan = M.buildDrive({ lat = opts.lat, lon = opts.lon, startName = opts.startName, dest = t, sights = opts.sights })
      if plan then
        drives = drives + 1
        usedDirs[#usedDirs + 1] = t.b
        add(plan, 'to-' .. t.name, 'Scenic drive to ' .. t.name, 'One way')
      end
    end
  end
  return out
end

M.KIND_NAMES = KIND_NAMES
return M
