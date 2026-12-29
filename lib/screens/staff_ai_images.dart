// Atelier d'images par IA (parité du 28/12/2026) : même atelier que le site (/admin/images-ia).
// L'IA fait le fond ; la mise en page CORABEILLE ajoute le logo officiel (inchangé, proportions
// gardées), les textes et la mention « Image générée par IA ». Administration et marketing ; la
// boutique pour les fonds d'étiquettes. Éteint tant que l'administration ne l'allume pas.
import 'dart:async';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/services.dart' show rootBundle;
import 'package:http/http.dart' as http;
import 'package:material_ui/material_ui.dart';
import 'package:share_plus/share_plus.dart';

import '../core/json.dart';
import '../strings.dart';
import '../ui/common.dart';

const kAiImageRoles = {'admin', 'marketing_manager', 'shop_manager'};
const _purposes = {'affiche': 'portrait', 'reseaux': 'carre', 'etiquette': 'etiquette', 'article': 'paysage'};
const _formats = ['carre', 'portrait', 'paysage', 'story', 'etiquette'];

/// Mise en page CORABEILLE : image IA, voiles haut et bas, logo officiel, textes, mention IA.
Future<Uint8List> composePoster({
  required Uint8List background,
  required Uint8List logo,
  required String title,
  String subtitle = '',
  String details = '',
  required String aiMention,
}) async {
  final bg = (await (await ui.instantiateImageCodec(background)).getNextFrame()).image;
  final lg = (await (await ui.instantiateImageCodec(logo)).getNextFrame()).image;
  final w = bg.width.toDouble(), h = bg.height.toDouble();
  final rec = ui.PictureRecorder();
  final c = Canvas(rec);
  c.drawImage(bg, Offset.zero, Paint());
  c.drawRect(
    Rect.fromLTWH(0, 0, w, h * 0.45),
    Paint()..shader = ui.Gradient.linear(Offset.zero, Offset(0, h * 0.45), [const Color(0xB80A0A06), const Color(0x000A0A06)]),
  );
  c.drawRect(
    Rect.fromLTWH(0, h * 0.7, w, h * 0.3),
    Paint()..shader = ui.Gradient.linear(Offset(0, h * 0.7), Offset(0, h), [const Color(0x000A0A06), const Color(0xC70A0A06)]),
  );
  final pad = (w * 0.06).roundToDouble();
  final ls = ((w < h ? w : h) * 0.16).roundToDouble();
  // Logo officiel tel quel : carré, proportions gardées.
  c.drawImageRect(lg, Rect.fromLTWH(0, 0, lg.width.toDouble(), lg.height.toDouble()), Rect.fromLTWH(w - pad - ls, pad, ls, ls), Paint()..filterQuality = FilterQuality.high);
  double paint(String text, double size, Color color, FontWeight weight, double y, double maxW, {String? family}) {
    if (text.trim().isEmpty) return y;
    final tp = TextPainter(
      text: TextSpan(text: text, style: TextStyle(fontSize: size, color: color, fontWeight: weight, height: 1.15, fontFamily: family)),
      textDirection: TextDirection.ltr,
      maxLines: 4,
      ellipsis: '…',
    )..layout(maxWidth: maxW);
    tp.paint(c, Offset(pad, y));
    return y + tp.height;
  }

  final maxW = w - pad * 3 - ls;
  var y = paint(title, w * 0.075, const Color(0xFFF7EEDD), FontWeight.w700, pad, maxW, family: 'serif');
  if (subtitle.trim().isNotEmpty) paint(subtitle, w * 0.038, const Color(0xFFD4AF37), FontWeight.w600, y + w * 0.015, maxW);
  if (details.trim().isNotEmpty) {
    final tp = TextPainter(
      text: TextSpan(text: details, style: TextStyle(fontSize: w * 0.034, color: const Color(0xFFF7EEDD), fontWeight: FontWeight.w500, height: 1.3)),
      textDirection: TextDirection.ltr,
      maxLines: 4,
    )..layout(maxWidth: w - pad * 2);
    tp.paint(c, Offset(pad, h - pad - tp.height - w * 0.034));
  }
  final m = w * 0.018 < 12 ? 12.0 : w * 0.018;
  final mp = TextPainter(
    text: TextSpan(text: aiMention, style: TextStyle(fontSize: m, color: const Color(0xD9F7EEDD), fontWeight: FontWeight.w500)),
    textDirection: TextDirection.ltr,
  )..layout(maxWidth: w - pad * 2);
  mp.paint(c, Offset(pad, h - (pad * 0.4).roundToDouble() - mp.height));
  final img = await rec.endRecording().toImage(bg.width, bg.height);
  final bytes = await img.toByteData(format: ui.ImageByteFormat.png);
  return bytes!.buffer.asUint8List();
}

