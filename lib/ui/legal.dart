// Règles de CORABEILLE dans l'application (10/12/2026, propriétaire : « case obligatoire +
// preuve », règles lues dans l'application, sans renvoi au site).
// - LegalDocs : textes et versions servis par /api/documents-legaux (identiques au site).
// - MiniMarkdown : affichage du texte (titres ###, listes, gras, italique) sans dépendance.
// - LegalConsentBox : case jamais cochée d'avance ; chaque titre ouvre le texte dans l'application.
// - checkLegal : après la connexion, le serveur dit ce qui reste à accepter (legalStatus) ; une
//   page plein écran demande l'accord (legalAccept, support « native »). Mes données et la
//   déconnexion restent possibles.
import 'dart:async';

import 'package:flutter/gestures.dart' show TapGestureRecognizer;
import 'package:material_ui/material_ui.dart';

import '../api.dart';
import '../core/json.dart';
import '../strings.dart';
import 'common.dart';

class LegalDocs {
  LegalDocs._();
  static Map<String, dynamic>? _cache;
  static Future<Map<String, dynamic>>? _loading;

  static Future<Map<String, dynamic>> load(Api api) {
    if (_cache != null) return Future.value(_cache);
    return _loading ??= api.legalDocs().then((d) {
      _cache = d;
      return d;
    }).whenComplete(() => _loading = null);
  }

  static void resetForTest() {
    _cache = null;
    _loading = null;
  }
}

/// Texte simple en Markdown (le sous-ensemble utilisé par les règles).
class MiniMarkdown extends StatelessWidget {
  const MiniMarkdown(this.text, {super.key});
  final String text;

  List<InlineSpan> _inline(String line, TextStyle base) {
    final spans = <InlineSpan>[];
    final re = RegExp(r'\*\*(.+?)\*\*|\*(.+?)\*');
    var at = 0;
    for (final m in re.allMatches(line)) {
      if (m.start > at) spans.add(TextSpan(text: line.substring(at, m.start)));
      spans.add(m.group(1) != null
          ? TextSpan(text: m.group(1), style: base.copyWith(fontWeight: FontWeight.w700))
          : TextSpan(text: m.group(2), style: base.copyWith(fontStyle: FontStyle.italic)));
      at = m.end;
    }
    if (at < line.length) spans.add(TextSpan(text: line.substring(at)));
    return spans;
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final body = t.bodyMedium ?? const TextStyle();
    final out = <Widget>[];
    for (final block in text.split(RegExp(r'\n\s*\n'))) {
      final lines = block.trim().split('\n');
      if (lines.first.startsWith('### ')) {
        out.add(Padding(
          padding: const EdgeInsets.only(top: 18, bottom: 6),
          child: Text(lines.first.substring(4), style: t.titleMedium?.copyWith(fontWeight: FontWeight.w700)),
        ));
        lines.removeAt(0);
        if (lines.isEmpty) continue;
      }
      if (lines.every((l) => l.trimLeft().startsWith('- '))) {
        for (final l in lines) {
          out.add(Padding(
            padding: const EdgeInsets.only(left: 4, bottom: 6),
            child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              const Text('•  '),
              Expanded(child: Text.rich(TextSpan(style: body, children: _inline(l.trimLeft().substring(2), body)))),
            ]),
          ));
        }
      } else {
        out.add(Padding(
          padding: const EdgeInsets.only(bottom: 10),
          child: Text.rich(TextSpan(style: body, children: _inline(lines.join(' '), body))),
        ));
      }
    }
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: out);
  }
}

/// Un texte des règles, lu dans l'application.
class LegalDocScreen extends StatelessWidget {
  const LegalDocScreen({super.key, required this.doc});
  final String doc;
  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    return Scaffold(
      appBar: AppBar(title: Text(s.t('lg_t_$doc'))),
      body: FutureBuilder<Map<String, dynamic>>(
        future: LegalDocs.load(AppScope.of(context).api),
        builder: (context, snap) {
          if (snap.hasError) return Center(child: ErrorState(snap.error!, onRetry: () {}));
          if (!snap.hasData) return const Center(child: CircularProgressIndicator());
          final d = jsonMap(jsonMap(snap.data!['regles'])[doc]);
          return Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 760),
              child: ListView(
                padding: const EdgeInsets.fromLTRB(20, 16, 20, 40),
                children: [
                  Text(
                    s.t('lg_version', {'date': dateTime(context, DateTime.tryParse('${d['version'] ?? ''}'), time: false)}),
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                  // Le texte officiel n'existe qu'en français (inspection du 27/12/2026).
                  if (s.lang != 'fr')
                    Padding(
                      padding: const EdgeInsets.only(top: 8),
                      child: Card(child: Padding(padding: const EdgeInsets.all(12), child: Text(s.t('lg_frenchOnly'), key: const Key('lg-french-only')))),
                    ),
                  const SizedBox(height: 8),
                  MiniMarkdown('${d['body'] ?? ''}'),
                ],
              ),
            ),
          );
        },
      ),
    );
  }
}

/// Toutes les règles (politique générale, puis chaque profil).
class LegalIndexScreen extends StatelessWidget {
  const LegalIndexScreen({super.key});
  static const docs = [
    'general', 'member', 'ambassador', 'producer', 'courier', 'field', 'trainer', 'partner', 'staff', 'participant',
  ];
  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    return Scaffold(
      appBar: AppBar(title: Text(s.t('lg_title'))),
      body: ListView(
        padding: const EdgeInsets.all(12),
        children: [
          Padding(padding: const EdgeInsets.fromLTRB(4, 4, 4, 12), child: Text(s.t('lg_intro'))),
          Card(
            child: Column(children: [
              for (final d in docs)
                ListTile(
                  key: Key('lg-$d'),
                  leading: Icon(d == 'general' ? Icons.policy_outlined : Icons.description_outlined),
                  title: Text(s.t('lg_t_$d')),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => LegalDocScreen(doc: d))),
                ),
            ]),
          ),
        ],
      ),
    );
  }
}

