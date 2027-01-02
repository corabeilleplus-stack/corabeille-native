// Ordres de production envoyés à la miellerie : création, suivi, étiquette, numéros des pots,
// machines (pause ou arrêt, jamais de démarrage à distance) et réglages de l'administrateur.
import 'dart:convert';
import 'dart:math';

import 'package:material_ui/material_ui.dart';

import '../core/json.dart';
import '../strings.dart';
import '../ui/ask.dart';
import '../ui/common.dart';
import '../ui/dashboard.dart';
import '../ui/remote.dart';

const kProductionRoles = {'admin', 'operations_manager', 'shop_manager', 'field_technician'};
const _workshopRoles = ['operateur', 'responsable', 'qualite', 'administrateur', 'comptable'];

DateTime? _date(Object? v) => DateTime.tryParse('${v ?? ''}');
bool _open(Map<String, dynamic> o) => o['status'] != 'done' && o['status'] != 'cancelled';

/// Identifiant choisi par l'appareil : un renvoi après coupure ne crée pas un second ordre.
String newOrderId() {
  final r = Random.secure();
  final b = [for (var i = 0; i < 16; i++) r.nextInt(256)];
  b[6] = (b[6] & 0x0f) | 0x40;
  b[8] = (b[8] & 0x3f) | 0x80;
  final h = b.map((x) => x.toRadixString(16).padLeft(2, '0')).join();
  return '${h.substring(0, 8)}-${h.substring(8, 12)}-${h.substring(12, 16)}-${h.substring(16, 20)}-${h.substring(20)}';
}

class ProductionOrdersScreen extends StatefulWidget {
  const ProductionOrdersScreen({super.key});
  @override
  State<ProductionOrdersScreen> createState() => _ProductionOrdersScreenState();
}

class _ProductionOrdersScreenState extends State<ProductionOrdersScreen> {
  String _nextId = newOrderId();

  Future<void> _create(Map<String, dynamic> b, Future<void> Function() reload) async {
    final s = S.of(context);
    final sites = [for (final x in jsonList(b['sites'])) if (x['active'] == true) x];
    final v = await askSheet(context, title: s.t('pdo_new'), intro: s.t('pdo_newHelp'), confirm: s.t('pdo_send'), fields: [
      if (sites.length > 1) AskField('link_id', s.t('pdo_site'), kind: AskKind.choice, options: [for (final x in sites) ('${x['id']}', '${x['name']}')]),
      AskField('product_id', s.t('pdo_product'), kind: AskKind.choice, options: [
        for (final p in jsonList(b['formats'])) ('${p['product_id']}', '${p['name']} (${p['net_g']} g) · ${s.t('pdo_stock', {'n': '${asInt(p['stock'])}'})}'),
      ]),
      AskField('quantity', s.t('pdo_qty'), kind: AskKind.number, min: 1, max: 5000),
      AskField('due_on', s.t('pdo_due'), kind: AskKind.date, required: false),
      AskField('note', s.t('pdo_note'), required: false),
    ]);
    if (v == null || !mounted) return;
    final ok = await runAction(context, (api) => api.fn('productionOrderCreate', {'id': _nextId, 'link_id': '${sites.first['id']}', ...v}), done: s.t('pdo_sent'));
    if (!ok) return;
    _nextId = newOrderId();
    await reload();
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    return Scaffold(
      appBar: AppBar(title: Text(s.t('pdo_title'))),
      body: RemotePage<Map<String, dynamic>>(
        load: (api) async => jsonMap(await api.fn('productionBoard', {})),
        isEmpty: (b) => b['ready'] != true,
        emptyText: 'pdo_notReady',
        emptyIcon: Icons.factory_outlined,
        every: (b) => Duration(seconds: jsonList(b['orders']).any(_open) || jsonList(b['machines']).any((m) => m['job'] != null) ? 15 : 60),
        builder: (context, b, reload) {
          final sites = [for (final x in jsonList(b['sites'])) if (x['active'] == true) x];
          final orders = jsonList(b['orders']);
          final machines = jsonList(b['machines']);
          return [
            Text(s.t('pdo_intro')),
            const SizedBox(height: 12),
            if (sites.isEmpty || jsonList(b['formats']).isEmpty)
              Text(s.t(sites.isEmpty ? 'pdo_noSite' : 'pdo_noFormat'))
            else
              ActionButton(key: const Key('pd-new'), label: s.t('pdo_new'), icon: Icons.add, style: ActionStyle.filled, onPressed: () => _create(b, reload)),
            SectionTitle(s.t('pdo_orders')),
            if (orders.isEmpty) EmptyState(s.t('pdo_none'), icon: Icons.factory_outlined),
            for (final o in orders) _order(context, o, reload),
            if (machines.isNotEmpty) ...[
              SectionTitle(s.t('pdo_machines')),
              Text(s.t('pdo_machinesHelp'), style: Theme.of(context).textTheme.bodySmall),
              for (final m in machines) _machine(context, m, reload),
            ],
            if (b['admin'] == true) ..._settings(context, b, reload),
          ];
        },
      ),
    );
  }

