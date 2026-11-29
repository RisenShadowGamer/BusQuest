-- BusQuest — trip score, job report and fuel bonus (v0.15.0)
-- Pure calculations, no game calls: the main extension collects the data and passes it in.
-- Lenient on purpose: the base pay is always paid; mistakes only lower the bonus.
-- Loaded as extension 'busQuest_tripScore'.

local M = {}

M.CFG = {
  harshPts = 4, harshMax = 20,            -- per harsh acceleration / braking
  doorPts = 6, doorMax = 18,              -- per departure with doors open
  minorDamage = 50, majorDamage = 3000,   -- vehicle damage value (BeamNG map.objects[].damage) since the job started
  minorPts = 8, majorPts = 20,
  -- rating labels (score 0..100) and the bonus they give (share of the base pay)
  labels = { { min = 85, name = 'Excellent', bonus = 0.15 }, { min = 70, name = 'Good', bonus = 0.08 },
             { min = 50, name = 'Average', bonus = 0 }, { min = 0, name = 'Poor', bonus = 0 } },
  -- fuel bonus (only with reliable data)
  fuelMinKm = 2,                          -- shorter trips: no fuel figure
  fuelGoodL100 = 40, fuelOkL100 = 55,     -- litres / 100 km (typical diesel city bus ≈ 35–50)
  fuelGoodBonus = 0.08, fuelOkBonus = 0.04,
  fuelRefillL = 0.5,                      -- fuel went UP by more than this → refuelled → no fuel figure
}

-- d = { harsh, doorWarnings, damage (number|nil), served, total }
-- returns { score, label, stars, penalties = { {what, pts} }, damageKnown, crash }
function M.score(d)
  local C = M.CFG
  local pen = {}
  local score = 100
  local function take(what, pts) if pts > 0 then score = score - pts table.insert(pen, { what = what, pts = pts }) end end
  take('Harsh driving', math.min(C.harshMax, (d.harsh or 0) * C.harshPts))
  take('Drove off with doors open', math.min(C.doorMax, (d.doorWarnings or 0) * C.doorPts))
  local damageKnown = type(d.damage) == 'number'
  local crash = false
  if damageKnown then
    if d.damage >= C.majorDamage then take('Crash / major damage', C.majorPts) crash = true
    elseif d.damage >= C.minorDamage then take('Minor damage', C.minorPts) end
  end
  score = math.max(0, math.min(100, score))
  local label
  for _, l in ipairs(C.labels) do if score >= l.min then label = l break end end
  return { score = score, label = label.name, bonusShare = label.bonus, penalties = pen,
    stars = math.max(1, math.floor(score / 20 * 2 + 0.5) / 2), damageKnown = damageKnown, crash = crash }
end

-- Fuel use from two readings of the same vehicle. f = { startL, endL, startKm, endKm, refilled }
-- returns { ok = true, usedL, km, l100 } or { ok = false, reason }
function M.fuel(f)
  local C = M.CFG
  if not f or type(f.startL) ~= 'number' or type(f.endL) ~= 'number' then return { ok = false, reason = 'no fuel data from this vehicle' } end
  if f.refilled then return { ok = false, reason = 'the tank was refilled during the job' } end
  local km = (f.endKm or 0) - (f.startKm or 0)
  if km < C.fuelMinKm then return { ok = false, reason = 'trip too short to measure' } end
  local used = f.startL - f.endL
  if used < 0 or used ~= used then return { ok = false, reason = 'fuel reading not usable' } end
  return { ok = true, usedL = used, km = km, l100 = used / km * 100 }
end

-- Bonus money. base = pay for the job (never reduced). Returns { rating, fuel, total }
function M.bonuses(base, sc, fuel)
  local C = M.CFG
  base = math.max(0, base or 0)
  local rb = math.floor(base * (sc and sc.bonusShare or 0) + 0.5)
  local fb = 0
  if fuel and fuel.ok then
    if fuel.l100 <= C.fuelGoodL100 then fb = math.floor(base * C.fuelGoodBonus + 0.5)
    elseif fuel.l100 <= C.fuelOkL100 then fb = math.floor(base * C.fuelOkBonus + 0.5) end
  end
  return { rating = rb, fuel = fb, total = rb + fb }
end

return M
