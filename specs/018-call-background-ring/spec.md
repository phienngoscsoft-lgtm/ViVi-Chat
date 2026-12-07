# Feature Specification: Đổ chuông cuộc gọi khi app không mở (Android)

**Feature Branch**: `018-call-background-ring`

**Created**: 2026-07-17

**Status**: Draft

**Input**: User description: "Đổ chuông cuộc gọi khi app không mở (background/bị kill) — giai đoạn 2 của tính năng gọi LiveKit (017). Phạm vi: Android trước. Backend gửi FCM data message độ ưu tiên cao khi tạo cuộc gọi (tận dụng hạ tầng notification/ + device_tokens + Outbox sẵn có), kèm push hủy chuông khi cancel/decline/timeout để tránh chuông ma. Android hiển thị màn hình cuộc gọi đến native khi app kill/background (full-screen incoming call UI, ví dụ qua package flutter_callkit_incoming), bấm nghe → mở app → join call qua luồng accept hiện có. Client dedupe chuông theo callId khi nhận cả push lẫn sự kiện call.invite qua Centrifugo lúc foreground. Ngoài phạm vi: iOS CallKit/PushKit VoIP push (cần tài khoản Apple Developer trả phí — để giai đoạn sau), ghi âm cuộc gọi, screen share, Web Push."

## User Scenarios & Testing *(mandatory)*

### User Story 1 - Nhận cuộc gọi khi app không mở (Priority: P1)

Bảo dùng điện thoại Android, đã thoát app chat (app bị kill hoặc chạy nền, màn hình có thể đang khóa). An gọi thoại cho Bảo. Điện thoại của Bảo đổ chuông và hiển thị màn hình cuộc gọi đến toàn màn hình như một cuộc gọi điện thoại thông thường: avatar/tên An, loại cuộc gọi (thoại/video), nút Nghe và Từ chối. Bảo bấm Nghe → app mở lên, vào thẳng cuộc đàm thoại với An. Bảo bấm Từ chối → chuông tắt, An thấy cuộc gọi bị từ chối.

**Why this priority**: Đây là toàn bộ lý do tồn tại của giai đoạn 2 — hiện tại (017) cuộc gọi chỉ đổ chuông khi app đang mở, nghĩa là hầu hết cuộc gọi thực tế sẽ bị nhỡ. Không có story này thì tính năng gọi gần như không dùng được như một app gọi điện thật.

**Independent Test**: Kill app trên máy Android thật, gọi từ máy khác (hoặc Chrome) → máy Android đổ chuông với UI cuộc gọi đến native; bấm Nghe vào được đàm thoại hai chiều; bấm Từ chối thì bên gọi nhận trạng thái từ chối.

**Acceptance Scenarios**:

1. **Given** app trên máy Bảo bị kill, **When** An bắt đầu gọi thoại cho Bảo, **Then** trong vòng vài giây máy Bảo đổ chuông + rung và hiển thị màn hình cuộc gọi đến toàn màn hình với tên/avatar An và nhãn "Cuộc gọi thoại".
2. **Given** màn hình cuộc gọi đến đang hiển thị trên máy khóa, **When** Bảo bấm Nghe, **Then** app mở, tham gia cuộc gọi qua luồng chấp nhận hiện có và hai bên nghe được nhau.
3. **Given** màn hình cuộc gọi đến đang hiển thị, **When** Bảo bấm Từ chối, **Then** chuông tắt ngay, cuộc gọi kết thúc với kết cục "bị từ chối" và An nhận được thông báo tương ứng.
4. **Given** app chạy nền (không bị kill), **When** có cuộc gọi đến, **Then** hành vi giống hệt trường hợp app bị kill (đổ chuông native).
5. **Given** cuộc gọi video đến, **When** màn hình cuộc gọi đến hiển thị, **Then** ghi rõ loại "Cuộc gọi video" để Bảo biết trước khi nghe.

---

### User Story 2 - Chuông dừng đúng lúc, không chuông ma (Priority: P2)

