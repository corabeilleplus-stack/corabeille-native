// Statistiques de l'équipe (parité du 28/12/2026) : même analyse que le site (/admin/statistiques,
// statsAnalysis). Une période au choix comparée à la précédente ; chaque rôle ne reçoit que ses
// domaines, calculés par le serveur (totaux seulement) ; suggestions ; export CSV partagé.
import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';
import 'package:share_plus/share_plus.dart';

import '../core/json.dart';
import '../strings.dart';
import '../ui/common.dart';
import '../theme.dart';

const kStatsRoles = {
  'admin', 'academic_manager', 'commercial_manager', 'shop_manager', 'field_technician', 'marketing_manager', 'operations_manager',
};
const _networks = {
  'facebook': 'Facebook', 'instagram': 'Instagram', 'threads': 'Threads', 'linkedin': 'LinkedIn', 'x': 'X', 'youtube': 'YouTube',
  'tiktok': 'TikTok', 'telegram': 'Telegram', 'pinterest': 'Pinterest', 'bluesky': 'Bluesky', 'mastodon': 'Mastodon', 'reddit': 'Reddit',
};

/// Un indicateur : valeur, valeur de la période précédente (facultative), format.
class StatKpi {
  const StatKpi(this.label, this.value, {this.prev, this.money = false, this.unit});
  final String label;
  final num? value;
  final num? prev;
  final bool money;
  final String? unit;
}

class StatTable {
  const StatTable(this.title, this.head, this.rows);
  final String? title;
  final List<String> head;
  final List<List<String>> rows;
}

class StatSection {
  const StatSection(this.title, {this.kpis = const [], this.tables = const [], this.note, this.series});
  final String title;
  final List<StatKpi> kpis;
  final List<StatTable> tables;
  final String? note;
  final List<(String, num)>? series;
}

num? _n(dynamic v) => v == null ? null : (v is num ? v : num.tryParse('$v'));

