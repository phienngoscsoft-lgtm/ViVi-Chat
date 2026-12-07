# Research — 033 Gửi tin nhắn tin cậy (hàng đợi gửi)

Tài liệu ghi các quyết định kỹ thuật, dựa trên đọc code hiện tại (2026-09-13).

## Hiện trạng đã xác minh

| Chỗ | Hành vi hiện tại | Hệ quả với spec |
|-----|------------------|-----------------|
| `chat_screen.dart` `_sendChatMessage` / `_retrySend` | Optimistic → gọi API 1 lần → `failed` khi có exception; retry tay bằng hàm thứ hai chép gần y hệt | Retry tay không truyền `location`, `mentionedUserIds`, `mentionsAll` (vi phạm FR-015); hai hàm nhân bản logic |
| Cache Hive `cached_messages_<chatId>` | Lưu cả tin `sending`; không có chỗ nào đổi `sending` cũ khi mở lại | Tin kẹt "Đang gửi..." vĩnh viễn (FR-004) |
| Ảnh/tệp/tệp dán/GIF | Upload (hoặc import GIF) XONG mới gọi `_sendChatMessage`; lỗi upload chỉ `_showError` | Không có bong bóng, không gửi lại được (FR-018/019) |
| `api_client.dart` | Timeout 15s; 401 tự refresh rồi gọi lại; lỗi HTTP ném `ApiException(status, code, message)`; lỗi mạng ném exception của `http`/`dart:io`/`TimeoutException` | Đủ thông tin để phân loại tạm thời / vĩnh viễn |
| `MessageService.persist` | "Kiểm tra rồi ghi" theo `(sender_id, client_message_id)` trong 7 ngày | Hai request song song cùng mã có thể cùng qua bước kiểm tra |
| V27 `uniq_messages_sender_client_id` | Unique `(sender_id, client_message_id, created_at)` — bắt buộc có cột phân vùng | Không chặn được trùng vì `created_at` khác nhau |
| `DmService.send`, `RoomMessageService.send`, `MyDocumentsMessageService.send` | Khi `persist` trả tin cũ (replay), vẫn chạy tiếp: `outboxService.saveEvent`, `message.notify`, link preview, `itemWriter.record` | Gửi lại **bắn lại** sự kiện realtime + push cho người nhận, kho cá nhân có thể ghi mục trùng (vi phạm FR-024) |
| `ConnectionMonitor`, `DeviceNetworkStatus.changes`, `CentrifugoState` | Đã có tín hiệu mạng đổi và realtime nối lại | Dùng làm trigger gửi lại (FR-007) |
| `currentAccountIdProvider`, `AuthRepository.logout` | Khoá vòng đời theo tài khoản; logout xoá token + `LocalCacheService.clearAll()` | Hàng đợi gắn tài khoản, logout gọi dọn hàng đợi (FR-005) |
| Tệp đính kèm | Picker đã giới hạn ≤ 50 MB và đọc sẵn bytes (`withData: true`) | Giữ bytes trong kho cục bộ khả thi trên mọi nền tảng, kể cả web |

## Quyết định

### R1. Chống trùng phía server: advisory lock theo giao dịch

- **Decision**: Trong `MessageService.persist`, trước bước kiểm tra tồn tại, lấy `pg_advisory_xact_lock(hashtextextended(sender_id || ':' || client_message_id, 0))`. Lock nhả khi transaction bao ngoài commit/rollback. Request thứ hai chờ, rồi đọc thấy tin đã commit (READ COMMITTED: mỗi câu lệnh chụp snapshot mới) và trả tin đó.
- **Rationale**: Không cần migration, không đụng bảng phân vùng, dễ xoá. Chỉ tuần tự hoá các request **cùng** người gửi + **cùng** mã tin — gần như không có tranh chấp thật. Va chạm hash chỉ làm hai request khác nhau chờ nhau vài ms, không sai kết quả.
- **Alternatives considered**:
  - Bảng phụ `message_client_ids (sender_id, client_message_id) PRIMARY KEY` + `INSERT … ON CONFLICT DO NOTHING`: chặn cứng ở DB, nhưng thêm bảng cần dọn định kỳ và ghi thêm một hàng mỗi tin — nặng hơn nhu cầu.
  - Unique index không có `created_at`: PostgreSQL không cho trên bảng phân vùng.
  - `SELECT … FOR UPDATE`: không khoá được hàng chưa tồn tại.

### R2. Replay không phát lại side-effect

