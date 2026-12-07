package com.novachat.app.app_icon_badge

import android.content.Context
import android.os.Handler
import android.os.Looper
import io.flutter.embedding.engine.plugins.FlutterPlugin
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.util.concurrent.ExecutorService
import java.util.concurrent.Executors

/** Cầu nối Dart → [LauncherBadge]. Xem `lib/app_icon_badge.dart`. */
class AppIconBadgePlugin : FlutterPlugin, MethodChannel.MethodCallHandler {

    private companion object {
        const val CHANNEL = "app.chat/app_icon_badge"
        const val SET_COUNT_METHOD = "setCount"
        const val COUNT_ARGUMENT = "count"

        /**
         * Lời gọi sang launcher là IPC, không được chiếm main thread. Một luồng
         * duy nhất, dùng chung cho mọi engine (app đang mở lẫn isolate nền của
         * FCM), để các lần đặt số tới launcher đúng thứ tự đã gọi — số tới sau
         * cùng phải là số còn lại trên icon.
         */
        val launcherCalls: ExecutorService = Executors.newSingleThreadExecutor()
    }

    private val mainThread = Handler(Looper.getMainLooper())
    private var channel: MethodChannel? = null
    private var applicationContext: Context? = null

    override fun onAttachedToEngine(binding: FlutterPlugin.FlutterPluginBinding) {
        applicationContext = binding.applicationContext
        channel = MethodChannel(binding.binaryMessenger, CHANNEL).also {
            it.setMethodCallHandler(this)
        }
    }

    override fun onDetachedFromEngine(binding: FlutterPlugin.FlutterPluginBinding) {
        channel?.setMethodCallHandler(null)
        channel = null
        applicationContext = null
    }

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        if (call.method != SET_COUNT_METHOD) {
            result.notImplemented()
            return
        }
        val context = applicationContext
        if (context == null) {
            result.success(null)
            return
        }
        val count = call.argument<Int>(COUNT_ARGUMENT) ?: 0
        launcherCalls.execute {
            LauncherBadge.apply(context, count)
            // Trả lời SAU khi launcher đã nhận: handler push nền của Dart chờ
            // Future này, mà tiến trình có thể bị hệ thống dừng ngay khi nó xong.
            mainThread.post { result.success(null) }
        }
    }
}
