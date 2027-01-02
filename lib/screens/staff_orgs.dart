// Lot N7 (26/12/2026) : organisations côté équipe, mêmes fonctions serveur que le site
// (/admin/organisations). Les onglets suivent les droits renvoyés par orgStaffBoard (`can`), et le
// serveur revérifie chaque rôle à chaque action : ce qui est caché ici n'est jamais une autorisation.
// N7a — Organisations : invitations d'ambassadrices (orgInviteCreate, lien montré une seule fois ;
//   orgInviteRevoke), vérification des pièces (orgDocView, lien court ; orgPartnerReview), profil
//   d'ambassadrice (orgAmbassadorSet), paiement sur facture (orgInvoiceAllow, comptable).
// N7a — Événements à examiner : thème nouveau (orgThemeReview), vitrine (orgMediaReview), validation
//   (orgProgramValidate : caution et prix seulement quand l'équipe les fixe), publication
//   (orgProgramPublish), prix des outils corrigé avec motif (orgToolOverride), devis relié (orgQuoteLink).
import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../core/json.dart';
import '../strings.dart';
import '../ui/common.dart';
import '../ui/doc_view.dart';
import 'staff_org_money.dart';
import 'staff_org_settings.dart';
import '../theme.dart';

/// Rôles qui voient l'écran (STAFF_VIEW du serveur).
const kOrgStaffRoles = {'admin', 'academic_manager', 'commercial_manager', 'marketing_manager', 'accountant'};

/// Onglets ouverts selon les droits du serveur (même règle que le site).
List<String> orgStaffTabs(Map<String, dynamic> can) => [
      if (can['partners'] == true || can['ambassador'] == true || can['money'] == true || can['invite'] == true) 'orgs',
      if (can['review'] == true || can['validate'] == true || can['quote'] == true) 'programs',
      if (can['budgets'] == true || can['money'] == true || can['budgetCancel'] == true) 'budgets',
      if (can['money'] == true) 'money',
      if (can['services'] == true) 'services',
      if (can['settings'] == true) 'settings' else if (can['themes'] == true) 'themes',
    ];

bool _waiting(Map<String, dynamic> p) =>
    p['status'] == 'submitted' || p['theme_status'] == 'pending' || ['pending', 'flagged'].contains(p['media_status']);

String _digits(String v) => v.replaceAll(RegExp(r'\D'), '');

class StaffOrgsScreen extends StatefulWidget {
  const StaffOrgsScreen({super.key});
  @override
  State<StaffOrgsScreen> createState() => _StaffOrgsScreenState();
}

class _StaffOrgsScreenState extends State<StaffOrgsScreen> {
  Map<String, dynamic>? _board;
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
      final b = jsonMap(await AppScope.of(context).api.fn('orgStaffBoard', {}));
      if (mounted) setState(() => (_board = b, _error = null));
    } catch (e) {
      if (mounted) setState(() => _error = e);
    }
  }

  /// Action de l'équipe : appel, message, relecture du tableau. Renvoie la réponse (ou null si refusée).
  Future<Map<String, dynamic>?> _act(String fn, Map<String, dynamic> data, {String? done}) async {
    final s = S.of(context);
    try {
      final r = jsonMap(await AppScope.of(context).api.fn(fn, data));
      if (!mounted) return r;
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text(done ?? s.t('so_done'))));
      await _load();
      return r;
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
          ..hideCurrentSnackBar()
          ..showSnackBar(SnackBar(content: Text(errorText(context, e))));
      }
      return null;
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final b = _board;
    if (_error != null || b == null) {
      return Scaffold(
        appBar: AppBar(title: Text(s.t('so_title'))),
        body: _error != null ? Center(child: ErrorState(_error!, onRetry: _load)) : const Center(child: CircularProgressIndicator()),
      );
    }
    final can = jsonMap(b['can']);
    final tabs = orgStaffTabs(can);
    if (tabs.isEmpty) {
      return Scaffold(appBar: AppBar(title: Text(s.t('so_title'))), body: EmptyState(s.t('so_nothing')));
    }
    return DefaultTabController(
      key: ValueKey(tabs.join(',')),
      length: tabs.length,
      child: Scaffold(
        appBar: AppBar(
          title: Text(s.t('so_title')),
          bottom: TabBar(isScrollable: true, tabAlignment: TabAlignment.start, tabs: [for (final t in tabs) Tab(key: Key('so-tab-$t'), text: s.t('so_tab_$t'))]),
        ),
        body: TabBarView(children: [
          for (final t in tabs)
            switch (t) {
              'orgs' => _OrgsTab(board: b, act: _act, reload: _load),
              'money' => StaffOrgMoneyTab(board: b, act: _act),
              'budgets' => StaffBudgetsTab(board: b, act: _act),
              'services' => StaffServicesTab(board: b, act: _act),
              'settings' => StaffOrgSettingsTab(board: b, act: _act),
              'themes' => StaffOrgSettingsTab(board: b, act: _act, themesOnly: true),
              _ => _ProgramsTab(board: b, act: _act, reload: _load),
            },
        ]),
      ),
    );
  }
}

