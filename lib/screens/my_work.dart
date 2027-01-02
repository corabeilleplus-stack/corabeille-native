// Mon travail (0183/0184, 15/12/2026) — mêmes fonctions et mêmes règles que /admin/mon-travail :
//  • hrMe ; pointage (hrClock, position facultative) ; le temps actif n'est mesuré que pendant le
//    pointage sur cet appareil (core/hr_ping.dart) ;
//  • humeur du jour facultative (hrMood), jamais dans la paie ;
//  • contrat : lecture (hrContractView), acceptation avec un code « hr » (hrContractSign), PDF ;
//  • fiche d'assurance et d'urgence (hrFileSave, accord + code « hr ») ;
//  • certificats (hrCertAdd) et arrêts (hrLeaveAdd) avec pièce (hrUploadSlot, envoi direct) ;
//  • compte de paie (hrReceiverSave, code « hr ») ; feuilles de temps en lecture ;
//  • responsable : tâches de son équipe (hrTaskRecord, hrTaskQuality), feuilles (hrTimesheetCompute,
//    hrTimesheetValidate).
import 'dart:async';

import 'package:geolocator/geolocator.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../core/contract_pdf.dart';
import '../core/hr_ping.dart';
import '../core/json.dart';
import '../core/media_upload.dart';
import '../strings.dart';
import '../ui/common.dart';
import '../ui/reason_dialog.dart';
import 'account_screen.dart' show askCode;
import 'bee_invoice.dart' show sharePdf;
import 'staff_treasury.dart' show ReceiverSheet;
import 'certified_signature.dart';
import '../theme.dart';

const kHrDocTypes = {'application/pdf', 'image/jpeg', 'image/png', 'image/webp'};
const kBlood = ['A+', 'A-', 'B+', 'B-', 'AB+', 'AB-', 'O+', 'O-', 'unknown'];
const kSting = ['none', 'mild', 'severe', 'unknown'];

String hrErrorText(BuildContext context, Object e) {
  final s = S.of(context);
  final raw = errorText(context, e);
  for (final code in const [
    'code_required',
    'consent_required',
    'value_invalid',
    'account_invalid',
    'document_invalid',
    'note_required',
    'reference_required',
    'status_invalid',
    'session_open',
    'no_open_session',
    'timesheet_locked',
    'timesheet_blocked',
    'template_missing',
    'contract_incomplete',
    'contract_pending',
    'contract_missing',
    'nothing_to_pay',
    'statement_exists',
    'encryption_unavailable',
    'forbidden',
    'not_found',
  ]) {
    if (raw.contains(code)) return s.t('hr_err_$code');
  }
  return raw;
}

String hrDate(Object? v) {
  final d = DateTime.tryParse('${v ?? ''}');
  if (d == null) return '—';
  String two(int x) => x.toString().padLeft(2, '0');
  return '${two(d.day)}/${two(d.month)}/${d.year}';
}

String hrDay(DateTime d) => '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

String hrFlag(S s, String f) {
  final k = 'hr_flag_$f';
  final v = s.t(k);
  return v == k ? f : v;
}

/// Appel avec message de réussite ou d'erreur ; rend vrai si réussi.
Future<bool> hrCall(BuildContext context, String name, Map<String, dynamic> body, String? done) async {
  final messenger = ScaffoldMessenger.of(context);
  try {
    await AppScope.of(context).api.fn(name, body);
    if (done != null) messenger.showSnackBar(SnackBar(content: Text(done)));
    return true;
  } catch (e) {
    if (context.mounted) messenger.showSnackBar(SnackBar(content: Text(hrErrorText(context, e))));
    return false;
  }
}

/// Pièce choisie puis envoyée dans le dossier privé ; rend l'adresse « hr-docs/… ».
Future<String?> pickHrDoc(BuildContext context, String kind, {String? forUser}) async {
  final api = AppScope.of(context).api;
  final messenger = ScaffoldMessenger.of(context);
  final m = await pickMedia(context, allowed: kHrDocTypes);
  if (m == null || !context.mounted) return null;
  try {
    final slot = jsonMap(
      await api.fn('hrUploadSlot', {'kind': kind, 'type': m.type, 'size': m.bytes.length, 'for_user': ?forUser}),
    );
    await uploadToSlot(api, slot, m);
    return '${slot['uri']}';
  } catch (e) {
    if (context.mounted) messenger.showSnackBar(SnackBar(content: Text(hrErrorText(context, e))));
    return null;
  }
}

Future<void> openHrDoc(BuildContext context, String uri) async {
  final messenger = ScaffoldMessenger.of(context);
  try {
    final r = jsonMap(await AppScope.of(context).api.fn('hrFileUrl', {'uri': uri}));
    await launchUrl(Uri.parse('${r['url']}'), mode: LaunchMode.externalApplication);
  } catch (e) {
    if (context.mounted) messenger.showSnackBar(SnackBar(content: Text(hrErrorText(context, e))));
  }
}

class MyWorkScreen extends StatefulWidget {
  const MyWorkScreen({super.key});
  @override
  State<MyWorkScreen> createState() => _MyWorkScreenState();
}