/// Case des règles (jamais cochée d'avance).
class LegalConsentBox extends StatefulWidget {
  const LegalConsentBox({super.key, required this.documents, required this.value, required this.onChanged});
  final List<String> documents;
  final bool value;
  final ValueChanged<bool> onChanged;
  @override
  State<LegalConsentBox> createState() => _LegalConsentBoxState();
}

class _LegalConsentBoxState extends State<LegalConsentBox> {
  final _taps = <TapGestureRecognizer>[];

  @override
  void dispose() {
    for (final t in _taps) {
      t.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    for (final t in _taps) {
      t.dispose();
    }
    _taps.clear();
    final cs = Theme.of(context).colorScheme;
    // Règlement de la Bourse seul : « le règlement … », sans « de CORABEILLE » répété.
    final one = widget.documents.length == 1 && widget.documents.first == 'bourse';
    final parts = s.t(one ? 'lg_acceptBourse' : 'lg_accept').split('{docs}');
    final spans = <InlineSpan>[TextSpan(text: parts.first)];
    for (var i = 0; i < widget.documents.length; i++) {
      final d = widget.documents[i];
      if (i > 0) spans.add(TextSpan(text: ' ${s.t('lg_and')} '));
      final title = s.t('lg_t_$d');
      final tap = TapGestureRecognizer()
        ..onTap = () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => LegalDocScreen(doc: d)));
      _taps.add(tap);
      spans.add(TextSpan(
        text: title[0].toLowerCase() + title.substring(1),
        style: TextStyle(color: cs.primary, decoration: TextDecoration.underline, fontWeight: FontWeight.w600),
        recognizer: tap,
      ));
    }
    if (parts.length > 1) spans.add(TextSpan(text: parts[1]));
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Checkbox(
            key: const Key('lg-consent'),
            value: widget.value,
            onChanged: (v) => widget.onChanged(v == true),
          ),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.only(top: 12),
              child: Text.rich(TextSpan(style: Theme.of(context).textTheme.bodyMedium, children: spans)),
            ),
          ),
        ]),
        Padding(
          padding: const EdgeInsets.only(left: 48, bottom: 8),
          child: Text(s.t('lg_hint'), style: Theme.of(context).textTheme.bodySmall),
        ),
      ],
    );
  }
}

/// Après la connexion : ce qui reste à accepter (nouveau compte, nouveau rôle, nouvelle version).
Future<void> checkLegal(BuildContext context, Api api) async {
  Map<String, dynamic> st;
  try {
    st = jsonMap(await api.fn('legalStatus'));
  } catch (_) {
    return; // pas de réseau : on redemandera à la prochaine ouverture
  }
  final missing = [for (final d in (st['missing'] as List? ?? const [])) '$d'];
  if (st['ready'] != true || missing.isEmpty || !context.mounted) return;
  final updated = (st['updated'] as List? ?? const []).isNotEmpty;
  await Navigator.of(context, rootNavigator: true).push(MaterialPageRoute<void>(
    fullscreenDialog: true,
    builder: (_) => LegalGateScreen(missing: missing, update: updated),
  ));
}

class LegalGateScreen extends StatefulWidget {
  const LegalGateScreen({super.key, required this.missing, required this.update});
  final List<String> missing;
  final bool update;
  @override
  State<LegalGateScreen> createState() => _LegalGateScreenState();
}

class _LegalGateScreenState extends State<LegalGateScreen> {
  bool _ok = false;
  bool _busy = false;

  Future<void> _accept() async {
    setState(() => _busy = true);
    final scope = AppScope.of(context);
    final s = S.of(context);
    try {
      final r = jsonMap(await scope.api.fn('legalAccept', {
        'documents': widget.missing,
        'channel': 'native',
        'context': widget.update ? 'update' : 'signup',
      }));
      if (!mounted) return;
      if ((r['missing'] as List? ?? const []).isEmpty) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(s.t('lg_saved'))));
        Navigator.of(context).pop();
      }
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(errorText(context, e))));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final names = [for (final d in widget.missing) s.t('lg_t_$d').toLowerCase()].join(', ');
    return PopScope(
      canPop: false,
      child: Scaffold(
        appBar: AppBar(
          automaticallyImplyLeading: false,
          title: Text(widget.update ? s.t('lg_updateTitle') : s.t('lg_gateTitle')),
        ),
        body: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 620),
            child: ListView(
              padding: const EdgeInsets.all(20),
              children: [
                Text(widget.update ? s.t('lg_updateText', {'docs': names}) : s.t('lg_gateText')),
                const SizedBox(height: 16),
                LegalConsentBox(documents: widget.missing, value: _ok, onChanged: (v) => setState(() => _ok = v)),
                const SizedBox(height: 8),
                FilledButton(
                  key: const Key('lg-accept'),
                  onPressed: !_ok || _busy ? null : _accept,
                  child: Text(s.t('lg_acceptButton')),
                ),
                const SizedBox(height: 8),
                TextButton(
                  key: const Key('lg-signout'),
                  onPressed: _busy
                      ? null
                      : () async {
                          final auth = AppScope.of(context).auth;
                          final nav = Navigator.of(context);
                          await auth.signOut();
                          nav.pop();
                        },
                  child: Text(s.t('lg_signOut')),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
