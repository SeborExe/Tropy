#!/usr/bin/env python3
"""Dobiera miejscom zdjecia z Wikimedia Commons, razem z autorem i licencja.

  python3 tools/photos.py            # wszystkie miasta
  python3 tools/photos.py osaka      # wybrane

W danych zapisuje tylko adres miniatury i podpis: same zdjecia aplikacja pobiera z Commons.
Wyjatek to okladki miast w assets/photos/, ktore sa w aplikacji od razu (HEROES).
"""
import json
import re
import sys
import time
import urllib.parse
import urllib.request
from html import unescape

from import_osm import AGENT, DATA, ROOT, WIKIDATA, borrow, dist, dump, request

COMMONS = "https://commons.wikimedia.org/w/api.php"
# Miniatury sa na osobnym serwerze niz oryginaly. W danych jest tylko sciezka po /wikipedia/commons/.
THUMBS = "https://thumb.wikimedia.org/wikipedia/commons/"
ORIGINALS = "https://upload.wikimedia.org/wikipedia/commons/"
LANGS = {"Japan": "ja", "South Korea": "ko", "China": "zh", "France": "fr", "Poland": "pl", "Spain": "es"}
# Szukanie po nazwie lubi trafiac na stacje metra nazwane od miejsca.
STATIONS = {"Q928830", "Q55488", "Q22808403", "Q55678", "Q2175765", "Q4663385", "Q22808404", "Q1793804"}
# Reczne miejsca, ktorych zdjecie jest mylace: mapa, archiwalne wnetrze fabryki, przystanek.
SKIP = {"c:t23", "c:t29", "c:p4", "c:i12", "c:j23", "c:w13", "c:w14"}
# Miasto -> plik na Commons. Zdjecia wybrane recznie, bo sa pierwszym, co widac w aplikacji.
HEROES = json.loads((ROOT / "tools" / "heroes.json").read_text(encoding="utf-8"))


def api(url, **params):
    out = request(url + "?" + urllib.parse.urlencode({"format": "json", **params}))
    time.sleep(0.3)
    return out


def chunks(items, n=50):
    items = list(items)
    return [items[i:i + n] for i in range(0, len(items), n)]


def by_title(places):
    """Starsze dane nie maja id Wikidanych, ale maja link do Wikipedii."""
    for site, key in (("enwiki", "wikiEn"), ("plwiki", "wikiPl")):
        need = {urllib.parse.unquote(p[key].rsplit("/wiki/", 1)[-1]).replace("_", " "): p
                for p in places if p.get(key) and not p.get("wikidata")}
        for part in chunks(need):
            res = api(WIKIDATA, action="wbgetentities", sites=site, titles="|".join(part), props="sitelinks", sitefilter=site)
            for qid, e in res.get("entities", {}).items():
                p = need.get(e.get("sitelinks", {}).get(site, {}).get("title"))
                if p:
                    p["wikidata"] = qid


def entities(ids):
    found = {}
    for part in chunks(sorted(ids)):
        res = api(WIKIDATA, action="wbgetentities", ids="|".join(part), props="claims|sitelinks")
        for qid, e in res.get("entities", {}).items():
            def values(prop):
                for c in e.get("claims", {}).get(prop, []):
                    if c.get("rank") != "deprecated" and "datavalue" in c["mainsnak"]:
                        yield c["mainsnak"]["datavalue"]["value"]
            at = next(values("P625"), None)
            found[qid] = {"fame": len(e.get("sitelinks", {})),
                          "file": next((v for v in values("P18") if re.search(r"\.(jpe?g|png|webp)$", v, re.I)), None),
                          "at": (at["latitude"], at["longitude"]) if at else None,
                          "station": any(v.get("id") in STATIONS for v in values("P31"))}
    return found


def search(places, lang):
    """Reczne miejsca bez wpisu w OSM szukamy w Wikidanych po nazwie i sprawdzamy odleglosc."""
    for p in places:
        ids = []
        for text, language in ((p.get("local"), lang), (p["name"], "en")):
            if text:
                res = api(WIKIDATA, action="wbsearchentities", search=text, language=language, limit=7)
                ids += [r["id"] for r in res.get("search", []) if r["id"] not in ids]
        good = [(dist(p["lat"], p["lng"], *e["at"]), qid) for qid, e in entities(ids).items() if e["file"] and e["at"] and not e["station"]]
        if good and min(good)[0] < 1200:
            p["wikidata"] = min(good)[1]


def drop_twins(osm, mine):
    """Usuwa z OSM miejsca, ktore mamy opisane recznie, a ich adres i godziny dopisuje do opisu."""
    own = {p["wikidata"]: p for p in mine if p.get("wikidata")}
    left = []
    for p in osm:
        c = own.get(p.get("wikidata"))
        if c and dist(c["lat"], c["lng"], p["lat"], p["lng"]) < 1500:
            borrow(c, [p])
        else:
            left.append(p)
    return left


def plain(html):
    text = re.sub(r"\s+", " ", unescape(re.sub(r"<[^>]+>", " ", html or ""))).strip()
    return text if len(text) <= 60 else text[:57].rstrip() + "..."


