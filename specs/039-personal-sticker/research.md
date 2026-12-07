# Research — 039 Sticker cá nhân

Các quyết định kỹ thuật cho [spec.md](spec.md), rút từ khảo sát code hiện có (feature 011 sticker, 015 avatar, 016 attachment, 009 forward, 029 quyền đọc lịch sử, 033 hàng đợi gửi tin).

## R1. Lưu sticker cá nhân ở đâu trong DB

- **Decision**: Dùng lại bảng `stickers` của feature 011.
  - `pack_id` thành nullable, thêm cột `owner_user_id`. CHECK ràng buộc **đúng một** trong hai khác null: sticker hệ thống có pack, sticker cá nhân có chủ.
  - Thêm `image_hash`, `hidden_at`, `first_sent_at`, `collected_at`.
- **Rationale**:
  - Tin nhắn tham chiếu sticker theo `metadata.sticker_id` và có 3 lối đọc dùng `StickerService.refOrNullById`: hàng tin, bookmark, payload realtime. Chuyển tiếp chép thẳng `sticker_id`. Giữ cùng bảng nên mọi lối đọc, chuyển tiếp, thu hồi, ghim, bookmark chạy y nguyên mà không phải sửa.
  - Sticker cá nhân không có pack, nên `StickerPackRepository` (danh mục) không bao giờ trả chúng. FR-001 được thoả mà không phải thêm điều kiện lọc nào vào code danh mục.
- **Alternatives considered**:
  - *Bảng `personal_stickers` riêng*: phải dạy mọi lối đọc tra hai bảng; dễ sót một lối là tin hiện "Sticker không khả dụng".
  - *Mỗi người một "pack cá nhân" trong `sticker_packs`*: phải bịa `slug`/`cover_url`, và phải thêm `owner IS NULL` vào 3 truy vấn danh mục. Sót một chỗ thì `GET /api/stickers/packs/{id}` lộ cả bộ sưu tập của người khác.

## R2. File ảnh: kho, khoá, chống trùng

- **Decision**:
  - Bảng mới `sticker_images` định danh theo SHA-256 (hex) của **bytes đã xử lý**.
  - Object nằm ở bucket `chat-attachments`, khoá `sticker/personal/<sha256>.<png|jpg>`. Nhiều sticker (của một hay nhiều người) trỏ cùng một `image_hash`.
- **Rationale**:
  - Prefix `sticker/` đã được `seed-stickers.sh` mở public-read (`mc anonymous set download`), nên URL sống ngay, cache lâu dài được (FR-038).
  - `scripts/backup-prod.sh` chỉ mirror `chat-attachments` và `avatars`. Đặt chỗ khác thì backup bỏ sót mà không báo lỗi (FR-039).
  - Khoá theo hash là không đoán được nếu không có chính nội dung ảnh, và tự chống trùng (FR-037).
- **Alternatives considered**:
  - *Bảng `attachments` (feature 016)*: kho riêng tư cần presigned URL ngắn hạn, sẽ phá cache và không hợp với sticker công khai. Job dọn tệp mồ côi của attachment cũng sẽ đụng vào.
  - *Bucket `avatars`*: `AvatarGcJob` có ngữ nghĩa dọn rác riêng.
  - *Bucket mới `stickers`*: phải sửa backup và restore; quên một bước là mất dữ liệu.

## R3. Xử lý ảnh phía máy chủ

- **Decision**: Tách phần giải mã an toàn của `AvatarImageProcessor` thành component dùng chung `com.example.chat.image.BoundedImageDecoder`, gồm:
  - Đọc kích thước từ header.
  - Trần điểm ảnh.
  - Giải mã có giảm mẫu (subsampling).
  - Áp hướng xoay EXIF.

  `StickerImageProcessor` (gói `chat/sticker/personal/`) chạy chuỗi:
  1. Tika dò định dạng thật: JPEG/PNG/WebP, còn lại → `STICKER_UNSUPPORTED_FORMAT`.
  2. Đọc header: cạnh > 4096 → `STICKER_IMAGE_TOO_LARGE`; tỉ lệ > 4:1 → `STICKER_BAD_ASPECT_RATIO`. Chưa giải mã gì ở bước này.
  3. Giải mã với cạnh ngắn tối thiểu 1024. Cùng hằng số với avatar, đủ nét để thu về 512.
  4. Thu cạnh dài về ≤ 512, giữ tỉ lệ, **không phóng to**.
  5. Có điểm ảnh alpha < 255 → PNG (ARGB). Ngược lại → JPEG chất lượng 0.9 trên ảnh RGB. JPEG từ ảnh ARGB sẽ ra màu hồng hoặc lỗi.
  6. Bytes > 500KB → thu cạnh dài ×0.85 rồi mã hoá lại, lặp tới khi vừa. Sàn 128px; vẫn vượt → `STICKER_INVALID_IMAGE` (thực tế không xảy ra).

  Mã hoá lại luôn luôn, kể cả khi ứng dụng đã gửi đúng chuẩn. Việc này xoá metadata EXIF (toạ độ GPS của ảnh chụp) và làm bytes ổn định để chống trùng.
