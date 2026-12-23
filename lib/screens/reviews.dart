import 'package:material_ui/material_ui.dart';

import '../app_state.dart';
import '../cloud.dart';
import '../models.dart';
import 'account.dart';

const _gold = Color(0xFFE8A400);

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
            color: _gold,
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
          Text(s.ratings, style: text.titleMedium?.copyWith(fontWeight: FontWeight.w800)),
          const SizedBox(height: 8),
          if (rating != null)
            Row(
              children: [
                Text(s.decimal(rating.average), style: text.headlineMedium?.copyWith(fontWeight: FontWeight.w800)),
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
        ],
      ),
    );
  }
}

class ReviewForm extends StatefulWidget {
  const ReviewForm({super.key, required this.state, required this.place, required this.cityId, this.mine});

  final AppState state;
  final Place place;
  final String cityId;
  final Review? mine;

  @override
  State<ReviewForm> createState() => _ReviewFormState();
}

class _ReviewFormState extends State<ReviewForm> {
  late int _stars = widget.mine?.stars ?? 0;
  late final _body = TextEditingController(text: widget.mine?.body ?? '');
  late final Set<String> _tags = {...?widget.mine?.tags};
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _body.dispose();
    super.dispose();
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
            style: text.titleLarge?.copyWith(fontWeight: FontWeight.w800),
          ),
          const SizedBox(height: 8),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              for (var i = 1; i <= 5; i++)
                IconButton(
                  tooltip: s.starsOf(i),
                  iconSize: 40,
                  color: _gold,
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
            decoration: InputDecoration(labelText: s.opinion, border: const OutlineInputBorder()),
          ),
          if (_error != null) Text(_error!, style: TextStyle(color: Theme.of(context).colorScheme.error)),
          const SizedBox(height: 8),
          FilledButton(
            onPressed: _stars == 0 || _busy
                ? null
                : () => _run(
                    () => cloud.saveReview(widget.place.id, widget.cityId, _stars, _body.text.trim(), _tags.toList()),
                  ),
            child: Text(s.save),
          ),
          if (widget.mine != null && !widget.mine!.hidden)
            TextButton(
              onPressed: _busy ? null : () => _run(() => cloud.deleteReview(widget.place.id, widget.cityId)),
              child: Text(s.delete),
            ),
        ],
      ),
    );
  }
}
