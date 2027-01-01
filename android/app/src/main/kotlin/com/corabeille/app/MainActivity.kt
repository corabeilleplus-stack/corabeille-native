package com.corabeille.app

import android.app.PictureInPictureParams
import android.content.Intent
import android.content.res.Configuration
import android.util.Rational
import android.net.Uri
import android.os.Build
import android.provider.Settings
import android.speech.RecognizerIntent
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
    private var voiceResult: MethodChannel.Result? = null

    // « Partager vers CORABEILLE » : dernier texte reçu d'une autre application, lu une fois.
    private var shared: String? = null
    private var shareChannel: MethodChannel? = null

    private fun takeShare(intent: Intent?) {
        if (intent?.action != Intent.ACTION_SEND || intent.type?.startsWith("text/") != true) return
        val text = intent.getStringExtra(Intent.EXTRA_TEXT)?.trim()?.take(2000)
        if (text.isNullOrEmpty()) return
        shared = text
        shareChannel?.invokeMethod("recu", null)
    }

    override fun onCreate(savedInstanceState: android.os.Bundle?) {
        super.onCreate(savedInstanceState)
        takeShare(intent)
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        takeShare(intent)
    }
    private val voiceRequest = 4711

    // Image flottante (09/12/2026, module video_player approuvé) : canal « corabeille/pip ».
    // L'application dit quand une vidéo est en lecture (auto) ; en quittant l'application, la
    // vidéo continue dans une petite fenêtre au-dessus des autres applications.
    private var pipChannel: MethodChannel? = null
    private var pipAuto = false
    private var pipRatio = Rational(16, 9)

    private fun pipParams(): PictureInPictureParams? {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O) return null
        val b = PictureInPictureParams.Builder().setAspectRatio(pipRatio)
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) b.setAutoEnterEnabled(pipAuto).setSeamlessResizeEnabled(true)
        return b.build()
    }

    private fun pipSupported(): Boolean =
        Build.VERSION.SDK_INT >= Build.VERSION_CODES.O &&
            packageManager.hasSystemFeature(android.content.pm.PackageManager.FEATURE_PICTURE_IN_PICTURE)

    private fun enterPip(): Boolean {
        if (!pipSupported()) return false
        return try { enterPictureInPictureMode(pipParams()!!) } catch (_: Exception) { false }
    }

    override fun onUserLeaveHint() {
        super.onUserLeaveHint()
        // Android 12+ entre tout seul (setAutoEnterEnabled) ; avant, on le demande ici.
        if (pipAuto && Build.VERSION.SDK_INT < Build.VERSION_CODES.S) enterPip()
    }

    override fun onPictureInPictureModeChanged(inPip: Boolean, newConfig: Configuration) {
        super.onPictureInPictureModeChanged(inPip, newConfig)
        pipChannel?.invokeMethod("change", inPip)
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        pipChannel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "corabeille/pip")
            .also { ch ->
                ch.setMethodCallHandler { call, result ->
                    when (call.method) {
                        "possible" -> result.success(pipSupported())
                        "entrer" -> result.success(enterPip())
                        "auto" -> {
                            pipAuto = call.argument<Boolean>("actif") == true
                            val w = call.argument<Int>("largeur") ?: 16
                            val h = call.argument<Int>("hauteur") ?: 9
                            // Android refuse un rapport hors de 1:2,39 à 2,39:1.
                            if (w > 0 && h > 0) {
                                val r = w.toDouble() / h
                                pipRatio = if (r in 0.42..2.39) Rational(w, h) else Rational(16, 9)
                            }
                            if (pipSupported()) pipParams()?.let { setPictureInPictureParams(it) }
                            result.success(true)
                        }
                        else -> result.notImplemented()
                    }
                }
            }
        // Canal « corabeille/appareil » : télévision (Android TV, Google TV, Fire TV) ou non.
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "corabeille/appareil")
            .setMethodCallHandler { call, result ->
                if (call.method == "television") result.success(isTelevision()) else result.notImplemented()
            }
        shareChannel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "corabeille/partage")
            .also { ch ->
                ch.setMethodCallHandler { call, result ->
                    if (call.method == "lire") {
                        result.success(shared)
                        shared = null
                    } else {
                        result.notImplemented()
                    }
                }
            }
        // Canal « corabeille/voix » : commande vocale par la reconnaissance vocale d'Android
        // (fenêtre du système, aucune autorisation micro demandée par CORABEILLE) ; seul le texte
        // reconnu revient à l'application.
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "corabeille/voix")
            .setMethodCallHandler { call, result ->
                if (call.method != "ecouter") {
                    result.notImplemented()
                    return@setMethodCallHandler
                }
                val intent = Intent(RecognizerIntent.ACTION_RECOGNIZE_SPEECH).apply {
                    putExtra(RecognizerIntent.EXTRA_LANGUAGE_MODEL, RecognizerIntent.LANGUAGE_MODEL_FREE_FORM)
                    putExtra(RecognizerIntent.EXTRA_LANGUAGE, call.argument<String>("langue") ?: "fr-FR")
                    putExtra(RecognizerIntent.EXTRA_PROMPT, "CORABEILLE")
                    putExtra(RecognizerIntent.EXTRA_MAX_RESULTS, 1)
                }
                if (intent.resolveActivity(packageManager) == null) {
                    result.error("indisponible", "Reconnaissance vocale absente.", null)
                    return@setMethodCallHandler
                }
                voiceResult?.success(null)
                voiceResult = result
                @Suppress("DEPRECATION")
                startActivityForResult(intent, voiceRequest)
            }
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
                            try {
                                startActivity(
                                    Intent(
                                        Settings.ACTION_MANAGE_UNKNOWN_APP_SOURCES,
                                        Uri.parse("package:$packageName"),
                                    ),
                                )
                            } catch (_: android.content.ActivityNotFoundException) {
                                // Certaines télévisions n'ont pas cet écran : réglages généraux.
                                startActivity(Intent(Settings.ACTION_SETTINGS))
                            }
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

    @Deprecated("startActivityForResult : suffisant pour la fenêtre vocale du système")
    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        @Suppress("DEPRECATION")
        super.onActivityResult(requestCode, resultCode, data)
        if (requestCode != voiceRequest) return
        val text = if (resultCode == RESULT_OK) {
            data?.getStringArrayListExtra(RecognizerIntent.EXTRA_RESULTS)?.firstOrNull()
        } else {
            null
        }
        voiceResult?.success(text)
        voiceResult = null
    }

    private fun isTelevision(): Boolean {
        val mode = resources.configuration.uiMode and Configuration.UI_MODE_TYPE_MASK
        return mode == Configuration.UI_MODE_TYPE_TELEVISION ||
            packageManager.hasSystemFeature(android.content.pm.PackageManager.FEATURE_LEANBACK) ||
            packageManager.hasSystemFeature("amazon.hardware.fire_tv")
    }

    private fun canInstall(): Boolean =
        Build.VERSION.SDK_INT < Build.VERSION_CODES.O || packageManager.canRequestPackageInstalls()
}
