package app.berightbeside.brb

import android.app.NotificationChannel
import android.app.NotificationManager
import android.os.Build
import android.os.Bundle
import io.flutter.embedding.android.FlutterActivity

class MainActivity : FlutterActivity() {
    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        ensureHighPriorityNotificationChannel()
    }

    private fun ensureHighPriorityNotificationChannel() {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            val channel = NotificationChannel(
                "brb_checkins",
                "Kabar & Pengingat brb!",
                NotificationManager.IMPORTANCE_HIGH
            ).apply {
                description = "Notifikasi kabar cepat, status sibuk, dan pengingat lembut dari pasangan."
                enableVibration(true)
            }
            val manager = getSystemService(NotificationManager::class.java)
            manager?.createNotificationChannel(channel)
        }
    }
}
