// Formations du membre : programme et sessions sur la fiche, inscription avec paiement du premier
// versement, puis « Mes formations » (échéances, lien de la session en ligne).
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../core/json.dart';
import '../models.dart';
import '../strings.dart';
import '../ui/common.dart';
import '../ui/dashboard.dart';
import '../ui/mobile_money.dart';
import '../ui/remote.dart';

DateTime? _date(Object? v) => DateTime.tryParse('${v ?? ''}');

/// Modes de paiement proposés d'après les réglages de la formation (le serveur revérifie).
List<String> formationPlans(Map<String, dynamic> f) {
  final price = asInt(f['price_xof'] ?? f['price']);
  if (f['is_free'] == true || price <= 0) return const ['free'];
  final po = jsonMap(f['payment_options']);
  final deposit = asInt(po['deposit_xof']);
  return [
    if (po['full'] != false) 'full',
    if (deposit > 0 && deposit < price) 'deposit',
    if (asInt(po['installments']) >= 2) 'installments',
    if (po['on_site'] == true) 'on_site',
    if (po['organization'] == true) 'organization',
    'scholarship',
  ];
}

String _period(BuildContext context, Map<String, dynamic> x) => [
  dateTime(context, _date(x['starts_at'])),
  if (_date(x['ends_at']) != null) dateTime(context, _date(x['ends_at'])),
].where((v) => v.isNotEmpty).join(' → ');

String _mode(S s, Object? mode) => s.has('fm_mode_$mode') ? s.t('fm_mode_$mode') : '';

/// Fiche d'une formation : prochaine session, bouton d'inscription et programme.
class FormationSection extends StatelessWidget {
  const FormationSection({super.key, required this.id});
  final String id;

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final signedIn = AppScope.of(context).auth.signedIn;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        RemoteSection<Map<String, dynamic>>(
          quiet: false,
          load: (api) async => jsonMap(await api.fn('formationPublic', {'id': id})),
          builder: (context, f, _) {
            final sessions = jsonList(f['sessions']);
            return [
              if (sessions.isNotEmpty)
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(Icons.event),
                  title: Text(s.t('fm_next', {'d': dateTime(context, _date(sessions.first['starts_at']))})),
                  subtitle: '${sessions.first['location'] ?? ''}'.isEmpty ? null : Text('${sessions.first['location']}'),
                ),
              FilledButton.icon(
                key: const Key('formation-register'),
                onPressed: () => signedIn ? context.push('/formations/${Uri.encodeComponent(id)}/inscription') : context.go('/moi'),
                icon: const Icon(Icons.how_to_reg_outlined),
                label: Text(s.t(formationPlans(f).first == 'free' ? 'fm_registerFree' : 'fm_register')),
              ),
              if (!signedIn)
                Padding(padding: const EdgeInsets.only(top: 6), child: Text(s.t('fm_account'), style: Theme.of(context).textTheme.bodySmall)),
            ];
          },
        ),
        RemoteSection<List<Map<String, dynamic>>>(
          load: (api) async => jsonList(jsonMap(await api.fn(signedIn ? 'readCourseContent' : 'freeCourseContent', {'id': id}))['sections']),
          builder: (context, sections, _) => [
            if (sections.isNotEmpty) SectionTitle(s.t('fm_program')),
            for (final x in sections)
              ExpansionTile(
                tilePadding: EdgeInsets.zero,
                title: Text('${x['title'] ?? ''}'),
                children: [
                  for (final l in jsonList(x['lessons']))
                    ListTile(
                      dense: true,
                      leading: const Icon(Icons.play_lesson_outlined),
                      title: Text('${l['title'] ?? ''}'),
                      trailing: asInt(l['duration_minutes']) == 0 ? null : Text(s.t('fm_min', {'n': '${asInt(l['duration_minutes'])}'})),
                    ),
                ],
              ),
          ],
        ),
      ],
    );
  }
}

