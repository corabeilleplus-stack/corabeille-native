// « Mon portefeuille » (0202, 0203 ; propriétaire 21/12/2026), mêmes règles que le site : ce que
// CORABEILLE doit à la personne par activité, son rythme de versement dans les bornes de son profil
// (frais annoncés avant de choisir un rythme plus rapide que celui offert), ses derniers versements.
// Relevé seulement : aucun dépôt ni transfert.
import 'dart:async';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../core/json.dart';
import '../strings.dart';
import '../theme.dart';
import '../ui/common.dart';

const _rhythms = ['on_request', 'per_task', 'daily', 'weekly', 'threshold'];
const _slow = {'per_task': 0, 'daily': 1, 'weekly': 2};

/// Délai estimé avant le plafond (0204) : seulement avec 14 jours d'activité et des gains récents.
/// Rend (reached, tooEarly, days, perDay).
({bool reached, bool tooEarly, int days, int perDay})? paceEstimate(Map<String, dynamic>? pace, int due, int? threshold) {
  if (pace == null || threshold == null || threshold <= 0) return null;
  final left = threshold - due;
  if (left <= 0) return (reached: true, tooEarly: false, days: 0, perDay: 0);
  final earned = asIntOrNull(pace['earned_28d_xof']) ?? 0;
  if ((asIntOrNull(pace['history_days']) ?? 0) < 14 || earned <= 0) {
    return (reached: false, tooEarly: true, days: 0, perDay: 0);
  }
  final perDay = earned / 28;
  return (reached: false, tooEarly: false, days: (left / perDay).ceil().clamp(1, 100000), perDay: perDay.round());
}

class WalletScreen extends StatefulWidget {
  const WalletScreen({super.key});
  @override
  State<WalletScreen> createState() => _WalletScreenState();
}

class _WalletScreenState extends State<WalletScreen> {
  Future<dynamic>? _future;
  Future<dynamic> _load() => AppScope.of(context).api.fn('walletMine');

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _future ??= _load();
  }

  void _reload() => setState(() {
        _future = _load();
      });

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    return Scaffold(
      appBar: AppBar(title: Text(s.t('wl_title'))),
      body: FutureBuilder<dynamic>(
        future: _future,
        builder: (context, snap) {
          if (snap.hasError) return ErrorState(snap.error!, onRetry: _reload);
          if (snap.connectionState != ConnectionState.done) return const Center(child: CircularProgressIndicator());
          final w = jsonMap(snap.data);
          final profiles = jsonList(w['profiles']);
          final recent = jsonList(w['recent']);
          return ListView(
            padding: const EdgeInsets.all(16),
            children: [
              Text(s.t('wl_help')),
              const SizedBox(height: 12),
              const _Tips(),
              if (profiles.isEmpty && recent.isEmpty) EmptyState(s.t('wl_empty'), icon: Icons.account_balance_wallet_outlined),
              for (final p in profiles)
                _ProfileCard(
                  key: Key('wl-${p['profile']}'),
                  p: p,
                  pace: w['pace'] is Map ? jsonMap(jsonMap(w['pace'])[p['profile']]) : null,
                  onSaved: _reload,
                ),
              if (recent.isNotEmpty) ...[
                const SizedBox(height: 8),
                Text(s.t('wl_recent'), style: Theme.of(context).textTheme.titleMedium),
                for (final r in recent.take(10))
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    title: Text('${s.t('wl_action_${r['action']}')} · ${s.t('wl_profile_${r['profile']}')}'),
                    subtitle: Text([
                      dateTime(context, DateTime.tryParse('${r['at'] ?? ''}')),
                      if ((asIntOrNull(r['fee_xof']) ?? 0) > 0) s.t('wl_fee', {'amount': fcfa(context, asIntOrNull(r['fee_xof']))}),
                      if (r['transfer_status'] != null) s.t('wl_transfer_${r['transfer_status']}'),
                    ].join(' · ')),
                    trailing: Text(fcfa(context, (asIntOrNull(r['amount_xof']) ?? 0) - (asIntOrNull(r['fee_xof']) ?? 0))),
                  ),
              ],
              const SizedBox(height: 12),
              Text(s.t('wl_notAccount'), style: Theme.of(context).textTheme.bodySmall),
            ],
          );
        },
      ),
    );
  }
}

