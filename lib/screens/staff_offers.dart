// Services proposés et opportunités (emplois, stages, bourses…) : créer, modifier, publier, retirer,
// supprimer. Le serveur limite les types d'opportunités au domaine de chaque profil.
import 'package:material_ui/material_ui.dart';

import '../core/json.dart';
import '../strings.dart';
import '../ui/ask.dart';
import '../ui/common.dart';
import '../ui/remote.dart';

const kServiceRoles = {'admin', 'commercial_manager', 'operations_manager'};
const kOpportunityRoles = {'admin', 'operations_manager', 'commercial_manager', 'academic_manager'};

const _icons = ['stethoscope', 'users', 'compass', 'shield', 'sprout', 'hammer', 'graduation-cap', 'truck', 'flask', 'hexagon', 'sparkles'];
const _types = ['emploi', 'stage', 'partenariat', 'bourse', 'appel', 'benevolat', 'mission_terrain'];

List<String> _lines(Object? v) => [for (final l in '${v ?? ''}'.split('\n')) if (l.trim().isNotEmpty) l.trim()];

/// Valeurs envoyées au serveur : chaque champ repris de la fiche, pour ne rien effacer.
Map<String, dynamic> offerValues(bool services, Map<String, dynamic> x, [Map<String, dynamic> v = const {}]) {
  Object? pick(String k) => v.containsKey(k) ? v[k] : x[k];
  final kept = {
    if (x['id'] != null) 'id': '${x['id']}',
    'title': '${pick('title') ?? ''}',
    'summary': '${pick('summary') ?? ''}',
    'description': '${pick('description') ?? ''}',
    'mailbox_id': '${x['mailbox_id'] ?? ''}',
    'contact_phone': '${pick('contact_phone') ?? ''}',
    'is_published': pick('is_published') == true,
  };
  if (services) {
    return {
      ...kept,
      'features': v['features'] is String ? _lines(v['features']) : [for (final f in (x['features'] as List? ?? const [])) '$f'],
      'icon': '${pick('icon') ?? 'hexagon'}',
      'image_url': '${x['image_url'] ?? ''}',
      'price_note': '${pick('price_note') ?? ''}',
      'request_kind': '${pick('request_kind') ?? 'devis'}',
      'sort_order': ?asIntOrNull(x['sort_order']),
    };
  }
  return {
    ...kept,
    'type': '${pick('type') ?? 'emploi'}',
    'requirements': v['requirements'] is String ? _lines(v['requirements']) : [for (final f in (x['requirements'] as List? ?? const [])) '$f'],
    'location': '${pick('location') ?? ''}',
    'contract': '${pick('contract') ?? ''}',
    'places': asIntOrNull(pick('places')),
    'deadline': '${pick('deadline') ?? ''}'.split('T').first,
    'is_closed': pick('is_closed') == true,
  };
}

class OffersScreen extends StatelessWidget {
  const OffersScreen({super.key, required this.services});

  /// Vrai : services ; faux : opportunités.
  final bool services;
  String get _table => services ? 'services' : 'opportunites';

  Future<void> _save(BuildContext context, Map<String, dynamic> values, Future<void> Function() reload) async {
    if (await runAction(context, (api) => api.fn('contentSave', {'table': _table, 'values': values}), done: S.of(context).t('rs_done'))) await reload();
  }

