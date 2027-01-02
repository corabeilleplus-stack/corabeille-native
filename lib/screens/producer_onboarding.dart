// Espace producteur, suite (14/12/2026, plan unifié lot 3) : mêmes fonctions que /producteur sur
// le site —
// - dossier tant que le producteur n'est pas vérifié : étapes, notes de l'équipe, formulaire
//   (producerSaveProfile), position GPS, catégories (hors produits réservés : producerReservedGet),
//   zone et types de production avec liste d'attente (producerZoneGet / producerZoneSave /
//   producerWaitlistJoin), photos publiques (mediaUploadSlot « profile »), pièces privées
//   (producerSurveyUpload, lues par producerFileUrl), Mobile Money, contrat accepté puis envoi
//   (producerSubmit) ;
// - onglet Profil du producteur vérifié : résumé, présentation et photos (producerSaveProfile) ;
// - réputation (myReputation) et parrainage d'un autre producteur (producerReferrals,
//   producerReferralCreate) sur l'accueil.
// Le serveur vérifie le rôle et l'état du dossier (rien ne bouge pendant l'examen).
import 'dart:async';

import 'package:geolocator/geolocator.dart';
import 'package:material_ui/material_ui.dart';
import 'package:share_plus/share_plus.dart';

import '../core/json.dart';
import '../core/media_upload.dart';
import '../strings.dart';
import '../ui/common.dart';
import '../ui/dashboard.dart';
import '../ui/doc_view.dart';
import '../ui/media_field.dart';
import 'producer_fiscal.dart';
import 'producer_lives.dart' show ProducerBranchesScreen;
import '../theme.dart';

const _cats = ['ruche', 'agricole', 'transforme', 'intrants'];
const _operators = {'mtn': 'MTN MoMo', 'moov': 'Moov Money', 'celtiis': 'Celtiis Cash'};

void _snack(BuildContext context, String t) =>
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(t)));

/// Ouvre une pièce privée du dossier (le producteur lit les siennes).
Future<void> _openOwnFile(BuildContext context, String producerId, String uri) async {
  try {
    final r = jsonMap(await AppScope.of(context).api.fn('producerFileUrl', {'producer_id': producerId, 'uri': uri}));
    if (context.mounted) await openDoc(context, '${r['url'] ?? ''}');
  } catch (e) {
    if (context.mounted) _snack(context, errorText(context, e));
  }
}

