// Vérification d'authenticité d'un article CORABEILLE (code CB-XXXXX-XXXXX-K) : même contrôle
// que la page /v du site (verifyUnit, base lot3_public_verify, limité à 60 par heure).
import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../core/scan_target.dart' show formatSerial;
import '../strings.dart';
import '../theme.dart';
import '../ui/common.dart';

Map<String, dynamic> _map(dynamic v) =>
    v is Map ? Map<String, dynamic>.from(v) : <String, dynamic>{};

class VerifyScreen extends StatefulWidget {
  const VerifyScreen({super.key, required this.code});
  final String code;
  @override
  State<VerifyScreen> createState() => _VerifyScreenState();
}

class _VerifyScreenState extends State<VerifyScreen> {
  Map<String, dynamic>? _r;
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
    setState(() => _error = null);
    try {
      final r = _map(await AppScope.of(context).api.fn('verifyUnit', {'code': widget.code}));
      if (mounted) setState(() => _r = r);
    } catch (e) {
      if (mounted) setState(() => _error = e);
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    return Scaffold(
      appBar: AppBar(title: Text(s.t('verifyTitle'))),
      body: _body(context),
    );
  }

  Widget _body(BuildContext context) {
    final s = S.of(context);
    if (_error != null) return Center(child: ErrorState(_error!, onRetry: _load));
    final r = _r;
    if (r == null) return const Center(child: CircularProgressIndicator());
    final t = Theme.of(context).textTheme;
    final lot = _map(r['lot']);
    final product = _map(r['product']);
    final recalled = lot['recalled'] == true;
    final voided = r['status'] == 'void';
    if (r['valid'] != true && !voided) {
      return ListView(
        padding: const EdgeInsets.all(24),
        children: [
          EmptyState(
            r['reason'] == 'malformed' ? s.t('verifyMalformed') : s.t('verifyUnknown'),
            icon: Icons.gpp_bad_outlined,
          ),
          Center(child: Text(formatSerial(widget.code), style: t.titleMedium)),
        ],
      );
    }
    final bad = recalled || voided;
    String? date(String k) {
      final d = DateTime.tryParse('${lot[k] ?? ''}');
      return d == null ? null : dateTime(context, d, time: false);
    }

    final rows = <(String, String?)>[
      (s.t('verifyProduct'), [product['name'], lot['unit_label']].where((x) => x != null && '$x'.isNotEmpty).join(' · ')),
      (s.t('verifyLot'), lot['code']?.toString()),
      (s.t('verifyOrigin'), [lot['apiary'], lot['region']].where((x) => x != null && '$x'.isNotEmpty).join(' · ')),
      (s.t('verifyHarvest'), date('harvest_date')),
      (s.t('verifyPackaged'), date('packaged_date')),
      (s.t('verifyBestBefore'), date('best_before')),
    ];
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Card(
          color: bad ? const Color(0xFFFDECEA) : const Color(0xFFEAF6EC),
          child: ListTile(
            leading: Icon(
              bad ? Icons.warning_amber_rounded : Icons.verified,
              color: bad ? const Color(0xFFC62828) : const Color(0xFF2E7D32),
              size: 36,
            ),
            title: Text(
              voided ? s.t('verifyVoid') : recalled ? s.t('verifyRecalled') : s.t('verifyAuthentic'),
              style: const TextStyle(color: Colors.black87, fontWeight: FontWeight.w700),
            ),
            subtitle: Text(
              recalled && '${lot['recall_reason'] ?? ''}'.isNotEmpty
                  ? '${lot['recall_reason']}'
                  : formatSerial('${r['serial'] ?? widget.code}'),
              style: const TextStyle(color: Colors.black87),
            ),
          ),
        ),
        const SizedBox(height: 12),
        for (final (label, value) in rows)
          if (value != null && value.isNotEmpty)
            ListTile(
              dense: true,
              title: Text(label, style: t.bodySmall?.copyWith(color: goldText(context))),
              subtitle: Text(value, style: t.bodyLarge),
            ),
        if ('${lot['public_note'] ?? ''}'.isNotEmpty)
          Padding(
            padding: const EdgeInsets.all(16),
            child: Text('${lot['public_note']}'),
          ),
        if ((r['verification_count'] is num) && (r['verification_count'] as num) > 20 && !recalled)
          Padding(
            padding: const EdgeInsets.all(16),
            child: Text(
              s.t('verifyManyChecks', {'n': '${r['verification_count']}'}),
              style: t.bodySmall,
            ),
          ),
      ],
    );
  }
}
