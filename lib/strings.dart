import 'backend.dart';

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
  String get searchCity => _t('Szukaj miasta lub kraju', 'Search city or country');
  String get noCity => _t('Tego miasta jeszcze nie mamy.', 'We don’t have that city yet.');
  String get noPlanYet => _t('Plan jest jeszcze pusty', 'No plan yet');
  String get more => _t('Więcej', 'More');
  String get language => _t('Język', 'Language');
  String get sources => _t('Źródła i licencje', 'Sources and licences');
  String get coverPhotos => _t('Okładki miast', 'City covers');
  String get licenses => _t('Licencje oprogramowania', 'Software licences');
  String photoBy(String by, String license) => _t('Fot. $by, $license', 'Photo: $by, $license');
  String get interests => _t('Co Cię interesuje?', 'What are you into?');
  String get pickSome => _t('Zaznacz coś, co lubisz', 'Pick something you like');
  String showOnMap(int n) => _t('Pokaż na mapie: ${places(n)}', 'Show on map: ${places(n)}');
  String get selectAll => _t('Wszystkie', 'All');
  String get clear => _t('Wyczyść', 'Clear');
  String get explore => _t('Miejsca', 'Places');
  String get plan => _t('Plan', 'Plan');
  String get search => _t('Szukaj miejsca', 'Search places');
  String get nearest => _t('Od najbliższych', 'Nearest first');
  String get nothingFound => _t('Nic nie pasuje do wyszukiwania.', 'Nothing matches your search.');
  String get addToPlan => _t('Dodaj do planu', 'Add to plan');
  String get inPlan => _t('W planie', 'In plan');
  String get beenHere => _t('Byłem tutaj', 'I’ve been here');
  String get visited => _t('Odwiedzone', 'Visited');
  String get navigate => _t('Nawiguj', 'Directions');
  String get website => _t('Strona internetowa', 'Website');
  String get ourPick => _t('Polecane', 'Our pick');
  String get unverified => _t(
    'Położenie tego miejsca jest przybliżone.',
    'The location of this place is approximate.',
  );
  static const _days = {
    'Mo': 'Pn', 'Tu': 'Wt', 'We': 'Śr', 'Th': 'Czw', 'Fr': 'Pt', 'Sa': 'Sob', 'Su': 'Nd', //
    'Jan': 'sty', 'Feb': 'lut', 'Mar': 'mar', 'Apr': 'kwi', 'May': 'maj', 'Jun': 'cze', //
    'Jul': 'lip', 'Aug': 'sie', 'Sep': 'wrz', 'Oct': 'paź', 'Nov': 'lis', 'Dec': 'gru', //
    'PH': 'święta', 'off': 'zamknięte', 'closed': 'zamknięte',
    'sunrise': 'wschód słońca', 'sunset': 'zachód słońca',
  };
  static final _dayWord = RegExp(r'\b(' + _days.keys.join('|') + r')\b');

  /// Zapis godzin z OpenStreetMap w czytelnej postaci, każda reguła w osobnym wierszu.
  String hours(String raw) {
    if (raw.trim() == '24/7') return _t('Całą dobę', 'Open 24 hours');
    final lines = raw.split(RegExp(r'\s*(?:;|\|\|)\s*')).where((line) => line.isNotEmpty).join('\n');
    final spaced = lines.replaceAllMapped(RegExp(r',(?=\S)'), (_) => ', ').replaceAll('-', '–');
    return spaced.replaceAllMapped(
      _dayWord,
      (m) => lang == 'pl' ? _days[m[1]]! : (const {'PH': 'holidays', 'off': 'closed'}[m[1]] ?? m[1]!),
    );
  }

  String get checkHours => _t(
    'Godziny pochodzą z OpenStreetMap i mogą być nieaktualne.',
    'Opening hours come from OpenStreetMap and may be out of date.',
  );
  String get reportMistake => _t('Zgłoś błąd w OpenStreetMap', 'Report a mistake to OpenStreetMap');
  String get rename => _t('Zmień nazwę', 'Rename');
  String get delete => _t('Usuń', 'Delete');
  String get cancel => _t('Anuluj', 'Cancel');
  String get save => _t('Zapisz', 'Save');
  String get close => _t('Zamknij', 'Close');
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
    'Mapa: OpenFreeMap © OpenMapTiles. Dane: © autorzy OpenStreetMap (ODbL). Krótkie opisy: Wikidane (CC0). Zdjęcia: Wikimedia Commons, autor jest podpisany przy każdym zdjęciu.',
    'Map: OpenFreeMap © OpenMapTiles. Data: © OpenStreetMap contributors (ODbL). Short descriptions: Wikidata (CC0). Photos: Wikimedia Commons, credited on each photo.',
  );

  // Profil
  String get profile => _t('Profil', 'Profile');
  String get profileIntro => _t(
    'To podpowiada nowe podróże i trasy we wszystkich miastach.',
    'This shapes new trips and routes in every city.',
  );

  // Konto i oceny
  String get account => _t('Konto', 'Account');
  String get accountWhy => _t(
    'Z kontem możesz oceniać miejsca, mieć kopię podróży i planować ze znajomymi. Bez konta reszta aplikacji działa tak samo.',
    'With an account you can rate places, back up your trips and plan with friends. Everything else works without one.',
  );
  String get createAccount => _t('Załóż konto', 'Create account');
  String get accountOrSignIn => _t('Załóż konto lub zaloguj się', 'Create account or sign in');
  String get withGoogle => _t('Kontynuuj z Google', 'Continue with Google');
  String get orNick => _t('albo tylko z pseudonimem', 'or just with a nickname');
  String get googleWhy => _t(
    'Z Google konto wróci też na nowym telefonie. Dostajemy Twój e‑mail, imię i zdjęcie, ale inni widzą tylko pseudonim.',
    'With Google your account also comes back on a new phone. We receive your email, name and photo, but others only see your nickname.',
  );
  String get pickNick => _t('Wybierz pseudonim', 'Choose a nickname');
  String get linkGoogle => _t('Połącz z Google', 'Connect Google');
  String get googleLinked => _t('Konto połączone z Google', 'Connected to Google');
  String linkedTo(String email) => _t('Połączone z Google: $email', 'Connected to Google: $email');
  String get replaceTitle => _t('To Google ma już konto', 'This Google account is already in use');
  String replaceAsk(String nick) => _t(
    'Przejść na nie? Podróże z tego telefonu przejdą razem z Tobą. Konto „$nick” i jego oceny zostaną usunięte.',
    'Switch to it? Trips on this phone come with you. The account “$nick” and its ratings will be deleted.',
  );
  String get replace => _t('Przejdź', 'Switch');
  String get signOut => _t('Wyloguj', 'Sign out');
  String get signOutAsk => _t(
    'Podróże znikną z tego telefonu, ale zostaną na koncie. Wrócą po zalogowaniu przez Google.',
    'Trips will leave this phone but stay in your account. They come back when you sign in with Google.',
  );
  String get nick => _t('Pseudonim', 'Nickname');
  String get nickHint => _t('3–24 znaki, widoczny przy Twoich ocenach', '3–24 characters, shown next to your ratings');
  String get changeNick => _t('Zmień pseudonim', 'Change nickname');
  String get phoneOnly => _t(
    'Bez Google konto jest tylko w tym telefonie. Po odinstalowaniu aplikacji nie da się go odzyskać.',
    'Without Google the account lives only on this phone. If you uninstall the app, it can’t be recovered.',
  );
  String get rulesTitle => _t('Zasady społeczności', 'Community rules');
  String get rules => _t(
    '• Oceniaj tylko odwiedzone miejsca.\n'
        '• Bez obrażania, gróźb, treści seksualnych i cudzych danych osobowych.\n'
        '• Bez reklam i ocen na zamówienie.\n'
        '• Dodawaj tylko własne zdjęcia i szanuj prywatność innych osób.\n'
        '• Opinie łamiące zasady można zgłaszać. Mogą zostać ukryte, a konto zablokowane.\n\n'
        'Twój pseudonim, oceny i opinie są publiczne. Podróże widzą tylko osoby, które do nich zaprosisz.',
    '• Only rate places you have visited.\n'
        '• No insults, threats, sexual content or other people’s personal data.\n'
        '• No ads or paid reviews.\n'
        '• Only add your own photos and respect other people’s privacy.\n'
        '• Reviews that break the rules can be reported. They may be hidden and the account blocked.\n\n'
        'Your nickname, ratings and reviews are public. Trips are visible only to people you invite.',
  );
  String get acceptRules => _t('Akceptuję zasady', 'I accept the rules');
  String get deleteAccount => _t('Usuń konto', 'Delete account');
  String get deleteAccountAsk => _t(
    'Usunąć konto na zawsze? Znikną Twoje oceny, zdjęcia i kopia podróży na serwerze. Podróże w tym telefonie zostaną.',
    'Delete your account for good? Your ratings, photos and the server copy of your trips will be gone. Trips on this phone stay.',
  );
  String get accountDeleted => _t('Konto usunięte', 'Account deleted');
  String get blockedUsers => _t('Zablokowane osoby', 'Blocked people');
  String get unblock => _t('Odblokuj', 'Unblock');
  String get nobodyBlocked => _t('Nikogo nie blokujesz.', 'You haven’t blocked anyone.');
  String get banned => _t(
    'Konto jest zablokowane za łamanie zasad.',
    'This account is blocked for breaking the rules.',
  );

  String get addPhoto => _t('Dodaj zdjęcie', 'Add photo');
  String get removePhoto => _t('Usuń zdjęcie', 'Remove photo');
  String get openPhoto => _t('Pokaż zdjęcie', 'Show photo');
  String get fromCamera => _t('Zrób zdjęcie', 'Take a photo');
  String get fromGallery => _t('Wybierz z galerii', 'Choose from gallery');
  String get photoHint => _t(
    'Do 3 własnych zdjęć. Zobaczy je każdy. Miejsce i data zapisane w pliku zostaną usunięte.',
    'Up to 3 of your own photos. Everyone will see them. Location and date stored in the file are removed.',
  );
  String get photoUnreadable => _t('Nie udało się odczytać tego zdjęcia.', 'Couldn’t read that photo.');
  String get sending => _t('Wysyłam…', 'Sending…');
  String get ratings => _t('Oceny', 'Ratings');
  String get rate => _t('Oceń to miejsce', 'Rate this place');
  String get editRating => _t('Zmień swoją ocenę', 'Edit your rating');
  String get noRatings => _t('Nikt jeszcze nie ocenił tego miejsca.', 'Nobody has rated this place yet.');
  String get ratingsFailed => _t('Nie udało się wczytać ocen.', 'Couldn’t load ratings.');
  String get opinion => _t('Co warto wiedzieć? (opcjonalnie)', 'What should others know? (optional)');
  String get you => _t('Ty', 'You');
  String get hiddenReview => _t('Ukryta po zgłoszeniach', 'Hidden after reports');
  String get report => _t('Zgłoś opinię', 'Report review');
  String get reported => _t('Zgłoszono. Dziękujemy.', 'Reported. Thank you.');
  String get blockUser => _t('Zablokuj osobę', 'Block this person');
  String get userBlocked => _t('Nie zobaczysz więcej opinii tej osoby.', 'You won’t see this person’s reviews any more.');
  String get topRated => _t('Najlepiej oceniane', 'Top rated');
  String starsOf(int n) => _t('$n na 5 gwiazdek', '$n out of 5 stars');
  String ratingCount(int n) {
    if (lang != 'pl') return n == 1 ? '1 rating' : '$n ratings';
    if (n == 1) return '1 ocena';
    final few = n % 10 >= 2 && n % 10 <= 4 && (n % 100 < 12 || n % 100 > 14);
    return '$n ${few ? 'oceny' : 'ocen'}';
  }

  String reason(String id) => switch (id) {
    'spam' => _t('Reklama lub spam', 'Ad or spam'),
    'offensive' => _t('Obraźliwa lub niebezpieczna', 'Offensive or harmful'),
    'false' => _t('Nieprawdziwa', 'False'),
    _ => _t('Inny powód', 'Other'),
  };

  String tag(String id) => switch (id) {
    'must' => _t('Trzeba zobaczyć', 'Must see'),
    'calm' => _t('Spokojnie', 'Calm'),
    'photo' => _t('Dobre na zdjęcia', 'Great for photos'),
    'rain' => _t('Dobre na deszcz', 'Good in the rain'),
    'kids' => _t('Z dziećmi', 'Good with kids'),
    'cheap' => _t('Tanio', 'Cheap'),
    'pricey' => _t('Drogo', 'Pricey'),
    'crowded' => _t('Tłoczno', 'Crowded'),
    'queue' => _t('Kolejki', 'Queues'),
    'overrated' => _t('Przereklamowane', 'Overrated'),
    _ => id,
  };

  String error(Object e) => switch (e is CloudError ? e.code : '') {
    'offline' => _t('Brak połączenia z serwerem. Spróbuj ponownie później.', 'Can’t reach the server. Try again later.'),
    'google_canceled' => _t('Nie zalogowano przez Google.', 'Google sign-in was not completed.'),
    'google_none' => _t(
      'Telefon nie podał żadnego konta Google. Sprawdź, czy jest dodane w ustawieniach telefonu.',
      'Your phone offered no Google account. Check that one is added in phone settings.',
    ),
    'google_setup' => _t(
      'Logowanie Google nie działa. Szczegóły: ${(e as CloudError).detail ?? ''}',
      'Google sign-in isn’t working. Details: ${e.detail ?? ''}',
    ),
    'photo_failed' => _t(
      'Nie udało się wysłać zdjęcia. Spróbuj ponownie później.',
      'Couldn’t send the photo. Try again later.',
    ),
    'nick_taken' => _t('Ten pseudonim jest już zajęty.', 'That nickname is taken.'),
    'nick_invalid' => _t('Pseudonim musi mieć od 3 do 24 znaków.', 'The nickname needs 3 to 24 characters.'),
    'banned' => banned,
    'too_fast' => _t('Za dużo prób naraz. Odczekaj chwilę.', 'Too many attempts. Wait a moment.'),
    'bad_code' => _t('Nie ma podróży z takim kodem.', 'There’s no trip with that code.'),
    'trip_full' => _t('Ta podróż ma już 20 osób.', 'This trip already has 20 people.'),
    _ => _t('Coś poszło nie tak. Spróbuj ponownie.', 'Something went wrong. Please try again.'),
  };

  // Wspólne podróże
  String get shareTrip => _t('Planuj ze znajomymi', 'Plan with friends');
  String get shareHow => _t(
    'Każda osoba z kodem widzi i zmienia ten sam plan. Zmiany pojawiają się po kilkudziesięciu sekundach.',
    'Everyone with the code sees and edits the same plan. Changes show up within about a minute.',
  );
  String get shareOn => _t('Utwórz kod zaproszenia', 'Create an invite code');
  String get shareOff => _t('Wyłącz kod', 'Turn off the code');
  String get shareOffHint => _t(
    'Osoby, które już dołączyły, zostają.',
    'People who already joined stay.',
  );
  String get copyInvite => _t('Kopiuj zaproszenie', 'Copy invitation');
  String get copied => _t('Skopiowano', 'Copied');
  String invite(String trip, String code) => _t(
    'Planuj ze mną podróż „$trip” w aplikacji Tropy. Na ekranie głównym wybierz „Mam kod od znajomych” i wpisz kod: $code',
    'Plan the trip “$trip” with me in the Tropy app. On the home screen choose “I have a code from friends” and enter the code: $code',
  );
  String get haveCode => _t('Mam kod od znajomych', 'I have a code from friends');
  String get joinTrip => _t('Dołącz do podróży', 'Join a trip');
  String get joinCode => _t('Kod zaproszenia', 'Invite code');
  String get join => _t('Dołącz', 'Join');
  String members(List<String> nicks) => _t('W podróży: ${nicks.join(', ')}', 'On this trip: ${nicks.join(', ')}');
  String get leaveShared => _t(
    'Opuścić tę wspólną podróż? Inni nadal będą ją mieć.',
    'Leave this shared trip? The others will keep it.',
  );
  String get leave => _t('Opuść', 'Leave');

  // Trasa
  // Dni podróży
  String get tripDays => _t('Dni podróży', 'Trip days');
  String get dayCount => _t('Ile dni', 'How many days');
  String get moreDays => _t('Dzień więcej', 'One more day');
  String get fewerDays => _t('Dzień mniej', 'One day less');
  String get firstDay => _t('Pierwszy dzień', 'First day');
  String get noDate => _t('Bez daty', 'No date');
  String get clearDate => _t('Usuń datę', 'Clear date');
  String get arrangeMyself => _t('Podzielę sam', 'I’ll do it myself');
  String get removeDays => _t('Usuń podział na dni', 'Remove days');
  String get arranged => _t('Plan ułożony', 'Plan arranged');
  String get allDays => _t('Wszystko', 'All');
  String day(int n) => _t('Dzień $n', 'Day $n');
  String get noDay => _t('Bez dnia', 'No day');
  String get moveDay => _t('Zmień dzień', 'Change day');
  String get chooseDay => _t('Wybierz dzień', 'Choose a day');
  String get emptyDay => _t('Nic tu jeszcze nie ma.', 'Nothing here yet.');
  String get closedThatDay => _t('Tego dnia zamknięte', 'Closed that day');
  String get longDay => _t('dużo jak na jeden dzień', 'a lot for one day');
  String photoByUser(String nick) => _t('Fot. $nick', 'Photo: $nick');

  String _weekday(DateTime d, {bool short = false}) {
    final names = lang == 'pl'
        ? const ['poniedziałek', 'wtorek', 'środa', 'czwartek', 'piątek', 'sobota', 'niedziela']
        : const ['Monday', 'Tuesday', 'Wednesday', 'Thursday', 'Friday', 'Saturday', 'Sunday'];
    const shortPl = ['pn.', 'wt.', 'śr.', 'czw.', 'pt.', 'sob.', 'niedz.'];
    if (!short) return names[d.weekday - 1];
    return lang == 'pl' ? shortPl[d.weekday - 1] : names[d.weekday - 1].substring(0, 3);
  }

  String _month(int month) => (lang == 'pl'
      ? const [
          'stycznia', 'lutego', 'marca', 'kwietnia', 'maja', 'czerwca', //
          'lipca', 'sierpnia', 'września', 'października', 'listopada', 'grudnia',
        ]
      : const [
          'January', 'February', 'March', 'April', 'May', 'June', //
          'July', 'August', 'September', 'October', 'November', 'December',
        ])[month - 1];

  /// Np. „pt. 1 maja”.
  String shortDate(DateTime d) => '${_weekday(d, short: true)} ${d.day} ${_month(d.month)}';

  /// Np. „piątek, 1 maja 2027”.
  String longDate(DateTime d) => '${_weekday(d)}, ${d.day} ${_month(d.month)} ${d.year}';

  /// Np. „1–4 maja” albo „30 kwietnia – 2 maja”.
  String dateRange(DateTime from, DateTime to) => from == to
      ? '${from.day} ${_month(from.month)}'
      : from.month == to.month && from.year == to.year
      ? '${from.day}–${to.day} ${_month(to.month)}'
      : '${from.day} ${_month(from.month)} – ${to.day} ${_month(to.month)}';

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
  String wholeRoute(int n, {required bool all}) => all
      ? _t('Cała trasa w Mapach Google', 'Whole route in Google Maps')
      : _t('Pierwsze $n miejsc w Mapach Google', 'First $n places in Google Maps');
  String get wholeRouteHint => _t(
    'Mapy Google pokażą całość pieszo. Żeby sprawdzić przejazd komunikacją, dotknij odcinka na liście.',
    'Google Maps will show it all on foot. To check transit, tap a leg in the list.',
  );
  String get openLeg => _t('Otwórz odcinek w Mapach Google', 'Open this leg in Google Maps');
  String nextStop(String name) => _t('Tylko do: $name', 'Only to: $name');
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

  String decimal(double value) => lang == 'pl' ? value.toStringAsFixed(1).replaceAll('.', ',') : value.toStringAsFixed(1);

  String distance(double meters) {
    if (meters < 950) return '${(meters / 50).round() * 50} m';
    final km = (meters / 1000).toStringAsFixed(meters < 9950 ? 1 : 0);
    return '${lang == 'pl' ? km.replaceAll('.', ',') : km} km';
  }

  // ---------- miasto offline ----------

  String get offline => _t('Miasto bez internetu', 'City offline');
  String offlineHow(String city) => _t(
    '$city w telefonie: mapa, Twój plan i zdjęcia zadziałają także bez zasięgu i bez roamingu.',
    '$city on your phone: the map, your plan and photos keep working with no signal and no roaming.',
  );
  String get offlineWorks => _t(
    'Mapa miasta, wszystkie miejsca z opisami i godzinami\nPlan, dni i odhaczanie\nZdjęcia polecanych miejsc i Twojego planu\nTwoja lokalizacja na mapie',
    'The city map and every place with its details and hours\nYour plan, days and check-ins\nPhotos of our picks and your plan\nYour location on the map',
  );
  String get offlineNeeds => _t(
    'Internetu nadal potrzebują: droga ulicami przy nowej trasie, opinie i synchronizacja.',
    'You still need internet for street directions on a new route, reviews and syncing.',
  );
  String get downloadCity => _t('Pobierz', 'Download');
  String downloadSize(int mb) => _t('Pobierz (ok. $mb MB)', 'Download (about $mb MB)');
  String downloading(int percent) => _t('Pobieranie: $percent%', 'Downloading: $percent%');
  String get downloadKeepOpen => _t(
    'Możesz dalej korzystać z aplikacji, tylko jej nie zamykaj.',
    'You can keep using the app, just don’t close it.',
  );
  String get downloadFailed => _t(
    'Nie udało się pobrać miasta. Sprawdź internet i spróbuj jeszcze raz.',
    'Couldn’t download the city. Check your connection and try again.',
  );
  String savedOn(DateTime day, int mb) =>
      _t('Zapisane w telefonie ${longDate(day)}, $mb MB', 'Saved on your phone ${longDate(day)}, $mb MB');
  String get refreshCity => _t('Pobierz najnowszą wersję', 'Download the latest version');
  String get removeCity => _t('Usuń z telefonu', 'Remove from phone');

  // ---------- kolekcje ----------

  String get collections => _t('Kolekcje', 'Collections');
  String foundOf(int found, int all) => _t('$found z $all', '$found of $all');
  String get foundIt => _t('Mam to!', 'Got it!');
  String get closeCollection => _t('Zamknij kolekcję', 'Close collection');
  String get dwarfHunt => _t('Polowanie na krasnale', 'Dwarf hunt');
  String get dwarfHint => _t(
    'Rozglądaj się pod nogami i odhaczaj każdego, którego znajdziesz.',
    'Keep an eye on the ground and check off every one you find.',
  );
  String get cityIcons => _t('Słynne miejsca', 'Famous places');
  String get cityIconsHint => _t('Miejsca, bez których wyjazd się nie liczy.', 'The places that make the trip count.');
  String get cityTastes => _t('Smaki miasta', 'City tastes');
  String get cityTastesHint => _t('Polecane jedzenie i słodycze.', 'Our picks for food and sweets.');
  String get cityViews => _t('Najlepsze widoki', 'Best views');
  String get cityViewsHint => _t('Tarasy, wzgórza, mosty i malownicze zakątki.', 'Decks, hills, bridges and scenic corners.');
  String get cityMuseums => _t('Najlepsze muzea', 'Best museums');
  String get cityMuseumsHint => _t('Muzea i galerie, które warto zobaczyć.', 'Museums and galleries worth your time.');
  String get pokemonHunt => _t('Pokémon i Nintendo', 'Pokémon & Nintendo');
  String get pokemonHint => _t('Sklepy i miejsca dla fanów.', 'Shops and spots for fans.');

  // ---------- głosowanie ----------

  String get voting => _t('Głosowanie', 'Voting');
  String votedSoFar(int mine, int all) => _t('Twoje głosy: $mine z $all', 'Your votes: $mine of $all');
  String get voteCards => _t('Głosuj', 'Vote');
  String get voteResults => _t('Wyniki', 'Results');
  String get voteNo => _t('Nie', 'No');
  String get voteWant => _t('Chcę', 'Want');
  String get voteMust => _t('Koniecznie', 'Must');
  String get voteNone => _t('Bez głosu', 'No vote');
  String get myVote => _t('Twój głos', 'Your vote');
  String get undoVote => _t('Cofnij głos', 'Undo vote');
  String get placeDetails => _t('Szczegóły', 'Details');
  String get votedAll => _t('To wszystko!', 'That’s all!');
  String get votedAllHint => _t(
    'Zobacz wyniki albo przejrzyj jeszcze kilka miejsc.',
    'See the results or go through a few more places.',
  );
  String get moreToVote => _t('Pokaż więcej miejsc', 'Show more places');
  String get nothingToVote => _t(
    'Nie ma czego wybierać. Dodaj zainteresowania podróży, a pokażę pasujące miejsca.',
    'Nothing to pick from. Add interests to this trip and I’ll show matching places.',
  );
  String get noVotes => _t('Nikt jeszcze niczego nie wybrał.', 'Nobody has picked anything yet.');
  String get voteAlone => _t('Na razie głosujesz sam', 'You’re voting alone for now');
  String get voteAloneHint => _t(
    'Zaproś znajomych do podróży. Ich głosy pojawią się tutaj.',
    'Invite friends to this trip. Their votes will show up here.',
  );
  String get inviteFriends => _t('Zaproś znajomych', 'Invite friends');
  String get notVoted => _t('jeszcze nie głosuje', 'hasn’t voted yet');
  String votesCount(int n) {
    if (lang != 'pl') return n == 1 ? '1 vote' : '$n votes';
    if (n == 1) return '1 głos';
    final few = n % 10 >= 2 && n % 10 <= 4 && (n % 100 < 12 || n % 100 > 14);
    return '$n ${few ? 'głosy' : 'głosów'}';
  }

  String get pace => _t('Tempo', 'Pace');
  String get paceSlow => _t('Spokojne', 'Relaxed');
  String get paceNormal => _t('Zwykłe', 'Normal');
  String get paceFast => _t('Intensywne', 'Busy');
  String wishes(int got, int all) => _t('$got z $all życzeń', '$got of $all wishes');

  // ---------- układanie planu ----------

  String get tripTab => _t('Podróż', 'Trip');
  String get makePlan => _t('Ułóż plan', 'Make a plan');
  String get makePlanHint => _t(
    'Rozłożę miejsca na dni: blisko siebie, z obiadem w południe i w podobnym tempie. Najpierw zobaczysz podgląd.',
    'I’ll spread places over days: close together, lunch at noon, an even pace. You’ll see a preview first.',
  );
  String get emptyPlan => _t('Plan jest jeszcze pusty', 'Your plan is empty');
  String get emptyPlanHint => _t(
    'Wybierz miejsca, które Cię ciekawią, a ułożę z nich dni.',
    'Pick places you’re curious about and I’ll turn them into days.',
  );
  String get votesReady => _t('Z głosów można już ułożyć plan', 'Your votes are ready to become a plan');
  String votesReadyHint(int n) => _t(
    'Wybrane w głosowaniu: ${places(n)}. Rozłożę je na dni i najpierw pokażę podgląd.',
    'Picked by voting: ${places(n)}. I’ll spread them over days and show you a preview first.',
  );
  String votesWaiting(int n) =>
      _t('Nowe z głosowania: $n. Dotknij, żeby je dołożyć', 'New from voting: $n. Tap to add them');
  String get keepVoting => _t('Głosuj dalej', 'Keep voting');
  String get startVoting => _t('Wybieraj karta po karcie', 'Pick card by card');
  String get browsePlaces => _t('Przeglądaj listę i mapę', 'Browse the list and map');
  String planSummary(int placed, int count) =>
      _t('${places(placed)} w ${count == 1 ? '1 dniu' : '$count dniach'}', '${places(placed)} over ${days(count)}');
  String get changePlan => _t('Zmień liczbę dni, tempo albo ułóż od nowa', 'Change days or pace, or arrange again');
  String get usePlan => _t('Użyj tego planu', 'Use this plan');
  String get keepDays => _t('Nie ruszaj miejsc, które mają już dzień', 'Don’t move places that already have a day');
  String get mealsPerDay => _t('Najwięcej obiadów i kolacji dziennie', 'Lunches and dinners a day, at most');
  String clock(int minute) => '${minute ~/ 60 % 24}:${(minute % 60).toString().padLeft(2, '0')}';
  String paceUntil(String end, int stops) =>
      _t('Od 10:00 do ok. $end, zwykle do $stops miejsc dziennie', '10:00 to about $end, usually up to $stops places a day');
  String fitsOf(int placed, int all) =>
      placed == all ? _t('Zmieści się wszystko: ${places(all)}', 'Everything fits: ${places(all)}')
      : _t('W dniach zmieści się $placed z $all miejsc', '$placed of $all places fit');
  String get spare => _t('W zapasie', 'Spare places');
  String spareCount(int n) => _t('W zapasie zostanie: $n', 'Left as spares: $n');
  String get spareHint => _t('Nic nie znika: możesz je dołożyć do dnia ikoną kalendarza.', 'Nothing is lost: add them to a day with the calendar icon.');
  String spareReason(String reason, int meals) => switch (reason) {
    'votes' => _t('więcej głosów na „nie”', 'more votes against'),
    'closed' => _t('zamknięte w dniach podróży', 'closed on your days'),
    'meals' => _t(
      meals == 1 ? 'dni mają już swój posiłek' : 'dni mają już po $meals posiłki',
      meals == 1 ? 'each day already has its meal' : 'each day already has $meals meals',
    ),
    'time' => _t('dni są już pełne', 'the days are full'),
    _ => _t('jeszcze nieułożone', 'not arranged yet'),
  };
  String get addToDays => _t('Dołóż do dni', 'Add to days');
  String get mealBreak => _t('Przerwa na jedzenie', 'Meal break');
  String around(String place) => _t('Okolica: $place', 'Around: $place');
  String get howPlanned => _t('Na jakiej podstawie?', 'How does this work?');
  List<String> get howPlannedLines => lang == 'pl'
      ? const [
          'Każdy dzień to jedna okolica, żeby mało chodzić. Nazwa przy dniu to jego najbardziej znane miejsce.',
          'Wszystkie dni są podobnie długie i zaczynają się o 10:00.',
          'Obiad wypada między 12:00 a 14:30, kolacja od 17:30, a bary wieczorem. Dwa posiłki nie idą po sobie.',
          'Z datą omijam dni, w które coś jest zamknięte.',
          'Gdy brakuje czasu, zostają miejsca z największą liczbą głosów, potem polecane i najbardziej znane.',
          'Godziny są orientacyjne: liczę typowy czas wizyty i dojście albo dojazd.',
        ]
      : const [
          'Each day stays in one area to keep walking short. The name next to a day is its best-known place.',
          'All days are similar in length and start at 10:00.',
          'Lunch falls between 12:00 and 14:30, dinner from 17:30, bars in the evening. No two meals in a row.',
          'With a date set, I avoid days when a place is closed.',
          'When time is short, the most voted places stay, then our picks and the best-known ones.',
          'Times are estimates: a typical visit plus walking or transit.',
        ];

  // ---------- zakładka Podróż ----------

  String get friends => _t('Znajomi', 'Friends');
  String get friendsHint => _t('Zaproś, planujcie i głosujcie razem', 'Invite them to plan and vote together');
  String offlineSaved(String city) => _t('$city jest w telefonie', '$city is on your phone');
  String offlineHint(String city, int mb) => _t('Pobierz mapę: $city, ok. $mb MB', 'Download the map: $city, about $mb MB');
  String get noInterests => _t('Nic nie wybrano', 'Nothing selected');
  String get noDaysYet => _t('Jeszcze bez podziału na dni', 'Not split into days yet');
  String days(int n) => _t(n == 1 ? '1 dzień' : '$n dni', n == 1 ? '1 day' : '$n days');
}