class _MyWorkScreenState extends State<MyWorkScreen> {
  Map<String, dynamic>? _d;
  Map<String, dynamic>? _team;
  Object? _error;
  bool _started = false;
  bool _withPlace = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_started) {
      _started = true;
      unawaited(_load());
    }
  }

  Future<void> _load() async {
    final api = AppScope.of(context).api;
    try {
      final d = jsonMap(await api.fn('hrMe', {}));
      Map<String, dynamic>? team;
      try {
        final b = jsonMap(await api.fn('hrBoard', {}));
        if (b['is_admin'] != true && b['is_accountant'] != true) team = b;
      } catch (_) {}
      if (d['profile'] != null) await HrPing.instance.setClockedIn(d['session'] != null);
      if (mounted) {
        setState(() {
          _d = d;
          _team = team;
          _error = null;
        });
      }
    } catch (e) {
      if (mounted) setState(() => _error = e);
    }
  }

  Future<void> _do(String name, Map<String, dynamic> body, String done) async {
    if (await hrCall(context, name, body, done)) await _load();
  }

  Future<void> _clock() async {
    final s = S.of(context);
    final open = _d?['session'] != null;
    Map<String, dynamic> pos = {};
    if (_withPlace) {
      final p = await currentPosition();
      if (p != null) pos = {'lat': p.$1, 'lng': p.$2};
    }
    if (!mounted) return;
    if (await hrCall(context, 'hrClock', {
      'action': open ? 'out' : 'in',
      ...pos,
    }, open ? s.t('hr_outDone') : s.t('hr_inDone'))) {
      await HrPing.instance.setClockedIn(!open);
      await _load();
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final d = _d;
    return Scaffold(
      appBar: AppBar(title: Text(s.t('hr_myWork'))),
      body: d == null
          ? (_error != null
                ? ListView(children: [ErrorState(_error!, onRetry: _load)])
                : const Center(child: CircularProgressIndicator()))
          : RefreshIndicator(onRefresh: _load, child: _body(context, d)),
    );
  }

  Widget _body(BuildContext context, Map<String, dynamic> d) {
    final s = S.of(context);
    final t = Theme.of(context).textTheme;
    final profile = d['profile'] == null ? null : jsonMap(d['profile']);
    final session = d['session'] == null ? null : jsonMap(d['session']);
    final mood = d['mood'] == null ? null : jsonMap(d['mood']);
    final today = hrDay(DateTime.now().toUtc().add(const Duration(hours: 1)));
    return ListView(
      padding: const EdgeInsets.all(12),
      children: [
        if (profile == null)
          EmptyState(s.t('hr_noProfile'), icon: Icons.badge_outlined)
        else ...[
          Card(
            key: const Key('hr-clock'),
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      const Icon(Icons.schedule),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          session == null
                              ? s.t('hr_clockClosed')
                              : s.t('hr_clockSince', {
                                  'date': dateTime(context, DateTime.tryParse('${session['started_at']}')),
                                }),
                        ),
                      ),
                      FilledButton(
                        key: const Key('hr-clock-btn'),
                        onPressed: _clock,
                        child: Text(session == null ? s.t('hr_clockIn') : s.t('hr_clockOut')),
                      ),
                    ],
                  ),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    value: _withPlace,
                    title: Text(s.t('hr_withPlace')),
                    onChanged: (v) => setState(() => _withPlace = v),
                  ),
                  Text(s.t('hr_clockNotice', {'count': '${d['inactivity_minutes'] ?? '—'}'}), style: t.bodySmall),
                ],
              ),
            ),
          ),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(s.t('hr_moodTitle'), style: t.titleSmall),
                  Text(s.t('hr_moodHelp'), style: t.bodySmall),
                  Wrap(
                    spacing: 6,
                    children: [
                      for (var m = 1; m <= 5; m++)
                        ChoiceChip(
                          key: Key('hr-mood-$m'),
                          label: Text(s.t('hr_mood$m')),
                          selected: mood != null && mood['day'] == today && asInt(mood['mood']) == m,
                          onSelected: (_) => _do('hrMood', {'mood': m}, s.t('hr_moodSaved')),
                        ),
                    ],
                  ),
                ],
              ),
            ),
          ),
          _section(s.t('hr_contract'), [
            if (jsonList(d['contracts']).isEmpty) Text(s.t('hr_noContract')),
            for (final c in jsonList(d['contracts']))
              ListTile(
                key: Key('hr-contract-${c['id']}'),
                contentPadding: EdgeInsets.zero,
                title: Text('${c['title']}'),
                subtitle: Text('${s.t('hr_cst_${c['status']}')} · ${hrDate(c['start_on'])}'),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => Navigator.of(context)
                    .push(
                      MaterialPageRoute<void>(
                        builder: (_) => ContractScreen(id: '${c['id']}', canSign: c['status'] == 'issued'),
                      ),
                    )
                    .then((_) => _load()),
              ),
          ]),
          _section(s.t('hr_fileTitle'), [
            Text(d['file'] == null ? s.t('hr_fileMissing') : s.t('hr_fst_${jsonMap(d['file'])['status']}')),
            if (d['file'] != null && '${jsonMap(d['file'])['review_note'] ?? ''}'.isNotEmpty)
              Text(
                '${s.t('hr_reviewNote')} : ${jsonMap(d['file'])['review_note']}',
                style: TextStyle(color: Status.danger(context)),
              ),
            Align(
              alignment: Alignment.centerLeft,
              child: OutlinedButton(
                key: const Key('hr-file-open'),
                onPressed: () => Navigator.of(
                  context,
                ).push(MaterialPageRoute<void>(builder: (_) => StaffFileScreen(me: d))).then((_) => _load()),
                child: Text(s.t('hr_fileEdit')),
              ),
            ),
          ]),
          _section(s.t('hr_certTitle'), [
            Text(s.t('hr_certHelp'), style: t.bodySmall),
            for (final c in jsonList(d['certs']))
              ListTile(
                contentPadding: EdgeInsets.zero,
                dense: true,
                title: Text('${s.t('hr_cert_${c['result']}')} · ${hrDate(c['issued_on'])}'),
                subtitle: Text(s.t('hr_rv_${c['status']}')),
                onTap: () => openHrDoc(context, '${c['document']}'),
              ),
            Align(
              alignment: Alignment.centerLeft,
              child: OutlinedButton(key: const Key('hr-cert-add'), onPressed: _addCert, child: Text(s.t('hr_certAdd'))),
            ),
          ]),
          _section(s.t('hr_leaveTitle'), [
            Text(s.t('hr_leaveHelp'), style: t.bodySmall),
            for (final l in jsonList(d['leaves']))
              ListTile(
                contentPadding: EdgeInsets.zero,
                dense: true,
                title: Text('${hrDate(l['start_on'])} → ${hrDate(l['end_on'])}'),
                subtitle: Text(s.t('hr_rv_${l['status']}')),
              ),
            Align(
              alignment: Alignment.centerLeft,
              child: OutlinedButton(
                key: const Key('hr-leave-add'),
                onPressed: _addLeave,
                child: Text(s.t('hr_leaveAdd')),
              ),
            ),
          ]),
          _section(s.t('hr_payTitle'), [
            Text(_receiver(s, jsonMap(profile['receiver']))),
            Align(
              alignment: Alignment.centerLeft,
              child: OutlinedButton(
                key: const Key('hr-pay-change'),
                onPressed: _payAccount,
                child: Text(s.t('hr_payChange')),
              ),
            ),
          ]),
          _section(s.t('hr_sheetsMine'), [
            if (jsonList(d['timesheets']).isEmpty) Text(s.t('hr_noSheets')),
            for (final x in jsonList(d['timesheets'])) SheetTile(sheet: x),
          ]),
        ],
        if (_team != null) TeamSection(board: _team!, onChanged: _load),
      ],
    );
  }

  String _receiver(S s, Map<String, dynamic> r) {
    if (r.isEmpty) return s.t('hr_payNone');
    return r['channel'] == 'momo'
        ? '${'${r['operator'] ?? ''}'.toUpperCase()} ${r['number'] ?? ''}'
        : '${r['bank_name'] ?? ''} ${r['account'] ?? ''}';
  }

  Widget _section(String title, List<Widget> children) => Card(
    child: Padding(
      padding: const EdgeInsets.all(12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title, style: Theme.of(context).textTheme.titleSmall),
          const SizedBox(height: 4),
          ...children,
        ],
      ),
    ),
  );

  Future<void> _payAccount() async {
    final s = S.of(context);
    final v = await showModalBottomSheet<Map<String, dynamic>>(
      context: context,
      isScrollControlled: true,
      builder: (_) => const ReceiverSheet(),
    );
    if (v == null || !mounted) return;
    final ticket = await askCode(context, purpose: 'hr', intro: s.t('hr_codeHint'));
    if (ticket == null || !mounted) return;
    await _do('hrReceiverSave', {'receiver': v, 'ticket': ticket}, s.t('hr_paySaved'));
  }

  Future<void> _addCert() async {
    final s = S.of(context);
    final v = await showModalBottomSheet<Map<String, dynamic>>(
      context: context,
      isScrollControlled: true,
      builder: (_) => const CertSheet(),
    );
    if (v == null || !mounted) return;
    await _do('hrCertAdd', v, s.t('hr_certSaved'));
  }

  Future<void> _addLeave() async {
    final s = S.of(context);
    final v = await showModalBottomSheet<Map<String, dynamic>>(
      context: context,
      isScrollControlled: true,
      builder: (_) => const LeaveSheet(),
    );
    if (v == null || !mounted) return;
    await _do('hrLeaveAdd', v, s.t('hr_leaveSaved'));
  }
}

