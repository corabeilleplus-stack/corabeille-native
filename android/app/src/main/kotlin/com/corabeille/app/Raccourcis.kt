// Raccourcis hors de l'application (propriétaire, 08/12/2026) : tuile « Urgence abeilles » du
// volet des réglages rapides et widget d'écran d'accueil. Les deux ouvrent l'application par un
// lien interne com.corabeille.app://open/<page>, lu par lib/core/shortcuts.dart.
package com.corabeille.app

import android.app.PendingIntent
import android.appwidget.AppWidgetManager
import android.appwidget.AppWidgetProvider
import android.content.Context
import android.content.Intent
import android.net.Uri
import android.os.Build
import android.service.quicksettings.Tile
import android.service.quicksettings.TileService
import android.widget.RemoteViews

internal fun openIntent(context: Context, page: String): Intent =
    Intent(Intent.ACTION_VIEW, Uri.parse("com.corabeille.app://open/$page"))
        .setPackage(context.packageName)
        .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_SINGLE_TOP)

internal fun openPending(context: Context, page: String, code: Int): PendingIntent =
    PendingIntent.getActivity(
        context,
        code,
        openIntent(context, page),
        PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
    )

class BeeTileService : TileService() {
    override fun onStartListening() {
        qsTile?.apply {
            state = Tile.STATE_INACTIVE
            label = getString(R.string.tile_bee)
            updateTile()
        }
    }

    override fun onClick() {
        if (Build.VERSION.SDK_INT >= 34) {
            startActivityAndCollapse(openPending(this, "urgence", 1))
        } else {
            @Suppress("DEPRECATION", "StartActivityAndCollapseDeprecated")
            startActivityAndCollapse(openIntent(this, "urgence"))
        }
    }
}

class BeeWidget : AppWidgetProvider() {
    override fun onUpdate(context: Context, manager: AppWidgetManager, ids: IntArray) {
        for (id in ids) {
            val views = RemoteViews(context.packageName, R.layout.widget_bee).apply {
                setOnClickPendingIntent(R.id.widget_urgence, openPending(context, "urgence", 10))
                setOnClickPendingIntent(R.id.widget_boutique, openPending(context, "boutique", 11))
                setOnClickPendingIntent(R.id.widget_panier, openPending(context, "panier", 12))
                setOnClickPendingIntent(R.id.widget_moi, openPending(context, "moi", 13))
                setOnClickPendingIntent(R.id.widget_scan, openPending(context, "scanner", 14))
            }
            manager.updateAppWidget(id, views)
        }
    }
}
