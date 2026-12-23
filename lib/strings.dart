/// Teksty interfejsu po polsku i angielsku.
class Strings {
  const Strings(this.lang);

  final String lang;

  String _t(String pl, String en) => lang == 'pl' ? pl : en;

  String get where => _t('Dokąd jedziesz?', 'Where are you going?');
  String get intro => _t(
    'Wybierz miasto i to, co lubisz. Pokażemy Ci miejsca, a Ty ułożysz z nich plan.',
    'Pick a city and what you love. We show you the places, you turn them into a plan.',
  );
  String get myTrips => _t('Moje podróże', 'My trips');
  String get noTrips => _t(
    'Tu pojawią się Twoje podróże. Zacznij od wybrania miasta.',
    'Your trips will show up here. Start by picking a city.',
  );
  String get interests => _t('Co Cię interesuje?', 'What are you into?');
  String get pickSome => _t('Zaznacz coś, co lubisz', 'Pick something you like');
  String showOnMap(int n) => _t('Pokaż na mapie: ${places(n)}', 'Show on map: ${places(n)}');
  String get selectAll => _t('Wszystkie', 'All');
  String get clear => _t('Wyczyść', 'Clear');
  String get explore => _t('Miejsca', 'Places');
  String get plan => _t('Plan', 'Plan');
  String get search => _t('Szukaj miejsca', 'Search places');
  String get nearest => _t('Od najbliższych', 'Nearest first');
  String get emptyPlan => _t(
    'Plan jest pusty. Przejdź do zakładki „Miejsca” i dodaj miejsca znacznikiem zakładki.',
    'Your plan is empty. Go to Places and add places with the bookmark button.',
  );
  String get nothingFound => _t('Nic nie pasuje do wyszukiwania.', 'Nothing matches your search.');
  String get addToPlan => _t('Dodaj do planu', 'Add to plan');
  String get inPlan => _t('W planie', 'In plan');
  String get beenHere => _t('Byłem tutaj', 'I’ve been here');
  String get visited => _t('Odwiedzone', 'Visited');
  String get navigate => _t('Nawiguj', 'Directions');
  String get tip => _t('Wskazówka', 'Tip');
  String get website => _t('Strona internetowa', 'Website');
  String get ourPick => _t('Polecane', 'Our pick');
  String get unverified => _t(
    'Położenie tego miejsca jest przybliżone.',
    'The location of this place is approximate.',
  );
  String get checkHours => _t(
    'Godziny pochodzą z OpenStreetMap i mogą być nieaktualne.',
    'Opening hours come from OpenStreetMap and may be out of date.',
  );
  String get reportMistake => _t('Zgłoś błąd w OpenStreetMap', 'Report a mistake to OpenStreetMap');
  String get rename => _t('Zmień nazwę', 'Rename');
  String get delete => _t('Usuń', 'Delete');
  String get cancel => _t('Anuluj', 'Cancel');
  String get save => _t('Zapisz', 'Save');
  String get undo => _t('Cofnij', 'Undo');
  String get tripName => _t('Nazwa podróży', 'Trip name');
  String get tripDeleted => _t('Usunięto podróż', 'Trip deleted');
  String get editInterests => _t('Zainteresowania', 'Interests');
  String get myLocation => _t('Moja lokalizacja', 'My location');
  String get noLocation => _t(
    'Nie udało się ustalić lokalizacji. Sprawdź, czy GPS jest włączony, a aplikacja ma do niego dostęp.',
    'Couldn’t get your location. Check that GPS is on and the app is allowed to use it.',
  );
  String get cannotOpen => _t('Nie udało się otworzyć linku.', 'Couldn’t open the link.');
  String get dataFailed => _t('Nie udało się wczytać danych aplikacji.', 'Couldn’t load the app data.');
  String get credits => _t(
    'Mapa: OpenFreeMap © OpenMapTiles. Dane: © autorzy OpenStreetMap (ODbL). Krótkie opisy: Wikidane (CC0).',
    'Map: OpenFreeMap © OpenMapTiles. Data: © OpenStreetMap contributors (ODbL). Short descriptions: Wikidata (CC0).',
  );

  // Profil
  String get profile => _t('Moje zainteresowania', 'My interests');
  String get profileIntro => _t(
    'To podpowiada nowe podróże i trasy we wszystkich miastach.',
    'This shapes new trips and routes in every city.',
  );