typedef _Act = Future<Map<String, dynamic>?> Function(String fn, Map<String, dynamic> data, {String? done});

class _Wide extends StatelessWidget {
  const _Wide({required this.children, required this.reload});
  final List<Widget> children;
  final Future<void> Function() reload;
  @override
  Widget build(BuildContext context) => RefreshIndicator(
        onRefresh: reload,
        child: ListView(padding: const EdgeInsets.all(12), children: [
          Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 980),
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: children),
            ),
          ),
        ]),
      );
}

// ── Organisations ───────────────────────────────────────────────────────────────────────────────────
class _OrgsTab extends StatefulWidget {
  const _OrgsTab({required this.board, required this.act, required this.reload});
  final Map<String, dynamic> board;
  final _Act act;
  final Future<void> Function() reload;
  @override
  State<_OrgsTab> createState() => _OrgsTabState();
}

class _OrgsTabState extends State<_OrgsTab> {
  String _filter = 'pending';

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final can = jsonMap(widget.board['can']);
    final partners = jsonList(widget.board['partners']);
    int count(String f) => f == 'all' ? partners.length : partners.where((p) => p['org_status'] == f).length;
    final list = partners.where((p) => _filter == 'all' || p['org_status'] == _filter).toList();
    return _Wide(reload: widget.reload, children: [
      if (can['invite'] == true) _Invites(board: widget.board, act: widget.act),
      const SizedBox(height: 8),
      Wrap(spacing: 8, runSpacing: 4, children: [
        for (final f in ['pending', 'approved', 'all'])
          ChoiceChip(
            key: Key('so-filter-$f'),
            label: Text(s.t('so_filter_$f', {'n': '${count(f)}'})),
            selected: _filter == f,
            onSelected: (_) => setState(() => _filter = f),
          ),
      ]),
      if (list.isEmpty) Padding(padding: const EdgeInsets.only(top: 12), child: Text(s.t('so_noOrgs'))),
      for (final p in list) _OrgCard(key: ValueKey(p['id']), p: p, can: can, act: widget.act),
    ]);
  }
}

class _OrgCard extends StatefulWidget {
  const _OrgCard({super.key, required this.p, required this.can, required this.act});
  final Map<String, dynamic> p;
  final Map<String, dynamic> can;
  final _Act act;
  @override
  State<_OrgCard> createState() => _OrgCardState();
}

class _OrgCardState extends State<_OrgCard> {
  final _note = TextEditingController();
  bool _busy = false;

  @override
  void dispose() {
    _note.dispose();
    super.dispose();
  }

