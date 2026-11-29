-- BusQuest — saved trip (stage 10)
-- One saved trip at a time, in settings/busQuest/savedTrip.json (survives game restarts).
-- Only plain trip data is stored (mode, route, stops, progress, passengers, distance, stop
-- procedure). Vehicles, door positions and the exact place on the road are NOT stored: BeamNG
-- has no reliable way for a mod to restore them, so a resumed trip starts at a bus stop instead.
-- Loaded as extension 'busQuest_savedTrip'.

local M = {}

local FILE = '/settings/busQuest/savedTrip.json'
M.FORMAT = 1

-- job fields that are saved (everything else is rebuilt when the trip is resumed)
local KEEP = { 'mode', 'stopRadius', 'challengeId', 'challengeInfo', 'route', 'plan', 'stops', 'cum', 'idx',
  'elapsed', 'onboard', 'boardedTotal', 'leftTotal', 'earnings', 'harsh', 'doorWarnings', 'lastExchange',
  'capacity', 'busModel', 'odometer', 'ownVehicle', 'selectedDistance', 'mapId', 'skipped', 'skill', 'vip',
  'ticketed', 'nextPid', 'tickets' }

local cached -- last read / written data (nil = no saved trip)
local loaded = false

local function copy(v)
  if type(v) ~= 'table' then return v end
  local t = {}
  for k, x in pairs(v) do t[k] = copy(x) end
  return t
end

-- Turn the running job into saveable data. pose = { lat, lon } of the player (optional, info only).
function M.fromJob(job, pose)
  local d = { format = M.FORMAT, savedAt = os.time() }
  for _, k in ipairs(KEEP) do d[k] = copy(job[k]) end
  d.proc = job.proc and { step = job.proc.step == 'boarding' and 'boarded' or job.proc.step, off = job.proc.off, on = job.proc.on } or nil
  -- realistic tickets: every passenger on board with their ticket (id, type, boarding stop, destination).
  -- A stop in progress is saved as finished ('boarded'): those who already have a ticket and are walking in
  -- are saved as on board; those still queuing without a ticket simply stay at the stop (never duplicated).
  if job.ticketed then
    local list = {}
    for _, p in ipairs(job.roster or {}) do list[#list + 1] = copy(p) end
    local b = job.boarding
    if b and b.ticketed then for i = b.iOn, #b.on do list[#list + 1] = copy(b.on[i]) end end
    for _, p in ipairs(list) do p.selected = nil end
    d.roster = list
    d.onboard = #list
  end
  d.doorsOpen = job.doorsOpen == true
  if pose then d.pose = { lat = pose.lat, lon = pose.lon } end
  return d
end

-- Basic checks so a broken or old file never starts a broken trip.
function M.valid(d)
  if type(d) ~= 'table' or d.format ~= M.FORMAT then return false, 'saved trip has an unknown format' end
  if type(d.stops) ~= 'table' or #d.stops < 2 then return false, 'saved trip has no stops' end
  if type(d.idx) ~= 'number' or d.idx < 1 or d.idx > #d.stops then return false, 'saved trip has a bad current stop' end
  for _, s in ipairs(d.stops) do
    if type(s.lat) ~= 'number' or type(s.lon) ~= 'number' then return false, 'saved trip has a stop without position' end
  end
  if type(d.route) ~= 'table' or type(d.plan) ~= 'table' then return false, 'saved trip has no route' end
  d.onboard = math.max(0, math.floor(tonumber(d.onboard) or 0))
  d.capacity = math.max(1, math.floor(tonumber(d.capacity) or 70))
  if d.onboard > d.capacity then d.onboard = d.capacity end
  return true
end

function M.get()
  if not loaded then
    loaded = true
    local ok, t = pcall(jsonReadFile, FILE)
    cached = (ok and type(t) == 'table' and M.valid(t)) and t or nil
  end
  return cached
end

function M.save(d)
  cached, loaded = d, true
  local ok = pcall(jsonWriteFile, FILE, d, true)
  return ok
end

function M.delete()
  cached, loaded = nil, true
  pcall(jsonWriteFile, FILE, {}, true) -- an empty file = no saved trip
end

-- Short summary for the phone.
function M.summary()
  local d = M.get()
  if not d then return nil end
  local served = 0
  for i = 2, #d.stops do if d.stops[i].done then served = served + 1 end end
  local cur = d.stops[d.idx]
  return {
    mode = d.mode, routeName = d.route.name, ref = d.route.ref, color = d.route.color,
    city = d.plan.cityName, start = d.plan.startName, destination = d.plan.destName or d.route.destination,
    currentStop = cur and cur.name or '', served = served, total = #d.stops - 1,
    onboard = d.onboard, capacity = d.capacity, km = (d.odometer or 0) / 1000, plannedKm = d.plan.distanceKm,
    selectedDistance = d.selectedDistance, procStep = d.proc and d.proc.step or nil,
    savedAt = d.savedAt and os.date('%d.%m %H:%M', d.savedAt) or '',
  }
end

function M.onExtensionLoaded() loaded = false M.get() end

return M
