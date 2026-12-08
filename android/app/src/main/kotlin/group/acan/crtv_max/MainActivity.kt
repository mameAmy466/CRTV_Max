package group.acan.crtv_max

import android.app.PendingIntent
import android.content.Intent
import android.os.Build
import android.util.Log
import com.ryanheise.audioservice.AudioServiceActivity

/// Activité partagée avec le service audio : la radio continue quand on quitte l'application.
class MainActivity : AudioServiceActivity() {

    override fun onResume() {
        super.onResume()
        linkMediaSessionToApp()
    }

    override fun onPause() {
        linkMediaSessionToApp()
        super.onPause()
    }

    /**
     * Carte « En cours de lecture » du téléviseur (et notification) : un clic doit rouvrir
     * l'application. On pose sur la session média du service audio la même ouverture que
     * l'icône du lanceur (MAIN + LEANBACK_LAUNCHER), qui fonctionne sur tous les lanceurs TV.
     */
    private fun linkMediaSessionToApp() {
        try {
            val launch = packageManager.getLeanbackLaunchIntentForPackage(packageName)
                ?: packageManager.getLaunchIntentForPackage(packageName)
                ?: Intent(this, MainActivity::class.java).setAction(Intent.ACTION_MAIN)
            launch.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_RESET_TASK_IF_NEEDED)
            var flags = PendingIntent.FLAG_UPDATE_CURRENT
            if (Build.VERSION.SDK_INT >= 23) flags = flags or PendingIntent.FLAG_IMMUTABLE
            val pending = PendingIntent.getActivity(this, 1001, launch, flags)

            val service = Class.forName("com.ryanheise.audioservice.AudioService")
            val instanceField = service.getDeclaredField("instance").apply { isAccessible = true }
            val instance = instanceField.get(null) ?: return
            // Ouverture utilisée par la notification et par la session média.
            service.getDeclaredField("contentIntent").apply { isAccessible = true }.set(null, pending)
            val session = service.getDeclaredField("mediaSession").apply { isAccessible = true }.get(instance)
            session?.javaClass?.getMethod("setSessionActivity", PendingIntent::class.java)?.invoke(session, pending)
        } catch (e: Throwable) {
            Log.w("CRTV", "Session média : ouverture de l'app non liée", e)
        }
    }
}
