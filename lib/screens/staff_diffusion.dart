// Diffusion sur les réseaux sociaux, dans l'application (14/12/2026, propriétaire : « la partie
// communication … totalement native, sans redirection »). Même contenu et mêmes règles que
// /admin/diffusion du site ; le serveur refait chaque contrôle (sp_can_publish : admin,
// marketing ; administrateur seul pour l'interrupteur, les comptes, les règles et l'accord des
// dépenses) :
// - Publier : contenu de la plateforme (socialSources, texte proposé par socialPrefill) ou lien
//   interne, texte, image https, comptes, maintenant ou plus tard (socialCreatePost).
// - Historique : état par réseau, statistiques (socialPostStats), annulation (socialCancelPost).
// - Comptes : connexion par autorisation du réseau (socialConnectStart avec from=app : la page
//   d'autorisation est celle du réseau, puis le retour ramène dans l'application), par
//   formulaire (socialConnectForm : Bluesky, Mastodon, Discord, webhook ; les accès partent au
//   serveur et ne sont jamais réaffichés), Telegram (socialTelegramConnect), déconnexion,
//   interrupteur général (socialSetEnabled), liens de bio à copier.
// - Automatique : règles (socialRuleSave), publications à valider (socialRuleDecide, motif
//   obligatoire pour refuser), analyse immédiate (socialRulesScanNow).
// - Campagnes payantes : brouillon, envoi pour accord, accord ou refus par une autre personne,
//   pause, reprise, arrêt, plafond du mois (adSave, adSubmit, adDecide, adPause, adStop,
//   adSetCap).
// - Résultats : visites et ventes venues de chaque réseau et de chaque publication (captureBoard).
import 'dart:async';

import 'package:flutter/services.dart' show Clipboard, ClipboardData;
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../core/json.dart';
import '../strings.dart';
import '../ui/common.dart';
import '../ui/dashboard.dart';
import '../ui/reason_dialog.dart';
import '../ui/text_prompt.dart';
import '../theme.dart';

const kDiffusionRoles = {'admin', 'marketing_manager'};

const kOauthNetworks = ['meta', 'threads', 'linkedin', 'x', 'tiktok', 'pinterest', 'reddit'];
const kFormNetworks = ['bluesky', 'mastodon', 'discord', 'webhook'];
const kSourceKinds = ['product', 'formation', 'event', 'article', 'service', 'opportunity', 'survey', 'free'];
const kBioNetworks = [
  'facebook', 'instagram', 'threads', 'linkedin', 'x', 'youtube', 'tiktok', 'telegram', 'pinterest',
  'bluesky', 'mastodon', 'reddit', 'discord', 'whatsapp', 'snapchat',
];

void _snack(BuildContext context, String text) =>
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));

String _netName(S s, String n) => s.has('df_net_$n') ? s.t('df_net_$n') : n;

String _money(int v) {
  final t = v.toString().replaceAllMapped(RegExp(r'\B(?=(\d{3})+(?!\d))'), (_) => ' ');
  return '$t F CFA';
}

/// Message d'erreur des fonctions qui renvoient un code (règles, campagnes).
String _codeText(BuildContext context, Object e, String prefix) {
  final s = S.of(context);
  final raw = errorText(context, e);
  final code = RegExp(r'^[a-z_]+$').hasMatch(raw) ? raw : null;
  if (code != null && s.has('$prefix$code')) return s.t('$prefix$code');
  return raw;
}

class DiffusionScreen extends StatefulWidget {
  const DiffusionScreen({super.key});
  @override
  State<DiffusionScreen> createState() => _DiffusionScreenState();
}

class _DiffusionScreenState extends State<DiffusionScreen> with WidgetsBindingObserver {
  Map<String, dynamic>? _board;
  Object? _error;
  bool _started = false;
  bool _awaitingReturn = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  // Retour de la page d'autorisation d'un réseau : on relit les comptes.
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && _awaitingReturn) {
      _awaitingReturn = false;
      unawaited(_load());
    }
  }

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
      final b = jsonMap(await AppScope.of(context).api.fn('socialBoard'));
      if (mounted) {
        setState(() {
          _board = b;
          _error = null;
        });
      }
    } catch (e) {
      if (mounted) setState(() => _error = e);
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final b = _board;
    final tabs = [
      (Icons.edit_note, s.t('df_tab_publish')),
      (Icons.history, s.t('df_tab_history')),
      (Icons.link, s.t('df_tab_accounts')),
      (Icons.auto_mode, s.t('df_tab_rules')),
      (Icons.campaign_outlined, s.t('df_tab_ads')),
      (Icons.insights, s.t('df_tab_results')),
    ];
    return DefaultTabController(
      length: tabs.length,
      child: Scaffold(
        appBar: AppBar(
          title: Text(s.t('df_title')),
          bottom: TabBar(
            isScrollable: true,
            tabAlignment: TabAlignment.start,
            tabs: [for (final t in tabs) Tab(icon: Icon(t.$1), text: t.$2)],
          ),
        ),
        body: _error != null
            ? Center(child: ErrorState(_error!, onRetry: _load))
            : b == null
            ? const Center(child: CircularProgressIndicator())
            : TabBarView(children: [
                _Limit(_Composer(board: b, onDone: _load)),
                _Limit(_History(posts: jsonList(b['posts']), onChange: _load)),
                _Limit(_Accounts(
                  board: b,
                  onChange: _load,
                  onLeave: () => _awaitingReturn = true,
                )),
                const _Limit(_Rules()),
                const _Limit(_Ads()),
                const _Limit(_Results()),
              ]),
      ),
    );
  }
}

/// Largeur de lecture confortable sur tablette et ordinateur.
class _Limit extends StatelessWidget {
  const _Limit(this.child);
  final Widget child;
  @override
  Widget build(BuildContext context) => Align(
    alignment: Alignment.topCenter,
    child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 820), child: child),
  );
}

bool _usable(Map<String, dynamic> c) => c['status'] == 'connected';

// ── Publier ──────────────────────────────────────────────────────────────────────────────────

class _Composer extends StatefulWidget {
  const _Composer({required this.board, required this.onDone});
  final Map<String, dynamic> board;
  final Future<void> Function() onDone;
  @override
  State<_Composer> createState() => _ComposerState();
}

