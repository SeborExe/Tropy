import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../app_state.dart';
import '../photo.dart';

/// Źródła danych, autorzy okładek miast i licencje oprogramowania.
class AboutScreen extends StatelessWidget {
  const AboutScreen({super.key, required this.state});

  final AppState state;

  @override
  Widget build(BuildContext context) {
    final s = state.s;
    final text = Theme.of(context).textTheme;
    final covers = state.catalog.covers;
    return Scaffold(
      appBar: AppBar(title: Text(s.sources)),
      body: ListView(
        padding: EdgeInsets.fromLTRB(20, 4, 20, 24 + MediaQuery.paddingOf(context).bottom),
        children: [
          Text(s.credits, style: text.bodyLarge),
          const SizedBox(height: 24),
          Text(s.coverPhotos, style: text.titleLarge),
          const SizedBox(height: 4),
          for (final city in state.catalog.cities)
            if (covers[city.id] case final cover?)
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: ClipRRect(
                  borderRadius: BorderRadius.circular(10),
                  child: SizedBox.square(dimension: 48, child: CityPhoto(city.id, color: Colors.grey)),
                ),
                title: Text(city.name(state.lang)),
                subtitle: Text('${cover.by}, ${cover.license}'),
                trailing: const Icon(Icons.open_in_new, size: 18),
                onTap: () => launchUrl(cover.page, mode: LaunchMode.externalApplication),
              ),
          const SizedBox(height: 16),
          OutlinedButton(
            onPressed: () => showLicensePage(context: context, applicationName: 'Tropy'),
            child: Text(s.licenses),
          ),
        ],
      ),
    );
  }
}
