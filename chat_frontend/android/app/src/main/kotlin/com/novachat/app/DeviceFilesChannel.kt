package com.novachat.app

import android.content.ContentResolver
import android.content.ContentUris
import android.content.Context
import android.database.Cursor
import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.graphics.Color
import android.graphics.pdf.PdfRenderer
import android.media.ThumbnailUtils
import android.net.Uri
import android.os.Build
import android.os.Bundle
import android.os.Handler
import android.os.Looper
import android.provider.MediaStore
import android.util.Size
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.security.MessageDigest
import java.util.concurrent.Executors

/**
 * Feature 034 — Liệt kê tệp trong bộ nhớ dùng chung và tạo ảnh thu nhỏ cho màn
 * chọn tệp trong app. Contract: specs/034-android-file-picker-sheet/contracts/device-files-channel.md
 *
 * Vì sao đọc MediaStore thay vì duyệt cây thư mục: MediaStore là chỉ mục sẵn có,
 * sắp theo ngày và phân trang ngay trong SQLite — lô đầu về trong vài chục ms kể
 * cả khi máy có hàng chục nghìn tệp; duyệt `File` phải quét hết cây mới sắp được.
 * Tài liệu không phải media (PDF, Word…) chỉ xuất hiện khi app có quyền
 * "Truy cập tất cả tệp" — Dart kiểm quyền trước khi gọi.
 *
 * Không bao giờ log tên hay đường dẫn tệp (FR-026).
 */