/// Position facultative pour le pointage (refus ou absence : pas de position).
/// Remplaçable dans les tests.
Future<(double, double)?> Function() currentPosition = () async {
  try {
    if (!await Geolocator.isLocationServiceEnabled()) return null;
    var perm = await Geolocator.checkPermission();
    if (perm == LocationPermission.denied) perm = await Geolocator.requestPermission();
    if (perm == LocationPermission.denied || perm == LocationPermission.deniedForever) return null;
    final p = await Geolocator.getCurrentPosition(
      locationSettings: const LocationSettings(accuracy: LocationAccuracy.high),
    ).timeout(const Duration(seconds: 8));
    return (p.latitude, p.longitude);
  } catch (_) {
    return null;
  }
};

class SheetTile extends StatelessWidget {
  const SheetTile({super.key, required this.sheet, this.name});
  final Map<String, dynamic> sheet;
  final String? name;
  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final m = jsonMap(sheet['measures']);
    final c = jsonMap(sheet['components']);
    final flags = [for (final f in (sheet['flags'] is List ? sheet['flags'] as List : const [])) '$f'];
    String h(Object? min) => '${(asInt(min) / 6).round() / 10}';
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            '${name == null ? '' : '$name · '}${hrDate(sheet['period_start'])} → ${hrDate(sheet['period_end'])} · ${s.t('hr_sst_${sheet['status']}')}',
            style: const TextStyle(fontWeight: FontWeight.w600),
          ),
          Text(
            s.t('hr_sheetMeasures', {
              'presence': h(m['presence_min']),
              'active': h(m['active_min']),
              'tasks': '${m['tasks'] ?? 0}',
              'yield': '${m['yield_pct'] ?? '—'}',
            }),
            style: Theme.of(context).textTheme.bodySmall,
          ),
          Text(
            s.t('hr_sheetAmounts', {
              'gross': fcfa(context, asInt(sheet['gross_xof'])),
              'ded': fcfa(context, asInt(sheet['deductions_xof'])),
              'net': fcfa(context, asInt(sheet['net_xof'])),
              'emp': fcfa(context, asInt(sheet['employer_charges_xof'])),
            }),
          ),
          for (final x in jsonList(c['contributions']))
            Text(
              '${x['label']} : ${fcfa(context, asInt(x['employee_xof']))} / ${fcfa(context, asInt(x['employer_xof']))}',
              style: Theme.of(context).textTheme.bodySmall,
            ),
          if (flags.isNotEmpty)
            Text(flags.map((f) => hrFlag(s, f)).join(' · '), style: const TextStyle(color: Color(0xFFB26A00))),
        ],
      ),
    );
  }
}

