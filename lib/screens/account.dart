import 'package:material_ui/material_ui.dart';

import '../app_state.dart';

/// Pokazuje komunikat na dole ekranu.
void say(BuildContext context, String message) => ScaffoldMessenger.of(context)
  ..hideCurrentSnackBar()
  ..showSnackBar(SnackBar(content: Text(message)));

/// Upewnia się, że użytkownik ma konto, a jeśli nie, proponuje jego założenie.
Future<bool> ensureAccount(BuildContext context, AppState state) async {
  if (state.cloud.account != null) return true;
  return await showModalBottomSheet<bool>(
        context: context,
        isScrollControlled: true,
        useSafeArea: true,
        showDragHandle: true,
        builder: (_) => AccountForm(state: state),
      ) ??
      false;
}

/// Zakładanie konta albo zmiana pseudonimu.
class AccountForm extends StatefulWidget {
  const AccountForm({super.key, required this.state});

  final AppState state;

  @override
  State<AccountForm> createState() => _AccountFormState();
}

class _AccountFormState extends State<AccountForm> {
  late final _nick = TextEditingController(text: widget.state.cloud.account?.nick ?? '');
  late final bool _isNew = widget.state.cloud.account == null;
  late bool _accepted = !_isNew;
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _nick.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (_busy || !_accepted) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await widget.state.cloud.saveNick(_nick.text.trim());
      if (mounted) Navigator.of(context).pop(true);
    } on Object catch (e) {
      if (mounted) setState(() => _error = widget.state.s.error(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.state.s;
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
            _isNew ? s.createAccount : s.changeNick,
            style: text.headlineSmall?.copyWith(fontWeight: FontWeight.w800),
          ),
          if (_isNew) ...[const SizedBox(height: 8), Text(s.accountWhy)],
          const SizedBox(height: 16),
          TextField(
            controller: _nick,
            maxLength: 24,
            autocorrect: false,
            textInputAction: TextInputAction.done,
            decoration: InputDecoration(
              labelText: s.nick,
              helperText: s.nickHint,
              errorText: _error,
              errorMaxLines: 3,
              border: const OutlineInputBorder(),
            ),
          ),
          if (_isNew) ...[
            const SizedBox(height: 12),
            Text(s.rulesTitle, style: text.titleSmall),
            const SizedBox(height: 6),
            Text(s.rules, style: text.bodyMedium),
            CheckboxListTile(
              contentPadding: EdgeInsets.zero,
              controlAffinity: ListTileControlAffinity.leading,
              title: Text(s.acceptRules),
              value: _accepted,
              onChanged: (on) => setState(() => _accepted = on ?? false),
            ),
            Text(s.phoneOnly, style: text.bodySmall),
          ],
          const SizedBox(height: 16),
          FilledButton(
            onPressed: _accepted && !_busy ? _save : null,
            child: _busy
                ? const SizedBox.square(dimension: 20, child: CircularProgressIndicator(strokeWidth: 2))
                : Text(_isNew ? s.createAccount : s.save),
          ),
        ],
      ),
    );
  }
}

/// Sekcja konta na ekranie profilu.
class AccountCard extends StatelessWidget {
  const AccountCard({super.key, required this.state});

  final AppState state;

  Future<void> _edit(BuildContext context) => showModalBottomSheet<bool>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: true,
    builder: (_) => AccountForm(state: state),
  );

  Future<void> _delete(BuildContext context) async {
    final s = state.s;
    final sure = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(s.deleteAccount),
        content: Text(s.deleteAccountAsk),
        actions: [
          TextButton(onPressed: () => Navigator.of(context).pop(false), child: Text(s.cancel)),
          FilledButton(onPressed: () => Navigator.of(context).pop(true), child: Text(s.delete)),
        ],
      ),
    );
    if (sure != true) return;
    try {
      await state.cloud.deleteAccount();
      if (context.mounted) say(context, s.accountDeleted);
    } on Object catch (e) {
      if (context.mounted) say(context, s.error(e));
    }
  }

  Future<void> _blocked(BuildContext context) => showDialog<void>(
    context: context,
    builder: (_) => _BlockedDialog(state: state),
  );

  @override
  Widget build(BuildContext context) {
    final s = state.s;
    final account = state.cloud.account;
    return Card(
      margin: const EdgeInsets.only(bottom: 20),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 8, 8),
        child: account == null
            ? Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(s.account, style: Theme.of(context).textTheme.titleMedium),
                  const SizedBox(height: 6),
                  Text(s.accountWhy),
                  const SizedBox(height: 10),
                  FilledButton(onPressed: () => ensureAccount(context, state), child: Text(s.createAccount)),
                  const SizedBox(height: 6),
                ],
              )
            : Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: CircleAvatar(child: Text(account.nick.characters.first.toUpperCase())),
                    title: Text(account.nick),
                    subtitle: Text(account.banned ? s.banned : s.phoneOnly),
                  ),
                  Wrap(
                    children: [
                      TextButton(onPressed: () => _edit(context), child: Text(s.changeNick)),
                      TextButton(onPressed: () => _blocked(context), child: Text(s.blockedUsers)),
                      TextButton(onPressed: () => _delete(context), child: Text(s.deleteAccount)),
                    ],
                  ),
                ],
              ),
      ),
    );
  }
}

class _BlockedDialog extends StatefulWidget {
  const _BlockedDialog({required this.state});

  final AppState state;

  @override
  State<_BlockedDialog> createState() => _BlockedDialogState();
}

class _BlockedDialogState extends State<_BlockedDialog> {
  late Future<List<({String id, String nick})>> _people = widget.state.cloud.blocked();

  Future<void> _unblock(String id) async {
    try {
      await widget.state.cloud.block(id, on: false);
      if (mounted) setState(() => _people = widget.state.cloud.blocked());
    } on Object catch (e) {
      if (mounted) say(context, widget.state.s.error(e));
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.state.s;
    return AlertDialog(
      title: Text(s.blockedUsers),
      content: FutureBuilder(
        future: _people,
        builder: (context, snapshot) {
          if (snapshot.hasError) return Text(s.error(snapshot.error!));
          final people = snapshot.data;
          if (people == null) {
            return const SizedBox(height: 60, child: Center(child: CircularProgressIndicator()));
          }
          if (people.isEmpty) return Text(s.nobodyBlocked);
          return SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                for (final p in people)
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    title: Text(p.nick),
                    trailing: TextButton(onPressed: () => _unblock(p.id), child: Text(s.unblock)),
                  ),
              ],
            ),
          );
        },
      ),
      actions: [TextButton(onPressed: () => Navigator.of(context).pop(), child: Text(s.close))],
    );
  }
}
