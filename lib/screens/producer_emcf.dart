// Factures normalisées des producteurs (0193) dans l'application : mêmes fonctions que le site.
//  • Producteur : mandat (CORABEILLE émet la facture normalisée pour son compte, avec son nom) ou
//    son propre e-MCF : il colle son jeton DGI et confirme avec le code reçu sur son téléphone ;
//    le serveur le vérifie auprès de la DGI (valide, au nom de l'IFU du profil vérifié), le
//    chiffre et ne le renvoie jamais. Retour au mandat avec un code aussi.
//  • Administration et comptable : option et NIM de chaque producteur, factures en échec ;
//    l'administrateur peut remettre un producteur au mandat.
import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../api.dart';
import '../core/json.dart';
import '../strings.dart';
import '../ui/common.dart';
import 'account_screen.dart' show askCode;
import '../theme.dart';

String pemcfError(BuildContext context, Object e) {
  final s = S.of(context);
  if (e is ApiError && e.message != null && s.has('pe_err_${e.message}')) return s.t('pe_err_${e.message}');
  return errorText(context, e);
}

/// Jeton plausible (JWT de la DGI) : 20 à 4000 caractères parmi lettres, chiffres, « . _ - ».
bool plausibleToken(String v) => RegExp(r'^[A-Za-z0-9._-]{20,4000}$').hasMatch(v.trim());

class ProducerEmcfCard extends StatefulWidget {
  const ProducerEmcfCard({super.key, this.code});

  /// Demande du code de confirmation (remplaçable dans les tests).
  final Future<String?> Function(BuildContext context)? code;
  @override
  State<ProducerEmcfCard> createState() => _ProducerEmcfCardState();
}

class _ProducerEmcfCardState extends State<ProducerEmcfCard> {
  Map<String, dynamic>? _d;
  bool _started = false;
  bool _form = false;
  bool _busy = false;
  String _mode = 'production';
  final _token = TextEditingController();

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_started) {
      _started = true;
      unawaited(_load());
    }
  }

  @override
  void dispose() {
    _token.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final d = jsonMap(await AppScope.of(context).api.fn('pemcfMine'));
      if (mounted) setState(() => _d = d);
    } catch (_) {
      // Base pas prête ou compte non producteur : la carte ne s'affiche pas.
    }
  }

  Future<String?> _ticket() async {
    final ask = widget.code ?? (c) => askCode(c, purpose: 'producer', intro: S.of(c).t('fx_codeHint'));
    return ask(context);
  }

  Future<void> _connect() async {
    final s = S.of(context);
    final messenger = ScaffoldMessenger.of(context);
    final ticket = await _ticket();
    if (ticket == null || !mounted) return;
    setState(() => _busy = true);
    try {
      await AppScope.of(context).api.fn('pemcfConnect', {'ticket': ticket, 'mode': _mode, 'token': _token.text.trim()});
      _token.clear();
      messenger.showSnackBar(SnackBar(content: Text(s.t('pe_connected'))));
      setState(() => _form = false);
      await _load();
    } catch (e) {
      if (mounted) messenger.showSnackBar(SnackBar(content: Text(pemcfError(context, e))));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _mandate() async {
    final s = S.of(context);
    final messenger = ScaffoldMessenger.of(context);
    final ticket = await _ticket();
    if (ticket == null || !mounted) return;
    setState(() => _busy = true);
    try {
      await AppScope.of(context).api.fn('pemcfUseMandate', {'ticket': ticket});
      messenger.showSnackBar(SnackBar(content: Text(s.t('pe_backToMandate'))));
      await _load();
    } catch (e) {
      if (mounted) messenger.showSnackBar(SnackBar(content: Text(pemcfError(context, e))));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final d = _d;
    if (d == null) return const SizedBox.shrink();
    final s = S.of(context);
    final t = Theme.of(context).textTheme;
    final cred = jsonMap(d['credential']);
    final own = d['option'] == 'own' && cred.isNotEmpty;
    final platform = '${d['platform_mode'] ?? 'off'}';
    return Card(
      key: const Key('pemcf-card'),
      margin: const EdgeInsets.symmetric(vertical: 12),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(s.t('pe_title'), style: t.titleMedium),
            const SizedBox(height: 6),
            if (own)
              Text(
                s.t('pe_ownOn', {
                  'mode': s.t('pe_mode_${cred['mode']}'),
                  'nim': '${cred['nim'] ?? '—'}',
                  'date': dateTime(context, DateTime.tryParse('${cred['checked_at'] ?? ''}'), time: false),
                }),
                key: const Key('pemcf-own'),
              )
            else
              Text(
                s.t('pe_mandateOn', {'name': '${d['legal_name'] ?? s.t('pe_you')}'}),
                key: const Key('pemcf-mandate'),
              ),
            if (own && platform != 'off' && cred['mode'] != platform)
              Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Text(s.t('pe_modeMismatch'), style: t.bodySmall?.copyWith(color: Status.warning(context))),
              ),
            const SizedBox(height: 6),
            Text(s.t('pe_always'), style: t.bodySmall),
            const SizedBox(height: 8),
            if (_form) ...[
              Text(s.t('pe_formHint')),
              const SizedBox(height: 8),
              SegmentedButton<String>(
                segments: [
                  ButtonSegment(value: 'production', label: Text(s.t('pe_mode_production'))),
                  ButtonSegment(value: 'test', label: Text(s.t('pe_mode_test'))),
                ],
                selected: {_mode},
                onSelectionChanged: (v) => setState(() => _mode = v.first),
              ),
              TextField(
                key: const Key('pemcf-token'),
                controller: _token,
                minLines: 3,
                maxLines: 5,
                autocorrect: false,
                enableSuggestions: false,
                style: const TextStyle(fontFamily: 'monospace', fontSize: 12),
                decoration: InputDecoration(labelText: s.t('pe_token'), helperText: s.t('pe_tokenHint')),
                onChanged: (_) => setState(() {}),
              ),
              const SizedBox(height: 8),
              Wrap(spacing: 8, children: [
                FilledButton(
                  key: const Key('pemcf-continue'),
                  onPressed: _busy || !plausibleToken(_token.text) ? null : _connect,
                  child: Text(s.t('pe_continue')),
                ),
                TextButton(
                  onPressed: () => setState(() {
                    _form = false;
                    _token.clear();
                  }),
                  child: Text(s.t('cancel')),
                ),
              ]),
            ] else
              Wrap(spacing: 8, runSpacing: 8, children: [
                if (d['verified'] != true || d['has_ifu'] != true)
                  Text(s.t('pe_needVerified'), style: t.bodySmall)
                else
                  OutlinedButton(
                    key: const Key('pemcf-connect'),
                    onPressed: _busy ? null : () => setState(() => _form = true),
                    child: Text(s.t(own ? 'pe_replace' : 'pe_useOwn')),
                  ),
                if (own)
                  TextButton(
                    key: const Key('pemcf-mandate-btn'),
                    onPressed: _busy ? null : _mandate,
                    child: Text(s.t('pe_useMandate')),
                  ),
              ]),
          ],
        ),
      ),
    );
  }
}

