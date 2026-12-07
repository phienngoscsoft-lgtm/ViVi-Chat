# Feature Specification: Secure Attachment Access — Khoá quyền truy cập file đính kèm & dọn file mồ côi

**Feature Branch**: `016-secure-attachment-access`

**Created**: 2026-07-11

**Status**: Draft

**Input**: User description: "Secure attachment access — khoá quyền truy cập file đính kèm và dọn file mồ côi. Phạm vi: (1) Tắt anonymous download trên bucket MinIO chat-attachments; chuyển sang presigned GET URL có TTL ngắn do backend cấp sau khi kiểm tra người yêu cầu là thành viên hội thoại chứa tin nhắn; frontend tự refresh URL khi hết hạn khi render lại ảnh/file cũ. (2) Verify nội dung thực tế sau presigned upload (HEAD object + magic-byte) trước khi cho gắn attachment vào message. (3) Thêm bảng attachments lưu trạng thái upload (pending/attached) + job GC dọn object mồ côi chưa gắn vào message nào sau N giờ. Giữ tương thích: multipart upload path hiện có vẫn hoạt động; message cũ với URL cũ phải migrate hoặc vẫn hiển thị được."

## Clarifications

### Session 2026-07-11

- Q: Ứng dụng nhận link tải ngắn hạn theo mô hình nào? → A: Server đính sẵn link ngắn hạn vào mọi response chứa tin nhắn đính kèm (lịch sử, realtime, gallery, ghim, bookmark, tìm kiếm) + endpoint refresh link theo từng file khi hết hạn.
- Q: Tin nhắn cũ đang lưu URL công khai được chuyển đổi thế nào? → A: Backfill một lần khi nâng cấp — tạo hồ sơ file đính kèm (trạng thái đã gắn) từ đường link cũ; sau đó tin cũ và mới dùng chung một cơ chế cấp quyền, không duy trì nhánh xử lý legacy.

## User Scenarios & Testing *(mandatory)*

### User Story 1 - Chỉ thành viên hội thoại tải được file đính kèm (Priority: P1)

Là người dùng đã gửi/nhận tài liệu công việc trong một cuộc trò chuyện (DM hoặc nhóm), tôi muốn chỉ những người trong cuộc trò chuyện đó mới xem/tải được file — kể cả khi đường link bị copy và chuyển ra ngoài, người ngoài cũng không mở được.

**Why this priority**: Đây là lỗ hổng bảo mật nghiêm trọng nhất hiện tại — bất kỳ ai có link đều tải được file vĩnh viễn mà không cần đăng nhập. Với mục tiêu dùng làm công cụ trao đổi công việc trong công ty, tài liệu nội bộ (hợp đồng, bảng lương…) không được phép lộ qua một đường link bị forward.

**Independent Test**: Có thể test độc lập bằng cách: (a) thành viên hội thoại mở ảnh/tải file → thành công; (b) người dùng khác không thuộc hội thoại dùng đúng link đó → bị từ chối; (c) truy cập link storage trực tiếp không kèm định danh → bị từ chối.

**Acceptance Scenarios**:

1. **Given** người dùng A và B có cuộc trò chuyện chứa tin nhắn đính kèm file, **When** A hoặc B mở/tải file đó, **Then** hệ thống cấp quyền tải và file hiển thị/tải về bình thường.
2. **Given** người dùng C không thuộc cuộc trò chuyện, **When** C yêu cầu tải file đính kèm của cuộc trò chuyện đó (biết định danh file), **Then** hệ thống từ chối với thông báo không có quyền.
3. **Given** một đường link tải đã được cấp cho thành viên, **When** link bị chuyển cho người ngoài và người đó mở sau khi link hết hạn, **Then** link không còn dùng được.
4. **Given** truy cập ẩn danh (không đăng nhập) thẳng vào kho lưu trữ file, **When** thử tải bất kỳ file đính kèm nào, **Then** kho lưu trữ từ chối.
5. **Given** thành viên nhóm bị xoá khỏi nhóm, **When** người đó yêu cầu tải file trong nhóm sau khi bị xoá, **Then** hệ thống từ chối.

---

### User Story 2 - Ảnh/file cũ vẫn xem được bình thường sau khi siết quyền (Priority: P1)

Là người dùng có lịch sử trò chuyện chứa nhiều ảnh và file đã gửi trước đây, tôi muốn sau khi hệ thống siết quyền truy cập, toàn bộ ảnh/file cũ trong lịch sử, gallery media, mục file đã ghim/bookmark… vẫn mở được như trước, không phải thao tác gì thêm.

