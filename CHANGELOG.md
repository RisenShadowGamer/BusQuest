# Changelog

All notable changes to BusQuest. The full development history, with how each version was tested, is in `docs/PROJECT_PLAN.md`.

## [1.10.9] - 2026-11-30
### Fixed
- The bus could spawn inside the bus stop shelter. Just after the teleport BeamNG's road map is often still loading, so no road was found and the bus stayed at the stop's own point, which is now the shelter (helper 1.0.5). BusQuest now waits up to about 3 seconds for the road, then places the bus in your driving lane (right side, or left where traffic drives on the left) instead of on the centre line, facing along the road towards the next stop.

## [1.10.8] - 2026-11-30
### Added
- Turn-around heads-up. When the next stop is behind you as you drive off, BusQuest says so ("Heads-up: the next stop, ..., is behind you. Turn around when it is safe."). At the end of the line, when a longer trip goes on in the other direction, it tells you before you leave the last stop's direction. Suggested by RallyCanada9WRX.

## [1.10.7] - 2026-11-30 (BusQuest helper 1.0.5)
### Fixed
- The green stop zone could be 15–30 m (50–100 ft) away from the bus shelter. In OpenStreetMap a stop often has two points: the stop position on the road and the platform where the sign and shelter stand. The helper kept the road point; helper 1.0.5 uses the platform, so the zone is at the shelter and on the side of the road it stands on. Update the helper (replace busquest_helper.py and restart it in BeamNG.Earth's Add-ons); the phone reminds you. Reported by RallyCanada9WRX.

## [1.10.6] - 2026-11-30
Reported by RallyCanada9WRX and Comet.
### Fixed
- Lines that list the stops of both directions (for example "Simcoe NB" and "Centre SB" in Oshawa) took you down side streets to the other direction's stops and back. When stop names carry a direction (NB/SB/EB/WB, Northbound/Southbound/...), stops going against the line's direction are now left out. Lines without these words are unchanged.
- The screen inside the bus showed "busQuest_stop_1" instead of the stop names.
- Buses with WayLine: BusQuest's stops and WayLine's stops got out of step after the first stop, and the sign switched to "Route ..." instead of the destination. On WayLine buses, WayLine now runs the sign and screens on its own again (as before 1.10.3).
- A line called just "Route 51B" (or "Bus", "Line", "Linje" + number) shows its destination on the sign instead of the word "Route".
### Added
- BusQuest Phone shows "Next: stop 3 of 40" and numbers the stops in the list.

## [1.10.5] - 2026-11-29
### Fixed
- The "next stop" screen inside the bus said "End of line" during a route. BusQuest now gives the bus the stops still to come, and updates it at every stop, so the screen shows your next stop. Reported by RallyCanada9WRX.

## [1.10.4] - 2026-11-29
Reported and suggested by RallyCanada9WRX.
### Fixed
- The destination sign went back to "Not in service" when you changed the bus's configuration, paint or plates during a route. BusQuest now sends the line again after the bus reloads (WayLine gets its route again too).
- Stops on the other side of the road. Some lines are mapped with the stops of both directions, or with the stop in the middle of the road. When you get near a stop, BusQuest now checks it against the road and moves it to your side for the way you are driving (left side in countries that drive on the left). One-way roads are left as mapped. Can be switched off in Settings.
### Added
- The next bus keeps your look: when a job ends, the bus's paint, plates and parts are saved, and the next bus of the same kind is spawned with them. Switch it off, or forget the saved look, in BusQuest Phone › Settings.

## [1.10.3] - 2026-11-29
### Added
- The bus's own destination sign shows the line during City Bus jobs and tours: the line number and a short name, for example "403B Simcoe", instead of "NOT IN SERVICE". Long line names ("Oshawa Centre => Durham College") show the destination instead. When the job ends the sign goes back to "Not in service". It can be switched off in BusQuest Phone › Settings. Suggested by RallyCanada9WRX.

## [1.10.2] - 2026-11-29
### Fixed
- City Bus in big networks showed the wrong lines: the phone keeps up to 24 nearby lines and took the first 24 by line number, so in Oshawa it showed Durham's regional and night lines and left out the town's own lines. It now keeps the lines that come closest to you and lists them by number (2, 10, 401, 900, 900B, N1).

## [1.10.1] - 2026-11-29
### Fixed
- Local bus lines missing in cities whose routes are mapped the older way in OpenStreetMap (stops listed without a role), for example Durham Region Transit in Oshawa, Ontario. Only intercity lines (such as GO Transit to Toronto) showed up there. Needs BusQuest helper 1.0.4 (included); areas already loaded are read again.
### Added
- The phone tells you when your BusQuest helper is older than 1.0.4.

## [1.10.0] - 2026-11-29

Checked with automated simulations; early test builds have been run in game by the author. Please report anything odd as a GitHub issue.

### Added
- Optional realistic passenger ticketing mode (BusQuest Phone › Settings › Passenger system › Realistic tickets).
- Dedicated in-game BusQuest Ticket Machine UI App.
- Individual passenger destinations based on the active route's stops.
- Passenger ticket requests and validation (issue, reject, choose another stop ahead).
- Sequential passenger boarding in ticketed mode (one passenger at a time).
- Individual destination-based passenger drop-off.
- Persistent ticketing mode setting.
- BusQuest Messages UI App: BusQuest's messages as styled cards (colour and icon per kind: stop, route, note, info, good). Without the app, BeamNG's normal messages are used.

### Improved
- During a BusQuest job, BeamNG.Earth's GPS "Arrived: <stop>" message also shows in the BusQuest Messages app instead of a grey box (only with the app on screen; outside jobs nothing changes).
- Each BusQuest message is shown once (it appeared twice: BeamNG's message and BeamNG.Earth's notification).
- Passenger queue processing.
- Passenger destination tracking.
- Ticketed trip save/resume compatibility.

### Compatibility
- Existing classic passenger system remains the default.
- Existing career progression and scoring preserved (ticket fares don't affect XP, reputation or ratings).
- Existing WayLine integration preserved.
- Existing saved trips remain compatible.

## [1.9.10] - 2026-11-29
### Changed
- New BusQuest picture in the phone and the UI Apps list.

## [1.9.9] - 2026-11-29
### Added
- Optional WayLine integration: line, destination and stops on WayLine's signs, next-stop announcements.

## [1.9.8] - 2026-11-22
### Changed
- More tolerant harsh braking and sudden acceleration checks.

## [1.9.7] - 2026-11-22
### Changed
- Much more tolerant sharp-turn check (never below 20 km/h).

## [1.9.6] - 2026-11-22
### Added
- Real bus lines in Norway from Entur where OpenStreetMap has none (helper 1.0.3).
### Fixed
- The bus spawns on the road, not in the bus-stop shelter; spawn contact no longer costs reputation.
- No false harsh braking / sharp turn after BeamNG.Earth loading pauses.
