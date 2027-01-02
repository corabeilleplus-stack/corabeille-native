// Livreur : disponibilité et pause, paiement du reste par QR, ordre de tournée, zones de demande,
// rythme, historique, statistiques et notes. Limites, offres et gains sont décidés par le serveur.
import 'dart:async';

import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../core/json.dart';
import '../strings.dart';
import '../theme.dart';
import '../ui/ask.dart';
import '../ui/common.dart';
import '../ui/dashboard.dart';
import '../ui/qr_view.dart';
import '../ui/remote.dart';
import 'staff_space.dart' show openOnSite;

DateTime? _date(Object? v) => DateTime.tryParse('${v ?? ''}');
num _n(Object? v) => v is num ? v : num.tryParse('${v ?? ''}') ?? 0;
String _nb(num v) => v == v.roundToDouble() ? '${v.round()}' : v.toStringAsFixed(1);

/// Disponibilité du jour, limites et pause en un geste (données de `courierJobs`).
class AvailabilityCard extends StatelessWidget {
  const AvailabilityCard({super.key, required this.availability, required this.online, required this.onChanged});
  final Map<String, dynamic> availability;
  final bool online;
  final Future<void> Function() onChanged;

  @override
  Widget build(BuildContext context) {
    final a = availability;
    if (a.isEmpty) return const SizedBox.shrink();
    final s = S.of(context);
    final lim = jsonMap(a['limits']);
    final use = jsonMap(a['usage']);
    final blocked = a['ok'] == false;
    final resume = _date(a['resume_at']);
    String why(String k) => s.has('cr_why_$k') ? s.t('cr_why_$k') : s.t('cr_unavailable');
    Future<void> pause(int m) async {
      final ok = await runAction(
        context,
        (api) => api.fn('courierPause', {'minutes': m}),
        done: m == 0 ? s.t('cr_resumed') : s.t('cr_paused', {'n': '$m'}),
      );
      if (ok) await onChanged();
    }

    final lines = [
      if (lim['hours_day'] != null) s.t('cr_today', {'a': _nb(_n(use['hours_day'])), 'b': _nb(_n(lim['hours_day']))}),
      if (lim['hours_week'] != null) s.t('cr_week', {'a': _nb(_n(use['hours_week'])), 'b': _nb(_n(lim['hours_week']))}),
      if (lim['jobs_day'] != null) s.t('cr_jobs', {'a': '${asInt(use['jobs_day'])}', 'b': '${asInt(lim['jobs_day'])}'}),
      if (lim['break_after_hours'] != null) s.t('cr_break', {'a': _nb(_n(lim['break_after_hours'])), 'b': '${asInt(lim['break_minutes'])}'}),
    ];
    return Card(
      key: const Key('cr-availability'),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (blocked)
              Semantics(
                liveRegion: true,
                child: Text(
                  [why('${a['reason']}'), if (resume != null) s.t('cr_resumeAt', {'d': dateTime(context, resume)})].join(' · '),
                  style: TextStyle(fontWeight: FontWeight.w600, color: Status.warning(context)),
                ),
              ),
            if (!online && a['offline_reason'] != null) Text(s.t('cr_offlineBecause', {'r': why('${a['offline_reason']}')})),
            for (final l in lines) Text(l, style: Theme.of(context).textTheme.bodySmall),
            if (online)
              Wrap(
                spacing: 8,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  if (a['reason'] == 'paused')
                    ActionButton(key: const Key('cr-resume'), label: s.t('cr_resume'), icon: Icons.play_arrow, style: ActionStyle.filled, onPressed: () => pause(0))
                  else ...[
                    Text(s.t('cr_pause')),
                    for (final m in const [15, 30, 60]) ActionButton(key: Key('cr-pause-$m'), label: s.t('fm_min', {'n': '$m'}), onPressed: () => pause(m)),
                  ],
                ],
              ),
          ],
        ),
      ),
    );
  }
}

/// Paiement du reste à la remise : QR unique, vérifié toutes les 4 secondes. Jamais d'espèces.
Future<bool> showDoorPay(BuildContext context, {required String deliveryId, required int due}) async =>
    await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      builder: (_) => _DoorPay(deliveryId: deliveryId, due: due),
    ) ??
    false;

