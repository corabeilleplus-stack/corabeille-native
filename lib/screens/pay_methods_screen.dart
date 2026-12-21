// Compte : numéros Mobile Money retenus (chaîne de paiement, 0200). Même liste que « Mes numéros »
// des Paramètres du site : masqués, effaçables ; le serveur vérifie la session.
import 'package:material_ui/material_ui.dart';

import '../strings.dart';
import '../ui/common.dart';

String _operator(String code) => switch (code) {
  'MTN_MOMO_BEN' => 'MTN MoMo',
  'MOOV_BEN' => 'Moov Money',
  _ => code,
};

class PayMethodsScreen extends StatefulWidget {
  const PayMethodsScreen({super.key});
  @override
  State<PayMethodsScreen> createState() => _PayMethodsScreenState();
}

class _PayMethodsScreenState extends State<PayMethodsScreen> {
  Future<List<Map<String, dynamic>>>? _list;

  Future<List<Map<String, dynamic>>> _load() async {
    final r = await AppScope.of(context).api.fn('payMethodsMine') as Map;
    return [for (final m in (r['methods'] as List? ?? const [])) Map<String, dynamic>.from(m as Map)];
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _list ??= _load();
  }

  Future<void> _forget(String id) async {
    final s = S.of(context);
    final messenger = ScaffoldMessenger.of(context);
    try {
      await AppScope.of(context).api.fn('payMethodForget', {'id': id});
      messenger.showSnackBar(SnackBar(content: Text(s.t('pay_forgotten'))));
      setState(() {
        _list = _load();
      });
    } catch (e) {
      if (mounted) messenger.showSnackBar(SnackBar(content: Text(errorText(context, e))));
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    return Scaffold(
      appBar: AppBar(title: Text(s.t('pay_mine'))),
      body: FutureBuilder<List<Map<String, dynamic>>>(
        future: _list,
        builder: (context, snap) {
          if (snap.hasError) {
            return ErrorState(snap.error!, onRetry: () => setState(() {
        _list = _load();
      }));
          }
          if (!snap.hasData) return const Center(child: CircularProgressIndicator());
          final list = snap.data!;
          return ListView(
            padding: const EdgeInsets.all(16),
            children: [
              Text(s.t('pay_mineHint')),
              const SizedBox(height: 8),
              if (list.isEmpty) EmptyState(s.t('pay_none'), icon: Icons.smartphone),
              for (final m in list)
                Card(
                  child: ListTile(
                    leading: const Icon(Icons.smartphone),
                    title: Text('${m['masked']}'),
                    subtitle: Text([
                      _operator('${m['provider'] ?? ''}'),
                      if (m['last_used_at'] != null)
                        s.t('pay_lastUsed', {'d': dateTime(context, DateTime.tryParse('${m['last_used_at']}'), time: false)}),
                    ].where((x) => x.isNotEmpty).join(' · ')),
                    trailing: IconButton(
                      key: Key('pm-forget-${m['id']}'),
                      tooltip: s.t('pay_forget'),
                      icon: const Icon(Icons.delete_outline),
                      onPressed: () => _forget('${m['id']}'),
                    ),
                  ),
                ),
            ],
          );
        },
      ),
    );
  }
}