class StaffAiImagesScreen extends StatefulWidget {
  const StaffAiImagesScreen({super.key});
  @override
  State<StaffAiImagesScreen> createState() => _StaffAiImagesScreenState();
}

class _StaffAiImagesScreenState extends State<StaffAiImagesScreen> {
  Map<String, dynamic>? _d;
  Object? _error;
  String _purpose = 'affiche', _format = 'portrait';
  final _desc = TextEditingController();
  late final _cap = TextEditingController();
  bool _busy = false;
  Map<String, dynamic>? _selected;

  @override
  void initState() {
    super.initState();
    unawaited(Future<void>.microtask(_load));
  }

  @override
  void dispose() {
    _desc.dispose();
    _cap.dispose();
    super.dispose();
  }

  bool get _shopOnly {
    final roles = (_d?['roles'] as List?) ?? const [];
    return !roles.contains('admin') && !roles.contains('marketing_manager');
  }

  Future<void> _load() async {
    try {
      final r = jsonMap(await AppScope.of(context).api.fn('aiImageStudio', {}));
      if (!mounted) return;
      setState(() {
        _d = r;
        _error = null;
        _cap.text = r['daily_cap'] == null ? '' : '${r['daily_cap']}';
        if (_shopOnly) {
          _purpose = 'etiquette';
          _format = 'etiquette';
        }
      });
    } catch (e) {
      if (mounted) setState(() => _error = e);
    }
  }

  Future<void> _settings(bool enabled) async {
    final s = S.of(context);
    final cap = int.tryParse(_cap.text.trim());
    if (cap == null || cap < 1 || cap > 500) return _snack(s.t('hb_err_invalid_values'));
    try {
      await AppScope.of(context).api.fn('aiImageSettingsSave', {'enabled': enabled, 'daily_cap': cap});
      if (!mounted) return;
      _snack(s.t('aiw_saved'));
      await _load();
    } catch (e) {
      if (mounted) _snack(errorText(context, e));
    }
  }