- **Decision**: `MessageService.Persisted` thêm cờ `replayed`. Ba service gửi (`DmService`, `RoomMessageService`, `MyDocumentsMessageService`) khi `replayed == true` chỉ dựng payload và trả về — bỏ qua outbox event, `message.notify`, `conversation.joined`, link preview, `itemWriter.record`.
- **Rationale**: FR-024. Side-effect đã chạy ở lần lưu đầu; push/unread tính từ outbox event nên chặn ở đây là đủ.
- **Alternatives considered**: Dedup ở `OutboxService` theo message id — rải logic sang tầng hạ tầng dùng chung, khó hiểu hơn.

### R3. Lưu hàng đợi phía client: Hive, box riêng theo tài khoản

- **Decision**: Box `message_outbox_<userId>` (Box thường, mục nhỏ dạng JSON) cho mục hàng đợi; `LazyBox` `message_outbox_blobs_<userId>` cho bytes tệp (chỉ đọc khi cần, không nạp hết vào RAM). Mã hoá bằng cùng khoá Hive mà `LocalCacheService` đang dùng.
- **Rationale**: Hive đã có trong dự án, chạy được trên cả web (IndexedDB) lẫn native. Tách box khỏi `local_cache_box` vì cache đó bị `clear()` toàn bộ khi phát hiện đổi user, và vòng đời "cache có thể dựng lại từ server" khác hẳn "dữ liệu chỉ tồn tại trên máy này".
- **Alternatives considered**: Ghi file tệp qua `path_provider` (không chạy trên web, phải 2 nhánh code); sqflite/drift (thêm dependency, không chạy web sẵn).
- **Sửa đổi 2026-09-15 — bytes tệp trên io**: Android/iOS/desktop giờ lưu bytes tệp thành tệp thường trong thư mục hỗ trợ của app (`message_outbox_blobs/<userId>/<clientMessageId>`, ghi `.partial` rồi đổi tên); chỉ web còn dùng `LazyBox` mã hoá. Lý do: `HiveAesCipher` là AES Dart chạy trên luồng UI — đo trên máy thật (OPPO CPH2363, bản debug), tệp 35MB mất 4,4s ghi + 4,7s đọc lại, sau khi đổi còn 0,4s + 0,3s. Thư mục hỗ trợ nằm trong sandbox app và được mã hoá thiết bị của hệ điều hành. Box blob cũ bị xoá khi mở kho; tin chờ gửi còn trỏ vào đó báo "cần chọn lại tệp". Tách nền tảng qua `OutboxBlobBackend` (`outbox_blob_backend_io.dart` / `_web.dart`).
- **Test**: interface `OutboxStore` với bản Hive và bản in-memory — bản in-memory là nhu cầu thứ hai thật (widget/unit test không mở Hive), khớp cách `LocalCacheService` dùng fallback.

### R4. Phân loại lỗi

- **Decision** (`SendFailureClassifier`):
  - **Tạm thời** (tự thử lại): `TimeoutException`, lỗi socket / `http.ClientException`, `ApiException` status `0`, `408`, `425`, `429`, `5xx`, `401` (phiên hết hạn — đợi làm mới; xem R7), exception không nhận diện được.
  - **Vĩnh viễn** (dừng, hiện lý do): mọi `ApiException` 4xx còn lại (`400` validation, `403` không có quyền / bị chặn / nhóm cấm nhắn, `404` hội thoại/tệp không còn, `409`, `413` quá lớn, `422`).
  - **Thiếu tệp cục bộ**: vĩnh viễn, lý do "Cần chọn lại tệp" (FR-021).
- **Rationale**: Khớp cách backend trả `ApiError` envelope. Thà thử lại một lỗi lạ trong 24 giờ còn hơn làm hỏng tin vì một lỗi mạng hiếm gặp chưa được liệt kê.

### R5. Lịch thử lại

- **Decision**: backoff mũ `2s × 2^(attempt-1)`, trần `60s`, jitter ±20%. Có trigger (mạng đổi sang có, app về tiền cảnh, realtime nối lại) thì bỏ khoảng chờ và thử ngay. Hết hạn sau **24 giờ** kể từ `windowStartedAt` (thời điểm soạn hoặc bấm Gửi lại gần nhất).
- **Rationale**: Trần 60s giữ số request thấp khi mất mạng lâu; trigger bảo đảm SC-002 (≤ 5s sau khi có mạng). Hằng số đặt trong `OutboxRetryPolicy`, không rải magic number.

### R6. Thứ tự và đồng thời

- **Decision**: Mỗi hội thoại (`dm:<peerId>` / `room:<roomId>` / `self`) có một vòng gửi tuần tự; mỗi lúc chỉ gửi mục đang chờ có `sequence` nhỏ nhất. Mục đang **đợi thử lại** chặn các mục sau nó (giữ thứ tự FR-011); mục **lỗi vĩnh viễn** / **đã xoá** bị bỏ khỏi hàng chờ nên không chặn (FR-012). Các hội thoại chạy độc lập (FR-013). `sequence` tăng đơn điệu theo tài khoản, lưu cùng box.
- **Rationale**: Head-of-line blocking là cái giá cần trả để giữ thứ tự; Zalo/Telegram đều làm vậy.