**Why this priority**: Siết bảo mật mà làm hỏng dữ liệu cũ là không chấp nhận được — người dùng sẽ coi đó là mất dữ liệu. Tính tương thích ngược quyết định việc có thể triển khai thay đổi này hay không.

**Independent Test**: Trên dữ liệu có sẵn tin nhắn ảnh/file tạo từ trước, bật cơ chế mới rồi duyệt lại lịch sử trò chuyện, gallery, danh sách file — mọi mục đều hiển thị/tải được.

**Acceptance Scenarios**:

1. **Given** tin nhắn ảnh/file được tạo trước khi nâng cấp (đang lưu link công khai kiểu cũ), **When** người dùng cuộn lại lịch sử sau khi nâng cấp, **Then** ảnh hiển thị và file tải được bình thường.
2. **Given** ảnh đang hiển thị trên màn hình và link tải đã hết hạn, **When** người dùng quay lại màn hình đó (render lại), **Then** ứng dụng tự xin link mới và hiển thị lại — không hiện ảnh vỡ, không yêu cầu người dùng làm gì.
3. **Given** tin nhắn đính kèm đã được chuyển tiếp (forward) sang hội thoại khác, **When** thành viên của hội thoại đích mở file, **Then** file mở được (quyền xét theo tin nhắn trong hội thoại mà người yêu cầu là thành viên).

---

### User Story 3 - Nội dung upload được kiểm chứng trước khi gắn vào tin nhắn (Priority: P2)

Là quản trị hệ thống, tôi muốn mọi file được tải lên qua đường "upload trực tiếp lên kho" (presigned upload) phải được kiểm tra nội dung thật (định dạng thật, kích thước thật) trước khi được phép gắn vào tin nhắn — để không ai có thể khai gian định dạng/kích thước nhằm đưa file thực thi độc hại vào hệ thống hoặc làm đầy kho lưu trữ.

**Why this priority**: Hiện tại đường presigned upload chỉ kiểm tra thông tin do người gửi tự khai. Đây là lỗ hổng cho phép né allowlist định dạng (vd khai PDF nhưng upload file thực thi) và né giới hạn dung lượng. Xếp sau P1 vì phạm vi khai thác cần tài khoản hợp lệ.

**Independent Test**: Upload qua presigned URL một file khai sai định dạng hoặc vượt kích thước khai báo, rồi thử gắn vào tin nhắn → bị từ chối và file bị dọn khỏi kho.

**Acceptance Scenarios**:

1. **Given** người dùng khai mime `application/pdf` nhưng upload nội dung là file thực thi, **When** người đó gửi tin nhắn tham chiếu file này, **Then** hệ thống từ chối tin nhắn với lỗi định dạng không hỗ trợ và file bị xoá khỏi kho.
2. **Given** người dùng khai kích thước 1MB nhưng thực tế upload 500MB, **When** gửi tin nhắn tham chiếu file, **Then** hệ thống từ chối với lỗi vượt giới hạn kích thước và file bị xoá khỏi kho.
3. **Given** file upload hợp lệ (nội dung khớp khai báo, thuộc allowlist, trong giới hạn), **When** gửi tin nhắn tham chiếu, **Then** tin nhắn gửi thành công như hiện tại.

---

### User Story 4 - Kho lưu trữ không phình vì file mồ côi (Priority: P3)

Là quản trị hệ thống, tôi muốn những file đã upload nhưng không bao giờ được gắn vào tin nhắn nào (người dùng đóng ứng dụng giữa chừng, gửi thất bại…) được tự động dọn dẹp sau một khoảng thời gian, để dung lượng kho không tăng vô hạn theo thời gian sử dụng.

**Why this priority**: Ảnh hưởng chi phí vận hành dài hạn chứ không gây sự cố tức thời. Cần nền tảng "trạng thái attachment" của US3 nên làm sau.

**Independent Test**: Upload một file nhưng không gửi tin nhắn; sau khi quá thời hạn quy định và chu kỳ dọn dẹp chạy, file biến mất khỏi kho; file đã gắn vào tin nhắn không bị ảnh hưởng.

**Acceptance Scenarios**:

1. **Given** một file được upload nhưng không gắn vào tin nhắn nào, **When** quá thời hạn mồ côi (mặc định 24 giờ) và chu kỳ dọn dẹp chạy, **Then** file bị xoá khỏi kho và bản ghi trạng thái được đánh dấu đã dọn.
2. **Given** một file đã gắn vào tin nhắn, **When** chu kỳ dọn dẹp chạy, **Then** file không bị xoá.
3. **Given** một file vừa upload còn trong thời hạn cho phép (chưa quá hạn mồ côi), **When** chu kỳ dọn dẹp chạy, **Then** file chưa bị xoá và vẫn gắn được vào tin nhắn.

