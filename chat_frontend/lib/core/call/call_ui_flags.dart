/// Cờ hiển thị điều khiển + hằng số nhịp UI trong cuộc gọi.
///
/// Có hai loại cờ ở đây, đọc kỹ trước khi đổi:
///
/// 1. **Cờ tính năng** (`kEnableCall*`) — tắt là chức năng đó BIẾN MẤT khỏi mọi
///    chỗ trong giao diện: thanh chính lẫn bảng "⋯ Thêm". Dùng cho những tính
///    năng chưa chốt có giữ hay không. Code đường cũ (controller, sheet,
///    repository, realtime) vẫn nguyên vẹn — bật cờ là quay lại ngay.
/// 2. **Cờ vị trí** (`kShowCall*OnMainBar`) — chức năng vẫn dùng được, chỉ đổi
///    chỗ đứng: tắt thì rời thanh chính xuống bảng "⋯ Thêm" để thanh giữ đúng
///    một hàng 5 nút như Zalo.
library;

// ===== Cờ tính năng — tắt là mất khỏi toàn bộ UI =====

/// Thả cảm xúc (Feature 021). Tắt: emoji vẫn NHẬN và bay lên ô khi người khác
/// gửi, chỉ là máy này không có chỗ nào để gửi đi.
const bool kEnableCallReactions = false;

/// Giơ tay + danh sách người đang giơ tay (Feature 021). Tắt cả cặp vì danh
/// sách không còn ý nghĩa khi không ai giơ tay được từ app.
const bool kEnableCallRaiseHand = false;

/// Bình chọn trong cuộc gọi (Feature 022).
const bool kEnableCallPoll = false;

/// Hỏi–Đáp trong cuộc gọi (Feature 022).
const bool kEnableCallQa = false;

// ===== Cờ vị trí — tắt là chuyển xuống bảng "⋯ Thêm" =====

/// Nút chuyển lưới ↔ người nói (Feature 021). Tắt trên thanh chính: Zalo không
/// có nút này — bố cục tự đổi khi có người chia sẻ màn hình, tự về lưới khi họ
/// dừng, và chạm vào một ô là phóng to người đó.
const bool kShowCallViewModeOnMainBar = false;

/// Nút thêm người vào cuộc gọi.
const bool kShowCallInviteOnMainBar = false;

/// Nút đổi camera trước/sau — dùng thưa hơn mic/loa/camera.
const bool kShowCallSwitchCameraOnMainBar = false;

// ===== Nhịp hiển thị lớp điều khiển (chrome) =====

/// Thời gian không thao tác trước khi thanh điều khiển + header tự ẩn để trả
/// khung hình về toàn màn (chạm bất kỳ đâu để hiện lại).
const Duration kCallChromeAutoHideDelay = Duration(seconds: 4);

/// Thời gian mờ dần khi lớp điều khiển ẩn/hiện.
const Duration kCallChromeFadeDuration = Duration(milliseconds: 200);

// ===== Bố cục 1:1 kiểu Zalo =====

/// Kích thước ô PiP (chính mình) nổi trên video người kia ở cuộc gọi 1:1.
const double kCallPipWidth = 104;
const double kCallPipHeight = 148;

/// Lề giữa ô PiP và mép khung hình khi nó bám vào một góc.
const double kCallPipMargin = 12;
