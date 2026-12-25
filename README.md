# Tropy

Mapa podróży na Androida: wybierasz miasto i zainteresowania, a z pokazanych miejsc układasz plan i odhaczasz, gdzie już byłeś.

## Pierwszy plik APK (bez instalowania Fluttera)

1. Załóż na GitHubie puste repozytorium, np. `tropy`, bez README.
2. W rozpakowanym folderze projektu uruchom:

   ```
   git init -b main
   git add -A
   git commit -m "Pierwsza wersja"
   git remote add origin https://github.com/TWOJ_LOGIN/tropy.git
   git push -u origin main
   ```

3. W zakładce **Actions** otwórz zadanie „Zbuduj APK”. Gdy się skończy, na dole strony pobierz `tropy-apk`.
4. Rozpakuj archiwum, prześlij `app-release.apk` na telefon i otwórz. Android poprosi o zgodę na instalację spoza sklepu.

Miejsca z OpenStreetMap pobiera osobne zadanie: **Actions → Pobierz miejsca → Run workflow**. Trwa długo, bo publiczny serwer bywa przeciążony. Na koniec samo uruchamia budowanie nowego APK.

Oba zadania zapisują swoje wyniki w repozytorium (miejsca i folder `android/`), więc potem zrób `git pull`. Gdy krok zapisu zgłasza błąd 403, włącz *Settings → Actions → General → Workflow permissions → Read and write*.

## Praca na własnym komputerze

Potrzebne: Flutter 3.50 lub nowszy, Android Studio i Java 21 (wymaga jej biblioteka map).

```
python3 tools/setup_android.py   # tylko gdy nie ma jeszcze folderu android/
flutter pub get
flutter test
flutter run --dart-define-from-file=supabase/public.json
```

## Gdzie co jest

| Plik | Do czego służy |
|---|---|
| `tools/build_taxonomy.py` | Kategorie, podkategorie, reguły OSM i miasta. Tu dodajesz nowe |
| `assets/data/curated.json` | Miejsca polecane ręcznie, z opisem i wskazówką |
| `assets/data/osm/` | Miejsca z OpenStreetMap. Nie edytuj, import je nadpisuje |
| `tools/photos.py` | Zdjęcia miejsc z Wikimedia Commons, podpisy i popularność |
| `tools/heroes.json` | Okładki miast: nazwy plików na Commons |
| `tools/import_osm.py` | Import z OpenStreetMap i sprawdzanie ręcznych współrzędnych |
| `lib/screens/` | Ekrany aplikacji |
| `lib/app_state.dart` | Podróże, profil zainteresowań i ich zapis w telefonie |
| `lib/route_planner.dart` | Algorytm wyznaczania trasy |
| `lib/route_builder.dart` | Dobór miejsc do trasy: zainteresowania, polecane, głód |
| `lib/maps_links.dart` | Adresy do Map Google: cała trasa, następne miejsce, jeden odcinek |
| `lib/street_router.dart` | Drogi ulicami (OSRM) i wyszukiwarka adresów (Photon) |
| `lib/cloud.dart` | Konto, oceny i synchronizacja podróży |
| `lib/backend.dart` | Połączenie z Supabase |
| `supabase/` | Baza: tabele, zasady i ich testy |
| `lib/day_planner.dart` | Rozkładanie planu na dni i godziny |
| `lib/arranger.dart` | Łączy plan i głosy z układaniem dni, tłumaczy, co i czemu zostało w zapasie |
| `lib/offline.dart` | Miasta pobrane na wyjazd: mapa i zdjęcia bez internetu |
| `lib/voting.dart` | Głosowanie: talia miejsc i liczenie głosów |
| `lib/collections.dart` | Kolekcje do odhaczania, np. wrocławskie krasnale |
| `lib/opening_hours.dart` | Czytanie godzin otwarcia z OpenStreetMap |

### Nowe miasto

1. Dopisz wiersz do `CITIES` w `tools/build_taxonomy.py`: nazwa, środek i prostokąt (południe, zachód, północ, wschód).
2. `python3 tools/build_taxonomy.py`
3. `echo "[]" > assets/data/osm/ID_MIASTA.json`
4. Wpisz okładkę w `tools/heroes.json`: nazwa pliku z Wikimedia Commons, najlepiej poziomego.
5. Wyślij zmiany i uruchom **Pobierz miejsca** z pustym polem: pobiorą się tylko miasta bez danych.

Miejsca odświeżysz tym samym zadaniem, wpisując id miast, np. `tokyo kyoto`. Rób to najwyżej co kilka tygodni: publiczny serwer Overpass nie jest przeznaczony do częstych, dużych pobrań.

## Jak działa trasa

