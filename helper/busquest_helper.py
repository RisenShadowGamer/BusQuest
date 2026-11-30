#!/usr/bin/env python3
"""BusQuest helper — a BeamNG.Earth companion program for BusQuest: Tours, Routes & Challenges.

The game cannot go online itself (BeamNG.Earth: "the game's UI browser cannot fetch anything itself", and game Lua
may only connect to this computer). This small program does the downloading for BusQuest and answers the game on
http://127.0.0.1:<port>/ (default 47830). Standard library only, so BeamNG.Earth's own Python runs it.

Endpoints (all JSON; slow ones answer {"state": "loading"} at once and fetch in the background — ask again):
  /v1/info                         {"app", "version", "api": 1, "features": [...]}
  /v1/search?q=..&limit=8          towns and cities anywhere, by name (OpenStreetMap via Photon):
                                   {"state": "ready", "results": [{"name", "region", "country", "lat", "lon", "kind"}]}
  /v1/buslines?lat=..&lon=..       real city bus lines around the point (OpenStreetMap route relations, Overpass):
                                   {"state", "lines": [{"id", "ref", "name", "from", "to", "colour", "operator", "km",
                                   "stops": [[name, lat, lon], ...]}]}
  /v1/towns?lat=..&lon=..&km=..    towns round the point (OpenStreetMap place nodes): {"state", "towns": [{"name",
                                   "lat", "lon", "kind", "population"}]}
  /v1/scenic?lat=..&lon=..&km=..   sights round the point (viewpoints, attractions, castles, waterfalls …):
                                   {"state", "places": [{"name", "lat", "lon", "kind"}]}
  /                                a small status page (BeamNG.Earth's "Open its page")

In Norway, where OpenStreetMap has no bus routes for an area, /v1/buslines uses Entur's national timetable data
instead (Journey Planner v3, NLOD licence) and says so with "source": "entur".

Data: © OpenStreetMap contributors (ODbL); Norwegian lines: Entur (NLOD). Services: Photon by komoot, Overpass API, Entur. Be kind to them: answers are
kept on disk (bus lines 14 days, towns and sights 30 days, searches 7 days) and only one request per area is made.

Options: --port N (default 47830), --cache DIR, --fixtures DIR (tests: read answers from files, no internet).
"""
import argparse
import json
import math
import os
import re
import sys
import threading
import time
import urllib.parse
import urllib.request
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer

VERSION = "1.0.5"
APP = "busquest-helper"
DEFAULT_PORT = 47830
USER_AGENT = "BusQuest-helper/%s (BeamNG.drive bus career companion; +https://github.com)" % VERSION
OVERPASS = ["https://overpass-api.de/api/interpreter", "https://overpass.kumi.systems/api/interpreter"]
PHOTON = "https://photon.komoot.io/api/"
# Entur Journey Planner v3 (Norway's national public transport data, NLOD licence). Entur asks every client to name
# itself in the ET-Client-Name header as "<company>-<application>" and rate-limits clients that do not.
ENTUR = "https://api.entur.io/journey-planner/v3/graphql"
ENTUR_CLIENT = "shadow-busquest"
NORWAY_BOX = (57.8, 4.0, 71.5, 31.5)   # rough box round mainland Norway; Entur simply finds nothing outside Norway
ENTUR_MAX_LINES = 24                   # the City Bus card shows at most 24 nearby lines
TTL = {"buslines": 14 * 86400, "towns": 30 * 86400, "scenic": 30 * 86400, "search": 7 * 86400, "busstops": 14 * 86400}
RETRY_FAILED_S = 60
BUS_CELL = 0.1            # one Overpass request per 0.1-degree cell for bus lines
STOP_ROLES = ("stop", "stop_entry_only", "stop_exit_only")
PLATFORM_ROLES = ("platform", "platform_entry_only", "platform_exit_only")


def is_stop_node(tags):
    """a node tagged as a bus stop / platform / stop position (routes mapped the older way list their stops as nodes
    with an empty role, e.g. Durham Region Transit in Ontario; reported on Discord, helper 1.0.4)"""
    return (tags.get("highway") == "bus_stop" or tags.get("public_transport") in ("platform", "stop_position", "stop")
            or tags.get("amenity") == "bus_station")
