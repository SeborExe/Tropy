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
  String get explore => _t('Odkrywaj', 'Explore');
  String get plan => _t('Mój plan', 'My plan');
  String get search => _t('Szukaj miejsca', 'Search places');
  String get nearest => _t('Od najbliższych', 'Nearest first');
  String get emptyPlan => _t(
    'Plan jest pusty. Przejdź do „Odkrywaj” i dodaj miejsca znacznikiem zakładki.',
    'Your plan is empty. Go to Explore and add places with the bookmark button.',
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