/// Sections affichées, construites à partir de la réponse du serveur (mêmes règles que le site).
List<StatSection> statSections(BuildContext context, Map<String, dynamic> d) {
  final s = S.of(context);
  String num0(dynamic v) => _n(v) == null ? '—' : '${_n(v)}';
  final out = <StatSection>[];
  final sales = d['sales'] is Map ? jsonMap(d['sales']) : null;
  if (sales != null && sales['today_only'] == true) {
    out.add(StatSection(s.t('sa_salesToday'), kpis: [
      StatKpi(s.t('sa_paidToday'), _n(sales['paid_orders'])),
      StatKpi(s.t('sa_revenueToday'), _n(sales['revenue_xof']), money: true),
    ], note: s.t('sa_resetDaily')));
  } else if (sales != null) {
    out.add(StatSection(
      s.t('sa_sales'),
      kpis: [
        StatKpi(s.t('sa_revenue'), _n(sales['revenue_xof']), prev: _n(sales['prev_revenue_xof']), money: true),
        StatKpi(s.t('sa_paidOrders'), _n(sales['paid_orders']), prev: _n(sales['prev_paid_orders'])),
        StatKpi(s.t('sa_basket'), _n(sales['avg_basket_xof']), prev: _n(sales['prev_avg_basket_xof']), money: true),
        StatKpi(s.t('sa_unpaid'), _n(sales['unpaid_orders'])),
        StatKpi(s.t('sa_paidShare'), _n(sales['paid_share']), unit: '%'),
        if (sales['refunds_validated'] != null) StatKpi(s.t('sa_refunds'), _n(sales['refunds_validated'])),
      ],
      series: [for (final p in jsonList(sales['series'])) ('${p['k']}', _n(p['v']) ?? 0)],
      tables: [
        StatTable(s.t('sa_topProducts'), [s.t('sa_product'), s.t('sa_quantity'), s.t('sa_amount')], [
          for (final p in jsonList(sales['top_products'])) ['${p['name']}', num0(p['quantity']), fcfa(context, asIntOrNull(p['revenue_xof']))],
        ]),
      ],
    ));
  }
  final inbox = d['inbox'] is Map ? jsonMap(d['inbox']) : null;
  if (inbox != null) {
    out.add(StatSection(s.t('sa_inbox'), tables: [
      StatTable(null, [s.t('sa_box'), s.t('sa_received'), s.t('sa_before'), s.t('sa_firstReply'), s.t('sa_late')], [
        for (final b in jsonList(inbox['boxes']))
          [
            '${b['label']}',
            num0(b['received']),
            num0(b['prev_received']),
            b['avg_first_response_h'] == null ? '—' : '${b['avg_first_response_h']} h',
            b['response_hours'] != null ? num0(b['late']) : '—',
          ],
      ]),
      if (jsonList(inbox['categories']).isNotEmpty)
        StatTable(s.t('sa_byCategory'), [s.t('sa_category'), s.t('sa_requests')], [
          for (final c in jsonList(inbox['categories'])) ['${c['label']}', num0(c['count'])],
        ]),
    ]));
  }
  final delivery = d['delivery'] is Map ? jsonMap(d['delivery']) : null;
  final field = d['field'] is Map ? jsonMap(d['field']) : null;
  final diag = d['diagnostics'] is Map ? jsonMap(d['diagnostics']) : null;
  if (delivery != null || field != null || diag != null) {
    out.add(StatSection(s.t('sa_deliveryField'), kpis: [
      if (delivery != null) ...[
        StatKpi(s.t('sa_delivered'), _n(delivery['delivered']), prev: _n(delivery['prev_delivered'])),
        StatKpi(s.t('sa_failed'), _n(delivery['failed'])),
        StatKpi(s.t('sa_avgDelivery'), _n(delivery['avg_hours']), unit: 'h'),
      ],
      if (field != null) StatKpi(s.t('sa_missionsDone'), _n(field['missions_done']), prev: _n(field['prev_missions_done'])),
      if (diag != null) ...[
        StatKpi(s.t('sa_diagReceived'), _n(diag['received'])),
        StatKpi(s.t('sa_diagTreated'), _n(diag['treated'])),
      ],
    ]));
  }
  final f = d['formations'] is Map ? jsonMap(d['formations']) : null;
  if (f != null) {
    final status = f['status'] is Map ? jsonMap(f['status']) : const <String, dynamic>{};
    out.add(StatSection(s.t('sa_formations'), kpis: [
      StatKpi(s.t('sa_registrations'), _n(f['registrations'])),
      StatKpi(s.t('sa_paidAmount'), _n(f['paid_xof']), money: true),
      StatKpi(s.t('sa_onlineLearners'), _n(f['online_learners'])),
      StatKpi(s.t('sa_coursesDone'), _n(f['online_completed'])),
    ], tables: [
      StatTable(null, [s.t('sa_status'), s.t('sa_registrationsShort')], [
        for (final e in status.entries) [s.has('sa_reg_${e.key}') ? s.t('sa_reg_${e.key}') : e.key, num0(e.value)],
      ]),
    ]));
  }
  final c = d['contacts'] is Map ? jsonMap(d['contacts']) : null;
  if (c != null) {
    final sources = c['sources'] is Map ? jsonMap(c['sources']) : const <String, dynamic>{};
    final stages = c['stages'] is Map ? jsonMap(c['stages']) : const <String, dynamic>{};
    out.add(StatSection(s.t('sa_contacts'), kpis: [
      StatKpi(s.t('sa_newContacts'), _n(c['new']), prev: _n(c['prev_new'])),
      StatKpi(s.t('sa_totalContacts'), _n(c['total'])),
    ], tables: [
      StatTable(null, [s.t('sa_origin'), s.t('sa_contacts')], [for (final e in sources.entries) [e.key, num0(e.value)]]),
      StatTable(null, [s.t('sa_stage'), s.t('sa_contacts')], [
        for (final e in stages.entries) [s.has('sa_stage_${e.key}') ? s.t('sa_stage_${e.key}') : e.key, num0(e.value)],
      ]),
    ]));
  }
  final so = d['social'] is Map ? jsonMap(d['social']) : null;
  if (so != null) {
    final ads = so['ads'] is Map ? jsonMap(so['ads']) : null;
    final lives = so['lives'] is Map ? jsonMap(so['lives']) : null;
    String net(dynamic k) => _networks['$k'] ?? '$k';
    out.add(StatSection(s.t('sa_social'), kpis: [
      StatKpi(s.t('sa_socialVisits'), _n(so['visits']), prev: _n(so['prev_visits'])),
      if (ads != null) ...[
        StatKpi(s.t('sa_adsReach'), _n(ads['reach'])),
        StatKpi(s.t('sa_adsClicks'), _n(ads['clicks'])),
        StatKpi(s.t('sa_adsSpent'), _n(ads['spent_xof']), money: true),
      ],
      if (lives != null) ...[
        StatKpi(s.t('sa_lives'), _n(lives['count'])),
        StatKpi(s.t('sa_livesMinutes'), _n(lives['minutes'])),
      ],
    ], tables: [
      StatTable(null, [s.t('sa_network'), s.t('sa_visitsBrought')], [for (final v in jsonList(so['visits_by_network'])) [net(v['network']), num0(v['visits'])]]),
      StatTable(null, [s.t('sa_network'), s.t('sa_published'), s.t('sa_failures')], [
        for (final v in jsonList(so['by_network'])) [net(v['network']), num0(v['sent']), num0(v['failed'])],
      ]),
      StatTable(s.t('sa_topPosts'), [s.t('sa_post'), s.t('sa_visits')], [for (final p in jsonList(so['top_posts'])) ['${p['label']}', num0(p['visits'])]]),
    ], note: s.t('sa_socialNote')));
  }
  return out;
}

