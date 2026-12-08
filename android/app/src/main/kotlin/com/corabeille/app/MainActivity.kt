package com.corabeille.app

import android.content.Intent
import android.net.Uri
import android.os.Build
import android.provider.Settings
import androidx.core.content.FileProvider
import io.flutter.embedding.android.FlutterFragmentActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.embedding.engine.FlutterEngineCache
import io.flutter.plugin.common.MethodChannel
import java.io.File

// FlutterFragmentActivity : nécessaire au déverrouillage par empreinte ou visage (local_auth).
// Canal « corabeille/maj » (08/12/2026) : mise à jour dans l'application. Le fichier officiel est
// téléchargé et vérifié (empreinte SHA-256) par l'application, puis l'installateur d'Android
// s'ouvre ; Android demande toujours la confirmation de la personne (aucune installation cachée).
class MainActivity : FlutterFragmentActivity() {
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "corabeille/maj")
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    // Dossier privé des téléchargements de mise à jour (vidé par Android si besoin).
                    "dossier" -> {
                        val dir = File(cacheDir, "maj")
                        dir.mkdirs()
                        result.success(dir.absolutePath)
                    }
                    // L'application peut-elle ouvrir l'installateur ? (réglage « Sources inconnues »)
                    "autorise" -> result.success(canInstall())
                    // Ouvre le réglage Android qui autorise CORABEILLE à installer ses mises à jour.
                    "reglage" -> {
                        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                            startActivity(
                                Intent(
                                    Settings.ACTION_MANAGE_UNKNOWN_APP_SOURCES,
                                    Uri.parse("package:$packageName"),
                                ),
                            )
                        }
                        result.success(true)
                    }
                    "installer" -> {
                        val path = call.argument<String>("chemin")
                        val file = path?.let { File(it) }
                        val dir = File(cacheDir, "maj").canonicalPath
                        if (file == null || !file.exists() ||
                            !file.canonicalPath.startsWith(dir + File.separator) ||
                            !file.name.endsWith(".apk")
                        ) {
                            result.error("fichier", "Fichier de mise à jour introuvable.", null)
                        } else if (!canInstall()) {
                            result.error("autorisation", "Autorisation d'installer requise.", null)
                        } else {
                            val uri = FileProvider.getUriForFile(this, "$packageName.maj", file)
                            val intent = Intent(Intent.ACTION_VIEW).apply {
                                setDataAndType(uri, "application/vnd.android.package-archive")
                                addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
                                addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                            }
                            startActivity(intent)
                            result.success(true)
                        }
                    }
                    else -> result.notImplemented()
                }
            }
    }

    // Bulle abeille sur tout le téléphone (flutter_overlay_window) : son moteur, créé au
    // démarrage de l'application, reçoit le canal « corabeille/bulle » qui rouvre CORABEILLE sur
    // la page touchée (com.corabeille.app://open/<page>, même liste que les raccourcis).
    override fun onResume() {
        super.onResume()
        val bubble = FlutterEngineCache.getInstance().get("myCachedEngine") ?: return
        val app = applicationContext
        MethodChannel(bubble.dartExecutor.binaryMessenger, "corabeille/bulle")
            .setMethodCallHandler { call, result ->
                if (call.method == "ouvrir") {
                    val page = call.argument<String>("page")
                        ?.takeIf { Regex("^[a-z-]{1,20}$").matches(it) } ?: "fil"
                    val intent = Intent(Intent.ACTION_VIEW, Uri.parse("com.corabeille.app://open/$page"))
                        .setPackage(app.packageName)
                        .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                    app.startActivity(intent)
                    result.success(true)
                } else {
                    result.notImplemented()
                }
            }
    }

    private fun canInstall(): Boolean =
        Build.VERSION.SDK_INT < Build.VERSION_CODES.O || packageManager.canRequestPackageInstalls()
}
