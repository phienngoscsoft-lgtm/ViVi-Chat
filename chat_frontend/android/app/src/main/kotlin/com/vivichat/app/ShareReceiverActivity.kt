package com.vivichat.app

import android.app.Activity
import android.content.Intent
import android.net.Uri
import android.os.Build
import android.os.Bundle
import android.os.Parcelable
import android.provider.OpenableColumns
import android.util.Log
import android.view.View
import android.widget.Toast
import java.io.File
import java.util.concurrent.Executors

/**
 * Cửa nhận chia sẻ từ share sheet của hệ thống — chỉ chuyển tiếp rồi đóng.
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

    private companion object {
        const val TAG = "ShareReceiverActivity"

        /** Tệp nhỏ chép xong trước mốc này thì khỏi hiện khung chờ cho đỡ nháy. */
        const val PROGRESS_DELAY_MILLIS = 300L
    }

    private val ioExecutor = Executors.newSingleThreadExecutor()
    private var isCopying = false

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        if (sharedUris(intent).none(::needsLocalCopy)) {
            forwardToMainActivity(intent)
            finish()
            return
        }
        // Tệp có thể nặng hàng trăm MB — sao chép trên luồng chính là treo app. Chỉ
        // đóng activity sau khi chép xong: quyền đọc URI hết hiệu lực cùng nó.
        isCopying = true
        showProgressIfSlow()
        ioExecutor.execute {
            val readableIntent = withLocalCopies(intent)
            runOnUiThread {
                // Đã rời màn chia sẻ, hoặc xoay máy và activity mới đang tự chép lại.
                if (isDestroyed) return@runOnUiThread
                isCopying = false
                forwardToMainActivity(readableIntent)
                finish()
            }
        }
    }

    override fun onDestroy() {
        ioExecutor.shutdownNow()
        // Manifest khai báo noHistory nên rời màn hình là activity bị đóng và lần chia
        // sẻ mất luôn: phải báo, nếu không người dùng tưởng tệp vẫn đang được gửi.
        if (isCopying && !isChangingConfigurations) {
            Toast.makeText(applicationContext, R.string.share_cancelled, Toast.LENGTH_LONG).show()
        }
        super.onDestroy()
    }

    private fun showProgressIfSlow() {
        setContentView(R.layout.activity_share_receiver)
        // Trước Android 15 nội dung không tự tràn ra sau thanh trạng thái: nền tối của
        // khung chờ dừng ở mép dưới, để lại dải trắng nuốt mất đồng hồ và pin.
        @Suppress("DEPRECATION")
        window.decorView.systemUiVisibility =
            View.SYSTEM_UI_FLAG_LAYOUT_STABLE or
                View.SYSTEM_UI_FLAG_LAYOUT_FULLSCREEN or
                View.SYSTEM_UI_FLAG_LAYOUT_HIDE_NAVIGATION
        val progress = findViewById<View>(R.id.share_progress)
        progress.postDelayed({ progress.visibility = View.VISIBLE }, PROGRESS_DELAY_MILLIS)
    }

    private fun needsLocalCopy(uri: Uri): Boolean =
        SharedDocumentCache.needsLocalCopy(uri.authority)

    private fun sharedUris(shareIntent: Intent): List<Uri> =
        if (shareIntent.action == Intent.ACTION_SEND_MULTIPLE) {
            shareIntent.streamUris()
        } else {
            listOfNotNull(shareIntent.streamUri())
        }

    private fun withLocalCopies(shareIntent: Intent): Intent {
        val cache = SharedDocumentCache(File(cacheDir, SharedDocumentCache.DIRECTORY_NAME))
        cache.deleteExpired()
        val readableUris = sharedUris(shareIntent).map { localCopyOrSelf(it, cache) }
        return Intent(shareIntent).apply {
            if (action == Intent.ACTION_SEND_MULTIPLE) {
                putParcelableArrayListExtra(Intent.EXTRA_STREAM, ArrayList<Parcelable>(readableUris))
            } else {
                putExtra(Intent.EXTRA_STREAM, readableUris.single())
            }
        }
    }

    /** Chép hỏng thì giữ URI gốc: máy đã cấp quyền ảnh vẫn đọc được như trước. */
    private fun localCopyOrSelf(uri: Uri, cache: SharedDocumentCache): Uri {
        if (!needsLocalCopy(uri)) return uri
        return try {
            val content = contentResolver.openInputStream(uri) ?: return uri
            Uri.fromFile(content.use { cache.store(displayNameOf(uri), it) })
        } catch (e: Exception) {
            Log.w(TAG, "Không chép được tệp chia sẻ", e)
            uri
        }
    }

    private fun displayNameOf(uri: Uri): String? =
        contentResolver.query(uri, arrayOf(OpenableColumns.DISPLAY_NAME), null, null, null)
            ?.use { cursor -> if (cursor.moveToFirst()) cursor.getString(0) else null }

    private fun Intent.streamUri(): Uri? =
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
            getParcelableExtra(Intent.EXTRA_STREAM, Uri::class.java)
        } else {
            @Suppress("DEPRECATION")
            getParcelableExtra(Intent.EXTRA_STREAM)
        }

    private fun Intent.streamUris(): List<Uri> =
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
            getParcelableArrayListExtra(Intent.EXTRA_STREAM, Uri::class.java)
        } else {
            @Suppress("DEPRECATION")
            getParcelableArrayListExtra<Uri>(Intent.EXTRA_STREAM)
        }.orEmpty()

    private fun forwardToMainActivity(shareIntent: Intent) {
        val forwarded = Intent(shareIntent).apply {
            setClass(this@ShareReceiverActivity, MainActivity::class.java)
            // App nguồn có thể gắn thêm URI của tệp vào `data` (Quản lý tệp làm vậy khi
            // chia sẻ một tệp). Flutter coi `data` là deep link và mở route theo nó →
            // màn "Page Not Found". Nội dung chia sẻ đã nằm trong EXTRA_STREAM.
            setDataAndType(null, shareIntent.type)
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
