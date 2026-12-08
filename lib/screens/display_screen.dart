// « Affichage et accessibilité » (propriétaire, 08/12/2026 : « pousser les limites de
// l'ergonomie, des réglages d'affichage et d'accessibilité ; utiliser les réglages de base de
// l'appareil, police et tout le reste »). Tout suit l'appareil par défaut (thème, taille du texte,
// gras, contraste, animations) ; chaque réglage ici ne peut que RENFORCER celui de l'appareil.
// Aperçu en direct en haut. Les réglages suivent le compte (mêmes que le site) si on est connecté.
import 'dart:io' show Platform, Process, ProcessStartMode;

import 'package:material_ui/material_ui.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:url_launcher/url_launcher.dart';

import '../core/phone_bubble.dart';
import '../core/display.dart';
import '../strings.dart';
import '../theme.dart';
import '../ui/bee.dart';

class DisplayScreen extends StatelessWidget {
  const DisplayScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final p = DisplayScope.maybeOf(context);
    final t = Theme.of(context).textTheme;
    if (p == null) return const SizedBox.shrink();
    Widget section(String title, {String? help}) => Padding(
      padding: const EdgeInsets.fromLTRB(16, 24, 16, 8),
      child: Semantics(
        header: true,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              title,
              style: t.titleMedium?.copyWith(color: goldText(context)),
            ),
            if (help != null) ...[
              const SizedBox(height: 2),
              Text(help, style: t.bodySmall),
            ],
          ],
        ),
      ),
    );
    Widget toggle(
      String key,
      bool value,
      void Function(bool v) set, {
      IconData? icon,
      bool device = false,
    }) => SwitchListTile(
      secondary: icon == null ? null : Icon(icon),
      value: value,
      title: Text(s.t(key)),
      subtitle: Text(
        device
            ? '${s.t('${key}Help')} ${s.t('d_deviceOn')}'
            : s.t('${key}Help'),
      ),
      onChanged: (v) => p.update((x) => set(v)),
    );

    // Réglages actuels de l'appareil (sans ceux de l'application).
    final view = View.of(context);
    final deviceMq = MediaQueryData.fromView(view);
    final deviceScale = deviceMq.textScaler.scale(100).round();

    return Scaffold(
      appBar: AppBar(title: Text(s.t('d_title'))),
      body: ListView(
        padding: const EdgeInsets.only(bottom: 32),
        children: [
          const _Preview(),
          section(s.t('d_deviceNow'), help: s.t('d_deviceNowHelp')),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                _Fact(
                  Icons.format_size,
                  s.t('d_factText', {'n': '$deviceScale'}),
                ),
                _Fact(
                  deviceMq.platformBrightness == Brightness.dark
                      ? Icons.dark_mode
                      : Icons.light_mode,
                  s.t(
                    deviceMq.platformBrightness == Brightness.dark
                        ? 'd_factDark'
                        : 'd_factLight',
                  ),
                ),
                if (deviceMq.boldText)
                  _Fact(Icons.format_bold, s.t('d_factBold')),
                if (deviceMq.highContrast)
                  _Fact(Icons.contrast, s.t('d_factContrast')),
                if (deviceMq.disableAnimations)
                  _Fact(Icons.animation, s.t('d_factMotion')),
                if (deviceMq.accessibleNavigation)
                  _Fact(Icons.record_voice_over, s.t('d_factReader')),
              ],
            ),
          ),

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

          section(s.t('d_textSize'), help: s.t('d_textSizeHelp')),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8),
            child: Row(
              children: [
                const Text('A', style: TextStyle(fontSize: 14)),
                Expanded(
                  child: Slider(
                    key: const Key('d-text-size'),
                    value: p.fontScale.index.toDouble(),
                    max: (FontScale.values.length - 1).toDouble(),
                    divisions: FontScale.values.length - 1,
                    label: '${(fontFactors[p.fontScale]! * 100).round()} %',
                    semanticFormatterCallback: (v) =>
                        '${(fontFactors[FontScale.values[v.round()]]! * 100).round()} %',
                    onChanged: (v) => p.update(
                      (x) => x.fontScale = FontScale.values[v.round()],
                    ),
                  ),
                ),
                const Text('A', style: TextStyle(fontSize: 26)),
              ],
            ),
          ),

          section(s.t('d_font'), help: s.t('d_fontHelp')),
          RadioGroup<FontChoice>(
            groupValue: p.font,
            onChanged: (v) => p.update((x) => x.font = v ?? FontChoice.brand),
            child: Column(
              children: [
                RadioListTile<FontChoice>(
                  value: FontChoice.brand,
                  title: Text(
                    s.t('d_fontBrand'),
                    style: const TextStyle(fontFamily: 'Playfair Display'),
                  ),
                  subtitle: Text(s.t('d_fontBrandHelp')),
                ),
                RadioListTile<FontChoice>(
                  value: FontChoice.readable,
                  title: Text(
                    s.t('d_fontReadable'),
                    style: const TextStyle(fontFamily: 'Atkinson Hyperlegible'),
                  ),
                  subtitle: Text(s.t('d_fontReadableHelp')),
                ),
                RadioListTile<FontChoice>(
                  value: FontChoice.device,
                  title: Text(s.t('d_fontDevice')),
                  subtitle: Text(s.t('d_fontDeviceHelp')),
                ),
              ],
            ),
          ),
          toggle(
            'd_bold',
            p.boldText,
            (v) => p.boldText = v,
            icon: Icons.format_bold,
            device: deviceMq.boldText,
          ),
          toggle(
            'd_spacing',
            p.textSpacing,
            (v) => p.textSpacing = v,
            icon: Icons.format_line_spacing,
          ),

          section(s.t('d_seeing')),
          toggle(
            'd_contrast',
            p.highContrast,
            (v) => p.highContrast = v,
            icon: Icons.contrast,
            device: deviceMq.highContrast,
          ),
          toggle(
            'd_grayscale',
            p.grayscale,
            (v) => p.grayscale = v,
            icon: Icons.filter_b_and_w,
          ),
          toggle(
            'd_underline',
            p.underlineLinks,
            (v) => p.underlineLinks = v,
            icon: Icons.format_underlined,
          ),
          toggle(
            'd_motion',
            p.reducedMotion,
            (v) => p.reducedMotion = v,
            icon: Icons.motion_photos_off_outlined,
            device: deviceMq.disableAnimations,
          ),

          section(s.t('d_touch')),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: SegmentedButton<Density>(
              segments: [
                ButtonSegment(
                  value: Density.compact,
                  label: Text(s.t('d_compact')),
                ),
                ButtonSegment(
                  value: Density.normal,
                  label: Text(s.t('d_normal')),
                ),
                ButtonSegment(
                  value: Density.comfortable,
                  label: Text(s.t('d_comfortable')),
                ),
              ],
              selected: {p.density},
              onSelectionChanged: (v) => p.update((x) => x.density = v.first),
            ),
          ),
          toggle(
            'd_bigTargets',
            p.bigTargets,
            (v) => p.bigTargets = v,
            icon: Icons.touch_app_outlined,
          ),
          toggle(
            'd_focus',
            p.strongFocus,
            (v) => p.strongFocus = v,
            icon: Icons.center_focus_strong_outlined,
          ),
          toggle(
            'd_haptics',
            p.haptics,
            (v) => p.haptics = v,
            icon: Icons.vibration,
          ),
          toggle(
            'd_bubble',
            p.bubble,
            (v) => p.bubble = v,
            icon: Icons.bubble_chart_outlined,
          ),
          if (phoneBubbleSupported)
            SwitchListTile(
              key: const Key('d_phoneBubble'),
              secondary: const Icon(Icons.layers_outlined),
              value: p.phoneBubble,
              title: Text(s.t('d_phoneBubble')),
              subtitle: Text(s.t('d_phoneBubbleHelp')),
              onChanged: (v) async {
                if (v && !await askPhoneBubble()) return;
                p.update((x) => x.phoneBubble = v);
              },
            ),

          section(s.t('d_dataTitle')),
          toggle(
            'd_saver',
            p.dataSaver,
            (v) => p.dataSaver = v,
            icon: Icons.data_saver_on_outlined,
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
            onTap: () => openDeviceSettings(context),
          ),
          ListTile(
            leading: const Icon(Icons.restart_alt),
            title: Text(s.t('d_reset')),
            onTap: p.reset,
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
            child: Text(s.t('d_syncNote'), style: t.bodySmall),
          ),
        ],
      ),
    );
  }
}

