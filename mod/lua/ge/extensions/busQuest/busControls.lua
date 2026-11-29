-- BusQuest — passenger door controls
-- Uses the bus's OWN vehicle-specific input actions (vehicles/<model>/input_actions*.json),
-- the same actions the game's Controls menu binds to keys. Pressing a phone button runs
-- that action's code exactly like a key press (onDown, then onUp), in the action's context.
-- No door IDs are invented here.
--
-- Where the actions come from:
--   a. BeamNG's input system (core_input_actions.getActiveActions) — the same list Options › Controls
--      shows for the vehicle you are in, including actions defined outside the bus's own folder
--   b. the action files (vehicles/<model>/**/input_actions*.json, vehicles/common, global action files)
-- Which action does what is decided, in this order:
--   1. the player's own choice made on the phone (settings/busQuest/busControls.json)
--   2. gameplay/busQuest/vehicles.json (per bus model)
--   3. a door action YOU bound to a key in Options › Controls (e.g. "Toggle door")
--      — found in your saved key bindings (settings/inputmaps), so the phone presses the same action
--   4. automatic detection from the action names / titles ("door", "open", "close" ...)
-- A step with no action is SIMULATED: the procedure still works, the phone says so.
-- Loaded as extension 'busQuest_busControls'.

local M = {}

local LOG = 'busQuest.controls'
local CONFIG_FILE = '/gameplay/busQuest/vehicles.json'
local USER_FILE = '/settings/busQuest/busControls.json'

M.STEPS = { 'open', 'close' }
local STEP_LABEL = { open = 'Open doors', close = 'Close doors' }

local config = {}   -- vehicles.json → vehicles
local user = {}     -- player's choices, per model
local cache = {}    -- per model: { actions, ids, auto }

-- ---------------------------------------------------------------- files
local function readJson(path)
  local ok, t = pcall(jsonReadFile, path)
  if ok and type(t) == 'table' then return t end
  return nil
end

-- busControls.json, format 2: { version = 2, models = { <model> = { open = {ids} | "none", close = ... } } }
-- Format 1 (v0.8–v0.15: model keys at the top) is migrated. Old empty lists [] came from the
-- "Change" button passing through "none" and silently blocked automatic detection: they are dropped.
local function migrate(raw)
  if type(raw) ~= 'table' then return {} end
  if raw.version == 2 and type(raw.models) == 'table' then return raw.models end
  local out = {}
  for model, steps in pairs(raw) do
    if type(steps) == 'table' then
      for step, ids in pairs(steps) do
        if (step == 'open' or step == 'close') and type(ids) == 'table' and #ids > 0 then
          out[model] = out[model] or {}
          out[model][step] = ids
        end
      end
    end
  end
  return out
end

function M.load()
  local c = readJson(CONFIG_FILE)
  config = (c and type(c.vehicles) == 'table') and c.vehicles or {}
  user = migrate(readJson(USER_FILE))
  cache = {}
  boundCache = {}
end

local function saveUser() pcall(jsonWriteFile, USER_FILE, { version = 2, models = user }, true) end

-- ---------------------------------------------------------------- vehicle actions
function M.modelOf(veh)
  if not veh then return nil end
  local ok, m = pcall(function() return veh:getJBeamFilename() end)
  return ok and m or nil
end

local function find(dir, pattern, depth)
  local ok, found = pcall(function() return FS:findFiles(dir, pattern, depth, true, false) end)
  return (ok and type(found) == 'table') and found or {}
end

