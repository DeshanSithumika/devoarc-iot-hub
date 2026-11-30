package lk.devoarc.iothub

import android.app.Notification
import android.content.ComponentName
import android.content.Context
import android.media.MediaMetadata
import android.media.session.MediaController
import android.media.session.MediaSessionManager
import android.media.session.PlaybackState
import android.service.notification.NotificationListenerService
import android.service.notification.StatusBarNotification

/**
 * Notification access (granted by the user in Android settings) gives two things:
 *  1. notification metadata -> forwarded to OrbitDrive ONLY when the user enabled forwarding, filtered per app;
 *     text preview only when the user enabled previews, and never for secret/OTP-like content;
 *  2. MediaSessionManager.getActiveSessions() -> now-playing info and transport controls.
 * Nothing is stored; only the current summary is kept in memory.
 */
class OrbitNotificationListener : NotificationListenerService() {
    companion object {
        @Volatile var instance: OrbitNotificationListener? = null
        private val OTP = Regex("""(?i)\b(otp|one[- ]time|verification|passcode|password|pin|code)\b|\b\d{4,8}\b""")
        private val EXCLUDED_CATEGORIES = setOf(
            Notification.CATEGORY_SERVICE, Notification.CATEGORY_PROGRESS, Notification.CATEGORY_TRANSPORT,
            Notification.CATEGORY_SYSTEM, Notification.CATEGORY_STATUS, Notification.CATEGORY_RECOMMENDATION)
    }

    private var sessionManager: MediaSessionManager? = null
    private var controller: MediaController? = null
    private val controllerCb = object : MediaController.Callback() {
        override fun onMetadataChanged(metadata: MediaMetadata?) = publishMedia()
        override fun onPlaybackStateChanged(state: PlaybackState?) = publishMedia()
        override fun onSessionDestroyed() { pickController() }
    }
    private val sessionsListener = MediaSessionManager.OnActiveSessionsChangedListener { pickController() }

    override fun onListenerConnected() {
        instance = this
        sessionManager = getSystemService(Context.MEDIA_SESSION_SERVICE) as MediaSessionManager
        try {
            sessionManager?.addOnActiveSessionsChangedListener(sessionsListener, ComponentName(this, OrbitNotificationListener::class.java))
        } catch (e: SecurityException) { /* access revoked */ }
        pickController()
        publishNotifications()
    }

    override fun onListenerDisconnected() {
        sessionManager?.removeOnActiveSessionsChangedListener(sessionsListener)
        controller?.unregisterCallback(controllerCb)
        controller = null
        instance = null
        // ask Android to bind us again (it may unbind after an update or under memory pressure)
        try { requestRebind(ComponentName(this, OrbitNotificationListener::class.java)) } catch (e: Exception) { }
    }

    override fun onNotificationPosted(sbn: StatusBarNotification) {
        if (sbn.packageName != packageName) OrbitBridge.seenApps[sbn.packageName] = appLabel(sbn.packageName)
        publishNotifications()
    }

    override fun onNotificationRemoved(sbn: StatusBarNotification) = publishNotifications()

    // ------------------------------------------------------------ media
    private fun pickController() {
        val list = try {
            sessionManager?.getActiveSessions(ComponentName(this, OrbitNotificationListener::class.java)) ?: emptyList()
        } catch (e: SecurityException) { emptyList() }
        val best = list.firstOrNull { it.playbackState?.state == PlaybackState.STATE_PLAYING } ?: list.firstOrNull()
        if (best?.sessionToken != controller?.sessionToken) {
            controller?.unregisterCallback(controllerCb)
            controller = best
            controller?.registerCallback(controllerCb)
        }
        publishMedia()
    }

    private fun publishMedia() {
        val c = controller
        val md = c?.metadata
        val title = md?.getString(MediaMetadata.METADATA_KEY_TITLE) ?: ""
        val artist = md?.getString(MediaMetadata.METADATA_KEY_ARTIST) ?: md?.getString(MediaMetadata.METADATA_KEY_ALBUM_ARTIST) ?: ""
        val playing = c?.playbackState?.state == PlaybackState.STATE_PLAYING
        OrbitBridge.emitMedia(mapOf("title" to title, "artist" to artist, "playing" to playing, "app" to (c?.packageName?.let { appLabel(it) } ?: "")))
    }

    fun mediaCommand(cmd: String): Boolean {
        val tc = controller?.transportControls ?: return false
        when (cmd) {
            "play_pause" -> if (controller?.playbackState?.state == PlaybackState.STATE_PLAYING) tc.pause() else tc.play()
            "next" -> tc.skipToNext()
            "previous" -> tc.skipToPrevious()
            else -> return false
        }
        return true
    }

    // ------------------------------------------------------------ notifications
    private fun allowed(sbn: StatusBarNotification): Boolean {
        val n = sbn.notification
        if (sbn.packageName == packageName) return false
        if (n.flags and Notification.FLAG_GROUP_SUMMARY != 0) return false
        if (n.category in EXCLUDED_CATEGORIES) return false
        if (sbn.isOngoing && n.category != Notification.CATEGORY_CALL) return false
        if (OrbitBridge.allowListMode && sbn.packageName !in OrbitBridge.allowedPackages) return false
        return true
    }

    private fun categoryOf(n: Notification): String = when (n.category) {
        Notification.CATEGORY_MESSAGE -> "msg"
        Notification.CATEGORY_CALL, Notification.CATEGORY_MISSED_CALL -> "call"
        Notification.CATEGORY_EMAIL -> "email"
        Notification.CATEGORY_SOCIAL -> "social"
        Notification.CATEGORY_EVENT, Notification.CATEGORY_REMINDER -> "calendar"
        Notification.CATEGORY_NAVIGATION -> "nav"
        else -> "other"
    }

    private fun safePreview(sbn: StatusBarNotification): String {
        if (!OrbitBridge.previewEnabled) return ""
        val n = sbn.notification
        if (n.visibility == Notification.VISIBILITY_SECRET || n.visibility == Notification.VISIBILITY_PRIVATE) return ""
        val text = n.extras?.getCharSequence(Notification.EXTRA_TEXT)?.toString() ?: return ""
        if (OTP.containsMatchIn(text)) return ""          // never forward codes / passwords
        return text.take(80)
    }

    fun publishNotifications() {
        if (!OrbitBridge.forwardingEnabled) {
            OrbitBridge.emitNotif(mapOf("count" to 0, "cat" to "none", "app" to "", "call" to false, "caller" to "", "preview" to ""))
            return
        }
        val active = try { activeNotifications?.filter { allowed(it) } ?: emptyList() } catch (e: SecurityException) { emptyList() }
        val call = active.firstOrNull { it.notification.category == Notification.CATEGORY_CALL && it.isOngoing }
        val latest = active.maxByOrNull { it.postTime }
        val ref = call ?: latest
        val caller = if (call != null && OrbitBridge.previewEnabled)
            call.notification.extras?.getCharSequence(Notification.EXTRA_TITLE)?.toString()?.take(32) ?: "" else ""
        OrbitBridge.emitNotif(mapOf(
            "count" to active.size,
            "cat" to (ref?.let { categoryOf(it.notification) } ?: "none"),
            "app" to (ref?.let { appLabel(it.packageName) } ?: ""),
            "call" to (call != null),
            "caller" to caller,
            "preview" to (if (call == null && latest != null) safePreview(latest) else "")))
    }

    private fun appLabel(pkg: String): String = try {
        packageManager.getApplicationLabel(packageManager.getApplicationInfo(pkg, 0)).toString()
    } catch (e: Exception) { pkg }
}
