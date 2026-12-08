package com.vivichat.app

import android.content.Context
import android.content.Intent
import android.os.Build
import android.os.Bundle
import android.os.PowerManager
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

/**
 * Feature 017 — Tắt màn hình khi người dùng kề máy vào tai lúc đang đàm thoại,
 * như mọi ứng dụng gọi điện.
 *
 * Không có nó, màn hình vẫn sáng và vẫn nhận cảm ứng khi áp tai nghe qua loa
 * trong → má chạm trúng nút "Kết thúc" và cúp máy giữa cuộc gọi (đã tái hiện
 * được trên máy thật: mọi lần đứt đều có stack `hangUp ← handleTap`).
 *
 * Tự cài đặt thay vì dùng plugin có sẵn: các package proximity trên pub.dev đòi
 * Kotlin Gradle Plugin 2.x, không nâng được nếu chưa nâng toolchain cả dự án.
 */
class MainActivity : FlutterActivity() {

    private companion object {
        const val PROXIMITY_CHANNEL = "app.chat/proximity"
        const val WAKE_LOCK_TAG = "sync:call-proximity"
        const val LOCK_SCREEN_CHANNEL = "app.chat/lock_screen"

        /** Extra mà flutter_callkit_incoming gắn vào mọi intent mở app của nó. */
        const val CALLKIT_CALL_DATA_EXTRA = "EXTRA_CALLKIT_CALL_DATA"
    }

    private var proximityWakeLock: PowerManager.WakeLock? = null
    private var documentPicker: DocumentPickerChannel? = null
    private var deviceFiles: DeviceFilesChannel? = null
    private var videoTranscoder: VideoTranscodeChannel? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        documentPicker = DocumentPickerChannel(this, flutterEngine.dartExecutor.binaryMessenger)
        deviceFiles = DeviceFilesChannel(applicationContext, flutterEngine.dartExecutor.binaryMessenger)
        videoTranscoder = VideoTranscodeChannel(applicationContext, flutterEngine.dartExecutor.binaryMessenger)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, PROXIMITY_CHANNEL)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "setActive" -> {
                        setProximityLock(call.argument<Boolean>("active") == true)
                        result.success(null)
                    }
                    "isSupported" -> result.success(isProximityLockSupported())
                    else -> result.notImplemented()
                }
            }
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, LOCK_SCREEN_CHANNEL)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "setShowOverLockScreen" -> {
                        setShowOverLockScreen(call.argument<Boolean>("show") == true)
                        result.success(null)
                    }
                    else -> result.notImplemented()
                }
            }
    }

    override fun onCreate(savedInstanceState: Bundle?) {
        // Phải chạy trước khi ExoPlayer mở kết nối đầu tiên. Xem lý do trong
        // StaleOcspStapleTolerance — vá tạm, gỡ khi máy chủ sửa xong.
        StaleOcspStapleTolerance.install()
        // Mở lạnh bằng nút "Nghe" lúc máy khoá: phải hiện đè màn khoá TRƯỚC khi
        // Flutter chạy, nếu không màn gọi nằm sau màn khoá. Dart tắt lại khi cuộc
        // gọi kết thúc.
        if (isLaunchedByCallkit(intent)) setShowOverLockScreen(true)
        super.onCreate(savedInstanceState)
    }

    override fun onNewIntent(intent: Intent) {
        if (isLaunchedByCallkit(intent)) setShowOverLockScreen(true)
        super.onNewIntent(intent)
    }

    private fun isLaunchedByCallkit(intent: Intent?): Boolean =
        intent?.hasExtra(CALLKIT_CALL_DATA_EXTRA) == true

    /**
     * Chỉ bật trong lúc có cuộc gọi. Bật thường trực thì mỗi lần màn hình bật lại
     * app hiện đè màn khoá dù máy chưa mở khoá, mở activity khác (trình chọn tệp,
     * Cài đặt) là máy bật màn khoá lên.
     */
    private fun setShowOverLockScreen(show: Boolean) {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O_MR1) {
            setShowWhenLocked(show)
            setTurnScreenOn(show)
        } else {
            @Suppress("DEPRECATION")
            val flags = android.view.WindowManager.LayoutParams.FLAG_SHOW_WHEN_LOCKED or
                android.view.WindowManager.LayoutParams.FLAG_TURN_SCREEN_ON
            if (show) window.addFlags(flags) else window.clearFlags(flags)
        }
    }

    private fun powerManager(): PowerManager =
        getSystemService(Context.POWER_SERVICE) as PowerManager

    private fun isProximityLockSupported(): Boolean =
        powerManager().isWakeLockLevelSupported(PowerManager.PROXIMITY_SCREEN_OFF_WAKE_LOCK)

    /**
     * Giữ/thả proximity wake lock. Idempotent, và nuốt mọi lỗi: máy không có cảm
     * biến hoặc ROM chặn thì mất tính năng phụ này, tuyệt đối không được làm
     * hỏng cuộc gọi đang diễn ra.
     */
    private fun setProximityLock(active: Boolean) {
        try {
            if (active) {
                if (proximityWakeLock?.isHeld == true) return
                if (!isProximityLockSupported()) return
                val lock = proximityWakeLock ?: powerManager().newWakeLock(
                    PowerManager.PROXIMITY_SCREEN_OFF_WAKE_LOCK,
                    WAKE_LOCK_TAG,
                ).also { proximityWakeLock = it }
                lock.acquire()
            } else {
                proximityWakeLock?.takeIf { it.isHeld }?.release()
            }
        } catch (e: Exception) {
            android.util.Log.w("MainActivity", "proximity lock($active) lỗi", e)
        }
    }

    @Deprecated("FlutterActivity vẫn dựa trên onActivityResult")
    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        if (documentPicker?.onActivityResult(requestCode, resultCode, data) == true) return
        super.onActivityResult(requestCode, resultCode, data)
    }

    override fun onDestroy() {
        // Không để màn hình kẹt trạng thái tắt khi activity chết giữa cuộc gọi.
        setProximityLock(false)
        proximityWakeLock = null
        documentPicker?.dispose()
        documentPicker = null
        deviceFiles?.dispose()
        deviceFiles = null
        super.onDestroy()
    }
}