def is_platform(role, tags):
    """the bus-stop sign / shelter side, as opposed to the stop position on the road"""
    return (role in PLATFORM_ROLES or tags.get("highway") == "bus_stop" or tags.get("public_transport") == "platform"
            or tags.get("amenity") == "shelter")


PLACE_KINDS = {"city", "town", "village", "hamlet", "suburb", "borough", "municipality", "quarter", "locality"}


def log(*a):
    print(time.strftime("%H:%M:%S"), *a, flush=True)


def hav_km(la1, lo1, la2, lo2):
    r = math.pi / 180
    h = math.sin((la2 - la1) * r / 2) ** 2 + math.cos(la1 * r) * math.cos(la2 * r) * math.sin((lo2 - lo1) * r / 2) ** 2
    return 12742 * math.asin(min(1, math.sqrt(h)))


# ------------------------------------------------------------------ fetching (replaceable for tests)
class Fetcher:
    def __init__(self, fixtures=None):
        self.fixtures = fixtures

    def _fixture(self, name):
        with open(os.path.join(self.fixtures, name), encoding="utf-8") as f:
            return json.load(f)

    def overpass(self, query):
        if self.fixtures:
            name = ("buslines.json" if "route=bus" in query else ("busstops.json" if "highway=bus_stop" in query
                    else ("towns.json" if "place~" in query else "scenic.json")))
            return self._fixture(name)
        body = urllib.parse.urlencode({"data": query}).encode()
        last = None
        for url in OVERPASS:
            try:
                req = urllib.request.Request(url, data=body, headers={"User-Agent": USER_AGENT})
                with urllib.request.urlopen(req, timeout=130) as r:
                    return json.loads(r.read().decode("utf-8"))
            except Exception as e:  # try the next server
                last = e
        raise RuntimeError("Overpass unavailable: %s" % last)

    def entur(self, query):
        if self.fixtures:
            return self._fixture("entur_quays.json" if "quaysByBbox" in query else "entur_lines.json")
        body = json.dumps({"query": query}).encode("utf-8")
        req = urllib.request.Request(ENTUR, data=body, headers={"User-Agent": USER_AGENT, "Content-Type": "application/json",
                                                                 "ET-Client-Name": ENTUR_CLIENT})
        with urllib.request.urlopen(req, timeout=60) as r:
            return json.loads(r.read().decode("utf-8"))

    def photon(self, q, limit):
        if self.fixtures:
            return self._fixture("search.json")
        url = PHOTON + "?" + urllib.parse.urlencode({"q": q, "limit": max(1, min(20, limit * 2)), "lang": "en", "osm_tag": "place"})
        req = urllib.request.Request(url, headers={"User-Agent": USER_AGENT})
        with urllib.request.urlopen(req, timeout=10) as r:
            return json.loads(r.read().decode("utf-8"))


# ------------------------------------------------------------------ parsing OpenStreetMap answers
def overpass_ok(data):
    """An Overpass answer that ran out of time or memory still says 200 and may hold nothing: treat it as a failure,
    so it is asked again later instead of being kept as "no data here"."""
    remark = (data or {}).get("remark") or ""
    if "runtime error" in remark or "Query timed out" in remark or "out of memory" in remark:
        raise RuntimeError("Overpass: " + remark[:160])
    return data


