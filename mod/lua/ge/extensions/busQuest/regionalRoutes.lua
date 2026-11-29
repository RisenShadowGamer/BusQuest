-- BusQuest — regional (intercity) tours anywhere on BeamNG.Earth (v1.6.0)
-- The towns come from OpenStreetMap (place = city / town / village nodes around the player, fetched by the
-- BusQuest helper from the Overpass API when the player asks) or, without the helper, from the bundled
-- Natural Earth list of towns with 30 000+ people. This module chains them into a tour of
-- the chosen length in one general direction. Driving between towns follows BeamNG.Earth's GPS on
-- real roads; road km are ESTIMATED as 1.3 × the straight line (the mod has no router), the
-- odometer measures what you really drive. A stop counts when the bus stands still within 250 m
-- of the town's OpenStreetMap point (its centre), so it can be reached from a nearby street.
-- Loaded as extension 'busQuest_regionalRoutes'.

local M = {}

M.CFG = { roadFactor = 1.3, stopRadius = 250, minLegKm = 3, color = '#c0702a' }
local RANK = { city = 3, town = 2, village = 1 }
local DIRS = { N = 0, NE = 45, E = 90, SE = 135, S = 180, SW = 225, W = 270, NW = 315 }

local function hav(la1, lo1, la2, lo2)
  local r = math.pi / 180
  local dla, dlo = (la2 - la1) * r, (lo2 - lo1) * r
  local h = math.sin(dla / 2) ^ 2 + math.cos(la1 * r) * math.cos(la2 * r) * math.sin(dlo / 2) ^ 2
  return 12742 * math.asin(math.min(1, math.sqrt(h)))
end
local function bearing(la1, lo1, la2, lo2)
  local r = math.pi / 180
  local y = math.sin((lo2 - lo1) * r) * math.cos(la2 * r)
  local x = math.cos(la1 * r) * math.sin(la2 * r) - math.sin(la1 * r) * math.cos(la2 * r) * math.cos((lo2 - lo1) * r)
  return (math.atan2 and math.atan2(y, x) or math.atan(y, x)) / r % 360
end
local function angDiff(a, b) local d = math.abs(a - b) % 360 return d > 180 and 360 - d or d end

-- keep only usable towns: real names, valid coordinates, no duplicates
function M.clean(list)
  local out, seen = {}, {}
  for _, t in ipairs(type(list) == 'table' and list or {}) do
    local lat, lon = tonumber(t.lat), tonumber(t.lon)
    if type(t.name) == 'string' and t.name ~= '' and lat and lon and math.abs(lat) <= 85 and math.abs(lon) <= 180 then
      local key = t.name .. string.format('|%.2f,%.2f', lat, lon)
      if not seen[key] then
        seen[key] = true
        table.insert(out, { name = t.name, lat = lat, lon = lon, kind = RANK[t.kind] and t.kind or 'village' })
      end
    end
  end
  return out
end

-- opts: { km, minKm, maxKm, lat, lon (bus position), towns (cleaned), dir = 'any'|'N'|..., rnd }
local buildDir
function M.build(opts)
  if opts.dir and opts.dir ~= 'any' then return buildDir(opts) end
  -- any direction: try all eight and keep the tour closest to the wanted distance (ties: more stops)
  local best, bestErr, firstErr = nil, math.huge, nil
  for _, d in ipairs({ 'N', 'NE', 'E', 'SE', 'S', 'SW', 'W', 'NW' }) do
    local o = {} for k, v in pairs(opts) do o[k] = v end
    o.dir = d
    local plan, err = buildDir(o)
    if plan then
      local e = math.abs(plan.distanceKm - (opts.km or 60)) - plan.nStops * 0.5
      if e < bestErr then best, bestErr = plan, e end
    else firstErr = firstErr or err end
  end
  if best then return best end
  return nil, 'No chain of towns fits this distance around you. Try a shorter distance.'
end

