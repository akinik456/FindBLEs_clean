package com.findbles.find_bles

import android.app.*
import android.bluetooth.BluetoothAdapter
import android.bluetooth.BluetoothManager
import android.bluetooth.le.*
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.os.IBinder
import android.os.SystemClock
import androidx.core.app.NotificationCompat
import androidx.core.content.ContextCompat

class BleForegroundService : Service() {

    companion object {
        const val ACTION_START = "FIND_BLES_START"
        const val ACTION_STOP = "FIND_BLES_STOP"

        const val NOTIF_CHANNEL_ID = "findbles_channel"
        const val NOTIF_ID = 1001
		private const val KEY_SHOULD_RUN = "should_run"


        // heartbeat
        private const val PREFS = "findbles_prefs"
        private const val KEY_HEARTBEAT = "heartbeat_ms"

        // UI bridge (EventChannel sink)
        @Volatile private var eventSink: io.flutter.plugin.common.EventChannel.EventSink? = null

        fun setEventSink(sink: io.flutter.plugin.common.EventChannel.EventSink?) {
            eventSink = sink
        }

        private fun emit(map: Map<String, Any?>) {
            try { eventSink?.success(map) } catch (_: Throwable) {}
        }

        fun start(context: Context) {
    context.getSharedPreferences(PREFS, Context.MODE_PRIVATE)
        .edit().putBoolean(KEY_SHOULD_RUN, true).apply()

    val i = Intent(context, BleForegroundService::class.java).apply { action = ACTION_START }
    ContextCompat.startForegroundService(context, i)
}

fun stop(context: Context) {
    context.getSharedPreferences(PREFS, Context.MODE_PRIVATE)
        .edit().putBoolean(KEY_SHOULD_RUN, false).apply()

    val i = Intent(context, BleForegroundService::class.java).apply { action = ACTION_STOP }
    context.startService(i)
}
    }

    @Volatile private var acceptResults = false
	private var scanner: BluetoothLeScanner? = null
    private var scanning = false
    private var seen = 0
    private var startedAtElapsed = 0L

    override fun onCreate() {
        super.onCreate()
        createNotificationChannel()
        setupScanner()
    }

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
	val shouldRun = getSharedPreferences(PREFS, MODE_PRIVATE)
    .getBoolean(KEY_SHOULD_RUN, false)

// Android bazen START_STICKY ile intent=null restart eder.
// shouldRun=false ise kendini kapat, scan başlatma.
if (intent?.action == null) {
    if (!shouldRun) {
        stopScan()
        stopForeground(STOP_FOREGROUND_REMOVE)
        stopSelf()
        return START_NOT_STICKY
    } else {
        // shouldRun=true ise scan devam etsin (istersen burada startScan() da diyebilirsin)
        // ama biz güvenli olsun diye sadece "çalışıyorsa dokunma" mantığıyla bırakıyoruz.
        return START_STICKY
    }
}

