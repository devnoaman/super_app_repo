package io.superapp.super_app_manager.voip

import android.app.Activity
import android.app.KeyguardManager
import android.content.Context
import android.content.Intent
import android.media.AudioAttributes
import android.media.MediaPlayer
import android.media.RingtoneManager
import android.os.Build
import android.os.Bundle
import android.os.VibrationEffect
import android.os.Vibrator
import android.os.VibratorManager
import android.view.WindowManager
import android.widget.Button
import android.widget.TextView
import io.superapp.super_app_manager.R

/** Native lock-screen incoming UI. Flutter may not be running yet. */
class IncomingCallActivity : Activity() {
    private var callId: String = ""
    private var player: MediaPlayer? = null
    private var vibrator: Vibrator? = null

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        showing = this
        turnScreenOn()
        setContentView(R.layout.super_app_incoming_call)
        bind(intent)
        ring()
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        setIntent(intent)
        bind(intent)
    }

    override fun onDestroy() {
        if (showing === this) showing = null
        stopRing()
        super.onDestroy()
    }

    private fun bind(intent: Intent) {
        callId = intent.getStringExtra(EXTRA_CALL_ID).orEmpty()
        val name = intent.getStringExtra(EXTRA_CALLER).orEmpty()
        val video = intent.getBooleanExtra(EXTRA_VIDEO, false)
        val miniApp = intent.getStringExtra(EXTRA_MINI_APP).orEmpty()
        findViewById<TextView>(R.id.super_app_incoming_name).text =
            name.ifEmpty { getString(R.string.super_app_incoming_audio) }
        findViewById<TextView>(R.id.super_app_incoming_kind).text =
            getString(
                if (video) {
                    R.string.super_app_incoming_video
                } else {
                    R.string.super_app_incoming_audio
                },
            )
        findViewById<TextView>(R.id.super_app_incoming_app).text = miniApp
        findViewById<Button>(R.id.super_app_incoming_decline).setOnClickListener {
            VoipCallManager.decline(callId)
            finish()
        }
        findViewById<Button>(R.id.super_app_incoming_answer).setOnClickListener {
            VoipCallManager.answer(callId)
            finish()
        }
    }

    private fun turnScreenOn() {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O_MR1) {
            setShowWhenLocked(true)
            setTurnScreenOn(true)
        }
        @Suppress("DEPRECATION")
        window.addFlags(
            WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON or
                WindowManager.LayoutParams.FLAG_SHOW_WHEN_LOCKED or
                WindowManager.LayoutParams.FLAG_TURN_SCREEN_ON,
        )
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            val keyguard = getSystemService(Context.KEYGUARD_SERVICE) as KeyguardManager
            keyguard.requestDismissKeyguard(this, null)
        }
    }

    private fun ring() {
        try {
            val uri = RingtoneManager.getDefaultUri(RingtoneManager.TYPE_RINGTONE)
            player =
                MediaPlayer().apply {
                    setDataSource(this@IncomingCallActivity, uri)
                    setAudioAttributes(
                        AudioAttributes.Builder()
                            .setUsage(AudioAttributes.USAGE_NOTIFICATION_RINGTONE)
                            .setContentType(AudioAttributes.CONTENT_TYPE_SONIFICATION)
                            .build(),
                    )
                    isLooping = true
                    prepare()
                    start()
                }
        } catch (_: Exception) {
        }
        vibrator =
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
                (getSystemService(Context.VIBRATOR_MANAGER_SERVICE) as VibratorManager)
                    .defaultVibrator
            } else {
                @Suppress("DEPRECATION")
                getSystemService(Context.VIBRATOR_SERVICE) as Vibrator
            }
        val pattern = longArrayOf(0, 500, 500, 500)
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            vibrator?.vibrate(VibrationEffect.createWaveform(pattern, 0))
        } else {
            @Suppress("DEPRECATION")
            vibrator?.vibrate(pattern, 0)
        }
    }

    private fun stopRing() {
        try {
            player?.stop()
        } catch (_: Exception) {
        }
        player?.release()
        player = null
        vibrator?.cancel()
        vibrator = null
    }

    companion object {
        const val EXTRA_CALL_ID = "callId"
        const val EXTRA_CALLER = "callerName"
        const val EXTRA_VIDEO = "hasVideo"
        const val EXTRA_MINI_APP = "miniAppId"

        @Volatile
        private var showing: IncomingCallActivity? = null

        fun intent(context: Context, info: Map<String, Any?>): Intent =
            Intent(context, IncomingCallActivity::class.java).apply {
                addFlags(
                    Intent.FLAG_ACTIVITY_NEW_TASK or
                        Intent.FLAG_ACTIVITY_CLEAR_TOP or
                        Intent.FLAG_ACTIVITY_SINGLE_TOP or
                        Intent.FLAG_ACTIVITY_EXCLUDE_FROM_RECENTS,
                )
                putExtra(EXTRA_CALL_ID, info["callId"] as? String)
                putExtra(EXTRA_CALLER, info["callerName"] as? String)
                putExtra(EXTRA_VIDEO, info["hasVideo"] == true)
                putExtra(EXTRA_MINI_APP, info["miniAppId"] as? String)
            }

        fun finishIfShowing(callId: String) {
            val activity = showing ?: return
            if (activity.callId == callId) activity.finish()
        }

        fun finishAny() {
            showing?.finish()
        }
    }
}
