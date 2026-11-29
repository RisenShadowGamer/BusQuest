-- BusQuest — optional tour buses (v1.7.0)
-- Community bus mods a player MAY install to use for Bus Tour and Scenic Tour (e.g. the Marcopolo Paradiso G8 1800 DD).
-- BusQuest ships none of their files: it only finds them if they are installed, through BeamNG's own vehicle list
-- (core_vehicles.getModelList / getModel, the same lists the vehicle selector uses). Entries are configured in
-- gameplay/busQuest/vehicles.json → "optional". The vehicle's folder name is not guessed: it comes from the entry's
-- "models" list (if known), from the player (Settings › Tour bus › vehicle folder name), or from BeamNG's list by the
-- words in "match" (all must appear in the vehicle's brand + name + folder name).
-- Loaded as extension 'busQuest_tourBuses'.

local M = {}

local CONFIG_FILE = '/gameplay/busQuest/vehicles.json'
local entries, byId, found, scannedAt = {}, {}, {}, nil
local overrides = {} -- id -> folder name typed by the player (settings)

local function cv() return rawget(_G, 'core_vehicles') end
local function lower(s) return tostring(s or ''):lower() end

function M.load()
  entries, byId = {}, {}
  local ok, t = pcall(jsonReadFile, CONFIG_FILE)
  local list = ok and type(t) == 'table' and type(t.optional) == 'table' and t.optional or {}
  for _, e in ipairs(list) do
    if type(e) == 'table' and type(e.id) == 'string' and type(e.name) == 'string' then
      local entry = { id = e.id, name = e.name, category = e.category or 'tour', modes = {}, models = {}, match = {},
        defaultConfig = type(e.defaultConfig) == 'string' and e.defaultConfig or '',
        capacity = tonumber(e.capacity),
        modPage = type(e.modPage) == 'string' and e.modPage or nil, credits = type(e.credits) == 'string' and e.credits or nil,
        install = type(e.install) == 'string' and e.install or nil }
      for _, m in ipairs(type(e.modes) == 'table' and e.modes or { 'tour', 'scenic' }) do entry.modes[m] = true end
      for _, m in ipairs(type(e.models) == 'table' and e.models or {}) do if type(m) == 'string' and m ~= '' then table.insert(entry.models, m) end end
      for _, w in ipairs(type(e.match) == 'table' and e.match or {}) do if type(w) == 'string' and w ~= '' then table.insert(entry.match, lower(w)) end end
      table.insert(entries, entry)
      byId[entry.id] = entry
    end
  end
  found, scannedAt = {}, nil
end

function M.setOverride(id, folder)
  if type(folder) == 'string' then folder = folder:gsub('^%s+', ''):gsub('%s+$', ''):gsub('[/\\]', '') end
  overrides[id] = (type(folder) == 'string' and folder ~= '') and folder or nil
  found[id], scannedAt = nil, nil
end

-- is a vehicle folder installed? BeamNG's own model info, else the folder itself
local function modelInfo(key)
  local V = cv()
  if V and type(V.getModel) == 'function' then
    local ok, info = pcall(V.getModel, key)
    if ok and type(info) == 'table' and (info.model or info.configs) then return info end
  end
  return nil
end
local function folderExists(key)
  local fs = rawget(_G, 'FS')
  if fs and fs.directoryExists then
    local ok, yes = pcall(function() return fs:directoryExists('/vehicles/' .. key .. '/') end)
    return ok and yes == true
  end
  return false
end

-- all installed models as { key, text } (brand + name + key, lower case)
local function modelList()
  local V = cv()
  local out = {}
  if not V or type(V.getModelList) ~= 'function' then return out end
  local ok, ml = pcall(V.getModelList)
  local models = ok and type(ml) == 'table' and (ml.models or ml) or {}
  for k, mdl in pairs(models) do
    local key = type(mdl) == 'table' and (mdl.key or mdl.model_key) or (type(k) == 'string' and k) or nil
    if type(key) == 'string' then
      local text = key
      if type(mdl) == 'table' then text = table.concat({ tostring(mdl.Brand or ''), tostring(mdl.Name or ''), key }, ' ') end
      table.insert(out, { key = key, text = lower(text), name = type(mdl) == 'table' and mdl.Name or nil, brand = type(mdl) == 'table' and mdl.Brand or nil })
    end
  end
  return out
end

-- find the installed vehicle for every entry (cheap; run when the phone asks and when the map loads)
function M.scan()
  found = {}
  local list
  for _, e in ipairs(entries) do
    local hit
    local candidates = {}
    if overrides[e.id] then table.insert(candidates, overrides[e.id]) end
    for _, m in ipairs(e.models) do table.insert(candidates, m) end
    for _, key in ipairs(candidates) do
      if modelInfo(key) or folderExists(key) then hit = { key = key, how = overrides[e.id] == key and 'your setting' or 'vehicles.json' } break end
    end
    if not hit and #e.match > 0 then
      list = list or modelList()
      for _, m in ipairs(list) do
        local all = true
        for _, w in ipairs(e.match) do if not m.text:find(w, 1, true) then all = false break end end
        if all then hit = { key = m.key, how = 'found in BeamNG\'s vehicle list', name = m.name, brand = m.brand } break end
      end
    end
    if hit then
      hit.configs = {}
      local info = modelInfo(hit.key)
      if info and type(info.configs) == 'table' then
        for ck, c in pairs(info.configs) do
          if type(ck) == 'string' then
            local nm = type(c) == 'table' and (c.Configuration or c.Name) or ck
            local file = type(c) == 'table' and type(c.pcFilename) == 'string' and c.pcFilename or nil
            table.insert(hit.configs, { key = ck, name = tostring(nm), file = file })
          end
        end
        table.sort(hit.configs, function(a, b) return a.name < b.name end)
      end
    end
    found[e.id] = hit or false
  end
  scannedAt = os.clock()
end

function M.entry(id) return byId[id] end
function M.installed(id)
  if not scannedAt then M.scan() end
  return found[id] or nil
end

-- what to spawn for a job in `mode` when the player chose tour bus `id`:
-- returns model, config (spawn option) | nil, reason
-- anyMode: the player chose to drive this bus for every kind of job
function M.resolve(id, mode, configKey, anyMode)
  local e = byId[id]
  if not e then return nil, 'unknown tour bus' end
  if not anyMode and not e.modes[mode] then return nil, ('%s is a tour bus: not used for this mode'):format(e.name) end
  local hit = M.installed(id)
  if not hit then return nil, ('Optional bus not installed: %s'):format(e.name) end
  local cfg
  local want = (configKey and configKey ~= '') and configKey or e.defaultConfig
  if want ~= '' then
    for _, c in ipairs(hit.configs) do if c.key == want then cfg = c.file or ('vehicles/' .. hit.key .. '/' .. c.key .. '.pc') end end
  end
  return hit.key, cfg
end

-- for the phone
function M.uiState(selectedId, selectedConfig)
  if not scannedAt then M.scan() end
  local out = {}
  for _, e in ipairs(entries) do
    local hit = found[e.id]
    local modes = {}
    for m in pairs(e.modes) do modes[#modes + 1] = m end
    table.sort(modes)
    out[#out + 1] = { id = e.id, name = e.name, category = e.category, installed = hit and true or false,
      model = hit and hit.key or nil, how = hit and hit.how or nil, configs = hit and hit.configs or {},
      modPage = e.modPage, install = e.install, credits = e.credits, override = overrides[e.id], modes = modes,
      capacity = e.capacity, selected = selectedId == e.id }
  end
  return out
end

-- the entry's capacity for an installed model (nil = not set: the player sets it in Settings › Passenger capacity).
-- Door controls are not preset: they are the bus's own input actions, chosen in Settings › Bus controls.
function M.capacityFor(model)
  for _, e in ipairs(entries) do
    local hit = found[e.id]
    if hit and hit.key == model and e.capacity then return e.capacity end
  end
  return nil
end

function M.onExtensionLoaded() M.load() end
function M.onClientStartMission() scannedAt = nil end

return M
