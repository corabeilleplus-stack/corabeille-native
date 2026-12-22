// Urgence abeilles native (propriétaire, 08/12/2026 : « le bouton urgence ! »). Même serveur et
// mêmes règles que la page du site (docs/api/URGENCE-ABEILLES.md) : la sécurité d'abord (consignes
// et numéros des secours toujours affichés, même hors ligne), puis le signalement (type, danger,
// lieu, position, téléphone), puis le suivi (état, code de confirmation du numéro, conditions,
// paiement Mobile Money pour un lieu privé). Une personne en danger n'attend jamais.
import 'dart:async';

import 'package:geolocator/geolocator.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../core/media_upload.dart';
import '../core/phone_call.dart';
import '../api.dart';
import '../strings.dart';
import '../ui/bee.dart';
import '../ui/common.dart';
import '../core/live_sync.dart';

const _red = Color(0xFFB3261E);

String _label(S s, String key) {
  final t = s.t('bs_$key');
  return t == 'bs_$key' ? key.replaceAll('_', ' ') : t;
}

/// Consignes gardées dans l'application : affichées même si le serveur ne répond pas.
const _offlineAdvice = [
  "Éloignez-vous calmement d'au moins 50 mètres, à l'intérieur si possible, portes et fenêtres fermées.",
  "Couvrez la tête et le visage ; ne frappez pas les abeilles et n'agitez pas les bras.",
  "Ne versez ni eau, ni feu, ni insecticide sur l'essaim : cela rend les abeilles agressives.",
  'Piqûres nombreuses, gêne pour respirer, gonflement du visage ou malaise : appelez les secours immédiatement.',
];


const kBeeMediaTypes = {'image/jpeg', 'image/png', 'image/webp', 'video/mp4', 'video/webm', 'video/quicktime'};

class BeeAlertScreen extends StatefulWidget {
  const BeeAlertScreen({super.key, this.description});

  /// Texte reçu par « Partager vers CORABEILLE » (description pré-remplie, modifiable).
  final String? description;
  @override
  State<BeeAlertScreen> createState() => _BeeAlertScreenState();
}

