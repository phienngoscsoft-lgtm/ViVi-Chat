# Feature Specification: Bình chọn & Hỏi–Đáp trong cuộc gọi (Polls / Q&A)

**Feature Branch**: `022-call-polls-qa`

**Created**: 2026-07-21

**Status**: Draft

**Input**: Giai đoạn 3 của kế hoạch nâng cấp Call ([docs-app-chat/call-upgrade-plan.md](../../docs-app-chat/call-upgrade-plan.md) mục 6 — GĐ3). Trong một cuộc gọi đang diễn ra, cho phép người chủ trì tạo bình chọn nhanh để mọi người bỏ phiếu và xem kết quả tổng hợp realtime; đồng thời người tham gia đặt câu hỏi dạng text, người chủ trì đánh dấu đã trả lời. Kết quả cần lưu bền để giữ toàn vẹn.

## Clarifications

### Session 2026-07-21

Tham chiếu hành vi Zoom (theo yêu cầu). Vì ứng dụng không có khái niệm co-host, "host" được ánh xạ = người khởi tạo cuộc gọi.

- Q: Ai được quyền tạo poll, đóng poll và đánh dấu câu hỏi đã trả lời? → A: Theo Zoom — chỉ **host** (ánh xạ = người khởi tạo cuộc gọi) được tạo/đóng poll và đánh dấu Q&A đã trả lời; participant chỉ bỏ phiếu, đặt và upvote câu hỏi.
- Q: Q&A có upvote câu hỏi không (D3)? → A: Theo Zoom — **có upvote**; User Story 3 nằm trong phạm vi v1. Mỗi participant upvote được mỗi câu hỏi tối đa một lần và có thể rút lại.
- Q: Loại poll cho chọn mấy phương án? → A: Theo Zoom — hỗ trợ **cả single-choice và multiple-choice**; host chọn kiểu khi tạo poll.
- Q: Người đã bỏ phiếu có được đổi lựa chọn trước khi poll đóng? → A: Theo Zoom — **khoá sau khi gửi (submit)**; người dùng đổi lựa chọn thoải mái trước khi bấm gửi, sau khi gửi thì phiếu chốt, không đổi được.

## User Scenarios & Testing *(mandatory)*

### User Story 1 - Bình chọn nhanh trong cuộc gọi (Priority: P1)

Trong một cuộc gọi đang diễn ra, người chủ trì tạo một câu hỏi bình chọn kèm nhiều phương án (ví dụ "Chọn khung giờ họp tuần sau?" với 3 lựa chọn). Mọi người trong cuộc gọi thấy bình chọn xuất hiện, chọn một phương án, và cùng nhìn thấy kết quả tổng hợp (số phiếu / tỷ lệ mỗi phương án) cập nhật gần như tức thời. Khi đủ thông tin, người chủ trì đóng bình chọn để chốt kết quả.

**Why this priority**: Đây là phần lõi mang lại giá trị "họp" rõ rệt nhất — ra quyết định nhanh ngay trong cuộc gọi mà không cần công cụ ngoài. Có thể hoạt động độc lập, không phụ thuộc phần Q&A.

**Independent Test**: Bắt đầu một cuộc gọi 2+ người, tạo một bình chọn, mỗi người bỏ phiếu, xác nhận tất cả cùng thấy kết quả cập nhật đúng và ổn định sau khi đóng bình chọn.

**Acceptance Scenarios**:

1. **Given** một cuộc gọi đang diễn ra và người chủ trì đang tham gia, **When** người chủ trì tạo bình chọn với câu hỏi + ≥2 phương án, **Then** mọi người trong cuộc gọi thấy bình chọn cùng danh sách phương án trong thời gian ngắn.
2. **Given** một bình chọn đang mở, **When** một người tham gia chọn một phương án, **Then** phiếu được ghi nhận và kết quả tổng hợp cập nhật cho tất cả người đang trong cuộc gọi.
3. **Given** một người tham gia đã bỏ phiếu, **When** người đó bỏ phiếu lại (do bấm nhiều lần hoặc thử lại khi mạng chập chờn), **Then** hệ thống chỉ tính đúng một phiếu cho người đó cho bình chọn đó.
4. **Given** một bình chọn đang mở, **When** người chủ trì đóng bình chọn, **Then** không ai bỏ phiếu thêm được nữa và kết quả cuối cùng được giữ nguyên.
5. **Given** một khách được mời vào cuộc gọi nhưng không thuộc kênh hội thoại, **When** một bình chọn được tạo hoặc cập nhật, **Then** khách vẫn nhận và thấy bình chọn/kết quả realtime.

