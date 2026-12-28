// Réseaux et partenaires (parité du 28/12/2026) : même page que le site (/admin/partenaires).
// Lecture par partnersStaffList, écritures par businessCommand « Partner » (rôles et champs vérifiés
// par le serveur, fiche publique reconstruite à chaque enregistrement) ; rubrique publique
// « Nos partenaires » allumée ou éteinte par l'administration.
import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../core/json.dart';
import '../strings.dart';
import '../ui/common.dart';
import '../ui/media_field.dart';

const kPartnerRoles = {'admin', 'commercial_manager'};
const _types = ['partner', 'network', 'sponsor', 'institution', 'ngo'];
const _partnerships = ['commercial', 'academic', 'technical', 'financial', 'institutional'];
const _statuses = ['active', 'pending', 'inactive'];
const _textKeys = ['name', 'logo_url', 'website', 'contact_name', 'contact_email', 'contact_phone', 'country', 'city', 'description', 'notes'];

/// « www.exemple.bj » devient « https://www.exemple.bj » ; le reste est laissé tel quel.
String withScheme(String v) {
  final t = v.trim();
  if (t.isEmpty || RegExp(r'^[a-z][a-z0-9+.-]*:', caseSensitive: false).hasMatch(t)) return t;
  return RegExp(r'^[\w-]+(\.[\w-]+)+(/\S*)?$').hasMatch(t) ? 'https://$t' : t;
}

bool _safeUrl(String v) => RegExp(r'''^https?://[^\s<>"']+$''', caseSensitive: false).hasMatch(v.trim());

class StaffPartnersScreen extends StatefulWidget {
  const StaffPartnersScreen({super.key});
  @override
  State<StaffPartnersScreen> createState() => _StaffPartnersScreenState();
}

class _StaffPartnersScreenState extends State<StaffPartnersScreen> {
  List<Map<String, dynamic>>? _items;
  Map<String, dynamic>? _page;
  Object? _error;
  String _type = 'all', _status = 'all', _search = '';

  @override
  void initState() {
    super.initState();
    unawaited(Future<void>.microtask(_load));
  }

  Future<void> _load() async {
    final api = AppScope.of(context).api;
    try {
      final r = jsonMap(await api.fn('partnersStaffList', {}));
      Map<String, dynamic>? page;
      try {
        page = jsonMap(await api.fn('partnersPageSettings', {}));
      } catch (_) {}
      if (mounted) setState(() => (_items = jsonList(r['items']), _page = page, _error = null));
    } catch (e) {
      if (mounted) setState(() => _error = e);
    }
  }