class _BeeAlertScreenState extends State<BeeAlertScreen> {
  Map<String, dynamic>? _info;
  String? _whatsapp;
  String? _companyPhone;
  bool _loading = true;
  // Formulaire
  String _kind = 'essaim';
  bool _danger = false;
  String _place = 'unknown';
  final _phone = TextEditingController(text: '+229');
  final _name = TextEditingController();
  final _city = TextEditingController();
  final _district = TextEditingController();
  final _address = TextEditingController();
  late final _description = TextEditingController(text: widget.description ?? '');
  Position? _pos;
  bool _locating = false;
  bool _sending = false;
  bool _uploading = false;
  final _media = <String>[]; // chemins envoyés (6 au plus)
  String? _error;
  // Suivi
  String? _code;
  String? _token;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_info == null && _loading) _load();
  }

  Future<void> _load() async {
    final api = AppScope.of(context).api;
    try {
      final i = await api.beeInfo();
      if (mounted) setState(() => _info = i);
    } catch (_) {}
    try {
      final c = (await api.showcase()).company;
      if (mounted) {
        setState(() {
          _whatsapp = c.whatsapp.isEmpty ? null : c.whatsapp;
          _companyPhone = c.phone.isEmpty ? null : c.phone;
        });
      }
    } catch (_) {}
    if (mounted) setState(() => _loading = false);
  }

  @override
  void dispose() {
    for (final c in [_phone, _name, _city, _district, _address, _description]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _locate() async {
    setState(() => _locating = true);
    try {
      if (await Geolocator.isLocationServiceEnabled()) {
        var p = await Geolocator.checkPermission();
        if (p == LocationPermission.denied) {
          p = await Geolocator.requestPermission();
        }
        if (p == LocationPermission.always ||
            p == LocationPermission.whileInUse) {
          final pos = await Geolocator.getCurrentPosition(
            locationSettings: const LocationSettings(
              accuracy: LocationAccuracy.high,
              timeLimit: Duration(seconds: 12),
            ),
          );
          if (mounted) setState(() => _pos = pos);
        }
      }
    } catch (_) {}
    if (mounted) setState(() => _locating = false);
  }

  /// Photo ou courte vidéo jointe au signalement (même circuit que le site : emplacement
  /// signé, envoi direct, chemin ajouté au signalement).
  Future<void> _addMedia() async {
    final api = AppScope.of(context).api;
    final m = await pickMedia(context, allowed: kBeeMediaTypes, maxBytes: 20 * 1024 * 1024);
    if (m == null || !mounted) return;
    setState(() => _uploading = true);
    try {
      final slot = await api.bee('fichier', {'type': m.type, 'size': m.bytes.length});
      final path = await uploadToSlot(api, slot, m);
      if (mounted) setState(() => _media.add(path));
    } catch (e) {
      if (mounted) setState(() => _error = errorText(context, e));
    } finally {
      if (mounted) setState(() => _uploading = false);
    }
  }

  Future<void> _send() async {
    final s = S.of(context);
    final api = AppScope.of(context).api;
    final messages = AppScope.of(context).messages;
    final phone = _phone.text.replaceAll(RegExp(r'[^\d+]'), '');
    if (_pos == null &&
        _city.text.trim().isEmpty &&
        _address.text.trim().isEmpty) {
      setState(() => _error = s.t('b_needPlace'));
      return;
    }
    setState(() {
      _sending = true;
      _error = null;
    });
    try {
      final r = await api.bee('signalement', {
        'kind': _kind,
        'danger': _danger,
        'place_kind': _place,
        if (_pos != null) 'lat': _pos!.latitude,
        if (_pos != null) 'lng': _pos!.longitude,
        if (_address.text.trim().isNotEmpty) 'address': _address.text.trim(),
        if (_city.text.trim().isNotEmpty) 'city': _city.text.trim(),
        if (_district.text.trim().isNotEmpty) 'district': _district.text.trim(),
        if (_description.text.trim().isNotEmpty)
          'description': _description.text.trim(),
        if (_name.text.trim().isNotEmpty) 'name': _name.text.trim(),
        'phone': phone,
        if (_media.isNotEmpty) 'media': _media,
      });
      _code = '${r['code']}';
      _token = '${r['follow_token']}';
      // Analyse lancée sans attendre (même règle que le site).
      unawaited(
        api
            .bee('analyse', {'code': _code, 'token': _token})
            .catchError((_) => <String, dynamic>{}),
      );
      if (mounted) setState(() {});
    } catch (e) {
      if (mounted) {
        setState(
          () => _error = e is ApiError && e.message != null
              ? messages.tr(e.message!)
              : s.t('offline'),
        );
      }
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final theme = Theme.of(context);
    final safety = (_info?['safety'] as Map?) ?? const {};
    final numbers = (safety['numbers'] as Map?) ?? const {};
    final advice = [
      for (final a in (safety['advice'] as List? ?? _offlineAdvice)) '$a',
    ];
    final enabled = _info?['enabled'] == true;
    final teamPhone = _info?['team_phone'] as String?;
    return Scaffold(
      appBar: AppBar(
        title: Row(
          children: [
            const BeeMark(size: 28),
            const SizedBox(width: 10),
            Flexible(child: Text(s.t('beeEmergency'), overflow: TextOverflow.ellipsis)),
          ],
        ),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
        children: [
          // 1. La sécurité d'abord.
          Card(
            color: _red.withValues(alpha: 0.08),
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    s.t('b_safetyFirst'),
                    style: theme.textTheme.titleMedium?.copyWith(
                      color: _red,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 8),
                  for (final a in advice)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 6),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Padding(
                            padding: EdgeInsets.only(top: 3, right: 8),
                            child: Icon(Icons.shield_outlined, size: 16),
                          ),
                          Expanded(child: Text(a)),
                        ],
                      ),
                    ),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      FilledButton.icon(
                        style: FilledButton.styleFrom(
                          backgroundColor: _red,
                          foregroundColor: Colors.white,
                        ),
                        onPressed: () =>
                            callNumber(context, '${numbers['pompiers'] ?? '118'}'),
                        icon: const Icon(Icons.local_fire_department),
                        label: Text(
                          '${s.t('b_firefighters')} ${numbers['pompiers'] ?? '118'}',
                        ),
                      ),
                      OutlinedButton.icon(
                        onPressed: () => callNumber(context, '${numbers['police'] ?? '117'}'),
                        icon: const Icon(Icons.local_police_outlined),
                        label: Text(
                          '${s.t('b_police')} ${numbers['police'] ?? '117'}',
                        ),
                      ),
                      if ((teamPhone ?? _companyPhone) != null)
                        OutlinedButton.icon(
                          onPressed: () => callNumber(context, (teamPhone ?? _companyPhone)!),
                          icon: const Icon(Icons.call),
                          label: Text(s.t('b_callTeam')),
                        ),
                      if (_whatsapp != null)
                        OutlinedButton.icon(
                          onPressed: () => launchUrl(
                            Uri.parse(_whatsapp!),
                            mode: LaunchMode.externalApplication,
                          ),
                          icon: const Icon(Icons.chat_outlined),
                          label: const Text('WhatsApp'),
                        ),
                    ],
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 16),
          if (_loading)
            const Center(child: CircularProgressIndicator())
          else if (_code != null)
            _Follow(code: _code!, token: _token!)
          else if (!enabled)
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Text(s.t('b_closed')),
              ),
            )
          else
            _form(context),
        ],
      ),
    );
  }

  Widget _form(BuildContext context) {
    final s = S.of(context);
    final theme = Theme.of(context);
    final kinds = [
      ('essaim', Icons.hive_outlined, s.t('b_swarm')),
      ('attaque', Icons.warning_amber_rounded, s.t('b_attack')),
      ('batiment', Icons.home_work_outlined, s.t('b_building')),
      ('autre', Icons.more_horiz, s.t('b_other')),
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(s.t('b_report'), style: theme.textTheme.titleLarge),
        const SizedBox(height: 12),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final (k, icon, label) in kinds)
              ChoiceChip(
                avatar: Icon(icon, size: 18),
                label: Text(label),
                selected: _kind == k,
                onSelected: (_) => setState(() => _kind = k),
              ),
          ],
        ),
        const SizedBox(height: 8),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          value: _danger,
          activeThumbColor: _red,
          title: Text(s.t('b_danger')),
          subtitle: Text(s.t('b_dangerHint')),
          onChanged: (v) => setState(() => _danger = v),
        ),
        const SizedBox(height: 4),
        Text(s.t('b_placeKind'), style: theme.textTheme.titleSmall),
        const SizedBox(height: 6),
        SegmentedButton<String>(
          segments: [
            ButtonSegment(value: 'public', label: Text(s.t('b_public'))),
            ButtonSegment(value: 'private', label: Text(s.t('b_private'))),
            ButtonSegment(value: 'unknown', label: Text(s.t('b_unknown'))),
          ],
          selected: {_place},
          onSelectionChanged: (v) => setState(() => _place = v.first),
        ),
        const SizedBox(height: 16),
        OutlinedButton.icon(
          onPressed: _locating ? null : _locate,
          icon: _locating
              ? const SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : Icon(_pos == null ? Icons.my_location : Icons.check_circle),
          label: Text(_pos == null ? s.t('b_locate') : s.t('b_located')),
        ),
        const SizedBox(height: 12),
        TextField(
          controller: _city,
          decoration: InputDecoration(labelText: s.t('b_city')),
        ),
        const SizedBox(height: 8),
        TextField(
          controller: _district,
          decoration: InputDecoration(labelText: s.t('b_district')),
        ),
        const SizedBox(height: 8),
        TextField(
          controller: _address,
          decoration: InputDecoration(labelText: s.t('b_address')),
        ),
        const SizedBox(height: 8),
        TextField(
          controller: _description,
          maxLines: 3,
          decoration: InputDecoration(labelText: s.t('b_description')),
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            OutlinedButton.icon(
              key: const Key('bee-media'),
              onPressed: _uploading || _sending || _media.length >= 6 ? null : _addMedia,
              icon: _uploading
                  ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
                  : const Icon(Icons.add_a_photo_outlined),
              label: Text(s.t('b_addMedia')),
            ),
            if (_media.isNotEmpty) Text(s.t('b_mediaCount', {'n': '${_media.length}'})),
          ],
        ),
        const SizedBox(height: 8),
        TextField(
          controller: _name,
          decoration: InputDecoration(labelText: s.t('b_name')),
        ),
        const SizedBox(height: 8),
        TextField(
          controller: _phone,
          keyboardType: TextInputType.phone,
          decoration: InputDecoration(labelText: s.t('phone')),
          onChanged: (_) => setState(() {}),
        ),
        const SizedBox(height: 16),
        if (_error != null)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Text(
              _error!,
              style: TextStyle(color: theme.colorScheme.error),
            ),
          ),
        FilledButton.icon(
          key: const Key('bee-send'),
          style: FilledButton.styleFrom(
            backgroundColor: _red,
            foregroundColor: Colors.white,
            minimumSize: const Size.fromHeight(52),
          ),
          onPressed:
              _sending || _phone.text.replaceAll(RegExp(r'\D'), '').length < 8
              ? null
              : _send,
          icon: _sending
              ? const SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: Colors.white,
                  ),
                )
              : const Icon(Icons.send),
          label: Text(s.t('b_send')),
        ),
      ],
    );
  }
}