def parse_buslines(data):
    """Overpass answer (bus route relations + their member nodes, and platform ways with a centre) -> lines with stops
    in order. A stop is any member with a stop or platform role that has a name: in many countries (Norway among them)
    the stop positions on the road have no name and only the platforms (the bus-stop signs) are named, so both are read
    and a stop position with its platform counts once."""
    overpass_ok(data)
    points, rels = {}, []
    for el in data.get("elements", []):
        t = el.get("type")
        if t == "node" and "lat" in el:
            points[("node", el["id"])] = (el["lat"], el["lon"], el.get("tags") or {})
        elif t == "way" and "center" in el:
            c = el["center"]
            points[("way", el["id"])] = (c["lat"], c["lon"], el.get("tags") or {})
        elif t == "relation":
            rels.append(el)
    roles = set(STOP_ROLES) | set(PLATFORM_ROLES)
    lines = []
    stats = {"routes": len(rels), "kept": 0, "fewNamedStops": 0}
    for rel in rels:
        tags = rel.get("tags", {})
        stops = []
        kinds = []  # per stop: is its place a platform (sign / shelter)
        for m in rel.get("members", []):
            role = m.get("role") or ""
            if m.get("type") not in ("node", "way"):
                continue
            pt = points.get((m["type"], m.get("ref")))
            if not pt:
                continue
            if role not in roles:
                # older mapping: the stops are member nodes without a role; only nodes tagged as stops count
                # (empty-role ways are the road itself, never stops)
                if role != "" or m["type"] != "node" or not is_stop_node(pt[2]):
                    continue
            name = pt[2].get("name") or pt[2].get("name:en")
            if not name:
                continue  # an unnamed stop position: its platform (next member) carries the name
            lat, lon = round(pt[0], 6), round(pt[1], 6)
            platform = is_platform(role, pt[2])
            if stops and (stops[-1][0] == name or hav_km(stops[-1][1], stops[-1][2], lat, lon) < 0.06):
                # the same stop again (stop position + platform, or a repeated member). The platform is where the
                # sign and the shelter stand (and the side of the road the bus stops on); the stop position can be
                # 15-30 m away on the road, so the platform's place wins (helper 1.0.5, reported on Discord)
                if platform and not kinds[-1]:
                    stops[-1][1], stops[-1][2], kinds[-1] = lat, lon, True
                continue
            stops.append([name, lat, lon])
            kinds.append(platform)
        if len(stops) < 3:
            stats["fewNamedStops"] += 1
            continue
        km = sum(hav_km(stops[i - 1][1], stops[i - 1][2], stops[i][1], stops[i][2]) for i in range(1, len(stops))) * 1.25
        lines.append({"id": rel["id"], "ref": tags.get("ref", ""), "name": tags.get("name", ""),
                      "from": tags.get("from", stops[0][0]), "to": tags.get("to", stops[-1][0]),
                      "colour": tags.get("colour", ""), "operator": tags.get("operator", ""),
                      "km": round(km, 2), "stops": stops})
    lines.sort(key=lambda l: (l["ref"] == "", l["ref"], l["name"]))
    stats["kept"] = len(lines)
    return {"lines": lines, "stats": stats}


# ------------------------------------------------------------------ Entur (Norway) when OpenStreetMap has no bus lines
# Field names from the Transmodel GraphQL schema Entur serves (OpenTripPlanner, apis/transmodel/schema.graphql):
# quaysByBbox(minimumLatitude, minimumLongitude, maximumLatitude, maximumLongitude, filterByInUse) -> [Quay];
# Quay.lines -> [Line]; lines(ids) -> [Line]; Line.publicCode / name / transportMode / presentation.colour /
# authority.name / operator.name / journeyPatterns; JourneyPattern.directionType / quays (in the order served).
def entur_ok(data):
    if not isinstance(data, dict) or data.get("errors") and not data.get("data"):
        msg = ((data or {}).get("errors") or [{}])[0].get("message", "no data") if isinstance(data, dict) else "no data"
        raise RuntimeError("Entur: " + str(msg)[:160])
    return data.get("data") or {}


def entur_quays_query(s, w, n, e):
    return ('{ quaysByBbox(minimumLatitude: %.5f, minimumLongitude: %.5f, maximumLatitude: %.5f, maximumLongitude: %.5f, '
            'filterByInUse: true) { id lines { id transportMode } } }' % (s, w, n, e))


def entur_lines_query(ids):
    return ('{ lines(ids: [%s]) { id publicCode name transportMode presentation { colour } authority { name } '
            'operator { name } journeyPatterns { id directionType quays { name latitude longitude } } } }'
            % ", ".join(json.dumps(i) for i in ids))


