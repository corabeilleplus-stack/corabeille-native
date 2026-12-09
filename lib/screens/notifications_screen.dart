// Notifications (propriétaire, 09/12/2026 : « l'application native montre toutes les
// notifications avec leurs intitulés et boutons, et le nombre de notifications »).
// Même historique que la page Notifications du site (notificationsPage, markNotificationsRead) :
// toucher une notification l'ouvre toujours (texte complet, date), la marque lue, et « Voir »
// mène à la page de l'application qui correspond (sinon le site).
import 'dart:async';

import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../core/notif_count.dart';
import '../core/push.dart' show routeForServerUrl;
import '../strings.dart';
import '../theme.dart';
import '../ui/common.dart';
import 'staff_space.dart' show openOnSite;

Map<String, dynamic> _map(dynamic v) =>
    v is Map ? Map<String, dynamic>.from(v) : <String, dynamic>{};

/// Page de l'application pour le lien d'une notification ; null = pas de page dans l'application.
String? appRouteForNotification(Map<String, dynamic> n) {
  final url = '${n['url'] ?? ''}';
  if (url.isEmpty) return null;
  final kind = '${n['kind'] ?? ''}';
  if (kind == 'account_change' || kind == 'account') return '/compte';
  final path = Uri.tryParse(url)?.path ?? url;
  if (path == '/' || path.startsWith('/fil')) return '/fil';
  final r = routeForServerUrl(url);
  return r == '/fil' ? null : r;
}

/// Cloche avec le nombre de notifications non lues.
class NotificationBell extends StatelessWidget {
  const NotificationBell({super.key});
  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    if (!AppScope.of(context).auth.signedIn) return const SizedBox.shrink();
    return ListenableBuilder(
      listenable: NotificationCount.instance,
      builder: (context, _) {
        final n = NotificationCount.instance.unread;
        return IconButton(
          key: const Key('notif-bell'),
          tooltip: n == 0 ? s.t('n_title') : s.t('n_unread', {'n': '$n'}),
          onPressed: () => context.push('/notifications'),
          icon: n == 0
              ? const Icon(Icons.notifications_none)
              : Badge(
                  label: Text(n > 99 ? '99+' : '$n'),
                  child: const Icon(Icons.notifications),
                ),
        );
      },
    );
  }
}

class NotificationsScreen extends StatefulWidget {
  const NotificationsScreen({super.key});
  @override
  State<NotificationsScreen> createState() => _NotificationsScreenState();
}

