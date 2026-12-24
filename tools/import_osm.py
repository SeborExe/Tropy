#!/usr/bin/env python3
"""Pobiera miejsca z OpenStreetMap i zapisuje je do assets/data/osm/<miasto>.json.

  python3 tools/import_osm.py                 # wszystkie miasta
  python3 tools/import_osm.py tokyo kyoto     # wybrane
  python3 tools/import_osm.py --if-empty      # tylko te, ktore nie maja jeszcze danych

Przy okazji porownuje reczne miejsca (curated.json) z OSM: poprawia wspolrzedne,
ustawia verified=true i zapisuje raport w tools/report.md.

Dane OSM sa na licencji ODbL (c) OpenStreetMap contributors, opisy z Wikidanych na CC0.
Publiczny serwer Overpass sluzy do jednorazowych importow: nie uruchamiaj tego codziennie
i nigdy nie odpytuj go z samej aplikacji.
"""
import json
import math
import os
import re
import sys
import time
import unicodedata
import urllib.error
import urllib.parse
import urllib.request
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
DATA = ROOT / "assets" / "data"
# Publiczne serwery Overpass. Gdy jeden jest przeciazony, probujemy nastepnego.
OVERPASS = os.environ.get("OVERPASS_URL", "https://overpass-api.de/api/interpreter https://overpass.private.coffee/api/interpreter").split()
WIKIDATA = "https://www.wikidata.org/w/api.php"
REPO = os.environ.get("GITHUB_REPOSITORY")
AGENT = "TropyImporter/1.0" + (f" (+https://github.com/{REPO})" if REPO else " (local run)")
CAP = 150          # tyle miejsc na podkategorie w jednym miescie
SNAP_M = 600       # do tylu metrow poprawiamy reczne wspolrzedne automatycznie
PAUSE = 5


# ---------- reguly ----------
def match_value(rule, value):
    if value is None:
        return False
    if rule == "*":
        return True
    if isinstance(rule, list):
        return any(v.strip() in rule for v in value.split(";"))
    if rule.startswith("~"):
        return re.search(rule[1:], value) is not None
    return rule in [v.strip() for v in value.split(";")]


def match_rules(rules, tags):
    return any(all(match_value(v, tags.get(k)) for k, v in r.items()) for r in rules)


def selector(rule):
    def q(s):
        return s.replace("\\", "\\\\").replace('"', '\\"')
    parts = []
    for k, v in rule.items():
        if v == "*":
            parts.append(f'["{q(k)}"]')
        elif isinstance(v, list):
            parts.append(f'["{q(k)}"~"(^|;) ?({q("|".join(v))}) ?(;|$)"]')
        elif v.startswith("~"):
            parts.append(f'["{q(k)}"~"{q(v[1:])}"]')
        else:
            parts.append(f'["{q(k)}"~"(^|;) ?{q(v)} ?(;|$)"]')
    if "name" not in rule:
        parts.append('["name"]')
    return "".join(parts)


def query(rules_need, bbox):
    box = ",".join(str(x) for x in bbox)
    lines = set()
    for rules, need in rules_need:
        for r in rules:
            extra = f'["{need}"]' if need and need not in r else ""
            lines.add(f"nwr{selector(r)}{extra}({box});")
    return "[out:json][timeout:240];\n(\n" + "\n".join(sorted(lines)) + "\n);\nout center tags;"


# ---------- siec ----------
def request(url, data=None):
    urls = [url] if isinstance(url, str) else url
    body = urllib.parse.urlencode(data).encode() if data else None
    for attempt in range(16):
        req = urllib.request.Request(urls[attempt % len(urls)], data=body, headers={"User-Agent": AGENT, "Accept": "application/json"})
        try:
            with urllib.request.urlopen(req, timeout=300) as r:
                out = json.loads(r.read().decode("utf-8"))
            remark = out.get("remark", "") if isinstance(out, dict) else ""
            if "error" in remark.lower():
                raise RuntimeError(remark)
            return out
        except urllib.error.HTTPError as e:
            if e.code not in (429, 502, 503, 504) or attempt == 15:
                raise
            err = e
        except (urllib.error.URLError, TimeoutError, RuntimeError, json.JSONDecodeError) as e:
            if attempt == 15:
                raise
            err = e
        wait = 5 if (attempt + 1) % len(urls) else min(20 * (attempt + 1), 120)
        print(f"  {time.strftime('%H:%M:%S')} {urls[attempt % len(urls)].split('/')[2]}: {err}; ponawiam za {wait} s", flush=True)
        time.sleep(wait)