class _ComposerState extends State<_Composer> {
  String _kind = 'product';
  String? _content;
  List<Map<String, dynamic>> _items = const [];
  bool _loadingItems = false;
  final _link = TextEditingController(text: 'https://corabeille.com/');
  final _message = TextEditingController();
  final _image = TextEditingController();
  final _picked = <String>{};
  DateTime? _when;
  bool _busy = false;
  bool _started = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_started) {
      _started = true;
      unawaited(_loadItems());
    }
  }

  @override
  void dispose() {
    _link.dispose();
    _message.dispose();
    _image.dispose();
    super.dispose();
  }

  Future<void> _loadItems() async {
    if (_kind == 'free') return;
    setState(() => _loadingItems = true);
    try {
      final r = await AppScope.of(context).api.fn('socialSources', {'kind': _kind});
      if (mounted) setState(() => _items = jsonList(r));
    } catch (_) {
      if (mounted) setState(() => _items = const []);
    } finally {
      if (mounted) setState(() => _loadingItems = false);
    }
  }

  Future<void> _prefill(String id) async {
    try {
      final r = await AppScope.of(context).api.fn('socialPrefill', {'kind': _kind, 'id': id});
      if (r is Map && mounted) {
        setState(() {
          _message.text = '${r['message'] ?? ''}';
          _image.text = '${r['image'] ?? ''}';
        });
      }
    } catch (_) {}
  }

  Future<void> _pickWhen() async {
    final now = DateTime.now();
    final d = await showDatePicker(
      context: context,
      firstDate: now,
      lastDate: now.add(const Duration(days: 180)),
      initialDate: now,
    );
    if (d == null || !mounted) return;
    final t = await showTimePicker(context: context, initialTime: TimeOfDay.fromDateTime(now.add(const Duration(hours: 1))));
    if (t == null) return;
    setState(() => _when = DateTime(d.year, d.month, d.day, t.hour, t.minute));
  }

  Future<void> _send() async {
    final s = S.of(context);
    final link = _link.text.trim();
    if (_kind != 'free' && _content == null) return _snack(context, s.t('df_pickContent'));
    if (_kind == 'free' && !link.startsWith('https://corabeille.com/')) return _snack(context, s.t('df_linkRule'));
    if (_message.text.trim().isEmpty) return _snack(context, s.t('df_messageRule'));
    final img = _image.text.trim();
    if (img.isNotEmpty && !img.startsWith('https://')) return _snack(context, s.t('df_imageRule'));
    if (_picked.isEmpty) return _snack(context, s.t('df_channelsRule'));
    setState(() => _busy = true);
    try {
      final r = jsonMap(await AppScope.of(context).api.fn('socialCreatePost', {
        'kind': _kind,
        if (_kind != 'free') 'content_id': _content else 'link': link,
        'message': _message.text.trim(),
        'image_url': img.isEmpty ? null : img,
        'channels': _picked.toList(),
        'at': _when?.toUtc().toIso8601String(),
      }));
      if (!mounted) return;
      final failed = r['result'] is Map && (asIntOrNull((r['result'] as Map)['failed']) ?? 0) > 0;
      _snack(context, _when != null ? s.t('df_scheduled') : failed ? s.t('df_partly') : s.t('df_sent'));
      setState(() {
        _picked.clear();
        _when = null;
      });
      await widget.onDone();
    } catch (e) {
      if (mounted) _snack(context, errorText(context, e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final b = widget.board;
    final channels = jsonList(b['channels']).where(_usable).toList();
    final off = b['enabled'] != true;
    final hasIg = channels.any((c) => _picked.contains('${c['id']}') && c['network'] == 'instagram');
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        if (off) _Notice(icon: Icons.power_settings_new, text: s.t('df_off')),
        if (channels.isEmpty) _Notice(icon: Icons.link_off, text: s.t('df_noChannels')),
        DropdownButtonFormField<String>(
          key: const Key('df-kind'),
          isExpanded: true,
          initialValue: _kind,
          decoration: InputDecoration(labelText: s.t('df_what')),
          items: [for (final k in kSourceKinds) DropdownMenuItem(value: k, child: Text(s.t('df_kind_$k')))],
          onChanged: (v) {
            setState(() {
              _kind = v ?? _kind;
              _content = null;
              _items = const [];
            });
            unawaited(_loadItems());
          },
        ),
        const SizedBox(height: 8),
        if (_kind == 'free')
          TextField(
            key: const Key('df-link'),
            controller: _link,
            keyboardType: TextInputType.url,
            decoration: InputDecoration(labelText: s.t('df_link'), helperText: s.t('df_linkHint')),
          )
        else if (_loadingItems)
          const LinearProgressIndicator()
        else
          DropdownButtonFormField<String>(
            key: const Key('df-content'),
            isExpanded: true,
            initialValue: _content,
            decoration: InputDecoration(labelText: s.t('df_content')),
            items: [
              for (final it in _items)
                DropdownMenuItem(value: '${it['id']}', child: Text('${it['title']}', overflow: TextOverflow.ellipsis)),
            ],
            onChanged: (v) {
              setState(() => _content = v);
              if (v != null) unawaited(_prefill(v));
            },
          ),
        const SizedBox(height: 8),
        TextField(
          key: const Key('df-message'),
          controller: _message,
          minLines: 4,
          maxLines: 10,
          maxLength: 5000,
          decoration: InputDecoration(labelText: s.t('df_message'), alignLabelWithHint: true),
        ),
        TextField(
          key: const Key('df-image'),
          controller: _image,
          keyboardType: TextInputType.url,
          decoration: InputDecoration(
            labelText: s.t('df_image'),
            helperText: hasIg ? s.t('df_igImage') : null,
          ),
        ),
        const SizedBox(height: 12),
        SectionTitle(s.t('df_channels')),
        if (channels.isEmpty)
          Text(s.t('df_noChannels'))
        else
          Wrap(spacing: 8, runSpacing: 8, children: [
            for (final c in channels)
              FilterChip(
                key: Key('df-ch-${c['id']}'),
                selected: _picked.contains('${c['id']}'),
                label: Text('${_netName(s, '${c['network']}')} · ${c['account_name'] ?? ''}'),
                onSelected: (v) => setState(() => v ? _picked.add('${c['id']}') : _picked.remove('${c['id']}')),
              ),
          ]),
        const SizedBox(height: 12),
        ListTile(
          contentPadding: EdgeInsets.zero,
          leading: const Icon(Icons.schedule),
          title: Text(_when == null ? s.t('df_now') : dateTime(context, _when)),
          trailing: Row(mainAxisSize: MainAxisSize.min, children: [
            if (_when != null)
              IconButton(tooltip: s.t('df_now'), onPressed: () => setState(() => _when = null), icon: const Icon(Icons.close)),
            TextButton(key: const Key('df-when'), onPressed: _pickWhen, child: Text(s.t('df_later'))),
          ]),
        ),
        const SizedBox(height: 8),
        FilledButton.icon(
          key: const Key('df-send'),
          onPressed: _busy || off || channels.isEmpty ? null : _send,
          icon: const Icon(Icons.send),
          label: Text(_when == null ? s.t('df_publishNow') : s.t('df_schedule')),
        ),
      ],
    );
  }
}

