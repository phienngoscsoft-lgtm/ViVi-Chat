# Feature Specification: Typing Indicator (DM)

**Feature Branch**: `004-typing-indicator`

**Created**: 2026-05-18

**Status**: Draft

**Input**: User description: "Typing indicator: hiển thị 'đang soạn tin nhắn...' khi đối phương đang gõ trong cuộc DM 1-1."

## User Scenarios & Testing *(mandatory)*

### User Story 1 - Nhìn thấy đối phương đang soạn tin (Priority: P1)

Khi đang trong một cuộc trò chuyện DM 1-1, người dùng B nhìn thấy chỉ báo "đang soạn tin nhắn..." (text + animation 3 chấm chạy) xuất hiện ngay phía dưới khung hội thoại / phía trên ô soạn tin, **trong vòng dưới 1 giây** kể từ lúc đối phương A bắt đầu gõ ký tự đầu tiên vào ô soạn. Cảm nhận giống các app chat phổ biến (Messenger, Zalo, Telegram).

**Why this priority**: Đây chính là giá trị cốt lõi của feature — không có nó thì feature vô nghĩa. Là MVP tự thân: chỉ cần phần này hoạt động, user đã thấy giá trị mới trong sản phẩm và có thể demo.

**Independent Test**: Mở 2 trình duyệt/thiết bị, đăng nhập 2 user khác nhau, vào cùng một cuộc DM A↔B. Khi A gõ vào ô soạn tin, ở phía B phải thấy chỉ báo xuất hiện. Không cần các tính năng phụ khác để verify.

**Acceptance Scenarios**:

1. **Given** A và B đang trong cùng cuộc DM A↔B (cả hai đều online, kết nối realtime ổn định), **When** A gõ ký tự đầu tiên vào ô soạn tin, **Then** chỉ báo "A đang soạn tin..." xuất hiện trên màn hình B trong dưới 1 giây.
2. **Given** A đang gõ và chỉ báo đã hiển thị ở B, **When** A tiếp tục gõ thêm các ký tự liên tiếp, **Then** chỉ báo vẫn hiển thị liên tục (không nháy, không biến mất rồi xuất hiện lại).
3. **Given** A đang gõ trong DM A↔B, **When** một user C khác (không phải B) đang online, **Then** C **không** nhận được bất kỳ thông tin nào về việc A đang gõ.

---

### User Story 2 - Chỉ báo tự ẩn đúng lúc (Priority: P1)

Chỉ báo "đang soạn tin..." phải tự biến mất khi đối phương ngưng gõ hoặc gửi xong tin nhắn. Không bao giờ được "kẹt" hiển thị mãi khiến user hiểu sai trạng thái.

**Why this priority**: Cùng P1 với Story 1 vì nếu chỉ báo hiện được nhưng không bao giờ ẩn, trải nghiệm sẽ tệ hơn không có feature — user sẽ thấy "đối phương đang soạn" suốt cả ngày dù họ đã ra ngoài. Cần cùng nhau để có MVP usable.

**Independent Test**: Sau khi đã verify Story 1, để A ngưng gõ — chỉ báo ở B phải biến mất trong khoảng thời gian hợp lý. Tách biệt: kiểm tra trường hợp A gửi tin và trường hợp A đóng cửa sổ.

**Acceptance Scenarios**:

1. **Given** chỉ báo "A đang soạn tin..." đang hiển thị ở B, **When** A ngưng gõ và không nhập thêm gì, **Then** chỉ báo tự ẩn ở B trong khoảng 3-5 giây sau hành động gõ cuối cùng.
2. **Given** chỉ báo đang hiển thị ở B, **When** A gửi tin nhắn (nhấn Enter / nút gửi), **Then** chỉ báo ẩn **ngay lập tức** ở B (cùng thời điểm hoặc trước khi tin mới xuất hiện), không có khoảng "treo" giữa typing và tin mới.
3. **Given** chỉ báo đang hiển thị ở B, **When** kết nối realtime của B bị mất, **Then** chỉ báo ẩn ngay ở B vì trạng thái không còn đáng tin cậy.
4. **Given** chỉ báo đang hiển thị ở B, **When** A xóa toàn bộ text trong ô soạn rồi không gõ lại, **Then** chỉ báo tự ẩn theo timeout (không yêu cầu ẩn tức thì khi xóa text).

---

### User Story 3 - Chỉ báo tách biệt theo cuộc trò chuyện (Priority: P2)

Khi user B đang xem DM với A, nếu một user khác (D) đang gõ trong DM B↔D (cuộc khác), thì chỉ báo của D **không** hiển thị trên màn hình DM A↔B đang mở. Chỉ báo chỉ thuộc về cuộc trò chuyện tương ứng.

**Why this priority**: P2 vì nếu Story 1 + 2 đã đúng, đa số user sẽ chỉ ở 1 cuộc tại 1 thời điểm. Tuy nhiên cần đảm bảo không leak để feature đáng tin cậy ở dài hạn.

