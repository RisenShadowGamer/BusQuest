-- BusQuest — passenger system
-- * Capacity per bus model. BeamNG has no documented way to read a vehicle's seat count, so
--   capacity is CONFIGURABLE, in this order:
--     1. your setting on the phone (settings/busQuest/passengers.json)
--     2. "capacity" for that model in gameplay/busQuest/vehicles.json
--     3. "defaultCapacity" in vehicles.json (70)
-- * At each stop some passengers leave and some board. The count is always 0..capacity.
-- * No timers: the exchange happens at the stop event (stop procedure step 4, or stopping
--   when the procedure is off).
-- Loaded as extension 'busQuest_passengers'.

local M = {}

local LOG = 'busQuest.passengers'
local CONFIG_FILE = '/gameplay/busQuest/vehicles.json'
local USER_FILE = '/settings/busQuest/passengers.json'
local MIN_CAP, MAX_CAP = 1, 250

local defaultCap = 70
local modelCap = {}   -- from vehicles.json
local user = {}       -- your settings: model -> capacity

local function readJson(path)
  local ok, t = pcall(jsonReadFile, path)
  if ok and type(t) == 'table' then return t end
  return nil
end

local function clampInt(n, lo, hi)
  n = math.floor((tonumber(n) or lo) + 0.5)
  return math.max(lo, math.min(hi, n))
end

function M.load()
  local c = readJson(CONFIG_FILE) or {}
  defaultCap = clampInt(c.defaultCapacity or 70, MIN_CAP, MAX_CAP)
  modelCap = {}
  for model, v in pairs(c.vehicles or {}) do
    if type(v) == 'table' and tonumber(v.capacity) then modelCap[model] = clampInt(v.capacity, MIN_CAP, MAX_CAP) end
  end
  user = readJson(USER_FILE) or {}
end

local function saveUser() pcall(jsonWriteFile, USER_FILE, user, true) end

-- ---------------------------------------------------------------- capacity
-- Returns capacity, source ('yours' | 'bus file' | 'default')
function M.capacityFor(model)
  if model and tonumber(user[model]) then return clampInt(user[model], MIN_CAP, MAX_CAP), 'yours' end
  if model and modelCap[model] then return modelCap[model], 'bus file' end
  return defaultCap, 'default'
end

-- Phone +/-: never below `minimum` (e.g. passengers on board right now).
function M.changeCapacity(model, delta, minimum)
  if not model then return end
  local cur = M.capacityFor(model)
  user[model] = clampInt(cur + (tonumber(delta) or 0), math.max(MIN_CAP, tonumber(minimum) or MIN_CAP), MAX_CAP)
  saveUser()
end

function M.resetCapacity(model)
  if model then user[model] = nil saveUser() end
end

-- ---------------------------------------------------------------- exchange
-- Pure function. p = { onboard, capacity }, stop = { first, last, weight (1..3), mode }
-- Returns off, on, newOnboard. Always 0 <= newOnboard <= capacity.
--   City Bus : off = up to 45 % of those on board; on = 0..6 × weight (first stop 3..12 × weight)
--   Bus Tour : town stops: off up to 50 %, on 0..12; small stops: off up to 15 %, on 0..4;
--              first stop 10..30 board
--   Challenge: a group boards at the start (50–90 % of the seats), everyone leaves at the finish
--   Last stop: everyone leaves, nobody boards.
function M.exchange(p, stop, rnd)
  rnd = rnd or math.random
  local onboard = math.max(0, math.floor(p.onboard or 0))
  local cap = math.max(1, math.floor(p.capacity or defaultCap))
  onboard = math.min(onboard, cap)
  local w = math.max(1, math.floor(stop.weight or 1))
  local off, want
  if stop.last then
    off, want = onboard, 0
  elseif stop.mode == 'challenge' or stop.mode == 'scenic' then -- a group boards at the start, leaves at the finish
    off = 0
    want = stop.first and math.floor(cap * (0.5 + rnd() * 0.4) + 0.5) or 0
  elseif stop.mode == 'tour' then
    if stop.first then off, want = 0, rnd(10, 30)
    elseif w >= 2 then off, want = rnd(0, math.floor(onboard * 0.5)), rnd(0, 12)
    else off, want = rnd(0, math.floor(onboard * 0.15)), rnd(0, 4) end
  else -- city
    if stop.first then off, want = 0, rnd(3, 12) * w
    else off, want = rnd(0, math.floor(onboard * 0.45)), rnd(0, 6) * w end
  end
  off = math.max(0, math.min(off, onboard))
  local free = cap - (onboard - off)
  local on = math.max(0, math.min(want, free))
  return off, on, onboard - off + on
end

-- ---------------------------------------------------------------- passenger AI (v1.3.0)
-- Every passenger is an individual with a type and a boarding time (seconds through the door).
-- Getting off takes 60 % of that. The mix of types depends on the job (more tourists on tours).
-- Times are game-time seconds and only matter while the doors are open at a stop.
M.TYPES = {
  commuter = { name = 'Commuter',               icon = '🧑', board = 1.5, spread = 0.3 },
  student  = { name = 'Student',                icon = '🎒', board = 1.2, spread = 0.3 },
  senior   = { name = 'Senior',                 icon = '👵', board = 3.0, spread = 0.5 },
  tourist  = { name = 'Tourist with luggage',   icon = '🧳', board = 3.5, spread = 0.7 },
  stroller = { name = 'Parent with stroller',   icon = '👶', board = 4.5, spread = 0.8 },
  shopper  = { name = 'Shopper with bags',      icon = '🛍️', board = 2.2, spread = 0.4 },
}
local MIX = {
  city      = { commuter = 45, student = 20, senior = 15, shopper = 13, stroller = 7 },
  tour      = { tourist = 35, commuter = 20, senior = 20, student = 15, shopper = 10 },
  scenic    = { tourist = 55, senior = 25, student = 10, commuter = 10 },
  challenge = { tourist = 50, student = 30, senior = 20 },
}
local ORDER = { 'commuter', 'student', 'senior', 'tourist', 'stroller', 'shopper' }

-- One new passenger for a job mode: { type, board = seconds, alight = seconds }
function M.makePassenger(mode, rnd)
  rnd = rnd or math.random
  local mix = MIX[mode] or MIX.city
  local total = 0
  for _, k in ipairs(ORDER) do total = total + (mix[k] or 0) end
  local r, kind = rnd() * total, 'commuter'
  for _, k in ipairs(ORDER) do
    r = r - (mix[k] or 0)
    if r <= 0 and (mix[k] or 0) > 0 then kind = k break end
  end
  local t = M.TYPES[kind]
  local board = math.max(0.5, t.board + (rnd() * 2 - 1) * t.spread)
  return { type = kind, board = math.floor(board * 10 + 0.5) / 10, alight = math.floor(board * 6 + 0.5) / 10 }
end

function M.onExtensionLoaded() M.load() end

return M
