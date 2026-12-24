import 'package:material_ui/material_ui.dart';

import '../app_state.dart';
import '../look.dart';
import '../models.dart';
import '../strings.dart';

/// Najdłuższa podróż. Tego samego limitu pilnuje baza.
const maxDays = 30;

/// Co zrobić z miejscami po zatwierdzeniu okienka.
enum Arrange { nothing, rest, all }

/// Wynik okienka „Dni podróży”. Zero dni oznacza usunięcie podziału.
class DaysChoice {
  const DaysChoice({required this.count, required this.first, required this.arrange});

  final int count;
  final DateTime? first;
  final Arrange arrange;
}

Future<DaysChoice?> showDaysSheet(BuildContext context, {required AppState state, required Trip trip}) =>
    showModalBottomSheet<DaysChoice>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      builder: (_) => DaysForm(state: state, trip: trip),
    );

class DaysForm extends StatefulWidget {
  const DaysForm({super.key, required this.state, required this.trip});

  final AppState state;
  final Trip trip;

  @override
  State<DaysForm> createState() => _DaysFormState();
}

class _DaysFormState extends State<DaysForm> {
  late int _count = widget.trip.dayCount > 0 ? widget.trip.dayCount : 3;
  late DateTime? _first = widget.trip.firstDay;

  void _done(Arrange arrange, {int? count}) =>
      Navigator.of(context).pop(DaysChoice(count: count ?? _count, first: _first, arrange: arrange));

  @override
  Widget build(BuildContext context) {
    final s = widget.state.s;
    final trip = widget.trip;
    final text = Theme.of(context).textTheme;
    final muted = Theme.of(context).colorScheme.onSurfaceVariant;
    final assigned = trip.plan.any((id) => trip.dayFor(id) != null);
    return SingleChildScrollView(
      padding: EdgeInsets.fromLTRB(20, 0, 20, 20 + MediaQuery.paddingOf(context).bottom),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(s.tripDays, style: text.headlineSmall),
          const SizedBox(height: 6),
          Text(s.daysHint, style: text.bodyMedium?.copyWith(color: muted)),
          const SizedBox(height: 14),
          DayCountField(s: s, count: _count, onChanged: (count) => setState(() => _count = count)),
          const SizedBox(height: 6),
          FirstDayField(s: s, day: _first, onChanged: (day) => setState(() => _first = day)),
          const SizedBox(height: 16),
          if (assigned) ...[
            FilledButton.icon(
              icon: const Icon(Icons.auto_awesome),
              label: Text(s.arrangeRest),
              onPressed: () => _done(Arrange.rest),
            ),
            const SizedBox(height: 8),
            OutlinedButton(onPressed: () => _done(Arrange.all), child: Text(s.arrangeAgain)),
          ] else
            FilledButton.icon(
              icon: const Icon(Icons.auto_awesome),
              label: Text(s.arrange),
              onPressed: () => _done(Arrange.all),
            ),
          const SizedBox(height: 8),
          TextButton(
            onPressed: () => _done(Arrange.nothing),
            child: Text(trip.dayCount > 0 ? s.onlySave : s.arrangeMyself),
          ),
          if (trip.dayCount > 0)
            TextButton(onPressed: () => _done(Arrange.nothing, count: 0), child: Text(s.removeDays)),
        ],
      ),
    );
  }
}

/// Liczba dni z przyciskami minus i plus.
class DayCountField extends StatelessWidget {
  const DayCountField({super.key, required this.s, required this.count, required this.onChanged});

  final Strings s;
  final int count;
  final ValueChanged<int> onChanged;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Row(
      children: [
        Expanded(child: Text(s.dayCount, style: text.titleMedium)),
        IconButton.outlined(
          tooltip: s.fewerDays,
          icon: const Icon(Icons.remove),
          onPressed: count > 1 ? () => onChanged(count - 1) : null,
        ),
        SizedBox(
          width: 48,
          child: Text('$count', textAlign: TextAlign.center, style: text.titleLarge),
        ),
        IconButton.outlined(
          tooltip: s.moreDays,
          icon: const Icon(Icons.add),
          onPressed: count < maxDays ? () => onChanged(count + 1) : null,
        ),
      ],
    );
  }
}