### R7. Phiên đăng nhập và tài khoản

- **Decision**: Hàng đợi mở theo `currentAccountIdProvider`. Id `null` (đang nạp hoặc đã đăng xuất) → **tạm dừng**, không xoá (tránh xoá nhầm lúc app khởi động). Xoá hàng đợi chỉ ở `AuthRepository.logout()` (FR-005), trước khi xoá `user_id`. `401` phân loại tạm thời: `ApiClient` đã tự làm mới token; nếu không làm mới được, người dùng bị đưa về màn đăng nhập và hàng đợi tạm dừng theo id `null`.
- **Trade-off chấp nhận**: phiên hết hạn quá 24 giờ thì tin vẫn thành lỗi vì hết hạn (không phải vì 401) — người dùng vẫn Gửi lại được.

### R8. Tích hợp màn chat — hàng đợi là nguồn sự thật cho tin chưa gửi

- **Decision**:
  - `ChatScreen._sendChatMessage` chỉ dựng `OutboxEntry` và `enqueue`; không gọi API. Xoá `_retrySend` (thay bằng `outbox.retry(clientMessageId)`), sửa FR-015 tận gốc vì Gửi lại dùng lại toàn bộ payload đã lưu.
  - Ảnh/tệp/tệp dán/thả tệp/GIF: enqueue **trước** khi upload, kèm bytes (hoặc slug GIF); dispatcher upload trong vòng gửi. Bỏ banner `_uploadingFileName` cho các luồng này.
  - Tin chưa gửi **không** ghi vào `cached_messages_*` nữa. Khi giao thành công, dispatcher ghi tin thật vào cache qua `replaceTempMessage` như hiện nay.
  - `ChatScreen` lắng nghe hàng đợi của hội thoại đang mở: mục chờ/lỗi được chuyển thành `ChatMessage` (status `sending`/`failed`) và gộp vào `_messages`; sự kiện "đã giao" thay bản tạm bằng tin thật (luật gộp theo `clientMessageId` đã có, FR-027).
  - Thứ tự hiển thị: comparator dùng chung `compareTimelineOrder` — tin đã xác nhận xếp theo `ts`, tin chưa xác nhận luôn sau cùng theo `sequence` (FR-028). Thay 10 chỗ `_messages.sort((a, b) => a.ts.compareTo(b.ts))`.
  - Tin `sending`/`failed` còn sót trong cache từ bản cũ: khi nạp cache, lọc bỏ khỏi hiển thị và nhận vào hàng đợi ở trạng thái lỗi nếu tự đủ nội dung (văn bản/sticker/danh thiếp/vị trí/đính kèm đã có id); nếu không thì bỏ.
- **Rationale**: Một nguồn sự thật, không còn đua giữa cache và state màn hình. Vòng gửi sống ngoài `ChatScreen` nên rời màn chat / đóng hội thoại vẫn gửi tiếp.
- **Alternatives considered**: Giữ tin tạm trong cache và thêm cờ — hai nguồn sự thật, lặp lại lỗi "kẹt sending".

### R9. Xem trước tệp và tiến trình trên bong bóng

- **Decision**: `messageOutboxProvider` công bố tiến trình tải lên theo `clientMessageId`; bytes ảnh xem trước giữ trong RAM cho mục đang hiển thị (đọc từ LazyBox khi cần). `MessageBubble` nhận thêm `pendingPreview` (bytes ảnh + tiến trình) chỉ khi tin chưa gửi; tin đã gửi không đổi đường render.
- **Rationale**: Không thêm field tạm vào model `Attachment` (model đó mirror server, có `toJson`), nên không làm bẩn cache hay payload.

### R10. Tin nhắn thoại

- **Decision**: Composer tự tải bản ghi âm lên trước khi gọi `onSendVoice(attachment)`; đợt này giữ nguyên, hàng đợi nhận attachment đã có id (vẫn được tự gửi lại phần gửi tin). Lỗi tải lên bản ghi âm vẫn báo như cũ.
- **Rationale**: Chuyển upload ghi âm vào hàng đợi phải sửa composer (luồng ghi âm/huỷ phức tạp); để đợt sau, ghi rõ trong quickstart phần giới hạn.

### R11. Log chẩn đoán

- **Decision**: Client dùng `DiagLog.log('[OUTBOX] …')` với mã tin, khoá hội thoại, số lần thử, loại lỗi — không có nội dung/tên tệp (FR-029). Server `log.debug("Replay clientMessageId senderId={} messageId={}")` — không log text.
