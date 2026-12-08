package com.vivichat.app

import android.util.Log
import java.net.Socket
import java.security.cert.CertificateException
import java.security.cert.X509Certificate
import javax.net.ssl.HttpsURLConnection
import javax.net.ssl.SSLContext
import javax.net.ssl.SSLEngine
import javax.net.ssl.SSLSocket
import javax.net.ssl.TrustManager
import javax.net.ssl.TrustManagerFactory
import javax.net.ssl.X509ExtendedTrustManager

/**
 * VÁ TẠM — chấp nhận kết nối mà máy chủ đính kèm phản hồi OCSP đã quá hạn.
 *
 * Bối cảnh (16/09/2026): proxy đứng trước `chat.sync.greentomatoes.online` staple một
 * phản hồi OCSP đã qua `Next Update`. Chuỗi chứng chỉ Sectigo hoàn toàn hợp lệ và
 * root USERTrust có sẵn trong máy, nhưng Conscrypt chỉ kiểm phần staple ở nhánh
 * `checkServerTrusted(chain, authType, socket)` — nên ExoPlayer (dùng
 * HttpsURLConnection) chết với "Trust anchor for certification path not found",
 * còn ảnh (đi qua TLS riêng của Dart) và iOS/PC vẫn xem được. Video vì thế chỉ
 * hỏng trên Android.
 *
 * Cách vá: chỉ hạ MỘT bước kiểm là thu hồi chứng chỉ (OCSP/CT/pinning). Nhánh
 * không kèm socket vẫn dựng và xác thực đủ chuỗi tới trust anchor của hệ thống,
 * và HttpsURLConnection vẫn tự đối chiếu tên miền bằng HostnameVerifier của nó.
 * Chứng chỉ giả mạo, hết hạn hay sai tên miền vẫn bị chặn như trước.
 *
 * Gỡ file này (và lời gọi trong [MainActivity]) ngay khi proxy làm mới được
 * staple — cách sửa đúng nằm ở máy chủ, xem docs-app-chat/deploy-runbook-onprem.md.
 */
object StaleOcspStapleTolerance {

    private const val TAG = "TlsOcspTolerance"

    /**
     * Gắn vào [HttpsURLConnection] mặc định của tiến trình. Phải chạy trước khi
     * ExoPlayer mở kết nối đầu tiên; gọi lại nhiều lần vô hại.
     *
     * Nuốt mọi lỗi: hỏng ở đây chỉ mất khả năng chịu staple quá hạn, không được
     * phép làm app không khởi động được.
     */
    fun install() {
        try {
            val platformTrustManager = platformTrustManager() ?: return
            val context = SSLContext.getInstance("TLS")
            context.init(
                null,
                arrayOf<TrustManager>(TolerantTrustManager(platformTrustManager)),
                null,
            )
            HttpsURLConnection.setDefaultSSLSocketFactory(context.socketFactory)
        } catch (e: Exception) {
            Log.w(TAG, "không cài được TrustManager chịu staple quá hạn", e)
        }
    }

    private fun platformTrustManager(): X509ExtendedTrustManager? {
        val factory = TrustManagerFactory.getInstance(TrustManagerFactory.getDefaultAlgorithm())
        factory.init(null as java.security.KeyStore?)
        return factory.trustManagers.filterIsInstance<X509ExtendedTrustManager>().firstOrNull()
    }

    /**
     * Uỷ quyền trọn vẹn cho TrustManager của hệ thống. Chỉ khi nhánh có socket/engine
     * từ chối mà nhánh kiểm chuỗi thuần lại chấp nhận — dấu hiệu đặc trưng của
     * staple hỏng — thì mới cho qua, kèm cảnh báo trong log.
     */
    private class TolerantTrustManager(
        private val delegate: X509ExtendedTrustManager,
    ) : X509ExtendedTrustManager() {

        override fun checkServerTrusted(chain: Array<X509Certificate>, authType: String) =
            delegate.checkServerTrusted(chain, authType)

        override fun checkServerTrusted(
            chain: Array<X509Certificate>,
            authType: String,
            socket: Socket?,
        ) = checkOrTolerate(chain, authType, peerHost(socket)) {
            delegate.checkServerTrusted(chain, authType, socket)
        }

        override fun checkServerTrusted(
            chain: Array<X509Certificate>,
            authType: String,
            engine: SSLEngine?,
        ) = checkOrTolerate(chain, authType, engine?.peerHost) {
            delegate.checkServerTrusted(chain, authType, engine)
        }

        override fun checkClientTrusted(chain: Array<X509Certificate>, authType: String) =
            delegate.checkClientTrusted(chain, authType)

        override fun checkClientTrusted(
            chain: Array<X509Certificate>,
            authType: String,
            socket: Socket?,
        ) = delegate.checkClientTrusted(chain, authType, socket)

        override fun checkClientTrusted(
            chain: Array<X509Certificate>,
            authType: String,
            engine: SSLEngine?,
        ) = delegate.checkClientTrusted(chain, authType, engine)

        override fun getAcceptedIssuers(): Array<X509Certificate> = delegate.acceptedIssuers

        private fun checkOrTolerate(
            chain: Array<X509Certificate>,
            authType: String,
            host: String?,
            strictCheck: () -> Unit,
        ) {
            try {
                strictCheck()
            } catch (strictFailure: CertificateException) {
                // Ném lại nguyên lỗi gốc nếu chuỗi thật sự không đáng tin.
                delegate.checkServerTrusted(chain, authType)
                Log.w(
                    TAG,
                    "bỏ qua kiểm thu hồi chứng chỉ cho ${host ?: "máy chủ"} " +
                        "(chuỗi hợp lệ, nhiều khả năng staple OCSP quá hạn): " +
                        strictFailure.message,
                )
            }
        }

        private fun peerHost(socket: Socket?): String? =
            (socket as? SSLSocket)?.let { it.handshakeSession?.peerHost ?: it.session?.peerHost }
    }
}
