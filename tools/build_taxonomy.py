"""Jedyne miejsce, w ktorym definiuje sie kategorie, podkategorie i miasta.

Uruchom po zmianie:  python3 tools/build_taxonomy.py
Zapisuje assets/data/taxonomy.json i assets/data/cities.json.

Podkategoria: (id, nazwa PL, nazwa EN, [reguly OSM], opcje)
Regula OSM to slownik tag -> wartosc. Wartosc: tekst (rowny), lista (jeden z),
"~regex" (dopasowanie) albo "*" (tag istnieje). Pusta lista regul = miejsca tylko reczne.
Opcje: need="wikidata" bierze tylko obiekty z wpisem w Wikidanych (odsiewa szum),
       cap=N ogranicza liczbe miejsc na miasto (domyslnie 150).
"""
import json
from pathlib import Path

EAT = ["restaurant", "fast_food"]


def cuisine(words):
    return [{"amenity": EAT, "cuisine": f"~(^|;) ?({words})( ?;|$)"}]


def name(pattern):
    return [{"name": "~" + pattern, "shop": "*"},
            {"name": "~" + pattern, "tourism": "*"}]


W = {"need": "wikidata"}
CATS = [
    ("food", "Jedzenie", "Food", "#E8590C", [
        ("sushi", "Sushi i owoce morza", "Sushi & seafood", cuisine("sushi|seafood|fish")),
        ("ramen", "Ramen", "Ramen", cuisine("ramen")),
        ("noodles", "Soba, udon i makarony", "Soba, udon & noodles", cuisine("soba|udon|noodle|naengmyeon|kalguksu")),
        ("izakaya", "Izakaya i yakitori", "Izakaya & yakitori", cuisine("izakaya|yakitori|kushikatsu|kushiyaki")),
        ("japanese", "Kuchnia japońska", "Japanese", cuisine("japanese|tonkatsu|tempura|okonomiyaki|takoyaki|donburi|gyudon|unagi|shabu-shabu|sukiyaki|udon|monjayaki")),
        ("kyo", "Kuchnia kiotyjska", "Kyoto cuisine", []),
        ("korean", "Kuchnia koreańska", "Korean", cuisine("korean")),
        ("kbbq", "Grill i BBQ", "Grill & BBQ", cuisine("barbecue|bbq|yakiniku|korean_bbq|korean_barbecue|grill")),
        ("chinese", "Chińska i pierogi", "Chinese & dumplings", cuisine("chinese|dumplings?|gyoza|dim_sum|jiaozi")),
        ("asian", "Reszta Azji", "Rest of Asia", cuisine("thai|vietnamese|asian|indonesian|malaysian|taiwanese|filipino|indian|nepalese|curry")),
        ("bistro", "Bistro i kuchnia francuska", "Bistros & French", cuisine("french|bistro|brasserie|crepe")),
        ("italian", "Pizza i włoska", "Pizza & Italian", cuisine("pizza|italian|pasta")),
        ("burger", "Burgery i amerykańska", "Burgers & American", cuisine("burger|american|steak_house")),
        ("middle", "Bliski Wschód i Afryka", "Middle East & Africa", cuisine("lebanese|turkish|kebab|falafel|moroccan|african|ethiopian|middle_eastern|syrian|persian")),
        ("vegan", "Wegańskie i wegetariańskie", "Vegan & vegetarian", [
            {"amenity": EAT + ["cafe"], "diet:vegan": "only"}, {"amenity": EAT + ["cafe"], "diet:vegetarian": "only"}]),
        ("michelin", "Wyróżnione gwiazdką", "Michelin-starred", [{"amenity": "restaurant", "stars": "~^[1-3]$"}]),
        ("street", "Street food i targi", "Street food & markets", [{"amenity": ["marketplace", "food_court"]}]),
        ("bakery", "Piekarnie", "Bakeries", [{"shop": "bakery"}]),
    ]),
    ("cafe", "Kawiarnie i słodycze", "Cafés & sweets", "#9C5A2E", [
        ("coffee", "Kawiarnie", "Coffee shops", [{"amenity": "cafe"}]),
        ("sweet", "Cukiernie i słodycze", "Pastry & sweets", [{"shop": ["pastry", "confectionery", "chocolate"]}, {"amenity": ["cafe", "restaurant"], "cuisine": "~(cake|dessert|donut|pancake|waffle)"}]),
        ("icecream", "Lody", "Ice cream", [{"amenity": "ice_cream"}, {"shop": "ice_cream"}]),
        ("tea", "Herbaciarnie", "Tea houses", [{"shop": "tea"}, {"amenity": "cafe", "cuisine": "~(tea|bubble_tea)"}]),
        ("themed", "Kawiarnie z motywem", "Themed cafés", [{"amenity": "cafe", "name": "~(メイド|[Mm]aid|猫カフェ|[Cc]at [Cc]afe|キャラクター|고양이)"}]),
    ]),
    ("pop", "Popkultura i anime", "Pop culture & anime", "#7B2FF2", [
        ("otaku", "Anime i dzielnice otaku", "Anime & otaku", [{"shop": "anime"}, {"shop": "*", "name": "~(アニメイト|[Aa]nimate|まんだらけ|[Mm]andarake|らしんばん|ラジオ会館)"}]),
        ("manga", "Manga i komiksy", "Manga & comics", [{"shop": ["comics", "manga"]}, {"shop": "books", "books": "~(comic|manga)"}]),
        ("figures", "Figurki i kolekcje", "Figures & collectibles", [{"shop": ["collector", "model", "figures"]}, {"shop": "toys"}]),
        ("games", "Gry i salony arcade", "Games & arcades", [{"leisure": "amusement_arcade"}, {"shop": ["video_games", "games"]}]),
        ("ghibli", "Studio Ghibli", "Studio Ghibli", name("(ジブリ|[Gg]hibli|どんぐり共和国)")),
        ("pokemon", "Pokémon i Nintendo", "Pokémon & Nintendo", name("(ポケモンセンター|ポケモンストア|Pok[eé]mon|Nintendo|ニンテンドー)")),
        ("gundam", "Gundam", "Gundam", name("(ガンダム|[Gg]undam|GUNDAM)")),
        ("jump", "Naruto, One Piece i Jump", "Naruto, One Piece & Jump", name("(ジャンプショップ|[Jj]ump [Ss]hop|JUMP SHOP|NARUTO|[Nn]aruto|ONE PIECE|麦わらストア)")),
        ("ninja", "Ninja i samuraje", "Ninja & samurai", name("(忍者|[Nn]inja|NINJA|侍|[Ss]amurai|SAMURAI)")),
        ("kpop", "K-pop", "K-pop", name("(K-?[Pp][Oo][Pp]|HYBE|SMTOWN|케이팝|KWANGYA|LINE FRIENDS|라인프렌즈)")),
        ("film", "Filmy i seriale", "Films & series", []),
    ]),
    ("views", "Piękne widoki", "Beautiful views", "#0B7FAB", [
        ("deck", "Tarasy i punkty widokowe", "Viewpoints & decks", [{"tourism": "viewpoint", "name": "*"}, {"man_made": "tower", "tower:type": "observation"}]),
        ("scenic", "Malownicze zakątki", "Scenic spots", []),
        ("bridge", "Mosty", "Bridges", [{"man_made": "bridge", "wikidata": "*"}], W),
        ("peak", "Szczyty i wzgórza", "Peaks & hills", [{"natural": "peak"}]),
    ]),
    ("famous", "Słynne miejsca", "Famous places", "#C92A3A", [
        ("landmark", "Ikony miasta", "City icons", [{"tourism": "attraction"}], W),
        ("temple", "Świątynie buddyjskie", "Buddhist temples", [{"amenity": "place_of_worship", "religion": "buddhist"}], W),
        ("shrine", "Chramy shintō", "Shinto shrines", [{"amenity": "place_of_worship", "religion": "shinto"}], W),
        ("church", "Kościoły i katedry", "Churches & cathedrals", [{"amenity": "place_of_worship", "religion": "christian"}], W),
        ("faith", "Meczety, synagogi i inne", "Mosques, synagogues & more", [{"amenity": "place_of_worship", "religion": ["muslim", "jewish", "hindu", "sikh", "confucian", "taoist"]}], W),
        ("palace", "Pałace i zamki", "Palaces & castles", [{"historic": ["castle", "palace", "manor", "city_gate"]}], W),
        ("monument", "Pomniki i zabytki", "Monuments & heritage", [{"historic": ["monument", "memorial", "ruins", "archaeological_site", "tomb"]}], W),
        ("cemetery", "Słynne cmentarze", "Famous cemeteries", [{"landuse": "cemetery"}, {"amenity": "grave_yard"}], W),
    ]),
    ("culture", "Muzea i kultura", "Museums & culture", "#B0457B", [
        ("museum", "Muzea", "Museums", [{"tourism": "museum"}]),
        ("gallery", "Galerie sztuki", "Art galleries", [{"tourism": "gallery"}]),
        ("art", "Sztuka uliczna i rzeźby", "Street art & sculpture", [{"tourism": "artwork", "name": "*"}], W),
        ("theatre", "Teatry i opera", "Theatres & opera", [{"amenity": "theatre"}]),
        ("cinema", "Kina", "Cinemas", [{"amenity": "cinema"}]),
        ("library", "Biblioteki", "Libraries", [{"amenity": "library"}], W),
    ]),
    ("nature", "Parki i natura", "Parks & nature", "#2B8A3E", [
        ("park", "Parki", "Parks", [{"leisure": "park"}], W),
        ("garden", "Ogrody", "Gardens", [{"leisure": "garden", "name": "*"}], W),
        ("water", "Nad wodą", "By the water", [{"natural": "beach"}, {"waterway": "waterfall"}, {"natural": "water", "wikidata": "*"}]),
        ("animals", "Zoo i akwaria", "Zoos & aquariums", [{"tourism": ["zoo", "aquarium"]}]),
    ]),
    ("fun", "Rozrywka i relaks", "Fun & relaxation", "#D6336C", [
        ("themepark", "Parki rozrywki", "Theme parks", [{"tourism": "theme_park"}, {"leisure": "water_park"}]),
        ("onsen", "Onsen, sentō i sauny", "Onsen, sento & saunas", [{"amenity": "public_bath"}, {"leisure": "sauna"}]),
        ("karaoke", "Karaoke", "Karaoke", [{"amenity": "karaoke_box"}, {"leisure": "karaoke"}]),
        ("stadium", "Stadiony i sport", "Stadiums & sport", [{"leisure": "stadium"}], W),
        ("escape", "Escape roomy i kręgle", "Escape rooms & bowling", [{"leisure": ["escape_game", "bowling_alley"]}]),
    ]),
    ("night", "Życie nocne", "Nightlife", "#3B3FBF", [
        ("bar", "Bary", "Bars", [{"amenity": "bar"}]),
        ("pub", "Puby i piwo", "Pubs & beer", [{"amenity": ["pub", "biergarten"]}, {"craft": "brewery"}]),
        ("club", "Kluby", "Clubs", [{"amenity": "nightclub"}]),
        ("live", "Muzyka na żywo", "Live music", [{"amenity": "music_venue"}, {"amenity": ["bar", "pub"], "live_music": "yes"}]),
    ]),
    ("shop", "Zakupy", "Shopping", "#087F74", [
        ("mall", "Galerie i domy towarowe", "Malls & department stores", [{"shop": ["mall", "department_store"]}]),
        ("souvenir", "Pamiątki i rękodzieło", "Souvenirs & crafts", [{"shop": ["gift", "craft", "pottery"]}]),
        ("vintage", "Vintage i second-hand", "Vintage & second-hand", [{"shop": ["second_hand", "antiques"]}]),
        ("fashion", "Moda", "Fashion", [{"shop": ["clothes", "shoes"], "website": "*"}]),
        ("books", "Księgarnie", "Bookshops", [{"shop": "books"}]),
        ("music", "Płyty i muzyka", "Records & music", [{"shop": ["music", "musical_instrument"]}]),
        ("electronics", "Elektronika i foto", "Electronics & camera", [{"shop": ["electronics", "camera"]}]),
    ]),
]