class _NotificationsScreenState extends State<NotificationsScreen> {
  final _items = <Map<String, dynamic>>[];
  String? _next;
  bool _loading = false;
  bool _onlyUnread = false;
  Object? _error;
  bool _started = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_started) {
      _started = true;
      unawaited(_load(reset: true));
    }
  }

  Future<void> _load({bool reset = false}) async {
    if (_loading) return;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final d = _map(await AppScope.of(context).api.fn('notificationsPage', {
        if (!reset && _next != null) 'before': _next,
        if (_onlyUnread) 'unread': true,
      }));
      if (!mounted) return;
      setState(() {
        if (reset) _items.clear();
        _items.addAll([for (final x in (d['items'] as List? ?? const [])) _map(x)]);
        _next = d['next'] as String?;
      });
    } catch (e) {
      if (mounted) setState(() => _error = e);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _markRead(List<String>? ids) async {
    final stamp = DateTime.now().toUtc().toIso8601String();
    setState(() {
      for (final n in _items) {
        if (n['read_at'] == null && (ids == null || ids.contains(n['id']))) n['read_at'] = stamp;
      }
    });
    try {
      await AppScope.of(context).api.fn('markNotificationsRead', {'ids': ?ids});
    } catch (_) {}
    unawaited(NotificationCount.instance.refresh());
  }

  Future<void> _open(Map<String, dynamic> n) async {
    if (n['read_at'] == null) unawaited(_markRead(['${n['id']}']));
    final s = S.of(context);
    final messages = AppScope.of(context).messages;
    final route = appRouteForNotification(n);
    final url = '${n['url'] ?? ''}';
    final site = route == null && url.startsWith('/') && !url.startsWith('//');
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (sheet) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 20, 20, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(messages.tr('${n['title'] ?? ''}'), style: Theme.of(sheet).textTheme.titleLarge),
              const SizedBox(height: 6),
              Text(
                dateTime(sheet, DateTime.tryParse('${n['created_at'] ?? ''}')),
                style: Theme.of(sheet).textTheme.bodySmall?.copyWith(color: goldText(sheet)),
              ),
              if ('${n['body'] ?? ''}'.isNotEmpty) ...[
                const SizedBox(height: 12),
                SelectableText(messages.tr('${n['body']}')),
              ],
              const SizedBox(height: 20),
              if (route != null)
                FilledButton(
                  key: const Key('notif-see'),
                  onPressed: () {
                    Navigator.pop(sheet);
                    context.push(route);
                  },
                  child: Text(n['kind'] == 'video_call' ? s.t('n_answer') : s.t('n_see')),
                ),
              if (site)
                OutlinedButton.icon(
                  onPressed: () {
                    Navigator.pop(sheet);
                    openOnSite(url);
                  },
                  icon: const Icon(Icons.open_in_new),
                  label: Text(s.t('openOnSite')),
                ),
              TextButton(onPressed: () => Navigator.pop(sheet), child: Text(s.t('n_close'))),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final unread = _items.where((n) => n['read_at'] == null).length;
    return Scaffold(
      appBar: AppBar(
        title: Text(s.t('n_title')),
        actions: [
          IconButton(
            tooltip: s.t('notifSettings'),
            icon: const Icon(Icons.tune),
            onPressed: () => context.push('/reglages-notifications'),
          ),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: () => _load(reset: true),
        child: ListView(
          padding: const EdgeInsets.symmetric(vertical: 8),
          children: [
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12),
              child: Wrap(
                spacing: 8,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  FilterChip(
                    key: const Key('notif-unread'),
                    label: Text(s.t('n_onlyUnread')),
                    selected: _onlyUnread,
                    onSelected: (v) {
                      setState(() => _onlyUnread = v);
                      unawaited(_load(reset: true));
                    },
                  ),
                  if (unread > 0)
                    TextButton.icon(
                      key: const Key('notif-all-read'),
                      onPressed: () => _markRead(null),
                      icon: const Icon(Icons.done_all),
                      label: Text(s.t('n_allRead')),
                    ),
                ],
              ),
            ),
            if (_error != null) ErrorState(_error!, onRetry: () => _load(reset: true)),
            if (_error == null && !_loading && _items.isEmpty)
              EmptyState(s.t('n_empty'), icon: Icons.notifications_none),
            for (final n in _items) _tile(context, n),
            if (_loading)
              const Padding(
                padding: EdgeInsets.all(16),
                child: Center(child: CircularProgressIndicator()),
              ),
            if (!_loading && _next != null)
              Padding(
                padding: const EdgeInsets.all(12),
                child: OutlinedButton(onPressed: () => _load(), child: Text(s.t('n_more'))),
              ),
          ],
        ),
      ),
    );
  }

  Widget _tile(BuildContext context, Map<String, dynamic> n) {
    final messages = AppScope.of(context).messages;
    final unread = n['read_at'] == null;
    final urgent = n['urgent'] == true;
    return ListTile(
      key: Key('notif-${n['id']}'),
      onTap: () => _open(n),
      leading: Icon(
        urgent ? Icons.priority_high : (unread ? Icons.circle : Icons.circle_outlined),
        size: urgent ? 24 : 12,
        color: urgent ? const Color(0xFFC62828) : (unread ? Brand.gold : Colors.grey),
      ),
      title: Text(
        messages.tr('${n['title'] ?? ''}'),
        style: TextStyle(fontWeight: unread ? FontWeight.w700 : FontWeight.w400),
      ),
      subtitle: Text(
        [
          if ('${n['body'] ?? ''}'.isNotEmpty) messages.tr('${n['body']}'),
          dateTime(context, DateTime.tryParse('${n['created_at'] ?? ''}')),
        ].join('\n'),
        maxLines: 3,
        overflow: TextOverflow.ellipsis,
      ),
      isThreeLine: true,
    );
  }
}