- **Rationale**:
  - Chống bom ảnh là logic bảo mật (SEC-08). Một nguồn duy nhất tốt hơn hai bản sao trôi khác nhau.
  - Backend **không ghi được WebP**: `imageio-webp 3.10.1` của TwelveMonkeys chỉ có `WebPImageReaderSpi`, đã kiểm trong jar. Vì vậy đầu ra chỉ có PNG/JPEG.
  - Sticker trong suốt bắt buộc PNG. Ảnh chụp thường thì JPEG nhỏ hơn 5–10 lần.
- **Alternatives considered**:
  - *Giữ nguyên bytes ứng dụng gửi lên*: không chặn được ứng dụng sửa đổi hoặc gọi API trực tiếp, và giữ lại EXIF/GPS.
  - *Thêm thư viện WebP native (libwebp qua JNI)*: phải đóng gói native cho on-premise; lợi dung lượng không đáng.
  - *Chép logic giải mã sang sticker*: hai bản sao của luật bảo mật sẽ trôi khác nhau theo thời gian.

## R4. Giới hạn xử lý đồng thời

- **Decision**:
  - Component `StickerProcessingGate` bọc một `Semaphore(maxConcurrent, fair=true)`.
  - Lấy quyền bằng `tryAcquire(waitTimeout)`; hết giờ → 503 `STICKER_PROCESSING_BUSY`.
  - Chỉ giữ quyền trong lúc giải mã, thu nhỏ và mã hoá; không giữ lúc ghi DB hay tải lên kho.
- **Rationale**:
  - Bản cài hiện chạy một tiến trình backend (cả prod lẫn on-premise), nên semaphore trong JVM là đủ và đơn giản nhất.
  - Yêu cầu thứ 3 chờ trên luồng Tomcat chứ không lỗi (FR-017).
  - Bộ nhớ đỉnh được chặn: 2 × ~33MB trong trường hợp xấu nhất (4096×2047 không giảm mẫu); với ảnh ứng dụng gửi (≤ 512px) thì mỗi ảnh ~1MB.
- **Alternatives considered**:
  - *Hàng đợi bất đồng bộ + thông báo qua realtime*: phức tạp hơn nhiều so với một thao tác vài trăm mili-giây.
  - *Rate limit theo người*: không chặn được nhiều người gửi cùng lúc, mà đó chính là thứ làm đầy heap.

## R5. Giới hạn số lượng, chống tranh chấp

- **Decision**:
  - **Khoá cấp người dùng**: mọi thao tác ghi bộ sưu tập (tạo, lưu, khôi phục, xoá) giữ `pg_advisory_xact_lock(hashtextextended('personal-sticker:' || userId, 0))` trong transaction. Trong khoá mới đếm `hidden_at IS NULL` (trần 100) và đọc lượt hôm nay (trần 30).
  - **Khoá cấp ảnh**: thao tác chạm `sticker_images` (thêm ảnh mới, xoá ảnh) giữ thêm `'sticker-image:' || hash`.
  - Thứ tự khoá cố định: người dùng → ảnh, nên không có vòng chờ.
- **Lượt trong ngày**:
  - Bảng `personal_sticker_daily_usage(user_id, usage_date, used_count)`, khoá chính `(user_id, usage_date)`.
  - Trong cùng transaction: xoá các ngày cũ hơn hôm nay của chính người đó, nên bảng giữ tối đa một dòng mỗi người, không cần job dọn.