def entur_bus_line_ids(data, limit=ENTUR_MAX_LINES):
    """bus lines serving the quays in the box, the ones with most quays there first"""
    count = {}
    for q in entur_ok(data).get("quaysByBbox") or []:
        for l in (q or {}).get("lines") or []:
            if l and l.get("id") and str(l.get("transportMode", "")).lower() == "bus":
                count[l["id"]] = count.get(l["id"], 0) + 1
    return [i for i, _ in sorted(count.items(), key=lambda kv: (-kv[1], kv[0]))][:limit], len(count)


def parse_entur_lines(data):
    """Entur lines -> the same line format as parse_buslines. One journey pattern per line: the one visiting the most
    quays (outbound first when equal), its quays in order as the stops."""
    lines, few = [], 0
    for l in entur_ok(data).get("lines") or []:
        if not l or str(l.get("transportMode", "")).lower() != "bus":
            continue
        best = None
        for jp in l.get("journeyPatterns") or []:
            qs = [q for q in (jp or {}).get("quays") or [] if q and q.get("name") and q.get("latitude") is not None]
            k = (len(qs), jp.get("directionType") == "outbound")
            if best is None or k > best[0]:
                best = (k, qs)
        stops = []
        for q in (best[1] if best else []):
            name, lat, lon = q["name"], round(float(q["latitude"]), 6), round(float(q["longitude"]), 6)
            if stops and (stops[-1][0] == name or hav_km(stops[-1][1], stops[-1][2], lat, lon) < 0.06):
                continue
            stops.append([name, lat, lon])
        if len(stops) < 3:
            few += 1
            continue
        km = sum(hav_km(stops[i - 1][1], stops[i - 1][2], stops[i][1], stops[i][2]) for i in range(1, len(stops))) * 1.25
        colour = ((l.get("presentation") or {}).get("colour") or "").strip().lstrip("#")
        operator = (l.get("operator") or {}).get("name") or (l.get("authority") or {}).get("name") or ""
        lines.append({"id": l["id"], "ref": l.get("publicCode") or "", "name": l.get("name") or "",
                      "from": stops[0][0], "to": stops[-1][0],
                      "colour": ("#" + colour) if re.fullmatch(r"[0-9A-Fa-f]{6}", colour) else "",
                      "operator": operator, "km": round(km, 2), "stops": stops})
    lines.sort(key=lambda x: (x["ref"] == "", len(x["ref"]), x["ref"], x["name"]))
    return lines, few


def in_norway_box(lat, lon):
    s, w, n, e = NORWAY_BOX
    return s <= lat <= n and w <= lon <= e


def parse_busstops(data):
    """Named bus stops (the signs / platforms people wait at) -> [[name, lat, lon], ...], one per name and spot."""
    overpass_ok(data)
    out, seen = [], []
    for el in data.get("elements", []):
        if el.get("type") == "node" and "lat" in el:
            lat, lon = el["lat"], el["lon"]
        elif el.get("type") == "way" and "center" in el:
            lat, lon = el["center"]["lat"], el["center"]["lon"]
        else:
            continue
        t = el.get("tags") or {}
        name = t.get("name") or t.get("name:en")
        if not name:
            continue
        if any(n == name and hav_km(a, b, lat, lon) < 0.06 for n, a, b in seen):
            continue
        seen.append((name, lat, lon))
        out.append([name, round(lat, 6), round(lon, 6)])
    return out


def parse_places(data, kinds_key):
    overpass_ok(data)
    out, seen = [], set()
    for el in data.get("elements", []):
        if el.get("type") != "node" or "lat" not in el:
            continue
        t = el.get("tags") or {}
        name = t.get("name:en") or t.get("name")
        if not name:
            continue
        if kinds_key == "towns":
            kind = t.get("place", "village")
        else:
            kind = t.get("tourism") or t.get("historic") or t.get("natural") or "sight"
        key = (name, round(el["lat"], 3), round(el["lon"], 3))
        if key in seen:
            continue
        seen.add(key)
        row = {"name": name, "lat": round(el["lat"], 6), "lon": round(el["lon"], 6), "kind": kind}
        if kinds_key == "towns":
            try:
                row["population"] = int(re.sub(r"[^\d]", "", t.get("population", "")) or 0)
            except ValueError:
                row["population"] = 0
        out.append(row)
    return out


