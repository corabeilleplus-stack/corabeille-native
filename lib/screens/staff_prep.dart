// Préparation d'une commande (équipe) dans l'application : mêmes fonctions que le site.
// prepState (articles, problèmes, préparation), prepStart, prepReportIssue (motif, note, photo du
// problème), prepFinish (colis, poids, photo du colis fermé) ; photos dans l'espace privé
// « prep-photos » (prepPhotoUpload). Le choix des lots et les vérifications par scan restent sur
// l'écran de scan.
import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../core/json.dart';
import '../core/media_upload.dart';
import '../strings.dart';
import '../ui/chat_files.dart' show kChatImageTypes;
import '../ui/common.dart';
import '../ui/dashboard.dart';
import '../ui/doc_view.dart';
import 'staff_order_team.dart' show PrepTrace;

class PrepSection extends StatefulWidget {
  const PrepSection({super.key, required this.orderId});
  final String orderId;
  @override
  State<PrepSection> createState() => _PrepSectionState();
}

class _PrepSectionState extends State<PrepSection> {
  Map<String, dynamic>? _d;
  bool _manage = false;
  bool _started = false;
  bool _busy = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_started) {
      _started = true;
      unawaited(_load());
    }
  }

  Future<void> _load() async {
    try {
      final api = AppScope.of(context).api;
      final r = jsonMap(await api.fn('prepState', {'order_id': widget.orderId}));
      if (mounted) setState(() => _d = r);
      if (jsonList(r['issues']).every((x) => x['resolved_at'] != null)) return;
      final rights = jsonMap(await api.fn('traceRights'));
      if (mounted) setState(() => _manage = rights['manage'] == true);
    } catch (_) {}
  }

  Future<String?> _photo(String kind) async {
    final api = AppScope.of(context).api;
    final m = await pickMedia(context, allowed: kChatImageTypes, maxBytes: 10 * 1024 * 1024);
    if (m == null) return null;
    final slot = jsonMap(await api.fn('prepPhotoUpload', {'order_id': widget.orderId, 'kind': kind, 'type': m.type, 'size': m.bytes.length}));
    return uploadToSlot(api, slot, m);
  }

  Future<void> _run(Future<void> Function() body) async {
    final messenger = ScaffoldMessenger.of(context);
    final s = S.of(context);
    setState(() => _busy = true);
    try {
      await body();
      messenger.showSnackBar(SnackBar(content: Text(s.t('fl_saved'))));
      await _load();
    } catch (e) {
      if (mounted) messenger.showSnackBar(SnackBar(content: Text(errorText(context, e))));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _issue() async {
    final form = await showDialog<Map<String, dynamic>>(context: context, builder: (_) => const _IssueForm());
    if (form == null || !mounted) return;
    await _run(() async {
      final photo = form['with_photo'] == true ? await _photo('issues') : null;
      if (!mounted) return;
      await AppScope.of(context).api.fn('prepReportIssue', {
        'order_id': widget.orderId,
        'reason': form['reason'],
        if ('${form['note'] ?? ''}'.isNotEmpty) 'note': form['note'],
        'photo': ?photo,
      });
    });
  }

  Future<void> _finish() async {
    final form = await showDialog<Map<String, dynamic>>(context: context, builder: (_) => const _FinishForm());
    if (form == null || !mounted) return;
    await _run(() async {
      final photo = await _photo('parcels');
      if (!mounted) return;
      await AppScope.of(context).api.fn('prepFinish', {
        'order_id': widget.orderId,
        'parcels': form['parcels'],
        'weight_grams': ?form['weight_grams'],
        'photo': ?photo,
      });
    });
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final d = _d;
    if (d == null || d['ready'] != true) return const SizedBox.shrink();
    final prep = d['preparation'] is Map ? jsonMap(d['preparation']) : null;
    final finished = prep?['finished_at'] != null;
    final issues = jsonList(d['issues']);
    final group = ListGroup(
      title: s.t('pp_title'),
      children: [
        CompactTile(
          key: const Key('pp-state'),
          icon: finished ? Icons.inventory_2 : Icons.inventory_2_outlined,
          title: finished
              ? s.t('pp_done', {'n': '${prep!['parcels'] ?? ''}'})
              : prep?['started_at'] != null
                  ? s.t('pp_started', {'who': '${prep!['started_name'] ?? ''}'})
                  : s.t('pp_notStarted'),
          trailing: finished
              ? ('${prep!['photo_url'] ?? ''}'.isNotEmpty
                  ? IconButton(
                      tooltip: s.t('fl_docOpen'),
                      icon: const Icon(Icons.photo_outlined),
                      onPressed: () => openDoc(context, '${prep['photo_url']}'),
                    )
                  : null)
              : prep?['started_at'] == null
                  ? TextButton(key: const Key('pp-start'), onPressed: _busy ? null : () => _run(() async {
                        await AppScope.of(context).api.fn('prepStart', {'order_id': widget.orderId});
                      }), child: Text(s.t('pp_start')))
                  : TextButton(key: const Key('pp-finish'), onPressed: _busy ? null : _finish, child: Text(s.t('pp_finish'))),
        ),
        for (final x in issues)
          CompactTile(
            icon: x['resolved_at'] == null ? Icons.report_problem_outlined : Icons.check_circle_outline,
            title: s.t('pp_r_${x['reason']}'),
            subtitle: [if ('${x['note'] ?? ''}'.isNotEmpty) '${x['note']}', if (x['resolved_at'] != null) s.t('pp_resolved')].join(' · '),
            trailing: '${x['photo_url'] ?? ''}'.isNotEmpty
                ? IconButton(tooltip: S.of(context).t('a11y_openPhoto'), icon: const Icon(Icons.photo_outlined), onPressed: () => openDoc(context, '${x['photo_url']}'))
                : null,
          ),
        if (!finished)
          CompactTile(
            key: const Key('pp-issue'),
            icon: Icons.add_alert_outlined,
            title: s.t('pp_issue'),
            onTap: _busy ? null : _issue,
          ),
      ],
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [group, PrepTrace(state: d, canResolve: _manage, onChanged: _load)],
    );
  }
}

class _IssueForm extends StatefulWidget {
  const _IssueForm();
  @override
  State<_IssueForm> createState() => _IssueFormState();
}

class _IssueFormState extends State<_IssueForm> {
  final _note = TextEditingController();
  String _reason = 'rupture';
  bool _photo = true;

  @override
  void dispose() {
    _note.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    return AlertDialog(
      title: Text(s.t('pp_issue')),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final r in const ['rupture', 'abime', 'autre'])
                  ChoiceChip(
                    key: Key('pp-r-$r'),
                    label: Text(s.t('pp_r_$r')),
                    selected: _reason == r,
                    onSelected: (_) => setState(() => _reason = r),
                  ),
              ],
            ),
            TextField(controller: _note, maxLength: 1000, decoration: InputDecoration(labelText: s.t('pp_note'))),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              value: _photo,
              title: Text(s.t('pp_withPhoto')),
              onChanged: (v) => setState(() => _photo = v),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: Text(s.t('cancel'))),
        FilledButton(
          key: const Key('pp-issue-ok'),
          onPressed: () => Navigator.pop(context, {'reason': _reason, 'note': _note.text.trim(), 'with_photo': _photo}),
          child: Text(s.t('confirm')),
        ),
      ],
    );
  }
}