class DeviceFilesChannel(
    private val context: Context,
    messenger: BinaryMessenger,
) : MethodChannel.MethodCallHandler {

    private companion object {
        const val CHANNEL = "app.chat/device_files"
        const val MAX_PAGE_SIZE = 1000
        const val THUMBNAIL_DIR = "device_file_thumbs"
        const val THUMBNAIL_JPEG_QUALITY = 80
        const val THUMBNAIL_WORKERS = 3
        // Cột `format` (mã MTP) có trong bảng Files nhưng SDK không công khai hằng
        // số; 0x3001 = MTP_FORMAT_ASSOCIATION, tức bản ghi thư mục.
        const val FORMAT_COLUMN = "format"
        const val FORMAT_DIRECTORY = 0x3001

        val PROJECTION = arrayOf(
            MediaStore.Files.FileColumns._ID,
            MediaStore.Files.FileColumns.DISPLAY_NAME,
            MediaStore.Files.FileColumns.MIME_TYPE,
            MediaStore.Files.FileColumns.SIZE,
            MediaStore.Files.FileColumns.DATE_MODIFIED,
            MediaStore.Files.FileColumns.DATA,
        )
        val SELECTION =
            "${MediaStore.Files.FileColumns.SIZE} > 0 AND $FORMAT_COLUMN != $FORMAT_DIRECTORY"
        val SORT_ORDER =
            "${MediaStore.Files.FileColumns.DATE_MODIFIED} DESC, ${MediaStore.Files.FileColumns._ID} DESC"
    }

    private val channel = MethodChannel(messenger, CHANNEL).also {
        it.setMethodCallHandler(this)
    }
    private val queryExecutor = Executors.newSingleThreadExecutor()
    private val thumbnailExecutor = Executors.newFixedThreadPool(THUMBNAIL_WORKERS)
    private val mainHandler = Handler(Looper.getMainLooper())

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "queryFiles" -> queryFiles(
                offset = call.argument<Number>("offset")?.toInt() ?: 0,
                limit = (call.argument<Number>("limit")?.toInt() ?: MAX_PAGE_SIZE)
                    .coerceIn(1, MAX_PAGE_SIZE),
                result = result,
            )
            "thumbnail" -> thumbnail(
                uri = Uri.parse(call.argument<String>("uri")),
                mime = call.argument<String>("mime"),
                modifiedMs = call.argument<Number>("modifiedMs")?.toLong() ?: 0L,
                sizePx = call.argument<Number>("sizePx")?.toInt() ?: 256,
                result = result,
            )
            // Dart cần biết phiên bản để chọn quyền: "Truy cập tất cả tệp" (11+) hay
            // quyền đọc bộ nhớ (≤ 10) — permission_handler không báo phân biệt được.
            "sdkInt" -> result.success(Build.VERSION.SDK_INT)
            else -> result.notImplemented()
        }
    }

    // ---------------------------------------------------------------------------
    // Danh sách tệp
    // ---------------------------------------------------------------------------

    private fun queryFiles(offset: Int, limit: Int, result: MethodChannel.Result) {
        queryExecutor.execute {
            try {
                val page = openFilesCursor(offset, limit)?.use(::readPage) ?: emptyPage()
                postToMain { result.success(page) }
            } catch (e: Exception) {
                postToMain { result.error("query_failed", e.javaClass.simpleName, null) }
            }
        }
    }

    private fun filesCollection(): Uri =
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
            MediaStore.Files.getContentUri(MediaStore.VOLUME_EXTERNAL)
        } else {
            MediaStore.Files.getContentUri("external")
        }

    private fun openFilesCursor(offset: Int, limit: Int): Cursor? {
        val resolver = context.contentResolver
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            val args = Bundle().apply {
                putString(ContentResolver.QUERY_ARG_SQL_SELECTION, SELECTION)
                putString(ContentResolver.QUERY_ARG_SQL_SORT_ORDER, SORT_ORDER)
                putInt(ContentResolver.QUERY_ARG_LIMIT, limit)
                putInt(ContentResolver.QUERY_ARG_OFFSET, offset)
            }
            return resolver.query(filesCollection(), PROJECTION, args, null)
        }
        return resolver.query(
            filesCollection(), PROJECTION, SELECTION, null, "$SORT_ORDER LIMIT $limit OFFSET $offset",
        )
    }

    private fun emptyPage(): Map<String, Any> = mapOf("files" to emptyList<Any>(), "scanned" to 0)

    private fun readPage(cursor: Cursor): Map<String, Any> {
        val idIndex = cursor.getColumnIndexOrThrow(MediaStore.Files.FileColumns._ID)
        val nameIndex = cursor.getColumnIndexOrThrow(MediaStore.Files.FileColumns.DISPLAY_NAME)
        val mimeIndex = cursor.getColumnIndexOrThrow(MediaStore.Files.FileColumns.MIME_TYPE)
        val sizeIndex = cursor.getColumnIndexOrThrow(MediaStore.Files.FileColumns.SIZE)
        val modifiedIndex = cursor.getColumnIndexOrThrow(MediaStore.Files.FileColumns.DATE_MODIFIED)
        val dataIndex = cursor.getColumnIndexOrThrow(MediaStore.Files.FileColumns.DATA)
        val files = ArrayList<Map<String, Any?>>(cursor.count)
        val collection = filesCollection()
        while (cursor.moveToNext()) {
            val path = cursor.getString(dataIndex)
            val name = cursor.getString(nameIndex) ?: path?.substringAfterLast('/')
            if (name.isNullOrEmpty() || isHiddenOrPrivate(path, name)) continue
            files.add(
                mapOf(
                    "uri" to ContentUris.withAppendedId(collection, cursor.getLong(idIndex)).toString(),
                    "name" to name,
                    "mime" to cursor.getString(mimeIndex),
                    "size" to cursor.getLong(sizeIndex),
                    "modifiedMs" to cursor.getLong(modifiedIndex) * 1000L,
                ),
            )
        }
        // `scanned` là số bản ghi đã đọc TRƯỚC khi lọc — Dart dùng để tính offset
        // trang sau; một trang toàn tệp ẩn trả `files` rỗng nhưng chưa phải hết.
        return mapOf("files" to files, "scanned" to cursor.count)
    }

    /** Bỏ tệp/thư mục ẩn và dữ liệu riêng của app khác (FR-010). */
    private fun isHiddenOrPrivate(path: String?, name: String): Boolean {
        if (name.startsWith('.')) return true
        if (path == null) return false
        return path.contains("/.") ||
            path.contains("/Android/data/") ||
            path.contains("/Android/obb/")
    }

    // ---------------------------------------------------------------------------
    // Ảnh thu nhỏ
    // ---------------------------------------------------------------------------

    private fun thumbnail(
        uri: Uri,
        mime: String?,
        modifiedMs: Long,
        sizePx: Int,
        result: MethodChannel.Result,
    ) {
        thumbnailExecutor.execute {
            val path = try {
                cachedOrCreateThumbnail(uri, mime, modifiedMs, sizePx)
            } catch (e: Exception) {
                null
            } catch (e: OutOfMemoryError) {
                null
            }
            postToMain { result.success(path) }
        }
    }

    private fun cachedOrCreateThumbnail(uri: Uri, mime: String?, modifiedMs: Long, sizePx: Int): String? {
        val target = File(File(context.cacheDir, THUMBNAIL_DIR), "${cacheKey(uri, modifiedMs, sizePx)}.jpg")
        if (target.exists()) return target.absolutePath
        val bitmap = when {
            mime == null -> null
            mime.startsWith("image/") -> imageThumbnail(uri, sizePx)
            mime.startsWith("video/") -> videoThumbnail(uri, sizePx)
            mime == "application/pdf" -> pdfThumbnail(uri, sizePx)
            else -> null
        } ?: return null
        target.parentFile?.mkdirs()
        val partial = File(target.path + ".partial")
        partial.outputStream().use { bitmap.compress(Bitmap.CompressFormat.JPEG, THUMBNAIL_JPEG_QUALITY, it) }
        bitmap.recycle()
        partial.renameTo(target)
        return target.absolutePath
    }

    private fun cacheKey(uri: Uri, modifiedMs: Long, sizePx: Int): String {
        val digest = MessageDigest.getInstance("SHA-1").digest("$uri|$modifiedMs|$sizePx".toByteArray())
        return digest.joinToString("") { "%02x".format(it) }
    }

    private fun imageThumbnail(uri: Uri, sizePx: Int): Bitmap? {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
            return context.contentResolver.loadThumbnail(uri, Size(sizePx, sizePx), null)
        }
        val bounds = BitmapFactory.Options().apply { inJustDecodeBounds = true }
        context.contentResolver.openInputStream(uri)?.use { BitmapFactory.decodeStream(it, null, bounds) }
        val options = BitmapFactory.Options().apply {
            inSampleSize = sampleSizeFor(bounds.outWidth, bounds.outHeight, sizePx)
        }
        return context.contentResolver.openInputStream(uri)?.use { BitmapFactory.decodeStream(it, null, options) }
    }

    private fun sampleSizeFor(width: Int, height: Int, sizePx: Int): Int {
        var sample = 1
        while (width / (sample * 2) >= sizePx && height / (sample * 2) >= sizePx) sample *= 2
        return sample
    }

    @Suppress("DEPRECATION")
    private fun videoThumbnail(uri: Uri, sizePx: Int): Bitmap? {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
            return context.contentResolver.loadThumbnail(uri, Size(sizePx, sizePx), null)
        }
        val path = dataPathOf(uri) ?: return null
        return ThumbnailUtils.createVideoThumbnail(path, MediaStore.Images.Thumbnails.MINI_KIND)
    }

    private fun pdfThumbnail(uri: Uri, sizePx: Int): Bitmap? {
        val descriptor = context.contentResolver.openFileDescriptor(uri, "r") ?: return null
        descriptor.use { fd ->
            PdfRenderer(fd).use { renderer ->
                if (renderer.pageCount == 0) return null
                renderer.openPage(0).use { page ->
                    val scale = sizePx.toFloat() / maxOf(page.width, page.height)
                    val bitmap = Bitmap.createBitmap(
                        maxOf(1, (page.width * scale).toInt()),
                        maxOf(1, (page.height * scale).toInt()),
                        Bitmap.Config.ARGB_8888,
                    )
                    // PdfRenderer vẽ trên nền trong suốt — JPEG sẽ thành đen nếu không tô trắng.
                    bitmap.eraseColor(Color.WHITE)
                    page.render(bitmap, null, null, PdfRenderer.Page.RENDER_MODE_FOR_DISPLAY)
                    return bitmap
                }
            }
        }
    }

    private fun dataPathOf(uri: Uri): String? =
        context.contentResolver.query(uri, arrayOf(MediaStore.Files.FileColumns.DATA), null, null, null)
            ?.use { cursor -> if (cursor.moveToFirst()) cursor.getString(0) else null }

    private fun postToMain(action: () -> Unit) {
        mainHandler.post(action)
    }

    fun dispose() {
        channel.setMethodCallHandler(null)
        queryExecutor.shutdown()
        thumbnailExecutor.shutdown()
    }
}
