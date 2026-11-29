# PROJECT_PLAN.md — BusQuest: Tours, Routes & Challenges (BeamNG.drive / BeamNG.Earth bus mod)

Central reference for the project. Update after every stage.

## Current status
- **Mod name:** BusQuest: Tours, Routes & Challenges (by Shadow) — called "Bodø Bus Tours" before v1.2.0
- **Current version:** 1.10.5 (mod: `BusQuest_Tours_Routes_Challenges_v1.10.5.zip`, release folder `BusQuest - Tours, Routes & Challenges v1.10.5/`), BusQuest helper 1.0.4 — the inside next-stop screen shows the next stop. 1.10.4: sign kept after a respawn, stops moved to your side of the road, the bus keeps its look. 1.10.3: the stock destination sign shows the line. 1.10.2: nearby lines chosen by distance. 1.10.1: local lines for routes mapped with role-less stops (Oshawa). 1.10.0: optional Realistic ticket system + BusQuest Ticket Machine app, BusQuest Messages app, messages shown once. 1.9.10: new BusQuest picture (phone, UI Apps preview, GitHub). 1.9.9: optional WayLine integration (signs, stop list, announcements). 1.9.8: acceleration and braking checks more tolerant. 1.9.7: sharp-turn check much more tolerant (no sharp turns at walking pace). 1.9.6: Entur lines in Norway where OSM has none; the bus spawns on the road and spawn contact costs nothing; no false harsh braking / sharp turn after BeamNG.Earth loading pauses. 1.9.5 / helper 1.0.2: honest OSM counts + local routes at real bus stops. 1.9.4 / helper 1.0.1: lines with unnamed stop positions found. 1.9.3: built-in Bodø city lines removed. 1.9.2: travelling keeps the same career (clear start menu). 1.9.1: bus choice on the phone (normal BeamNG bus or the Marcopolo, tours only or all jobs). 1.9.0: passengers visible in the seats. 1.8.1: fix false "drive smoother" complaints. 1.8.0: Driver Level, Rank & Reputation. Before: 1.7.0 (Driver Skill Rating, optional Marcopolo), 1.6.0 — worldwide: own BusQuest helper (companion program), bundled world town list, real bus lines / regional tours / sightseeing anywhere on BeamNG.Earth, map adapter for other maps, three-way location tags
- **Current stage:** 11 — Integration + release — **DONE (code review + simulations); in-game test by the player pending**
- **Next stage:** none planned — in-game testing and bug reports
- City Bus (v0.5.0): route start confirmed working in-game by the user (line 1, 32 stops). Full route not yet reported.
- **Base project:** `bodo_bus_tours.zip` v0.1 (BeamNG.Earth add-on, needs BeamNG.Earth 1.8+)
- Stage numbers follow the development order in the original brief (1 = inspect).

---

## 1. Existing project (inspected 2026-11-22)

| File | What it does | Lines |
|---|---|---|
| `scripts/bodo_bus_tours/modScript.lua` | Loads the extension, keeps it loaded across levels | 3 |
| `lua/ge/extensions/bodoBusTours.lua` | All logic: job state machine, bus spawn, stop detection, passengers, pay/rating, stats, phone state | 538 |
| `ui/modules/apps/BodoBusPhone/` (app.json/js/css) | Angular phone app: Jobs, Career, Settings tabs; active job and summary screens | 245 |
| `gameplay/bodoBusTours/routes_bodo.json` | Lines 1, 2, 3 in Bodø, both directions (6 routes, 18–26 stops, NSR stop positions) | 900 |
| `fetch_osm_routes.py` (outside the mod) | PC tool: downloads OSM bus route relations with ordered stops into the same JSON format | — |

### Systems that already work (v0.1)
- BeamNG.Earth API wrapper (`beamngEarth_api` v1): `ready`, `inWorld`, `pose` (lat/lon/speed), `toGame`, `teleport`, `gpsSet`/`gpsClear`, `notify`, `on('teleported')`.
- Job flow: teleport → spawn bus (`core_vehicles.replaceVehicle`) → face next stop → serve 5 stops → summary.
- GPS route to each stop drawn by BeamNG.Earth (follows real roads).
- Stop detection: within 30 m and below 0.8 m/s, must be in the job bus.
- Stop marker (debugDrawer cylinder + label).
- Passengers: board/leave per stop, clamped to `0..capacity`.
- Pay, comfort (harsh acceleration), 1–5★ rating, career stats.
- Saving: settings + career stats to `settings/bodoBusTours/`.
- "End job" button.

### Reuse
- **Keep as-is:** Earth API wrapper, teleport/spawn/orient flow, GPS per stop, stop detection, marker drawing, route JSON format, OSM fetch tool, phone app shell and styling, settings/stats saving.
- **Extend:** passengers (capacity per bus), phone (new mode/distance screens), route data (more cities, tour/challenge routes).

### Conflicts with the new requirements
| Existing behaviour | Requirement | Plan / status |
|---|---|---|
| Doors "open" on a 6 s dwell timer; 5 s boarding timer at start | No timers; button procedure | **Done**: timers removed (v0.5.0), button procedure (v0.8.0) |
| Timetable, on-time bonus, "late" tile | City Bus "at own pace", no timers | **Removed (v0.5.0)** |
| Capacity hard-coded to 70 | Capacity from the bus | **Done (v0.10.0)**: per-bus capacity (phone / vehicles.json / default 70) |
| Job length = 5 stops | Distance in km | **Done (v0.5.0)**: stop list built to the chosen km |
| End job deletes the job | Return to Normal Driving keeps the save | Add "Pause / Normal driving"; keep End job separately |
| Only stats saved | Full trip save/resume | New save file (stage 9) |
| All logic in one file | Modular | Split into modules in stage 1 |

### Small issues found
- README says `tools/fetch_osm_routes.py`, but the script is in the package root.
- Doors are not physically opened on the bus, only simulated.

---

## 2. Requirements

### 2.1 Game modes
**City Bus**
- Choose city/area, bus line and distance.
- Drive between several stops, pick up / drop off passengers.
- No time pressure; finish at your own pace.

**Bus Tour**
- Long trips between cities (e.g. Bodø → Mosjøen).
- Choose start city, then a destination or a direction (N/S/E/W where possible), and a distance.
- Route follows real roads (BeamNG.Earth GPS). No straight lines through terrain/water/buildings.
- Several stops along the way. No timers.

**Bus Challenge**
- Narrow, mountain, steep, hairpin, tight, rural, winding roads with elevation changes.
- After finishing, generate a new challenge and continue.
- Real roads; predefined/configurable challenge routes if automatic difficulty detection is unreliable.

### 2.2 Distance selection (City Bus + Bus Tour)
| Category | Range |
|---|---|
| Short | 1 – 30 km |
| Medium | 31 – 100 km |
| Long | 101 – 1000 km |

- Up/down arrows, 1 km steps, number input, shown in km.
- Clamped to the selected category.
- Target is approximate; the real route length is shown.

### 2.3 Passenger system
- Show `Passengers: X / Y`.
- Y from per-bus config (default 70).
- Every stop: some leave, some board; always `0 ≤ X ≤ Y`.

### 2.4 Bus stop controls (phone buttons)
**Since v0.11.0:** Stop → Open Doors (passengers off/on) → Close Doors → drive. (Lowering/raising the bus was removed.)
- Doors only operate while standing still; passengers only change at a valid stop with the doors open; no timers.
- Doors use the bus's own controls where it has them, mapped per bus in config. Missing → simulated, and the phone says so.

### 2.5 Save and normal driving
Saved: mode, route, start city, destination, current stop, trip progress, passengers, capacity, selected distance, completed stops, stop-procedure state.
- Resume saved trip.
- Return to Normal Driving: stops the trip logic and hides trip UI, keeps the save. (**Done in v0.13.0**, see Stage 10.)

---

## 3. Development stages
| # | Stage | Status |
|---|---|---|
| 1 | Inspect project + create plan | **Done** |
| 2 | Foundation: shared trip state module | **Done** (in-game test pending) |
| 3 | Phone menu: mode select (City Bus / Bus Tour / Challenge) | **Done** (in-game test pending) |
| 4 | Distance selection | **Done** (in-game test pending) |
| 5 | City Bus (distance-based stop lists on existing lines) | **Done** (start confirmed in-game) |
| 6 | Bus Tour (city-to-city via Earth GPS) | **Done** (in-game test pending) |
| 7 | Bus Challenge (predefined routes) | **Done** (in-game test pending) |
| 8 | Passenger system (per-bus capacity, X / Y display) | **Done** (in-game test pending) |
| 9 | Bus stop controls (doors only since v0.11.0 rework) | **Done** (in-game test pending) |
| 10 | Saving + Return to Normal Driving | **Done** (in-game test pending) |
| 11 | Integration + testing | **Done** (v1.0.0; in-game test pending) |

### Stage 2 — what was built
- New `lua/ge/extensions/bodoBusTours/tripState.lua` (extension `bodoBusTours_tripState`). Holds: mode (`city`/`tour`/`challenge`), route (id, ref, name, color), start, destination, stop list with done flags, current stop, passengers, capacity, distance driven / planned, status (`idle`/`preparing`/`atStop`/`driving`/`finished`) and `active` flag.
- Passengers always clamped to `0..capacity`; lowering capacity caps passengers; current stop clamped to the stop list.
- `setActive(false)` keeps the trip data (for Return to Normal Driving later).
- `bodoBusTours.lua`: declares it as a dependency, creates a `city` trip on Start job, mirrors the job into it every frame (`syncTrip`), marks it finished at the end, clears it on End job / cancel / level exit. Gameplay unchanged.
- Phone state now includes `trip` (not displayed yet).
- `modScript.lua` loads both extensions and keeps both loaded across levels.
- Console helpers: `bodoBusTours_tripState.debugPrint()`, `dump(bodoBusTours_tripState.get())`, `bodoBusTours_tripState.selfTest()`.

### Stage 3 — what was built
- Phone (existing BeamNG UI app, AngularJS directive `bodoBusPhone`, `bngApi.engineLua`) now opens on a **main menu**: City Bus, Bus Tour, Bus Challenge, plus "Close phone · normal driving".
- **City Bus screen:** the existing line picker + Start job (unchanged behaviour), with a back arrow.
- **Bus Tour / Bus Challenge screens:** placeholders with the future fields (start city, direction, distance / challenge, road type) and disabled Start buttons.
- **Close (✕) in the status bar on every screen** → phone shrinks to a small 🚌 button (shows line + next stop if a job runs). Tap it to reopen. Closed/open is remembered (localStorage, wrapped in try/catch).
- Tapping the Jobs tab again returns to the main menu. Career and Settings tabs unchanged.
- No Lua changes in this stage.

### Stage 4 — what was built
- New `lua/ge/extensions/bodoBusTours/distance.lua` (extension `bodoBusTours_distance`): the only place with the category rules.
  - Short 1–30, Medium 31–100, Long 101–1000 km (labels show 1–30 / 30–100 / 100–1000 as requested).
  - One selection per mode: `city` (default Short 10 km) and `tour` (default Medium 60 km).
  - `get(mode)` → `{category, km, min, max, name, label}` — **this is what route generation will read.**
  - `setCategory` keeps km if it fits, else moves to the nearest edge. `step(mode, ±1)` clamps at the edges. `setKm` rejects text, decimals and out-of-range values and changes nothing.
  - Saved to `settings/bodoBusTours/distance.json`, restored on load.
- Phone: selector on the City Bus and Bus Tour screens — 3 category buttons, big km box (type + Enter), ▲/▼ (1 km, greyed out at the edges), allowed range, error text. The phone gets the rules from Lua and checks typed values instantly; Lua checks again.
- `tripState` stores the selected distance on new trips (`selectedDistance`).
- City Bus jobs still use 5 stops until stage 5. Version shown at the bottom of Settings.

### Stage 5 — what was built (v0.5.0)
- **Configurable route system with verified locations** (no random coordinates):
  - `gameplay/bodoBusTours/cities.json` lists cities/areas → each points to a routes file (same format `fetch_osm_routes.py` writes). Bodø = lines 1, 2, 3 in both directions, stop positions from the national stop register (NSR).
  - Adding a city = run `fetch_osm_routes.py --city X --bbox …`, put the file in `gameplay/bodoBusTours/`, add an entry to `cities.json`.
  - Routes can set their own `name` and `description`; otherwise they are generated ("From A to B via hub1 and hub2. N stops, about X km one way.").
- New `lua/ge/extensions/bodoBusTours/cityRoutes.lua` (extension `bodoBusTours_cityRoutes`):
  - Loads and checks the data (skips stops without valid lat/lon, routes with < 2 stops).
  - `buildPlan(city, line, km, startStop)`: follows the line stop by stop; at the end of the line it continues on the **return direction of the same line** (like a real city bus) until the chosen distance; ends at the stop closest to the target. Each plan has start, destination, route name, distance, stops, description.
  - Distance = straight line between stops × 1.35 (estimate, see limitations).
- `bodoBusTours.lua`:
  - `startCity(city, line)` (old `startJob(line)` still works). Starts at the line's first stop (or nearest stop if "Teleport to start" is off; must be within 3 km).
  - **No timers:** no boarding wait at the start, no doors-open wait; a stop is served as soon as the bus stands still (< 0.8 m/s) within 30 m. Timetable and on-time bonus removed. Only technical waits remain (BeamNG.Earth loading, bus spawn, max 60 s safety timeout).
  - Driving to each stop uses BeamNG.Earth's GPS (real roads); the marker turns green inside the stop zone.
  - Phone gets a 7-stop window, km left, headsign of the current direction.
  - Rating now only from smooth driving. Passenger logic is the old v0.1 logic (unchanged; stage 8 replaces it).
- Phone City Bus screen: 1 city/area chips → 2 line list (description when selected) → 3 distance selector → 4 route preview (start, destination, stops, ≈ km, description) → Start route.
- `modScript.lua`: sets unload mode before loading (fixes the 3 warnings in the log).

### Stage 6 — what was built (v0.6.0)
- **Tour road network** `gameplay/bodoBusTours/tours_nordland.json`: 31 stops (15 towns) from Bodø to Trondheim, Sulitjelma, Junkerdal, Bognes, Ørnes/Glomfjord, Sandnessjøen; 30 road sections (Rv80, Rv17, E6, Rv77, Rv78, Fv830).
  - Every stop is a point **snapped onto the road** by the OSRM router (OpenStreetMap data); every section's km is the **OSRM driving distance** (no ferries). Checked 2026-11-22. Bodø → Mosjøen via the stops = 327.5 km (OSRM direct: 316 km; the bus goes through town centres).
  - Points that snapped to a side road (Valnesfjord: +16 km detour) were left out.
- New `lua/ge/extensions/bodoBusTours/tourRoutes.lua` (extension `bodoBusTours_tourRoutes`):
  - Shortest road path (Dijkstra on road km) — never straight lines.
  - **Destination mode:** route to the chosen town; if it doesn't match the chosen km → note + alternatives (stop on the way near the chosen km; return trip if the km is longer). Optional return trip (there and back).
  - **Direction mode:** stops within ±60° of N/E/S/W (by bearing from the start town); picks the stop whose road km is closest to the target, preferring tours inside the selected category. If the direction has no roads → explains why and offers the directions that exist. If the target is longer than the longest one-way tour → return trip to the stop nearest half the distance + "one way" alternative. If shorter than the first stop → note (suggests City Bus). If the tour ends at a small stop → offers the next town.
  - Directions per start town with "up to X km", destination list with road km.
- `bodoBusTours.lua`: shared `startPlan()` for City Bus and Bus Tour; `tourSelect`, `generateTour`, `useTourAlternative`, `startTour`, `newTourFromHere`. Tour stops use a 40 m zone. Teleport off: must be within 5 km of the start town. No timers (same stop rule as City Bus).
- Phone Bus Tour screen: 1 starting town → 2 Direction (compass, unavailable ones greyed with "no roads") or Destination (towns with road km, return-trip switch) → 3 distance → 4 Generate route → result (start, turn, destination, stops, road km, stop names), notes, alternatives (tap to use) → Start tour.
- **Completion screen** (tour): "Welcome to <town>", stats, **New tour from <town>** (next tour starts where you are), **Return to normal driving** (closes the phone). City Bus summary: New route / Return to normal driving. End button says End route / End tour.

### v0.6.1 — start at bus terminals
- Request: start at a bus terminal if there is one, otherwise in an open area like a parking lot.
- **Start points** (`start` on each tour town, `terminal` on each City Bus city) come from the national stop register (Entur geocoder, NSR stop places) and are snapped onto the road with OSRM. Order of preference:
  1. **Bus terminal / bus station** — Bodø sentrumsterminal, Fauske rutebilstasjon, Sandnessjøen bussterminal, Steinkjer stasjon (registered bus station), Trondheim S (registered bus station).
  2. **Station served by buses and trains** — Mo i Rana, Mosjøen, Rognan, Grong, Levanger, Stjørdal (no separate bus terminal registered).
  3. **Open area** — Ørnes kai, Bognes ferjekai (ferry quays).
  4. **Bus stop** (fallback) — Glomfjord, Sulitjelma skole: no terminal registered and **no parking data available** (see limitations).
- **Bus Tour:** tours start and end at these points (first and last stop). Road km from the start point to the town's tour stop (OSRM) is added to the first/last leg; destination list includes it too.
- **City Bus:** new setting "City Bus: start at bus terminal" (default on). The bus appears at Bodø sentrumsterminal and drives **not in service** to the line's first stop (phone: "Not in service · drive to the first stop"); passengers board at the first stop. Off = start right at the first stop (old behaviour). Needs "Teleport to start" on.
- **Data fix:** Bognes moved to the real ferry quay (it was 6 km south); Ulsvåg–Bognes = 22.3 km (OSRM).

### Stage 7 — what was built (v0.7.0)
- **Why predefined:** the game gives a mod no reliable road width, gradient or curvature data, so automatic difficulty detection is not reliable. Challenges are a **configurable list** (`gameplay/bodoBusTours/challenges.json`), checked outside the game.
- **12 challenge roads.** Request: anywhere in the world is fine as long as the difficulty fits.

  | Route | Road | Region | km | Difficulty basis |
  |---|---|---|---|---|
  | Stelvio Pass from Prato | SS38 | Italy | 25.2 | 48 numbered hairpins, 7.4 % avg, ~1,850 m climb (climbfinder, cycloclimbing) |
  | Lysevegen from Lysebotn | Fv500 | Norway (Rogaland) | 8.5 | 27 hairpins, partly single-track, 9.4 % avg / 16 % max, hairpin in a tunnel (visitnorway, dangerousroads, Wikipedia) |
  | Sa Calobra → Lluc | MA-2141 / MA-10 | Spain (Mallorca) | 23.7 | 26 hairpins, 270° loop, coaches use it (Cycling UK) |
  | Transfăgărășan north side | DN7C | Romania | 32.2 | steep hairpins, S-curves, to 2,042 m (Wikipedia; 25 hairpins per climbfinder) |
  | Trollstigen from Åndalsnes | Fv63 | Norway (Møre og Romsdal) | 19.6 | 11 hairpins, 10 % (dangerousroads) |
  | Melfjord mountain road | Melfjordveien | Nordland | 61.0 | most winding in Nordland: 1.94 × straight line, 7 sharp bends (measured) |
  | Kystriksveien Saltstraumen → Inndyr | Rv17 | Nordland | 62.6 | narrow winding coast road; 1.87 ×, 7 sharp bends (measured) |
  | Villmarksveien | Fv | Nordland | 64.5 | very narrow, meeting places only (nordnorge.com) |
  | Saltfjellet pass | E6 | Nordland | 42.7 | mountain plateau, closed in winter until 1968 (Wikipedia) |
  | Graddis climb | Rv77 | Nordland | 19.7 | climb from Saltdalen (~155 m) towards the Swedish border |
  | Glomfjord → Ørnes | Rv17 | Nordland | 18.3 | tunnels, sweeping bends above the fjord |
  | Sulitjelma (warm-up) | Fv830 | Nordland | 38.0 | gentle, difficulty 1 |
