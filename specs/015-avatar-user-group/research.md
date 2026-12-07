# Research — Avatar cho User & Group

**Feature**: 015-avatar-user-group · **Date**: 2026-05-22

Tài liệu này resolve các quyết định kỹ thuật của plan. Sau Phase 0, không còn `NEEDS CLARIFICATION` về stack/library.

## R1. Thư viện resize/crop ảnh trên JVM

- **Decision**: Dùng **net.coobird:thumbnailator** (1.0.x).
- **Rationale**:
  - Single-jar (~150 KB), không phụ thuộc native code → deploy đơn giản trong container JVM.
  - API fluent (`Thumbnails.of(in).size(w,h).crop(Positions.CENTER).outputFormat("jpg").toOutputStream(out)`).
  - Hỗ trợ JPEG, PNG, BMP, GIF, WebP (qua TwelveMonkeys plugin nếu cần) — ta cần JPEG/PNG/WebP.
  - License Apache-2.0.
- **Alternatives considered**:
  - `Imgscalr`: API tối giản nhưng không có crop API trực tiếp; phải tự cắt + scale → code rườm.
  - `javax.imageio` thuần: cần tự viết crop + scale + format conversion; dễ sai (nhất là EXIF orientation).
  - `ImageMagick` (qua jmagick / cwd shell): native dependency, không phù hợp môi trường container Java thuần.

Phụ thuộc bổ sung cho WebP: `com.twelvemonkeys.imageio:imageio-webp:3.10.x` (Apache-2.0) — đảm bảo `ImageIO` đọc/ghi WebP.

## R2. S3 client cho MinIO

- **Decision**: Dùng **AWS SDK v2** (`software.amazon.awssdk:s3` 2.25.x).
- **Rationale**:
  - MinIO 100% tương thích S3 API → SDK chính thức của AWS hoạt động không sửa đổi.
  - SDK v2 hỗ trợ async, builder modern, jar nhỏ hơn v1.
  - Phổ biến, tài liệu nhiều, ít rủi ro maintenance.
- **Alternatives**:
  - MinIO SDK chính thức (`io.minio:minio`): API riêng (Method `putObject`), nhưng ta sẽ bị khoá vào MinIO. Khi chuyển sang AWS S3 thật phải đổi code.
  - `org.springframework.cloud:spring-cloud-aws-s3`: gọn nếu đã dùng spring-cloud, nhưng repo này chưa dùng — đem cả starter chỉ để 1 client là over-pull.

Cấu hình endpoint MinIO: `endpoint = http://localhost:9000` (dev), `pathStyleAccess = true`, region dummy `us-east-1`. Credentials qua env (`MINIO_ROOT_USER`/`MINIO_ROOT_PASSWORD` → application.yml).

## R3. Bucket policy public-read

- **Decision**: Bucket `avatars` đặt policy **anonymous read** (`s3:GetObject` cho `arn:aws:s3:::avatars/*`).
- **Rationale**:
  - Phù hợp clarification: URL public, không cần auth, browser cache tốt.
  - Key path random ≥ 128 bit (UUID v4 → 122 bit entropy) — không thể enumerate đoán mò.
  - Trên MinIO set bằng `mc anonymous set download` hoặc API `setBucketPolicy`. Trong dev, init thủ công bằng script.
  - Trên prod đặt qua infra-as-code; KHÔNG dùng signed URL cho mọi request (cost cao, hỏng browser cache).
- **Alternatives**:
  - **Presigned URL ngắn hạn**: chính xác hơn về security nhưng phá vỡ cache (URL khác mỗi request) → hỏng performance avatar trong chat list. Loại.
  - **Authenticated proxy qua backend**: backend trả ảnh, kiểm quyền. Tăng tải backend cho tải static, không cần thiết khi đã chấp nhận public-read. Loại.

Path naming: `avatars/{user|room}/{baseKeyUUID}/{size}.{ext}`. Khi user đổi avatar, `baseKeyUUID` mới → URL mới hoàn toàn → cache busting đạt được.

`Cache-Control` đặt khi upload: `public, max-age=31536000, immutable`.

## R4. Phát sự kiện realtime qua Centrifugo

- **Decision**: Reuse cơ chế publish hiện hành của repo (xem `centrifugo/CentrifugoService.java` — đã có cho DM/Room ở feature 002/014).
  - **Avatar user**: publish vào kênh user của *từng* user nhận. Quy tắc nhận:
    - Chính user A (multi-device).
    - Đối phương trong các DM còn active với A.
    - Các thành viên hiện tại của mọi nhóm có A.
  - **Avatar nhóm G**: publish vào kênh `room#G` (đã có) → tất cả thành viên đang subscribe nhận được.
- **Rationale**:
  - Không thêm namespace mới → tiết kiệm phức tạp.
  - Tận dụng quyền subscribe đã có (đã thiết lập JWT-channel cho user/room).