- **Z planu**: wybiera podaną liczbę nieodwiedzonych miejsc tak, żeby droga była jak najkrótsza.
- **Odkrywaj**: waży, jak ciekawe jest miejsce (polecane, dobrze opisane, zgodne z profilem i wcześniejszymi planami), i odejmuje czas dojścia. Podobne miejsca pod rząd są mniej warte, między posiłkami jest co najmniej 2,5 godziny, a zamknięte lokale odpadają, jeśli znamy ich godziny.
- Kolejność miejsc liczy się z odległości w linii prostej. Potem aplikacja raz pyta serwer OSRM (FOSSGIS) o drogę ulicami i zapisuje ją z podróżą. Gdy serwer nie odpowie, zostaje prosta linia.
- Start to lokalizacja użytkownika albo wybrany punkt: z mapy, z naszych miejsc lub z wyszukiwarki adresów Photon.
- Przejazdy komunikacją są szacowane, a czas wizyty to typowa wartość dla podkategorii (`MINUTES` w `tools/build_taxonomy.py`).
- Dalej niż 45 km od centrum miasta trasa zaczyna się na środku mapy.

## Konta, oceny i wspólne podróże

Serwerem jest Supabase. Adres i **klucz publiczny** są w `supabase/public.json`; gdy pola są puste, aplikacja działa bez kont. Klucza `secret` ani `service_role` nigdy nie wpisuj do repozytorium.

- Aplikacja nie ma dostępu do tabel, tylko do funkcji z `supabase/migrations`. To one pilnują zasad: kto co może zmienić, limitów i ukrywania zgłoszonych opinii.
- Telefon jest źródłem prawdy. Zmiany w podróży mają znacznik czasu i łączą się miejsce po miejscu, więc dwie osoby mogą planować naraz.
- Nowe zmiany w bazie dopisuj jako kolejny plik w `supabase/migrations`, nie w istniejącym.
- `supabase start && supabase test db` sprawdza zasady na własnym komputerze (potrzebny Docker). To samo robi zadanie **Testy bazy**.

### Miasto bez internetu

Miejsca, opisy i plan są w aplikacji zawsze. `lib/offline.dart` dokłada do nich mapę (kafelki OpenFreeMap do przybliżenia 14, w jasnym i ciemnym stylu) oraz zdjęcia polecanych miejsc i planu. Trzy rzeczy, o których warto pamiętać:

- **Stałe adresy kafelków.** Styl OpenFreeMap odwołuje się do aktualnej wersji mapy, która zmienia się co tydzień. Zapisujemy więc własną kopię stylu z wpisaną wersją. Biblioteka map przyjmuje przy pobieraniu tylko adres http, dlatego aplikacja przez chwilę podaje styl sama, pod adresem 127.0.0.1 (wyjątek w `network_security_config.xml`).
- **Limit 50 MB.** Tyle OpenFreeMap dopuszcza w jednym pobraniu. Rozmiary są w `OFFLINE_MB`, a dla miast, które się nie mieszczą, `OFFLINE_DETAIL` wyznacza środek z dokładną mapą.
- **Nowe miasto** musi mieć wpis w `OFFLINE_MB` (`tools/build_taxonomy.py`).

### Kolekcje

Kolekcja pojawia się sama, gdy miasto ma dość pasujących miejsc (`lib/collections.dart`). Znalezione miejsca są wspólne dla wszystkich podróży do miasta. Krasnale pochodzą z OpenStreetMap (`artwork_type=dwarf`).

### Głosowanie we wspólnej podróży

Każdy głosuje na swoim telefonie: nie, chcę albo koniecznie. Talia (`ballot` w `lib/voting.dart`) jest u wszystkich ta sama: najpierw plan, potem wybory znajomych, na koniec polecane miejsca z zainteresowań podróży. Przy układaniu dni każde kolejne spełnione życzenie tej samej osoby liczy się mniej, a każdy dzień ma mieć coś dla każdego. Głosy są w bazie przy członku podróży (`trip_members.votes`), zmienić można tylko swoje.

### Plan z podziałem na dni

`lib/day_planner.dart` układa każdy dzień jak rozkład jazdy i ocenia go w minutach. Zasady:

- Dzień to jedna okolica: liczy się droga i kara za rozdzielenie sąsiadów.
- Dni są podobnie długie. Start o 10:00, koniec i liczba miejsc zależą od tempa (`Pace`).
- Obiad 12:00–14:30, kolacja 17:30–20:30, bary od 18:30. Dwa posiłki pod rząd kosztują 80 minut, posiłek ponad limit 400. Gdy w dniu nie ma obiadu, wchodzi przerwa na jedzenie.
- Z datą odpadają dni, w które miejsce jest zamknięte.
- Co się nie mieści, zostaje w planie bez dnia. Powód liczy `Arranger.why`.