- **Every point is on a real road:** start, finish and checkpoints are vertices of the OSRM road geometry (OpenStreetMap); km = OSRM driving distance. Measured for each route: sinuosity (road km / straight km) and sharp bends (≥ 90° in the simplified outline — Trollstigen shows exactly 11 near-reversals, matching its 11 hairpins).
- **Left out on purpose:** old Junkerdalsura road (replaced by Kjernfjell tunnel, protected heritage road); old road over Korgfjellet (routing could not be forced over it without guessing, OSRM took the tunnel).
- New `lua/ge/extensions/bodoBusTours/challengeRoutes.lua` (extension `bodoBusTours_challengeRoutes`): picks a **random** route that fits the chosen distance (±10 %, preferring the selected category); variants: full road, first part of a road (ends at a checkpoint), or there-and-back (×n) for longer distances. "Another challenge" never repeats the current road. Filter: anywhere in the world / near Bodø (Nordland). A route can also be chosen from the list.
- Distance selection has its own setting for challenges (default Short 25 km).
- **Gameplay (no timers):** checkpoints about every 4–5 km are passed by **driving through** them (40 m zone, any speed); the **finish needs a stop**. No passengers on challenges. Rating = smooth driving.
- **Completion screen:** challenge name, rating, **distance driven**, planned km, checkpoints, driving time; buttons **Generate another challenge**, **Continue playing** (back to the main menu), **Return to normal driving**. Career counts completed challenges.
- Teleport safety limit raised to 120 s (far-away challenges take longer for BeamNG.Earth to load).

### Stage 8 — what was built (v0.10.0): passenger system
- New `lua/ge/extensions/bodoBusTours/passengers.lua` (extension `bodoBusTours_passengers`).
- **Capacity per bus model:** BeamNG has no documented seat-count value to read, so capacity is configurable: 1. your setting (phone › Settings › Passenger capacity, −5/−1/+1/+5, saved to `settings/bodoBusTours/passengers.json`), 2. `"capacity"` for the model in `gameplay/bodoBusTours/vehicles.json`, 3. `"defaultCapacity"` (70). The model is read from the spawned bus (`getJBeamFilename`). During a route the capacity cannot be set below the passengers on board.
- **Exchange at every stop** (`P.exchange`, pure function, no timers): with the door procedure when the doors open (since v0.11.0); without it when the bus stops.
  - City Bus: up to 45 % of those on board leave; 0–6 × weight board (first stop 3–12 × weight). Weight 2 at hub stops (cities.json `hubs`).
  - Bus Tour: towns: up to 50 % leave, 0–12 board; small stops: up to 15 % leave, 0–4 board; first stop 10–30 board.
  - Bus Challenge: a group (50–90 % of the seats) boards at the start, everyone leaves at the finish; nothing at checkpoints.
  - Last stop: everyone leaves. Boarding is capped by free seats; leaving by those on board → always 0 ≤ count ≤ capacity.
- **Tracked:** current passengers, capacity, boarded (total), left (total), seats free, last stop's off/on; trip state gets capacity + passengers; summary shows boarded, left, capacity; career counts boarded passengers.
- **Phone:** counter card "Passengers: 32 / 70" with fill bar, seats free, boarded/left totals, last stop "x off · y on" (all modes).

### v0.9.0 — Bus Challenge: real-world extreme roads (replaces the v0.7.0 route list)
- **Why:** the v0.7.0 challenges were too straight / too easy (mostly Nordland roads chosen by distance).
- **Database** `gameplay/bodoBusTours/challenges.json` (v2), separate from the logic. Per road: id, name, road, country, region, `status` (verified / unverified), `maps` (`beamng_earth`), start / finish / checkpoints (points on the road from OSRM geometry), km (OSRM), `facts` (only what the cited sources state: hairpins, maxGradePct, maxAltitudeM, narrow, singleTrack, surface, cliff, busTraffic, limitedPassing …; missing = unknown), `measured` (from the simplified OSRM outline, lower bounds: sinuosity, bends ≥ 90°, reversals ≥ 135° and where they are, share of long straight segments), busSuitability, description, source. An `inspired` section is reserved for map-specific "Real-World Inspired" routes (none verified yet).
- **Difficulty score 0–10** (calculated in `challengeRoutes.lua` at load): hairpins (sourced count or measured reversals) up to 3 · bend density up to 1.5 · winding (sinuosity) up to 1.5 · gradient (≥ 8 % 0.5, ≥ 12 % 1, ≥ 25 % 2.5) · single-track 1.5 / narrow 1 · cliff 0.5 · unpaved 0.5 · oncoming buses 0.5 · altitude (≥ 3000 m 0.5, ≥ 4000 m 1) · minus a penalty when > 40 % of the distance is long straight segments. Labels: ≥ 8 Extreme, ≥ 6.5 Very hard, ≥ 5 Hard, else Moderate. "Why it is hard" lists only the facts/measurements behind the score.
- **Boring routes rejected:** score < 4.0 or > 60 % straight → never generated (can still be picked by hand from the list, with a note).
- **Map compatibility:** current map from `getMissionFilename()` (+ BeamNG.Earth API `inWorld`). Real roads are offered only on BeamNG.Earth; on other maps the list shows "Needs BeamNG.Earth" and generation explains that no real or verified inspired route exists there. No route is ever renamed to pretend to be a famous road.
- **Challenge types:** Mountain Hairpin (≥ 10 hairpins), Narrow Road (narrow/single-track), Cliffside (cliff), Extreme Mountain (≥ 6.5 and narrow / ≥ 3000 m / ≥ 12 %), Long Mountain (≥ 60 km).
- **Generation:** difficulty first. Only accepted roads; variants: full road, first part (only if it keeps ≥ 60 % of the measured hairpins), or there-and-back ×n — never padded with easy roads. Pick at random among roads within ±35 % of the chosen km (inside the category), weighted by difficulty² and closeness; otherwise the closest suitable road with an explanation.
- **Roads (12 playable):** Lysevegen 8.5 · Sach Pass 8.0 · Sa Calobra 7.5 · Kotor Serpentine 7.0 · Nujiang 72 Turns (G318) 6.5 · Transfăgărășan 6.5 · Stelvio 6.5 · Skippers Canyon 6.0 · Hardknott 5.0 · Trollstigen 5.0 · Amalfi 5.0 · Zoji La 4.5. **Rejected by the score:** Karakoram Highway 3.5 (well-paved highway), Halsema Highway 1.0, all 7 Nordland roads. **Unverified (not offered):** Yungas Road (router follows the new Route 3: 81 km vs 64 km), Guoliang Tunnel Road (tunnel not matched to a drivable road).
- **Phone:** type chips, world / near Bodø, distance, Generate → name, real road / inspired, road, region, country, difficulty x/10 + label, type, distance, start, destination, why it is hard, description, bus info, source; Start / Another challenge; list of all roads with difficulty and availability (rejected / unverified / needs map). Completion screen adds country, difficulty and start → destination.
- Files changed: `challengeRoutes.lua` (rewritten), `challenges.json` (v2), `bodoBusTours.lua` (type selection, map info, summary fields), `app.js` / `app.css` (challenge screen + summary), `app.json` (version).

### v1.10.5 — the inside "next stop" screen
**Reported (Discord, RallyCanada9WRX):** in first person, the screen inside the bus says the next stop is "end of line".
**Cause:** 1.10.3 sent `bus_setLineInfo` with routeID / direction / routeColor only. The stock citybus's interior signage builds its stop list from the same event's `tasklist`, an ordered `{triggerName, stopName, pos}` list, and advances on `bus_onDepartedStop` (BeamMP issue #977, which documents the vanilla citybus controller; the controller file itself was not read). No tasklist → nothing ahead → "end of line".
**Fix:** `signTasklist(job)`: the stops from the current target on (max 60), each `{trigger, name, vec3 pos, triggerName=, stopName=, pos=}` (positional and named fields, since the exact form was not seen); syncSign sends it again whenever `job.idx` changes (job.signIdx), so the first entry is always the next stop; no bus_onDepartedStop is sent (it would skip one). syncSign now runs before syncWayline (WayLine also hears bus_setLineInfo; its own stop index follows in the same tick). End of job: empty tasklist.
**Tested (automated only):** tasklist_test: 4 stops → 4 entries, positional and named fields, game positions; after a stop 3 entries starting at the new target; no resend while driving; last stop 1 entry; end 0 entries. All sims + sign_test + v1104_test pass. **Not tested in game:** whether the stock screen shows the first entry as the next stop (if it starts one later, the fix is to put the stop just done first).

### v1.10.4 — sign after a respawn, stops on your side, the bus keeps its look
**Reported (Discord, RallyCanada9WRX, on 1.10.3):** (1) changing the vehicle configuration, plates or paint during a route puts the signs back to "Not in service"; (2) stops on the opposite side of the road; (3) suggestion: keep the last paint job for the next route.
**(1) Cause:** a config / paint / plate change respawns the vehicle (same id): its vehicle Lua restarts, the sign controller loses the line; syncSign had already sent for that bus id. **Fix:** `M.onVehicleSpawned` / `M.onVehicleResetted` for the job's bus clear `job.signBus` (resent after 1 s) and `job.wlBus` (WayLine route resent after 1.5 s).
**(2) Cause:** markers are drawn at the stop's own coordinates; PTv1 relations list both directions' stops (the 60 m same-name merge keeps whichever comes first) and named stop_positions lie on the road's centre line. **Fix:** `fixStopSide` (city jobs, setting `stopSide`, default on): when the current stop is within 350 m, find the nearest road (busRoadSpot, now also reports the segment's oneWay) within 30 m; travel direction = previous → next stop; if the stop is left of travel (right in left-hand-traffic countries, list by country name) and ≤ 25 m from the centre line it is mirrored across it; within 1.5 m of the centre it is put 2–4 m out on your side; one-way segments untouched. New lat/lon from a local 2×2 inverse of toGame. Done once per stop (`sideChecked`, saved with the trip).
**(3)** `captureBusLook` at job end (from clearWayline): `core_vehicle_manager.getVehicleData(busId).config` (parts, vars, paints; same API BeamMP and the Part Randomizer mod use) + plate via `core_vehicles.getVehicleLicenseText` if present, saved to `/settings/busQuest/busLook.json` with the model and the chosen base config; only for buses BusQuest spawned (`job.lookOurs`). spawnBus / swapToBus use it (`opts.config` = the saved table, seat occupants added; `opts.licenseText`) when model + base config match. Settings `keepBusLook` (default on), phone "Forget it" (`M.forgetBusLook`), state `busLookSaved`.
**Tested (automated only):** v1104_test: sign sent again after onVehicleSpawned(bus) and not for another vehicle; look saved at job end (model, plate, paints) and used by the next spawn, not with the setting off or after Forget; stop side: left → mirrored to −7 m, right → unchanged, centre → −2.4 m, 40 m away → unchanged, UK → left side, one-way → unchanged. All sims 9–41 + sign_test pass. **Not tested in game:** that BeamNG fires onVehicleSpawned for a config change, that spawning from the saved table restores paint and plate, how often real stops get moved.

### v1.10.3 — the bus's own destination sign shows the line
**Suggested (Discord, RallyCanada9WRX):** show the line number and name on the bus sign during an active route ("403B Simcoe") instead of "NOT IN SERVICE".
**How:** BeamNG's bus routes set the sign by sending the bus the game event `bus_setLineInfo` {routeID, direction, routeColor} (the fields of *.buslines.json); the stock bus controller turns it into the sign. Source for that: WayLine's controller comments ("bus_setLineInfo is what the game engine sends when a line is selected"). The stock controller file itself was not read (no access to the game folder). New `syncSign` in sampleData: 1.5 s after the job's bus is known (and again after a bus swap) queues `controller.onGameplayEvent('bus_setLineInfo', {...})` once; `clearSign` (from clearWayline: finish/end) sends routeID '' + "Not in service". Text: `signText` = the line ref + the line name with the ref stripped if short (≤ 26 chars, no "→", "=>", " - ", ":"), else the destination/headsign/last stop; colour only if #RRGGBB. Not for Bus Challenge. Setting `busSign` (default on), phone Settings checkbox. WayLine also listens to this event; its own bridge is unchanged.
**Tested (automated only):** sign_test: "403B Simcoe" → [403B] Simcoe; "DRT 901A: Oshawa Centre => Durham College" → Durham College; "Sentrum - Madla" → Madla; local route → its end stop; the queued vehicle Lua compiles and calls onGameplayEvent once per bus (not repeated while driving), "Not in service" at the end, nothing with the setting off. All sims 9–41 pass. **Not tested in game:** whether the stock sign shows the text (one 2021 forum post said a similar command left the sign unchanged).

### v1.10.2 — nearby lines: the closest 24, not the first 24 by number
**Reported (Discord, after helper 1.0.4):** Oshawa now showed Durham Region Transit lines, but regional ones (900 Pulse "Bond WB @ Centre → Dundas EB @ Glen Hill" 101 stops, 900B, N1 night) and "cross different cities", not the town's own 4xx lines.
**Cause:** cityRoutes.setNearby kept the first NEARBY_MAX (24) lines in the helper's order (sorted by ref string) from the whole 0.1° area; Durham's big network fills 24 before Oshawa's lines.
**Fix:** setNearby ranks the lines by the distance from your position (info.lat/lon, passed from loadNearbyLines) to their nearest stop, keeps the 24 closest, then shows them in natural line-number order. Without a position: as before.
**Tested (automated only):** nearby_rank_test: 30 lines ~20 km away with low numbers + 14 Oshawa lines + 900 + N1 → all 14 Oshawa lines kept, order 107 … 401 … 417 900 901A 905C N1; no position → first 24 as before. All sims 9–41 pass. **Not tested in game.** The 900's 101 stops / 82 km: that route is mapped with both directions in one relation, so it runs out and back.