/// Texte du contrat, PDF, acceptation (membre) ou contre-signature (administrateur) avec un code.
class ContractScreen extends StatefulWidget {
  const ContractScreen({super.key, required this.id, this.canSign = false, this.canCountersign = false});
  final String id;
  final bool canSign;
  final bool canCountersign;
  @override
  State<ContractScreen> createState() => _ContractScreenState();
}

class _ContractScreenState extends State<ContractScreen> {
  Map<String, dynamic>? _c;
  Object? _error;
  bool _started = false;
  bool _done = false;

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
      final c = jsonMap(await AppScope.of(context).api.fn('hrContractView', {'id': widget.id}));
      if (mounted) setState(() => _c = c);
    } catch (e) {
      if (mounted) setState(() => _error = e);
    }
  }

  Future<void> _sign() async {
    final s = S.of(context);
    // Signature électronique Didit, si l'administrateur l'exige (0245) ; pas pour la contre-signature.
    if (!widget.canCountersign && !await ensureCertifiedSignature(context, 'hr_contract', widget.id)) return;
    if (!mounted) return;
    final ticket = await askCode(
      context,
      purpose: 'hr',
      intro: widget.canCountersign ? s.t('hr_countersignHint') : s.t('hr_acceptHint'),
    );
    if (ticket == null || !mounted) return;
    final ok = await hrCall(context, widget.canCountersign ? 'hrContractCountersign' : 'hrContractSign', {
      'contract_id': widget.id,
      'ticket': ticket,
    }, widget.canCountersign ? s.t('hr_countersigned') : s.t('hr_signed'));
    if (ok && mounted) {
      setState(() => _done = true);
      await _load();
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final c = _c;
    return Scaffold(
      appBar: AppBar(title: Text(s.t('hr_contract'))),
      body: c == null
          ? (_error != null
                ? ListView(children: [ErrorState(_error!, onRetry: _load)])
                : const Center(child: CircularProgressIndicator()))
          : ListView(
              padding: const EdgeInsets.all(12),
              children: [
                Text('${c['title']}', style: Theme.of(context).textTheme.titleMedium),
                const SizedBox(height: 8),
                SelectableText('${c['body']}'),
                const SizedBox(height: 12),
                for (final l in contractSignatureLines(s, c)) Text(l, style: Theme.of(context).textTheme.bodySmall),
                const SizedBox(height: 12),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    OutlinedButton.icon(
                      key: const Key('hr-contract-pdf'),
                      onPressed: () async {
                        final bytes = await buildContractPdf(s, c);
                        await sharePdf(
                          bytes,
                          'contrat-${'${c['employee_name'] ?? 'corabeille'}'.replaceAll(RegExp(r'[^A-Za-z0-9-]+'), '-').toLowerCase()}.pdf',
                        );
                      },
                      icon: const Icon(Icons.picture_as_pdf_outlined),
                      label: Text(s.t('hr_pdf')),
                    ),
                    if ((widget.canSign || widget.canCountersign) && !_done)
                      FilledButton(
                        key: const Key('hr-contract-sign'),
                        onPressed: _sign,
                        child: Text(widget.canCountersign ? s.t('hr_countersign') : s.t('hr_accept')),
                      ),
                  ],
                ),
              ],
            ),
    );
  }
}

