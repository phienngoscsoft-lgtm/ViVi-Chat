package com.example.chat.chat.attachment;

import com.example.chat.config.AppProperties;
import org.springframework.stereotype.Component;
import software.amazon.awssdk.awscore.AwsRequestOverrideConfiguration;
import software.amazon.awssdk.auth.credentials.AwsBasicCredentials;
import software.amazon.awssdk.auth.credentials.StaticCredentialsProvider;
import software.amazon.awssdk.core.sync.RequestBody;
import software.amazon.awssdk.regions.Region;
import software.amazon.awssdk.services.s3.S3Client;
import software.amazon.awssdk.services.s3.S3Configuration;
import software.amazon.awssdk.services.s3.model.PutObjectRequest;
import software.amazon.awssdk.services.s3.presigner.S3Presigner;
import software.amazon.awssdk.services.s3.presigner.model.GetObjectPresignRequest;
import software.amazon.awssdk.services.s3.presigner.model.PutObjectPresignRequest;
import software.amazon.awssdk.services.s3.presigner.model.PresignedPutObjectRequest;
import software.amazon.awssdk.services.s3.model.DeleteObjectRequest;
import software.amazon.awssdk.services.s3.model.GetObjectRequest;
import software.amazon.awssdk.services.s3.model.HeadObjectRequest;
import software.amazon.awssdk.services.s3.model.HeadObjectResponse;
import software.amazon.awssdk.services.s3.model.NoSuchKeyException;
import org.slf4j.Logger;
import org.slf4j.LoggerFactory;

import java.net.URI;
import java.time.Duration;

/**
 * Implementation [StorageClient] dùng AWS SDK S3 client trỏ tới MinIO. MinIO
 * tương thích S3 API nên cùng SDK; chỉ cần `endpointOverride` + path-style.
 */
@Component
public class MinioStorageClient implements StorageClient {

    private static final Logger log = LoggerFactory.getLogger(MinioStorageClient.class);

    private final S3Client s3;
    private final S3Presigner s3Presigner;
    private final AppProperties.Storage cfg;

    public MinioStorageClient(AppProperties props) {
        this.cfg = props.storage();
        this.s3 = S3Client.builder()
                .endpointOverride(URI.create(cfg.endpoint()))
                .region(Region.of(cfg.region()))
                .credentialsProvider(StaticCredentialsProvider.create(
                        AwsBasicCredentials.create(cfg.accessKey(), cfg.secretKey())))
                // MinIO yêu cầu path-style (bucket nằm trong path) thay vì
                // virtual-host style của AWS S3 production.
                .serviceConfiguration(S3Configuration.builder()
                        .pathStyleAccessEnabled(true)
                        .build())
                .build();
        String presignEndpoint = cfg.endpoint();
        if (cfg.publicBaseUrl() != null && !cfg.publicBaseUrl().contains("localhost") && !cfg.publicBaseUrl().contains("127.0.0.1")) {
            try {
                URI uri = URI.create(cfg.publicBaseUrl());
                presignEndpoint = uri.getScheme() + "://" + uri.getHost();
                if (uri.getPort() != -1) {
                    presignEndpoint += ":" + uri.getPort();
                }
                log.info("Derived S3 presign endpoint from publicBaseUrl: {} -> {}", cfg.publicBaseUrl(), presignEndpoint);
            } catch (Exception e) {
                log.warn("Không thể parse publicBaseUrl để làm presign endpoint: {}", cfg.publicBaseUrl(), e);
            }
        }

        this.s3Presigner = S3Presigner.builder()
                .endpointOverride(URI.create(presignEndpoint))
                .region(Region.of(cfg.region()))
                .credentialsProvider(StaticCredentialsProvider.create(
                        AwsBasicCredentials.create(cfg.accessKey(), cfg.secretKey())))
                .serviceConfiguration(S3Configuration.builder()
                        .pathStyleAccessEnabled(true)
                        .build())
                .build();
    }

    @Override
    public String upload(String objectKey, byte[] bytes, String contentType) {
        s3.putObject(
                PutObjectRequest.builder()
                        .bucket(cfg.bucket())
                        .key(objectKey)
                        .contentType(contentType)
                        .contentLength((long) bytes.length)
                        .build(),
                RequestBody.fromBytes(bytes));
        return cfg.publicBaseUrl() + "/" + objectKey;
    }

