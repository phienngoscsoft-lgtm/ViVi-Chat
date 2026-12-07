package com.example.chat.avatar;

import com.example.chat.config.AppProperties;
import jakarta.annotation.PostConstruct;
import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import org.springframework.stereotype.Component;
import software.amazon.awssdk.auth.credentials.AwsBasicCredentials;
import software.amazon.awssdk.auth.credentials.StaticCredentialsProvider;
import software.amazon.awssdk.core.sync.RequestBody;
import software.amazon.awssdk.regions.Region;
import software.amazon.awssdk.services.s3.S3Client;
import software.amazon.awssdk.services.s3.S3Configuration;
import software.amazon.awssdk.services.s3.model.BucketAlreadyOwnedByYouException;
import software.amazon.awssdk.services.s3.model.CreateBucketRequest;
import software.amazon.awssdk.services.s3.model.DeleteObjectRequest;
import software.amazon.awssdk.services.s3.model.HeadBucketRequest;
import software.amazon.awssdk.services.s3.model.NoSuchBucketException;
import software.amazon.awssdk.services.s3.model.NoSuchKeyException;
import software.amazon.awssdk.services.s3.model.PutBucketPolicyRequest;
import software.amazon.awssdk.services.s3.model.PutObjectRequest;
import software.amazon.awssdk.services.s3.model.S3Exception;

import java.net.URI;

/**
 * Feature 015 — Impl {@link AvatarStorage} dùng MinIO (S3-compatible) qua AWS
 * SDK v2. Bucket riêng (config {@code app.avatar.bucket}) tách khỏi bucket
 * attachments (Feature 008). Credentials/endpoint reuse từ {@link AppProperties.Storage}.
 *
 * <p>Mọi PutObject set {@code Cache-Control: public, max-age=31536000, immutable}
 * — vì mỗi version avatar có path riêng (URL khác mỗi lần đổi), client có thể
 * cache forever an toàn (FR-018).
 */
@Component
public class MinioAvatarStorage implements AvatarStorage {

    private static final Logger log = LoggerFactory.getLogger(MinioAvatarStorage.class);
    private static final String IMMUTABLE_CACHE = "public, max-age=31536000, immutable";

    private final S3Client s3;
    private final String bucket;

    public MinioAvatarStorage(AppProperties props, AvatarProperties avatarProps) {
        var storage = props.storage();
        this.bucket = avatarProps.bucket();
        this.s3 = S3Client.builder()
                .endpointOverride(URI.create(storage.endpoint()))
                .region(Region.of(storage.region()))
                .credentialsProvider(StaticCredentialsProvider.create(
                        AwsBasicCredentials.create(storage.accessKey(), storage.secretKey())))
                // MinIO yêu cầu path-style.
                .serviceConfiguration(S3Configuration.builder()
                        .pathStyleAccessEnabled(true)
                        .build())
                .build();
    }

    /**
     * Self-heal — đảm bảo bucket tồn tại + có anonymous-read policy khi backend
     * khởi động. Tránh lỗi "The specified bucket does not exist" hoặc 403 từ
     * MinIO khi client tải avatar. Bao phủ trường hợp clone repo mới chưa
     * chạy minio-init, hoặc bucket bị xoá tay.
     */
    @PostConstruct
    void ensureBucket() {
        try {
            if (bucketExists()) {
                return;
            }
            createBucketWithPublicRead();
        } catch (Exception e) {
            // Best-effort: self-heal là tiện ích khởi động, không phải điều kiện
            // để app chạy. MinIO tạm lỗi hoặc sai credential (vd `make backend`
            // không nạp .env) chỉ log cảnh báo — thao tác avatar sẽ tự ném lỗi
            // runtime nếu storage thực sự hỏng, thay vì kéo sập cả context.
            log.warn("Bỏ qua self-heal avatar bucket '{}' — MinIO không sẵn sàng "
                    + "hoặc sai credential (chạy `make backend-local` để nạp .env?): {}",
                    bucket, e.getMessage());
        }
    }

    /**
     * {@code HeadBucket} không có response body nên SDK không phải lúc nào cũng
     * dịch được 404 thành {@link NoSuchBucketException} — bắt thêm {@link S3Exception}
     * status 404. Lỗi khác (403 sai credential, 5xx) ném lại cho caller xử lý.
     */
    private boolean bucketExists() {
        try {
            s3.headBucket(HeadBucketRequest.builder().bucket(bucket).build());
            return true;
        } catch (NoSuchBucketException e) {
            return false;
        } catch (S3Exception e) {
            if (e.statusCode() == 404) {
                return false;
            }
            throw e;
        }
    }

    private void createBucketWithPublicRead() {
        try {
            s3.createBucket(CreateBucketRequest.builder().bucket(bucket).build());
            log.info("Tạo avatar bucket '{}' (lần đầu)", bucket);
        } catch (BucketAlreadyOwnedByYouException ok) {
            // Race với init script — bucket đã có, coi như thành công.
            return;
        }
        applyPublicReadPolicy();
    }

    /** MinIO anonymous policy "download" tương đương với policy S3 dưới đây. */
    private void applyPublicReadPolicy() {
        String policy = """
                {
                  "Version": "2012-10-17",
                  "Statement": [
                    {
                      "Effect": "Allow",
                      "Principal": "*",
                      "Action": ["s3:GetObject"],
                      "Resource": ["arn:aws:s3:::%s/*"]
                    }
                  ]
                }
                """.formatted(bucket);
        try {
            s3.putBucketPolicy(PutBucketPolicyRequest.builder()
                    .bucket(bucket)
                    .policy(policy)
                    .build());
            log.info("Set public-read policy cho bucket '{}'", bucket);
        } catch (Exception e) {
            log.warn("Không set được public-read policy cho bucket '{}': {}",
                    bucket, e.getMessage());
        }
    }

    @Override
    public void put(String objectKey, byte[] bytes, String contentType) {
        s3.putObject(
                PutObjectRequest.builder()
                        .bucket(bucket)
                        .key(objectKey)
                        .contentType(contentType)
                        .contentLength((long) bytes.length)
                        .cacheControl(IMMUTABLE_CACHE)
                        .build(),
                RequestBody.fromBytes(bytes));
    }

    @Override
    public void delete(String objectKey) {
        try {
            s3.deleteObject(DeleteObjectRequest.builder()
                    .bucket(bucket)
                    .key(objectKey)
                    .build());
        } catch (NoSuchKeyException e) {
            // Idempotent — key đã bị xoá bởi đợt GC trước hoặc chưa từng tồn tại.
            log.debug("delete idempotent (key đã không còn): {}", objectKey);
        }
    }
}
