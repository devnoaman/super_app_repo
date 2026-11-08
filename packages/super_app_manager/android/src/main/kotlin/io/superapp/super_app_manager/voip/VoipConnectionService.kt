package io.superapp.super_app_manager.voip

import android.os.Build
import android.os.Bundle
import android.os.Handler
import android.os.Looper
import android.telecom.CallAudioState
import android.telecom.Connection
import android.telecom.ConnectionRequest
import android.telecom.ConnectionService
import android.telecom.DisconnectCause
import android.telecom.PhoneAccountHandle
import android.telecom.TelecomManager

/**
 * Self-managed Telecom connection so OEMs treat this as a real call
 * (Bluetooth routing, in-call UI on some devices). Incoming UI is still
 * [IncomingCallActivity]; Telecom is best-effort.
 */
class VoipConnectionService : ConnectionService() {
    override fun onCreateIncomingConnection(
        connectionManagerPhoneAccount: PhoneAccountHandle?,
        request: ConnectionRequest?,
    ): Connection {
        val extras = request?.extras ?: Bundle()
        val callId = extras.getString(VoipCallManager.EXTRA_CALL).orEmpty()
        val connection = VoipConnection(callId)
        markSelfManaged(connection)
        connection.setInitializing()
        connection.setRinging()
        connection.connectionCapabilities =
            Connection.CAPABILITY_MUTE or Connection.CAPABILITY_SUPPORT_HOLD
        connections[callId] = connection
        return connection
    }

    override fun onCreateIncomingConnectionFailed(
        connectionManagerPhoneAccount: PhoneAccountHandle?,
        request: ConnectionRequest?,
    ) {
        // IncomingCallActivity still rings.
    }

    override fun onCreateOutgoingConnection(
        connectionManagerPhoneAccount: PhoneAccountHandle?,
        request: ConnectionRequest?,
    ): Connection {
        val callId = callIdOf(request)
        val connection = VoipConnection(callId)
        markSelfManaged(connection)
        connection.setDialing()
        // Samsung drops custom extras on placeCall, so a miss here used to
        // leave a Dialing call that blocked the next one until the app died.
        if (callId.isEmpty() || !VoipCallManager.outgoingStillCurrent(callId)) {
            connection.close(DisconnectCause.CANCELED)
            return connection
        }
        connections[callId] = connection
        if (!VoipCallManager.outgoingStillCurrent(callId)) {
            finish(callId, DisconnectCause.CANCELED)
            return connection
        }
        if (VoipCallManager.isConnected(callId)) activate(callId)
        return connection
    }

    class VoipConnection(private val callId: String) : Connection() {
        override fun onAnswer() {
            VoipCallManager.answer(callId)
            setActive()
        }

        override fun onReject() {
            // Drop it before decline(), which also finishes the connection.
            // Finishing twice throws and the call stays up until the process dies.
            connections.remove(callId)
            VoipCallManager.decline(callId)
            close(DisconnectCause.REJECTED)
        }

        override fun onDisconnect() {
            connections.remove(callId)
            VoipCallManager.end(callId)
            close(DisconnectCause.LOCAL)
        }

        override fun onAbort() {
            onReject()
        }
    }

    companion object {
        private val connections = HashMap<String, VoipConnection>()

        fun route(speaker: Boolean) {
            if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O) return
            val route = if (speaker) CallAudioState.ROUTE_SPEAKER else CallAudioState.ROUTE_EARPIECE
            for (connection in connections.values) {
                try {
                    connection.setAudioRoute(route)
                } catch (_: Exception) {
                }
            }
        }

        fun extrasFor(callId: String): Bundle =
            Bundle().apply { putString(VoipCallManager.EXTRA_CALL, callId) }

        fun activate(callId: String) {
            val connection = connections[callId] ?: return
            try {
                connection.setActive()
                route(CallAudioRoute.speaker)
            } catch (_: Exception) {
            }
        }

        /// Tells Telecom the call is over so the system releases the
        /// microphone now, instead of when the app is swiped away.
        fun finish(callId: String, cause: Int) {
            val connection = connections.remove(callId) ?: return
            connection.close(cause)
        }

        fun finishAll(cause: Int) {
            for (id in connections.keys.toList()) finish(id, cause)
        }

        fun callIdOf(request: ConnectionRequest?): String {
            val extras = request?.extras
            val nested = extras?.getBundle(TelecomManager.EXTRA_OUTGOING_CALL_EXTRAS)
            val fromExtras = extras?.getString(VoipCallManager.EXTRA_CALL)
                ?: nested?.getString(VoipCallManager.EXTRA_CALL)
            if (!fromExtras.isNullOrEmpty()) return fromExtras
            return request?.address?.schemeSpecificPart.orEmpty()
        }

        private fun markSelfManaged(connection: Connection) {
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                connection.connectionProperties = Connection.PROPERTY_SELF_MANAGED
            }
        }
    }
}

private val mainHandler = Handler(Looper.getMainLooper())

private fun Connection.close(cause: Int) {
    val connection = this
    val run = Runnable {
        try {
            connection.setDisconnected(DisconnectCause(cause))
            connection.destroy()
        } catch (_: Exception) {
        }
    }
    if (Looper.myLooper() == Looper.getMainLooper()) run.run() else mainHandler.post(run)
}
