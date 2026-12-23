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

/// Logowanie Google razem z pytaniem o przejście na istniejące konto.
/// Zwraca false, gdy użytkownik się rozmyślił.
Future<bool> continueWithGoogle(BuildContext context, AppState state) => state.cloud.google(
  replace: () async {
    if (!context.mounted) return false;
    final s = state.s;
    return await showDialog<bool>(
          context: context,
          builder: (context) => AlertDialog(
            title: Text(s.replaceTitle),
            content: Text(s.replaceAsk(state.cloud.account?.nick ?? '')),
            actions: [
              TextButton(onPressed: () => Navigator.of(context).pop(false), child: Text(s.cancel)),
              FilledButton(onPressed: () => Navigator.of(context).pop(true), child: Text(s.replace)),
            ],
          ),
        ) ??
        false;
  },
);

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
  String? _googleError;

  /// Zalogowano przez Google, ale konto nie ma jeszcze pseudonimu.
  bool _needsNick = false;

  @override
  void dispose() {
    _nick.dispose();
    super.dispose();
  }

  Future<void> _google() async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _error = null;
      _googleError = null;
    });
    try {
      final done = await continueWithGoogle(context, widget.state);
      if (!mounted || !done) return;
      if (widget.state.cloud.account != null) {
        Navigator.of(context).pop(true);
      } else {
        setState(() => _needsNick = true);
      }
    } on Object catch (e) {
      if (mounted) setState(() => _googleError = widget.state.s.error(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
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
            _needsNick ? s.pickNick : (_isNew ? s.createAccount : s.changeNick),
            style: text.headlineSmall?.copyWith(fontWeight: FontWeight.w800),
          ),
          if (_isNew && !_needsNick) ...[const SizedBox(height: 8), Text(s.accountWhy)],
          if (_isNew && !_needsNick && widget.state.cloud.hasGoogle) ...[
            const SizedBox(height: 16),
            FilledButton(onPressed: _busy ? null : _google, child: Text(s.withGoogle)),
            const SizedBox(height: 6),
            Text(s.googleWhy, style: text.bodySmall),
            if (_googleError != null)
              Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Text(_googleError!, style: TextStyle(color: Theme.of(context).colorScheme.error)),
              ),
            const SizedBox(height: 20),
            Row(
              children: [
                const Expanded(child: Divider()),
                Padding(padding: const EdgeInsets.symmetric(horizontal: 12), child: Text(s.orNick)),
                const Expanded(child: Divider()),
              ],
            ),
          ],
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
            if (!_needsNick) Text(s.phoneOnly, style: text.bodySmall),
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

  Future<void> _link(BuildContext context) async {
    final s = state.s;
    try {
      final done = await continueWithGoogle(context, state);
      if (!done || !context.mounted) return;
      say(context, s.googleLinked);
      if (state.cloud.account == null) await ensureAccount(context, state);
    } on Object catch (e) {
      if (context.mounted) say(context, s.error(e));
    }
  }

  Future<void> _signOut(BuildContext context) async {
    final s = state.s;
    final sure = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(s.signOut),
        content: Text(s.signOutAsk),
        actions: [
          TextButton(onPressed: () => Navigator.of(context).pop(false), child: Text(s.cancel)),
          FilledButton(onPressed: () => Navigator.of(context).pop(true), child: Text(s.signOut)),
        ],
      ),
    );
    if (sure != true) return;
    try {
      await state.cloud.signOut();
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
    final email = state.cloud.googleEmail;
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
                  FilledButton(onPressed: () => ensureAccount(context, state), child: Text(state.cloud.hasGoogle ? s.accountOrSignIn : s.createAccount)),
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
                    subtitle: Text(account.banned ? s.banned : (email == null ? s.phoneOnly : s.linkedTo(email))),
                  ),
                  if (state.cloud.hasGoogle && email == null)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 6),
                      child: FilledButton(onPressed: () => _link(context), child: Text(s.linkGoogle)),
                    ),
                  Wrap(
                    children: [
                      if (email != null)
                        TextButton(onPressed: () => _signOut(context), child: Text(s.signOut)),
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