        when (intent?.action) {
            ACTION_START -> {
                startForeground(NOTIF_ID, buildNotification("Scanning…"))
                startedAtElapsed = SystemClock.elapsedRealtime()
				acceptResults = true
                startScan()
                emit(mapOf("type" to "scanState", "state" to "running"))
				return START_STICKY
			}
            ACTION_STOP -> {
                stopScan()
                emit(mapOf("type" to "scanState", "state" to "stopped"))
                stopForeground(STOP_FOREGROUND_REMOVE)
                stopSelf()
				return START_NOT_STICKY
            }			
		}
		return START_STICKY
    }
	
	
    override fun onDestroy() {
        stopScan()
        super.onDestroy()
    }

    override fun onBind(intent: Intent?): IBinder? = null

    private fun setupScanner() {
        val bm = getSystemService(Context.BLUETOOTH_SERVICE) as BluetoothManager
        val adapter: BluetoothAdapter? = bm.adapter
        scanner = adapter?.bluetoothLeScanner
    }

    private fun hasScanPermission(): Boolean {
        // Android 12+: BLUETOOTH_SCAN runtime
        val scanOk = ContextCompat.checkSelfPermission(this, android.Manifest.permission.BLUETOOTH_SCAN) == PackageManager.PERMISSION_GRANTED
        // Eski cihazlar / bazı vendorlar
        val locOk = ContextCompat.checkSelfPermission(this, android.Manifest.permission.ACCESS_FINE_LOCATION) == PackageManager.PERMISSION_GRANTED
        return scanOk || locOk
    }

    private fun startScan() {
        if (scanning) return
        if (!hasScanPermission()) {
            emit(mapOf("type" to "scanState", "state" to "no_permission"))
            updateNotification("No permission")
            return
        }

        val s = scanner ?: run {
            emit(mapOf("type" to "scanState", "state" to "no_scanner"))
            updateNotification("Bluetooth scanner unavailable")
            return
        }

        val settings = ScanSettings.Builder()
            .setScanMode(ScanSettings.SCAN_MODE_LOW_LATENCY)
            .build()

        // İstersen filtre ekleriz (v1 şimdilik boş)
        val filters: List<ScanFilter> = emptyList()

        s.startScan(filters, settings, scanCallback)
        scanning = true
        updateNotification("Scanning…")
        heartbeat()
    }

    private fun stopScan() {
    acceptResults = false          // <-- en kritik satır
    if (!scanning) return
    scanning = false               // önce state’i kapat

    try {
        scanner?.stopScan(scanCallback)
        scanner?.flushPendingScanResults(scanCallback)
    } catch (_: Throwable) {}

    updateNotification("Stopped")
}

    private val scanCallback = object : ScanCallback() {
        override fun onScanResult(callbackType: Int, result: ScanResult) {
		if (!acceptResults) return

            seen++
            heartbeat()

            val d = result.device
            val name = try { d.name } catch (_: SecurityException) { null }

            emit(
                mapOf(
                    "type" to "deviceSeen",
                    "id" to (d.address ?: "unknown"),
                    "name" to name,
                    "rssi" to result.rssi,
                    "ts" to System.currentTimeMillis()
                )
            )

            if (seen % 25 == 0) {
                val uptimeSec = ((SystemClock.elapsedRealtime() - startedAtElapsed) / 1000).toInt()
                emit(mapOf("type" to "stats", "seen" to seen, "uptimeSec" to uptimeSec))
            }
        }

        override fun onScanFailed(errorCode: Int) {
            emit(mapOf("type" to "scanState", "state" to "failed", "errorCode" to errorCode))
            updateNotification("Scan failed: $errorCode")
        }
    }

    private fun heartbeat() {
        getSharedPreferences(PREFS, MODE_PRIVATE)
            .edit()
            .putLong(KEY_HEARTBEAT, System.currentTimeMillis())
            .apply()
    }

    private fun createNotificationChannel() {
        val nm = getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
        val ch = NotificationChannel(
            NOTIF_CHANNEL_ID,
            "FindBLEs Background",
            NotificationManager.IMPORTANCE_LOW
        )
        nm.createNotificationChannel(ch)
    }

    private fun buildNotification(text: String): Notification {
    val launchIntent = packageManager.getLaunchIntentForPackage(packageName)
    val launchPi = PendingIntent.getActivity(
        this,
        0,
        launchIntent,
        PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT
    )

    // STOP action -> service'e ACTION_STOP gönderir
    val stopIntent = Intent(this, BleForegroundService::class.java).apply { action = ACTION_STOP }
    val stopPi = PendingIntent.getService(
        this,
        1,
        stopIntent,
        PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT
    )

    return NotificationCompat.Builder(this, NOTIF_CHANNEL_ID)
        .setContentTitle("FindBLEs")
        .setContentText(text)
        .setSmallIcon(android.R.drawable.stat_sys_data_bluetooth) // v1 geçici
        .setContentIntent(launchPi)
        .addAction(android.R.drawable.ic_media_pause, "STOP", stopPi) // <-- önemli
        .setOngoing(true) // Foreground için normal
        .build()
}

    private fun updateNotification(text: String) {
        val nm = getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
        nm.notify(NOTIF_ID, buildNotification(text))
    }
}
