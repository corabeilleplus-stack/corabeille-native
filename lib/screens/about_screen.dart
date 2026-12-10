// À propos : versions de l'application et du serveur.
import 'package:material_ui/material_ui.dart';

import '../api.dart';
import '../core/updates.dart';
import '../strings.dart';
import '../ui/legal.dart';
import '../ui/update_banner.dart';
import 'package:go_router/go_router.dart';

class AboutScreen extends StatefulWidget {
  const AboutScreen({super.key, required this.api});
  final Api api;

  @override
  State<AboutScreen> createState() => _AboutScreenState();
}

class _AboutScreenState extends State<AboutScreen> {
  late final Future<String?> _build = _loadBuild();
  late final Future<Map<String, dynamic>> _docs = LegalDocs.load(widget.api).catchError((_) => <String, dynamic>{});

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
          Text(s.t('aboutText'), style: theme.textTheme.bodyLarge),
          // Notre histoire (texte validé, servi par le serveur : identique au site).
          FutureBuilder<Map<String, dynamic>>(
            future: _docs,
            builder: (context, snap) {
              final body = '${(snap.data?['a_propos'] as Map?)?['body'] ?? ''}';
              if (body.isEmpty) return const SizedBox.shrink();
              return Padding(
                padding: const EdgeInsets.only(top: 16),
                child: ExpansionTile(
                  key: const Key('about-story'),
                  tilePadding: EdgeInsets.zero,
                  title: Text(s.t('lg_ourStory'), style: theme.textTheme.titleMedium),
                  children: [MiniMarkdown(body)],
                ),
              );
            },
          ),
          const SizedBox(height: 20),
          Card(
            child: Column(
              children: [
                const UpdateTile(),
                const Divider(height: 1),
                ListTile(
                  key: const Key('about-rules'),
                  leading: const Icon(Icons.policy_outlined),
                  title: Text(s.t('lg_title')),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () => Navigator.of(context).push(
                    MaterialPageRoute<void>(builder: (_) => const LegalIndexScreen()),
                  ),
                ),
                const Divider(height: 1),
                ListTile(
                  leading: const Icon(Icons.auto_stories),
                  title: Text(s.t('g_openGuide')),
                  onTap: () => context.push('/guide'),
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