# ---------- miejsca ----------
def dist(a, b, c, d):
    r = math.radians
    h = math.sin(r(c - a) / 2) ** 2 + math.cos(r(a)) * math.cos(r(c)) * math.sin(r(d - b) / 2) ** 2
    return 12742000 * math.asin(math.sqrt(h))


def norm(s):
    s = unicodedata.normalize("NFKD", s or "").casefold()
    return "".join(ch for ch in s if ch.isalnum())


SCORE = {"wikidata": 5, "wikipedia": 3, "website": 2, "contact:website": 2, "opening_hours": 2, "stars": 3,
         "name:en": 1, "phone": 1, "contact:phone": 1, "cuisine": 1, "wikimedia_commons": 1, "description": 1}


def https(url):
    url = (url or "").split(";")[0].strip()
    if url and "://" not in url:
        url = "https://" + url
    return url if url.startswith(("https://", "http://")) else None


def address(t):
    if t.get("addr:full"):
        return t["addr:full"]
    pair = (t.get("addr:housenumber"), t.get("addr:street"))
    if re.fullmatch(r"\d\d-\d{3}", t.get("addr:postcode", "")) or t.get("addr:country") == "PL":
        pair = pair[::-1]   # po polsku numer jest za ulica
    street = " ".join(x for x in pair if x)
    parts = [street or None, t.get("addr:neighbourhood") or t.get("addr:quarter"), t.get("addr:suburb"), t.get("addr:city")]
    return ", ".join(p for p in parts if p) or None


# Miejsca, których tagi w OSM mówią za mało. Afrykarium to zoo na dwie godziny, a nie ikona do obejrzenia z ulicy.
SUBS_FIX = {"w309743962": ["animals"]}


def to_place(el, subs):
    t = el.get("tags", {})
    subs = SUBS_FIX.get(el["type"][0] + str(el["id"]), subs)
    pos = el if "lat" in el else el.get("center", {})
    main = t.get("name", "").strip()
    if not main or "lat" not in pos:
        return None
    latin = all(ord(c) < 0x250 or not c.isalpha() for c in main)
    shown = main if latin else (t.get("name:en") or t.get("int_name") or t.get("name:ja-Latn") or t.get("name:ko-Latn") or t.get("name:zh-Latn-pinyin") or t.get("name:zh_pinyin") or main)
    p = {
        "id": el["type"][0] + str(el["id"]), "name": shown.strip(), "local": main if main != shown else None,
        "namePl": t.get("name:pl") if t.get("name:pl") != shown else None,
        "lat": round(pos["lat"], 6), "lng": round(pos["lon"], 6), "subs": subs,
        "score": sum(v for k, v in SCORE.items() if t.get(k)),
        "address": address(t), "hours": t.get("opening_hours"),
        "web": https(t.get("website") or t.get("contact:website")),
        "phone": (t.get("phone") or t.get("contact:phone") or "").split(";")[0].strip() or None,
        "wikidata": t.get("wikidata", "").split(";")[0].strip() or None,
    }
    if "dwarf" in subs:   # przy krasnalach opis mowi, gdzie dokladnie szukac
        p["tipPl"] = t.get("description:pl") or t.get("description")
        p["tipEn"] = t.get("description:en")
        for k in ("tipPl", "tipEn"):
            p[k] = p[k] and p[k][:1].upper() + p[k][1:]
    return {k: v for k, v in p.items() if v is not None}


def collect(elements, taxonomy):
    """Przypisuje obiektom podkategorie, usuwa duplikaty i ucina kazda podkategorie do limitu."""
    subs = [s for c in taxonomy for s in c["subs"] if s["osm"]]
    places = {}
    for el in elements:
        t = el.get("tags", {})
        if any(t.get(k) in ("yes", "closed") for k in ("disused", "abandoned", "demolished")):
            continue
        ids = [s["id"] for s in subs if match_rules(s["osm"], t) and (not s.get("need") or t.get(s["need"]))]
        p = to_place(el, ids) if ids else None
        if p:
            places[p["id"]] = p
    ordered = sorted(places.values(), key=lambda p: (-p["score"], p["id"]))
    seen, unique = {}, []
    for p in ordered:   # ten sam obiekt bywa w OSM jako punkt i jako budynek
        key = norm(p.get("local") or p["name"]) or p["id"]
        twin = next((q for q in seen.get(key, []) if dist(p["lat"], p["lng"], q["lat"], q["lng"]) < 120), None)
        if twin:
            twin["subs"] = sorted(set(twin["subs"]) | set(p["subs"]))
            continue
        seen.setdefault(key, []).append(p)
        unique.append(p)
    cap = {s["id"]: s.get("cap", CAP) for s in subs}
    count, kept = dict.fromkeys(cap, 0), []
    for p in unique:
        ok = [s for s in p["subs"] if count[s] < cap[s]]
        if not ok:
            continue
        for s in ok:
            count[s] += 1
        kept.append({**p, "subs": ok})
    return kept