- **Ngày lịch**: `ZoneId` cấu hình `app.personal-sticker.quota-zone`, mặc định `Asia/Ho_Chi_Minh`.
  - Container backend không đặt `TZ`, nên múi giờ máy chủ thực tế là UTC. Dùng nó thì "ngày mới" bắt đầu lúc 7 giờ sáng giờ Việt Nam, trái cảm nhận của người dùng.
  - Spec đã sửa câu trả lời Clarification tương ứng.
- **Rationale**: Mẫu advisory lock đã có sẵn (`MessageRepositoryImpl.lockClientMessageId`, `RefreshTokenRepository`). Không cần dòng giả nào để khoá.
- **Alternatives considered**:
  - *`SELECT … FOR UPDATE` trên dòng `users`*: tranh khoá với các luồng cập nhật hồ sơ, trạng thái hoạt động.
  - *Ràng buộc DB đếm số dòng*: Postgres không có CHECK theo tổng.

## R6. Chống tạo lặp (FR-013)

- **Decision**: Ràng buộc `UNIQUE (owner_user_id, image_hash)` (partial, chỉ sticker cá nhân).
  - Gửi lại cùng một yêu cầu cho ra cùng bytes đã xử lý và cùng hash. Lần thứ hai thấy sticker đã có, nên trả 200 kèm `alreadyInCollection: true` mà **không trừ lượt**.
  - Sticker cùng hash nhưng đang ẩn → khôi phục, tính 1 lượt (Clarification).
- **Rationale**: Bộ mã hoá Java tất định, nên cùng input cho cùng output. Không cần thêm `clientRequestId` hay bảng idempotency.
- **Alternatives considered**: *Khoá idempotency do client sinh*: thêm cột, thêm quy ước, mà vẫn phải xử lý trùng nội dung.

## R7. Xoá: ẩn hay xoá hẳn — không có cửa sổ tranh chấp

- **Decision**:
  - **Gửi tin** (trong transaction `MessageService.persist`) chạy:
    `UPDATE stickers SET first_sent_at = COALESCE(first_sent_at, now()) WHERE id = :id AND owner_user_id = :sender AND hidden_at IS NULL`.
    Kết quả 1 dòng thì hợp lệ. 0 dòng thì tra lại để trả lỗi đúng: không phải chủ, hoặc đã xoá.
  - **Xoá** chạy `DELETE … WHERE id = :id AND owner_user_id = :me AND hidden_at IS NULL AND first_sent_at IS NULL`. Xoá được 0 dòng thì `UPDATE … SET hidden_at = now()`.
    Lệnh UPDATE ở phía gửi giữ khoá dòng tới khi commit. Postgres (READ COMMITTED) đánh giá lại điều kiện WHERE sau khi chờ khoá, nên một sticker vừa được gửi không bao giờ bị xoá hẳn.
  - **Xoá hẳn** xong, dưới khoá ảnh: nếu không còn dòng `stickers` nào trỏ tới hash đó thì `storage.delete(objectKey)` rồi xoá dòng `sticker_images`. Cả hai làm **trước commit**.
    Một yêu cầu tạo song song với cùng ảnh phải chờ khoá ảnh. Nó chỉ thêm lại dòng và tải lại object **sau** khi bên xoá commit, nên không bao giờ mất object đang dùng.
- **Rationale**: Không phải quét bảng `messages`. `sticker_id` nằm trong JSONB của bảng đã partition (V25/V27) và không có index; quét toàn bảng ở mỗi lần xoá là lỗi hiệu năng thật.
- **Alternatives considered**:
  - *Đếm tham chiếu (`ref_count`)*: phải cộng/trừ đúng ở gửi, chuyển tiếp, thu hồi, xoá cuộc trò chuyện. Nhiều chỗ sót hơn một cờ đặt một lần.
  - *Job GC định kỳ*: spec yêu cầu xoá ngay (FR-035).

## R8. Quyền gửi sticker cá nhân

- **Decision**: `StickerService.findStickerForSend(stickerId, senderId)` thêm nhánh cho sticker cá nhân.
  - Không phải chủ → 403 `PERSONAL_STICKER_NOT_OWNED`.
  - Đã xoá → 400 `STICKER_DELETED`.
  - Hợp lệ → đánh dấu `first_sent_at` (R7).

  `ForwardService` giữ nguyên: nó chép `sticker_id` của tin đã có, không đi qua `findStickerForSend`. Vì vậy chuyển tiếp sticker người khác vẫn được (FR-030).
