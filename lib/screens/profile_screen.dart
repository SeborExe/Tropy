import 'package:material_ui/material_ui.dart';

import '../app_state.dart';
import 'about_screen.dart';
import 'account.dart';
import 'interest_picker.dart';

/// Zainteresowania użytkownika. Każda zmiana zapisuje się od razu.
class ProfileScreen extends StatelessWidget {
  const ProfileScreen({super.key, required this.state});

  final AppState state;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: state,
    builder: (context, _) => Scaffold(
      appBar: AppBar(title: Text(state.s.profile)),
      body: SafeArea(
        top: false,
        child: InterestPicker(
          state: state,
          selected: state.interests,
          onChanged: (value) => state.setInterests({...value}),
          header: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (state.cloud.enabled) AccountCard(state: state),
              Card(
                child: Column(
                  children: [
                    ListTile(
                      leading: const Icon(Icons.translate),
                      title: Text(state.s.language),
                      trailing: SegmentedButton<String>(
                        showSelectedIcon: false,
                        segments: const [
                          ButtonSegment(value: 'pl', label: Text('PL')),
                          ButtonSegment(value: 'en', label: Text('EN')),
                        ],
                        selected: {state.lang},
                        onSelectionChanged: (_) => state.toggleLang(),
                      ),
                    ),
                    ListTile(
                      leading: const Icon(Icons.info_outline),
                      title: Text(state.s.sources),
                      trailing: const Icon(Icons.chevron_right),
                      onTap: () => Navigator.of(context).push(
                        MaterialPageRoute<void>(builder: (_) => AboutScreen(state: state)),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 28),
              Text(state.s.editInterests, style: Theme.of(context).textTheme.titleLarge),
              const SizedBox(height: 4),
              Text(
                state.s.profileIntro,
                style: TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant),
              ),
            ],
          ),
        ),
      ),
    ),
  );
}