/// Fiche d'assurance et d'urgence (accord pour la santé, code « hr »).
class StaffFileScreen extends StatefulWidget {
  const StaffFileScreen({super.key, required this.me});
  final Map<String, dynamic> me;
  @override
  State<StaffFileScreen> createState() => _StaffFileScreenState();
}

class _StaffFileScreenState extends State<StaffFileScreen> {
  late final Map<String, dynamic> _f = jsonMap(widget.me['file']);
  late final Map<String, dynamic> _h = jsonMap(_f['health']);
  late final _cnss = TextEditingController(text: '${_f['cnss_number'] ?? ''}');
  late final _ins = TextEditingController(text: '${_f['insurer_member_number'] ?? ''}');
  late final _allergies = TextEditingController(text: '${_h['allergies'] ?? ''}');
  late final _treatment = TextEditingController(text: '${_h['emergency_treatment'] ?? ''}');
  late final List<Map<String, dynamic>> _ben = [
    for (final b in jsonList(_f['beneficiaries'])) Map<String, dynamic>.from(b),
  ];
  late bool _withHealth = _h.isNotEmpty;
  late String _blood = '${_h['blood_group'] ?? 'unknown'}';
  late String _sting = '${_h['sting_allergy'] ?? 'unknown'}';
  bool _consent = false;

  @override
  void dispose() {
    for (final c in [_cnss, _ins, _allergies, _treatment]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _save() async {
    final s = S.of(context);
    final ticket = await askCode(context, purpose: 'hr', intro: s.t('hr_codeHint'));
    if (ticket == null || !mounted) return;
    final body = <String, dynamic>{
      if (_cnss.text.trim().isNotEmpty) 'cnss_number': _cnss.text.trim(),
      if (_ins.text.trim().isNotEmpty) 'insurer_member_number': _ins.text.trim(),
      'beneficiaries': [
        for (final b in _ben)
          if ('${b['last_name'] ?? ''}'.trim().isNotEmpty &&
              '${b['first_names'] ?? ''}'.trim().isNotEmpty &&
              b['birth_date'] != null)
            {
              'relation': b['relation'],
              'last_name': '${b['last_name']}'.trim(),
              'first_names': '${b['first_names']}'.trim(),
              'birth_date': b['birth_date'],
            },
      ],
      if (_withHealth) ...{
        'health': {
          'blood_group': _blood,
          'sting_allergy': _sting,
          if (_allergies.text.trim().isNotEmpty) 'allergies': _allergies.text.trim(),
          if (_treatment.text.trim().isNotEmpty) 'emergency_treatment': _treatment.text.trim(),
        },
        'consent': true,
      } else if (_h.isNotEmpty)
        'health': null,
      'ticket': ticket,
    };
    if (await hrCall(context, 'hrFileSave', body, s.t('hr_fileSaved')) && mounted) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final consent = jsonMap(widget.me['consent']);
    return Scaffold(
      appBar: AppBar(title: Text(s.t('hr_fileTitle'))),
      body: ListView(
        padding: const EdgeInsets.all(12),
        children: [
          Text(s.t('hr_fileHelp'), style: Theme.of(context).textTheme.bodySmall),
          TextField(
            key: const Key('hr-cnss'),
            controller: _cnss,
            decoration: InputDecoration(labelText: s.t('hr_cnss')),
          ),
          TextField(
            controller: _ins,
            decoration: InputDecoration(labelText: s.t('hr_insurer')),
          ),
          const SizedBox(height: 12),
          Text(s.t('hr_beneficiaries'), style: Theme.of(context).textTheme.titleSmall),
          for (var i = 0; i < _ben.length; i++)
            Card(
              child: Padding(
                padding: const EdgeInsets.all(8),
                child: Column(
                  children: [
                    DropdownButtonFormField<String>(
                      isExpanded: true,
                      initialValue: '${_ben[i]['relation'] ?? 'child'}',
                      items: [
                        for (final r in const ['spouse', 'child', 'other'])
                          DropdownMenuItem(value: r, child: Text(s.t('hr_rel_$r'))),
                      ],
                      onChanged: (v) => setState(() => _ben[i]['relation'] = v),
                    ),
                    TextFormField(
                      initialValue: '${_ben[i]['last_name'] ?? ''}',
                      decoration: InputDecoration(labelText: s.t('hr_lastName')),
                      onChanged: (v) => _ben[i]['last_name'] = v,
                    ),
                    TextFormField(
                      initialValue: '${_ben[i]['first_names'] ?? ''}',
                      decoration: InputDecoration(labelText: s.t('hr_firstNames')),
                      onChanged: (v) => _ben[i]['first_names'] = v,
                    ),
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      title: Text(
                        '${s.t('hr_birthDate')} : ${_ben[i]['birth_date'] == null ? '—' : hrDate(_ben[i]['birth_date'])}',
                      ),
                      trailing: const Icon(Icons.calendar_today),
                      onTap: () async {
                        final d = await showDatePicker(
                          context: context,
                          firstDate: DateTime(1920),
                          lastDate: DateTime.now(),
                          initialDate: DateTime(2015),
                        );
                        if (d != null) setState(() => _ben[i]['birth_date'] = hrDay(d));
                      },
                    ),
                  ],
                ),
              ),
            ),
          if (_ben.length < 12)
            TextButton(
              onPressed: () => setState(() => _ben.add({'relation': 'child'})),
              child: Text(s.t('hr_addBeneficiary')),
            ),
          SwitchListTile(
            key: const Key('hr-with-health'),
            contentPadding: EdgeInsets.zero,
            value: _withHealth,
            title: Text(s.t('hr_withHealth')),
            onChanged: (v) => setState(() => _withHealth = v),
          ),
          if (_withHealth) ...[
            DropdownButtonFormField<String>(
              isExpanded: true,
              initialValue: _blood,
              decoration: InputDecoration(labelText: s.t('hr_blood')),
              items: [
                for (final b in kBlood) DropdownMenuItem(value: b, child: Text(b == 'unknown' ? s.t('hr_unknown') : b)),
              ],
              onChanged: (v) => setState(() => _blood = v ?? 'unknown'),
            ),
            DropdownButtonFormField<String>(
              isExpanded: true,
              initialValue: _sting,
              decoration: InputDecoration(labelText: s.t('hr_sting')),
              items: [for (final x in kSting) DropdownMenuItem(value: x, child: Text(s.t('hr_sting_$x')))],
              onChanged: (v) => setState(() => _sting = v ?? 'unknown'),
            ),
            TextField(
              controller: _allergies,
              maxLength: 300,
              decoration: InputDecoration(labelText: s.t('hr_allergies')),
            ),
            TextField(
              controller: _treatment,
              maxLength: 300,
              decoration: InputDecoration(labelText: s.t('hr_treatment')),
            ),
            CheckboxListTile(
              key: const Key('hr-consent'),
              contentPadding: EdgeInsets.zero,
              value: _consent,
              title: Text('${consent['text'] ?? ''}', style: Theme.of(context).textTheme.bodySmall),
              onChanged: (v) => setState(() => _consent = v ?? false),
            ),
          ],
          const SizedBox(height: 12),
          FilledButton(
            key: const Key('hr-file-save'),
            onPressed: _withHealth && !_consent ? null : _save,
            child: Text(s.t('hr_saveWithCode')),
          ),
        ],
      ),
    );
  }
}

class CertSheet extends StatefulWidget {
  const CertSheet({super.key, this.forUser});
  final String? forUser;
  @override
  State<CertSheet> createState() => _CertSheetState();
}

class _CertSheetState extends State<CertSheet> {
  DateTime? _issued;
  DateTime? _until;
  String _result = 'fit';
  final _note = TextEditingController();
  String? _doc;

