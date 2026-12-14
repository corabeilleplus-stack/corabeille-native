// Contrôle des entrées aux événements dans l'application (propriétaire, 09/12/2026 : espace
// équipe natif). Mêmes fonctions et mêmes règles que le contrôle d'entrée du site :
// entryEvents, entryBoard (billets valides, entrés, à l'intérieur), entryScan (billet en entrée
// ou en sortie, badge vérifié ; paiement, horaires et événement contrôlés par la base, raison du
// refus renvoyée par le serveur). Équipe des événements (administration, responsables académique,
// commercial et marketing) ; le serveur refait le contrôle à chaque scan.
import 'dart:async';

import 'package:flutter/services.dart' show HapticFeedback;
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mobile_scanner/mobile_scanner.dart';

import '../core/capabilities.dart';
import '../ui/scan_panel.dart';
import 'event_admin.dart' show DoorPaySheet;
import '../strings.dart';
import '../theme.dart';
import '../ui/common.dart';
import '../core/json.dart';
import '../ui/dashboard.dart';

const kEntryRoles = {'admin', 'academic_manager', 'commercial_manager', 'marketing_manager'};


class EntryEventsScreen extends StatefulWidget {
  const EntryEventsScreen({super.key});
  @override
  State<EntryEventsScreen> createState() => _EntryEventsScreenState();
}

class _EntryEventsScreenState extends State<EntryEventsScreen> {
  List<Map<String, dynamic>>? _items;
  Object? _error;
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
      final d = await AppScope.of(context).api.fn('entryEvents');
      if (mounted) setState(() => _items = jsonList(d));
    } catch (e) {
      if (mounted) setState(() => _error = e);
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final items = _items;
    return Scaffold(
      appBar: AppBar(title: Text(s.t('ent_title'))),
      body: _error != null
          ? Center(child: ErrorState(_error!, onRetry: _load))
          : items == null
          ? const Center(child: CircularProgressIndicator())
          : RefreshIndicator(
              onRefresh: _load,
              child: items.isEmpty
                  ? ListView(children: [EmptyState(s.t('ent_empty'), icon: Icons.event_busy)])
                  : ListView(
                      padding: const EdgeInsets.all(12),
                      children: [
                        AdaptiveListGroup(children: [for (final e in items)
                          ListTile(
                              key: Key('ent-${e['id']}'),
                              leading: const Icon(Icons.confirmation_number, color: Brand.gold),
                              title: Text('${e['titre'] ?? ''}'),
                              subtitle: Text([
                                dateTime(context, DateTime.tryParse('${e['date_debut'] ?? ''}')),
                                if ('${e['lieu'] ?? ''}'.isNotEmpty) '${e['lieu']}',
                              ].join(' · ')),
                              trailing: const Icon(Icons.qr_code_scanner),
                              onTap: () => context.push(
                                '/equipe/entrees/${Uri.encodeComponent('${e['id']}')}',
                                extra: '${e['titre'] ?? ''}',
                              ),
                            )]),
                      ],
                    ),
            ),
    );
  }
}

class EntryControlScreen extends StatefulWidget {
  const EntryControlScreen({super.key, required this.eventId, this.title, this.camera = true});
  final String eventId;
  final String? title;

  /// Faux dans les essais (pas de caméra).
  final bool camera;
  @override
  State<EntryControlScreen> createState() => _EntryControlScreenState();
}

