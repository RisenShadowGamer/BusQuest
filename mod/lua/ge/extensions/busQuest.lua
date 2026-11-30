-- BusQuest — real bus routes on BeamNG.Earth
-- Game-engine extension: job logic, bus spawning, stop detection, phone UI state.
-- Talks to BeamNG.Earth only through its public modding API (beamngEarth_api, v1).

local M = {}
M.dependencies = { 'busQuest_tripState', 'busQuest_distance', 'busQuest_cityRoutes', 'busQuest_tourRoutes',
  'busQuest_challengeRoutes', 'busQuest_busControls', 'busQuest_passengers', 'busQuest_savedTrip',
  'busQuest_tripScore', 'busQuest_scenicTours', 'busQuest_achievements', 'busQuest_location',
  'busQuest_startLocations', 'busQuest_localRoutes', 'busQuest_mapAdapter', 'busQuest_regionalRoutes',
  'busQuest_helper', 'busQuest_sightseeing', 'busQuest_driverSkill', 'busQuest_tourBuses', 'busQuest_career', 'busQuest_seats' }

local VERSION = '1.10.9'
local LOG = 'busQuest'
local STATS_FILE = '/settings/busQuest/stats.json'
local SETTINGS_FILE = '/settings/busQuest/settings.json'

-- ---------------------------------------------------------------- tunables
local CFG = {
  busRoadRadius = 2.5,      -- m: road half-width (map graph node radius) a bus fits on
  spawnRoadM = 150,         -- m: a spawned / placed bus is moved to a bus-wide road this close (on the road, not in the stop shelter)
  inPlaceRoadM = 30,        -- m: same when the job starts where you are (only a small nudge)
  spawnGraceS = 5,          -- s: after the bus is spawned or placed, damage from settling / spawn contact is not counted
  stopRadius = 30,          -- m: how close the bus must be to the stop (City Bus)
  tourStopRadius = 40,      -- m: Bus Tour stops (points on the road in each town)
  sameSpotM = 150,          -- m: start point this close to the first stop = start right at the stop
  stopSpeed = 0.8,          -- m/s: counts as standing still
  leaveSpeed = 1.5,
  swapSpeed = 3.0,
  scenicPerKm = 10,          -- kr per planned km for a completed scenic tour (on top of the tourist fares)
  challengePerKm = 30,       -- kr per planned km for a completed challenge, × difficulty / 5
  fuelSampleS = 1.0,
  challengeNearKm = 500,
  nearbyKeepKm = 10,         -- km: real lines around you are kept while you are this close to one of their stops     -- Bus Challenge "Near me": roads within this distance of your position         -- how often the fuel gauge is read while driving (data only, no gameplay timer)           -- m/s: "Drive there yourself" — your car becomes the bus below this speed in the marker         -- m/s: moving off during the stop procedure
  leaveZoneM = 20,          -- m beyond the stop zone: drove away before opening the doors
  teleportTimeout = 120,    -- s: safety limit while BeamNG.Earth loads the start (not gameplay; challenges can be far away)
  maxTourStartDistance = 5000, -- m: "Teleport to start" off → must be this close to the tour's start town
  payPerStop = 45,          -- kr
  fare = 42,                -- kr per boarding passenger
  capacity = 70,             -- only used if the passengers module is missing (see passengers.lua)
  hardAccel = 3.2,          -- m/s^2: harsh braking/acceleration threshold
  uiHz = 5,
  uiStopsBefore = 2,        -- stops shown on the phone before / after the current one
  uiStopsAfter = 5,
}

local defaultSettings = {
  busModel = 'citybus',
  busConfig = '',            -- empty: the model's default config
  teleportToStart = true,    -- Bus Challenge only: false = spawn the bus where you are (City Bus / Bus Tour ask on start)
  flipSpawnHeading = false,  -- set true if the bus spawns facing backwards
  drawMarkers = true,
  doorProcedure = true,      -- City Bus / Bus Tour: stop → open doors (passengers off/on) → close doors at every stop
  doorBrake = true,          -- hold the parking brake while the passenger doors are open (released when they close)
  welcomeDone = false,
  seatPassengers = true,     -- show the passengers sitting in the bus (BeamNG 0.40+ seat system; real weight)
  busSign = true,            -- the bus's own destination sign shows the line (number + name) during a job (v1.10.3)
  keepBusLook = true,        -- the next job's bus keeps the paint, plates and parts you gave the last one (v1.10.4)
  stopSide = true,           -- a stop mapped on the other side of the road is moved to your side (v1.10.4)
  wayline = true,            -- WayLine installed (separate mod): send it the line, destination and stops (busQuest/wayline.lua)
  waylineBus = true,         -- WayLine installed: the normal city bus is WayLine's "City (WayLine)" config (signs fitted)
  vipCharter = false,        -- Bus Tour / Scenic as a VIP charter (unlocks at level 20 with 600+ reputation)
  tourBus = '',              -- optional tour bus id (vehicles.json "optional") for Bus Tour / Scenic; '' = the normal bus
  tourBusConfig = '',        -- its configuration key ('' = the entry's default / the vehicle's default)
  tourBusFolder = '',
  tourBusAll = false,        -- true: the chosen optional bus is used for every job (City Bus and Bus Challenge too)        -- the vehicle's folder name, if the player typed it (else found in BeamNG's vehicle list)
  passengerMode = 'classic', -- 'classic' (default passenger system) | 'ticketed' (realistic tickets, busQuest/tickets.lua)
  boardingSpeed = 'normal',  -- passenger AI boarding time: 'normal' (realistic), 'fast' (half), 'instant' (no waiting)       -- BusQuest welcome menu shown and closed once (new players see it on first start)
}

-- ---------------------------------------------------------------- state
local settings = {}
local stats = { jobs = 0, stops = 0, passengers = 0, earnings = 0, distanceKm = 0, bestRating = 0, challenges = 0 }

local job             -- active job table or nil
local lastSummary     -- last finished job summary for the UI
local earthMsg = 'Waiting for BeamNG.Earth…'
local uiTimer = 0
local apiHandles = {}
local teleportedFlag = false
local citySel = { cityId = nil, routeId = 'random' }   -- City Bus selection on the phone
local previewCache = { key = nil, preview = nil }
-- Bus Tour selection on the phone; the generated result is kept until the selection changes
local tourSel = { startId = nil, mode = 'direction', dir = 'S', destId = nil, roundTrip = false }
local tourResult           -- last tourRoutes.generate() result (with plan)
-- Bus Challenge selection; result kept until the selection changes
local challengeSel = { nearOnly = false, forceId = nil, type = 'any' }
local challengeResult, challengeKey
local tourResultKey