    @Override
    public void upload(String objectKey, java.io.InputStream content, long size, String contentType) {
        s3.putObject(
                PutObjectRequest.builder()
                        .bucket(cfg.bucket())
                        .key(objectKey)
                        .contentType(contentType)
                        .contentLength(size)
                        .build(),
                RequestBody.fromInputStream(content, size));
    }

    @Override
    public String generatePresignedUrl(String objectKey, String contentType) {
        PutObjectRequest putObjectRequest = PutObjectRequest.builder()
                .bucket(cfg.bucket())
                .key(objectKey)
                .contentType(contentType)
                .build();

        PutObjectPresignRequest presignRequest = PutObjectPresignRequest.builder()
                .signatureDuration(Duration.ofMinutes(15))
                .putObjectRequest(putObjectRequest)
                .build();

        PresignedPutObjectRequest presignedRequest = s3Presigner.presignPutObject(presignRequest);
        return presignedRequest.url().toString();
    }

    @Override
    public java.io.InputStream open(String objectKey) {
        return s3.getObject(GetObjectRequest.builder()
                .bucket(cfg.bucket())
                .key(objectKey)
                .build());
    }

    /**
     * Object đã không còn thì coi như xoá xong (idempotent). Lỗi khác — storage mất kết
     * nối, quá trần thời gian — ném ra để bên gọi giữ nguyên trạng thái và thử lại sau.
     * Trước đây mọi lỗi bị nuốt: bên gọi tưởng đã xoá, đánh dấu DELETED, và object nằm
     * lại vĩnh viễn không ai dọn (rà soát DB 2026-09-26).
     */
    @Override
    public void delete(String objectKey) {
        try {
            s3.deleteObject(DeleteObjectRequest.builder()
                    .bucket(cfg.bucket())
                    .key(objectKey)
                    // Nhiều lối xoá chạy trong transaction (xoá mục kho, job dọn tệp).
                    .overrideConfiguration(smallRequestTimeout())
                    .build());
            log.info("Đã xóa object khỏi storage: bucket={}, key={}", cfg.bucket(), objectKey);
        } catch (NoSuchKeyException e) {
            log.debug("delete idempotent (key không tồn tại): bucket={}, key={}", cfg.bucket(), objectKey);
        }
    }

    @Override
    public String presignGet(String objectKey, Duration ttl) {
        GetObjectRequest getRequest = GetObjectRequest.builder()
                .bucket(cfg.bucket())
                .key(objectKey)
                // Chấp nhận mọi định dạng upload (kể cả HTML/SVG) nên ép trình
                // duyệt tải về thay vì render trên domain MinIO — chống stored-XSS.
                // <img>/<video> trong app không bị ảnh hưởng bởi header này.
                .responseContentDisposition("attachment")
                .build();
        GetObjectPresignRequest presignRequest = GetObjectPresignRequest.builder()
                .signatureDuration(ttl)
                .getObjectRequest(getRequest)
                .build();
        return s3Presigner.presignGetObject(presignRequest).url().toString();
    }

    @Override
    public java.util.OptionalLong headObjectSize(String objectKey) {
        try {
            HeadObjectResponse head = s3.headObject(HeadObjectRequest.builder()
                    .bucket(cfg.bucket())
                    .key(objectKey)
                    .overrideConfiguration(smallRequestTimeout())
                    .build());
            return java.util.OptionalLong.of(head.contentLength());
        } catch (NoSuchKeyException e) {
            return java.util.OptionalLong.empty();
        }
    }

    @Override
    public byte[] readFirstBytes(String objectKey, int maxBytes) {
        try {
            return s3.getObjectAsBytes(GetObjectRequest.builder()
                    .bucket(cfg.bucket())
                    .key(objectKey)
                    // Range GET — chỉ tải phần đầu, đủ cho Tika detect magic-byte,
                    // tránh kéo cả file lớn về backend.
                    .range("bytes=0-" + (maxBytes - 1))
                    .overrideConfiguration(smallRequestTimeout())
                    .build()).asByteArray();
        } catch (NoSuchKeyException e) {
            return null;
        }
    }

    /**
     * Trần TỔNG (kể cả các lần thử lại) cho lệnh nhỏ tới storage: HEAD, đọc phần đầu,
     * xoá. Chúng chạy trong transaction giữ connection DB; upload tệp lớn qua server thì
     * không được cắt bởi trần này.
     */
    private AwsRequestOverrideConfiguration smallRequestTimeout() {
        return AwsRequestOverrideConfiguration.builder()
                .apiCallTimeout(Duration.ofSeconds(cfg.probeTimeoutSeconds()))
                .build();
    }
}