/// Administration : état e-MCF de chaque producteur (pemcfBoard) ; retour au mandat (admin).
class EmcfProducersAdmin extends StatefulWidget {
  const EmcfProducersAdmin({super.key, this.canEdit = true});
  final bool canEdit;
  @override
  State<EmcfProducersAdmin> createState() => _EmcfProducersAdminState();
}

class _EmcfProducersAdminState extends State<EmcfProducersAdmin> {
  List<Map<String, dynamic>>? _rows;
  bool _started = false;
  String? _busy;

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
      final r = jsonList(await AppScope.of(context).api.fn('pemcfBoard'));
      if (mounted) setState(() => _rows = r);
    } catch (_) {
      // Rôle sans accès ou base pas prête : la rubrique ne s'affiche pas.
    }
  }

  Future<void> _toMandate(String id) async {
    final s = S.of(context);
    final messenger = ScaffoldMessenger.of(context);
    setState(() => _busy = id);
    try {
      await AppScope.of(context).api.fn('pemcfUseMandate', {'producer_id': id});
      messenger.showSnackBar(SnackBar(content: Text(s.t('pe_backToMandate'))));
      await _load();
    } catch (e) {
      if (mounted) messenger.showSnackBar(SnackBar(content: Text(pemcfError(context, e))));
    } finally {
      if (mounted) setState(() => _busy = null);
    }
  }

  @override
  Widget build(BuildContext context) {
    final rows = _rows;
    if (rows == null) return const SizedBox.shrink();
    final s = S.of(context);
    final t = Theme.of(context).textTheme;
    return Column(
      key: const Key('pemcf-admin'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SizedBox(height: 16),
        Text(s.t('pe_adminTitle'), style: t.titleMedium),
        Text(s.t('pe_adminHint'), style: t.bodySmall),
        if (rows.isEmpty) EmptyState(s.t('fxa_none')),
        for (final p in rows)
          Card(
            key: Key('pemcf-row-${p['producer_id']}'),
            child: ListTile(
              title: Text('${p['legal_name'] ?? ''}'),
              subtitle: Text([
                if (p['emcf_option'] == 'own' && jsonMap(p['credential']).isNotEmpty)
                  s.t('pe_adminOwn', {
                    'mode': s.t('pe_mode_${jsonMap(p['credential'])['mode']}'),
                    'nim': '${jsonMap(p['credential'])['nim'] ?? '—'}',
                  })
                else
                  s.t('pe_adminMandate'),
                if (p['status'] != 'verified') s.t('pe_notVerified'),
                if (asInt(p['failed_invoices']) > 0) s.t('pe_failed', {'count': '${p['failed_invoices']}'}),
              ].join(' · ')),
              trailing: widget.canEdit && p['emcf_option'] == 'own' && jsonMap(p['credential']).isNotEmpty
                  ? TextButton(
                      key: Key('pemcf-mandate-${p['producer_id']}'),
                      onPressed: _busy == '${p['producer_id']}' ? null : () => _toMandate('${p['producer_id']}'),
                      child: Text(s.t('pe_useMandate')),
                    )
                  : null,
            ),
          ),
      ],
    );
  }
}