class ProducerOnboarding extends StatelessWidget {
  const ProducerOnboarding({super.key, required this.data, required this.onChanged});
  final Map<String, dynamic> data;
  final Future<void> Function() onChanged;

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final p = jsonMap(data['profile']);
    final status = '${p['status'] ?? 'draft'}';
    const order = ['draft', 'submitted', 'visit_planned', 'verified'];
    final idx = order.indexOf(status == 'rejected' ? 'draft' : status).clamp(0, 3);
    Widget notice(String title, String body, {Color? color}) => Card(
      color: color,
      child: ListTile(title: Text(title, style: const TextStyle(fontWeight: FontWeight.w600)), subtitle: Text(body)),
    );
    return Align(
      alignment: Alignment.topCenter,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 820),
        child: ListView(
          padding: const EdgeInsets.fromLTRB(12, 12, 12, 40),
          children: [
            Text(s.t('pon_title'), style: Theme.of(context).textTheme.titleLarge),
            Text(s.t('pon_intro')),
            const SizedBox(height: 12),
            Row(children: [
              for (var i = 0; i < 4; i++) ...[
                Expanded(
                  child: Column(children: [
                    CircleAvatar(
                      radius: 14,
                      backgroundColor: i <= idx ? const Color(0xFFD4AF37) : Colors.black12,
                      child: Text('${i + 1}', style: const TextStyle(color: Colors.black87, fontSize: 12)),
                    ),
                    Text(s.t('pon_step_$i'), style: TextStyle(fontWeight: i == idx ? FontWeight.w700 : FontWeight.normal), textAlign: TextAlign.center),
                  ]),
                ),
              ],
            ]),
            const SizedBox(height: 12),
            if (status == 'rejected') notice(s.t('pon_toComplete'), '${p['review_note'] ?? ''}'.isEmpty ? s.t('pon_toCompleteBody') : '${p['review_note']}', color: toneColor(context, Tone.warn)),
            if (status == 'submitted') notice(s.t('pon_sentTitle'), s.t('pon_sentBody')),
            if (status == 'visit_planned') notice(s.t('pon_visitTitle'), s.t(p['visit_at'] != null ? 'pon_visitDone' : 'pon_visitComing')),
            if (status == 'suspended')
              notice(s.t('pon_suspendedTitle'), s.t('pon_suspendedBody', {'r': '${p['review_note'] ?? ''}'.isEmpty ? s.t('pon_contactUs') : '${p['review_note']}'}), color: toneColor(context, Tone.bad)),
            if (status == 'draft' || status == 'rejected') ProducerDossierForm(data: data, onChanged: onChanged),
            // Dès la création du compte (propriétaire, 14/12/2026) : logo et profil fiscal, une fois
            // le dossier enregistré une première fois.
            if (p.isNotEmpty) ...[
              ProducerLogoCard(logoUrl: p['logo_url'] as String?, onChanged: onChanged),
              const ProducerFiscalSection(),
            ],
            if (['draft', 'rejected', 'submitted', 'visit_planned'].contains(status))
              ListGroup(children: [
                CompactTile(
                  key: const Key('pon-branches'),
                  icon: Icons.category_outlined,
                  title: s.t('pl_branches'),
                  subtitle: s.t('pl_branchesHint'),
                  onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const ProducerBranchesScreen())),
                ),
              ]),
          ],
        ),
      ),
    );
  }
}

class ProducerDossierForm extends StatefulWidget {
  const ProducerDossierForm({super.key, required this.data, required this.onChanged});
  final Map<String, dynamic> data;
  final Future<void> Function() onChanged;
  @override
  State<ProducerDossierForm> createState() => _ProducerDossierFormState();
}

