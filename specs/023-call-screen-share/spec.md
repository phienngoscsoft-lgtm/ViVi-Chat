# Feature Specification: Chia sẻ màn hình trong cuộc gọi

**Feature Branch**: `023-call-screen-share`

**Created**: 2026-07-21

**Status**: Draft

**Input**: Giai đoạn 4 của [docs-app-chat/call-upgrade-plan.md](../../docs-app-chat/call-upgrade-plan.md): người dùng trên **Web** và **App desktop native (Windows/macOS)** chia sẻ toàn màn hình / một cửa sổ / một tab; **mọi thiết bị** (kể cả mobile Android/iOS) đều **xem được** nhưng **mobile không chia sẻ được**. Khi có người chia sẻ, cuộc gọi tự chuyển sang bố cục "trình bày" (track chia sẻ ở ô lớn, camera mọi người thu nhỏ), tận dụng bố cục gallery/active-speaker của feature 021. Quyết định D1: desktop = app native, không phải web-trên-desktop.

## Clarifications

### Session 2026-07-21

- Q: Phạm vi nền tảng chia sẻ màn hình trong đợt này? → A: **Cả ba** — Web + macOS desktop + Windows desktop.
- Q: Khi đã có người đang chia sẻ mà người khác bấm chia sẻ thì xử lý thế nào? → A: **Theo Zoom** — người mới **thay thế** người đang chia sẻ, có bước **xác nhận** ("đang có người chia sẻ, thay thế?") trước khi thay.
- Q: Khi có người chia sẻ, người xem có được tự đổi bố cục không? → A: **Theo Zoom** — tự chuyển sang bố cục trình bày làm mặc định, nhưng **người xem đổi được** về lưới/người-nói tuỳ ý (override cục bộ, không ảnh hưởng người khác).
- Q: Đợt này có chia sẻ kèm âm thanh hệ thống/tab không? → A: **Chỉ hình, không audio** (chia sẻ audio để đợt sau).

## Bối cảnh

Tính năng gọi hiện có hỗ trợ 1-1 và nhóm tối đa 8 người trên một hạ tầng media self-host. Feature 021 đã bổ sung bố cục động (chế độ lưới ⇄ chế độ người nói, làm nổi bật người đang nói). Hiện cuộc gọi **chưa có** cách chia sẻ nội dung màn hình — điều thiết yếu cho họp/trình bày (trình chiếu slide, demo, review tài liệu chung).

Feature này cho phép người ngồi máy tính (Web hoặc app desktop) chia sẻ màn hình / cửa sổ / tab, và **mọi người trong cuộc gọi — kể cả người dùng điện thoại — đều xem được** nội dung chia sẻ. Người dùng điện thoại **không** khởi tạo chia sẻ (giả định người trình bày luôn ngồi máy tính).

Ràng buộc giữ nguyên: **1 node media self-host, nhóm ≤ 8 người, không nâng giới hạn số người**. Chia sẻ màn hình là một luồng hình bổ sung tách khỏi camera, không thay thế camera.

## User Scenarios & Testing *(mandatory)*

### User Story 1 - Chia sẻ màn hình từ Web và mọi người cùng xem (Priority: P1)

Trong một cuộc gọi đang diễn ra, người dùng trên trình duyệt Web muốn trình bày nội dung màn hình của họ. Họ bấm nút "Chia sẻ màn hình"; trình duyệt hiện hộp thoại chọn nguồn (toàn màn hình / một cửa sổ / một tab) do hệ điều hành/trình duyệt cung cấp. Sau khi chọn và cho phép, luồng chia sẻ được phát vào cuộc gọi. Mọi người trong cuộc gọi — trên Web, desktop, và **cả điện thoại Android/iOS** — thấy giao diện tự chuyển sang bố cục "trình bày": nội dung chia sẻ chiếm ô lớn, camera của mọi người thu nhỏ thành dải thumbnail. Người trình bày bấm "Dừng chia sẻ" (hoặc dừng từ thanh của trình duyệt) để kết thúc; giao diện mọi người quay lại bố cục trước đó.

**Why this priority**: Đây là phần MVP mang lại toàn bộ giá trị cốt lõi "trình bày trong cuộc gọi" với công sức thấp nhất (Web gần như cắm-là-chạy, không cần dựng target desktop). Chia sẻ được từ Web + mọi thiết bị xem được đã là một sản phẩm hoàn chỉnh, dùng được ngay.

**Independent Test**: Mở cuộc gọi giữa một máy tính (Web) và một điện thoại. Máy tính bấm "Chia sẻ màn hình", chọn một cửa sổ → điện thoại thấy nội dung cửa sổ đó ở ô lớn và camera mọi người xuống thumbnail. Máy tính bấm "Dừng chia sẻ" → cả hai quay lại bố cục thường. Không cần bất kỳ phần nào của US2/US3.