-- ---------------------------------------------------------------- helpers
local function api()
  -- BeamNG.Earth when its world is active; on any other map the map adapter (map's own coordinates)
  local MA = rawget(_G, 'busQuest_mapAdapter')
  if MA then return MA.get() end
  local a = rawget(_G, 'beamngEarth_api')
  if a and type(a.version) == 'function' and a.version() == 1 then return a end
  return nil
end

local function isEarth()
  local MA = rawget(_G, 'busQuest_mapAdapter')
  if MA then return MA.isEarth() end
  return true
end
local EARTH_ONLY = 'This uses real-world places (%s): load the BeamNG.Earth map. On this map, use City Bus › Local route.'

local function earthReady()
  local a = api()
  if not a then return nil, 'BeamNG.Earth API not found — update BeamNG.Earth and load the BeamNG.Earth level.' end
  if not a.inWorld() then return nil, a.isAdapter and 'Get in a vehicle first.' or 'Load the BeamNG.Earth level.' end
  if not a.ready() then return nil, 'BeamNG.Earth is loading the world…' end
  return a
end

local function hav(lat1, lon1, lat2, lon2)
  local r = 6371000
  local p1, p2 = math.rad(lat1), math.rad(lat2)
  local dp, dl = p2 - p1, math.rad(lon2 - lon1)
  local h = math.sin(dp / 2) ^ 2 + math.cos(p1) * math.cos(p2) * math.sin(dl / 2) ^ 2
  return 2 * r * math.asin(math.min(1, math.sqrt(h)))
end

local function toVec(a, b, c)
  if type(a) == 'number' then return vec3(a, b or 0, c or 0) end
  if a ~= nil then -- vec3 (cdata/userdata) or plain table
    local ok, x = pcall(function() return a.x end)
    if ok and x then return vec3(a.x, a.y, a.z or 0) end
    local ok2, x1 = pcall(function() return a[1] end)
    if ok2 and type(x1) == 'number' then return vec3(a[1], a[2], a[3] or 0) end
  end
  return nil
end

local function gamePos(a, lat, lon, h)
  local ok, x, y, z = pcall(a.toGame, lat, lon, h or 0)
  if not ok then return nil end
  return toVec(x, y, z)
end

-- Messages. With the "BusQuest Messages" UI app on screen (it reports in every few seconds) they show there, in
-- BusQuest's own style, once. Without it: BeamNG's normal message (and BeamNG.Earth's) as before, so nothing is missed.
local toastClock, toastSeen, toastId = 0, -1000, 0
local TOAST_KINDS = {
  { 'warn', { 'before departing', 'Stand still', 'still getting', 'not unlocked', 'not used', 'is full', 'Wait before',
    'already', 'failed', 'Could not', 'not on the way', 'complain', 'Finish or end', 'Unknown', 'too far', 'not found' } },
  { 'good', { 'complete', 'Achievement', 'Level ', 'Everyone is', 'resumed', 'Welcome', 'Back in your', 'career continues' } },
  { 'stop', { 'Stopped at', ' off, ', 'Doors open', 'Doors closed', 'passengers on board', 'get off at', 'waiting for a ticket' } },
  { 'route', { 'Line ', 'Drive to', 'Not in service', 'Challenge:', 'Skipped', 'Next:', ' of ' } },
}
local function toastKind(text)
  for _, k in ipairs(TOAST_KINDS) do
    for _, w in ipairs(k[2]) do if text:find(w, 1, true) then return k[1] end end
  end
  return 'info'
end
local function msg(text, secs, kind)
  text = tostring(text or '')
  if guihooks and toastClock - toastSeen < 6 then
    toastId = toastId + 1
    guihooks.trigger('BusQuestToast', { id = toastId, text = text, secs = secs or 5, kind = kind or toastKind(text) })
    return
  end
  -- once: BeamNG's own message (BeamNG.Earth's notify showed the same text a second time); Earth's only without it
  if ui_message then ui_message(text, secs or 5, 'busQuest', 'directions_bus') return end
  local a = api()
  if a and a.notify then pcall(a.notify, text, secs or 5) end
end

local function fmtTime(s)
  s = math.max(0, math.floor(s + 0.5))
  return string.format('%d:%02d', math.floor(s / 60), s % 60)
end

local function readJson(path)
  local ok, t = pcall(jsonReadFile, path)
  if ok and type(t) == 'table' then return t end
  return nil
end

local function saveStats() pcall(jsonWriteFile, STATS_FILE, stats, true) end
local function saveSettings() pcall(jsonWriteFile, SETTINGS_FILE, settings, true) end

local function playerVeh() return be:getPlayerVehicle(0) end

-- ---------------------------------------------------------------- trip state (stage 2)
-- The job below still drives the gameplay; tripState mirrors it so later stages
-- (modes, save, phone controls) read one shared state.
local function tripState() return rawget(_G, 'busQuest_tripState') end
local function distanceSel() return rawget(_G, 'busQuest_distance') end
local function cityRoutes() return rawget(_G, 'busQuest_cityRoutes') end
local function tourRoutes() return rawget(_G, 'busQuest_tourRoutes') end
local function challengeRoutes() return rawget(_G, 'busQuest_challengeRoutes') end
local function busControls() return rawget(_G, 'busQuest_busControls') end
local function passengersMod() return rawget(_G, 'busQuest_passengers') end
local function savedTripMod() return rawget(_G, 'busQuest_savedTrip') end
local function scoreMod() return rawget(_G, 'busQuest_tripScore') end
local function scenicMod() return rawget(_G, 'busQuest_scenicTours') end
local function achievementsMod() return rawget(_G, 'busQuest_achievements') end
local function locationMod() return rawget(_G, 'busQuest_location') end
local function startLocMod() return rawget(_G, 'busQuest_startLocations') end
local function localRoutesMod() return rawget(_G, 'busQuest_localRoutes') end
local function helperMod() return rawget(_G, 'busQuest_helper') end
local function skillMod() return rawget(_G, 'busQuest_driverSkill') end
local function tourBusMod() return rawget(_G, 'busQuest_tourBuses') end
local function careerMod() return rawget(_G, 'busQuest_career') end
local function seatsMod() return rawget(_G, 'busQuest_seats') end
local function waylineMod() return rawget(_G, 'busQuest_wayline') end
local function ticketsMod() return rawget(_G, 'busQuest_tickets') end
local pushTickets -- (ticket machine state event) defined further down
local ticketsShownActive = false
local unhookEarthGpsMessage -- (BusQuest Messages) defined further down
local clearWayline -- (WayLine) defined further down
local function sightsMod() return rawget(_G, 'busQuest_sightseeing') end
local function helperOn() local H = helperMod() return H and H.available() or false end
local welcomeAskHelper -- (welcome search) defined further down
local skillProbe       -- (driver skill) defined further down
local shownOnboard     -- (passengers shown on board) defined further down
local clearSeats       -- (passengers out of the seats) defined further down
local function urlNum(v) return string.format('%.5f', tonumber(v) or 0) end
local function urlText(t) return (tostring(t):gsub('[^%w%-_%.~]', function(c) return string.format('%%%02X', c:byte()) end)) end
local localSel = { plan = nil, err = nil, km = nil } -- generated local City Bus route (on request only)
local locTeleported = false -- set by BeamNG.Earth's 'teleported' event (if it fires); the position check works without it

-- Door brake: the vehicle's own parking-brake input (input.event in vehicle Lua, direct filter 2).
-- The player can still release it with their own key; the departure warning stays in any case.
local function setDoorBrake(on)
  if not job or not job.busId then return end
  if on and not settings.doorBrake then return end
  if not on and not job.brakeHeld then return end
  local veh = be and be:getObjectByID(job.busId)
  if not veh then return end
  veh:queueLuaCommand(("input.event('parkingbrake', %d, 2)"):format(on and 1 or 0))
  job.brakeHeld = on
end

-- capacity of a bus model + where it comes from ('yours' | 'bus file' | 'default')
local function capacityOf(model)
  local P = passengersMod()
  local cap, src = CFG.capacity, 'default'
  if P then cap, src = P.capacityFor(model) end
  if src == 'default' then -- an optional tour bus may know its own capacity (vehicles.json "optional")
    local TB = tourBusMod()
    local c = TB and TB.capacityFor(model)
    if c then return c, 'bus file' end
  end
  return cap, src
end

-- which bus a job in `mode` uses: the chosen optional tour bus for Bus Tour / Scenic when it is installed,
-- else the normal bus. Returns model, config, note (why the optional bus is not used)
local function jobBus(mode)
  local TB = tourBusMod()
  if TB and settings.tourBus ~= '' and (mode == 'tour' or mode == 'scenic' or settings.tourBusAll) then
    local model, cfgOrWhy = TB.resolve(settings.tourBus, mode, settings.tourBusConfig, settings.tourBusAll)
    if model then return model, cfgOrWhy, nil end
    return settings.busModel, settings.busConfig ~= '' and settings.busConfig or nil, cfgOrWhy
  end
  local cfg = settings.busConfig ~= '' and settings.busConfig or nil
  -- WayLine installed: the stock city bus with WayLine's signs ("City (WayLine)"), unless you set your own config
  local W = waylineMod()
  if not cfg and settings.busModel == 'citybus' and settings.waylineBus and W then
    local okW, wc = pcall(W.cityConfig)
    if okW and wc then cfg = wc end
  end
  return settings.busModel, cfg, nil
end

local PHASE_STATUS = { teleporting = 'preparing', spawning = 'preparing', orienting = 'preparing', swapping = 'preparing',
  driving = 'driving' }

local function syncTrip()
  local t = tripState()
  if not t or not job or not t.hasTrip() then return end
  t.setStatus(PHASE_STATUS[job.phase] or 'preparing')
  t.setCurrentStop(job.idx)
  for i, st in ipairs(job.stops) do if st.done then t.markStopDone(i) end end
  t.setCapacity(job.capacity or CFG.capacity)
  t.setPassengers(job.onboard)
  t.setDistanceKm(job.odometer / 1000)
end

local function clearTrip()
  local t = tripState()
  if t then t.clear() end
end

-- ---------------------------------------------------------------- loading
local function loadSettings()
  settings = {}
  for k, v in pairs(defaultSettings) do settings[k] = v end
  local s = readJson(SETTINGS_FILE)
  -- a saved value is only used if it has the same type as the default (damaged / old files stay harmless)
  if s then for k, v in pairs(s) do if defaultSettings[k] ~= nil and type(v) == type(defaultSettings[k]) then settings[k] = v end end end
  if settings.boardingSpeed ~= 'normal' and settings.boardingSpeed ~= 'fast' and settings.boardingSpeed ~= 'instant' then settings.boardingSpeed = 'normal' end
  -- career stats: numbers only (plus the damageTracked flag)
  local st = readJson(STATS_FILE)
  if st then
    for k, v in pairs(st) do
      if type(k) == 'string' and ((type(v) == 'number' and v == v and v >= 0) or (k == 'damageTracked' and type(v) == 'boolean')) then stats[k] = v end
    end
  end
end

local function hookEarth()
  local a = api()
  if not a or #apiHandles > 0 then return end
  local h = a.on('teleported', function() teleportedFlag = true locTeleported = true end)
  if h then table.insert(apiHandles, h) end
end

-- ---------------------------------------------------------------- passengers
-- busy stops come from the route data (cities.json "hubs", tour towns); nothing is hard-coded here
local function stopWeight() return 1 end

-- Realistic tickets: those whose ticket is for this stop get off; the ones who want to board only form a
-- queue. Nobody in the queue is on board (roster / onboard) until the driver has issued their ticket and they
-- have walked in (updateTicketBoarding). Returns off, 0, queue length.
local function servePassengersTicketed(stop, isLast)
  local P, TK = passengersMod(), ticketsMod()
  job.roster = job.roster or {}
  local removed, stay = TK.splitAlighting(job.roster, job.idx, isLast)
  job.roster = stay
  local off = #removed
  local queue = {}
  if not isLast then
    local after = job.onboard - off
    local free = math.max(0, job.capacity - after)
    local want = 0
    if P then
      local _, on = P.exchange({ onboard = after, capacity = job.capacity },
        { first = stop == job.stops[1], last = false, weight = stop.weight or stopWeight(stop.name), mode = job.mode })
      want = on
    else
      want = math.random(0, 5)
    end
    for _ = 1, math.min(want, free) do
      local base = P and P.makePassenger(job.mode) or { type = 'commuter', board = 1.5, alight = 0.9 }
      local px = TK.newPassenger(base, job.nextPid, job.stops, job.idx)
      if not px then break end
      job.nextPid = job.nextPid + 1
      queue[#queue + 1] = px
    end
  end
  job.lastLists = { removed = removed, added = {}, before = job.onboard, queue = queue, ticketed = true }
  job.onboard = job.onboard - off
  job.leftTotal = job.leftTotal + off
  job.lastExchange = { stop = stop.name, off = off, on = 0, waiting = #queue }
  return off, 0, #queue
end

-- Passengers leave / board at a stop (passengers.lua). Count stays within 0..capacity.
local function servePassengers(stop, isLast)
  if job.ticketed and ticketsMod() then return servePassengersTicketed(stop, isLast) end
  local P = passengersMod()
  local first = stop == job.stops[1]
  local off, on, now
  if P then
    off, on, now = P.exchange({ onboard = job.onboard, capacity = job.capacity },
      { first = first, last = isLast, weight = stop.weight or stopWeight(stop.name), mode = job.mode })
  else -- fallback: old v0.1 rule
    off = isLast and job.onboard or math.random(0, math.floor(job.onboard * 0.45))
    on = isLast and 0 or math.min(math.random(0, 5) * stopWeight(stop.name), job.capacity - (job.onboard - off))
    now = job.onboard - off + on
  end
  -- passenger AI: who gets off (random people on board) and who gets on (new people)
  job.roster = job.roster or {}
  while #job.roster > job.onboard do table.remove(job.roster) end -- keep the roster in step with the count
  while #job.roster < job.onboard do table.insert(job.roster, P and P.makePassenger(job.mode) or { type = 'commuter', board = 1.5, alight = 0.9 }) end
  local removed, added = {}, {}
  for _ = 1, off do
    if #job.roster == 0 then break end
    table.insert(removed, table.remove(job.roster, math.random(1, #job.roster)))
  end
  for _ = 1, on do
    local px = P and P.makePassenger(job.mode) or { type = 'commuter', board = 1.5, alight = 0.9 }
    table.insert(added, px)
    table.insert(job.roster, px)
  end
  job.lastLists = { removed = removed, added = added, before = job.onboard }
  job.onboard = now
  job.boardedTotal = job.boardedTotal + on
  job.leftTotal = job.leftTotal + off
  job.lastExchange = { stop = stop.name, off = off, on = on }
  return off, on
end

-- ---------------------------------------------------------------- timed boarding (passenger AI, v1.3.0)
-- While the doors are open, passengers get off through the rear door and on through the front door
-- at the same time, one after another, each taking their own time. The doors cannot be closed until
-- everyone is through. The counts/pay are already final; this is the time it takes.
local BOARD_MULT = { normal = 1, fast = 0.5, instant = 0 }

local function startBoarding()
  local lists = job.lastLists
  job.lastLists = nil
  local mult = BOARD_MULT[settings.boardingSpeed] or 1
  if lists and lists.ticketed then
    if (#lists.removed + #lists.queue) == 0 then return false end
    job.boarding = { ticketed = true, off = lists.removed, on = {}, iOff = 1, iOn = 1, tOff = 0, tOn = 0, mult = mult,
      start = lists.before, offDone = 0, onDone = 0, queue = lists.queue, qi = 1, request = nil, stopIdx = job.idx }
    if pushTickets then pushTickets() end
    return true
  end
  if not lists or mult == 0 or (#lists.removed + #lists.added) == 0 then return false end
  job.boarding = { off = lists.removed, on = lists.added, iOff = 1, iOn = 1, tOff = 0, tOn = 0, mult = mult,
    start = lists.before, offDone = 0, onDone = 0 }
  return true
end

local function boardingLeft(b)
  if b.ticketed then -- tickets: one after another; the time depends on the driver, so only walking time is known
    local left, eta = 0, 0
    for i = b.iOff, #b.off do left = left + 1 eta = eta + b.off[i].alight * b.mult end
    for i = b.iOn, #b.on do left = left + 1 eta = eta + b.on[i].board * b.mult end
    left = left + (b.request and 1 or 0) + math.max(0, #b.queue - b.qi + 1)
    return left, math.max(0, eta - b.tOff - b.tOn)
  end
  local left, eta, etaOff, etaOn = 0, 0, 0, 0
  for i = b.iOff, #b.off do left = left + 1 etaOff = etaOff + b.off[i].alight * b.mult end
  for i = b.iOn, #b.on do left = left + 1 etaOn = etaOn + b.on[i].board * b.mult end
  etaOff = math.max(0, etaOff - b.tOff)
  etaOn = math.max(0, etaOn - b.tOn)
  return left, math.max(etaOff, etaOn)
end

-- Realistic tickets, at the stop with the doors open, strictly one after another:
-- 1 those with a ticket for this stop get off (their own times), 2 the next passenger in the queue asks for a
-- ticket and waits for the driver (Ticket Machine app), 3 with a ticket they walk in (their own boarding time)
-- and only then count as on board, 4 the next one asks. The doors stay open until the queue is empty.
local function updateTicketBoarding(dt, b)
  while b.iOff <= #b.off do
    local need = b.off[b.iOff].alight * b.mult
    b.tOff = b.tOff + dt
    dt = 0
    if b.tOff < need then return end
    b.tOff = 0
    b.iOff, b.offDone = b.iOff + 1, b.offDone + 1
  end
  if b.iOn <= #b.on then
    local px = b.on[b.iOn]
    b.tOn = b.tOn + dt
    if b.tOn < px.board * b.mult then return end
    b.tOn = 0
    b.iOn, b.onDone = b.iOn + 1, b.onDone + 1
    table.insert(job.roster, px)
    job.onboard = job.onboard + 1
    job.boardedTotal = job.boardedTotal + 1
    if job.lastExchange then job.lastExchange.on = (job.lastExchange.on or 0) + 1 end
    pushTickets()
    return -- the next passenger comes forward on the next frame
  end
  if not b.request and b.qi <= #b.queue then
    if (b.start - b.offDone + b.onDone) >= job.capacity then
      local left = #b.queue - b.qi + 1
      job.tickets.leftBehind = job.tickets.leftBehind + left
      b.qi = #b.queue + 1
      msg(('The bus is full: %d passenger%s stay at the stop.'):format(left, left == 1 and '' or 's'), 4)
    else
      b.request = b.queue[b.qi]
      b.request.selected = b.request.destinationStopIndex
      b.qi = b.qi + 1
      pushTickets()
      return
    end
  end
  if b.request then return end -- waiting for the driver's ticket
  job.boarding = nil
  if job.proc and job.proc.step == 'boarding' then job.proc.step = 'boarded' end
  msg(job.idx == #job.stops and 'Everyone is off. Close the doors.' or 'Boarding complete. Close the doors.', 3)
  pushTickets()
end

local function updateBoarding(dt)
  local b = job and job.boarding
  if not b then return end
  if not job.doorsOpen then return end -- (closing is refused while boarding; this only guards odd states)
  if b.ticketed then return updateTicketBoarding(dt, b) end
  -- rear door: getting off
  if b.iOff <= #b.off then
    b.tOff = b.tOff + dt
    if b.tOff >= b.off[b.iOff].alight * b.mult then b.tOff = 0 b.iOff = b.iOff + 1 b.offDone = b.offDone + 1 end
  end
  -- front door: getting on (people wait until there is room: the count never goes above capacity)
  if b.iOn <= #b.on then
    local shown = b.start - b.offDone + b.onDone
    if shown < job.capacity then
      b.tOn = b.tOn + dt
      if b.tOn >= b.on[b.iOn].board * b.mult then b.tOn = 0 b.iOn = b.iOn + 1 b.onDone = b.onDone + 1 end
    end
  end
  if b.iOff > #b.off and b.iOn > #b.on then
    job.boarding = nil
    if job.proc and job.proc.step == 'boarding' then job.proc.step = 'boarded' end
    msg(job.idx == #job.stops and 'Everyone is off. Close the doors.' or 'Boarding complete. Close the doors.', 3)
  end
end

-- ---------------------------------------------------------------- job control
local function setGps(a, stop)
  if a and a.gpsSet and stop then pcall(a.gpsSet, stop.lat, stop.lon, stop.name) end
  -- turn-around heads-up (v1.10.8): checked once the bus is moving away from the stop it just left
  if job and stop and job.stops and job.stops[job.idx] == stop then
    local prev = job.stops[job.idx - 1]
    job.turnCheck = { idx = job.idx, t = 0, endOfLine = prev and prev.turnAfter or false }
  end
end

-- job from a City Bus plan (busQuest_cityRoutes.buildPlan)
local function buildJob(plan, mode)
  local stops, cum = {}, {}
  local total = 0
  for i, s in ipairs(plan.stops) do
    total = total + (s.legKm or 0)
    stops[i] = { name = s.name, lat = s.lat, lon = s.lon, headsign = s.headsign, done = false, pass = s.pass == true,
      weight = s.weight or 1, radius = tonumber(s.radius), kind = s.kind }
    cum[i] = total -- planned km from the start to this stop
  end
  return {
    mode = mode or 'city',
    stopRadius = plan.stopRadius or ((mode == 'tour' or mode == 'challenge' or mode == 'scenic') and CFG.tourStopRadius or CFG.stopRadius),
    mapId = (rawget(_G, 'busQuest_mapAdapter') and busQuest_mapAdapter.mapId()) or nil,
    challengeId = plan.challengeId,
    challengeInfo = plan.mode == 'challenge' and { difficulty = plan.difficulty, label = plan.label, country = plan.country } or nil,
    route = { id = plan.routeId, ref = plan.ref, color = plan.color, name = plan.routeName,
      destination = plan.destination.name },
    plan = { cityId = plan.cityId, cityName = plan.cityName, targetKm = plan.targetKm,
      distanceKm = plan.distanceKm, description = plan.description, endOfLine = plan.endOfLine,
      startName = plan.start.name, destName = plan.destination.name, destId = plan.destination.id },
    spawn = plan.spawn, -- where the bus appears (terminal / station / open area); nil = first stop
    stops = stops, cum = cum, idx = 1, phase = 'teleporting', phaseT = 0,
    elapsed = 0, onboard = 0, boardedTotal = 0, leftTotal = 0, earnings = 0, harsh = 0, doorWarnings = 0,
    lastExchange = nil, capacity = CFG.capacity, busModel = nil,
    proc = nil, -- bus stop procedure at the current stop: { step = 'stopped'|'boarded' }
    doorsOpen = false, -- passenger doors as far as the mod knows (phone buttons / "doors are open" fix)
    roster = {},       -- the individual passengers on board: { type, board, alight } (passengers.lua)
    boarding = nil,    -- timed boarding at the current stop (see updateBoarding)
    lastSpeed = 0, accelCooldown = 0, odometer = 0,
    lastLat = nil, lastLon = nil, busId = nil,
    skill = skillMod() and skillMod().newTrack(mode or 'city') or nil, -- driver skill telemetry (driverSkill.lua)
  }
end

local function selectedKm()
  local d = distanceSel()
  local sel = d and d.get('city')
  return sel and sel.km or 10
end

-- Shared start for every mode: build the job, the trip state and teleport (or spawn here).
-- how: 'drive' = keep your own vehicle and drive to the first stop (no teleport, no spawn)
--      'spawn' = teleport to the first stop and spawn the bus there
--      nil     = Bus Challenge: use the "Teleport to start" setting
local function startPlan(a, plan, mode, selectedDistance, how)
  -- career unlocks (career.lua): normal jobs are always open; longer / premium / VIP ones need experience
  local CR = careerMod()
  local vip = false
  if CR then
    local sightseeing = type(plan.routeId) == 'string' and plan.routeId:find('^sights:') ~= nil and not plan.listId
    if settings.vipCharter and (mode == 'tour' or mode == 'scenic') then
      if CR.unlocked('vip') then vip = true
      else msg('VIP charters are not unlocked yet: this one runs as a normal tour.', 5) end
    end
    local ok, why = CR.canStart({ mode = mode, km = plan.distanceKm, difficulty = plan.difficulty, vip = vip, sightseeing = sightseeing })
    if not ok then msg(why, 8) return false end
  end
  local own = how == 'drive' and playerVeh() or nil
  if how == 'drive' and not own then msg('Get in a vehicle first (or choose "Spawn bus at first stop").') return false end
  job = buildJob(plan, mode)
  job.teleport = (how == 'spawn') or (how == nil and settings.teleportToStart)
  job.ownVehicle = how == 'drive'
  job.vip = vip or nil
  job.selectedDistance = selectedDistance
  -- passenger system: chosen when the job starts (a change on the phone counts from the next job)
  if settings.passengerMode == 'ticketed' then
    local TK = ticketsMod()
    local okE, why = false, 'ticket module missing'
    if TK then okE, why = TK.eligible(mode, job.stops, settings.doorProcedure) end
    if okE then
      job.ticketed, job.nextPid = true, 1
      job.ticketToken = ('%d-%d'):format(os.time(), math.random(100000, 999999))
      job.tickets = { issued = 0, rejected = 0, wrong = 0, leftBehind = 0 }
    else
      msg(('Realistic tickets are not used for this job (%s). Passengers board as usual.'):format(why), 6)
    end
  end
  if job.ownVehicle then job.spawn = nil end -- you drive to the first stop yourself
  local wantModel, _, busNote = jobBus(mode)
  job.busModel = wantModel
  if busNote then msg(busNote .. (' — using %s. Choose your bus on the phone: Settings › Bus.'):format(tostring(wantModel)), 7) end
  if own then
    job.busId = own:getID()
    local B = busControls()
    job.busModel = B and B.modelOf(own) or job.busModel
  end
  job.capacity = capacityOf(job.busModel) -- checked again once the bus has spawned
  lastSummary = nil
  local t = tripState()
  if t then
    local ok, terr = t.newTrip({ mode = mode, routeId = plan.routeId, routeRef = plan.ref,
      routeName = plan.routeName, routeColor = plan.color,
      stops = job.stops, capacity = job.capacity, plannedKm = plan.distanceKm,
      selectedDistance = selectedDistance })
    if not ok then log('W', LOG, 'trip state: ' .. tostring(terr)) end
  end
  local first = job.spawn or job.stops[1]
  if job.ownVehicle then
    -- your own vehicle: not in service until the first stop, GPS shows the way
    job.phase, job.phaseT, job.idx = 'driving', 0, 1
    setGps(a, job.stops[1])
    local p = a.pose()
    job.lastSpeed = p and p.speed or 0
    local km = p and hav(p.lat, p.lon, first.lat, first.lon) / 1000 or 0
    msg(('Not in service — drive yourself to the first stop: %s (%.1f km straight line).'):format(first.name, km), 7)
  elseif job.teleport then
    teleportedFlag = false
    local ok, terr = a.teleport(first.lat, first.lon, first.name)
    if not ok then
      job = nil
      clearTrip()
      msg('Teleport failed: ' .. tostring(terr))
      return false
    end
  else
    job.phase = 'spawning'
  end
  log('I', LOG, ('%s job: %s, %d stops, %.1f km (target %s km), bus starts at %s'):format(
    mode, plan.routeName, plan.nStops, plan.distanceKm, tostring(plan.targetKm), first.name))
  return true
end

-- City Bus: start the selected (or given) line in the selected (or given) city.
function M.startCity(cityId, routeId, how)
  if job then msg('Finish or end your current job first.') return end
  if not isEarth() then msg(EARTH_ONLY:format('City Bus lines')) return end
  local a, why = earthReady()
  if not a then msg(why) return end
  local C = cityRoutes()
  if not C then msg('City routes are not loaded.') return end
  cityId = cityId or citySel.cityId or C.defaultCity()
  local city = cityId and C.getCity(cityId)
  if not city then msg('No bus lines are loaded here: start the BusQuest helper for the real lines around you, or use City Bus › Local route here.', 7) return end
  local route = C.pickRoute(cityId, routeId or citySel.routeId)
  if not route then msg('Unknown line: ' .. tostring(routeId)) return end

  how = how == 'drive' and 'drive' or 'spawn'
  local plan, err = C.buildPlan(cityId, route.id, selectedKm(), 1) -- always the line's first stop
  if not plan then msg(err or 'Could not build the route.') return end
  local d = distanceSel()
  startPlan(a, plan, 'city', d and d.get('city') or nil, how)
end

-- ---------------------------------------------------------------- Bus Challenge
local function challengeKm()
  local d = distanceSel()
  return d and d.get('challenge') or { km = 25, min = 1, max = 30, name = 'Short' }
end

local function chKey()
  local d = challengeKm()
  return table.concat({ tostring(challengeSel.nearOnly), tostring(challengeSel.forceId), challengeSel.type, d.km, d.min, d.max }, '|')
end

-- field: 'nearOnly' (true/false), 'pick' (route id), 'any' (back to random)
function M.challengeSelect(field, value)
  if field == 'nearOnly' then challengeSel.nearOnly = value == true or value == 'true'
  elseif field == 'pick' then challengeSel.forceId = value
  elseif field == 'any' then challengeSel.forceId = nil
  elseif field == 'type' then challengeSel.type = value or 'any' challengeSel.forceId = nil end
  challengeResult, challengeKey = nil, nil
end

-- another = true: pick a different route than the current one
function M.generateChallenge(another)
  local C = challengeRoutes()
  if not C then msg('Challenge routes are not loaded.') return end
  local d = challengeKm()
  local exclude = another and challengeResult and challengeResult.plan and challengeResult.plan.challengeId or nil
  if another then challengeSel.forceId = nil end
  local L = locationMod() and locationMod().get() or {}
  challengeResult = C.generate({ km = d.km, minKm = d.min, maxKm = d.max, exclude = exclude,
    id = challengeSel.forceId, nearOnly = challengeSel.nearOnly, type = challengeSel.type,
    lat = L.lat, lon = L.lon, nearKm = CFG.challengeNearKm })
  challengeKey = chKey()
end

function M.startChallenge()
  if job then msg('Finish or end your current job first.') return end
  if not isEarth() then msg(EARTH_ONLY:format('Bus Challenge')) return end
  local a, why = earthReady()
  if not a then msg(why) return end
  if not challengeResult or challengeKey ~= chKey() then M.generateChallenge() end
  if not challengeResult or not challengeResult.ok then msg(challengeResult and challengeResult.reason or 'Generate a challenge first.') return end
  local plan = challengeResult.plan
  if not settings.teleportToStart then
    local p = a.pose()
    if not p then msg('No position from BeamNG.Earth yet.') return end
    local dist = hav(p.lat, p.lon, plan.start.lat, plan.start.lon)
    if dist > CFG.maxTourStartDistance then
      msg(('You are %.0f km from %s. Turn on "Teleport to start" or drive there first.'):format(dist / 1000, plan.start.name))
      return
    end
  end
  startPlan(a, plan, 'challenge', challengeKm())
end

-- completion screen: "Generate another challenge"
function M.newChallenge()
  local last = lastSummary and lastSummary.challengeId
  lastSummary = nil
  local C = challengeRoutes()
  if not C then return end
  local d = challengeKm()
  challengeSel.forceId = nil
  local L = locationMod() and locationMod().get() or {}
  challengeResult = C.generate({ km = d.km, minKm = d.min, maxKm = d.max, exclude = last, nearOnly = challengeSel.nearOnly,
    type = challengeSel.type, lat = L.lat, lon = L.lon, nearKm = CFG.challengeNearKm })
  challengeKey = chKey()
end

-- ---------------------------------------------------------------- Bus Tour
local function tourKm()
  local d = distanceSel()
  return d and d.get('tour') or { km = 60, min = 31, max = 100, name = 'Medium' }
end

local function tourKey()
  local d = tourKm()
  return table.concat({ tostring(tourSel.startId), tourSel.mode, tostring(tourSel.dir), tostring(tourSel.destId),
    tostring(tourSel.roundTrip), d.km, d.min, d.max }, '|')
end

local function ensureTourStart()
  local T = tourRoutes()
  if T and (not tourSel.startId or not T.getNode(tourSel.startId)) then tourSel.startId = T.defaultStart() end
end

-- phone selection (Bus Tour). Any change throws away the generated route.
function M.tourSelect(field, value)
  if field == 'start' then
    tourSel.startId = value
    if tourSel.destId == value then tourSel.destId = nil end
    tourSel.roundTrip = false
  elseif field == 'mode' and (value == 'direction' or value == 'destination') then
    tourSel.mode = value
    tourSel.roundTrip = false
  elseif field == 'dir' then tourSel.dir, tourSel.mode = value, 'direction'
  elseif field == 'dest' then tourSel.destId, tourSel.mode, tourSel.roundTrip = value, 'destination', false
  elseif field == 'roundTrip' then tourSel.roundTrip = value == true or value == 'true'
  end
  tourResult, tourResultKey = nil, nil
end

function M.generateTour()
  local T = tourRoutes()
  if not T then msg('Tour routes are not loaded.') return end
  ensureTourStart()
  local d = tourKm()
  tourResult = T.generate({ start = tourSel.startId, mode = tourSel.mode, dir = tourSel.dir, dest = tourSel.destId,
    km = d.km, minKm = d.min, maxKm = d.max, roundTrip = tourSel.roundTrip })
  tourResultKey = tourKey()
end

-- Use one of the alternatives offered with the last generated tour.
function M.useTourAlternative(i)
  local alt = tourResult and tourResult.alternatives and tourResult.alternatives[tonumber(i)]
  if not alt then return end
  local p = alt.params
  tourSel.mode = p.mode or tourSel.mode
  if p.dir then tourSel.dir = p.dir end
  if p.dest then tourSel.destId = p.dest end
  tourSel.roundTrip = p.roundTrip == true
  M.generateTour()
end

function M.startTour(how)
  if job then msg('Finish or end your current job first.') return end
  if not isEarth() then msg(EARTH_ONLY:format('Bus Tour')) return end
  local a, why = earthReady()
  if not a then msg(why) return end
  if not tourResult or tourResultKey ~= tourKey() then M.generateTour() end
  if not tourResult or not tourResult.ok or not tourResult.plan then
    msg(tourResult and tourResult.reason or 'Generate a tour first.')
    return
  end
  local plan = tourResult.plan
  how = how == 'drive' and 'drive' or 'spawn'
  startPlan(a, plan, 'tour', tourKm(), how)
end

-- After a finished tour: plan the next one from where the bus is now.
function M.newTourFromHere()
  local from = lastSummary and lastSummary.mode == 'tour' and lastSummary.destId
  lastSummary = nil
  if from then M.tourSelect('start', from) end
end

-- kept for older phone versions / console use
function M.startJob(routeId) M.startCity(nil, routeId) end

-- phone selection (City Bus)
function M.selectCity(cityId)
  local C = cityRoutes()
  if C and C.getCity(cityId) and citySel.cityId ~= cityId then
    citySel.cityId, citySel.routeId = cityId, 'random'
  end
end

function M.selectLine(routeId) citySel.routeId = routeId or 'random' end

-- optional tour bus (tourBuses.lua)
function M.setTourBus(id)
  local TB = tourBusMod()
  if id == '' or id == nil or (TB and TB.entry(id)) then
    settings.tourBus = id or ''
    settings.tourBusConfig = ''
    if TB and id and id ~= '' then TB.setOverride(id, settings.tourBusFolder) end
    saveSettings()
  end
end
function M.setTourBusConfig(key) settings.tourBusConfig = type(key) == 'string' and key or '' saveSettings() end
function M.setTourBusFolder(text)
  settings.tourBusFolder = type(text) == 'string' and text or ''
  local TB = tourBusMod()
  if TB and settings.tourBus ~= '' then TB.setOverride(settings.tourBus, settings.tourBusFolder) TB.scan() end
  saveSettings()
end
function M.rescanTourBuses() local TB = tourBusMod() if TB then TB.scan() end end
-- "Show them anyway": pick the first bundled city when none is selected
function M.showRemoteCities()
  local C = cityRoutes()
  if C and (not citySel.cityId or not C.getCity(citySel.cityId)) then citySel.cityId, citySel.routeId = C.defaultCity(), 'random' end
end

function M.endJob()
  if not job then return end
  pcall(clearWayline)
  local a = api()
  if a and a.gpsClear then pcall(a.gpsClear) end
  local served = 0
  for i = 2, #job.stops do if job.stops[i].done then served = served + 1 end end
  setDoorBrake(false)
  clearSeats()
  -- a job given up earns no XP and no reputation, but its collisions still cost reputation (no escaping a crash)
  local abandoned
  local DS, CR = skillMod(), careerMod()
  if DS and CR and job.skill then
    pcall(DS.closeIncidents, job.skill)
    local okA, res = pcall(CR.abandon, { incidents = job.skill.incidents })
    if okA then abandoned = res for k, v in pairs(CR.statsFor()) do stats[k] = v end saveStats() end
  end
  lastSummary = { aborted = true, mode = job.mode, challengeId = job.challengeId, routeName = job.route.name,
    distanceKm = job.odometer / 1000, ref = job.route.ref, destination = job.route.destination,
    color = job.route.color, served = served, earnings = job.earnings,
    abandon = abandoned and { repCrash = abandoned.repCrash, crashes = abandoned.crashes, reputation = math.floor(abandoned.reputation + 0.5) } or nil }
  job = nil
  clearTrip()
  local S = savedTripMod()
  if S then S.delete() end -- "End route" gives the trip up; Return to Normal Driving keeps it
  msg('Job ended.')
  M.restoreCar() -- (defined further down)
end

function M.dismissSummary() lastSummary = nil end

function M.setSetting(key, value)
  if defaultSettings[key] == nil then return end
  if type(defaultSettings[key]) == 'boolean' then value = value == true or value == 'true' end
  if key == 'boardingSpeed' and value ~= 'normal' and value ~= 'fast' and value ~= 'instant' then return end
  if key == 'passengerMode' and value ~= 'classic' and value ~= 'ticketed' then return end
  if type(defaultSettings[key]) == 'string' and type(value) ~= 'string' then return end
  settings[key] = value
  if key == 'doorBrake' and not value then setDoorBrake(false) end
  saveSettings()
end

function M.resetStats()
  stats = { jobs = 0, stops = 0, passengers = 0, earnings = 0, distanceKm = 0, bestRating = 0, challenges = 0 }
  saveStats()
end

-- ---------------------------------------------------------------- spawning
-- The nearest point on a road wide enough for a bus (the game's road network, map.getMap(): nodes with a radius =
-- half the road width, linked to each other). The point is on the road's centre line between two nodes, so the bus
-- stands on the road and not on the pavement or in the bus-stop shelter beside it. dir = the road's direction there,
-- turned towards `toward` when given. nil when there is no such road within maxM. (v1.9.6)
local function busRoadSpot(pos, toward, maxM)
  local mp = rawget(_G, 'map')
  local okM, data = false, nil
  if mp and type(mp.getMap) == 'function' then okM, data = pcall(mp.getMap) end
  local nodes = okM and type(data) == 'table' and data.nodes or nil
  if type(nodes) ~= 'table' or not pos then return nil end
  maxM = maxM or 1500
  local box = maxM + 600 -- a segment can be close although both its ends are further away
  local minR = CFG.busRoadRadius
  local best, bestD = nil, maxM
  for _, n in pairs(nodes) do
    local r = tonumber(n.radius) or 0
    if n.pos and r >= minR and math.abs(n.pos.x - pos.x) < box and math.abs(n.pos.y - pos.y) < box then
      local linked = false
      for other, edge in pairs(type(n.links) == 'table' and n.links or {}) do
        local o = nodes[other]
        local ro = o and tonumber(o.radius) or 0
        if o and o.pos and ro >= minR then
          linked = true
          local ax, ay = n.pos.x, n.pos.y
          local bx, by = o.pos.x - ax, o.pos.y - ay
          local L2 = bx * bx + by * by
          if L2 > 0.25 then
            local t = math.max(0, math.min(1, ((pos.x - ax) * bx + (pos.y - ay) * by) / L2))
            local px, py = ax + bx * t, ay + by * t
            local d = math.sqrt((pos.x - px) ^ 2 + (pos.y - py) ^ 2)
            if d < bestD then
              bestD = d
              best = { pos = vec3(px, py, n.pos.z + (o.pos.z - n.pos.z) * t), dir = vec3(bx, by, 0):normalized(), d = d,
                radius = r + (ro - r) * t, oneWay = type(edge) == 'table' and edge.oneWay and true or false }
            end
          end
        end
      end
      if not linked then
        local d = math.sqrt((n.pos.x - pos.x) ^ 2 + (n.pos.y - pos.y) ^ 2)
        if d < bestD then bestD, best = d, { pos = vec3(n.pos.x, n.pos.y, n.pos.z), d = d, radius = r } end
      end
    end
  end
  if best and best.dir and toward then
    local tv = vec3(toward.x - best.pos.x, toward.y - best.pos.y, 0)
    if tv:length() > 1 and tv:dot(best.dir) < 0 then best.dir = -best.dir end
  end
  return best
end

-- Put the bus on the nearest bus-wide road (within maxM, default CFG.spawnRoadM) facing along the road towards the
-- next stop; without a road there, face the stop where it stands (as before 1.9.6). Starts the spawn damage grace.
local drivesLeft -- below (stops on your side of the road)
local function faceNextStop(a, veh, target, atPos, maxM)
  local nxt = target or (job and job.stops[2])
  if not veh then return end
  local pos = atPos or veh:getPosition()
  local tpos = nxt and gamePos(a, nxt.lat, nxt.lon, 0) or nil
  local okR, spot = pcall(busRoadSpot, pos, tpos, maxM or CFG.spawnRoadM)
  spot = okR and spot or nil
  local dir = spot and spot.dir
  if spot then
    pos = spot.pos + vec3(0, 0, 0.2) -- the road surface; a little higher so it settles onto it
    -- in your lane, not on the centre line (two-way roads): right of the way you face, left where traffic drives
    -- on the left (v1.10.9)
    if dir and not spot.oneWay then
      local off = math.min(math.max((spot.radius or 3) * 0.5, 1.2), 3.5)
      local sx, sy = dir.y, -dir.x
      if drivesLeft and drivesLeft() then sx, sy = -sx, -sy end
      pos = pos + vec3(sx * off, sy * off, 0)
    end
  end
  if not dir and tpos then
    local v = vec3(tpos.x - pos.x, tpos.y - pos.y, 0)
    if v:length() >= 1 then dir = v:normalized() end
  end
  if not dir then return end
  -- vehicles face local -Y, so point the back (+Y) away from the target
  local rot = quatFromDir(settings.flipSpawnHeading and dir or -dir, vec3(0, 0, 1))
  if spawn and spawn.safeTeleport then
    spawn.safeTeleport(veh, pos + vec3(0, 0, 0.3), rot)
  else
    veh:setPositionRotation(pos.x, pos.y, pos.z + 0.3, rot.x, rot.y, rot.z, rot.w)
  end
  if job then job.dmgGrace = CFG.spawnGraceS end
  return spot
end

-- ---------------------------------------------------------------- stops on your side of the road (v1.10.4)
-- Real stops come from OpenStreetMap / Entur. Some lines list the stops of both directions (older mapping), and some
-- stop points lie on the middle of the road, so the marker could be on the other side. When you get near a stop,
-- BusQuest finds the road it is on (BeamNG's road map), and if the stop is on the side you don't drive on for your
-- direction of travel, it is mirrored across the road; a stop in the middle of the road is moved to your side.
-- Countries that drive on the left: the stop belongs on the left there.
local LEFT_TRAFFIC = {}
for _, c in ipairs({ 'United Kingdom', 'UK', 'Ireland', 'Japan', 'Australia', 'New Zealand', 'India', 'South Africa',
  'Indonesia', 'Malaysia', 'Singapore', 'Thailand', 'Hong Kong', 'Macau', 'Pakistan', 'Bangladesh', 'Sri Lanka', 'Nepal',
  'Kenya', 'Uganda', 'Tanzania', 'Zambia', 'Zimbabwe', 'Botswana', 'Namibia', 'Mozambique', 'Malawi', 'Lesotho',
  'Eswatini', 'Mauritius', 'Cyprus', 'Malta', 'Jamaica', 'Trinidad and Tobago', 'Barbados', 'Bahamas', 'Guyana',
  'Suriname', 'Fiji', 'Papua New Guinea', 'Brunei', 'Bhutan', 'Timor-Leste', 'Isle of Man', 'Jersey', 'Guernsey' }) do
  LEFT_TRAFFIC[c:lower()] = true
end
drivesLeft = function()
  local L = locationMod and locationMod()
  local ok, loc = pcall(function() return L and L.get() end)
  local c = ok and type(loc) == 'table' and loc.country
  return type(c) == 'string' and LEFT_TRAFFIC[c:lower()] or false
end
M._drivesLeft = drivesLeft

local function fixStopSide(a, i)
  local st = job and job.stops[i]
  if not st or st.sideChecked then return end
  st.sideChecked = true
  local pos = gamePos(a, st.lat, st.lon, 0)
  if not pos then return end
  local prev, nxt = job.stops[i - 1], job.stops[i + 1]
  local pp = prev and gamePos(a, prev.lat, prev.lon, 0)
  local np = nxt and gamePos(a, nxt.lat, nxt.lon, 0)
  local travel = (pp and np and (np - pp)) or (np and (np - pos)) or (pp and (pos - pp))
  if not travel then return end
  travel = vec3(travel.x, travel.y, 0)
  if travel:length() < 5 then return end
  travel = travel:normalized()
  local spot = busRoadSpot(pos, pos + travel * 60, 30)
  if not spot or not spot.dir or spot.oneWay then return end -- a one-way carriageway: leave it as mapped
  local dir = spot.dir
  local lx, ly = pos.x - spot.pos.x, pos.y - spot.pos.y
  local left = dir.x * ly - dir.y * lx > 0          -- the stop is left of your direction of travel
  local wantLeft = drivesLeft()
  local newX, newY
  if spot.d < 1.5 then -- in the middle of the road: to your side, about half the road's width out
    local off = math.min(math.max((spot.radius or 3) * 0.6, 2), 4)
    local sx, sy = dir.y, -dir.x                     -- right of travel
    if wantLeft then sx, sy = -sx, -sy end
    newX, newY = spot.pos.x + sx * off, spot.pos.y + sy * off
  elseif left ~= wantLeft and spot.d <= 25 then
    newX, newY = spot.pos.x - lx, spot.pos.y - ly
  else
    return
  end
  -- back to lat/lon: the local map scale from two nearby points
  local e = 1e-4
  local pa, pb = gamePos(a, st.lat + e, st.lon, 0), gamePos(a, st.lat, st.lon + e, 0)
  if not pa or not pb then return end
  local ax, ay, bx, by = pa.x - pos.x, pa.y - pos.y, pb.x - pos.x, pb.y - pos.y
  local det = ax * by - ay * bx
  if math.abs(det) < 1e-9 then return end
  local dx, dy = newX - pos.x, newY - pos.y
  local u = (dx * by - dy * bx) / det
  local v = (ax * dy - ay * dx) / det
  st.lat, st.lon = st.lat + u * e, st.lon + v * e
  st.sideMoved = true
end
M._fixStopSide = function(i) local a = api() return fixStopSide(a, i) end -- tests

-- the stop the bus should face when a job starts (or resumes)
local function startTarget()
  if job.resumed then return job.stops[job.idx] end
  local sp = job.spawn
  if sp and job.teleport and hav(sp.lat, sp.lon, job.stops[1].lat, job.stops[1].lon) > CFG.sameSpotM then return job.stops[1] end
  return job.stops[2] or job.stops[1]
end

-- job started where you are: nudge the bus onto the road beside it, keeping the way it faces
local function settleInPlace(a, veh)
  if not veh then return end
  local okF, fwd = pcall(function() return veh:getDirectionVector() end)
  local pos = veh:getPosition()
  local toward = okF and fwd and (pos + vec3(fwd.x, fwd.y, 0) * 50) or nil
  local okR, spot = pcall(busRoadSpot, pos, toward, CFG.inPlaceRoadM)
  job.dmgGrace = CFG.spawnGraceS
  if not okR or not spot or spot.d < 1.5 then return end -- already on the road
  local dir = spot.dir or (okF and fwd and vec3(fwd.x, fwd.y, 0):normalized())
  if not dir then return end
  local rot = quatFromDir(settings.flipSpawnHeading and dir or -dir, vec3(0, 0, 1))
  local p = spot.pos + vec3(0, 0, 0.5)
  if spawn and spawn.safeTeleport then spawn.safeTeleport(veh, p, rot) else veh:setPositionRotation(p.x, p.y, p.z, rot.x, rot.y, rot.z, rot.w) end
end

-- ---------------------------------------------------------------- the bus keeps its look between jobs (v1.10.4)
-- When a job ends, the bus's current configuration (parts, tuning and paints: BeamNG's
-- core_vehicle_manager.getVehicleData(id).config, the same table a .pc file holds) is kept in the settings, for the
-- same bus model and chosen configuration. The next bus BusQuest spawns of that kind is spawned from it.
local LOOK_FILE = '/settings/busQuest/busLook.json'
local busLook -- false = none saved; nil = not read yet
local function getLook()
  if busLook == nil then
    local t = readJson(LOOK_FILE)
    busLook = type(t) == 'table' and type(t.config) == 'table' and t or false
  end
  return busLook or nil
end
local function setLook(t)
  busLook = t or false
  pcall(jsonWriteFile, LOOK_FILE, t or { cleared = true }, true) -- an empty record reads as "none saved"
end
local function lookBase(cfg) return type(cfg) == 'string' and cfg or '' end
local function captureBusLook()
  if not settings.keepBusLook or not job or not job.lookOurs or not job.busId then return false end
  local VM = rawget(_G, 'core_vehicle_manager')
  if not VM or type(VM.getVehicleData) ~= 'function' then return false end
  local okV, veh = pcall(function() return be:getObjectByID(job.busId) end)
  if not okV or not veh then return false end
  local okD, vd = pcall(VM.getVehicleData, job.busId)
  if not okD or type(vd) ~= 'table' or type(vd.config) ~= 'table' or type(vd.config.parts) ~= 'table' then return false end
  local B = busControls()
  local model = (B and B.modelOf(veh)) or job.busModel
  local wantModel, wantCfg = jobBus(job.mode)
  if model ~= wantModel then return false end
  local okC, cfg = pcall(deepcopy, vd.config)
  if not okC or type(cfg) ~= 'table' then return false end
  local look = { model = model, base = lookBase(wantCfg), config = cfg }
  local V = rawget(_G, 'core_vehicles')
  if V and type(V.getVehicleLicenseText) == 'function' then
    local okP, plate = pcall(V.getVehicleLicenseText, veh)
    if okP and type(plate) == 'string' and plate ~= '' then look.plate = plate end
  end
  setLook(look)
  return true
end
-- the kept look for this model + chosen configuration, as spawn options (or nil)
local function busLookFor(model, cfg)
  local L = getLook()
  if not settings.keepBusLook or type(L) ~= 'table' or L.model ~= model or L.base ~= lookBase(cfg) or type(L.config) ~= 'table' then return nil end
  local okC, c = pcall(deepcopy, L.config)
  if not okC or type(c) ~= 'table' or type(c.parts) ~= 'table' then return nil end
  local S = seatsMod()
  if S and settings.seatPassengers and model == 'citybus' and type(S.CITYBUS_SEATS) == 'table' then
    for _, id in ipairs(S.CITYBUS_SEATS) do
      if c.parts['seat_occupant_' .. id] == nil or c.parts['seat_occupant_' .. id] == '' then c.parts['seat_occupant_' .. id] = 'occupant_generic' end
    end
  end
  return c, L.plate
end
function M.forgetBusLook() setLook(nil) msg('The saved bus look is cleared: the next bus is the normal one.', 4) end
M._captureBusLook, M._busLookFor = captureBusLook, busLookFor -- tests

local function spawnBus(model, config)
  model = model or settings.busModel
  local opts = {}
  if config then opts.config = config
  elseif model == settings.busModel and settings.busConfig and settings.busConfig ~= '' then opts.config = settings.busConfig end
  -- stock city bus: a seat in every passenger place, so the passengers can be shown sitting (seats.lua)
  local S = seatsMod()
  if S and settings.seatPassengers and model == 'citybus' then
    local okC, full = pcall(S.citybusConfig, type(opts.config) == 'string' and opts.config or '')
    if okC and full then opts.config = full end
  end
  local lookCfg, plate = busLookFor(model, config)
  if lookCfg then opts.config = lookCfg if plate then opts.licenseText = plate end end
  local cur = playerVeh()
  local veh
  if cur then
    veh = core_vehicles.replaceVehicle(model, opts)
  else
    veh = core_vehicles.spawnNewVehicle(model, opts)
  end
  veh = veh or playerVeh()
  if veh and S then pcall(S.watchSeat, veh:getID()) end
  return veh
end

-- ---------------------------------------------------------------- your car ↔ bus ("Drive there yourself")
-- At the stop your own vehicle is stored (hidden with setActive(0), not deleted) and the bus is
-- spawned in its place. Return to Normal Driving puts your vehicle back where the bus is and
-- removes the bus. Not kept across a game restart (BeamNG does not keep spawned vehicles).
local storedCar -- { id, model, stop }

local function headingRot(veh)
  local ok, fwd = pcall(function() return veh:getDirectionVector() end)
  local okU, up = pcall(function() return veh:getDirectionVectorUp() end)
  if not ok or not fwd then return nil end
  up = (okU and up) or vec3(0, 0, 1)
  return quatFromDir(settings.flipSpawnHeading and fwd or -fwd, up)
end

local function place(veh, pos, rot)
  if spawn and spawn.safeTeleport and rot then spawn.safeTeleport(veh, pos + vec3(0, 0, 0.3), rot)
  elseif rot then veh:setPositionRotation(pos.x, pos.y, pos.z + 0.3, rot.x, rot.y, rot.z, rot.w) end
end

local function swapToBus(a)
  local car = playerVeh()
  if not car then return false end
  local pos = car:getPosition()
  local okR, spot = pcall(busRoadSpot, pos, nil, CFG.spawnRoadM)
  if okR and spot then pos = spot.pos + vec3(0, 0, 0.5) end -- on the road, not where the car was parked by the shelter
  local opts = { pos = pos, autoEnterVehicle = true }
  local wantModel, wantCfg = jobBus(job.mode)
  if wantCfg then opts.config = wantCfg end
  local SE = seatsMod()
  if SE and settings.seatPassengers and wantModel == 'citybus' then
    local okC, full = pcall(SE.citybusConfig, wantCfg or settings.busConfig or '')
    if okC and full then opts.config = full end
  end
  local lookCfg, plate = busLookFor(wantModel, wantCfg)
  if lookCfg then opts.config = lookCfg if plate then opts.licenseText = plate end end
  local B = busControls()
  storedCar = { id = car:getID(), model = B and B.modelOf(car) or '?', stop = job.stops[job.idx].name }
  local hid = pcall(function() car:setActive(0) end) -- store: hidden, no collisions
  local ok, bus = pcall(core_vehicles.spawnNewVehicle, wantModel, opts)
  if not ok or not bus then
    if hid then pcall(function() car:setActive(1) end) end
    storedCar = nil
    msg('Could not spawn the bus (' .. tostring(wantModel) .. '). Carry on with your vehicle.', 5)
    job.swapFailed = true
    return false
  end
  job.busId = bus:getID()
  job.lookOurs = true
  if SE then pcall(SE.watchSeat, job.busId) end
  job.ownVehicle = false
  job.busModel = (B and B.modelOf(bus)) or wantModel
  job.capacity = math.max(capacityOf(job.busModel), job.onboard)
  job.swapPos = pos
  job.phase, job.phaseT = 'swapping', 0
  msg(('Your %s is stored. Here is your bus at %s.'):format(storedCar.model, storedCar.stop), 5)
  return true
end

-- Put your stored vehicle back where the bus is (or where it was stored) and remove the mod's bus.
local function restoreCar()
  if not storedCar then return false end
  local car = be:getObjectByID(storedCar.id)
  if not car then storedCar = nil return false end
  local bus = playerVeh()
  local isBus = bus and bus:getID() ~= storedCar.id
  local pos, rot = nil, nil
  if isBus then pos, rot = bus:getPosition(), headingRot(bus) end
  pcall(function() car:setActive(1) end)
  if isBus then
    pcall(function() bus:delete() end)
    if pos then place(car, pos, rot) end
  end
  pcall(function() be:enterVehicle(0, car) end)
  msg(('Back in your %s.'):format(storedCar.model), 4)
  storedCar = nil
  return true
end
function M.restoreCar() restoreCar() end

-- ---------------------------------------------------------------- per-frame job logic
local function servedCount()
  local n = 0
  for i = 2, #job.stops do if job.stops[i].done then n = n + 1 end end
  return n
end

-- ---------------------------------------------------------------- bus stop procedure
-- 1 stop in the zone → 2 open the passenger doors (passengers get off and on at once) →
-- 3 close the doors → 4 drive on. Driven only by the phone buttons; no timers.
-- If the doors are already open when the bus stops, passengers change straight away.
local PROC_NEXT = { stopped = 'open', boarding = 'wait', boarded = 'close' }
local STEP_LABEL = { open = 'Open doors', close = 'Close doors' }
local DEPART_MSG = 'Close the passenger doors before departing.'

-- (a ticketed job keeps the door procedure until it ends: tickets are issued while the doors are open)
local function usesProcedure() return job and (settings.doorProcedure or job.ticketed) and job.mode ~= 'challenge' end

-- Stop is served as soon as the bus stands still in the stop zone (no waiting time) when the
-- door procedure is off; with the procedure the passengers change when the doors open (see busStep).
local function stopServed(a, stop, isLast)
  if job.mode == 'challenge' then -- passengers only board at the start and leave at the finish
    if isLast then
      local off = servePassengers(stop, true)
      msg(('%d passengers get off at %s.'):format(off, stop.name), 4)
    end
    stop.done = true
    if not isLast then
      msg(('%s — %d of %d'):format(stop.pass and 'Checkpoint passed' or stop.name, servedCount(), #job.stops - 1), 3)
    end
    return
  end
  if job.mode == 'scenic' and stop.pass then -- viewpoint / sight: drive through, no passenger change
    stop.done = true
    msg(('%s: %s — %d of %d'):format(stop.kind and 'Sight' or 'Viewpoint', stop.name, servedCount(), #job.stops - 1), 4)
    return 0, 0
  end
  local off, on, waiting = servePassengers(stop, isLast)
  local pay = CFG.payPerStop + on * CFG.fare -- (tickets: on = 0 here, each fare is added when its ticket is issued)
  job.earnings = job.earnings + pay
  if not usesProcedure() then stop.done = true end
  if job.ticketed then
    msg(('%s — %d off, %d waiting for a ticket  (+%d kr)'):format(stop.name, off, waiting or 0, pay), 4)
  else
    msg(('%s — %d off, %d on  (+%d kr)'):format(stop.name, off, on, pay), 4)
  end
  return off, on
end

-- Doors opened at the stop: passengers change (counts + pay now), then the timed boarding runs.
local function servedAtDoors(a, stop)
  if job.skill then job.skill.doorServed = job.skill.doorServed + 1 end
  local off, on = stopServed(a, stop, job.idx == #job.stops)
  job.proc.off, job.proc.on = off, on
  job.proc.step = startBoarding() and 'boarding' or 'boarded'
end

-- passengers shown sitting in the bus (seats.lua): follows the count on board, one by one during boarding
local seatT = 0
local function syncSeats(dt, force)
  local S = seatsMod()
  if not S or not job or not job.busId then return end
  seatT = seatT + (dt or 0)
  local n = settings.seatPassengers and shownOnboard() or 0
  if not force and n == job.seatN and seatT < 5 then return end -- (again every 5 s: a reset bus forgets its people)
  if not force and seatT < 0.3 then return end
  seatT = 0
  local ok, res = pcall(S.sync, job.busId, n, job.route and job.route.id or 'bus')
  job.seatN = n
  job.seated = ok and res or false
end
clearSeats = function()
  local S = seatsMod()
  if S and job and job.busId and (job.seatN or 0) > 0 then pcall(S.sync, job.busId, 0, job.route and job.route.id or 'bus') end
end

local function finishJob(a)
  if not job or job.finished then return end -- pay exactly once
  job.finished = true
  pcall(clearWayline)
  setDoorBrake(false)
  -- extra pay for completing (base pay is never reduced)
  if job.mode == 'scenic' then
    job.earnings = job.earnings + math.floor((job.plan.distanceKm or 0) * CFG.scenicPerKm + 0.5)
  elseif job.mode == 'challenge' then
    local diff = job.challengeInfo and tonumber(job.challengeInfo.difficulty) or 5
    job.earnings = job.earnings + math.floor((job.plan.distanceKm or 0) * CFG.challengePerKm * diff / 5 + 0.5)
  end
  local basePay = job.earnings

  -- trip score (tripScore.lua); damage only if the game reported it for this bus
  local SC = scoreMod()
  local sc = SC and SC.score({ harsh = job.harsh, doorWarnings = job.doorWarnings,
    damage = job.damageKnown and job.damage or nil }) or nil
  local fuel = SC and SC.fuel(job.fuelKnown and { startL = job.fuelStartL, endL = job.fuelLastL, startKm = job.fuelStartKm,
    endKm = job.odometer / 1000, refilled = job.fuelRefilled } or nil) or nil
  local bonus = SC and SC.bonuses(basePay, sc, fuel) or { rating = 0, fuel = 0, total = 0 }
  job.earnings = basePay + bonus.total
  local rating = sc and sc.stars or 3

  -- Driver Skill Rating (driverSkill.lua): judged from what was recorded on this job
  local DS, skill = skillMod(), nil
  if DS and job.skill then
    local nonPass = 0
    for _, st in ipairs(job.stops) do if not st.pass then nonPass = nonPass + 1 end end
    local okE, ev = pcall(DS.evaluate, job.skill, { doorWarnings = job.doorWarnings, skipped = job.skipped or 0,
      plannedKm = job.plan.distanceKm, procedureOn = usesProcedure() and true or false,
      requiredStops = job.mode == 'challenge' and 0 or nonPass, doorServed = job.skill.doorServed, completed = true,
      passengers = job.boardedTotal })
    if okE and ev then
      local okA, change = pcall(DS.applyJob, ev)
      skill = { ev = ev, change = okA and change or nil }
      -- Driver Level / Rank / Reputation (career.lua)
      local CR = careerMod()
      if CR then
        local served = nonPass -- a job only completes after every required stop (sights that were skipped are not required)
        local okC, res = pcall(CR.award, ev, { mode = job.mode, routeId = job.route.id, plannedKm = job.plan.distanceKm,
          passengers = job.boardedTotal, requiredStops = job.mode == 'challenge' and 0 or nonPass, servedStops = served,
          difficulty = job.challengeInfo and job.challengeInfo.difficulty, vip = job.vip })
        if okC then skill.career = res else log('E', LOG, 'career: ' .. tostring(res)) end
        for k, v in pairs(CR.statsFor()) do stats[k] = v end
      end
      if ev.scores.smooth >= 90 then stats.skillSmoothExcellent = (stats.skillSmoothExcellent or 0) + 1 end
      if ev.scores.punctuality and ev.scores.punctuality >= 90 then stats.skillOnTimeJobs = (stats.skillOnTimeJobs or 0) + 1 end
      if ev.collisionFree then stats.skillNoCollisionJobs = (stats.skillNoCollisionJobs or 0) + 1 end
      for k, v in pairs(DS.statsFor()) do stats[k] = v end
    else
      log('E', LOG, 'driver skill: ' .. tostring(ev))
    end
  end

  if job.mode == 'challenge' then stats.challenges = (stats.challenges or 0) + 1 else stats.jobs = stats.jobs + 1 end
  if job.mode == 'scenic' then stats.scenicTours = (stats.scenicTours or 0) + 1 end
  if sc and sc.label == 'Excellent' then stats.excellentJobs = (stats.excellentJobs or 0) + 1 end
  if sc and sc.damageKnown then
    stats.damageTracked = true
    if not sc.crash then stats.safeJobs = (stats.safeJobs or 0) + 1 end
  end
  stats.stops = stats.stops + (job.mode == 'challenge' and 0 or (job.mode == 'scenic' and 1 or (#job.stops - 1)))
  stats.passengers = stats.passengers + job.boardedTotal
  stats.earnings = stats.earnings + job.earnings
  stats.distanceKm = stats.distanceKm + job.odometer / 1000
  stats.bestRating = math.max(stats.bestRating or 0, rating)
  saveStats()

  -- achievements: recorded first, then paid once
  local unlockedNow = {}
  local A = achievementsMod()
  if A then
    for _, n in ipairs(A.check(stats)) do
      stats.earnings = stats.earnings + n.reward
      stats.achievementMoney = (stats.achievementMoney or 0) + n.reward
      table.insert(unlockedNow, n)
      msg(('🏆 Achievement unlocked: %s (+%d kr)'):format(n.name, n.reward), 6)
    end
    if #unlockedNow > 0 then saveStats() end
  end

  lastSummary = {
    aborted = false, mode = job.mode, ref = job.route.ref, destination = job.route.destination, color = job.route.color,
    routeName = job.route.name, startName = job.plan.startName, destId = job.plan.destId, challengeId = job.challengeId,
    difficulty = job.challengeInfo and job.challengeInfo.difficulty, difficultyLabel = job.challengeInfo and job.challengeInfo.label,
    country = job.challengeInfo and job.challengeInfo.country,
    served = #job.stops - 1, earnings = job.earnings, tickets = job.tickets,
    time = fmtTime(job.elapsed), rating = rating,
    passengers = job.boardedTotal, left = job.leftTotal, capacity = job.capacity, harsh = job.harsh, doorWarnings = job.doorWarnings,
    distanceKm = job.odometer / 1000, plannedKm = job.plan.distanceKm,
    report = {
      basePay = basePay, ratingBonus = bonus.rating, fuelBonus = bonus.fuel, total = job.earnings,
      score = sc and sc.score or nil, label = sc and sc.label or nil, penalties = sc and sc.penalties or {},
      damageKnown = sc and sc.damageKnown or false, damage = job.damageKnown and math.floor(job.damage + 0.5) or nil,
      crash = sc and sc.crash or false,
      fuel = fuel and fuel.ok and { usedL = math.floor(fuel.usedL * 10 + 0.5) / 10, l100 = math.floor(fuel.l100 * 10 + 0.5) / 10 } or nil,
      fuelReason = fuel and not fuel.ok and fuel.reason or nil,
      delivered = job.leftTotal, completion = 100, achievements = unlockedNow,
    },
    skill = skill and {
      overall = skill.ev.overall, rank = skill.ev.rank, scores = skill.ev.scores, satisfaction = skill.ev.satisfaction,
      good = skill.ev.good, bad = skill.ev.bad, notes = skill.ev.notes, km = skill.ev.km,
      profileBefore = skill.change and skill.change.before, profileAfter = skill.change and skill.change.after,
      delta = skill.change and skill.change.delta, profileRank = skill.change and skill.change.rankAfter,
      first = skill.change and skill.change.first or false, label = skill.ev.label, incidents = skill.ev.incidents,
      career = skill.career, vip = job.vip or false,
    } or nil,
  }
  local cr = skill and skill.career
  if cr and cr.levelUp then msg(('⭐ Level %d%s!'):format(cr.after.level, cr.rankUp and (' — new rank: ' .. cr.after.rank) or ''), 6) end
  if a and a.gpsClear then pcall(a.gpsClear) end
  if job.mode == 'scenic' then
    msg(('Scenic tour complete: %s! %d kr — %s'):format(job.route.name, job.earnings, sc and sc.label or ''), 8)
  elseif job.mode == 'challenge' then
    msg(('Challenge complete: %s! %.1f km driven — %.1f★'):format(job.route.name, job.odometer / 1000, rating), 8)
  else
    msg((job.mode == 'tour' and 'Tour complete — welcome to %s! %d kr — %.1f★' or 'Route complete! %s%d kr — %.1f★'):format(
      job.mode == 'tour' and job.route.destination or '', job.earnings, rating), 8)
  end
  syncTrip()
  local t = tripState()
  if t then t.setStatus('finished') end
  clearSeats()
  job = nil
  local S = savedTripMod()
  if S then S.delete() end -- the trip is complete: nothing left to resume
end

-- reliable posted speed limit (BeamNG.Earth speedLimit(): only the map's own value, never a road-class default)
-- and the distance off the GPS route (gps().off), read twice a second
local skillLimit, skillGpsOff, skillProbeT = nil, nil, 0
skillProbe = function(a, dt)
  skillProbeT = skillProbeT - (dt or 0)
  if skillProbeT > 0 then return end
  skillProbeT = 0.5
  skillLimit, skillGpsOff = nil, nil
  if type(a.speedLimit) == 'function' then
    local ok, l = pcall(a.speedLimit)
    if ok and type(l) == 'table' and l.mapped == true and tonumber(l.ms) then skillLimit = tonumber(l.ms) end
  end
  if type(a.gps) == 'function' then
    local ok, g = pcall(a.gps)
    if ok and type(g) == 'table' and tonumber(g.off) then skillGpsOff = tonumber(g.off) end
  end
end

local function updateJob(dt, a)
  job.phaseT = job.phaseT + dt

  -- setup phases: short technical waits while BeamNG.Earth loads and the bus spawns
  if job.phase == 'teleporting' then
    local p = a.pose()
    local first = job.spawn or job.stops[1]
    local near = p and hav(p.lat, p.lon, first.lat, first.lon) < 250
    if (teleportedFlag or near) and a.ready() and job.phaseT > 1.5 then
      job.phase, job.phaseT = 'spawning', 0
    elseif job.phaseT > CFG.teleportTimeout then
      msg('BeamNG.Earth did not finish loading the start stop. Job cancelled.')
      job = nil
      clearTrip()
    end
    return
  end

  if job.phase == 'spawning' then
    if job.phaseT < 0.5 then return end
    if job.teleport and not job.preSnapped then
      -- the bus replaces your vehicle where it stands: first move that onto the road (away from the stop shelter).
      -- Just after a teleport BeamNG's road map can still be loading: try again for up to 2 s (v1.10.9)
      local cur = playerVeh()
      local okF, spot = false, nil
      if cur then okF, spot = pcall(faceNextStop, a, cur, startTarget()) end
      job.snapTries = (job.snapTries or 0) + 1
      if (okF and spot) or not cur or job.snapTries >= 5 or not (rawget(_G, 'map') and map.getMap) then -- no road map at all: nothing to wait for
        job.preSnapped = true
        job.phaseT = 0.2
      else
        job.phaseT = 0 -- 0.5 s until the next try
      end
      return
    end
    local wantModel, wantCfg = jobBus(job.mode)
    local okS, veh = pcall(spawnBus, wantModel, wantCfg)
    if (not okS or not veh) and wantModel ~= settings.busModel then -- the optional bus would not spawn: use the normal bus
      msg(('Could not spawn %s: using %s instead.'):format(tostring(wantModel), tostring(settings.busModel)), 6)
      okS, veh = pcall(spawnBus, settings.busModel, nil)
    end
    if not okS or not veh then msg('Could not spawn the bus (' .. tostring(wantModel) .. ').') job = nil clearTrip() return end
    job.busId = veh:getID()
    job.lookOurs = true
    job.phase, job.phaseT = 'orienting', 0
    return
  end

  if job.phase == 'orienting' then
    if job.phaseT < 1.0 then return end
    local bus = playerVeh()
    if bus then job.busId = bus:getID() end
    local B = busControls()
    local model = B and bus and B.modelOf(bus) or nil
    if model then job.busModel = model job.capacity = math.max(capacityOf(model), job.onboard) end
    if job.resumed then -- resumed trip: stand at the last stop served, face and drive to the current one
      faceNextStop(a, playerVeh(), job.stops[job.idx])
      job.phase, job.phaseT = 'driving', 0
      setGps(a, job.stops[job.idx])
      msg(('Trip resumed. Drive to %s.'):format(job.stops[job.idx].name), 6)
      return
    end
    local sp = job.spawn
    if sp and job.teleport and hav(sp.lat, sp.lon, job.stops[1].lat, job.stops[1].lon) > CFG.sameSpotM then
      -- started at a terminal away from the first stop: drive there not in service
      faceNextStop(a, playerVeh(), job.stops[1])
      job.phase, job.phaseT, job.idx = 'driving', 0, 1
      setGps(a, job.stops[1])
      msg(('Not in service — drive from %s to the first stop: %s'):format(sp.name, job.stops[1].name), 6)
      return
    end
    if job.teleport then
      local okF, spot = pcall(faceNextStop, a, playerVeh())
      job.orientTries = (job.orientTries or 0) + 1
      if not (okF and spot) and job.orientTries < 3 and rawget(_G, 'map') and map.getMap then job.phaseT = 0.5 return end -- the road map is loading (1 s more)
    else pcall(settleInPlace, a, playerVeh()) end
    if job.mode == 'challenge' then
      job.stops[1].done = true
      local _, n = servePassengers(job.stops[1], false) -- a group boards for the trip
      msg(('%d passengers on board (%d seats).'):format(n, job.capacity), 4)
      job.phase, job.phaseT, job.idx = 'driving', 0, 2
      setGps(a, job.stops[2])
      msg(('Challenge: %s. Drive through the checkpoints and stop at the finish. No time limit.'):format(job.route.name), 7)
      return
    end
    if usesProcedure() then
      -- the bus stands at the first stop: do the stop procedure to let passengers board
      job.phase, job.phaseT, job.idx = 'driving', 0, 1
      setGps(a, job.stops[1])
      msg(('Line %s → %s. You are at %s: open the doors on the phone to let passengers board.'):format(
        job.route.ref, job.stops[1].headsign or job.route.destination, job.stops[1].name), 7)
      return
    end
    -- first stop: passengers board, then drive straight away (no boarding timer)
    local _, n = servePassengers(job.stops[1], false)
    job.boardedTotal = n
    job.earnings = n * CFG.fare
    job.stops[1].done = true
    job.phase, job.phaseT, job.idx = 'driving', 0, 2
    setGps(a, job.stops[2])
    msg(('Line %s → %s. %d passengers on board. Drive to %s'):format(
      job.route.ref, job.stops[1].headsign or job.route.destination, n, job.stops[2].name), 6)
    return
  end

  if job.phase == 'swapping' then -- the bus has just spawned where your car was
    if job.phaseT < 0.6 then return end
    local bus = playerVeh()
    if bus then job.busId = bus:getID() end
    faceNextStop(a, bus, job.stops[job.idx + 1] or job.stops[job.idx], job.swapPos)
    job.phase, job.phaseT, job.swapPos = 'driving', 0, nil
    return
  end

  local p = a.pose()
  if not p then return end
  local speed = p.speed or 0

  -- the bus must stay the player's vehicle
  local veh = playerVeh()
  job.inBus = veh and job.busId and veh:getID() == job.busId or false

  job.elapsed = job.elapsed + dt -- driving time, shown in the summary only

  -- odometer & comfort
  if job.lastLat then job.odometer = job.odometer + math.min(60, hav(job.lastLat, job.lastLon, p.lat, p.lon)) end
  job.lastLat, job.lastLon = p.lat, p.lon
  -- (harsh driving is measured by driverSkill.lua over half-second windows, see below; the old frame-by-frame
  --  check reacted to tiny jitter in the reported speed and complained about gentle driving)
  job.lastSpeed = speed

  local stop = job.stops[job.idx]
  job.dist = hav(p.lat, p.lon, stop.lat, stop.lon)
  if settings.stopSide and job.mode == 'city' and not stop.sideChecked and job.dist < 350 then
    pcall(fixStopSide, a, job.idx)
    job.dist = hav(p.lat, p.lon, stop.lat, stop.lon)
  end
  -- driver skill: only while in service (in the bus, past the drive to the first stop in your own vehicle)
  local DS = skillMod()
  if DS and job.skill and job.phase == 'driving' then
    skillProbe(a, dt)
    local inService = job.inBus and not (job.ownVehicle and job.idx == 1)
    local okR, rdy = true, true
    if a.ready then okR, rdy = pcall(a.ready) end
    pcall(DS.sample, job.skill, { dt = dt, speed = speed, lat = p.lat, lon = p.lon, inService = inService, ready = (not okR or rdy ~= false) and not ((job.dmgGrace or 0) > 0),
      idx = job.idx, dist = job.dist, radius = stop.radius or job.stopRadius,
      legKm = job.idx > 1 and (job.cum[job.idx] - job.cum[job.idx - 1]) or nil,
      dwelling = job.proc ~= nil or job.boarding ~= nil, limitMs = skillLimit, gpsOff = skillGpsOff, ve = p.ve, vn = p.vn })
    -- a new harsh event: tell the driver what it was (and keep the trip score's count in step)
    local sk = job.skill
    if (sk.evN or 0) ~= (job.evSeen or 0) then
      job.evSeen = sk.evN or 0
      job.harsh = (sk.accelEv or 0) + (sk.brakeEv or 0) + (sk.turnEv or 0)
      local what = ({ brake = 'harsh braking', accel = 'sudden acceleration', turn = 'a sharp turn' })[sk.lastEvent] or 'a jolt'
      msg(('Passengers complain about %s.'):format(what), 3)
    end
  end
  -- planned km left: rest of the current leg (estimate) + all later legs
  -- (tour legs are road km; the straight line to the next stop × 1.35 is only an estimate)
  local legLeft = job.dist * (cityRoutes() and cityRoutes().ROAD_FACTOR or 1.35) / 1000
  if job.idx == 1 then
    job.kmLeft = job.cum[#job.cum] + legLeft -- route + the drive to the first stop
  else
    job.kmLeft = math.max(0, (job.cum[#job.cum] - job.cum[job.idx]) + math.min(legLeft, job.cum[job.idx] - job.cum[job.idx - 1] + 0.5))
  end

  -- "Drive there yourself": entering the stop's marker (slowly) swaps your vehicle for the bus
  if job.phase == 'driving' and job.ownVehicle and not job.swapFailed and not stop.pass and job.inBus
      and job.dist <= job.stopRadius and speed <= CFG.swapSpeed then
    local B = busControls()
    local model = B and B.modelOf(playerVeh())
    if model == (jobBus(job.mode)) then
      job.ownVehicle = false -- you came in a bus already: keep it
    elseif swapToBus(a) then
      return
    end
  end

  -- bus stop procedure: arriving starts it, the phone buttons finish it (see M.busStep)
  if job.phase == 'driving' and usesProcedure() and not stop.pass then
    local inZone = job.dist <= job.stopRadius
    if not job.proc then
      if inZone and speed <= CFG.stopSpeed and job.inBus then
        job.proc = { step = 'stopped' }
        if job.doorsOpen then -- doors already open: no need to open them again
          servedAtDoors(a, stop)
          setDoorBrake(true)
        else
          msg(('Stopped at %s. Open the passenger doors on the phone.'):format(stop.name), 4)
        end
      end
    elseif job.proc.step == 'stopped' and speed > CFG.leaveSpeed and job.dist > job.stopRadius + CFG.leaveZoneM then
      job.proc = nil -- drove on before opening the doors
    end
  end
  -- never depart with the passenger doors open
  if job.phase == 'driving' and job.doorsOpen then
    if speed > CFG.leaveSpeed then
      if not job.departWarned then
        job.departWarned = true
        job.doorWarnings = job.doorWarnings + 1
        msg(DEPART_MSG, 5)
      end
    elseif speed <= CFG.stopSpeed then
      job.departWarned = false
    end
  end
  if job.phase == 'driving' and usesProcedure() and not stop.pass then
    return
  end

  local reached = job.dist <= (stop.radius or job.stopRadius) and job.inBus and (stop.pass or speed <= CFG.stopSpeed)
  if job.phase == 'driving' and reached then
    local isLast = job.idx == #job.stops
    stopServed(a, stop, isLast)
    if isLast then finishJob(a) return end
    job.idx = job.idx + 1
    setGps(a, job.stops[job.idx])
  end
end

-- Phone: skip the next drive-through sight of a sightseeing / scenic tour (it cannot be reached by road).
-- No passengers change there anyway; the sight just is not counted as passed.
function M.skipStop()
  if not job or job.phase ~= 'driving' then return end
  local stop = job.stops[job.idx]
  if not stop or not stop.pass or job.mode ~= 'scenic' or job.idx >= #job.stops then msg('Only a sight on the way can be skipped.') return end
  stop.done, stop.skipped = true, true
  job.skipped = (job.skipped or 0) + 1
  job.idx = job.idx + 1
  local a = api()
  setGps(a, job.stops[job.idx])
  msg(('Skipped %s. Next: %s'):format(stop.name, job.stops[job.idx].name), 4)
end

-- Phone button: 'open' | 'close' (passenger doors). Only while the bus stands still.
-- Open at a stop: passengers get off and on at once. Close after boarding: drive to the next stop.
function M.busStep(step)
  if not job or job.phase ~= 'driving' or not usesProcedure() then return end
  if step ~= 'open' and step ~= 'close' then return end
  local a = api()
  local stop = job.stops[job.idx]
  if (job.lastSpeed or 0) > CFG.stopSpeed or not job.inBus then
    msg('Stand still first.', 3)
    return
  end
  if step == 'open' and job.doorsOpen then msg('The doors are already open.', 3) return end
  if step == 'close' and not job.doorsOpen then msg('The doors are already closed.', 3) return end
  if step == 'close' and job.boarding and job.boarding.ticketed then
    local left = boardingLeft(job.boarding)
    msg(('%d passenger%s still getting off or waiting for a ticket. Serve them in the Ticket Machine before closing the doors.'):format(left, left == 1 and ' is' or 's are'), 4)
    return
  end
  if step == 'close' and job.boarding then
    local left, eta = boardingLeft(job.boarding)
    msg(('Passengers are still getting on and off (%d left, about %d s). Wait before closing the doors.'):format(left, math.ceil(eta)), 3)
    return
  end
  local B = busControls()
  local res = B and B.run(playerVeh(), step) or { simulated = true, titles = {} }
  local note = res.simulated and ' (simulated: no door control set for this bus)' or ''
  if step == 'open' then
    job.doorsOpen = true
    setDoorBrake(true)
    if job.proc and job.proc.step == 'stopped' then
      msg('Doors open' .. note .. '.', 3)
      servedAtDoors(a, stop)
    else
      msg('Doors open' .. note .. ' — not at a bus stop, nobody boards here.', 4)
    end
  else
    job.doorsOpen = false
    job.departWarned = false
    setDoorBrake(false)
    if job.proc and job.proc.step == 'boarded' then
      stop.done = true
      job.proc = nil
      if job.idx == #job.stops then finishJob(a) return end
      job.idx = job.idx + 1
      setGps(a, job.stops[job.idx])
      msg('Doors closed' .. note .. '. Drive to ' .. job.stops[job.idx].name .. '.', 4)
    else
      msg('Doors closed' .. note .. '.', 3)
    end
  end
end

-- The doors were opened/closed with the bus's own key instead of the phone: correct what the
-- mod believes without pressing the control again (BeamNG gives no common door-state value).
function M.doorsAre(open)
  if not job then return end
  if open then
    if job.doorsOpen then return end
    job.doorsOpen = true
    setDoorBrake(true)
    local stop = job.stops[job.idx]
    if job.proc and job.proc.step == 'stopped' then
      servedAtDoors(api(), stop)
    end
  else
    if job.boarding then msg('Passengers are still getting on and off. Close the doors when boarding is complete.', 3) return end
    job.doorsOpen = false
    job.departWarned = false
    setDoorBrake(false)
  end
end

-- Settings > Bus controls
function M.testControl(step)
  local B = busControls()
  if not B then return end
  local res = B.run(playerVeh(), step)
  msg(res.simulated and ('No control set for "%s" on this bus.'):format(STEP_LABEL[step] or step)
    or ('%s: %s'):format(STEP_LABEL[step] or step, table.concat(res.titles, ', ')), 3)
end
function M.cycleControl(step)
  local B = busControls()
  if B then B.cycle(B.modelOf(playerVeh()), step) end
end
-- Settings › Bus controls selector: value = action id | 'auto' | 'none'; both = same action for Open and Close
function M.setControl(step, value, both)
  local B = busControls()
  if not B then return end
  local veh = playerVeh()
  local ok = B.set(B.modelOf(veh), step, value, both == true or both == 'true')
  if not ok then msg('That control is not available on this bus.', 3) end
end
function M.rescanControls()
  local B = busControls()
  if B then B.rescan() end
end
function M.resetControls()
  local B = busControls()
  if B then B.reset(B.modelOf(playerVeh())) end
end

-- Settings > Passenger capacity (+/-). During a job it cannot go below the passengers on board.
local function currentModel()
  local B = busControls()
  local veh = playerVeh()
  return (B and veh) and B.modelOf(veh) or settings.busModel
end
function M.changeCapacity(delta)
  local P = passengersMod()
  if not P then return end
  local model = currentModel()
  local onJobBus = job and job.busModel == model
  P.changeCapacity(model, delta, onJobBus and job.onboard or 1)
  if onJobBus then job.capacity = capacityOf(model) end
end
function M.resetCapacity()
  local P = passengersMod()
  if not P then return end
  local model = currentModel()
  P.resetCapacity(model)
  if job and job.busModel == model then job.capacity = math.max(capacityOf(model), job.onboard) end
end

local function drawMarkers(a)
  if not settings.drawMarkers or not job or job.phase ~= 'driving' or not debugDrawer then return end
  if a.rebasing and a.rebasing() then return end
  local stop = job.stops[job.idx]
  if not stop or (job.dist or 1e9) > 600 then return end
  local veh = playerVeh()
  if not veh then return end
  local vpos = veh:getPosition()
  local pos = gamePos(a, stop.lat, stop.lon, 0)
  if not pos then return end
  -- find the ground under the stop
  local top = vec3(pos.x, pos.y, vpos.z + 40)
  local ok, d = pcall(castRayStatic, top, vec3(0, 0, -1), 120)
  local z = (ok and type(d) == 'number' and d < 120) and (top.z - d) or vpos.z - 0.5
  local base = vec3(pos.x, pos.y, z)
  local dwelling = (job.dist or 1e9) <= job.stopRadius -- green when inside the stop zone
  local col = dwelling and ColorF(0.1, 0.9, 0.3, 0.35) or ColorF(1.0, 0.75, 0.1, 0.30)
  debugDrawer:drawCylinder(base, base + vec3(0, 0, 0.15), job.stopRadius * 0.5, col)
  debugDrawer:drawCylinder(base, base + vec3(0, 0, 6), 0.25, ColorF(1, 1, 1, 0.8))
  debugDrawer:drawTextAdvanced(base + vec3(0, 0, 6.5), String('BUS STOP  ' .. stop.name),
    ColorF(1, 1, 1, 1), true, false, ColorI(20, 20, 20, 200))
end

-- ---------------------------------------------------------------- saving / resume (stage 10)
-- The trip is saved whenever its progress changes (stop reached, doors, passengers) — no timers —
-- and when you return to normal driving or leave the map.
local lastSaveSig

local function progressSig()
  local done = 0
  for _, st in ipairs(job.stops) do if st.done then done = done + 1 end end
  return table.concat({ job.idx, done, job.onboard, job.proc and job.proc.step or '-', tostring(job.doorsOpen),
    job.capacity }, '|')
end

local function saveTrip(force)
  local S = savedTripMod()
  if not S or not job or job.phase ~= 'driving' then return end
  local sig = progressSig()
  if not force and sig == lastSaveSig then return end
  lastSaveSig = sig
  local a = api()
  S.save(S.fromJob(job, a and a.pose and a.pose() or nil))
end

-- "Return to Normal Driving": save, then stop the bus job completely (GPS, stop markers,
-- door warnings, parking brake, route checks). Your vehicle and the saved trip stay.
function M.returnToNormal()
  if job then
    if job.phase == 'driving' then saveTrip(true)
    else msg('The trip was still loading; it is not saved (the last save, if any, is kept).', 5) end
    setDoorBrake(false)
    local a = api()
    if a and a.gpsClear then pcall(a.gpsClear) end
    clearSeats()
    job = nil
    clearTrip()
    msg('Normal driving. Your trip is saved: open the Bus Phone › Resume trip to continue.', 6)
  end
  lastSummary = nil
  restoreCar() -- your own vehicle comes back (if it was stored at a stop)
end

-- Resume the saved trip. how = 'spawn': teleport to the last stop you served (or the first stop)
-- and spawn the bus there | 'drive': keep your vehicle and drive to the current stop yourself.
function M.resumeTrip(how)
  if job then msg('Finish or end your current job first.') return end
  local S = savedTripMod()
  local d = S and S.get()
  if not d then msg('There is no saved trip.') return end
  local a, why = earthReady()
  if not a then msg(why) return end
  local here = rawget(_G, 'busQuest_mapAdapter') and busQuest_mapAdapter.mapId() or nil
  local savedMap = d.mapId or 'beamng_earth' -- trips saved before v1.6.0 were always on BeamNG.Earth
  if here and savedMap ~= here then msg(('This trip was saved on another map (%s). Load that map to resume it.'):format(savedMap)) return end
  how = how == 'drive' and 'drive' or 'spawn'
  local own = how == 'drive' and playerVeh() or nil
  if how == 'drive' and not own then msg('Get in a vehicle first (or choose "Spawn bus").') return end

  local j = buildJob({ stops = {}, routeId = '', destination = {}, start = {} }, d.mode)
  for k, v in pairs(d) do j[k] = v end
  j.format, j.savedAt, j.pose, j.proc, j.doorsOpen = nil, nil, nil, nil, false
  j.selectedDistance = d.selectedDistance
  -- stop procedure: door positions cannot be restored, so the doors count as closed.
  -- Passengers already changed at this stop ('boarded') → the stop is complete, go on to the next.
  if d.proc and d.proc.step == 'boarded' then
    j.stops[j.idx].done = true
    if j.idx < #j.stops then j.idx = j.idx + 1 end
  end
  j.resumed, j.ownVehicle, j.teleport = true, how == 'drive', how == 'spawn'
  -- driver skill: an older save has no record → start one; the leg in progress when it was saved is not timed
  if type(j.skill) ~= 'table' or j.skill.v ~= 1 then j.skill = skillMod() and skillMod().newTrack(j.mode) or nil end
  if j.skill then j.skill.prev, j.skill.legIdx, j.skill.arrivedIdx = nil, nil, j.idx end
  j.busModel = (jobBus(j.mode))
  if own then
    j.busId = own:getID()
    local B = busControls()
    j.busModel = B and B.modelOf(own) or j.busModel
  end
  j.capacity = math.max(capacityOf(j.busModel), j.onboard) -- never fewer seats than passengers
  -- the individual passengers are not saved: recreate as many as are on board (same mix as the job)
  local P = passengersMod()
  local TK = ticketsMod()
  local savedRoster = j.roster
  j.roster, j.boarding = {}, nil
  if j.ticketed and TK then
    -- ticketed trip: the passengers were saved with their tickets; same people, same destinations, no duplicates
    j.roster = TK.restoreRoster(savedRoster, j.stops, j.idx)
    local maxId = 0
    for _, px in ipairs(j.roster) do if px.id > maxId then maxId = px.id end end
    while #j.roster > j.onboard do table.remove(j.roster) end
    while #j.roster < j.onboard do -- (only if the file was edited / damaged) someone with a ticket to a stop ahead
      maxId = maxId + 1
      local px = TK.newPassenger(P and P.makePassenger(j.mode) or { type = 'commuter', board = 1.5, alight = 0.9 }, maxId, j.stops, j.idx - 1)
      if not px then break end
      px.ticketIssued = true
      table.insert(j.roster, px)
    end
    j.onboard = #j.roster
    j.nextPid = math.max(tonumber(j.nextPid) or 1, maxId + 1)
    j.ticketToken = ('%d-%d'):format(os.time(), math.random(100000, 999999)) -- old machine pages can't act on it
    j.tickets = type(j.tickets) == 'table' and j.tickets or { issued = 0, rejected = 0, wrong = 0, leftBehind = 0 }
    for _, k in ipairs({ 'issued', 'rejected', 'wrong', 'leftBehind' }) do j.tickets[k] = tonumber(j.tickets[k]) or 0 end
  else
    j.ticketed = nil
    for _ = 1, j.onboard do table.insert(j.roster, P and P.makePassenger(j.mode) or { type = 'commuter', board = 1.5, alight = 0.9 }) end
  end
  local back = j.idx > 1 and j.stops[j.idx - 1] or j.stops[1]
  j.spawn = how == 'spawn' and { name = back.name, lat = back.lat, lon = back.lon, kind = 'stop', label = 'bus stop' } or nil
  job = j
  lastSummary = nil
  lastSaveSig = nil

  local t = tripState()
  if t then
    t.newTrip({ mode = job.mode, routeId = job.route.id, routeRef = job.route.ref, routeName = job.route.name,
      routeColor = job.route.color, stops = job.stops, capacity = job.capacity, plannedKm = job.plan.distanceKm,
      selectedDistance = job.selectedDistance })
  end
  if d.proc and d.proc.step == 'boarded' and d.idx == #d.stops then -- passengers had already left at the end
    job.phase = 'driving'
    finishJob(a)
    return
  end
  if job.ownVehicle then
    local p = a.pose()
    job.lastSpeed = p and p.speed or 0 -- you may already be moving: no false "harsh" warning
    job.phase, job.phaseT = 'driving', 0
    setGps(a, job.stops[job.idx])
    msg(('Trip resumed. Drive yourself to %s.'):format(job.stops[job.idx].name), 6)
  else
    teleportedFlag = false
    local ok, terr = a.teleport(job.spawn.lat, job.spawn.lon, job.spawn.name)
    if not ok then job = nil clearTrip() msg('Teleport failed: ' .. tostring(terr) .. ' (the saved trip is kept).') return end
  end
end

function M._debugJob() return job end -- tests only (read the running job)

function M.deleteSavedTrip()
  local S = savedTripMod()
  if S then S.delete() end
end

-- ---------------------------------------------------------------- damage + fuel readings (v0.15.0)
-- Damage: BeamNG's map.objects[id].damage for the bus (if the game provides it). Only the
-- increase since the bus started the job counts; a new bus (swap / resume) starts a new baseline.
-- Fuel: the bus's own fuel gauge (vehicle electrics fuelVolume, or fuel × fuelCapacity), read
-- about once a second. If the vehicle gives no fuel values, the fuel bonus is simply not used.
local fuelT = 0

local function sampleDamage(dt)
  local mp = rawget(_G, 'map')
  local o = mp and type(mp.objects) == 'table' and job.busId and mp.objects[job.busId]
  local d = o and tonumber(o.damage)
  if not d then return end
  if job.dmgVeh ~= job.busId then
    job.dmgDone = (job.dmgDone or 0) + (job.dmgCur or 0) -- keep damage done to an earlier bus of this job
    job.dmgVeh, job.dmgBase, job.dmgCur = job.busId, d, 0
  end
  if (job.dmgGrace or 0) > 0 then
    -- just spawned / placed: contact while the bus settles is not your driving (no incident, no reputation loss)
    if d - job.dmgBase > (job.dmgCur or 0) then job.dmgGraceIgnored = (job.dmgGraceIgnored or 0) + (d - job.dmgBase - (job.dmgCur or 0)) end
    job.dmgBase = d - (job.dmgCur or 0)
  end
  job.dmgCur = math.max(job.dmgCur or 0, d - job.dmgBase)
  job.damage = (job.dmgDone or 0) + job.dmgCur
  job.damageKnown = true
  local DS = skillMod()
  if DS and job.skill then DS.damage(job.skill, job.damage, dt) end
end

local function sampleFuel(dt)
  fuelT = fuelT + dt
  if fuelT < CFG.fuelSampleS then return end
  fuelT = 0
  local okV, veh = pcall(function() return job.busId and be:getObjectByID(job.busId) end)
  if not okV or not veh then return end
  veh:queueLuaCommand(([[
    local e = electrics and electrics.values or {}
    obj:queueGameEngineLua(string.format('if busQuest and busQuest.onFuel then busQuest.onFuel(%%d,%%s,%%s,%%s) end',
      %d, tostring(tonumber(e.fuelVolume)), tostring(tonumber(e.fuelCapacity)), tostring(tonumber(e.fuel))))
  ]]):format(job.busId))
end

-- called back from the vehicle (see sampleFuel); values may be nil
function M.onFuel(id, volume, capacity, ratio)
  if not job or job.phase ~= 'driving' or id ~= job.busId then return end
  local L = tonumber(volume)
  if not L and tonumber(ratio) and tonumber(capacity) then L = tonumber(ratio) * tonumber(capacity) end
  if not L or L ~= L or L < 0 then return end
  if job.fuelVeh ~= id then -- new bus: start measuring here (only the last bus of the job counts)
    job.fuelVeh, job.fuelStartL, job.fuelLastL, job.fuelStartKm, job.fuelRefilled = id, L, L, job.odometer / 1000, false
    job.fuelKnown = true
    return
  end
  local SC = scoreMod()
  local refill = SC and SC.CFG.fuelRefillL or 0.5
  if L > job.fuelLastL + refill then job.fuelRefilled = true end
  job.fuelLastL = L
end

-- WayLine (optional, separate mod): line, destination and stop list when the bus is known (again: a new bus after
-- "drive there yourself" or a resume), the next stop whenever BusQuest moves on. In the door procedure WayLine
-- itself announces the next stop when the doors close; without it BusQuest asks for the announcement.
local function syncWayline(dt)
  local W = waylineMod()
  if not W or not settings.wayline or not job or not job.busId then return end
  local okI, inst = pcall(W.installed)
  if not okI or not inst then return end
  local okV, veh = pcall(function() return be:getObjectByID(job.busId) end)
  if not okV or not veh then return end
  if job.wlBus ~= job.busId then
    -- give a just spawned bus a moment: its vehicle Lua (and WayLine's controller) starts after the spawn
    job.wlWait = (job.wlWait or 1.5) - dt
    if job.wlWait > 0 then return end
    job.wlBus, job.wlWait, job.wlIdx = job.busId, nil, job.idx
    pcall(W.sendRoute, veh, job, job.idx)
    return
  end
  if job.wlIdx ~= job.idx then
    local forward = job.idx > (job.wlIdx or 0)
    job.wlIdx = job.idx
    pcall(W.setStop, veh, job.idx)
    if forward and not usesProcedure() then pcall(W.announce, veh, job.idx) end
  end
end

-- ---------------------------------------------------------------- the bus's own destination sign (v1.10.3)
-- BeamNG's bus routes set the sign by sending the bus the game event 'bus_setLineInfo' {routeID, direction,
-- routeColor} (the fields of BeamNG's *.buslines.json); the stock bus controller turns it into the sign
-- ('bus_onRouteChange'). BusQuest sends the same event to the bus it drives: number + a short name.
local function signText(j)
  local r = j.route or {}
  local ref = tostring(r.ref or '')
  if ref == '?' or ref == 'L' then ref = '' end
  local function short(t)
    if type(t) ~= 'string' then return nil end
    t = t:gsub('^%s+', ''):gsub('%s+$', '')
    if ref ~= '' then -- "403B Simcoe" -> "Simcoe"; "Route 51B", "Bus 51B", "Linje 3" -> nothing (the destination instead)
      local esc = ref:gsub('(%W)', '%%%1')
      local low = t:lower()
      for _, w in ipairs({ 'route', 'line', 'bus', 'linje', 'rute', 'buss', 'linie', 'ligne', 'línea', 'linea' }) do
        if low:sub(1, #w + 1) == w .. ' ' then t = t:sub(#w + 2):gsub('^%s+', '') break end
      end
      t = t:gsub('^' .. esc .. '%s*[%-:·]?%s*', '')
    end
    if t == '' or #t > 26 or t:find('→', 1, true) or t:find('=>', 1, true) or t:find(' - ', 1, true) or t:find(':', 1, true) then return nil end
    return t
  end
  local last = j.stops and j.stops[#j.stops]
  local dest = (j.stops and j.stops[1] and j.stops[1].headsign) or r.destination or (last and last.name) or ''
  local text = short(r.name) or short(dest) or tostring(dest):sub(1, 26)
  local col = type(r.color) == 'string' and r.color:match('^#%x%x%x%x%x%x$') and r.color or nil
  return ref, text, col
end
-- The bus's inside "next stop" screen reads the line's stop list (tasklist) from the same event: an ordered list of
-- {triggerName, stopName, pos} (BeamMP's notes on the stock citybus, issue #977). BusQuest sends the stops still to
-- come, the current target first, and sends it again when a stop is done, so the screen's next stop is always yours
-- (v1.10.5). Each entry has both the positional fields and the named ones.
local SIGN_MAX_STOPS = 60
local function signTasklist(j)
  if not j or type(j.stops) ~= 'table' then return '' end
  local a = api()
  local parts = {}
  for i = math.max(1, j.idx or 1), math.min(#j.stops, (j.idx or 1) + SIGN_MAX_STOPS - 1) do
    local st = j.stops[i]
    local name = tostring(st.name or ('Stop ' .. i)):gsub('%s*%(end%)$', '')
    local trig = name -- the cabin screen shows this one (1.10.5 showed "busQuest_stop_N")
    local p = a and st.lat and gamePos(a, st.lat, st.lon, 0)
    local pos = p and ('vec3(%.2f, %.2f, %.2f)'):format(p.x, p.y, p.z or 0) or 'nil'
    parts[#parts + 1] = ('{%q, %q, %s, triggerName = %q, stopName = %q, pos = %s}'):format(trig, name, pos, trig, name, pos)
  end
  return table.concat(parts, ', ')
end
-- A bus with WayLine's controller: WayLine runs its sign and screens from BusQuest's own WayLine bridge (route without
-- positions, BusQuest's stop index). This stock event reaches WayLine too, and a list with positions made it move its
-- stops on by itself and show "Route N" (1.10.5, reported by Comet), so on such a bus it is not sent (v1.10.6).
local function sendSign(veh, routeID, direction, color, tasklist)
  local lua = ("if controller and controller.onGameplayEvent and not (controller.getController and controller.getController('wayline')) then controller.onGameplayEvent('bus_setLineInfo', {routeID = %q, direction = %q%s, tasklist = {%s}}) end")
    :format(tostring(routeID or ''), tostring(direction or ''), color and (', routeColor = %q'):format(color) or '', tasklist or '')
  return pcall(function() veh:queueLuaCommand(lua) end)
end
M._signTasklist = signTasklist -- tests
local function syncSign(dt)
  if not settings.busSign or not job or not job.busId or job.mode == 'challenge' then return end
  if job.signBus == job.busId and job.signIdx == job.idx then return end
  if job.signBus ~= job.busId then
    job.signWait = (job.signWait or 1.5) - dt -- a just spawned bus: its vehicle Lua starts after the spawn
    if job.signWait > 0 then return end
  end
  local okV, veh = pcall(function() return be:getObjectByID(job.busId) end)
  if not okV or not veh then return end
  local ref, text, col = signText(job)
  sendSign(veh, ref, text, col, signTasklist(job))
  job.signBus, job.signWait, job.signIdx = job.busId, nil, job.idx
end
local function clearSign()
  if not job or not job.signBus then return end
  local okV, veh = pcall(function() return be:getObjectByID(job.signBus) end)
  if okV and veh then sendSign(veh, '', 'Not in service') end
  job.signBus = nil
end
M._signText = signText -- tests

-- Changing the bus's configuration, paint or plates in BeamNG respawns the vehicle (same id): its vehicle Lua starts
-- again and the sign falls back to "Not in service", WayLine forgets the route. Send both again (v1.10.4).
local function busReloaded(vid)
  if not job or not job.busId or vid ~= job.busId then return end
  job.signBus, job.signWait = nil, 1.0
  job.wlBus, job.wlWait = nil, 1.5
end
function M.onVehicleSpawned(vid) pcall(busReloaded, vid) end
function M.onVehicleResetted(vid) pcall(busReloaded, vid) end

clearWayline = function()
  pcall(captureBusLook)
  pcall(clearSign)
  local W = waylineMod()
  if not W or not job or not job.wlBus then return end
  local okV, veh = pcall(function() return be:getObjectByID(job.wlBus) end)
  if okV and veh then pcall(W.clear, veh) end
  job.wlBus = nil
end

-- A heads-up when BusQuest needs you to turn around: at the end of the line (the trip goes on in the other direction),
-- or when the next stop is behind you once you drive off (reported by RallyCanada9WRX: no warning before a U-turn).
-- Behind = more than 120 degrees off the way the bus points, more than 80 m away, checked while moving within
-- the first 45 s after leaving a stop; once per stop.
local function checkTurn(dt)
  local tc = job.turnCheck
  if not tc or tc.done or tc.idx ~= job.idx or job.mode == 'challenge' then return end
  tc.t = tc.t + dt
  if tc.t < 1.5 then return end -- after the "Doors closed / drive to" message
  local stop = job.stops[job.idx]
  if tc.endOfLine then
    tc.done = true
    msg(('End of the line. The trip goes on in the other direction (towards %s): turn around when it is safe. Next stop: %s.')
      :format(tostring(stop.headsign or (job.route and job.route.destination) or stop.name), stop.name), 7, 'route')
    return
  end
  if tc.t > 45 then tc.done = true return end
  if job.doorsOpen or (job.dist or 0) < 80 then return end
  local veh = playerVeh()
  local a = api()
  if not veh or not a then return end
  local okV, vel = pcall(function() return veh:getVelocity() end)
  if not okV or not vel or vel:length() < 3 then return end
  local okD, fwd = pcall(function() return veh:getDirectionVector() end)
  local sp = gamePos(a, stop.lat, stop.lon, 0)
  if not okD or not fwd or not sp then return end
  local vp = veh:getPosition()
  local tx, ty = sp.x - vp.x, sp.y - vp.y
  local tl, fl = math.sqrt(tx * tx + ty * ty), math.sqrt(fwd.x * fwd.x + fwd.y * fwd.y)
  if tl < 1 or fl < 1e-3 then return end
  tc.done = true
  if (tx * fwd.x + ty * fwd.y) / (tl * fl) < -0.5 then
    msg(('Heads-up: the next stop, %s, is behind you. Turn around when it is safe.'):format(stop.name), 6, 'warn')
  end
end
M._checkTurn = function(dt) return checkTurn(dt) end -- tests

local function sampleData(dt)
  if not job or job.phase ~= 'driving' then return end
  pcall(checkTurn, dt)
  pcall(syncSign, dt)    -- before WayLine: WayLine also hears bus_setLineInfo, then gets its own stop index
  pcall(syncWayline, dt)
  sampleDamage(dt)
  if (job.dmgGrace or 0) > 0 then job.dmgGrace = job.dmgGrace - dt end
  sampleFuel(dt)
end

-- ---------------------------------------------------------------- Scenic Tour (part of Bus Tour)
local scenicSel = { id = nil }
function M.scenicSelect(id) scenicSel.id = id end

function M.startScenic(how)
  if job then msg('Finish or end your current job first.') return end
  if not isEarth() then msg(EARTH_ONLY:format('Scenic Tour')) return end
  local a, why = earthReady()
  if not a then msg(why) return end
  local S = scenicMod()
  if not S then msg('Scenic tours are not loaded.') return end
  if not S.mapOk() then msg('Scenic tours use real places in Nordland: load the BeamNG.Earth map.') return end
  local list = S.list()
  local id = scenicSel.id or (list[1] and list[1].id)
  local plan, err = S.buildPlan(id)
  if not plan then msg(err or 'Pick a scenic tour first.') return end
  scenicSel.id = id
  startPlan(a, plan, 'scenic', nil, how == 'drive' and 'drive' or 'spawn')
end

local function scenicState()
  local S = scenicMod()
  if not S then return nil end
  local list = S.list()
  if not scenicSel.id and list[1] then scenicSel.id = list[1].id end
  local sel
  for _, r in ipairs(list) do if r.id == scenicSel.id then sel = r end end
  return { mapOk = S.mapOk(), list = list, id = scenicSel.id, selected = sel }
end

-- ---------------------------------------------------------------- UI state
-- ---------------------------------------------------------------- local City Bus route (v1.4.0)
-- real named bus stops around you (helper /v1/busstops), used by the local route when no bus line is mapped
local localStops = { at = nil, list = nil, loading = false }
local function generateLocalNow()
  local R = localRoutesMod()
  local L = locationMod() and locationMod().get() or {}
  local veh = playerVeh()
  if not R then localSel.err = 'Local routes are not loaded.' return end
  local a = api()
  local pose = a and a.pose and a.pose()
  if not veh then localSel.plan, localSel.err = nil, 'Get in a vehicle first.' return end
  if not pose then localSel.plan, localSel.err = nil, 'Your position is not known yet.' return end
  local p = veh:getPosition()
  local plan, err = R.build({ km = selectedKm(), lat = pose.lat, lon = pose.lon, pos = { x = p.x, y = p.y, z = p.z }, api = a,
    realStops = localStops.list })
  localSel.plan, localSel.err, localSel.km = plan, err, selectedKm()
end
function M.generateLocal()
  local L = locationMod() and locationMod().get() or {}
  local a = api()
  local pose = a and a.pose and a.pose()
  -- on BeamNG.Earth with the helper: first the real bus stops around you (once per place), then the route
  if isEarth() and helperOn() and pose and localStops.at ~= L.version and not localStops.loading then
    localStops.loading, localSel.err = true, nil
    local version = L.version
    helperMod().get('busstops', ('/v1/busstops?lat=%s&lon=%s&km=4'):format(urlNum(pose.lat), urlNum(pose.lon)), function(data)
      localStops.loading = false
      localStops.at = version
      localStops.list = (data and data.state == 'ready' and type(data.stops) == 'table') and data.stops or nil
      pcall(generateLocalNow)
    end)
    return
  end
  if localStops.loading then return end
  generateLocalNow()
end

function M.startLocal(how)
  if job then msg('Finish or end your current job first.') return end
  local a, why = earthReady()
  if not a then msg(why) return end
  if localStops.loading then msg('Still finding the bus stops around you: press Start again in a moment.', 4) return end
  if not localSel.plan or localSel.km ~= selectedKm() then generateLocalNow() end
  if not localSel.plan then msg(localSel.err or 'Generate a local route first.') return end
  local d = distanceSel()
  startPlan(a, localSel.plan, 'city', d and d.get('city') or nil, how == 'drive' and 'drive' or 'spawn')
end

-- ---------------------------------------------------------------- regional tours anywhere on BeamNG.Earth (v1.6.0)
local function tourKmSel()
  local d = distanceSel()
  return d and d.get('tour') or { km = 60, min = 31, max = 100 }
end

local regionalSel = { towns = nil, townsAt = nil, plan = nil, err = nil, dir = 'any', km = nil, loading = false, source = nil }

-- towns around the player: list of { name, lat, lon, kind }; source = where they came from (shown on the phone)
function M.setRegionalTowns(list, source)
  local R = rawget(_G, 'busQuest_regionalRoutes')
  local L = locationMod() and locationMod().get() or {}
  regionalSel.towns = R and R.clean(list) or {}
  regionalSel.townsAt = L.version
  regionalSel.loading = false
  regionalSel.source = source
  M.generateRegional()
end
function M.regionalTownsFailed(reason)
  regionalSel.loading, regionalSel.plan = false, nil
  regionalSel.err = 'Could not get the towns around you' .. (reason and reason ~= '' and (' (' .. tostring(reason) .. ')') or '') .. '.'
end
function M.regionalLoading() regionalSel.loading, regionalSel.err = true, nil end

-- Generate on the phone: towns from the BusQuest helper (OpenStreetMap: every city, town and village around you);
-- without the helper, the bundled list of towns with 30 000+ people (fewer, bigger towns: longer legs).
local function bundledTowns(lat, lon, km)
  local SL = startLocMod()
  return SL and SL.nearCities and SL.nearCities(lat, lon, km) or {}
end
function M.regionalLoad()
  if not isEarth() then regionalSel.plan, regionalSel.err = nil, EARTH_ONLY:format('Regional tours') return end
  local a = api()
  local p = a and a.pose()
  if not p then regionalSel.plan, regionalSel.err = nil, 'Your position is not known yet.' return end
  -- towns already loaded for this place: just make another tour
  local L = locationMod() and locationMod().get() or {}
  if regionalSel.towns and regionalSel.townsAt == L.version and #regionalSel.towns >= 2 and regionalSel.source ~= 'bundled' then
    M.generateRegional() return
  end
  local km = tourKmSel().km or 60
  local radius = math.floor(math.min(150, math.max(15, km * 0.7)))
  local lat, lon = p.lat, p.lon
  local function fallback(why)
    local list = bundledTowns(lat, lon, radius)
    M.setRegionalTowns(list, 'bundled')
    if not regionalSel.plan then
      regionalSel.err = (regionalSel.err or 'No regional tour could be made.')
        .. ' Only towns with 30 000+ people are bundled with BusQuest' .. (why and (' (' .. why .. ')') or '')
        .. '. Start the BusQuest helper in BeamNG.Earth\'s Add-ons for every town and village around you.'
    end
  end
  if not helperOn() then fallback('the BusQuest helper is not running') return end
  M.regionalLoading()
  helperMod().get('towns', ('/v1/towns?lat=%s&lon=%s&km=%d'):format(urlNum(lat), urlNum(lon), radius), function(data, err)
    if data and data.state == 'ready' and type(data.towns) == 'table' and #data.towns >= 2 then
      M.setRegionalTowns(data.towns, 'helper')
    else
      fallback(err or (data and data.error) or (data and data.state == 'ready' and 'no towns in OpenStreetMap here') or 'helper failed')
    end
  end)
end
function M.regionalSelect(field, value)
  if field == 'dir' then regionalSel.dir = value or 'any' end
  if regionalSel.towns then M.generateRegional() end
end


function M.generateRegional()
  local R = rawget(_G, 'busQuest_regionalRoutes')
  if not isEarth() then regionalSel.plan, regionalSel.err = nil, EARTH_ONLY:format('Regional tours') return end
  local a = api()
  local p = a and a.pose()
  if not R or not p then regionalSel.plan, regionalSel.err = nil, 'Your position is not known yet.' return end
  local d = tourKmSel()
  local plan, err = R.build({ km = d.km, minKm = d.min, maxKm = d.max, lat = p.lat, lon = p.lon, towns = regionalSel.towns or {}, dir = regionalSel.dir,
    source = regionalSel.source == 'bundled' and 'the bundled town list (Natural Earth)' or 'OpenStreetMap' })
  regionalSel.plan, regionalSel.err, regionalSel.km = plan, err, d.km
end

function M.startRegional(how)
  if job then msg('Finish or end your current job first.') return end
  if not isEarth() then msg(EARTH_ONLY:format('Regional tours')) return end
  local a, why = earthReady()
  if not a then msg(why) return end
  if not regionalSel.plan then msg(regionalSel.err or 'Generate a regional tour first.') return end
  startPlan(a, regionalSel.plan, 'tour', tourKmSel(), how == 'drive' and 'drive' or 'spawn')
end

local function regionalState()
  local p = regionalSel.plan
  local names = {}
  if p then for _, st in ipairs(p.stops) do table.insert(names, st.name) end end
  return { dir = regionalSel.dir, loading = regionalSel.loading, error = regionalSel.err, nTowns = regionalSel.towns and #regionalSel.towns or nil,
    source = regionalSel.source,
    stale = p ~= nil and regionalSel.km ~= tourKmSel().km,
    preview = p and { routeName = p.routeName, nStops = p.nStops, distanceKm = math.floor(p.distanceKm + 0.5), description = p.description,
      stopNames = names } or nil }
end

-- ---------------------------------------------------------------- real bus lines near you (v1.6.0, BusQuest helper)
-- On BeamNG.Earth, outside the bundled cities: the helper's OpenStreetMap bus lines around you become the City Bus
-- "Nearby" city (cityRoutes.setNearby). Asked once per place (the helper caches them for two weeks).
local nearbySel = { state = 'idle', at = nil, n = 0, err = nil, elapsed = 0 }

function M.loadNearbyLines(force)
  local C = cityRoutes()
  local L = locationMod() and locationMod().get() or {}
  if not C or not isEarth() or not L.lat then nearbySel.state = 'idle' return end
  if not force and nearbySel.at == L.version and nearbySel.state ~= 'idle' and not (nearbySel.state == 'nohelper' and helperOn()) then return end
  nearbySel.at, nearbySel.err = L.version, nil
  if not helperOn() then nearbySel.state = 'nohelper' return end
  nearbySel.state, nearbySel.elapsed = 'loading', 0
  local version = L.version
  helperMod().get('buslines', ('/v1/buslines?lat=%s&lon=%s'):format(urlNum(L.lat), urlNum(L.lon)), function(data, err)
    local now = locationMod() and locationMod().get() or {}
    if now.version ~= version then return end -- you moved on meanwhile
    if data and data.state == 'ready' then
      local ep = now.earthPlace or {}
      local name = ep.place or (now.label and now.label:match('^Near ([^·]+)')) or 'Nearby'
      name = name:gsub('%s+$', '')
      nearbySel.n = C.setNearby(name, data.lines, { country = now.country, region = now.region, source = data.source,
        lat = now.lat or L.lat, lon = now.lon or L.lon })
      nearbySel.stats = type(data.stats) == 'table' and data.stats or nil
      nearbySel.source = data.source == 'entur' and 'entur' or 'osm'
      nearbySel.state = nearbySel.n > 0 and 'ready' or 'none'
      if nearbySel.n > 0 and not now.city and not job and citySel.cityId ~= C.NEARBY then citySel.cityId, citySel.routeId = C.NEARBY, 'random' end
      previewCache.key = nil
    else
      nearbySel.state, nearbySel.err = 'failed', err or (data and data.error) or 'no answer'
    end
  end)
end

local function nearbyState()
  local L = locationMod() and locationMod().get() or {}
  local la, lo = tonumber(L.lat), tonumber(L.lon)
  return { norway = (la and lo and la >= 57.8 and la <= 71.5 and lo >= 4.0 and lo <= 31.5) or false, state = nearbySel.state, n = nearbySel.n, error = nearbySel.err, helper = helperMod() and helperMod().status().state or 'off',
    source = nearbySel.source, routes = nearbySel.stats and nearbySel.stats.routes or nil, fewNamed = nearbySel.stats and nearbySel.stats.fewNamedStops or nil,
    elapsed = nearbySel.state == 'loading' and math.floor(nearbySel.elapsed or 0) or nil }
end

-- ---------------------------------------------------------------- sightseeing tours anywhere on BeamNG.Earth (v1.6.0)
local sightsSel = { sights = nil, at = nil, plan = nil, err = nil, loading = false, source = nil, km = nil }

function M.generateSights()
  local S = sightsMod()
  if not isEarth() then sightsSel.plan, sightsSel.err = nil, EARTH_ONLY:format('Sightseeing tours') return end
  local a = api()
  local p = a and a.pose()
  if not S or not p then sightsSel.plan, sightsSel.err = nil, 'Your position is not known yet.' return end
  local d = tourKmSel()
  local L = locationMod() and locationMod().get() or {}
  local ep = L.earthPlace or {}
  local startName = ep.street or ep.place or (L.label and L.label:match('^Near ([^·]+)')) or 'Tour start'
  local plan, err = S.build({ km = d.km, minKm = d.min, maxKm = d.max, lat = p.lat, lon = p.lon, startName = startName:gsub('%s+$', ''),
    sights = sightsSel.sights or {}, source = sightsSel.source == 'earth' and "BeamNG.Earth's places (Overture)" or 'OpenStreetMap' })
  sightsSel.plan, sightsSel.err, sightsSel.km = plan, err, d.km
end

local function setSights(list, source)
  local L = locationMod() and locationMod().get() or {}
  sightsSel.sights, sightsSel.source, sightsSel.at, sightsSel.loading = list, source, L.version, false
  M.generateSights()
end

-- Generate on the phone: sights from the helper (OpenStreetMap); without it, BeamNG.Earth's places() (3 km round you).
function M.loadSights()
  local S = sightsMod()
  if not S then return end
  if not isEarth() then sightsSel.plan, sightsSel.err = nil, EARTH_ONLY:format('Sightseeing tours') return end
  local a = api()
  local p = a and a.pose()
  if not p then sightsSel.plan, sightsSel.err = nil, 'Your position is not known yet.' return end
  local L = locationMod() and locationMod().get() or {}
  if sightsSel.sights and sightsSel.at == L.version and #sightsSel.sights >= 2 then M.generateSights() return end
  local lat, lon = p.lat, p.lon
  local km = math.floor(math.min(60, math.max(5, tourKmSel().km * 0.45)))
  local function fromEarth(why)
    local E = rawget(_G, 'beamngEarth_api')
    local okH, has = false, false
    if E and type(E.has) == 'function' then okH, has = pcall(E.has, 'places') end
    if not (okH and has) then
      sightsSel.loading, sightsSel.plan = false, nil
      sightsSel.err = 'No sights could be found here: ' .. (why or 'the BusQuest helper is not running') .. ', and this BeamNG.Earth version has no places search.'
      return
    end
    sightsSel.loading = true
    local okP, id = pcall(E.places, lat, lon, { radius = 3000, limit = 200, categories = { 'group:culture', 'group:park' } }, function(r)
      if type(r) ~= 'table' or (r.pending and type(r.places) == 'table' and #r.places < 2) then return end -- wait for the full answer
      local list = S.fromEarthPlaces(r.places)
      setSights(list, 'earth')
      if not sightsSel.plan and why then sightsSel.err = (sightsSel.err or '') .. ' (BeamNG.Earth places within 3 km only: ' .. why .. ')' end
    end)
    if not okP or not id then sightsSel.loading, sightsSel.err = false, 'BeamNG.Earth could not search places here.' end
  end
  if not helperOn() then fromEarth('the BusQuest helper is not running') return end
  sightsSel.loading, sightsSel.err = true, nil
  helperMod().get('scenic', ('/v1/scenic?lat=%s&lon=%s&km=%d'):format(urlNum(lat), urlNum(lon), km), function(data, err)
    if data and data.state == 'ready' and type(data.places) == 'table' and #data.places >= 2 then
      setSights(S.clean(data.places), 'helper')
    else
      fromEarth(err or (data and data.error) or 'no sights in OpenStreetMap here')
    end
  end)
end

function M.startSights(how)
  if job then msg('Finish or end your current job first.') return end
  if not isEarth() then msg(EARTH_ONLY:format('Sightseeing tours')) return end
  local a, why = earthReady()
  if not a then msg(why) return end
  if not sightsSel.plan then msg(sightsSel.err or 'Generate a sightseeing tour first.') return end
  startPlan(a, sightsSel.plan, 'scenic', tourKmSel(), how == 'drive' and 'drive' or 'spawn')
end

local function sightsState()
  local p = sightsSel.plan
  return { loading = sightsSel.loading, error = sightsSel.err, source = sightsSel.source,
    nSights = sightsSel.sights and #sightsSel.sights or nil, stale = p ~= nil and sightsSel.km ~= tourKmSel().km,
    preview = p and { routeName = p.routeName, nSights = p.nSights, distanceKm = math.floor(p.distanceKm + 0.5),
      description = p.description, sightNames = p.sightNames, start = p.start.name } or nil }
end

-- ---------------------------------------------------------------- Scenic routes wherever you are (v1.6.0)
-- The Scenic tab outside the curated Nordland routes: a choice of scenic routes made from the real sights and towns
-- around you (sightseeing.buildRoutes). Sights: helper (OpenStreetMap, 60 km) or BeamNG.Earth places() (3 km);
-- towns: helper (OpenStreetMap, 70 km) or the bundled town list.
local scenicHere = { loading = false, routes = nil, at = nil, id = nil, err = nil, source = nil, gen = 0 }

local function scenicHereBuild(lat, lon, sights, towns, source)
  local S = sightsMod()
  local L = locationMod() and locationMod().get() or {}
  local ep = L.earthPlace or {}
  local startName = (ep.place or (L.label and L.label:match('^Near ([^·]+)')) or 'Here'):gsub('%s+$', '')
  scenicHere.routes = S.buildRoutes({ lat = lat, lon = lon, startName = startName, sights = sights or {}, towns = towns or {}, source = source })
  scenicHere.loading, scenicHere.at, scenicHere.source = false, L.version, source
  scenicHere.id = scenicHere.routes[1] and scenicHere.routes[1].listId or nil
  if #scenicHere.routes == 0 then
    scenicHere.err = ('No scenic route could be made around %s: too few sights%s.'):format(startName,
      helperOn() and ' are mapped in OpenStreetMap here' or ' within 3 km (start the BusQuest helper to find sights up to 60 km away)')
  else
    scenicHere.err = nil
  end
end

function M.loadScenicHere(force)
  local S = sightsMod()
  if not S then return end
  if not isEarth() then scenicHere.err = EARTH_ONLY:format('Scenic routes') return end
  local a = api()
  local p = a and a.pose()
  if not p then scenicHere.err = 'Your position is not known yet.' return end
  local L = locationMod() and locationMod().get() or {}
  if not force and scenicHere.routes and scenicHere.at == L.version then return end
  if scenicHere.loading then return end
  local lat, lon = p.lat, p.lon
  scenicHere.loading, scenicHere.err, scenicHere.routes = true, nil, nil
  local got = { sights = nil, towns = nil, source = nil, earthAsked = false, slow = false }
  scenicHere.gen = scenicHere.gen + 1
  scenicHere.elapsed = 0
  local gen = scenicHere.gen
  local function done()
    if gen ~= scenicHere.gen or not scenicHere.loading then return end -- you moved on meanwhile / already finished
    if got.sights and got.towns then
      scenicHereBuild(lat, lon, got.sights, got.towns, got.source)
      if got.slow and scenicHere.err then
        scenicHere.err = 'The BusQuest helper did not get the sights from OpenStreetMap in time (the server may be busy), and BeamNG.Earth\'s own places nearby were not enough for a route. The helper keeps working on it: press "Find scenic routes again" in a minute.'
      end
    end
  end
  local earthSights
  -- never wait forever: BeamNG.Earth's places after 25 s, whatever there is after 45 s (watchdog in onUpdate)
  scenicHere.watch = function(t)
    if gen ~= scenicHere.gen or not scenicHere.loading then return end
    if t >= 25 and not got.sights and not got.earthAsked then got.slow = true earthSights() end
    if t >= 45 then
      got.slow = got.slow or not got.sights
      got.sights = got.sights or {}
      got.source = got.source or 'earth'
      got.towns = got.towns or bundledTowns(lat, lon, 50)
      done()
    end
  end
  earthSights = function()
    if got.earthAsked then return end
    got.earthAsked = true
    local E = rawget(_G, 'beamngEarth_api')
    local okH, has = false, false
    if E and type(E.has) == 'function' then okH, has = pcall(E.has, 'places') end
    if not (okH and has) then got.sights, got.source = {}, 'earth' done() return end
    local okP, id = pcall(E.places, lat, lon, { radius = 3000, limit = 200, categories = { 'group:culture', 'group:park' } }, function(r)
      if type(r) ~= 'table' or got.sights then return end
      if r.pending and type(r.places) == 'table' and #r.places < 2 then return end -- the full answer follows (or the watchdog ends it)
      got.sights, got.source = S.fromEarthPlaces(r.places), 'earth'
      done()
    end)
    if not okP or not id then got.sights, got.source = {}, 'earth' done() end
  end
  local function bundledTownsHere() got.towns = got.towns or bundledTowns(lat, lon, 50) done() end
  if helperOn() then
    local H = helperMod()
    H.get('scenichere', ('/v1/scenic?lat=%s&lon=%s&km=35'):format(urlNum(lat), urlNum(lon)), function(data)
      if gen ~= scenicHere.gen then return end
      if data and data.state == 'ready' and type(data.places) == 'table' and #data.places >= 2 then
        if not got.sights or got.source ~= 'helper' then got.sights, got.source = S.clean(data.places), 'helper' end
        done()
      else earthSights() end
    end)
    H.get('scenictowns', ('/v1/towns?lat=%s&lon=%s&km=50'):format(urlNum(lat), urlNum(lon)), function(data)
      if gen ~= scenicHere.gen then return end
      if data and data.state == 'ready' and type(data.towns) == 'table' and #data.towns > 0 then
        -- the helper's towns plus the bundled ones (population helps to pick the bigger towns)
        local list = bundledTowns(lat, lon, 50)
        for _, t in ipairs(data.towns) do list[#list + 1] = t end
        got.towns = list done()
      else bundledTownsHere() end
    end)
  else
    earthSights()
    bundledTownsHere()
  end
end

function M.scenicHereSelect(id) scenicHere.id = id end

local function scenicHereSelected()
  for _, r in ipairs(scenicHere.routes or {}) do if r.listId == scenicHere.id then return r end end
  return nil
end

function M.startScenicHere(how)
  if job then msg('Finish or end your current job first.') return end
  if not isEarth() then msg(EARTH_ONLY:format('Scenic routes')) return end
  local a, why = earthReady()
  if not a then msg(why) return end
  local plan = scenicHereSelected()
  if not plan then msg(scenicHere.err or 'Pick a scenic route first.') return end
  startPlan(a, plan, 'scenic', nil, how == 'drive' and 'drive' or 'spawn')
end

local function scenicHereState()
  local list = {}
  for _, r in ipairs(scenicHere.routes or {}) do
    list[#list + 1] = { id = r.listId, name = r.scenicTitle, kind = r.kindName, km = math.floor(r.distanceKm + 0.5), nSights = r.nSights,
      start = r.start.name, finish = r.destination.name, sightNames = r.sightNames, description = r.description }
  end
  return { loading = scenicHere.loading, error = scenicHere.err, elapsed = scenicHere.loading and math.floor(scenicHere.elapsed or 0) or nil, source = scenicHere.source, routes = list, id = scenicHere.id,
    loaded = scenicHere.routes ~= nil }
end

local function localState()
  local p = localSel.plan
  return { error = localSel.err, stale = p ~= nil and localSel.km ~= selectedKm(), loading = localStops.loading,
    realStops = p and p.realStops or false, nRealStops = localStops.list and #localStops.list or nil,
    preview = p and { routeName = p.routeName, nStops = p.nStops, distanceKm = math.floor(p.distanceKm * 10 + 0.5) / 10,
      description = p.description, start = p.start.name, destination = p.destination.name } or nil }
end

local function cityBusState()
  local C = cityRoutes()
  if not C then return nil end
  local loc = locationMod() and locationMod().get() or {}
  local away = loc.onEarth and not loc.city -- on BeamNG.Earth, not in a city with bundled lines
  if not citySel.cityId or not C.getCity(citySel.cityId) then
    if C.getCity(C.NEARBY) then citySel.cityId = C.NEARBY
    elseif not away then citySel.cityId = C.defaultCity() end
  end
  local cityId = citySel.cityId
  local cities = C.cityList()
  for _, c in ipairs(cities) do c.inside = c.nearby or (loc.city ~= nil and loc.city.id == c.id) end
  local out = { cities = cities, cityId = cityId, routes = cityId and C.routeList(cityId) or {}, routeId = citySel.routeId,
    nearby = nearbyState(), isNearby = cityId == C.NEARBY, away = away or false }
  -- preview of the trip for the selected line + distance (cached; random line has no preview)
  if citySel.routeId and citySel.routeId ~= 'random' and C.getRoute(cityId, citySel.routeId) then
    local key = table.concat({ cityId, citySel.routeId, selectedKm() }, '|')
    if previewCache.key ~= key then
      previewCache.key = key
      previewCache.preview = C.previewOf((C.buildPlan(cityId, citySel.routeId, selectedKm(), 1)))
    end
    out.preview = previewCache.preview
  end
  local city = C.getCity(cityId)
  out.cityName = city and city.name or ''
  out['local'] = localState()
  return out
end

local function tourState()
  local T = tourRoutes()
  if not T then return nil end
  ensureTourStart()
  local opts = T.optionsFrom(tourSel.startId) or { directions = {}, destinations = {} }
  local out = { towns = T.towns(), startId = tourSel.startId, mode = tourSel.mode, dir = tourSel.dir,
    destId = tourSel.destId, roundTrip = tourSel.roundTrip, directions = opts.directions,
    destinations = opts.destinations, dirList = T.DIRECTIONS }
  local n = T.getNode(tourSel.startId)
  out.startName = n and n.name or ''
  if tourResult and tourResultKey == tourKey() then out.result = T.previewOf(tourResult) end
  out.regional = regionalState()
  return out
end

local function challengeState()
  local C = challengeRoutes()
  if not C then return nil end
  local L = locationMod() and locationMod().get() or {}
  local list, map = C.list(L.lat and { lat = L.lat, lon = L.lon } or nil)
  local out = { nearOnly = challengeSel.nearOnly, nearKm = CFG.challengeNearKm, hasPos = L.lat ~= nil, forceId = challengeSel.forceId, type = challengeSel.type,
    types = C.TYPES, list = list, map = map }
  if challengeResult and challengeKey == chKey() then out.result = C.previewOf(challengeResult) end
  return out
end

-- ---------------------------------------------------------------- BusQuest welcome menu (v1.1.0)
-- Shown automatically to new players (no career progress, welcome not closed before); returning
-- players keep the normal start and can open it from the phone menu. It never resets the career.
-- Starting somewhere = a careful move: BeamNG.Earth teleport (waits until the world has loaded) or a
-- map spawn point (spawn.safeTeleport), then optionally the bus replaces your vehicle in place.
local welcome = { open = nil, selectedId = nil, error = nil }
local move -- { phase, t, entry, bus, name }

-- an existing career: any completed job, a saved trip, Driver XP / level, a rated job, or the start menu used before.
-- (Travelling never changes the career: it lives in settings/busQuest/*.json, not in a place or a map.)
local function hasCareer()
  local S = savedTripMod()
  if ((stats.jobs or 0) + (stats.challenges or 0)) > 0 or (S and S.get() ~= nil) or settings.welcomeDone then return true end
  local CR, DS = careerMod(), skillMod()
  if CR then local ok, d = pcall(CR.load) if ok and d and ((d.xp or 0) > 0 or (d.jobs or 0) > 0) then return true end end
  if DS then local ok, p = pcall(DS.load) if ok and p and (p.jobs or 0) > 0 then return true end end
  return false
end

-- the career shown on the start menu, so it is clear that travelling keeps it
local function careerCard()
  local CR = careerMod()
  if not CR then return nil end
  local ok, u = pcall(CR.uiProfile)
  if not ok or not u then return nil end
  return { level = u.level, rank = u.rank, reputation = u.reputation, tier = u.tier, xp = u.xp, jobs = u.jobs }
end

local function welcomeVisible()
  if welcome.open == nil then welcome.open = not settings.welcomeDone and not hasCareer() end
  return welcome.open
end

function M.welcomeOpen() welcome.open, welcome.error = true, nil end
function M.welcomeClose()
  if move then return end
  welcome.open, welcome.error = false, nil
  if not settings.welcomeDone then settings.welcomeDone = true saveSettings() end
end

-- Autocomplete: called by the phone only when the search text changes; answers with 'BusQuestSearch'.
-- First at once from the bundled list (checked places, Natural Earth towns, this map's spawn points); then, when the
-- BusQuest helper runs and typing has paused, once more with the helper's worldwide OpenStreetMap search (Photon).
local lastSearch
local function onlineEntry(r, L)
  local e = { online = true, earth = true, name = r.name, region = r.region or '', country = r.country or '',
    lat = tonumber(r.lat), lon = tonumber(r.lon), kind = r.kind or 'town', kindName = r.kind or 'place' }
  e.playable = L and L.playable({ earth = true }) or isEarth()
  e.category = e.playable and 'earth' or 'needsEarth'
  return e
end
welcomeAskHelper = function(text)
  if not lastSearch or lastSearch.query ~= text then return end
  local L = startLocMod()
  helperMod().get('search', '/v1/search?limit=8&q=' .. urlText(text), function(data, err)
    if not lastSearch or lastSearch.query ~= text then return end -- an answer for older text
    local res = {}
    for k, v in pairs(lastSearch) do res[k] = v end
    res.online = {}
    if data and data.state == 'ready' then
      for _, r in ipairs(type(data.results) == 'table' and data.results or {}) do
        if type(r.name) == 'string' and tonumber(r.lat) and tonumber(r.lon) then table.insert(res.online, onlineEntry(r, L)) end
      end
      res.onlineState = 'ok'
    else
      res.onlineState, res.onlineError = 'error', err or (data and data.error) or 'no answer'
    end
    lastSearch = res
    guihooks.trigger('BusQuestSearch', res)
  end)
end
function M.welcomeSearch(text)
  local L = startLocMod()
  local res = L and L.search(text) or { query = text, results = {}, total = 0 }
  res.available = L and L.count() or 0
  res.online = {}
  local q = tostring(text or ''):gsub('^%s+', ''):gsub('%s+$', '')
  local H = helperMod()
  res.helper = H and H.status().state or 'off'
  if helperOn() and #q >= 2 then
    res.onlineState = 'loading'
    welcome.pendingQ, welcome.pendingT = text, 0.35 -- wait until typing pauses (fair use of the public search)
  else
    res.onlineState = helperOn() and 'idle' or 'off'
    welcome.pendingQ = nil
  end
  lastSearch = res
  guihooks.trigger('BusQuestSearch', res)
end

function M.welcomeSelect(id)
  local L = startLocMod()
  if L and L.get(id) then welcome.selectedId, welcome.error = id, nil end
end

-- picked from the worldwide online search (place data: OpenStreetMap via Photon, asked by the BusQuest helper)
function M.welcomeSelectOnline(name, region, country, lat, lon, kind)
  local L = startLocMod()
  local id = L and L.addOnline(name, region, country, lat, lon, kind)
  if id then welcome.selectedId, welcome.error = id, nil else welcome.error = 'That place could not be used. Pick another one.' end
end

-- After arriving at a searched place: move the vehicle to the nearest road wide enough for a bus,
-- facing along the road (game road network, map.getMap()). Returns true if a road was found.
local function snapToBusRoad(veh)
  if not veh then return false end
  local spot = busRoadSpot(veh:getPosition(), nil, 1500)
  if not spot then return false end
  local dir = spot.dir or vec3(0, 1, 0)
  local rot = quatFromDir(settings.flipSpawnHeading and dir or -dir, vec3(0, 0, 1))
  place(veh, spot.pos + vec3(0, 0, 0.2), rot)
  return true, spot.d
end

local function moveFail(text)
  move = nil
  welcome.error = text
  welcome.open = true
  msg(text, 6)
end

local move_wasCareer = false
local function moveDone()
  local name = move and move.name or 'here'
  local e = move and move.entry
  if e and e.lat and locationMod() and locationMod().addKnownPlace then
    locationMod().addKnownPlace({ name = e.name, region = e.region, country = e.country, lat = e.lat, lon = e.lon })
  end
  move = nil
  welcome.open, welcome.error = false, nil
  if not settings.welcomeDone then settings.welcomeDone = true saveSettings() end
  local L = locationMod()
  if L then L.force() end
  local c = careerCard()
  if move_wasCareer and c then
    msg(('You are now in %s. Your career continues: Level %d %s, reputation %d. Open Bus Jobs to pick a job.'):format(name, c.level, c.rank, c.reputation), 7)
  else
    msg(('Welcome to BusQuest! You start at %s. Open Bus Jobs on the phone to pick a job.'):format(name), 7)
  end
end

-- choice: 'selected' (the place picked in the search) | 'current' (stay where you are)
-- bus: true = the bus replaces your current vehicle at the start
function M.welcomeStart(choice, bus)
  if move then return end
  move_wasCareer = hasCareer()
  if job then moveFail('Finish your current job or use Return to Normal Driving first.') return end
  bus = bus == true or bus == 'true'
  if choice == 'current' then
    move = { phase = bus and 'bus' or 'done', t = 0, bus = bus,
      name = (locationMod() and locationMod().get().label) or 'your current location' }
    return
  end
  local L = startLocMod()
  local e = L and welcome.selectedId and L.get(welcome.selectedId)
  if not e then moveFail('Choose a location from the suggestions first.') return end
  move = { phase = 'start', t = 0, entry = e, bus = bus, name = e.name .. (e.country and (', ' .. e.country) or '') }
end

local function updateMove(dt)
  if not move then return end
  move.t = move.t + dt
  local e = move.entry
  if move.phase == 'start' then
    if e.earth then
      local a = api()
      if not isEarth() or not a then moveFail(('%s is a real-world place: load the BeamNG.Earth map to start there, or pick a spawn point of this map.'):format(e.name)) return end
      teleportedFlag = false
      local ok, terr = a.teleport(e.lat, e.lon, e.name)
      if not ok then moveFail(('Could not travel to %s (%s). Choose another location.'):format(e.name, tostring(terr))) return end
      move.phase, move.t = 'loading', 0
    else
      local veh = playerVeh()
      local obj = e.object and scenetree and scenetree.findObject and scenetree.findObject(e.object)
      if not veh then moveFail('Get in a vehicle first, then press Start Career again.') return end
      if not obj then moveFail(('The spawn point %s is not in this map any more. Choose another location.'):format(e.name)) return end
      local pos = obj:getPosition()
      local okR, rot = pcall(function() return quat(obj:getRotation()) end)
      if not okR or not rot then rot = headingRot(veh) end
      place(veh, vec3(pos.x, pos.y, pos.z), rot)
      move.phase, move.t = move.bus and 'bus' or 'settle', 0
    end
    return
  end
  if move.phase == 'loading' then -- wait until BeamNG.Earth has loaded the place (a load wait, not a gameplay timer)
    local a = api()
    local p = a and a.pose()
    local near = p and hav(p.lat, p.lon, e.lat, e.lon) < 300
    if (teleportedFlag or near) and a.ready() and move.t > 1.5 then
      move.phase, move.t = e.snap and 'road' or (move.bus and 'bus' or 'settle'), 0
    elseif move.t > CFG.teleportTimeout then
      moveFail(('BeamNG.Earth did not finish loading %s. Choose another location or try again.'):format(e.name))
    end
    return
  end
  if move.phase == 'road' then -- searched place: put the vehicle on the nearest bus-suitable road
    if move.t < 1.0 then return end -- give the road network a moment after loading
    local ok, found = pcall(snapToBusRoad, playerVeh())
    if not (ok and found) then
      msg(('No road wide enough for a bus was found near %s yet. You are where BeamNG.Earth put you; drive to a road before starting a job.'):format(e.name), 8)
    end
    move.phase, move.t = move.bus and 'bus' or 'settle', 0
    return
  end
  if move.phase == 'bus' then
    if move.t < 0.5 then return end
    local veh = spawnBus() -- replaces your vehicle where it stands (on the road the teleport put it on)
    if not veh then moveFail('Could not spawn the bus (' .. tostring(settings.busModel) .. '). You can still start without it.') return end
    move.phase, move.t = 'settle', 0
    return
  end
  if move.phase == 'settle' then
    if move.t >= 0.8 then moveDone() end
    return
  end
  if move.phase == 'done' then moveDone() end
end

local function welcomeState()
  local L = startLocMod()
  local sel = L and welcome.selectedId and L.get(welcome.selectedId)
  local loc = locationMod() and locationMod().get() or {}
  return {
    show = welcomeVisible(), hasCareer = hasCareer(), career = careerCard(), error = welcome.error,
    moving = move and { phase = move.phase, name = move.name } or nil,
    selected = sel and { id = sel.id, name = sel.name, spot = sel.spot, region = sel.region, country = sel.country,
      map = sel.map, modes = sel.modes, online = sel.online or false, snap = sel.snap or false, kind = sel.kind,
      playable = L.playable(sel), category = L.category(sel) } or nil,
    helper = helperMod() and helperMod().status().state or 'off',
    current = loc.label, mapName = loc.mapName, onEarth = loc.onEarth, available = L and L.count() or 0,
    jobRunning = job ~= nil, version = VERSION,
  }
end

-- ---------------------------------------------------------------- current location (v1.0.1)
-- When the map changes or you move / teleport far (location.lua), everything that depends on
-- where you are is rebuilt: generated tours and challenges, the City Bus preview, the tour's start
-- town (nearest town of the network, if you are in its area) and the City Bus city.
local function onLocationChanged(loc)
  tourResult, tourResultKey = nil, nil
  challengeResult, challengeKey = nil, nil
  previewCache.key, previewCache.preview = nil, nil
  localSel.plan, localSel.err, localSel.km = nil, nil, nil -- a local route belongs to the old place
  regionalSel.towns, regionalSel.plan, regionalSel.err = nil, nil, nil
  sightsSel.sights, sightsSel.plan, sightsSel.err = nil, nil, nil
  scenicHere.routes, scenicHere.id, scenicHere.err, scenicHere.at, scenicHere.loading = nil, nil, nil, nil, false
  scenicHere.gen = scenicHere.gen + 1
  local C = cityRoutes()
  -- the real lines around you stay while you are still among their stops (driving across town is not a new place)
  local keep = C and C.nearbyKm and nearbySel.state == 'ready' and loc.lat and C.nearbyKm(loc.lat, loc.lon) <= CFG.nearbyKeepKm
  if keep then
    nearbySel.at = loc.version
    if loc.earthPlace and loc.earthPlace.place then C.setNearbyName(loc.earthPlace.place) end
  else
    if C and C.setNearby then C.setNearby(nil) end
    nearbySel.state, nearbySel.n, nearbySel.at = 'idle', 0, nil
    if C and citySel.cityId == C.NEARBY then citySel.cityId, citySel.routeId = nil, 'random' end
  end
  if job then return end -- a running job keeps its own route
  if loc.tour and loc.tour.inside and loc.tour.nearestTown then tourSel.startId = loc.tour.nearestTown end
  if loc.city then citySel.cityId = loc.city.id
  elseif keep then citySel.cityId = C.NEARBY
  elseif C and citySel.cityId and C.getCity(citySel.cityId) and not C.getCity(citySel.cityId).dynamic then
    citySel.cityId, citySel.routeId = nil, 'random' -- a bundled city you are not in is not "your" city any more
  end
  log('I', LOG, 'location: ' .. tostring(loc.label))
end

-- The mod's route areas and how far away they are (for the phone)
local function locationState()
  local L = locationMod()
  if not L then return nil end
  local loc = L.get()
  local out = { label = loc.label, mapName = loc.mapName, onEarth = loc.onEarth, version = loc.version,
    country = loc.country, region = loc.region,
    cityInside = loc.city ~= nil or nearbySel.state == 'ready', cityName = loc.city and loc.city.name or nil,
    nearbyLines = nearbySel.state == 'ready' and nearbySel.n or 0,
    tourInside = loc.tour and loc.tour.inside or false, tourKm = loc.tour and loc.tour.km and math.floor(loc.tour.km + 0.5) or nil,
    tourRegion = loc.tour and loc.tour.region, tourCountry = loc.tour and loc.tour.country, cities = {},
    lat = loc.lat, lon = loc.lon, isEarth = isEarth() }
  for _, c in ipairs(loc.cities or {}) do
    table.insert(out.cities, { name = c.name, country = c.country, km = math.floor(c.km + 0.5), inside = c.inside })
  end
  return out
end

-- passengers on board as the player sees them during timed boarding
shownOnboard = function()
  local b = job and job.boarding
  if not b then return job and job.onboard or 0 end
  return b.start - b.offDone + b.onDone
end

-- countdown "you can drive in N s" + who is in each door right now
local function boardingState()
  local b = job and job.boarding
  if not b then return nil end
  local P = passengersMod()
  local function who(list, i, t, key)
    local px = list[i]
    if not px then return nil end
    local ty = P and P.TYPES[px.type] or { name = px.type, icon = '🧑' }
    local total = px[key] * b.mult
    return { icon = ty.icon, name = ty.name, total = math.floor(total * 10 + 0.5) / 10, left = math.max(0, math.ceil(total - t)),
      pct = total > 0 and math.min(100, math.floor(t / total * 100)) or 100 }
  end
  local left, eta = boardingLeft(b)
  local queue = {}
  for i = b.iOn + 1, math.min(#b.on, b.iOn + 5) do
    local ty = P and P.TYPES[b.on[i].type] or { icon = '🧑', name = b.on[i].type }
    table.insert(queue, { icon = ty.icon, name = ty.name, s = math.floor(b.on[i].board * b.mult * 10 + 0.5) / 10 })
  end
  if b.ticketed then
    local q = {}
    for i = b.qi, math.min(#b.queue, b.qi + 4) do
      local ty = P and P.TYPES[b.queue[i].type] or { icon = '🧑', name = b.queue[i].type }
      q[#q + 1] = { icon = ty.icon, name = ty.name, s = math.floor(b.queue[i].board * b.mult * 10 + 0.5) / 10 }
    end
    local r = b.request
    local rty = r and (P and P.TYPES[r.type] or { icon = '🧑', name = r.type }) or nil
    return { ticketed = true, driveIn = math.ceil(eta), left = left, front = who(b.on, b.iOn, b.tOn, 'board'), rear = who(b.off, b.iOff, b.tOff, 'alight'),
      waitingOn = math.max(0, #b.queue - b.qi + 1) + 1, waitingOff = math.max(0, #b.off - b.iOff + 1), queue = q,
      ticket = r and { num = ('%03d'):format(r.id), icon = rty.icon, name = rty.name, dest = r.destinationName } or nil, full = false }
  end
  return { driveIn = math.ceil(eta), left = left, front = who(b.on, b.iOn, b.tOn, 'board'), rear = who(b.off, b.iOff, b.tOff, 'alight'),
    waitingOn = math.max(0, #b.on - b.iOn + 1), waitingOff = math.max(0, #b.off - b.iOff + 1), queue = queue,
    full = (b.start - b.offDone + b.onDone) >= job.capacity and b.iOn <= #b.on }
end

-- seat map: one icon per passenger on board as seen right now (max 120 shown)
local function seatIcons()
  if not job or not job.roster then return nil end
  local P = passengersMod()
  local pending = {}
  local b = job.boarding
  if b then for i = b.iOn, #b.on do pending[b.on[i]] = true end end
  local out = {}
  for _, px in ipairs(job.roster) do
    if not pending[px] and #out < 120 then out[#out + 1] = (P and P.TYPES[px.type] and P.TYPES[px.type].icon) or '🧑' end
  end
  if b then for i = b.iOff, #b.off do if #out < 120 then out[#out + 1] = (P and P.TYPES[b.off[i].type] and P.TYPES[b.off[i].type].icon) or '🧑' end end end
  return out
end

-- ---------------------------------------------------------------- ticket machine (BusQuestTickets app)
-- Everything is decided here; the app only shows this state and sends button presses, each checked against
-- the running job (token), the passenger waiting right now (id) and the route (valid stop ahead).
local function ticketState()
  local TK, P = ticketsMod(), passengersMod()
  local st = { enabled = settings.passengerMode == 'ticketed', active = false, fare = CFG.fare }
  if not job then return st end
  st.inJob = true
  if not job.ticketed then
    st.note = st.enabled and 'This job uses the default passenger system (tickets start with your next City Bus or Bus Tour job).' or nil
    return st
  end
  local first, last = job.stops[1], job.stops[#job.stops]
  st.active = job.phase == 'driving'
  st.token = job.ticketToken
  st.line = { ref = job.route.ref or '', color = job.route.color, from = first and first.name or '', to = job.route.destination or (last and last.name) or '' }
  st.stop = job.stops[job.idx] and job.stops[job.idx].name or ''
  st.nextStop = st.stop
  st.onboard, st.capacity = shownOnboard(), job.capacity
  st.totals = job.tickets
  st.doorsOpen = job.doorsOpen == true
  st.last = job.lastTicket
  local b = job.boarding
  if b and b.ticketed then
    st.atStop = true
    st.waiting = math.max(0, #b.queue - b.qi + 1)
    st.alighting = math.max(0, #b.off - b.iOff + 1)
    local w = b.on[b.iOn]
    if w then
      local ty = P and P.TYPES[w.type] or { name = w.type, icon = '🧑' }
      st.walking = { num = ('%03d'):format(w.id), icon = ty.icon, name = ty.name, dest = w.destinationName }
    end
    local r = b.request
    if r and TK then
      local ty = P and P.TYPES[r.type] or { name = r.type, icon = '🧑' }
      local opts, nValid = TK.options(job.stops, r.boardingStopIndex, r.requestedStopIndex)
      local found = false
      for _, o in ipairs(opts) do if o.idx == r.selected then found = true end end
      if not found then r.selected = r.requestedStopIndex end
      st.request = { id = r.id, num = ('%03d'):format(r.id), icon = ty.icon, typeName = ty.name,
        requested = r.requestedStopIndex, requestedName = job.stops[r.requestedStopIndex].name,
        selected = r.selected, options = opts, more = math.max(0, nValid - #opts), fare = CFG.fare }
    end
  else
    st.atStop = job.proc ~= nil
  end
  return st
end

pushTickets = function()
  if not guihooks then return end
  local ok, st = pcall(ticketState)
  if ok then guihooks.trigger('BusQuestTickets', st) end
end

function M.ticketState() pushTickets() end

-- the passenger the driver is serving right now, if (token, id) still names them
local function ticketRequest(token, pid)
  local b = job and job.boarding
  if not job or not job.ticketed or not b or not b.ticketed or not b.request then return nil end
  if tostring(token) ~= tostring(job.ticketToken) then return nil end -- a request from an earlier job / stale page
  if tonumber(pid) ~= b.request.id then return nil end            -- already served (double click) or someone else
  return b.request, b
end

-- choose another stop on the machine (must be ahead of where the passenger boards)
function M.ticketSelect(token, pid, destIdx)
  local r = ticketRequest(token, pid)
  local TK = ticketsMod()
  if r and TK and TK.isValidDestination(job.stops, r.boardingStopIndex, destIdx) then r.selected = math.floor(tonumber(destIdx)) end
  pushTickets()
end

-- issue the ticket: the passenger may board (they count as on board once they have walked in)
function M.ticketIssue(token, pid, destIdx)
  local r, b = ticketRequest(token, pid)
  local TK = ticketsMod()
  if not r or not TK or r.ticketIssued then pushTickets() return false end
  local d = tonumber(destIdx) or r.selected or r.requestedStopIndex
  if not TK.isValidDestination(job.stops, r.boardingStopIndex, d) then
    msg('That stop is not on the way for this passenger.', 3)
    pushTickets()
    return false
  end
  d = math.floor(d)
  r.ticketIssued = true
  r.destinationStopIndex, r.destinationName = d, job.stops[d].name
  local wrong = d ~= r.requestedStopIndex
  job.tickets.issued = job.tickets.issued + 1
  if wrong then job.tickets.wrong = job.tickets.wrong + 1 end
  job.earnings = job.earnings + CFG.fare -- the fare, once, with the ticket
  b.request = nil
  table.insert(b.on, r)
  job.lastTicket = { num = ('%03d'):format(r.id), result = wrong and 'wrong' or 'issued', dest = r.destinationName,
    requested = job.stops[r.requestedStopIndex].name }
  pushTickets()
  return true
end

-- refuse the passenger: they stay at the stop
function M.ticketReject(token, pid)
  local r, b = ticketRequest(token, pid)
  if not r then pushTickets() return false end
  b.request = nil
  job.tickets.rejected = job.tickets.rejected + 1
  job.lastTicket = { num = ('%03d'):format(r.id), result = 'rejected', dest = r.destinationName }
  pushTickets()
  return true
end

local function buildState()
  local a, why = earthReady()
  earthMsg = a and 'Connected' or why
  local cb = cityBusState()
  local s = {
    city = cb and cb.cityName or '', earthOk = a ~= nil, earthMsg = earthMsg, location = locationState(), welcome = welcomeState(),
    busLookSaved = (function() local ok, L = pcall(getLook) return ok and L ~= nil end)(),
    wayline = { installed = (function() local W = waylineMod() local ok, r = pcall(function() return W and W.installed() end) return ok and r or false end)() },
    cityBus = cb, tour = tourState(), challenge = challengeState(), routes = cb and cb.routes or {}, stats = stats, settings = settings, summary = lastSummary, scenic = scenicState(),
    achievements = achievementsMod() and achievementsMod().uiState(stats, stats.damageTracked == true) or nil,
    storedCar = storedCar and { model = storedCar.model, stop = storedCar.stop } or nil, savedTrip = (savedTripMod() and savedTripMod().summary()) or nil,
    clock = os.date('%H:%M'), sights = sightsState(), scenicHere = scenicHereState(),
    profile = skillMod() and skillMod().uiProfile() or nil,
    career = careerMod() and careerMod().uiProfile() or nil,
    tourBus = (function()
      local TB = tourBusMod()
      if not TB then return nil end
      local okU, list = pcall(TB.uiState, settings.tourBus, settings.tourBusConfig)
      local m, _, note = jobBus('tour')
      return { list = okU and list or {}, selected = settings.tourBus, config = settings.tourBusConfig, folder = settings.tourBusFolder,
        using = m, note = note, normal = settings.busModel, all = settings.tourBusAll }
    end)(),
    helper = helperMod() and { state = helperMod().status().state, version = helperMod().status().version, port = helperMod().port() } or { state = 'off' },
  }
  if job then
    -- only a window of stops: long routes can have 1000+ stops
    local stops = {}
    local from = math.max(1, job.idx - CFG.uiStopsBefore)
    local to = math.min(#job.stops, math.max(job.idx, 2) + CFG.uiStopsAfter)
    for i = from, to do
      local st = job.stops[i]
      table.insert(stops, { n = i - 1, name = st.name, done = st.done, current = (i == job.idx and job.phase == 'driving'),
        first = i == 1, last = i == #job.stops })
    end
    local nextStop = job.stops[job.idx]
    s.job = {
      ref = job.route.ref, destination = job.route.destination, color = job.route.color, routeName = job.route.name,
      headsign = nextStop and nextStop.headsign or job.route.destination,
      phase = job.phase, stops = stops, idx = job.idx, total = #job.stops - 1,
      notInService = job.phase == 'driving' and job.idx == 1 and job.mode ~= 'challenge', spawnName = job.spawn and job.spawn.name or nil,
      ownVehicle = job.ownVehicle or false,
      nextPass = nextStop and nextStop.pass or false,
      canSkip = (nextStop and nextStop.pass and job.mode == 'scenic' and job.phase == 'driving' and job.idx < #job.stops) or false,
      procOn = usesProcedure() and true or false, doorWarnings = job.doorWarnings, doorsOpen = job.doorsOpen,
      proc = job.proc and { step = job.proc.step, next = PROC_NEXT[job.proc.step], off = job.proc.off, on = job.proc.on } or nil,
      capacity = job.capacity, seatsFree = math.max(0, job.capacity - shownOnboard()),
      onboardShown = shownOnboard(), boarding = boardingState(), seats = seatIcons(),
      seated = job.seated and { shown = job.seated.shown, seats = job.seated.seats } or nil,
      seatSystem = job.seated ~= false and job.seated ~= nil, seatsOn = settings.seatPassengers,
      boardedTotal = job.boardedTotal, leftTotal = job.leftTotal, lastExchange = job.lastExchange,
      served = servedCount(), moreBefore = from > 1, moreAfter = to < #job.stops,
      next = nextStop and nextStop.name or '',
      dist = job.dist and math.floor(job.dist + 0.5) or nil,
      kmLeft = job.kmLeft and math.floor(job.kmLeft * 10 + 0.5) / 10 or job.plan.distanceKm,
      plannedKm = math.floor(job.plan.distanceKm * 10 + 0.5) / 10,
      onboard = job.onboard, earnings = job.earnings, ticketed = job.ticketed or false, tickets = job.tickets,
      inBus = job.inBus ~= false, harsh = job.harsh, stopRadius = job.stopRadius, mode = job.mode,
    }
  end
  local t = tripState()
  if t then s.trip = t.snapshot(true) end -- without the stop list (can be 1000+ stops); not shown yet
  local d = distanceSel()
  if d then s.distance = d.uiState() end
  local bc = busControls()
  if bc then local ok, st = pcall(bc.uiState, playerVeh()) if ok then s.controls = st end end
  -- passenger capacity of the bus you are in (or the bus the next job will use)
  local model = (bc and playerVeh()) and bc.modelOf(playerVeh()) or settings.busModel
  local cap, src = capacityOf(model)
  s.passengers = { model = model, capacity = cap, source = src }
  s.version = VERSION
  return s
end

function M.requestState() guihooks.trigger('BusQuestState', buildState()) end

-- ---------------------------------------------------------------- hooks
function M.onExtensionLoaded()
  math.randomseed(os.time())
  loadSettings()
  local TB = tourBusMod()
  if TB and settings.tourBus ~= '' then
    if not TB.entry(settings.tourBus) then settings.tourBus = '' -- that optional bus is no longer listed
    else TB.setOverride(settings.tourBus, settings.tourBusFolder) end
  end
  -- career progression: an old career without it starts at level 1, 0 XP, 500 reputation, with its totals kept
  local CR = careerMod()
  if CR then
    CR._reset()
    pcall(CR.load, stats)
    local okS, cs = pcall(CR.statsFor)
    if okS then for k, v in pairs(cs) do stats[k] = v end end
  end
  -- achievements already earned by the saved career (e.g. after an update): recorded, paid once
  local A = achievementsMod()
  if A then
    local ok, new = pcall(A.check, stats)
    if ok and #new > 0 then
      for _, n in ipairs(new) do
        stats.earnings = stats.earnings + n.reward
        stats.achievementMoney = (stats.achievementMoney or 0) + n.reward
      end
      saveStats()
    end
  end
  hookEarth()
  log('I', LOG, 'BusQuest (BusQuest) ' .. VERSION .. ' loaded')
end

function M.onExtensionUnloaded()
  pcall(unhookEarthGpsMessage)
  if job then pcall(saveTrip, true) end
  local a = api()
  if a then for _, h in ipairs(apiHandles) do pcall(a.off, h) end end
  apiHandles = {}
end

-- the BusQuest Messages app is on screen (called by the app every few seconds)
function M.toastAlive() toastSeen = toastClock end

-- BeamNG.Earth's GPS says "Arrived: <stop>" (gps.lua, ui_message category 'beamngEarthGps') when you reach the stop
-- BusQuest set as its destination. During a BusQuest job, with the Messages app on screen, that message is shown
-- there too (BusQuest style, once) instead of as a grey box. Everything else, and everything outside a job, passes
-- through unchanged; the original function is put back when BusQuest unloads.
local uiMessageOrig = nil
local function hookEarthGpsMessage()
  if uiMessageOrig or type(rawget(_G, 'ui_message')) ~= 'function' then return end
  local orig = rawget(_G, 'ui_message')
  uiMessageOrig = orig
  rawset(_G, 'ui_message', function(text, secs, category, ...)
    if category == 'beamngEarthGps' and job and guihooks and toastClock - toastSeen < 6 and type(text) == 'string' then
      toastId = toastId + 1
      local okT = pcall(guihooks.trigger, 'BusQuestToast', { id = toastId, text = text, secs = secs or 5, kind = 'route' })
      if okT then return end
    end
    return orig(text, secs, category, ...)
  end)
end
unhookEarthGpsMessage = function()
  if uiMessageOrig then rawset(_G, 'ui_message', uiMessageOrig) uiMessageOrig = nil end
end

function M.onUpdate(dtReal, dtSim)
  toastClock = toastClock + (dtReal or 0)
  if not uiMessageOrig then pcall(hookEarthGpsMessage) end
  hookEarth()
  local SE = seatsMod()
  if SE then pcall(SE.tick, dtReal) end
  if move then local okM, errM = pcall(updateMove, dtReal) if not okM then moveFail('Could not start there: ' .. tostring(errM)) end end
  local L = locationMod()
  if L then
    local okL, changed = pcall(L.update, dtReal, locTeleported)
    locTeleported = false
    if okL and changed then pcall(onLocationChanged, L.get()) end
  end
  local a = api()
  if job and a then
    local ok, err = pcall(updateJob, dtSim or dtReal, a)
    if not ok then log('E', LOG, 'update error: ' .. tostring(err)) end
    if job and job.boarding then local okB, errB = pcall(updateBoarding, dtSim or dtReal) if not okB then log('E', LOG, 'boarding: ' .. tostring(errB)) job.boarding = nil end end
    if job and job.phase == 'driving' then pcall(syncSeats, dtReal) end
    if job then pcall(syncTrip) end
    if job then pcall(saveTrip) end
    if job then local okS, errS = pcall(sampleData, dtSim or dtReal) if not okS then log('E', LOG, 'data: ' .. tostring(errS)) end end
    if job then pcall(drawMarkers, a) end
  end
  if nearbySel.state == 'loading' then nearbySel.elapsed = (nearbySel.elapsed or 0) + dtReal end
  if scenicHere.loading and scenicHere.watch then
    scenicHere.elapsed = (scenicHere.elapsed or 0) + dtReal
    pcall(scenicHere.watch, scenicHere.elapsed)
  end
  if welcome.pendingQ then
    welcome.pendingT = welcome.pendingT - dtReal
    if welcome.pendingT <= 0 then local q = welcome.pendingQ welcome.pendingQ = nil pcall(welcomeAskHelper, q) end
  end
  uiTimer = uiTimer + dtReal
  if uiTimer >= 1 / CFG.uiHz then
    uiTimer = 0
    if not job and isEarth() then pcall(M.loadNearbyLines) end
    local ok, st = pcall(buildState)
    if ok then guihooks.trigger('BusQuestState', st) else log('E', LOG, 'state error: ' .. tostring(st)) end
    if settings.passengerMode == 'ticketed' or (job and job.ticketed) or ticketsShownActive then
      ticketsShownActive = job ~= nil and job.ticketed == true
      pushTickets()
    end
  end
end

function M.onClientEndMission()
  if job then pcall(saveTrip, true) end -- leaving the map / quitting keeps the trip
  job = nil
end

return M
