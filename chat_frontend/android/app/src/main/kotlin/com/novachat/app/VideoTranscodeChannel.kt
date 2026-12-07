package com.novachat.app

import android.content.Context
import android.media.MediaMetadataRetriever
import android.net.Uri
import android.os.Handler
import android.os.Looper
import androidx.annotation.OptIn
import androidx.media3.common.Effect
import androidx.media3.common.MediaItem
import androidx.media3.common.MimeTypes
import androidx.media3.common.util.UnstableApi
import androidx.media3.effect.Presentation
import androidx.media3.transformer.Composition
import androidx.media3.transformer.DefaultEncoderFactory
import androidx.media3.transformer.EditedMediaItem
import androidx.media3.transformer.Effects
import androidx.media3.transformer.ExportException
import androidx.media3.transformer.ExportResult
import androidx.media3.transformer.ProgressHolder
import androidx.media3.transformer.Transformer
import androidx.media3.transformer.VideoEncoderSettings
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.io.File

/**
 * Nén video trước khi gửi bằng Media3 Transformer (bộ mã hoá phần cứng).
 *
 * Vì sao tự gọi Media3 thay vì dùng plugin: đo trên Oppo CPH2363 với video
 * 1080p 13,5 giây, plugin `video_compress` (thư viện Transcoder cũ) mất 7–10
 * giây và không cho đặt bitrate; `v_video_compressor` có tham số bitrate nhưng
 * không truyền xuống bộ mã hoá. Gọi thẳng Transformer mất ~5 giây và đặt được
 * bitrate, nên tệp tải lên nhỏ hơn hẳn.
 *
 * Mỗi lúc chỉ nén một video — phía Dart xếp hàng các lần gọi. Không bao giờ log
 * tên hay đường dẫn tệp.
 */
@OptIn(UnstableApi::class)
class VideoTranscodeChannel(
    private val context: Context,
    messenger: BinaryMessenger,
) : MethodChannel.MethodCallHandler {

    private companion object {
        const val CHANNEL = "app.chat/video_transcoder"
        const val PROGRESS_INTERVAL_MS = 200L
    }

    private val channel = MethodChannel(messenger, CHANNEL).also {
        it.setMethodCallHandler(this)
    }
    private val mainHandler = Handler(Looper.getMainLooper())
    private var running: Job? = null

    /** Lần nén đang chạy, giữ lại để trả lời Dart đúng một lần và dọn tệp dở. */
    private class Job(
        val transformer: Transformer,
        val outputPath: String,
        val result: MethodChannel.Result,
    )

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "transcode" -> transcode(call, result)
            "cancel" -> {
                cancelRunning()
                result.success(null)
            }
            else -> result.notImplemented()
        }
    }

    private fun transcode(call: MethodCall, result: MethodChannel.Result) {
        if (running != null) {
            result.error("busy", "Đang nén một video khác", null)
            return
        }
        val inputPath = call.argument<String>("inputPath")!!
        val outputPath = call.argument<String>("outputPath")!!
        val maxShortSide = call.argument<Int>("maxShortSide")!!
        val videoBitrate = call.argument<Int>("videoBitrate")!!

        val transformer = buildTransformer(videoBitrate)
        val item = EditedMediaItem.Builder(MediaItem.fromUri(Uri.fromFile(File(inputPath))))
            .setEffects(Effects(emptyList(), scaleDownEffects(inputPath, maxShortSide)))
            .build()
        running = Job(transformer, outputPath, result)
        transformer.start(item, outputPath)
        reportProgress(transformer)
    }

    private fun buildTransformer(videoBitrate: Int): Transformer {
        val encoderFactory = DefaultEncoderFactory.Builder(context)
            .setRequestedVideoEncoderSettings(
                VideoEncoderSettings.Builder().setBitrate(videoBitrate).build()
            )
            .build()
        return Transformer.Builder(context)
            // H.264 + AAC: phát được trên mọi nền tảng của app (web, Windows không
            // giải mã được H.265).
            .setVideoMimeType(MimeTypes.VIDEO_H264)
            .setAudioMimeType(MimeTypes.AUDIO_AAC)
            .setEncoderFactory(encoderFactory)
            .addListener(object : Transformer.Listener {
                override fun onCompleted(composition: Composition, exportResult: ExportResult) {
                    val job = running ?: return
                    running = null
                    job.result.success(null)
                }

                override fun onError(
                    composition: Composition,
                    exportResult: ExportResult,
                    exportException: ExportException,
                ) {
                    failRunning("transcode_failed", exportException.errorCodeName)
                }
            })
            .build()
    }

    /**
     * Chỉ thu nhỏ, không phóng to: video vốn nhỏ hơn [maxShortSide] giữ nguyên
     * kích thước (phóng to chỉ làm tệp nặng thêm mà không nét hơn).
     */
    private fun scaleDownEffects(inputPath: String, maxShortSide: Int): List<Effect> {
        val sourceShortSide = shortSideOf(inputPath)
        if (sourceShortSide != null && sourceShortSide <= maxShortSide) return emptyList()
        return listOf(Presentation.createForShortSide(maxShortSide))
    }

    private fun shortSideOf(path: String): Int? {
        val retriever = MediaMetadataRetriever()
        return try {
            retriever.setDataSource(path)
            val width = retriever.extractMetadata(MediaMetadataRetriever.METADATA_KEY_VIDEO_WIDTH)
            val height = retriever.extractMetadata(MediaMetadataRetriever.METADATA_KEY_VIDEO_HEIGHT)
            minOf(width!!.toInt(), height!!.toInt())
        } catch (e: Exception) {
            null
        } finally {
            retriever.release()
        }
    }

    /** Transformer chỉ cho hỏi tiến độ trên luồng đã tạo ra nó (luồng chính). */
    private fun reportProgress(transformer: Transformer) {
        val holder = ProgressHolder()
        mainHandler.postDelayed(object : Runnable {
            override fun run() {
                if (running?.transformer !== transformer) return
                if (transformer.getProgress(holder) == Transformer.PROGRESS_STATE_AVAILABLE) {
                    channel.invokeMethod("progress", holder.progress)
                }
                mainHandler.postDelayed(this, PROGRESS_INTERVAL_MS)
            }
        }, PROGRESS_INTERVAL_MS)
    }

    /** `Transformer.cancel()` không gọi listener nào — phải tự trả lời Dart. */
    private fun cancelRunning() {
        running?.transformer?.cancel()
        failRunning("cancelled", "Đã huỷ nén video")
    }

    private fun failRunning(code: String, message: String) {
        val job = running ?: return
        running = null
        File(job.outputPath).delete()
        job.result.error(code, message, null)
    }
}