class _ProfileCard extends StatefulWidget {
  const _ProfileCard({super.key, required this.p, required this.onSaved, this.pace});
  final Map<String, dynamic> p;
  final Map<String, dynamic>? pace;
  final VoidCallback onSaved;
  @override
  State<_ProfileCard> createState() => _ProfileCardState();
}

class _ProfileCardState extends State<_ProfileCard> {
  late String? _rhythm;
  late int _weekday;
  late final TextEditingController _threshold;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    final pref = widget.p['pref'] is Map ? jsonMap(widget.p['pref']) : null;
    _rhythm = pref?['rhythm'] as String?;
    _weekday = asIntOrNull(pref?['weekday']) ?? 1;
    _threshold = TextEditingController(text: pref?['threshold_xof'] == null ? '' : '${pref!['threshold_xof']}');
  }

  @override
  void dispose() {
    _threshold.dispose();
    super.dispose();
  }

  Map<String, dynamic> get _bounds => jsonMap(widget.p['bounds']);

  bool get _thresholdBad {
    if (_rhythm != 'threshold') return false;
    final v = int.tryParse(_threshold.text) ?? 0;
    final b = _bounds;
    final lo = asIntOrNull(b['plafond_min_xof']);
    final hi = asIntOrNull(b['plafond_max_xof']);
    final min = asIntOrNull(b['min_payout_xof']);
    return v <= 0 || (lo != null && v < lo) || (hi != null && v > hi) || (min != null && v < min);
  }

  String? _feeNote(S s) {
    final b = _bounds;
    final free = b['free_rhythm'] as String?;
    if (_rhythm == 'threshold') {
      final from = asIntOrNull(b['free_from_plafond_xof']);
      if (from != null && (int.tryParse(_threshold.text) ?? 0) < from) {
        return s.t('wl_feeThreshold', {'amount': fcfa(context, from)});
      }
      return null;
    }
    if (free != null && _slow.containsKey(_rhythm) && _slow[_rhythm]! < (_slow[free] ?? 99)) {
      return s.t('wl_feeFaster', {'rhythm': s.t('wl_rhythm_$free')});
    }
    return null;
  }

  Future<void> _save() async {
    final s = S.of(context);
    final messenger = ScaffoldMessenger.of(context);
    final api = AppScope.of(context).api;
    setState(() => _busy = true);
    try {
      await api.fn('walletPrefSave', {
        'profile': widget.p['profile'],
        'rhythm': _rhythm,
        if (_rhythm == 'weekly') 'weekday': _weekday,
        if (_rhythm == 'threshold') 'threshold_xof': int.tryParse(_threshold.text),
      });
      messenger.showSnackBar(SnackBar(content: Text(s.t('wl_saved'))));
      widget.onSaved();
    } catch (e) {
      if (mounted) messenger.showSnackBar(SnackBar(content: Text(errorText(context, e))));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final t = Theme.of(context).textTheme;
    final p = widget.p;
    final b = _bounds;
    final free = b['free_rhythm'] as String?;
    final note = _rhythm == null ? null : _feeNote(s);
    final est = _rhythm == 'threshold'
        ? paceEstimate(widget.pace == null || widget.pace!.isEmpty ? null : widget.pace, asIntOrNull(p['due_xof']) ?? 0, int.tryParse(_threshold.text))
        : null;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(children: [
              Expanded(child: Text(s.t('wl_profile_${p['profile']}'), style: t.titleMedium)),
              Text(fcfa(context, asIntOrNull(p['due_xof'])), style: t.titleLarge?.copyWith(color: goldText(context))),
            ]),
            Text(
              s.t('wl_dueHelp', {
                'n': '${jsonList(p['items']).length}',
                'paid': fcfa(context, asIntOrNull(p['paid_90d_xof'])),
              }),
              style: t.bodySmall,
            ),
            if (p['pref'] == null)
              Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Text(free != null ? s.t('wl_defaultRhythm', {'rhythm': s.t('wl_rhythm_$free')}) : s.t('wl_noRhythm')),
              ),
            const SizedBox(height: 8),
            DropdownButtonFormField<String>(
              isExpanded: true,
              key: Key('wl-rhythm-${p['profile']}'),
              initialValue: _rhythm,
              decoration: InputDecoration(labelText: s.t('wl_rhythm')),
              items: [for (final r in _rhythms) DropdownMenuItem(value: r, child: Text(s.t('wl_rhythm_$r')))],
              onChanged: (v) => setState(() => _rhythm = v),
            ),
            if (_rhythm == 'weekly')
              DropdownButtonFormField<int>(
                isExpanded: true,
                key: Key('wl-day-${p['profile']}'),
                initialValue: _weekday,
                decoration: InputDecoration(labelText: s.t('wl_weekday')),
                items: [for (var d = 1; d <= 7; d++) DropdownMenuItem(value: d, child: Text(s.t('wl_day_$d')))],
                onChanged: (v) => setState(() => _weekday = v ?? 1),
              ),
            if (_rhythm == 'threshold')
              TextField(
                key: Key('wl-threshold-${p['profile']}'),
                controller: _threshold,
                keyboardType: TextInputType.number,
                inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                onChanged: (_) => setState(() {}),
                decoration: InputDecoration(
                  labelText: s.t('wl_threshold'),
                  helperText: (b['plafond_min_xof'] != null || b['plafond_max_xof'] != null)
                      ? s.t('wl_bounds', {
                          'min': b['plafond_min_xof'] == null ? '—' : fcfa(context, asIntOrNull(b['plafond_min_xof'])),
                          'max': b['plafond_max_xof'] == null ? '—' : fcfa(context, asIntOrNull(b['plafond_max_xof'])),
                        })
                      : null,
                  errorText: _threshold.text.isNotEmpty && _thresholdBad ? s.t('wl_thresholdInvalid') : null,
                ),
              ),
            if (b['min_payout_xof'] != null)
              Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Text(s.t('wl_minimum', {'amount': fcfa(context, asIntOrNull(b['min_payout_xof']))}), style: t.bodySmall),
              ),
            if (est != null)
              Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Text(
                  est.reached
                      ? s.t('wl_paceReached')
                      : est.tooEarly
                          ? s.t('wl_paceTooEarly')
                          : s.t('wl_pace', {'days': '${est.days}', 'perDay': fcfa(context, est.perDay)}),
                  key: const Key('wl-pace'),
                ),
              ),
            if (note != null) Padding(padding: const EdgeInsets.only(top: 6), child: Text(note, key: const Key('wl-fee-note'))),
            const SizedBox(height: 8),
            Align(
              alignment: Alignment.centerLeft,
              child: FilledButton(
                key: Key('wl-save-${p['profile']}'),
                onPressed: _rhythm == null || _thresholdBad || _busy ? null : _save,
                child: Text(s.t('wl_save')),
              ),
            ),
          ],
        ),
      ),
    );
  }
}


