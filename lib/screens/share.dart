import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../app_state.dart';
import '../models.dart';

/// ABCDEFGH -> ABCD-EFGH, żeby łatwiej było przepisać.
String prettyCode(String code) => code.length == 8 ? '${code.substring(0, 4)}-${code.substring(4)}' : code;

Future<void> showShareSheet(BuildContext context, {required AppState state, required Trip trip}) =>
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      builder: (_) => ShareSheet(state: state, trip: trip),
    );

class ShareSheet extends StatefulWidget {
  const ShareSheet({super.key, required this.state, required this.trip});

  final AppState state;
  final Trip trip;

  @override
  State<ShareSheet> createState() => _ShareSheetState();
}

class _ShareSheetState extends State<ShareSheet> {
  bool _busy = false;
  bool _copied = false;
  String? _error;

  Future<void> _share(bool on) async {
    setState(() {
      _busy = true;
      _copied = false;
      _error = null;
    });
    try {
      await widget.state.cloud.share(widget.trip, on: on);
    } on Object catch (e) {
      if (mounted) setState(() => _error = widget.state.s.error(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _copy(String code) async {
    await Clipboard.setData(ClipboardData(text: widget.state.s.invite(widget.trip.name, prettyCode(code))));
    if (mounted) setState(() => _copied = true);
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: widget.state,
    builder: (context, _) {
      final s = widget.state.s;
      final text = Theme.of(context).textTheme;
      final code = widget.trip.code;
      return SingleChildScrollView(
        padding: EdgeInsets.fromLTRB(20, 0, 20, 20 + MediaQuery.paddingOf(context).bottom),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(s.shareTrip, style: text.headlineSmall?.copyWith(fontWeight: FontWeight.w800)),
            const SizedBox(height: 8),
            Text(s.shareHow),
            if (widget.trip.members.length > 1) ...[
              const SizedBox(height: 12),
              Text(s.members(widget.trip.members), style: text.titleSmall),
            ],
            const SizedBox(height: 20),
            if (code != null) ...[
              SelectableText(
                prettyCode(code),
                textAlign: TextAlign.center,
                style: text.displaySmall?.copyWith(fontWeight: FontWeight.w800, letterSpacing: 2),
              ),
              const SizedBox(height: 16),
              FilledButton.icon(
                onPressed: () => _copy(code),
                icon: Icon(_copied ? Icons.check : Icons.copy),
                label: Text(_copied ? s.copied : s.copyInvite),
              ),
              TextButton(onPressed: _busy ? null : () => _share(false), child: Text(s.shareOff)),
              Text(s.shareOffHint, textAlign: TextAlign.center, style: text.bodySmall),
            ] else
              FilledButton.icon(
                onPressed: _busy ? null : () => _share(true),
                icon: const Icon(Icons.group_add_outlined),
                label: Text(s.shareOn),
              ),
            if (_error != null)
              Padding(
                padding: const EdgeInsets.only(top: 12),
                child: Text(_error!, style: TextStyle(color: Theme.of(context).colorScheme.error)),
              ),
          ],
        ),
      );
    },
  );
}

Future<Trip?> showJoinDialog(BuildContext context, AppState state) => showDialog<Trip>(
  context: context,
  builder: (_) => _JoinDialog(state: state),
);

class _JoinDialog extends StatefulWidget {
  const _JoinDialog({required this.state});

  final AppState state;

  @override
  State<_JoinDialog> createState() => _JoinDialogState();
}

class _JoinDialogState extends State<_JoinDialog> {
  final _code = TextEditingController();
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _code.dispose();
    super.dispose();
  }

  Future<void> _join() async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final trip = await widget.state.cloud.join(_code.text);
      if (mounted) Navigator.of(context).pop(trip);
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
    return AlertDialog(
      title: Text(s.joinTrip),
      content: TextField(
        controller: _code,
        autofocus: true,
        autocorrect: false,
        textCapitalization: TextCapitalization.characters,
        onSubmitted: (_) => _join(),
        decoration: InputDecoration(
          labelText: s.joinCode,
          hintText: 'ABCD-2345',
          errorText: _error,
          errorMaxLines: 3,
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.of(context).pop(), child: Text(s.cancel)),
        FilledButton(onPressed: _busy ? null : _join, child: Text(s.join)),
      ],
    );
  }
}
