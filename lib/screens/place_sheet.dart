import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../app_state.dart';
import '../look.dart';
import '../models.dart';
import '../opening_hours.dart';
import '../photo.dart';
import '../route_builder.dart';
import 'days.dart';
import 'place_thumb.dart';
import 'reviews.dart';

Future<void> showPlaceSheet(
  BuildContext context, {
  required AppState state,
  required Trip trip,
  required Place place,
  double? distance,
}) => showModalBottomSheet<void>(
  context: context,
  isScrollControlled: true,
  useSafeArea: true,
  showDragHandle: true,
  builder: (_) => ListenableBuilder(
    listenable: state,
    builder: (context, _) => PlaceDetails(state: state, trip: trip, place: place, distance: distance),
  ),
);

class PlaceDetails extends StatelessWidget {
  const PlaceDetails({super.key, required this.state, required this.trip, required this.place, this.distance});

  final AppState state;
  final Trip trip;
  final Place place;
  final double? distance;

  Future<void> _launch(BuildContext context, Uri uri) async {
    final messenger = ScaffoldMessenger.of(context);
    var ok = false;
    try {
      ok = await launchUrl(uri, mode: LaunchMode.externalApplication);
    } on Object catch (e) {
      debugPrint('Link: $e');
    }
    if (!ok) messenger.showSnackBar(SnackBar(content: Text(state.s.cannotOpen)));
  }

  Uri get _directions => Uri.https('www.google.com', '/maps/dir/', {
    'api': '1',
    'destination': mapsTarget(place, state.catalog.city(trip.cityId)!),
  });

