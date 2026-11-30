<p align="center">
  <img src="mod/ui/modules/apps/BusQuestPhone/busquest_banner.jpg" alt="BusQuest: real roads, real routes, your bus career" width="100%">
</p>

<h1 align="center">BusQuest: Tours, Routes & Challenges</h1>

<p align="center">
  A bus career for <b>BeamNG.drive</b> — real bus lines, real stops and real roads, anywhere in the world on <b>BeamNG.Earth</b>.<br>
  Created by <b>Shadow</b> · Current version <b>1.10.6</b> · <b>Early beta</b><br>
  <i>Made with help of AI</i>
</p>

---

BusQuest turns BeamNG.drive into a bus-driving career built around **driving well**, not earning money. You level up, earn a rank and build a passenger reputation by driving smoothly, safely and on time. Everything is controlled from the in-game **BusQuest Phone**.

> **Beta:** BusQuest is in early beta. Expect bugs and rough edges. Bug reports, feedback and ideas are very welcome. Please open an [issue](../../issues).

## Features

- **City Bus**: drive the **real bus lines** of the city you're in, with their real stops, line numbers and colours (from OpenStreetMap; in Norway also from Entur, the national timetable data). Where no lines exist, BusQuest builds a **local route** on the real roads around you, stopping at real bus stops when they are mapped.
- **Bus Tour**:
  - **Regional tours** between real towns around you.
  - **Sightseeing tours** past real sights.
  - A built-in long-distance network in Norway.
- **Scenic**: scenic routes made from the real viewpoints, castles, waterfalls and towns around you, anywhere on BeamNG.Earth.
- **Bus Challenge**: 12 famous difficult roads, for example Lysevegen, Trollstigen, Stelvio, Sa Calobra and the Kotor serpentine. There's no time limit; you just have to get through.
- **Stop procedure**: stop in the marker, open the doors, passengers get off and on with a boarding countdown, then close the doors and drive on.
- **Destination sign**: the bus's own sign shows the line number and name (for example "403B Simcoe") while you drive a job.
- **Your bus, your look**: the next bus keeps the paint, plates and parts you gave the last one.
- **Stops on your side**: stops mapped across the road are moved to the side you drive on.
- **Visible passengers**: on BeamNG 0.40+, passengers sit in the seats and add their real weight.
- **Driver career**:
  - **Levels**: Driver Levels 1–50.
  - **Ranks**: from Trainee to Legendary.
  - **Reputation**: Passenger Reputation from 0 to 1000.
  - **Skill rating**: each job is rated on smoothness, punctuality, service, route discipline and safety.
  - **Collision penalties** and **anti-exploit rules**.
- **No money grind**: there's no garage and no cash economy.
- **Worldwide**: search any town or city and travel there. **Your career stays the same** wherever you go.
- **Works on other maps too**: local routes on any map's roads.
- **Realistic tickets (optional)**: passengers ask for a stop, you issue or reject each ticket in the **BusQuest Ticket Machine** app, one passenger at a time, and they get off at their stop. The default passenger system stays the default.
- **BusQuest Messages**: BusQuest's messages as styled cards in their own app, colour-coded for stops, route, warnings and good news.
- **Optional extras** (separate mods, not included):
  - The **Marcopolo Paradiso G8 1800 DD** tour bus.
  - **WayLine** destination signs and stop announcements.

BusQuest only builds routes on roads that exist in the loaded map. It never invents roads, stops or lines.

## Requirements

| | |
|---|---|
| **BeamNG.drive** | 0.40 recommended (the seat system for visible passengers needs 0.40+) |
| **BeamNG.Earth** | 1.8 or newer, for real-world places (City Bus real lines, tours, scenic, challenges) |
| **BusQuest helper** | Optional, recommended. Included in the download (`helper/`). BeamNG.Earth runs it with its own Python; nothing else to install. |

## Installation

