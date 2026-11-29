-- BusQuest — trip state
-- Single place that holds the current trip: mode, route, start, destination,
-- current stop, passengers, capacity, progress and active state.
-- Loaded as extension 'busQuest_tripState'. No gameplay logic lives here.

local M = {}

local LOG = 'busQuest.trip'

M.MODES = { city = 'City Bus', tour = 'Bus Tour', challenge = 'Bus Challenge', scenic = 'Scenic Tour' }

-- idle      no trip
-- preparing teleporting / spawning the bus
-- atStop    standing at a stop (boarding, alighting)
-- driving   on the way to the current stop
-- finished  last stop served
M.STATUS = { idle = true, preparing = true, atStop = true, driving = true, finished = true }

local DEFAULT_CAPACITY = 70

local trip -- nil when there is no trip

-- ---------------------------------------------------------------- helpers
local function clampInt(n, lo, hi)
  n = math.floor((tonumber(n) or 0) + 0.5)
  if n < lo then n = lo end
  if hi and n > hi then n = hi end
  return n
end

local function place(p)
  if type(p) ~= 'table' then return nil end
  return { name = tostring(p.name or '?'), lat = tonumber(p.lat), lon = tonumber(p.lon) }
end

local function copy(t)
  if type(t) ~= 'table' then return t end
  local o = {}
  for k, v in pairs(t) do o[k] = copy(v) end
  return o
end

local function stopsServed()
  local n = 0
  for i = 2, #trip.stops do if trip.stops[i].done then n = n + 1 end end
  return n
end

