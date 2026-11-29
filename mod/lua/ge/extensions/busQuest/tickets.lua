-- BusQuest — realistic ticket system (optional, Settings › Passenger system › Realistic tickets).
-- Pure rules only (no game calls), so they can be tested on their own; the flow at a stop
-- (queue, one passenger at a time, doors) is in busQuest.lua.
--   * Every passenger who wants to board asks for a destination: a stop AHEAD of the stop where they board,
--     on the job's own ordered stop list (job.stops is the only source; stops are kept by index, because two
--     stops can have the same name). Drive-past stops (pass = true) are never destinations.
--   * The driver issues the ticket (the requested stop is pre-selected, another valid stop can be chosen) or
--     rejects the passenger. Only then does the passenger board and count as on board.
--   * A passenger gets off at the stop on their ticket, and only there.
-- Loaded as extension 'busQuest_tickets'.

local M = {}

M.MAX_OPTIONS = 15 -- destinations shown in the ticket machine: the requested one + the next stops ahead

-- Can this job use tickets? City Bus and Bus Tour with the door procedure, on a route without drive-past stops.
-- (Scenic and Challenge are group trips: everyone rides start to finish, so they keep their own rules.)
function M.eligible(mode, stops, doorProcedure)
  if mode ~= 'city' and mode ~= 'tour' then return false, 'only City Bus and Bus Tour use tickets' end
  if not doorProcedure then return false, 'tickets need the door procedure (Settings › Door procedure at stops)' end
  if type(stops) ~= 'table' or #stops < 2 then return false, 'route too short' end
  for _, s in ipairs(stops) do if s.pass then return false, 'this route has drive-past stops' end end
  return true
end

-- stop indices a passenger boarding at `fromIdx` may travel to (ahead of it, real stops)
function M.validDestinations(stops, fromIdx)
  local out = {}
  if type(stops) ~= 'table' then return out end
  fromIdx = math.floor(tonumber(fromIdx) or 0)
  for i = fromIdx + 1, #stops do
    if stops[i] and not stops[i].pass then out[#out + 1] = i end
  end
  return out
end

function M.isValidDestination(stops, fromIdx, destIdx)
  destIdx = tonumber(destIdx)
  if not destIdx or destIdx ~= math.floor(destIdx) then return false end
  fromIdx = math.floor(tonumber(fromIdx) or 0)
  if destIdx <= fromIdx or type(stops) ~= 'table' or destIdx > #stops then return false end
  local s = stops[destIdx]
  return s ~= nil and not s.pass
end

-- The stop a new passenger asks for. Most rides are short: nearer stops are likelier (weight 1/sqrt(n) for the
-- n-th stop ahead), but any stop ahead can come up, the last one included. nil when nothing is ahead.
function M.pickDestination(stops, fromIdx, rnd)
  rnd = rnd or math.random
  local valid = M.validDestinations(stops, fromIdx)
  if #valid == 0 then return nil end
  local total, w = 0, {}
  for n = 1, #valid do w[n] = 1 / math.sqrt(n) total = total + w[n] end
  local r = rnd() * total
  for n = 1, #valid do
    r = r - w[n]
    if r <= 0 then return valid[n] end
  end
  return valid[#valid]
end

-- A passenger record for the ticket system: the normal passenger (type, board, alight) plus id and stops.
-- base = passengers.makePassenger(mode). nil when there is no stop ahead to travel to.
function M.newPassenger(base, id, stops, fromIdx, rnd)
  local dest = M.pickDestination(stops, fromIdx, rnd)
  if not dest then return nil end
  local p = {}
  for k, v in pairs(base or {}) do p[k] = v end
  p.type = p.type or 'commuter'
  p.board = tonumber(p.board) or 1.5
  p.alight = tonumber(p.alight) or 0.9
  p.id = id
  p.boardingStopIndex = fromIdx
  p.destinationStopIndex = dest
  p.requestedStopIndex = dest
  p.destinationName = stops[dest].name
  p.ticketIssued = false
  return p
end

-- Who gets off at stop `idx`: everyone whose ticket is for this stop (or, as a safety net, for a stop already
-- behind the bus); at the last stop everyone. Returns the list leaving and the list staying (order kept).
function M.splitAlighting(roster, idx, isLast)
  local off, stay = {}, {}
  for _, p in ipairs(roster or {}) do
    local d = tonumber(p.destinationStopIndex)
    if isLast or not d or d <= idx then off[#off + 1] = p else stay[#stay + 1] = p end
  end
  return off, stay
end

-- Destination choices for the ticket machine: the requested stop first, then the next stops ahead.
function M.options(stops, fromIdx, requested)
  local valid = M.validDestinations(stops, fromIdx)
  local out, seen = {}, {}
  local function add(i)
    if seen[i] or #out >= M.MAX_OPTIONS then return end
    seen[i] = true
    out[#out + 1] = { idx = i, name = stops[i].name, n = i - fromIdx, requested = i == requested, last = i == #stops }
  end
  if requested and M.isValidDestination(stops, fromIdx, requested) then add(requested) end
  for _, i in ipairs(valid) do add(i) end
  table.sort(out, function(a, b) return a.idx < b.idx end)
  return out, #valid
end

-- Saved passengers (savedTrip) back into records; anything broken is dropped, destinations that are now
-- behind the bus are moved to the next stop (they get off there). Returns the list (may be shorter).
function M.restoreRoster(list, stops, curIdx)
  local out, ids = {}, {}
  if type(list) ~= 'table' or type(stops) ~= 'table' then return out end
  for _, p in ipairs(list) do
    if type(p) == 'table' and tonumber(p.id) and not ids[tonumber(p.id)] then
      local d = math.floor(tonumber(p.destinationStopIndex) or 0)
      if d < curIdx then d = curIdx end
      if d > #stops then d = #stops end
      ids[tonumber(p.id)] = true
      out[#out + 1] = { id = tonumber(p.id), type = tostring(p.type or 'commuter'), board = tonumber(p.board) or 1.5,
        alight = tonumber(p.alight) or 0.9, boardingStopIndex = math.floor(tonumber(p.boardingStopIndex) or 1),
        destinationStopIndex = d, requestedStopIndex = tonumber(p.requestedStopIndex) or d,
        destinationName = stops[d] and stops[d].name or tostring(p.destinationName or ''), ticketIssued = p.ticketIssued ~= false }
    end
  end
  return out
end

function M.onExtensionLoaded() end

return M
