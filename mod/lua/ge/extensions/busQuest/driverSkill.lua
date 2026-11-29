-- BusQuest — Driver Skill Rating (v1.7.0)
-- Records how a job is driven (only while in service, only from real measurements), turns it into five
-- category scores (0–100), a weighted Driver Rating and a rank, and keeps a persistent driver profile in
-- settings/busQuest/driverProfile.json. Nothing here is invented: a category that could not be measured on
-- this job (no speed limits on the map, no damage value from the game, no GPS route) says so and is scored
-- only on what was measured.
-- Loaded as extension 'busQuest_driverSkill'.

local M = {}

local FILE = '/settings/busQuest/driverProfile.json'

M.CFG = {
  -- weights of the overall Driver Rating (normalised, so they need not add up to 1)
  weights = { smooth = 0.25, punctuality = 0.20, service = 0.20, route = 0.15, safety = 0.20 },
  -- a rank needs the rating AND a few rated jobs, so one lucky job does not make an expert
  ranks = { { min = 90, jobs = 10, level = 4, name = 'Expert Driver' }, { min = 75, jobs = 5, level = 3, name = 'Professional Driver' },
            { min = 60, jobs = 2, level = 2, name = 'Qualified Driver' }, { min = 40, jobs = 1, level = 1, name = 'Learner' },
            { min = 0, jobs = 0, level = 0, name = 'Beginner' } },
  -- profile: the first jobs count fully (the rating is the average so far), then each job moves it by this share
  settleJobs = 5, emaShare = 0.2,
  dtMax = 0.25,              -- s: longer frames (BeamNG.Earth loading the world) count only this much
  -- smooth driving
  -- measured over `window` s (not per frame), judged every `evalEvery` s; an event needs `sustain` judgements in a row
  -- (≈ half a second of it). A city bus normally brakes and pulls away at about 1–1.5 m/s².
  window = 0.5, evalEvery = 0.25, sustain = 2,
  -- speeding up / slowing down (v1.9.7, more tolerant): firm stops, a quick tap on the brake and a brisk pull-away
  -- are normal bus driving; only really hard ones that last count
  accelLimit = 3.2,          -- m/s² speeding up = sudden acceleration (was 2.5)
  accelSustain = 4,          -- judgements in a row (1 s)
  brakeLimit = 4.0,          -- m/s² slowing down = harsh braking (was 3.0)
  brakeSustain = 3,          -- judgements in a row (0.75 s; a real emergency stop still counts)
  -- sideways (v1.9.7, much more tolerant): the measured velocity direction swings when the wheel is turned (a point
  -- ahead of the rear axle moves sideways), which read as hard cornering at walking pace. Now: never more than a bus
  -- can physically produce at that speed (v² / its tightest turning radius), not judged below turnMinSpeed, and the
  -- limit must be passed for turnSustain judgements in a row (1.5 s, longer than the swing when steering).
  turnLimit = 4.0,           -- m/s² sideways = sharp turn (about 0.4 g: standing passengers lose their footing)
  turnMinSpeed = 5.6,        -- m/s (20 km/h): slower than this, turning is never a "sharp turn"
  busMinRadius = 9,          -- m: a bus can't turn tighter than this, so sideways ≤ v² / 9
  turnSustain = 6,           -- judgements in a row (× evalEvery 0.25 s = 1.5 s)
  comfortLong = 2.5, comfortLat = 2.8, -- above these the ride is uncomfortable (counted in seconds)
  courseM = 15,              -- without BeamNG.Earth's velocity: course change measured over at least this distance
  eventCooldown = 4,         -- s between two events of the same kind
  -- punctuality (BusQuest has no timetables: legs are compared with an expected time from the planned km)
  avgKmh = { city = 24, tour = 55, scenic = 38, challenge = 28 },
  slightFactor = 1.25, slightGraceS = 45, lateFactor = 1.6, lateGraceS = 90,
  -- route discipline
  offRouteM = 90,            -- m off BeamNG.Earth's planned GPS route
  detourRatio = 1.7,         -- without GPS route data: driven km / planned km above this = detour
  -- safety: collisions are grouped into incidents. Damage that keeps rising with gaps shorter than incidentGap is
  -- one impact; its size (increase of BeamNG's damage value for the bus) gives the severity. Values are estimates
  -- of that damage value and can be tuned here.
  impactMin = 20,            -- smaller rises are not an impact (paint, a twig)
  incidentGap = 2.5,         -- s without new damage closes the incident
  harmless = 60,             -- an incident below this is harmless contact: recorded, no penalty
  severities = {             -- { below this damage → name, safety points, reputation }
    -- cap: the job's overall rating can be at most this with such a collision (no "Excellent" job with a crash)
    { max = 250, name = 'very minor impact', pts = 3, rep = -2, cap = 100 },
    { max = 900, name = 'minor collision', pts = 8, rep = -5, cap = 89 },
    { max = 3000, name = 'moderate collision', pts = 15, rep = -12, cap = 74 },
    { max = 9000, name = 'major crash', pts = 25, rep = -25, cap = 59 },
    { max = math.huge, name = 'severe crash', pts = 35, rep = -40, cap = 39 },
  },
  minorDamage = 50, majorDamage = 3000,
  speedMarginMs = 1.5, speedFactor = 1.10, dangerFactor = 1.4,
}

local function clamp(v) return math.max(0, math.min(100, v)) end
local function round(v) return math.floor(v + 0.5) end

local function hav(la1, lo1, la2, lo2)
  local r = math.pi / 180
  local dla, dlo = (la2 - la1) * r, (lo2 - lo1) * r
  local h = math.sin(dla / 2) ^ 2 + math.cos(la1 * r) * math.cos(la2 * r) * math.sin(dlo / 2) ^ 2
  return 12742000 * math.asin(math.min(1, math.sqrt(h)))
end
local function bearing(la1, lo1, la2, lo2)
  local r = math.pi / 180
  local y = math.sin((lo2 - lo1) * r) * math.cos(la2 * r)
  local x = math.cos(la1 * r) * math.sin(la2 * r) - math.sin(la1 * r) * math.cos(la2 * r) * math.cos((lo2 - lo1) * r)
  return (math.atan2 and math.atan2(y, x) or math.atan(y, x))
end

-- ---------------------------------------------------------------- ranks
-- jobs = rated jobs so far (nil: judge the rating alone, e.g. the label of one job)
function M.rankOf(r, jobs)
  r = tonumber(r) or 0
  for i, k in ipairs(M.CFG.ranks) do
    if r >= k.min and (jobs == nil or jobs >= k.jobs) then
      local nxt = M.CFG.ranks[i - 1]
      local out = { name = k.name, level = k.level, min = k.min, next = nxt and nxt.name or nil, nextMin = nxt and nxt.min or nil,
        nextJobs = nxt and nxt.jobs or nil, progress = 100 }
      if nxt then
        local pr = r >= nxt.min and 100 or clamp((r - k.min) / (nxt.min - k.min) * 100)
        if jobs and jobs < nxt.jobs then pr = math.min(pr, 99) out.jobsNeeded = nxt.jobs - jobs end
        out.progress = pr
      end
      return out
    end
  end
end

-- ---------------------------------------------------------------- per-job tracking
-- One table per job (saved with the trip, JSON only). mode = job mode.
function M.newTrack(mode)
  return { v = 1, mode = mode or 'city', driveS = 0, serviceKm = 0,
    accelEv = 0, brakeEv = 0, turnEv = 0, discomfortS = 0, maxLat = 0,
    legs = 0, onTime = 0, slight = 0, late = 0, legT = 0, legIdx = nil, legKm = 0, arrivedIdx = 0, plannedS = 0, actualS = 0,
    gpsKnownS = 0, offRouteS = 0, plannedKm = 0,
    speedKnownS = 0, speedingS = 0, dangerEv = 0, collisions = 0, lastDmg = nil, incidents = {}, open = nil, dmgClock = 0,
    doorServed = 0, requiredStops = 0, procOff = false, doorWarnings = 0, skipped = 0,
    damage = nil, damageKnown = false }
end

-- Called every frame while the job is in its driving phase.
-- d = { dt, speed (m/s), lat, lon, inService (in the bus, on the job), ready (world loaded),
--       idx (target stop), dist (m to it), radius (its zone), legKm (planned km of this leg, nil for the first),
--       dwelling (standing at a stop: procedure / boarding), limitMs (reliable posted limit or nil), gpsOff (m or nil) }
function M.sample(t, d)
  local C = M.CFG
  local dt = math.min(C.dtMax, math.max(0, d.dt or 0))
  if dt <= 0 or not d.inService or d.ready == false then
    -- a pause in measuring (BeamNG.Earth loading the world ahead, out of service, just placed): the bus may have kept
    -- driving meanwhile, so the speeds from before the pause must not be compared with the ones after it (that read
    -- 2 s of gentle slowing in a bend as a hard brake and a sharp turn: v1.9.6 fix). Start measuring again.
    t.prev, t.hist, t.sA, t.sB, t.sT, t.sD, t.sC, t.evalT, t.course = nil, {}, 0, 0, 0, 0, 0, 0, nil
    return
  end
  local speed = d.speed or 0
  t.driveS = t.driveS + dt
  -- leg timing: the clock runs while driving towards the target stop (not while standing at a stop)
  if d.idx ~= t.legIdx then
    t.legIdx, t.legT, t.legKm = d.idx, 0, d.legKm or 0
  end
  local inZone = d.dist and d.radius and d.dist <= d.radius
  if t.legKm > 0 and d.idx > t.arrivedIdx and not d.dwelling then
    t.legT = t.legT + dt
    if inZone then M.arrive(t, d.idx) end
  elseif inZone and d.idx > t.arrivedIdx then
    t.arrivedIdx = d.idx -- first stop (no leg to judge)
  end
  -- movement. Accelerations are NOT taken frame by frame: the reported speed has small steps and jitter, and at a
  -- high frame rate one step divided by one short frame looks like a hard jolt. Instead the speed (and BeamNG.Earth's
  -- velocity east / north, ve / vn) is kept for the last ~1.2 s and the change is measured over C.window seconds,
  -- judged every C.evalEvery seconds; an event needs the limit to be passed in C.sustain judgements in a row.
  local p = t.prev
  if p and d.lat and p.lat then
    local moved = hav(p.lat, p.lon, d.lat, d.lon)
    t.serviceKm = t.serviceKm + math.min(60, moved) / 1000
    t.clk = (t.clk or 0) + dt
    -- a long frame (BeamNG.Earth loading) or a jump (teleport, rebase): start measuring again
    if (d.dt or 0) > C.dtMax or moved > 60 then t.hist, t.sA, t.sB, t.sT, t.sD, t.sC, t.course = {}, 0, 0, 0, 0, 0, nil end
    t.hist = t.hist or {}
    local last = t.hist[#t.hist]
    if not last or t.clk - last.t >= 0.05 then
      table.insert(t.hist, { t = t.clk, v = speed, ve = tonumber(d.ve), vn = tonumber(d.vn), lat = d.lat, lon = d.lon })
      while #t.hist > 2 and t.clk - t.hist[1].t > C.window * 2.4 do table.remove(t.hist, 1) end
    end
    t.evalT = (t.evalT or 0) + dt
    if t.evalT >= C.evalEvery then
      local span = t.evalT
      t.evalT = 0
      local s0
      for i = #t.hist, 1, -1 do if t.clk - t.hist[i].t >= C.window then s0 = t.hist[i] break end end
      -- the way travelled since s0 must fit the time measured; if not, time passed that was not counted (a stall):
      -- start measuring again instead of judging
      if s0 and hav(s0.lat, s0.lon, d.lat, d.lon) > math.max(speed, s0.v) * (t.clk - s0.t) * 1.5 + 8 then
        t.hist, t.sA, t.sB, t.sT, t.sD, t.sC, t.course = { t.hist[#t.hist] }, 0, 0, 0, 0, 0, nil
        s0 = nil
      end
      if s0 then
        local w = t.clk - s0.t
        local along = (speed - s0.v) / w
        local lat = 0
        if speed > 3 and s0.ve and s0.vn and tonumber(d.ve) and tonumber(d.vn) then
          -- sideways part of the change of the velocity vector (true north frame; no positions needed)
          local ax, ay = (d.ve - s0.ve) / w, (d.vn - s0.vn) / w
          local vm = math.sqrt(d.ve ^ 2 + d.vn ^ 2)
          if vm > 1 then lat = math.abs(ax * (d.vn / vm) - ay * (d.ve / vm)) end
        elseif speed > 3 then
          -- no velocity vector (another map): course change between positions at least C.courseM apart
          local dist = hav(s0.lat, s0.lon, d.lat, d.lon)
          if dist >= C.courseM then
            local c = bearing(s0.lat, s0.lon, d.lat, d.lon)
            if t.course then
              local dc = c - t.course
              while dc > math.pi do dc = dc - 2 * math.pi end
              while dc < -math.pi do dc = dc + 2 * math.pi end
              lat = math.abs(speed * speed * dc / math.max(C.courseM, dist)) -- v² × curvature
            end
            t.course = c
          end
        else
          t.course = nil
        end
        local vmax = math.max(speed, s0.v)
        if vmax < C.turnMinSpeed then lat = 0 end
        lat = math.min(lat, vmax * vmax / C.busMinRadius)
        t.maxLat = math.max(t.maxLat, lat)
        local moving = math.max(speed, s0.v) > 1 -- (a hard stop ends at 0: judge it by the speed it came from)
        t.sA = (moving and along > C.accelLimit) and (t.sA or 0) + 1 or 0
        t.sB = (moving and -along > C.brakeLimit) and (t.sB or 0) + 1 or 0
        t.sT = (lat > C.turnLimit) and (t.sT or 0) + 1 or 0
        t.sD = (lat > C.turnLimit * 1.8) and (t.sD or 0) + 1 or 0
        t.cdA = math.max(0, (t.cdA or 0) - span)
        t.cdB = math.max(0, (t.cdB or 0) - span)
        t.cdT = math.max(0, (t.cdT or 0) - span)
        t.cdD = math.max(0, (t.cdD or 0) - span)
        if t.sA >= (C.accelSustain or C.sustain) and t.cdA <= 0 then t.accelEv, t.cdA, t.lastEvent = t.accelEv + 1, C.eventCooldown, 'accel' t.evN = (t.evN or 0) + 1 end
        if t.sB >= (C.brakeSustain or C.sustain) and t.cdB <= 0 then t.brakeEv, t.cdB, t.lastEvent = t.brakeEv + 1, C.eventCooldown, 'brake' t.evN = (t.evN or 0) + 1 end
        if t.sT >= (C.turnSustain or C.sustain) and t.cdT <= 0 then t.turnEv, t.cdT, t.lastEvent = t.turnEv + 1, C.eventCooldown, 'turn' t.evN = (t.evN or 0) + 1 end
        if t.sD >= (C.turnSustain or C.sustain) and t.cdD <= 0 then t.dangerEv, t.cdD = t.dangerEv + 1, 10 end
        t.sC = (math.abs(along) > C.comfortLong or lat > C.comfortLat) and (t.sC or 0) + 1 or 0
        if t.sC >= (C.sustain + 1) then t.discomfortS = t.discomfortS + span end
        t.lastAlong, t.lastLat = along, lat
      end
    end
    -- route: BeamNG.Earth's GPS says how far off its planned route the bus is
    if type(d.gpsOff) == 'number' and speed > 2 then
      t.gpsKnownS = t.gpsKnownS + dt
      if d.gpsOff > C.offRouteM then t.offRouteS = t.offRouteS + dt end
    end
    -- speed: only where the map has a real posted limit
    if type(d.limitMs) == 'number' and d.limitMs > 2 then
      t.speedKnownS = t.speedKnownS + dt
      if speed > d.limitMs * C.speedFactor + C.speedMarginMs then t.speedingS = t.speedingS + dt end
      if speed > d.limitMs * C.dangerFactor + 3 and (t.cdD or 0) <= 0 then t.dangerEv, t.cdD = t.dangerEv + 1, 10 end
    end
  end
  t.prev = { lat = d.lat, lon = d.lon, speed = speed }
end

-- arrival at stop idx: judge the leg against its expected time
function M.arrive(t, idx)
  local C = M.CFG
  t.arrivedIdx = idx
  if (t.legKm or 0) <= 0 then return end
  local kmh = C.avgKmh[t.mode] or C.avgKmh.city
  local expected = t.legKm / kmh * 3600
  t.legs = t.legs + 1
  t.plannedS = t.plannedS + expected
  t.actualS = t.actualS + t.legT
  if t.legT > expected * C.lateFactor + C.lateGraceS then t.late = t.late + 1
  elseif t.legT > expected * C.slightFactor + C.slightGraceS then t.slight = t.slight + 1
  else t.onTime = t.onTime + 1 end
end

-- severity of one incident (damage increase)
function M.severity(dmg)
  if dmg < M.CFG.harmless then return { name = 'harmless contact', pts = 0, rep = 0, harmless = true } end
  for _, s in ipairs(M.CFG.severities) do if dmg < s.max then return s end end
end

local function closeIncident(t)
  local o = t.open
  t.open = nil
  if not o then return end
  local s = M.severity(o.dmg)
  table.insert(t.incidents, { dmg = math.floor(o.dmg + 0.5), name = s.name, pts = s.pts, rep = s.rep, cap = s.cap, harmless = s.harmless or nil,
    atKm = math.floor((t.serviceKm or 0) * 10 + 0.5) / 10 })
  if not s.harmless then t.collisions = t.collisions + 1 end
end
M._close = closeIncident

-- damage reading of the bus (total since the job started), dt = time since the last reading.
-- One impact = one incident however many readings it rises over; a damaged bus that stays damaged adds nothing.
function M.damage(t, total, dt)
  total = tonumber(total)
  if not total then return end
  t.incidents = t.incidents or {}
  t.damageKnown = true
  t.dmgClock = (t.dmgClock or 0) + math.min(1, math.max(0, dt or 0))
  if t.lastDmg == nil then t.lastDmg, t.damage = total, total return end
  local inc = total - t.lastDmg
  t.lastDmg = math.max(t.lastDmg, total)
  t.damage = t.lastDmg
  if inc >= M.CFG.impactMin then
    if t.open and t.dmgClock - t.open.last <= M.CFG.incidentGap then
      t.open.dmg, t.open.last = t.open.dmg + inc, t.dmgClock
    else
      closeIncident(t)
      t.open = { dmg = inc, last = t.dmgClock }
    end
  elseif t.open and t.dmgClock - t.open.last > M.CFG.incidentGap then
    closeIncident(t)
  end
end
function M.closeIncidents(t) closeIncident(t) end

-- ---------------------------------------------------------------- evaluation
-- info = { doorWarnings, skipped, plannedKm, procedureOn, requiredStops, doorServed, completed }
function M.evaluate(t, info)
  local C = M.CFG
  info = info or {}
  closeIncident(t)
  t.incidents = t.incidents or {}
  local good, bad, notes = {}, {}, {}
  local km = math.max(0.5, t.serviceKm)
  local per10 = 10 / math.max(km, 3) -- events per 10 km (short jobs are not judged harsher)

  -- Smooth Driving
  local ev = t.accelEv + t.brakeEv + t.turnEv * 0.8
  local share = t.driveS > 0 and t.discomfortS / t.driveS or 0
  local smooth = clamp(100 - math.min(70, ev * per10 * 4) - math.min(30, share * 150))
  if t.brakeEv > 0 then bad[#bad + 1] = ('%d harsh braking%s.'):format(t.brakeEv, t.brakeEv == 1 and '' or 's') end
  if t.accelEv > 0 then bad[#bad + 1] = ('%d sudden acceleration%s.'):format(t.accelEv, t.accelEv == 1 and '' or 's') end
  if t.turnEv > 0 then bad[#bad + 1] = ('%d sharp turn%s.'):format(t.turnEv, t.turnEv == 1 and '' or 's') end
  if smooth >= 90 then good[#good + 1] = 'Excellent smooth driving.'
  elseif smooth >= 75 then good[#good + 1] = 'Smooth driving overall.' end

  -- Punctuality
  local punctuality
  if t.legs > 0 then
    local stopsShare = (t.onTime + 0.6 * t.slight) / t.legs
    local whole = t.actualS <= t.plannedS * C.slightFactor + C.slightGraceS and 1 or (t.actualS <= t.plannedS * C.lateFactor + C.lateGraceS and 0.6 or 0.2)
    punctuality = clamp(100 * (0.8 * stopsShare + 0.2 * whole))
    if t.late + t.slight == 0 then good[#good + 1] = t.mode == 'challenge' and 'Every checkpoint reached in good time.' or 'You were on time at every stop.' end
    if t.late > 0 then bad[#bad + 1] = ('You arrived late at %d stop%s.'):format(t.late, t.late == 1 and '' or 's') end
    if t.slight > 0 then bad[#bad + 1] = ('%d stop%s a little behind time.'):format(t.slight, t.slight == 1 and '' or 's') end
    notes[#notes + 1] = 'Times are compared with an expected time from the planned distance (BusQuest has no timetables); time at stops and loading pauses are not counted.'
  else
    punctuality = nil
    notes[#notes + 1] = 'Punctuality: no stop-to-stop leg was timed on this job.'
  end

  -- Passenger Service
  local comfortPen = math.min(25, (t.accelEv + t.brakeEv + t.turnEv) * per10 * 4)
  local doorW = info.doorWarnings or t.doorWarnings or 0
  local service = 100 - comfortPen - math.min(45, doorW * 15)
  local req = info.requiredStops or 0
  if info.procedureOn and req > 0 then
    local served = math.min(req, info.doorServed or 0)
    service = service - (1 - served / req) * 30
    if served >= req and doorW == 0 then good[#good + 1] = 'Doors opened and closed correctly at every stop.' end
    if served < req then bad[#bad + 1] = ('%d stop%s served without the door procedure.'):format(req - served, req - served == 1 and '' or 's') end
  elseif req > 0 then
    notes[#notes + 1] = 'Door procedure is off in Settings: stop procedure not rated.'
  end
  if doorW > 0 then bad[#bad + 1] = ('Drove off with the doors open %d time%s.'):format(doorW, doorW == 1 and '' or 's') end
  service = clamp(service)

  -- Route Discipline
  local route = 100
  if t.gpsKnownS > 20 then
    route = route - math.min(45, t.offRouteS / 60 * 6)
    if t.offRouteS >= 30 then bad[#bad + 1] = ('Off the GPS route for %s.'):format(t.offRouteS >= 90 and (round(t.offRouteS / 60) .. ' min') or (round(t.offRouteS) .. ' s')) end
  elseif (info.plannedKm or 0) > 1 then
    local ratio = t.serviceKm / info.plannedKm
    if ratio > C.detourRatio then
      route = route - math.min(30, (ratio - C.detourRatio) * 50)
      bad[#bad + 1] = ('Drove %.1f km for a %.1f km route.'):format(t.serviceKm, info.plannedKm)
    end
    notes[#notes + 1] = 'Route: no GPS route data here, judged on driven against planned distance.'
  end
  local skipped = info.skipped or 0
  if skipped > 0 then
    route = route - math.min(20, skipped * 6)
    bad[#bad + 1] = ('Skipped %d sight%s.'):format(skipped, skipped == 1 and '' or 's')
  end
  if info.completed ~= false then
    if skipped == 0 then good[#good + 1] = 'All required stops visited and the correct destination reached.'
    else good[#good + 1] = 'Correct destination reached.' end
  end
  route = clamp(route)

  -- Safety
  local safety = 100
  if t.damageKnown then
    local pts = 0
    for _, inc in ipairs(t.incidents) do pts = pts + (inc.pts or 0) end
    safety = safety - math.min(60, pts)
    for _, inc in ipairs(t.incidents) do
      if not inc.harmless then bad[#bad + 1] = ('Collision: %s at %.1f km.'):format(inc.name, inc.atKm or 0) end
    end
    if t.collisions == 0 then good[#good + 1] = (t.damage or 0) < C.minorDamage and 'Route completed without damage.' or 'No collisions.' end
  else
    notes[#notes + 1] = 'Damage: the game did not report it for this bus, so collisions are not rated.'
  end
  if t.speedKnownS >= 30 then
    local sp = t.speedingS / t.speedKnownS
    safety = safety - math.min(30, sp * 150)
    if t.speedingS >= 5 then bad[#bad + 1] = ('Over the speed limit for %d s.'):format(round(t.speedingS))
    else good[#good + 1] = 'Kept to the speed limits.' end
    if t.speedKnownS < t.driveS * 0.5 then notes[#notes + 1] = ('Speed limits were known for %d %% of the drive.'):format(round(t.speedKnownS / math.max(1, t.driveS) * 100)) end
  else
    notes[#notes + 1] = 'Speeding: the map gave no reliable speed limits here, so it is not rated.'
  end
  if t.dangerEv > 0 then
    safety = safety - math.min(24, t.dangerEv * 6)
    bad[#bad + 1] = ('%d dangerous moment%s (far too fast or a violent swerve).'):format(t.dangerEv, t.dangerEv == 1 and '' or 's')
  end
  safety = clamp(safety)

  -- overall
  local scores = { smooth = round(smooth), punctuality = punctuality and round(punctuality) or nil, service = round(service),
    route = round(route), safety = round(safety) }
  local sum, wsum = 0, 0
  for k, w in pairs(C.weights) do
    if scores[k] then sum, wsum = sum + scores[k] * w, wsum + w end
  end
  local overall = wsum > 0 and round(sum / wsum) or 0
  for _, inc in ipairs(t.incidents) do
    if inc.cap and overall > inc.cap then
      overall = inc.cap
      notes[#notes + 1] = ('Job rating limited to %d because of a %s.'):format(inc.cap, inc.name)
    end
  end
  -- passenger satisfaction: the ride (comfort), the service at the stops, safety, and only real delays (late legs;
  -- being a little behind does not upset anyone). No passengers carried → no satisfaction to judge.
  local satisfaction
  if (info.passengers or 1) > 0 then
    local delayPen = t.legs > 0 and math.min(25, t.late / t.legs * 40) or 0
    local crashPen = 0
    for _, inc in ipairs(t.incidents) do crashPen = crashPen + (inc.pts or 0) end
    satisfaction = round(clamp(0.45 * smooth + 0.25 * service + 0.20 * safety + 0.10 * route - delayPen - math.min(40, crashPen)))
    if satisfaction >= 90 then good[#good + 1] = 'Excellent passenger comfort.'
    elseif satisfaction >= 75 then good[#good + 1] = 'Passengers were satisfied.'
    elseif satisfaction < 50 then
      local why = t.brakeEv >= math.max(t.accelEv, t.turnEv) and t.brakeEv > 0 and 'harsh braking'
        or (t.turnEv >= t.accelEv and t.turnEv > 0 and 'sharp turns') or (t.accelEv > 0 and 'hard acceleration')
        or (t.collisions > 0 and 'the collision') or 'the ride'
      bad[#bad + 1] = ('Passengers were unhappy with %s.'):format(why)
    end
  else
    notes[#notes + 1] = 'No passengers were carried, so passenger satisfaction is not rated.'
  end
  if smooth >= 90 and safety >= 90 then good[#good + 1] = 'Smooth and professional driving.' end
  local label = overall >= 90 and 'Excellent' or (overall >= 75 and 'Good' or (overall >= 60 and 'Average' or (overall >= 40 and 'Poor' or 'Very poor')))
  local cap = 100
  for _, inc in ipairs(t.incidents) do if inc.cap then cap = math.min(cap, inc.cap) end end
  return { scores = scores, overall = overall, cap = cap, label = label, satisfaction = satisfaction, good = good, bad = bad, notes = notes,
    km = math.floor(t.serviceKm * 10 + 0.5) / 10, driveS = t.driveS,
    incidents = t.incidents, collisions = t.collisions,
    collisionFree = t.damageKnown and t.collisions == 0 or false, damageKnown = t.damageKnown }
end

-- ---------------------------------------------------------------- persistent profile
local profile
local CATS = { 'smooth', 'punctuality', 'service', 'route', 'safety' }

local function fresh()
  return { version = 1, rating = 0, cat = {}, catJobs = {}, jobs = 0, best = 0, sum = 0, satisfactionSum = 0, satisfactionJobs = 0,
    safeKm = 0, recent = {} }
end

function M.load()
  if profile then return profile end
  local ok, t = pcall(jsonReadFile, FILE)
  profile = fresh()
  if ok and type(t) == 'table' then -- only well-formed numbers are taken; anything else stays at the beginner value
    local function num(v, max) v = tonumber(v) return (v and v == v and v >= 0 and v <= (max or 1e9)) and v or nil end
    profile.rating = num(t.rating, 100) or 0
    profile.jobs = math.floor(num(t.jobs) or 0)
    profile.best = num(t.best, 100) or 0
    profile.sum = num(t.sum) or 0
    profile.satisfactionSum = num(t.satisfactionSum) or 0
    profile.satisfactionJobs = math.floor(num(t.satisfactionJobs) or num(t.jobs) or 0)
    profile.safeKm = num(t.safeKm) or 0
    for _, c in ipairs(CATS) do
      profile.cat[c] = type(t.cat) == 'table' and num(t.cat[c], 100) or nil
      profile.catJobs[c] = type(t.catJobs) == 'table' and math.floor(num(t.catJobs[c]) or 0) or 0
    end
    if type(t.recent) == 'table' then
      for _, r in ipairs(t.recent) do if num(r, 100) and #profile.recent < 10 then table.insert(profile.recent, r) end end
    end
  end
  return profile
end

local function save() return pcall(jsonWriteFile, FILE, profile, true) end

local function blend(old, new, n)
  local C = M.CFG
  if n <= 0 or old == nil then return new end
  local k = n < C.settleJobs and 1 / (n + 1) or C.emaShare
  return old + (new - old) * k
end

-- add a finished job's evaluation; returns { before, after, delta, rankBefore, rankAfter, rankUp }
function M.applyJob(ev)
  local p = M.load()
  local before = p.rating
  local rankBefore = M.rankOf(before, p.jobs).name
  p.rating = math.floor(blend(p.jobs > 0 and p.rating or nil, ev.overall, p.jobs) * 10 + 0.5) / 10
  for _, c in ipairs(CATS) do
    local v = ev.scores[c]
    if v then
      p.cat[c] = math.floor(blend(p.cat[c], v, p.catJobs[c] or 0) * 10 + 0.5) / 10
      p.catJobs[c] = (p.catJobs[c] or 0) + 1
    end
  end
  p.jobs = p.jobs + 1
  p.best = math.max(p.best, ev.overall)
  p.sum = p.sum + ev.overall
  if ev.satisfaction then p.satisfactionSum, p.satisfactionJobs = p.satisfactionSum + ev.satisfaction, (p.satisfactionJobs or 0) + 1 end
  if ev.collisionFree then p.safeKm = p.safeKm + (ev.km or 0) end
  table.insert(p.recent, 1, ev.overall)
  while #p.recent > 10 do table.remove(p.recent) end
  save()
  local rankAfter = M.rankOf(p.rating, p.jobs).name
  return { before = before, after = p.rating, delta = math.floor((p.rating - before) * 10 + 0.5) / 10, rankBefore = rankBefore,
    rankAfter = rankAfter, rankUp = rankAfter ~= rankBefore and p.rating > before, first = p.jobs == 1 }
end

-- numbers for the achievements (career stats are numbers only)
function M.statsFor()
  local p = M.load()
  return { skillRating = p.rating, skillRankLevel = M.rankOf(p.rating, p.jobs).level,
    skillAvgSatisfaction = (p.satisfactionJobs or 0) >= 5 and (p.satisfactionSum / p.satisfactionJobs) or 0 }
end
function M.level()
  local p = M.load()
  return M.rankOf(p.rating, p.jobs).level
end

-- phone: Driver Profile
function M.uiProfile()
  local p = M.load()
  local r = M.rankOf(p.rating, p.jobs)
  local cats = {}
  local NAMES = { smooth = 'Smooth Driving', punctuality = 'Punctuality', service = 'Passenger Service', route = 'Route Discipline', safety = 'Safety' }
  for _, c in ipairs(CATS) do
    cats[#cats + 1] = { id = c, name = NAMES[c], score = p.cat[c] and round(p.cat[c]) or nil, weight = round((M.CFG.weights[c] or 0) * 100) }
  end
  return { rating = round(p.rating), ratingExact = p.rating, rank = r.name, level = r.level, next = r.next, nextMin = r.nextMin,
    nextJobs = r.nextJobs, jobsNeeded = r.jobsNeeded, progress = round(r.progress),
    jobs = p.jobs, best = p.best, average = p.jobs > 0 and round(p.sum / p.jobs) or nil,
    satisfaction = (p.satisfactionJobs or 0) > 0 and round(p.satisfactionSum / p.satisfactionJobs) or nil, safeKm = math.floor(p.safeKm * 10 + 0.5) / 10,
    cats = cats, recent = p.recent, rated = p.jobs > 0 }
end

function M._reset() profile = nil end
function M.onExtensionLoaded() profile = nil M.load() end

return M