class _DoorPay extends StatefulWidget {
  const _DoorPay({required this.deliveryId, required this.due});
  final String deliveryId;
  final int due;
  @override
  State<_DoorPay> createState() => _DoorPayState();
}

class _DoorPayState extends State<_DoorPay> {
  Map<String, dynamic>? _qr;
  bool _paid = false;
  bool _started = false;
  Timer? _timer;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_started) {
      _started = true;
      unawaited(_check());
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  Future<void> _check() async {
    _timer?.cancel();
    final api = AppScope.of(context).api;
    try {
      final r = jsonMap(await api.fn('courierDoorPayCheck', {'delivery_id': widget.deliveryId}));
      if (!mounted) return;
      if (r['paid'] == true) {
        setState(() => _paid = true);
        return;
      }
    } catch (_) {
      // Lecture suivante dans 4 secondes ; le paiement reste vérifié par le serveur.
    }
    if (mounted && _qr != null) _timer = Timer(const Duration(seconds: 4), () => unawaited(_check()));
  }

  Future<void> _open() async {
    await runAction(context, (api) async {
      final r = jsonMap(await api.fn('courierDoorPayOpen', {'delivery_id': widget.deliveryId}));
      if (mounted) setState(() => _qr = r);
    });
    if (_qr != null) await _check();
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(s.t('dpy_title'), style: Theme.of(context).textTheme.titleLarge),
          const SizedBox(height: 8),
          if (_paid) ...[
            EmptyState(s.t('dp_paid'), icon: Icons.check_circle_outline),
            FilledButton(key: const Key('dp-done'), onPressed: () => Navigator.of(context).pop(true), child: Text(s.t('close'))),
          ] else ...[
            Text(s.t('dp_due', {'a': fcfa(context, _qr == null ? widget.due : asInt(_qr!['amount']))})),
            const SizedBox(height: 12),
            if (_qr != null) ...[
              Center(child: QrView('${_qr!['url']}')),
              const SizedBox(height: 8),
              Text(s.t('dp_scan'), textAlign: TextAlign.center),
              const SizedBox(height: 8),
              const LinearProgressIndicator(),
              Text(s.t('dp_wait'), textAlign: TextAlign.center),
            ],
            ActionButton(
              key: const Key('dp-open'),
              label: s.t(_qr == null ? 'dp_show' : 'dp_new'),
              icon: Icons.qr_code_2,
              style: _qr == null ? ActionStyle.filled : ActionStyle.outlined,
              onPressed: _open,
            ),
            Text(s.t('dp_noCash'), style: Theme.of(context).textTheme.bodySmall),
          ],
        ],
      ),
    );
  }
}

typedef TourStop = ({String id, bool pickup, Map<String, dynamic> job});

/// Arrêts des courses en cours, dans l'ordre gardé par le serveur quand il couvre les mêmes arrêts.
List<TourStop> tourStops(List<Map<String, dynamic>> jobs, Object? saved) {
  final all = <TourStop>[
    for (final j in jobs) ...[
      if (j['status'] != 'picked_up') (id: '${j['id']}', pickup: true, job: j),
      (id: '${j['id']}', pickup: false, job: j),
    ],
  ];
  final order = [for (final x in jsonList(saved)) '${x['delivery_id']}:${x['kind']}'];
  String key(TourStop t) => '${t.id}:${t.pickup ? 'pickup' : 'dropoff'}';
  if (order.length != all.length || !all.every((t) => order.contains(key(t)))) return all;
  return all..sort((a, b) => order.indexOf(key(a)).compareTo(order.indexOf(key(b))));
}

/// Déplace un arrêt ; null si une remise passerait avant son retrait.
List<TourStop>? moveStop(List<TourStop> list, int from, int by) {
  final to = from + by;
  if (to < 0 || to >= list.length) return null;
  final next = [...list];
  next[from] = list[to];
  next[to] = list[from];
  for (final t in next) {
    if (t.pickup) continue;
    final p = next.indexWhere((x) => x.id == t.id && x.pickup);
    if (p > next.indexOf(t)) return null;
  }
  return next;
}

/// Ordre des arrêts quand le livreur a plusieurs courses.
class TourCard extends StatefulWidget {
  const TourCard({super.key, required this.jobs, this.saved});
  final List<Map<String, dynamic>> jobs;
  final Object? saved;
  @override
  State<TourCard> createState() => _TourCardState();
}

