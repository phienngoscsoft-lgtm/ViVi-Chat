# Phase 0 — Research: Chia sẻ màn hình trong cuộc gọi

Ngày: 2026-07-21. Mọi quyết định dưới đây đã cô lập đủ để không còn NEEDS CLARIFICATION cho Phase 1.

## R1 — Capture & publish luồng chia sẻ (Web vs desktop)

**Decision**: Dùng track source `TrackSource.screenShareVideo` của LiveKit làm một luồng hình **tách khỏi camera**.
- **Web**: `room.localParticipant.setScreenShareEnabled(true)` → trình duyệt tự gọi `getDisplayMedia`, hiện hộp thoại chọn màn hình/cửa sổ/tab. Không cần UI chọn nguồn tự dựng.
- **Desktop (Windows/macOS)**: liệt kê nguồn bằng `desktopCapturer.getSources(types: [ScreenType, WindowType], thumbnailSize: ...)` (từ `flutter_webrtc` 1.4.0), người dùng chọn từ UI của app, rồi `setScreenShareEnabled(true, ScreenShareCaptureOptions(sourceId: source.id))`.

**Rationale**: LiveKit đã tách sẵn `screenShareVideo` khỏi `camera`, remote nhận được cả hai publication độc lập → không phải tự multiplex. `ScreenShareCaptureOptions(sourceId:)` đã có trong SDK 2.8.1 (`lib/src/track/options.dart:134`). `desktopCapturer` đã có `.thumbnail` (Uint8List JPEG), `.name`, `.id`, `.type` sẵn để dựng picker (`lib/src/desktop_capturer.dart`).

**Alternatives rejected**:
- Thay track camera bằng track share (tái dùng slot video): sai — sẽ mất camera khi share, và không tách được ô lớn/thumbnail. LiveKit khuyến nghị track riêng.
- Tự viết native capturer (platform channel): thừa — flutter_webrtc đã bọc sẵn cả Windows lẫn macOS.

## R2 — Phát hiện remote đang chia sẻ & chọn ô lớn

**Decision**: Với mỗi participant, duyệt `videoTrackPublications`; publication có `publication.source == TrackSource.screenShareVideo` (và không muted, có track) là luồng chia sẻ. `remoteParticipants()` hiện tại đang lấy `videoTrackPublications.first` — **phải sửa** để phân biệt camera vs screen-share, và bổ sung cờ `CallTileInfo.isScreenShare` + getter `remoteScreenShare()` trả ô (nếu có) đang chia sẻ.

**Rationale**: Nguồn sự thật về "ai đang chia sẻ" là track publication của LiveKit — mọi client (kể cả điện thoại) tự nhận được, không cần backend/signaling để biết. Bố cục presentation chỉ là hàm thuần của danh sách publication → deterministic, dễ test.

**Alternatives rejected**: Dựa vào một cờ do backend/Centrifugo phát — thừa một vòng mạng và có thể lệch với thực tế track; vi phạm nguyên tắc "ephemeral vs bền".

## R3 — Quy tắc "một người trình bày tại một thời điểm" (theo Zoom)

**Decision**: Cho phép **thay thế có xác nhận**. Khi người B bấm chia sẻ mà đang có người A chia sẻ (phát hiện qua R2):
1. Hiển thị hộp xác nhận cho B ("Đang có người chia sẻ. Thay thế?").
2. B đồng ý → B gửi **envelope `screen_share_takeover` (reliable)** qua kênh data channel 021 tới phòng.
3. Client của A nhận `screen_share_takeover` → nếu chính A đang chia sẻ thì gọi `stopScreenShare()`.
4. B `startScreenShare()`.

**Rationale**: Tái dùng đúng hạ tầng data channel versioned của feature 021 (envelope đã thiết kế mở rộng `type`) → không thêm kênh/backend. Ephemeral, không cần toàn vẹn lâu dài. Có "khoảng chồng lấn" rất ngắn (A chưa kịp dừng) nhưng bố cục presentation chỉ chọn **một** ô lớn (ưu tiên người mới nhất / theo thứ tự xác định) nên không hiển thị chồng chéo (SC-006).

**Alternatives rejected**:
- Chặn người mới cho tới khi người cũ dừng: người dùng đã chọn "theo Zoom" = thay thế; chặn kém linh hoạt hơn.
- Điều phối qua backend (host quyết): thừa cho quy mô ≤8 và trái nguyên tắc ephemeral.
- Không xác nhận, thay ngay: dễ "cướp trình bày" ngoài ý muốn.