class FormationRegisterScreen extends StatelessWidget {
  const FormationRegisterScreen({super.key, required this.id});
  final String id;
  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: Text(S.of(context).t('fm_title'))),
    body: RemotePage<(Map<String, dynamic>, Me)>(
      load: (api) async {
        final r = await Future.wait([api.fn('formationPublic', {'id': id}), api.me()]);
        return (jsonMap(r[0]), r[1] as Me);
      },
      builder: (context, d, reload) => [_RegisterForm(id: id, f: d.$1, me: d.$2)],
    ),
  );
}

class _RegisterForm extends StatefulWidget {
  const _RegisterForm({required this.id, required this.f, required this.me});
  final String id;
  final Map<String, dynamic> f;
  final Me me;
  @override
  State<_RegisterForm> createState() => _RegisterFormState();
}

class _RegisterFormState extends State<_RegisterForm> {
  final _form = GlobalKey<FormState>();
  final _c = <String, TextEditingController>{};
  final _materials = <String>{};
  String? _session;
  late String _plan = formationPlans(widget.f).first;
  Map<String, dynamic>? _pending;
  String? _done;

  TextEditingController _ctl(String k, [String? initial]) => _c.putIfAbsent(k, () => TextEditingController(text: initial ?? ''));
  String _v(String k) => _c[k]?.text.trim() ?? '';