/// CSV des totaux affichés (jamais de donnée personnelle) : domaine ; indicateur ; période ; avant.
String statsCsv(List<StatSection> sections) {
  String cell(Object? v) {
    final t = '${v ?? ''}';
    return RegExp(r'[;"\n\r]').hasMatch(t) ? '"${t.replaceAll('"', '""')}"' : t;
  }

  final b = StringBuffer('\uFEFF');
  for (final sec in sections) {
    for (final k in sec.kpis) {
      b.write('${[sec.title, k.unit == null ? k.label : '${k.label} (${k.unit})', k.value, k.prev].map(cell).join(';')}\r\n');
    }
    for (final t in sec.tables) {
      for (final r in t.rows) {
        b.write('${[sec.title, '${t.title ?? t.head.first} : ${r.first}', ...r.skip(1)].map(cell).join(';')}\r\n');
      }
    }
  }
  return b.toString();
}

class StaffStatsScreen extends StatefulWidget {
  const StaffStatsScreen({super.key});
  @override
  State<StaffStatsScreen> createState() => _StaffStatsScreenState();
}

class _StaffStatsScreenState extends State<StaffStatsScreen> {
  String _preset = '30d';
  DateTimeRange? _custom;
  Map<String, dynamic>? _d;
  Object? _error;
  bool _loading = false;

  @override
  void initState() {
    super.initState();
    unawaited(Future<void>.microtask(_load));
  }

  String _iso(DateTime d) => d.toIso8601String().substring(0, 10);