class _TourCardState extends State<TourCard> {
  List<TourStop>? _order;
  String _signature = '';

  Future<void> _move(List<TourStop> next) async {
    setState(() => _order = next);
    await runAction(
      context,
      (api) => api.fn('courierTourSave', {
        'stops': [for (final t in next) {'delivery_id': t.id, 'kind': t.pickup ? 'pickup' : 'dropoff'}],
      }),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (widget.jobs.length < 2) return const SizedBox.shrink();
    final s = S.of(context);
    final base = tourStops(widget.jobs, widget.saved);
    final sig = ([for (final t in base) '${t.id}${t.pickup}']..sort()).join();
    if (sig != _signature) (_signature = sig, _order = base);
    final order = _order!;
    return ListGroup(
      title: s.t('ctr_title'),
      footer: s.t('ct_help'),
      children: [
        for (final (i, t) in order.indexed)
          ListTile(
            leading: CircleAvatar(radius: 14, child: Text('${i + 1}')),
            title: Text(t.pickup
                ? s.t('ct_pickup', {'p': '${t.job['pickup_label'] ?? '—'}'})
                : s.t('ct_dropoff', {'n': '${t.job['customer_name'] ?? '—'}', 'p': '${t.job['dropoff_address'] ?? ''}'})),
            trailing: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                IconButton(
                  key: Key('ct-up-$i'),
                  tooltip: s.t('ct_up', {'n': '${i + 1}'}),
                  onPressed: moveStop(order, i, -1) == null ? null : () => _move(moveStop(order, i, -1)!),
                  icon: const Icon(Icons.arrow_upward),
                ),
                IconButton(
                  key: Key('ct-down-$i'),
                  tooltip: s.t('ct_down', {'n': '${i + 1}'}),
                  onPressed: moveStop(order, i, 1) == null ? null : () => _move(moveStop(order, i, 1)!),
                  icon: const Icon(Icons.arrow_downward),
                ),
              ],
            ),
          ),
      ],
    );
  }
}

/// Zones où des colis attendent, au-delà du rayon habituel compris.
class HotspotsCard extends StatelessWidget {
  const HotspotsCard({super.key});
  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    return RemoteSection<List<Map<String, dynamic>>>(
      load: (api) async => jsonList(await api.fn('courierHotspots')),
      every: (_) => const Duration(minutes: 1),
      builder: (context, list, _) => [
        if (list.any((h) => asInt(h['ready']) + asInt(h['preparing']) > 0))
          ListGroup(
            title: s.t('ch2_title'),
            children: [
              for (final h in list)
                if (asInt(h['ready']) + asInt(h['preparing']) > 0)
                  CompactTile(
                    icon: Icons.local_fire_department_outlined,
                    title: s.t('ch2_line', {'a': '${asInt(h['ready'])}', 'b': '${asInt(h['preparing'])}'}),
                    subtitle: s.t('ch2_km', {'n': _nb(_n(h['distance_km']))}),
                  ),
            ],
          ),
      ],
    );
  }
}

/// Entrées du profil livreur vers ses écrans.
class CourierMenu extends StatelessWidget {
  const CourierMenu({super.key, required this.profile, required this.onChanged});
  final Map<String, dynamic> profile;
  final VoidCallback onChanged;

  Future<void> _edit(BuildContext context) async {
    final s = S.of(context);
    final v = await askSheet(context, title: s.t('cp_edit'), fields: [
      AskField('full_name', s.t('fm_name'), initial: profile['full_name'], min: 2, max: 120),
      AskField('phone', s.t('fm_phone'), initial: profile['phone'], min: 6, max: 30),
      AskField('vehicle', s.t('cp_vehicle'), kind: AskKind.choice, initial: profile['vehicle'], options: [
        for (final x in const ['pied', 'velo', 'moto', 'tricycle', 'voiture', 'camionnette']) (x, s.t('dt_v_$x')),
      ]),
      AskField('vehicle_plate', s.t('cp_plate'), initial: profile['vehicle_plate'], required: false, max: 30),
      AskField('max_kg', s.t('cp_maxKg'), kind: AskKind.number, initial: asIntOrNull(profile['max_kg']), required: false, min: 1, max: 5000),
      AskField('service_radius_km', s.t('cp_radius'), kind: AskKind.number, initial: asIntOrNull(profile['service_radius_km']), required: false, min: 1, max: 100),
    ]);
    if (v == null || !context.mounted) return;
    if (await runAction(context, (api) => api.fn('courierSaveProfile', v), done: s.t('rs_done'))) onChanged();
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    return ListGroup(
      children: [
        CompactTile(key: const Key('c-edit'), icon: Icons.edit_outlined, title: s.t('cp_edit'), onTap: () => _edit(context)),
        CompactTile(key: const Key('c-rhythm'), icon: Icons.schedule, title: s.t('cr_title'), subtitle: s.t('cr_hint'), onTap: () => context.push('/livreur/rythme')),
        CompactTile(key: const Key('c-history'), icon: Icons.history, title: s.t('chi_title'), onTap: () => context.push('/livreur/historique')),
        CompactTile(key: const Key('c-stats'), icon: Icons.insights_outlined, title: s.t('cst_title'), onTap: () => context.push('/livreur/statistiques')),
        CompactTile(key: const Key('c-ratings'), icon: Icons.star_outline, title: s.t('cn_title'), onTap: () => context.push('/livreur/notes')),
      ],
    );
  }
}

