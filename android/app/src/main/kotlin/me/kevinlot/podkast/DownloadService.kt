package me.kevinlot.podkast

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.app.Service
import android.content.Context
import android.content.Intent
import android.content.pm.ServiceInfo
import android.os.Build
import android.os.IBinder

/// A foreground service while episodes download: without it, Android 15
/// cuts the network of an app in the background (screen off), and the
/// downloads fail. The downloads themselves run in Dart (DownloadManager);
/// this service only shows "Downloading 3 episodes" and keeps the app in
/// the foreground. Started and stopped from Dart (DownloadKeepAlive).
class DownloadService : Service() {
    companion object {
        private const val CHANNEL_ID = "me.kevinlot.podkast.downloads"
        private const val EXTRA_COUNT = "count"
        private const val NOTIFICATION_ID = 2

        /// Starts the service, or updates its notification. Throws when
        /// Android refuses a foreground service (the app in the background).
        fun hold(context: Context, count: Int) {
            val intent = Intent(context, DownloadService::class.java)
                .putExtra(EXTRA_COUNT, count)
            if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O) {
                context.startService(intent)
                return
            }
            context.startForegroundService(intent)
        }

        fun release(context: Context) {
            context.stopService(Intent(context, DownloadService::class.java))
        }
    }

    override fun onBind(intent: Intent?): IBinder? = null

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        val count = intent?.getIntExtra(EXTRA_COUNT, 1) ?: 1
        val notification = notification(count)
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.Q) {
            startForeground(NOTIFICATION_ID, notification)
            return START_NOT_STICKY
        }
        startForeground(
            NOTIFICATION_ID,
            notification,
            ServiceInfo.FOREGROUND_SERVICE_TYPE_DATA_SYNC,
        )
        // Not started again after the app is killed: Dart shows the
        // downloads cut short as failed.
        return START_NOT_STICKY
    }

    /// Android 15 stops a dataSync service after 6 hours in a day: the
    /// downloads still running then go on while the app is in front.
    override fun onTimeout(startId: Int, fgsType: Int) {
        stopSelf()
    }

    private fun notification(count: Int): Notification {
        val text = if (count == 1) "Downloading 1 episode" else "Downloading $count episodes"
        val open = PendingIntent.getActivity(
            this,
            0,
            Intent(this, MainActivity::class.java),
            PendingIntent.FLAG_IMMUTABLE,
        )
        val builder = if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O) {
            @Suppress("DEPRECATION")
            Notification.Builder(this)
        } else {
            createChannel()
            Notification.Builder(this, CHANNEL_ID)
        }
        builder
            .setContentIntent(open)
            .setContentTitle(text)
            .setOngoing(true)
            .setSmallIcon(android.R.drawable.stat_sys_download)
            // The text shows on the lock screen: it says nothing private.
            .setVisibility(Notification.VISIBILITY_PUBLIC)
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
            // Shown at once: else Android waits 10 s, and short downloads
            // show no notification.
            builder.setForegroundServiceBehavior(Notification.FOREGROUND_SERVICE_IMMEDIATE)
        }
        return builder.build()
    }

    /// DEFAULT, not LOW: a LOW ("silent") notification is hidden on the
    /// lock screen. No sound and no vibration. See docs/notifications.md.
    private fun createChannel() {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O) return
        val channel = NotificationChannel(
            CHANNEL_ID,
            "Downloads",
            NotificationManager.IMPORTANCE_DEFAULT,
        )
        channel.enableVibration(false)
        channel.setSound(null, null)
        getSystemService(NotificationManager::class.java).createNotificationChannel(channel)
    }
}