An gọi cho Bảo rồi đổi ý bấm hủy sau 3 giây. Máy Bảo (app không mở) vừa bắt đầu đổ chuông thì tắt ngay, không để chuông kêu vô nghĩa. Tương tự khi cuộc gọi hết hạn đổ chuông (60s), hoặc khi Bảo đã nghe/từ chối trên một thiết bị khác — mọi thiết bị còn lại đều tắt chuông.

**Why this priority**: Chuông ma (chuông tiếp tục kêu khi cuộc gọi đã không còn) là lỗi trải nghiệm nghiêm trọng nhất của push-based ringing — gây nhấc máy hụt và mất niềm tin. Bắt buộc phải có ngay sau P1 mới dám phát hành.

**Independent Test**: Gọi rồi hủy sau 2–3 giây khi máy nhận app bị kill → UI cuộc gọi đến trên máy nhận tự đóng trong ≤ 3 giây; lặp lại với timeout 60s và với nghe-trên-thiết-bị-khác.

**Acceptance Scenarios**:

1. **Given** máy Bảo đang đổ chuông native (app không mở), **When** An bấm hủy cuộc gọi, **Then** UI cuộc gọi đến trên máy Bảo đóng và chuông tắt trong vòng 3 giây.
2. **Given** máy Bảo đang đổ chuông native, **When** hết 60 giây không ai trả lời, **Then** chuông tự tắt, cuộc gọi ghi nhận là nhỡ và Bảo thấy thông báo cuộc gọi nhỡ.
3. **Given** Bảo đăng nhập trên 2 thiết bị Android và cả 2 đang đổ chuông, **When** Bảo nghe trên thiết bị thứ nhất, **Then** thiết bị thứ hai tắt chuông ngay.
4. **Given** tín hiệu mời gọi tới thiết bị chậm (mạng kém) và cuộc gọi đã kết thúc trước đó, **When** thiết bị nhận được tín hiệu muộn, **Then** thiết bị KHÔNG đổ chuông (kiểm tra hiệu lực cuộc gọi trước khi hiển thị).

---

### User Story 3 - Không chuông đôi khi app đang mở (Priority: P3)

Bảo đang dùng app (foreground) thì An gọi. Bảo chỉ thấy MỘT lời mời cuộc gọi (overlay trong app như 017) và MỘT nguồn chuông — dù hệ thống có thể gửi song song cả tín hiệu đẩy lẫn sự kiện realtime cho cùng cuộc gọi.

**Why this priority**: Bảo vệ trải nghiệm đã có của 017 khi bổ sung kênh push song song. Ít nghiêm trọng hơn P1/P2 vì chỉ ảnh hưởng thẩm mỹ/khó chịu, không làm mất cuộc gọi.

**Independent Test**: App foreground, nhận cuộc gọi 10 lần liên tiếp → mỗi lần chỉ có 1 overlay + 1 chuông; không có notification cuộc gọi đến trùng lặp.

**Acceptance Scenarios**:

1. **Given** app đang foreground và nhận được cả tín hiệu đẩy lẫn sự kiện realtime cho cùng một cuộc gọi, **When** xử lý hiển thị, **Then** chỉ một UI mời gọi và một nguồn chuông hoạt động (theo callId).
2. **Given** app foreground đã hiển thị overlay mời gọi trong app, **When** tín hiệu đẩy tới sau, **Then** không xuất hiện thêm màn hình cuộc gọi native chồng lên.

---

### Edge Cases