---

### Edge Cases

- Link tải hết hạn đúng lúc người dùng đang tải file lớn dở dang → lượt tải đã bắt đầu vẫn hoàn tất (hết hạn chỉ chặn lượt yêu cầu mới).
- Người dùng upload xong nhưng gửi tin nhắn sau mốc hết hạn mồ côi → tin nhắn tham chiếu file đã bị dọn phải nhận lỗi rõ ràng ("file đã hết hạn, vui lòng gửi lại"), không gửi tin nhắn kèm file hỏng.
- Tin nhắn chứa file bị thu hồi (recall) hoặc xoá → hệ thống không cấp link tải mới cho file của tin nhắn đó.
- Cùng một file được tham chiếu bởi nhiều tin nhắn (forward) → quyền tải xét theo từng tin nhắn; file chỉ bị dọn khi không còn tin nhắn nào tham chiếu.
- Ảnh trong danh sách hội thoại / gallery hiển thị hàng loạt → việc xin link theo lô không làm chậm rõ rệt trải nghiệm cuộn.
- Người dùng mở ứng dụng sau nhiều ngày, cache ảnh cũ còn nhưng link hết hạn → ứng dụng tự làm mới link khi cần hiển thị lại, ưu tiên dùng cache khi ảnh đã có sẵn cục bộ.
- Kho lưu trữ tạm thời không truy cập được khi cấp link/kiểm chứng → trả lỗi tạm thời có thể thử lại, không đánh dấu sai trạng thái file.

## Requirements *(mandatory)*

### Functional Requirements

- **FR-001**: Hệ thống MUST từ chối mọi truy cập ẩn danh (không định danh) trực tiếp vào kho lưu trữ file đính kèm chat.
- **FR-002**: Hệ thống MUST chỉ cấp quyền tải một file đính kèm cho người dùng đã đăng nhập VÀ là thành viên của cuộc trò chuyện chứa tin nhắn tham chiếu file đó (áp dụng cho cả DM và nhóm).
- **FR-003**: Quyền tải MUST được cấp dưới dạng đường link có thời hạn ngắn, cấu hình được (mặc định 15 phút); hết hạn thì link vô hiệu với lượt yêu cầu mới.
- **FR-004**: Ứng dụng MUST tự xin link mới khi link cũ hết hạn tại thời điểm cần hiển thị/tải lại — người dùng không phải thao tác thêm và không thấy trạng thái lỗi trung gian.
- **FR-005**: Hệ thống MUST từ chối cấp link tải cho file thuộc tin nhắn đã thu hồi hoặc đã xoá.
- **FR-006**: Thành viên bị xoá khỏi nhóm MUST mất quyền được cấp link tải mới cho file trong nhóm đó ngay khi bị xoá.
- **FR-007**: Với file upload qua đường presigned, hệ thống MUST kiểm chứng nội dung thực tế trên kho (kích thước thật, định dạng thật qua magic-byte) trước khi cho phép gắn vào tin nhắn; sai lệch so với khai báo hoặc ngoài allowlist → từ chối và xoá file khỏi kho.
- **FR-008**: Hệ thống MUST lưu vòng đời của mỗi file đính kèm với tối thiểu các trạng thái: chờ gắn (pending) → đã gắn vào tin nhắn (attached); chỉ file đã kiểm chứng hợp lệ mới được chuyển sang trạng thái đã gắn.
- **FR-009**: Hệ thống MUST tự động dọn (xoá khỏi kho + cập nhật trạng thái) các file ở trạng thái chờ gắn quá thời hạn mồ côi, cấu hình được (mặc định 24 giờ), theo chu kỳ định sẵn.
- **FR-010**: File đã gắn vào ít nhất một tin nhắn còn hiệu lực MUST KHÔNG bị job dọn dẹp mồ côi xoá.
- **FR-011**: Đường upload multipart hiện có MUST tiếp tục hoạt động và cũng ghi nhận vòng đời trạng thái như đường presigned.
- **FR-012**: Toàn bộ tin nhắn đính kèm tạo trước khi nâng cấp MUST tiếp tục hiển thị/tải được sau khi kho bị khoá truy cập ẩn danh — bằng chuyển đổi dữ liệu tự động MỘT LẦN khi nâng cấp (backfill hồ sơ file đính kèm từ đường link cũ); sau chuyển đổi, tin cũ và tin mới dùng chung một cơ chế cấp quyền, không duy trì nhánh xử lý riêng cho dữ liệu cũ.
- **FR-013**: Các tính năng hiện có tiêu thụ file đính kèm (lịch sử tin nhắn, gallery media/files, ghim, bookmark, chuyển tiếp, tìm kiếm file) MUST hoạt động bình thường với cơ chế cấp quyền mới.
- **FR-014**: Việc cấp link tải MUST có giới hạn tần suất theo người dùng để chống lạm dụng dò quét.
- **FR-015**: Hệ thống MUST ghi log (không chứa nội dung nhạy cảm) các lượt từ chối cấp quyền tải để phục vụ giám sát an ninh.
- **FR-016**: Mọi phản hồi của hệ thống có chứa tin nhắn đính kèm (lịch sử, tin nhắn realtime, gallery media/files, ghim, bookmark, kết quả tìm kiếm) MUST kèm sẵn link tải ngắn hạn cho từng file — không bắt ứng dụng xin link rời cho từng file khi hiển thị lần đầu; đồng thời hệ thống MUST cung cấp cơ chế xin lại link cho một file riêng lẻ khi link hết hạn.

