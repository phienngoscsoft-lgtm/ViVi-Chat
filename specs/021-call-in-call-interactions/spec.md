# Feature Specification: Nâng cấp tương tác trong cuộc gọi

**Feature Branch**: `021-call-in-call-interactions`

**Created**: 2026-07-21

**Status**: Draft

**Input**: Gộp Giai đoạn 0+1+2 của [docs-app-chat/call-upgrade-plan.md](../../docs-app-chat/call-upgrade-plan.md): (0) hạ tầng kênh sự kiện tức thời trong cuộc gọi + dọn nợ log chẩn đoán; (1) reactions emoji + giơ tay; (2) gallery view động + active speaker.

## Clarifications

### Session 2026-07-21

- Q: Khi vừa mở màn hình cuộc gọi, bắt đầu ở chế độ hiển thị nào? → A: Chế độ **lưới** (grid) làm mặc định; người dùng chuyển sang chế độ người nói khi muốn (không ghi nhớ giữa các cuộc).
- Q: Active speaker làm nổi bật bao nhiêu người cùng lúc? → A: Làm nổi bật **tất cả người đang nói** cùng lúc (viền sáng nhiều ô nếu nhiều người cùng nói); ở chế độ người nói, ô lớn là người nói nổi trội nhất.
- Q: Danh sách người giơ tay hiển thị thế nào? → A: **Badge ✋ trên ô + một panel/sheet liệt kê** người đang giơ tay theo thứ tự thời gian.

## Bối cảnh

Tính năng gọi hiện có hỗ trợ 1-1 và nhóm tối đa 8 người, với lưới video (grid 2/4/8 ô), mỗi ô hiển thị avatar riêng của người tham gia, và thanh điều khiển mic/camera/loa/lật camera/cúp máy. Cuộc gọi hiện **chưa có** cách nào để người tham gia thể hiện phản ứng nhanh (thả emoji, giơ tay) và **chưa làm nổi bật người đang nói**. Feature này bổ sung lớp tương tác nhẹ, cải thiện trải nghiệm "họp" mà **không nâng giới hạn 8 người** và **không thay đổi hạ tầng media**.

## User Scenarios & Testing *(mandatory)*

### User Story 1 - Thả reaction & giơ tay trong cuộc gọi (Priority: P1)

Trong một cuộc gọi đang diễn ra, người tham gia muốn phản hồi nhanh mà không cần bật mic: thả một biểu tượng cảm xúc (emoji) để mọi người thấy, hoặc "giơ tay" để xin phát biểu. Người gửi chọn emoji từ một bảng nhỏ; emoji hiện lên ~2 giây rồi biến mất trên ô của người gửi ở màn hình mọi người. Khi giơ tay, một huy hiệu ✋ xuất hiện trên ô của người đó cho tất cả cùng thấy, và hạ tay thì huy hiệu biến mất.

**Why this priority**: Giá trị cao, thấy ngay, rủi ro thấp — đây là phần MVP mang lại cảm nhận "có nâng cấp" rõ rệt nhất và không phụ thuộc phần layout phức tạp.

**Independent Test**: Mở cuộc gọi giữa 2 thiết bị; thiết bị A thả emoji → thiết bị B thấy emoji bay lên trên ô A rồi tắt sau ~2s; thiết bị A bấm giơ tay → thiết bị B thấy huy hiệu ✋ trên ô A; A hạ tay → huy hiệu biến mất. Không cần bất kỳ phần nào của US2/US3.

**Acceptance Scenarios**:

1. **Given** cuộc gọi có ≥2 người, **When** người A chọn một emoji từ bảng reaction, **Then** mọi người trong cuộc gọi thấy emoji đó xuất hiện gắn với ô của A và tự biến mất sau ~2 giây.
2. **Given** người A chưa giơ tay, **When** A bấm nút "Giơ tay", **Then** huy hiệu ✋ hiện trên ô của A ở màn hình mọi người và trạng thái nút chuyển sang "đang giơ tay".
3. **Given** người A đang giơ tay, **When** A bấm lại nút để hạ tay, **Then** huy hiệu ✋ biến mất ở màn hình mọi người.
4. **Given** nhiều người cùng giơ tay, **When** người dùng mở panel danh sách người giơ tay, **Then** panel liệt kê họ theo thứ tự thời gian giơ tay (người giơ trước đứng trước).
5. **Given** người A giơ tay rồi **rời cuộc gọi**, **When** A đã thoát, **Then** A không còn xuất hiện trong danh sách người đang giơ tay.

---

### User Story 2 - Làm nổi bật người đang nói & chuyển chế độ xem (Priority: P2)

Trong cuộc gọi, người dùng muốn dễ dàng biết ai đang nói và tập trung vào người đó. Ô của người đang nói được làm nổi bật (viền sáng). Người dùng có thể chuyển giữa hai chế độ xem: chế độ **lưới** (như hiện tại, mọi người ngang hàng) và chế độ **người nói** (một ô lớn cho người đang nói, những người còn lại thu nhỏ thành dải thumbnail). Ở chế độ người nói, ô lớn tự đổi theo người đang nói.

**Why this priority**: Nâng chất lượng trải nghiệm cuộc gọi nhóm và là nền tảng cho các cuộc đông người sau này; nhưng phức tạp hơn US1 (đụng tới bố cục lưới) nên xếp sau.

**Independent Test**: Trong cuộc gọi ≥3 người, khi một người nói thì ô của họ được viền sáng; bật chế độ "người nói" → người đang nói chiếm ô lớn, người khác xuống dải thumbnail; khi người khác bắt đầu nói, ô lớn đổi sang người đó; chuyển về chế độ "lưới" → quay lại bố cục ngang hàng.

**Acceptance Scenarios**:

1. **Given** cuộc gọi đang ở chế độ lưới, **When** một hoặc nhiều người bắt đầu nói, **Then** ô của **từng người đang nói** được làm nổi bật (viền sáng, nhiều ô cùng lúc nếu nhiều người nói) và bỏ nổi bật khi họ ngừng nói.
2. **Given** người dùng đang ở chế độ lưới, **When** họ chuyển sang chế độ "người nói", **Then** người đang nói chiếm ô lớn và những người còn lại hiển thị dưới dạng dải thumbnail.
3. **Given** đang ở chế độ "người nói", **When** người đang nói thay đổi, **Then** ô lớn tự chuyển sang người mới đang nói.
4. **Given** đang ở chế độ "người nói", **When** người dùng chuyển về chế độ "lưới", **Then** bố cục quay lại lưới ngang hàng như trước.
5. **Given** cuộc gọi 1-1, **When** hiển thị, **Then** bố cục vẫn đúng như hành vi hiện tại (không bị vỡ do thay đổi layout).

---

### User Story 3 - Phân trang lưới khi đông người (Priority: P3)

Khi số người trong cuộc gọi vượt ngưỡng hiển thị trên một trang, lưới chia thành nhiều trang và người dùng có thể lật qua lại để xem hết mọi người. Ở quy mô hiện tại (≤8) tính năng chuẩn bị sẵn cho tương lai nhưng vẫn phải hoạt động đúng khi số ô vượt ngưỡng.

**Why this priority**: Chủ yếu là "chuẩn bị nền tảng"; giá trị trực tiếp thấp ở quy mô ≤8, nên ưu tiên thấp nhất.

**Independent Test**: Giả lập/đặt ngưỡng nhỏ để có nhiều hơn một trang; xác nhận lưới hiển thị đúng số ô mỗi trang, có chỉ báo trang, và lật trang hiển thị đúng nhóm người còn lại.

**Acceptance Scenarios**:

