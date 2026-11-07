package io.superapp.super_app_manager.voip

import android.os.Build
import android.os.Bundle
import android.telecom.Connection
import android.telecom.ConnectionRequest
import android.telecom.ConnectionService
import android.telecom.DisconnectCause
import android.telecom.PhoneAccountHandle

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
        connection.setInitializing()
        connection.setRinging()
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            connection.connectionProperties = Connection.PROPERTY_SELF_MANAGED
        }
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
        val extras = request?.extras ?: Bundle()
        val callId = extras.getString(VoipCallManager.EXTRA_CALL).orEmpty()
        val connection = VoipConnection(callId)
        connection.setDialing()
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            connection.connectionProperties = Connection.PROPERTY_SELF_MANAGED
        }
        connections[callId] = connection
        return connection
    }

    class VoipConnection(private val callId: String) : Connection() {
        override fun onAnswer() {
            VoipCallManager.answer(callId)
            setActive()
        }

        override fun onReject() {
            VoipCallManager.decline(callId)
            setDisconnected(DisconnectCause(DisconnectCause.REJECTED))
            destroy()
            connections.remove(callId)
        }

        override fun onDisconnect() {
            VoipCallManager.end(callId)
            setDisconnected(DisconnectCause(DisconnectCause.LOCAL))
            destroy()
            connections.remove(callId)
        }

        override fun onAbort() {
            onReject()
        }
    }

    companion object {
        private val connections = HashMap<String, VoipConnection>()

        fun extrasFor(callId: String): Bundle =
            Bundle().apply { putString(VoipCallManager.EXTRA_CALL, callId) }
    }
}