**Independent Test**: Mở 3 user A, B, D. B mở DM với A. A và D cùng gõ. Verify chỉ thấy "A đang soạn" trên màn hình của B, không thấy D.

**Acceptance Scenarios**:

1. **Given** B đang mở màn DM với A, **When** D gõ trong cuộc DM B↔D (không mở trên màn hiện tại), **Then** màn DM A↔B của B **không** hiển thị chỉ báo nào liên quan tới D.
2. **Given** B đang mở DM với A, A đang gõ → B thấy "A đang soạn", **When** B chuyển sang DM với D, **Then** chỉ báo "A đang soạn" biến mất khỏi màn (vì không còn ở cuộc đó); nếu D đang gõ, B thấy "D đang soạn" trên màn mới.

---

### Edge Cases

- **Mất kết nối đột ngột phía người gửi tín hiệu**: A đang gõ nhưng mạng A rớt giữa chừng → tín hiệu cuối tới B, B vẫn thấy "A đang soạn" cho tới khi timeout (3-5s). Sau timeout chỉ báo ẩn. Coi như chấp nhận được — không cần thêm cơ chế phát hiện sớm.
- **Mất kết nối phía người nhận**: B mất kết nối realtime → ẩn chỉ báo ngay, không cho phép trạng thái "lửng" (xem AS-3 của Story 2).
- **Tab/app chạy nền**: B mở DM nhưng tab/app không focus → vẫn nhận và cập nhật state (khi quay lại tab thấy đúng trạng thái hiện tại của A), không cần push notification cho typing.
- **Multi-device cùng 1 user**: A đăng nhập cả desktop lẫn mobile, A gõ trên desktop → các thiết bị khác của A không hiển thị "A đang soạn" (FR-005). B (peer) nhận tín hiệu typing bình thường. Nếu A có 2 thiết bị cùng gõ song song, B vẫn chỉ thấy 1 chỉ báo (idempotent).
- **A gõ rồi xóa hết**: chỉ báo vẫn còn cho tới khi timeout (đơn giản hoá), không yêu cầu ẩn ngay khi text rỗng.
- **A đang gõ rất nhanh / rất chậm**: dù nhịp gõ thế nào, chỉ báo không nháy. Phía gửi tự giới hạn tần suất phát tín hiệu để giảm tải.
- **A và B đồng thời đang gõ cho nhau**: cả hai cùng thấy chỉ báo của nhau, độc lập (mỗi phía render dựa trên tín hiệu thu được, không phụ thuộc trạng thái phía mình).
- **Cuộc trò chuyện vừa được tạo (chưa có tin nào)**: typing vẫn hoạt động ngay cả khi history rỗng.

## Requirements *(mandatory)*

### Functional Requirements

- **FR-001**: Khi user A đang soạn tin nhắn trong khung soạn của một cuộc DM A↔B (đã gõ ít nhất 1 ký tự, có nội dung trong ô soạn), hệ thống MUST chuyển tín hiệu "đang soạn" tới user B trong vòng dưới 1 giây.
- **FR-002**: Hệ thống MUST hạn chế tần suất phát tín hiệu typing từ một user trong một cuộc DM xuống tối đa 1 lần mỗi 2 giây trong suốt quá trình gõ liên tục, để tránh tạo tải không cần thiết.
- **FR-003**: Khi không nhận được tín hiệu typing mới của user A trong 3 giây liên tiếp, hệ thống MUST tự động ẩn chỉ báo "A đang soạn" ở phía user B.
- **FR-004**: Khi user A gửi xong tin nhắn vào cuộc DM A↔B, hệ thống MUST ẩn chỉ báo "A đang soạn" ở phía B ngay lập tức (không đợi timeout của FR-003).
- **FR-005**: Hệ thống MUST KHÔNG hiển thị chỉ báo "đang soạn" của chính user trên các thiết bị/phiên đăng nhập khác của cùng user đó (A không bao giờ thấy "A đang soạn" cho chính mình).
- **FR-006**: Hệ thống MUST KHÔNG lưu tín hiệu typing vào lịch sử tin nhắn. Khi user mở lại cuộc trò chuyện hoặc reconnect, các tín hiệu typing cũ MUST KHÔNG được phát lại.
- **FR-007**: Hệ thống MUST chỉ chuyển tín hiệu typing của cuộc DM A↔B tới đúng hai thành viên A và B; user thứ ba MUST KHÔNG nhận được tín hiệu này.
- **FR-008**: Hệ thống MUST giới hạn tần suất phát tín hiệu typing từ phía máy chủ cho mỗi cặp (người gửi, cuộc DM) và bỏ qua các tín hiệu vượt quá ngưỡng, để bảo vệ hệ thống trước client gửi quá mức.
- **FR-009**: Khi kết nối realtime của một thiết bị bị mất, thiết bị đó MUST ẩn mọi chỉ báo typing đang hiển thị (không cho phép trạng thái "kẹt" sau khi mất nguồn cập nhật).
- **FR-010**: Chỉ báo typing trong một cuộc DM chỉ được dựa trên tín hiệu thuộc cuộc DM đó; chỉ báo của cuộc khác MUST KHÔNG ảnh hưởng UI của cuộc đang mở.
- **FR-011**: Người dùng MUST chỉ có thể phát tín hiệu typing cho các cuộc DM mà họ là thành viên hợp lệ; máy chủ MUST từ chối yêu cầu phát tín hiệu vào cuộc DM mà người gửi không thuộc về.
- **FR-012**: Chỉ báo typing MUST hoạt động đồng thời với các luồng khác (nhận tin nhắn mới, reaction, pin/unpin, recall) mà không gây mất hoặc trễ những luồng đó.

