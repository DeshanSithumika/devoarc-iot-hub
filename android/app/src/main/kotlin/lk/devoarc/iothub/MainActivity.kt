package lk.devoarc.iothub

import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.net.ConnectivityManager
import android.net.Network
import android.net.NetworkCapabilities
import android.net.NetworkRequest
import android.net.Uri
import android.net.wifi.WifiNetworkSpecifier
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.provider.Settings
import android.service.notification.NotificationListenerService
import androidx.core.app.NotificationManagerCompat
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodChannel

/**
 * DevoArc IoT Hub host activity. Registers the platform channels used by product modules:
 *  - OrbitDrive: `lk.devoarc.orbitdrive/native|media|notifications` (notification + media-session access)
 *  - BodyCam:    `devoarc/network` (join the camera's own Wi-Fi, bind app traffic to it)
 * Channel names and methods are unchanged from the stand-alone apps.
 */
class MainActivity : FlutterActivity() {

    // ------------------------------------------------------------------ OrbitDrive
    private fun listenerGranted() = NotificationManagerCompat.getEnabledListenerPackages(this).contains(packageName)

    /** Android does not always bind a notification listener again after reinstall/update or a process kill. */
    private fun rebindListener() {
        if (listenerGranted() && OrbitNotificationListener.instance == null) {
            try {
                NotificationListenerService.requestRebind(ComponentName(this, OrbitNotificationListener::class.java))
            } catch (e: Exception) { /* not granted / OEM restriction */ }
        }
    }

    override fun onResume() {
        super.onResume()
        rebindListener()
    }

    // ------------------------------------------------------------------ BodyCam
    private val cm by lazy { getSystemService(Context.CONNECTIVITY_SERVICE) as ConnectivityManager }