def parse_photon(data, limit):
    out, seen = [], set()
    for f in data.get("features", []):
        p = f.get("properties") or {}
        c = (f.get("geometry") or {}).get("coordinates")
        if not c or not p.get("name") or p.get("osm_value") not in PLACE_KINDS:
            continue
        key = (p["name"], p.get("country", ""), round(c[1], 2), round(c[0], 2))
        if key in seen:
            continue
        seen.add(key)
        out.append({"name": p["name"], "region": p.get("state") or p.get("county") or "", "country": p.get("country", ""),
                    "lat": round(c[1], 6), "lon": round(c[0], 6), "kind": p.get("osm_value")})
        if len(out) >= limit:
            break
    return out


# ------------------------------------------------------------------ cache + background jobs
class Store:
    def __init__(self, folder, fetcher):
        self.folder, self.fetch = folder, fetcher
        self.jobs = {}            # key -> {"state", "t", "data" | "error"}
        self.lock = threading.Lock()
        self.slots = threading.Semaphore(2)
        os.makedirs(folder, exist_ok=True)

    def _path(self, kind, key):
        return os.path.join(self.folder, kind, re.sub(r"[^A-Za-z0-9_.-]", "_", key) + ".json")

    def _disk(self, kind, key):
        try:
            with open(self._path(kind, key), encoding="utf-8") as f:
                rec = json.load(f)
            if time.time() - rec.get("t", 0) < TTL[kind]:
                return rec.get("data")
        except (OSError, ValueError):
            pass
        return None

    def _save(self, kind, key, data):
        path = self._path(kind, key)
        os.makedirs(os.path.dirname(path), exist_ok=True)
        tmp = path + ".tmp"
        with open(tmp, "w", encoding="utf-8") as f:
            json.dump({"t": time.time(), "data": data}, f)
        os.replace(tmp, path)

    def get(self, kind, key, work):
        """ready data, or start `work()` in the background: {"state": ...}"""
        full = kind + ":" + key
        data = self._disk(kind, key)
        if data is not None:
            return {"state": "ready", "data": data}
        with self.lock:
            job = self.jobs.get(full)
            if job and job["state"] == "ready":
                return {"state": "ready", "data": job["data"]}
            if job and job["state"] == "loading":
                return {"state": "loading"}
            if job and job["state"] == "failed" and time.time() - job["t"] < RETRY_FAILED_S:
                return {"state": "failed", "error": job["error"]}
            self.jobs[full] = {"state": "loading", "t": time.time()}

        def run():
            with self.slots:
                try:
                    result = work()
                    self._save(kind, key, result)
                    with self.lock:
                        self.jobs[full] = {"state": "ready", "t": time.time(), "data": result}
                    log("ready", full)
                except Exception as e:
                    with self.lock:
                        self.jobs[full] = {"state": "failed", "t": time.time(), "error": str(e)[:200]}
                    log("failed", full, e)
        threading.Thread(target=run, daemon=True).start()
        return {"state": "loading"}


# ------------------------------------------------------------------ the answers
def fnum(q, name, lo, hi):
    v = float(q[name][0])
    if not (lo <= v <= hi) or v != v:
        raise ValueError(name)
    return v