class _ProducerDossierFormState extends State<ProducerDossierForm> {
  late final Map<String, dynamic> _p = jsonMap(widget.data['profile']);
  late final _c = {
    for (final k in ['display_name', 'farm_name', 'locality', 'practices', 'public_bio', 'momo_number']) k: TextEditingController(text: '${_p[k] ?? ''}'),
  };
  late double? _lat = (_p['lat'] as num?)?.toDouble();
  late double? _lng = (_p['lng'] as num?)?.toDouble();
  late final Set<String> _sel = {for (final c in (_p['categories'] as List? ?? const [])) '$c'};
  late final List<String> _photos = [for (final u in (_p['photos'] as List? ?? const [])) '$u'];
  late final List<String> _docs = [for (final u in (_p['documents'] as List? ?? const [])) '$u'];
  late String _op = _operators.containsKey(_p['momo_operator']) ? '${_p['momo_operator']}' : 'mtn';
  List<String> _reserved = const [];
  bool _accepted = false;
  bool _busy = false;
  bool _started = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_started) {
      _started = true;
      unawaited(() async {
        try {
          final r = jsonMap(await AppScope.of(context).api.fn('producerReservedGet', {}));
          if (mounted) setState(() => _reserved = [for (final c in (r['categories'] as List? ?? const [])) '$c']);
        } catch (_) {}
      }());
    }
  }

  @override
  void dispose() {
    for (final c in _c.values) {
      c.dispose();
    }
    super.dispose();
  }

  Map<String, dynamic> _payload() => {
    for (final e in _c.entries)
      if (e.value.text.trim().isNotEmpty) e.key: e.value.text.trim(),
    'lat': ?_lat,
    'lng': ?_lng,
    'categories': _sel.toList(),
    'photos': _photos,
    'documents': _docs,
    'momo_operator': _op,
  };

  Future<bool> _save({bool quiet = false}) async {
    final s = S.of(context);
    try {
      await AppScope.of(context).api.fn('producerSaveProfile', _payload());
      if (!quiet && mounted) _snack(context, s.t('pon_saved'));
      return true;
    } catch (e) {
      if (mounted) _snack(context, errorText(context, e));
      return false;
    }
  }

  Future<void> _run(Future<void> Function() job) async {
    setState(() => _busy = true);
    try {
      await job();
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _submit(String version) async {
    final s = S.of(context);
    if (!await _save(quiet: true) || !mounted) return;
    try {
      await AppScope.of(context).api.fn('producerSubmit', {'contract_version': version});
      if (mounted) _snack(context, s.t('pon_submitted'));
      await widget.onChanged();
    } catch (e) {
      if (mounted) _snack(context, errorText(context, e));
    }
  }

  Future<void> _locate() async {
    final s = S.of(context);
    try {
      var perm = await Geolocator.checkPermission();
      if (perm == LocationPermission.denied) perm = await Geolocator.requestPermission();
      if (perm == LocationPermission.denied || perm == LocationPermission.deniedForever) {
        if (mounted) _snack(context, s.t('pon_gpsDenied'));
        return;
      }
      final pos = await Geolocator.getCurrentPosition(locationSettings: const LocationSettings(accuracy: LocationAccuracy.high));
      if (!mounted) return;
      setState(() {
        _lat = (pos.latitude * 1e6).round() / 1e6;
        _lng = (pos.longitude * 1e6).round() / 1e6;
      });
      _snack(context, s.t('pon_gpsSaved'));
    } catch (_) {
      if (mounted) _snack(context, s.t('pon_gpsDenied'));
    }
  }

  Future<void> _addPhoto() async {
    final api = AppScope.of(context).api;
    try {
      final u = await uploadPublicMedia(context, api, 'profile', maxBytes: 5 * 1024 * 1024);
      if (u != null && u.startsWith('https://') && mounted) setState(() => _photos.add(u));
    } catch (e) {
      if (mounted) _snack(context, errorText(context, e));
    }
  }

  Future<void> _addDoc() async {
    final api = AppScope.of(context).api;
    final m = await pickMedia(context, allowed: const {'image/jpeg', 'image/png', 'image/webp', 'application/pdf'});
    if (m == null || !mounted) return;
    try {
      final slot = jsonMap(await api.fn('producerSurveyUpload', {'type': m.type, 'size': m.bytes.length}));
      await uploadToSlot(api, slot, m);
      if (mounted) setState(() => _docs.add('${slot['uri']}'));
    } catch (e) {
      if (mounted) _snack(context, errorText(context, e));
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final st = jsonMap(widget.data['settings']);
    final version = '${st['contract_version'] ?? ''}';
    final text = '${st['contract_text'] ?? ''}';
    Widget field(String k, String label, {String? hint, int lines = 1, int max = 120, TextInputType? kb}) => TextField(
      key: Key('pon-$k'),
      controller: _c[k],
      maxLength: max,
      minLines: lines,
      maxLines: lines == 1 ? 1 : 8,
      keyboardType: kb,
      decoration: InputDecoration(labelText: label, hintText: hint),
    );
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      SectionTitle(s.t('pon_farm')),
      field('display_name', s.t('pon_displayName'), hint: s.t('pon_displayNameHint'), max: 80),
      field('farm_name', s.t('pon_farmName')),
      field('locality', s.t('pon_locality'), hint: s.t('pon_localityHint')),
      ListTile(
        key: const Key('pon-gps'),
        contentPadding: EdgeInsets.zero,
        leading: const Icon(Icons.my_location),
        title: Text(_lat != null ? '$_lat, $_lng' : s.t('pon_useGps')),
        subtitle: Text(s.t('pon_position')),
        onTap: _busy ? null : _locate,
      ),
      Text(s.t('pon_produce'), style: Theme.of(context).textTheme.labelLarge),
      Wrap(spacing: 8, children: [
        for (final k in _cats.where((k) => !_reserved.contains(k) || _sel.contains(k)))
          FilterChip(
            key: Key('pon-cat-$k'),
            selected: _sel.contains(k),
            label: Text(s.t('sp_cat_$k')),
            onSelected: (v) => setState(() => v ? _sel.add(k) : _sel.remove(k)),
          ),
      ]),
      ProducerZoneSection(categories: _sel.toList()),
      field('practices', s.t('pon_practices'), hint: s.t('pon_practicesHint'), lines: 4, max: 3000),
      Text(s.t('pon_practicesNote'), style: Theme.of(context).textTheme.bodySmall),
      field('public_bio', s.t('pon_bio'), lines: 2, max: 600),
      SectionTitle(s.t('pon_files')),
      Text(s.t('pon_farmPhotos')),
      Wrap(spacing: 8, runSpacing: 8, children: [
        for (var i = 0; i < _photos.length; i++)
          Stack(children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(Radii.m),
              child: Image.network(_photos[i], width: 80, height: 80, fit: BoxFit.cover, errorBuilder: (_, _, _) => const SizedBox(width: 80, height: 80, child: Icon(Icons.broken_image_outlined))),
            ),
            Positioned(
              right: 0,
              top: 0,
              child: IconButton.filledTonal(
                visualDensity: VisualDensity.compact,
                tooltip: s.t('pon_remove'),
                onPressed: () => setState(() => _photos.removeAt(i)),
                icon: const Icon(Icons.close, size: 16),
              ),
            ),
          ]),
        if (_photos.length < 12)
          OutlinedButton.icon(key: const Key('pon-photo'), onPressed: _busy ? null : _addPhoto, icon: const Icon(Icons.add_a_photo_outlined), label: Text(s.t('pon_addPhoto'))),
      ]),
      const SizedBox(height: 8),
      Text(s.t('pon_documents')),
      for (var i = 0; i < _docs.length; i++)
        ListTile(
          contentPadding: EdgeInsets.zero,
          leading: const Icon(Icons.description_outlined),
          title: Text(s.t('pdo_document', {'n': '${i + 1}'})),
          onTap: _p['user_id'] != null ? () => _openOwnFile(context, '${_p['user_id']}', _docs[i]) : null,
          trailing: IconButton(tooltip: s.t('pon_remove'), onPressed: () => setState(() => _docs.removeAt(i)), icon: const Icon(Icons.close)),
        ),
      if (_docs.length < 12)
        Align(
          alignment: Alignment.centerLeft,
          child: OutlinedButton.icon(key: const Key('pon-doc'), onPressed: _busy ? null : _addDoc, icon: const Icon(Icons.upload_file), label: Text(s.t('pon_addDocument'))),
        ),
      SectionTitle(s.t('pon_pay')),
      SegmentedButton<String>(
        segments: [for (final e in _operators.entries) ButtonSegment(value: e.key, label: Text(e.value))],
        selected: {_op},
        onSelectionChanged: (v) => setState(() => _op = v.first),
      ),
      field('momo_number', s.t('pon_momoNumber'), hint: '+229 01 …', max: 20, kb: TextInputType.phone),
      Text(s.t('pon_payNote'), style: Theme.of(context).textTheme.bodySmall),
      const SizedBox(height: 8),
      OutlinedButton(key: const Key('pon-save'), onPressed: _busy ? null : () => _run(() async => _save()), child: Text(s.t('pon_saveDraft'))),
      SectionTitle(s.t('pon_contract')),
      if (text.isEmpty)
        Text(s.t('pon_noContract'))
      else ...[
        Text(s.t('pon_version', {'v': version}), style: Theme.of(context).textTheme.bodySmall),
        Container(
          constraints: const BoxConstraints(maxHeight: 260),
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(border: Border.all(color: Colors.black12), borderRadius: BorderRadius.circular(Radii.m)),
          child: SingleChildScrollView(child: Text(text)),
        ),
        CheckboxListTile(
          key: const Key('pon-accept'),
          contentPadding: EdgeInsets.zero,
          controlAffinity: ListTileControlAffinity.leading,
          value: _accepted,
          title: Text(s.t('pon_accept', {'v': version})),
          onChanged: (v) => setState(() => _accepted = v ?? false),
        ),
        FilledButton(
          key: const Key('pon-submit'),
          onPressed: !_accepted || _busy
              ? null
              : () => _run(() => _submit(version)),
          child: Text(s.t('pon_submit')),
        ),
      ],
    ]);
  }
}