1. **Given** số người ≤ ngưỡng một trang, **When** hiển thị lưới, **Then** không có điều khiển phân trang (mọi người trên một trang).
2. **Given** số người > ngưỡng một trang, **When** hiển thị lưới, **Then** chỉ hiển thị số ô tối đa của một trang kèm chỉ báo/điều khiển lật trang.
3. **Given** đang ở trang 1 và còn trang khác, **When** người dùng lật sang trang tiếp theo, **Then** hiển thị nhóm người tiếp theo, không trùng lặp và không bỏ sót ai.

---

### Edge Cases

- **Nhận sự kiện từ người không còn trong phòng**: nếu nhận reaction/giơ tay từ một người vừa rời đi, hệ thống bỏ qua một cách im lặng (không tạo ô "ma").
- **Gói tin sai định dạng / phiên bản không hỗ trợ**: sự kiện tức thời không đọc được (thiếu trường bắt buộc, số phiên bản lạ) bị bỏ qua, không làm gián đoạn cuộc gọi.
- **Mất gói reaction**: reaction là dữ liệu "được phép mất" — mất một emoji không ảnh hưởng; trạng thái giơ tay phải luôn nhất quán (không được mất).
- **Spam reaction**: người dùng thả emoji liên tục rất nhanh — hệ thống vẫn mượt, không tồn đọng emoji vô hạn trên màn hình.
- **Chuyển chế độ khi không có ai nói**: ở chế độ "người nói" mà chưa ai nói → chọn một người mặc định hợp lý (ví dụ người tham gia đầu tiên/chủ cuộc) làm ô lớn thay vì để trống.
- **Giơ tay rồi mất kết nối tạm thời / kết nối lại**: sau khi kết nối lại, trạng thái giơ tay và người đang nói hiển thị nhất quán với thực tế, không kẹt huy hiệu cũ.
- **Reaction/giơ tay của chính mình**: người gửi cũng thấy phản hồi trực quan cho hành động của mình (không chỉ người khác thấy).

## Requirements *(mandatory)*

### Functional Requirements

**Nền tảng — kênh sự kiện tức thời trong cuộc gọi (Giai đoạn 0)**

- **FR-001**: Hệ thống MUST cung cấp một cơ chế gửi/nhận **sự kiện tức thời trong phạm vi một cuộc gọi**, phát tới mọi người đang trong cuộc gọi đó, không lưu trữ lâu dài và không phụ thuộc máy chủ nghiệp vụ (backend).
- **FR-002**: Mỗi sự kiện tức thời MUST mang định dạng có **đánh số phiên bản** và các trường tối thiểu: phiên bản, loại sự kiện, người gửi, thời điểm, và dữ liệu kèm theo — để có thể mở rộng thêm loại sự kiện mới về sau mà không phá vỡ tương thích.
- **FR-003**: Hệ thống MUST hỗ trợ hai mức độ tin cậy khi phát sự kiện: **"được phép mất"** (dùng cho reaction) và **"không được mất"** (dùng cho giơ tay và các loại cần nhất quán).
- **FR-004**: Hệ thống MUST bỏ qua an toàn các sự kiện không đọc được (sai định dạng, thiếu trường bắt buộc, phiên bản không hỗ trợ) mà không làm gián đoạn cuộc gọi.
- **FR-005**: Hệ thống MUST bỏ qua sự kiện đến từ người đã rời cuộc gọi (không tạo ô hiển thị cho người không còn hiện diện).

**Reactions & Giơ tay (Giai đoạn 1)**