class _FinishForm extends StatefulWidget {
  const _FinishForm();
  @override
  State<_FinishForm> createState() => _FinishFormState();
}

class _FinishFormState extends State<_FinishForm> {
  final _parcels = TextEditingController(text: '1');
  final _weight = TextEditingController();

  @override
  void dispose() {
    _parcels.dispose();
    _weight.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final n = int.tryParse(_parcels.text.trim()) ?? 0;
    final w = int.tryParse(_weight.text.trim());
    return AlertDialog(
      title: Text(s.t('pp_finish')),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          TextField(
            key: const Key('pp-parcels'),
            controller: _parcels,
            keyboardType: TextInputType.number,
            decoration: InputDecoration(labelText: s.t('pp_parcels')),
            onChanged: (_) => setState(() {}),
          ),
          TextField(
            controller: _weight,
            keyboardType: TextInputType.number,
            decoration: InputDecoration(labelText: s.t('pp_weight')),
          ),
          const SizedBox(height: 8),
          Text(s.t('pp_photoHint'), style: Theme.of(context).textTheme.bodySmall),
        ],
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: Text(s.t('cancel'))),
        FilledButton(
          key: const Key('pp-finish-ok'),
          onPressed: n >= 1 && n <= 50 ? () => Navigator.pop(context, {'parcels': n, 'weight_grams': ?w}) : null,
          child: Text(s.t('pp_takePhoto')),
        ),
      ],
    );
  }
}
