"""python3 -m unittest discover tools   (nie laczy sie z internetem)"""
import json
import unittest
import import_osm as m

TAX = json.loads((m.DATA / "taxonomy.json").read_text(encoding="utf-8"))


def node(i, lat=35.68, lng=139.76, **tags):
    return {"type": "node", "id": i, "lat": lat, "lon": lng, "tags": {k.replace("__", ":"): v for k, v in tags.items()}}


class ImportTest(unittest.TestCase):
    def subs(self, **tags):
        got = m.collect([node(1, **tags)], TAX)
        return got[0]["subs"] if got else []

    def test_food(self):
        self.assertIn("sushi", self.subs(name="A", amenity="restaurant", cuisine="japanese;sushi"))
        self.assertIn("sushi", self.subs(name="A", amenity="restaurant", cuisine="sushi; ramen"))
        self.assertNotIn("sushi", self.subs(name="A", amenity="restaurant", cuisine="sushi_bar_x"))
        self.assertEqual(["ramen"], self.subs(name="A", amenity="fast_food", cuisine="ramen"))
        self.assertIn("vegan", self.subs(name="A", amenity="cafe", diet__vegan="only"))

    def test_pop(self):
        self.assertIn("pokemon", self.subs(name="ポケモンセンターメガトウキョー", shop="toys"))
        self.assertIn("jump", self.subs(name="JUMP SHOP 東京駅店", shop="gift"))
        self.assertIn("otaku", self.subs(name="アニメイト秋葉原", shop="books"))

    def test_noise_needs_wikidata(self):
        self.assertEqual([], self.subs(name="Mały chram", amenity="place_of_worship", religion="shinto"))
        self.assertEqual(["shrine"], self.subs(name="X", amenity="place_of_worship", religion="shinto", wikidata="Q1"))

    def test_unnamed_and_closed_skipped(self):
        self.assertEqual([], self.subs(amenity="cafe"))
        self.assertEqual([], self.subs(name="A", amenity="cafe", disused="yes"))

    def test_names(self):
        p = m.collect([node(1, name="一蘭", name__en="Ichiran", amenity="restaurant", cuisine="ramen")], TAX)[0]
        self.assertEqual(("Ichiran", "一蘭"), (p["name"], p["local"]))
        p = m.collect([node(1, name="Café Été", name__en="Summer", amenity="cafe")], TAX)[0]
        self.assertEqual("Café Été", p["name"])

    def test_cap_keeps_best(self):
        els = [node(i, lat=35 + i / 100, name=f"C{i}", amenity="cafe") for i in range(1, 400)]
        els.append(node(999, name="Best", amenity="cafe", website="best.jp", opening_hours="24/7"))
        got = m.collect(els, TAX)
        self.assertEqual(m.CAP, len(got))
        self.assertEqual(("Best", "https://best.jp"), (got[0]["name"], got[0]["web"]))

    def test_duplicates_merge(self):
        got = m.collect([node(1, name="Muzeum", tourism="museum"),
                         {"type": "way", "id": 1, "center": {"lat": 35.6801, "lon": 139.7601}, "tags": {"name": "Muzeum", "tourism": "museum", "wikidata": "Q1"}}], TAX)
        self.assertEqual(["w1"], [p["id"] for p in got])

    def test_curated(self):
        cur = [dict(city="tokyo", name="Tokyo Tower", local="東京タワー", lat=35.6586, lng=139.7454, verified=False),
               dict(city="tokyo", name="Far", local=None, lat=35.6, lng=139.7, verified=False),
               dict(city="tokyo", name="Missing", lat=35.6, lng=139.7, verified=False)]
        els = [node(1, 35.6595, 139.7454, name="東京タワー"), node(2, 35.7, 139.7, name="Far")]
        rows = m.check_curated("tokyo", cur, els)
        self.assertEqual([True, False, False], [c["verified"] for c in cur])
        self.assertEqual(35.6595, cur[0]["lat"])
        self.assertEqual(3, len(rows))
        places = [dict(id="n1", name="Tokyo Tower", lat=35.6595, lng=139.7454), dict(id="n2", name="Other", lat=35.6595, lng=139.7454)]
        self.assertEqual(["n2"], [p["id"] for p in m.drop_curated_twins(places, cur)])

    def test_query(self):
        for cat in TAX:
            q = m.query([(s["osm"], s.get("need")) for s in cat["subs"] if s["osm"]], [1, 2, 3, 4])
            self.assertEqual(q.count("["), q.count("]"))
            self.assertNotIn('""', q)
        self.assertIn('["religion"~"(^|;) ?shinto ?(;|$)"]["name"]["wikidata"](1,2,3,4);', m.query([([{"religion": "shinto"}], "wikidata")], [1, 2, 3, 4]))


if __name__ == "__main__":
    unittest.main()