  @override
  void dispose() {
    _note.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    return Padding(
      padding: EdgeInsets.fromLTRB(16, 16, 16, 16 + MediaQuery.viewInsetsOf(context).bottom),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(s.t('hr_certAdd'), style: Theme.of(context).textTheme.titleMedium),
            ListTile(
              contentPadding: EdgeInsets.zero,
              title: Text('${s.t('hr_certIssued')} : ${_issued == null ? '—' : hrDate(hrDay(_issued!))}'),
              onTap: () async {
                final d = await showDatePicker(context: context, firstDate: DateTime(2015), lastDate: DateTime.now());
                if (d != null) setState(() => _issued = d);
              },
            ),
            ListTile(
              contentPadding: EdgeInsets.zero,
              title: Text('${s.t('hr_certUntil')} : ${_until == null ? '—' : hrDate(hrDay(_until!))}'),
              onTap: () async {
                final d = await showDatePicker(context: context, firstDate: DateTime.now(), lastDate: DateTime(2040));
                if (d != null) setState(() => _until = d);
              },
            ),
            DropdownButtonFormField<String>(
              isExpanded: true,
              initialValue: _result,
              items: [
                for (final r in const ['fit', 'fit_restricted', 'unfit'])
                  DropdownMenuItem(value: r, child: Text(s.t('hr_cert_$r'))),
              ],
              onChanged: (v) => setState(() => _result = v ?? 'fit'),
            ),
            if (_result == 'fit_restricted')
              TextField(
                controller: _note,
                maxLength: 300,
                decoration: InputDecoration(labelText: s.t('hr_certRestriction')),
              ),
            TextButton.icon(
              onPressed: () async {
                final uri = await pickHrDoc(context, 'cert', forUser: widget.forUser);
                if (uri != null) setState(() => _doc = uri);
              },
              icon: const Icon(Icons.upload_file),
              label: Text(_doc == null ? s.t('hr_pickDoc') : s.t('hr_docReady')),
            ),
            FilledButton(
              onPressed: _issued == null || _doc == null
                  ? null
                  : () => Navigator.pop(context, {
                      'user_id': ?widget.forUser,
                      'issued_on': hrDay(_issued!),
                      if (_until != null) 'valid_until': hrDay(_until!),
                      'result': _result,
                      if (_note.text.trim().isNotEmpty && _result == 'fit_restricted')
                        'restriction_note': _note.text.trim(),
                      'document': _doc,
                    }),
              child: Text(s.t('hr_send')),
            ),
          ],
        ),
      ),
    );
  }
}