class _Notice extends StatelessWidget {
  const _Notice({required this.icon, required this.text});
  final IconData icon;
  final String text;
  @override
  Widget build(BuildContext context) => Card(
    color: Theme.of(context).colorScheme.surfaceContainerHighest,
    child: ListTile(leading: Icon(icon), title: Text(text)),
  );
}

// ── Historique ───────────────────────────────────────────────────────────────────────────────

class _History extends StatelessWidget {
  const _History({required this.posts, required this.onChange});
  final List<Map<String, dynamic>> posts;
  final Future<void> Function() onChange;

  static const _stats = ['views', 'reach', 'likes', 'comments', 'replies', 'shares', 'clicks', 'saves'];

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    if (posts.isEmpty) return Center(child: EmptyState(s.t('df_noPosts'), icon: Icons.history));
    return RefreshIndicator(
      onRefresh: onChange,
      child: ListView(
        padding: const EdgeInsets.all(12),
        children: [
          for (final p in posts)
            Card(
              key: Key('df-post-${p['id']}'),
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(children: [
                      Expanded(
                        child: Text(
                          p['scheduled_at'] == null ? '' : dateTime(context, DateTime.tryParse('${p['scheduled_at']}')),
                          style: Theme.of(context).textTheme.bodySmall,
                        ),
                      ),
                      Chip(label: Text(s.t('df_post_${p['status'] ?? 'scheduled'}'))),
                    ]),
                    Text('${p['message'] ?? ''}', maxLines: 4, overflow: TextOverflow.ellipsis),
                    const SizedBox(height: 6),
                    for (final t in jsonList(p['targets']))
                      Padding(
                        padding: const EdgeInsets.only(top: 2),
                        child: Text(
                          [
                            '${_netName(s, '${t['network']}')} : ${s.t('df_target_${t['status'] ?? 'pending'}')}',
                            if (t['stats'] is Map)
                              [
                                for (final k in _stats)
                                  if ((t['stats'] as Map)[k] is num) '${(t['stats'] as Map)[k]} ${s.t('df_stat_$k')}',
                              ].join(' · '),
                            if ('${t['error'] ?? ''}'.isNotEmpty) '${t['error']}',
                          ].where((x) => x.isNotEmpty).join(' — '),
                          style: Theme.of(context).textTheme.bodySmall,
                        ),
                      ),
                    Row(mainAxisAlignment: MainAxisAlignment.end, children: [
                      if (p['status'] == 'done' || p['status'] == 'partial')
                        TextButton.icon(
                          key: Key('df-stats-${p['id']}'),
                          onPressed: () async {
                            try {
                              await AppScope.of(context).api.fn('socialPostStats', {'post_id': p['id']});
                              await onChange();
                            } catch (e) {
                              if (context.mounted) _snack(context, errorText(context, e));
                            }
                          },
                          icon: const Icon(Icons.refresh),
                          label: Text(s.t('df_refreshStats')),
                        ),
                      if (p['status'] == 'scheduled')
                        TextButton.icon(
                          key: Key('df-cancel-${p['id']}'),
                          onPressed: () async {
                            try {
                              await AppScope.of(context).api.fn('socialCancelPost', {'id': p['id']});
                              await onChange();
                            } catch (e) {
                              if (context.mounted) _snack(context, errorText(context, e));
                            }
                          },
                          icon: const Icon(Icons.cancel_outlined),
                          label: Text(s.t('df_cancelPost')),
                        ),
                    ]),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }
}

// ── Comptes ──────────────────────────────────────────────────────────────────────────────────

class _Accounts extends StatelessWidget {
  const _Accounts({required this.board, required this.onChange, required this.onLeave});
  final Map<String, dynamic> board;
  final Future<void> Function() onChange;
  final VoidCallback onLeave;

  Future<void> _connect(BuildContext context, String network) async {
    try {
      final r = jsonMap(await AppScope.of(context).api.fn('socialConnectStart', {'network': network, 'from': 'app'}));
      final url = Uri.tryParse('${r['url'] ?? ''}');
      if (url == null || url.scheme != 'https') return;
      onLeave();
      // Page d'autorisation du réseau (et non une page du site) ; le retour ramène dans l'application.
      await launchUrl(url, mode: LaunchMode.externalApplication);
    } catch (e) {
      if (context.mounted) _snack(context, errorText(context, e));
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final admin = board['is_admin'] == true;
    final configured = jsonMap(board['configured']);
    final channels = jsonList(board['channels']);
    return ListView(
      padding: const EdgeInsets.all(12),
      children: [
        if (admin)
          Card(
            child: SwitchListTile(
              key: const Key('df-enabled'),
              value: board['enabled'] == true,
              title: Text(s.t('df_enabled')),
              subtitle: Text(s.t('df_enabledHint')),
              onChanged: (v) async {
                try {
                  await AppScope.of(context).api.fn('socialSetEnabled', {'enabled': v});
                  await onChange();
                } catch (e) {
                  if (context.mounted) _snack(context, errorText(context, e));
                }
              },
            ),
          ),
        ListGroup(
          title: s.t('df_connected', {'n': '${channels.length}'}),
          children: channels.isEmpty
              ? [Padding(padding: const EdgeInsets.all(12), child: Text(s.t('df_noChannels')))]
              : [
                  for (final c in channels)
                    CompactTile(
                      key: Key('df-acc-${c['id']}'),
                      icon: _usable(c) ? Icons.check_circle_outline : Icons.error_outline,
                      title: '${_netName(s, '${c['network']}')} · ${c['account_name'] ?? ''}',
                      subtitle: _usable(c)
                          ? (c['expires_at'] != null && c['refreshable'] != true
                                ? s.t('df_expires', {'date': dateTime(context, DateTime.tryParse('${c['expires_at']}'), time: false)})
                                : s.t('df_ok'))
                          : '${s.t('df_lost')} ${c['last_error'] ?? ''}'.trim(),
                      trailing: admin
                          ? IconButton(
                              key: Key('df-disc-${c['id']}'),
                              tooltip: s.t('df_disconnect'),
                              icon: const Icon(Icons.link_off),
                              onPressed: () async {
                                final ok = await showDialog<bool>(
                                  context: context,
                                  builder: (d) => AlertDialog(
                                    title: Text(s.t('df_disconnect')),
                                    content: Text('${c['account_name'] ?? ''}'),
                                    actions: [
                                      TextButton(onPressed: () => Navigator.pop(d, false), child: Text(s.t('cancel'))),
                                      FilledButton(
                                        key: const Key('df-disc-ok'),
                                        onPressed: () => Navigator.pop(d, true),
                                        child: Text(s.t('df_disconnect')),
                                      ),
                                    ],
                                  ),
                                );
                                if (ok != true || !context.mounted) return;
                                try {
                                  await AppScope.of(context).api.fn('socialDisconnect', {'id': c['id']});
                                  await onChange();
                                } catch (e) {
                                  if (context.mounted) _snack(context, errorText(context, e));
                                }
                              },
                            )
                          : null,
                    ),
                ],
        ),
        if (admin) ...[
          SectionTitle(s.t('df_connect')),
          Text(s.t('df_connectHint'), style: Theme.of(context).textTheme.bodySmall),
          const SizedBox(height: 8),
          Wrap(spacing: 8, runSpacing: 8, children: [
            for (final n in kOauthNetworks)
              ActionChip(
                key: Key('df-connect-$n'),
                avatar: const Icon(Icons.open_in_new, size: 18),
                label: Text(_netName(s, n == 'meta' ? 'meta' : n)),
                onPressed: configured[n] == true ? () => _connect(context, n) : null,
              ),
            for (final n in kFormNetworks)
              ActionChip(
                key: Key('df-form-$n'),
                avatar: const Icon(Icons.vpn_key_outlined, size: 18),
                label: Text(_netName(s, n)),
                onPressed: () async {
                  final v = await showModalBottomSheet<Map<String, dynamic>>(
                    context: context,
                    isScrollControlled: true,
                    builder: (_) => _FormConnectSheet(network: n),
                  );
                  if (v == null || !context.mounted) return;
                  try {
                    final r = await AppScope.of(context).api.fn('socialConnectForm', v);
                    final secret = r is Map ? '${r['secret'] ?? ''}' : '';
                    // Webhook : clé de signature montrée une seule fois (jamais relue ensuite).
                    if (secret.isNotEmpty && context.mounted) {
                      await showDialog<void>(
                        context: context,
                        barrierDismissible: false,
                        builder: (d) => AlertDialog(
                          title: Text(s.t('df_secretTitle')),
                          content: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
                            Text(s.t('df_secretText')),
                            const SizedBox(height: 8),
                            SelectableText(secret, key: const Key('df-secret')),
                          ]),
                          actions: [
                            TextButton(
                              onPressed: () => Clipboard.setData(ClipboardData(text: secret)),
                              child: Text(s.t('df_copy')),
                            ),
                            FilledButton(onPressed: () => Navigator.pop(d), child: Text(s.t('df_secretDone'))),
                          ],
                        ),
                      );
                    }
                    if (context.mounted) _snack(context, s.t('df_connectedOk'));
                    await onChange();
                  } catch (e) {
                    if (context.mounted) _snack(context, errorText(context, e));
                  }
                },
              ),
            if (configured['telegram'] == true)
              ActionChip(
                key: const Key('df-form-telegram'),
                avatar: const Icon(Icons.send_outlined, size: 18),
                label: Text(_netName(s, 'telegram')),
                onPressed: () async {
                  final chat = await promptText(
                    context,
                    title: _netName(s, 'telegram'),
                    label: s.t('df_tgChat'),
                    helper: s.t('df_tgHint'),
                    okLabel: s.t('df_connectBtn'),
                    keyPrefix: 'df-tg',
                  );
                  if (chat == null || chat.isEmpty || !context.mounted) return;
                  try {
                    await AppScope.of(context).api.fn('socialTelegramConnect', {'chat': chat});
                    if (context.mounted) _snack(context, s.t('df_connectedOk'));
                    await onChange();
                  } catch (e) {
                    if (context.mounted) _snack(context, errorText(context, e));
                  }
                },
              ),
          ]),
        ],
        SectionTitle(s.t('df_bio')),
        Text(s.t('df_bioHint'), style: Theme.of(context).textTheme.bodySmall),
        const SizedBox(height: 4),
        Card(
          child: Column(children: [
            for (final n in kBioNetworks)
              ListTile(
                key: Key('df-bio-$n'),
                dense: true,
                title: Text(_netName(s, n)),
                subtitle: Text('https://corabeille.com/r/$n'),
                trailing: IconButton(
                  tooltip: s.t('df_copy'),
                  icon: const Icon(Icons.copy),
                  onPressed: () async {
                    await Clipboard.setData(ClipboardData(text: 'https://corabeille.com/r/$n'));
                    if (context.mounted) _snack(context, s.t('df_copied'));
                  },
                ),
              ),
          ]),
        ),
      ],
    );
  }
}

/// Accès d'un réseau relié par formulaire : vérifié par le serveur, jamais réaffiché.
class _FormConnectSheet extends StatefulWidget {
  const _FormConnectSheet({required this.network});
  final String network;
  @override
  State<_FormConnectSheet> createState() => _FormConnectSheetState();
}

class _FormConnectSheetState extends State<_FormConnectSheet> {
  final _a = TextEditingController();
  final _b = TextEditingController();

  @override
  void dispose() {
    _a.dispose();
    _b.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final n = widget.network;
    final (la, lb, secretB) = switch (n) {
      'bluesky' => (s.t('df_f_handle'), s.t('df_f_appPassword'), true),
      'mastodon' => (s.t('df_f_instance'), s.t('df_f_token'), true),
      'discord' => (s.t('df_f_discordUrl'), null, false),
      _ => (s.t('df_f_name'), s.t('df_f_webhookUrl'), false),
    };
    return Padding(
      padding: EdgeInsets.fromLTRB(20, 20, 20, 20 + MediaQuery.of(context).viewInsets.bottom),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(_netName(s, n), style: Theme.of(context).textTheme.titleMedium),
          Text(s.t('df_f_hint_$n'), style: Theme.of(context).textTheme.bodySmall),
          TextField(
            key: const Key('df-f-a'),
            controller: _a,
            obscureText: n == 'discord',
            decoration: InputDecoration(labelText: la),
          ),
          if (lb != null)
            TextField(
              key: const Key('df-f-b'),
              controller: _b,
              obscureText: secretB,
              decoration: InputDecoration(labelText: lb),
            ),
          const SizedBox(height: 12),
          FilledButton(
            key: const Key('df-f-go'),
            onPressed: () {
              final a = _a.text.trim();
              final b = _b.text.trim();
              if (a.isEmpty || (lb != null && b.isEmpty)) return;
              Navigator.pop(context, switch (n) {
                'bluesky' => {'network': n, 'handle': a, 'password': b},
                'mastodon' => {'network': n, 'instance': a, 'token': b},
                'discord' => {'network': n, 'url': a},
                _ => {'network': n, 'name': a, 'url': b},
              });
            },
            child: Text(s.t('df_connectBtn')),
          ),
        ],
      ),
    );
  }
}

