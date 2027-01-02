// Surveillance de sécurité (serveur : 0233 et 0234, propriétaire 29/12/2026) — onglet de
// « Comptes et sécurité » pour les administrateurs. Mêmes fonctions que le site :
// securityWatchBoard, securityWatchSave, securityIncidentReview, securityThresholdsSave,
// securityUnblock (rôle administrateur vérifié par le serveur).
import 'dart:async';
import 'package:material_ui/material_ui.dart';
import '../core/json.dart';
import '../strings.dart';
import '../ui/common.dart';
import '../ui/dashboard.dart';
import '../theme.dart';

class SecurityWatchView extends StatefulWidget {
  const SecurityWatchView({super.key});
  @override
  State<SecurityWatchView> createState() => _SecurityWatchViewState();
}

class _SecurityWatchViewState extends State<SecurityWatchView> with AutomaticKeepAliveClientMixin {
  Map<String, dynamic>? _data;
  Object? _error;
  bool _started = false;
  bool _busy = false;
  final _burst = TextEditingController();
  final _minutes = TextEditingController();

  @override
  bool get wantKeepAlive => true;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_started) {
      _started = true;
      unawaited(_load());
    }
  }

  @override
  void dispose() {
    _burst.dispose();
    _minutes.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final r = jsonMap(await AppScope.of(context).api.fn('securityWatchBoard'));
      if (!mounted) return;
      final st = jsonMap(r['settings']);
      setState(() {
        _data = r;
        _error = null;
        // Seuils jamais réglés : champs vides (aucune valeur proposée).
        _burst.text = st['burst_per_minute'] == null ? '' : '${st['burst_per_minute']}';
        _minutes.text = st['block_minutes'] == null ? '' : '${st['block_minutes']}';
      });
    } catch (e) {
      if (mounted) setState(() => _error = e);
    }
  }

  Future<void> _act(String fn, Map<String, dynamic> body, String done) async {
    final api = AppScope.of(context).api;
    final messenger = ScaffoldMessenger.of(context);
    final s = S.of(context);
    setState(() => _busy = true);
    try {
      await api.fn(fn, body);
      messenger.showSnackBar(SnackBar(content: Text(s.t(done))));
      await _load();
    } catch (e) {
      if (!mounted) return;
      messenger.showSnackBar(SnackBar(content: Text(errorText(context, e))));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  int? _int(TextEditingController c) => c.text.trim().isEmpty ? null : int.tryParse(c.text.trim());

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final s = S.of(context);
    final t = Theme.of(context).textTheme;
    if (_error != null) return ErrorState(_error!, onRetry: _load);
    final d = _data;
    if (d == null) return const Center(child: CircularProgressIndicator());
    if (d['ready'] != true) return EmptyState(s.t('sw_notReady'), icon: Icons.shield_outlined);
    final on = jsonMap(d['settings'])['watch_enabled'] == true;
    final open = jsonList(d['open']);
    final recent = jsonList(d['recent']);
    final blocked = jsonList(d['blocked']);
    final riposteOn = _int(_burst) != null && _int(_minutes) != null;
    return RefreshIndicator(
      onRefresh: _load,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 96),
        children: [
          Text(s.t('sw_intro'), style: t.bodySmall),
          SwitchListTile(
            key: const Key('sw-switch'),
            contentPadding: EdgeInsets.zero,
            title: Text(s.t('sw_switch')),
            value: on,
            onChanged: _busy
                ? null
                : (v) => _act('securityWatchSave', {'watch_enabled': v}, v ? 'sw_turnedOn' : 'sw_turnedOff'),
          ),
          SectionTitle(s.t('sw_open', {'n': '${open.length}'})),
          if (open.isEmpty)
            Text(s.t(on ? 'sw_allClear' : 'sw_offHint'), style: t.bodySmall)
          else
            for (final it in open) _Incident(it: jsonMap(it), onReview: _busy ? null : (id) => _act('securityIncidentReview', {'id': id}, 'sw_reviewed')),
          if (blocked.isNotEmpty) ...[
            SectionTitle(s.t('sw_blocked', {'n': '${blocked.length}'})),
            ListGroup(
              children: [
                for (final b in blocked.map(jsonMap))
                  CompactTile(
                    key: Key('sw-b-${b['device']}'),
                    icon: Icons.block,
                    title: s.t('sw_device', {'d': '${b['device']}'}),
                    subtitle: '${b['reason']} · ${s.t('sw_until', {'date': dateTime(context, DateTime.tryParse('${b['until']}'))})}',
                    trailing: TextButton(
                      key: Key('sw-lift-${b['device']}'),
                      onPressed: _busy ? null : () => _act('securityUnblock', {'device': '${b['device']}'}, 'sw_lifted'),
                      child: Text(s.t('sw_lift')),
                    ),
                  ),
              ],
            ),
          ],
          SectionTitle(s.t('sw_riposteTitle')),
          Text(s.t('sw_riposteIntro'), style: t.bodySmall),
          const SizedBox(height: 8),
          TextField(
            key: const Key('sw-burst'),
            controller: _burst,
            keyboardType: TextInputType.number,
            onChanged: (_) => setState(() {}),
            decoration: InputDecoration(labelText: s.t('sw_burst')),
          ),
          const SizedBox(height: 8),
          TextField(
            key: const Key('sw-minutes'),
            controller: _minutes,
            keyboardType: TextInputType.number,
            onChanged: (_) => setState(() {}),
            decoration: InputDecoration(labelText: s.t('sw_blockMinutes')),
          ),
          const SizedBox(height: 6),
          Text(s.t(riposteOn ? 'sw_riposteOn' : 'sw_riposteOff'), style: t.bodySmall),
          const SizedBox(height: 8),
          Align(
            alignment: Alignment.centerLeft,
            child: FilledButton(
              key: const Key('sw-save'),
              onPressed: _busy
                  ? null
                  : () => _act('securityThresholdsSave', {
                        'burst_per_minute': _int(_burst),
                        'block_minutes': _int(_minutes),
                      }, 'sw_thresholdsSaved'),
              child: Text(s.t('sw_saveThresholds')),
            ),
          ),
          if (recent.isNotEmpty) ...[
            SectionTitle(s.t('sw_history')),
            for (final it in recent) _Incident(it: jsonMap(it)),
          ],
        ],
      ),
    );
  }
}