class LeaveSheet extends StatefulWidget {
  const LeaveSheet({super.key});
  @override
  State<LeaveSheet> createState() => _LeaveSheetState();
}

class _LeaveSheetState extends State<LeaveSheet> {
  DateTimeRange? _range;
  final _note = TextEditingController();
  String? _doc;

  @override
  void dispose() {
    _note.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    return Padding(
      padding: EdgeInsets.fromLTRB(16, 16, 16, 16 + MediaQuery.viewInsetsOf(context).bottom),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(s.t('hr_leaveAdd'), style: Theme.of(context).textTheme.titleMedium),
            ListTile(
              contentPadding: EdgeInsets.zero,
              title: Text(
                _range == null
                    ? s.t('hr_leaveDates')
                    : '${hrDate(hrDay(_range!.start))} → ${hrDate(hrDay(_range!.end))}',
              ),
              onTap: () async {
                final r = await showDateRangePicker(
                  context: context,
                  firstDate: DateTime(2025),
                  lastDate: DateTime.now().add(const Duration(days: 365)),
                );
                if (r != null) setState(() => _range = r);
              },
            ),
            TextField(
              controller: _note,
              maxLength: 300,
              decoration: InputDecoration(labelText: s.t('hr_leaveNote')),
            ),
            TextButton.icon(
              onPressed: () async {
                final uri = await pickHrDoc(context, 'leave');
                if (uri != null) setState(() => _doc = uri);
              },
              icon: const Icon(Icons.upload_file),
              label: Text(_doc == null ? s.t('hr_pickDoc') : s.t('hr_docReady')),
            ),
            FilledButton(
              onPressed: _range == null || _doc == null
                  ? null
                  : () => Navigator.pop(context, {
                      'start_on': hrDay(_range!.start),
                      'end_on': hrDay(_range!.end),
                      'document': _doc,
                      if (_note.text.trim().isNotEmpty) 'note': _note.text.trim(),
                    }),
              child: Text(s.t('hr_send')),
            ),
          ],
        ),
      ),
    );
  }
}

/// Responsable : tâches de l'équipe, contrôle de qualité, calcul et validation des feuilles.
class TeamSection extends StatelessWidget {
  const TeamSection({super.key, required this.board, required this.onChanged});
  final Map<String, dynamic> board;
  final Future<void> Function() onChanged;

  String _name(String id) => '${jsonMap(board['names'])[id] ?? id.substring(0, id.length < 8 ? id.length : 8)}';

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final types = {for (final x in jsonList(board['task_types'])) '${x['code']}': '${x['label']}'};
    Future<void> act(String name, Map<String, dynamic> body, String done) async {
      if (await hrCall(context, name, body, done)) await onChanged();
    }

    return Card(
      key: const Key('hr-team'),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(s.t('hr_team'), style: Theme.of(context).textTheme.titleMedium),
            Wrap(
              spacing: 8,
              children: [
                OutlinedButton(
                  key: const Key('hr-task-record'),
                  onPressed: () async {
                    final v = await showModalBottomSheet<Map<String, dynamic>>(
                      context: context,
                      isScrollControlled: true,
                      builder: (_) => TaskSheet(board: board),
                    );
                    if (v != null && context.mounted) await act('hrTaskRecord', v, s.t('hr_recorded'));
                  },
                  child: Text(s.t('hr_recordTask')),
                ),
                OutlinedButton(
                  key: const Key('hr-compute'),
                  onPressed: () async {
                    final v = await showModalBottomSheet<Map<String, dynamic>>(
                      context: context,
                      isScrollControlled: true,
                      builder: (_) => ComputeSheet(board: board),
                    );
                    if (v != null && context.mounted) await act('hrTimesheetCompute', v, s.t('hr_computed'));
                  },
                  child: Text(s.t('hr_compute')),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Text(s.t('hr_pending'), style: Theme.of(context).textTheme.titleSmall),
            if (jsonList(board['pending_tasks']).isEmpty) Text(s.t('hr_noPending')),
            for (final x in jsonList(board['pending_tasks']))
              ListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(
                  '${_name('${x['user_id']}')} · ${types['${x['task_type']}'] ?? x['task_type']} × ${x['quantity']}',
                ),
                subtitle: Row(
                  children: [
                    TextButton(
                      key: Key('hr-q-ok-${x['id']}'),
                      onPressed: () =>
                          act('hrTaskQuality', {'task_id': x['id'], 'quality': 'validated'}, s.t('hr_qualityDone')),
                      child: Text(s.t('hr_validate')),
                    ),
                    TextButton(
                      onPressed: () async {
                        final why = await showDialog<String>(
                          context: context,
                          builder: (_) => ReasonDialog(
                            title: s.t('hr_redo'),
                            label: s.t('hr_redoWhy'),
                            okLabel: s.t('hr_redo'),
                            keyPrefix: 'hr-redo',
                          ),
                        );
                        if (why != null && why.trim().length >= 10 && context.mounted) {
                          await act('hrTaskQuality', {
                            'task_id': x['id'],
                            'quality': 'redo',
                            'note': why.trim(),
                          }, s.t('hr_qualityDone'));
                        }
                      },
                      child: Text(s.t('hr_redo')),
                    ),
                  ],
                ),
              ),
            const SizedBox(height: 8),
            Text(s.t('hr_sheetsTeam'), style: Theme.of(context).textTheme.titleSmall),
            for (final x in jsonList(board['timesheets']))
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SheetTile(sheet: x, name: _name('${x['user_id']}')),
                  if (x['status'] == 'draft' && x['user_id'] != board['me'])
                    TextButton(
                      key: Key('hr-validate-${x['id']}'),
                      onPressed: () => act('hrTimesheetValidate', {'sheet_id': x['id']}, s.t('hr_validated')),
                      child: Text(s.t('hr_validateSheet')),
                    ),
                ],
              ),
          ],
        ),
      ),
    );
  }
}