---

### User Story 2 - Hỏi–Đáp trong cuộc gọi (Priority: P2)

Trong lúc gọi, người tham gia gõ một câu hỏi dạng chữ để gửi lên (ví dụ khi không tiện ngắt lời người đang nói). Câu hỏi hiển thị trong danh sách Hỏi–Đáp mà mọi người cùng thấy. Người chủ trì lần lượt xử lý và đánh dấu câu hỏi đã được trả lời để phân biệt câu còn tồn đọng với câu đã xong.

**Why this priority**: Bổ trợ cho luồng họp/trình bày, giá trị cao nhưng độc lập với bình chọn nên xếp sau P1.

**Independent Test**: Trong một cuộc gọi 2+ người, một người gửi câu hỏi text, xác nhận mọi người thấy câu hỏi trong danh sách; người chủ trì đánh dấu đã trả lời và mọi người thấy trạng thái đổi.

**Acceptance Scenarios**:

1. **Given** một cuộc gọi đang diễn ra, **When** một người tham gia gửi một câu hỏi text hợp lệ, **Then** câu hỏi xuất hiện trong danh sách Hỏi–Đáp cho tất cả người trong cuộc gọi.
2. **Given** một câu hỏi đang ở trạng thái chưa trả lời, **When** người chủ trì đánh dấu đã trả lời, **Then** trạng thái câu hỏi đổi thành "đã trả lời" cho tất cả mọi người.
3. **Given** một người gửi câu hỏi rỗng hoặc vượt quá độ dài cho phép, **When** họ cố gửi, **Then** hệ thống từ chối và không thêm câu hỏi vào danh sách.

---

### User Story 3 - Upvote để ưu tiên câu hỏi (Priority: P3)

Người tham gia có thể upvote một câu hỏi đã có (thay vì gõ lại câu tương tự), giúp người chủ trì biết nên trả lời câu nào trước. Theo tham chiếu Zoom, đây là tính năng trong phạm vi v1.

**Why this priority**: Cải thiện trải nghiệm khi có nhiều câu hỏi, nhưng không bắt buộc để luồng Hỏi–Đáp cơ bản (US2) hoạt động, nên xếp sau P2.

**Independent Test**: Trong danh sách có ≥2 câu hỏi, nhiều người upvote một câu, xác nhận số upvote của câu đó tăng và câu đó được xếp/hiển thị ưu tiên hơn cho mọi người.

**Acceptance Scenarios**:

1. **Given** một danh sách có nhiều câu hỏi, **When** nhiều người tham gia upvote cùng một câu hỏi, **Then** số upvote tổng hợp của câu đó tăng và phản ánh realtime cho mọi người.
2. **Given** một người đã upvote một câu hỏi, **When** người đó upvote lại câu hỏi đó, **Then** hệ thống chỉ tính một upvote cho người đó cho câu hỏi đó (có thể rút lại để giảm về 0).

---

### Edge Cases

- **Vào cuộc gọi giữa chừng**: người tham gia vào sau khi bình chọn đã mở vẫn thấy bình chọn và bỏ phiếu được; vẫn thấy các câu hỏi đã gửi trước đó.
- **Rời rồi vào lại**: phiếu đã bỏ trước đó được giữ nguyên, không bị nhân đôi.
- **Cuộc gọi kết thúc khi bình chọn còn mở**: bình chọn tự đóng và kết quả tại thời điểm đó được giữ.
- **Người chủ trì rời cuộc gọi**: cần xác định ai (nếu có) được đóng bình chọn / đánh dấu câu hỏi đã trả lời sau đó (xem Assumptions).
- **Bình chọn không hợp lệ**: câu hỏi rỗng, ít hơn 2 phương án, hoặc quá nhiều phương án → bị từ chối khi tạo.
- **Nhiều bình chọn**: hành vi khi người chủ trì tạo bình chọn mới trong khi một bình chọn khác còn mở (xem Assumptions).
- **Bỏ phiếu sau khi đóng**: phiếu gửi tới một bình chọn đã đóng bị từ chối.
- **Mất kết nối tạm thời**: sau khi kết nối lại, người dùng thấy đúng trạng thái bình chọn/câu hỏi hiện tại (không lệch với người khác).

