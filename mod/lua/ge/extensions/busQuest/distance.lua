-- BusQuest — distance selection
-- Holds the selected distance category + km for each mode that uses distance.
-- Loaded as extension 'busQuest_distance'. Route generation reads it with get(mode).
--
-- Boundaries (no overlap): Short 1–30, Medium 31–100, Long 101–1000 km.
-- Labels show the ranges as requested (1–30, 30–100, 100–1000).

local M = {}

local LOG = 'busQuest.distance'
local FILE = '/settings/busQuest/distance.json'

M.CATEGORIES = {
  { id = 'short',  name = 'Short',  label = '1–30 km',     min = 1,   max = 30 },
  { id = 'medium', name = 'Medium', label = '30–100 km',   min = 31,  max = 100 },
  { id = 'long',   name = 'Long',   label = '100–1000 km', min = 101, max = 1000 },
}
local byId = {}
for _, c in ipairs(M.CATEGORIES) do byId[c.id] = c end

-- modes that have distance selection
local DEFAULTS = {
  city = { category = 'short', km = 10 },
  tour = { category = 'medium', km = 60 },
  challenge = { category = 'short', km = 25 },
}

local sel = {}

-- ---------------------------------------------------------------- rules
function M.category(id) return byId[id] end

-- Which category a km value belongs to (exactly one, or nil).
function M.categoryFor(km)
  km = tonumber(km)
  if not km then return nil end
  for _, c in ipairs(M.CATEGORIES) do
    if km >= c.min and km <= c.max then return c.id end
  end
  return nil
end

local function clampTo(c, km)
  km = math.floor((tonumber(km) or c.min) + 0.5)
  return math.max(c.min, math.min(c.max, km))
end

-- Returns ok, reason. km must be a whole number inside the category.
function M.validate(categoryId, km)
  local c = byId[categoryId]
  if not c then return false, 'Unknown category' end
  local n = tonumber(km)
  if not n then return false, 'Enter a number' end
  if n ~= math.floor(n) then return false, 'Use whole kilometres' end
  if n < c.min or n > c.max then
    return false, ('%s allows %d–%d km'):format(c.name, c.min, c.max)
  end
  return true
end

-- ---------------------------------------------------------------- load / save
local function save() pcall(jsonWriteFile, FILE, sel, true) end

local function loadSel()
  sel = {}
  local ok, t = pcall(jsonReadFile, FILE)
  for mode, d in pairs(DEFAULTS) do
    local s = ok and type(t) == 'table' and t[mode]
    local c = s and byId[s.category]
    if c then
      sel[mode] = { category = c.id, km = clampTo(c, s.km) }
    else
      sel[mode] = { category = d.category, km = d.km }
    end
  end
end

-- ---------------------------------------------------------------- API
-- { category = 'short', km = 10, min = 1, max = 30, name = 'Short', label = '1–30 km' }
function M.get(mode)
  local s = sel[mode]
  if not s then return nil end
  local c = byId[s.category]
  return { category = c.id, km = s.km, min = c.min, max = c.max, name = c.name, label = c.label }
end

-- Switching category keeps km if it fits, otherwise moves it to the nearest edge.
function M.setCategory(mode, categoryId)
  local s, c = sel[mode], byId[categoryId]
  if not s or not c then return false end
  s.category = c.id
  s.km = clampTo(c, s.km)
  save()
  return true
end

function M.step(mode, delta)
  local s = sel[mode]
  if not s then return false end
  s.km = clampTo(byId[s.category], s.km + (tonumber(delta) or 0))
  save()
  return true
end

-- Manual input. Invalid input changes nothing and returns the reason.
function M.setKm(mode, km)
  local s = sel[mode]
  if not s then return false, 'Unknown mode' end
  local ok, why = M.validate(s.category, km)
  if not ok then return false, why end
  s.km = math.floor(tonumber(km))
  save()
  return true
end

-- For the phone state.
function M.uiState()
  local out = { categories = M.CATEGORIES }
  for mode in pairs(DEFAULTS) do out[mode] = M.get(mode) end
  return out
end

-- ---------------------------------------------------------------- testing
-- Console: busQuest_distance.selfTest()
function M.selfTest()
  local saved = { city = sel.city, tour = sel.tour }
  local saveFn = save
  save = function() end -- don't touch the file while testing
  local fails = {}
  local function check(ok, what) if not ok then table.insert(fails, what) end end

  check(M.categoryFor(30) == 'short' and M.categoryFor(31) == 'medium', '30 short, 31 medium')
  check(M.categoryFor(100) == 'medium' and M.categoryFor(101) == 'long', '100 medium, 101 long')
  check(M.categoryFor(0) == nil and M.categoryFor(1001) == nil, 'outside all ranges')
  sel.city = { category = 'short', km = 30 }
  M.step('city', 1);  check(sel.city.km == 30, 'up stops at 30')
  M.step('city', -1); check(sel.city.km == 29, 'down 1 km')
  check(M.setKm('city', 31) == false, 'short rejects 31')
  check(M.setKm('city', 2.5) == false, 'rejects decimals')
  check(M.setKm('city', 'abc') == false, 'rejects text')
  check(M.setKm('city', 1) == true and sel.city.km == 1, 'accepts 1')
  M.setCategory('city', 'medium'); check(sel.city.km == 31, 'switch to medium → 31')
  M.setKm('city', 100); M.setCategory('city', 'short'); check(sel.city.km == 30, 'switch to short → 30')
  M.setCategory('city', 'long'); M.step('city', -5); check(sel.city.km == 101, 'long min 101')
  check(M.setKm('city', 1000) and not M.setKm('city', 1001), 'long max 1000')

  sel.city, sel.tour = saved.city, saved.tour
  save = saveFn
  local res = #fails == 0 and 'distance selfTest: all passed' or ('distance selfTest FAILED: ' .. table.concat(fails, ', '))
  log(#fails == 0 and 'I' or 'E', LOG, res)
  return res
end

function M.onExtensionLoaded() loadSel() end

return M