/// Zone du producteur et types de production ; conflit expliqué sans révéler l'autre producteur,
/// avec inscription en liste d'attente.
class ProducerZoneSection extends StatefulWidget {
  const ProducerZoneSection({super.key, required this.categories});
  final List<String> categories;
  @override
  State<ProducerZoneSection> createState() => _ProducerZoneSectionState();
}

class _ProducerZoneSectionState extends State<ProducerZoneSection> {
  Map<String, dynamic>? _d;
  String? _commune;
  final _types = <String>{};
  bool _started = false;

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
      final d = jsonMap(await AppScope.of(context).api.fn('producerZoneGet', {}));
      if (!mounted) return;
      setState(() {
        _d = d;
        _commune = '${d['commune'] ?? ''}'.isEmpty ? null : '${d['commune']}';
        _types
          ..clear()
          ..addAll([for (final t in (d['selected'] as List? ?? const [])) '$t']);
      });
    } catch (_) {}
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final d = _d;
    if (d == null || jsonList(d['types']).isEmpty) return const SizedBox.shrink();
    final offered = jsonList(d['types']).where((t) => widget.categories.contains('${t['category']}')).toList();
    final waiting = {for (final w in (d['waiting'] as List? ?? const [])) '$w'};
    final conflicts = jsonList(d['conflicts']);
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          DropdownButtonFormField<String>(
            key: const Key('pz-commune'),
            isExpanded: true,
            initialValue: _commune,
            decoration: InputDecoration(labelText: s.t('pz_commune')),
            items: [for (final c in jsonList(d['communes'])) DropdownMenuItem(value: '${c['name']}', child: Text('${c['name']} (${c['departement'] ?? ''})'))],
            onChanged: (v) => setState(() => _commune = v),
          ),
          const SizedBox(height: 8),
          Text(s.t('pz_types'), style: Theme.of(context).textTheme.labelLarge),
          if (offered.isEmpty)
            Text(s.t('pz_noTypes'))
          else
            Wrap(spacing: 8, children: [
              for (final t in offered)
                FilterChip(
                  key: Key('pz-type-${t['id']}'),
                  selected: _types.contains('${t['id']}'),
                  label: Text('${t['label'] ?? ''}'),
                  onSelected: (v) => setState(() => v ? _types.add('${t['id']}') : _types.remove('${t['id']}')),
                ),
            ]),
          Align(
            alignment: Alignment.centerLeft,
            child: FilledButton.tonal(
              key: const Key('pz-save'),
              onPressed: () async {
                try {
                  final r = jsonMap(await AppScope.of(context).api.fn('producerZoneSave', {'commune': _commune, 'types': _types.toList()}));
                  if (context.mounted) _snack(context, s.t(jsonList(r['conflicts']).isNotEmpty ? 'pz_savedConflict' : 'pz_saved'));
                  await _load();
                } catch (e) {
                  if (context.mounted) _snack(context, errorText(context, e));
                }
              },
              child: Text(s.t('save')),
            ),
          ),
          if (conflicts.isNotEmpty) ...[
            const SizedBox(height: 8),
            Text(s.t('pz_conflictTitle'), style: const TextStyle(fontWeight: FontWeight.w600)),
            Text(s.t('pz_conflictHelp'), style: Theme.of(context).textTheme.bodySmall),
            for (final c in conflicts)
              ListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(c['kind'] == 'zone'
                    ? s.t('pz_conflictZone', {'t': '${c['type'] ?? ''}', 'km': '${c['reach_km'] ?? ''}'})
                    : s.t('pz_conflictQuota', {'t': '${c['type'] ?? ''}', 'l': s.t('spm_level_${c['level'] ?? 'commune'}'), 'z': '${c['zone'] ?? ''}', 'm': '${c['max'] ?? ''}'})),
                subtitle: waiting.contains('${c['type_id']}') ? Text(s.t('pz_onList')) : null,
                trailing: waiting.contains('${c['type_id']}')
                    ? null
                    : TextButton(
                        key: Key('pz-wait-${c['type_id']}'),
                        onPressed: () async {
                          try {
                            await AppScope.of(context).api.fn('producerWaitlistJoin', {'type_id': c['type_id']});
                            if (context.mounted) _snack(context, s.t('pz_waiting'));
                            await _load();
                          } catch (e) {
                            if (context.mounted) _snack(context, errorText(context, e));
                          }
                        },
                        child: Text(s.t('pz_join')),
                      ),
              ),
          ],
        ]),
      ),
    );
  }
}