def borrow(c, twins):
    """Adres, godziny i linki z OSM uzupelniaja reczny opis miejsca."""
    for p in twins:
        for k in ("address", "hours", "web", "phone", "wikidata"):
            if p.get(k) and not c.get(k):
                c[k] = p[k]


def check_curated(city, curated, elements):
    """Szuka recznych miejsc w OSM po nazwie i poprawia ich wspolrzedne."""
    index = {}
    for el in elements:
        t = el.get("tags", {})
        pos = el if "lat" in el else el.get("center", {})
        if "lat" in pos:
            for k in ("name", "name:en", "name:ja", "name:ko", "name:zh", "name:pl", "name:fr", "official_name", "alt_name"):
                if t.get(k):
                    index.setdefault(norm(t[k]), []).append((pos["lat"], pos["lon"], el))
    rows = []
    for c in [c for c in curated if c["city"] == city]:
        hits = [h for n in (c["name"], c.get("local")) if n for h in index.get(norm(n), [])]
        if not hits:
            rows.append((c["name"], "brak w OSM pod tą nazwą, sprawdź ręcznie"))
            continue
        lat, lng, _ = min(hits, key=lambda h: dist(c["lat"], c["lng"], h[0], h[1]))
        d = dist(c["lat"], c["lng"], lat, lng)
        if d <= SNAP_M:
            c.update(lat=round(lat, 6), lng=round(lng, 6), verified=True)
            near = [h[2] for h in hits if dist(lat, lng, h[0], h[1]) < 400]
            borrow(c, sorted((to_place(e, []) or {} for e in near), key=lambda p: -p.get("score", 0)))
            if d > 50:
                rows.append((c["name"], f"przesunięto o {d:.0f} m"))
        else:
            rows.append((c["name"], f"najbliższy obiekt o tej nazwie jest {d / 1000:.1f} km dalej, sprawdź ręcznie"))
    return rows


def curated_query(curated, bbox):
    # Wycieczki za miasto, np. Wielki Mur, leza poza prostokatem miasta.
    lats, lngs = [c["lat"] for c in curated], [c["lng"] for c in curated]
    bbox = (min(bbox[0], *lats) - 0.01, min(bbox[1], *lngs) - 0.01, max(bbox[2], *lats) + 0.01, max(bbox[3], *lngs) + 0.01)
    box = ",".join(f"{x:.4f}" for x in bbox)
    lines = set()
    for c in curated:
        for k, v in (("name", c.get("local") or c["name"]), ("name:en", c["name"])):
            lines.add(f'nwr["{k}"={json.dumps(v, ensure_ascii=False)}]({box});')
    return "[out:json][timeout:240];\n(\n" + "\n".join(sorted(lines)) + "\n);\nout center tags;"


def keep_known(places, target, existing):
    """Miejsca z poprzedniego importu zostaja, dopoki sa w OSM: ktos moze je miec w planie."""
    if not target.exists():
        return places
    new = {p["id"] for p in places}
    old = json.loads(target.read_text(encoding="utf-8"))
    return places + [p for p in old if p["id"] in existing and p["id"] not in new]


def drop_curated_twins(places, curated):
    own = [(norm(c.get("local")), norm(c["name"]), c["lat"], c["lng"]) for c in curated]

    def twin(p):
        names = {norm(p["name"]), norm(p.get("local"))} - {""}
        return any(({a, b} & names) and dist(p["lat"], p["lng"], la, ln) < 700 for a, b, la, ln in own)
    return [p for p in places if not twin(p)]


