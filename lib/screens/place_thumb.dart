import 'package:material_ui/material_ui.dart';

import '../look.dart';
import '../models.dart';
import '../photo.dart';

/// Miniatura miejsca na listach: zdjęcie albo ikona kategorii, z ptaszkiem po odwiedzeniu.
class PlaceThumb extends StatelessWidget {
  const PlaceThumb({
    super.key,
    required this.place,
    required this.category,
    this.travellerPhoto,
    this.visited = false,
    this.size = 60,
  });

  final Place place;
  final PlaceCategory category;
  /// Adres zdjęcia z opinii, gdy miejsce nie ma innego.
  final String? travellerPhoto;
  final bool visited;
  final double size;

  @override
  Widget build(BuildContext context) {
    final brightness = Theme.of(context).brightness;
    final icon = ColoredBox(
      color: tint(category.color, brightness),
      child: Center(
        child: Icon(placeIcon(place, category.id), size: size * 0.42, color: accent(category.color, brightness)),
      ),
    );
    return SizedBox.square(
      dimension: size,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(16),
        child: Stack(
          fit: StackFit.expand,
          children: [
            if (place.photo?.small ?? travellerPhoto case final path?) Photo(PhotoImage(path), fallback: icon) else icon,
            if (visited)
              ColoredBox(
                color: hexColor(visitedColor).withValues(alpha: 0.72),
                child: Icon(Icons.check_rounded, color: Colors.white, size: size * 0.5),
              ),
          ],
        ),
      ),
    );
  }
}

/// Średnia ocen w jednym wierszu.
class RatingLabel extends StatelessWidget {
  const RatingLabel(this.average, this.count, {super.key});

  /// Gotowy tekst, np. „4,5”.
  final String average;
  final int count;

  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      const Icon(Icons.star_rounded, size: 17, color: gold),
      const SizedBox(width: 2),
      Text(average, style: const TextStyle(fontWeight: FontWeight.w700)),
      Text(' ($count)'),
    ],
  );
}