  Future<void> _edit(BuildContext context, Map<String, dynamic> x, Future<void> Function() reload) async {
    final s = S.of(context);
    final list = services ? 'features' : 'requirements';
    final v = await askSheet(context, title: s.t(x.isEmpty ? 'off_new' : 'off_edit'), fields: [
      if (!services) AskField('type', s.t('off_type'), kind: AskKind.choice, initial: x['type'] ?? _types.first, options: [for (final t in _types) (t, s.t('off_t_$t'))]),
      AskField('title', s.t('off_name'), initial: x['title'], min: 3, max: services ? 120 : 140),
      AskField('summary', s.t('off_summary'), kind: AskKind.lines, initial: x['summary'], min: 10, max: 300),
      AskField('description', s.t('off_description'), kind: AskKind.lines, required: false, initial: x['description'], max: services ? 8000 : 12000),
      AskField(list, s.t('off_$list'), kind: AskKind.lines, required: false, initial: (x[list] as List? ?? const []).join('\n'), max: 3000),
      if (services) ...[
        AskField('icon', s.t('off_icon'), kind: AskKind.choice, initial: x['icon'] ?? 'hexagon', options: [for (final i in _icons) (i, s.t('off_i_$i'))]),
        AskField('request_kind', s.t('off_request'), kind: AskKind.choice, initial: x['request_kind'] ?? 'devis', options: [for (final k in const ['devis', 'diagnostic', 'rendez_vous']) (k, s.t('off_k_$k'))]),
        AskField('price_note', s.t('off_price'), required: false, initial: x['price_note'], max: 120),
      ] else ...[
        AskField('location', s.t('off_location'), required: false, initial: x['location'], max: 120),
        AskField('contract', s.t('off_contract'), required: false, initial: x['contract'], max: 120),
        AskField('places', s.t('off_places'), kind: AskKind.number, required: false, initial: x['places'], min: 1, max: 10000),
        AskField('deadline', s.t('off_deadline'), kind: AskKind.date, required: false, initial: x['deadline']),
        AskField('is_closed', s.t('off_closed'), kind: AskKind.flag, initial: x['is_closed'] == true),
      ],
      AskField('contact_phone', s.t('off_phone'), required: false, initial: x['contact_phone'], max: 30),
      AskField('is_published', s.t('off_published'), kind: AskKind.flag, initial: x['is_published'] == true),
    ]);
    if (v == null || !context.mounted) return;
    // Champ facultatif vidé : absent de la réponse, il doit être effacé et non repris de la fiche.
    final cleared = {
      for (final k in ['description', list, if (services) 'price_note' else ...['location', 'contract', 'places', 'deadline'], 'contact_phone'])
        if (!v.containsKey(k)) k: k == list ? '' : null,
    };
    await _save(context, offerValues(services, x, {...cleared, ...v}), reload);
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    return Scaffold(
      appBar: AppBar(title: Text(s.t(services ? 'off_services' : 'off_opportunities'))),
      body: RemotePage<List<Map<String, dynamic>>>(
        load: (api) async => jsonList(await api.fn('contentList', {'table': _table})),
        builder: (context, list, reload) => [
          ActionButton(key: const Key('off-new'), label: s.t('off_new'), icon: Icons.add, style: ActionStyle.filled, onPressed: () => _edit(context, const {}, reload)),
          const SizedBox(height: 8),
          if (list.isEmpty) EmptyState(s.t('off_empty'), icon: Icons.work_outline),
          for (final x in list)
            Card(
              key: Key('off-${x['id']}'),
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text('${x['title'] ?? ''}', style: Theme.of(context).textTheme.titleMedium),
                    Text([
                      s.t(x['is_published'] == true ? 'off_online' : 'off_draft'),
                      if (!services && s.has('off_t_${x['type']}')) s.t('off_t_${x['type']}'),
                      if (x['is_closed'] == true) s.t('off_closed'),
                      if (x['deadline'] != null) s.t('off_until', {'d': dateTime(context, DateTime.tryParse('${x['deadline']}'), time: false)}),
                    ].join(' · ')),
                    Text('${x['summary'] ?? ''}'),
                    Wrap(
                      spacing: 8,
                      children: [
                        ActionButton(key: Key('off-edit-${x['id']}'), label: s.t('off_edit'), icon: Icons.edit_outlined, onPressed: () => _edit(context, x, reload)),
                        ActionButton(
                          key: Key('off-pub-${x['id']}'),
                          label: s.t(x['is_published'] == true ? 'off_withdraw' : 'off_publish'),
                          onPressed: () => _save(context, offerValues(services, x, {'is_published': x['is_published'] != true}), reload),
                        ),
                        ActionButton(
                          key: Key('off-del-${x['id']}'),
                          label: s.t('off_delete'),
                          style: ActionStyle.text,
                          onPressed: () async {
                            final v = await askSheet(context, title: s.t('off_deleteAsk', {'t': '${x['title'] ?? ''}'}), confirm: s.t('off_delete'), danger: true);
                            if (v == null || !context.mounted) return;
                            if (await runAction(context, (api) => api.fn('contentDelete', {'table': _table, 'id': '${x['id']}'}), done: s.t('rs_done'))) await reload();
                          },
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }
}