## Requirements *(mandatory)*

### Functional Requirements

**Bình chọn (Poll)**

- **FR-001**: Host MUST tạo được một bình chọn gắn với cuộc gọi đang diễn ra, gồm một câu hỏi, một kiểu bình chọn (single-choice hoặc multiple-choice), và từ 2 đến một số phương án tối đa xác định.
- **FR-002**: Hệ thống MUST kiểm tra hợp lệ khi tạo bình chọn: câu hỏi không rỗng và không vượt độ dài tối đa; số phương án trong khoảng cho phép; mỗi phương án không rỗng và không vượt độ dài tối đa.
- **FR-003**: Người tham gia cuộc gọi MUST gửi được một phiếu cho một bình chọn đang mở, chọn đúng một phương án nếu là single-choice hoặc một hay nhiều phương án nếu là multiple-choice.
- **FR-004**: Hệ thống MUST đảm bảo mỗi người tham gia chỉ có một phiếu được tính cho mỗi bình chọn (idempotent theo người dùng + bình chọn). Sau khi người dùng gửi phiếu, phiếu đó bị khoá — không thể đổi lựa chọn cho tới khi bình chọn đóng; thao tác gửi lặp lại không tạo phiếu mới.
- **FR-005**: Hệ thống MUST đẩy trạng thái bình chọn và kết quả tổng hợp (số phiếu mỗi phương án) tới tất cả người đang trong cuộc gọi gần như tức thời, bao gồm cả khách được mời không thuộc kênh hội thoại.
- **FR-006**: Người chủ trì MUST đóng được một bình chọn; sau khi đóng, mọi phiếu mới bị từ chối và kết quả cuối được giữ nguyên.
- **FR-007**: Hệ thống MUST lưu bền bình chọn, phương án và phiếu để bảo toàn kết quả (không mất khi cuộc gọi kết thúc hoặc người dùng rời đi).
- **FR-008**: Hệ thống MUST tự đóng các bình chọn còn mở khi cuộc gọi kết thúc.

**Hỏi–Đáp (Q&A)**

- **FR-009**: Người tham gia cuộc gọi MUST gửi được một câu hỏi dạng text gắn với cuộc gọi đang diễn ra.
- **FR-010**: Hệ thống MUST kiểm tra hợp lệ câu hỏi: không rỗng và không vượt độ dài tối đa.
- **FR-011**: Hệ thống MUST hiển thị danh sách câu hỏi cho tất cả người trong cuộc gọi và cập nhật realtime khi có câu hỏi mới hoặc trạng thái đổi.
- **FR-012**: Host MUST đánh dấu được một câu hỏi là "đã trả lời"; trạng thái này phản ánh cho mọi người.
- **FR-013**: Hệ thống MUST lưu bền các câu hỏi và trạng thái của chúng.
- **FR-013a**: Người tham gia MUST upvote được một câu hỏi; hệ thống chỉ tính tối đa một upvote cho mỗi người trên mỗi câu hỏi (idempotent) và cho phép rút lại. Số upvote tổng hợp cập nhật realtime cho mọi người.
- **FR-013b**: Hệ thống MUST cho phép sắp xếp/hiển thị danh sách câu hỏi ưu tiên theo số upvote.

**Chung**

- **FR-014**: Hệ thống MUST giới hạn quyền tạo bình chọn, đóng bình chọn và đánh dấu câu hỏi đã trả lời cho vai trò host (= người khởi tạo cuộc gọi). Bỏ phiếu, đặt câu hỏi và upvote mở cho mọi người tham gia.
- **FR-015**: Người vào cuộc gọi giữa chừng MUST thấy được trạng thái hiện tại của bình chọn đang mở và các câu hỏi đã có.
- **FR-016**: Sau khi mất kết nối và kết nối lại, người dùng MUST thấy trạng thái bình chọn/Hỏi–Đáp nhất quán với những người khác.

### Key Entities *(include if feature involves data)*

