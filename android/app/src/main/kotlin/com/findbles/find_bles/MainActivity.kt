package com.findbles.find_bles


import android.os.Build
import androidx.core.content.ContextCompat
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {

    private val CONTROL = "findbles/control"
    private val EVENTS = "findbles/events"
	
	private fun requestBlePermissionsIfNeeded() {
    if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
        requestPermissions(
            arrayOf(
                android.Manifest.permission.BLUETOOTH_SCAN,
                android.Manifest.permission.BLUETOOTH_CONNECT
            ),
            1001
        )
    } else {
        requestPermissions(
            arrayOf(
                android.Manifest.permission.ACCESS_FINE_LOCATION
            ),
            1001
        )
    }
}


    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)

        // Event stream
        EventChannel(flutterEngine.dartExecutor.binaryMessenger, EVENTS)
            .setStreamHandler(object : EventChannel.StreamHandler {
                override fun onListen(arguments: Any?, events: EventChannel.EventSink?) {
                    BleForegroundService.setEventSink(events)
                }

                override fun onCancel(arguments: Any?) {
                    BleForegroundService.setEventSink(null)
                }
            })

        // Control methods
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, CONTROL)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "start" -> {
                        requestBlePermissionsIfNeeded()   // <-- BUNU EKLE
    BleForegroundService.start(this)
    result.success(true)
                    }
                    "stop" -> {
                        BleForegroundService.stop(this)
                        result.success(true)
                    }
                    "ping" -> result.success("pong")
                    else -> result.notImplemented()
                }
            }
    }
}
