package com.vivichat.app

import java.io.File
import java.io.InputStream
import java.io.InterruptedIOException
import java.io.OutputStream

/**
 * Nơi giữ bản sao của tài liệu được chia sẻ từ app Quản lý tệp.
 *
 * Mỗi tài liệu nằm trong một thư mục con riêng: hai tệp trùng tên ở hai thư mục
 * khác nhau trên máy không được ghi đè lên nhau trong cùng một lần chia sẻ.
 */
class SharedDocumentCache(private val rootDir: File) {

    companion object {
        const val DIRECTORY_NAME = "shared_documents"
        private const val MAX_AGE_MILLIS = 24L * 60 * 60 * 1000
        private const val FALLBACK_NAME = "file"
        private const val EXTERNAL_STORAGE_AUTHORITY = "com.android.externalstorage.documents"

        /**
         * `receive_sharing_intent` đổi URI của nguồn này thành đường dẫn
         * `/storage/emulated/0/...` rồi đọc thẳng, bỏ qua quyền đọc mà app nguồn đã
         * cấp kèm URI. Không có quyền thư viện ảnh — hoặc với tệp không phải
         * ảnh/video, dù đã có quyền — thì Android chặn. Các nguồn khác được plugin
         * sao chép qua ContentResolver nên không cần can thiệp.
         */
        fun needsLocalCopy(uriAuthority: String?): Boolean =
            uriAuthority == EXTERNAL_STORAGE_AUTHORITY
    }

    fun store(displayName: String?, content: InputStream): File {
        val directory = File(rootDir, System.nanoTime().toString()).apply { mkdirs() }
        val target = File(directory, safeFileName(displayName))
        try {
            target.outputStream().use { copyUntilInterrupted(content, it) }
        } catch (e: Exception) {
            directory.deleteRecursively()
            throw e
        }
        return target
    }

    /** Như `copyTo` nhưng dừng được: tệp hàng trăm MB không chép nốt cho lần chia sẻ đã bỏ. */
    private fun copyUntilInterrupted(source: InputStream, destination: OutputStream) {
        val buffer = ByteArray(DEFAULT_BUFFER_SIZE)
        while (true) {
            if (Thread.currentThread().isInterrupted) throw InterruptedIOException()
            val byteCount = source.read(buffer)
            if (byteCount < 0) return
            destination.write(buffer, 0, byteCount)
        }
    }

    /**
     * Chỉ dọn bản sao đã cũ: lần chia sẻ ngay trước có thể vẫn đang chờ người dùng
     * chọn người nhận hoặc đang tải lên.
     */
    fun deleteExpired(nowMillis: Long = System.currentTimeMillis()) {
        rootDir.listFiles()
            ?.filter { nowMillis - it.lastModified() > MAX_AGE_MILLIS }
            ?.forEach { it.deleteRecursively() }
    }

    /** Tên do app nguồn đặt — chỉ lấy phần cuối để không ghi ra ngoài thư mục cache. */
    private fun safeFileName(displayName: String?): String =
        displayName?.substringAfterLast('/')
            ?.takeIf { it.isNotBlank() && it != "." && it != ".." }
            ?: FALLBACK_NAME
}