// ── Automatique ──────────────────────────────────────────────────────────────────────────────

const kRuleKinds = ['product', 'formation', 'event', 'article', 'service', 'opportunity', 'live', 'survey'];

class _Rules extends StatefulWidget {
  const _Rules();
  @override
  State<_Rules> createState() => _RulesState();
}

class _RulesState extends State<_Rules> {
  Map<String, dynamic>? _d;
  List<Map<String, dynamic>> _channels = const [];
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
    final api = AppScope.of(context).api;
    try {
      final d = jsonMap(await api.fn('socialRulesBoard'));
      final b = jsonMap(await api.fn('socialBoard'));
      if (mounted) {
        setState(() {
          _d = d;
          _channels = jsonList(b['channels']).where(_usable).toList();
        });
      }
    } catch (e) {
      if (mounted) setState(() => _d = {'error': _codeText(context, e, 'df_r_err_')});
    }
  }

  Future<void> _edit([Map<String, dynamic>? rule]) async {
    final v = await showModalBottomSheet<Map<String, dynamic>>(
      context: context,
      isScrollControlled: true,
      builder: (_) => _RuleSheet(rule: rule, channels: _channels),
    );
    if (v == null || !mounted) return;
    try {
      await AppScope.of(context).api.fn('socialRuleSave', v);
      if (mounted) _snack(context, S.of(context).t('df_r_saved'));
      await _load();
    } catch (e) {
      if (mounted) _snack(context, _codeText(context, e, 'df_r_err_'));
    }
  }

  Future<void> _decide(Map<String, dynamic> h, bool approve) async {
    final s = S.of(context);
    String? note;
    String? message;
    if (approve) {
      message = await promptText(
        context,
        title: s.t('df_r_approve'),
        initial: '${h['message'] ?? ''}',
        label: s.t('df_r_message'),
        okLabel: s.t('df_r_approve'),
        multiline: true,
        keyPrefix: 'df-hit-msg',
      );
      if (message == null) return;
    } else {
      if (!mounted) return;
      note = await showDialog<String>(
        context: context,
        builder: (_) => ReasonDialog(title: s.t('df_r_reject'), keyPrefix: 'df-hit'),
      );
      if (note == null || note.trim().length < 3) return;
    }
    if (!mounted) return;
    try {
      await AppScope.of(context).api.fn('socialRuleDecide', {
        'hit_id': h['id'],
        'approve': approve,
        if (message != null && message.isNotEmpty) 'message': message,
        if (note != null) 'note': note.trim(),
      });
      if (mounted) _snack(context, approve ? s.t('df_r_approved') : s.t('df_r_rejected'));
      await _load();
    } catch (e) {
      if (mounted) _snack(context, _codeText(context, e, 'df_r_err_'));
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final d = _d;
    if (d == null) return const Center(child: CircularProgressIndicator());
    if (d['error'] != null) return Center(child: Padding(padding: const EdgeInsets.all(24), child: Text('${d['error']}')));
    final admin = d['is_admin'] == true;
    final rules = jsonList(d['rules']);
    final hits = jsonList(d['hits']);
    final pending = hits.where((h) => h['status'] == 'awaiting_review').toList();
    return RefreshIndicator(
      onRefresh: _load,
      child: ListView(
        padding: const EdgeInsets.all(12),
        children: [
          Text(s.t('df_r_intro')),
          if (d['module_on'] == false) _Notice(icon: Icons.power_settings_new, text: s.t('df_off')),
          const SizedBox(height: 8),
          ListGroup(
            title: s.t('df_r_toReview', {'n': '${pending.length}'}),
            children: pending.isEmpty
                ? [Padding(padding: const EdgeInsets.all(12), child: Text(s.t('df_r_none')))]
                : [
                    for (final h in pending)
                      CompactTile(
                        key: Key('df-hit-${h['id']}'),
                        icon: Icons.rule,
                        title: '${h['message'] ?? ''}'.split('\n').first,
                        subtitle: [
                          s.t('df_kind_${h['content_kind'] == 'live' ? 'live' : h['content_kind']}'),
                          if (h['scheduled_at'] != null) dateTime(context, DateTime.tryParse('${h['scheduled_at']}')),
                        ].join(' · '),
                        trailing: Row(mainAxisSize: MainAxisSize.min, children: [
                          IconButton(
                            key: Key('df-hit-yes-${h['id']}'),
                            tooltip: s.t('df_r_approve'),
                            onPressed: () => _decide(h, true),
                            icon: Icon(Icons.check_circle_outline, color: Status.success(context)),
                          ),
                          IconButton(
                            key: Key('df-hit-no-${h['id']}'),
                            tooltip: s.t('df_r_reject'),
                            onPressed: () => _decide(h, false),
                            icon: const Icon(Icons.cancel_outlined),
                          ),
                        ]),
                      ),
                  ],
          ),
          ListGroup(
            title: s.t('df_r_rules'),
            children: [
              if (rules.isEmpty) Padding(padding: const EdgeInsets.all(12), child: Text(s.t('df_r_noRules'))),
              for (final r in rules)
                CompactTile(
                  key: Key('df-rule-${r['id']}'),
                  icon: r['active'] == true ? Icons.toggle_on : Icons.toggle_off_outlined,
                  title: '${r['name'] ?? ''}',
                  subtitle: '${s.t('df_r_when_${r['content_kind']}')} · ${s.t('df_r_mode_${r['mode']}')}',
                  onTap: admin ? () => _edit(r) : null,
                ),
              if (admin)
                CompactTile(key: const Key('df-rule-add'), icon: Icons.add, title: s.t('df_r_add'), onTap: () => _edit()),
            ],
          ),
          if (admin)
            OutlinedButton.icon(
              key: const Key('df-scan'),
              onPressed: () async {
                try {
                  final r = jsonMap(await AppScope.of(context).api.fn('socialRulesScanNow'));
                  if (context.mounted) _snack(context, s.t('df_r_scanned', {'n': '${r['found'] ?? r['count'] ?? 0}'}));
                  await _load();
                } catch (e) {
                  if (context.mounted) _snack(context, _codeText(context, e, 'df_r_err_'));
                }
              },
              icon: const Icon(Icons.manage_search),
              label: Text(s.t('df_r_scan')),
            ),
        ],
      ),
    );
  }
}