// ── Rythme ───────────────────────────────────────────────────────────────────────────────────

class CourierRhythmScreen extends StatelessWidget {
  const CourierRhythmScreen({super.key});
  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: Text(S.of(context).t('cr_title'))),
    body: RemotePage<Map<String, dynamic>>(
      load: (api) async => jsonMap(await api.fn('courierMyProfile', {})),
      builder: (context, d, reload) => [_RhythmForm(key: ValueKey(d.hashCode), data: d, onSaved: reload)],
    ),
  );
}

class _RhythmForm extends StatefulWidget {
  const _RhythmForm({super.key, required this.data, required this.onSaved});
  final Map<String, dynamic> data;
  final Future<void> Function() onSaved;
  @override
  State<_RhythmForm> createState() => _RhythmFormState();
}

class _RhythmFormState extends State<_RhythmForm> {
  late final Map<String, dynamic> _presence = jsonMap(widget.data['presence']);
  late final Map<String, dynamic> _policy = jsonMap(widget.data['policy']);
  late final Map<String, List<(String, String)>> _slots = {
    for (final e in jsonMap(_presence['schedule']).entries)
      e.key: [for (final x in (e.value as List? ?? const [])) if (x is List && x.length == 2) ('${x[0]}', '${x[1]}')],
  };
  late final Map<String, int?> _limits = {
    for (final k in const ['idle_minutes', 'battery_min', 'own_max_hours_day', 'own_break_after_hours', 'own_max_jobs_day', 'own_max_hours_week'])
      k: asIntOrNull(_presence[k]),
  };

  String _hm(TimeOfDay t) => '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}';

  Future<void> _addSlot(String day) async {
    final a = await showTimePicker(context: context, initialTime: const TimeOfDay(hour: 8, minute: 0), helpText: S.of(context).t('cr_from'));
    if (a == null || !mounted) return;
    final b = await showTimePicker(context: context, initialTime: const TimeOfDay(hour: 12, minute: 0), helpText: S.of(context).t('cr_to'));
    if (b == null || !mounted) return;
    setState(() => _slots.putIfAbsent(day, () => []).add((_hm(a), _hm(b))));
  }

  Future<void> _editLimits() async {
    final s = S.of(context);
    AskField f(String k, int min, int max, [Object? ceiling]) {
      final top = asIntOrNull(ceiling);
      return AskField(k, s.t('cr_f_$k'),
          kind: AskKind.number, required: false, initial: _limits[k], min: min, max: top ?? max, help: top == null ? s.t('cr_noLimit') : s.t('cr_ceiling', {'n': '$top'}));
    }

    final v = await askSheet(context, title: s.t('cr_limits'), confirm: s.t('rs_confirm'), fields: [
      f('idle_minutes', 5, 240),
      f('battery_min', 5, 50),
      f('own_max_hours_day', 1, 24, _policy['max_hours_day']),
      if (_policy['break_minutes'] != null) f('own_break_after_hours', 1, 24, _policy['break_after_hours']),
      f('own_max_jobs_day', 1, 200, _policy['max_jobs_day']),
      f('own_max_hours_week', 1, 168, _policy['max_hours_week']),
    ]);
    if (v != null && mounted) setState(() => _limits.updateAll((k, _) => v[k] as int?));
  }

