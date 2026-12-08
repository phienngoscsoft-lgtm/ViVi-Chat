package com.vivichat.app

import android.app.Activity
import android.content.Intent
import android.os.Bundle

/**
 * Cửa nhận chia sẻ từ share sheet của hệ thống — chỉ chuyển tiếp rồi đóng ngay.
 *
 * Vì sao không để MainActivity nhận thẳng: share sheet mở activity đích trong
 * task của app nguồn (Tệp của tôi, Thư viện…). `singleTop` không ngăn được việc
 * đó, nên mỗi lần chia sẻ Android dựng thêm một MainActivity — kéo theo một
 * FlutterEngine thứ hai chạy lại toàn bộ app song song với bản đang mở: splash,
 * `/api/me`, đồng bộ, Centrifugo, FCM. Hậu quả thấy được là màn quay vòng rất
 * lâu trước khi vào màn chọn người nhận, request lúc khởi động treo tới hết thời
 * gian chờ, và mỗi tin realtime bị xử lý hai lần.
 *
 * Đổi MainActivity sang `singleTask` cũng giải quyết được nhưng phá vòng đời
 * task mà luồng nghe máy của CallKit đang dựa vào — nên tách ra activity này.
 * `FLAG_ACTIVITY_NEW_TASK` đưa intent về task của chính app; MainActivity đang ở
 * đỉnh thì nhận qua `onNewIntent` (singleTop), chưa chạy thì khởi động bình
 * thường với intent này làm intent ban đầu.
 */
class ShareReceiverActivity : Activity() {

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        forwardToMainActivity(intent)
        finish()
    }

    private fun forwardToMainActivity(shareIntent: Intent) {
        val forwarded = Intent(shareIntent).apply {
            setClass(this@ShareReceiverActivity, MainActivity::class.java)
            // Quyền đọc content:// do app nguồn cấp cho activity này; phải chuyển
            // tiếp thì MainActivity mới sao chép được tệp.
            addFlags(
                Intent.FLAG_ACTIVITY_NEW_TASK or
                    Intent.FLAG_ACTIVITY_SINGLE_TOP or
                    Intent.FLAG_GRANT_READ_URI_PERMISSION,
            )
        }
        startActivity(forwarded)
    }
}
