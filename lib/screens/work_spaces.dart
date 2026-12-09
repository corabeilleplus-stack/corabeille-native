// Espaces producteur et technicien terrain : l'accueil de chacun dans l'application, avec ses
// vrais chiffres (mêmes fonctions du serveur que /producteur et /terrain du site, par le pont).
// Les écrans de travail détaillés arrivent profil par profil ; en attendant, « Ouvrir mon espace
// complet » mène à la page du site dans le navigateur.
import 'notifications_screen.dart' show NotificationBell;
import 'dart:async';
import 'dart:io' show Platform;

import 'package:material_ui/material_ui.dart';

import '../api.dart';
import '../core/tracking.dart';
import '../models.dart';
import '../strings.dart';
import '../theme.dart';
import '../ui/common.dart';
import '../ui/my_space.dart' show firstName;
import 'call_screen.dart';
import 'staff_space.dart' show openOnSite;

Map<String, dynamic> _map(dynamic v) =>
    v is Map ? Map<String, dynamic>.from(v) : <String, dynamic>{};
List<Map<String, dynamic>> _list(dynamic v) => [
  for (final x in (v as List? ?? const [])) _map(x),
];

/// Accueil générique : salut, rôle, chiffres, liste, lien vers l'espace complet du site.
class _SpaceHome extends StatefulWidget {
  const _SpaceHome({
    required this.titleKey,
    required this.fnName,
    required this.sitePath,
    required this.build,
    this.actions = const [],
  });
  final List<Widget> actions;
  final String titleKey;
  final String fnName;
  final String sitePath;
  final List<Widget> Function(BuildContext, Map<String, dynamic>) build;

  @override
  State<_SpaceHome> createState() => _SpaceHomeState();
}

class _SpaceHomeState extends State<_SpaceHome> {
  Future<(Me, Map<String, dynamic>)>? _load;

  Future<(Me, Map<String, dynamic>)> _fetch(Api api) async {
    final r = await Future.wait([api.me(), api.fn(widget.fnName)]);
    return (r[0] as Me, _map(r[1]));
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _load ??= _fetch(AppScope.of(context).api);
  }

  void _reload() => setState(() => _load = _fetch(AppScope.of(context).api));

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final t = Theme.of(context).textTheme;
    return Scaffold(
      appBar: AppBar(
        title: Text(s.t(widget.titleKey)),
        actions: [const NotificationBell(), ...widget.actions],
      ),
      body: FutureBuilder<(Me, Map<String, dynamic>)>(
        future: _load,
        builder: (context, snap) {
          if (snap.hasError) {
            return ListView(
              children: [ErrorState(snap.error!, onRetry: _reload)],
            );
          }
          final d = snap.data;
          if (d == null) {
            return const Center(child: CircularProgressIndicator());
          }
          final (me, data) = d;
          final name = firstName(me.fullName);
          return RefreshIndicator(
            onRefresh: () async => _reload(),
            child: ListView(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 32),
              children: [
                Text(
                  name.isEmpty ? s.t('hello') : s.t('helloName', {'name': name}),
                  style: t.headlineSmall,
                ),
                const SizedBox(height: 4),
                Text(
                  s.t('role_${me.role}'),
                  style: t.titleSmall?.copyWith(color: goldText(context)),
                ),
                const SizedBox(height: 20),
                ...widget.build(context, data),
                const SizedBox(height: 24),
                FilledButton.icon(
                  key: const Key('open-full-space'),
                  icon: const Icon(Icons.open_in_new),
                  label: Text(s.t('openFullSpace')),
                  onPressed: () => openOnSite(widget.sitePath),
                ),
                const SizedBox(height: 8),
                Text(s.t('spaceNativeSoon'), style: t.bodySmall),
              ],
            ),
          );
        },
      ),
    );
  }
}

class _Figure extends StatelessWidget {
  const _Figure(this.label, this.value, {super.key});
  final String label;
  final int value;
  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return ConstrainedBox(
      constraints: const BoxConstraints(minWidth: 140, maxWidth: 220),
      child: Card(
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('$value', style: t.titleLarge),
              const SizedBox(height: 4),
              Text(label, style: t.bodySmall),
            ],
          ),
        ),
      ),
    );
  }
}

/// Producteur partenaire (comme /producteur du site).
class ProducerSpace extends StatelessWidget {
  const ProducerSpace({super.key});
  @override
  Widget build(BuildContext context) => _SpaceHome(
    titleKey: 'space_producteur',
    fnName: 'producerHome',
    sitePath: '/producteur',
    build: (context, d) {
      final s = S.of(context);
      final products = _list(d['products']);
      final pickups = _list(d['pickups']);
      final statements = _list(d['statements']);
      final enabled = _map(d['settings'])['enabled'] == true;
      return [
        if (!enabled)
          Card(
            child: ListTile(
              leading: const Icon(Icons.info_outline),
              title: Text(s.t('producerClosed')),
            ),
          ),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            _Figure(
              s.t('producerProducts'),
              products.where((p) => p['status'] == 'approved').length,
              key: const Key('fig-products'),
            ),
            _Figure(
              s.t('producerPending'),
              products.where((p) => p['status'] == 'proposed' || p['status'] == 'changes_requested').length,
              key: const Key('fig-pending'),
            ),
            _Figure(
              s.t('producerPickups'),
              pickups.where((p) => p['status'] == 'to_prepare').length,
              key: const Key('fig-pickups'),
            ),
            _Figure(
              s.t('producerStatements'),
              statements.where((x) => x['status'] == 'issued').length,
              key: const Key('fig-statements'),
            ),
          ],
        ),
      ];
    },
  );
}

