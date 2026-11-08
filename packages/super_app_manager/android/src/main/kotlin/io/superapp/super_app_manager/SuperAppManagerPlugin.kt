package io.superapp.super_app_manager

import android.app.Activity
import android.app.PendingIntent
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.net.ConnectivityManager
import android.net.NetworkCapabilities
import android.util.Log
import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.graphics.Canvas
import android.graphics.Color
import android.graphics.Paint
import android.graphics.Rect
import android.net.Uri
import android.os.Build
import androidx.core.content.pm.ShortcutInfoCompat
import androidx.core.content.pm.ShortcutManagerCompat
import androidx.core.graphics.drawable.IconCompat
import io.flutter.embedding.engine.plugins.FlutterPlugin
import io.flutter.embedding.engine.plugins.activity.ActivityAware
import io.flutter.embedding.engine.plugins.activity.ActivityPluginBinding
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import io.flutter.plugin.common.MethodChannel.MethodCallHandler
import io.flutter.plugin.common.MethodChannel.Result
import io.flutter.plugin.common.PluginRegistry
import io.superapp.super_app_manager.voip.VoipCallManager

/** Pins mini apps to the launcher and reports Home Screen shortcut launches. */
class SuperAppManagerPlugin :
    FlutterPlugin,
    MethodCallHandler,
    ActivityAware,
    PluginRegistry.NewIntentListener {
    private lateinit var channel: MethodChannel
    private var callsChannel: MethodChannel? = null
    private var connectivityChannel: MethodChannel? = null
    private var appContext: Context? = null
    private var activity: Activity? = null
    private var activityBinding: ActivityPluginBinding? = null

    override fun onAttachedToEngine(binding: FlutterPlugin.FlutterPluginBinding) {
        appContext = binding.applicationContext
        channel = MethodChannel(binding.binaryMessenger, CHANNEL)
        channel.setMethodCallHandler(this)
        val connectivity = MethodChannel(binding.binaryMessenger, CONNECTIVITY)
        connectivity.setMethodCallHandler { call, result ->
            if (call.method == "hasValidatedInternet") {
                result.success(hasValidatedInternet())
            } else {
                result.notImplemented()
            }
        }
        connectivityChannel = connectivity
        val calls = MethodChannel(binding.binaryMessenger, VoipCallManager.CHANNEL)
        calls.setMethodCallHandler { call, result -> VoipCallManager.onMethod(call, result) }
        VoipCallManager.attach(binding.applicationContext, calls)
        callsChannel = calls
    }

    override fun onDetachedFromEngine(binding: FlutterPlugin.FlutterPluginBinding) {
        channel.setMethodCallHandler(null)
        callsChannel?.setMethodCallHandler(null)
        callsChannel = null
        connectivityChannel?.setMethodCallHandler(null)
        connectivityChannel = null
        appContext = null
    }

    /// A radio with signal bars is not a connection. Android marks a network
    /// validated only after it can actually reach the internet.
    private fun hasValidatedInternet(): Boolean {
        val context = appContext ?: return false
        val manager =
            context.getSystemService(Context.CONNECTIVITY_SERVICE) as? ConnectivityManager
                ?: return false
        val network = manager.activeNetwork
        val capabilities = network?.let { manager.getNetworkCapabilities(it) }
        val validated = capabilities != null &&
            capabilities.hasCapability(NetworkCapabilities.NET_CAPABILITY_INTERNET) &&
            capabilities.hasCapability(NetworkCapabilities.NET_CAPABILITY_VALIDATED)
        Log.i(TAG, "validatedInternet=$validated active=${network != null}")
        return validated
    }

    override fun onAttachedToActivity(binding: ActivityPluginBinding) {
        activityBinding = binding
        activity = binding.activity
        binding.addOnNewIntentListener(this)
        capture(binding.activity.intent)
        deliverReturn(binding.activity.intent)
    }

    override fun onDetachedFromActivityForConfigChanges() {
        activityBinding?.removeOnNewIntentListener(this)
        activityBinding = null
        activity = null
    }

    override fun onReattachedToActivityForConfigChanges(binding: ActivityPluginBinding) {
        onAttachedToActivity(binding)
    }

    override fun onDetachedFromActivity() {
        activityBinding?.removeOnNewIntentListener(this)
        activityBinding = null
        activity = null
    }

    override fun onNewIntent(intent: Intent): Boolean {
        capture(intent)
        deliverReturn(intent)
        return false
    }

    private fun deliverReturn(intent: Intent?) {
        val id = intent?.getStringExtra(VoipCallManager.EXTRA_RETURN) ?: return
        intent.removeExtra(VoipCallManager.EXTRA_RETURN)
        callsChannel?.invokeMethod("onReturnToCall", mapOf("miniAppId" to id))
    }

    override fun onMethodCall(
        call: MethodCall,
        result: Result,
    ) {
        when (call.method) {
            "takePendingLaunch" -> {
                val id = pendingLaunchId
                pendingLaunchId = null
                result.success(id)
            }
            "pin" -> {
                val activity = activity
                val id = call.argument<String>("id")
                val name = call.argument<String>("name")
                val uri = call.argument<String>("uri")
                val color = call.argument<Number>("color")?.toInt() ?: Color.BLUE
                val icon = call.argument<ByteArray>("icon")
                if (activity == null ||
                    id.isNullOrEmpty() ||
                    name.isNullOrEmpty() ||
                    uri.isNullOrEmpty()
                ) {
                    result.success("failed")
                    return
                }
                result.success(pin(activity, id, name, uri, color, icon))
            }
            else -> result.notImplemented()
        }
    }

    private fun pin(
        activity: Activity,
        id: String,
        name: String,
        uri: String,
        color: Int,
        iconBytes: ByteArray?,
    ): String {
        val bitmap = decodeIcon(iconBytes) ?: letterIcon(name, color)
        // One UI rejects implicit VIEW + custom-scheme intents. Pin an explicit
        // launch of this activity; the extra is how we know which mini app.
        val intent =
            Intent(activity, activity.javaClass).apply {
                action = Intent.ACTION_MAIN
                addCategory(Intent.CATEGORY_LAUNCHER)
                putExtra(EXTRA_SHORTCUT_ID, id)
                putExtra(EXTRA_SHORTCUT_URI, uri)
                addFlags(
                    Intent.FLAG_ACTIVITY_NEW_TASK or
                        Intent.FLAG_ACTIVITY_CLEAR_TOP or
                        Intent.FLAG_ACTIVITY_SINGLE_TOP,
                )
            }
        val shortcutId = "miniapp_" + id.replace(Regex("[^A-Za-z0-9._-]"), "_")
        val shortcut =
            ShortcutInfoCompat.Builder(activity, shortcutId)
                .setShortLabel(name.take(10).ifEmpty { "App" })
                .setLongLabel(name)
                .setIcon(IconCompat.createWithBitmap(bitmap))
                .setActivity(ComponentName(activity, activity.javaClass))
                .setIntent(intent)
                .build()
        try {
            ShortcutManagerCompat.pushDynamicShortcut(activity, shortcut)
        } catch (_: Exception) {
        }
        val callback =
            PendingIntent.getBroadcast(
                activity,
                shortcutId.hashCode(),
                Intent("${activity.packageName}.SHORTCUT_PINNED"),
                PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
            )
        try {
            if (ShortcutManagerCompat.requestPinShortcut(
                    activity,
                    shortcut,
                    callback.intentSender,
                )
            ) {
                return "pinned"
            }
        } catch (_: Exception) {
        }
        if (requestLegacyPin(activity, name, bitmap, intent)) {
            return "pinned"
        }
        return "failed"
    }

    private fun requestLegacyPin(
        activity: Activity,
        name: String,
        icon: Bitmap,
        launchIntent: Intent,
    ): Boolean {
        if (!isSamsung()) return false
        var sent = false
        for (pkg in listOf(null, "com.sec.android.app.launcher")) {
            try {
                activity.sendBroadcast(
                    Intent("com.android.launcher.action.INSTALL_SHORTCUT").apply {
                        putExtra(Intent.EXTRA_SHORTCUT_INTENT, launchIntent)
                        putExtra(Intent.EXTRA_SHORTCUT_NAME, name)
                        putExtra(Intent.EXTRA_SHORTCUT_ICON, icon)
                        putExtra("duplicate", false)
                        if (pkg != null) setPackage(pkg)
                    },
                )
                sent = true
            } catch (_: Exception) {
            }
        }
        return sent
    }

    private fun isSamsung(): Boolean {
        val manufacturer = Build.MANUFACTURER.orEmpty()
        val brand = Build.BRAND.orEmpty()
        return manufacturer.equals("samsung", ignoreCase = true) ||
            brand.equals("samsung", ignoreCase = true)
    }

    private fun decodeIcon(bytes: ByteArray?): Bitmap? {
        if (bytes == null || bytes.isEmpty()) return null
        return BitmapFactory.decodeByteArray(bytes, 0, bytes.size)
    }

    private fun letterIcon(
        name: String,
        color: Int,
    ): Bitmap {
        val size = 192
        val bitmap = Bitmap.createBitmap(size, size, Bitmap.Config.ARGB_8888)
        val canvas = Canvas(bitmap)
        val paint = Paint(Paint.ANTI_ALIAS_FLAG)
        paint.color = color
        canvas.drawCircle(size / 2f, size / 2f, size / 2f, paint)
        paint.color = if (luminance(color) < 0.4f) Color.WHITE else Color.BLACK
        paint.textSize = size * 0.48f
        paint.textAlign = Paint.Align.CENTER
        val letter = name.trim().firstOrNull()?.uppercaseChar()?.toString() ?: "?"
        val bounds = Rect()
        paint.getTextBounds(letter, 0, letter.length, bounds)
        canvas.drawText(
            letter,
            size / 2f,
            size / 2f - bounds.exactCenterY(),
            paint,
        )
        return bitmap
    }

    private fun luminance(color: Int): Float {
        val r = Color.red(color) / 255f
        val g = Color.green(color) / 255f
        val b = Color.blue(color) / 255f
        return 0.2126f * r + 0.7152f * g + 0.0722f * b
    }

    companion object {
        private const val CHANNEL = "super_app_manager/shortcuts"
        private const val CONNECTIVITY = "super_app_manager/connectivity"
        private const val TAG = "WorkLaneNet"
        private const val HOST = "s"
        private const val EXTRA_SHORTCUT_ID = "io.superapp.super_app_manager.shortcut_id"
        private const val EXTRA_SHORTCUT_URI = "io.superapp.super_app_manager.shortcut_uri"

        @Volatile
        private var pendingLaunchId: String? = null

        fun capture(intent: Intent?) {
            if (intent == null) return
            val extra = intent.getStringExtra(EXTRA_SHORTCUT_ID)
            if (!extra.isNullOrEmpty()) {
                pendingLaunchId = extra
                return
            }
            val data = intent.data ?: return
            if (data.host != HOST) return
            val id = data.pathSegments.firstOrNull()?.takeIf { it.isNotEmpty() } ?: return
            pendingLaunchId = Uri.decode(id)
        }
    }
}
