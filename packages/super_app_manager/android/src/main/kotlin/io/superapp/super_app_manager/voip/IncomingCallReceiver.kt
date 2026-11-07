package io.superapp.super_app_manager.voip

import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent

class IncomingCallReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        val callId = intent.getStringExtra(IncomingCallActivity.EXTRA_CALL_ID) ?: return
        VoipCallManager.ensureContext(context)
        when (intent.action) {
            VoipCallManager.ACTION_ANSWER -> VoipCallManager.answer(callId)
            VoipCallManager.ACTION_DECLINE -> VoipCallManager.decline(callId)
        }
    }

    companion object {
        fun intent(context: Context, action: String, callId: String): Intent =
            Intent(context, IncomingCallReceiver::class.java).apply {
                this.action = action
                putExtra(IncomingCallActivity.EXTRA_CALL_ID, callId)
            }
    }
}