/// Technicien terrain (comme /terrain du site).
class FieldSpace extends StatelessWidget {
  const FieldSpace({super.key});
  @override
  Widget build(BuildContext context) => _SpaceHome(
    titleKey: 'space_terrain',
    fnName: 'fieldHome',
    actions: const [TeamCallButton(callContext: 'field')],
    sitePath: '/terrain',
    build: (context, d) {
      final s = S.of(context);
      if (d['is_agent'] != true) {
        return [Text(s.t('fieldNotAgent'), key: const Key('field-not-agent'))];
      }
      final missions = _list(
        d['missions'],
      ).where((m) => m['status'] == 'planned' || m['status'] == 'in_progress').toList();
      final alerts = _list(d['alerts']).where((a) => a['resolved_at'] == null).length;
      return [
        FieldTrackingCard(key: const Key('field-tracking'), home: d),
        const SizedBox(height: 16),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            _Figure(s.t('fieldMissions'), missions.length, key: const Key('fig-missions')),
            _Figure(s.t('fieldAlerts'), alerts, key: const Key('fig-alerts')),
          ],
        ),
        if (missions.isNotEmpty) ...[
          const SizedBox(height: 16),
          Card(
            child: Column(
              children: [
                for (final m in missions)
                  ListTile(
                    key: Key('mission-${m['id']}'),
                    leading: Icon(
                      m['status'] == 'in_progress' ? Icons.play_circle : Icons.event,
                    ),
                    title: Text('${m['title'] ?? ''}'),
                    subtitle: m['site_label'] == null
                        ? null
                        : Text('${m['site_label']}'),
                  ),
              ],
            ),
          ),
        ],
      ];
    },
  );
}

/// Partage de position du technicien terrain (comme /terrain du site) : seulement avec le cadre
/// accepté, pendant une mission ou les heures de travail ; continue application fermée
/// (notification permanente) ; sans réseau, le trajet de mission est gardé puis envoyé.
class FieldTrackingCard extends StatefulWidget {
  const FieldTrackingCard({super.key, required this.home});
  final Map<String, dynamic> home;
  @override
  State<FieldTrackingCard> createState() => _FieldTrackingCardState();
}

class _FieldTrackingCardState extends State<FieldTrackingCard> {
  FieldTracker? _tracker;
  bool _stoppedByMe = false;

  bool get _phone {
    try {
      return Platform.isAndroid || Platform.isIOS;
    } catch (_) {
      return false;
    }
  }

  bool get _consented => widget.home['consented'] == true;
  bool get _mission =>
      _list(widget.home['missions']).any((m) => m['status'] == 'in_progress');
  bool get _inFrame => _mission || widget.home['in_work_hours'] == true;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _tracker ??= FieldTracker(AppScope.of(context).api);
    _tracker!.mission = _mission;
    if (_consented && _inFrame && !_stoppedByMe) _start();
  }

  @override
  void didUpdateWidget(FieldTrackingCard old) {
    super.didUpdateWidget(old);
    _tracker?.mission = _mission;
  }

  void _start() {
    if (!_phone || _tracker!.running) return;
    final s = S.of(context);
    _tracker!.start(title: s.t('fieldTrackTitle'), text: s.t('fieldTrackText'));
  }

  @override
  void dispose() {
    // Le suivi continue tant que l'application tourne (notification permanente) ; il s'arrête
    // quand on quitte l'espace terrain ou que le serveur répond « hors cadre ».
    unawaited(_tracker?.stop());
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    if (!_consented) {
      return Card(
        child: ListTile(
          leading: const Icon(Icons.location_off_outlined),
          title: Text(s.t('fieldTrackConsent')),
          trailing: const Icon(Icons.open_in_new),
          onTap: () => openOnSite('/terrain'),
        ),
      );
    }
    if (!_inFrame) {
      return Card(
        child: ListTile(
          leading: const Icon(Icons.location_off_outlined),
          title: Text(s.t('fieldTrackOff')),
        ),
      );
    }
    final running = _tracker?.running == true;
    return Card(
      child: SwitchListTile(
        key: const Key('field-track-switch'),
        secondary: Icon(running ? Icons.my_location : Icons.location_searching),
        title: Text(running ? s.t('fieldTrackOn') : s.t('fieldTrackPaused')),
        subtitle: Text(_mission ? s.t('fieldTrackMission') : s.t('fieldTrackHours')),
        value: running,
        onChanged: !_phone
            ? null
            : (v) async {
                if (v) {
                  _stoppedByMe = false;
                  _start();
                } else {
                  _stoppedByMe = true;
                  await _tracker?.stop();
                }
                if (mounted) setState(() {});
              },
      ),
    );
  }
}
