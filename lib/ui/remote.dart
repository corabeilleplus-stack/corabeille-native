// États communs des écrans reliés au serveur : chargement, vide, erreur, hors connexion et accès
// refusé. RemotePage occupe un écran, RemoteSection se pose dans un écran existant.
import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../api.dart';
import '../strings.dart';
import 'common.dart';

typedef RemoteLoad<T> = Future<T> Function(Api api);
typedef RemoteBuild<T> = List<Widget> Function(BuildContext context, T data, Future<void> Function() reload);

abstract class _Remote<T> extends StatefulWidget {
  const _Remote({
    super.key,
    required this.load,
    required this.builder,
    this.isEmpty,
    this.emptyText,
    this.emptyIcon = Icons.hive_outlined,
    this.every,
  });
  final RemoteLoad<T> load;
  final RemoteBuild<T> builder;
  final bool Function(T data)? isEmpty;

  /// Clé du texte affiché quand `isEmpty` répond oui.
  final String? emptyText;
  final IconData emptyIcon;

  /// Délai avant la lecture suivante, ou null pour ne pas relire.
  final Duration? Function(T data)? every;
}

abstract class _RemoteState<T, W extends _Remote<T>> extends State<W> {
  T? _data;
  Object? _error;
  bool _started = false;
  Timer? _timer;

  bool get _empty => _data != null && (widget.isEmpty?.call(_data as T) ?? false);

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_started) {
      _started = true;
      unawaited(_reload());
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  Future<void> _reload() async {
    _timer?.cancel();
    try {
      final d = await widget.load(AppScope.of(context).api);
      if (!mounted) return;
      setState(() => (_data = d, _error = null));
    } catch (e) {
      if (!mounted) return;
      setState(() => _error = e);
    }
    final d = _data;
    final wait = d == null ? null : widget.every?.call(d);
    if (wait != null) _timer = Timer(wait, () => unawaited(_reload()));
  }

  void _retry() {
    setState(() => _error = null);
    unawaited(_reload());
  }

  List<Widget> _content(BuildContext context) => [
    if (_error != null) StaleNotice(_error!, onRetry: _retry),
    if (_empty && widget is RemoteSection<T> && widget.emptyText == null)
      const SizedBox.shrink()
    else if (_empty)
      Center(child: EmptyState(S.of(context).t(widget.emptyText ?? 'rs_empty'), icon: widget.emptyIcon))
    else
      ...widget.builder(context, _data as T, _reload),
  ];
}

/// Corps d'un écran complet, avec « tirer pour actualiser ».
class RemotePage<T> extends _Remote<T> {
  const RemotePage({
    super.key,
    required super.load,
    required super.builder,
    super.isEmpty,
    super.emptyText,
    super.emptyIcon,
    super.every,
  });
  @override
  State<RemotePage<T>> createState() => _RemotePageState<T>();
}

class _RemotePageState<T> extends _RemoteState<T, RemotePage<T>> {
  @override
  Widget build(BuildContext context) {
    if (_data == null) {
      return Center(
        child: _error == null
            ? CircularProgressIndicator(semanticsLabel: S.of(context).t('rs_loading'))
            : SingleChildScrollView(child: ErrorState(_error!, onRetry: _retry)),
      );
    }
    return RefreshIndicator(
      onRefresh: _reload,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 32),
        children: _content(context),
      ),
    );
  }
}

/// Bloc d'un écran existant. `quiet` : rien n'est affiché tant que le serveur n'a pas répondu, et
/// un refus d'accès masque le bloc ; une panne reste annoncée. Vide sans `emptyText` : rien.
class RemoteSection<T> extends _Remote<T> {
  const RemoteSection({
    super.key,
    required super.load,
    required super.builder,
    super.isEmpty,
    super.emptyText,
    super.emptyIcon,
    super.every,
    this.quiet = true,
  });
  final bool quiet;
  @override
  State<RemoteSection<T>> createState() => _RemoteSectionState<T>();
}

class _RemoteSectionState<T> extends _RemoteState<T, RemoteSection<T>> {
  @override
  Widget build(BuildContext context) {
    final e = _error;
    if (_data == null) {
      if (e == null) return widget.quiet ? const SizedBox.shrink() : const LinearProgressIndicator();
      if (widget.quiet && e is ApiError && const {401, 403, 404}.contains(e.status)) return const SizedBox.shrink();
      return StaleNotice(e, onRetry: _retry);
    }
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: _content(context));
  }
}

/// Ligne d'avertissement : la dernière lecture a échoué, ce qui est déjà affiché reste visible.
class StaleNotice extends StatelessWidget {
  const StaleNotice(this.error, {super.key, required this.onRetry});
  final Object error;
  final VoidCallback onRetry;
  @override
  Widget build(BuildContext context) => Semantics(
    liveRegion: true,
    child: Card(
      child: ListTile(
        leading: Icon(errorIcon(error)),
        title: Text(errorText(context, error)),
        trailing: TextButton(onPressed: onRetry, child: Text(S.of(context).t('retry'))),
      ),
    ),
  );
}

/// Lance une action, annonce le résultat et répond vrai si le serveur a accepté.
Future<bool> runAction(BuildContext context, Future<dynamic> Function(Api api) action, {String? done}) async {
  final api = AppScope.of(context).api;
  final bar = ScaffoldMessenger.of(context);
  try {
    await action(api);
    if (done != null) bar.showSnackBar(SnackBar(content: Text(done)));
    return true;
  } catch (e) {
    if (context.mounted) bar.showSnackBar(SnackBar(content: Text(errorText(context, e))));
    return false;
  }
}

enum ActionStyle { filled, outlined, text }

/// Bouton bloqué pendant que son action est en cours.
class ActionButton extends StatefulWidget {
  const ActionButton({super.key, required this.label, required this.onPressed, this.icon, this.style = ActionStyle.outlined});
  final String label;
  final Future<void> Function()? onPressed;
  final IconData? icon;
  final ActionStyle style;
  @override
  State<ActionButton> createState() => _ActionButtonState();
}

class _ActionButtonState extends State<ActionButton> {
  bool _busy = false;

  Future<void> _run() async {
    setState(() => _busy = true);
    try {
      await widget.onPressed!();
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final tap = _busy || widget.onPressed == null ? null : () => unawaited(_run());
    final icon = _busy
        ? const SizedBox.square(dimension: 18, child: CircularProgressIndicator(strokeWidth: 2))
        : widget.icon == null
            ? null
            : Icon(widget.icon);
    final label = Text(widget.label);
    return switch (widget.style) {
      ActionStyle.filled => FilledButton.icon(onPressed: tap, icon: icon, label: label),
      ActionStyle.outlined => OutlinedButton.icon(onPressed: tap, icon: icon, label: label),
      ActionStyle.text => TextButton.icon(onPressed: tap, icon: icon, label: label),
    };
  }
}