  Future<void> _do(String fn, Map<String, dynamic> data) async {
    setState(() => _busy = true);
    final r = await widget.act(fn, data);
    if (r != null) _note.clear();
    if (mounted) setState(() => _busy = false);
  }

  Future<void> _open(String ref) async {
    try {
      final r = jsonMap(await AppScope.of(context).api.fn('orgDocView', {'ref': ref}));
      if (mounted) await openDoc(context, '${r['url'] ?? ''}');
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(errorText(context, e))));
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final p = widget.p, can = widget.can;
    final amb = p['org_tier'] == 'ambassador';
    final status = '${p['org_status'] ?? 'pending'}';
    final note = _note.text.trim();
    final legal = jsonMap(p['legal_ids']).entries.where((e) => '${e.value ?? ''}'.isNotEmpty).toList();
    final docs = [for (final d in (p['documents'] as List?) ?? const []) '$d'];
    final id = p['id'];
    final withNote = note.isEmpty ? <String, dynamic>{} : {'note': note};
    return Card(
      key: Key('so-org-$id'),
      margin: const EdgeInsets.only(top: 8),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text('${p['name'] ?? ''}', style: Theme.of(context).textTheme.titleMedium),
          Wrap(spacing: 6, runSpacing: 4, children: [
            Chip(label: Text(s.t('so_status_$status'))),
            if (amb) Chip(label: Text(s.t('so_ambassador'))),
            if (p['wish_ambassador'] == true && !amb) Chip(label: Text(s.t('so_wishes'))),
            if (p['invoice_allowed'] == true) Chip(label: Text(s.t('so_invoiceOn'))),
          ]),
          Text([
            if (p['type'] != null) s.t('os_type_${p['type']}'),
            for (final k in ['city', 'contact_name', 'contact_phone', 'contact_email'])
              if ('${p[k] ?? ''}'.isNotEmpty) '${p[k]}',
          ].join(' · '), style: Theme.of(context).textTheme.bodySmall),
          if (legal.isNotEmpty) Text(legal.map((e) => '${e.key.toUpperCase()} ${e.value}').join(' · ')),
          Text(s.t('so_since', {'date': dateTime(context, DateTime.tryParse('${p['created_at'] ?? ''}'), time: false)}), style: Theme.of(context).textTheme.bodySmall),
          if (docs.isEmpty)
            Text(s.t('so_noDoc'), style: TextStyle(color: Theme.of(context).colorScheme.error))
          else
            Wrap(spacing: 8, children: [
              for (var i = 0; i < docs.length; i++)
                OutlinedButton.icon(
                  key: Key('so-doc-$id-$i'),
                  icon: const Icon(Icons.description_outlined, size: 18),
                  onPressed: () => _open(docs[i]),
                  label: Text(s.t('so_doc', {'n': '${i + 1}'})),
                ),
            ]),
          if (p['review_note'] != null) Text(s.t('so_lastNote', {'note': '${p['review_note']}'}), style: Theme.of(context).textTheme.bodySmall),
          if (can['partners'] == true || can['ambassador'] == true || can['money'] == true)
            TextField(
              key: Key('so-note-$id'),
              controller: _note,
              maxLength: 300,
              onChanged: (_) => setState(() {}),
              decoration: InputDecoration(labelText: s.t('so_note')),
            ),
          Wrap(spacing: 8, runSpacing: 8, children: [
            if (can['partners'] == true && status == 'pending') ...[
              FilledButton(
                key: Key('so-approve-$id'),
                onPressed: _busy ? null : () => _do('orgPartnerReview', {'partner_id': id, 'approve': true, ...withNote}),
                child: Text(s.t('so_approve')),
              ),
              OutlinedButton(
                key: Key('so-reject-$id'),
                onPressed: _busy || note.length < 3 ? null : () => _do('orgPartnerReview', {'partner_id': id, 'approve': false, 'note': note}),
                child: Text(s.t('so_reject')),
              ),
            ],
            if (can['ambassador'] == true && status == 'approved')
              OutlinedButton(
                key: Key('so-amb-$id'),
                onPressed: _busy || (amb && note.length < 3) ? null : () => _do('orgAmbassadorSet', {'partner_id': id, 'on': !amb, ...withNote}),
                child: Text(amb ? s.t('so_ambassadorOff') : s.t('so_ambassadorOn')),
              ),
            if (can['money'] == true && status == 'approved')
              OutlinedButton(
                key: Key('so-invoice-$id'),
                onPressed: _busy || note.length < 3 ? null : () => _do('orgInvoiceAllow', {'partner_id': id, 'on': p['invoice_allowed'] != true, 'note': note}),
                child: Text(p['invoice_allowed'] == true ? s.t('so_invoiceDisallow') : s.t('so_invoiceAllow')),
              ),
          ]),
        ]),
      ),
    );
  }
}