buildDir = function(opts)
  local C = M.CFG
  local towns = opts.towns or {}
  if #towns < 2 then return nil, 'No towns found around you yet. Try again in a moment, or choose a longer distance.' end
  local rnd = opts.rnd or math.random
  local target = math.max(5, opts.km or 60)
  -- fewer, longer legs when towns are far apart (sparse areas), more stops in dense areas
  local density = #towns / math.max(1, target)
  local wantStops = math.max(2, math.min(8, math.floor(math.min(target / 15, #towns / 2, 2 + density * 20) + 0.5)))
  local idealLeg = target / wantStops
  local maxLeg = math.max(idealLeg * 2.5, target * 0.55, 15)

  -- first stop: the nearest town centre within 5 km, else where the bus is
  local first, firstD = nil, 5
  for _, t in ipairs(towns) do
    local d = hav(opts.lat, opts.lon, t.lat, t.lon)
    if d < firstD then first, firstD = t, d end
  end
  local stops, used = {}, {}
  if first then
    used[first] = true
    table.insert(stops, { name = first.name, lat = first.lat, lon = first.lon, legKm = 0, weight = RANK[first.kind] >= 2 and 2 or 1 })
  else
    table.insert(stops, { name = 'Your start', lat = opts.lat, lon = opts.lon, legKm = 0, weight = 1 })
  end

  local heading = DIRS[opts.dir or 'any']
  local total = 0
  while total < target * 0.9 and #stops < 12 do
    local cur = stops[#stops]
    local best, bestScore = nil, -math.huge
    for _, t in ipairs(towns) do
      if not used[t] then
        local d = hav(cur.lat, cur.lon, t.lat, t.lon)
        local road = d * C.roadFactor
        if d >= C.minLegKm and road <= maxLeg and total + road <= (opts.maxKm or target * 1.3) then
          local b = bearing(cur.lat, cur.lon, t.lat, t.lon)
          local turn = heading and angDiff(b, heading) or 0
          if turn <= 70 then
            local score = -math.abs(road - idealLeg) / idealLeg * 2 + RANK[t.kind] * 0.6 - turn / 70 + rnd() * 0.3
            if score > bestScore then best, bestScore = { t = t, road = road, b = b }, score end
          end
        end
      end
    end
    if not best then break end
    used[best.t] = true
    total = total + best.road
    heading = heading and (heading * 0.6 + best.b * 0.4) or best.b -- keep one general direction, allow gentle bends
    if angDiff(heading, best.b) > 90 then heading = best.b end
    table.insert(stops, { name = best.t.name, lat = best.t.lat, lon = best.t.lon, legKm = best.road,
      weight = RANK[best.t.kind] >= 2 and 2 or 1 })
  end
  if #stops < 3 or total < (opts.minKm or target * 0.5) * 0.9 then
    return nil, ('Could only link %d town%s (%.0f km) in that direction. Try another direction or a shorter distance.'):format(
      #stops - 1, #stops == 2 and '' or 's', total)
  end
  local last = stops[#stops]
  local via = {}
  for i = 2, #stops - 1 do if #via < 3 then table.insert(via, stops[i].name) end end
  for _, s in ipairs(stops) do s.headsign = last.name s.ref = 'R' end
  local name = ('%s → %s'):format(stops[1].name, last.name)
  return {
    mode = 'tour', routeId = ('regional:%.3f,%.3f:%s'):format(opts.lat, opts.lon, last.name), ref = 'R', color = C.color,
    routeName = name, cityName = stops[1].name,
    start = { name = stops[1].name, lat = stops[1].lat, lon = stops[1].lon },
    destination = { name = last.name, lat = last.lat, lon = last.lon, id = 'regional-end' },
    stops = stops, nStops = #stops - 1, targetKm = target, distanceKm = total, endOfLine = false,
    stopRadius = C.stopRadius, generated = true,
    description = name .. (#via > 0 and (' via ' .. table.concat(via, ', ')) or '')
      .. ('. %d stops, about %.0f km (estimated). Towns from %s; follow the GPS — stop in each town centre.'):format(#stops - 1, total, opts.source or 'OpenStreetMap'),
  }
end

return M