# Ile minut zwykle zajmuje wizyta: domyslnie dla kategorii, z wyjatkami dla podkategorii.
MINUTES = {"food": 50, "cafe": 35, "pop": 40, "views": 30, "famous": 35, "culture": 75, "nature": 45, "fun": 90,
           "night": 75, "shop": 30}
MINUTES_SUB = {"michelin": 120, "street": 45, "bakery": 10, "icecream": 15, "themed": 50, "pokemon": 30, "film": 15,
               "bridge": 10, "peak": 60, "palace": 75, "monument": 15, "cemetery": 30, "gallery": 45, "art": 10,
               "theatre": 120, "cinema": 120, "library": 20, "animals": 120, "themepark": 240, "mall": 60,
               "escape": 75, "stadium": 30}

# bbox: poludnie, zachod, polnoc, wschod
CITIES = [
    ("tokyo", "Tokio", "Tokyo", "東京", "Japonia", "Japan", "#E0303F", (35.682, 139.745), (35.53, 139.56, 35.82, 139.92),
     "Neon, ramen i anime na każdym rogu", "Neon, ramen and anime on every corner"),
    ("kyoto", "Kioto", "Kyoto", "京都", "Japonia", "Japan", "#6B2FA3", (35.005, 135.755), (34.92, 135.65, 35.08, 135.84),
     "Tysiąc świątyń i bambusowe lasy", "A thousand temples and bamboo groves"),
    ("seoul", "Seul", "Seoul", "서울", "Korea Południowa", "South Korea", "#0B6FD0", (37.555, 126.99), (37.43, 126.80, 37.69, 127.18),
     "Pałace, targi nocne i K-pop", "Palaces, night markets and K-pop"),
    ("paris", "Paryż", "Paris", "Paris", "Francja", "France", "#0E8F7E", (48.861, 2.335), (48.81, 2.22, 48.91, 2.47),
     "Croissanty, bulwary i kino", "Croissants, boulevards and cinema"),
]