## R4 — Bố cục "presentation" + override của người xem

**Decision**: Khi tồn tại một luồng share (local hoặc remote), UI mặc định chuyển sang bố cục presentation dựng trên `_SpeakerLayout` sẵn có: **ô lớn = track share**, mọi camera/avatar xuống dải thumbnail. Người xem vẫn dùng toggle `CallViewMode` (grid/speaker) hiện có để **override cục bộ** — thay đổi chỉ áp cho máy họ (state cục bộ, không phát đi).

**Rationale**: `_SpeakerLayout` đã có cấu trúc "1 ô lớn + thumbnail" (feature 021) → chỉ cần cho phép "ô lớn" nhận track share thay vì dominant speaker. `CallViewMode` đã là state cục bộ per-device (comment trong `call_state.dart`), khớp yêu cầu override không ảnh hưởng người khác.

**Alternatives rejected**: Ép mọi người khoá ở presentation — trái clarification "theo Zoom" (người xem đổi được). Viết layout presentation từ đầu — trùng lặp với `_SpeakerLayout`, vi phạm Nguyên tắc IV.

## R5 — Bật/đóng gói target desktop & quyền OS

**Decision**:
- **Runner desktop đã scaffold sẵn** (`windows/`, `macos/`, `linux/` tồn tại; feature 019/020 đã bật desktop cho pdf/office preview). Không dựng target từ đầu.
- **macOS**: thêm entitlement cho hardened runtime nếu thiếu — camera (`com.apple.security.device.camera`), microphone (`com.apple.security.device.audio-input`); quyền **Screen Recording** là TCC ở cấp hệ thống, xin lần đầu khi capture. App phải bắt trường hợp chưa cấp → hướng dẫn mở *System Settings › Privacy & Security › Screen Recording* (FR-009), không thất bại im lặng.
- **Windows**: không có quyền hệ thống đặc biệt cho screen capture; chỉ cần capturer của flutter_webrtc hoạt động.
- Đóng gói/ký ứng dụng để phân phối là việc vận hành nằm **ngoài phạm vi call thuần** — ghi nhận là cột mốc kèm theo, không chặn US1 (Web).

**Rationale**: Vì runner đã có, rủi ro "phình phạm vi desktop" (cảnh báo GĐ4 trong call-upgrade-plan) giảm mạnh; phần còn lại là entitlement + kiểm thử build.

**Alternatives rejected**: Chỉ "web trên desktop" (D1 từng cân nhắc) — người dùng đã chốt desktop native + cả Windows/macOS.

## R6 — Guard nền tảng cho nút chia sẻ

**Decision**: Nút "Chia sẻ màn hình" hiện khi `kIsWeb || defaultTargetPlatform ∈ {windows, macOS, linux}`; ẩn trên Android/iOS. Mọi nền tảng vẫn **xem** được (không guard phần render track share).

**Rationale**: `call_controls.dart` đã dùng `kIsWeb` để bật/tắt nút (vd nút lật camera chỉ mobile). Thêm nhánh desktop bằng `defaultTargetPlatform` từ `package:flutter/foundation.dart`. Nhất quán pattern hiện có.

**Alternatives rejected**: Kiểm tra khả năng capture runtime rồi mới hiện nút — phức tạp thừa; guard theo nền tảng đủ và rõ ràng, dễ test.

## R7 — Băng thông & giới hạn

**Decision**: Giữ `maxParticipants = 8`. Screen share ~1 Mbps/luồng, cộng camera hiện có, ở 1 node LiveKit self-host quy mô ≤8 là chấp nhận được (đã ghi trong bảng rủi ro call-upgrade-plan). Dùng `ScreenShareCaptureOptions` mặc định (không ép maxFrameRate cao); có thể giới hạn frame-rate qua option nếu thử nghiệm thấy nặng.

**Rationale**: Không nâng giới hạn người là ràng buộc cứng (FR-011). Chia sẻ chỉ thêm một luồng của **một** người trình bày tại một thời điểm (R3) → tải tăng có kiểm soát.

**Alternatives rejected**: Bật simulcast/đổi codec cho share — tối ưu hoá chưa cần ở quy mô này (Nguyên tắc IV).