**Acceptance Scenarios**:

1. **Given** một cuộc gọi có ≥2 người và người A đang dùng Web, **When** A bấm "Chia sẻ màn hình" và chọn một nguồn hợp lệ, **Then** luồng chia sẻ của A xuất hiện ở ô lớn trên màn hình của tất cả người tham gia và camera mọi người chuyển xuống dải thumbnail.
2. **Given** người A đang chia sẻ, **When** một người tham gia đang dùng **điện thoại** nhìn màn hình, **Then** họ thấy được nội dung chia sẻ của A ở ô lớn (chỉ xem, không có nút chia sẻ).
3. **Given** người A đang chia sẻ, **When** A bấm "Dừng chia sẻ" trong ứng dụng **hoặc** dừng qua thanh điều khiển của trình duyệt, **Then** luồng chia sẻ kết thúc và giao diện của mọi người quay lại bố cục trước khi chia sẻ.
4. **Given** người A mở hộp thoại chọn nguồn của trình duyệt, **When** A bấm "Huỷ" mà không chọn nguồn, **Then** không có chia sẻ nào bắt đầu và cuộc gọi giữ nguyên trạng thái.
5. **Given** người A đang chia sẻ, **When** A **rời cuộc gọi** hoặc mất kết nối, **Then** luồng chia sẻ tự kết thúc và mọi người quay lại bố cục thường.

---

### User Story 2 - Chia sẻ màn hình từ App desktop native (Windows/macOS) với UI chọn nguồn (Priority: P2)

Người dùng cài **app desktop native (Windows hoặc macOS)** muốn chia sẻ như trên Web, nhưng vì môi trường desktop không tự cung cấp hộp thoại chọn nguồn như trình duyệt, ứng dụng phải tự hiển thị **danh sách nguồn** (các màn hình và cửa sổ đang mở, kèm ảnh thu nhỏ) để người dùng chọn. Trên macOS, trước lần chia sẻ đầu tiên ứng dụng hướng dẫn người dùng cấp quyền **Ghi màn hình (Screen Recording)** của hệ điều hành; nếu chưa được cấp, ứng dụng hiển thị hướng dẫn mở phần cài đặt hệ thống thay vì im lặng thất bại.

**Why this priority**: Mang lại trải nghiệm chia sẻ cho người dùng app cài riêng (không phụ thuộc trình duyệt), nhưng phụ thuộc việc bật target desktop (cả Windows lẫn macOS) cho ứng dụng và xử lý quyền OS — công sức và rủi ro cao hơn US1, nên xếp sau và có thể tách thành cột mốc nền tảng riêng.

**Independent Test**: Trên app desktop (Windows hoặc macOS đã cấp quyền Ghi màn hình), mở cuộc gọi với một thiết bị khác, bấm "Chia sẻ màn hình" → ứng dụng hiện danh sách màn hình/cửa sổ kèm ảnh thu nhỏ; chọn một mục → thiết bị kia thấy nội dung đó ở ô lớn. Dừng chia sẻ → quay lại bố cục thường.

**Acceptance Scenarios**:

1. **Given** người A dùng app desktop (Windows/macOS) đủ điều kiện chia sẻ, **When** A bấm "Chia sẻ màn hình", **Then** ứng dụng hiển thị danh sách các màn hình và cửa sổ đang mở kèm ảnh thu nhỏ để chọn.
2. **Given** danh sách nguồn đang hiển thị, **When** A chọn một màn hình hoặc cửa sổ, **Then** luồng chia sẻ nguồn đó bắt đầu và mọi người thấy nó ở ô lớn (giống US1).
3. **Given** người A trên **macOS chưa** cấp quyền Ghi màn hình cho ứng dụng, **When** A bấm "Chia sẻ màn hình", **Then** ứng dụng hiển thị hướng dẫn cách cấp quyền trong cài đặt hệ thống và không thất bại im lặng.
4. **Given** danh sách nguồn đang hiển thị, **When** A đóng danh sách mà không chọn, **Then** không có chia sẻ nào bắt đầu.

---

### User Story 3 - Quản lý một người trình bày tại một thời điểm (Priority: P3)

Để tránh hỗn loạn khi nhiều người cùng muốn chia sẻ, cuộc gọi cho phép **một người chia sẻ tại một thời điểm** (theo Zoom). Khi một người đang chia sẻ, người khác thấy được đang có người trình bày; nếu họ bấm chia sẻ, hệ thống hiển thị **bước xác nhận** ("đang có người chia sẻ, thay thế?") — nếu đồng ý thì luồng của người trước tự dừng và luồng mới lên thay, không hiển thị chồng chéo.

