package io.superapp.super_app_manager.voip

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.Context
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
    private const val NOTIFICATION_BASE = 7100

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
        notification.flags = notification.flags or Notification.FLAG_INSISTENT

        val manager = app.getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
        manager.notify(idFor(callId), notification)

        try {
            app.startActivity(IncomingCallActivity.intent(app, info))
        } catch (_: Exception) {
        }
    }

    fun cancel(context: Context?, callId: String) {
        if (context == null) return
        val manager =
            context.applicationContext.getSystemService(Context.NOTIFICATION_SERVICE)
                as NotificationManager
        manager.cancel(idFor(callId))
        IncomingCallActivity.finishIfShowing(callId)
    }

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

    fun idFor(callId: String): Int = NOTIFICATION_BASE + (callId.hashCode() and 0xffff)
}