1. Download **[BusQuest_release_v1.10.6.zip](download/BusQuest_release_v1.10.6.zip)** (click it, then the download button) and unzip it. It contains the mod zip, the BusQuest helper and the guides.
2. Put `BusQuest_Tours_Routes_Challenges_v1.10.6.zip` **as it is** (don't unzip it) into your BeamNG mods folder:
   `%LOCALAPPDATA%\BeamNG\BeamNG.drive\current\mods\`
3. Start BeamNG.drive and add the **BusQuest Phone** app from the UI Apps menu.
4. **Recommended:** set up the BusQuest helper so you get real bus lines and the worldwide search. See below.

The full step-by-step guide is in **[docs/INSTALL.md](docs/INSTALL.md)**.

### The BusQuest helper

The game itself can't go online, so BusQuest comes with a small companion program, `helper/busquest_helper.py`, that BeamNG.Earth runs from its **Add-ons** page.
- **What it fetches:** real data for BusQuest, such as every town and village for the search, real bus lines in any city, real bus stops, towns for regional tours and sights for scenic tours.
- **Sources:** OpenStreetMap (Photon and the Overpass API), and Entur for Norwegian lines.
- **Where it runs:** only on your own PC (`127.0.0.1`).

Without the helper, BusQuest still works. It uses its built-in list of about 5,000 towns and cities and the game's own data.

### Optional mods (not included)

- **Marcopolo Paradiso G8 1800 DD**: a community tour bus. Install it from its own mod page, then pick it on the phone under *Bus Tour › Tour bus*.
- **[WayLine](https://www.beamng.com/resources/bus-display-controller-2-wayline.39500/)** by Sanedish: destination signs, cabin screens and stop announcements. BusQuest sends it the line, destination and stops, so you get "next stop" announcements. Add the WayLine app for voice.

## How to play

Open the **BusQuest Phone**, pick a mode under *Jobs*, choose a line or route, and either **spawn the bus at the first stop** or **drive there yourself**. At every stop: stop in the marker → open the doors → wait for boarding → close the doors → drive on. Drive smoothly and carefully: harsh braking, hard acceleration, sharp turns and crashes upset passengers and cost reputation.

The complete player guide is in **[docs/GUIDE.md](docs/GUIDE.md)**. It covers modes, the stop procedure, career, settings and data sources.

## Repository layout

```
download/            the ready-to-install download (mod zip + helper + guides)
mod/                 the BeamNG mod (zip the contents of this folder to install from source)
  lua/ge/extensions/ game logic (busQuest.lua + busQuest/* modules)
  scripts/busQuest/  mod loader
  ui/modules/apps/   the BusQuest Phone app
  gameplay/busQuest/ route data, world town list, vehicles
helper/              the BusQuest helper (Python, standard library only; run by BeamNG.Earth)
docs/
  GUIDE.md           player guide (README.md inside the release download)
CHANGELOG.md         changes per version
  INSTALL.md         installation guide
  PROJECT_PLAN.md    development log: every version, what changed and how it was tested
```

To build the mod zip from source, zip the **contents** of `mod/` (so `lua/`, `scripts/`, `ui/` and `gameplay/` are at the top level of the zip).

## Status and testing

BusQuest is an early beta. Each version is checked with scripted simulations of the game logic (see `docs/PROJECT_PLAN.md`), but in-game testing is done by players. If something doesn't work in your game, please report it with your BeamNG version, the map, where you were and what happened.

## Credits and data

- **BusQuest**: created by **Shadow**. Made with help of AI: the code was written with **Claude** (Anthropic's AI).
- **Map and place data**: © [OpenStreetMap](https://www.openstreetmap.org/copyright) contributors (ODbL), via [Photon](https://photon.komoot.io) by komoot and the [Overpass API](https://overpass-api.de).
- **Norwegian bus lines**: [Entur](https://developer.entur.org) (NLOD licence).
- **World town list**: [Natural Earth](https://www.naturalearthdata.com) (public domain).
- **[BeamNG.Earth](https://www.beamng.com)** for the real-world maps and its add-on API.
- **WayLine** by Sanedish, and the Marcopolo tour bus by its creators. Both are separate mods and not part of BusQuest.

## Licence

No licence has been chosen for the BusQuest mod yet. Please ask the author before redistributing the mod or reusing its code. The helper's BeamNG.Earth add-on entry (`helper/local.json.example`) lists the MIT licence.
