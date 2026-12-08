package group.acan.crtv_max

import android.content.Intent
import android.net.Uri
import android.os.Build
import android.provider.Settings
import com.ryanheise.audioservice.AudioServiceActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

/// Activité partagée avec le service audio : la radio continue quand on quitte l'application.
///
/// Canal « crtv/overlay » : autorisation « Afficher par-dessus les autres applications ».
/// Sans elle, Android (10+) bloque l'ouverture de l'application depuis la carte
/// « En cours de lecture » du téléviseur (démarrage d'activité en arrière-plan).
class MainActivity : AudioServiceActivity() {

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "crtv/overlay").setMethodCallHandler { call, result ->
            when (call.method) {
                "granted" -> result.success(canOpenFromBackground())
                "request" -> result.success(openOverlaySettings())
                else -> result.notImplemented()
            }
        }
    }

    private fun canOpenFromBackground(): Boolean =
        Build.VERSION.SDK_INT < Build.VERSION_CODES.Q || Settings.canDrawOverlays(this)

    /** Ouvre l'écran de réglage de l'autorisation ; false si le téléviseur n'en a pas. */
    private fun openOverlaySettings(): Boolean {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.M) return false
        val intents = listOf(
            Intent(Settings.ACTION_MANAGE_OVERLAY_PERMISSION, Uri.parse("package:$packageName")),
            Intent(Settings.ACTION_MANAGE_OVERLAY_PERMISSION),
        )
        for (i in intents) {
            try {
                startActivity(i)
                return true
            } catch (_: Exception) {
            }
        }
        return false
    }
}