/// Onglet Profil du producteur vérifié : résumé, présentation publique et photos.
class ProducerProfileTab extends StatefulWidget {
  const ProducerProfileTab({super.key, required this.data, required this.onChanged});
  final Map<String, dynamic> data;
  final Future<void> Function() onChanged;
  @override
  State<ProducerProfileTab> createState() => _ProducerProfileTabState();
}

class _ProducerProfileTabState extends State<ProducerProfileTab> {
  late final Map<String, dynamic> _p = jsonMap(widget.data['profile']);
  late final _bio = TextEditingController(text: '${_p['public_bio'] ?? ''}');
  late final List<String> _photos = [for (final u in (_p['photos'] as List? ?? const [])) '$u'];
  bool _busy = false;

  @override
  void dispose() {
    _bio.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final num = '${_p['momo_number'] ?? ''}';
    final masked = num.length > 6 ? '${num.substring(0, 4)} •••• ${num.substring(num.length - 2)}' : '—';
    return ListView(
      padding: const EdgeInsets.fromLTRB(12, 12, 12, 40),
      children: [
        ListGroup(children: [
          CompactTile(icon: Icons.verified, title: '${_p['display_name'] ?? ''}', subtitle: [if ('${_p['farm_name'] ?? ''}'.isNotEmpty) '${_p['farm_name']}', '${_p['locality'] ?? ''}'].join(' · ')),
          CompactTile(icon: Icons.account_balance_wallet_outlined, title: s.t('pon_payments', {'o': _operators['${_p['momo_operator']}'] ?? '—', 'n': masked}), subtitle: s.t('pon_payNote')),
          CompactTile(
            icon: Icons.handshake_outlined,
            title: _p['contract_accepted_at'] != null
                ? s.t('pdo_contractOn', {'v': '${_p['contract_version'] ?? ''}', 'd': dateTime(context, DateTime.tryParse('${_p['contract_accepted_at']}'), time: false)})
                : s.t('pdo_contractNo'),
          ),
          CompactTile(
            icon: Icons.category_outlined,
            title: s.t('pl_branches'),
            onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const ProducerBranchesScreen())),
          ),
        ]),
        ProducerLogoCard(logoUrl: _p['logo_url'] as String?, onChanged: widget.onChanged),
        SectionTitle(s.t('pon_public')),
        TextField(key: const Key('pp-bio'), controller: _bio, minLines: 3, maxLines: 6, maxLength: 600, decoration: InputDecoration(labelText: s.t('pon_bio'))),
        Wrap(spacing: 8, runSpacing: 8, children: [
          for (var i = 0; i < _photos.length; i++)
            Stack(children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(Radii.m),
                child: Image.network(_photos[i], width: 80, height: 80, fit: BoxFit.cover, errorBuilder: (_, _, _) => const SizedBox(width: 80, height: 80, child: Icon(Icons.broken_image_outlined))),
              ),
              Positioned(
                right: 0,
                top: 0,
                child: IconButton.filledTonal(
                  visualDensity: VisualDensity.compact,
                  tooltip: s.t('pon_remove'),
                  onPressed: () => setState(() => _photos.removeAt(i)),
                  icon: const Icon(Icons.close, size: 16),
                ),
              ),
            ]),
          if (_photos.length < 12)
            OutlinedButton.icon(
              onPressed: _busy
                  ? null
                  : () async {
                      final api = AppScope.of(context).api;
                      try {
                        final u = await uploadPublicMedia(context, api, 'profile', maxBytes: 5 * 1024 * 1024);
                        if (u != null && u.startsWith('https://') && mounted) setState(() => _photos.add(u));
                      } catch (e) {
                        if (context.mounted) _snack(context, errorText(context, e));
                      }
                    },
              icon: const Icon(Icons.add_a_photo_outlined),
              label: Text(s.t('pon_addPhoto')),
            ),
        ]),
        const SizedBox(height: 12),
        FilledButton(
          key: const Key('pp-save'),
          onPressed: _busy
              ? null
              : () async {
                  setState(() => _busy = true);
                  try {
                    await AppScope.of(context).api.fn('producerSaveProfile', {'public_bio': _bio.text.trim(), 'photos': _photos});
                    if (context.mounted) _snack(context, s.t('pon_profileSaved'));
                    await widget.onChanged();
                  } catch (e) {
                    if (context.mounted) _snack(context, errorText(context, e));
                  } finally {
                    if (mounted) setState(() => _busy = false);
                  }
                },
          child: Text(s.t('save')),
        ),
        const ProducerFiscalSection(),
      ],
    );
  }
}