class _RuleSheet extends StatefulWidget {
  const _RuleSheet({this.rule, required this.channels});
  final Map<String, dynamic>? rule;
  final List<Map<String, dynamic>> channels;
  @override
  State<_RuleSheet> createState() => _RuleSheetState();
}

class _RuleSheetState extends State<_RuleSheet> {
  Map<String, dynamic> get _r => widget.rule ?? const {};
  late final _name = TextEditingController(text: '${_r['name'] ?? ''}');
  late final _template = TextEditingController(text: '${_r['template'] ?? '{titre}\n\n{resume}\n\n👉 {lien}'}');
  late final _delay = TextEditingController(text: '${_r['delay_minutes'] ?? 0}');
  late String _kind = '${_r['content_kind'] ?? 'product'}';
  late String _mode = '${_r['mode'] ?? 'review'}';
  late bool _active = _r['active'] != false;
  late final Set<String> _picked = {for (final c in (_r['channel_ids'] as List? ?? const [])) '$c'};
  String? _error;

  @override
  void dispose() {
    _name.dispose();
    _template.dispose();
    _delay.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    return Padding(
      padding: EdgeInsets.fromLTRB(20, 20, 20, 20 + MediaQuery.of(context).viewInsets.bottom),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(s.t('df_r_add'), style: Theme.of(context).textTheme.titleMedium),
            TextField(key: const Key('df-r-name'), controller: _name, maxLength: 120, decoration: InputDecoration(labelText: s.t('df_r_name'))),
            DropdownButtonFormField<String>(
              isExpanded: true,
              initialValue: _kind,
              decoration: InputDecoration(labelText: s.t('df_r_when')),
              items: [for (final k in kRuleKinds) DropdownMenuItem(value: k, child: Text(s.t('df_r_when_$k')))],
              onChanged: (v) => setState(() => _kind = v ?? _kind),
            ),
            const SizedBox(height: 8),
            SegmentedButton<String>(
              segments: [
                ButtonSegment(value: 'review', label: Text(s.t('df_r_mode_review'))),
                ButtonSegment(value: 'auto', label: Text(s.t('df_r_mode_auto'))),
              ],
              selected: {_mode},
              onSelectionChanged: (v) => setState(() => _mode = v.first),
            ),
            TextField(
              controller: _delay,
              keyboardType: TextInputType.number,
              decoration: InputDecoration(labelText: _kind == 'live' ? s.t('df_r_lead') : s.t('df_r_delay')),
            ),
            const SizedBox(height: 8),
            Text(s.t('df_channels')),
            if (widget.channels.isEmpty) Text(s.t('df_noChannels')),
            Wrap(spacing: 8, runSpacing: 8, children: [
              for (final c in widget.channels)
                FilterChip(
                  selected: _picked.contains('${c['id']}'),
                  label: Text('${_netName(s, '${c['network']}')} · ${c['account_name'] ?? ''}'),
                  onSelected: (v) => setState(() => v ? _picked.add('${c['id']}') : _picked.remove('${c['id']}')),
                ),
            ]),
            TextField(
              key: const Key('df-r-template'),
              controller: _template,
              minLines: 3,
              maxLines: 8,
              maxLength: 3000,
              decoration: InputDecoration(labelText: s.t('df_r_template'), helperText: s.t('df_r_templateHelp'), helperMaxLines: 3),
            ),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              value: _active,
              onChanged: (v) => setState(() => _active = v),
              title: Text(s.t('df_r_active')),
              subtitle: Text(s.t('df_r_activeHelp')),
            ),
            if (_error != null) Text(_error!, style: TextStyle(color: Theme.of(context).colorScheme.error)),
            FilledButton(
              key: const Key('df-r-save'),
              onPressed: () {
                final delay = int.tryParse(_delay.text.trim());
                if (_name.text.trim().length < 2) return setState(() => _error = s.t('df_r_nameRule'));
                if (_picked.isEmpty) return setState(() => _error = s.t('df_channelsRule'));
                if (delay == null || delay < 0 || delay > 10080) return setState(() => _error = s.t('df_r_delayRule'));
                if (_template.text.trim().isEmpty) return setState(() => _error = s.t('df_messageRule'));
                Navigator.pop(context, {
                  if (_r['id'] != null) 'id': _r['id'],
                  'name': _name.text.trim(),
                  'content_kind': _kind,
                  'mode': _mode,
                  'channel_ids': _picked.toList(),
                  'template': _template.text.trim(),
                  'delay_minutes': delay,
                  'active': _active,
                });
              },
              child: Text(s.t('save')),
            ),
          ],
        ),
      ),
    );
  }
}

