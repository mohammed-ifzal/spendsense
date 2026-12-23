package com.financetracker.finance_tracker

import android.app.StatusBarManager
import android.content.ComponentName
import android.content.Intent
import android.graphics.drawable.Icon
import android.os.Build
import android.os.Bundle
import io.flutter.embedding.android.FlutterFragmentActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

// FlutterFragmentActivity (not FlutterActivity): required by local_auth's
// androidx.biometric prompt for the app lock.
class MainActivity : FlutterFragmentActivity() {

    companion object {
        const val ACTION_QUICK_ENTRY = "com.financetracker.finance_tracker.QUICK_ENTRY"
        private const val CHANNEL = "finance_tracker/quick_entry"
    }

    private var channel: MethodChannel? = null

    // Set when the activity is launched (cold start) by the tile, before the
    // Flutter side is ready to receive method calls; Flutter pulls it via
    // consumePendingQuickEntry once it has started up.
    private var pendingQuickEntry = false

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        if (intent?.action == ACTION_QUICK_ENTRY) {
            pendingQuickEntry = true
        }
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        channel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, CHANNEL)
        channel?.setMethodCallHandler { call, result ->
            when (call.method) {
                "consumePendingQuickEntry" -> {
                    result.success(pendingQuickEntry)
                    pendingQuickEntry = false
                }
                "addTile" -> addTile(result)
                else -> result.notImplemented()
            }
        }
    }

    /** Asks Android to add the Log Transaction tile (13+); older versions add it by hand. */
    private fun addTile(result: MethodChannel.Result) {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.TIRAMISU) {
            result.success("manual")
            return
        }
        getSystemService(StatusBarManager::class.java).requestAddTileService(
            ComponentName(this, LogTransactionTileService::class.java),
            "Log Transaction",
            Icon.createWithResource(this, R.drawable.ic_tile_log_transaction),
            mainExecutor,
        ) { code ->
            result.success(
                when (code) {
                    StatusBarManager.TILE_ADD_REQUEST_RESULT_TILE_ADDED -> "added"
                    StatusBarManager.TILE_ADD_REQUEST_RESULT_TILE_ALREADY_ADDED -> "already"
                    StatusBarManager.TILE_ADD_REQUEST_RESULT_TILE_NOT_ADDED -> "dismissed"
                    else -> "manual"
                }
            )
        }
    }

    // Tile tapped while the app is already running (launchMode is singleTop).
    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        if (intent.action == ACTION_QUICK_ENTRY) {
            setIntent(intent)
            val ch = channel
            if (ch != null) {
                ch.invokeMethod("quickEntry", null)
            } else {
                pendingQuickEntry = true
            }
        }
    }
}