  Future<void> _save() async {
    final ok = await runAction(
      context,
      (api) => api.fn('courierPresenceSave', {
        'schedule': {
          for (final e in _slots.entries)
            if (e.value.isNotEmpty) e.key: [for (final (a, b) in e.value) [a, b]],
        },
        ..._limits,
      }),
      done: S.of(context).t('rs_done'),
    );
    if (ok) await widget.onSaved();
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final shift = jsonMap(jsonMap(widget.data['availability'])['shift']);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(s.t('cr_intro')),
        if (shift.isNotEmpty) ...[
          SectionTitle(s.t('cr_shift')),
          SegmentedButton<String>(
            segments: [
              ButtonSegment(value: 'day', label: Text(s.t('cr_day')), icon: const Icon(Icons.wb_sunny_outlined)),
              ButtonSegment(value: 'night', label: Text(s.t('cr_night')), icon: const Icon(Icons.nightlight_outlined)),
            ],
            emptySelectionAllowed: true,
            selected: {if (shift['mine'] != null) '${shift['mine']}'},
            onSelectionChanged: (v) async {
              final ok = await runAction(context, (api) => api.fn('courierShiftSave', {'shift': v.isEmpty ? null : v.first}), done: s.t('rs_done'));
              if (ok) await widget.onSaved();
            },
          ),
        ],
        SectionTitle(s.t('cr_slots')),
        for (var d = 1; d <= 7; d++)
          ListTile(
            contentPadding: EdgeInsets.zero,
            title: Text(s.t('cr_d$d')),
            subtitle: (_slots['$d'] ?? const []).isEmpty
                ? Text(s.t('cr_noSlot'))
                : Wrap(
                    spacing: 6,
                    children: [
                      for (final x in _slots['$d']!)
                        InputChip(
                          label: Text('${x.$1} - ${x.$2}'),
                          deleteButtonTooltipMessage: s.t('cr_removeSlot'),
                          onDeleted: () => setState(() => _slots['$d']!.remove(x)),
                        ),
                    ],
                  ),
            trailing: IconButton(
              key: Key('cr-add-$d'),
              tooltip: s.t('cr_addSlot', {'d': s.t('cr_d$d')}),
              onPressed: (_slots['$d']?.length ?? 0) >= 4 ? null : () => _addSlot('$d'),
              icon: const Icon(Icons.add),
            ),
          ),
        SectionTitle(s.t('cr_limits'), trailing: TextButton(key: const Key('cr-limits'), onPressed: _editLimits, child: Text(s.t('rs_edit')))),
        for (final e in _limits.entries)
          if (e.value != null)
            ListTile(contentPadding: EdgeInsets.zero, dense: true, title: Text(s.t('cr_f_${e.key}')), trailing: Text('${e.value}')),
        if (_limits.values.every((v) => v == null)) Text(s.t('cr_noLimit')),
        const SizedBox(height: 16),
        ActionButton(key: const Key('cr-save'), label: s.t('save'), icon: Icons.check, style: ActionStyle.filled, onPressed: _save),
      ],
    );
  }
}

// ── Historique ───────────────────────────────────────────────────────────────────────────────

/// Début et fin d'un mois civil à l'heure de Porto-Novo (UTC+1, sans changement d'heure).
({String from, String to}) beninMonth(int year, int month) => (
  from: DateTime.utc(year, month).subtract(const Duration(hours: 1)).toIso8601String(),
  to: DateTime.utc(year, month + 1).subtract(const Duration(hours: 1)).toIso8601String(),
);

class CourierHistoryScreen extends StatefulWidget {
  const CourierHistoryScreen({super.key});
  @override
  State<CourierHistoryScreen> createState() => _CourierHistoryScreenState();
}