Układ szuka się, wyjmując losowo część miejsc i wkładając je lepiej (120 prób, zawsze z tym samym ziarnem, więc wynik się powtarza). Numer dnia jest zapisany przy miejscu (`Trip.dayOf`) i synchronizuje się jak reszta planu, a kolejność i godziny (`scheduleDay`) każdy telefon liczy sam z tego samego zestawu miejsc. Tempo i limit posiłków są tylko w telefonie.

### Zdjęcia przy ocenach

Pliki są w publicznym zasobniku `review-photos` w Supabase (**Storage**), w folderze z id autora. Telefon zmniejsza zdjęcie do 1400 pikseli i zapisuje od nowa, więc znika z niego miejsce i data. Darmowy plan daje 1 GB, czyli około 2–3 tysięcy zdjęć.

### Logowanie Google

`GOOGLE_CLIENT_ID` w `supabase/public.json` to identyfikator klienta typu **Web application** z Google Cloud (jawny). Pusty wyłącza przycisk. W tym samym projekcie Google musi być też klient **Android** z nazwą pakietu `app.tropy.tropy` i odciskiem SHA-1 klucza, którym podpisano APK. Klucz testowy:

`E5:D3:43:87:FE:E8:8F:45:41:F3:90:C9:DC:36:AB:AF:34:04:52:52`

Klucz z Google Play będzie miał inny odcisk: wtedy dodaj drugiego klienta Android.

### Moderacja

Opinia zgłoszona przez 3 różne osoby znika sama. Zgłoszenia przejrzysz w Supabase w **Table Editor → reports**. Ręcznie:

- ukrycie albo przywrócenie opinii: pole `hidden` w tabeli `reviews`,
- blokada osoby: pole `banned` w tabeli `profiles`,
- usunięcie zdjęcia: **Storage → review-photos**. Usuń plik i jego miniaturę z końcówką `_s`.

## Import: co trafia do aplikacji

Każda podkategoria ma w mieście do 150 miejsc. Wygrywają te najlepiej opisane w OSM (strona, godziny, wpis w Wikidanych). **To nie jest ranking jakości**, tylko kompletności danych.

`tools/report.md` pokazuje, które ręczne miejsca przesunięto, a które trzeba sprawdzić samemu. Miejsca bez potwierdzonego położenia mają w aplikacji dopisek, że jest ono przybliżone.

## Zdjęcia

W danych jest tylko adres miniatury, autor i licencja. Same zdjęcia aplikacja pobiera z Wikimedia Commons i trzyma w pamięci podręcznej telefonu (do 80 MB). Autor jest podpisany na zdjęciu w szczegółach miejsca, a autorzy okładek w **Profil → Źródła i licencje**. Nie usuwaj tych podpisów: wymagają ich licencje.

Zdjęcie, które nie pasuje do ręcznego miejsca, wyłączysz, dopisując jego id do `SKIP` w `tools/photos.py`.

## Przed publikacją w Google Play

- Wybierz ostateczny identyfikator aplikacji (teraz `app.tropy.tropy` w `android/app/build.gradle.kts`). Po publikacji nie da się go zmienić.
- Sprawdź, czy nazwa „Tropy” jest wolna.
- Utwórz własny klucz podpisu. `tools/test.keystore` jest publiczny i służy tylko do testów.
- **Zmień serwery w `lib/street_router.dart`.** Darmowy serwer dróg FOSSGIS pozwala na jedno zapytanie na sekundę i nie jest dla dużego ruchu, a Photon prosi o umiar. Do testów wystarczą, dla publicznej aplikacji potrzebny jest własny serwer albo plan z kluczem.
- Przygotuj politykę prywatności. Punkt startu i przystanki trafiają na serwer FOSSGIS (Niemcy), a wyszukiwane adresy na serwer Photon. Reszta danych zostaje w telefonie.

## Źródła i licencje

Mapa: OpenFreeMap © OpenMapTiles. Dane: © autorzy OpenStreetMap, licencja ODbL. Krótkie opisy: Wikidane, CC0. Drogi: OSRM na serwerze FOSSGIS. Adresy: Photon (komoot). Informacja o źródłach musi pozostać widoczna w aplikacji.
- Zrób stronę z polityką prywatności i prośbą o usunięcie konta. Google wymaga obu, usuwanie w samej aplikacji już jest.
- Zrób własną kopię bazy: darmowy plan Supabase jej nie obejmuje.
- Dodaj oficjalne logo Google na przycisku logowania, zgodnie z wytycznymi Google.