-- ---------------------------------------------------------------- create / clear
-- opts: mode, routeId, routeRef, routeName, routeColor, stops = { {name,lat,lon}, ... },
--       capacity, passengers, plannedKm
-- Stop 1 is the starting location, the last stop is the destination.
function M.newTrip(opts)
  opts = opts or {}
  if not M.MODES[opts.mode] then return nil, 'unknown mode: ' .. tostring(opts.mode) end
  if type(opts.stops) ~= 'table' or #opts.stops < 2 then return nil, 'a trip needs at least 2 stops' end

  local stops = {}
  for i, s in ipairs(opts.stops) do
    local p = place(s)
    p.done = false
    stops[i] = p
  end

  local capacity = clampInt(opts.capacity or DEFAULT_CAPACITY, 1)
  trip = {
    mode = opts.mode,
    route = { id = opts.routeId, ref = opts.routeRef, name = opts.routeName, color = opts.routeColor },
    start = copy(stops[1]),
    destination = copy(stops[#stops]),
    stops = stops,
    currentStop = 1,
    capacity = capacity,
    passengers = clampInt(opts.passengers or 0, 0, capacity),
    distanceKm = 0,
    plannedKm = tonumber(opts.plannedKm) or 0,
    selectedDistance = copy(opts.selectedDistance), -- { category, km, ... } from busQuest_distance
    status = 'preparing',
    active = true,
  }
  log('I', LOG, ('new %s trip: %s → %s, %d stops'):format(opts.mode, trip.start.name, trip.destination.name, #stops))
  return true
end

function M.clear()
  trip = nil
end

-- ---------------------------------------------------------------- read
function M.hasTrip() return trip ~= nil end
function M.isActive() return trip ~= nil and trip.active end

function M.getProgress()
  if not trip then return nil end
  local total = #trip.stops - 1
  local served = stopsServed()
  return {
    stopsServed = served,
    stopsTotal = total,
    fraction = total > 0 and served / total or 0,
    distanceKm = trip.distanceKm,
    plannedKm = trip.plannedKm,
  }
end

-- Plain-table copy for the UI and (later) for saving.
-- noStops = true leaves out the stop list (long routes have 1000+ stops).
function M.snapshot(noStops)
  if not trip then return nil end
  local stops = trip.stops
  if noStops then trip.stops = nil end
  local s = copy(trip)
  trip.stops = stops
  local cur = stops[trip.currentStop]
  s.currentStopName = cur and cur.name or ''
  s.nStops = #stops
  s.progress = M.getProgress()
  s.modeName = M.MODES[trip.mode]
  return s
end

M.get = M.snapshot

-- ---------------------------------------------------------------- write
function M.setStatus(status)
  if not trip or not M.STATUS[status] then return false end
  trip.status = status
  if status == 'finished' then trip.active = false end
  return true
end

-- Inactive trips keep all their data (used later by "Return to Normal Driving").
function M.setActive(on)
  if not trip then return false end
  trip.active = on and true or false
  return true
end

function M.setCurrentStop(i)
  if not trip then return false end
  trip.currentStop = clampInt(i, 1, #trip.stops)
  return true
end

function M.markStopDone(i)
  if not trip or not trip.stops[i] then return false end
  trip.stops[i].done = true
  return true
end

function M.setCapacity(n)
  if not trip then return false end
  trip.capacity = clampInt(n, 1)
  trip.passengers = math.min(trip.passengers, trip.capacity)
  return true
end

-- Always kept between 0 and capacity.
function M.setPassengers(n)
  if not trip then return false end
  trip.passengers = clampInt(n, 0, trip.capacity)
  return trip.passengers
end

function M.setDistanceKm(km)
  if not trip then return false end
  trip.distanceKm = math.max(0, tonumber(km) or 0)
  return true
end

-- ---------------------------------------------------------------- testing
-- Console: dump(busQuest_tripState.get())
function M.debugPrint()
  if not trip then log('I', LOG, 'no trip') return 'no trip' end
  local p = M.getProgress()
  local line = ('%s | %s %s | %s → %s | stop %d/%d (%s) | passengers %d/%d | %d/%d served, %.2f km | %s, active=%s'):format(
    M.MODES[trip.mode], tostring(trip.route.ref), tostring(trip.route.name), trip.start.name, trip.destination.name,
    trip.currentStop, #trip.stops, trip.stops[trip.currentStop].name, trip.passengers, trip.capacity,
    p.stopsServed, p.stopsTotal, p.distanceKm, trip.status, tostring(trip.active))
  log('I', LOG, line)
  return line
end

-- Console: busQuest_tripState.selfTest()  — only when no trip is running.
function M.selfTest()
  if trip then return 'skipped: a trip is running' end
  local fails = {}
  local function check(ok, what) if not ok then table.insert(fails, what) end end
  local stops = { { name = 'A', lat = 0, lon = 0 }, { name = 'B', lat = 0, lon = 0.01 }, { name = 'C', lat = 0, lon = 0.02 } }

  check(M.newTrip({ mode = 'bad', stops = stops }) == nil, 'rejects unknown mode')
  check(M.newTrip({ mode = 'city', stops = { stops[1] } }) == nil, 'rejects < 2 stops')
  check(M.newTrip({ mode = 'city', stops = stops, capacity = 50 }) == true, 'creates trip')
  check(M.isActive() and trip.status == 'preparing', 'starts active + preparing')
  check(trip.start.name == 'A' and trip.destination.name == 'C', 'start / destination')
  check(M.setPassengers(80) == 50, 'passengers capped at capacity')
  check(M.setPassengers(-5) == 0, 'passengers never negative')
  M.setPassengers(40); M.setCapacity(30)
  check(trip.passengers == 30, 'lower capacity caps passengers')
  M.setCurrentStop(99)
  check(trip.currentStop == 3, 'current stop clamped')
  M.markStopDone(2)
  check(M.getProgress().stopsServed == 1 and M.getProgress().stopsTotal == 2, 'progress counts')
  M.setActive(false)
  check(M.hasTrip() and not M.isActive(), 'inactive keeps trip')
  M.setActive(true); M.setStatus('finished')
  check(not M.isActive(), 'finished is inactive')
  M.clear()
  check(not M.hasTrip(), 'clear')

  local res = #fails == 0 and 'tripState selfTest: all passed' or ('tripState selfTest FAILED: ' .. table.concat(fails, ', '))
  log(#fails == 0 and 'I' or 'E', LOG, res)
  return res
end

function M.onClientEndMission() trip = nil end

return M
