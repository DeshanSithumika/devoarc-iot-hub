package lk.devoarc.iothub

import android.os.Handler
import android.os.Looper
import io.flutter.plugin.common.EventChannel

/** Shared state between the notification listener service and the Flutter channels. Main-thread delivery only. */
object OrbitBridge {
    private val main = Handler(Looper.getMainLooper())
    @Volatile var mediaSink: EventChannel.EventSink? = null
    @Volatile var notifSink: EventChannel.EventSink? = null
    @Volatile var lastMedia: Map<String, Any> = emptyMap()
    @Volatile var lastNotif: Map<String, Any> = emptyMap()

    // forwarding policy, set from Dart (privacy defaults: enabled = false, preview = false)
    @Volatile var forwardingEnabled = false
    @Volatile var previewEnabled = false
    @Volatile var allowListMode = false
    @Volatile var allowedPackages: Set<String> = emptySet()
    /** packages that posted notifications since start (for the per-app filter UI); labels only, no content */
    val seenApps = java.util.concurrent.ConcurrentHashMap<String, String>()

    fun emitMedia(m: Map<String, Any>) { lastMedia = m; main.post { mediaSink?.success(m) } }
    fun emitNotif(m: Map<String, Any>) { lastNotif = m; main.post { notifSink?.success(m) } }
}