/// Suivi du signalement : état, confirmation du numéro, conditions et paiement (lieu privé).
class _Follow extends StatefulWidget {
  const _Follow({required this.code, required this.token});
  final String code;
  final String token;
  @override
  State<_Follow> createState() => _FollowState();
}

class _FollowState extends State<_Follow> {
  Map<String, dynamic>? _data;
  Timer? _timer;
  final _pin = TextEditingController();
  final _payPhone = TextEditingController(text: '+229');
  String? _msg;
  bool _busy = false;
  String? _deposit;

  Map<String, dynamic> get _id => {'code': widget.code, 'token': widget.token};

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _timer ??= Timer.periodic(const Duration(seconds: 15), (_) {
          if (appInForeground()) _refresh();
        });
    if (_data == null) _refresh();
  }

  Future<void> _refresh() async {
    try {
      final d = await AppScope.of(context).api.bee('suivi', _id);
      if (mounted) setState(() => _data = d);
    } catch (_) {}
  }

  Future<void> _act(Future<void> Function() f) async {
    final messages = AppScope.of(context).messages;
    final s = S.of(context);
    setState(() {
      _busy = true;
      _msg = null;
    });
    try {
      await f();
      await _refresh();
    } catch (e) {
      if (mounted) {
        setState(
          () => _msg = e is ApiError && e.message != null
              ? messages.tr(e.message!)
              : s.t('offline'),
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _pay() => _act(() async {
    final api = AppScope.of(context).api;
    final r = await api.bee('paiement', {
      ..._id,
      'phone': _payPhone.text.replaceAll(RegExp(r'[^\d+]'), ''),
    });
    _deposit = '${r['deposit_id']}';
    // Interrogation toutes les 5 s pendant 3 min au plus (règle de l'API).
    for (var i = 0; i < 36 && mounted; i++) {
      await Future<void>.delayed(const Duration(seconds: 5));
      final st = await api.bee('paiement-statut', {
        ..._id,
        'deposit_id': _deposit,
      });
      if (st['state'] != 'pending') break;
    }
  });

  @override
  void dispose() {
    _timer?.cancel();
    _pin.dispose();
    _payPhone.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final theme = Theme.of(context);
    final d = _data;
    final status = '${d?['status'] ?? 'recu'}';
    final phone = (d?['phone'] as Map?) ?? const {};
    final needCode = phone['needed'] == true && phone['verified'] != true;
    final price = d?['price_xof'];
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Icon(Icons.check_circle, color: Colors.green),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    s.t('b_sent', {'code': widget.code}),
                    style: theme.textTheme.titleMedium,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Text('${s.t('b_status')} : ${_label(s, status)}'),
            for (final st in (d?['steps'] as List? ?? const []))
              if (st is Map)
                Text(
                  '• ${_label(s, '${st['kind']}')}  ${dateTime(context, DateTime.tryParse('${st['at']}'))}',
                  style: theme.textTheme.bodySmall,
                ),
            if (needCode) ...[
              const Divider(height: 24),
              Text(s.t('b_codeNeeded')),
              const SizedBox(height: 8),
              TextField(
                controller: _pin,
                keyboardType: TextInputType.number,
                maxLength: 6,
                decoration: InputDecoration(labelText: s.t('code')),
              ),
              Wrap(
                spacing: 8,
                children: [
                  FilledButton(
                    onPressed: _busy
                        ? null
                        : () => _act(
                            () => AppScope.of(context).api.bee(
                              'verifier-telephone',
                              {..._id, 'pin': _pin.text.trim()},
                            ),
                          ),
                    child: Text(s.t('confirm')),
                  ),
                  TextButton(
                    onPressed: _busy
                        ? null
                        : () => _act(
                            () => AppScope.of(
                              context,
                            ).api.bee('code-telephone', _id),
                          ),
                    child: Text(s.t('b_resend')),
                  ),
                ],
              ),
            ],
            if (status == 'conditions') ...[
              const Divider(height: 24),
              Text('${d?['terms'] ?? ''}'),
              if (price != null)
                Text(
                  '${s.t('b_price')} : ${fcfa(context, (price as num).round())}',
                ),
              const SizedBox(height: 8),
              FilledButton(
                onPressed: _busy
                    ? null
                    : () => _act(
                        () => AppScope.of(context).api.bee('conditions', _id),
                      ),
                child: Text(s.t('b_accept')),
              ),
            ],
            if (status == 'paiement') ...[
              const Divider(height: 24),
              Text(s.t('b_payIntro')),
              const SizedBox(height: 8),
              TextField(
                controller: _payPhone,
                keyboardType: TextInputType.phone,
                decoration: InputDecoration(labelText: s.t('b_payPhone')),
              ),
              const SizedBox(height: 8),
              FilledButton(
                onPressed: _busy ? null : _pay,
                child: Text(s.t('b_pay')),
              ),
            ],
            if (_busy) const LinearProgressIndicator(),
            if (_msg != null)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Text(
                  _msg!,
                  style: TextStyle(color: theme.colorScheme.error),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
