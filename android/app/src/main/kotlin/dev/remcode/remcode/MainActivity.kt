package dev.remcode.remcode

import android.app.ActivityManager
import android.app.ApplicationExitInfo
import android.content.Context
import android.net.ConnectivityManager
import android.net.Network
import android.os.Handler
import android.os.Looper
import io.flutter.embedding.android.FlutterFragmentActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterFragmentActivity() {
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "remcode/exit").setMethodCallHandler { call, result ->
            if (call.method == "lastExitReason") result.success(lastExitReason()) else result.notImplemented()
        }
        EventChannel(flutterEngine.dartExecutor.binaryMessenger, "remcode/network")
            .setStreamHandler(NetworkChanges(getSystemService(ConnectivityManager::class.java)))
    }

    private fun lastExitReason(): String {
        val manager = getSystemService(Context.ACTIVITY_SERVICE) as ActivityManager
        val last = manager.getHistoricalProcessExitReasons(packageName, 0, 1).firstOrNull() ?: return "none"
        return if (last.closedByTheOwner()) "owner" else "system"
    }

    private fun ApplicationExitInfo.closedByTheOwner(): Boolean =
        reason in ownerReasons || (reason == ApplicationExitInfo.REASON_OTHER && description.orEmpty().contains("remove task"))

    private val ownerReasons = setOf(
        ApplicationExitInfo.REASON_USER_REQUESTED,
        ApplicationExitInfo.REASON_EXIT_SELF,
        ApplicationExitInfo.REASON_USER_STOPPED,
    )
}

private class NetworkChanges(private val manager: ConnectivityManager) :
    ConnectivityManager.NetworkCallback(), EventChannel.StreamHandler {
    private var events: EventChannel.EventSink? = null

    override fun onListen(arguments: Any?, sink: EventChannel.EventSink) {
        events = sink
        manager.registerDefaultNetworkCallback(this, Handler(Looper.getMainLooper()))
        sink.success(manager.activeNetwork != null)
    }

    override fun onAvailable(network: Network) {
        events?.success(true)
    }

    override fun onLost(network: Network) {
        events?.success(false)
    }

    override fun onCancel(arguments: Any?) {
        events = null
        manager.unregisterNetworkCallback(this)
    }
}
