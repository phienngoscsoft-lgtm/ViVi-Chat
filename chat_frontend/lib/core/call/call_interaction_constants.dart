/// Feature 021 — Hằng số cho lớp tương tác trong cuộc gọi (reactions, giơ tay,
/// gallery động). Gom về một chỗ để không rải magic number khắp UI/state
/// (Nguyên tắc I). Đổi giá trị ở đây là đổi hành vi toàn feature.
library;

/// Phiên bản envelope gói tin data channel. Client bỏ qua gói có `v` khác giá
/// trị này (forward-compatible: cho phép thêm loại mới về sau — xem
/// contracts/in-call-event-envelope.md).
const int kEnvelopeVersion = 1;

/// Palette reaction rút gọn (6–8 emoji) — thao tác 1 chạm, không mở full picker.
const List<String> kReactionEmojis = <String>[
  '👍',
  '❤️',
  '😂',
  '😮',
  '😢',
  '👏',
  '🎉',
  '🙏',
];

/// Thời gian một emoji reaction hiển thị (bay lên rồi mờ dần) trước khi biến
/// mất (FR-007). Đặt hơi > 2s để hiệu ứng mượt.
const Duration kReactionTtl = Duration(milliseconds: 2200);

/// Trần số reaction hiển thị đồng thời trên MỘT ô — chống tồn đọng khi spam
/// (SC-007). Vượt trần thì bỏ emoji cũ nhất của ô đó.
const int kMaxReactionsPerTile = 5;

/// Số ô tối đa trên một trang lưới. Vượt ngưỡng thì phân trang (FR-017). Ở quy
/// mô hiện tại (≤8) tối đa 2 trang; giữ hằng số để nâng giới hạn về sau dễ.
const int kTilesPerPage = 6;

// ===== Feature 022 — Bình chọn & Hỏi–Đáp trong cuộc gọi =====
// Gom các hằng của lớp poll/Q&A về đây để không rải magic string/number khắp
// repository/UI (Nguyên tắc I + III). Giới hạn khớp `CallInteractionProperties`
// phía backend (specs/022-call-polls-qa/data-model.md) — client validate sớm để
// đỡ round-trip lỗi, backend vẫn là chốt chặn cuối.

/// Kiểu bình chọn — chọn đúng một phương án.
const String kPollTypeSingle = 'single';

/// Kiểu bình chọn — chọn một hoặc nhiều phương án.
const String kPollTypeMultiple = 'multiple';

/// Số phương án tối thiểu / tối đa khi tạo bình chọn (FR-002).
const int kMinPollOptions = 2;
const int kMaxPollOptions = 10;

/// Độ dài tối đa của câu hỏi bình chọn / phương án / câu hỏi Q&A.
const int kPollQuestionMaxLength = 500;
const int kPollOptionMaxLength = 200;
const int kQuestionTextMaxLength = 1000;

/// Loại sự kiện realtime poll/Q&A trên kênh `system:{userId}` (envelope
/// versioned). Client khử trùng theo `payload.id` vì Outbox là at-least-once
/// (specs/022-call-polls-qa/contracts/realtime-events.md).
const String kEventPollOpened = 'call.poll.opened';
const String kEventPollResults = 'call.poll.results';
const String kEventPollClosed = 'call.poll.closed';
const String kEventQaCreated = 'call.qa.created';
const String kEventQaUpdated = 'call.qa.updated';

// ===== Feature 023 — Chia sẻ màn hình trong cuộc gọi =====

/// Hậu tố nối vào identity để tạo một "ô ảo" cho luồng chia sẻ màn hình, tách
/// khỏi ô camera của cùng người (tránh trùng identity trong lưới/bố cục). Ví dụ
/// người `u1` chia sẻ → ô share có identity `u1#screen`.
const String kScreenShareIdentitySuffix = '#screen';

/// Kích thước ảnh thu nhỏ (px) khi liệt kê nguồn màn hình/cửa sổ trên desktop.
/// Đủ để nhận diện nhưng không tốn RAM khi có nhiều cửa sổ.
const int kScreenSourceThumbnailWidth = 320;
const int kScreenSourceThumbnailHeight = 180;

/// Tần suất khung hình (fps) khi capture màn hình trên desktop (Windows/macOS).
/// BẮT BUỘC truyền tường minh: nếu để null, LiveKit đẩy `frameRate: null` xuống
/// flutter_webrtc trên desktop → capturer không chạy vòng lặp lấy khung, luồng
/// chia sẻ đứng ở đúng khung đầu. 15fps khớp preset `screenShareH1080FPS15`,
/// đủ mượt cho trình chiếu tài liệu/slide mà vẫn ~1 Mbps.
const double kScreenShareFrameRate = 15;
