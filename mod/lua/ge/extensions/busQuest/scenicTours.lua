-- BusQuest — Scenic Tours (part of Bus Tour, v0.15.0)
-- Fixed sightseeing routes over the existing tour network (tours_nordland.json): same real roads,
-- same plan format as Bus Tour. Tourists board at the start, the stops in between are drive-through
-- viewpoints (checkpoints, using the existing checkpoint system of Bus Challenge), everyone leaves
-- at the finish. Routes whose nodes / roads are missing from the network are rejected at load.
-- Loaded as extension 'busQuest_scenicTours'.

local M = {}

local LOG = 'busQuest.scenic'
local FILE = '/gameplay/busQuest/scenic_nordland.json'
M.COLOR = '#2e9e6a'

local routes, order = {}, {}
local triedWithNetwork = false -- reload once after the tour network is available, not on every UI update
local function tours() return rawget(_G, 'busQuest_tourRoutes') end

-- Real coordinates: only usable on BeamNG.Earth (same check as Bus Challenge).
function M.mapOk()
  local ok, f = pcall(getMissionFilename)
  return ok and type(f) == 'string' and f:lower():find('beamng_earth', 1, true) ~= nil
end

function M.load()
  routes, order = {}, {}
  local T = tours()
  local ok, data = pcall(jsonReadFile, FILE)
  if not ok or type(data) ~= 'table' or type(data.routes) ~= 'table' then
    log('W', LOG, 'no scenic routes (' .. FILE .. ')')
    return
  end
  for _, r in ipairs(data.routes) do
    local plan, err = nil, 'tour network not loaded'
    if T and T.planFromPath and type(r.path) == 'table' then plan, err = T.planFromPath(r.path) end
    if r.id and r.name and plan then
      routes[r.id] = { id = r.id, name = r.name, path = r.path, description = r.description or '', km = plan.distanceKm,
        start = plan.start.name, finish = plan.destination.name, nViews = #r.path - 2 }
      table.insert(order, r.id)
    else
      log('W', LOG, ('skipped scenic route %s: %s'):format(tostring(r.id), tostring(err)))
    end
  end
  table.sort(order, function(a, b) return routes[a].km < routes[b].km end)
  log('I', LOG, ('%d scenic routes'):format(#order))
end

function M.list()
  if #order == 0 and not triedWithNetwork and tours() then triedWithNetwork = true M.load() end -- network loaded after us
  local out = {}
  for _, id in ipairs(order) do
    local r = routes[id]
    table.insert(out, { id = id, name = r.name, km = math.floor(r.km * 10 + 0.5) / 10, start = r.start, finish = r.finish,
      nViews = r.nViews, description = r.description })
  end
  return out
end

function M.get(id) return routes[id] end

-- Plan for the main job loop: a Bus Tour plan with viewpoints as drive-through checkpoints.
function M.buildPlan(id)
  local r = routes[id]
  if not r then return nil, 'Unknown scenic route.' end
  local T = tours()
  local plan, err = T and T.planFromPath(r.path)
  if not plan then return nil, err or 'Could not build the route.' end
  plan.mode = 'scenic'
  plan.routeId = 'scenic:' .. id
  plan.ref, plan.color = 'S', M.COLOR
  plan.routeName = r.name
  plan.description = r.description .. (' %.0f km, %d viewpoints.'):format(plan.distanceKm, r.nViews)
  for i, s in ipairs(plan.stops) do
    if i > 1 and i < #plan.stops then s.pass = true s.ref = 'S' end -- viewpoint: drive through
    s.headsign = r.finish
  end
  return plan
end

function M.onExtensionLoaded() M.load() end

return M
