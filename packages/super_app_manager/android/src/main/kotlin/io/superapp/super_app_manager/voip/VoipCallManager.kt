package io.superapp.super_app_manager.voip

import android.content.Context
import android.content.Intent
import android.os.Build
import android.os.Bundle
import android.telecom.PhoneAccount
import android.telecom.PhoneAccountHandle
import android.telecom.TelecomManager
import android.util.Log
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import io.flutter.plugin.common.MethodChannel.Result

/**
 * ConnectionService + full-screen incoming UI. PushKit has no Android
 * equivalent: the host forwards FCM data here, or [IncomingCallNotifier]
 * is called from a native FirebaseMessagingService before Flutter starts.
 */
object VoipCallManager {
    const val CHANNEL = "super_app_manager/calls"
    const val EXTRA_CALL = "io.superapp.super_app_manager.call"
    const val ACTION_ANSWER = "io.superapp.super_app_manager.ANSWER_CALL"
    const val ACTION_DECLINE = "io.superapp.super_app_manager.DECLINE_CALL"

    private const val TAG = "VoipCallManager"
    private const val ACCOUNT_ID = "super_app_voip"

    private var appContext: Context? = null
    private var channel: MethodChannel? = null
    private var localizedName = "Super App"

    private val calls = LinkedHashMap<String, Map<String, Any?>>()
    private var pending: Map<String, Any?>? = null
    private val answered = HashSet<String>()

    fun attach(context: Context, channel: MethodChannel) {
        appContext = context.applicationContext
        this.channel = channel
        start(localizedName)
    }

    fun ensureContext(context: Context) {
        if (appContext == null) appContext = context.applicationContext
        start(localizedName)
    }

    fun onMethod(call: MethodCall, result: Result) {
        when (call.method) {
            "start" -> {
                start(call.argument<String>("localizedName") ?: localizedName)
                result.success(null)
            }
            "reportIncoming" -> {
                val info = asMap(call.arguments)
                if (info != null) showIncoming(info)
                result.success(null)
            }
            "reportOutgoing" -> {
                val info = asMap(call.arguments)
                if (info != null) showOutgoing(info)
                result.success(null)
            }
            "endCall" -> {
                end(call.argument<String>("callId"))
                result.success(null)
            }
            "updateCall" -> {
                result.success(null)
            }
            "voipToken" -> result.success(null)
            "takePending" -> {
                val taken = pending
                pending = null
                result.success(taken)
            }
            "handlePush" -> {
                val info = asMap(call.arguments)
                if (info != null) showIncoming(info)
                result.success(null)
            }
            "endAll" -> {
                endAll()
                result.success(null)
            }
            else -> result.notImplemented()
        }
    }

    fun start(name: String) {
        localizedName = name.ifEmpty { localizedName }
        val context = appContext ?: return
        registerPhoneAccount(context)
        IncomingCallNotifier.ensureChannel(context)
    }

    fun showIncoming(raw: Map<String, Any?>) {
        val info = normalize(raw)
        val callId = info["callId"] as? String ?: return
        calls[callId] = info
        val context = appContext ?: return
        tryTelecomIncoming(context, info)
        IncomingCallNotifier.notify(context, info)
        emit("incoming", info)
    }

    fun showOutgoing(raw: Map<String, Any?>) {
        val info = HashMap(normalize(raw))
        info["outgoing"] = true
        val callId = info["callId"] as? String ?: return
        calls[callId] = info
        answered.add(callId)
        emit("incoming", info)
    }

    fun answer(callId: String) {
        val info = calls[callId] ?: return
        answered.add(callId)
        pending = info
        IncomingCallNotifier.cancel(appContext, callId)
        emit("answered", info)
        bringHostToFront()
    }

    fun decline(callId: String) {
        val info = calls.remove(callId) ?: return
        answered.remove(callId)
        if (pending?.get("callId") == callId) pending = null
        IncomingCallNotifier.cancel(appContext, callId)
        emit("declined", info)
    }

    fun end(callId: String?) {
        if (callId.isNullOrEmpty()) return
        val info = calls.remove(callId)
        answered.remove(callId)
        if (pending?.get("callId") == callId) pending = null
        IncomingCallNotifier.cancel(appContext, callId)
        if (info != null) emit("ended", info)
    }

    fun endAll() {
        val ids = calls.keys.toList()
        for (id in ids) end(id)
    }

    fun active(callId: String): Map<String, Any?>? = calls[callId]

    private fun registerPhoneAccount(context: Context) {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O) return
        try {
            val telecom = context.getSystemService(Context.TELECOM_SERVICE) as TelecomManager
            val handle = accountHandle(context)
            val account =
                PhoneAccount.builder(handle, localizedName)
                    .setCapabilities(PhoneAccount.CAPABILITY_SELF_MANAGED)
                    .setSupportedUriSchemes(listOf("miniapp", PhoneAccount.SCHEME_TEL))
                    .build()
            telecom.registerPhoneAccount(account)
        } catch (e: Exception) {
            Log.w(TAG, "PhoneAccount not registered", e)
        }
    }

    private fun tryTelecomIncoming(context: Context, info: Map<String, Any?>) {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O) return
        try {
            val telecom = context.getSystemService(Context.TELECOM_SERVICE) as TelecomManager
            val extras = Bundle()
            extras.putString(EXTRA_CALL, info["callId"] as String)
            extras.putBoolean(TelecomManager.EXTRA_START_CALL_WITH_SPEAKERPHONE, false)
            extras.putBoolean(
                TelecomManager.EXTRA_START_CALL_WITH_VIDEO_STATE,
                info["hasVideo"] == true,
            )
            telecom.addNewIncomingCall(accountHandle(context), extras)
        } catch (e: Exception) {
            Log.w(TAG, "Telecom incoming failed; using full-screen intent", e)
        }
    }

    fun accountHandle(context: Context): PhoneAccountHandle =
        PhoneAccountHandle(
            android.content.ComponentName(context, VoipConnectionService::class.java),
            ACCOUNT_ID,
        )

    private fun bringHostToFront() {
        val context = appContext ?: return
        val launch = context.packageManager.getLaunchIntentForPackage(context.packageName) ?: return
        launch.addFlags(
            Intent.FLAG_ACTIVITY_NEW_TASK or
                Intent.FLAG_ACTIVITY_SINGLE_TOP or
                Intent.FLAG_ACTIVITY_REORDER_TO_FRONT,
        )
        launch.putExtra(EXTRA_CALL, pending?.get("callId") as? String)
        context.startActivity(launch)
    }

    private fun emit(action: String, info: Map<String, Any?>) {
        val payload = HashMap(info)
        payload["action"] = action
        val ch = channel
        if (ch == null) return
        try {
            ch.invokeMethod("onCallAction", payload)
        } catch (_: Exception) {
        }
    }

    fun normalize(raw: Map<String, Any?>): Map<String, Any?> {
        val info = HashMap<String, Any?>()
        for ((k, v) in raw) info[k] = v
        if (info["hasVideo"] is String) {
            info["hasVideo"] = info["hasVideo"] == "true"
        }
        if (info["callerName"] == null) {
            info["callerName"] = info["miniAppId"] ?: localizedName
        }
        return info
    }

    private fun asMap(value: Any?): Map<String, Any?>? {
        if (value !is Map<*, *>) return null
        val out = HashMap<String, Any?>()
        for ((k, v) in value) out[k.toString()] = v
        return out
    }
}