  Future<void> _load() async {
    if (_preset == 'custom' && _custom == null) return;
    setState(() => (_loading = true, _error = null));
    try {
      final r = jsonMap(await AppScope.of(context).api.fn('statsAnalysis', _preset == 'custom' ? {'from': _iso(_custom!.start), 'to': _iso(_custom!.end)} : {'preset': _preset}));
      if (mounted) setState(() => _d = r);
    } catch (e) {
      if (mounted) setState(() => _error = e);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _export(List<StatSection> sections) async {
    final s = S.of(context);
    final messenger = ScaffoldMessenger.of(context);
    final from = '${jsonMap(_d!['period'])['from'] ?? ''}';
    final name = 'statistiques-${from.length >= 10 ? from.substring(0, 10) : 'periode'}.csv';
    final csv = '${s.t('sa_csvHead')}\r\n${statsCsv(sections).substring(1)}';
    try {
      await SharePlus.instance.share(ShareParams(
        files: [XFile.fromData(Uint8List.fromList(utf8.encode('\uFEFF$csv')), mimeType: 'text/csv', name: name)],
        fileNameOverrides: [name],
        subject: name,
      ));
    } catch (e) {
      if (mounted) messenger.showSnackBar(SnackBar(content: Text(errorText(context, e))));
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final d = _d;
    final sections = d == null ? const <StatSection>[] : statSections(context, d);
    final suggestions = d == null ? const <Map<String, dynamic>>[] : jsonList(d['suggestions']);
    final period = d == null ? null : jsonMap(d['period']);
    return Scaffold(
      appBar: AppBar(title: Text(s.t('sa_title')), actions: [
        if (d != null && sections.isNotEmpty)
          IconButton(key: const Key('st-csv'), tooltip: s.t('sa_csv'), icon: const Icon(Icons.ios_share), onPressed: () => _export(sections)),
      ]),
      body: RefreshIndicator(
        onRefresh: _load,
        child: ListView(padding: const EdgeInsets.fromLTRB(12, 8, 12, 32), children: [
          Text(s.t('sa_intro'), style: Theme.of(context).textTheme.bodySmall),
          const SizedBox(height: 8),
          Wrap(spacing: 6, runSpacing: 4, children: [
            for (final p in ['7d', '30d', '90d', '12m', 'custom'])
              ChoiceChip(
                key: Key('st-p-$p'),
                label: Text(s.t('sa_p_$p')),
                selected: _preset == p,
                onSelected: (_) async {
                  if (p == 'custom') {
                    final now = DateTime.now();
                    final r = await showDateRangePicker(context: context, firstDate: DateTime(2025), lastDate: now);
                    if (r == null) return;
                    if (r.end.difference(r.start).inDays > 365) {
                      if (context.mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(s.t('sa_tooLong'))));
                      return;
                    }
                    _custom = r;
                  }
                  setState(() => _preset = p);
                  await _load();
                },
              ),
          ]),
          if (period != null)
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Text(
                s.t('sa_period', {
                  'from': dateTime(context, DateTime.tryParse('${period['from']}')?.toLocal(), time: false),
                  'to': dateTime(context, DateTime.tryParse('${period['to']}')?.toLocal(), time: false),
                  'days': '${period['days'] ?? ''}',
                }),
                style: Theme.of(context).textTheme.bodySmall,
              ),
            ),
          if (_loading) const Padding(padding: EdgeInsets.all(24), child: Center(child: CircularProgressIndicator())),
          if (_error != null) ErrorState(_error!, onRetry: _load),
          if (!_loading && _error == null && d != null) ...[
            if (suggestions.isNotEmpty)
              _card(s.t('sa_suggestions'), [
                Text(s.t('sa_suggestionsNote'), style: Theme.of(context).textTheme.bodySmall),
                for (final x in suggestions)
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: Icon(x['level'] == 'alerte' ? Icons.warning_amber : Icons.lightbulb_outline,
                        semanticLabel: s.t(x['level'] == 'alerte' ? 'sa_alert' : 'sa_advice'),
                        color: x['level'] == 'alerte' ? Theme.of(context).colorScheme.error : null),
                    title: Text('${x['text']}'),
                  ),
              ]),
            if (sections.isEmpty) EmptyState(s.t('sa_none')),
            for (final sec in sections) _section(sec),
          ],
        ]),
      ),
    );
  }

