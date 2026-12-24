import 'package:material_ui/material_ui.dart';

import '../app_state.dart';
import '../cloud.dart';
import '../look.dart';
import '../models.dart';
import '../photo.dart';
import '../review_photo.dart';
import 'account.dart';
import 'photo_viewer.dart';

class Stars extends StatelessWidget {
  const Stars(this.value, {super.key, this.size = 18});

  final double value;
  final double size;

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        for (var i = 1; i <= 5; i++)
          Icon(
            value >= i - 0.25
                ? Icons.star
                : value >= i - 0.75
                ? Icons.star_half
                : Icons.star_border,
            size: size,
            color: gold,
          ),
      ],
    ),
  );
}

/// Średnia, etykiety i opinie w szczegółach miejsca.
class ReviewSection extends StatefulWidget {
  const ReviewSection({super.key, required this.state, required this.place, required this.cityId});

  final AppState state;
  final Place place;
  final String cityId;

  @override
  State<ReviewSection> createState() => _ReviewSectionState();
}

class _ReviewSectionState extends State<ReviewSection> {
  List<Review>? _reviews;
  bool _failed = false;

  Cloud get _cloud => widget.state.cloud;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    if (_failed) setState(() => _failed = false);
    try {
      final reviews = await _cloud.reviews(widget.place.id);
      if (mounted) setState(() => _reviews = reviews);
    } on Object catch (e) {
      debugPrint('Opinie: $e');
      if (mounted) setState(() => _failed = true);
    }
  }

  Review? get _mine {
    for (final r in _reviews ?? const <Review>[]) {
      if (r.mine) return r;
    }
    return null;
  }

  Future<void> _rate() async {
    if (!await ensureAccount(context, widget.state) || !mounted) return;
    final saved = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      builder: (_) => ReviewForm(state: widget.state, place: widget.place, cityId: widget.cityId, mine: _mine),
    );
    if (saved == true && mounted) await _load();
  }

  Future<void> _report(Review review) async {
    final s = widget.state.s;
    if (!await ensureAccount(context, widget.state) || !mounted) return;
    final reason = await showDialog<String>(
      context: context,
      builder: (context) => SimpleDialog(
        title: Text(s.report),
        children: [
          for (final id in const ['spam', 'offensive', 'false', 'other'])
            SimpleDialogOption(onPressed: () => Navigator.of(context).pop(id), child: Text(s.reason(id))),
        ],
      ),
    );
    if (reason == null) return;
    await _do(() => _cloud.report(review, widget.place.id, reason), s.reported);
  }

  Future<void> _block(Review review) async {
    if (!await ensureAccount(context, widget.state) || !mounted) return;
    await _do(() => _cloud.block(review.userId), widget.state.s.userBlocked);
  }

  Future<void> _do(Future<void> Function() action, String done) async {
    try {
      await action();
      if (mounted) _tell(done);
      await _load();
    } on Object catch (e) {
      if (mounted) _tell(widget.state.s.error(e));
    }
  }

  /// Pasek na dole byłby zasłonięty przez ten panel, więc pokazujemy okienko.
  void _tell(String message) => showDialog<void>(
    context: context,
    builder: (context) => AlertDialog(
      content: Text(message),
      actions: [TextButton(onPressed: () => Navigator.of(context).pop(), child: const Text('OK'))],
    ),
  );

  @override
  Widget build(BuildContext context) {
    final s = widget.state.s;
    final text = Theme.of(context).textTheme;
    final rating = widget.state.rating(widget.place.id);
    final reviews = _reviews;
    final counts = <String, int>{};
    for (final r in reviews ?? const <Review>[]) {
      for (final t in r.tags) {
        counts[t] = (counts[t] ?? 0) + 1;
      }
    }
    final tags = counts.keys.toList()..sort((a, b) => counts[b]!.compareTo(counts[a]!));
    return Padding(
      padding: const EdgeInsets.only(top: 12, bottom: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Divider(),
          Text(s.ratings, style: text.titleMedium),
          const SizedBox(height: 8),
          if (rating != null)
            Row(
              children: [
                Text(s.decimal(rating.average), style: text.headlineMedium),
                const SizedBox(width: 12),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [Stars(rating.average), Text(s.ratingCount(rating.count), style: text.bodySmall)],
                ),
              ],
            )
          else if (reviews != null && reviews.isEmpty)
            Text(s.noRatings),
          if (tags.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 10),
              child: Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  for (final t in tags.take(6))
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                      decoration: BoxDecoration(
                        color: Theme.of(context).colorScheme.surfaceContainerHighest,
                        borderRadius: BorderRadius.circular(20),
                      ),
                      child: Text('${s.tag(t)} ${counts[t]}', style: text.bodySmall),
                    ),
                ],
              ),
            ),
          const SizedBox(height: 12),
          OutlinedButton.icon(
            onPressed: reviews == null ? null : _rate,
            icon: const Icon(Icons.star_outline),
            label: Text(_mine == null ? s.rate : s.editRating),
          ),
          if (_failed)
            Row(
              children: [
                Expanded(child: Text(s.ratingsFailed)),
                TextButton(onPressed: _load, child: Text(s.retry)),
              ],
            )
          else if (reviews == null)
            const Padding(
              padding: EdgeInsets.all(16),
              child: Center(child: CircularProgressIndicator()),
            ),
          for (final r in reviews ?? const <Review>[]) _review(context, r),
        ],
      ),
    );
  }

  Widget _review(BuildContext context, Review r) {
    final s = widget.state.s;
    final text = Theme.of(context).textTheme;
    final date = '${r.at.day}.${r.at.month.toString().padLeft(2, '0')}.${r.at.year}';
    return Padding(
      padding: const EdgeInsets.only(top: 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  r.mine ? '${r.nick} (${s.you})' : r.nick,
                  style: text.titleSmall,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              Semantics(label: s.starsOf(r.stars), child: Stars(r.stars.toDouble(), size: 15)),
              const SizedBox(width: 8),
              Text(date, style: text.bodySmall),
              if (r.mine)
                const SizedBox(width: 12)
              else
                PopupMenuButton<VoidCallback>(
                  onSelected: (action) => action(),
                  itemBuilder: (_) => [
                    PopupMenuItem(value: () => _report(r), child: Text(s.report)),
                    PopupMenuItem(value: () => _block(r), child: Text(s.blockUser)),
                  ],
                ),
            ],
          ),
          if (r.hidden) Text(s.hiddenReview, style: TextStyle(color: Theme.of(context).colorScheme.error)),
          if (r.body.isNotEmpty) Text(r.body),
          if (r.tags.isNotEmpty) Text(r.tags.map(s.tag).join(' · '), style: text.bodySmall),
          if (r.photos.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final (i, path) in r.photos.indexed)
                    Semantics(
                      button: true,
                      label: s.openPhoto,
                      child: GestureDetector(
                        onTap: () => _showPhotos(r, i),
                        child: _PhotoTile(image: PhotoImage(_cloud.photoUrl(path, small: true)), size: 96),
                      ),
                    ),
                ],
              ),
            ),
        ],
      ),
    );
  }

  void _showPhotos(Review r, int first) => Navigator.of(context).push(
    MaterialPageRoute<void>(
      fullscreenDialog: true,
      builder: (_) => PhotoViewer(
        urls: [for (final path in r.photos) _cloud.photoUrl(path)],
        first: first,
        author: r.nick,
        close: widget.state.s.close,
      ),
    ),
  );
}

