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

/// Sections de la page, dans l'ordre.
const kDisplaySections = ['appearance', 'text', 'seeing', 'touch', 'language', 'data', 'device'];

/// Organisation selon l'appareil (propriétaire, 10/12/2026) : téléphone, une liste compacte
/// avec une barre de rubriques en haut ; tablette, des cartes sur deux colonnes ; ordinateur,
/// un menu permanent à gauche et la rubrique choisie à droite.
class DisplayScreen extends StatefulWidget {
  const DisplayScreen({super.key, this.section});

  /// Rubrique à ouvrir directement (depuis « Moi » : apparence, langue…).
  final String? section;
  @override
  State<DisplayScreen> createState() => _DisplayScreenState();
}

class _DisplayScreenState extends State<DisplayScreen> {
  late String _active = kDisplaySections.contains(widget.section) ? widget.section! : 'appearance';
  final _keys = {for (final k in kDisplaySections) k: GlobalKey()};

  @override
  void initState() {
    super.initState();
    if (widget.section != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _jump(_active, animate: false));
    }
  }

  void _jump(String k, {bool animate = true}) {
    setState(() => _active = k);
    final c = _keys[k]?.currentContext;
    if (c != null) {
      Scrollable.ensureVisible(c, duration: animate ? const Duration(milliseconds: 280) : Duration.zero, alignment: 0.02);
    }
  }

  IconData _icon(String k) => switch (k) {
    'appearance' => Icons.palette_outlined,
    'text' => Icons.text_fields,
    'seeing' => Icons.visibility_outlined,
    'touch' => Icons.touch_app_outlined,
    'language' => Icons.translate,
    'data' => Icons.data_saver_on_outlined,
    _ => Icons.smartphone,
  };

  String _title(S s, String k) => switch (k) {
    'appearance' => s.t('me_appearance'),
    'text' => s.t('d_secText'),
    'seeing' => s.t('d_seeing'),
    'touch' => s.t('d_touch'),
    'language' => s.t('d_language'),
    'data' => s.t('d_dataTitle'),
    _ => s.t('d_device'),
  };

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final p = DisplayScope.maybeOf(context);
    final t = Theme.of(context).textTheme;
    if (p == null) return const SizedBox.shrink();
    Widget toggle(
      String key,
      bool value,
      void Function(bool v) set, {
      IconData? icon,
      bool device = false,
    }) => SwitchListTile(
      dense: true,
      visualDensity: VisualDensity.compact,
      secondary: icon == null ? null : Icon(icon, size: 22),
      value: value,
      title: Text(s.t(key)),
      subtitle: Text(
        device ? '${s.t('${key}Help')} ${s.t('d_deviceOn')}' : s.t('${key}Help'),
        maxLines: 3,
        overflow: TextOverflow.ellipsis,
      ),
      onChanged: (v) => p.update((x) => set(v)),
    );
    Widget sub(String title, {String? help}) => Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title, style: t.labelLarge),
          if (help != null) Text(help, style: t.bodySmall),
        ],
      ),
    );
    Widget pad(Widget w) => Padding(padding: const EdgeInsets.fromLTRB(16, 4, 16, 8), child: w);

    // Réglages actuels de l'appareil (sans ceux de l'application).
    final view = View.of(context);
    final deviceMq = MediaQueryData.fromView(view);
    final deviceScale = deviceMq.textScaler.scale(100).round();

    List<Widget> body(String k) => switch (k) {
      'appearance' => [
        sub(s.t('d_theme')),
        pad(
          SegmentedButton<ThemePref>(
            segments: [
              ButtonSegment(value: ThemePref.system, label: Text(s.t('d_system')), icon: const Icon(Icons.brightness_auto)),
              ButtonSegment(value: ThemePref.light, label: Text(s.t('d_light')), icon: const Icon(Icons.light_mode)),
              ButtonSegment(value: ThemePref.dark, label: Text(s.t('d_dark')), icon: const Icon(Icons.dark_mode)),
            ],
            selected: {p.theme},
            onSelectionChanged: (v) => p.update((x) => x.theme = v.first),
          ),
        ),
        sub(s.t('d_deviceNow'), help: s.t('d_deviceNowHelp')),
        pad(
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              _Fact(Icons.format_size, s.t('d_factText', {'n': '$deviceScale'})),
              _Fact(
                deviceMq.platformBrightness == Brightness.dark ? Icons.dark_mode : Icons.light_mode,
                s.t(deviceMq.platformBrightness == Brightness.dark ? 'd_factDark' : 'd_factLight'),
              ),
              if (deviceMq.boldText) _Fact(Icons.format_bold, s.t('d_factBold')),
              if (deviceMq.highContrast) _Fact(Icons.contrast, s.t('d_factContrast')),
              if (deviceMq.disableAnimations) _Fact(Icons.animation, s.t('d_factMotion')),
              if (deviceMq.accessibleNavigation) _Fact(Icons.record_voice_over, s.t('d_factReader')),
            ],
          ),
        ),
      ],
      'text' => [
        sub(s.t('d_textSize'), help: s.t('d_textSizeHelp')),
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
                  semanticFormatterCallback: (v) => '${(fontFactors[FontScale.values[v.round()]]! * 100).round()} %',
                  onChanged: (v) => p.update((x) => x.fontScale = FontScale.values[v.round()]),
                ),
              ),
              const Text('A', style: TextStyle(fontSize: 26)),
            ],
          ),
        ),
        sub(s.t('d_font'), help: s.t('d_fontHelp')),
        RadioGroup<FontChoice>(
          groupValue: p.font,
          onChanged: (v) => p.update((x) => x.font = v ?? FontChoice.brand),
          child: Column(
            children: [
              RadioListTile<FontChoice>(
                dense: true,
                value: FontChoice.brand,
                title: Text(s.t('d_fontBrand'), style: const TextStyle(fontFamily: 'Playfair Display')),
                subtitle: Text(s.t('d_fontBrandHelp')),
              ),
              RadioListTile<FontChoice>(
                dense: true,
                value: FontChoice.readable,
                title: Text(s.t('d_fontReadable'), style: const TextStyle(fontFamily: 'Atkinson Hyperlegible')),
                subtitle: Text(s.t('d_fontReadableHelp')),
              ),
              RadioListTile<FontChoice>(
                dense: true,
                value: FontChoice.device,
                title: Text(s.t('d_fontDevice')),
                subtitle: Text(s.t('d_fontDeviceHelp')),
              ),
            ],
          ),
        ),
        toggle('d_bold', p.boldText, (v) => p.boldText = v, icon: Icons.format_bold, device: deviceMq.boldText),
        toggle('d_spacing', p.textSpacing, (v) => p.textSpacing = v, icon: Icons.format_line_spacing),
      ],
      'seeing' => [
        toggle('d_contrast', p.highContrast, (v) => p.highContrast = v, icon: Icons.contrast, device: deviceMq.highContrast),
        toggle('d_grayscale', p.grayscale, (v) => p.grayscale = v, icon: Icons.filter_b_and_w),
        toggle('d_underline', p.underlineLinks, (v) => p.underlineLinks = v, icon: Icons.format_underlined),
        toggle('d_motion', p.reducedMotion, (v) => p.reducedMotion = v, icon: Icons.motion_photos_off_outlined, device: deviceMq.disableAnimations),
      ],
      'touch' => [
        pad(
          SegmentedButton<Density>(
            segments: [
              ButtonSegment(value: Density.compact, label: Text(s.t('d_compact'))),
              ButtonSegment(value: Density.normal, label: Text(s.t('d_normal'))),
              ButtonSegment(value: Density.comfortable, label: Text(s.t('d_comfortable'))),
            ],
            selected: {p.density},
            onSelectionChanged: (v) => p.update((x) => x.density = v.first),
          ),
        ),
        toggle('d_bigTargets', p.bigTargets, (v) => p.bigTargets = v, icon: Icons.touch_app_outlined),
        toggle('d_focus', p.strongFocus, (v) => p.strongFocus = v, icon: Icons.center_focus_strong_outlined),
        toggle('d_haptics', p.haptics, (v) => p.haptics = v, icon: Icons.vibration),
        toggle('d_bubble', p.bubble, (v) => p.bubble = v, icon: Icons.bubble_chart_outlined),
        if (phoneBubbleSupported)
          SwitchListTile(
            key: const Key('d_phoneBubble'),
            dense: true,
            secondary: const Icon(Icons.layers_outlined, size: 22),
            value: p.phoneBubble,
            title: Text(s.t('d_phoneBubble')),
            subtitle: Text(s.t('d_phoneBubbleHelp')),
            onChanged: (v) async {
              if (v && !await askPhoneBubble()) return;
              p.update((x) => x.phoneBubble = v);
            },
          ),
      ],
      'language' => [
        RadioGroup<String?>(
          groupValue: p.language,
          onChanged: (v) => p.update((x) => x.language = v),
          child: Column(
            children: [
              RadioListTile<String?>(dense: true, value: null, title: Text(s.t('d_langDevice'))),
              const RadioListTile<String?>(dense: true, value: 'fr', title: Text('Français')),
              const RadioListTile<String?>(dense: true, value: 'en', title: Text('English')),
            ],
          ),
        ),
      ],
      'data' => [toggle('d_saver', p.dataSaver, (v) => p.dataSaver = v, icon: Icons.data_saver_on_outlined)],
      _ => [
        ListTile(
          dense: true,
          leading: Icon(Icons.settings_applications_outlined, color: goldText(context)),
          title: Text(s.t('d_permissions')),
          subtitle: Text(s.t('d_permissionsHelp')),
          trailing: const Icon(Icons.open_in_new, size: 20),
          onTap: () => openDeviceSettings(context),
        ),
        ListTile(
          dense: true,
          leading: const Icon(Icons.restart_alt),
          title: Text(s.t('d_reset')),
          onTap: p.reset,
        ),
        pad(Text(s.t('d_syncNote'), style: t.bodySmall)),
      ],
    };

    Widget card(String k) => Padding(
      key: _keys[k],
      padding: const EdgeInsets.only(bottom: 4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 6),
            child: Semantics(
              header: true,
              child: Row(
                children: [
                  Icon(_icon(k), size: 18, color: goldText(context)),
                  const SizedBox(width: 8),
                  // Revue des écrans (29/12/2026) : le titre passe à la ligne au lieu de déborder.
                  Expanded(child: Text(_title(s, k), style: t.titleSmall?.copyWith(color: goldText(context)))),
                ],
              ),
            ),
          ),
          Card(
            key: Key('d-sec-$k'),
            margin: const EdgeInsets.symmetric(horizontal: 12),
            clipBehavior: Clip.antiAlias,
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: body(k)),
          ),
        ],
      ),
    );

    return Scaffold(
      appBar: AppBar(title: Text(s.t('d_title'))),
      body: LayoutBuilder(
        builder: (context, c) {
          // Ordinateur : menu permanent + rubrique active.
          if (c.maxWidth >= 1000) {
            return Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                SizedBox(
                  width: 260,
                  child: ListView(
                    padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 8),
                    children: [
                      for (final k in kDisplaySections)
                        ListTile(
                          key: Key('d-nav-$k'),
                          dense: true,
                          selected: _active == k,
                          selectedTileColor: Brand.gold.withValues(alpha: 0.14),
                          selectedColor: goldText(context),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(Radii.m)),
                          leading: Icon(_icon(k)),
                          title: Text(_title(s, k)),
                          onTap: () => setState(() => _active = k),
                        ),
                    ],
                  ),
                ),
                VerticalDivider(width: 1, color: Theme.of(context).colorScheme.outlineVariant),
                Expanded(
                  child: ListView(
                    padding: const EdgeInsets.fromLTRB(12, 8, 12, 32),
                    children: [
                      if (_active == 'appearance') const _Preview(),
                      card(_active),
                    ],
                  ),
                ),
              ],
            );
          }
          // Tablette : cartes sur deux colonnes.
          if (c.maxWidth >= 700) {
            final left = <Widget>[], right = <Widget>[];
            for (var i = 0; i < kDisplaySections.length; i++) {
              (i.isEven ? left : right).add(card(kDisplaySections[i]));
            }
            return SingleChildScrollView(
              padding: const EdgeInsets.only(bottom: 32),
              child: Column(
                children: [
                  const _Preview(),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 4),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(child: Column(children: left)),
                        Expanded(child: Column(children: right)),
                      ],
                    ),
                  ),
                ],
              ),
            );
          }
          // Téléphone : barre de rubriques, puis la liste compacte.
          return Column(
            children: [
              SizedBox(
                // 48 points de cible tactile + marges (norme du propriétaire, 10/12/2026).
                height: 64,
                child: ListView(
                  scrollDirection: Axis.horizontal,
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                  children: [
                    for (final k in kDisplaySections)
                      Padding(
                        padding: const EdgeInsets.only(right: 8),
                        child: ChoiceChip(
                          key: Key('d-chip-$k'),
                          avatar: Icon(_icon(k), size: 18),
                          label: Text(_title(s, k)),
                          selected: _active == k,
                          onSelected: (_) => _jump(k),
                        ),
                      ),
                  ],
                ),
              ),
              Expanded(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.only(bottom: 32),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [const _Preview(), for (final k in kDisplaySections) card(k)],
                  ),
                ),
              ),
            ],
          );
        },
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