**Why this priority**: Là lớp hoàn thiện trải nghiệm nhóm; US1/US2 vẫn dùng được mà không cần phần này (trường hợp một người trình bày là phổ biến nhất), nên xếp cuối.

**Independent Test**: Trong cuộc gọi ≥3 người, người A đang chia sẻ; người B bấm chia sẻ → B nhận cảnh báo xác nhận; B đồng ý → chia sẻ của A tự dừng, chia sẻ của B lên ô lớn; giao diện chỉ có một luồng chia sẻ, không chồng chéo.

**Acceptance Scenarios**:

1. **Given** người A đang chia sẻ, **When** người B nhìn thanh điều khiển, **Then** B thấy trạng thái "đang có người chia sẻ" (biết rằng đang có người trình bày).
2. **Given** người A đang chia sẻ, **When** người B bấm chia sẻ, **Then** B nhận thông báo xác nhận rằng việc này sẽ thay thế người đang chia sẻ.
3. **Given** B đã xác nhận thay thế, **When** chia sẻ của B bắt đầu, **Then** luồng của A tự dừng và chỉ luồng của B hiển thị ở ô lớn cho mọi người.
4. **Given** một luồng chia sẻ vừa được thay thế/kết thúc, **When** giao diện cập nhật, **Then** không còn tàn dư của luồng cũ ở bất kỳ thiết bị nào.

---

### Edge Cases

- **Chia sẻ đúng cửa sổ của chính ứng dụng cuộc gọi** → có thể gây hiệu ứng "gương lồng gương"; chấp nhận được, không cần chặn trong đợt này.
- **Người trình bày đổi độ phân giải/kích thước cửa sổ** giữa lúc chia sẻ → ô lớn phải co giãn theo, không méo/cắt nội dung.
- **Người xem trên điện thoại xoay máy** → bố cục trình bày vẫn giữ nội dung chia sẻ nổi bật.
- **Chỉ có người trình bày và không ai bật camera** → bố cục trình bày vẫn hiển thị đúng (ô lớn là nội dung chia sẻ, thumbnail có thể là avatar).
- **Mạng yếu ở phía người xem** → hành vi suy giảm do hạ tầng media, không thuộc phạm vi kiểm soát của feature; luồng chia sẻ ưu tiên hiển thị rõ khi có thể.
- **Người trình bày cúp máy đột ngột / app bị hệ điều hành kết thúc** → luồng chia sẻ phải được dọn để mọi người không kẹt ở bố cục trình bày.
- **Người dùng thu hồi quyền Ghi màn hình (macOS) giữa chừng** → lần chia sẻ tiếp theo phải quay lại luồng xin quyền.

## Requirements *(mandatory)*

### Functional Requirements

- **FR-001**: Người dùng trên **Web** MUST bắt đầu được một phiên chia sẻ màn hình từ trong cuộc gọi, chọn nguồn là toàn màn hình / một cửa sổ / một tab qua hộp thoại của trình duyệt.
- **FR-002**: Người dùng trên **app desktop native (Windows và macOS)** MUST bắt đầu được một phiên chia sẻ, với **UI chọn nguồn trong ứng dụng** liệt kê các màn hình và cửa sổ kèm ảnh thu nhỏ.
- **FR-003**: **Mọi người tham gia trên mọi nền tảng** (Web, desktop, Android, iOS) MUST xem được luồng chia sẻ của người khác.
- **FR-004**: Nút "Chia sẻ màn hình" MUST chỉ hiển thị trên các nền tảng có khả năng chia sẻ (Web và desktop); MUST bị ẩn trên Android và iOS.
- **FR-005**: Khi có một người đang chia sẻ, giao diện cuộc gọi MUST tự chuyển sang **bố cục trình bày** — luồng chia sẻ ở ô lớn, camera của mọi người thu nhỏ thành dải thumbnail — trên mọi thiết bị.
- **FR-005a**: Mỗi người xem MUST tự đổi được về chế độ lưới / người-nói khi đang có chia sẻ (override cục bộ theo Zoom); thay đổi này chỉ áp cho thiết bị của họ, không ảnh hưởng người khác.
- **FR-006**: Khi phiên chia sẻ kết thúc (người trình bày chủ động dừng, rời cuộc gọi, hoặc mất kết nối), giao diện của mọi người MUST tự quay lại bố cục trước đó.
- **FR-007**: Người trình bày MUST dừng được phiên chia sẻ từ trong ứng dụng; trên Web, việc dừng qua thanh điều khiển của trình duyệt cũng MUST kết thúc phiên và đồng bộ về ứng dụng.
- **FR-008**: Luồng chia sẻ màn hình MUST tách biệt với luồng camera — người trình bày vẫn có thể giữ camera bật/tắt độc lập trong khi chia sẻ.
- **FR-009**: Trên app desktop macOS, khi quyền **Ghi màn hình** chưa được cấp, ứng dụng MUST hướng dẫn người dùng cấp quyền thay vì thất bại im lặng.
- **FR-010**: Hệ thống MUST đảm bảo **một người trình bày tại một thời điểm** (theo Zoom): khi đã có người chia sẻ, người bấm chia sẻ tiếp theo MUST nhận **bước xác nhận** rằng sẽ thay thế người đang chia sẻ; khi xác nhận, luồng của người trước tự dừng và chỉ một luồng chia sẻ hiển thị.
- **FR-011**: Việc chia sẻ màn hình MUST **không nâng** giới hạn 8 người của cuộc gọi và MUST không thay đổi luồng khởi tạo/vòng đời cuộc gọi hiện có.
- **FR-012**: Người dùng đang chia sẻ MUST thấy chỉ báo rõ ràng rằng màn hình của họ đang được chia sẻ.