class App:
    def __init__(self, store, fetcher):
        self.store, self.fetch = store, fetcher

    def info(self, q):
        return {"app": APP, "version": VERSION, "api": 1, "features": ["search", "buslines", "busstops", "towns", "scenic", "entur"]}

    def search(self, q):
        text = (q.get("q", [""])[0] or "").strip()[:80]
        limit = max(1, min(12, int(q.get("limit", ["8"])[0])))
        if len(text) < 2:
            return {"state": "ready", "results": []}
        key = text.lower() + "_" + str(limit)
        r = self.store.get("search", key, lambda: parse_photon(self.fetch.photon(text, limit), limit))
        return {"state": r["state"], "results": r.get("data", []), "error": r.get("error"), "q": text}

    def buslines(self, q):
        lat, lon = fnum(q, "lat", -85, 85), fnum(q, "lon", -180, 180)
        r0, c0 = math.floor(lat / BUS_CELL), math.floor(lon / BUS_CELL)
        s, w, n, e = r0 * BUS_CELL - 0.02, c0 * BUS_CELL - 0.02, (r0 + 1) * BUS_CELL + 0.02, (c0 + 1) * BUS_CELL + 0.02
        # relations, their member nodes (stops / platforms) and the platforms drawn as areas (centre point only)
        query = ('[out:json][timeout:120];rel[type=route][route=bus](%.4f,%.4f,%.4f,%.4f)->.r;.r out body;'
                 'node(r.r);out body;way(r.r:"platform");out tags center;' % (s, w, n, e))
        # "v3": answers saved by older helpers are not used again (1.0.0 dropped lines with unnamed stop positions)
        # "v5" (1.0.4): areas are read again, now also routes whose stops have no role (e.g. Durham Region, Ontario)
        r = self.store.get("buslines", "v6_%d_%d" % (r0, c0), lambda: self._buslines_work(query, lat, lon, (s, w, n, e)))
        d = r.get("data") or {}
        lines = d.get("lines", []) if isinstance(d, dict) else d
        # nearest lines first (by their nearest stop)
        lines = sorted(lines, key=lambda l: min(hav_km(lat, lon, st[1], st[2]) for st in l["stops"]))
        return {"state": r["state"], "lines": lines, "stats": d.get("stats") if isinstance(d, dict) else None,
                "source": (d.get("source") if isinstance(d, dict) else None) or "osm", "error": r.get("error")}

    def _buslines_work(self, query, lat, lon, box):
        """OpenStreetMap first. In Norway, when it has no usable lines here (or Overpass fails), Entur's timetable data."""
        osm, osm_err = None, None
        try:
            osm = parse_buslines(self.fetch.overpass(query))
            osm["source"] = "osm"
            if osm["lines"] or not in_norway_box(lat, lon):
                return osm
        except Exception as e:
            if not in_norway_box(lat, lon):
                raise
            osm_err = e
        try:
            ids, nbus = entur_bus_line_ids(self.fetch.entur(entur_quays_query(*box)))
            lines, few = parse_entur_lines(self.fetch.entur(entur_lines_query(ids))) if ids else ([], 0)
        except Exception as e:
            log("Entur failed", e)
            if osm is not None:
                return osm        # OpenStreetMap's honest "nothing here" stands
            raise RuntimeError("%s; %s" % (osm_err, e))
        if not lines and osm is not None:
            return osm
        log("Entur: %d bus lines here, %d kept" % (nbus, len(lines)))
        return {"lines": lines, "source": "entur",
                "stats": {"routes": nbus, "kept": len(lines), "fewNamedStops": few, "source": "entur",
                          "osmRoutes": (osm or {}).get("stats", {}).get("routes")}}

    def busstops(self, q):
        """Named bus stops around a point (km ≤ 5): real stop names for routes where no bus line is mapped."""
        lat, lon = fnum(q, "lat", -85, 85), fnum(q, "lon", -180, 180)
        km = max(0.5, min(5.0, float(q.get("km", ["3"])[0])))
        a = "(around:%d,%.5f,%.5f)" % (int(km * 1000), lat, lon)
        query = ('[out:json][timeout:60];(node%s[highway=bus_stop][name];node%s[public_transport=platform][bus=yes][name];'
                 'way%s[public_transport=platform][bus=yes][name];);out tags center 2000;') % (a, a, a)
        r = self.store.get("busstops", "%.3f_%.3f_%.1f" % (lat, lon, km), lambda: parse_busstops(self.fetch.overpass(query)))
        return {"state": r["state"], "stops": r.get("data", []), "error": r.get("error")}

    def _around(self, q, kind, maxkm, build_query):
        lat, lon = fnum(q, "lat", -85, 85), fnum(q, "lon", -180, 180)
        km = max(2.0, min(maxkm, float(q.get("km", ["40"])[0])))
        key = "%.2f_%.2f_%d" % (lat, lon, int(km))
        query = build_query(lat, lon, int(km * 1000))
        r = self.store.get(kind, key, lambda: parse_places(self.fetch.overpass(query), kind))
        return r, lat, lon

    def towns(self, q):
        def build(lat, lon, m):
            places = "city|town|village" if m <= 80000 else "city|town"
            return '[out:json][timeout:80];node(around:%d,%.5f,%.5f)[place~"^(%s)$"][name];out 400;' % (m, lat, lon, places)
        r, lat, lon = self._around(q, "towns", 150, build)
        return {"state": r["state"], "towns": r.get("data", []), "error": r.get("error")}

    def scenic(self, q):
        def build(lat, lon, m):
            a = "(around:%d,%.5f,%.5f)" % (m, lat, lon)
            return ('[out:json][timeout:80];(node%s[tourism~"^(viewpoint|attraction)$"][name];'
                    'node%s[historic~"^(castle|monument|ruins|fort|memorial)$"][name];'
                    'node%s[natural~"^(waterfall|cape|beach)$"][name];);out 400;') % (a, a, a)
        r, lat, lon = self._around(q, "scenic", 60, build)
        return {"state": r["state"], "places": r.get("data", []), "error": r.get("error")}


