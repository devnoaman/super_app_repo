package io.superapp.super_app_manager.voip

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.Context
import android.content.Intent
import android.media.AudioAttributes
import android.media.RingtoneManager
import android.os.Build
import androidx.core.app.NotificationCompat
import androidx.core.app.Person
import io.superapp.super_app_manager.R

/**
 * Lock-screen incoming call: high-priority notification with a full-screen
 * intent. Call from a native `FirebaseMessagingService` when Flutter is not
 * running yet:
 *
 * ```
 * IncomingCallNotifier.show(this, message.data)
 * ```
 */
object IncomingCallNotifier {
    const val CHANNEL_ID = "super_app_incoming_calls"
    private const val ONGOING_CHANNEL_ID = "super_app_ongoing_calls"
    private const val NOTIFICATION_BASE = 7100
    private val posted = HashSet<Int>()

    /** FCM / killed-process entry. Rings even if Dart is not up. */
    @JvmStatic
    fun show(context: Context, payload: Map<String, String>) {
        VoipCallManager.ensureContext(context)
        val info = HashMap<String, Any?>(payload)
        VoipCallManager.showIncoming(VoipCallManager.normalize(info))
    }

    fun notify(context: Context, info: Map<String, Any?>) {
        ensureChannel(context)
        val callId = info["callId"] as? String ?: return
        val name = info["callerName"] as? String ?: "Incoming call"
        val video = info["hasVideo"] == true
        val app = context.applicationContext

        val fullScreen =
            PendingIntent.getActivity(
                app,
                callId.hashCode(),
                IncomingCallActivity.intent(app, info),
                PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
            )
        val answer =
            PendingIntent.getBroadcast(
                app,
                callId.hashCode() + 1,
                IncomingCallReceiver.intent(app, VoipCallManager.ACTION_ANSWER, callId),
                PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
            )
        val decline =
            PendingIntent.getBroadcast(
                app,
                callId.hashCode() + 2,
                IncomingCallReceiver.intent(app, VoipCallManager.ACTION_DECLINE, callId),
                PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
            )

        val person =
            Person.Builder()
                .setName(name)
                .setImportant(true)
                .build()

        val builder =
            NotificationCompat.Builder(app, CHANNEL_ID)
                .setSmallIcon(android.R.drawable.sym_call_incoming)
                .setContentTitle(name)
                .setContentText(
                    app.getString(
                        if (video) {
                            R.string.super_app_incoming_video
                        } else {
                            R.string.super_app_incoming_audio
                        },
                    ),
                )
                .setCategory(NotificationCompat.CATEGORY_CALL)
                .setPriority(NotificationCompat.PRIORITY_MAX)
                .setVisibility(NotificationCompat.VISIBILITY_PUBLIC)
                .setOngoing(true)
                .setAutoCancel(false)
                .setFullScreenIntent(fullScreen, true)
                .setContentIntent(fullScreen)
                .setForegroundServiceBehavior(NotificationCompat.FOREGROUND_SERVICE_IMMEDIATE)
                .addPerson(person)
                .addAction(
                    android.R.drawable.ic_menu_close_clear_cancel,
                    app.getString(R.string.super_app_incoming_decline),
                    decline,
                )
                .addAction(
                    android.R.drawable.ic_menu_call,
                    app.getString(R.string.super_app_incoming_answer),
                    answer,
                )
        if (Build.VERSION.SDK_INT >= 31) {
            builder.setStyle(
                NotificationCompat.CallStyle.forIncomingCall(person, decline, answer),
            )
        }
        val notification = builder.build()
        posted.add(idFor(callId))

        val manager = app.getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
        manager.notify(idFor(callId), notification)

        try {
            app.startActivity(IncomingCallActivity.intent(app, info))
        } catch (_: Exception) {
        }
    }

