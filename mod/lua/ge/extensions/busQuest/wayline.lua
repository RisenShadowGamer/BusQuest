-- BusQuest ↔ WayLine (optional). WayLine (BeamNG resource 39500, by Sanedish) is a separate mod: destination signs,
-- cabin screens and stop announcements. Nothing of it is included in BusQuest; when it isn't installed, or the bus has
-- no WayLine signs fitted, this does nothing.
--
-- Uses only WayLine's own documented interface (WAYLINE_API.md, section 5 "Vehicle Controller Lua API", WayLine 1.4):
--   controller.getController('wayline') in the bus's vehicle Lua, then
--   c.apiDispatch('route.set', { stops = {...}, nextIdx = n })   the stop list (names), next stop
--   c.apiDispatch('route.setStop', { nextIdx = n })              next stop
--   c.apiDispatch('announcement.trigger', { idx = n })           "next stop / final stop" announcement (WayLine app voice)
-- and the controller's exported onGameplayEvent('bus_setLineInfo', { routeID, direction, routeColor }), which WayLine
-- documents in its code as the line info the game sends: it takes line number, destination and colour but keeps the
-- player's own sign style (route.set with a "program" would replace the style).
-- Stops are sent without positions on purpose: BusQuest decides which stop is next (doors, stop procedure, skips);
-- with positions WayLine would also move the list on by itself and could run one stop ahead.
local M = {}

local CONTROLLER = '/lua/vehicle/controller/wayline.lua'
local CITY_PC = '/vehicles/citybus/wayline_city.pc'

local cache = {}
local function exists(p)
  if cache[p] == nil then
    local ok, r = pcall(function() return FS:fileExists(p) end)
    cache[p] = ok and r and true or false
  end
  return cache[p]
end

function M.installed() return exists(CONTROLLER) end
-- WayLine's ready-made stock citybus configuration ("City (WayLine)"), if WayLine is installed
function M.cityConfig() return (M.installed() and exists(CITY_PC)) and 'wayline_city' or nil end
function M._resetCache() cache = {} end

-- black or white text on the line colour
local function textOn(colour)
  local r, g, b = tostring(colour or ''):match('^#?(%x%x)(%x%x)(%x%x)$')
  if not r then return nil end
  local l = 0.299 * tonumber(r, 16) + 0.587 * tonumber(g, 16) + 0.114 * tonumber(b, 16)
  return l > 150 and '#000000' or '#ffffff'
end
M.textOn = textOn

-- what the sign and the cabin screens should show for a job (pure; tested)
function M.lineInfo(job)
  local r = job.route or {}
  local stops = {}
  for i, s in ipairs(job.stops or {}) do stops[i] = { name = tostring(s.name or ('Stop ' .. i)), key = 'bq' .. i } end
  local last = job.stops and job.stops[#job.stops]
  local dest = (job.stops and job.stops[1] and job.stops[1].headsign) or r.destination or (last and last.name) or r.name or ''
  local ref = r.ref
  if ref == nil or ref == '' then
    ref = (job.mode == 'tour' or job.mode == 'scenic') and 'TOUR' or (job.mode == 'challenge' and '' or 'BQ')
  end
  local colour = r.colour or r.color
  if type(colour) == 'string' and not colour:match('^#%x%x%x%x%x%x$') then colour = nil end
  return {
    line = { routeID = tostring(ref), direction = tostring(dest), routeColor = colour },
    stops = stops,
  }
end

local function send(veh, lua)
  if not veh then return false end
  local ok = pcall(function() veh:queueLuaCommand(lua) end)
  return ok
end

-- line number, destination, colour and the stop list; idx = the stop BusQuest drives to (job.idx)
function M.sendRoute(veh, job, idx)
  if not M.installed() or not job then return false end
  local info = M.lineInfo(job)
  local route = { stops = info.stops, nextIdx = math.max(1, math.min(#info.stops, tonumber(idx) or 1)) }
  return send(veh, string.format(
    "local c = controller.getController('wayline') if c then " ..
    "if c.onGameplayEvent then c.onGameplayEvent('bus_setLineInfo', jsonDecode(%q)) end " ..
    "if c.apiDispatch then c.apiDispatch('route.set', jsonDecode(%q)) end end",
    jsonEncode(info.line), jsonEncode(route)))
end

function M.setStop(veh, idx)
  if not M.installed() then return false end
  return send(veh, string.format(
    "local c = controller.getController('wayline') if c and c.apiDispatch then c.apiDispatch('route.setStop', jsonDecode(%q)) end",
    jsonEncode({ nextIdx = tonumber(idx) or 1 })))
end

function M.announce(veh, idx)
  if not M.installed() then return false end
  return send(veh, string.format(
    "local c = controller.getController('wayline') if c and c.apiDispatch then c.apiDispatch('announcement.trigger', jsonDecode(%q)) end",
    jsonEncode({ idx = tonumber(idx) or 1 })))
end

-- job over: empty stop list, sign "Not in service" (line number cleared)
function M.clear(veh)
  if not M.installed() then return false end
  return send(veh,
    "local c = controller.getController('wayline') if c then " ..
    "if c.onGameplayEvent then c.onGameplayEvent('bus_setLineInfo', {routeID = '', direction = 'Not in service'}) end " ..
    "if c.apiDispatch then c.apiDispatch('route.set', {stops = {}, nextIdx = 1}) end end")
end

return M