PAGE = """<!doctype html><meta charset=utf-8><title>BusQuest helper</title>
<body style="font-family:sans-serif;background:#121a29;color:#e8edf5;padding:24px">
<h1>BusQuest helper %s</h1><p>Running. BusQuest in the game uses it for town search, real bus lines, towns and sights.</p>
<p>Data &copy; OpenStreetMap contributors &middot; search by Photon (komoot) &middot; Overpass API.</p></body>"""


def make_handler(app):
    routes = {"/v1/info": app.info, "/v1/search": app.search, "/v1/buslines": app.buslines,
              "/v1/towns": app.towns, "/v1/scenic": app.scenic, "/v1/busstops": app.busstops}

    class Handler(BaseHTTPRequestHandler):
        protocol_version = "HTTP/1.0"

        def _send(self, code, obj, ctype="application/json"):
            body = (json.dumps(obj, ensure_ascii=False) if ctype == "application/json" else obj).encode("utf-8")
            self.send_response(code)
            self.send_header("Content-Type", ctype + "; charset=utf-8")
            self.send_header("Content-Length", str(len(body)))
            self.send_header("Connection", "close")
            self.end_headers()
            self.wfile.write(body)

        def do_GET(self):
            u = urllib.parse.urlparse(self.path)
            if u.path in ("/", "/index.html"):
                return self._send(200, PAGE % VERSION, "text/html")
            fn = routes.get(u.path)
            if not fn:
                return self._send(404, {"error": "unknown path"})
            try:
                return self._send(200, fn(urllib.parse.parse_qs(u.query)))
            except (KeyError, ValueError) as e:
                return self._send(400, {"error": "bad request: %s" % e})
            except Exception as e:  # never crash the server
                log("error", u.path, e)
                return self._send(500, {"error": str(e)[:200]})

        def log_message(self, fmt, *args):
            pass  # quiet; run.log gets our own lines

    return Handler


def default_cache():
    base = os.environ.get("LOCALAPPDATA") or os.path.join(os.path.expanduser("~"), ".cache")
    return os.path.join(base, "BusQuest", "helper-cache")


def main(argv=None):
    ap = argparse.ArgumentParser(description="BusQuest helper (BeamNG.Earth companion)")
    ap.add_argument("--port", type=int, default=int(os.environ.get("BNE_BUSQUEST_PORT", DEFAULT_PORT)))
    ap.add_argument("--cache", default=default_cache())
    ap.add_argument("--fixtures", default=None, help="tests only: read answers from this folder, no internet")
    a = ap.parse_args(argv)
    if not (1024 <= a.port <= 65535):
        sys.exit("port must be 1024-65535")
    fetcher = Fetcher(a.fixtures)
    app = App(Store(a.cache, fetcher), fetcher)
    server = ThreadingHTTPServer(("127.0.0.1", a.port), make_handler(app))
    log("BusQuest helper %s on http://127.0.0.1:%d/ (cache %s%s)" % (VERSION, a.port, a.cache, ", fixtures" if a.fixtures else ""))
    try:
        server.serve_forever()
    except KeyboardInterrupt:
        pass


if __name__ == "__main__":
    main()