- **Bình chọn (Poll)**: đại diện một câu hỏi bình chọn trong một cuộc gọi. Thuộc tính: cuộc gọi liên quan, người tạo (host), nội dung câu hỏi, kiểu (single-choice / multiple-choice), trạng thái (đang mở / đã đóng), thời điểm tạo và đóng.
- **Phương án bình chọn (Poll Option)**: một lựa chọn thuộc về một bình chọn. Thuộc tính: bình chọn cha, nội dung, thứ tự hiển thị.
- **Phiếu (Vote)**: bản ghi lựa chọn của một người cho một bình chọn. Ràng buộc: duy nhất theo (người dùng + bình chọn); với multiple-choice, một phiếu tham chiếu tới một hoặc nhiều phương án. Thuộc tính: người bỏ phiếu, bình chọn, (các) phương án được chọn, thời điểm. Bị khoá sau khi gửi.
- **Câu hỏi (Question)**: một câu hỏi text trong một cuộc gọi. Thuộc tính: cuộc gọi liên quan, người đặt, nội dung, trạng thái (chưa trả lời / đã trả lời), số upvote tổng hợp, thời điểm.
- **Upvote câu hỏi (Question Upvote)**: bản ghi một người upvote một câu hỏi. Ràng buộc: duy nhất theo (người dùng + câu hỏi); có thể rút lại.

## Success Criteria *(mandatory)*

### Measurable Outcomes

- **SC-001**: Sau khi người chủ trì tạo một bình chọn, mọi người đang trong cuộc gọi thấy bình chọn để bỏ phiếu trong vòng 2 giây.
- **SC-002**: Sau khi một người bỏ phiếu, kết quả tổng hợp cập nhật cho tất cả người trong cuộc gọi trong vòng 2 giây.
- **SC-003**: 100% số phiếu được đếm đúng một lần cho mỗi người mỗi bình chọn, kể cả khi có thao tác lặp hoặc thử lại do mạng.
- **SC-004**: Khách được mời không thuộc kênh hội thoại vẫn nhận đầy đủ cập nhật bình chọn và Hỏi–Đáp realtime (0 trường hợp bị bỏ sót).
- **SC-005**: Kết quả bình chọn và danh sách câu hỏi không bị mất sau khi cuộc gọi kết thúc hoặc người dùng rời đi (bảo toàn 100%).
- **SC-006**: Sau khi một câu hỏi được gửi, được upvote, hoặc đổi trạng thái (đã/chưa trả lời), thay đổi hiển thị cho mọi người trong cuộc gọi trong vòng 2 giây.

## Assumptions

- **Host**: được ánh xạ = người khởi tạo cuộc gọi (ứng dụng không có khái niệm co-host như Zoom). Đây là vai trò được quyền tạo/đóng bình chọn và đánh dấu câu hỏi đã trả lời. Việc chuyển quyền host nằm ngoài phạm vi v1.
- **Loại bình chọn**: theo Zoom, hỗ trợ cả single-choice và multiple-choice; host chọn kiểu khi tạo. Bình chọn dạng quiz (có đáp án đúng) nằm ngoài phạm vi v1.
- **Số bình chọn cùng lúc**: tối đa một bình chọn đang mở tại một thời điểm cho mỗi cuộc gọi; tạo bình chọn mới khi chưa đóng cái cũ sẽ bị chặn hoặc yêu cầu đóng cái cũ trước.
- **Đổi phiếu**: theo Zoom, phiếu bị khoá sau khi người dùng bấm gửi; trước khi gửi người dùng có thể đổi lựa chọn tự do.
- **Upvote câu hỏi**: theo Zoom, Q&A có upvote; nằm trong phạm vi v1 (User Story 3). Mỗi người upvote một câu hỏi tối đa một lần, có thể rút lại.
- **Ẩn danh phiếu**: kết quả hiển thị dạng tổng hợp; danh tính người bỏ phiếu cho từng phương án không được hiển thị cho người tham gia khác (chỉ dùng nội bộ để bảo đảm idempotent).
- **Phạm vi cuộc gọi**: áp dụng cho cả cuộc gọi 1-1 và cuộc gọi nhóm (≤8 người) hiện có; không thay đổi giới hạn số người tham gia.
- **Tận dụng hạ tầng sẵn có**: dùng lại tập người tham gia của cuộc gọi và cơ chế phát realtime hiện có để phân phối sự kiện tới cả khách được mời (chi tiết kỹ thuật thuộc bước plan).
- **Người chủ trì rời cuộc gọi**: mặc định các bình chọn đang mở vẫn giữ nguyên cho tới khi cuộc gọi kết thúc (khi đó tự đóng); việc uỷ quyền đóng cho người khác nằm ngoài phạm vi v1.