### Key Entities

- **Phiên chia sẻ màn hình (Screen-share session)**: Một luồng hình do một người tham gia phát vào cuộc gọi tại một thời điểm; thuộc tính gồm người trình bày, trạng thái đang hoạt động, và tính ephemeral (chỉ tồn tại trong phiên gọi, không lưu trữ). Quan hệ: gắn với một cuộc gọi và một người tham gia; tối đa một phiên hoạt động mỗi cuộc gọi.

## Success Criteria *(mandatory)*

### Measurable Outcomes

- **SC-001**: Người dùng Web bắt đầu chia sẻ màn hình chỉ với **một hành động** (một nút) trước khi hộp thoại chọn nguồn của trình duyệt hiện ra.
- **SC-002**: Sau khi người trình bày chọn nguồn, **100% người tham gia** — bao gồm người dùng điện thoại — thấy nội dung chia sẻ ở ô lớn trong vòng **≤ 3 giây**.
- **SC-003**: Khi người trình bày dừng chia sẻ, **100% người tham gia** quay lại bố cục thường trong vòng **≤ 3 giây**, không còn tàn dư luồng chia sẻ.
- **SC-004**: Nút "Chia sẻ màn hình" **không xuất hiện** trên Android/iOS trong **100%** trường hợp, nhưng người dùng các thiết bị này **xem được** mọi luồng chia sẻ.
- **SC-005**: Trên app desktop macOS chưa cấp quyền, **100%** lần bấm chia sẻ dẫn tới hướng dẫn cấp quyền rõ ràng (không có lần nào thất bại im lặng).
- **SC-006**: Trong mọi thử nghiệm nhóm, **không bao giờ** có quá một luồng chia sẻ hiển thị đồng thời ở ô lớn.

## Assumptions

- **Nền tảng chia sẻ đợt này** (đã chốt): Web (US1, P1) + **macOS và Windows** desktop (US2, P2). Mobile Android/iOS chỉ xem.
- **Bật target desktop** cho ứng dụng (điều kiện tiên quyết của US2) — cần **cả Windows lẫn macOS** — được xem như một **cột mốc nền tảng riêng** đi kèm feature này; nó ảnh hưởng build/đóng gói/ký ứng dụng và sẽ được làm rõ ở bước kế hoạch. US1 (Web) **không** phụ thuộc cột mốc này và có thể hoàn thành độc lập.
- **Chỉ chia sẻ hình, không chia sẻ âm thanh hệ thống** trong đợt này (chia sẻ audio của tab/màn hình là nice-to-have, để sau).
- **Quy tắc "một người trình bày"** (theo Zoom, đã chốt): người mới bấm chia sẻ nhận bước xác nhận rồi **thay thế** người đang chia sẻ.
- **Override bố cục** (theo Zoom, đã chốt): auto chuyển bố cục trình bày, nhưng người xem đổi được về lưới/người-nói cục bộ.
- **Tái dùng bố cục trình bày** dựa trên chế độ "người nói" đã có ở feature 021 (ô lớn + dải thumbnail), không dựng lại từ đầu.
- **Không lưu trữ**: phiên chia sẻ là ephemeral, không ghi hình, không lưu DB.
- Người trình bày luôn ngồi máy tính; người dùng điện thoại chỉ đóng vai người xem.

## Dependencies

- **Feature 021** (bố cục động / chế độ người nói) là nền tảng UI cho bố cục trình bày.
- Hạ tầng media self-host hiện có (1 node) hỗ trợ thêm một luồng hình chia sẻ song song ở quy mô ≤ 8 người.
- **Cột mốc "bật target desktop"** cho US2 (**Windows + macOS**): ảnh hưởng cấu hình build/đóng gói/ký ứng dụng của toàn dự án — sẽ được đánh giá ở bước kế hoạch.