  Future<void> _command(String action, {String? id, Map<String, dynamic>? values, required String done}) async {
    final s = S.of(context);
    try {
      await AppScope.of(context).api.fn('businessCommand', {'entity': 'Partner', 'action': action, 'id': ?id, 'values': ?values});
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(s.t(done))));
      await _load();
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(errorText(context, e))));
    }
  }

  Future<void> _edit([Map<String, dynamic>? p]) async {
    final v = await Navigator.of(context).push<Map<String, dynamic>>(MaterialPageRoute(builder: (_) => PartnerFormScreen(partner: p)));
    if (v == null || v.isEmpty) return;
    await _command(p == null ? 'create' : 'update', id: p?['id'] as String?, values: v, done: p == null ? 'pt_created' : 'pt_updated');
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final items = _items;
    Widget body;
    if (_error != null) {
      body = ErrorState(_error!, onRetry: _load);
    } else if (items == null) {
      body = const Center(child: CircularProgressIndicator());
    } else {
      final needle = _search.trim().toLowerCase();
      final filtered = items.where((p) {
        if (_type != 'all' && p['type'] != _type) return false;
        if (_status != 'all' && p['status'] != _status) return false;
        if (needle.isEmpty) return true;
        return [p['name'], p['city'], p['contact_name'], p['contact_email']].any((x) => '${x ?? ''}'.toLowerCase().contains(needle));
      }).toList();
      final kpi = {
        'total': items.length,
        'active': items.where((p) => p['status'] == 'active').length,
        'featured': items.where((p) => p['is_featured'] == true).length,
        'published': items.where((p) => p['show_on_website'] == true && p['status'] == 'active').length,
      };
      final page = _page;
      body = RefreshIndicator(
        onRefresh: _load,
        child: ListView(padding: const EdgeInsets.fromLTRB(12, 8, 12, 32), children: [
          Text(s.t('pt_intro'), style: Theme.of(context).textTheme.bodySmall),
          if (page != null)
            Card(
              child: SwitchListTile(
                key: const Key('pt-page'),
                value: page['enabled'] == true,
                title: Text(s.t('pt_page_title')),
                subtitle: Text(page['ready'] != true ? s.t('pt_page_notReady') : page['can_switch'] == true ? s.t('pt_page_help') : s.t('pt_page_adminOnly')),
                onChanged: page['ready'] != true || page['can_switch'] != true
                    ? null
                    : (v) async {
                        try {
                          await AppScope.of(context).api.fn('partnersPageSave', {'enabled': v});
                          if (!context.mounted) return;
                          ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(s.t(v ? 'pt_page_on' : 'pt_page_off'))));
                          await _load();
                        } catch (e) {
                          if (context.mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(errorText(context, e))));
                        }
                      },
              ),
            ),
          Wrap(spacing: 8, runSpacing: 8, children: [
            for (final e in kpi.entries)
              Chip(key: Key('pt-kpi-${e.key}'), label: Text('${s.t('pt_kpi_${e.key}')}${Localizations.localeOf(context).languageCode == 'fr' ? ' :' : ':'} ${e.value}')),
          ]),
          const SizedBox(height: 8),
          TextField(
            key: const Key('pt-search'),
            decoration: InputDecoration(prefixIcon: const Icon(Icons.search), labelText: s.t('pt_searchLabel'), hintText: s.t('pt_searchPlaceholder')),
            onChanged: (v) => setState(() => _search = v),
          ),
          Row(children: [
            Expanded(
              child: DropdownButtonFormField<String>(
                initialValue: _type,
                isExpanded: true,
                decoration: InputDecoration(labelText: s.t('pt_filterType')),
                items: [
                  DropdownMenuItem(value: 'all', child: Text(s.t('pt_allTypes'))),
                  for (final t in _types) DropdownMenuItem(value: t, child: Text(s.t('pt_type_$t'))),
                ],
                onChanged: (v) => setState(() => _type = v ?? 'all'),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: DropdownButtonFormField<String>(
                initialValue: _status,
                isExpanded: true,
                decoration: InputDecoration(labelText: s.t('pt_filterStatus')),
                items: [
                  DropdownMenuItem(value: 'all', child: Text(s.t('pt_allStatus'))),
                  for (final t in _statuses) DropdownMenuItem(value: t, child: Text(s.t('pt_status_$t'))),
                ],
                onChanged: (v) => setState(() => _status = v ?? 'all'),
              ),
            ),
          ]),
          const SizedBox(height: 8),
          if (items.isEmpty) EmptyState(s.t('pt_empty')) else if (filtered.isEmpty) EmptyState(s.t('pt_noMatch')),
          for (final p in filtered) _card(p),
        ]),
      );
    }
    return Scaffold(
      appBar: AppBar(title: Text(s.t('pt_title'))),
      floatingActionButton: items == null
          ? null
          : FloatingActionButton.extended(key: const Key('pt-add'), onPressed: _edit, icon: const Icon(Icons.add), label: Text(s.t('pt_add'))),
      body: body,
    );
  }

  Widget _card(Map<String, dynamic> p) {
    final s = S.of(context);
    final name = '${p['name'] ?? ''}';
    final site = '${p['website'] ?? ''}';
    final logo = '${p['logo_url'] ?? ''}';
    final badUrl = (site.isNotEmpty && !_safeUrl(site)) || (logo.isNotEmpty && !_safeUrl(logo));
    return Card(
      key: Key('pt-${p['id']}'),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Row(children: [
            if (_safeUrl(logo)) Padding(padding: const EdgeInsets.only(right: 8), child: NetImage(logo, height: 40, width: 40)),
            Expanded(child: Text(name, style: Theme.of(context).textTheme.titleMedium)),
            if (p['is_featured'] == true) const Icon(Icons.star, color: Colors.amber),
          ]),
          Wrap(spacing: 6, children: [
            Chip(label: Text(s.has('pt_type_${p['type']}') ? s.t('pt_type_${p['type']}') : '${p['type'] ?? ''}')),
            if (p['partnership_type'] != null) Chip(label: Text(s.has('pt_partnership_${p['partnership_type']}') ? s.t('pt_partnership_${p['partnership_type']}') : '${p['partnership_type']}')),
            Chip(label: Text(s.has('pt_status_${p['status']}') ? s.t('pt_status_${p['status']}') : '${p['status'] ?? ''}')),
            if (p['show_on_website'] == true) Chip(avatar: const Icon(Icons.public, size: 16), label: Text(s.t('pt_fields_published'))),
          ]),
          if ('${p['city'] ?? ''}${p['country'] ?? ''}'.isNotEmpty) Text([p['city'], p['country']].where((x) => '${x ?? ''}'.isNotEmpty).join(', ')),
          if ('${p['contact_name'] ?? ''}'.isNotEmpty) Text('${p['contact_name']}'),
          Wrap(spacing: 4, children: [
            if ('${p['contact_phone'] ?? ''}'.isNotEmpty)
              TextButton.icon(icon: const Icon(Icons.phone_outlined), onPressed: () => launchUrl(Uri(scheme: 'tel', path: '${p['contact_phone']}')), label: Text('${p['contact_phone']}')),
            if ('${p['contact_email'] ?? ''}'.isNotEmpty)
              TextButton.icon(icon: const Icon(Icons.mail_outline), onPressed: () => launchUrl(Uri(scheme: 'mailto', path: '${p['contact_email']}')), label: Text('${p['contact_email']}')),
            if (_safeUrl(site))
              TextButton.icon(icon: const Icon(Icons.language), onPressed: () => launchUrl(Uri.parse(site), mode: LaunchMode.externalApplication), label: Text(Uri.parse(site).host)),
          ]),
          if (badUrl) Text(s.t('pt_fixUrl'), style: TextStyle(color: Theme.of(context).colorScheme.error)),
          Wrap(spacing: 4, children: [
            IconButton(
              key: Key('pt-feature-${p['id']}'),
              tooltip: s.t(p['is_featured'] == true ? 'pt_unfeature' : 'pt_feature', {'name': name}),
              icon: Icon(p['is_featured'] == true ? Icons.star : Icons.star_border),
              onPressed: badUrl ? null : () => _command('update', id: '${p['id']}', values: {'is_featured': p['is_featured'] != true}, done: 'pt_updated'),
            ),
            IconButton(
              key: Key('pt-publish-${p['id']}'),
              tooltip: s.t(p['show_on_website'] == true ? 'pt_unpublish' : 'pt_publish', {'name': name}),
              icon: Icon(p['show_on_website'] == true ? Icons.visibility : Icons.visibility_off_outlined),
              onPressed: badUrl ? null : () => _command('update', id: '${p['id']}', values: {'show_on_website': p['show_on_website'] != true}, done: 'pt_updated'),
            ),
            IconButton(key: Key('pt-edit-${p['id']}'), tooltip: s.t('pt_edit', {'name': name}), icon: const Icon(Icons.edit_outlined), onPressed: () => _edit(p)),
            IconButton(
              key: Key('pt-delete-${p['id']}'),
              tooltip: s.t('pt_delete', {'name': name}),
              icon: const Icon(Icons.delete_outline),
              onPressed: () async {
                final ok = await showDialog<bool>(
                  context: context,
                  builder: (c) => AlertDialog(
                    title: Text(s.t('pt_deleteTitle')),
                    content: Text(s.t('pt_confirmDelete', {'name': name})),
                    actions: [
                      TextButton(onPressed: () => Navigator.pop(c, false), child: Text(s.t('fw_back'))),
                      FilledButton(key: const Key('pt-delete-yes'), onPressed: () => Navigator.pop(c, true), child: Text(s.t('pt_delete', {'name': name}))),
                    ],
                  ),
                );
                if (ok == true) await _command('delete', id: '${p['id']}', done: 'pt_deleted');
              },
            ),
          ]),
        ]),
      ),
    );
  }
}