- **Rationale**: Một chỗ chặn duy nhất cho mọi lối gửi mới (1:1, nhóm, hàng đợi gửi lại), vì tất cả đều qua `MessageService.persist`.

## R9. "Lưu thành sticker" từ tin sticker

- **Decision**: `POST /api/stickers/mine/from-message {messageId}`.
  - Kiểm quyền xem theo cùng luật với chuyển tiếp: thành viên cuộc trò chuyện, sau mốc `visibleFromIncludingClearedHistory`, tin chưa thu hồi, chưa "xoá ở phía tôi" (`UserMessageHiddenRepository`).
  - Tin phải là sticker **cá nhân**, nếu không → 400 `NOT_PERSONAL_STICKER`.
  - Thêm một dòng `stickers` của mình trỏ cùng `image_hash`: không xử lý ảnh, không tải gì lên kho (FR-025).
- **Rationale**: Thoả FR-027 cho đúng trường hợp máy chủ có cái để kiểm (nguồn là một tin cụ thể). Ảnh nguồn chắc chắn còn: sticker đã từng được gửi thì không bao giờ bị xoá hẳn (R7).

## R10. "Lưu thành sticker" từ tin ảnh

- **Decision**: Đi đường phía ứng dụng.
  1. Lấy bytes ảnh mà ứng dụng **đang hiển thị**, bằng cùng hàm của "Sao chép ảnh": ưu tiên cache đĩa, sau đó link tải mới.
  2. Mở bước cắt ảnh.
  3. Tải lên qua `POST /api/stickers/mine` như ảnh trong máy.

  Lối vào là menu chuột phải hoặc nhấn giữ của tin. Mỗi ảnh trong cụm ảnh là một tin riêng có menu riêng, nên cụm ảnh được hỗ trợ tự nhiên.
  **Trình xem ảnh nằm ngoài phạm vi** bản này: trên desktop nó chạy ở cửa sổ/engine riêng (feature 038) nói chuyện qua IPC. Spec FR-024 và US2#3 đã sửa theo.
- **Rationale**:
  - Người dùng đã có quyền xem và đã có bytes ảnh trên máy. Bắt máy chủ kiểm lại nguồn không thêm lớp bảo vệ nào: họ luôn có thể "Lưu về máy" rồi tạo từ ảnh trong máy.
  - Một đường tải lên duy nhất là ít code nhất.
- **Alternatives considered**: *Máy chủ đọc object đính kèm rồi tự cắt theo khung ứng dụng gửi*: thêm API đọc nguyên object, thêm tham số khung cắt, thêm một nhánh xử lý ảnh, cho cùng kết quả.

## R11. Chuẩn bị ảnh phía ứng dụng (6 nền tảng)

- **Decision**:
  1. **Chọn ảnh**: `ImagePicker().pickImage(source: gallery, maxWidth: 2048, maxHeight: 2048)`. Trên iOS/Android, bộ chọn native tự thu nhỏ và đổi HEIC sang JPEG. Trên desktop tham số bị bỏ qua, xử lý tiếp ở bước 2.
  2. **Giải mã bằng engine Flutter**:
     - `ui.ImmutableBuffer` + `ui.ImageDescriptor.encoded` → đọc kích thước, từ chối > 100MP trước khi giải mã.
     - `descriptor.instantiateCodec(targetWidth/targetHeight)` → ảnh xem trước có cạnh dài ≤ 2048. Engine dùng bộ giải mã native hoặc trình duyệt: nhanh, ít bộ nhớ, tôn trọng EXIF, giữ alpha.
  3. **Khung cắt**: widget tự viết `StickerCropView`. Phép toán khung (kéo góc, kéo thân, ép tỉ lệ ≤ 4:1, kẹp trong ảnh) nằm trong lớp thuần `StickerCropRect`, có unit test.
  4. **Xuất**: `image.toByteData(rawStraightRgba)` → isolate (`compute`) với package `image`: `Image.fromBytes` → `copyCrop` → `copyResize` (cạnh dài ≤ 512, nội suy `average`) → có alpha thì `encodePng`, không thì `encodeJpg(quality: 90)`.
- **Rationale**:
  - Package `image` giải mã ảnh 48MP mất vài giây và vài trăm MB (đặc biệt trên web), và không đọc được HEIC. Engine Flutter làm việc này trong mili-giây ở mọi nền tảng.
  - Tự viết khung cắt tránh thêm phụ thuộc: `image_cropper` không chạy desktop; các gói thuần Dart tự giải mã lại ảnh trên main isolate.