/// Réputation du producteur et parrainage d'un autre producteur (accueil).
class ProducerReferralSection extends StatefulWidget {
  const ProducerReferralSection({super.key});
  @override
  State<ProducerReferralSection> createState() => _ProducerReferralSectionState();
}

class _ProducerReferralSectionState extends State<ProducerReferralSection> {
  Map<String, dynamic>? _rep;
  List<Map<String, dynamic>> _list = const [];
  bool _started = false;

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
      final r = jsonMap(await api.fn('myReputation', {}));
      if (mounted) setState(() => _rep = r);
    } catch (_) {}
    try {
      final l = await api.fn('producerReferrals', {});
      if (mounted) setState(() => _list = l is List ? [for (final x in l) if (x is Map) Map<String, dynamic>.from(x)] : const []);
    } catch (_) {}
  }

  Future<void> _invite() async {
    final s = S.of(context);
    final v = await showModalBottomSheet<Map<String, String>>(context: context, isScrollControlled: true, builder: (_) => const _ReferralSheet());
    if (v == null || !mounted) return;
    try {
      final r = jsonMap(await AppScope.of(context).api.fn('producerReferralCreate', v));
      if (!mounted) return;
      final ways = [if (r['email_sent'] == true) 'e-mail', if (r['whatsapp_sent'] == true) 'WhatsApp'];
      _snack(context, ways.isEmpty ? s.t('prf_sentLink') : s.t('prf_sentBy', {'w': ways.join(s.t('prf_and'))}));
      final link = '${r['invite_url'] ?? ''}';
      if (link.startsWith('https://')) await SharePlus.instance.share(ShareParams(text: '${s.t('prf_inviteTitle')}\n$link'));
      await _load();
    } catch (e) {
      if (mounted) _snack(context, errorText(context, e));
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final r = _rep;
    if (r == null || r['ready'] == false) return const SizedBox.shrink();
    final reviews = asInt(r['reviews']);
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      SectionTitle(s.t('prf_title')),
      ListGroup(
        footer: s.t('rep_quota', {'left': '${r['left'] ?? 0}', 'q': '${r['quota'] ?? 0}'}),
        children: [
          CompactTile(
            key: const Key('prf-rating'),
            icon: Icons.star_outline,
            title: reviews > 0 ? s.t('rep_rating', {'r': (r['rating'] as num? ?? 0).toStringAsFixed(1), 'n': '$reviews'}) : s.t('rep_noRating'),
            subtitle: [s.t('rep_sales', {'n': '${r['sales'] ?? 0}'}), if (r['admin_rating'] != null) s.t('rep_adminRating', {'n': '${r['admin_rating']}'})].join(' · '),
          ),
          for (final x in jsonList(r['recent']).take(3))
            CompactTile(icon: Icons.format_quote, title: '${x['comment'] ?? ''}'.isEmpty ? s.t('rep_noComment') : '${x['comment']}', subtitle: '${'★' * asInt(x['rating'])} · ${dateTime(context, DateTime.tryParse('${x['created_at'] ?? ''}'), time: false)}'),
          CompactTile(
            key: const Key('prf-invite'),
            icon: Icons.person_add_alt,
            title: s.t('prf_invite'),
            subtitle: s.t('prf_inviteHint'),
            onTap: asInt(r['left']) > 0 ? _invite : null,
          ),
          for (final x in _list)
            CompactTile(
              icon: Icons.mail_outline,
              title: [x['first_name'], x['last_name']].where((v) => '${v ?? ''}'.isNotEmpty).join(' ').isEmpty ? '${x['email'] ?? ''}' : [x['first_name'], x['last_name']].where((v) => '${v ?? ''}'.isNotEmpty).join(' '),
              subtitle: s.has('prf_st_${x['status']}') ? s.t('prf_st_${x['status']}') : '${x['status']}',
            ),
        ],
      ),
    ]);
  }
}