-- Your key bindings: every action you (or the vehicle defaults) bound to a key / button.
-- Files: settings/inputmaps/** (your changes) and vehicles/<model>/inputmaps/** (the bus's defaults).
-- Returns action -> { 'k', 'shift-k', ... }
local boundCache = {}
local function bindingsFor(model)
  if boundCache[model] then return boundCache[model] end
  local bound = {}
  local function addFile(f)
    local t = readJson(f)
    if type(t) ~= 'table' then return end
    for _, b in ipairs(type(t.bindings) == 'table' and t.bindings or {}) do
      if type(b) == 'table' and type(b.action) == 'string' and b.control then
        bound[b.action] = bound[b.action] or {}
        table.insert(bound[b.action], tostring(b.control))
      end
    end
  end
  for _, pat in ipairs({ '*.diff', '*.json' }) do
    for _, f in ipairs(find('/settings/inputmaps/', pat, -1)) do addFile(f) end
    if model then for _, f in ipairs(find('/vehicles/' .. model .. '/inputmaps/', pat, -1)) do addFile(f) end end
  end
  boundCache[model] = bound
  return bound
end

-- Actions of a model: vehicles/<model>/input_actions*.json, plus any other action file
-- (vehicles/common, other folders of this vehicle, global action files) whose actions are about
-- doors — a "Toggle door" key you set may be defined there instead of in the bus's own folder.
local function readActions(model)
  local files = {}
  local dir = '/vehicles/' .. model .. '/'
  for _, f in ipairs(find(dir, 'input_actions*.json', -1)) do table.insert(files, { path = f, all = true }) end
  if #files == 0 then table.insert(files, { path = dir .. 'input_actions.json', all = true }) end
  for _, f in ipairs(find('/vehicles/common/', 'input_actions*.json', -1)) do table.insert(files, { path = f }) end
  for _, f in ipairs(find('/lua/ge/extensions/core/input/actions/', '*.json', -1)) do table.insert(files, { path = f }) end
  local bound = bindingsFor(model)
  local actions, ids = {}, {}
  -- a. BeamNG's own list of active actions (vehicle-specific ones are those of the vehicle you are in)
  local IA = rawget(_G, 'core_input_actions')
  local okA, active = false, nil
  if IA and type(IA.getActiveActions) == 'function' then okA, active = pcall(IA.getActiveActions) end
  if okA and type(active) == 'table' then
    for id, a in pairs(active) do
      if type(id) == 'string' and type(a) == 'table' and (a.onDown or a.onUp or a.onChange) then
        local title = type(a.title) == 'string' and a.title or id
        local desc = type(a.desc) == 'string' and a.desc or ''
        local isDoor = (id .. ' ' .. title .. ' ' .. desc):lower():find('door', 1, true) ~= nil
        local vehSpecific = a.cat == 'vehicle_specific' or a.vehicleSpecific == true
        if vehSpecific or isDoor then
          actions[id] = { id = id, title = title, desc = desc, ctx = a.ctx or 'vlua', onDown = a.onDown, onUp = a.onUp,
            onChange = a.onChange, keys = bound[id], door = isDoor, source = 'controls', own = true }
          table.insert(ids, id)
        end
      end
    end
  end
  for _, file in ipairs(files) do
    local f, all = file.path, file.all
    local t = readJson(f)
    if t then
      for id, a in pairs(t) do
        if type(a) == 'table' and (a.onDown or a.onUp or a.onChange) and not actions[id] then
          local title = a.title or id
          local isDoor = (id .. ' ' .. title .. ' ' .. (a.desc or '')):lower():find('door', 1, true) ~= nil
          if all or isDoor then
            actions[id] = { id = id, title = title, desc = a.desc or '', ctx = a.ctx or 'vlua',
              onDown = a.onDown, onUp = a.onUp, onChange = a.onChange, keys = bound[id], door = isDoor, source = 'file',
              own = all == true } -- false: from the shared lists (other vehicles' doors, e.g. a pickup's latches)
            table.insert(ids, id)
          end
        end
      end
    end
  end
  -- door actions first, bound ones first of all (for "Change" on the phone)
  table.sort(ids, function(x, y)
    local ax, ay = actions[x], actions[y]
    local rx = (ax.door and 0 or 4) + (ax.own and 0 or 2) + (ax.keys and 0 or 1)
    local ry = (ay.door and 0 or 4) + (ay.own and 0 or 2) + (ay.keys and 0 or 1)
    if rx ~= ry then return rx < ry end
    return x < y
  end)
  return actions, ids
end

-- ---------------------------------------------------------------- detection
local EXCLUDE = { 'trunk', 'tailgate', 'hood', 'bonnet', 'window', 'fuel', 'hatch', 'ramp', 'boot' }

local function textOf(a) return (a.id .. ' ' .. a.title .. ' ' .. a.desc):lower() end
local function has(t, words) for _, w in ipairs(words) do if t:find(w, 1, true) then return true end end return false end

-- Returns { open = {ids}, close = {ids} }.
function M.detect(actions, ids)
  local map = { open = {}, close = {} }
  local toggleDoor = {}
  for _, id in ipairs(ids) do
    local t = textOf(actions[id])
    if not has(t, EXCLUDE) then
      if t:find('door', 1, true) then
        if has(t, { 'open' }) and not has(t, { 'close', 'toggle' }) then table.insert(map.open, id)
        elseif has(t, { 'close' }) and not has(t, { 'open', 'toggle' }) then table.insert(map.close, id)
        else table.insert(toggleDoor, id) end
      end
    end
  end
  -- a toggle does both jobs (press once = open, again = close)
  if #map.open == 0 and #map.close == 0 then map.open, map.close = toggleDoor, toggleDoor end
  -- your own key binding wins: a door action you bound to a key, preferring a toggle
  local boundToggle, boundOpen, boundClose = {}, {}, {}
  for _, id in ipairs(ids) do
    local a = actions[id]
    local t = textOf(a)
    if a.keys and a.door and not has(t, EXCLUDE) then
      if has(t, { 'open' }) and not has(t, { 'close', 'toggle' }) then table.insert(boundOpen, id)
      elseif has(t, { 'close' }) and not has(t, { 'open', 'toggle' }) then table.insert(boundClose, id)
      else table.insert(boundToggle, id) end
    end
  end
  if #boundToggle > 0 then
    map.open, map.close = { boundToggle[1] }, { boundToggle[1] }
  elseif #boundOpen > 0 or #boundClose > 0 then
    if #boundOpen > 0 then map.open = { boundOpen[1] } end
    if #boundClose > 0 then map.close = { boundClose[1] } end
  end
  return map
end

local function info(model)
  if not model then return nil end
  if not cache[model] then
    local actions, ids = readActions(model)
    cache[model] = { actions = actions, ids = ids, auto = M.detect(actions, ids) }
    log('I', LOG, ('%s: %d vehicle actions'):format(model, #ids))
  end
  return cache[model]
end

-- Action ids used for a step, and where that choice came from.
function M.mapping(model, step)
  local inf = info(model)
  if not inf then return {}, 'none' end
  -- a saved choice only counts if its action still exists for this bus (else: automatic)
  local function valid(list)
    if type(list) ~= 'table' or #list == 0 then return nil end
    local out = {}
    for _, id in ipairs(list) do if inf.actions[id] then table.insert(out, id) end end
    return #out > 0 and out or nil
  end
  local u = user[model] and user[model][step]
  if u == 'none' then return {}, 'yours' end -- chosen on purpose: simulated
  local uv = valid(u)
  if uv then return uv, 'yours' end
  local c = config[model] and config[model][step]
  if type(c) == 'table' and #c == 0 then return {}, 'config' end
  local cv = valid(c)
  if cv then return cv, 'config' end
  return inf.auto[step] or {}, 'auto'
end

-- ---------------------------------------------------------------- run
local function subst(code, value, veh)
  code = code:gsub('VALUE', tostring(value)):gsub('FILTERTYPE', '0'):gsub('PLAYER', '0')
  local ok, id = pcall(function() return veh:getID() end)
  return (code:gsub('VEHICLEID', tostring(ok and id or 0)))
end

local function runCode(veh, ctx, code)
  if not code or code == '' then return end
  if ctx == 'tlua' or ctx == 'elua' then
    local fn = (loadstring or load)(code)
    if fn then pcall(fn) end
  else -- vlua (default), bvlua: this bus only
    veh:queueLuaCommand(code)
  end
end

-- Press one action like a key: onDown / onChange(1), then onUp / onChange(0).
local function press(veh, a)
  if a.onDown then runCode(veh, a.ctx, subst(a.onDown, 1, veh)) end
  if a.onChange then runCode(veh, a.ctx, subst(a.onChange, 1, veh)) end
  if a.onUp then runCode(veh, a.ctx, subst(a.onUp, 0, veh)) end
  if a.onChange and not a.onDown then runCode(veh, a.ctx, subst(a.onChange, 0, veh)) end
end

-- Returns { simulated = bool, titles = {...} }
function M.run(veh, step)
  local model = M.modelOf(veh)
  local inf = info(model)
  local ids = model and M.mapping(model, step) or {}
  local titles = {}
  for _, id in ipairs(ids) do
    local a = inf and inf.actions[id]
    if a then
      local ok, err = pcall(press, veh, a)
      if ok then table.insert(titles, a.title) else log('E', LOG, ('%s %s: %s'):format(model, id, tostring(err))) end
    end
  end
  return { simulated = #titles == 0, titles = titles }
end

-- ---------------------------------------------------------------- player choices (phone)
-- Phone selector. value = action id | 'auto' (back to automatic) | 'none' (simulated on purpose).
-- both = true: use the same action for Open AND Close (a door toggle).
function M.set(model, step, value, both)
  local inf = info(model)
  if not inf or (step ~= 'open' and step ~= 'close') then return false end
  if value ~= 'auto' and value ~= 'none' and not inf.actions[value] then return false end
  user[model] = user[model] or {}
  local steps = both and { 'open', 'close' } or { step }
  for _, st in ipairs(steps) do
    if value == 'auto' then user[model][st] = nil
    elseif value == 'none' then user[model][st] = 'none'
    else user[model][st] = { value } end
  end
  if next(user[model]) == nil then user[model] = nil end
  saveUser()
  return true
end

-- kept for older phone versions: step through the actions one by one
function M.cycle(model, step)
  local inf = info(model)
  if not inf then return end
  local cur = M.mapping(model, step)
  local pos = 0
  for i, id in ipairs(inf.ids) do if id == cur[1] then pos = i end end
  local nxt = inf.ids[pos + 1]
  M.set(model, step, nxt or 'auto')
end

-- Read the actions again (e.g. after changing controls in Options › Controls).
function M.rescan() cache = {} boundCache = {} end

function M.reset(model)
  if model then user[model] = nil saveUser() end
end

-- ---------------------------------------------------------------- phone state
function M.uiState(veh)
  local model = M.modelOf(veh)
  if not model then return { model = nil } end
  local inf = info(model)
  local out = { model = model, nActions = #inf.ids, steps = {}, actions = {} }
  for _, step in ipairs(M.STEPS) do
    local ids, src = M.mapping(model, step)
    local titles, items = {}, {}
    for _, id in ipairs(ids) do
      local a = inf.actions[id]
      if a then
        table.insert(titles, a.title .. (a.keys and (' [' .. table.concat(a.keys, ', ') .. ']') or ''))
        table.insert(items, { id = id, title = a.title, keys = a.keys and table.concat(a.keys, ', ') or nil })
      end
    end
    out.steps[step] = { label = STEP_LABEL[step], titles = titles, items = items, source = src, simulated = #titles == 0, ids = ids }
  end
  for _, id in ipairs(inf.ids) do
    local a = inf.actions[id]
    table.insert(out.actions, { id = id, title = a.title, keys = a.keys and table.concat(a.keys, ', ') or nil, door = a.door,
      source = a.source, own = a.own or false })
  end
  out.sameAction = out.steps.open.titles[1] ~= nil and table.concat(M.mapping(model, 'open'), ',') == table.concat(M.mapping(model, 'close'), ',')
  out.fromControls = rawget(_G, 'core_input_actions') ~= nil and type(core_input_actions.getActiveActions) == 'function'
  out.nDoorActions, out.nBound = 0, 0
  for _, id in ipairs(inf.ids) do
    local a = inf.actions[id]
    if a.door then out.nDoorActions = out.nDoorActions + 1 end
    if a.door and a.keys then out.nBound = out.nBound + 1 end
  end
  return out
end

function M.onExtensionLoaded() M.load() end

return M