  void _snack(String t) => ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(t)));

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final d = _d;
    Widget body;
    if (_error != null) {
      body = ErrorState(_error!, onRetry: _load);
    } else if (d == null) {
      body = const Center(child: CircularProgressIndicator());
    } else if (d['ready'] != true) {
      body = Center(child: EmptyState(s.t('aiw_notReady')));
    } else {
      final items = jsonList(d['items']);
      final purposes = _shopOnly ? ['etiquette'] : _purposes.keys.toList();
      body = RefreshIndicator(
        onRefresh: _load,
        child: ListView(padding: const EdgeInsets.fromLTRB(12, 8, 12, 32), children: [
          Text(s.t('aiw_intro'), style: Theme.of(context).textTheme.bodySmall),
          if (d['is_admin'] == true)
            Card(
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  Text(s.t('aiw_settings'), style: Theme.of(context).textTheme.titleSmall),
                  SwitchListTile(key: const Key('ai-enabled'), contentPadding: EdgeInsets.zero, value: d['enabled'] == true, title: Text(s.t('aiw_enable')), onChanged: _settings),
                  Row(children: [
                    Expanded(child: TextField(key: const Key('ai-cap'), controller: _cap, keyboardType: TextInputType.number, decoration: InputDecoration(labelText: s.t('aiw_cap')))),
                    TextButton(key: const Key('ai-cap-save'), onPressed: () => _settings(d['enabled'] == true), child: Text(s.t('cs_save'))),
                  ]),
                  Text(s.t('aiw_usage', {'used': '${d['recent_count'] ?? 0}', 'cap': '${d['daily_cap'] ?? '—'}'}), style: Theme.of(context).textTheme.bodySmall),
                ]),
              ),
            ),
          if (d['provider'] != true) Card(child: ListTile(leading: const Icon(Icons.info_outline), title: Text(s.t('aiw_noProvider')))),
          if (d['enabled'] != true) Card(child: ListTile(leading: const Icon(Icons.power_settings_new), title: Text(s.t('aiw_off')))),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                Text(s.t('aiw_create'), style: Theme.of(context).textTheme.titleSmall),
                DropdownButtonFormField<String>(
                  isExpanded: true,
                  key: const Key('ai-purpose'),
                  initialValue: _purpose,
                  decoration: InputDecoration(labelText: s.t('aiw_purpose')),
                  items: [for (final p in purposes) DropdownMenuItem(value: p, child: Text(s.t('aiw_purposes_$p')))],
                  onChanged: (v) => setState(() {
                    _purpose = v ?? _purpose;
                    _format = _purposes[v] ?? _format;
                  }),
                ),
                DropdownButtonFormField<String>(
                  isExpanded: true,
                  key: ValueKey('ai-format-$_format'),
                  initialValue: _format,
                  decoration: InputDecoration(labelText: s.t('aiw_format')),
                  items: [for (final f in _formats) DropdownMenuItem(value: f, child: Text(s.t('aiw_formats_$f')))],
                  onChanged: (v) => setState(() => _format = v ?? _format),
                ),
                TextField(
                  key: const Key('ai-desc'),
                  controller: _desc,
                  maxLines: 3,
                  maxLength: 600,
                  decoration: InputDecoration(labelText: s.t('aiw_description'), hintText: s.t('aiw_placeholder'), helperText: s.t('aiw_descriptionHelp'), helperMaxLines: 3),
                  onChanged: (_) => setState(() {}),
                ),
                FilledButton.icon(
                  key: const Key('ai-generate'),
                  icon: _busy ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2)) : const Icon(Icons.auto_awesome),
                  onPressed: d['enabled'] != true || d['provider'] != true || _desc.text.trim().length < 3 || _busy
                      ? null
                      : () async {
                          setState(() => _busy = true);
                          try {
                            final r = jsonMap(await AppScope.of(context).api.fn('aiImageGenerate', {'purpose': _purpose, 'format': _format, 'description': _desc.text.trim()}));
                            if (!mounted) return;
                            _snack(s.t('aiw_created'));
                            setState(() => _selected = {'id': r['id'], 'url': r['url'], 'purpose': _purpose});
                            await _load();
                          } catch (e) {
                            if (mounted) _snack(errorText(this.context, e));
                          } finally {
                            if (mounted) setState(() => _busy = false);
                          }
                        },
                  label: Text(s.t(_busy ? 'aiw_generating' : 'aiw_generate')),
                ),
              ]),
            ),
          ),
          if (_selected?['url'] != null) _Composer(key: ValueKey(_selected!['id']), item: _selected!),
          Text(s.t('aiw_recent'), style: Theme.of(context).textTheme.titleSmall),
          if (items.isEmpty) Text(s.t('aiw_empty')),
          Wrap(spacing: 8, runSpacing: 8, children: [
            for (final it in items)
              if (it['url'] != null)
                Semantics(
                  button: true,
                  label: s.t('aiw_useImage', {'what': s.t('aiw_purposes_${it['purpose']}')}),
                  child: InkWell(
                    key: Key('ai-item-${it['id']}'),
                    onTap: () => setState(() => _selected = it),
                    child: Column(children: [
                      NetImage('${it['url']}', width: 110, height: 110),
                      SizedBox(width: 110, child: Text(s.t('aiw_purposes_${it['purpose']}'), style: Theme.of(context).textTheme.bodySmall, overflow: TextOverflow.ellipsis)),
                    ]),
                  ),
                ),
          ]),
        ]),
      );
    }
    return Scaffold(appBar: AppBar(title: Text(s.t('aiw_title'))), body: body);
  }
}