class _Invites extends StatefulWidget {
  const _Invites({required this.board, required this.act});
  final Map<String, dynamic> board;
  final _Act act;
  @override
  State<_Invites> createState() => _InvitesState();
}

class _InvitesState extends State<_Invites> {
  final _name = TextEditingController(), _email = TextEditingController(), _phone = TextEditingController();
  Map<String, dynamic>? _last;
  bool _busy = false;

  @override
  void dispose() {
    for (final c in [_name, _email, _phone]) {
      c.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final invites = jsonList(widget.board['invitations']);
    final noDays = jsonMap(widget.board['settings'])['invite_days'] == null;
    final ready = _name.text.trim().length >= 2 && (_email.text.trim().isNotEmpty || _phone.text.trim().isNotEmpty);
    final last = _last;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text(s.t('so_inviteTitle'), style: Theme.of(context).textTheme.titleMedium),
          Text(s.t('so_inviteIntro'), style: Theme.of(context).textTheme.bodySmall),
          if (noDays) Text(s.t('so_inviteNoDays'), key: const Key('so-inv-nodays'), style: TextStyle(color: Theme.of(context).colorScheme.error)),
          TextField(key: const Key('so-inv-name'), controller: _name, onChanged: (_) => setState(() {}), decoration: InputDecoration(labelText: s.t('so_inviteName'))),
          TextField(key: const Key('so-inv-email'), controller: _email, keyboardType: TextInputType.emailAddress, onChanged: (_) => setState(() {}), decoration: InputDecoration(labelText: s.t('so_inviteEmail'))),
          TextField(key: const Key('so-inv-phone'), controller: _phone, keyboardType: TextInputType.phone, onChanged: (_) => setState(() {}), decoration: InputDecoration(labelText: s.t('so_invitePhone'))),
          const SizedBox(height: 8),
          Align(
            alignment: Alignment.centerLeft,
            child: FilledButton(
              key: const Key('so-inv-send'),
              onPressed: !ready || _busy
                  ? null
                  : () async {
                      setState(() => _busy = true);
                      final r = await widget.act('orgInviteCreate', {
                        'org_name': _name.text.trim(),
                        if (_email.text.trim().isNotEmpty) 'email': _email.text.trim(),
                        if (_phone.text.trim().isNotEmpty) 'phone': _phone.text.trim(),
                      });
                      if (!mounted) return;
                      setState(() => _busy = false);
                      if (r != null) {
                        for (final c in [_name, _email, _phone]) {
                          c.clear();
                        }
                        setState(() => _last = r);
                      }
                    },
              child: Text(s.t('so_inviteSend')),
            ),
          ),
          if (last != null)
            Container(
              key: const Key('so-inv-last'),
              margin: const EdgeInsets.only(top: 8),
              padding: const EdgeInsets.all(8),
              color: Theme.of(context).colorScheme.surfaceContainerHighest,
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(last['email_sent'] == true || last['whatsapp_sent'] == true ? s.t('so_inviteSent') : s.t('so_inviteNotSent')),
                SelectableText('${last['link'] ?? ''}'),
                Text(s.t('so_inviteOnce'), style: Theme.of(context).textTheme.bodySmall),
              ]),
            ),
          for (final i in invites)
            ListTile(
              key: Key('so-inv-${i['id']}'),
              contentPadding: EdgeInsets.zero,
              title: Text('${i['org_name'] ?? ''}'),
              subtitle: Text([
                for (final k in ['email', 'phone'])
                  if ('${i[k] ?? ''}'.isNotEmpty) '${i[k]}',
                s.t('so_inviteUntil', {'date': dateTime(context, DateTime.tryParse('${i['expires_at'] ?? ''}'), time: false)}),
                s.t('so_inv_${i['state']}'),
              ].join(' · ')),
              trailing: i['state'] == 'open'
                  ? TextButton(key: Key('so-inv-revoke-${i['id']}'), onPressed: () => widget.act('orgInviteRevoke', {'id': i['id']}), child: Text(s.t('so_inviteRevoke')))
                  : null,
            ),
        ]),
      ),
    );
  }
}