- **FR-006**: Người tham gia MUST có thể chọn và gửi một biểu tượng cảm xúc từ **bảng emoji rút gọn (6–8 biểu tượng)** trong lúc gọi.
- **FR-007**: Khi một reaction được gửi, mọi người trong cuộc gọi MUST thấy biểu tượng đó gắn với **ô của người gửi**, hiển thị tạm thời (~2 giây) rồi tự biến mất.
- **FR-008**: Người gửi reaction cũng MUST thấy phản hồi trực quan cho hành động của chính mình.
- **FR-009**: Người tham gia MUST có thể **bật/tắt trạng thái "giơ tay"** bằng một thao tác chuyển đổi.
- **FR-010**: Khi một người đang giơ tay, mọi người trong cuộc gọi MUST thấy **huy hiệu ✋** trên ô của người đó; khi hạ tay, huy hiệu biến mất ở mọi máy.
- **FR-011**: Hệ thống MUST duy trì **danh sách người đang giơ tay theo thứ tự thời gian** (người giơ trước đứng trước) và cập nhật khi có người giơ/hạ tay hoặc rời cuộc gọi. Danh sách này MUST hiển thị được cho người dùng qua **một panel/sheet riêng** (ngoài huy hiệu ✋ trên từng ô).
- **FR-012**: Reactions và trạng thái giơ tay MUST đi qua kênh sự kiện tức thời (FR-001), **không tạo dữ liệu lưu trữ** và không gọi máy chủ nghiệp vụ.

**Gallery view động & Active speaker (Giai đoạn 2)**

- **FR-013**: Hệ thống MUST phát hiện **những người đang nói** và làm nổi bật ô của **tất cả** họ (viền sáng, có thể nhiều ô cùng lúc), cập nhật gần như tức thời khi tập người nói thay đổi.
- **FR-014**: Người dùng MUST có thể chuyển giữa **chế độ "lưới"** (mọi người ngang hàng, như hiện tại) và **chế độ "người nói"** (một ô lớn + dải thumbnail). Khi mở màn hình cuộc gọi, mặc định là **chế độ "lưới"**; lựa chọn chế độ là cục bộ trong phiên xem, không ghi nhớ giữa các cuộc.
- **FR-015**: Ở chế độ "người nói", ô lớn MUST tự đổi theo người đang nói **nổi trội nhất** (khi nhiều người cùng nói); khi chưa ai nói, chọn một người mặc định hợp lý làm ô lớn thay vì để trống.
- **FR-016**: Bố cục mới MUST giữ nguyên hành vi hiển thị đúng cho các trường hợp hiện có (1-1 và nhóm 2/4/8 người).
- **FR-017**: Khi số ô vượt **ngưỡng hiển thị một trang** (một hằng số cấu hình, ví dụ 6), lưới MUST **phân trang**: hiển thị tối đa số ô của một trang, có điều khiển lật trang, không trùng và không sót người.
- **FR-018**: Hệ thống MUST giữ nguyên **giới hạn 8 người/cuộc gọi** trong phạm vi feature này (phân trang chỉ là chuẩn bị nền tảng, không nâng giới hạn).

**Dọn nợ kỹ thuật (Giai đoạn 0)**

- **FR-019**: Hệ thống MUST loại bỏ các dòng log chẩn đoán tạm thời `[CALLPUSH]` còn sót trong luồng nhận cuộc gọi (không còn ghi log chẩn đoán này ở bản phát hành).

### Key Entities

- **Sự kiện trong cuộc gọi (In-call event)**: một thông điệp tức thời phát trong phạm vi một cuộc gọi. Thuộc tính: phiên bản, loại (reaction / giơ tay / …), người gửi, thời điểm, dữ liệu kèm theo, mức độ tin cậy (được phép mất / không được mất). Không lưu trữ.
- **Trạng thái giơ tay (Raised-hand state)**: tập hợp người đang giơ tay trong cuộc gọi, có thứ tự theo thời điểm giơ. Tồn tại trong phiên gọi, mất khi cuộc gọi kết thúc.
- **Reaction đang hiển thị (Ephemeral reaction)**: một biểu tượng cảm xúc gắn với một người, tồn tại tạm thời (~2 giây) trên giao diện rồi biến mất.
- **Người đang nói (Active speaker)**: (các) người được xác định đang nói tại một thời điểm, dùng để làm nổi bật ô và chọn ô lớn ở chế độ "người nói".
- **Chế độ hiển thị & trang (View mode / page)**: trạng thái giao diện của người xem — chế độ lưới/người nói và trang hiện tại. Cục bộ trên mỗi máy, không chia sẻ.