- Push tới khi cuộc gọi đã kết thúc (mạng chậm, thiết bị offline lúc gọi rồi online lại): thiết bị phải xác minh cuộc gọi còn hiệu lực trước khi đổ chuông; tín hiệu mời gọi quá hạn bị bỏ qua im lặng.
- Thiết bị tắt máy / mất mạng trong lúc được gọi: khi mở lại không đổ chuông muộn; cuộc gọi nhỡ hiển thị qua tin nhắn lịch sử (đã có từ 017) và thông báo đẩy tin nhắn hiện có.
- User từ chối quyền thông báo hoặc quyền hiển thị toàn màn hình (Android 14+ siết full-screen intent): degrade thành thông báo chuông dạng heads-up; nếu cả thông báo bị tắt thì chấp nhận không đổ chuông được (giới hạn nền tảng), cuộc gọi vẫn ghi nhận nhỡ.
- App bị user "force stop" trong Settings: Android không giao push cho app bị force stop — chấp nhận như giới hạn nền tảng, không xử lý.
- Token thiết bị hết hạn/không hợp lệ: hệ thống dọn token chết theo cơ chế hiện có của hạ tầng thông báo đẩy; cuộc gọi không lỗi vì push thất bại (đổ chuông realtime vẫn chạy nếu app mở).
- Bấm Nghe nhưng khi app mở xong cuộc gọi vừa kết thúc (người gọi hủy đúng lúc đó): app hiển thị thông báo "Cuộc gọi đã kết thúc" thay vì màn hình gọi trống.
- Bấm Nghe khi app chưa đăng nhập/phiên hết hạn: đưa về màn hình đăng nhập, không crash; cuộc gọi ghi nhận nhỡ nếu quá hạn.
- Hai cuộc gọi đến gần như đồng thời từ 2 hội thoại khác nhau: thiết bị chỉ đổ chuông cuộc thứ nhất; cuộc thứ hai bị đánh dấu bận theo quy tắc 017 (backend đã xử lý).

## Requirements *(mandatory)*

### Functional Requirements

- **FR-001**: Khi một cuộc gọi được tạo, hệ thống MUST gửi tín hiệu đẩy đánh thức tới mọi thiết bị Android đã đăng ký của từng người được mời (trừ người đang bận — nhất quán với quy tắc mời của 017), độc lập với việc app trên thiết bị đó đang mở hay không.
- **FR-002**: Thiết bị Android nhận tín hiệu mời gọi khi app không ở foreground MUST hiển thị UI cuộc gọi đến chuẩn hệ thống (toàn màn hình khi máy khóa, heads-up khi đang dùng máy) gồm: tên + avatar người gọi, loại cuộc gọi (thoại/video), nút Nghe, nút Từ chối, kèm chuông và rung tôn trọng chế độ im lặng/Không làm phiền của hệ thống.
- **FR-003**: Trước khi đổ chuông từ tín hiệu đẩy, thiết bị MUST xác minh cuộc gọi còn hiệu lực (còn ở trạng thái đổ chuông); tín hiệu quá hạn hoặc thuộc cuộc gọi đã kết thúc bị bỏ qua.
- **FR-004**: Bấm Nghe MUST mở app (kể cả khởi động nguội), tham gia cuộc gọi qua luồng chấp nhận của 017 và vào màn hình đàm thoại; nếu thiếu quyền micro/camera thì xin quyền trước khi nối media (FR-019 của 017 áp dụng nguyên).
- **FR-005**: Bấm Từ chối MUST kết thúc lời mời như luồng từ chối của 017 (người gọi nhận trạng thái từ chối) và tắt chuông trên mọi thiết bị của người được gọi.
- **FR-006**: Khi cuộc gọi rời trạng thái đổ chuông vì bất kỳ lý do gì (người gọi hủy, hết hạn 60s, người được gọi nghe/từ chối ở thiết bị khác, người được gọi trở thành bận), hệ thống MUST gửi tín hiệu dừng chuông tới các thiết bị liên quan và UI cuộc gọi đến native MUST đóng trong vòng 3 giây.
- **FR-007**: Khi app ở foreground, mỗi cuộc gọi đến chỉ được phép có MỘT nguồn đổ chuông và MỘT UI mời gọi (dedupe theo mã cuộc gọi giữa kênh đẩy và kênh realtime); UI trong app (overlay 017) được ưu tiên.
- **FR-008**: Tín hiệu mời gọi qua kênh đẩy MUST được gửi với độ ưu tiên cao nhất nền tảng cho phép để đánh thức thiết bị ở chế độ nghỉ (Doze), và KHÔNG chứa nội dung nhạy cảm ngoài mức cần hiển thị (tên người gọi, loại cuộc gọi, mã cuộc gọi).
- **FR-009**: Nếu thiết bị không được cấp quyền hiển thị toàn màn hình hoặc quyền thông báo, hệ thống MUST degrade còn thông báo thường có hành động Nghe/Từ chối (nếu được phép) thay vì im lặng bỏ qua; app SHOULD hướng dẫn bật quyền cần thiết ở lần mở kế tiếp sau một cuộc gọi nhỡ vì thiếu quyền.
- **FR-010**: Hành vi ghi nhận cuộc gọi (nhỡ/từ chối/hủy, tin nhắn lịch sử, thông báo cuộc gọi nhỡ qua kênh thông báo tin nhắn hiện có) giữ nguyên như 017 — giai đoạn này KHÔNG thay đổi vòng đời cuộc gọi phía máy chủ, chỉ bổ sung kênh báo chuông.

