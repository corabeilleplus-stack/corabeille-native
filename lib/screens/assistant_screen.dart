// L'Abeille, assistante de l'application (propriétaire, 10/12/2026 : « un vrai assistant qui
// guide, répond aux demandes et préoccupations, et aide »). Serveur : appGuideStatus (profil et
// écrans), appGuideAsk (réponse, écran proposé, passage de main à l'équipe). Les questions
// suggérées dépendent du profil ; « Ouvrir » mène au vrai écran de l'application.
import 'dart:async';

import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../core/haptics.dart';
import '../strings.dart';
import '../theme.dart';
import '../ui/bee.dart' show LiveBee;
import '../ui/common.dart';
import '../core/json.dart';

class _Msg {
  _Msg(this.mine, this.text, {this.route, this.handoff = false});
  final bool mine;
  final String text;
  final String? route;
  final bool handoff;
}

class AssistantScreen extends StatefulWidget {
  const AssistantScreen({super.key});
  @override
  State<AssistantScreen> createState() => _AssistantScreenState();
}

class _AssistantScreenState extends State<AssistantScreen> {
  final _c = TextEditingController();
  final _scroll = ScrollController();
  final _msgs = <_Msg>[];
  Map<String, String> _labels = {};
  String _role = 'member';
  bool? _available;
  bool _busy = false;
  bool _started = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    unawaited(() async {
      try {
        final d = jsonMap(await AppScope.of(context).api.fn('appGuideStatus'));
        if (!mounted) return;
        setState(() {
          _available = d['available'] == true;
          _role = '${d['role'] ?? 'member'}';
          _labels = {
            for (final x in (d['screens'] as List? ?? const []))
              '${jsonMap(x)['route']}': '${jsonMap(x)['label']}',
          };
        });
      } catch (_) {
        if (mounted) setState(() => _available = false);
      }
    }());
  }

  @override
  void dispose() {
    _c.dispose();
    _scroll.dispose();
    super.dispose();
  }

  List<String> _suggestions(S s) {
    final k = switch (_role) {
      'courier' => 'a_sugCourier',
      'producer' => 'a_sugProducer',
      'field_technician' => 'a_sugField',
      'member' || 'partner' || 'ambassador' => 'a_sugMember',
      _ => 'a_sugStaff',
    };
    return s.t(k).split('|');
  }

  Future<void> _ask(String q) async {
    final s = S.of(context);
    final text = q.trim();
    if (text.length < 2 || _busy) return;
    Haptics.tap(context);
    final history = [
      for (final m in _msgs.reversed.take(6).toList().reversed)
        {
          'role': m.mine ? 'user' : 'assistant',
          'text': m.text.length > 1000 ? m.text.substring(0, 1000) : m.text,
        },
    ];
    setState(() {
      _msgs.add(_Msg(true, text));
      _busy = true;
    });
    _c.clear();
    _down();
    try {
      final d = jsonMap(
        await AppScope.of(context).api.fn('appGuideAsk', {
          'question': text.length > 500 ? text.substring(0, 500) : text,
          'locale': Localizations.localeOf(context).languageCode == 'en'
              ? 'en'
              : 'fr',
          'history': history,
        }),
      );
      if (!mounted) return;
      Haptics.success(context);
      setState(
        () => _msgs.add(
          _Msg(
            false,
            '${d['answer'] ?? ''}',
            route: d['route'] as String?,
            handoff: d['handoff'] == true,
          ),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      Haptics.error(context);
      final msg = '$e'.contains('429') || '$e'.contains('quota')
          ? s.t('a_quota')
          : errorText(context, e);
      setState(() => _msgs.add(_Msg(false, msg)));
    } finally {
      if (mounted) setState(() => _busy = false);
      _down();
    }
  }

  void _down() => WidgetsBinding.instance.addPostFrameCallback((_) {
    if (_scroll.hasClients) {
      _scroll.animateTo(
        _scroll.position.maxScrollExtent,
        duration: const Duration(milliseconds: 200),
        curve: Curves.easeOut,
      );
    }
  });

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final t = Theme.of(context).textTheme;
    final dark = Theme.of(context).brightness == Brightness.dark;
    return Scaffold(
      appBar: AppBar(
        title: Row(
          children: [
            const LiveBee(size: 34),
            const SizedBox(width: 8),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(s.t('a_title'), style: t.titleMedium, overflow: TextOverflow.ellipsis),
                  Text(s.t('a_subtitle'), style: t.bodySmall, overflow: TextOverflow.ellipsis),
                ],
              ),
            ),
          ],
        ),
        actions: [
          IconButton(
            tooltip: s.t('g_openGuide'),
            onPressed: () => context.push('/guide'),
            icon: const Icon(Icons.auto_stories),
          ),
        ],
      ),
      body: Column(
        children: [
          Expanded(
            child: ListView(
              controller: _scroll,
              padding: const EdgeInsets.all(16),
              children: [
                _bubble(context, _Msg(false, s.t('a_hello')), dark),
                if (_available == false)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 8),
                    child: Text(s.t('a_off'), style: t.bodySmall),
                  ),
                if (_msgs.isEmpty && _available == true)
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      for (final q in _suggestions(s))
                        ActionChip(
                          key: Key('a-sug-$q'),
                          label: Text(q),
                          onPressed: () => _ask(q),
                        ),
                    ],
                  ),
                for (final m in _msgs) _bubble(context, m, dark),
                if (_busy)
                  const Padding(
                    padding: EdgeInsets.all(8),
                    child: Align(
                      alignment: Alignment.centerLeft,
                      child: LiveBee(size: 40),
                    ),
                  ),
              ],
            ),
          ),
          SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(12, 4, 12, 8),
              child: Row(
                children: [
                  Expanded(
                    child: TextField(
                      key: const Key('a-input'),
                      controller: _c,
                      enabled: _available == true,
                      maxLength: 500,
                      minLines: 1,
                      maxLines: 4,
                      decoration: InputDecoration(
                        hintText: s.t('a_hint'),
                        counterText: '',
                      ),
                      onSubmitted: _ask,
                    ),
                  ),
                  const SizedBox(width: 8),
                  IconButton.filled(
                    key: const Key('a-send'),
                    tooltip: S.of(context).t('ms_send'),
                    onPressed: _busy || _available != true
                        ? null
                        : () => _ask(_c.text),
                    icon: const Icon(Icons.send),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _bubble(BuildContext context, _Msg m, bool dark) {
    final s = S.of(context);
    final route = m.route;
    return Align(
      alignment: m.mine ? Alignment.centerRight : Alignment.centerLeft,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 520),
        child: Container(
          margin: const EdgeInsets.symmetric(vertical: 4),
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: m.mine
                ? Brand.gold.withValues(alpha: dark ? 0.25 : 0.22)
                : Theme.of(context).colorScheme.surfaceContainerLowest,
            borderRadius: BorderRadius.only(
              topLeft: const Radius.circular(Radii.l),
              topRight: const Radius.circular(Radii.l),
              bottomLeft: Radius.circular(m.mine ? 16 : 4),
              bottomRight: Radius.circular(m.mine ? 4 : 16),
            ),
            border: Border.all(
              color: Theme.of(context).colorScheme.outlineVariant,
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(m.text),
              if (route != null) ...[
                const SizedBox(height: 8),
                FilledButton.icon(
                  key: Key('a-open-$route'),
                  onPressed: () => context.push(route),
                  icon: const Icon(Icons.arrow_forward),
                  label: Text(
                    s.t('a_open', {'screen': _labels[route] ?? route}),
                  ),
                ),
              ],
              if (m.handoff) ...[
                const SizedBox(height: 6),
                Text(
                  s.t('a_handoff'),
                  style: Theme.of(
                    context,
                  ).textTheme.bodySmall?.copyWith(color: goldText(context)),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
