// À propos : versions de l'application et du serveur.
import 'package:material_ui/material_ui.dart';

import '../api.dart';
import '../core/updates.dart';
import '../strings.dart';
import '../ui/update_banner.dart';
import 'welcome_screen.dart';

class AboutScreen extends StatefulWidget {
  const AboutScreen({super.key, required this.api});
  final Api api;

  @override
  State<AboutScreen> createState() => _AboutScreenState();
}

class _AboutScreenState extends State<AboutScreen> {
  late final Future<String?> _build = _loadBuild();

  Future<String?> _loadBuild() async {
    try {
      return (await widget.api.version()).build;
    } catch (_) {
      return null;
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final theme = Theme.of(context);
    return SafeArea(
      child: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          Center(
            child: Image.asset(
              'assets/brand/logo.png',
              width: 120,
              height: 120,
            ),
          ),
          const SizedBox(height: 16),
          Text(
            'CORABEILLE',
            textAlign: TextAlign.center,
            style: theme.textTheme.headlineMedium,
          ),
          const SizedBox(height: 12),
          Text(s.t('aboutText'), style: theme.textTheme.bodyMedium),
          const SizedBox(height: 8),
          Text(
            s.t('comingSoon'),
            style: theme.textTheme.bodySmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 20),
          Card(
            child: Column(
              children: [
                const UpdateTile(),
                const Divider(height: 1),
                ListTile(
                  leading: const Icon(Icons.slideshow_outlined),
                  title: Text(s.t('replayWelcome')),
                  onTap: () {
                    WelcomeGate.replay(context);
                    Navigator.of(context).maybePop();
                  },
                ),
                const Divider(height: 1),
                ListTile(
                  title: Text(s.t('appVersion')),
                  trailing: const Text(kAppVersion),
                ),
                const Divider(height: 1),
                FutureBuilder<String?>(
                  future: _build,
                  builder: (context, snap) => ListTile(
                    title: Text(s.t('serverVersion')),
                    trailing: Text(snap.data ?? '—'),
                  ),
                ),
                const Divider(height: 1),
                ListTile(
                  title: Text(s.t('server')),
                  trailing: Text(Uri.parse(kServer).host),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
