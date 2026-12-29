// Connexion de l'équipe dans l'application (propriétaire, 08/12/2026). Les comptes de gestion
// n'ont ni e-mail ni mot de passe : clé d'accès (empreinte) + code à 6 chiffres, dans le
// navigateur. L'application demande donc une liaison d'appareil (comme « Connecter un appareil »
// de la gestion) : elle ouvre la page de gestion dans le navigateur du téléphone, la personne
// valide avec son empreinte (et se connecte d'abord si besoin), puis l'application reçoit sa
// session du serveur. Mêmes fonctions et mêmes règles que le site (gestionLinkCreate,
// gestionLinkPoll) : demande valable 2 minutes, session remise une seule fois.
import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../api.dart';
import '../strings.dart';
import '../theme.dart';
import '../ui/common.dart';

/// Ouvre la connexion de l'équipe ; true si la session est ouverte.
Future<bool> showTeamLogin(BuildContext context) async {
  final done = await showModalBottomSheet<bool>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (_) => const TeamLoginSheet(),
  );
  return done == true;
}

/// Adresse de la page de gestion pour cette demande (app=1 : bouton de retour dans l'application).
Uri teamLinkUrl(String code) => Uri.parse(
  '$kServer/gestion/lier',
).replace(queryParameters: {'c': code, 'app': '1'});

class TeamLoginSheet extends StatefulWidget {
  const TeamLoginSheet({super.key, this.pollEvery = const Duration(seconds: 2), this.openUrl});
  final Duration pollEvery;

  /// Ouverture du navigateur (remplacée dans les essais).
  final Future<bool> Function(Uri)? openUrl;

  @override
  State<TeamLoginSheet> createState() => _TeamLoginSheetState();
}

class _TeamLoginSheetState extends State<TeamLoginSheet>
    with WidgetsBindingObserver {
  // demarrage | attente | refuse | expire | erreur
  String _state = 'demarrage';
  String? _linkId;
  String? _poll;
  String? _code;
  Timer? _timer;
  bool _polling = false;
  Object? _error;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_state == 'demarrage' && _linkId == null && _error == null) {
      unawaited(_start());
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _timer?.cancel();
    super.dispose();
  }

  // Retour du navigateur : on vérifie tout de suite, sans attendre le prochain tour.
  @override
  void didChangeAppLifecycleState(AppLifecycleState s) {
    if (s == AppLifecycleState.resumed && _state == 'attente') {
      unawaited(_check());
    }
  }

  Future<void> _start() async {
    final api = AppScope.of(context).api;
    setState(() {
      _state = 'demarrage';
      _error = null;
    });
    try {
      final d = await api.fn('gestionLinkCreate');
      final m = d is Map ? d : const {};
      _linkId = '${m['link_id'] ?? ''}';
      _poll = '${m['poll'] ?? ''}';
      _code = '${m['code'] ?? ''}';
      if (_linkId!.isEmpty || _poll!.isEmpty || _code!.isEmpty) {
        throw ApiError(500);
      }
      if (!mounted) return;
      setState(() => _state = 'attente');
      _timer?.cancel();
      _timer = Timer.periodic(widget.pollEvery, (_) => unawaited(_check()));
      await _openBrowser();
    } catch (e) {
      if (mounted) {
        setState(() {
          _state = 'erreur';
          _error = e;
        });
      }
    }
  }

  Future<void> _openBrowser() async {
    final url = teamLinkUrl(_code!);
    try {
      await (widget.openUrl ??
          (u) => launchUrl(u, mode: LaunchMode.externalApplication))(url);
    } catch (_) {}
  }

  Future<void> _check() async {
    if (_polling || _linkId == null || !mounted) return;
    _polling = true;
    final scope = AppScope.of(context);
    try {
      final d = await scope.api.fn('gestionLinkPoll', {
        'link_id': _linkId,
        'poll': _poll,
      });
      final m = d is Map ? d : const {};
      final status = '${m['status'] ?? ''}';
      if (status == 'approuve' && m['token_hash'] is String) {
        _timer?.cancel();
        await scope.auth.signInWithTokenHash(m['token_hash'] as String);
        if (mounted) Navigator.of(context).pop(true);
      } else if (status == 'refuse' || status == 'expire' || status == 'utilise') {
        _timer?.cancel();
        if (mounted) setState(() => _state = status == 'refuse' ? 'refuse' : 'expire');
      }
    } catch (_) {
      // Coupure passagère : on réessaie au tour suivant.
    } finally {
      _polling = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final t = Theme.of(context).textTheme;
    // Revue des écrans (29/12/2026) : la feuille défile si le texte agrandi la rend plus haute
    // que l'écran, au lieu de couper ses boutons.
    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(24, 0, 24, 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Icon(Icons.admin_panel_settings, size: 44, color: Brand.gold),
            const SizedBox(height: 8),
            Text(s.t('teamLoginTitle'), style: t.titleLarge, textAlign: TextAlign.center),
            const SizedBox(height: 12),
            if (_state == 'demarrage')
              const Center(child: CircularProgressIndicator()),
            if (_state == 'attente') ...[
              Text(s.t('teamLoginSteps'), key: const Key('team-waiting')),
              const SizedBox(height: 16),
              const LinearProgressIndicator(),
              const SizedBox(height: 16),
              FilledButton.icon(
                key: const Key('team-open'),
                icon: const Icon(Icons.open_in_browser),
                label: Text(s.t('teamLoginOpen')),
                onPressed: _openBrowser,
              ),
              TextButton(
                key: const Key('team-check'),
                onPressed: _check,
                child: Text(s.t('teamLoginDone')),
              ),
            ],
            if (_state == 'refuse')
              Text(s.t('teamLoginDenied'), key: const Key('team-denied')),
            if (_state == 'expire')
              Text(s.t('teamLoginExpired'), key: const Key('team-expired')),
            if (_state == 'erreur' && _error != null)
              Text(errorText(context, _error!), key: const Key('team-error')),
            if (_state == 'refuse' || _state == 'expire' || _state == 'erreur') ...[
              const SizedBox(height: 16),
              FilledButton(
                key: const Key('team-retry'),
                onPressed: _start,
                child: Text(s.t('retry')),
              ),
            ],
            const SizedBox(height: 8),
            Text(s.t('teamLoginNote'), style: t.bodySmall),
          ],
        ),
      ),
    );
  }
}