// ── Campagnes payantes ──────────────────────────────────────────────────────────────────────

class _Ads extends StatefulWidget {
  const _Ads();
  @override
  State<_Ads> createState() => _AdsState();
}

class _AdsState extends State<_Ads> {
  Map<String, dynamic>? _d;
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
      final d = jsonMap(await AppScope.of(context).api.fn('adsBoard'));
      if (mounted) setState(() => _d = d);
    } catch (e) {
      if (mounted) setState(() => _d = {'error': _codeText(context, e, 'df_a_err_')});
    }
  }

  Future<void> _run(String fn, Map<String, dynamic> args, String done) async {
    try {
      await AppScope.of(context).api.fn(fn, args);
      if (mounted) _snack(context, S.of(context).t(done));
      await _load();
    } catch (e) {
      if (mounted) _snack(context, _codeText(context, e, 'df_a_err_'));
    }
  }

  Future<void> _edit([Map<String, dynamic>? c]) async {
    final v = await showModalBottomSheet<Map<String, dynamic>>(
      context: context,
      isScrollControlled: true,
      builder: (_) => _AdSheet(campaign: c, targets: jsonList(_d?['targets'])),
    );
    if (v != null && mounted) await _run('adSave', v, 'df_a_saved');
  }

  Future<String?> _reason(String title) => showDialog<String>(
    context: context,
    builder: (_) => ReasonDialog(title: title, keyPrefix: 'df-ad'),
  );

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final d = _d;
    if (d == null) return const Center(child: CircularProgressIndicator());
    if (d['error'] != null) return Center(child: Padding(padding: const EdgeInsets.all(24), child: Text('${d['error']}')));
    if (d['ready'] == false) return Center(child: Padding(padding: const EdgeInsets.all(24), child: Text(s.t('df_a_notReady'))));
    final admin = d['is_admin'] == true;
    final camps = jsonList(d['campaigns']);
    final cap = asIntOrNull(d['month_cap_xof']) ?? 0;
    final spent = asIntOrNull(d['month_spent_xof']) ?? 0;
    return RefreshIndicator(
      onRefresh: _load,
      child: ListView(
        padding: const EdgeInsets.all(12),
        children: [
          Text(s.t('df_a_help')),
          if (d['module_on'] == false) _Notice(icon: Icons.power_settings_new, text: s.t('df_off')),
          KpiGrid(items: [
            Kpi(id: 'df-spent', label: s.t('df_a_spent'), value: _money(spent), icon: Icons.payments_outlined, urgent: cap > 0 && spent >= cap),
            Kpi(id: 'df-cap', label: s.t('df_a_cap'), value: _money(cap), icon: Icons.shield_outlined),
          ]),
          if (admin)
            Align(
              alignment: Alignment.centerRight,
              child: TextButton.icon(
                key: const Key('df-a-cap'),
                onPressed: () async {
                  final t = await promptText(
                    context,
                    title: s.t('df_a_cap'),
                    initial: '$cap',
                    keyboard: TextInputType.number,
                    keyPrefix: 'df-cap',
                  );
                  final v = t == null ? null : int.tryParse(t);
                  if (v != null && v >= 0) await _run('adSetCap', {'cap_xof': v}, 'df_a_capSaved');
                },
                icon: const Icon(Icons.edit_outlined),
                label: Text(s.t('df_a_capEdit')),
              ),
            ),
          if (jsonList(d['targets']).isEmpty) _Notice(icon: Icons.info_outline, text: s.t('df_a_noTarget')),
          AdaptiveCards(children: [
            for (final c in camps)
              Card(
                key: Key('df-ad-${c['id']}'),
                child: Padding(
                  padding: const EdgeInsets.all(14),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Row(children: [
                      Expanded(child: Text('${c['name'] ?? ''}', style: Theme.of(context).textTheme.titleMedium)),
                      Chip(label: Text(s.t('df_a_st_${c['status']}'))),
                    ]),
                    Text(s.t('df_a_line', {
                      'daily': _money(asIntOrNull(c['daily_budget_xof']) ?? 0),
                      'total': _money(asIntOrNull(c['total_budget_xof']) ?? 0),
                      'spent': _money(asIntOrNull(c['spent_xof']) ?? 0),
                      'reach': '${c['reach'] ?? 0}',
                      'clicks': '${c['clicks'] ?? 0}',
                    }), style: Theme.of(context).textTheme.bodySmall),
                    if (c['stop_reason'] != null) Text(s.t('df_a_stop_${c['stop_reason']}')),
                    if ('${c['decision_note'] ?? ''}'.isNotEmpty) Text('« ${c['decision_note']} »'),
                    Wrap(spacing: 8, children: [
                      if (c['status'] == 'draft') ...[
                        TextButton(onPressed: () => _edit(c), child: Text(s.t('sp_edit'))),
                        TextButton(
                          key: Key('df-ad-submit-${c['id']}'),
                          onPressed: () => _run('adSubmit', {'id': c['id']}, 'df_a_submitted'),
                          child: Text(s.t('df_a_submit')),
                        ),
                      ],
                      if (c['status'] == 'submitted' && admin) ...[
                        FilledButton(
                          key: Key('df-ad-ok-${c['id']}'),
                          onPressed: () => _run('adDecide', {'id': c['id'], 'approve': true}, 'df_a_approved'),
                          child: Text(s.t('df_a_approve')),
                        ),
                        TextButton(
                          onPressed: () async {
                            final r = await _reason(s.t('df_a_reject'));
                            if (r != null && r.trim().length >= 3) {
                              await _run('adDecide', {'id': c['id'], 'approve': false, 'note': r.trim()}, 'df_a_rejected');
                            }
                          },
                          child: Text(s.t('df_a_reject')),
                        ),
                      ],
                      if (c['status'] == 'running')
                        TextButton(
                          onPressed: () => _run('adPause', {'id': c['id'], 'pause': true}, 'df_a_paused'),
                          child: Text(s.t('df_a_pause')),
                        ),
                      if (c['status'] == 'paused' && admin)
                        TextButton(
                          onPressed: () => _run('adPause', {'id': c['id'], 'pause': false}, 'df_a_resumed'),
                          child: Text(s.t('df_a_resume')),
                        ),
                      if (c['status'] == 'running' || c['status'] == 'paused' || c['status'] == 'approved')
                        TextButton(
                          style: TextButton.styleFrom(foregroundColor: Status.danger(context)),
                          onPressed: () async {
                            final r = await _reason(s.t('df_a_stop'));
                            if (r != null) await _run('adStop', {'id': c['id'], if (r.trim().isNotEmpty) 'reason': r.trim()}, 'df_a_stopped');
                          },
                          child: Text(s.t('df_a_stop')),
                        ),
                    ]),
                  ]),
                ),
              ),
          ]),
          if (camps.isEmpty) Padding(padding: const EdgeInsets.all(12), child: Text(s.t('df_a_empty'))),
          const SizedBox(height: 8),
          FilledButton.icon(
            key: const Key('df-ad-add'),
            onPressed: jsonList(d['targets']).isEmpty ? null : () => _edit(),
            icon: const Icon(Icons.add),
            label: Text(s.t('df_a_add')),
          ),
        ],
      ),
    );
  }
}

