package com.vivichat.app

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNotEquals
import org.junit.Assert.assertTrue
import org.junit.Rule
import org.junit.Test
import org.junit.rules.TemporaryFolder
import java.io.File
import java.io.IOException
import java.io.InputStream
import java.io.InterruptedIOException

class SharedDocumentCacheTest {

    @get:Rule
    val temporaryFolder = TemporaryFolder()

    private val rootDir by lazy { File(temporaryFolder.root, "shared_documents") }
    private val cache by lazy { SharedDocumentCache(rootDir) }

    @Test
    fun `Tệp từ app Quản lý tệp cần chép, nguồn khác và chia sẻ chữ thì không`() {
        assertTrue(SharedDocumentCache.needsLocalCopy("com.android.externalstorage.documents"))
        assertFalse(SharedDocumentCache.needsLocalCopy("com.google.android.apps.photos.contentprovider"))
        assertFalse(SharedDocumentCache.needsLocalCopy(null))
    }

    @Test
    fun `Bản sao giữ nguyên tên và nội dung tệp gốc`() {
        val copy = cache.store("hop dong.pdf", "nội dung".byteInputStream())

        assertEquals("hop dong.pdf", copy.name)
        assertEquals("nội dung", copy.readText())
    }

    @Test
    fun `Hai tệp trùng tên không ghi đè lên nhau`() {
        val first = cache.store("anh.jpg", "ảnh một".byteInputStream())
        val second = cache.store("anh.jpg", "ảnh hai".byteInputStream())

        assertNotEquals(first.path, second.path)
        assertEquals("ảnh một", first.readText())
        assertEquals("ảnh hai", second.readText())
    }

    @Test
    fun `Tên chứa đường dẫn lùi cấp vẫn nằm trong thư mục cache`() {
        listOf("../../shared_prefs/x.xml", "..", null).forEach { unsafeName ->
            val copy = cache.store(unsafeName, "x".byteInputStream())

            assertTrue(
                "$unsafeName phải nằm trong cache",
                copy.canonicalPath.startsWith(rootDir.canonicalPath + File.separator),
            )
        }
    }

    @Test
    fun `Đọc nguồn lỗi giữa chừng thì không để lại tệp dở`() {
        val brokenSource = object : InputStream() {
            override fun read(): Int = throw IOException("mất kết nối")
        }

        val failure = runCatching { cache.store("video.mp4", brokenSource) }

        assertTrue(failure.exceptionOrNull() is IOException)
        assertTrue(rootDir.listFiles().orEmpty().isEmpty())
    }

    @Test
    fun `Người dùng rời đi giữa chừng thì ngừng chép và không để lại tệp dở`() {
        var chunksRead = 0
        val hugeFile = object : InputStream() {
            override fun read(): Int = 0

            override fun read(buffer: ByteArray, offset: Int, length: Int): Int {
                chunksRead++
                Thread.currentThread().interrupt()
                return if (chunksRead < 100) length else -1
            }
        }

        val failure = runCatching { cache.store("video.mp4", hugeFile) }
        Thread.interrupted() // Trả luồng chạy test về trạng thái bình thường.

        assertTrue(failure.exceptionOrNull() is InterruptedIOException)
        assertEquals(1, chunksRead)
        assertTrue(rootDir.listFiles().orEmpty().isEmpty())
    }

    @Test
    fun `Dọn bản sao quá một ngày, giữ bản của lần chia sẻ gần đây`() {
        val now = System.currentTimeMillis()
        val expired = cache.store("cu.jpg", "cũ".byteInputStream())
        val recent = cache.store("moi.jpg", "mới".byteInputStream())
        val twoDaysMillis = 2L * 24 * 60 * 60 * 1000
        expired.parentFile!!.setLastModified(now - twoDaysMillis)

        cache.deleteExpired(now)

        assertFalse(expired.exists())
        assertTrue(recent.exists())
    }
}