- **Alternatives considered**:
  - *`flutter_image_compress`*: không có trên Windows/Linux, như đã gặp ở lỗi "Gửi ảnh Windows lỗi".
  - *Gửi ảnh gốc để máy chủ cắt*: tốn băng thông, và vượt trần 5MB với ảnh 48MP.

## R12. Tích hợp bảng chọn

- **Decision**:
  - Thêm mục "Của tôi" (chỉ số nội bộ `_mineIndex = -2`) đứng sau "Gần đây" ở cả hai biến thể:
    - **Desktop**: thêm icon vào thanh bộ sticker. Nút "+" sẵn có (đang báo "sắp có") chuyển thành mở luồng tạo sticker.
    - **Mobile**: thêm ô vào hàng biểu tượng. Nút "cửa hàng" (`onOpenStore`) chuyển thành mở luồng tạo sticker.
  - Lưới "Của tôi" là widget riêng `PersonalStickerGrid`. Picker 892 dòng chỉ ủy quyền, không phình thêm logic.
  - State bộ sưu tập: Riverpod `personalStickerCollectionProvider` (AsyncNotifier). Nó `watch(currentAccountIdProvider)` để đổi tài khoản không rò dữ liệu, và tải lại mỗi lần bảng chọn mở (FR-004).
  - "Gần đây" dựng từ id: thêm sticker "Của tôi" vào bảng tra id → sticker. Sticker đã xoá tự biến mất khỏi "Gần đây" (FR-032).
- **Rationale**: Không cần sự kiện realtime để đồng bộ giữa các máy. "Chậm nhất lần mở bảng chọn tiếp theo" là đủ theo spec.

## R13. Mã lỗi và thông báo

- **Decision**: Ứng dụng ánh xạ **mã lỗi** sang chuỗi l10n vi/en (`personal_sticker_errors.dart`), không hiện thẳng message máy chủ (backend chỉ có tiếng Việt). Riêng 2 mã khi gửi tin (`STICKER_DELETED`, `PERSONAL_STICKER_NOT_OWNED`) thêm vào `classifySendFailure` để tin lỗi trong hàng đợi hiện câu đúng ngôn ngữ.

| Mã | HTTP | Khi nào |
|---|---|---|
| `STICKER_FILE_TOO_LARGE` | 413 | file > 5MB |
| `STICKER_UNSUPPORTED_FORMAT` | 400 | nội dung không phải JPG/PNG/WebP |
| `STICKER_INVALID_IMAGE` | 400 | không giải mã được |
| `STICKER_IMAGE_TOO_LARGE` | 400 | cạnh > 4096 |
| `STICKER_BAD_ASPECT_RATIO` | 400 | tỉ lệ > 4:1 |
| `STICKER_COLLECTION_FULL` | 409 | đã đủ 100 |
| `STICKER_DAILY_LIMIT` | 429 | đã dùng 30 lượt hôm nay |
| `STICKER_PROCESSING_BUSY` | 503 | chờ quá 30 giây |
| `NOT_PERSONAL_STICKER` | 400 | lưu từ tin không phải sticker cá nhân |
| `NOT_FOUND` | 404 | tin không xem được / sticker không thuộc bộ sưu tập |
| `PERSONAL_STICKER_NOT_OWNED` | 403 | gửi sticker cá nhân của người khác |
| `STICKER_DELETED` | 400 | gửi sticker đã xoá |

## R14. Phân biệt sticker cá nhân ở ứng dụng

- **Decision**: `StickerRef` thêm trường `personal: boolean`. Ứng dụng dùng nó để chỉ hiện "Lưu thành sticker" trên tin sticker cá nhân (FR-024). Ứng dụng cũ bỏ qua trường lạ, nên tương thích ngược.
- **Alternatives considered**: *Trả `ownerUserId`*: lộ thêm thông tin không cần; ứng dụng chỉ cần biết cá nhân hay hệ thống.

## R15. Không làm ở bản này

- Không có job dọn rác. Dung lượng bị chặn bởi FR-019/FR-020.
- Không có sự kiện realtime cho bộ sưu tập.
- Không có hành động trong trình xem ảnh.
- Không đổi thứ tự sticker, không xoá nhiều một lần.
