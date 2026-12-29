package nexus.federated.nexus

import android.content.Intent
import android.os.Bundle
import android.os.PowerManager
import android.view.View
import android.view.WindowInsets
import android.view.WindowInsetsAnimation
import io.flutter.embedding.android.FlutterActivity

// TODO: Revert keyboard stuff once https://github.com/flutter/flutter/issues/191156 is fixed
class MainActivity: FlutterActivity() {
    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        wakeForNotification(intent)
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

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        wakeForNotification(intent)
    }

    private fun wakeForNotification(intent: Intent) {
        if (intent.action != "SELECT_NOTIFICATION") return
        if (getSystemService(PowerManager::class.java).isInteractive) return
        setShowWhenLocked(true)
        setTurnScreenOn(true)
        window.decorView.post {
            setShowWhenLocked(false)
            setTurnScreenOn(false)
        }
    }

    override fun onWindowFocusChanged(hasFocus: Boolean) {
        super.onWindowFocusChanged(hasFocus)
        if (hasFocus) reapplyInsets()
    }

    // Posted so it runs after Flutter has applied any insets it deferred.
    private fun reapplyInsets() {
        val view = findViewById<View>(FLUTTER_VIEW_ID) ?: return
        view.post { view.requestApplyInsets() }
    }
}
