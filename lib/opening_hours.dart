/// Czyta typowe zapisy opening_hours z OpenStreetMap, np. „Mo-Fr 09:00-18:00; Sa 10:00-15:00”.
///
/// Zapisy z miesiącami, świętami czy komentarzami są pomijane: lepiej nie wiedzieć,
/// niż twierdzić na pewno, że coś jest zamknięte.
class OpeningHours {
  OpeningHours._(this._week);

  static OpeningHours? parse(String? text) {
    if (text == null) return null;
    final value = text.trim();
    if (value == '24/7') return OpeningHours._(List.generate(7, (_) => [(0, _day)]));
    final week = List.generate(7, (_) => <(int, int)>[]);
    // Przecinek przed nazwą dnia, ale po godzinie, też zaczyna nową regułę.
    final rules = value.replaceAllMapped(_commaRule, (m) => '${m[1]};').split(';');
    var any = false;
    for (final rule in rules) {
      final text = rule.trim();
      if (text.isEmpty) continue;
      final match = _rule.firstMatch(text);
      if (match == null) return null;
      final days = _days(match[1]);
      final hours = match[2]!;
      final spans = <(int, int)>[];
      if (hours != 'off' && hours != 'closed') {
        for (final span in _span.allMatches(hours)) {
          final from = int.parse(span[1]!) * 60 + int.parse(span[2]!);
          var to = int.parse(span[3]!) * 60 + int.parse(span[4]!);
          if (to <= from) to += _day;
          spans.add((from, to));
        }
      }
      for (final d in days) {
        week[d] = spans;
      }
      any = true;
    }
    return any ? OpeningHours._(week) : null;
  }

  static const _day = 24 * 60;
  static const _names = ['Mo', 'Tu', 'We', 'Th', 'Fr', 'Sa', 'Su'];
  static final _commaRule = RegExp(r'(\d\d:\d\d)\s*,(?=\s*(?:Mo|Tu|We|Th|Fr|Sa|Su|PH))');
  static final _rule = RegExp(
    r'^((?:(?:Mo|Tu|We|Th|Fr|Sa|Su|PH)(?:\s*-\s*(?:Mo|Tu|We|Th|Fr|Sa|Su))?\s*,?\s*)*)'
    r'(off|closed|\d{1,2}:\d\d\s*-\s*\d{1,2}:\d\d(?:\s*,\s*\d{1,2}:\d\d\s*-\s*\d{1,2}:\d\d)*)$',
  );
  static final _span = RegExp(r'(\d{1,2}):(\d\d)\s*-\s*(\d{1,2}):(\d\d)');
  static final _dayRange = RegExp(r'(Mo|Tu|We|Th|Fr|Sa|Su|PH)(?:\s*-\s*(Mo|Tu|We|Th|Fr|Sa|Su))?');

  static Set<int> _days(String? text) {
    if (text == null || text.trim().isEmpty) return {0, 1, 2, 3, 4, 5, 6};
    final days = <int>{};
    for (final m in _dayRange.allMatches(text)) {
      final from = _names.indexOf(m[1]!);
      if (from < 0) continue; // PH: święta
      final to = m[2] == null ? from : _names.indexOf(m[2]!);
      for (var d = from; ; d = (d + 1) % 7) {
        days.add(d);
        if (d == to) break;
      }
    }
    return days;
  }

  final List<List<(int, int)>> _week;

  /// Czy tego dnia tygodnia miejsce w ogóle się otwiera.
  bool isOpenOn(DateTime date) => _week[date.weekday - 1].isNotEmpty;

  bool isOpen(DateTime at) {
    final day = at.weekday - 1;
    final minute = at.hour * 60 + at.minute;
    bool within(int d, int m) => _week[d].any((s) => s.$1 <= m && m < s.$2);
    // Drugi warunek: lokal otwarty wczoraj wieczorem i zamykany po północy.
    return within(day, minute) || within((day + 6) % 7, minute + _day);
  }
}