  // Trasa
  String get route => _t('Trasa', 'Route');
  String get planRoute => _t('Wyznacz trasę', 'Plan a route');
  String get routeEmpty => _t(
    'Ułożę kolejność miejsc z Twojego planu albo sam dobiorę coś w okolicy, zaczynając od miejsca, w którym jesteś.',
    'I’ll order the places from your plan or pick something nearby, starting from where you are.',
  );
  String fromPlan(int n) => _t('Z planu ($n)', 'From plan ($n)');
  String get discover => _t('Odkrywaj', 'Discover');
  String get fromPlanHint => _t(
    'Wybiorę z planu miejsca, które najlepiej leżą po drodze.',
    'I’ll pick the places from your plan that fit best along the way.',
  );
  String get discoverHint => _t(
    'Dobiorę miejsca do Twoich zainteresowań i ułożę je po kolei.',
    'I’ll match places to your interests and put them in order.',
  );
  String get noPlanLeft => _t(
    'W planie nie ma nieodwiedzonych miejsc.',
    'There are no unvisited places in your plan.',
  );
  String get howMany => _t('Ile miejsc', 'How many places');
  String get howLong => _t('Ile masz czasu', 'How much time you have');
  String get noLimit => _t('Bez limitu', 'No limit');
  String get eating => _t('Jedzenie', 'Food');
  String get eatSkip => _t('Bez', 'Skip');
  String get eatOnWay => _t('Po drodze', 'On the way');
  String get eatFirst => _t('Najpierw', 'First');
  String get hungry => _t('Jestem głodny', 'I’m hungry');
  String get hungryHint => _t('Zacznij od jedzenia', 'Start with food');
  String get startFrom => _t('Start', 'Start');
  String get startMe => _t('Moja lokalizacja', 'My location');
  String get startMap => _t('Środek mapy', 'Map centre');
  String get startChosen => _t('Wybrany punkt', 'Chosen point');
  String get mapPoint => _t('Punkt na mapie', 'Point on the map');
  String get chooseStart => _t('Skąd zaczynasz?', 'Where do you start?');
  String get changePoint => _t('Zmień punkt', 'Change point');
  String get searchAddress => _t('Hotel, stacja, adres lub miejsce', 'Hotel, station, address or place');
  String get moveMap => _t('Przesuń mapę, żeby ustawić punkt.', 'Move the map to set the point.');
  String get startHere => _t('Zacznij tutaj', 'Start here');
  String tooFar(String city) => _t('Za daleko od miasta $city', 'Too far from $city');
  String get searchFailed => _t(
    'Nie udało się wyszukać adresu. Sprawdź internet albo ustaw punkt na mapie.',
    'Address search failed. Check your connection or set the point on the map.',
  );
  String farAway(String city) => _t(
    'Jesteś daleko od miasta $city, więc trasa zaczyna się na środku mapy. Inny start ustawisz w „Zmień”.',
    'You’re far from $city, so the route starts at the map centre. Pick another start under Change.',
  );
  String get startsAtMap => _t(
    'Nie znam Twojej lokalizacji, więc trasa zaczyna się na środku mapy.',
    'I don’t know your location, so the route starts at the map centre.',
  );
  String get noRoute => _t(
    'Nic nie pasuje. Daj więcej czasu albo dodaj zainteresowania.',
    'Nothing fits. Allow more time or add interests.',
  );
  String get fewerStops => _t(
    'W tym czasie zmieści się mniej miejsc.',
    'Fewer places fit in that time.',
  );
  String get change => _t('Zmień', 'Change');
  String get another => _t('Inna trasa', 'Another');
  String get addAll => _t('Do planu', 'To plan');
  String get wholeRoute => _t('Cała trasa w Mapach Google', 'Whole route in Google Maps');
  String nextStop(String name) => _t('Prowadź: $name', 'Go to: $name');
  String get routeDone => _t('Trasa ukończona!', 'Route finished!');
  String get remove => _t('Usuń z trasy', 'Remove from route');
  String get maybeClosed => _t('może być zamknięte', 'may be closed');
  String get streetsReady => _t(
    'Linia prowadzi ulicami. Cienka oznacza odcinek, który szybciej pokonasz komunikacją. Czasy zwiedzania i przejazdów są szacunkowe.',
    'The line follows the streets. Where it is thin, transit is faster. Visit and ride times are estimates.',
  );
  String get streetsLoading => _t('Szukam drogi ulicami…', 'Finding the way along streets…');
  String get streetsFailed => _t(
    'Nie udało się pobrać drogi, więc linia łączy miejsca w prostej, a czasy są szacunkowe.',
    'Couldn’t load the streets, so the line connects places directly and times are estimates.',
  );
  String get retry => _t('Spróbuj ponownie', 'Try again');
  String get routingCredit => _t(
    'Drogi: OSRM na serwerze FOSSGIS, dane © autorzy OpenStreetMap. Popraw mapę',
    'Routing: OSRM on the FOSSGIS server, data © OpenStreetMap contributors. Fix the map',
  );
  String walk(String time, String distance) => _t('$time pieszo, $distance', '$time walk, $distance');
  String transit(String time, String distance) =>
      _t('ok. $time komunikacją, $distance', 'about $time by transit, $distance');
  String visit(int minutes) => _t('ok. ${duration(minutes)}', 'about ${duration(minutes)}');

  String duration(int minutes) {
    final h = minutes ~/ 60;
    final m = minutes % 60;
    if (h == 0) return '$m min';
    return m == 0 ? '$h h' : '$h h $m min';
  }

  String visitedOf(int done, int all) => _t('Odwiedzone: $done z $all', '$done of $all visited');

  String places(int n) {
    if (lang != 'pl') return n == 1 ? '1 place' : '$n places';
    if (n == 1) return '1 miejsce';
    final few = n % 10 >= 2 && n % 10 <= 4 && (n % 100 < 12 || n % 100 > 14);
    return '$n ${few ? 'miejsca' : 'miejsc'}';
  }

  String distance(double meters) {
    if (meters < 950) return '${(meters / 50).round() * 50} m';
    final km = (meters / 1000).toStringAsFixed(meters < 9950 ? 1 : 0);
    return '${lang == 'pl' ? km.replaceAll('.', ',') : km} km';
  }
}
