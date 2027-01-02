// Connexion d'une télévision (propriétaire, 10/12/2026) : la télévision affiche un QR et un code
// court ; la personne les confirme avec son téléphone (écran « Connecter une télévision ») ou sur
// corabeille.com/tv. La télévision reçoit un lien de connexion à usage unique et ouvre elle-même
// SA session (jamais celle du téléphone). Serveur : src/lib/tv-login.server.ts du site.
import 'dart:async';

import 'package:flutter/services.dart' show FilteringTextInputFormatter, HapticFeedback, LengthLimitingTextInputFormatter;
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../api.dart';
import '../core/tv_presence.dart';
import '../strings.dart';
import '../theme.dart';
import '../ui/common.dart';
import '../ui/qr_view.dart';
import 'staff_security_center.dart' show MyDevicesSection;

/// Sur la télévision : QR + code, en attente de la confirmation.
class TvLoginPanel extends StatefulWidget {
  const TvLoginPanel({super.key, this.onPhoneLogin, this.pollEvery});
  final VoidCallback? onPhoneLogin;

  /// Essais : rythme de relecture.
  final Duration? pollEvery;

  @override
  State<TvLoginPanel> createState() => _TvLoginPanelState();
}

class _TvLoginPanelState extends State<TvLoginPanel> {
  Map<String, dynamic>? _req;
  String? _problem;
  Timer? _timer;
  bool _started = false;
  bool _polling = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_started) {
      _started = true;
      unawaited(_start());
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  Future<void> _start() async {
    _timer?.cancel();
    final s = S.of(context);
    try {
      final r = await AppScope.of(context).api.tv('start', {'label': s.t('tvl_label')});
      if (!mounted) return;
      final every = widget.pollEvery ?? Duration(seconds: (r['interval'] as num?)?.toInt() ?? 5);
      setState(() {
        _req = r;
        _problem = null;
      });
      _timer = Timer.periodic(every, (_) => unawaited(_poll()));
    } on ApiError catch (e) {
      if (e.status == 429) {
        _fail(s.t('tvl_busy'), const Duration(minutes: 2));
      } else if (e.status == 503) {
        _fail(s.t('tvl_unavailable'));
      } else {
        _fail(s.t('tvl_error'), const Duration(seconds: 30));
      }
    } catch (_) {
      _fail(s.t('tvl_error'), const Duration(seconds: 30));
    }
  }

  /// Message clair, puis nouvel essai tout seul : la personne n'a rien à faire à la télécommande.
  void _fail(String message, [Duration? again]) {
    if (!mounted) return;
    _timer?.cancel();
    setState(() => _problem = message);
    if (again != null) _timer = Timer(again, () => unawaited(_start()));
  }

  Future<void> _poll() async {
    final r = _req;
    if (r == null || _polling) return;
    _polling = true;
    final scope = AppScope.of(context);
    try {
      final j = await scope.api.tv('poll', {'login_id': r['login_id'], 'device_secret': r['device_secret']});
      final state = '${j['state']}';
      if (state == 'approved' && j['token_hash'] is String) {
        _timer?.cancel();
        try {
          await scope.auth.signInWithTokenHash(j['token_hash'] as String);
        } catch (_) {
          // Le lien ne sert qu'une fois : un nouveau code est demandé.
          if (mounted) _fail(S.of(context).t('tvl_error'), const Duration(seconds: 5));
          return;
        }
        unawaited(TvPresence.instance.enroll(r['login_id'], r['device_secret']));
        unawaited(HapticFeedback.mediumImpact());
        if (mounted) context.go('/moi');
      } else if (state == 'guest') {
        // Sans compte : contenus publics seulement, aucune connexion remise.
        _timer?.cancel();
        unawaited(TvPresence.instance.enroll(r['login_id'], r['device_secret']));
        if (mounted) context.go('/directs');
      } else if (state == 'needs_phone') {
        _timer?.cancel();
        if (mounted) setState(() => _problem = S.of(context).t('tvl_needsPhone'));
      } else if (state == 'expired') {
        await _start();
      }
    } catch (_) {
      // réseau : on réessaie au prochain tour
    } finally {
      _polling = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final t = Theme.of(context).textTheme;
    final r = _req;
    final body = <Widget>[
      Text(s.t('tvl_title'), style: t.headlineSmall, textAlign: TextAlign.center),
      const SizedBox(height: 12),
      if (_problem != null)
        Text(_problem!, key: const Key('tvl-problem'), textAlign: TextAlign.center)
      else if (r == null)
        const Center(child: CircularProgressIndicator())
      else
        // QR à gauche, code à droite : tout tient sur l'écran d'une télévision (960 × 540 points).
        Wrap(
          alignment: WrapAlignment.center,
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: 32,
          runSpacing: 16,
          children: [
            QrView('${r['verify_url']}', size: 220),
            ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 400),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(s.t('tvl_scan'), textAlign: TextAlign.center),
                  const SizedBox(height: 12),
                  Text(s.t('tvl_orCode'), textAlign: TextAlign.center),
                  const SizedBox(height: 8),
                  FittedBox(
                    child: Text(
                      '${r['display_code']}',
                      key: const Key('tvl-code'),
                      style: t.displaySmall?.copyWith(fontWeight: FontWeight.w700, letterSpacing: 6),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      const SizedBox(height: 12),
      // Premier bouton choisi à la télécommande : l'écran reste sur le QR.
      Center(
        child: OutlinedButton.icon(
          key: const Key('tvl-new'),
          autofocus: true,
          onPressed: () => unawaited(_start()),
          icon: const Icon(Icons.refresh),
          label: Text(s.t('tvl_newCode')),
        ),
      ),
      if (widget.onPhoneLogin != null) ...[
        const SizedBox(height: 16),
        TextButton(
          key: const Key('tvl-phone'),
          onPressed: widget.onPhoneLogin,
          child: Text(s.t('tvl_usePhone')),
        ),
      ],
    ];
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: body),
      ),
    );
  }
}

/// Sur le téléphone : confirmer la connexion d'une télévision (QR scanné ou code tapé).
class TvApproveScreen extends StatefulWidget {
  const TvApproveScreen({super.key, this.code = ''});
  final String code;
  @override
  State<TvApproveScreen> createState() => _TvApproveScreenState();
}

class _TvApproveScreenState extends State<TvApproveScreen> {
  late final _code = TextEditingController(text: widget.code);
  bool _busy = false;
  bool _done = false;
  bool _refused = false;

  /// Appareil et lieu vus par le serveur, montrés avant de confirmer.
  Map<String, dynamic>? _device;

  /// Destinataire masqué du code unique envoyé à la personne ; null : pas encore demandé.
  String? _sentTo;
  bool _guestDone = false;
  final _confirmCode = TextEditingController();

  @override
  void dispose() {
    _code.dispose();
    _confirmCode.dispose();
    super.dispose();
  }

  Future<void> _check() => _call('tvLoginPreview', (r) => _device = (r as Map).cast<String, dynamic>());

  Future<void> _approve() => _call('tvLoginApprove', (_) {
        unawaited(HapticFeedback.mediumImpact());
        _done = true;
      }, {'confirm': _confirmCode.text.trim(), if (_device?['far'] == true) 'far': true});

  Future<void> _sendCode() => _call('tvLoginCode', (r) {
        _confirmCode.clear();
        _sentTo = '${(r as Map)['to'] ?? ''}';
      });

  Future<void> _guest() => _call('tvGuestApprove', (_) => _guestDone = true);

  Future<void> _refuse() => _call('tvLoginRefuse', (_) => _refused = true);

  Future<void> _call(String fn, void Function(dynamic) then, [Map<String, dynamic> more = const {}]) async {
    final s = S.of(context);
    final clean = _code.text.toUpperCase().replaceAll(RegExp(r'[\s-]'), '');
    if (clean.length != 8) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(s.t('tvl_invalid'))));
      return;
    }
    setState(() => _busy = true);
    try {
      final r = await AppScope.of(context).api.fn(fn, {'code': clean, ...more});
      if (mounted) setState(() => then(r));
    } on ApiError catch (e) {
      if (mounted) {
        final msg = s.t(switch (e.status) {
          404 => 'tvl_unknown',
          403 => 'tvl_team',
          423 => 'tvl_blocked',
          410 => 'tvl_confirmExpired',
          412 => 'tvl_notTv',
          422 => fn == 'tvLoginApprove' ? 'tvl_confirmWrong' : 'tvl_invalid',
          429 => 'tvl_tooMany',
          503 => 'tvl_unavailable',
          _ => 'tvl_error',
        });
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  /// Sans compte : la télévision ouvre seulement les contenus publics.
  List<Widget> _guestChoice(S s) => [
        const SizedBox(height: 24),
        const Divider(),
        const SizedBox(height: 8),
        Text(s.t('tvl_guestHelp')),
        const SizedBox(height: 12),
        OutlinedButton(
          key: const Key('tva-guest'),
          onPressed: _busy ? null : _guest,
          child: Text(s.t('tvl_guestButton')),
        ),
      ];

  /// Code unique reçu par la personne : dernière étape avant d'ouvrir son compte sur la télévision.
  List<Widget> _enterCode(S s, String to) => [
        Text('${s.t('tvl_codeSent')} $to', key: const Key('tva-sent'), textAlign: TextAlign.center),
        const SizedBox(height: 16),
        TextField(
          key: const Key('tva-confirm'),
          controller: _confirmCode,
          keyboardType: TextInputType.number,
          autofillHints: const [AutofillHints.oneTimeCode],
          inputFormatters: [FilteringTextInputFormatter.digitsOnly, LengthLimitingTextInputFormatter(6)],
          textAlign: TextAlign.center,
          style: const TextStyle(fontSize: 24, letterSpacing: 4),
          decoration: InputDecoration(labelText: s.t('tvl_confirmLabel')),
          onChanged: (_) => setState(() {}),
        ),
        const SizedBox(height: 16),
        FilledButton(
          key: const Key('tva-approve'),
          onPressed: _busy || _confirmCode.text.length != 6 ? null : _approve,
          child: Text(s.t('tvl_approve')),
        ),
        const SizedBox(height: 12),
        TextButton(
          key: const Key('tva-resend'),
          onPressed: _busy ? null : _sendCode,
          child: Text(s.t('tvl_resend')),
        ),
      ];

  List<Widget> _confirm(S s, Map<String, dynamic> d) {
    final t = Theme.of(context);
    final far = d['far'] == true;
    final brand = '${d['brand'] ?? ''}';
    final place = [d['city'], d['country']].where((v) => v is String && v.isNotEmpty).join(', ');
    final kind = switch ('${d['kind']}') {
      'tv' => 'tvl_kindTv',
      'app' => 'tvl_kindApp',
      'phone' => 'tvl_kindPhone',
      'computer' => 'tvl_kindComputer',
      _ => 'tvl_kindOther',
    };
    return [
      Text(s.t('tvl_checkTitle'), style: t.textTheme.titleMedium, textAlign: TextAlign.center),
      const SizedBox(height: 16),
      Text('${s.t('tvl_device')} : ${[s.t(kind), if (brand.isNotEmpty) brand].join(' ')}', key: const Key('tva-device')),
      const SizedBox(height: 4),
      Text('${s.t('tvl_place')} : ${place.isEmpty ? s.t('tvl_placeUnknown') : place}', key: const Key('tva-place')),
      if (far) ...[
        const SizedBox(height: 16),
        Text(
          s.t('tvl_far'),
          key: const Key('tva-far'),
          style: TextStyle(color: t.colorScheme.error, fontWeight: FontWeight.w600),
        ),
      ],
      const SizedBox(height: 16),
      Text(s.t('tvl_trap')),
      const SizedBox(height: 20),
      FilledButton(
        key: const Key('tva-send'),
        onPressed: _busy ? null : _sendCode,
        child: Text(s.t('tvl_sendCode')),
      ),
      const SizedBox(height: 12),
      OutlinedButton(
        key: const Key('tva-refuse'),
        onPressed: _busy ? null : _refuse,
        child: Text(s.t('tvl_no')),
      ),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final signedIn = AppScope.of(context).auth.signedIn;
    return Scaffold(
      appBar: AppBar(title: Text(s.t('tvl_connectTv'))),
      body: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          const Icon(Icons.tv, size: 56, color: Brand.gold),
          const SizedBox(height: 12),
          if (_done)
            Text(s.t('tvl_done'), key: const Key('tva-done'), textAlign: TextAlign.center)
          else if (_refused)
            Text(s.t('tvl_refused'), key: const Key('tva-refused'), textAlign: TextAlign.center)
          else if (_guestDone)
            Text(s.t('tvl_guestDone'), key: const Key('tva-guest-done'), textAlign: TextAlign.center)
          else if (_sentTo case final to? when signedIn)
            ..._enterCode(s, to)
          else if (_device case final d? when signedIn)
            ..._confirm(s, d)
          else if (!signedIn) ...[
            Text(s.t('tvl_loginFirst'), textAlign: TextAlign.center),
            const SizedBox(height: 16),
            FilledButton(
              key: const Key('tva-login'),
              onPressed: () => context.go('/moi'),
              child: Text(s.t('login')),
            ),
            if (widget.code.isNotEmpty) ..._guestChoice(s),
          ] else ...[
            Text(s.t('tvl_help'), textAlign: TextAlign.center),
            const SizedBox(height: 16),
            TextField(
              key: const Key('tva-code'),
              controller: _code,
              textCapitalization: TextCapitalization.characters,
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 24, letterSpacing: 4),
              decoration: InputDecoration(labelText: s.t('tvl_codeLabel'), hintText: 'K7Q2-M4XB'),
              onSubmitted: (_) => _check(),
            ),
            const SizedBox(height: 12),
            Text(s.t('tvl_warning'), style: Theme.of(context).textTheme.bodySmall),
            const SizedBox(height: 16),
            FilledButton.icon(
              key: const Key('tva-check'),
              onPressed: _busy ? null : _check,
              icon: const Icon(Icons.search),
              label: Text(s.t('tvl_check')),
            ),
            ..._guestChoice(s),
            const MyDevicesSection(),
            const SizedBox(height: 24),
            OutlinedButton.icon(
              onPressed: () => context.push('/tv-installer'),
              icon: const Icon(Icons.download),
              label: Text(s.t('tvl_install')),
            ),
          ],
        ],
      ),
    );
  }
}

/// Installer CORABEILLE sur une télévision, selon la marque.
class TvInstallScreen extends StatelessWidget {
  const TvInstallScreen({super.key});

  static const brands = [
    ('tvb_android', 'tvb_androidHow'),
    ('tvb_fire', 'tvb_fireHow'),
    ('tvb_samsung', 'tvb_webHow'),
    ('tvb_lg', 'tvb_webHow'),
    ('tvb_vidaa', 'tvb_webHow'),
    ('tvb_apple', 'tvb_laterHow'),
    ('tvb_roku', 'tvb_laterHow'),
  ];

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    return Scaffold(
      appBar: AppBar(title: Text(s.t('tvl_install'))),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          for (final (name, how) in brands)
            Card(
              child: ListTile(
                key: Key('tvi-$name'),
                leading: const Icon(Icons.tv, color: Brand.gold),
                title: Text(s.t(name)),
                subtitle: Text(s.t(how)),
              ),
            ),
        ],
      ),
    );
  }
}