class _AdSheet extends StatefulWidget {
  const _AdSheet({this.campaign, required this.targets});
  final Map<String, dynamic>? campaign;
  final List<Map<String, dynamic>> targets;
  @override
  State<_AdSheet> createState() => _AdSheetState();
}

class _AdSheetState extends State<_AdSheet> {
  Map<String, dynamic> get _c => widget.campaign ?? const {};
  Map<String, dynamic> get _aud => jsonMap(_c['audience']);
  late final _name = TextEditingController(text: '${_c['name'] ?? ''}');
  late final _cities = TextEditingController(text: (_aud['cities'] as List? ?? const []).join(', '));
  late final _daily = TextEditingController(text: '${_c['daily_budget_xof'] ?? 2000}');
  late final _total = TextEditingController(text: '${_c['total_budget_xof'] ?? 14000}');
  late String? _target = _c['target_id'] as String?;
  late String _objective = '${_c['objective'] ?? 'traffic'}';
  late RangeValues _ages = RangeValues(
    (asIntOrNull(_aud['age_min']) ?? 18).toDouble(),
    (asIntOrNull(_aud['age_max']) ?? 65).toDouble(),
  );
  late DateTime? _from = DateTime.tryParse('${_c['starts_on'] ?? ''}');
  late DateTime? _to = DateTime.tryParse('${_c['ends_on'] ?? ''}');
  String? _error;

  @override
  void dispose() {
    _name.dispose();
    _cities.dispose();
    _daily.dispose();
    _total.dispose();
    super.dispose();
  }

  String _iso(DateTime d) =>
      '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