def add_wikidata(places, own=()):
    """Dodaje krotkie opisy PL/EN i linki do Wikipedii."""
    ids = sorted({p["wikidata"] for p in places if re.fullmatch(r"Q\d+", p.get("wikidata", ""))})
    info = {}
    for i in range(0, len(ids), 50):
        try:
            res = request(WIKIDATA + "?" + urllib.parse.urlencode({
                "action": "wbgetentities", "format": "json", "ids": "|".join(ids[i:i + 50]),
                "props": "descriptions|sitelinks/urls", "languages": "pl|en", "sitefilter": "plwiki|enwiki"}))
        except Exception as e:   # opisy sa dodatkiem: ich brak nie moze zablokowac importu
            print("  Wikidane:", e)
            continue
        info.update(res.get("entities", {}))
        time.sleep(1)
    for p in places:
        e = info.get(p.get("wikidata"))
        if not e:
            continue
        for lang, site in (("Pl", "plwiki"), ("En", "enwiki")):
            text = e.get("descriptions", {}).get(lang.lower(), {}).get("value")
            url = e.get("sitelinks", {}).get(site, {}).get("url")
            if text and not any(p is c for c in own):   # wlasnych opisow nie nadpisujemy
                p["desc" + lang] = text[:1].upper() + text[1:]
            if url:
                p["wiki" + lang] = url


def dump(path, rows):
    path.write_text("[\n" + ",\n".join(json.dumps(r, ensure_ascii=False) for r in rows) + "\n]\n" if rows else "[]\n", encoding="utf-8")


def main(argv):
    only_empty = "--if-empty" in argv
    wanted = [a for a in argv if not a.startswith("--")]
    taxonomy = json.loads((DATA / "taxonomy.json").read_text(encoding="utf-8"))
    cities = json.loads((DATA / "cities.json").read_text(encoding="utf-8"))
    curated = json.loads((DATA / "curated.json").read_text(encoding="utf-8"))
    unknown = set(wanted) - {c["id"] for c in cities}
    if unknown:
        sys.exit("Nieznane miasto: " + ", ".join(sorted(unknown)))
    failed, report = [], []
    for city in cities:
        cid, target = city["id"], DATA / "osm" / f"{city['id']}.json"
        if wanted and cid not in wanted:
            continue
        if only_empty and target.exists() and len(target.read_text(encoding="utf-8")) > 10:
            continue
        print(city["pl"], flush=True)
        try:
            elements = {}
            for cat in taxonomy:
                rules = [(s["osm"], s.get("need")) for s in cat["subs"] if s["osm"]]
                got = request(OVERPASS, {"data": query(rules, city["bbox"])})["elements"]
                elements.update(((e["type"], e["id"]), e) for e in got)
                print(f"  {cat['pl']}: {len(got)}", flush=True)
                time.sleep(PAUSE)
            mine = [c for c in curated if c["city"] == cid]
            named = request(OVERPASS, {"data": curated_query(mine, city["bbox"])})["elements"] if mine else []
            rows = check_curated(cid, curated, list(elements.values()) + named)
            places = keep_known(collect(elements.values(), taxonomy), target, {t[0] + str(i) for t, i in elements})
            places = drop_curated_twins(places, mine)
            add_wikidata(places + mine, own=mine)
            if not places:
                raise RuntimeError("zero miejsc")
        except Exception as e:   # jedno miasto nie moze zablokowac reszty, stare dane zostaja
            print(f"  BŁĄD: {e}", flush=True)
            failed.append(city["pl"])
            continue
        dump(target, places)
        dump(DATA / "curated.json", curated)
        print(f"  zapisano {len(places)} miejsc", flush=True)
        report.append((city["pl"], "\n".join([f"## {city['pl']}: {len(places)} miejsc z OSM", ""] + [f"- **{n}**: {m}" for n, m in rows] + [""])))
        time.sleep(PAUSE)
    if report:
        path = ROOT / "tools" / "report.md"
        old = re.split(r"(?m)^(?=## )", path.read_text(encoding="utf-8"))[1:] if path.exists() else []
        fresh = tuple(f"## {name}:" for name, _ in report)
        keep = [x.rstrip() + "\n" for x in old if not x.startswith(fresh)]
        path.write_text("# Raport z importu\n\n" + "\n".join(keep + [x for _, x in report]), encoding="utf-8")
    if failed:
        sys.exit("Nie udało się pobrać: " + ", ".join(failed))


if __name__ == "__main__":
    main(sys.argv[1:])