  Widget _card(String title, List<Widget> children) => Card(
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Text(title, style: Theme.of(context).textTheme.titleMedium),
            const SizedBox(height: 6),
            ...children,
          ]),
        ),
      );

  String _fmt(StatKpi k, num? v) {
    if (v == null) return '—';
    if (k.money) return fcfa(context, v.round());
    return k.unit == null ? '$v' : '$v ${k.unit}';
  }

  Widget _section(StatSection sec) {
    final s = S.of(context);
    return _card(sec.title, [
      if (sec.kpis.isNotEmpty)
        Wrap(spacing: 8, runSpacing: 8, children: [
          for (final k in sec.kpis)
            Container(
              width: 200,
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(border: Border.all(color: Theme.of(context).dividerColor), borderRadius: BorderRadius.circular(Radii.s)),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(k.label, style: Theme.of(context).textTheme.bodySmall),
                Row(children: [
                  Flexible(child: Text(_fmt(k, k.value), style: Theme.of(context).textTheme.titleLarge)),
                  if (k.prev != null && k.value != null && k.prev != 0) ...[
                    const SizedBox(width: 6),
                    Builder(builder: (_) {
                      final p = ((k.value! - k.prev!) / k.prev! * 100).round();
                      return Text('${p >= 0 ? '▲' : '▼'} ${p.abs()} %',
                          style: TextStyle(fontSize: 12, color: p >= 0 ? Status.success(context) : Theme.of(context).colorScheme.error));
                    }),
                  ],
                ]),
                if (k.prev != null) Text(s.t('sa_prev', {'v': _fmt(k, k.prev)}), style: Theme.of(context).textTheme.bodySmall),
              ]),
            ),
        ]),
      if (sec.series != null && sec.series!.isNotEmpty) _bars(sec.series!),
      for (final t in sec.tables) ...[
        if (t.title != null) Padding(padding: const EdgeInsets.only(top: 8), child: Text(t.title!, style: Theme.of(context).textTheme.titleSmall)),
        if (t.rows.isEmpty)
          Text(s.t('sa_noData'), style: Theme.of(context).textTheme.bodySmall)
        else
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: DataTable(
              headingRowHeight: 36,
              dataRowMinHeight: 32,
              dataRowMaxHeight: 48,
              columns: [for (final h in t.head) DataColumn(label: Text(h))],
              rows: [for (final r in t.rows) DataRow(cells: [for (final c in r) DataCell(Text(c))])],
            ),
          ),
      ],
      if (sec.note != null) Padding(padding: const EdgeInsets.only(top: 6), child: Text(sec.note!, style: Theme.of(context).textTheme.bodySmall)),
    ]);
  }

  /// Revenu par jour ou par mois : barres simples, montant lu en texte pour les lecteurs d'écran.
  Widget _bars(List<(String, num)> series) {
    final max = series.map((x) => x.$2).fold<num>(0, (a, b) => b > a ? b : a);
    return Padding(
      padding: const EdgeInsets.only(top: 8),
      child: SizedBox(
        height: 140,
        child: ListView(scrollDirection: Axis.horizontal, children: [
          for (final (k, v) in series)
            Semantics(
              label: '$k : ${fcfa(context, v.round())}',
              child: ExcludeSemantics(
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 2),
                  child: Column(mainAxisAlignment: MainAxisAlignment.end, children: [
                    Container(width: 14, height: max == 0 ? 0 : 110 * v / max, color: Theme.of(context).colorScheme.primary),
                    const SizedBox(height: 2),
                    // Revue des écrans : l'étiquette garde sa taille même avec un texte agrandi (le
                    // graphique a une hauteur fixe ; la valeur exacte est lue par le lecteur d'écran).
                    SizedBox(width: 30, child: Text(k.length > 5 ? k.substring(k.length - 5) : k, style: const TextStyle(fontSize: 8), textScaler: TextScaler.noScaling, maxLines: 1, softWrap: false, textAlign: TextAlign.center)),
                  ]),
                ),
              ),
            ),
        ]),
      ),
    );
  }
}
