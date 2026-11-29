-- BusQuest — Driver Level, Rank and Reputation (v1.8.0)
-- Career progression without money: experience (XP → Driver Level 1–50 → Rank, never lost) and Reputation
-- (0–1,000, your current standing: up with safe, comfortable driving, down with crashes and poor service, always
-- recoverable). Both come only from COMPLETED jobs, judged by driverSkill.lua from recorded data; collision penalties
-- also count when a job is given up (so a crash cannot be escaped by cancelling). Every number is in M.CFG.
-- Saved in settings/busQuest/career.json (next to the other career files).
-- Loaded as extension 'busQuest_career'.

local M = {}

local FILE = '/settings/busQuest/career.json'

M.CFG = {
  maxLevel = 50,
  -- XP to go from level L-1 to L: firstStep + stepGrowth × (L - 2), at most maxStep
  -- → L2 250, L3 600, L4 1,050, L5 1,600, … ; levels above ~29 take maxStep each
  firstStep = 250, stepGrowth = 100, maxStep = 3000,
  ranks = { -- from level
    { level = 45, name = 'Legendary Driver' }, { level = 40, name = 'Elite Driver' }, { level = 35, name = 'Master Driver' },
    { level = 30, name = 'Tour Specialist' }, { level = 25, name = 'Senior Driver' }, { level = 20, name = 'Professional Driver' },
    { level = 15, name = 'Qualified Driver' }, { level = 10, name = 'City Driver' }, { level = 5, name = 'Junior Driver' },
    { level = 1, name = 'Trainee Driver' },
  },
  startReputation = 500,
  tiers = {
    { min = 900, name = 'Excellent Reputation' }, { min = 750, name = 'Highly Respected' }, { min = 600, name = 'Trusted Driver' },
    { min = 400, name = 'Average Driver' }, { min = 200, name = 'Poor Standing' }, { min = 0, name = 'Untrusted Driver' },
  },
  -- XP for a completed job
  xp = {
    complete = 100,            -- always, for a completed job
    perKm = 3, perKmMax = 150, -- planned distance
    allStops = 25,             -- every required stop served
    satisfactionGood = 25, satisfactionExcellent = 50, -- 75+ / 90+
    smoothGood = 20, smoothExcellent = 40,             -- 75+ / 90+
    safe = 30,                 -- safety 90+ and no collision (damage known)
    punctual = 20,             -- punctuality 85+ (when it was measured)
    tour = 30, scenic = 30, challenge = 40, challengePerDifficulty = 15,
    vipFactor = 1.3,
    tooShort = 10,             -- a completed job that was too short to judge
  },
  -- reputation for a completed job: the job's result without punctuality (BusQuest has no timetables)
  rep = {
    weights = { smooth = 0.35, service = 0.25, route = 0.15, safety = 0.25 },
    -- { from score, change at that score, change at the top of the band }
    bands = { { min = 90, lo = 8, hi = 15 }, { min = 75, lo = 3, hi = 7 }, { min = 60, lo = 0, hi = 2 },
              { min = 40, lo = -10, hi = -3 }, { min = 0, lo = -20, hi = -10 } },
    satisfactionExcellent = 2, satisfactionPoor = -2,   -- 90+ / below 50
    recovery = 3,              -- below 500 reputation, a collision-free job rated 75+ adds this
    streakJobs = 3, streakBonus = 5, -- every 3 safe jobs in a row
    maxGain = 20, maxLoss = -20, -- job part (without collisions)
    crashMax = -60,            -- all collision penalties of one job together
    vipFactor = 1.5,           -- VIP passengers notice more, both ways
  },
  minKm = 0.8, minDriveS = 45, -- shorter completed jobs: tooShort XP, no reputation change (collisions still count)
  repeatMinutes = 20, repeatFactor = 0.5, -- the same route again within this time: half XP and half reputation gain
  -- career unlocks (normal jobs are never locked)
  unlocks = {
    { id = 'city', name = 'City Bus', level = 1, desc = 'City lines and local routes' },
    { id = 'tour', name = 'Bus Tours up to 100 km', level = 1, desc = 'Tour network, regional and sightseeing tours' },
    { id = 'scenic', name = 'Scenic Tours', level = 3, desc = 'Scenic routes wherever you are' },
    { id = 'longtour', name = 'Long tours (over 100 km)', level = 5, desc = 'Long-distance Bus Tours and Scenic Tours' },
    { id = 'premiumChallenge', name = 'Premium challenges', level = 10, desc = 'Bus Challenge roads of difficulty 8/10 and up' },
    { id = 'vip', name = 'VIP charters', level = 20, reputation = 600, desc = 'VIP tours: more XP, passengers notice everything' },
  },
}