### Key Entities

- **Attachment (file đính kèm)**: đại diện một file người dùng đã upload; thuộc tính chính: định danh, người upload, thời điểm upload, định dạng đã kiểm chứng, kích thước thật, tên hiển thị, trạng thái vòng đời (chờ gắn / đã gắn / đã dọn), tham chiếu vị trí trong kho lưu trữ.
- **Quyền tải (download grant)**: quyền truy cập tạm thời vào một file, gắn với người yêu cầu và có thời hạn; sinh ra sau khi kiểm tra tư cách thành viên; không lưu lâu dài.
- **Tin nhắn đính kèm (quan hệ)**: tin nhắn tham chiếu một Attachment; là căn cứ xét quyền tải và căn cứ giữ file khỏi bị dọn.

## Success Criteria *(mandatory)*

### Measurable Outcomes

- **SC-001**: 100% lượt tải file bởi người không đăng nhập hoặc không phải thành viên cuộc trò chuyện bị từ chối (kiểm chứng bằng bộ test truy cập trái phép).
- **SC-002**: Một đường link tải bị lộ ra ngoài trở nên vô hiệu trong tối đa 15 phút kể từ khi cấp (theo cấu hình mặc định).
- **SC-003**: Người dùng hợp lệ mở ảnh trong lịch sử trò chuyện thấy ảnh hiển thị trong vòng 2 giây ở điều kiện mạng bình thường — trải nghiệm không kém hơn trước khi siết quyền.
- **SC-004**: 100% file giả mạo định dạng hoặc sai kích thước khai báo qua đường presigned bị chặn không gắn được vào tin nhắn, và không còn tồn tại trong kho sau chu kỳ dọn gần nhất.
- **SC-005**: Không còn file mồ côi nào tồn tại quá 48 giờ trong kho (thời hạn mồ côi 24 giờ + tối đa một chu kỳ dọn).
- **SC-006**: 100% tin nhắn ảnh/file tạo trước nâng cấp vẫn hiển thị/tải được sau khi triển khai (kiểm chứng trên dữ liệu thật trước–sau).
- **SC-007**: Không phát sinh thêm thao tác thủ công nào cho người dùng cuối trong luồng gửi/xem file so với hiện tại.

## Assumptions

- Ảnh đại diện (avatar) và sticker là tài nguyên ít nhạy cảm, dùng chung rộng rãi trong ứng dụng → **ngoài phạm vi** feature này, bucket của chúng giữ nguyên chế độ hiện tại.
- Ảnh xem trước liên kết (link preview) trỏ tới URL bên ngoài hệ thống → ngoài phạm vi.
- Thời hạn link tải mặc định 15 phút và thời hạn mồ côi mặc định 24 giờ là giá trị khởi điểm hợp lý; cả hai phải cấu hình được mà không sửa code.
- Quyền tải xét theo "là thành viên hiện tại của cuộc trò chuyện chứa tin nhắn" — không yêu cầu phân quyền chi tiết hơn (vd chỉ người nhận). Tin nhắn forward tạo tham chiếu độc lập trong hội thoại đích.
- Dữ liệu cũ: tin nhắn hiện lưu đường link công khai của file; vị trí file trong kho suy ra được từ link đó — đủ để backfill hồ sơ file đính kèm tự động một lần khi nâng cấp (đã chốt tại Clarifications).
- Hệ thống hiện chỉ có một môi trường triển khai (cá nhân/tự vận hành); việc đổi cấu hình kho lưu trữ (tắt truy cập ẩn danh) nằm trong quyền kiểm soát của người vận hành và được thực hiện cùng đợt phát hành.
- Lượt tải đang diễn ra khi link hết hạn được phép chạy tiếp đến khi xong (hành vi chuẩn của link có thời hạn).