  @override
  void dispose() {
    for (final c in _c.values) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _register() async {
    final s = S.of(context);
    final ok = _form.currentState!.validate();
    if (jsonList(widget.f['sessions']).isNotEmpty && _session == null) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(s.t('fm_chooseSession'))));
      return;
    }
    if (!ok) return;
    Map<String, dynamic>? r;
    await runAction(context, (api) async {
      r = jsonMap(await api.fn('formationRegister', {
        'formation_id': widget.id,
        'session_id': ?_session,
        'plan': _plan,
        'materials': [for (final m in _materials) {'product_id': m, 'qty': 1}],
        'answers': {for (final q in jsonList(widget.f['questions'])) '${q['id']}': _v('q-${q['id']}')},
        'contact': {'full_name': _v('name'), 'phone': _v('phone'), 'email': _v('email')},
        if (_plan == 'scholarship') 'scholarship': _v('code'),
        if (_plan == 'organization')
          'organization': {
            'name': _v('org'),
            if (_v('orgContact').isNotEmpty) 'contact': _v('orgContact'),
            if (_v('orgEmail').isNotEmpty) 'email': _v('orgEmail'),
          },
      }));
    });
    if (r == null || !mounted) return;
    final due = asInt(r!['due_now_xof']) > 0 && '${r!['payment_context'] ?? ''}'.isNotEmpty;
    setState(() => due ? _pending = r : _done = '${r!['status'] ?? ''}');
    if (due) await _pay();
  }

  Future<void> _pay() async {
    final p = _pending!;
    final api = AppScope.of(context).api;
    final ok = await payWithMobileMoney(
      context,
      amount: asInt(p['due_now_xof']),
      partnerId: '${p['payment_context']}',
      description: S.of(context).t('fm_for', {'t': '${widget.f['title'] ?? ''}'}),
      confirm: (ref) => api.fn('formationConfirmPayment', {'registration_id': '${p['id']}', 'transaction_id': ref}),
    );
    if (ok == true && mounted) setState(() => _done = 'paid');
  }

  Widget _input(String k, String label, {String? initial, bool required = true, int min = 2, TextInputType? type, bool email = false}) {
    final s = S.of(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: TextFormField(
        key: Key('fm-$k'),
        controller: _ctl(k, initial),
        keyboardType: type,
        decoration: InputDecoration(labelText: label, border: const OutlineInputBorder()),
        validator: (v) {
          final x = (v ?? '').trim();
          if (x.isEmpty) return required ? s.t('rs_required') : null;
          if (email && !RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(x)) return s.t('fm_badEmail');
          return x.length < min ? s.t('rs_tooShort', {'n': '$min'}) : null;
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final f = widget.f;
    final t = Theme.of(context).textTheme;
    if (_done != null) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          EmptyState(s.t('fm_done'), icon: Icons.check_circle_outline),
          FilledButton(key: const Key('fm-mine'), onPressed: () => context.pushReplacement('/mes-formations'), child: Text(s.t('fm_mine'))),
        ],
      );
    }
    if (_pending != null) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(s.t('fm_due', {'a': fcfa(context, asInt(_pending!['due_now_xof']))}), style: t.titleMedium),
          const SizedBox(height: 4),
          Text(s.t('fm_seatKept')),
          const SizedBox(height: 12),
          ActionButton(label: s.t('fm_pay'), icon: Icons.payments_outlined, style: ActionStyle.filled, onPressed: _pay),
          TextButton(onPressed: () => context.pushReplacement('/mes-formations'), child: Text(s.t('fm_later'))),
        ],
      );
    }
    final sessions = jsonList(f['sessions']);
    final plans = formationPlans(f);
    final po = jsonMap(f['payment_options']);
    return Form(
      key: _form,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('${f['title'] ?? ''}', style: t.titleLarge),
          if (sessions.isNotEmpty) ...[
            SectionTitle(s.t('fm_session')),
            RadioGroup<String>(
              groupValue: _session,
              onChanged: (v) => setState(() => _session = v),
              child: Column(
                children: [
                  for (final x in sessions)
                    RadioListTile<String>(
                      key: Key('fm-session-${x['id']}'),
                      value: '${x['id']}',
                      enabled: x['seats_left'] == null || asInt(x['seats_left']) > 0,
                      title: Text('${x['title'] ?? ''}'.isEmpty ? _mode(s, x['mode']) : '${x['title']}'),
                      subtitle: Text([
                        _period(context, x),
                        '${x['location'] ?? ''}',
                        if (x['seats_left'] != null)
                          asInt(x['seats_left']) == 0 ? s.t('fm_full') : s.t('fm_seats', {'n': '${asInt(x['seats_left'])}'}),
                      ].where((v) => v.isNotEmpty).join('\n')),
                    ),
                ],
              ),
            ),
          ],
          if (plans.length > 1) ...[
            SectionTitle(s.t('fm_payMode')),
            RadioGroup<String>(
              groupValue: _plan,
              onChanged: (v) => setState(() => _plan = v ?? _plan),
              child: Column(
                children: [
                  for (final p in plans)
                    RadioListTile<String>(
                      key: Key('fm-plan-$p'),
                      value: p,
                      title: Text([
                        s.t('fm_plan_$p'),
                        if (p == 'deposit') fcfa(context, asInt(po['deposit_xof'])),
                        if (p == 'installments') s.t('fm_parts', {'n': '${asInt(po['installments'])}'}),
                      ].join(' · ')),
                      subtitle: Text(s.t('fm_planHelp_$p')),
                    ),
                ],
              ),
            ),
          ],
          if (_plan == 'scholarship') _input('code', s.t('fm_code'), min: 6),
          if (_plan == 'organization') ...[
            _input('org', s.t('fm_org')),
            _input('orgContact', s.t('fm_orgContact'), required: false),
            _input('orgEmail', s.t('fm_orgEmail'), required: false, email: true, type: TextInputType.emailAddress),
          ],
          if (jsonList(f['materials']).isNotEmpty) ...[
            SectionTitle(s.t('fm_materials')),
            for (final m in jsonList(f['materials']))
              CheckboxListTile(
                value: _materials.contains('${m['id']}'),
                enabled: m['available'] != false,
                title: Text('${m['name']}'),
                subtitle: Text(fcfa(context, asInt(m['price_xof']))),
                onChanged: (v) => setState(() => v == true ? _materials.add('${m['id']}') : _materials.remove('${m['id']}')),
              ),
          ],
          SectionTitle(s.t('fm_contact')),
          _input('name', s.t('fm_name'), initial: widget.me.fullName),
          _input('phone', s.t('fm_phone'), initial: widget.me.phone, min: 8, type: TextInputType.phone),
          _input('email', s.t('fm_email'), initial: widget.me.email, email: true, type: TextInputType.emailAddress),
          for (final q in jsonList(f['questions'])) _input('q-${q['id']}', '${q['label']}', required: q['required'] == true, min: 1),
          ActionButton(
            key: const Key('fm-send'),
            label: s.t('fm_register'),
            icon: Icons.how_to_reg_outlined,
            style: ActionStyle.filled,
            onPressed: _register,
          ),
        ],
      ),
    );
  }
}

