# Contract nội bộ client: `MessageOutbox`

**Feature**: 033-reliable-message-outbox

Giao diện mà màn chat dùng. Nằm ở `lib/features/chat/outbox/`. Không widget nào gọi repository gửi tin trực tiếp nữa (trừ các luồng ngoài phạm vi: chuyển tiếp, chia sẻ vào app, gửi từ kho).

```dart
final messageOutboxProvider =
    NotifierProvider<MessageOutbox, OutboxSnapshot>(MessageOutbox.new);

class MessageOutbox extends Notifier<OutboxSnapshot> {
  /// Đưa tin vào hàng đợi và trả về NGAY sau khi đã lưu bền (kể cả bytes tệp).
  /// Không chờ server. Ném [StateError] nếu chưa có tài khoản.
  Future<OutboxEntry> enqueue(OutboxDraft draft);

  /// FR-014/015/016: đưa tin `failed` về cuối hàng, reset số lần thử và hạn 24h.
  /// Không làm gì nếu mục không ở trạng thái `failed`.
  Future<void> retry(String clientMessageId);

  /// FR-017: huỷ/xoá tin chưa được server xác nhận. Nếu đang gửi dở thì chờ
  /// kết quả: server đã nhận → tin coi như đã gửi (phát OutboxDelivery).
  Future<void> discard(String clientMessageId);

  /// Nhận tin `sending`/`failed` còn sót trong cache từ bản cũ vào hàng đợi,
  /// ở trạng thái `failed`. Trả `false` nếu tin không tự đủ nội dung để gửi lại.
  Future<bool> adoptLegacyUnsent(OutboxTarget target, String chatId, ChatMessage message);

  /// Tin đã giao thành công — màn chat thay bản tạm bằng tin thật.
  Stream<OutboxDelivery> get deliveries;

  /// Bytes ảnh xem trước của một mục có tệp chưa upload (null nếu không có).
  Future<Uint8List?> previewBytesOf(String clientMessageId);
}

class OutboxDraft {
  final OutboxTarget target;
  final String chatId;
  final OutboxPayload payload;       // text/reply/sticker/contact/location/mentions/attachment/gifSlug
  final PendingFileDraft? file;      // name, mime, bytes, width, height, durationMs
}

class OutboxSnapshot {
  final Map<String, List<OutboxEntry>> entriesByConversation; // sắp theo sequence
  final Map<String, double> uploadProgress;                   // clientMessageId → 0..1
  List<OutboxEntry> entriesFor(OutboxTarget target);
}

class OutboxDelivery {
  final String clientMessageId;
  final String chatId;
  final OutboxTarget target;
  final ChatMessage message;         // status = sent
}
```

## Hành vi bắt buộc

| # | Hành vi | FR |
|---|---------|----|
| C1 | `enqueue` lưu bền trước khi trả về; app bị giết ngay sau đó thì mở lại vẫn còn mục | FR-001, FR-002 |
| C2 | Mỗi `OutboxTarget` một vòng gửi tuần tự theo `sequence`; mục `waiting` chặn mục sau; mục `failed` không chặn | FR-011–013 |
| C3 | Lỗi tạm thời → `waiting` với backoff 2s·2ⁿ⁻¹, trần 60s, jitter ±20%; không bật thông báo | FR-006 |
| C4 | Trigger (mạng có lại, app `resumed`, realtime `connected`) → mọi mục `waiting` thử ngay | FR-007 |
| C5 | Lỗi vĩnh viễn → `failed` + `failureMessage` tiếng Việt | FR-008 |
| C6 | `now - windowStartedAt > 24h` → `failed` (`EXPIRED`), kiểm cả lúc khởi động | FR-004, FR-009 |
| C7 | Mục có `pendingFile`: upload (báo `uploadProgress`) → ghi `attachment` vào mục → gửi tin. Gửi lỗi sau khi upload xong không upload lại | FR-018, FR-022 |
| C8 | Blob thiếu khi cần upload → `failed` (`LOCAL_FILE_MISSING`) | FR-021 |
| C9 | `delivered` → ghi tin thật vào cache hội thoại (`replaceTempMessage`), xoá mục + blob, phát `OutboxDelivery`, kích hoạt đồng bộ danh sách hội thoại | FR-019, FR-027 |
| C10 | Hàng đợi mở theo `currentAccountIdProvider`; id `null` → tạm dừng, không xoá | FR-005 |
| C11 | `OutboxStorage.deleteAccount(userId)` do `AuthRepository.logout()` gọi | FR-005 |
| C12 | Log `[OUTBOX]` chỉ gồm mã tin, khoá hội thoại, số lần thử, loại lỗi | FR-029 |