class TaskSheet extends StatefulWidget {
  const TaskSheet({super.key, required this.board});
  final Map<String, dynamic> board;
  @override
  State<TaskSheet> createState() => _TaskSheetState();
}

class _TaskSheetState extends State<TaskSheet> {
  String? _user;
  String? _type;
  final _qty = TextEditingController(text: '1');
  final _margin = TextEditingController();

  @override
  void dispose() {
    _qty.dispose();
    _margin.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final names = jsonMap(widget.board['names']);
    final qty = num.tryParse(_qty.text.trim().replaceAll(',', '.'));
    return Padding(
      padding: EdgeInsets.fromLTRB(16, 16, 16, 16 + MediaQuery.viewInsetsOf(context).bottom),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(s.t('hr_recordTask'), style: Theme.of(context).textTheme.titleMedium),
          DropdownButtonFormField<String>(
            isExpanded: true,
            initialValue: _user,
            decoration: InputDecoration(labelText: s.t('hr_member')),
            items: [
              for (final p in jsonList(widget.board['profiles']))
                DropdownMenuItem(value: '${p['user_id']}', child: Text('${names['${p['user_id']}'] ?? p['user_id']}')),
            ],
            onChanged: (v) => setState(() => _user = v),
          ),
          DropdownButtonFormField<String>(
            isExpanded: true,
            initialValue: _type,
            decoration: InputDecoration(labelText: s.t('hr_taskType')),
            items: [
              for (final x in jsonList(widget.board['task_types']))
                if (x['active'] != false) DropdownMenuItem(value: '${x['code']}', child: Text('${x['label']}')),
            ],
            onChanged: (v) => setState(() => _type = v),
          ),
          TextField(
            controller: _qty,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            decoration: InputDecoration(labelText: s.t('hr_quantity')),
            onChanged: (_) => setState(() {}),
          ),
          TextField(
            controller: _margin,
            keyboardType: TextInputType.number,
            decoration: InputDecoration(labelText: s.t('hr_margin')),
          ),
          const SizedBox(height: 8),
          FilledButton(
            onPressed: _user == null || _type == null || qty == null || qty <= 0
                ? null
                : () => Navigator.pop(context, {
                    'user_id': _user,
                    'task_type': _type,
                    'quantity': qty,
                    if (int.tryParse(_margin.text.trim()) != null) 'sale_margin_xof': int.parse(_margin.text.trim()),
                  }),
            child: Text(s.t('hr_save')),
          ),
        ],
      ),
    );
  }
}

class ComputeSheet extends StatefulWidget {
  const ComputeSheet({super.key, required this.board});
  final Map<String, dynamic> board;
  @override
  State<ComputeSheet> createState() => _ComputeSheetState();
}

class _ComputeSheetState extends State<ComputeSheet> {
  String? _user;
  DateTimeRange? _range;

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final names = jsonMap(widget.board['names']);
    return Padding(
      padding: EdgeInsets.fromLTRB(16, 16, 16, 16 + MediaQuery.viewInsetsOf(context).bottom),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(s.t('hr_compute'), style: Theme.of(context).textTheme.titleMedium),
          DropdownButtonFormField<String>(
            isExpanded: true,
            initialValue: _user,
            decoration: InputDecoration(labelText: s.t('hr_member')),
            items: [
              for (final p in jsonList(widget.board['profiles']))
                DropdownMenuItem(value: '${p['user_id']}', child: Text('${names['${p['user_id']}'] ?? p['user_id']}')),
            ],
            onChanged: (v) => setState(() => _user = v),
          ),
          ListTile(
            contentPadding: EdgeInsets.zero,
            title: Text(
              _range == null ? s.t('hr_period') : '${hrDate(hrDay(_range!.start))} → ${hrDate(hrDay(_range!.end))}',
            ),
            onTap: () async {
              final r = await showDateRangePicker(
                context: context,
                firstDate: DateTime(2026),
                lastDate: DateTime.now(),
              );
              if (r != null) setState(() => _range = r);
            },
          ),
          FilledButton(
            onPressed: _user == null || _range == null
                ? null
                : () => Navigator.pop(context, {
                    'user_id': _user,
                    'period_start': hrDay(_range!.start),
                    'period_end': hrDay(_range!.end),
                  }),
            child: Text(s.t('hr_computeBtn')),
          ),
        ],
      ),
    );
  }
}