/// Data pierwszego dnia, którą można pominąć.
class FirstDayField extends StatelessWidget {
  const FirstDayField({super.key, required this.s, required this.day, required this.onChanged});

  final Strings s;
  final DateTime? day;
  final ValueChanged<DateTime?> onChanged;

  Future<void> _pick(BuildContext context) async {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final initial = day ?? today;
    final picked = await showDatePicker(
      context: context,
      initialDate: initial,
      firstDate: initial.isBefore(today) ? initial : today,
      lastDate: DateTime(now.year + 3, 12, 31),
      helpText: s.firstDay,
    );
    if (picked != null && context.mounted) onChanged(picked);
  }

  @override
  Widget build(BuildContext context) {
    final first = day;
    return ListTile(
      contentPadding: EdgeInsets.zero,
      title: Text(s.firstDay, style: Theme.of(context).textTheme.titleMedium),
      subtitle: Text(first == null ? s.noDate : s.longDate(first)),
      trailing: first == null
          ? const Icon(Icons.calendar_month_outlined)
          : IconButton(tooltip: s.clearDate, icon: const Icon(Icons.close), onPressed: () => onChanged(null)),
      onTap: () => _pick(context),
    );
  }
}

/// Kółko z numerem dnia w jego kolorze.
class DayBadge extends StatelessWidget {
  const DayBadge(this.day, {super.key, this.radius = 15});

  final int day;
  final double radius;

  @override
  Widget build(BuildContext context) => CircleAvatar(
    radius: radius,
    backgroundColor: hexColor(dayColor(day)),
    foregroundColor: Colors.white,
    child: Text('$day', style: TextStyle(fontSize: radius * 0.95, fontWeight: FontWeight.w800)),
  );
}

/// Wybór dnia. Zwraca 0 dla „Bez dnia”, a null, gdy użytkownik się rozmyśli.
Future<int?> pickDay(BuildContext context, {required AppState state, required Trip trip, int? current}) {
  final s = state.s;
  return showModalBottomSheet<int>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: true,
    builder: (context) => ConstrainedBox(
      constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(context).height * 0.7),
      child: ListView(
        shrinkWrap: true,
        padding: EdgeInsets.only(bottom: 12 + MediaQuery.paddingOf(context).bottom),
        children: [
          for (var day = 1; day <= trip.dayCount; day++)
            ListTile(
              leading: DayBadge(day),
              title: Text(s.day(day)),
              subtitle: Text(
                [
                  if (trip.dateOf(day) case final DateTime date) s.shortDate(date),
                  s.places(trip.plan.where((id) => trip.dayFor(id) == day).length),
                ].join(' · '),
              ),
              trailing: day == current ? const Icon(Icons.check) : null,
              onTap: () => Navigator.of(context).pop(day),
            ),
          ListTile(
            leading: CircleAvatar(
              radius: 15,
              backgroundColor: Theme.of(context).colorScheme.surfaceContainerHighest,
              foregroundColor: Theme.of(context).colorScheme.onSurface,
              child: const Icon(Icons.remove, size: 18),
            ),
            title: Text(s.noDay),
            trailing: current == null ? const Icon(Icons.check) : null,
            onTap: () => Navigator.of(context).pop(0),
          ),
        ],
      ),
    ),
  );
}

/// Zmienia dzień jednego miejsca.
Future<void> changeDay(BuildContext context, {required AppState state, required Trip trip, required Place place}) async {
  final day = await pickDay(context, state: state, trip: trip, current: trip.dayFor(place.id));
  if (day != null) state.assignDays(trip, {place.id: day == 0 ? null : day});
}
