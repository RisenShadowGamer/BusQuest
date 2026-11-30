# Installing BusQuest: Tours, Routes & Challenges v1.10.9 (by Shadow)

1. **Install BeamNG.Earth** (version 1.8 or newer) if you haven't already.
2. **Remove older versions.** Delete every older `BusQuest_*.zip` from your BeamNG `mods` folder. Two versions at the same time will conflict.
3. **Copy the mod.** Put `BusQuest_Tours_Routes_Challenges_v1.10.9.zip` into your BeamNG user folder's `mods` folder (the same folder BeamNG.Earth's zip is in). **Don't unzip it.** You can open the user folder from the BeamNG launcher ("Manage User Folder" / "Open User Folder").
4. **Start the game** and load **Freeroam → BeamNG.Earth**.
5. **Add the phone:** press **Esc → UI Apps** (or **Ctrl+E**), search for **BusQuest Phone**, and drag it onto the screen.
6. **Welcome menu:** on your first start the BusQuest welcome menu opens. Type any town or city in the world (e.g. *Bergen*) or choose your current location, then press **Start Career**. (Optional: start the BusQuest helper first, see below, for every town and village and real bus lines.)
7. **First drive:** Bus Jobs › City Bus › pick a line › **🚌 Spawn bus at first stop**.
8. **Doors:** sit in the bus and open **Settings › Bus controls**. If the doors don't move with **Test**, tap **Choose…** and pick the bus's door control from the list.

## Optional tour bus
Want to drive tours in the Marcopolo Paradiso G8 1800 DD? It is a separate community vehicle mod: install it yourself from its mod page (zip into `mods`, restart), then choose it on the phone under **Bus Tour › 🚌 Tour bus**. See README.md for details. BusQuest works without it.

## Optional: WayLine (signs & announcements)
Install **WayLine** (Bus Display Controller 2) from BeamNG's mod repository like any mod. BusQuest finds it by itself: the normal city bus gets WayLine's signs, and lines and stops are sent to it. Add the **WayLine** app from the UI Apps menu for voice announcements. Turn it off on the phone in Settings if you don't want it.

## The BusQuest helper (optional, recommended)
**Updating from an older helper?** Replace `busquest_helper.py` with the new one (1.0.5) and restart it in BeamNG.Earth's Add-ons. 1.0.5 puts the stops where the bus-stop sign and shelter are (before, up to 30 m away where the stop position on the road was mapped); 1.0.4 also reads bus routes mapped the older way (for example Oshawa, Canada); 1.0.3 loads Norway's real bus lines from Entur where OpenStreetMap has none (for example Stavanger); 1.0.0 missed the bus lines of many cities. The phone's Settings shows the helper's version.

The game can't go online by itself, so BusQuest has a small helper program that fetches real data from OpenStreetMap: every town in the world for the search, real bus lines in any city, towns for regional tours and sights for sightseeing tours. BeamNG.Earth runs it with its own Python, so you don't need to install anything else.

1. Copy the `helper` folder from the release folder to a place you keep, for example `Documents\BusQuest helper\`.
2. Open `%LOCALAPPDATA%\beamng-earth\addons\` (paste it into the Explorer address bar). If there is no `local.json` there, copy `local.json.example` from the helper folder into it and rename it to `local.json`. If there already is one, add the `busquest-helper` entry from the example to its list.
3. In `local.json`, set `"file"` to the full path of `busquest_helper.py`, with double backslashes (for example `C:\\Users\\You\\Documents\\BusQuest helper\\busquest_helper.py`).
4. Open BeamNG.Earth, go to **Add-ons**, find **BusQuest helper** and start it. Switch on **Starts with BeamNG.Earth** if you want it to run every time.
5. Check it: open `http://127.0.0.1:47830/` in a browser (it says "Running"), or in the game: **BusQuest Phone › Settings › BusQuest helper** shows "✓ running".

The `repo` field in the example points to BusQuest on GitHub (RobinBrede/BusQuest); BeamNG.Earth uses it for the changelog on the Add-ons page.

It uses port 47830 on your own computer only. If that port is taken, change the **port** option on the helper's Add-ons page; BusQuest reads it from there. Data is cached in `%LOCALAPPDATA%\BusQuest\helper-cache\`.

## Updating
Delete the old zip, copy the new one in, and restart the game. Don't use the in-game Lua reload (F5) for this mod; restart instead.
Your career, achievements, settings and saved trip stay in `settings/busQuest/`.

## Uninstalling
Delete the zip from `mods`. To also reset your career, delete the `settings/busQuest/` folder.
