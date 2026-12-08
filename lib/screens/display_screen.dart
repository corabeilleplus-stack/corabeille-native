// « Affichage et accessibilité » (comme le panneau Affichage du site) et réglages de l'appareil :
// thème, taille du texte avec aperçu, contraste renforcé, mouvement réduit, économie de données,
// liens soulignés, langue, puis autorisations (ouvrir les réglages du système) et guide.
import 'package:material_ui/material_ui.dart';
import 'package:permission_handler/permission_handler.dart';

import '../core/display.dart';
import '../strings.dart';
import '../theme.dart';

class DisplayScreen extends StatelessWidget {
  const DisplayScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final p = DisplayScope.maybeOf(context);
    final t = Theme.of(context).textTheme;
    if (p == null) return const SizedBox.shrink();
    Widget section(String title) => Padding(
      padding: const EdgeInsets.fromLTRB(16, 20, 16, 8),
      child: Text(
        title,
        style: t.titleMedium?.copyWith(color: goldText(context)),
      ),
    );
    return Scaffold(
      appBar: AppBar(title: Text(s.t('d_title'))),
      body: ListView(
        children: [
          section(s.t('d_theme')),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: SegmentedButton<ThemePref>(
              segments: [
                ButtonSegment(
                  value: ThemePref.system,
                  label: Text(s.t('d_system')),
                  icon: const Icon(Icons.brightness_auto),
                ),
                ButtonSegment(
                  value: ThemePref.light,
                  label: Text(s.t('d_light')),
                  icon: const Icon(Icons.light_mode),
                ),
                ButtonSegment(
                  value: ThemePref.dark,
                  label: Text(s.t('d_dark')),
                  icon: const Icon(Icons.dark_mode),
                ),
              ],
              selected: {p.theme},
              onSelectionChanged: (v) => p.update((x) => x.theme = v.first),
            ),
          ),
          section(s.t('d_textSize')),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: SegmentedButton<FontScale>(
              segments: [
                ButtonSegment(
                  value: FontScale.small,
                  label: Text(
                    'A',
                    style: const TextStyle(fontSize: 13),
                    semanticsLabel: s.t('d_small'),
                  ),
                ),
                ButtonSegment(
                  value: FontScale.normal,
                  label: Text(
                    'A',
                    style: const TextStyle(fontSize: 16),
                    semanticsLabel: s.t('d_normal'),
                  ),
                ),
                ButtonSegment(
                  value: FontScale.large,
                  label: Text(
                    'A',
                    style: const TextStyle(fontSize: 19),
                    semanticsLabel: s.t('d_large'),
                  ),
                ),
                ButtonSegment(
                  value: FontScale.xlarge,
                  label: Text(
                    'A',
                    style: const TextStyle(fontSize: 22),
                    semanticsLabel: s.t('d_xlarge'),
                  ),
                ),
              ],
              selected: {p.fontScale},
              onSelectionChanged: (v) => p.update((x) => x.fontScale = v.first),
            ),
          ),
          Padding(
            padding: const EdgeInsets.all(16),
            child: Card(
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Text(s.t('d_preview')),
              ),
            ),
          ),
          section(s.t('d_access')),
          SwitchListTile(
            value: p.highContrast,
            title: Text(s.t('d_contrast')),
            subtitle: Text(s.t('d_contrastHelp')),
            onChanged: (v) => p.update((x) => x.highContrast = v),
          ),
          SwitchListTile(
            value: p.reducedMotion,
            title: Text(s.t('d_motion')),
            subtitle: Text(s.t('d_motionHelp')),
            onChanged: (v) => p.update((x) => x.reducedMotion = v),
          ),
          SwitchListTile(
            value: p.underlineLinks,
            title: Text(s.t('d_underline')),
            onChanged: (v) => p.update((x) => x.underlineLinks = v),
          ),
          SwitchListTile(
            value: p.dataSaver,
            title: Text(s.t('d_saver')),
            subtitle: Text(s.t('d_saverHelp')),
            onChanged: (v) => p.update((x) => x.dataSaver = v),
          ),
          section(s.t('d_language')),
          RadioGroup<String?>(
            groupValue: p.language,
            onChanged: (v) => p.update((x) => x.language = v),
            child: Column(
              children: [
                RadioListTile<String?>(
                  value: null,
                  title: Text(s.t('d_langDevice')),
                ),
                const RadioListTile<String?>(
                  value: 'fr',
                  title: Text('Français'),
                ),
                const RadioListTile<String?>(
                  value: 'en',
                  title: Text('English'),
                ),
              ],
            ),
          ),
          section(s.t('d_device')),
          ListTile(
            leading: const Icon(
              Icons.settings_applications_outlined,
              color: Brand.gold,
            ),
            title: Text(s.t('d_permissions')),
            subtitle: Text(s.t('d_permissionsHelp')),
            trailing: const Icon(Icons.open_in_new),
            onTap: () => openAppSettings(),
          ),
          ListTile(
            leading: const Icon(Icons.restart_alt),
            title: Text(s.t('d_reset')),
            onTap: p.reset,
          ),
          const SizedBox(height: 24),
        ],
      ),
    );
  }
}