class _CourierHistoryScreenState extends State<CourierHistoryScreen> {
  late DateTime _month = DateTime.utc(_now.year, _now.month);
  DateTime get _now => DateTime.now().toUtc().add(const Duration(hours: 1));

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final key = '${_month.year}-${_month.month.toString().padLeft(2, '0')}';
    final label = DateFormat.yMMMM(s.lang).format(_month);
    final last = _month.year == _now.year && _month.month == _now.month;
    return Scaffold(
      appBar: AppBar(title: Text(s.t('chi_title'))),
      body: Column(
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              IconButton(tooltip: s.t('chi_prev'), onPressed: () => setState(() => _month = DateTime.utc(_month.year, _month.month - 1)), icon: const Icon(Icons.chevron_left)),
              Flexible(child: Text(label, style: Theme.of(context).textTheme.titleMedium, textAlign: TextAlign.center)),
              IconButton(tooltip: s.t('chi_nextMonth'), onPressed: last ? null : () => setState(() => _month = DateTime.utc(_month.year, _month.month + 1)), icon: const Icon(Icons.chevron_right)),
            ],
          ),
          Expanded(
            child: RemotePage<List<Map<String, dynamic>>>(
              key: ValueKey(key),
              load: (api) async {
                final r = beninMonth(_month.year, _month.month);
                return jsonList(jsonMap(await api.fn('courierHistory', {'from': r.from, 'to': r.to}))['courses']);
              },
              isEmpty: (d) => d.isEmpty,
              emptyText: 'chi_none',
              emptyIcon: Icons.history,
              builder: (context, list, _) {
                final done = list.where((c) => c['kind'] != 'collection' && c['status'] != 'failed').length;
                final failed = list.where((c) => c['status'] == 'failed').length;
                final km = list.fold<num>(0, (n, c) => n + _n(c['distance_km']));
                final earned = list.fold<int>(0, (n, c) => n + asInt(c['earning_xof']));
                return [
                  KpiGrid(items: [
                    Kpi(id: 'chi-done', label: s.t('chi_done'), value: '$done', icon: Icons.check_circle_outline),
                    Kpi(id: 'chi-failed', label: s.t('chi_failed'), value: '$failed', icon: Icons.cancel_outlined),
                    Kpi(id: 'chi-km', label: s.t('chi_km'), value: '${_nb(km)} km', icon: Icons.route_outlined),
                    Kpi(id: 'chi-earned', label: s.t('chi_earned'), value: fcfa(context, earned), icon: Icons.payments_outlined),
                  ]),
                  const SizedBox(height: 8),
                  OutlinedButton.icon(
                    key: const Key('chi-statement'),
                    onPressed: () => openOnSite('/livreur/releve?mois=$key'),
                    icon: const Icon(Icons.open_in_new),
                    label: Text(s.t('chi_statement')),
                  ),
                  for (final c in list)
                    Card(
                      child: ListTile(
                        leading: Icon(c['kind'] == 'collection'
                            ? Icons.inventory_2_outlined
                            : c['status'] == 'failed'
                                ? Icons.cancel_outlined
                                : Icons.check_circle_outline),
                        title: Text('${s.t(c['kind'] == 'collection' ? 'chi_collection' : c['status'] == 'failed' ? 'chi_fail' : 'dt_delivered')} · ${c['order_number'] ?? ''}'),
                        subtitle: Text([
                          dateTime(context, _date(c['at'])),
                          '${c['from'] ?? '—'} → ${c['to'] ?? '—'}',
                          [
                            '${_nb(_n(c['distance_km']))} km',
                            if (asInt(c['minutes']) > 0) s.t('fm_min', {'n': '${asInt(c['minutes'])}'}),
                          ].join(' · '),
                          if ('${c['reason'] ?? ''}'.isNotEmpty) '${c['reason']}',
                        ].join('\n')),
                        trailing: Text(fcfa(context, asInt(c['earning_xof']))),
                      ),
                    ),
                ];
              },
            ),
          ),
        ],
      ),
    );
  }
}

// ── Statistiques ─────────────────────────────────────────────────────────────────────────────

const _metrics = [
  ('delivered', '', false),
  ('collections', '', false),
  ('earnings', 'xof', false),
  ('km', 'km', false),
  ('online_min', 'min', false),
  ('avg_accept_min', 'min', true),
  ('avg_pickup_min', 'min', true),
  ('avg_deliver_min', 'min', true),
  ('ontime_pct', '%', false),
  ('fail_pct', '%', true),
  ('reliability_pct', '%', false),
  ('rating_avg', '/ 5', false),
  ('wellbeing_pct', '%', false),
];

class CourierStatsScreen extends StatefulWidget {
  const CourierStatsScreen({super.key});
  @override
  State<CourierStatsScreen> createState() => _CourierStatsScreenState();
}

