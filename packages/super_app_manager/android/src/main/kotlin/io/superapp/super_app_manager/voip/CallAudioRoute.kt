package io.superapp.super_app_manager.voip

import android.content.Context
import android.media.AudioDeviceInfo
import android.media.AudioManager
import android.os.Build
import android.os.Handler
import android.os.Looper

/**
 * Keeps a live call on the earpiece unless the mini app asks for the speaker.
 * WebRTC resets the route when the peer connects, so the choice is reapplied.
 */
internal object CallAudioRoute {
    var speaker: Boolean = false
        private set

    private val handler = Handler(Looper.getMainLooper())
    private var app: Context? = null
    private var holding = false

    private val keep = object : Runnable {
        override fun run() {
            val context = app ?: return
            if (!holding) return
            apply(context)
            handler.postDelayed(this, 1000)
        }
    }

    fun hold(context: Context) {
        app = context.applicationContext
        holding = true
        handler.removeCallbacks(keep)
        handler.post(keep)
    }

    fun setSpeaker(context: Context, on: Boolean) {
        app = context.applicationContext
        speaker = on
        apply(app!!)
        if (holding) {
            handler.removeCallbacks(keep)
            handler.post(keep)
        }
    }

    fun release(context: Context?) {
        holding = false
        speaker = false
        handler.removeCallbacks(keep)
        val manager = audio(context ?: app) ?: return
        VoipConnectionService.route(false)
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
            manager.clearCommunicationDevice()
        }
        @Suppress("DEPRECATION")
        manager.isSpeakerphoneOn = false
        manager.mode = AudioManager.MODE_NORMAL
    }

    private fun apply(context: Context) {
        val manager = audio(context) ?: return
        if (manager.mode != AudioManager.MODE_IN_COMMUNICATION &&
            manager.mode != AudioManager.MODE_IN_CALL
        ) {
            manager.mode = AudioManager.MODE_IN_COMMUNICATION
        }
        VoipConnectionService.route(speaker)
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
            val type = if (speaker) {
                AudioDeviceInfo.TYPE_BUILTIN_SPEAKER
            } else {
                AudioDeviceInfo.TYPE_BUILTIN_EARPIECE
            }
            val device = manager.availableCommunicationDevices.firstOrNull { it.type == type }
            if (device != null && manager.setCommunicationDevice(device)) return
        }
        @Suppress("DEPRECATION")
        manager.isSpeakerphoneOn = speaker
    }

    private fun audio(context: Context?): AudioManager? =
        context?.getSystemService(Context.AUDIO_SERVICE) as? AudioManager
}