/// Fiche partenaire. En modification, seuls les champs changés sont envoyés.
class PartnerFormScreen extends StatefulWidget {
  const PartnerFormScreen({super.key, this.partner});
  final Map<String, dynamic>? partner;
  @override
  State<PartnerFormScreen> createState() => _PartnerFormScreenState();
}

class _PartnerFormScreenState extends State<PartnerFormScreen> {
  late final _c = {for (final k in _textKeys) k: TextEditingController(text: '${widget.partner?[k] ?? ''}')};
  late String _type = _types.contains(widget.partner?['type']) ? '${widget.partner!['type']}' : 'partner';
  late String _partnership = _partnerships.contains(widget.partner?['partnership_type']) ? '${widget.partner!['partnership_type']}' : 'commercial';
  late String _status = _statuses.contains(widget.partner?['status']) ? '${widget.partner!['status']}' : 'active';
  late bool _featured = widget.partner?['is_featured'] == true;
  late bool _published = widget.partner?['show_on_website'] == true;
  bool _touched = false;

  @override
  void dispose() {
    for (final c in _c.values) {
      c.dispose();
    }
    super.dispose();
  }

  Map<String, String> _errors(S s) {
    final e = <String, String>{};
    if (_c['name']!.text.trim().isEmpty) e['name'] = s.t('pt_nameRequired');
    for (final k in ['website', 'logo_url']) {
      final v = _c[k]!.text.trim();
      if (v.isNotEmpty && !_safeUrl(v)) e[k] = s.t('pt_invalidUrl');
    }
    final m = _c['contact_email']!.text.trim();
    if (m.isNotEmpty && !RegExp(r'^[^\s@]+@[^\s@]+\.[^\s@]+$').hasMatch(m)) e['contact_email'] = s.t('pt_invalidEmail');
    return e;
  }