class _EntryControlScreenState extends State<EntryControlScreen> {
  Map<String, dynamic>? _board;
  Map<String, dynamic>? _last;
  String _direction = 'in';
  bool _busy = false;
  bool _started = false;
  MobileScannerController? _cam;
  final _manual = TextEditingController();
  final _focus = FocusNode();
  late DeviceCaps _caps;
  String? _lastCode;
  DateTime _lastAt = DateTime.fromMillisecondsSinceEpoch(0);

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_started) {
      _started = true;
      _caps = DeviceCaps.of(context);
      if (widget.camera && _caps.cameraScan) _startCamera();
      unawaited(_loadBoard());
    }
  }

  @override
  void dispose() {
    unawaited(_cam?.dispose());
    _manual.dispose();
    _focus.dispose();
    super.dispose();
  }

  Future<void> _loadBoard() async {
    try {
      final d = jsonMap(await AppScope.of(context).api.fn('entryBoard', {'event_id': widget.eventId}));
      if (mounted) setState(() => _board = d);
    } catch (_) {}
  }

  void _startCamera() {
    _cam ??= MobileScannerController(
      detectionSpeed: DetectionSpeed.noDuplicates,
      formats: const [BarcodeFormat.qrCode],
    );
  }

  Future<void> _scan(String raw) async {
    final code = raw.trim();
    if (code.length < 6 || _busy) return;
    // Même billet relu dans les 3 secondes : ignoré (la caméra le voit plusieurs fois).
    if (code == _lastCode && DateTime.now().difference(_lastAt) < const Duration(seconds: 3)) return;
    _lastCode = code;
    _lastAt = DateTime.now();
    setState(() => _busy = true);
    try {
      final r = jsonMap(await AppScope.of(context).api.fn('entryScan', {
        'event_id': widget.eventId,
        'scanned': code,
        'direction': _direction,
      }));
      unawaited(r['ok'] == true ? HapticFeedback.mediumImpact() : HapticFeedback.heavyImpact());
      if (!mounted) return;
      setState(() => _last = r);
      _manual.clear();
      unawaited(_loadBoard());
    } catch (e) {
      if (mounted) setState(() => _last = {'ok': false, 'message': errorText(context, e)});
    } finally {
      if (mounted) setState(() => _busy = false);  // Douchette : le champ se vide et garde la main pour le billet suivant.
      if (mounted && !_caps.cameraScan) {
        _manual.clear();
        _focus.requestFocus();
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final b = _board;
    final cam = _cam;
    final last = _last;
    final ok = last?['ok'] == true;
    return Scaffold(
      appBar: AppBar(title: Text(widget.title?.isNotEmpty == true ? widget.title! : s.t('ent_title'))),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 8, 12, 4),
            child: SegmentedButton<String>(
              segments: [
                ButtonSegment(value: 'in', label: Text(s.t('ent_in')), icon: const Icon(Icons.login)),
                ButtonSegment(value: 'out', label: Text(s.t('ent_out')), icon: const Icon(Icons.logout)),
              ],
              selected: {_direction},
              onSelectionChanged: (v) => setState(() => _direction = v.first),
            ),
          ),
          if (b != null)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12),
              child: Row(
                children: [
                  _Stat(s.t('ent_valid'), asInt(b['valid'])),
                  _Stat(s.t('ent_entered'), asInt(b['entered'])),
                  _Stat(s.t('ent_inside'), asInt(b['inside']), key: const Key('ent-inside')),
                ],
              ),
            ),
          Expanded(
            child: cam == null
                ? (_caps.cameraScan
                    ? const ColoredBox(color: Colors.black)
                    : DeskScanPanel(
                        caps: _caps,
                        onExternalCamera: widget.camera ? () => setState(_startCamera) : null,
                        onCode: (c) => unawaited(_scan(c)),
                      ))
                : MobileScanner(
                    controller: cam,
                    onDetect: (c) {
                      for (final x in c.barcodes) {
                        final v = x.rawValue;
                        if (v != null && v.isNotEmpty) {
                          unawaited(_scan(v));
                          return;
                        }
                      }
                    },
                  ),
          ),
          if (last != null)
            Material(
              key: const Key('ent-result'),
              color: ok ? const Color(0xFF2E7D32) : const Color(0xFFC62828),
              child: ListTile(
                leading: Icon(ok ? Icons.check_circle : Icons.block, color: Colors.white, size: 36),
                title: Text(
                  ok
                      ? '${last['full_name'] ?? s.t('ent_ok')}'
                      : '${last['message'] ?? s.t('ent_refused')}',
                  style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700),
                ),
                trailing: !ok && last['reason'] == 'payment_due' && '${last['code'] ?? ''}'.isNotEmpty
                    ? FilledButton.tonal(
                        key: const Key('ent-doorpay'),
                        onPressed: () async {
                          final r = await showModalBottomSheet<Map<String, dynamic>>(
                            context: context,
                            isScrollControlled: true,
                            builder: (_) => DoorPaySheet(
                              eventId: widget.eventId,
                              code: '${last['code']}',
                              due: asIntOrNull(last['due_xof']),
                            ),
                          );
                          if (r != null && mounted) setState(() => _last = {...r, 'ok': true});
                        },
                        child: Text(s.t('ea_p_short')),
                      )
                    : null,
                subtitle: Text(
                  [
                    if (!ok && last['reason'] == 'payment_due' && last['due_xof'] != null)
                      s.t('ea_p_due', {'x': '${last['due_xof']} F CFA'}),
                    if (ok && last['badge'] == true) s.t('ent_badgeOk'),
                    if (ok && last['badge'] != true) _direction == 'in' ? s.t('ent_welcome') : s.t('ent_bye'),
                    if ('${last['seat'] ?? ''}'.isNotEmpty) s.t('ent_seat', {'seat': '${last['seat']}'}),
                    if (!ok && '${last['full_name'] ?? ''}'.isNotEmpty) '${last['full_name']}',
                  ].join(' · '),
                  style: const TextStyle(color: Colors.white),
                ),
              ),
            ),
          SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(12, 6, 12, 8),
              child: Row(
                children: [
                  Expanded(
                    child: TextField(
                      key: const Key('ent-manual'),
                      controller: _manual,
                      focusNode: _focus,
                      autofocus: !_caps.cameraScan,
                      textCapitalization: TextCapitalization.characters,
                      decoration: InputDecoration(hintText: s.t('ent_manual')),
                      onSubmitted: _scan,
                    ),
                  ),
                  IconButton(
                    key: const Key('ent-go'),
                    onPressed: _busy ? null : () => _scan(_manual.text),
                    icon: const Icon(Icons.send),
                    tooltip: s.t('scanGo'),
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

class _Stat extends StatelessWidget {
  const _Stat(this.label, this.value, {super.key});
  final String label;
  final int value;
  @override
  Widget build(BuildContext context) => Expanded(
    child: Card(
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: Column(
          children: [
            Text('$value', style: Theme.of(context).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w700)),
            Text(label, style: Theme.of(context).textTheme.bodySmall),
          ],
        ),
      ),
    ),
  );
}