### Key Entities *(include if feature involves data)*

- **Tín hiệu Typing**: Một sự kiện phù du (ephemeral) biểu thị "user X đang soạn trong cuộc DM Y tại thời điểm T". Có thuộc tính người gửi (X), phạm vi cuộc trò chuyện (Y), thời điểm (T). **Không persist**, không có lifecycle dài hơn vài giây, không có ID dài hạn. Tồn tại chỉ trong bộ nhớ thời điểm hiện tại của các client và quá trình lan tỏa qua hạ tầng realtime.

## Success Criteria *(mandatory)*

### Measurable Outcomes

- **SC-001**: 95% các tín hiệu typing được hiển thị ở phía người nhận trong vòng **dưới 1 giây** kể từ khi người gửi gõ ký tự đầu tiên (đo trong điều kiện mạng nội bộ ổn định).
- **SC-002**: Chỉ báo typing ẩn trong vòng **3-5 giây** sau khi người gửi ngưng gõ trong 100% trường hợp (không có trường hợp "kẹt" indicator quá 6 giây).
- **SC-003**: Khi người gửi nhấn gửi, chỉ báo ẩn cùng thời điểm hoặc trước khi tin nhắn mới hiển thị ở phía nhận trong 100% trường hợp (không có "khoảng treo" thấy được bằng mắt thường).
- **SC-004**: Không có trường hợp tín hiệu typing của một cuộc DM bị nhận sai cuộc hoặc bởi user không phải thành viên của cuộc đó (0 sự cố leak privacy được phát hiện trong testing).
- **SC-005**: Trong khảo sát người dùng nội bộ với ít nhất 5 người sau khi feature bật, ≥ 80% xác nhận "có thể biết được khi nào đối phương đang gõ" và cảm nhận feature hoạt động "tự nhiên, không gây phiền".
- **SC-006**: Khi một user gõ liên tục 30 giây, số lượng tín hiệu typing được phát từ thiết bị đó ra mạng KHÔNG vượt quá 16 (≤ 1 tín hiệu / 2 giây) — đảm bảo không lãng phí băng thông.
- **SC-007**: Khi triển khai feature, các luồng hiện hữu (gửi/nhận tin, reaction, pin, recall) MUST KHÔNG bị tăng độ trễ trung bình quá 5% so với trước khi có feature.

## Assumptions

- **Phạm vi MVP chỉ DM 1-1**. Typing indicator cho room/group chat nằm ngoài phạm vi feature này và sẽ được giải quyết trong một feature riêng khi room ra đời.
- **Hạ tầng realtime đã sẵn sàng** từ các feature trước (auth + DM messaging + reactions). Feature này dùng chung hạ tầng hiện hữu, không yêu cầu xây hạ tầng mới mà chỉ cần cấu hình bổ sung.
- **Không hiển thị typing ở danh sách hội thoại** (conversations list) trong MVP — chỉ hiển thị bên trong màn chi tiết DM. Có thể mở rộng ở feature sau.
- **Không cần phân biệt loại hành động đang soạn** (gõ text, ghi âm, đính kèm…). MVP chỉ có một trạng thái duy nhất "đang soạn".
- **Không cần thông báo đẩy (push notification)** khi đối phương đang gõ. Chỉ hiển thị khi app/tab đang mở và còn kết nối realtime.
- **Người gửi chủ động phát tín hiệu khi có nội dung trong ô soạn**: không yêu cầu phát tín hiệu khi ô trống. Khi ô đang có nội dung và người dùng tiếp tục gõ, tín hiệu được lặp lại theo nhịp giới hạn ở FR-002.
- **Không có cài đặt riêng ẩn/hiện typing trên cài đặt cá nhân** trong MVP. Cài đặt tùy chọn riêng tư có thể bổ sung sau.
- **Người gửi và người nhận đều đang online** mới có hiệu lực. Không có cơ chế "lưu lại trạng thái typing" cho user offline.