  Map<String, dynamic> _payload() {
    final next = <String, dynamic>{
      for (final k in _textKeys) k: _c[k]!.text.trim(),
      'type': _type,
      'partnership_type': _partnership,
      'status': _status,
      'is_featured': _featured,
      'show_on_website': _published,
    };
    final o = widget.partner;
    if (o == null) return next;
    return {
      for (final e in next.entries)
        if (e.value is bool ? e.value != (o[e.key] == true) : e.value != '${o[e.key] ?? ''}'.trim()) e.key: e.value,
    };
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final errors = _errors(s);
    Widget f(String k, String label, {TextInputType? type, int max = 200, int lines = 1, String? hint}) => Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: TextField(
            key: Key('pt-f-$k'),
            controller: _c[k],
            keyboardType: type,
            maxLength: max,
            maxLines: lines,
            decoration: InputDecoration(labelText: label, hintText: hint, errorText: _touched ? errors[k] : null),
            onChanged: (_) => setState(() {}),
            onEditingComplete: k == 'website' || k == 'logo_url'
                ? () {
                    _c[k]!.text = withScheme(_c[k]!.text);
                    setState(() {});
                  }
                : null,
          ),
        );
    Widget drop(String label, String value, List<String> values, String ns, void Function(String) set) => Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: DropdownButtonFormField<String>(
            initialValue: value,
            isExpanded: true,
            decoration: InputDecoration(labelText: label),
            items: [for (final v in values) DropdownMenuItem(value: v, child: Text(s.t('pt_${ns}_$v')))],
            onChanged: (v) => setState(() => set(v ?? value)),
          ),
        );
    return Scaffold(
      appBar: AppBar(title: Text(s.t(widget.partner == null ? 'pt_newTitle' : 'pt_editTitle'))),
      body: ListView(padding: const EdgeInsets.fromLTRB(16, 12, 16, 32), children: [
        f('name', '${s.t('pt_fields_name')} *', hint: s.t('pt_fields_namePlaceholder')),
        drop(s.t('pt_fields_type'), _type, _types, 'type', (v) => _type = v),
        drop(s.t('pt_fields_partnershipType'), _partnership, _partnerships, 'partnership', (v) => _partnership = v),
        drop(s.t('pt_fields_status'), _status, _statuses, 'status', (v) => _status = v),
        f('country', s.t('pt_fields_country')),
        f('city', s.t('pt_fields_city')),
        f('contact_name', s.t('pt_fields_contactName')),
        f('contact_email', s.t('pt_fields_contactEmail'), type: TextInputType.emailAddress, max: 320),
        f('contact_phone', s.t('pt_fields_contactPhone'), type: TextInputType.phone, max: 100),
        f('website', s.t('pt_fields_website'), type: TextInputType.url, max: 2000),
        Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: MediaUrlField(controller: _c['logo_url']!, purpose: 'partner', label: s.t('pt_fields_logo')),
        ),
        if (_touched && errors['logo_url'] != null) Text(errors['logo_url']!, style: TextStyle(color: Theme.of(context).colorScheme.error)),
        f('description', s.t('pt_fields_description'), max: 20000, lines: 4),
        f('notes', s.t('pt_fields_notes'), max: 20000, lines: 3),
        SwitchListTile(
          key: const Key('pt-f-published'),
          contentPadding: EdgeInsets.zero,
          value: _published,
          onChanged: (v) => setState(() => _published = v),
          title: Text(s.t('pt_fields_published')),
          subtitle: Text(s.t('pt_publishedHelp')),
        ),
        SwitchListTile(
          key: const Key('pt-f-featured'),
          contentPadding: EdgeInsets.zero,
          value: _featured,
          onChanged: (v) => setState(() => _featured = v),
          title: Text(s.t('pt_fields_featured')),
          subtitle: Text(s.t('pt_featuredHelp')),
        ),
        FilledButton(
          key: const Key('pt-f-save'),
          onPressed: () {
            for (final k in ['website', 'logo_url']) {
              _c[k]!.text = withScheme(_c[k]!.text);
            }
            setState(() => _touched = true);
            if (_errors(s).isNotEmpty) return;
            Navigator.pop(context, _payload());
          },
          child: Text(s.t('cs_save')),
        ),
      ]),
    );
  }
}