/// Kwadratowa miniatura zdjęcia.
class _PhotoTile extends StatelessWidget {
  const _PhotoTile({required this.image, required this.size});

  final ImageProvider image;
  final double size;

  @override
  Widget build(BuildContext context) => ClipRRect(
    borderRadius: BorderRadius.circular(14),
    child: SizedBox.square(
      dimension: size,
      child: Photo(
        image,
        fallback: ColoredBox(
          color: Theme.of(context).colorScheme.surfaceContainerHigh,
          child: Icon(Icons.image_outlined, color: Theme.of(context).colorScheme.outline),
        ),
      ),
    ),
  );
}

/// Wybór zdjęć. Testy podstawiają własny.
typedef PhotoPicker = Future<List<ReviewPhoto>> Function({required bool camera, required int limit});

class ReviewForm extends StatefulWidget {
  const ReviewForm({
    super.key,
    required this.state,
    required this.place,
    required this.cityId,
    this.mine,
    this.pick = pickReviewPhotos,
  });

  final AppState state;
  final Place place;
  final String cityId;
  final Review? mine;
  final PhotoPicker pick;

  @override
  State<ReviewForm> createState() => _ReviewFormState();
}

class _ReviewFormState extends State<ReviewForm> {
  late int _stars = widget.mine?.stars ?? 0;
  late final _body = TextEditingController(text: widget.mine?.body ?? '');
  late final Set<String> _tags = {...?widget.mine?.tags};