/// Aperçu en direct : un titre, un texte, un prix, un bouton et un lien, avec les réglages actuels.
class _Preview extends StatelessWidget {
  const _Preview();
  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final t = Theme.of(context).textTheme;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
      child: Card(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  const BeeMark(size: 28),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(s.t('d_previewTitle'), style: t.titleLarge),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Text(s.t('d_previewBody'), style: t.bodyMedium),
              const SizedBox(height: 8),
              Text(
                '5 500 F CFA',
                style: t.titleMedium?.copyWith(color: goldText(context)),
              ),
              const SizedBox(height: 12),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  FilledButton(
                    onPressed: () {},
                    child: Text(s.t('d_previewButton')),
                  ),
                  TextButton(
                    onPressed: () {},
                    child: Text(s.t('d_previewLink')),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Fact extends StatelessWidget {
  const _Fact(this.icon, this.label);
  final IconData icon;
  final String label;
  @override
  Widget build(BuildContext context) =>
      Chip(avatar: Icon(icon, size: 18), label: Text(label));
}


/// Réglages des accès de l'appareil : ceux de l'application sur téléphone, ceux du système sur
/// ordinateur (permission_handler ne sait pas les ouvrir sur Windows ni Linux).
Future<void> openDeviceSettings(BuildContext context) async {
  final s = S.of(context);
  final messenger = ScaffoldMessenger.maybeOf(context);
  if (Platform.isAndroid || Platform.isIOS) {
    await openAppSettings();
    return;
  }
  messenger?.showSnackBar(SnackBar(content: Text(s.t('d_permissionsDesktop'))));
  final uri = Platform.isWindows
      ? Uri.parse('ms-settings:privacy')
      : Platform.isMacOS
      ? Uri.parse('x-apple.systempreferences:com.apple.preference.security?Privacy')
      : null;
  if (uri != null) {
    await launchUrl(uri);
  } else {
    // Linux : centre de contrôle du bureau (GNOME, KDE…), s'il existe.
    for (final cmd in ['gnome-control-center', 'systemsettings', 'xfce4-settings-manager']) {
      try {
        await Process.start(cmd, ['privacy'], mode: ProcessStartMode.detached);
        return;
      } catch (_) {}
    }
  }
}