local function clamp(v, a, b) return math.max(a, math.min(b, v)) end
local function round(v) return math.floor(v + 0.5) end

-- ---------------------------------------------------------------- curve, ranks, tiers
function M.xpForLevel(level) -- total XP needed to reach `level`
  local C, total = M.CFG, 0
  for l = 2, math.min(level, C.maxLevel) do total = total + math.min(C.maxStep, C.firstStep + C.stepGrowth * (l - 2)) end
  return total
end
function M.levelOf(xp)
  local l = 1
  while l < M.CFG.maxLevel and xp >= M.xpForLevel(l + 1) do l = l + 1 end
  return l
end
function M.rankOf(level)
  for _, r in ipairs(M.CFG.ranks) do if level >= r.level then return r.name end end
  return M.CFG.ranks[#M.CFG.ranks].name
end
function M.tierOf(rep)
  for _, t in ipairs(M.CFG.tiers) do if rep >= t.min then return t.name end end
  return M.CFG.tiers[#M.CFG.tiers].name
end

-- ---------------------------------------------------------------- save
local data
local function fresh(stats)
  stats = stats or {}
  return { version = 1, xp = 0, reputation = M.CFG.startReputation, safeStreak = 0, recent = {}, satisfaction = {},
    -- totals carried over from the existing career stats (nothing is reset)
    jobs = math.floor((stats.jobs or 0) + (stats.challenges or 0)), distanceKm = stats.distanceKm or 0,
    passengers = math.floor(stats.passengers or 0), bestJob = 0, jobsRated = 0 }
end

function M.load(stats)
  if data then return data end
  local ok, t = pcall(jsonReadFile, FILE)
  data = fresh(stats)
  if ok and type(t) == 'table' then
    local function num(v, lo, hi) v = tonumber(v) return (v and v == v and v >= lo and v <= hi) and v or nil end
    data.xp = num(t.xp, 0, 1e9) or 0
    data.reputation = num(t.reputation, 0, 1000) or M.CFG.startReputation
    data.safeStreak = math.floor(num(t.safeStreak, 0, 1e6) or 0)
    data.jobs = math.floor(num(t.jobs, 0, 1e9) or data.jobs)
    data.distanceKm = num(t.distanceKm, 0, 1e9) or data.distanceKm
    data.passengers = math.floor(num(t.passengers, 0, 1e9) or data.passengers)
    data.bestJob = num(t.bestJob, 0, 100) or 0
    data.jobsRated = math.floor(num(t.jobsRated, 0, 1e9) or 0)
    if type(t.recent) == 'table' then
      for _, r in ipairs(t.recent) do
        if type(r) == 'table' and type(r.route) == 'string' and tonumber(r.at) and #data.recent < 10 then table.insert(data.recent, { route = r.route, at = tonumber(r.at) }) end
      end
    end
    if type(t.satisfaction) == 'table' then
      for _, v in ipairs(t.satisfaction) do if num(v, 0, 100) and #data.satisfaction < 10 then table.insert(data.satisfaction, v) end end
    end
  end
  return data
end
local function save()
  local d = data
  d.level = M.levelOf(d.xp)
  d.rank = M.rankOf(d.level)
  d.tier = M.tierOf(d.reputation)
  return pcall(jsonWriteFile, FILE, d, true)
end

function M.level() local d = M.load() return M.levelOf(d.xp) end
function M.reputation() return M.load().reputation end

-- ---------------------------------------------------------------- unlocks
function M.unlocked(id)
  local d = M.load()
  for _, u in ipairs(M.CFG.unlocks) do
    if u.id == id then
      local lv = M.levelOf(d.xp)
      return lv >= u.level and d.reputation >= (u.reputation or 0), u
    end
  end
  return true
end

-- may this job start? info = { mode, km (planned), difficulty, vip, sightseeing (a 📸 Sightseeing tour: a Bus Tour) }
-- → true | false, reason
function M.canStart(info)
  local function need(id)
    local ok, u = M.unlocked(id)
    if ok then return true end
    local d = M.load()
    local why = ('%s unlock at Driver Level %d'):format(u.name, u.level)
    if u.reputation then why = why .. (' with %d+ reputation'):format(u.reputation) end
    return false, why .. (' (you: level %d, reputation %d). Other jobs stay open — every completed job earns XP.'):format(M.levelOf(d.xp), round(d.reputation))
  end
  if info.mode == 'scenic' and not info.sightseeing then local ok, why = need('scenic') if not ok then return ok, why end end
  if (info.mode == 'tour' or info.mode == 'scenic') and (info.km or 0) > 100 then local ok, why = need('longtour') if not ok then return ok, why end end
  if info.mode == 'challenge' and (tonumber(info.difficulty) or 0) >= 8 then local ok, why = need('premiumChallenge') if not ok then return ok, why end end
  if info.vip then local ok, why = need('vip') if not ok then return ok, why end end
  return true
end

-- ---------------------------------------------------------------- after a job
local function repForScore(score)
  for _, b in ipairs(M.CFG.rep.bands) do
    if score >= b.min then
      local top = b.min == 90 and 100 or (b.min == 75 and 89 or (b.min == 60 and 74 or (b.min == 40 and 59 or 39)))
      local f = (score - b.min) / math.max(1, top - b.min)
      return b.lo + (b.hi - b.lo) * clamp(f, 0, 1)
    end
  end
  return 0
end

-- collision penalties of a job (also for a job that was given up)
local function crashPenalty(ev)
  local total, list = 0, {}
  for _, inc in ipairs(ev.incidents or {}) do
    if not inc.harmless and (inc.rep or 0) < 0 then
      total = total + inc.rep
      list[#list + 1] = { name = inc.name, rep = inc.rep, atKm = inc.atKm }
    end
  end
  return math.max(M.CFG.rep.crashMax, total), list
end

-- job = { mode, routeId, plannedKm, passengers, requiredStops, servedStops, difficulty, vip, now (os.time) }
-- ev  = driverSkill.evaluate result. Returns the full report of what changed.
function M.award(ev, job)
  local C, X, R = M.CFG, M.CFG.xp, M.CFG.rep
  local d = M.load()
  local before = { xp = d.xp, level = M.levelOf(d.xp), reputation = d.reputation }
  before.rank, before.tier = M.rankOf(before.level), M.tierOf(before.reputation)
  local xpLines, repLines, msgs = {}, {}, {}
  local function addXp(what, n) n = round(n) if n > 0 then xpLines[#xpLines + 1] = { what = what, xp = n } end end

  local tooShort = (ev.km or 0) < C.minKm or (ev.driveS or 0) < C.minDriveS
  local now = job.now or os.time()
  local repeated = false
  for _, r in ipairs(d.recent) do if r.route == job.routeId and now - r.at <= C.repeatMinutes * 60 then repeated = true end end

  -- XP
  if tooShort then
    addXp('Job completed (too short to judge)', X.tooShort)
  else
    local s = ev.scores
    addXp('Job completed', X.complete)
    addXp(('Distance (%.0f km)'):format(job.plannedKm or 0), math.min(X.perKmMax, (job.plannedKm or 0) * X.perKm))
    if (job.requiredStops or 0) > 0 and (job.servedStops or 0) >= job.requiredStops then addXp('All required stops', X.allStops) end
    if ev.satisfaction and (job.passengers or 0) > 0 then
      if ev.satisfaction >= 90 then addXp('Excellent passenger satisfaction', X.satisfactionExcellent)
      elseif ev.satisfaction >= 75 then addXp('Good passenger satisfaction', X.satisfactionGood) end
    end
    if s.smooth >= 90 then addXp('Smooth driving', X.smoothExcellent) elseif s.smooth >= 75 then addXp('Smooth driving', X.smoothGood) end
    if s.safety >= 90 and ev.collisionFree then addXp('Safe driving', X.safe) end
    if s.punctuality and s.punctuality >= 85 then addXp('Good punctuality', X.punctual) end
    if job.mode == 'tour' then addXp('Bus Tour', X.tour)
    elseif job.mode == 'scenic' then addXp('Scenic Tour', X.scenic)
    elseif job.mode == 'challenge' then addXp('Bus Challenge', X.challenge + (tonumber(job.difficulty) or 0) * X.challengePerDifficulty) end
  end
  local xp = 0
  for _, l in ipairs(xpLines) do xp = xp + l.xp end
  if job.vip and not tooShort then
    local extra = round(xp * (X.vipFactor - 1))
    xpLines[#xpLines + 1] = { what = 'VIP charter', xp = extra }
    xp = xp + extra
  end
  if repeated then
    local cut = round(xp * (1 - C.repeatFactor))
    xpLines[#xpLines + 1] = { what = 'Same route again within ' .. C.repeatMinutes .. ' min', xp = -cut }
    xp = xp - cut
  end

  -- reputation: the job's result (no punctuality: there are no timetables), passengers, recovery, collisions
  local repJob, repBonus = 0, 0
  local repScore
  if not tooShort then
    local sum, w = 0, 0
    for k, wt in pairs(R.weights) do if ev.scores[k] then sum, w = sum + ev.scores[k] * wt, w + wt end end
    repScore = math.min(w > 0 and round(sum / w) or 50, ev.cap or 100) -- a collision limits the job result too
    repJob = repForScore(repScore)
    if ev.satisfaction and (job.passengers or 0) > 0 then
      if ev.satisfaction >= 90 then repJob = repJob + R.satisfactionExcellent elseif ev.satisfaction < 50 then repJob = repJob + R.satisfactionPoor end
    end
    if job.vip then repJob = repJob * R.vipFactor end
    repJob = clamp(repJob, R.maxLoss, R.maxGain)
    if repeated and repJob > 0 then repJob = repJob * C.repeatFactor end
    repJob = round(repJob)
    repLines[#repLines + 1] = { what = ('Job result (%d/100)'):format(repScore), rep = repJob }
    -- recovery: safe, good jobs rebuild a poor reputation faster; a run of safe jobs earns a bonus
    local safe = ev.collisionFree and repScore >= 75
    if safe then d.safeStreak = d.safeStreak + 1 elseif not ev.collisionFree or repScore < 60 then d.safeStreak = 0 end
    if safe and d.reputation < C.startReputation then repBonus = repBonus + R.recovery repLines[#repLines + 1] = { what = 'Recovering through safe driving', rep = R.recovery } end
    if safe and d.safeStreak > 0 and d.safeStreak % R.streakJobs == 0 then
      repBonus = repBonus + R.streakBonus
      repLines[#repLines + 1] = { what = ('%d safe jobs in a row'):format(d.safeStreak), rep = R.streakBonus }
    end
    if repeated and repBonus > 0 then repBonus = 0 end
  else
    repLines[#repLines + 1] = { what = 'Job too short to change your reputation', rep = 0 }
  end
  local repCrash, crashes = crashPenalty(ev)
  for _, c in ipairs(crashes) do repLines[#repLines + 1] = { what = ('Collision: %s'):format(c.name), rep = c.rep } end
  if #crashes > 0 and repCrash == R.crashMax then repLines[#repLines + 1] = { what = 'Collision penalties capped for this job', rep = 0 } end

  local repChange = repJob + repBonus + repCrash
  d.reputation = clamp(d.reputation + repChange, 0, 1000)
  d.xp = d.xp + math.max(0, xp)
  d.jobs = d.jobs + 1
  d.distanceKm = d.distanceKm + (ev.km or 0)
  d.passengers = d.passengers + (job.passengers or 0)
  if not tooShort then
    d.jobsRated = d.jobsRated + 1
    d.bestJob = math.max(d.bestJob, ev.overall or 0)
    if ev.satisfaction and (job.passengers or 0) > 0 then
      table.insert(d.satisfaction, 1, ev.satisfaction)
      while #d.satisfaction > 10 do table.remove(d.satisfaction) end
    end
  end
  table.insert(d.recent, 1, { route = job.routeId or '?', at = now })
  while #d.recent > 10 do table.remove(d.recent) end
  save()

  local after = { xp = d.xp, level = M.levelOf(d.xp), reputation = d.reputation }
  after.rank, after.tier = M.rankOf(after.level), M.tierOf(after.reputation)
  -- messages from what happened (no canned praise)
  if repCrash < 0 then msgs[#msgs + 1] = 'Reputation reduced due to ' .. (#crashes == 1 and 'a collision.' or (#crashes .. ' collisions.')) end
  if repBonus > 0 and before.reputation < C.startReputation then msgs[#msgs + 1] = 'Your reputation is recovering through safe driving.' end
  if repeated then msgs[#msgs + 1] = 'You drove this route less than ' .. C.repeatMinutes .. ' minutes ago: half XP and half reputation gain.' end
  if tooShort then msgs[#msgs + 1] = ('The job was too short to judge (under %.1f km or %d s in service).'):format(C.minKm, C.minDriveS) end
  if after.level > before.level then msgs[#msgs + 1] = ('Level up! You are now level %d.'):format(after.level) end
  if after.rank ~= before.rank then msgs[#msgs + 1] = ('New rank: %s.'):format(after.rank) end
  local newUnlocks = {}
  for _, u in ipairs(C.unlocks) do
    local was = before.level >= u.level and before.reputation >= (u.reputation or 0)
    local now2 = after.level >= u.level and after.reputation >= (u.reputation or 0)
    if now2 and not was then newUnlocks[#newUnlocks + 1] = u.name end
  end
  return { before = before, after = after, xp = xp, xpLines = xpLines, repChange = round(repChange), repJob = repJob, repBonus = repBonus,
    repCrash = repCrash, repLines = repLines, repScore = repScore, tooShort = tooShort, repeated = repeated, messages = msgs,
    unlocked = newUnlocks, levelUp = after.level > before.level, rankUp = after.rank ~= before.rank,
    nextLevelXp = after.level < C.maxLevel and M.xpForLevel(after.level + 1) or nil, levelXp = M.xpForLevel(after.level) }
end

-- a job given up: no XP, no reputation for the drive, but its collisions still count
function M.abandon(ev)
  local d = M.load()
  local repCrash, crashes = crashPenalty(ev or {})
  if repCrash < 0 then
    d.reputation = clamp(d.reputation + repCrash, 0, 1000)
    d.safeStreak = 0
    save()
  end
  return { repCrash = repCrash, crashes = crashes, reputation = d.reputation }
end

-- for the career stats (achievements): numbers only
function M.statsFor()
  local d = M.load()
  return { driverLevel = M.levelOf(d.xp), driverXp = d.xp, reputation = d.reputation }
end

-- phone: Driver Profile
function M.uiProfile()
  local d = M.load()
  local lv = M.levelOf(d.xp)
  local cur, nxt = M.xpForLevel(lv), lv < M.CFG.maxLevel and M.xpForLevel(lv + 1) or nil
  local unl = {}
  for _, u in ipairs(M.CFG.unlocks) do
    unl[#unl + 1] = { name = u.name, desc = u.desc, level = u.level, reputation = u.reputation,
      open = lv >= u.level and d.reputation >= (u.reputation or 0) }
  end
  local nextRank
  for i = #M.CFG.ranks, 1, -1 do local r = M.CFG.ranks[i] if r.level > lv then nextRank = r break end end
  local sat = 0
  for _, v in ipairs(d.satisfaction) do sat = sat + v end
  return { xp = round(d.xp), level = lv, rank = M.rankOf(lv), maxLevel = M.CFG.maxLevel,
    levelXp = cur, nextXp = nxt, xpInto = round(d.xp - cur), xpNeed = nxt and round(nxt - d.xp) or nil,
    progress = nxt and round((d.xp - cur) / (nxt - cur) * 100) or 100,
    nextRank = nextRank and nextRank.name or nil, nextRankLevel = nextRank and nextRank.level or nil,
    reputation = round(d.reputation), tier = M.tierOf(d.reputation), repProgress = round(d.reputation / 10),
    jobs = d.jobs, distanceKm = math.floor(d.distanceKm * 10 + 0.5) / 10, passengers = d.passengers, bestJob = round(d.bestJob),
    satisfaction = d.satisfaction, satisfactionAvg = #d.satisfaction > 0 and round(sat / #d.satisfaction) or nil,
    safeStreak = d.safeStreak, unlocks = unl }
end

function M._reset() data = nil end
function M.onExtensionLoaded() data = nil end

return M
