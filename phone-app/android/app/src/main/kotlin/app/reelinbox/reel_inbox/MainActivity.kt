package app.reelinbox.reel_inbox

import android.content.ContentResolver
import android.content.Intent
import android.net.Uri
import android.view.WindowManager
import android.widget.Toast
import androidx.core.content.ContextCompat
import androidx.core.content.IntentCompat
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.io.File
import kotlin.concurrent.thread

/**
 * Hands shared text, shared videos and pairing links to the Flutter side (lib/incoming.dart), and does
 * the few things only Android can do for it (lib/host.dart).
 */
class MainActivity : FlutterActivity() {
    private var channel: MethodChannel? = null
    private var waiting: Map<String, String>? = null
    private var listening = false

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        channel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "reel_inbox/incoming")
        channel?.setMethodCallHandler { call, result ->
            if (call.method == "take") {
                listening = true
                result.success(waiting)
                waiting = null
            } else {
                result.notImplemented()
            }
        }
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "reel_inbox/phone")
            .setMethodCallHandler { call, result ->
                // Android may refuse, for example to start work while the app is not visible.
                runCatching { help(call) }.fold(result::success) { result.error("refused", it.message, null) }
            }
        // Reopening from the recent apps list repeats the old intent; do not share twice.
        val reopened = intent.flags and Intent.FLAG_ACTIVITY_LAUNCHED_FROM_HISTORY != 0
        if (!reopened) receive(intent)
    }

    private fun help(call: MethodCall): Any? {
        val work = Intent(this, WorkService::class.java)
        when (call.method) {
            "hold" -> ContextCompat.startForegroundService(this, work.putExtra("title", call.arguments as String))
            "release" -> stopService(work)
            "leave" -> moveTaskToBack(true)
            "awake" -> {
                val flag = WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON
                if (call.arguments == true) window.addFlags(flag) else window.clearFlags(flag)
            }
            "widget" -> ReelWidget.show(this, call.argument<String>("title")!!, call.argument<List<String>>("reels")!!)
        }
        return null
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        receive(intent)
    }

    private fun receive(intent: Intent) {
        if (intent.action == Intent.ACTION_SEND && intent.type?.startsWith("video/") == true) {
            val video = IntentCompat.getParcelableExtra(intent, Intent.EXTRA_STREAM, Uri::class.java)
            // Only what another app offers; never a path, which could point into our own files.
            if (video?.scheme == ContentResolver.SCHEME_CONTENT) copy(video)
            return
        }
        val text = when (intent.action) {
            Intent.ACTION_SEND -> intent.getStringExtra(Intent.EXTRA_TEXT)
            Intent.ACTION_VIEW -> intent.dataString
            else -> null
        }
        if (text != null) deliver(mapOf("text" to text))
    }

    /** The other app's permission to read ends with this screen, so keep a copy. */
    private fun copy(video: Uri) = thread {
        val file = File(cacheDir, "shared_${System.currentTimeMillis()}.mp4")
        val copied = runCatching {
            contentResolver.openInputStream(video)!!.use { from -> file.outputStream().use(from::copyTo) }
        }
        if (copied.isFailure) file.delete()
        runOnUiThread {
            if (copied.isSuccess) deliver(mapOf("video" to file.path))
            else Toast.makeText(this, "Reel Inbox could not open this video.", Toast.LENGTH_LONG).show()
        }
    }

    private fun deliver(arrived: Map<String, String>) {
        if (listening) channel?.invokeMethod("incoming", arrived) else waiting = arrived
    }
}