def main():
    out = Path(__file__).resolve().parent.parent / "assets" / "data"
    cats = []
    for cid, pl, en, color, subs in CATS:
        rows = []
        for s in subs:
            opt = s[4] if len(s) > 4 else {}
            rows.append({"id": s[0], "pl": s[1], "en": s[2], "osm": s[3],
                         "min": MINUTES_SUB.get(s[0], MINUTES[cid]), **opt})
        cats.append({"id": cid, "pl": pl, "en": en, "color": color, "subs": rows})
    ids = [s["id"] for c in cats for s in c["subs"]]
    assert len(ids) == len(set(ids)), "powtorzone id podkategorii"
    assert set(MINUTES_SUB) <= set(ids) and set(MINUTES) == {c["id"] for c in cats}
    cities = [{"id": i, "pl": pl, "en": en, "native": nat, "countryPl": cp, "countryEn": ce, "color": col,
               "center": list(cen), "bbox": list(bb), "tagPl": tp, "tagEn": te}
              for i, pl, en, nat, cp, ce, col, cen, bb, tp, te in CITIES]
    for name_, data in (("taxonomy", cats), ("cities", cities)):
        (out / f"{name_}.json").write_text(json.dumps(data, ensure_ascii=False, indent=1) + "\n", encoding="utf-8")
    print(len(cats), "kategorii,", len(ids), "podkategorii,", len(cities), "miasta")


if __name__ == "__main__":
    main()