    fun showOngoing(context: Context?, info: Map<String, Any?>) {
        if (context == null) return
        ensureOngoingChannel(context)
        val callId = info["callId"] as? String ?: return
        val miniAppId = info["miniAppId"] as? String ?: return
        val name = info["callerName"] as? String ?: "Voice call"
        val app = context.applicationContext
        val launch = app.packageManager.getLaunchIntentForPackage(app.packageName) ?: return
        launch.putExtra(VoipCallManager.EXTRA_RETURN, miniAppId)
        launch.addFlags(Intent.FLAG_ACTIVITY_SINGLE_TOP or Intent.FLAG_ACTIVITY_CLEAR_TOP)
        val open =
            PendingIntent.getActivity(
                app,
                callId.hashCode() + 3,
                launch,
                PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
            )
        val notification =
            NotificationCompat.Builder(app, ONGOING_CHANNEL_ID)
                .setSmallIcon(android.R.drawable.ic_menu_call)
                .setContentTitle(name)
                .setContentText(app.getString(R.string.super_app_ongoing_return))
                .setCategory(NotificationCompat.CATEGORY_CALL)
                .setOngoing(true)
                .setOnlyAlertOnce(true)
                .setSilent(true)
                .setContentIntent(open)
                .build()
        val manager = app.getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
        manager.notify(idFor(callId), notification)
    }

    fun cancel(context: Context?, callId: String) {
        if (context == null) return
        val manager = manager(context)
        val id = idFor(callId)
        posted.remove(id)
        manager.cancel(id)
        IncomingCallActivity.finishIfShowing(callId)
    }

    /// Drops every incoming ring, including one whose id no longer matches.
    /// CallStyle keeps the ringtone looping until each notification is cancelled.
    fun silence(context: Context?) {
        if (context == null) return
        val manager = manager(context)
        val app = context.applicationContext
        for (id in posted.toList()) manager.cancel(id)
        posted.clear()
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            for (status in manager.activeNotifications) {
                if (status.packageName == app.packageName &&
                    status.notification.channelId == CHANNEL_ID
                ) {
                    manager.cancel(status.id)
                }
            }
        }
        IncomingCallActivity.finishAny()
    }

    private fun manager(context: Context): NotificationManager =
        context.applicationContext.getSystemService(Context.NOTIFICATION_SERVICE)
            as NotificationManager

    fun ensureChannel(context: Context) {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O) return
        val manager =
            context.getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
        if (manager.getNotificationChannel(CHANNEL_ID) != null) return
        val ringtone = RingtoneManager.getDefaultUri(RingtoneManager.TYPE_RINGTONE)
        val channel =
            NotificationChannel(
                CHANNEL_ID,
                context.getString(R.string.super_app_incoming_channel),
                NotificationManager.IMPORTANCE_HIGH,
            ).apply {
                description = context.getString(R.string.super_app_incoming_channel)
                setSound(
                    ringtone,
                    AudioAttributes.Builder()
                        .setUsage(AudioAttributes.USAGE_NOTIFICATION_RINGTONE)
                        .setContentType(AudioAttributes.CONTENT_TYPE_SONIFICATION)
                        .build(),
                )
                enableVibration(true)
                lockscreenVisibility = Notification.VISIBILITY_PUBLIC
            }
        manager.createNotificationChannel(channel)
    }

    private fun ensureOngoingChannel(context: Context) {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O) return
        val manager =
            context.getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
        if (manager.getNotificationChannel(ONGOING_CHANNEL_ID) != null) return
        val channel =
            NotificationChannel(
                ONGOING_CHANNEL_ID,
                context.getString(R.string.super_app_ongoing_channel),
                NotificationManager.IMPORTANCE_DEFAULT,
            ).apply {
                description = context.getString(R.string.super_app_ongoing_return)
                setSound(null, null)
                enableVibration(false)
                lockscreenVisibility = Notification.VISIBILITY_PUBLIC
            }
        manager.createNotificationChannel(channel)
    }

    fun idFor(callId: String): Int = NOTIFICATION_BASE + (callId.hashCode() and 0xffff)
}