### Key Entities

- **Tín hiệu mời gọi (call push)**: sự kiện đẩy phát sinh khi tạo cuộc gọi; mang mã cuộc gọi, hội thoại, loại cuộc gọi, thông tin người gọi, thời điểm phát. Tồn tại tức thời, không lưu lâu dài ngoài cơ chế outbox/audit hiện có.
- **Tín hiệu dừng chuông (call push cancel)**: sự kiện đẩy phát sinh khi cuộc gọi rời trạng thái đổ chuông; mang mã cuộc gọi và lý do (hủy/hết hạn/đã trả lời nơi khác/từ chối).
- **Thiết bị đăng ký nhận đẩy**: tái sử dụng danh bạ token thiết bị hiện có của hạ tầng thông báo (không tạo mới); mỗi user có 0..n thiết bị Android.

## Success Criteria *(mandatory)*

### Measurable Outcomes

- **SC-001**: Với app bị kill và thiết bị online, ≥ 95% cuộc gọi đến làm máy đổ chuông trong vòng 5 giây kể từ khi người gọi bấm gọi (đo trên mạng WiFi/4G bình thường).
- **SC-002**: 100% trường hợp người gọi hủy/hết hạn/trả lời nơi khác làm UI cuộc gọi đến trên các thiết bị còn lại đóng trong ≤ 3 giây (không chuông ma) trong bộ smoke test 10 lần.
- **SC-003**: Bấm Nghe từ màn hình khóa với app bị kill → nghe được đối phương trong ≤ 8 giây (bao gồm khởi động nguội app).
- **SC-004**: App foreground: 10/10 cuộc gọi đến liên tiếp chỉ tạo đúng 1 UI mời gọi + 1 nguồn chuông mỗi cuộc.
- **SC-005**: Tín hiệu đẩy tới muộn sau khi cuộc gọi kết thúc không bao giờ tạo ra chuông (0 trường hợp trong smoke test giả lập trễ mạng).

## Assumptions

- Thiết bị Android mục tiêu có Google Play Services (nhận được thông báo đẩy FCM); các bản Android không Google Services nằm ngoài phạm vi.
- Hạ tầng thông báo đẩy hiện có của app (đăng ký token thiết bị, gửi qua outbox, dọn token chết) hoạt động đúng và được tái sử dụng — giai đoạn này không xây lại.
- Người dùng đã cấp quyền thông báo trong onboarding hiện có; quyền "hiển thị toàn màn hình" (Android 14+) sẽ được xin thêm khi kích hoạt tính năng gọi.
- Vòng đời cuộc gọi phía máy chủ (trạng thái, timeout 60s, busy, tin nhắn lịch sử) giữ nguyên từ 017; tính năng này chỉ bổ sung kênh báo chuông mới, không đổi nguồn sự thật.
- App bị user force-stop hoặc bị OEM diệt nền quá tay (một số máy Trung Quốc) có thể không nhận push — chấp nhận như giới hạn nền tảng, xử lý best-effort.
- **Ngoài phạm vi**: iOS (CallKit/PushKit cần tài khoản Apple Developer trả phí — giai đoạn sau), Web Push cho cuộc gọi, ghi âm cuộc gọi, chia sẻ màn hình.
