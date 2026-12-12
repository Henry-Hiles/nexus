package nexus.federated.nexus

import android.Manifest
import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.app.Service
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.content.pm.ServiceInfo
import android.os.Build
import android.os.IBinder

// Keeps calls going in the background: Android silences the microphone and camera of backgrounded
// apps without a foreground service of their type, and may kill the app.
class CallService : Service() {
    override fun onBind(intent: Intent?): IBinder? = null

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        if (intent?.action == ACTION_HANG_UP) {
            onHangUp?.invoke()
            // Even if Flutter isn't there to stop it
            stopSelf()
            return START_NOT_STICKY
        }

        val manager = getSystemService(NotificationManager::class.java)
        manager.createNotificationChannel(
            NotificationChannel(CHANNEL_ID, "Ongoing calls", NotificationManager.IMPORTANCE_LOW),
        )
        val open = PendingIntent.getActivity(
            this,
            0,
            Intent(this, MainActivity::class.java).setAction(ACTION_OPEN).addFlags(Intent.FLAG_ACTIVITY_SINGLE_TOP),
            PendingIntent.FLAG_IMMUTABLE,
        )
        val hangUp = PendingIntent.getService(
            this,
            0,
            Intent(this, CallService::class.java).setAction(ACTION_HANG_UP),
            PendingIntent.FLAG_IMMUTABLE,
        )
        val notification = Notification.Builder(this, CHANNEL_ID)
            .setSmallIcon(R.drawable.ic_launcher_monochrome)
            .setContentTitle("In a call")
            .setContentText(intent?.getStringExtra(EXTRA_ROOM_NAME))
            .setContentIntent(open)
            .setOngoing(true)
            .setCategory(Notification.CATEGORY_CALL)
            .addAction(Notification.Action.Builder(null, "Hang up", hangUp).build())
            .build()

        val started = onStarted
        onStarted = null
        try {
            startForeground(
                NOTIFICATION_ID,
                notification,
                serviceType(
                    intent?.getBooleanExtra(EXTRA_CAMERA, false) == true,
                    intent?.getBooleanExtra(EXTRA_SCREEN, false) == true,
                ),
            )
        } catch (error: Exception) {
            started?.invoke(error)
            return START_NOT_STICKY
        }
        started?.invoke(null)
        return START_NOT_STICKY
    }

    // Only types whose permission was granted are allowed, so without any, the call still
    // plays in the background. Screen sharing is only started once the user has agreed to it.
    private fun serviceType(camera: Boolean, screen: Boolean): Int {
        fun granted(permission: String) = checkSelfPermission(permission) == PackageManager.PERMISSION_GRANTED
        var type = 0
        if (granted(Manifest.permission.RECORD_AUDIO)) type = type or ServiceInfo.FOREGROUND_SERVICE_TYPE_MICROPHONE
        if (camera && granted(Manifest.permission.CAMERA)) type = type or ServiceInfo.FOREGROUND_SERVICE_TYPE_CAMERA
        if (screen) type = type or ServiceInfo.FOREGROUND_SERVICE_TYPE_MEDIA_PROJECTION
        return if (type == 0) ServiceInfo.FOREGROUND_SERVICE_TYPE_MEDIA_PLAYBACK else type
    }

    override fun onDestroy() {
        stopForeground(STOP_FOREGROUND_REMOVE)
        super.onDestroy()
    }

    companion object {
        private const val CHANNEL_ID = "ongoing_calls"
        private const val NOTIFICATION_ID = 7302
        private const val ACTION_HANG_UP = "nexus.federated.nexus.HANG_UP"
        const val ACTION_OPEN = "nexus.federated.nexus.OPEN_CALL"
        private const val EXTRA_ROOM_NAME = "room_name"
        private const val EXTRA_CAMERA = "camera"
        private const val EXTRA_SCREEN = "screen"

        // Set by MainActivity, to pass the buttons on to Flutter
        var onHangUp: (() -> Unit)? = null

        private var onStarted: ((Exception?) -> Unit)? = null

        // Starts the service, or updates it if it's running, like when the camera's turned on. It only
        // runs as a foreground service of its new types once onStartCommand does, which [started] waits
        // for, as capturing the screen fails before then.
        fun start(context: Context, roomName: String, camera: Boolean, screen: Boolean, started: (Exception?) -> Unit) {
            onStarted?.invoke(null)
            onStarted = started
            context.startForegroundService(
                Intent(context, CallService::class.java)
                    .putExtra(EXTRA_ROOM_NAME, roomName)
                    .putExtra(EXTRA_CAMERA, camera)
                    .putExtra(EXTRA_SCREEN, screen),
            )
        }

        fun stop(context: Context) {
            context.stopService(Intent(context, CallService::class.java))
        }
    }
}