  /// Zdjęcia, które już były przy ocenie, i te dopiero wybrane.
  late final List<String> _kept = [...?widget.mine?.photos];
  final List<ReviewPhoto> _added = [];
  bool _picking = false;
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _body.dispose();
    super.dispose();
  }

  Future<void> _addPhotos() async {
    final s = widget.state.s;
    final camera = await showModalBottomSheet<bool>(
      context: context,
      useSafeArea: true,
      showDragHandle: true,
      builder: (context) => Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.photo_camera_outlined),
              title: Text(s.fromCamera),
              onTap: () => Navigator.of(context).pop(true),
            ),
            ListTile(
              leading: const Icon(Icons.photo_library_outlined),
              title: Text(s.fromGallery),
              onTap: () => Navigator.of(context).pop(false),
            ),
          ],
        ),
      ),
    );
    if (camera == null || !mounted) return;
    setState(() {
      _picking = true;
      _error = null;
    });
    try {
      final photos = await widget.pick(camera: camera, limit: maxReviewPhotos - _kept.length - _added.length);
      if (mounted) setState(() => _added.addAll(photos));
    } on Object catch (e) {
      debugPrint('Zdjęcie: $e');
      if (mounted) setState(() => _error = s.photoUnreadable);
    } finally {
      if (mounted) setState(() => _picking = false);
    }
  }

  Widget _photos(BuildContext context) {
    final s = widget.state.s;
    final theme = Theme.of(context);
    Widget tile(ImageProvider image, VoidCallback remove) => Stack(
      children: [
        _PhotoTile(image: image, size: 92),
        Positioned(
          right: 0,
          top: 0,
          child: IconButton(
            tooltip: s.removePhoto,
            iconSize: 18,
            constraints: const BoxConstraints.tightFor(width: 40, height: 40),
            style: IconButton.styleFrom(tapTargetSize: MaterialTapTargetSize.shrinkWrap),
            icon: const CircleAvatar(
              radius: 13,
              backgroundColor: Color(0xB3000000),
              foregroundColor: Colors.white,
              child: Icon(Icons.close, size: 17),
            ),
            onPressed: _busy ? null : () => setState(remove),
          ),
        ),
      ],
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final path in _kept)
              tile(PhotoImage(widget.state.cloud.photoUrl(path, small: true)), () => _kept.remove(path)),
            for (final photo in _added) tile(MemoryImage(photo.small), () => _added.remove(photo)),
            if (_kept.length + _added.length < maxReviewPhotos)
              SizedBox(
                width: 92,
                height: 92,
                child: Material(
                  color: theme.colorScheme.surfaceContainer,
                  borderRadius: BorderRadius.circular(14),
                  clipBehavior: Clip.antiAlias,
                  child: InkWell(
                    onTap: _busy || _picking ? null : _addPhotos,
                    child: _picking
                        ? const Center(child: CircularProgressIndicator())
                        : Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Icon(Icons.add_a_photo_outlined, color: theme.colorScheme.onSurfaceVariant),
                              const SizedBox(height: 6),
                              Text(s.addPhoto, textAlign: TextAlign.center, style: theme.textTheme.bodySmall),
                            ],
                          ),
                  ),
                ),
              ),
          ],
        ),
        const SizedBox(height: 6),
        Text(s.photoHint, style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.onSurfaceVariant)),
      ],
    );
  }

  Future<void> _run(Future<void> Function() action) async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await action();
      if (mounted) Navigator.of(context).pop(true);
    } on Object catch (e) {
      if (mounted) {
        setState(() {
          _busy = false;
          _error = widget.state.s.error(e);
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.state.s;
    final cloud = widget.state.cloud;
    final text = Theme.of(context).textTheme;
    return SingleChildScrollView(
      padding: EdgeInsets.fromLTRB(
        20,
        0,
        20,
        20 + MediaQuery.paddingOf(context).bottom + MediaQuery.viewInsetsOf(context).bottom,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            widget.place.name(widget.state.lang),
            style: text.titleLarge,
          ),
          const SizedBox(height: 8),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              for (var i = 1; i <= 5; i++)
                IconButton(
                  tooltip: s.starsOf(i),
                  iconSize: 40,
                  color: gold,
                  icon: Icon(i <= _stars ? Icons.star : Icons.star_border),
                  onPressed: () => setState(() => _stars = i),
                ),
            ],
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            children: [
              for (final t in reviewTags)
                FilterChip(
                  label: Text(s.tag(t)),
                  selected: _tags.contains(t),
                  // Najwyżej pięć etykiet, żeby coś znaczyły.
                  onSelected: _tags.length >= 5 && !_tags.contains(t)
                      ? null
                      : (on) => setState(() => on ? _tags.add(t) : _tags.remove(t)),
                ),
            ],
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _body,
            maxLength: 600,
            minLines: 2,
            maxLines: 6,
            textCapitalization: TextCapitalization.sentences,
            decoration: InputDecoration(labelText: s.opinion),
          ),
          const SizedBox(height: 4),
          _photos(context),
          if (_error != null)
            Padding(
              padding: const EdgeInsets.only(top: 10),
              child: Text(_error!, style: TextStyle(color: Theme.of(context).colorScheme.error)),
            ),
          const SizedBox(height: 14),
          FilledButton(
            onPressed: _stars == 0 || _busy || _picking
                ? null
                : () => _run(
                    () => cloud.saveReview(
                      widget.place.id,
                      widget.cityId,
                      _stars,
                      _body.text.trim(),
                      _tags.toList(),
                      had: widget.mine?.photos ?? const [],
                      keep: _kept,
                      add: _added,
                    ),
                  ),
            child: Text(_busy && _added.isNotEmpty ? s.sending : s.save),
          ),
          if (widget.mine != null && !widget.mine!.hidden)
            TextButton(
              onPressed: _busy ? null : () => _run(() => cloud.deleteReview(widget.place.id, widget.cityId, photos: widget.mine!.photos)),
              child: Text(s.delete),
            ),
        ],
      ),
    );
  }
}