class _CourierStatsScreenState extends State<CourierStatsScreen> {
  String _period = 'week';

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    String show(Object? v, String unit) => unit == 'xof' ? fcfa(context, asInt(v)) : '${_nb(_n(v))} $unit'.trim();
    return Scaffold(
      appBar: AppBar(title: Text(s.t('cst_title'))),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
            child: Wrap(
              spacing: 8,
              children: [
                for (final p in const ['day', 'week', 'month', 'year'])
                  ChoiceChip(key: Key('cst-$p'), label: Text(s.t('cst_$p')), selected: _period == p, onSelected: (_) => setState(() => _period = p)),
              ],
            ),
          ),
          Expanded(
            child: RemotePage<Map<String, dynamic>>(
              key: ValueKey(_period),
              load: (api) async => jsonMap(await api.fn('courierStatsView', {'period': _period})),
              isEmpty: (d) => d['ready'] != true,
              emptyText: 'cst_none',
              emptyIcon: Icons.insights_outlined,
              builder: (context, d, _) {
                final me = jsonMap(d['me']);
                final prev = jsonMap(d['previous']);
                final team = jsonMap(d['team']);
                final rank = jsonMap(d['ranking']);
                return [
                  Card(
                    child: ListTile(
                      leading: const Icon(Icons.emoji_events_outlined, size: 36),
                      title: Text(me['score'] == null ? '—' : '${_nb(_n(me['score']))} / 100', style: Theme.of(context).textTheme.headlineSmall),
                      subtitle: Text(rank['me'] == null
                          ? s.t('cst_unranked', {'n': '${asInt(d['min_courses'])}'})
                          : s.t('cst_rank', {'a': '${rank['me']}', 'b': '${rank['of']}'})),
                    ),
                  ),
                  for (final (k, unit, _) in _metrics)
                    if (me[k] != null)
                      ListTile(
                        contentPadding: EdgeInsets.zero,
                        title: Text(s.t('cst_m_$k')),
                        subtitle: Text([
                          if (prev[k] != null) s.t('cst_before', {'v': show(prev[k], unit)}),
                          if (k != 'earnings' && team[k] != null) s.t('cst_team', {'v': show(team[k], unit)}),
                        ].join(' · ')),
                        trailing: Text(show(me[k], unit), style: Theme.of(context).textTheme.titleMedium),
                      ),
                  if (jsonList(me['zones']).isNotEmpty) ...[
                    SectionTitle(s.t('cst_zones')),
                    for (final z in jsonList(me['zones'])) Text('${z['zone']} · ${asInt(z['n'])}'),
                  ],
                  if (jsonList(rank['top']).isNotEmpty) ...[
                    SectionTitle(s.t('cst_ranking')),
                    for (final r in jsonList(rank['top']))
                      ListTile(dense: true, contentPadding: EdgeInsets.zero, leading: Text('${r['rank']}'), title: Text('${r['name']}'), trailing: Text('${r['score']}')),
                    Text(s.t('cst_rankingHelp'), style: Theme.of(context).textTheme.bodySmall),
                  ],
                ];
              },
            ),
          ),
        ],
      ),
    );
  }
}

// ── Notes ────────────────────────────────────────────────────────────────────────────────────

class CourierRatingsScreen extends StatelessWidget {
  const CourierRatingsScreen({super.key});
  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    return Scaffold(
      appBar: AppBar(title: Text(s.t('cn_title'))),
      body: RemotePage<Map<String, dynamic>>(
        load: (api) async => jsonMap(await api.fn('courierMyRatings', {})),
        isEmpty: (d) => asInt(d['count']) == 0,
        emptyText: 'cn_none',
        emptyIcon: Icons.star_outline,
        builder: (context, d, _) => [
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: const Icon(Icons.star, color: Brand.gold, size: 36),
            title: Text('${_nb(_n(d['average']))} / 5', style: Theme.of(context).textTheme.headlineSmall),
            subtitle: Text(s.t('cn_count', {'n': '${asInt(d['count'])}'})),
          ),
          Text(s.t('cn_public'), style: Theme.of(context).textTheme.bodySmall),
          for (final r in jsonList(d['items']))
            Card(
              child: ListTile(
                title: Text('${asInt(r['stars'])} / 5'),
                subtitle: Text([dateTime(context, _date(r['created_at']), time: false), '${r['comment'] ?? ''}'].where((v) => v.isNotEmpty).join('\n')),
              ),
            ),
        ],
      ),
    );
  }
}