  @override
  Widget build(BuildContext context) {
    final s = state.s;
    final lang = state.lang;
    final text = Theme.of(context).textTheme;
    final sub = state.catalog.mainSub(place, trip.subs);
    final category = state.catalog.categoryOf(sub);
    final planned = trip.plan.contains(place.id);
    final visited = trip.visited.contains(place.id);
    final name = place.name(lang);
    final web = place.web;
    final wiki = place.wiki(lang);
    final phone = place.phone;
    final rating = state.rating(place.id);
    final scheme = Theme.of(context).colorScheme;
    return SingleChildScrollView(
      padding: EdgeInsets.fromLTRB(20, 0, 20, 24 + MediaQuery.paddingOf(context).bottom),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (place.photo case final photo?) ...[
            _photo(
              context,
              photo.path,
              category,
              s.photoBy(photo.by, photo.license),
              onCredit: () => _launch(context, photo.page),
            ),
            const SizedBox(height: 16),
          ] else if (state.cloud.placePhoto(place) case final url?) ...[
            _photo(context, url, category, s.photoByUser(rating?.photoBy ?? '')),
            const SizedBox(height: 16),
          ],
          Row(
            children: [
              Icon(placeIcon(place, category.id), color: accent(category.color, Theme.of(context).brightness), size: 20),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  [
                    for (final id in place.subs) state.catalog.subs[id]!.name(lang),
                    if (distance != null) s.distance(distance!),
                  ].join(' · '),
                  style: text.bodyMedium?.copyWith(color: scheme.onSurfaceVariant),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(name, style: text.headlineSmall),
          if (place.local case final String local when local != name)
            Text(local, style: text.bodyMedium?.copyWith(color: scheme.onSurfaceVariant)),
          if (rating != null) ...[
            const SizedBox(height: 8),
            Align(
              alignment: AlignmentDirectional.centerStart,
              child: RatingLabel(s.decimal(rating.average), rating.count),
            ),
          ],
          if (place.desc(lang) case final String desc) ...[
            const SizedBox(height: 12),
            Text(desc, style: text.bodyLarge),
          ],
          if (place.tip(lang) case final String tip) ...[
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: scheme.surfaceContainerLow,
                borderRadius: BorderRadius.circular(16),
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Icon(Icons.lightbulb_outline, color: gold, size: 22),
                  const SizedBox(width: 12),
                  Expanded(child: Text(tip, style: text.bodyMedium)),
                ],
              ),
            ),
          ],
          const SizedBox(height: 16),
          FilledButton.icon(
            onPressed: () => state.togglePlan(trip, place),
            icon: Icon(planned ? Icons.bookmark : Icons.bookmark_add_outlined),
            label: Text(planned ? s.inPlan : s.addToPlan),
          ),
          if (planned && trip.dayCount > 0) _day(context),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: () => state.toggleVisited(trip, place),
                  icon: Icon(visited ? Icons.check_circle : Icons.check_circle_outline),
                  label: Text(visited ? s.visited : s.beenHere),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: () => _launch(context, _directions),
                  icon: const Icon(Icons.directions_outlined),
                  label: Text(s.navigate),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          if (place.address case final String address) _row(Icons.place_outlined, address),
          if (place.hours case final String hours)
            _row(Icons.schedule, s.hours(hours), note: s.checkHours),
          if (phone != null)
            _row(Icons.phone_outlined, phone, onTap: () => _launch(context, Uri(scheme: 'tel', path: phone))),
          if (web != null) _row(Icons.public, s.website, note: Uri.tryParse(web)?.host, onTap: () => _open(context, web)),
          if (wiki != null) _row(Icons.menu_book_outlined, 'Wikipedia', onTap: () => _open(context, wiki)),
          if (!place.verified) _row(Icons.info_outline, s.unverified),
          if (state.cloud.enabled) ReviewSection(state: state, place: place, cityId: trip.cityId),
          if (!place.curated)
            _row(
              Icons.flag_outlined,
              s.reportMistake,
              onTap: () => _launch(
                context,
                Uri.parse('https://www.openstreetmap.org/note/new#map=18/${place.lat}/${place.lng}'),
              ),
            ),
        ],
      ),
    );
  }

  /// Dzień, na który zaplanowano miejsce.
  Widget _day(BuildContext context) {
    final s = state.s;
    final day = trip.dayFor(place.id);
    final date = day == null ? null : trip.dateOf(day);
    final closed = date != null && OpeningHours.parse(place.hours)?.isOpenOn(date) == false;
    return ListTile(
      contentPadding: EdgeInsets.zero,
      leading: day == null ? const Icon(Icons.today_outlined) : DayBadge(day),
      title: Text(
        day == null ? s.chooseDay : [s.day(day), if (date != null) s.shortDate(date)].join(' · '),
      ),
      subtitle: closed
          ? Text(s.closedThatDay, style: TextStyle(color: Theme.of(context).colorScheme.error))
          : null,
      trailing: const Icon(Icons.chevron_right),
      onTap: () => changeDay(context, state: state, trip: trip, place: place),
    );
  }

  Widget _photo(BuildContext context, String path, PlaceCategory category, String credit, {VoidCallback? onCredit}) {
    final brightness = Theme.of(context).brightness;
    return ClipRRect(
      borderRadius: BorderRadius.circular(20),
      child: SizedBox(
        height: 220,
        child: Stack(
          fit: StackFit.expand,
          children: [
            Photo(
              PhotoImage(path),
              fallback: ColoredBox(
                color: tint(category.color, brightness),
                child: Icon(categoryIcon(category.id), size: 56, color: accent(category.color, brightness)),
              ),
            ),
            Positioned(
              right: 8,
              bottom: 8,
              left: 8,
              child: Align(
                alignment: Alignment.bottomRight,
                child: GestureDetector(
                  onTap: onCredit,
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                    decoration: BoxDecoration(
                      color: const Color(0x99000000),
                      borderRadius: BorderRadius.circular(9),
                    ),
                    child: Text(
                      credit,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(color: Colors.white, fontSize: 11),
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  void _open(BuildContext context, String url) {
    final uri = Uri.tryParse(url);
    if (uri != null) _launch(context, uri);
  }

  Widget _row(IconData icon, String title, {String? note, VoidCallback? onTap}) => ListTile(
    contentPadding: EdgeInsets.zero,
    leading: Icon(icon),
    title: Text(title),
    subtitle: note == null ? null : Text(note),
    trailing: onTap == null ? null : const Icon(Icons.open_in_new, size: 18),
    onTap: onTap,
  );
}