// ── Événements à examiner ───────────────────────────────────────────────────────────────────────────
class _ProgramsTab extends StatefulWidget {
  const _ProgramsTab({required this.board, required this.act, required this.reload});
  final Map<String, dynamic> board;
  final _Act act;
  final Future<void> Function() reload;
  @override
  State<_ProgramsTab> createState() => _ProgramsTabState();
}

class _ProgramsTabState extends State<_ProgramsTab> {
  bool _all = false;

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final programs = jsonList(widget.board['programs']);
    final names = {for (final p in jsonList(widget.board['partners'])) '${p['id']}': '${p['name'] ?? ''}'};
    final waiting = programs.where(_waiting).toList();
    final list = _all ? programs : waiting;
    final can = jsonMap(widget.board['can']);
    return _Wide(reload: widget.reload, children: [
      Wrap(spacing: 8, children: [
        ChoiceChip(key: const Key('so-p-waiting'), label: Text(s.t('so_waiting', {'n': '${waiting.length}'})), selected: !_all, onSelected: (_) => setState(() => _all = false)),
        ChoiceChip(key: const Key('so-p-all'), label: Text(s.t('so_allPrograms', {'n': '${programs.length}'})), selected: _all, onSelected: (_) => setState(() => _all = true)),
      ]),
      if (list.isEmpty) Padding(padding: const EdgeInsets.only(top: 12), child: Text(s.t('so_noPrograms'))),
      for (final p in list) _ProgramCard(key: ValueKey(p['id']), p: p, partner: names['${p['partner_id']}'] ?? '', can: can, act: widget.act),
    ]);
  }
}

class _ProgramCard extends StatefulWidget {
  const _ProgramCard({super.key, required this.p, required this.partner, required this.can, required this.act});
  final Map<String, dynamic> p;
  final String partner;
  final Map<String, dynamic> can;
  final _Act act;
  @override
  State<_ProgramCard> createState() => _ProgramCardState();
}

class _ProgramCardState extends State<_ProgramCard> {
  late final _note = TextEditingController(),
      _deposit = TextEditingController(),
      _price = TextEditingController(),
      _override = TextEditingController(text: widget.p['tool_override_xof'] == null ? '' : '${widget.p['tool_override_xof']}'),
      _quote = TextEditingController(text: '${widget.p['quote_id'] ?? ''}');
  bool _busy = false;