class _Composer extends StatefulWidget {
  const _Composer({super.key, required this.item});
  final Map<String, dynamic> item;
  @override
  State<_Composer> createState() => _ComposerState();
}

class _ComposerState extends State<_Composer> {
  final _title = TextEditingController(), _subtitle = TextEditingController(), _details = TextEditingController();
  Uint8List? _bg, _logo, _out;
  Timer? _t;
  bool _failed = false;

  @override
  void initState() {
    super.initState();
    unawaited(Future<void>.microtask(() async {
      try {
        final r = await http.get(Uri.parse('${widget.item['url']}'));
        final logo = await rootBundle.load('assets/brand/logo.png');
        if (r.statusCode != 200) throw Exception('image');
        _bg = r.bodyBytes;
        _logo = logo.buffer.asUint8List();
        await _draw();
      } catch (_) {
        if (mounted) setState(() => _failed = true);
      }
    }));
  }

  @override
  void dispose() {
    _t?.cancel();
    for (final c in [_title, _subtitle, _details]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _draw() async {
    if (_bg == null || _logo == null || !mounted) return;
    final mention = S.of(context).t('aiw_aiMention');
    try {
      final out = await composePoster(background: _bg!, logo: _logo!, title: _title.text, subtitle: _subtitle.text, details: _details.text, aiMention: mention);
      if (mounted) setState(() => _out = out);
    } catch (_) {
      if (mounted) setState(() => _failed = true);
    }
  }

  void _later() {
    _t?.cancel();
    _t = Timer(const Duration(milliseconds: 300), _draw);
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text(s.t('aiw_composeTitle'), style: Theme.of(context).textTheme.titleSmall),
          Text(s.t('aiw_composeHelp'), style: Theme.of(context).textTheme.bodySmall),
          TextField(key: const Key('ai-title'), controller: _title, maxLength: 80, decoration: InputDecoration(labelText: s.t('aiw_fieldTitle')), onChanged: (_) => _later()),
          TextField(controller: _subtitle, maxLength: 100, decoration: InputDecoration(labelText: s.t('aiw_fieldSubtitle')), onChanged: (_) => _later()),
          TextField(controller: _details, maxLength: 140, decoration: InputDecoration(labelText: s.t('aiw_fieldDetails')), onChanged: (_) => _later()),
          if (_failed) Text(s.t('aiw_composeError'), style: TextStyle(color: Theme.of(context).colorScheme.error)),
          if (_out != null) Semantics(label: s.t('aiw_preview'), child: Image.memory(_out!, height: 320, fit: BoxFit.contain)),
          if (_out == null && !_failed) const Padding(padding: EdgeInsets.all(16), child: Center(child: CircularProgressIndicator())),
          FilledButton.icon(
            key: const Key('ai-download'),
            icon: const Icon(Icons.ios_share),
            onPressed: _out == null
                ? null
                : () {
                    final name = 'corabeille-${widget.item['purpose']}-${'${widget.item['id']}'.substring(0, 8)}.png';
                    SharePlus.instance.share(ShareParams(files: [XFile.fromData(_out!, mimeType: 'image/png', name: name)], fileNameOverrides: [name]));
                  },
            label: Text(s.t('aiw_download')),
          ),
        ]),
      ),
    );
  }
}