## Success Criteria *(mandatory)*

### Measurable Outcomes

- **SC-001**: Người tham gia gửi được reaction và mọi người khác trong cuộc gọi thấy nó trong vòng **1 giây** kể từ khi gửi (điều kiện mạng bình thường).
- **SC-002**: Trạng thái giơ tay/hạ tay hiển thị nhất quán trên mọi máy trong cuộc gọi trong vòng **1 giây**, và **không bao giờ** kẹt huy hiệu sai sau khi người đó đã hạ tay hoặc rời đi.
- **SC-003**: Ô người đang nói được làm nổi bật trong vòng **1 giây** kể từ khi người đó bắt đầu nói.
- **SC-004**: Chuyển đổi giữa chế độ lưới và người nói, cũng như lật trang, phản hồi **tức thời** (không có màn hình trống hay giật hình đáng kể) ở mọi kích thước cuộc gọi tới 8 người.
- **SC-005**: Bố cục hiển thị đúng (không vỡ, không mất ô) cho **100%** các cấu hình cuộc gọi hiện có: 1-1, nhóm 3, 4 và 8 người.
- **SC-006**: Reaction và giơ tay hoạt động **không tạo bất kỳ bản ghi lưu trữ nào** và không phát sinh lệnh gọi tới máy chủ nghiệp vụ (xác minh không có ghi DB / request mới cho các thao tác này).
- **SC-007**: Ở mức thả reaction liên tục (spam), số biểu tượng hiển thị đồng thời có giới hạn và giao diện vẫn mượt (không tồn đọng vô hạn, không tụt khung hình rõ rệt).

## Assumptions

- **A1**: Feature này chỉ chạm **frontend** (ứng dụng gọi); không thêm bảng dữ liệu, không thêm endpoint máy chủ nghiệp vụ. (Polls/Q&A cần lưu trữ nằm ở feature sau, ngoài phạm vi.)
- **A2**: Hạ tầng media hiện tại (SFU self-host 1 node, nhóm ≤8) đủ để mang kênh sự kiện tức thời trong phòng gọi; không cần thay đổi hạ tầng media hay nâng giới hạn người.
- **A3**: "Người đang nói" dựa trên tín hiệu mức âm thanh do lớp media cung cấp; độ chính xác chấp nhận được như các ứng dụng gọi phổ biến.
- **A4**: Ngưỡng số ô mỗi trang là một hằng số cấu hình trong ứng dụng (ví dụ 6), có thể chỉnh sau mà không đổi hành vi nghiệp vụ.
- **A5**: Bảng emoji dùng một palette rút gọn 6–8 biểu tượng; nếu tái dùng được bảng emoji sẵn có ở phần chat thì ưu tiên, nhưng không bắt buộc.
- **A6**: Chế độ xem và trang là trạng thái cục bộ trên máy mỗi người xem; không đồng bộ giữa các máy.
- **A7**: "Hook selective subscription" (ngừng nhận luồng của ô ngoài trang) chỉ được **chuẩn bị chỗ cắm, chưa kích hoạt** trong đợt này — sẽ bật khi nâng giới hạn người ở feature sau.

## Ngoài phạm vi (Out of scope)

- Polls / Q&A trong cuộc gọi (feature riêng — Giai đoạn 3).
- Chia sẻ màn hình (Giai đoạn 4) và làm mờ nền (Giai đoạn 5).
- Nâng giới hạn số người trên 8 / cụm media đa node.
- Chia sẻ màn hình và làm mờ nền trên thiết bị di động.
- Kích hoạt selective subscription (chỉ để sẵn chỗ cắm).