  @override
  void dispose() {
    for (final c in [_note, _deposit, _price, _override, _quote]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _do(String fn, Map<String, dynamic> data) async {
    setState(() => _busy = true);
    final r = await widget.act(fn, data);
    if (r != null) _note.clear();
    if (mounted) setState(() => _busy = false);
  }

  Widget _num(String k, TextEditingController c, String label, {String? hint}) => TextField(
        key: Key(k),
        controller: c,
        keyboardType: TextInputType.number,
        onChanged: (v) {
          final d = _digits(v);
          if (d != v) c.value = TextEditingValue(text: d, selection: TextSelection.collapsed(offset: d.length));
          setState(() {});
        },
        decoration: InputDecoration(labelText: label, helperText: hint, helperMaxLines: 3),
      );

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final p = widget.p, can = widget.can;
    final id = p['id'];
    final note = _note.text.trim();
    final withNote = note.isEmpty ? <String, dynamic>{} : {'note': note};
    final status = '${p['status'] ?? 'draft'}';
    final media = '${p['media_status'] ?? ''}';
    final quote = _quote.text.trim();
    final quoteOk = quote.isEmpty || RegExp(r'^[0-9a-fA-F-]{36}$').hasMatch(quote);
    final box = BoxDecoration(color: Theme.of(context).colorScheme.surfaceContainerHighest, borderRadius: BorderRadius.circular(Radii.s));
    return Card(
      key: Key('so-prog-$id'),
      margin: const EdgeInsets.only(top: 8),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text('${p['title'] ?? ''}', style: Theme.of(context).textTheme.titleMedium),
          Text(widget.partner, style: Theme.of(context).textTheme.bodySmall),
          Wrap(spacing: 6, runSpacing: 4, children: [
            Chip(label: Text(s.t('ox_status_$status'))),
            Chip(label: Text(s.t('ox_kind_${p['target_kind'] ?? 'event'}'))),
            if (p['runner'] != null) Chip(label: Text(s.t('ox_runner_${p['runner']}'))),
          ]),
          Text([
            s.t('so_seats', {'n': '${p['seats'] ?? 0}'}),
            if (p['price_mode'] != null) s.t('ox_priceMode_${p['price_mode']}'),
            if ((asIntOrNull(p['due_xof']) ?? 0) > 0) s.t('ox_due', {'amount': fcfa(context, asIntOrNull(p['due_xof']))}),
          ].join(' · '), style: Theme.of(context).textTheme.bodySmall),
          TextField(key: Key('so-p-note-$id'), controller: _note, maxLength: 300, onChanged: (_) => setState(() {}), decoration: InputDecoration(labelText: s.t('so_note'))),
          if (p['theme_status'] == 'pending' && can['review'] == true)
            Container(
              key: Key('so-theme-$id'),
              margin: const EdgeInsets.only(top: 8),
              padding: const EdgeInsets.all(8),
              decoration: box,
              child: Wrap(spacing: 8, runSpacing: 8, crossAxisAlignment: WrapCrossAlignment.center, children: [
                Text(s.t('so_newTheme', {'theme': '${p['theme_other'] ?? ''}'})),
                FilledButton(onPressed: _busy ? null : () => _do('orgThemeReview', {'id': id, 'approve': true, ...withNote}), child: Text(s.t('so_accept'))),
                OutlinedButton(
                  key: Key('so-theme-no-$id'),
                  onPressed: _busy || note.isEmpty ? null : () => _do('orgThemeReview', {'id': id, 'approve': false, 'note': note}),
                  child: Text(s.t('so_refuse')),
                ),
              ]),
            ),
          if (['pending', 'flagged'].contains(media) && can['review'] == true)
            Container(
              key: Key('so-media-$id'),
              margin: const EdgeInsets.only(top: 8),
              padding: const EdgeInsets.all(8),
              decoration: box,
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(s.t('ox_mediaStatus_$media')),
                Wrap(spacing: 12, runSpacing: 8, children: [
                  if (p['poster_url'] != null) NetImage('${p['poster_url']}', height: 160, width: 120, fit: BoxFit.contain),
                  if (p['logo_url'] != null) NetImage('${p['logo_url']}', height: 80, width: 80, fit: BoxFit.contain),
                ]),
                if (p['video_kind'] == 'youtube') SelectableText('https://www.youtube.com/watch?v=${p['video_ref']}'),
                if (p['video_kind'] == 'stream') Text(s.t('so_streamVideo', {'id': '${p['video_ref']}'})),
                Wrap(spacing: 8, children: [
                  FilledButton(key: Key('so-media-ok-$id'), onPressed: _busy ? null : () => _do('orgMediaReview', {'id': id, 'status': 'ok', ...withNote}), child: Text(s.t('so_accept'))),
                  OutlinedButton(
                    key: Key('so-media-no-$id'),
                    onPressed: _busy || note.isEmpty ? null : () => _do('orgMediaReview', {'id': id, 'status': 'rejected', 'note': note}),
                    child: Text(s.t('so_refuse')),
                  ),
                ]),
              ]),
            ),
          if (status == 'submitted' && can['validate'] == true)
            Container(
              key: Key('so-validate-box-$id'),
              margin: const EdgeInsets.only(top: 8),
              padding: const EdgeInsets.all(8),
              decoration: box,
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                Text(s.t('so_validateTitle'), style: Theme.of(context).textTheme.titleSmall),
                _num('so-deposit-$id', _deposit, s.t('so_deposit'), hint: s.t('so_depositHint')),
                if (p['price_mode'] == 'corabeille_set') _num('so-price-$id', _price, s.t('so_price')),
                const SizedBox(height: 8),
                Align(
                  alignment: Alignment.centerLeft,
                  child: FilledButton(
                    key: Key('so-validate-$id'),
                    onPressed: _busy || (p['price_mode'] == 'corabeille_set' && _price.text.isEmpty)
                        ? null
                        : () => _do('orgProgramValidate', {
                              'id': id,
                              if ((int.tryParse(_deposit.text) ?? 0) > 0) 'deposit_xof': int.parse(_deposit.text),
                              if (_price.text.isNotEmpty) 'price_xof': int.parse(_price.text),
                            }),
                    child: Text(s.t('so_validate')),
                  ),
                ),
              ]),
            ),
          if (status == 'validated' && can['validate'] == true)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Align(
                alignment: Alignment.centerLeft,
                child: FilledButton(key: Key('so-publish-$id'), onPressed: _busy ? null : () => _do('orgProgramPublish', {'id': id}), child: Text(s.t('so_publish'))),
              ),
            ),
          if (p['source'] == 'own' && can['validate'] == true && ['draft', 'submitted', 'validated'].contains(status))
            Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
              Expanded(
                child: _num('so-tool-$id', _override, s.t('so_toolOverride'),
                    hint: s.t('so_toolGrid', {'amount': fcfa(context, asIntOrNull(p['tool_before_xof']) ?? 0)})),
              ),
              const SizedBox(width: 8),
              OutlinedButton(
                key: Key('so-tool-apply-$id'),
                onPressed: _busy || note.isEmpty
                    ? null
                    : () => _do('orgToolOverride', {'id': id, 'amount_xof': _override.text.isEmpty ? null : int.parse(_override.text), 'note': note}),
                child: Text(s.t('so_apply')),
              ),
            ]),
          if (can['quote'] == true && p['runner'] == 'corabeille')
            Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
              Expanded(
                child: TextField(
                  key: Key('so-quote-$id'),
                  controller: _quote,
                  maxLength: 36,
                  onChanged: (_) => setState(() {}),
                  decoration: InputDecoration(labelText: s.t('so_quote'), helperText: s.t('so_quoteHint'), helperMaxLines: 2),
                ),
              ),
              const SizedBox(width: 8),
              OutlinedButton(
                key: Key('so-quote-apply-$id'),
                onPressed: _busy || !quoteOk ? null : () => _do('orgQuoteLink', {'id': id, 'quote_id': quote.isEmpty ? null : quote}),
                child: Text(s.t('so_apply')),
              ),
            ]),
        ]),
      ),
    );
  }
}