def credits(files):
    """Miniatura, autor i licencja dla kazdego pliku."""
    out = {}
    for part in chunks(sorted(files)):
        res = api(COMMONS, action="query", titles="|".join("File:" + f for f in part), prop="imageinfo",
                  iiprop="url|extmetadata|size", iiurlwidth=960, iiextmetadatafilter="Artist|LicenseShortName")
        back = {n["to"]: n["from"] for n in res.get("query", {}).get("normalized", [])}
        for page in res.get("query", {}).get("pages", {}).values():
            info = (page.get("imageinfo") or [None])[0]
            url = (info or {}).get("thumburl", "").split("?")[0]
            if not info or info["width"] < 500 or not url.startswith((THUMBS, ORIGINALS)):
                continue
            meta = {k: v.get("value") for k, v in info.get("extmetadata", {}).items()}
            if not meta.get("LicenseShortName"):
                continue
            name = back.get(page["title"], page["title"])[5:]
            out[name] = {"img": url.split("/wikipedia/commons/", 1)[1],
                         "imgBy": plain(meta.get("Artist")) or "Wikimedia Commons",
                         "imgLic": plain(meta["LicenseShortName"])}
    return out


def address(path):
    return (THUMBS if path.startswith("thumb/") else ORIGINALS) + path


def heroes(cities):
    target = ROOT / "assets" / "photos"
    target.mkdir(parents=True, exist_ok=True)
    info = credits(HEROES[c["id"]] for c in cities if c["id"] in HEROES)
    path = target / "credits.json"
    known = json.loads(path.read_text(encoding="utf-8")) if path.exists() else {}
    for c in cities:
        row = info.get(HEROES.get(c["id"]))
        if not row:
            continue
        req = urllib.request.Request(address(row["img"]), headers={"User-Agent": AGENT})
        with urllib.request.urlopen(req, timeout=60) as r:
            (target / f"{c['id']}.jpg").write_bytes(r.read())
        known[c["id"]] = {"img": row["img"], "by": row["imgBy"], "lic": row["imgLic"]}
        time.sleep(1)
    path.write_text(json.dumps(known, ensure_ascii=False, indent=1, sort_keys=True) + "\n", encoding="utf-8")


def count():
    """Liczba miejsc w miastach: aplikacja pokazuje ja, zanim wczyta same miejsca."""
    total = {c["id"]: len(json.loads((DATA / "osm" / f"{c['id']}.json").read_text(encoding="utf-8")))
             for c in json.loads((DATA / "cities.json").read_text(encoding="utf-8"))}
    for c in json.loads((DATA / "curated.json").read_text(encoding="utf-8")):
        total[c["city"]] += 1
    (DATA / "counts.json").write_text(json.dumps(total, indent=1) + "\n", encoding="utf-8")


def main(argv):
    cities = [c for c in json.loads((DATA / "cities.json").read_text(encoding="utf-8")) if not argv or c["id"] in argv]
    curated = json.loads((DATA / "curated.json").read_text(encoding="utf-8"))
    for city in cities:
        path = DATA / "osm" / f"{city['id']}.json"
        osm = json.loads(path.read_text(encoding="utf-8"))
        mine = [c for c in curated if c["city"] == city["id"]]
        places = mine + osm
        by_title(places)
        info = entities({p["wikidata"] for p in places if re.fullmatch(r"Q\d+", p.get("wikidata", ""))})
        search([p for p in mine if not info.get(p.get("wikidata"), {}).get("file")], LANGS[city["countryEn"]])
        info.update(entities({p["wikidata"] for p in mine if p.get("wikidata") and p["wikidata"] not in info}))
        photo = credits({e["file"] for e in info.values() if e["file"]})
        osm = drop_twins(osm, mine)
        for p in mine + osm:
            # Wpis bez wspolrzednych albo daleko opisuje osobe lub organizacje, nie to miejsce.
            e = info.get(p.get("wikidata")) or {}
            away = dist(p["lat"], p["lng"], *e["at"]) if e.get("at") else 1e9
            e = e if away < 3000 else {}
            p.pop("fame", None)
            if e.get("fame"):
                p["fame"] = e["fame"]
            if p.get("verified") is False and away < 1200:
                p.update(lat=round(e["at"][0], 6), lng=round(e["at"][1], 6), verified=True)
            got = photo.get(e.get("file"))
            for k in ("img", "imgBy", "imgLic"):
                p.pop(k, None)
            if got and p["id"] not in SKIP:
                p.update(got)
        # Na liscie najpierw znane miejsca, potem najlepiej opisane.
        osm.sort(key=lambda p: (-p.get("fame", 0), -p["score"], p["id"]))
        dump(path, osm)
        dump(DATA / "curated.json", curated)
        print(city["pl"], "zdjęcia:", sum("img" in p for p in osm), "z OSM,", sum("img" in p for p in mine), "z", len(mine), "polecanych", flush=True)
    heroes(cities)
    count()


if __name__ == "__main__":
    main(sys.argv[1:])