- **Alternatives**:
  - Thêm namespace `avatar#user_<id>` riêng: tách "sạch" nhưng client phải subscribe thêm kênh khi vào chat list / vào DM / vào room → tăng số subscription, không thấy lợi.

Event shape:
```json
{ "type": "avatar_updated", "subject": "user", "id": "<uuid>", "avatar": { ... } | null }
```
Khi user A đổi avatar và A đang ở trong N nhóm + M DM, backend tính tập đích (deduplicate user id), publish song song. Số đích cao nhất ≈ users-bạn-bè, vẫn nằm trong khả năng của Centrifugo.

## R5. File picker trên Flutter Web

- **Decision**: Dùng **`file_picker`** package (`pub.dev/packages/file_picker`) — `withData: true` để lấy `bytes` trực tiếp.
- **Rationale**:
  - API hợp nhất web/desktop/mobile — sau này thêm mobile không phải refactor.
  - Hỗ trợ filter MIME, `withData` trả `Uint8List` sẵn sàng `MultipartFile.fromBytes`.
  - Maintained, popular (>3M downloads).
- **Alternatives**:
  - Raw `<input type=file>` qua `dart:html`: chỉ chạy được trên web, tới mobile phải viết lại.
  - `image_picker`: tốt cho mobile/native, nhưng web hỗ trợ kém (gallery vs file picker khó nhất quán).

Validate trên client TRƯỚC khi gửi:
- Size ≤ 5 MB (đọc `result.files.single.size`).
- MIME ∈ {`image/jpeg`, `image/png`, `image/webp`} (kiểm extension + `result.files.single.extension`).
- Server vẫn validate lại (defense in depth) bằng magic-bytes check trên 16 byte đầu.

## R6. Map size → vị trí UI (chuẩn nhất quán)

| Vị trí UI | Kích thước hiển thị (logical px) | URL size dùng |
|---|---|---|
| Bubble tin nhắn (avatar bên trái) | 28 px | 64 (xN cho DPR=2) |
| Avatar trong chat list (item) | 48 px | 128 |
| Avatar trong member list | 40 px | 128 |
| Contact card thumbnail | 56 px | 128 |
| Header DM / Header nhóm | 36 px (DPR 2 → 72 css) | 128 |
| Trang Hồ sơ user | 96 px | 256 |
| Trang Quản lý nhóm | 80 px | 256 |
| Avatar fullscreen / preview | tới ~ 360 px | 512 |

Lý do 4 size 64/128/256/512: bao trùm DPR 1-2 cho mọi vị trí UI hiện tại; mỗi level gấp 2 lần để khi DPR cao chỉ cần lên một bậc.

## R7. GC job

- **Decision**: Spring `@Scheduled(cron = "0 0 * * * *")` (mỗi giờ) trong class `AvatarGcJob` cùng package.
- **Rationale**:
  - Hourly đủ tần suất (cửa sổ 24h → tối đa 25h chậm trễ).
  - Không cần queue infra (Quartz/RabbitMQ) — over-engineering cho job đơn lẻ.
  - Idempotent (xoá object có `deleted_at < now() - 24h`); chạy lặp lại an toàn.
- **Alternatives**:
  - Lifecycle policy của MinIO/S3: tự xoá object theo prefix + TTL. Đơn giản nhưng không đồng bộ trạng thái với DB (record vẫn còn → query rác). Loại — ta muốn DB và storage cùng "biết" deleted.
  - Cron crontab ngoài JVM: tách system, nhưng repo này chưa có hạ tầng cron riêng. Loại.

Cấu hình `application.yml`:
```yaml
app:
  avatar:
    bucket: avatars
    public-base-url: http://localhost:9000/avatars
    gc:
      grace-period: 24h     # @ConfigurationProperties Duration
      cron: "0 0 * * * *"
```
Trong dev test, set `grace-period: 10s` để IT chạy nhanh.

## R8. Định dạng output sau resize

- **Decision**: Lưu output theo định dạng `mime` của ảnh gốc (vào lại JPEG nếu input JPEG, PNG nếu input PNG, WebP nếu input WebP).
- **Rationale**:
  - Tránh "phình size": chuyển PNG có alpha sang JPEG sẽ mất alpha + ép đen background.
  - Người dùng kỳ vọng "đổi ảnh tôi vào" thì giữ format → WYSIWYG.
  - 4 file × 1 ext = 4 object/version, đơn giản naming.
- **Alternatives**:
  - Ép tất cả về WebP để tối ưu băng thông: phải đảm bảo trình duyệt user hỗ trợ (hiện tất cả modern OK), nhưng làm tăng phức tạp test + xử lý alpha. Để dành cho version sau nếu cần tối ưu CDN.

## Tổng kết

Không còn `NEEDS CLARIFICATION`. Sẵn sàng vào Phase 1 (data model, contracts, quickstart).