### v1.10.1 + helper 1.0.4 — local lines missing in Oshawa (Ontario)
**Reported (Discord, RallyCanada9WRX):** in Oshawa only lines "to Toronto" showed. His screenshot: 3 GO Transit 90x lines (Oshawa ↔ Finch Terminal, Toronto), no Durham Region Transit lines.
**Cause (from the user's Overpass Turbo export for 43.85,-78.97,43.97,-78.78):** the DRT route relations (405, 409, 410, 411, 901A, 905C, 915, 916, 917 …) list their stops as member nodes with an EMPTY role (older public-transport mapping); GO's use "platform". parse_buslines only read stop/platform roles → DRT routes had < 3 named stops → dropped ("fewNamedStops").
**Fix (helper 1.0.4):** an empty-role member counts as a stop when it is a node tagged as a stop (`is_stop_node`: highway=bus_stop, public_transport=platform/stop_position/stop, amenity=bus_station) and named; empty-role ways (the road) and untagged nodes are still ignored. Cache key v5 (areas cached by 1.0.3 are read again). Phone: a hint when the helper is 1.0.1–1.0.3.
**Tested (automated only):** parser test shaped like the export: 901A Simcoe with role-less stops → 4 named stops in order (road way, untagged node, unnamed stop skipped), GO 90 unchanged, a roads-only relation still dropped; all sims 9–41 (incl. Bergen/Stavanger fixtures through the helper) pass. **Not tested:** live Overpass for Oshawa. Seen in the report too: one GO line shows "about 127 km" for 13 stops (stops in an odd order in OSM); not changed.

### v1.10.0 — BusQuest Messages app (styled messages) + messages shown once
**Requested:** "can you make these look nicer colors and theme? its so boring" (screenshot: BeamNG's grey message boxes, each BusQuest message twice).
**Cause of the double:** `msg()` sent every message to BeamNG.Earth's `notify` and to BeamNG's `ui_message`; both appeared.
**Built:** new UI app `ui/modules/apps/BusQuestMessages/` (AngularJS directive, 440×250 near the top centre): charcoal cards, coloured left edge + round icon + label per kind (stop orange, route blue-green, note amber, good green, info blue), time bar, newest on top, max 3, same text replaces itself, click to close; no `color-mix` (older Chromium in BeamNG's UI). The app calls `busQuest.toastAlive()` every 2.5 s; `msg(text, secs, kind)` sends `BusQuestToast` only while that was within 6 s, otherwise BeamNG's `ui_message` (once; Earth's notify only when ui_message is missing). Kind from the text (`toastKind`: word lists) unless given.
**Tested (automated only):** toast_test: without the app → 1 BeamNG message, 0 styled; with the app → 0 BeamNG, 1 styled; app gone 8 s → back to BeamNG messages. App rendered in headless Chrome with the real template (route/stop/note/good, newest first, max 3). All sims 9–41, tickets_test pass. **Not tested in game.**
**Follow-up ("Arrived: 7" was still grey):** that text is BeamNG.Earth's GPS (gps.lua `arrive()`: `ui_message('Arrived: ' .. dest.name, 5, 'beamngEarthGps')`), shown when you reach the stop BusQuest set as GPS destination ("7" = that stop's name). busQuest.lua now wraps the global `ui_message` once (`hookEarthGpsMessage` in onUpdate): only category `beamngEarthGps`, only during a BusQuest job, only with the Messages app on screen → BusQuest card (kind route); everything else passes to the original; the original is put back in onExtensionUnloaded (forward-declared: the first version silently didn't restore it — found by the test). toast_gps_test: no job → grey; job without app → grey; job + app → styled, another mod's message unchanged; after unload → grey again.

### v1.10.0 — optional Realistic ticket system (released on the user's request; early in-game test builds test/test2/test3)
**Requested:** a full spec (attachment, "BusQuest – Optional Realistic Ticketing System"): optional mode, default unchanged; individual destinations from the job's own stops; the driver issues or rejects each ticket in a separate BeamNG UI app; one passenger at a time; nobody counts as on board before their ticket + boarding; drop-off only at the ticket's stop; Lua decides everything; save/resume; WayLine untouched; no new economy; changelog; documented as unreleased until tested in game.
**Inspected first:** busQuest.lua (servePassengers, startBoarding, boardingLeft, updateBoarding, stopServed, servedAtDoors, busStep, doorsAre, shownOnboard, boardingState, seatIcons, syncSeats, startPlan, resume), passengers.lua (exchange, makePassenger, TYPES), seats.lua (sync by count), savedTrip.lua (KEEP, fromJob, proc 'boarding' → 'boarded'), the phone app (directive, `BusQuestState`, `bngApi.engineLua`, `arr()`), modScript. Career/skill/score don't use `job.earnings` (checked), so fares can't change progression.
**Built:**
- `busQuest/tickets.lua` (new, pure): `eligible(mode, stops, doorProcedure)` (City Bus / Bus Tour, door procedure, no drive-past stops); `validDestinations`, `isValidDestination` (integer index, ahead of the boarding stop, on the route, not a pass stop; indices, not names); `pickDestination` (weight 1/√n for the n-th stop ahead, last stop possible); `newPassenger(base, id, stops, from)` (= makePassenger record + id, boardingStopIndex, destinationStopIndex, requestedStopIndex, destinationName, ticketIssued); `splitAlighting(roster, idx, isLast)`; `options` (requested + next stops, max 15, sorted); `restoreRoster`.
- Setting `passengerMode` = `'classic'` (default; missing in old files = default) | `'ticketed'`, validated in setSetting. Locked into the job at start (`job.ticketed`, `job.ticketToken` random per job, `job.nextPid`, `job.tickets` counters); not eligible → message, default system. `usesProcedure()` stays on for a ticketed job.
- `servePassengersTicketed`: roster passengers with destination ≤ this stop (all at the last) get off; the wish to board comes from `passengers.exchange` (same rules), capped at the free seats; each becomes a queued record, **not** in roster/onboard. Stop pay = `payPerStop` only; each issued ticket adds `CFG.fare` once.
- `startBoarding`/`updateTicketBoarding`: rear door first (alighting times as before, boardingSpeed multiplier, instant = at once), then strictly one passenger: request → wait for the driver → walk in (own boarding time) → only then roster + onboard + boardedTotal → next. Full → the rest stay (counted). Closing the doors (phone and "my doors are closed") refused while anything is pending.
- Ticket machine: `ticketState()` → `guihooks.trigger('BusQuestTickets', …)` on every change and with the phone's state tick while tickets are on; callbacks `busQuest.ticketState()`, `ticketSelect(token, pid, idx)`, `ticketIssue(token, pid, idx)`, `ticketReject(token, pid)`, each checked against the job token (old job / reloaded page), the passenger waiting now (double click, stale request) and the route (valid stop).
- UI app `ui/modules/apps/BusQuestTickets/` (AngularJS directive like the phone; app.json 290×430 bottom right next to the phone; charcoal/orange/white; requested stop pre-selected, list of valid stops, fare, ISSUE TICKET / REJECT, last result, waiting count; asks for the state when (re)loaded; buttons locked until Lua answers). Phone: Settings › Passenger system (Default / Realistic tickets) with explanation; ticketed boarding panel; summary line.
- Save/resume: KEEP + `ticketed`, `nextPid`, `tickets`; `fromJob` saves every passenger on board with ticket (and those walking in); `resumeTrip` restores them (`restoreRoster`: no duplicates, destinations behind → next stop), new token, ids continue; old saves (no fields) → default system as before.
**Tested (automated only, NOT in game):** tickets_test 25/25 (eligibility, 5000 destinations all ahead and on the route, last stop, duplicate names by index, invalid behind/same/outside/non-integer/text/pass, record fields, two with the same destination, everyone at the last stop, options incl. a far request on a 60-stop line, restore). sim40 44/44 through busQuest.lua and the real helper (Entur fixture line, 4 stops): default = classic, invalid value ignored, setting saved; job ticketed; queue at stop 1 with 0 on board; old token refused; one passenger at a time; invalid destinations refused; requested pre-selected; issue / double click refused / reject; not on board while walking in, on board after; next waits; phone/seat count = on board; doors can't close while serving; UI reload keeps the request; setting change mid-job keeps the job ticketed; fares = stop pay + one per ticket; unique ids; save keeps passengers with tickets; stop 2: only those for stop 2 off; last stop all off; job finishes with ticket totals. sim41 5/5: queue capped at free seats; return to normal + resume = same passengers and tickets, ids continue; an old save without ticket fields resumes with the default system. Ticket Machine rendered in headless Chrome with the real AngularJS template (request, walking + other-stop result, next stop) and its buttons checked (select → ticketSelect, issue once, double click blocked). All earlier sims 9–39, WayLine sim39, driving tests pass unchanged. **Not tested in game:** mouse clicks on the app while driving (BeamNG UI apps take mouse clicks when the cursor is shown; not verified here), the real door timing, the seat occupants, real save files.

### v1.9.10 — new BusQuest picture
**Requested:** the user's new BusQuest artwork (city bus at a fjord at dusk, "BusQuest — Real roads. Real routes. Your bus career.") to replace the picture in the phone and be used wherever needed.
**Changed:** `ui/modules/apps/BusQuestPhone/busquest_banner.jpg` (1200×800, JPEG, ≈ 230 KB, from the user's 1536×1024 PNG) replaces `busquest_logo.png` (removed) in the welcome menu header and at the top of the phone's Bus Jobs menu (app.js, 2 places). CSS: the old logo had a transparent background and a drop shadow; the banner is a full picture, so it gets rounded corners and a box shadow; in the phone menu it now fills the width. `app.png` (360×240) added in the app folder as the picture for BeamNG's UI Apps list (BeamNG's app-folder convention; if the game doesn't show it, nothing breaks). GitHub README uses the banner at the top.
**Checked:** phone menu rendered in headless Chrome with app.css (banner full width, rounded, title and rank line below). No code logic changed; all sims unaffected. **Not checked in game.**

### v1.9.9 — optional WayLine integration (signs and stop announcements)
**Requested:** a Discord user (Comet) asked for "an integration with the Wayline bus display controller … for stop announcements and such"; the user said to try it and connected his BeamNG mods folder.
**Looked at (not guessed):** the user's installed `wayline_bdc.zip` (WayLine BDC 1.4, BeamNG resource 39500, by Sanedish): `WAYLINE_API.md` and the code it documents: `lua/vehicle/controller/wayline.lua` (`apiDispatch` with `route.set` {program, stops, nextIdx}, `route.setStop` {nextIdx}, `announcement.trigger` {idx, kind}; exported `onGameplayEvent` handling `bus_setLineInfo` / `bus_onRouteChange` by merging routeID / direction / routeColor into the current sign program, keeping the player's style), `scripts/wayline/displayApi.lua` (same dispatch via `veh:queueLuaCommand`), the WayLine app (announces "next stop" on `doorsClosed`, default on), and the configs `vehicles/citybus/wayline_city.pc` ("City (WayLine)") / `wayline_highway.pc`. Nothing of WayLine is copied into BusQuest.
**Built:** `busQuest/wayline.lua` (new extension, in modScript's list): `installed()` = `FS:fileExists('/lua/vehicle/controller/wayline.lua')`; `cityConfig()` = `wayline_city` when that .pc exists; `lineInfo(job)` (line ref, destination = first stop's headsign / route destination / last stop, colour if #RRGGBB, stop names; tours "TOUR"); `sendRoute` (onGameplayEvent bus_setLineInfo + apiDispatch route.set with names only), `setStop`, `announce`, `clear` ("Not in service", empty list). All guarded by `controller.getController('wayline')` in the bus's vehicle Lua, so a bus without WayLine signs ignores them. busQuest.lua: settings `wayline` and `waylineBus` (default on); `jobBus` uses `wayline_city` for the normal citybus when WayLine is installed and no own config is set (seats still added by seats.citybusConfig); `syncWayline` in the driving sample (route 1.5 s after the bus is known / changed, setStop when job.idx moves, announce when moving forward without the door procedure, because with it WayLine announces on door close); `clearWayline` (forward-declared) at finish and endJob; phone state `wayline.installed`; two Settings toggles shown only when installed. **Design choice:** stops without positions, because WayLine moves its list on by itself at a stop position and on door close, and BusQuest already moves it: with positions it could run a stop ahead. Cost: WayLine's ETA is its planned estimate.
**Tested (simulation only, not in game):** sim39 runs every queued vehicle command against a recording stand-in for WayLine's controller: job start → bus_setLineInfo (line 3 → Madla, #E60000) + route.set (4 stops, next 1); spawned with `wayline_city`; doors closed (procedure) → setStop 2, no extra announcement; no procedure → setStop 3 + announcement.trigger 3; a new bus (drive yourself) → route sent again with next 3; setting off → nothing sent; job end → "Not in service" + empty list; WayLine not installed → no config change, nothing sent. All sims 9–39 and the driving tests pass. **Not tested:** WayLine itself in game (its real controller, the sign, the voice); whether BeamNG's vehicle Lua `vec3`/timing affects it; the WayLine author has not been asked.

### v1.9.8 — acceleration and braking more tolerant
**Requested (in game, after 1.9.7):** "the sharp turn got better, make acceleration and brake aswell more tolerance".
**Change (driverSkill.lua CFG only):** harsh braking 3.0 → **4.0 m/s²**, must last 3 judgements = 0.75 s (`brakeSustain`, was 0.5 s); sudden acceleration 2.5 → **3.2 m/s²**, must last 4 judgements = 1 s (`accelSustain`); discomfort forwards/backwards 1.8 → 2.5 m/s². Braking is still judged by the speed it came from, so a hard stop to 0 counts.
**Tested (simulation only, not in game):** pedal_test (60 fps, reported speed held 3 frames with ±0.25 m/s jitter, occasional hitches). Before → after: firm stop 3.5 m/s² from 50 km/h 1 → 0; short brake jab 4.5 m/s² for 0.6 s 1 → 0; brisk pull-away 2.8 m/s² 1 → 0; normal stop 2.0 m/s² 0 → 0 (uncomfortable 2 s → 0); stop-and-go 0–15 km/h 0 → 0. Still counted: hard stop 5 m/s² from 50 km/h, emergency stop 6 m/s² from 30 km/h, flooring it 3.6 m/s². jitter_test: the 3 m/s² "full throttle" case no longer counts (now under the limit, as asked); emergency stop and sharp turn still caught. turn_test and gap_test unchanged; all sims 9–38 pass.

### v1.9.7 — sharp turn far too sensitive ("even with 10 km/h i get it")
**Reported (in game, 1.9.6):** sharp turn complaints at about 10 km/h; the user asked for a much higher tolerance.
**Cause:** at 10–12 km/h even a bus's tightest turn (≈ 9 m radius) gives under 1.5 m/s² sideways, so the 3.0 m/s² readings were not real cornering. The sideways value came from the change of BeamNG.Earth's velocity direction (`ve`/`vn`); that direction swings quickly when the wheel is turned (a point ahead of the rear axle moves sideways), and over the 0.5 s window this read as a hard sideways jolt. Simulated (turn_test, with that swing modelled + noise): 12 km/h corner → 1 sharp turn (reading 4.5 vs real 1.3 m/s²); also a normal 40 km/h bend (real 2.5) → 1.
**Fix (driverSkill.lua CFG):** sideways is capped at what a bus can physically produce, v² / 9 m (`busMinRadius`); not judged below 20 km/h (`turnMinSpeed` 5.6 m/s); limit 3.0 → **4.0 m/s²** (`turnLimit`, ≈ 0.4 g); the limit must be passed for 6 judgements in a row = 1.5 s (`turnSustain`, longer than the steering swing; before 0.5 s); dangerous swerve = 1.8 × limit with the same rules; discomfort sideways 2.0 → 2.8 m/s² and it must last 0.75 s. Braking / acceleration limits unchanged.
**Tested (simulation only, not in game):** turn_test after the fix: 10 and 12 km/h tight corners → 0; 20 km/h corner → 0; 30 km/h roundabout (real 3.5) → 0; 40 km/h bend (real 2.5) → 0; 50 km/h corner (real 4.8) → 1; 60 km/h corner (real 6.2) → 1. jitter_test: gentle driving / curves 0, emergency stop, sharp turn (4.2 m/s² for 2 s) and full-throttle pull-away still caught; gap_test 0/0/0; all sims 9–38 pass. The size of the steering swing in real BeamNG.Earth data is not known here (modelled); the limits are in CFG to tune if needed.

### v1.9.6 + helper 1.0.3 — Entur for Norway; spawn on the road; false harsh braking / sharp turn again
**Requested:** (1) real lines in Stavanger, where the user's own Overpass Turbo query showed 0 OSM bus routes; (2) "don't spawn inside the bus stop house … spawn on the road, cus when i spawn it damages and i lose rep"; (3) (reported in game while this was built) "i get suddenly harsh braking again and sharp turn".
**Entur (helper 1.0.3):** checked against the real schema before writing a query: endpoint `POST https://api.entur.io/journey-planner/v3/graphql`, header `ET-Client-Name: shadow-busquest` (Entur's `<company>-<application>` rule), NLOD licence; fields from OpenTripPlanner's Transmodel `schema.graphql`: `quaysByBbox(minimum/maximumLatitude/Longitude, filterByInUse)`, `Quay.lines`, `lines(ids)`, `Line.publicCode/name/transportMode/presentation.colour/authority.name/operator.name/journeyPatterns`, `JourneyPattern.directionType/quays`. /v1/buslines asks OSM first; only in a box round Norway, when OSM has no usable line (or Overpass fails), it asks Entur: bus lines at the quays in the 0.1° cell (most quays there first, ≤ 24), then those lines; per line the journey pattern with the most quays (outbound when equal), quays in order = stops, same line format plus `source: "entur"`. Entur failing keeps OSM's honest "none". Cache key v4 (areas cached as "no lines" by 1.0.2 are asked again).
**Mod:** City Bus "Nearby" city says "real lines · Entur", route ids `entur:<id>` (OSM stay `osm:<id>`), Entur attribution under the lines; Norway-only warning when the helper is 1.0.1/1.0.2.
**Spawn (busQuest.lua):** new `busRoadSpot(pos, toward, maxM)`: nearest point on a road segment (map graph links between nodes with radius ≥ 2.5 m) instead of the nearest node, plus the road direction there turned towards the next stop. Used: (a) after a teleport, your vehicle is moved onto the road before the bus replaces it, so the bus appears on the road; (b) orienting/resume: `faceNextStop` puts the bus on the road within 150 m and faces along the road (before: the straight line to the next stop, which could turn it into the shelter); (c) "drive there yourself" swap spawns the bus on the road beside your car; (d) a job started where you stand nudges the bus onto a road ≤ 30 m away, keeping its heading. Without a road nearby: the old behaviour. `snapToBusRoad` (start menu) uses the same search. **Grace:** for 5 s after the bus is spawned or placed, damage rises move the baseline instead of counting (no incident, no reputation or rating loss; kept as `dmgGraceIgnored`) and driving is not judged.
**False harsh braking / sharp turn (driverSkill.lua):** cause found: when BeamNG.Earth's `ready()` went false (loading the world ahead while you drive) the detector paused, but kept its speed history; after the pause it compared readings from before it with the ones after as if only the counted fraction of a second had passed, so 2 s of gentle slowing in a bend became a hard brake and a sharp turn. Fix: every pause (not ready, out of service, grace) clears the history and the streaks; extra guard: if the way travelled since the comparison point does not fit the time measured, measuring starts again.
**Tested (simulation only, not in game):** helper unit tests (Entur fixtures shaped like the schema: water line ignored, duplicate quay merged, 2-stop line dropped, colour → #E60000, operator; Overpass down + Entur up → Entur; both down → failure; outside Norway → no Entur call; GraphQL error → failure). sim38 end to end through the real helper on 127.0.0.1: "Stavanger", source entur, `entur:KOL:Line:3_1003`, 4 stops; stop 18 m off the road → bus placed on the road centre line beside the stop (not on a 1 m footpath), facing the next stop; 900 damage while settling → 0 counted, 0 incidents; 1500 damage 8 s later → counted, "moderate collision". gap_test: gentle bend + slowing with a 2 s / 5 s loading pause → before the fix 0/1 and 1/1 brake/turn events, after 0/0; jitter_test still catches the real emergency stop, sharp turn and full-throttle pull-away. All earlier sims (9–37), globals and phone template checks pass. **Not tested:** the live Entur API (not reachable from the development environment; query fields verified from the schema source, not by a live call), the real BeamNG road graph and physics. Lanes: the bus is put on the road's centre line (driving side not known), so on a two-way road it may straddle the middle line.

### v1.9.5 + helper 1.0.2 — Stavanger still "no lines": tell the truth, and use real stops anyway
**Reported (in game, helper 1.0.1 running):** Stavanger still showed "OpenStreetMap has no bus lines with named stops mapped around here".
**What could be checked:** the live Overpass servers could not be reached from the development environment (overpass-api.de, kumi, private.coffee all failed), so Stavanger's real data was not inspected. A web search found Kolumbus-commissioned OSM work on Rogaland ferry routes (relations 504/510/518/560), not bus route relations — so it is plausible that Stavanger's buses are mapped as stops but not as route relations. Not confirmed.
**Changes:** helper 1.0.2: /v1/buslines also returns `stats` {routes in the area, kept, routes dropped for < 3 named stops} (cache key v3); new **/v1/busstops** (named highway=bus_stop / bus platforms within ≤ 5 km, nodes and areas, deduped by name < 60 m, cache 14 d). Mod 1.9.5: the City Bus card says which case it is ("no bus routes mapped in this area" / "N routes, none with 3+ named stops"); **local routes snap to real named bus stops**: the road walk is unchanged, then every real stop within 35 m of the route's road (via `toGame`) is a candidate, in order along the route, ≥ 250 m apart, different names; with 3+ the route runs from the first to the last real stop ("Local route · N real stops", attribution); otherwise generated stops as before. Without the helper: unchanged.
**Tested (simulation):** helper fixtures with no route relations + 126 test stops beside a road grid (sim37): card "0 bus routes mapped", local route "11 real stops", 4.8 km, job starts at a real stop; parser stats; all simulations pass. **Still needs in-game confirmation in Stavanger.**

### v1.9.4 + helper 1.0.1 — "no bus lines mapped" in Stavanger
**Reported (in game):** in Stavanger the phone said OpenStreetMap has no bus lines mapped around there (Stavanger has many: Kolumbus).
**Cause (helper 1.0.0, parse_buslines):** if a route had any members with a stop role, ONLY those were read. In Norway (and many countries) PTv2 routes list the stop positions on the road (role stop, usually without a name) and the platforms / bus-stop signs (role platform, named). Unnamed stop positions were skipped, so every line had < 3 stops and was dropped; platforms drawn as areas (ways) were not read at all. The empty result was then cached for 14 days. Also, an Overpass answer that timed out (HTTP 200 with a "runtime error" remark) would have been cached as "nothing here".
**Fix (helper 1.0.1):** every member with a stop OR platform role, node or way (ways by their centre: query now `…->.r; .r out body; node(r.r); out body; way(r.r:"platform"); out tags center;`), in member order; a stop needs a name; a stop position + its platform count once (same name or < 60 m). Timed-out / out-of-memory Overpass answers raise → "failed", asked again after 60 s (also for towns and sights). Cache key "v2_…" so 1.0.0's empty answers are not reused. Query timeout 120 s, HTTP 130 s.
**Mod (1.9.4):** the phone warns when the running helper is 1.0.0 (City Bus card and Settings) and offers "Look again" when no lines were found; INSTALL explains the helper update; local.json.example tag v1.0.1.
**Tested:** parser on a Stavanger-shaped PTv2 route (5 unnamed stop positions, 4 named platform nodes, 1 platform area; illustrative test data) → 1 line, 5 stops in order (the old rule kept 0 → dropped); timeout remark → failure; end to end through the real helper on 127.0.0.1 with that test data (sim36) → "Stavanger", line 2, 5 stops; all simulations pass. **Not tested against the live Overpass server** (not reachable from the development environment): real Stavanger data may still differ (e.g. routes with no named stops at all).

### v1.9.3 — built-in Bodø City Bus lines removed
User request: remove the bundled Bodø (Salten) city lines ("a small town no one knows about"). `routes_salten.json` deleted; `cities.json` kept with an empty list and a comment on how a city could be bundled (cityRoutes.lua still supports it, no code depends on Bodø). City Bus now: the real lines around you from the BusQuest helper (OpenStreetMap) in any city, else a local route; starting City Bus with no lines says so. "Show them anyway" only appears when bundled lines exist. Not changed: the Nordland Bus Tour network and the 5 curated scenic routes (separate data; their node id `salten_hub` is only an id) and Bodø as an ordinary town in the search. Saved trips on the old lines still resume (their stops are in the save). The simulations keep the old lines only as test fixtures (/tmp test data), not in the mod. Tested (sim35, the mod's real cities.json): no bundled city, label from BeamNG.Earth's place, City Bus start refused with the message until real lines load, real line job runs; all simulations pass.

### v1.9.2 — travelling keeps the same career
User request: teleporting must continue the same career, not start a new one. **Inspected:** nothing in travelling (start menu, BeamNG.Earth teleport, location change, extension reload) resets career data: stats.json, career.json, driverProfile.json, achievements.json and savedTrip.json are only read on load and written on job events; resetStats() was the only reset. **What made it look new:** the start menu's "has a career" check only counted completed jobs / a saved trip, so a player with XP / level / reputation but no completed job of the old counter was greeted as new ("Start Career", "Welcome to BusQuest! You start at …"); the phone's "Reset career stats" was one tap without confirmation. **Changes:** hasCareer also counts Driver XP / career jobs / rated jobs / the start menu used before; the start menu shows a "Your career travels with you" card (level, rank, reputation, XP, jobs), the button reads "Travel here — same career" / "Continue here", the hint lists what stays; arriving says "You are now in X. Your career continues: Level …"; menu button "🧭 Travel to another place · same career"; Reset career stats needs a second tap and says it only clears the stats counters. Tested (sim34): career level 6 / 2,600 XP / 640 / 9 jobs → travel to Oslo via the start menu → identical; BeamNG.Earth teleport + extensions reloaded → identical, start menu does not open by itself; all simulations pass.

### v1.9.1 — choose your bus on the phone
User request: pick between the normal BeamNG bus and the Marcopolo mod on the phone. The bus picker (Normal BeamNG bus · Marcopolo with installed status, configurations, install help) is now one block used in **Settings › Bus** and on the Bus Tour screen, with **Use it for: Tours & Scenic | All jobs** (new setting `tourBusAll`, default Tours & Scenic as before). All jobs → `tourBuses.resolve(..., anyMode)` and `jobBus` use the chosen bus for City Bus and Bus Challenge too; not installed / fails to spawn → the normal bus with a message pointing to Settings › Bus. Tested (sim30 9–11): all jobs → City Bus spawns the Marcopolo; tours only → citybus; all jobs but not installed → citybus + message; all simulations pass.

### v1.9.0 — passengers visible in the seats
**Correction of v1.3.0's note** ("BeamNG has no supported way to place people in a vehicle"): BeamNG 0.40 has one, its seat system (`gameplay_seatOccupants`), and Cargo Earth (themazzy/cargo-earth, MIT) uses it in a working mod; the calls below are taken from there, not invented: `usesSeatSystem(vehId)`, `getSeats(vehId)` → `{seatId, isDriver, occupantType}`, `setDummyOccupant(vehId, seatId, kg)`, `clearDummyOccupant(vehId, seatId)`, `getPlayerPresence(0)`, `requestEnterBestSeat(vehId, 0)`; extension loaded with `extensions.load` if needed.
- New `busQuest/seats.lua` (`busQuest_seats`): the stock city bus spawns from a config TABLE (its chosen or default .pc, read with jsonReadFile; default = the model's `default_pc` when BeamNG names one, else a city config by name as Cargo Earth picks it) with `occupant_generic` in all 34 passenger seat slots (slot names from BeamNG 0.40's citybus_seats.jbeam, as listed by Cargo Earth; unknown names are ignored by the game). Other buses use whatever seats their own config has.
- During a job the number of passengers shown on board (`shownOnboard`, so they sit down one by one during timed boarding and stand up as they leave) is seated in a fixed scattered order per route (people keep their seats), changes only (add/remove), again every 5 s (a reset bus forgets them); cleared when the job ends, is given up or on Return to Normal Driving. Each dummy has a real 75 kg. After spawning, the player is put in the driver's seat once if the game didn't (as Cargo Earth does). More passengers than seats: the rest are counted, not shown. No seat system / mod bus without seats: nothing shown, a note on the phone. Setting `seatPassengers` (on by default).
- Tested (sim33, simulated seat system): spawn config table with 34 seat parts and other parts kept; boarding seats people 0 → 1 → 2 → 3 → 4; counts follow every stop; all seats cleared at the end; bus without the seat system → nothing, no error; switching the setting off clears the seats; all 25 simulations pass. **Not tested in BeamNG** — unknowns: the exact `default_pc` field, BeamNG version of the player (needs 0.40+), how the weight of up to 34 people changes the bus's handling (realistic, but noticeable).

### v1.8.1 — fix: passengers complained about gentle driving
**Reported (in game):** "Passengers complain: drive smoother!" kept appearing while barely touching throttle, brake or steering.
**Cause:** acceleration was taken frame by frame: the change of BeamNG.Earth's reported speed divided by one frame (≈ 16 ms), smoothed over ~5 frames. The reported speed moves in small steps with a little jitter, and short hitches happen while the world streams; one small step divided by one short frame looks like a hard jolt. Both the old trip-score check (busQuest.lua, 3.2 m/s²) and v1.7/1.8's driverSkill detector worked this way. Simulated at 60 fps with a speed reported every 3rd frame ±0.25 m/s (my noise model, not measured in game), the old check complained **37 times in 2 minutes of gentle driving**.
**Fix (driverSkill.lua; the old check is removed):** speed and BeamNG.Earth's velocity east/north (`pose().ve / vn`, documented m/s) are kept for ~1.2 s (every 0.05 s); the change is measured over 0.5 s and judged every 0.25 s; an event needs the limit passed twice in a row (≈ half a second); long frames / jumps restart the measurement. Sideways acceleration now comes from the change of the velocity vector (no position noise); without it (other maps) from the course change over ≥ 15 m (v² × curvature). Limits: sudden acceleration 2.5 m/s², harsh braking 3.0, sharp turn 3.0 sideways, discomfort 1.8 / 2.0 (also needs to last). The message now says what it was ("Passengers complain about harsh braking / sudden acceleration / a sharp turn"), and the trip score's harsh count follows these events.
**Tested (simulation):** gentle city driving 2 min with stops → 0 events, 0 s uncomfortable; gentle curves (1.4 m/s²) → 0; emergency stop 5 m/s² → 1 harsh braking; sharp turn 4.2 m/s² → 1 sharp turn; full-throttle pull-away 3 m/s² → 1 sudden acceleration; all 24 simulations pass. **Needs confirming in game** (the real noise of the reported speed is not known here).

### v1.8.0 — Driver Level, Rank & Passenger Reputation (no money progression)
**Inspected first:** v1.7.0 driverSkill.lua (per-job telemetry, 5 scores, Driver Rating with its own Beginner…Expert ranks and money "contracts"), finishJob / endJob, achievements, savedTrip, phone report and profile. **Changes to v1.7.0 (to avoid two rank systems and money progression):** the rating-based ranks are no longer shown (rank now comes only from Driver Level); the contract pay bonuses were removed; the job pay (kr) stays as before but is not the career. The five skill scores remain the job evaluation.
- New `busQuest/career.lua` (`busQuest_career`), save `settings/busQuest/career.json` (validated; missing → level 1, 0 XP, 500 reputation; jobs / distance / passengers taken from the existing career stats, nothing reset). Everything in `M.CFG`.
- **XP / levels:** step to level L = 250 + 100 × (L − 2), max 3,000 → L2 250, L3 600, L4 1,050, L5 1,600, L10 5,850, L20 21,850, L30 47,800, L50 107,800 (a good job ≈ 250–450 XP). Completed job 100 + 3/km planned (max 150) + all stops 25 + satisfaction 25/50 + smooth 20/40 + safe 30 + punctual 20 + tour 30 / scenic 30 / challenge 40 + 15 × difficulty; VIP × 1.3. Always ≥ some XP for a completed job; 0 for a job ended early; 10 for a job under 0.8 km or 45 s in service; half for the same route within 20 min. Levels never go down.
- **Ranks** by level (table in CFG): Trainee 1–4 … Legendary 45–50. **Reputation** 0–1,000, tiers Untrusted … Excellent Reputation.
- **Reputation per completed job:** result of Smooth 35 % / Service 25 % / Route 15 % / Safety 25 % (no punctuality: BusQuest has no timetables, so being slow never costs reputation), capped by the worst collision; bands 90+ → +8…+15, 75+ → +3…+7, 60+ → 0…+2, 40+ → −10…−3, below → −20…−10; satisfaction 90+ +2 / below 50 −2; VIP × 1.5; job part limited to −20…+20; recovery +3 below 500 for a collision-free job rated 75+; +5 every 3 safe jobs in a row; repeated route → half gain. Collisions separately, all of a job together at most −60, also applied when a job is ended early.
- **Collisions** (driverSkill.lua): damage increases (BeamNG `map.objects[id].damage`, only when the game reports it) that follow each other within 2.5 s are ONE incident; its total size gives the severity: < 60 harmless (no penalty), < 250 very minor (−2 rep), < 900 minor (−5), < 3,000 moderate (−12), < 9,000 major (−25), more severe (−40); a damaged bus that stays damaged adds nothing. The thresholds are estimates of that damage value (tunable). Rollovers are not detected separately (no reliable signal used); they show up as damage. A collision also limits the job rating (minor ≤ 89, moderate ≤ 74, major ≤ 59, severe ≤ 39) and lowers satisfaction.
- **Passenger satisfaction:** 45 % smooth + 25 % service + 20 % safety + 10 % route − real delays only (late legs, max 25) − collision points (max 40); none without passengers. Harsh braking is now also caught when the bus stops hard (judged by the speed it came from).
- **Unlocks** (`CFG.unlocks`, checked in startPlan; resumed trips are never blocked): City Bus, tours ≤ 100 km and normal challenges always; Scenic Tours L3 (📸 Sightseeing counts as a Bus Tour); tours/scenic over 100 km L5; challenges of difficulty ≥ 8 L10; VIP charter L20 + 600 reputation (setting `vipCharter`; if not unlocked the tour runs normally with a note). Clear message with the level needed.
- **Phone:** Driver Report after each job (level, rank, XP lines + bar + XP to next level, reputation before → after with every reason, standing, satisfaction label, five scores, collision lines, ★/🔓/✓/✗/ⓘ feedback from recorded data); ended-early card with collision penalties; Bus Jobs rank line (Lv, rank, reputation); Driver Profile rebuilt (level ring, rank, XP bar, reputation bar + tier + safe streak, jobs, distance, passengers, best job rating, satisfaction average + last 10, skills, unlocks); VIP charter switch and 🔒 on the Scenic chip. Driver name: the existing profile has none, so none is shown.
- Achievements: Professional Driver = level 20, Master Driver = level 35 (same ids; earlier unlocks kept).
- **Testing — all in simulation outside the game (texlua with simulated BeamNG.Earth, vehicle, damage values and driving); nothing tested in BeamNG:**
  | # | test | result (sim31 / sim32) |
  |---|---|---|
  | 1 | smooth driving → better satisfaction | smooth 100 vs harsh braking 60 vs sharp cornering 41 |
  | 2 | harsh braking reduces comfort | 10 harsh brakings, smooth 25, "harsh brakings" listed |
  | 3 | sharp cornering affects comfort | smooth 0, satisfaction 41, "sharp turns" listed |
  | 4 | minor collision → small loss | −5 (job +4 net) |
  | 5 | major crash → larger loss | −25 (job −28 net, rating capped 59) |
  | 6 | one collision, no repeated penalty | 6 rising readings + 8 s damaged → 1 incident (moderate, −12) |
  | 7 | good jobs improve reputation | +17 |
  | 8 | poor jobs reduce reputation | −9 |
  | 9 | recovery | 330 → 350 → 370 → 395 (streak bonus) → 415 |
  | 10 | XP / level persist | reloaded from career.json: same XP, level, reputation |
  | 11 | old save | no file → level 1, 0 XP, 500, totals from stats |
  | 12 | all modes work | City Bus, Bus Tour, Bus Challenge, Scenic and VIP tour completed with XP and reputation; all 24 earlier simulations pass |
  | — | exploits | ended after a crash: 0 XP, −25; same route after 5 min: half XP and gain; locked jobs refused at level 1 (scenic, 230 km tour, difficulty 8.5) |
  Not verified anywhere: real BeamNG damage values for each kind of impact (the severity thresholds may need tuning after playing), real acceleration noise of a bus in BeamNG.

### v1.7.0 — Driver Skill Rating + optional tour bus
**Inspected first:** tripScore.lua (lenient trip score, harsh count, door warnings, damage from `map.objects[id].damage`, fuel), finishJob (pay, stats, achievements), achievements.lua (one list, rewards recorded before payment), passengers/boarding, savedTrip (KEEP list), phone summary + Career tab, bus spawning (`settings.busModel/busConfig`, `core_vehicles.replaceVehicle` / `spawnNewVehicle`, swap at the first stop), vehicles.json (per-model capacity / doors), busControls (the bus's own input actions, chosen on the phone).

**Driver Skill Rating** — new `busQuest/driverSkill.lua` (`busQuest_driverSkill`); the existing trip score, pay and bonuses stay as they were.
- *Recorded per job* (only in service: in the bus, after the drive to the first stop in your own car; frames ≤ 0.25 s, nothing while BeamNG.Earth reports not ready): smoothed longitudinal acceleration → sudden accelerations (> 3.0 m/s²) and harsh brakings (> 3.5 m/s²); sideways acceleration from speed × course change between positions (works on every map) → sharp turns (> 3.5 m/s²); seconds of uncomfortable ride; stop-to-stop leg time (clock stops while standing at a stop / procedure / boarding) against planned leg km ÷ mode speed (city 24, tour 55, scenic 38, challenge 28 km/h) → on time / slightly late (> 1.25× + 45 s) / late (> 1.6× + 90 s); stops served with the door procedure; door warnings (existing); time > 90 m off BeamNG.Earth's GPS route (`gps().off`, 1.6+) or, without it, driven/planned km > 1.7; skipped sights; collisions = damage jumps ≥ 120 between readings (only when the game reports damage); speeding only with `speedLimit().mapped == true` (the map's own posted limit — never a road-class default or a guess); dangerous moments (≥ 1.4× limit + 3 m/s or a violent swerve). Saved with the trip (`skill`), so a resumed job keeps its record; the leg in progress at saving is not timed.
- *Scores 0–100*, with the reasons as text: Smooth = 100 − events per 10 km × 4 (max 70) − uncomfortable share × 150 (max 30); Punctuality = 80 % stops on time (slightly late = 0.6) + 20 % whole job; Passenger Service = 100 − comfort (max 25) − 15 per door warning − missing door procedure × 30 (not rated when the procedure is switched off); Route = 100 − off-route minutes × 6 (max 45) or detour − skipped sights × 6; Safety = 100 − 12 per collision − major/minor damage − speeding share × 150 (max 30) − dangerous moments × 6. A category that could not be measured is left out of the weighted average (weights in `M.CFG.weights`: 25/20/20/15/20) and named in the notes. Passenger satisfaction = 50 % smooth + 30 % service + 20 % punctuality.
- *Profile* `settings/busQuest/driverProfile.json` (own file, validated on load; missing/damaged → Beginner, 0 jobs): rating = average of the first 5 rated jobs, then each job moves it 20 %; same per category; rated jobs, best, sum (average), satisfaction sum, safe km (jobs without collision where damage is known), last 10 job ratings. Ranks by rating AND rated jobs (Learner 1, Qualified 2, Professional 5, Expert 10) so one lucky job does not make an expert.
- *Career:* contract bonus on top of the job's pay by rank before the job: Qualified +5 % all jobs, Professional +10 % tours/scenic, Expert +20 % challenges; withheld (only the contract bonus) for a job rated < 40. No job is ever locked.
- *Achievements* in the existing system: Smooth Operator, Safe Driver (10 collision-free jobs; old "Safe Driver" safe5 renamed Careful Driver, same id), On Time (5 jobs punctuality ≥ 90), Passenger Favorite (average satisfaction ≥ 90 after 5 rated jobs), Professional Driver and Master Driver (rank reached). Counters live in the career stats (numbers only).
- *Phone:* Driver Skill Report card after every completed job (job rating ring, rank badge, rating ± change, five bars, satisfaction, ✓/✗ feedback, ⓘ notes), contract bonus line in the trip report, rank line + 👤 Driver Profile tile in Bus Jobs, Driver Profile screen (rating ring, rank, progress incl. jobs still needed, skills with weights, career stats, last jobs, contracts).
- Tested (sim29): smooth job → 100 / all ✓; rough job (jerky, swerving, doors open, collision, speeding with a mapped limit) → 50 with each mistake listed; profile 0 → 100 (Learner: needs 2 jobs) → 75 → 83.3 Qualified; contract bonus paid from Qualified; achievements Smooth Operator unlocked, rank achievements not unlocked early; profile survives a restart; damaged file → Beginner. All other simulations pass.

**Optional tour bus (Marcopolo Paradiso G8 1800 DD)** — new `busQuest/tourBuses.lua` (`busQuest_tourBuses`), entry in `vehicles.json` → `optional`. No vehicle files are included.
- *Not available here:* the bus is not installed on any computer this project can reach, and its mod page could not be fetched (only a search summary: double-decker coach, converted and modified by C6g3, passengers by AgentY). So its folder (model) name, configurations, door actions and capacity are **not known** and none is written into BusQuest: `models: []`, `capacity: null`, no door actions.
- *Detection:* BeamNG's own vehicle list, the way Cargo Earth uses it (`core_vehicles.getModelList()` → `.models[].key/Brand/Name`, `core_vehicles.getModel(key).configs` → `Configuration` / `pcFilename`): the first vehicle whose brand + name + folder contain "paradiso" and "1800"; or the folder name typed by the player (checked with `getModel` / `FS:directoryExists`). Rescan button; rescanned on map load.
- *Use:* Bus Tour screen › 🚌 Tour bus: Normal bus or the Marcopolo (installed ✓ with model and how it was found, configuration chips, capacity/door hints; or "Optional bus not installed" with install steps, mod page, folder field). Used for Bus Tour (network, regional), Sightseeing and Scenic jobs — spawn at the first stop, drive-yourself swap, resume; City Bus and Bus Challenge keep the normal bus. Not installed / fails to spawn → the normal bus with a message; nothing blocks. Capacity: the player's phone setting per model (as for any bus), else the entry's capacity if one is ever added, else the default; door controls: the existing per-model chooser in Settings › Bus controls (the bus's own input actions). Door rule (no departing with open doors), boarding, GPS and facing use the existing job code unchanged. No lowering/raising.
- Tested (sim30, simulated vehicle list): not installed → tours spawn the citybus with the message; installed (found in the list, 2 configs) → tour spawns it with the chosen config; City Bus still citybus; folder typed → found; back to the normal bus. **Needs in-game testing with the bus installed** (its real folder name, configs, door actions).

### v1.6.0 — worldwide location and route architecture
**Final design (after verifying how BeamNG.Earth and Cargo Earth do it):** the game's UI browser and game Lua cannot go online — BeamNG.Earth's add-on docs: "the game's UI browser cannot fetch anything itself"; game Lua may only open connections to local addresses. Cargo Earth (themazzy/cargo-earth, MIT) solves this with a **companion program** that BeamNG.Earth runs from its Add-ons page, reached by game Lua over non-blocking LuaSocket HTTP on 127.0.0.1. Earth's own API has no city-name search. At the user's request ("can you make my own helper instead of using the other ones?") BusQuest got **its own helper** using that same supported interface; nothing from Cargo Earth is called at runtime. The phone-side Photon/Overpass fetches of the v1.5/1.6 drafts below were **removed**.
- **`helper/busquest_helper.py`** (Python standard library only, run by BeamNG.Earth's own Python: `BeamNG.Earth --run-addon FILE ARGS`; registered in `%LOCALAPPDATA%\beamng-earth\addons\local.json`, options in `beamngEarth_addon.json`): HTTP on 127.0.0.1:47830 (option `port`, read in game with `beamngEarth_api.addonOptions('busquest-helper')`). Endpoints: `/v1/info`; `/v1/search?q=` (Photon, `osm_tag=place`); `/v1/buslines?lat&lon` (Overpass `route=bus` relations per 0.1° cell + 0.02° margin, ordered stops, stop role preferred over platform, deduped by name / < 40 m, ≥ 3 named stops, nearest lines first); `/v1/towns?lat&lon&km≤150` (place city|town, + village ≤ 80 km); `/v1/scenic?lat&lon&km≤60` (viewpoint, attraction, castle, monument, ruins, fort, memorial, waterfall, cape, beach). Slow work runs in the background: the first answer is `{"state":"loading"}`, later `ready`/`failed` (retry after 60 s); disk cache (bus lines 14 d, towns/sights 30 d, search 7 d); 2 workers; 2 Overpass fallback servers; status page at `/`.
- **`busQuest/helper.lua`** (`busQuest_helper`, engine `onUpdate`): one request at a time, 6 socket steps per frame, never waits (slowest update measured 0.16 ms); polls `loading` answers every 1.5 s (gives up after 150 s); pings `/v1/info` (every 60 s when running, 30 s when not); same key asked again → only the newest caller is answered, and a changed path is asked again; Windows "Socket is not connected" while connecting handled as in Cargo Earth; no helper → every job fails at once and the caller falls back.
- **Bundled world town list** `gameplay/busQuest/world_cities.json`: Natural Earth 1:10m populated places (public domain), 4,992 towns/cities with 30 000+ people in 204 countries, prepared as in Cargo Earth's `data/cities.json`, plus country names. Searchable offline on every map; also used for "Near <town>" labels and as the regional-tour fallback.
- **Route providers (separate from the map adapter):**
  - *City Bus on BeamNG.Earth:* bundled real lines (Salten) where you are in their area; anywhere else the helper's OpenStreetMap lines around you become the City Bus city "🚌 <place>" (`cityRoutes.setNearby`, ≤ 24 lines; both directions = same `ref`), loaded by themselves once per place; without helper/lines: the local route from the road graph (v1.4.0).
  - *Regional tours:* towns from the helper; without it, bundled towns (30 000+) with an honest note.
  - *Sightseeing (new, `busQuest/sightseeing.lua`, `busQuest_sightseeing`):* round trip past real sights from the helper (OpenStreetMap) or, without it, BeamNG.Earth's `places()` (Overture, `group:culture` + `group:park`, 3 km, closed places left out). Scenic job: tourists board at the start, sights are drive-through (300 m per-stop radius, new `stop.radius`), **Skip this sight** on the phone, everyone off back at the start.
  - *Normal maps:* map adapter + local routes from the map's own roads; real-world modes refuse with a clear message; real-world coordinates are never used there.
- **Location label:** bundled city data → BeamNG.Earth's `place()` ("Bergen · Vestland, Norway", refreshed when it appears after a teleport, without resetting routes) → tour network → challenge road → searched place → "Near <bundled town>" (≤ 25 km) → "Unknown region".
- **Welcome menu, three categories** (Lua decides, `startLocations.category`): **✓ this map** (spawn point of the loaded map), **✓ BeamNG.Earth** (real place, you are on Earth), **needs BeamNG.Earth** (real place, another map is loaded). Bundled results at once; with the helper, worldwide OpenStreetMap results follow after a 0.35 s typing pause. Playable places sort first. Searched/bundled towns snap to the nearest bus road on arrival. Legend under the search.
- **Phone:** no web requests at all any more; helper status in Settings; City Bus shows "looking for real lines / none mapped / start the helper"; Bus Tour gets 📸 Sightseeing (anywhere); attributions per source.
- **Tested outside the game** (texlua with LuaSocket against the real helper running with test fixtures on 127.0.0.1:47830): helper JSON parsing, loading→ready polling, UTF-8 names, newest-caller rule, helper off → instant fallback; welcome search (bundled at once, then OpenStreetMap; fast typing → one online request); nearby line → City Bus city, preview, job; regional via helper; sightseeing via helper (5 sights, passed at 250 m, one skipped, finished Excellent); teleport to Munich → `place()` label, sights cleared; helper stopped → bundled towns (honest failure text), Earth `places()` sightseeing (closed place dropped); world list 5,037 places built in 0.06–0.09 s, search 7–10 ms; West Coast USA: spawn point "✓ this map" first, Bergen "needs BeamNG.Earth"; phone: 448/448 divs, no `fetch(`; all 18 earlier simulations pass; no new globals. **Not tested in BeamNG / BeamNG.Earth.** Unknowns: LuaSocket availability in the user's build (Cargo Earth relies on it), BeamNG.Earth running the helper (the Python file uses only the standard library), real Overpass/Photon answers (parsers tested on fixtures shaped like them), `place()`/`places()` content.

- **Fix (user report with screenshot: Bergen lines shown, but Bodø still selected and listed):** (1) a bundled city you are not in is no longer the City Bus default or selection after you leave it; the real lines around you are chosen when they arrive, even if Bodø was picked before; (2) the phone lists only cities you are in (the real lines around you, or a bundled city you are inside); far-away bundled cities appear only after "Show them anyway"; (3) moving more than 3 km inside the same city no longer drops the real lines (kept while you are within 10 km of one of their stops) and no longer flashes Bodø; the lines take BeamNG.Earth's place name. Tested: sim26 (Bergen with Bodø picked before → Bergen only; 4 km drive → still Bergen; Oslo without helper → no city, no Bodø; back in Bodø → Bodø), all earlier simulations pass.

- **Scenic for every place (user request: "find scenic for each city you are in, and wherever you are in each country"):** the 🏞️ Scenic tab on BeamNG.Earth now lists scenic routes for the current place, made by `sightseeing.buildRoutes` from the real sights (helper `/v1/scenic` 60 km, else Earth `places()` 3 km) and towns (helper `/v1/towns` 70 km + bundled towns): City sights loop (castle, monument, ruins, fort, memorial, attraction; ~18 km), Nature & viewpoints loop (viewpoint, waterfall, cape, beach, park; ~45 km), one mixed loop if neither works, and up to 3 one-way scenic drives to towns 12–50 km away (since the fix below; first 70) in directions ≥ 60° apart (sights within a detour of max(2.5 km, 25 % of the straight line), in order along the way, ≥ max(1.5 km, 1/10 of the way) apart, 2–6 sights). Found automatically once per place when the Scenic tab is open; "Find scenic routes again" refreshes. Curated Nordland routes stay (shown inside the network, or via the link). Same scenic job: drive-through sights (300 m), skip button, tourists off at the end. Tested: sim27 (Bergen with helper → City sights + Nature & viewpoints, one completed Excellent; Munich without helper → two loops from Earth places), unit test of drives (Bergen → Voss past Fløyen, Dale waterfall, Stalheim; Bergen → Os), phone auto-load once per place; all simulations pass.

- **Fix (user screenshot: Scenic tab stuck on "Finding scenic routes…" in Bergen):** the search could wait without end — on a slow or failing OpenStreetMap answer (the helper polls up to 150 s) and on a BeamNG.Earth `places()` answer that stays `pending`. Now: a watchdog asks BeamNG.Earth's places after 25 s and finishes after 45 s with whatever it has (bundled towns if no town answer), with a clear message and "Find scenic routes again" (the helper keeps loading in the background and has it cached next time); smaller searches (sights 35 km, towns 50 km, drives 12–50 km); the button shows the seconds and a note after 5 s. Tested: sim28 (helper that never finishes + `places()` stuck pending → Earth asked at 25 s, finished at 45 s with the message); all simulations pass. Not known from here why the user's helper was slow (first Overpass query of a new area is the usual reason); the helper's `run.log` in BeamNG.Earth's add-on folder shows the reason.

- **Logo + Tour network + Oslo City Bus (user requests 12:00):** the user's BusQuest logo (`ui/modules/apps/BusQuestPhone/busquest_logo.png`, 720 px, own transparent smoke backdrop, edges faded so no box shows) in the welcome menu header (next to "Tours, Routes & Challenges / Created by Shadow") and at the top of the phone's Bus Jobs menu; rendered and checked in headless Chrome. 🛣️ Tour network chip only shown on BeamNG.Earth inside its area (Nordland/Trøndelag), else hidden; a chosen Tour network resets after teleporting out. City Bus while real lines load (screenshot: Oslo): the card shows "Loading the real bus lines… N s" and, after 10 s, that a big city can take a minute or two the first time (then cached); "BusQuest's built-in lines: Bodø …" and "Show them anyway" only after loading ends; failed load → **Try again**. All simulations pass.

- **Fix (user screenshot, Oslo: real lines "could not be loaded (timeout)", local route "Only 0.3 km of road could be followed"):** (1) the helper client measured its 12 s request timeout in game frame time, and after a teleport BeamNG.Earth can freeze single frames for many seconds while it builds the area, so a request to the helper "timed out" although nothing was wrong. Now the clock moves at most 0.1 s per frame, the timeout is 30 s, and a request that fails on the connection is asked again up to 3 times (the helper keeps its work). (2) The local route started at the single nearest bus road node; if that was a short dead-end or cut-off piece of the loaded roads, the route stopped after a few hundred metres. Now up to 12 nearby starts (within 800 m) are tried, first with the bus rules, then allowing narrower roads (≥ 60 %) and sharper turns where stuck; the longest walk wins; clearer message if the loaded roads are still too short. Tested: long-frame test (25 s frame right after the request → answer still arrives), local route test (nearest road a 300 m dead end, long road 500 m away → 5.1 km, 11 stops); all simulations pass.

- **Door control chooser cleaned up (user screenshot: raw names like `ui.inputActions.pickup.doorLatch_FL.title` and other vehicles' doors):** names are shown readable — BeamNG's own translation (`$translate`, looked up safely through `$injector`) when there is one, else made from the key ("Pickup door latch front left", "Doors left toggle"), also for the chosen control above the list. By default the list shows only this bus's own door controls (from BeamNG's active controls or the bus's own input file); door controls from the shared lists (other vehicles, e.g. the pickup's latches) only under "Show all controls", marked "other vehicles" and sorted last. Choices and saves unchanged. Tested: name formatting, filter, all simulations.

**Earlier v1.6.0 draft (kept for history; its phone-side web requests are gone):**
**Inspection — why routes were limited:** (1) Bus Tour + Scenic were bound to one static network file (`tours_nordland.json`); (2) every job needed BeamNG.Earth: all job code (stops, distances, GPS, saves) works in lat/lon from `beamngEarth_api`, so no other map could run a job although its roads exist; (3) the worldwide search only ran on BeamNG.Earth and did not tell what is playable on the current map. City Bus was already worldwide on Earth (local routes, v1.4.0); no single-town fallback was used anywhere.
**Two separate layers (as required):**
- *Worldwide location database* — not stored in the mod: searched live in OpenStreetMap (Photon for towns/cities by name; Overpass for towns around a position). The mod's own data (route terminals, challenge starts) stays as checked places.
- *Playable map route data* — only from the loaded map: `map.getMap()` road network (local City Bus routes, road snapping), the map's spawn points, and the mod's real route files on BeamNG.Earth.
**Changes:**
- New `busQuest/mapAdapter.lua` (`busQuest_mapAdapter`): on any non-Earth map gives the jobs the same interface (pose, toGame, teleport onto the nearest bus road, ground-marker GPS if `core_groundMarkers.setFocus` exists, ready) in the map's own coordinates (flat local grid, explicitly not real-world). `api()` now returns Earth's API when its world is active, else the adapter. → City Bus local routes, doors, passenger AI, scoring, saves work on every map.
- Real-world modes are Earth-only with a clear message (real city lines, tour network, scenic, challenges, regional tours, starting at real-world places).
- New `busQuest/regionalRoutes.lua` (`busQuest_regionalRoutes`): intercity tours anywhere on Earth from OpenStreetMap towns around the player (phone → Overpass `node(around:R)[place~city|town(|village ≤80 km)][name]`, R = 0.7 × km, 15–150 km, only on "Generate"). Chains towns in one general direction (≤ 70° off, gentle bends), adaptive leg length for sparse/dense areas, no town twice; "Any" tries all 8 directions and keeps the best fit. Road km estimated (1.3 × straight line), real km measured by the odometer. Stops = town centres with a 250 m stop radius (per-plan `stopRadius`). Honest failure text when no chain fits.
- Bus Tour screen: 🗺️ Regional (anywhere) / 🛣️ Tour network / 🏞️ Scenic; Regional is the default outside the tour network.
- Welcome: worldwide search on every map; each suggestion tagged "✓ playable here" or "needs BeamNG.Earth"; Start Career disabled with an explanation for places that need another map.
- Saves store `mapId`; a trip resumes only on the map it was saved on (old saves = BeamNG.Earth).
- Tested outside the game: West Coast USA (test road grid): Earth-only modes refused, local route 5 km/9 stops generated and completed (Excellent), trip saved there refused on BeamNG.Earth and resumed on its own map, Bergen tagged not playable; Bergen on Earth (test town list): duplicates/bad entries removed, E → Bergen–Dale–Voss 88 km, S → Bergen–Os–Stord 91 km, Any → best fit, N/W honest failure, stop counted at 200 m but not 400 m from the centre, tour completed, offline message, towns cleared after teleport; phone: Overpass query, Lua hand-over with escaped names, offline error, tags. All earlier simulations pass. **Not tested in BeamNG** — unknowns: UI internet access (photon.komoot.io, overpass-api.de), `map.getMap()` content on BeamNG.Earth and other maps, `core_groundMarkers.setFocus` (optional).

### v1.5.0 — start anywhere in the world by typing a town or city
- **Worldwide search** in the welcome menu (BeamNG.Earth only): the phone (CEF web view) asks **Photon** (photon.komoot.io, OpenStreetMap data, built for search-as-you-type) with `osm_tag=place`, `lang=en`, limit 10 — only after typing pauses (350 ms), min. 2 letters, one request per pause, older requests cancelled, answers for older text ignored (fair use). Only real settlements are kept (city, town, village, hamlet, suburb, borough, municipality, quarter, neighbourhood, locality) — no countries/counties/streets. Shown as 🌍 with region, country and "OpenStreetMap"; merged with the checked places (duplicates removed), max 12; attribution "© OpenStreetMap contributors · search by Photon (komoot)". Arrow keys/Enter over the whole list.
- **No internet / blocked:** "The worldwide search is not reachable right now…" + the old way (BeamNG.Earth's own search, then Start at my current location); checked places still work. Not on BeamNG.Earth: no online search (spawn points only).
- **Lua:** `welcomeSelectOnline(name, region, country, lat, lon, kind)` → `startLocations.addOnline` (kept apart from the checked list; numbers validated, lat ±85, lon ±180). Start: BeamNG.Earth teleport + load wait (as before), then new phase `road`: the vehicle is put on the nearest road node with half-width ≥ 2.5 m within 1.5 km (`map.getMap()`), facing along the road (`spawn.safeTeleport`); none found → clear note, start continues. Then optional bus.
- **Location label** remembers places picked in the search (name/region/country from OpenStreetMap or the mod's data, last 20, ≤ 20 km) → "Bergen · Vestland, Norway" instead of "Unknown region".
- Welcome texts: "Type any town or city in the world…", feature note now worldwide.
- Tested outside the game: phone logic with a Photon-shaped test answer for "bergen" (fast typing → 1 request after the pause; Bergen NO city, Bergen NL town, Bergen auf Rügen; county and street filtered; pick sends the coordinates; stale answer ignored; offline → error message + no-match text; other map → no requests); Lua: bad coordinates refused; start in Bergen → teleport, placed on the 4 m road (not the 1.5 m lane), bus spawned, label "Bergen · Vestland, Norway"; no road nearby → note. All earlier simulations pass. **Not tested in BeamNG** — unknowns: whether BeamNG's UI may reach photon.komoot.io (if not, the error text shows), and `map.getMap()` on BeamNG.Earth (if empty, the "no road" note shows).
- Bus Tour / Scenic still need their route network (the tour screen says where it is); City Bus works anywhere via local routes.

### v1.4.0 — City Bus follows you: local routes + teleport fix
**Reported:** after teleporting (e.g. to Mosjøen) City Bus still showed the old city's lines/name.
**Causes:** (1) the only City Bus data is one city's real lines, so there was nothing else to show; (2) phone bug: "Show them anyway" stayed on after a teleport, so the old city's lines came back; (3) the City Bus heading always showed the line city's name.
**Fix:**
- New `lua/ge/extensions/busQuest/localRoutes.lua` (extension `busQuest_localRoutes`): builds a City Bus route from the game's road network around the bus (`map.getMap()` nodes/links — the graph BeamNG's AI uses). Start = nearest node with half-width ≥ 2.5 m within 400 m; walk prefers straight on, wider roads, never sharp turn-backs, respects one-way links and drivability, never reuses a road piece; ends at the chosen distance or where the loaded roads end (says so). Stops on stretches between junctions every ~450 m (±150, ≥ 250 m apart), "Local stop N", every 4th busier. Positions → lat/lon with a local inverse of `beamngEarth_api.toGame` (three toGame calls, no guessed projection). The roads are real, the stops are generated and labelled so.
- Phone City Bus: when you are not in a city with real lines: heading shows your location; "🛣️ Local route here" with the distance selector, Generate / Generate another, preview, **🚗 Start here (drive to the first stop)** / **🚌 Spawn bus at first stop**; "stale" note if the distance changed. "Show them anyway" now resets whenever the location changes.
- A generated route is cleared when the location changes. Local trips use the normal City Bus job (doors, passenger AI boarding, scoring, save/resume).
- Tested outside the game (test data: fake Earth projection + a 6×6 road grid around Mosjøen with one narrow lane): location "Mosjøen · Nordland and Trøndelag, Norway"; 8 km route, 14 stops, gaps 500–700 m, lat/lon round trip error 0.00 m (linear test projection), no stop on the narrow lane; distance change → stale; job runs (3 stops, passengers board), saved and listed; teleport back → real lines, local route cleared; no road data → clear message. All earlier simulations pass. - Start-location search "Bergen" → not found (only the 47 checked places; no world place database or confirmed Earth search API available to the mod). The phone now explains: teleport with BeamNG.Earth's own search, then "Start at my current location" → local City Bus route there. A world-wide search would need a real place database (e.g. GeoNames cities file, CC BY 4.0) supplied to the project.
**Not tested in BeamNG** — the key unknown: whether BeamNG.Earth fills `map.getMap()` with its roads (if not, the phone says there is no road network data for the area).

### v1.3.0 — passenger AI and timed boarding (user request; replaces the earlier "no timers" rule for boarding only)
- **Not possible / not done:** visible 3D passengers inside the bus. BeamNG has no supported way for a mod to place human figures in a vehicle (no character/pedestrian models or functions for this), so nothing was invented; passengers are shown on the phone instead.
- **Passenger AI** (`passengers.lua`): 6 types with icon, boarding time and spread — Commuter 1.5 s, Student 1.2 s, Senior 3.0 s, Tourist with luggage 3.5 s, Parent with stroller 4.5 s, Shopper with bags 2.2 s (±spread); getting off = 60 %. Mix per mode (city: mostly commuters; tour: more tourists/seniors; scenic: mostly tourists). `M.makePassenger(mode)`.
- **Roster** (`job.roster`): one entry per passenger on board, always the same size as the count. Leaving passengers are picked at random from the roster; new ones are created. Counts, capacity limits and pay still come from `passengers.exchange` (unchanged) and are final as soon as the doors open.
- **Timed boarding** (`startBoarding` / `updateBoarding`, game time): rear door (off) and front door (on) in parallel, one passenger after another, each with their own time; boarding waits while the bus is full until someone has got off. New procedure step `boarding` between open and boarded. **Closing the doors is refused** while anyone is still in the doors (also "My doors are closed"), with "N left, about N s". Driving off with the doors open → existing departure warning. No timer on the route itself (user: "Dont add timer for the route").
- **Countdown "You can drive in N s"** = max(rear door time left, front door time left): big on the phone's stop card, on the Close button, and on the small phone button when the phone is closed. Front/rear door: current passenger (icon, type, own seconds left, progress bar); next 5 waiting with their times; "bus is full" note. Passenger card: live count during boarding + seat map (one icon per passenger, max 120).
- **Setting** "Passenger boarding time": Realistic (default) / Fast (½) / Instant (old behaviour). Text settings now supported by the phone; values validated in Lua (load + set).
- **Saving:** a trip saved during boarding is saved as "boarded" (counts already final) → on resume that stop counts as done, nobody boards twice. The roster is not saved; on resume it is recreated with as many passengers as on board.
- Challenge (group at start, no doors) and "door procedure off" stay instant.
- Tested outside the game: first stop 12 passengers → countdown 22 s, close refused (count + seconds), count only goes up, boarding 22.4 s, then close allowed; next stop rear + front in parallel, driving off warned; capacity 5 → never above 5, "bus is full" shown, roster = count; Fast 12 s vs Instant 0 s; bad setting refused; save during boarding → saved as boarded with final count, resume recreates passengers on the seat map; full route → boarded = left, Excellent. All earlier simulations pass (older ones set to Instant boarding where they open and close immediately). **Not tested in BeamNG.**

### v1.2.0 — renamed to BusQuest everywhere
- Folders/files: `lua/ge/extensions/busQuest.lua` + `lua/ge/extensions/busQuest/` (was bodoBusTours), `scripts/busQuest/modScript.lua` (was bodo_bus_tours), `gameplay/busQuest/` (was bodoBusTours), `ui/modules/apps/BusQuestPhone/` (was BodoBusPhone).
- Identifiers: extension `busQuest` and `busQuest_<module>` (all 13 modules), phone calls `busQuest.*`, directive `busQuestPhone` / `<bus-quest-phone>`, UI events `BusQuestState` / `BusQuestSearch`, log tags `busQuest.*`, settings folder `settings/busQuest/`, phone setting key `busQuestPhone.closed`.
- **Save migration** (`modScript.lua`, before loading): settings, stats, achievements, busControls, distance, passengers and savedTrip are copied once from `settings/bodoBusTours/` to `settings/busQuest/` if the new file does not exist yet; old folder kept as backup; protected with pcall. Achievements keep their "already paid" record, so no reward is paid twice after the move.
- **No place is part of the mod's identity any more** (the mod covers the whole world): city id `bodo` → `salten`, tour node id `bodo` → `salten_hub` (edges + scenic paths updated), `routes_bodo.json` → `routes_salten.json`; default City Bus city / tour start = first entry in the data (no hard-coded town; the location check picks the nearest one); hard-coded busy-stop names removed from the main file (busy stops come only from the data: cities.json `hubs`, tour towns); welcome note, README and INSTALL no longer name a country or town; source visitbodo.com → visitnorway.com (states the same Saltstraumen fact); `fetch_osm_routes.py` has no default city (needs `--city` and `--bbox`), output `routes_city.json`.
- Kept, because they are real names of real places in the route data (like Kotor or Stelvio): the town's name "Bodø" and its stop names (e.g. "Bodø sentrumsterminal") inside cities.json / routes_salten.json / tours_nordland.json / scenic descriptions. The old save path `settings/bodoBusTours/` appears once, in the save migration only (needed to find older saves).
- Release names: Windows does not allow ":" in file names → mod zip `BusQuest_Tours_Routes_Challenges_v1.2.0.zip`, release folder `BusQuest - Tours, Routes & Challenges v1.2.0`.
- Anyone who had a pre-1.2.0 zip must delete it from `mods` (both would load). Not mentioned in the public README/INSTALL (the old name was never published).
- Tested outside the game: all 15 Lua files parse; all 14 extensions found at their new paths; migration (copies old saves, never overwrites newer ones, keeps the old folder); all simulations (sim9–sim19, unit tests, self-tests) pass with the new names. **Not tested in BeamNG.**
(Entries below use the old names `bodoBusTours…` for the files as they were then.)

### v1.1.0 — BusQuest welcome menu and starting-location selector
- **Branding:** "BusQuest: Tours, Routes & Challenges", created by Shadow (welcome menu, phone footer, app name "BusQuest Phone", README). Internal names (extension `bodoBusTours`, folders, `settings/bodoBusTours/`) unchanged so saves keep working.
- **Welcome menu** (overlay of the phone UI app, `bq-*` styles; original design: drawn mountain/road scene, two columns, responsive): title, subtitle, credit, welcome text, 5 feature descriptions (only implemented features; note that City Bus/tour routes are in Norway and real routes need BeamNG.Earth), starting location section, Start Career, Continue Career / Not now.
- **When it shows:** automatically only for new players (`settings.welcomeDone == false` and no career progress: no completed jobs/challenges, no saved trip). Returning players keep the normal start; the phone menu has "🏁 BusQuest start menu · change start location". Nothing resets the career.
- **Location database** — new `startLocations.lua` (extension `bodoBusTours_startLocations`), built once per map, no new data invented:
  - BeamNG.Earth: City Bus terminals (cities.json), every Bus Tour network place at its road start point (`tourRoutes.places`), start points of the verified challenge roads (`challengeRoutes.starts`, marked "Bus Challenge" only if playable). 47 places in 12 countries. Places within 300 m of each other are merged into one suggestion listing all modes. No geocoder: towns not in the data (Oslo, Rome, Munich…) are "not found".
  - Other maps: the level's `info.json` `spawnPoints`, only those whose object exists in the loaded level (`scenetree.findObject`); name = translationId if plain text, else the object name; region/country unknown → map name shown.
- **Autocomplete:** search only when the text changes (phone sends `welcomeSearch`, answer event `BusQuestSearch`; answers for older text are ignored). Case-insensitive; accents/Nordic letters folded (bodo → Bodø, andalsnes → Åndalsnes); partial matches; ranking: name prefix > word prefix > contains > country > region > spot; max 8, "N more — type more letters"; no duplicates; "No matching location on this map" + how many places exist. Mouse click, arrow keys, Enter, Esc.
- **Start Career** (`welcomeStart(choice, bus)`): BeamNG.Earth → `beamngEarth_api.teleport` to the road-checked point, then waits for Earth to be ready and the position to arrive (up to `teleportTimeout` = 120 s, a load wait, not a gameplay timer); map spawn point → `spawn.safeTeleport` with the spawn object's rotation (fallback: current heading); current location → no move. Optional "Give me a bus at the start" → `core_vehicles.replaceVehicle` (the bus takes the place of your vehicle on the road). Failures (Earth not loaded, load timeout, spawn object gone, no vehicle, bus spawn failed, job running) → clear message in the menu, menu stays open to pick another place. After the start: location refresh, welcome closed, `welcomeDone` saved.
- Lookup helpers added: `tourRoutes.places()`, `challengeRoutes.starts()`. City-area radius for "you are in Bodø" narrowed to 15 km (tour network stays 40 km) so nearby towns (Fauske) are not called Bodø.
- **Tested outside the game:** new player → menu shown, 50→47 places; searches: Norway 35, Italy 2 (Positano, Prato allo Stelvio), Oslo/Bergen/Rome/Germany/Munich 0, bodo/BOD → Bodø, andalsnes → Åndalsnes stasjon, monte → Kotor, no duplicates; pick Fauske → Start Career → teleport, bus spawned, menu closed, location "Fauske · Nordland and Trøndelag, Norway", tour start Fauske, welcomeDone saved; job running → refused; Earth load timeout → message, menu stays; current location without bus → no spawn; restart → menu not forced, career unchanged; existing career that never saw the menu → not forced, Continue Career offered, money unchanged; other map with test spawn points → only existing ones listed, Norway not found, start at spawn point works. Phone logic (one search per change, stale answers ignored, arrows/Enter, start call) in Node; all earlier simulations pass. **Not tested in BeamNG.**
- **To check in game:** the overlay uses `position: fixed` inside the UI app — if BeamNG's app container clips it, it shows inside the phone's area (scrollable) instead of full screen; typing in the search field while the game also reacts to the keys.

### v1.0.1 — fix: phone kept showing Norway after teleporting
**Cause:** the phone never looked at where the player is. The header showed the City Bus city (Bodø) always; City Bus, Bus Tour and Scenic always listed their (Norway-only) data; the tour start town defaulted to Bodø; the challenge "near" filter was hard-coded to "near Bodø" (`region == 'Nordland'`); generated tours/challenges and the City Bus preview stayed cached after a teleport; BeamNG.Earth's `teleported` event was only used while a job was loading.
**Fix:**
- New `lua/ge/extensions/bodoBusTours/location.lua` (extension `bodoBusTours_location`): current map (`getMissionFilename`, readable name from the level's `info.json` title, else the folder name), BeamNG.Earth position (`beamngEarth_api.pose`, only when `inWorld`), and which of the mod's areas the player is in (≤ 40 km from a City Bus city's stops / a tour-network place) or near (≤ 30 km from a challenge road). Country/region names come **only** from the data: `cities.json` (new `country`/`region` for Bodø: Norway / Nordland), `tours_nordland.json` (new `region`/`country`: Nordland and Trøndelag / Norway), `challenges.json` (existing). Otherwise: "Unknown region (lat, lon)" on BeamNG.Earth, the map name elsewhere. Never defaults to Norway.
- **Refresh:** checked about once a second (data check, cheap) and immediately on BeamNG.Earth's `teleported` event if it fires (not relied on). Rebuilt only when the map changes, the position appears/disappears, or the player moved > 3 km since the last refresh. On a change: generated tour, challenge and City Bus preview are cleared; the tour start town becomes the nearest network town (if inside the network); City Bus city = the city you are in. A running job keeps its route.
- **Phone:** 📍 location under "Bus Jobs". City Bus / Bus Tour / Scenic show "No … here" with where the routes are and how far (BeamNG.Earth) or that BeamNG.Earth is needed; "Show them anyway (Spawn bus teleports you there)"; "Drive there yourself" disabled outside the area. Bus Challenge: "Near me (500 km)" uses your position (no position → nothing is near, with a note); each road shows "N km from you"; generation with Near me uses your position.
- Lookup helpers added to existing modules (no rewrite): `cityRoutes.cityArea/cityIds`, `tourRoutes.area/nearestNode`, `challengeRoutes.distanceKm/nearestRoad`, `challengeRoutes.list(pos)`; `generate` accepts `lat/lon/nearKm`.
- Tested outside the game (fake BeamNG.Earth positions): Bodø → "Bodø, Norway", city + tours here, start Bodø; teleport to Mo i Rana (no event) → "Mo i Rana · Nordland and Trøndelag, Norway", start Mo i Rana, old tour cleared; teleport to Kotor (with event) → "Near Kotor Serpentine · Montenegro", no city/tour routes (2394 km away), near-me challenge picks a road within 500 km; central Germany → "Unknown region (50.900, 10.500)"; other map (west_coast_usa) → map name, Earth-only modes off; back to Sulitjelma → updates a second time, start Sulitjelma; moving ~1 km → nothing rebuilt; running job keeps its route after a teleport. All earlier simulations pass. **Not tested in BeamNG.**
- **Limitations:** countries/regions are only known where the mod has data (Norway areas, the 12+ challenge roads); everywhere else it honestly says "Unknown region" — BeamNG.Earth's API gives no country name. Other maps: only the map name (from `info.json`; some maps only have a translation key there, then the folder name is shown). The mod has no City Bus/Tour data outside Norway, so those modes cannot offer local routes elsewhere.

### v1.0.0 — final integration review and release (stage 11)
**Checked (automated):** all 13 Lua files parse; all 7 JSON files valid; every `bodoBusTours.*` call from the phone exists in Lua; every phone template function exists; tags balanced; every data/settings path used exists or is created; loader (`modScript.lua`) and `M.dependencies` list the same 11 modules; no asset references (the phone uses no images); no leftovers of removed features (lowering/raising, terminal start); module self-tests (tripState, distance) pass; all simulations pass (passengers, doors, start options, save/resume, bus swap, scenic, score/fuel/achievements, control selector, integration stress test).
**Integration issues found and fixed:**
1. *Pay-once guard:* `finishJob` could in theory run twice in one frame (e.g. door close + stop detection) → now marks the job finished and returns on a second call; stress test (repeated open/close/end/return calls at the last stop) pays exactly once.
2. *Saved settings type check:* a damaged/old `settings.json` value of the wrong type (e.g. `"doorProcedure": "x"`) was used as-is → now only values with the default's type are loaded.
3. *Career stats check:* `stats.json` values are only loaded if they are non-negative numbers (plus `damageTracked`) → a damaged file can't break the sums or achievements.
4. *Scenic routes:* if `scenic_nordland.json` were missing, the routes were re-read on every phone update (5×/s) → now retried once.
5. *Docs out of date:* README still described v0.1 (Start job, 5-stop runs, boarding/door timers, timetable bonus) → rewritten for all current features; new INSTALL.md; `cities.json` comment no longer mentions the removed terminal start.
**Verified by stress simulation:** cancelled job (End route) → no pay, no stats, saved trip removed, summary without report; failed start (Earth never ready) → job cancelled after the timeout, career untouched; second start during a job refused; restart → identical career and achievements; damaged stats/settings files → loads with defaults, no error.
**Release:** `bodo_bus_tours_release_v1.0.0/` (and the same as a zip) with the mod zip (`lua/`, `scripts/`, `gameplay/`, `ui/` — BeamNG mod structure), README.md, INSTALL.md. Development files (PROJECT_PLAN.md, fetch_osm_routes.py) are not in the release; the development project is unchanged apart from the fixes above.
**Known limitations (unchanged):** in-game behaviour not tested by me; door action list relies on `core_input_actions.getActiveActions` (falls back to files); damage (`map.objects[].damage`) and fuel (`electrics` fuelVolume/fuelCapacity) may not be provided → those parts switch off; "Spawn bus" replaces your current vehicle; stored vehicle / exact road position not kept across a game restart; capacity is configured (no seat count in BeamNG).

### v0.15.1 — fix: phone Bus controls could not assign a door control
**What was broken**
1. The list of controls only came from action **files** (`vehicles/<model>/…input_actions*.json` etc.). When the bus's door action is not in those files, the list was empty, so "Change" could only flip between automatic and "none" — nothing could be assigned, and every door press said "No control set".
2. "Change" cycled through every action and then **"none"**, which was saved as an empty list `[]` in `busControls.json` and from then on **overrode automatic detection** (→ simulated doors, "No control set…").
3. There was no visible list to pick from (blind cycling).

**Fix** (`busControls.lua`, `bodoBusTours.lua`, phone `app.js` / `app.css`)
- Actions now come first from **BeamNG's input system** (`core_input_actions.getActiveActions()`, the same list Options › Controls shows for the vehicle you sit in: all vehicle-specific actions + any door action), then from the files as before. Nothing is typed or guessed; action code is run exactly as the key would (unchanged).
- **Selector** in Settings › Bus controls: "Choose…" per step shows the bus's door controls (🚪, with your key in [brackets]); "Show all controls" lists every vehicle control. Tap one to assign. **"Use the same action for Open and Close (door toggle)"** is on by default → one tap sets both. Buttons: **Automatic** (remove the assignment), **No control (simulate)** (only on purpose), **Reset to automatic** (both steps), **Rescan** (read the controls again after changing them in Options › Controls). "Test" unchanged.
- **Automatic detection** unchanged in principle (bound door toggle → door toggle → open/close actions) but now also sees actions from the input system.
- **Saving** in `settings/bodoBusTours/busControls.json`, new format `{ version: 2, models: { <model>: { open: [id] | "none", close: … } } }`, per bus model. Old files are migrated; old empty lists from the cycling bug are **dropped** so they no longer block detection. A saved action that no longer exists on the bus is ignored (automatic is used). Reset deletes the model's entry → automatic again.
- Boarding procedure unchanged: stop → open doors → passengers → close doors → drive; departure check unchanged; no lowering/raising.
- `getActiveActions` is BeamNG's input-actions extension function; if a BeamNG version does not have it, the mod falls back to the files only (pcall, no error).
- Tested outside the game (test data: bus with no door action in its files, door toggle only in the input system, old busControls.json with `[]`): old file migrated → automatic finds the toggle for Open and Close; "No control" → Test says "No control set…"; picking the toggle for both → Test presses it, saved as format 2, survives a reload; unknown id refused; stale saved id ignored; boarding: open sends the toggle, passengers board, departure with doors open blocked, close sends the toggle again → next stop; Reset → automatic, entry removed. Phone selector logic (filter, selection, save call, empty Lua lists) run in Node. Earlier simulations unchanged. **Not tested in BeamNG** — checklist:
  1. Sit in the bus → Settings › Bus controls: "N vehicle controls · N door controls". If 0 controls: press Rescan while in the bus.
  2. Open doors › Choose… → your bus's door action appears (🚪, with your key) → tap it (same action for Close is ticked) → both rows show it, "your choice".
  3. Test → the doors move like with your key. Restart BeamNG → still selected.
  4. At a stop: Open doors → doors open, passengers board → Close doors → doors close → drive.

### v0.15.0 — trip report, Scenic Tours, fuel bonus, achievements
Money here is the mod's own career money (kr in `settings/bodoBusTours/stats.json`), as before — not BeamNG's career-mode wallet.

**1. Trip score and job report** (`tripScore.lua`, summary screen "Trip report")
- Shown after every completed job (City Bus, Bus Tour, Scenic Tour, Bus Challenge): job completed, route completion (100 %, stops / points), passengers delivered, damage (only if the game reports it), penalties, fuel used (only if reliable), money earned, rating bonus, fuel bonus, total, achievements unlocked.
- Score 100, minus: harsh driving 4 each (max 20), departing with doors open 6 each (max 18), minor damage 8 / crash or major damage 20. **Excellent ≥ 85** (+15 % bonus), **Good ≥ 70** (+8 %), **Average ≥ 50**, **Poor** (no bonus). The base pay is always paid in full; mistakes only lower the bonus. Stars (career "best rating") = score / 20.
- Damage: BeamNG's `map.objects[busId].damage`, only the increase since the bus started the job (a swapped / resumed bus gets a new baseline). If the value is not there, damage is left out of the score and the report. Thresholds (50 minor, 3000 major) are a starting guess — to be checked in game.
- New: a completed Bus Challenge pays planned km × 30 kr × difficulty / 5 (it paid nothing before, so the report would always show 0).

**2. Scenic Tours** (Bus Tour › 🏞️ Scenic tour)
- `gameplay/bodoBusTours/scenic_nordland.json`: 5 fixed routes, each a chain of places that already exist in `tours_nordland.json`, joined by its OSRM-measured road edges (checked when loading; a route with a missing place or road is skipped): Saltstraumen maelstrom (Bodø → Saltstraumen, 30 km), Sulitjelma mountain valley (Fauske → Sulitjelma, 44 km), Saltdal and Junkerdal (Fauske → Junkerdal, 77 km), Saltfjellet and the Arctic Circle (Fauske → Polarsirkelsenteret, 105 km), Kystriksveien Rv17 (Bodø → Glomfjord, 159 km). Descriptions only state what the cited sources say.
- Built by `tourRoutes.planFromPath` (same plan format as Bus Tour). Tourists board at the start (door procedure, 50–90 % of the seats), the places in between are **drive-through viewpoints** (existing checkpoint system, GPS shows the next one, phone: "Viewpoint · drive through"), everyone leaves at the destination (door procedure). Pay: fares + 45 kr per stop + 10 kr per planned km + rating/fuel bonus. Both start options (spawn bus / drive yourself), saving and resuming work as for other modes. Distance ranges unchanged (scenic routes have fixed lengths, shown per route).
- Needs BeamNG.Earth (real coordinates); on any other map the scenic screen says so and Start is disabled.

**3. Fuel bonus**
- About once a second while driving, the bus is asked for its own fuel gauge (vehicle Lua `electrics.values.fuelVolume`, or `fuel × fuelCapacity`); the answer comes back through `obj:queueGameEngineLua`. Measuring starts on the bus that drives the job (after a swap: the new bus).
- Used only if: values were received, the trip measured ≥ 2 km, and the tank never went up (refuel). Otherwise the report says why and there is no bonus. **≤ 40 L/100 km: +8 %**, ≤ 55: +4 %, more: 0 (never a penalty). Not saved across a resume (measuring restarts).
- Untested in game: whether the stock bus fills `fuelVolume` / `fuelCapacity` — if not, the bonus just stays off.

**4. Achievements** (Career tab; notification "🏆 Achievement unlocked: …")
- First Job (1 job, 100 kr), Passenger Service (100 passengers, 250), Long Distance Driver (100 km on completed jobs, 250), Experienced Driver (10 jobs incl. challenges, 500), Safe Driver (5 jobs without crash/major damage — only counted when the game reports damage, 300), Tour Driver (5 scenic tours, 300), Mountain Driver (1 Bus Challenge, 200), Five-Star Service (3 Excellent ratings, 300).
- Progress from the career stats (new counters: scenicTours, safeJobs, excellentJobs, achievementMoney). Unlocks are written to `achievements.json` **before** the reward is added to the career money; an unlock is only ever returned once → no double rewards after a restart or reload. Existing careers are checked once at load (rewards for already-reached goals, once).

**Tested outside the game** (Lua 5.3 with fake game functions; test data only): score/label/bonus table (clean 100 Excellent, crash + mistakes 62 Average, worst case 42 Poor, base pay always kept); fuel figure and tiers (40 → +8 %, 52 → +4 %, 100 → 0, too short / refuel / no data → off); generated vehicle fuel code runs and calls back correctly; full City Bus (fuel 64.8 L/100 → no bonus), City Bus with crash + no fuel data (Good 80, crash shown, no fuel bonus), Scenic "Saltfjellet" (tourists 46/70, 3 viewpoints passed, Excellent, fares + km pay), Challenge pay; achievements unlock at goal, rewards paid once, **simulated restart → same money, same unlocks**; scenic trip saved + resumed; other map → scenic disabled with explanation. All earlier simulations (passengers, doors, start options, save/resume, bus swap) still pass. Phone template checked (tags balanced). **Not tested in BeamNG.**

**In-game checklist:**
1. Finish a City Bus route → Trip report with label, passengers, money, bonus. Check whether **Damage** appears (= game reports damage) and whether **Fuel used** appears (= fuel data available) — tell me which.
2. Hit something on purpose on a second route → damage / crash penalty, still paid.
3. Bus Tour › Scenic tour → pick Saltstraumen → Spawn bus → open doors (tourists board) → drive through Løding (viewpoint, no stop) → stop at Saltstraumen → doors → report.
4. Career tab: achievements with progress; First Job unlocked with a notification and +100 kr once.
5. Restart BeamNG → Career money and achievements unchanged (no second reward).

### v0.14.0 — your car becomes the bus at the stop; doors via your key binding
- **Drive there yourself → bus at the stop:** when you enter the current stop's marker in your own vehicle (below 3 m/s ≈ 11 km/h, `CFG.swapSpeed`), your vehicle is **stored** (hidden with `setActive(0)`, not deleted), the bus (`settings.busModel`) is spawned in its place (`core_vehicles.spawnNewVehicle`, you are put in it), faced towards the next stop, and the stop procedure starts (open doors). Works for new trips and for "Resume: drive there yourself". If you arrive in the bus model already, nothing is swapped. If the bus cannot be spawned, your vehicle comes back and you carry on with it.
- **Getting your vehicle back:** Return to Normal Driving (trip screen, menu or summary) and End route put your stored vehicle back where the bus is (`setActive(1)`, `spawn.safeTeleport`, `be:enterVehicle`) and remove the bus. The phone menu says where it is stored. Not kept across a game restart (spawned/hidden vehicles are not restored by BeamNG).
- **Doors use your key binding:** `busControls.lua` now reads your key bindings (`settings/inputmaps/**`, plus the bus's default `vehicles/<model>/inputmaps/**`). A door action you bound to a key (a toggle preferred, e.g. "Toggle door") is used for Open/Close before automatic detection. Door actions are now also looked for in all of the bus's folders, `vehicles/common/**` and the global action files (`lua/ge/extensions/core/input/actions/`), not only `vehicles/<model>/input_actions*.json`. The phone presses that action exactly as the key would. Settings › Bus controls shows the number of door controls, how many are bound to your keys, and the key in [brackets]; "Change" lists door actions first. Your own choice on the phone and `vehicles.json` still win.
- **Limitation:** if your door key belongs to an action that is not stored in any of those action files (e.g. a mod that handles keys in its own script), the mod cannot press it — then the phone says "No door control found"; please report the action name shown in Options › Controls.
- Tested outside the game (made-up test files only: door action in vehicles/common bound to "k"): drive in a pickup → fast through the marker = nothing; slow = pickup stored, bus spawned, procedure starts; Open/Close send the bound "Toggle door" action to the bus; Return to Normal Driving → back in the pickup, bus removed, trip saved; Resume: drive there yourself → swap again at the current stop; End route → pickup back; arriving in a citybus → no swap. Earlier door, start and save simulations unchanged. **Not tested in BeamNG** — checklist:
  1. Settings › Bus controls (in the bus): Open/Close show your door key's action with the key, e.g. "Toggle door [k]". Press Test — the doors move like with your key.
  2. Sit in a car → City Bus → 🚗 Drive there yourself → drive into the first stop's marker slowly → car disappears, you are in the bus at the stop, facing the route.
  3. Open doors (phone) → doors move → passengers → Close doors → drive.
  4. Return to Normal Driving → you are back in your car where the bus was; the bus is gone; the saved trip is on the menu.

### Stage 10 — what was built (v0.13.0): saving, resume, Return to Normal Driving
- New `lua/ge/extensions/bodoBusTours/savedTrip.lua` (extension `bodoBusTours_savedTrip`). One saved trip in `settings/bodoBusTours/savedTrip.json`; survives game restarts. Broken/old files are ignored (format, stops, current stop and positions are checked; passengers clamped to 0..capacity).
- **Saved:** mode, route (id, line, name, colour), start city, start + destination, all stops with completed flags, current stop, planned km per stop, distance driven, driving time, passengers on board, capacity, bus model, boarded / left totals, earnings, harsh / door warnings, selected distance, stop-procedure state (stopped / boarded, last off/on), whether you drove your own vehicle, time of saving, your position (info only).
- **When:** every time progress changes (stop reached, doors opened/closed, passengers changed, capacity changed) — compared each frame, no timers — plus on Return to Normal Driving, map change / quit (`onClientEndMission`) and extension unload. Only trips in the driving phase are saved (not while loading/teleporting).
- **Deleted only when:** the trip is completed, you press End route / End tour / End challenge, you press Delete saved trip (tap twice), or a new trip starts (it then saves over the old one; the phone warns about this).
- **Return to Normal Driving** (active-trip screen, also on the menu and summary): saves, then stops the job: GPS cleared, stop markers gone, no stop zones / door checks / departure warnings / harsh-driving checks, parking brake released, trip state cleared, phone closes. Your vehicle stays as it is. The saved trip is kept.
- **Resume** (Bus Jobs menu › Saved trip card with mode, route, city, from → to, current stop, progress, passengers X / Y, distance):
  1. **🚌 Resume: spawn bus at last stop** — teleport to the last stop you served (first stop if none yet), spawn the bus, face the current stop, GPS to it.
  2. **🚗 Resume: drive there yourself** — keep your vehicle, GPS to the current stop.
- **What cannot be restored reliably, and the alternative used:**
  - Vehicle and exact position on the road (BeamNG.Earth reloads tiles; the vehicle may be gone after a restart) → resume at a bus stop (above).
  - Door positions (no common door-state value) → doors count as closed after resuming; use "My doors are open" if needed.
  - Stop procedure mid-stop: saved after passengers changed ("boarded") → that stop counts as done, you continue to the next one (passengers are never exchanged twice); saved before opening ("stopped") → just stop there again. If the last stop was already boarded, resuming completes the trip.
  - Capacity on resume = the bus's capacity, but never fewer than the passengers on board.
  - Route generation / phone selections (city, tour start, filters) are not saved separately; the saved trip carries its own copy of the route, so it does not need them.
- Tested outside the game: City Bus autosave after 3 stops; Return to Normal Driving at a stop with doors open → brake released, no job, no warnings, save kept (stop = boarded); simulated restart (all modules reloaded from the files) → saved trip shown; resume spawn → teleport to that stop, it counts as done, passengers 16/70 kept, route continues; Return to Normal Driving again → resume drive → continues → completed → save deleted; End route → save deleted; Bus Tour and Bus Challenge save + resume (challenge passengers kept); broken file ignored; earlier door/start simulations unchanged. **Not tested in BeamNG** — checklist:
  1. Start a City Bus route, serve 2–3 stops, press **Return to Normal Driving**: phone closes, GPS gone, you can drive anywhere with no warnings.
  2. Open the phone: the Saved trip card shows the route, current stop, progress, passengers.
  3. **Resume: spawn bus at last stop** → you are at the last stop with the bus, GPS to the current stop, passengers as before.
  4. Quit BeamNG (or change map), start again, load BeamNG.Earth → the Saved trip card is still there → **Resume: drive there yourself**.
  5. Finish the route → card gone. Start another, press End route → card gone.

### v0.12.0 — two ways to start City Bus and Bus Tour
- The single Start button is replaced by two:
  1. **🚌 Spawn bus at first stop** — teleport to the route's first stop and spawn the bus (`settings.busModel`) there; the stop procedure starts right away.
  2. **🚗 Drive there yourself** — no teleport, no spawn: the job uses the vehicle you are in now (its own capacity / door controls; usually simulated on a car), the GPS points to the first stop, "Not in service" until you get there. Any distance (the straight-line distance is shown).
- `M.startCity(cityId, routeId, how)` / `M.startTour(how)`, `how` = `'spawn'` (default) | `'drive'`; `startPlan(..., how)` sets `job.teleport` / `job.ownVehicle`.
- **Removed (replaced by the choice):** "City Bus: start at bus terminal" (spawn is now always at the first stop; terminal data stays in cities.json) and the City Bus "start at the nearest stop when teleport is off" rule + `maxStartDistance`; the Bus Tour "within 5 km" check for driving there. "Teleport to start" now only applies to Bus Challenge (renamed on the phone).
- Tested outside the game: drive → no teleport/spawn, not in service, passengers at the first stop, continues; spawn → one teleport + one bus spawn at the first stop; same for Bus Tour; door procedure and challenge simulations unchanged. **Not tested in BeamNG** — checklist:
  1. Sit in any car near Bodø → City Bus → 🚗 Drive there yourself → you keep the car, GPS to the first stop, "Not in service (your own vehicle)"; stop there → open/close doors → route continues.
  2. City Bus → 🚌 Spawn bus at first stop → teleport + bus at the first stop, "Open doors" ready.
  3. Same two buttons on Bus Tour after Generate.

### Stage 9 rework — what changed (v0.11.0): doors-only boarding
- **Removed completely:** Lower bus / Raise bus buttons, steps, messages, step chips, kneel and ride-height detection in `busControls.lua`, the Lower/Raise rows in Settings › Bus controls, and `lower`/`raise` in the `vehicles.json` example. (Old `lower`/`raise` entries in a saved `busControls.json` are simply ignored.)
- **New procedure (City Bus, Bus Tour):** 1 stop in the stop zone, standing still → 2 **Open doors**: passengers get off and on at once (same `passengers.exchange`, capacity limits and counter as stage 8) → 3 **Close doors** → GPS to the next stop. Boarding is instant (no timers), so the doors can be closed right after opening.
- **Door state** is tracked by the mod (`job.doorsOpen`), shown on the phone ("Doors: OPEN / closed"). Open when already open / close when already closed is refused with a message, so a toggle control is never pressed twice.
- **Doors already open when the bus stops** at a stop → passengers change straight away, no need to open again. Doors opened away from a stop → nobody boards.
- **Doors opened with the bus's own key** (not the phone): BeamNG has no common door-state value to read, so the phone has "My doors are open / closed" to correct the state without pressing the control.
- **No departing with open doors:** moving with the doors open → "Close the passenger doors before departing." (once per departure attempt, counted, lowers the rating); the route does not continue until the doors are closed. Optional **parking brake while doors are open** (Settings, on by default): sends the vehicle's own `input.event('parkingbrake', 1/0, 2)` when the doors open/close, also released on finish / end job / setting off. Not tested in BeamNG; the driver can still release it with their own key.
- Bus Challenge unchanged (group boards at the start, leaves at the finish, no door procedure). Procedure off → stop served by stopping (unchanged).

### Stage 9 — what was built (v0.8.0): bus stop controls (superseded by the v0.11.0 rework above)
- **How the real bus is controlled (no invented IDs):** BeamNG vehicles define their own controls in `vehicles/<model>/input_actions*.json` (BeamNG docs: Vehicle-Specific Bindings / Actions). Each action has code (`onDown`, `onUp`, `onChange`) and a context (`ctx`, default `vlua` = the vehicle's Lua). The mod reads the current bus's actions and, when a phone button is pressed, runs that action's code **exactly like a key press** (onDown/onChange with VALUE=1, then onUp/onChange with VALUE=0), in the vehicle (`queueLuaCommand`) or game engine (`tlua`/`elua`).
- New `lua/ge/extensions/bodoBusTours/busControls.lua` (extension `bodoBusTours_busControls`). Which action does which step, in order of priority:
  1. **Your choice on the phone** (Settings › Bus controls › Change), saved to `settings/bodoBusTours/busControls.json`.
  2. **`gameplay/bodoBusTours/vehicles.json`** per bus model (empty by default — format and example inside).
  3. **Automatic detection** from action name/title/description: "door" (+ open / close / toggle), "kneel" (+ lower / raise / toggle), suspension "height" (+ lower / raise). Trunk, tailgate, hood, window, fuel, hatch, ramp are ignored. A toggle is used for both directions.
  4. **Nothing found → the step is simulated**; the procedure still works and the phone says "simulated".
- **Stop procedure (City Bus and Bus Tour; not Challenge):** 1 stop in the stop zone (standing still) → 2 **Open doors** → 3 **Lower bus** → 4 passengers off/on (happens when the bus is lowered) → 5 **Raise bus** → 6 **Close doors** → 7 GPS to the next stop.
  - Only the next button is active; any other press says what to do next. Each press needs the bus standing still in the stop zone.
  - **Cannot continue** until the procedure is finished: the next stop is not given, the stop is not counted. Driving off after opening the doors → warning "Doors are open!", counted, lowers the rating; you must return and finish. Driving off before opening → the stop resets (you passed it).
  - The first stop of a route works the same way (passengers board there). The last stop: passengers leave, then close doors → route complete.
  - Setting "Door procedure at stops" (on by default); off = old behaviour (stop = served).
- Phone: step chips (1 Stop · 2 Doors · 3 Lower · 4 Passengers · 5 Raise · 6 Close), the four buttons, "Do not drive" warning; Settings › Bus controls: bus model, number of controls found, what each step uses (automatic / bus file / your choice / simulated), **Test** and **Change** per step, **Reset to automatic**. Summary shows "Drove off with doors open".
- **No timers.**

### Planned structure
```
lua/ge/extensions/bodoBusTours.lua        -- entry point: hooks, UI state, calls modules (keeps current name)
lua/ge/extensions/bodoBusTours/
  tripState.lua      -- shared trip state (DONE, stage 2)
  distance.lua       -- distance categories + selection (DONE, stage 4)
  cityRoutes.lua     -- cities, lines, stop plans by distance (DONE, stage 5)
  tourRoutes.lua     -- tour road network, direction/destination planning (DONE, stage 6)
  challengeRoutes.lua -- predefined challenge roads, distance matching (DONE, stage 7)
  busControls.lua    -- bus's own door actions, detection, per-bus config (DONE, stage 9; doors only since v0.11.0)
  earth.lua          -- BeamNG.Earth API wrapper (moved from existing code)
  routes.lua         -- loading route data, building stop lists
  stops.lua          -- stop detection + markers
  passengers.lua     -- capacity per bus, boarding/leaving rules (DONE, stage 8)
  tripScore.lua      -- trip score / rating label, fuel figure, bonus money (DONE, v0.15.0)
  scenicTours.lua    -- Scenic Tour routes over the tour network (DONE, v0.15.0; data: scenic_nordland.json)
  achievements.lua   -- 8 achievements, one-time rewards (DONE, v0.15.0; settings/bodoBusTours/achievements.json)
  savedTrip.lua      -- saved trip: save / load / check / delete, phone summary (DONE, stage 10; settings + stats stay in the main file)
gameplay/bodoBusTours/
  routes_bodo.json   -- existing
  cities.json        -- City Bus areas (DONE, stage 5)
  tours_nordland.json -- Bus Tour road network (DONE, stage 6)
  challenges.json    -- Bus Challenge roads (DONE, stage 7)
  vehicles.json      -- door mapping per bus (DONE, stage 9); capacity (DONE, stage 8)
ui/modules/apps/BodoBusPhone/              -- existing phone, extended
```

## 4. Completed features
- Everything listed under "Systems that already work (v0.1)".
- Stage 2: shared trip state (mode, route, start, destination, current stop, passengers, capacity, progress, active state).
- Stage 3: phone main menu with the three modes, mode screens, close/reopen phone.
- Stage 4: distance selection for City Bus and Bus Tour.
- Stage 5: City Bus mode (city/area, line, distance, route preview, distance-based stop plans, no timers).
- Stage 6: Bus Tour mode (start town, direction or destination, distance, generated road route, alternatives, completion screen, new tour / normal driving).
- Stage 8: passenger system (capacity per bus, counter X / Y, boarded / left / seats free, all three modes).
- Stage 9: bus stop phone controls (open / close passenger doors, no departing with open doors, real vehicle actions, per-bus configuration).
- Stage 7: Bus Challenge mode (12 predefined difficult roads in Nordland and worldwide, distance matching, checkpoints, completion screen with distance driven, another challenge / continue playing).

## 5. Remaining features
- Mode menu, distance selection, City Bus by distance, Bus Tour, Bus Challenge, per-bus capacity and X / Y display, button stop procedure with real doors, trip save/resume, Return to Normal Driving.

---

## 6. Important implementation decisions
- **Platform:** BeamNG.Earth through its public modding API only. Map size is not a limit, since Earth streams the real world.
- **Roads:** navigation uses BeamNG.Earth's GPS (`gpsSet`), which follows real roads. Stops are real NSR/OSM positions.
- **No timers:** progress only by position, speed and button presses.
- **Vehicle controls:** per-bus config; nothing hard-coded to one bus.
- **Saving:** JSON in `settings/bodoBusTours/` (already used).
- **Keep names:** extension `bodoBusTours`, UI hook `BodoBusState`, app `BodoBusPhone`, so existing installs keep working.
- **One trip state:** `tripState` is the single place for trip data. In stage 2 the old `job` table still runs the gameplay and is mirrored into `tripState`; later stages move logic onto `tripState` piece by piece instead of keeping two systems.
- **Stops:** stop 1 of a trip = starting location, last stop = destination.
- **City Bus routes are data, not generated:** only real stops from the data files are used; BeamNG.Earth's GPS drives between them on real roads. Longer distances repeat the line in both directions.
- **Bus Tour uses a verified road network**, not live routing: the game has no routing API we can rely on, so stops and road km were checked once with OSRM (OpenStreetMap) and stored in JSON. The GPS drives the real road between stops. More regions = more nodes/edges in the JSON (same OSRM check).
- **No timers in gameplay:** stops are served by standing still in the zone (until the door procedure, stage 9).
- **Distance boundaries:** a km value belongs to exactly one category (30 = Short, 31 = Medium, 100 = Medium, 101 = Long).
- **Versions:** each stage bumps the version (stage 4 = 0.4.0). Downloads are named `bodo_bus_tours_vX.Y.Z.zip`. Only one version may be in the mods folder.
- **Closing the phone** only hides it; a running job keeps going. Pausing a trip (Return to Normal Driving with the trip kept) comes with saving in stage 10. Until then, "End job" stops a job.

## 7. Known limitations / open questions
- **BusQuest helper is optional and must be started by the player** in BeamNG.Earth's Add-ons (or set to start with it). Without it: bundled towns (30 000+ people) for search and regional tours, Earth `places()` (3 km) for sightseeing, local routes for City Bus.
- **OpenStreetMap coverage varies:** bus lines need `route=bus` relations with ordered stops; many places have none or incomplete ones (the phone says when none are mapped). Stop order is taken as mapped.
- **Route distance:** the Earth API (as used now) gives GPS but no road-distance query. Distances are estimated from straight-line stop distance × 1.35, so the real driven km can differ (the summary shows both). Real road distance needs either an API function (check Earth's API docs) or an OSM road-graph step in the PC tool.
- **Tour network covers Nordland south of Bognes and Trøndelag to Trondheim.** Longest one-way tour from Bodø: Trondheim, 726 km; longer distances become return trips. North of Bognes the E6 needs a ferry, so the network stops there. West of Bodø is sea (only Rv17 south-west).
- **Capacity is not read from the bus:** no documented seat-count value in BeamNG; set it on the phone or in vehicles.json (default 70 for every bus). Passenger numbers are random within the rules above (no timetable / demand data).
- **Real-world challenges need BeamNG.Earth** to load those countries (India, China, Bolivia …): not tested; Earth's road data there may differ from OSM/OSRM.
- **Measured shape is a lower bound** (simplified outline; long routes are simplified more, e.g. Halsema shows 0 reversals over 137 km). Sourced facts carry most of the score for long roads.
- **No elevation profiles:** gradients and altitudes are shown only where a source states them.
- **Short roads repeat for long distances** (e.g. Lysevegen there and back ×4 for 60 km).
- **Challenge difficulty is data, not detection:** tags come from sources and OSRM shape measurements. Elevation profiles could not be measured (terrain APIs blocked/rate-limited from the development environment); climb figures in descriptions come from the cited sources.
- **Challenge roads are seasonal in reality** (Stelvio, Lysevegen, Transfăgărășan, Trollstigen close in winter); BeamNG.Earth has no closures, so they are always available in the game.
- **Worldwide teleport** (Italy, Spain, Romania, southern Norway) relies on BeamNG.Earth being able to load those areas; not tested.
- **Long challenge distances** repeat one road there and back (e.g. 1000 km = Sa Calobra ×21); routes are not chained together.
- **Challenge starts** are road points / bus stops at the bottom of each climb (Åndalsnes stasjon, Fauske rutebilstasjon, Mo i Rana stasjon, Lysebotn kai are terminals/stations/quays); start areas are not verified for room in-game.
- **Parking fallback not filled yet:** OpenStreetMap parking data (Overpass) could not be reached from the development environment, so Glomfjord and Sulitjelma start at their main bus stop. Can be added with an Overpass step in `fetch_osm_routes.py` run on the PC (`amenity=parking`, public, surface).
- **Start points are register coordinates snapped to the nearest road** (within 31 m); a station forecourt or quay should have room for a bus, but this is not verified in-game.
- **Tour stops are town points on the road**, not register bus stops (40 m zone). Short tours (< 30 km) have few or no stops in between; City Bus suits short trips better.
- **Tour "Km left"** adds road km of the remaining sections; only the part to the next stop is an estimate.
- **Bundled city data only for Salten (Bodø, 3 lines);** elsewhere on BeamNG.Earth real lines come from OpenStreetMap through the helper. Long City Bus distances (up to 1000 km) repeat these lines many times (1000 km ≈ 1500 stops).
- **Stop positions** are register coordinates: usually at the platform, but a stop on the other side of the road or in a bus bay may need a short manoeuvre. The 30 m zone allows for this.
- **Third-party `dxgi.dll`** (ReShade or similar) in the user's `Bin64` folder: BeamNG warns it causes graphics crashes (seen in the log, 0xC0000409 crash during Earth loading — not caused by the mod).
- **Bus Tour data:** needs intercity stops (e.g. Bodø–Fauske–Mosjøen) fetched with `fetch_osm_routes.py` or a new tool option.
- **Direction (N/S/E/W):** only directions with defined routes/cities.
- **Challenge difficulty:** automatic detection is unreliable without road geometry → predefined challenge routes.
- **Doors — what is not known:** the exact action names of the stock Wentward DT40L (`citybus`) are not documented publicly and were not available here, so nothing is hard-coded; automatic detection needs the bus's action titles to mention door. The mod cannot read whether the doors are actually open (no common door-state value), so it tracks its own state — use "My doors are open / closed" if you used the bus's key. If detection picks the wrong action or none, set it on the phone (Change / Test) or in `vehicles.json`.
- **The mod cannot see whether a door physically opened** (no documented door-state value): the procedure follows the button presses. If an action is a toggle and the doors were already open, a press closes them; close/open them with the normal key to resync.
- **Driving cannot be physically blocked** (no documented brake-lock API used): the mod blocks progress instead (no next stop, stop not counted, warning, rating).
- **Teleport over long distances:** Earth load time; timeout is 60 s.

## 8. Testing status
- v0.1 features: tested by the user before this plan.
- Stage 2: Lua syntax checked and `tripState.selfTest()` passed outside the game (Lua 5.3). **Not yet tested in BeamNG** — checklist:
  1. Game loads with no `bodoBusTours` errors in the log.
  2. Console: `bodoBusTours_tripState.selfTest()` → "all passed".
  3. Start a job, console: `bodoBusTours_tripState.debugPrint()` → City Bus, line, start → destination, status changes preparing → atStop → driving.
  4. Serve a stop → current stop advances, served count and passengers update.
  5. End job → `debugPrint()` says "no trip". Finished job → status finished, active=false.
  6. Old phone behaviour unchanged.
- Stage 3: app.js parses and the menu navigation logic was run in Node. **Not yet tested in BeamNG** — checklist:
  1. Phone opens on the main menu with City Bus / Bus Tour / Bus Challenge.
  2. Each opens its own screen; ‹ and Back return to the menu; tapping Jobs again returns to the menu.
  3. City Bus → pick a line → Start job works as before.
  4. Bus Tour / Challenge show "Not available yet", Start is greyed out.
  5. ✕ (menu, job screen, career, settings) shrinks the phone to the 🚌 button; tap it to reopen. During a job the button shows line + next stop and the job keeps running.
  6. Restart the game: the phone stays closed/open as you left it.
- Stage 4: `distance.selfTest()` and `tripState.selfTest()` passed outside the game (Lua 5.3); phone selector logic run in Node. **Not yet tested in BeamNG** — checklist:
  1. Console: `bodoBusTours_distance.selfTest()` → "all passed".
  2. City Bus screen shows the selector (Short 10 km first time). Bus Tour shows its own (Medium 60 km).
  3. ▲/▼ change by 1 km; ▲ greys out at 30 in Short, ▼ at 1.
  4. Switch Short 30 → Medium: becomes 31. Medium 100 → Short: becomes 30.
  5. Type 45 in Short + Enter: error "Short allows 1–30 km", value stays. Type `abc`: error. Type 20: accepted.
  6. Console: `dump(bodoBusTours_distance.get('city'))` matches the phone.
  7. Restart the game: selections are kept.
  8. Typing in the box must not drive the bus (keyboard focus goes to the phone).
- Stage 5 (v0.5.0): all Lua files parse; whole extension run outside the game with fake BeamNG/Earth functions: route preview, start, spawn, 28 stops served one by one, finish, trip state finished; 1000 km route (1533 stops, phone window of 7); End route; far-away start blocked. Phone logic run in Node. **Not yet tested in BeamNG** — checklist:
  1. Log: "Bodø: 6 lines", no `setExtensionUnloadMode` warnings for bodoBusTours.
  2. City Bus screen: Bodø chip selected; 6 lines + Random; tapping a line shows its description.
  3. Choose line 3, Short 20 km → preview shows start Vollen sykehjem, destination, ~28 stops, ≈ 20 km.
  4. Start route → teleport to the first stop, bus spawns facing the next stop, GPS line to the next stop.
  5. Drive to the stop, stop inside the marker → served immediately (message with off/on), GPS jumps to the next stop. No waiting anywhere.
  6. At the end of the line the headsign on the phone changes to the other direction and the route continues.
  7. Last stop → summary (stops, passengers, driven km, planned km, driving time). Career stats updated.
  8. End job during a route → "Route ended", trip cleared.
  9. Medium/Long distance: preview shows many stops; phone stop list shows a short window with "stops left".
  10. Settings → Teleport off, stand far from Bodø → Start shows "You are … km from line …".
- Stage 6 (v0.6.0): all Lua files parse; tour planner checked on the real network (12 cases: destination fits/too short/too long, each direction, no-road direction, return trips, category preference); whole extension run with fake BeamNG/Earth functions: Bodø → Mosjøen tour, 10 stops served, completion, "new tour from Mosjøen", far-start block; City Bus simulation re-run unchanged. Phone logic run in Node. **Not yet tested in BeamNG** — checklist:
  1. Log: "tour network: 31 stops".
  2. Bus Tour: towns list, Bodø selected; Direction: N/E/S/W show "up to … km" (all four available from Bodø: W = Ørnes via Rv17).
  3. Destination → Mosjøen (327 km), distance Long 327 → Generate → Bodø → Mosjøen, 10 stops, 327 km, stop names listed.
  4. Change distance to Medium 60 → Generate → note + alternative "Shorter: Bodø → Fauske (54 km…)". Tap it → plan changes.
  5. Start from Sulitjelma, Direction East → explanation + "Go North/South/West".
  6. Direction South, Long 1000 → return trip Bodø → Namsskogan → Bodø (899 km) + "One way: Bodø → Trondheim".
  7. Start tour → teleport to Bodø, bus faces Løding, GPS route on Rv80; stop in each 40 m zone; header shows "T Mosjøen".
  8. At Mosjøen → "Tour complete — Welcome to Mosjøen" → New tour from Mosjøen (start town = Mosjøen) / Return to normal driving (phone closes).
  9. End tour mid-way → "Tour ended", Plan another tour.
- v0.6.1: tour planner tests re-run (Bodø → Mosjøen now 329.2 km terminal to station); simulations: City Bus starts at Bodø sentrumsterminal → not in service to Vollen sykehjem → route served → summary; setting off → starts at first stop; tour Fauske rutebilstasjon → Bognes ferjekai served. **Not yet tested in BeamNG** — checklist:
  1. City Bus line 3 → bus appears at Bodø sentrumsterminal (Sjøgata), phone says "Not in service", GPS to Vollen sykehjem; passengers board there.
  2. Settings → "City Bus: start at bus terminal" off → starts at the first stop.
  3. Bus Tour from Fauske → "Bus starts at Fauske rutebilstasjon (bus terminal)"; tour to Bognes ends at Bognes ferjekai.
  4. Check each start spot has room for the bus (not inside a building); report any that don't.
- Stage 7 (v0.7.0): all Lua files parse; generator checked for 11 distance/filter cases (random variety, partial roads, there-and-back, Long via laps, out-of-range note); simulated Stelvio run: teleport, checkpoints passed while driving, finish only after stopping, completion with distance driven, career count, "another challenge" picks a different road, End challenge. City Bus and Bus Tour simulations re-run unchanged. Phone logic run in Node. **Not yet tested in BeamNG** — checklist:
  1. Log: "12 challenge routes".
  2. Bus Challenge → Short 25 → Generate: a route with start, destination, km, difficulty dots, tags, description. Press Generate/Another a few times: different roads.
  3. "Near Bodø" filter → only Nordland roads in results and list. Tap a road in the list → that road.
  4. Start a Nordland challenge (e.g. Glomfjord – Ørnes): teleport, GPS to first checkpoint, drive through (no stop needed), finish requires a stop.
  5. Completion screen: distance driven, Generate another challenge (new road shown), Continue playing (main menu, phone open), Return to normal driving.
  6. Try one world road (Trollstigen or Stelvio): does BeamNG.Earth load it within 2 minutes? Is the start on the road?
  7. Medium 100 / Long 300: there-and-back routes with a note.
- Stage 9 (v0.8.0, superseded by v0.11.0 — kept as history): all Lua parses; simulated with a made-up test action file (test data only): detection (doors toggle, kneel via onChange, unrelated action ignored), wrong order refused, action code sent to the vehicle, passengers only after lowering, driving off with doors open → warning + stays at the stop, passing without stopping / leaving before opening → not counted, full route completed, procedure off → old behaviour, Change/Reset/Test, challenges unaffected. Phone logic run in Node. **Not yet tested in BeamNG** — checklist:
  1. Get in the city bus → Settings › Bus controls: model `citybus`, number of controls found, what Open/Lower/Raise/Close use. Press **Test** on each and watch the doors / suspension. Write down any that are wrong or simulated.
  2. Fix wrong ones with **Change** (+ Test) until each step moves the right part. (Tell me the action names so they can go into `vehicles.json` for everyone.)
  3. City Bus route: at the first stop the phone shows the procedure; only "Open doors" is active.
  4. Press in order: doors open → bus kneels → "x off · y on" → bus rises → doors close → GPS to the next stop.
  5. Press out of order → "Next step: …". Drive off with doors open → "Doors are open!" and no next stop.
  6. Settings › "Door procedure at stops" off → stops served by stopping (old behaviour).
  7. Bus Tour uses the procedure; Bus Challenge does not.
- v0.9.0 (real-world challenges): all Lua parses; outside the game (Lua 5.3 with fake game/Earth functions): scores and rejection for all 23 roads; 8 generations at Short 20 → 5 different roads; 300 generations → 10 roads, harder ones more often; Short 5 / Medium 60 / Medium 100 / Long 166 / Long 500 and each challenge type generate correctly; no generated road is > 60 % straight or < 4.0; other map (west_coast_usa) → explanation, list shows "Needs BeamNG.Earth"; Trollstigen picked → started → checkpoints → finish → completion (country, difficulty, start → destination, planned and driven km) → Another challenge gives a different road. Stop-procedure simulation re-run unchanged. **Not tested in BeamNG** (routes not driven in-game) — checklist:
  1. Bus Challenge shows type chips, distance, Generate; details show country, difficulty, type, distance, start, destination, why it is hard.
  2. Generate 5+ times: different roads, none of the Nordland roads.
  3. Start Kotor or Lysevegen: does BeamNG.Earth load it (up to 2 min)? Is the bus on the road? Does the GPS follow the hairpins?
  4. Drive to the finish, stop → completion screen with distance driven → Generate another challenge / Continue playing.
  5. Load another map (e.g. West Coast USA): challenge screen says the real roads need BeamNG.Earth.
- Stage 8 (v0.10.0): all Lua parses; 30,000 random stop exchanges (all modes, random capacity/load) → 0 rule violations (never negative, never above capacity, last stop empties, first stop nobody leaves); simulated City Bus with capacity 5 → counter stops at 5/5, boarded = left = 21; capacity cannot go below passengers on board; Bus Tour Bodø → Mosjøen (passengers build up, all leave at the end); challenge (40 board at start, 40 leave at finish). **Not tested in BeamNG** — checklist:
  1. Settings › Passenger capacity shows the bus model and 70 (default); +/−5 changes it; Reset → 70.
  2. City Bus route: card "Passengers: 0 / 70". At the first stop (open doors) passengers board; the card shows "x off · y on", seats free, boarded / left.
  3. Set capacity low (e.g. 10): the count never goes above 10, seats free reaches 0.
  4. Last stop: everyone leaves (0 / 70); summary shows boarded = left.
  5. Bus Tour: more passengers at towns than small stops. Bus Challenge: a group boards at the start, leaves at the finish.
- New stages: each gets an in-game checklist before it is marked done.
- Stage 9 rework (v0.11.0): all Lua parses; simulated: arrive → open → passengers board (9/70) → open again refused → drive with doors open → "Close the passenger doors before departing." once, counted, route stays at the stop → close while moving refused → close → next stop; door control and parking brake on/off sent to the vehicle; doors opened "with the key" away from a stop → nobody boards, then arriving → passengers change without opening again; driving past without opening → not counted; full route boarded = left; procedure off and Bus Challenge unchanged. **Not tested in BeamNG** — checklist:
  1. Settings › Bus controls: only Open doors / Close doors. Press **Test** on each, watch the doors.
  2. City Bus: stop in the marker → only "Open doors" active → doors open, "x off · y on", counter updates, parking brake on.
  3. Try to drive away → "Close the passenger doors before departing.", no next stop.
  4. Close doors → brake released, GPS to the next stop, drive normally.
  5. Open the doors with the bus's own key before a stop → press "My doors are open" → stop at the stop → passengers change without pressing Open.
  6. Settings › "Parking brake while doors are open" off → no brake, warning still shown.