class _Incident extends StatelessWidget {
  const _Incident({required this.it, this.onReview});
  final Map<String, dynamic> it;
  final void Function(String id)? onReview;

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final t = Theme.of(context).textTheme;
    final sev = '${it['severity']}';
    final color = switch (sev) {
      'critique' => Colors.red.shade700,
      'alerte' => Status.warning(context),
      _ => Theme.of(context).colorScheme.outline,
    };
    final detail = jsonMap(it['detail']).entries.map((e) => '${e.key} : ${e.value is List ? (e.value as List).join(', ') : e.value}').join(' · ');
    return Card(
      key: Key('sw-i-${it['id']}'),
      margin: const EdgeInsets.symmetric(vertical: 4),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Wrap(
              spacing: 8,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Chip(
                  label: Text(s.t('sw_sev_$sev')),
                  backgroundColor: color.withValues(alpha: 0.15),
                  side: BorderSide(color: color),
                  visualDensity: VisualDensity.compact,
                ),
                Text('${it['title']}', style: t.titleSmall),
              ],
            ),
            if (detail.isNotEmpty) Text(detail, style: t.bodySmall),
            Text(
              s.t('sw_seen', {
                'opened': dateTime(context, DateTime.tryParse('${it['opened_at']}')),
                'last': dateTime(context, DateTime.tryParse('${it['last_seen_at']}')),
                'n': '${it['seen_count']}',
              }),
              style: t.bodySmall,
            ),
            if (it['resolved_at'] != null)
              Text(
                s.t('sw_res_${it['resolution'] ?? 'disparu'}', {'at': dateTime(context, DateTime.tryParse('${it['resolved_at']}'))}),
                style: t.bodySmall,
              ),
            if (onReview != null)
              Align(
                alignment: Alignment.centerLeft,
                child: TextButton(
                  key: Key('sw-review-${it['id']}'),
                  onPressed: () => onReview!('${it['id']}'),
                  child: Text(s.t('sw_review')),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