  Widget _order(BuildContext context, Map<String, dynamic> o, Future<void> Function() reload) {
    final s = S.of(context);
    final lots = [for (final l in (o['lots'] as List? ?? const [])) '$l'];
    return Card(
      key: Key('pd-order-${o['n']}'),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text('${s.t('pdo_number')} ${o['n']} · ${o['product'] ?? ''}', style: Theme.of(context).textTheme.titleMedium),
            Text(s.has('pdo_s_${o['status']}') ? s.t('pdo_s_${o['status']}') : '${o['status']}', style: const TextStyle(fontWeight: FontWeight.w600)),
            Text(s.t('pdo_progress', {'a': '${asInt(o['produced'])}', 'b': '${asInt(o['quantity'])}', 'c': '${asInt(o['stocked'])}'})),
            Text([
              dateTime(context, _date(o['created_at'])),
              if (o['due_on'] != null) s.t('pdo_before', {'d': dateTime(context, _date(o['due_on']), time: false)}),
            ].join(' · ')),
            if ('${o['note'] ?? ''}'.isNotEmpty) Text('${o['note']}'),
            if (o['automatic'] == true) Text(s.t('pdo_auto'), style: Theme.of(context).textTheme.bodySmall),
            if ('${o['reason'] ?? ''}'.isNotEmpty) Text('${o['reason']}'),
            if (lots.isNotEmpty) Text('${s.t('pdo_lots')} ${lots.join(', ')}'),
            Wrap(
              spacing: 8,
              children: [
                if (o['label'] != null) TextButton.icon(onPressed: () => _label(context, o), icon: const Icon(Icons.image_outlined), label: Text(s.t('pdo_label'))),
                if (lots.isNotEmpty) TextButton.icon(onPressed: () => _units(context, o), icon: const Icon(Icons.numbers), label: Text(s.t('pdo_units'))),
                if (_open(o))
                  ActionButton(
                    key: Key('pd-cancel-${o['n']}'),
                    label: s.t('pdo_cancel'),
                    onPressed: () async {
                      final ok = await askSheet(context, title: s.t('pdo_cancel'), intro: s.t('pdo_cancelAsk'), confirm: s.t('pdo_cancelYes'), danger: true);
                      if (ok == null || !context.mounted) return;
                      if (await runAction(context, (api) => api.fn('productionOrderCancel', {'id': '${o['id']}'}), done: s.t('pdo_cancelled'))) await reload();
                    },
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  void _label(BuildContext context, Map<String, dynamic> o) => showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: true,
    builder: (context) => SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: RemoteSection<String>(
        quiet: false,
        load: (api) async => '${await api.fn('productionOrderLabel', {'id': '${o['id']}'}) ?? ''}',
        isEmpty: (d) => d.isEmpty,
        builder: (context, d, _) => [
          Image.memory(base64Decode(d), semanticLabel: S.of(context).t('pdo_labelAlt', {'p': '${o['product'] ?? ''}'}), errorBuilder: (c, _, _) => Text(S.of(c).t('rs_error'))),
        ],
      ),
    ),
  );

  void _units(BuildContext context, Map<String, dynamic> o) => showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: true,
    builder: (context) => SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: RemoteSection<List<Map<String, dynamic>>>(
        quiet: false,
        load: (api) async => jsonList(await api.fn('productionOrderUnits', {'id': '${o['id']}'})),
        isEmpty: (d) => d.isEmpty,
        builder: (context, list, _) => [for (final (i, u) in list.indexed) ListTile(dense: true, leading: Text('${i + 1}'), title: Text('${u['serial']}'))],
      ),
    ),
  );

  Widget _machine(BuildContext context, Map<String, dynamic> m, Future<void> Function() reload) {
    final s = S.of(context);
    final job = jsonMap(m['job']);
    final state = m['reachable'] == true ? '${m['status']}' : 'unreachable';
    Future<void> hold(String command) async {
      final ok = await runAction(
        context,
        (api) => api.fn('productionMachineHold', {'link_id': '${m['link_id']}', 'machine_id': asInt(m['machine_id']), 'job': asInt(job['id']), 'command': command}),
        done: s.t('pdo_machineSent'),
      );
      if (ok) await reload();
    }

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text('${m['name'] ?? ''}', style: Theme.of(context).textTheme.titleMedium),
            Text(s.has('pdo_m_$state') ? s.t('pdo_m_$state') : state),
            if (job.isNotEmpty) ...[
              Text([if ('${job['lot'] ?? ''}'.isNotEmpty) '${job['lot']}', s.t('pdo_jobCount', {'a': '${asInt(job['sent'])}', 'b': '${asInt(job['quantity'])}'})].join(' · ')),
              const SizedBox(height: 6),
              LinearProgressIndicator(value: asInt(job['quantity']) == 0 ? null : asInt(job['sent']) / asInt(job['quantity']), semanticsLabel: '${m['name']}'),
              if (job['wanted'] == 'pause') Text(s.t('pdo_resumeThere')),
              if (job['wanted'] != 'stop')
                Wrap(
                  spacing: 8,
                  children: [
                    if (job['wanted'] == 'run') ActionButton(key: Key('pd-pause-${m['machine_id']}'), label: s.t('pdo_pause'), icon: Icons.pause, onPressed: () => hold('pause')),
                    ActionButton(
                      key: Key('pd-stop-${m['machine_id']}'),
                      label: s.t('pdo_stop'),
                      icon: Icons.stop,
                      onPressed: () async {
                        final ok = await askSheet(context, title: s.t('pdo_stop'), intro: s.t('pdo_stopAsk'), confirm: s.t('pdo_stopYes'), danger: true);
                        if (ok != null && context.mounted) await hold('stop');
                      },
                    ),
                  ],
                ),
            ],
          ],
        ),
      ),
    );
  }

  List<Widget> _settings(BuildContext context, Map<String, dynamic> b, Future<void> Function() reload) {
    final s = S.of(context);
    final sites = jsonList(b['sites']);
    final free = [for (final l in jsonList(b['links'])) if (!sites.any((x) => x['id'] == l['id'])) l];
    final formats = jsonList(b['formats']);
    final staff = jsonList(b['staff']);
    Future<void> save(String fn, Map<String, dynamic> body) async {
      if (await runAction(context, (api) => api.fn(fn, body), done: s.t('rs_done'))) await reload();
    }

    return [
      SectionTitle(s.t('pdo_settings')),
      ListGroup(
        title: s.t('pdo_sites'),
        children: [
          for (final x in sites)
            CompactTile(
              icon: Icons.home_work_outlined,
              title: '${x['name']}',
              subtitle: x['last_seen_at'] == null ? s.t('pdo_neverSeen') : s.t('pdo_lastSeen', {'d': dateTime(context, _date(x['last_seen_at']))}),
            ),
          if (free.isNotEmpty)
            CompactTile(
              key: const Key('pd-site'),
              icon: Icons.add_link,
              title: s.t('pdo_addSite'),
              onTap: () async {
                final v = await askSheet(context, title: s.t('pdo_addSite'), fields: [
                  AskField('link_id', s.t('pdo_link'), kind: AskKind.choice, options: [for (final l in free) ('${l['id']}', '${l['name']}')]),
                ]);
                if (v != null) await save('productionSiteAdd', v);
              },
            ),
        ],
      ),
      ListGroup(
        title: s.t('pdo_formats'),
        footer: s.t('pdo_targetHelp'),
        children: [
          for (final p in jsonList(b['products']))
            Builder(builder: (context) {
              final f = formats.where((x) => x['product_id'] == p['id']).firstOrNull;
              return CompactTile(
                key: Key('pd-format-${p['id']}'),
                icon: Icons.straighten,
                title: '${p['name']}',
                subtitle: f == null ? s.t('pdo_noFormatYet') : '${f['net_g']} g ± ${f['tolerance_g']} g · ${s.t('pdo_months', {'n': '${f['shelf_months']}'})}',
                onTap: () async {
                  final v = await askSheet(context, title: '${p['name']}', fields: [
                    AskField('net_g', s.t('pdo_net'), kind: AskKind.number, initial: f?['net_g'], min: 1, max: 1000000),
                    AskField('tolerance_g', s.t('pdo_tol'), kind: AskKind.number, initial: f?['tolerance_g'], max: 1000000),
                    AskField('shelf_months', s.t('pdo_shelf'), kind: AskKind.number, initial: f?['shelf_months'], min: 1, max: 120),
                    AskField('target_stock', s.t('pdo_target'), kind: AskKind.number, required: false, initial: f?['target_stock'], min: 1, max: 100000),
                  ]);
                  if (v != null) await save('productionFormatSave', {'product_id': '${p['id']}', ...v});
                },
              );
            }),
        ],
      ),
      for (final x in sites)
        ListGroup(
          title: '${s.t('pdo_staff')} · ${x['name']}',
          children: [
            for (final p in jsonList(b['people']))
              Builder(builder: (context) {
                final role = staff.where((y) => y['link_id'] == x['id'] && y['user_id'] == p['id']).firstOrNull?['role'];
                return CompactTile(
                  key: Key('pd-staff-${p['id']}'),
                  icon: Icons.person_outline,
                  title: '${p['name'] ?? '—'}',
                  subtitle: s.t(role == null ? 'pdo_noRole' : 'pdo_r_$role'),
                  onTap: () async {
                    final v = await askSheet(context, title: '${p['name'] ?? '—'}', fields: [
                      AskField('role', s.t('pdo_role'), kind: AskKind.choice, initial: role ?? '', options: [('', s.t('pdo_noRole')), for (final r in _workshopRoles) (r, s.t('pdo_r_$r'))]),
                    ]);
                    if (v != null) await save('productionStaffSet', {'link_id': '${x['id']}', 'user_id': '${p['id']}', 'role': v['role']});
                  },
                );
              }),
          ],
        ),
    ];
  }
}
