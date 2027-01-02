package com.example.ses

import android.Manifest
import android.content.pm.PackageManager
import android.os.Build
import androidx.core.app.ActivityCompat
import androidx.core.content.ContextCompat
import com.ryanheise.audioservice.AudioServiceActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

/**
 * Extends [AudioServiceActivity] so SonicFlow shares a single Flutter engine
 * with `audio_service` while exposing a minimal Android 13+ notification
 * permission prompt channel with zero extra Dart plugins.
 */
class MainActivity : AudioServiceActivity() {
    companion object {
        private const val NOTIFICATION_CHANNEL = "com.example.ses/notifications"
        private const val EQUALIZER_CHANNEL = "com.example.ses/equalizer"
        private const val NOTIFICATION_PERMISSION_REQUEST_CODE = 1001
    }

    private var pendingPermissionResult: MethodChannel.Result? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, NOTIFICATION_CHANNEL)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "requestNotificationPermission" -> requestNotificationPermission(result)
                    else -> result.notImplemented()
                }
            }

        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, EQUALIZER_CHANNEL)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "isDynamicsProcessingAvailable" -> {
                        result.success(SonicFlowEqualizerBridge.isAvailable())
                    }
                    "attachSession" -> {
                        val sessionId = call.argument<Int>("audioSessionId") ?: -1
                        result.success(SonicFlowEqualizerBridge.attachSession(sessionId))
                    }
                    "applyParameters" -> {
                        val enabled = call.argument<Boolean>("enabled") ?: false
                        val rawGains = call.argument<List<Number>>("gains") ?: emptyList()
                        val gains = rawGains.map { it.toDouble() }
                        val preampDb = call.argument<Number>("preampDb")?.toDouble() ?: 0.0
                        result.success(
                            SonicFlowEqualizerBridge.applyParameters(
                                enabled = enabled,
                                gains = gains,
                                preampDb = preampDb
                            )
                        )
                    }
                    "release" -> {
                        SonicFlowEqualizerBridge.release()
                        result.success(true)
                    }
                    else -> result.notImplemented()
                }
            }
    }

    private fun requestNotificationPermission(result: MethodChannel.Result) {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.TIRAMISU) {
            result.success(true)
            return
        }

        val alreadyGranted = ContextCompat.checkSelfPermission(
            this,
            Manifest.permission.POST_NOTIFICATIONS
        ) == PackageManager.PERMISSION_GRANTED
        if (alreadyGranted) {
            result.success(true)
            return
        }

        if (pendingPermissionResult != null) {
            result.success(false)
            return
        }

        pendingPermissionResult = result
        ActivityCompat.requestPermissions(
            this,
            arrayOf(Manifest.permission.POST_NOTIFICATIONS),
            NOTIFICATION_PERMISSION_REQUEST_CODE
        )
    }

    override fun onRequestPermissionsResult(
        requestCode: Int,
        permissions: Array<out String>,
        grantResults: IntArray
    ) {
        if (requestCode == NOTIFICATION_PERMISSION_REQUEST_CODE) {
            val granted = grantResults.isNotEmpty() &&
                grantResults[0] == PackageManager.PERMISSION_GRANTED
            pendingPermissionResult?.success(granted)
            pendingPermissionResult = null
            return
        }
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)
    }
}
