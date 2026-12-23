import 'package:material_ui/material_ui.dart';

import '../app_state.dart';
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
          header: Text(state.s.profileIntro),
        ),
      ),
    ),
  );
}
