package nexus.federated.nexus

import android.Manifest
import android.content.Intent
import android.content.pm.PackageManager
import android.media.AudioAttributes
import android.media.Ringtone
import android.media.RingtoneManager
import android.os.Build
import android.os.Bundle
import android.view.View
import android.view.WindowInsets
import android.view.WindowInsetsAnimation
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

// TODO: Revert this commit once https://github.com/flutter/flutter/issues/191156 is fixed
class MainActivity: FlutterActivity() {
    private var bluetoothResult: MethodChannel.Result? = null
    private var ringtone: Ringtone? = null
    private var calls: MethodChannel? = null
    private var onHangUp: (() -> Unit)? = null

    override fun cleanUpFlutterEngine(flutterEngine: FlutterEngine) {
        super.cleanUpFlutterEngine(flutterEngine)
        // Unless another activity has set its own since
        if (CallService.onHangUp === onHangUp) CallService.onHangUp = null
        calls = null
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        val channel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "nexus/calls")
        calls = channel
        val hangUp = { channel.invokeMethod("hangUp", null) }
        onHangUp = hangUp
        CallService.onHangUp = hangUp
        channel.setMethodCallHandler { call, result ->
            when (call.method) {
                "requestBluetooth" -> requestBluetooth(result)
                "startService" -> {
                    CallService.start(
                        this,
                        call.argument<String>("room_name") ?: "",
                        call.argument<Boolean>("camera") == true,
                        call.argument<Boolean>("screen") == true,
                    ) { error ->
                        if (error == null) {
                            result.success(null)
                        } else {
                            result.error("startService", error.message, null)
                        }
                    }
                }
                "stopService" -> {
                    CallService.stop(this)
                    result.success(null)
                }
                "showWhenLocked" -> {
                    val show = call.arguments as Boolean
                    setShowWhenLocked(show)
                    setTurnScreenOn(show)
                    result.success(null)
                }
                "startRinging" -> {
                    startRinging()
                    result.success(null)
                }
                "stopRinging" -> {
                    stopRinging()
                    result.success(null)
                }
                else -> result.notImplemented()
            }
        }
    }

    private fun startRinging() {
        stopRinging()
        ringtone = RingtoneManager.getRingtone(this, RingtoneManager.getDefaultUri(RingtoneManager.TYPE_RINGTONE))?.apply {
            audioAttributes = AudioAttributes.Builder()
                .setUsage(AudioAttributes.USAGE_NOTIFICATION_RINGTONE)
                .setContentType(AudioAttributes.CONTENT_TYPE_SONIFICATION)
                .build()
            isLooping = true
            play()
        }
    }

    private fun stopRinging() {
        ringtone?.stop()
        ringtone = null
    }

    // Tapping the ongoing call's notification, which opens its room
    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        if (intent.action == CallService.ACTION_OPEN) calls?.invokeMethod("open", null)
    }

    override fun onDestroy() {
        stopRinging()
        super.onDestroy()
    }

    // Calls only use Bluetooth headsets with this permission, which on Android 12+ has to be
    // requested at runtime, and which flutter_webrtc doesn't request itself
    private fun requestBluetooth(result: MethodChannel.Result) {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.S ||
            checkSelfPermission(Manifest.permission.BLUETOOTH_CONNECT) == PackageManager.PERMISSION_GRANTED
        ) return result.success(true)
        bluetoothResult?.success(false)
        bluetoothResult = result
        requestPermissions(arrayOf(Manifest.permission.BLUETOOTH_CONNECT), BLUETOOTH_REQUEST)
    }

    override fun onRequestPermissionsResult(requestCode: Int, permissions: Array<String>, grantResults: IntArray) {
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)
        if (requestCode != BLUETOOTH_REQUEST) return
        bluetoothResult?.success(grantResults.firstOrNull() == PackageManager.PERMISSION_GRANTED)
        bluetoothResult = null
    }

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.R) return

        window.decorView.setWindowInsetsAnimationCallback(
            object : WindowInsetsAnimation.Callback(DISPATCH_MODE_CONTINUE_ON_SUBTREE) {
                override fun onProgress(
                    insets: WindowInsets,
                    runningAnimations: List<WindowInsetsAnimation>,
                ) = insets

                override fun onEnd(animation: WindowInsetsAnimation) {
                    if ((animation.typeMask and WindowInsets.Type.ime()) != 0) reapplyInsets()
                }
            },
        )
    }

    override fun onWindowFocusChanged(hasFocus: Boolean) {
        super.onWindowFocusChanged(hasFocus)
        if (hasFocus && Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) reapplyInsets()
    }

    // Posted so it runs after Flutter has applied any insets it deferred.
    private fun reapplyInsets() {
        val view = findViewById<View>(FLUTTER_VIEW_ID) ?: return
        view.post { view.requestApplyInsets() }
    }

    private companion object {
        const val BLUETOOTH_REQUEST = 7301
    }
}
