// Bandeau « Nouvelle version disponible » et action « Mettre à jour ».
import 'package:material_ui/material_ui.dart';

import '../core/updates.dart';
import '../strings.dart';
import '../theme.dart';

class UpdateBanner extends StatelessWidget {
  const UpdateBanner({super.key});

  @override
  Widget build(BuildContext context) {
    final u = UpdateScope.maybeOf(context);
    if (u == null || !u.showBanner) return const SizedBox.shrink();
    final s = S.of(context);
    final theme = Theme.of(context);
    return Material(
      color: Brand.gold,
      child: SafeArea(
        bottom: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 8, 8),
          // Revue des écrans (29/12/2026) : sur un écran étroit, les boutons passent sous le texte
          // au lieu de pousser le bandeau hors de l'écran.
          child: LayoutBuilder(
            builder: (context, box) {
              final buttons = <Widget>[
                if (!u.busy)
                  TextButton(
                    onPressed: u.dismiss,
                    style: TextButton.styleFrom(foregroundColor: Brand.black),
                    child: Text(s.t('later')),
                  ),
                if (!u.busy)
                  FilledButton(
                    key: const Key('update-now'),
                    style: FilledButton.styleFrom(
                      backgroundColor: Brand.black,
                      foregroundColor: Brand.wax,
                    ),
                    onPressed: () => runUpdate(context, u),
                    child: Text(s.t('updateNow')),
                  ),
              ];
              final head = Row(
                children: [
                  const Icon(Icons.system_update, color: Brand.black),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          _label(s, u),
                          key: const Key('update-label'),
                          style: theme.textTheme.bodyMedium?.copyWith(
                            color: Brand.black,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        if (u.busy) ...[
                          const SizedBox(height: 6),
                          LinearProgressIndicator(
                            value: u.progress,
                            color: Brand.black,
                            backgroundColor: Brand.wax,
                          ),
                        ],
                      ],
                    ),
                  ),
                  if (box.maxWidth >= 420) ...buttons,
                ],
              );
              if (box.maxWidth >= 420 || buttons.isEmpty) return head;
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                mainAxisSize: MainAxisSize.min,
                children: [
                  head,
                  Wrap(alignment: WrapAlignment.end, spacing: 8, children: buttons),
                ],
              );
            },
          ),
        ),
      ),
    );
  }
}

String _label(S s, Updates u) => switch (u.phase) {
  UpdatePhase.downloading => s.t('updateDownloading', {
    'p': u.progress == null ? '…' : '${(u.progress! * 100).round()} %',
  }),
  UpdatePhase.verifying => s.t('updateVerifying'),
  UpdatePhase.needPermission => s.t('updatePermission'),
  UpdatePhase.ready => s.t('updateReady'),
  UpdatePhase.failed => s.t('updateInstallFailed'),
  UpdatePhase.idle => s.t('updateAvailable', {'v': u.available!.version}),
};

Future<void> runUpdate(BuildContext context, Updates u) async {
  final s = S.of(context);
  final messenger = ScaffoldMessenger.maybeOf(context);
  final inApp = u.inApp;
  final ok = await u.install();
  // « idle » : l'installateur n'a pas pu s'ouvrir, le navigateur a pris le relais.
  if (inApp && u.phase != UpdatePhase.idle) {
    if (!ok) {
      messenger?.showSnackBar(SnackBar(content: Text(s.t('updateInstallFailed'))));
    }
    return;
  }
  messenger?.showSnackBar(
    SnackBar(content: Text(s.t(ok ? 'updateHint' : 'updateOpenFailed'))),
  );
}

/// Ligne « Rechercher une mise à jour » (À propos).
class UpdateTile extends StatelessWidget {
  const UpdateTile({super.key});

  @override
  Widget build(BuildContext context) {
    final u = UpdateScope.maybeOf(context);
    final s = S.of(context);
    if (u == null) return const SizedBox.shrink();
    if (!u.supported) {
      return ListTile(
        leading: const Icon(Icons.system_update_alt),
        title: Text(s.t('updateStore')),
      );
    }
    final a = u.available;
    return ListTile(
      key: const Key('check-update'),
      leading: u.checking
          ? const SizedBox(
              width: 24,
              height: 24,
              child: CircularProgressIndicator(strokeWidth: 2),
            )
          : const Icon(Icons.system_update_alt),
      title: Text(
        a != null
            ? s.t('updateAvailable', {'v': a.version})
            : s.t('checkUpdate'),
      ),
      trailing: a != null
          ? FilledButton(
              onPressed: () => runUpdate(context, u),
              child: Text(s.t('updateNow')),
            )
          : null,
      onTap: u.checking
          ? null
          : () async {
              final messenger = ScaffoldMessenger.maybeOf(context);
              try {
                final found = await u.check();
                if (!found) {
                  messenger?.showSnackBar(
                    SnackBar(content: Text(s.t('upToDate'))),
                  );
                }
              } catch (_) {
                messenger?.showSnackBar(
                  SnackBar(content: Text(s.t('updateFailed'))),
                );
              }
            },
    );
  }
}