    // Network obtained through WifiNetworkSpecifier (the camera's own Wi-Fi). Kept for the
    // app's lifetime: releasing the request makes Android drop the connection.
    private var cameraNetwork: Network? = null
    private var cameraCallback: ConnectivityManager.NetworkCallback? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        val messenger = flutterEngine.dartExecutor.binaryMessenger
        configureOrbitDrive(messenger)
        MethodChannel(messenger, "devoarc/network").setMethodCallHandler { call, result ->
            when (call.method) {
                "joinWifi" -> joinWifi(call.argument<String>("ssid") ?: "", call.argument<String>("password") ?: "", result)
                "route" -> result.success(route(call.argument<Boolean>("cameraWifi") ?: true))
                else -> result.notImplemented()
            }
        }
    }

    private fun configureOrbitDrive(messenger: io.flutter.plugin.common.BinaryMessenger) {
        MethodChannel(messenger, "lk.devoarc.orbitdrive/native").setMethodCallHandler { call, result ->
            when (call.method) {
                "sdkInt" -> result.success(Build.VERSION.SDK_INT)
                "isNotificationAccessGranted" -> result.success(listenerGranted())
                "isListenerConnected" -> result.success(OrbitNotificationListener.instance != null)
                "openNotificationAccessSettings" -> {
                    // Android 11+: jump straight to the app's own toggle when the phone supports it
                    val detail = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R)
                        Intent(Settings.ACTION_NOTIFICATION_LISTENER_DETAIL_SETTINGS)
                            .putExtra(Settings.EXTRA_NOTIFICATION_LISTENER_COMPONENT_NAME,
                                ComponentName(this, OrbitNotificationListener::class.java).flattenToString())
                    else null
                    try {
                        startActivity((detail ?: Intent(Settings.ACTION_NOTIFICATION_LISTENER_SETTINGS)).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK))
                    } catch (e: Exception) {
                        startActivity(Intent(Settings.ACTION_NOTIFICATION_LISTENER_SETTINGS).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK))
                    }
                    result.success(true)
                }
                "openAppSettings" -> {
                    startActivity(Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS, Uri.fromParts("package", packageName, null))
                        .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK))
                    result.success(true)
                }
                "setNotificationPolicy" -> {
                    OrbitBridge.forwardingEnabled = call.argument<Boolean>("enabled") ?: false
                    OrbitBridge.previewEnabled = call.argument<Boolean>("preview") ?: false
                    OrbitBridge.allowListMode = call.argument<Boolean>("allowListMode") ?: false
                    OrbitBridge.allowedPackages = (call.argument<List<String>>("allowed") ?: emptyList()).toSet()
                    OrbitNotificationListener.instance?.publishNotifications()
                    result.success(true)
                }
                "seenApps" -> result.success(OrbitBridge.seenApps.map { mapOf("package" to it.key, "label" to it.value) })
                "mediaCommand" -> result.success(OrbitNotificationListener.instance?.mediaCommand(call.argument<String>("cmd") ?: "") ?: false)
                "requestListenerRebind" -> {
                    rebindListener()
                    result.success(true)
                }
                else -> result.notImplemented()
            }
        }
        EventChannel(messenger, "lk.devoarc.orbitdrive/media").setStreamHandler(object : EventChannel.StreamHandler {
            override fun onListen(args: Any?, sink: EventChannel.EventSink) { OrbitBridge.mediaSink = sink; if (OrbitBridge.lastMedia.isNotEmpty()) sink.success(OrbitBridge.lastMedia) }
            override fun onCancel(args: Any?) { OrbitBridge.mediaSink = null }
        })
        EventChannel(messenger, "lk.devoarc.orbitdrive/notifications").setStreamHandler(object : EventChannel.StreamHandler {
            override fun onListen(args: Any?, sink: EventChannel.EventSink) { OrbitBridge.notifSink = sink; if (OrbitBridge.lastNotif.isNotEmpty()) sink.success(OrbitBridge.lastNotif) }
            override fun onCancel(args: Any?) { OrbitBridge.notifSink = null }
        })
    }

    /** Android 10+: asks the user (system dialog) to connect to the camera's Wi-Fi.
     *  The phone keeps its normal internet; only this app's traffic goes to the camera. */
    private fun joinWifi(ssid: String, password: String, result: MethodChannel.Result) {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.Q || ssid.isEmpty()) {
            result.success(false) // older Android: user joins in Wi-Fi settings
            return
        }
        cameraCallback?.let { runCatching { cm.unregisterNetworkCallback(it) } }
        val specifier = WifiNetworkSpecifier.Builder().setSsid(ssid).setWpa2Passphrase(password).build()
        val request = NetworkRequest.Builder()
            .addTransportType(NetworkCapabilities.TRANSPORT_WIFI)
            .removeCapability(NetworkCapabilities.NET_CAPABILITY_INTERNET)
            .setNetworkSpecifier(specifier)
            .build()
        var replied = false
        val main = Handler(Looper.getMainLooper())
        fun reply(ok: Boolean) { main.post { if (!replied) { replied = true; result.success(ok) } } }

        val cb = object : ConnectivityManager.NetworkCallback() {
            override fun onAvailable(network: Network) {
                cameraNetwork = network
                cm.bindProcessToNetwork(network)
                reply(true)
            }
            override fun onUnavailable() { reply(false) } // user cancelled or not found
            override fun onLost(network: Network) {
                if (network == cameraNetwork) {
                    cameraNetwork = null
                    cm.bindProcessToNetwork(null)
                }
            }
        }
        cameraCallback = cb
        cm.requestNetwork(request, cb, 60_000)
    }

    /** cameraWifi = true: route app traffic over Wi-Fi (camera AP has no internet, Android would
     *  otherwise use mobile data). false: camera is on a shared network, normal routing.
     *  Note: this binds the whole process. While bound to the camera AP, cloud API calls fail;
     *  the BodyCam module releases the binding (route(false)) when its screens close. */
    private fun route(cameraWifi: Boolean): Boolean {
        if (!cameraWifi) return cm.bindProcessToNetwork(null)
        cameraNetwork?.let { return cm.bindProcessToNetwork(it) }
        @Suppress("DEPRECATION")
        val wifi = cm.allNetworks.firstOrNull { n ->
            cm.getNetworkCapabilities(n)?.hasTransport(NetworkCapabilities.TRANSPORT_WIFI) == true
        } ?: return false
        return cm.bindProcessToNetwork(wifi)
    }
}