/// Inscriptions de la personne aux formations : session, montant restant et paiement suivant.
class MyFormationsScreen extends StatelessWidget {
  const MyFormationsScreen({super.key});

  Future<void> _payNext(BuildContext context, Map<String, dynamic> r, Future<void> Function() reload) async {
    final s = S.of(context);
    final api = AppScope.of(context).api;
    Map<String, dynamic>? p;
    await runAction(context, (api) async => p = jsonMap(await api.fn('formationNextPayment', {'registration_id': '${r['id']}'})));
    if (p == null || !context.mounted) return;
    final ok = await payWithMobileMoney(
      context,
      amount: asInt(p!['due_now_xof']),
      partnerId: '${p!['payment_context']}',
      description: s.t('fm_for', {'t': '${r['formation_title'] ?? ''}'}),
      confirm: (ref) => api.fn('formationConfirmPayment', {'registration_id': '${r['id']}', 'transaction_id': ref}),
    );
    if (ok == true) await reload();
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    return Scaffold(
      appBar: AppBar(title: Text(s.t('fm_mine'))),
      body: RemotePage<List<Map<String, dynamic>>>(
        load: (api) async => jsonList(await api.fn('myFormationRegistrations')),
        isEmpty: (d) => d.isEmpty,
        emptyText: 'fm_none',
        emptyIcon: Icons.school_outlined,
        builder: (context, list, reload) => [
          for (final r in list) _registration(context, s, r, reload),
        ],
      ),
    );
  }

  Widget _registration(BuildContext context, S s, Map<String, dynamic> r, Future<void> Function() reload) {
    final session = jsonMap(r['session']);
    final total = asInt(r['total_xof']);
    final paid = asInt(r['paid_xof']);
    final left = total - paid;
    final plan = '${r['plan']}';
    final online = left > 0 && plan != 'on_site' && plan != 'organization' && r['status'] != 'cancelled';
    final link = Uri.tryParse('${session['meeting_url'] ?? ''}');
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text('${r['formation_title'] ?? r['theme'] ?? ''}', style: Theme.of(context).textTheme.titleMedium),
            Text(s.has('fm_st_${r['status']}') ? s.t('fm_st_${r['status']}') : '${r['status']}'),
            if (session.isNotEmpty) ...[
              const SizedBox(height: 6),
              Text([_period(context, session), _mode(s, session['mode']), '${session['location'] ?? ''}'].where((v) => v.isNotEmpty).join(' · ')),
              if (session['status'] == 'cancelled') Text(s.t('fm_cancelled')),
            ],
            if (total > 0) ...[
              const SizedBox(height: 6),
              Text(s.t('fm_paidOf', {'a': fcfa(context, paid), 't': fcfa(context, total)})),
              if (left > 0) Text(s.t('fm_left', {'a': fcfa(context, left)})),
            ],
            if (left > 0 && plan == 'on_site') Text(s.t('fm_onSite')),
            if (plan == 'organization') Text(s.t('fm_byOrg')),
            Wrap(
              spacing: 8,
              children: [
                if (online)
                  ActionButton(
                    key: Key('fm-pay-${r['id']}'),
                    label: s.t(plan == 'installments' ? 'fm_payNext' : 'fm_payBalance'),
                    icon: Icons.payments_outlined,
                    style: ActionStyle.filled,
                    onPressed: () => _payNext(context, r, reload),
                  ),
                if (link != null && link.scheme == 'https' && session['status'] != 'cancelled')
                  OutlinedButton.icon(
                    onPressed: () => launchUrl(link, mode: LaunchMode.externalApplication),
                    icon: const Icon(Icons.videocam_outlined),
                    label: Text(s.t('fm_join')),
                  ),
                if ('${r['formation_id'] ?? ''}'.isNotEmpty)
                  TextButton(
                    onPressed: () => context.push('/fiche/formations/${Uri.encodeComponent('${r['formation_id']}')}'),
                    child: Text(s.t('fm_openSheet')),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
