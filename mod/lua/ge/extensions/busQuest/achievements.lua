-- BusQuest — achievements / career milestones (v0.15.0)
-- Progress comes from the career stats (settings/busQuest/stats.json). Unlocked achievements
-- are stored in settings/busQuest/achievements.json. That file is written BEFORE the reward
-- is paid, so a reward can never be paid twice (restart, reload, loading a save).
-- Loaded as extension 'busQuest_achievements'.

local M = {}

local FILE = '/settings/busQuest/achievements.json'

-- stat: function(stats) -> current value
local function jobsAll(s) return (s.jobs or 0) + (s.challenges or 0) end
M.LIST = {
  { id = 'first_job',     name = 'First Job',            desc = 'Complete your first job.',                       goal = 1,   reward = 100, value = jobsAll },
  { id = 'passengers100', name = 'Passenger Service',    desc = 'Transport 100 passengers.',                      goal = 100, reward = 250, value = function(s) return s.passengers or 0 end },
  { id = 'km100',         name = 'Long Distance Driver', desc = 'Drive 100 km on completed jobs.',                goal = 100, reward = 250, value = function(s) return s.distanceKm or 0 end },
  { id = 'jobs10',        name = 'Experienced Driver',   desc = 'Complete 10 jobs.',                              goal = 10,  reward = 500, value = jobsAll },
  { id = 'safe5',         name = 'Careful Driver',       desc = 'Complete 5 jobs without a crash or major damage.', goal = 5, reward = 300, value = function(s) return s.safeJobs or 0 end,
    needs = 'damage' },
  { id = 'scenic5',       name = 'Tour Driver',          desc = 'Complete 5 scenic tours.',                       goal = 5,   reward = 300, value = function(s) return s.scenicTours or 0 end },
  { id = 'mountain',      name = 'Mountain Driver',      desc = 'Complete a Bus Challenge.',                      goal = 1,   reward = 200, value = function(s) return s.challenges or 0 end },
  { id = 'excellent3',    name = 'Five-Star Service',    desc = 'Finish 3 jobs with an Excellent rating.',        goal = 3,   reward = 300, value = function(s) return s.excellentJobs or 0 end },
  -- v1.7.0: Driver Skill Rating (driverSkill.lua)
  { id = 'smooth_operator', name = 'Smooth Operator',   desc = 'Complete a job with excellent smooth driving (90+).', goal = 1, reward = 200, value = function(s) return s.skillSmoothExcellent or 0 end },
  { id = 'safe10',        name = 'Safe Driver',          desc = 'Complete 10 jobs without a collision.',          goal = 10,  reward = 500, value = function(s) return s.skillNoCollisionJobs or 0 end,
    needs = 'damage' },
  { id = 'on_time5',      name = 'On Time',              desc = 'Complete 5 jobs with excellent punctuality (90+).', goal = 5, reward = 300, value = function(s) return s.skillOnTimeJobs or 0 end },
  { id = 'favorite',      name = 'Passenger Favorite',   desc = 'Reach an average passenger satisfaction of 90+ (after 5 rated jobs).', goal = 90, reward = 400,
    value = function(s) return s.skillAvgSatisfaction or 0 end },
  { id = 'pro_rank',      name = 'Professional Driver',  desc = 'Reach the Professional Driver rank (Driver Level 20).', goal = 20, reward = 750,
    value = function(s) return s.driverLevel or 0 end, rank = true },
  { id = 'master_rank',   name = 'Master Driver',        desc = 'Reach the Master Driver rank (Driver Level 35).', goal = 35, reward = 1500,
    value = function(s) return s.driverLevel or 0 end, rank = true },
}

local unlocked -- id -> { at = os.time(), reward = n }

local function load()
  if unlocked then return end
  local ok, t = pcall(jsonReadFile, FILE)
  unlocked = (ok and type(t) == 'table' and type(t.unlocked) == 'table') and t.unlocked or {}
end

local function save() return pcall(jsonWriteFile, FILE, { unlocked = unlocked }, true) end

-- Check all achievements against the stats. Returns the newly unlocked ones ({ id, name, reward }).
-- The caller pays the rewards (once: they are only returned the first time).
function M.check(stats)
  load()
  local new = {}
  for _, a in ipairs(M.LIST) do
    if not unlocked[a.id] then
      local ok, v = pcall(a.value, stats or {})
      if ok and type(v) == 'number' and v >= a.goal then
        unlocked[a.id] = { at = os.time(), reward = a.reward }
        table.insert(new, { id = a.id, name = a.name, reward = a.reward })
      end
    end
  end
  if #new > 0 then
    local ok = save()
    if not ok then -- could not record them: do not pay, try again next time
      for _, n in ipairs(new) do unlocked[n.id] = nil end
      return {}
    end
  end
  return new
end

-- For the Career tab. damageKnown = false: "Safe Driver" says it needs damage data from the game.
function M.uiState(stats, damageKnown)
  load()
  local out, done = {}, 0
  for _, a in ipairs(M.LIST) do
    local ok, v = pcall(a.value, stats or {})
    v = ok and type(v) == 'number' and v or 0
    local u = unlocked[a.id]
    if u then done = done + 1 end
    table.insert(out, { id = a.id, name = a.name, desc = a.desc, goal = a.goal, reward = a.reward,
      value = math.min(a.goal, math.floor(v * 10) / 10), unlocked = u ~= nil,
      at = u and u.at and os.date('%d.%m.%Y', u.at) or nil,
      needsDamage = a.needs == 'damage' and not damageKnown and not u,
      progressText = a.rank and ('Driver Level ' .. math.floor(v) .. ' of ' .. a.goal) or nil })
  end
  return { list = out, done = done, total = #M.LIST }
end

function M.onExtensionLoaded() unlocked = nil load() end

return M