/// Conseils de la semaine (serveur 0205) : calculés sur les vrais chiffres ; masquables.
class _Tips extends StatefulWidget {
  const _Tips();
  @override
  State<_Tips> createState() => _TipsState();
}

class _TipsState extends State<_Tips> {
  List<Map<String, dynamic>> _tips = const [];
  bool _started = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    final api = AppScope.of(context).api;
    unawaited(() async {
      try {
        final d = jsonMap(await api.fn('walletTips'));
        if (mounted) {
          setState(() {
            _tips = jsonList(d['tips']);
          });
        }
      } catch (_) {
        // conseils facultatifs
      }
    }());
  }

  Future<void> _hide(String id) async {
    final s = S.of(context);
    final m = ScaffoldMessenger.of(context);
    try {
      await AppScope.of(context).api.fn('walletTipDismiss', {'id': id});
      if (mounted) {
        setState(() {
          _tips = _tips.where((t) => '${t['id']}' != id).toList();
        });
      }
    } catch (_) {
      m.showSnackBar(SnackBar(content: Text(s.t('wl_tipsError'))));
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_tips.isEmpty) return const SizedBox.shrink();
    final s = S.of(context);
    final tt = Theme.of(context).textTheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(s.t('wl_tipsTitle'), style: tt.titleMedium),
        for (final tip in _tips)
          Card(
            key: Key('wl-tip-${tip['id']}'),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 4, 8),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(s.t('wl_profile_${tip['profile']}'), style: tt.bodySmall),
                        Text('${jsonMap(tip['content'])[s.lang] ?? jsonMap(tip['content'])['fr'] ?? ''}'),
                      ],
                    ),
                  ),
                  TextButton(onPressed: () => _hide('${tip['id']}'), child: Text(s.t('wl_tipsHide'))),
                ],
              ),
            ),
          ),
        Text(s.t('wl_tipsHow'), style: tt.bodySmall),
        const SizedBox(height: 12),
      ],
    );
  }
}