  Future<void> _pick(bool start) async {
    final now = DateTime.now();
    final d = await showDatePicker(
      context: context,
      firstDate: now,
      lastDate: now.add(const Duration(days: 365)),
      initialDate: (start ? _from : _to) ?? now,
    );
    if (d != null) setState(() => start ? _from = d : _to = d);
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    return Padding(
      padding: EdgeInsets.fromLTRB(20, 20, 20, 20 + MediaQuery.of(context).viewInsets.bottom),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(s.t('df_a_add'), style: Theme.of(context).textTheme.titleMedium),
            TextField(key: const Key('df-a-name'), controller: _name, maxLength: 120, decoration: InputDecoration(labelText: s.t('df_a_name'))),
            DropdownButtonFormField<String>(
              key: const Key('df-a-target'),
              isExpanded: true,
              initialValue: _target,
              decoration: InputDecoration(labelText: s.t('df_a_target')),
              items: [
                for (final t in widget.targets)
                  DropdownMenuItem(
                    value: '${t['id']}',
                    child: Text('${_netName(s, '${t['network']}')} · ${'${t['message'] ?? ''}'.split('\n').first}', overflow: TextOverflow.ellipsis),
                  ),
              ],
              onChanged: (v) => setState(() => _target = v),
            ),
            const SizedBox(height: 8),
            DropdownButtonFormField<String>(
              isExpanded: true,
              initialValue: _objective,
              decoration: InputDecoration(labelText: s.t('df_a_objective')),
              items: [
                for (final o in ['traffic', 'reach', 'engagement']) DropdownMenuItem(value: o, child: Text(s.t('df_a_obj_$o'))),
              ],
              onChanged: (v) => setState(() => _objective = v ?? _objective),
            ),
            TextField(controller: _cities, decoration: InputDecoration(labelText: s.t('df_a_cities'))),
            Text(s.t('df_a_ages', {'min': '${_ages.start.round()}', 'max': '${_ages.end.round()}'})),
            RangeSlider(
              values: _ages,
              min: 18,
              max: 65,
              divisions: 47,
              onChanged: (v) => setState(() => _ages = v),
            ),
            Row(children: [
              Expanded(child: TextField(key: const Key('df-a-daily'), controller: _daily, keyboardType: TextInputType.number, decoration: InputDecoration(labelText: s.t('df_a_daily')))),
              const SizedBox(width: 8),
              Expanded(child: TextField(key: const Key('df-a-total'), controller: _total, keyboardType: TextInputType.number, decoration: InputDecoration(labelText: s.t('df_a_total')))),
            ]),
            const SizedBox(height: 8),
            Row(children: [
              Expanded(
                child: OutlinedButton.icon(
                  key: const Key('df-a-from'),
                  onPressed: () => _pick(true),
                  icon: const Icon(Icons.event),
                  label: Text(_from == null ? s.t('sp_from') : dateTime(context, _from, time: false)),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: OutlinedButton.icon(
                  key: const Key('df-a-to'),
                  onPressed: () => _pick(false),
                  icon: const Icon(Icons.event_available),
                  label: Text(_to == null ? s.t('sp_to') : dateTime(context, _to, time: false)),
                ),
              ),
            ]),
            if (_error != null) Text(_error!, style: TextStyle(color: Theme.of(context).colorScheme.error)),
            const SizedBox(height: 8),
            FilledButton(
              key: const Key('df-a-save'),
              onPressed: () {
                final daily = int.tryParse(_daily.text.trim());
                final total = int.tryParse(_total.text.trim());
                if (_name.text.trim().length < 2 || _target == null) return setState(() => _error = s.t('df_a_required'));
                if (daily == null || total == null || daily < 100 || total < daily) return setState(() => _error = s.t('df_a_err_invalid'));
                if (_from == null || _to == null || _to!.isBefore(_from!)) return setState(() => _error = s.t('df_a_err_invalid'));
                Navigator.pop(context, {
                  if (_c['id'] != null) 'id': _c['id'],
                  'name': _name.text.trim(),
                  'target_id': _target,
                  'objective': _objective,
                  'audience': {
                    'country': 'BJ',
                    'cities': [
                      for (final c in _cities.text.split(',')) if (c.trim().length >= 2) c.trim(),
                    ].take(10).toList(),
                    'age_min': _ages.start.round(),
                    'age_max': _ages.end.round(),
                  },
                  'daily_budget_xof': daily,
                  'total_budget_xof': total,
                  'starts_on': _iso(_from!),
                  'ends_on': _iso(_to!),
                });
              },
              child: Text(s.t('df_a_saveDraft')),
            ),
          ],
        ),
      ),
    );
  }
}

// ── Résultats ───────────────────────────────────────────────────────────────────────────────

class _Results extends StatefulWidget {
  const _Results();
  @override
  State<_Results> createState() => _ResultsState();
}

class _ResultsState extends State<_Results> {
  Map<String, dynamic>? _d;
  int _days = 30;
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
      final d = jsonMap(await AppScope.of(context).api.fn('captureBoard', {'days': _days}));
      if (mounted) setState(() => _d = d);
    } catch (e) {
      if (mounted) setState(() => _d = {'error': errorText(context, e)});
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final d = _d;
    if (d == null) return const Center(child: CircularProgressIndicator());
    if (d['error'] != null) return Center(child: Text('${d['error']}'));
    final nets = jsonList(d['networks']);
    final posts = jsonList(d['posts']);
    return RefreshIndicator(
      onRefresh: _load,
      child: ListView(
        padding: const EdgeInsets.all(12),
        children: [
          SegmentedButton<int>(
            segments: [for (final n in [7, 30, 90]) ButtonSegment(value: n, label: Text(s.t('df_c_days', {'n': '$n'})))],
            selected: {_days},
            onSelectionChanged: (v) {
              setState(() => _days = v.first);
              unawaited(_load());
            },
          ),
          const SizedBox(height: 8),
          if (d['ready'] == false || (nets.isEmpty && posts.isEmpty))
            Padding(padding: const EdgeInsets.all(12), child: Text(s.t('df_c_empty')))
          else ...[
            AdaptiveListGroup(
              title: s.t('df_c_networks'),
              children: [
                for (final n in nets)
                  CompactTile(
                    key: Key('df-c-${n['network']}'),
                    icon: Icons.public,
                    title: _netName(s, '${n['network']}'),
                    subtitle: s.t('df_c_line', {
                      'v': '${n['visits'] ?? 0}',
                      's': '${n['signups'] ?? 0}',
                      'o': '${n['orders'] ?? 0}',
                      'r': '${n['registrations'] ?? 0}',
                      'x': _money(asIntOrNull(n['sales_xof']) ?? 0),
                    }),
                  ),
              ],
            ),
            if (posts.isNotEmpty)
              ListGroup(
                title: s.t('df_c_posts'),
                children: [
                  for (final p in posts)
                    CompactTile(
                      icon: Icons.article_outlined,
                      title: '${p['message'] ?? ''}'.split('\n').first,
                      subtitle: s.t('df_c_postLine', {
                        'v': '${p['visits'] ?? 0}',
                        'c': '${p['conversions'] ?? 0}',
                        'x': _money(asIntOrNull(p['sales_xof']) ?? 0),
                      }),
                    ),
                ],
              ),
          ],
        ],
      ),
    );
  }
}
