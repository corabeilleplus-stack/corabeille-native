// Partage de position du technicien terrain (carte de l'espace terrain, field_space.dart).
// Les espaces producteur et terrain sont dans producer_space.dart et field_space.dart.
import 'dart:async';
import 'dart:io' show Platform;

import 'package:material_ui/material_ui.dart';

import '../core/tracking.dart';
import '../strings.dart';
import '../ui/common.dart';

Map<String, dynamic> _map(dynamic v) =>
    v is Map ? Map<String, dynamic>.from(v) : <String, dynamic>{};
List<Map<String, dynamic>> _list(dynamic v) => [
  for (final x in (v as List? ?? const [])) _map(x),
];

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
        subtitle: Text(
          _mission ? s.t('fieldTrackMission') : s.t('fieldTrackHours'),
        ),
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
