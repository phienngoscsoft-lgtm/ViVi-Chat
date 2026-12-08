package com.vivichat.app.app_icon_badge

import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.util.Log

/**
 * Đặt số tin chưa đọc lên icon app ở màn hình chính.
 *
 * Android không có API chung cho việc này. Phần lớn launcher (Oppo, Xiaomi,
 * Pixel…) tự suy ra chấm / số từ thông báo đang nằm trên khay, app không đặt
 * thẳng được — với các máy đó con số đúng đến từ `number` gắn trên từng thông
 * báo, không phải từ đây. Ở đây chỉ còn giao thức broadcast `BADGE_COUNT_UPDATE`
 * mà Samsung, LG, Sony… nhận.
 *
 * KHÔNG gọi provider `content://com.android.badge/badge` của ColorOS (Oppo /
 * realme / OnePlus): đo trên Oppo CPH2363, ColorOS 14, launcher chỉ nhận lời gọi
 * `setAppBadgeCount` từ gói nằm trong danh sách riêng của Oppo (Facebook,
 * WhatsApp…) và lặng lẽ bỏ qua mọi gói khác, không báo lỗi.
 */
internal object LauncherBadge {

    private const val TAG = "AppIconBadge"

    private const val BADGE_COUNT_UPDATE_ACTION = "android.intent.action.BADGE_COUNT_UPDATE"
    private const val BADGE_COUNT_EXTRA = "badge_count"
    private const val BADGE_PACKAGE_EXTRA = "badge_count_package_name"
    private const val BADGE_ACTIVITY_EXTRA = "badge_count_class_name"

    fun apply(context: Context, count: Int) {
        val launcherActivity = context.packageManager
            .getLaunchIntentForPackage(context.packageName)?.component?.className ?: return
        val update = Intent(BADGE_COUNT_UPDATE_ACTION).apply {
            putExtra(BADGE_COUNT_EXTRA, count.coerceAtLeast(0))
            putExtra(BADGE_PACKAGE_EXTRA, context.packageName)
            putExtra(BADGE_ACTIVITY_EXTRA, launcherActivity)
        }
        try {
            // Android 8+ không giao broadcast ngầm định cho receiver khai trong
            // manifest, nên phải gửi đích danh tới từng launcher có nhận.
            for (receiver in context.packageManager.queryBroadcastReceivers(update, 0)) {
                val target = receiver.activityInfo ?: continue
                context.sendBroadcast(
                    Intent(update).setComponent(ComponentName(target.packageName, target.name)),
                )
            }
        } catch (e: Exception) {
            Log.w(TAG, "Không gửi được broadcast cập nhật badge", e)
        }
    }
}