class _ReferralSheet extends StatefulWidget {
  const _ReferralSheet();
  @override
  State<_ReferralSheet> createState() => _ReferralSheetState();
}

class _ReferralSheetState extends State<_ReferralSheet> {
  final _c = {for (final k in ['first_name', 'last_name', 'email', 'phone']) k: TextEditingController()};
  @override
  void dispose() {
    for (final c in _c.values) {
      c.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final ok = RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(_c['email']!.text.trim());
    return Padding(
      padding: EdgeInsets.fromLTRB(20, 20, 20, 20 + MediaQuery.of(context).viewInsets.bottom),
      child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text(s.t('prf_invite'), style: Theme.of(context).textTheme.titleMedium),
        for (final k in ['first_name', 'last_name', 'email', 'phone'])
          TextField(
            key: Key('prf-$k'),
            controller: _c[k],
            keyboardType: k == 'email' ? TextInputType.emailAddress : (k == 'phone' ? TextInputType.phone : TextInputType.name),
            onChanged: (_) => setState(() {}),
            decoration: InputDecoration(labelText: s.t('prf_f_$k')),
          ),
        const SizedBox(height: 12),
        FilledButton(
          key: const Key('prf-send'),
          onPressed: ok
              ? () => Navigator.pop(context, {
                  'email': _c['email']!.text.trim(),
                  for (final k in ['first_name', 'last_name', 'phone'])
                    if (_c[k]!.text.trim().isNotEmpty) k: _c[k]!.text.trim(),
                })
              : null,
          child: Text(s.t('prf_send')),
        ),
      ]),
    );
  }
}
