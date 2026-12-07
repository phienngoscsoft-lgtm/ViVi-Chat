package com.novachat.app

import android.app.Activity
import android.content.Intent
import android.net.Uri
import android.os.Handler
import android.os.Looper
import android.provider.OpenableColumns
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.util.concurrent.Executors

/**
 * Chọn tài liệu để gửi, tách làm hai bước: [pick] chỉ trả tên + dung lượng,
 * [copyToCache] mới sao chép nội dung.
 *
 * Vì sao không dùng thẳng file_picker: plugin sao chép TOÀN BỘ tệp về cache rồi
 * mới trả kết quả. Tệp vài trăm MB trên Google Drive phải tải hết về máy chỉ để
 * app phát hiện nó vượt trần dung lượng và từ chối. Dung lượng lấy được tức thì
 * qua `OpenableColumns.SIZE` của DocumentsProvider mà không cần tải.
 */
class DocumentPickerChannel(
    private val activity: Activity,
    messenger: BinaryMessenger,
) : MethodChannel.MethodCallHandler {

    private companion object {
        const val CHANNEL = "app.chat/document_picker"
        const val REQUEST_CODE = 0x4D44 // "MD"
        const val CACHE_DIR = "document_picker"
        const val COPY_BUFFER_BYTES = 64 * 1024
    }

    private val channel = MethodChannel(messenger, CHANNEL).also {
        it.setMethodCallHandler(this)
    }
    private val ioExecutor = Executors.newSingleThreadExecutor()
    private val mainHandler = Handler(Looper.getMainLooper())
    private var pendingPick: MethodChannel.Result? = null

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "pick" -> pick(result)
            "copyToCache" -> copyToCache(
                Uri.parse(call.argument<String>("uri")),
                call.argument<String>("name") ?: "file",
                (call.argument<Number>("maxBytes") ?: Long.MAX_VALUE).toLong(),
                result,
            )
            else -> result.notImplemented()
        }
    }

    private fun pick(result: MethodChannel.Result) {
        if (pendingPick != null) {
            result.error("already_active", "Document picker is already active", null)
            return
        }
        pendingPick = result
        // Bản sao của lần gửi trước đã được đọc ra RAM từ lâu — dọn ở đây để
        // cache không phình dần theo số tệp đã gửi.
        ioExecutor.execute { File(activity.cacheDir, CACHE_DIR).deleteRecursively() }
        val intent = Intent(Intent.ACTION_OPEN_DOCUMENT).apply {
            addCategory(Intent.CATEGORY_OPENABLE)
            type = "*/*"
            putExtra(Intent.EXTRA_ALLOW_MULTIPLE, true)
        }
        activity.startActivityForResult(intent, REQUEST_CODE)
    }

    /** Gọi từ `MainActivity.onActivityResult`. Trả true nếu là kết quả của kênh này. */
    fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?): Boolean {
        if (requestCode != REQUEST_CODE) return false
        val result = pendingPick ?: return true
        pendingPick = null
        if (resultCode != Activity.RESULT_OK || data == null) {
            result.success(null)
            return true
        }
        result.success(selectedUris(data).map(::describe))
        return true
    }

    private fun selectedUris(data: Intent): List<Uri> {
        val clip = data.clipData
        if (clip != null) return (0 until clip.itemCount).map { clip.getItemAt(it).uri }
        return listOfNotNull(data.data)
    }

    /** Tên + dung lượng từ provider; `size` null khi provider không biết trước. */
    private fun describe(uri: Uri): Map<String, Any?> {
        var name: String? = null
        var size: Long? = null
        activity.contentResolver.query(uri, null, null, null, null)?.use { cursor ->
            if (cursor.moveToFirst()) {
                val nameIndex = cursor.getColumnIndex(OpenableColumns.DISPLAY_NAME)
                val sizeIndex = cursor.getColumnIndex(OpenableColumns.SIZE)
                if (nameIndex >= 0) name = cursor.getString(nameIndex)
                if (sizeIndex >= 0 && !cursor.isNull(sizeIndex)) size = cursor.getLong(sizeIndex)
            }
        }
        return mapOf("uri" to uri.toString(), "name" to (name ?: "file"), "size" to size)
    }

    /**
     * Sao chép về cache trên luồng nền. Dừng ngay khi vượt [maxBytes] — chặn cả
     * trường hợp provider không báo dung lượng trước.
     */
    private fun copyToCache(uri: Uri, name: String, maxBytes: Long, result: MethodChannel.Result) {
        ioExecutor.execute {
            val target = File(File(activity.cacheDir, CACHE_DIR), "${System.nanoTime()}/$name")
            try {
                target.parentFile?.mkdirs()
                val copied = copyWithLimit(uri, target, maxBytes)
                if (copied) {
                    postToMain { result.success(target.absolutePath) }
                } else {
                    target.delete()
                    postToMain { result.error("too_large", "File exceeds $maxBytes bytes", null) }
                }
            } catch (e: Exception) {
                target.delete()
                postToMain { result.error("copy_failed", e.message, null) }
            }
        }
    }

    private fun copyWithLimit(uri: Uri, target: File, maxBytes: Long): Boolean {
        val input = activity.contentResolver.openInputStream(uri)
            ?: throw IllegalStateException("Cannot open $uri")
        input.use { source ->
            target.outputStream().use { sink ->
                val buffer = ByteArray(COPY_BUFFER_BYTES)
                var total = 0L
                while (true) {
                    val read = source.read(buffer)
                    if (read < 0) return true
                    total += read
                    if (total > maxBytes) return false
                    sink.write(buffer, 0, read)
                }
            }
        }
    }

    private fun postToMain(action: () -> Unit) {
        mainHandler.post(action)
    }

    fun dispose() {
        channel.setMethodCallHandler(null)
        ioExecutor.shutdown()
    }
}
