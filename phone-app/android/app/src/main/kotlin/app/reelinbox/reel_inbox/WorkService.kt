package app.reelinbox.reel_inbox

import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.Service
import android.content.Intent
import android.content.pm.ServiceInfo
import android.os.Build
import android.os.IBinder
import androidx.core.app.NotificationCompat
import androidx.core.app.ServiceCompat

/**
 * Keeps the app alive while it reads a reel and the person is back in Instagram. The reading itself
 * happens in lib/phone.dart. Android ends this after about three minutes; whatever is left then
 * continues when the app is opened again.
 */
class WorkService : Service() {
    override fun onBind(intent: Intent?): IBinder? = null

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        getSystemService(NotificationManager::class.java).createNotificationChannel(
            NotificationChannel(CHANNEL, "Reading in the background", NotificationManager.IMPORTANCE_LOW),
        )
        val note = NotificationCompat.Builder(this, CHANNEL)
            .setSmallIcon(R.drawable.ic_note)
            .setContentTitle(intent?.getStringExtra("title") ?: "Reel Inbox")
            .setProgress(0, 0, true)
            .setOngoing(true)
            .build()
        val type = if (Build.VERSION.SDK_INT >= 34) ServiceInfo.FOREGROUND_SERVICE_TYPE_SHORT_SERVICE else 0
        ServiceCompat.startForeground(this, 1, note, type)
        return START_NOT_STICKY
    }

    override fun onTimeout(startId: Int) = stopSelf()

    private companion object {
        const val CHANNEL = "working"
    }
}
