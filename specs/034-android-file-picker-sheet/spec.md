# Feature Specification: Màn chọn tệp gửi trong app trên Android

**Feature Branch**: `034-android-file-picker-sheet`

**Created**: 2026-09-15

**Status**: Draft

**Input**: User description: "Màn chọn tệp gửi tự vẽ trên Android (kiểu trình chọn tệp iOS): khi bấm "Tài liệu" trong lưới tiện ích của khung chat trên Android, mở màn chọn tệp trong app thay vì trình chọn hệ thống. Màn gồm: tiêu đề "Gần đây", ô tìm kiếm theo tên, chuyển lưới/danh sách, lưới tệp có ảnh thu nhỏ (ảnh/video/PDF) hoặc icon theo loại, tên rút gọn, ngày sửa, dung lượng; chọn nhiều bằng dấu tích; nút "Chọn tất cả"/"Bỏ chọn"; nút "Gửi (n)". Nguồn dữ liệu: mọi tệp trong bộ nhớ máy (cách B) — cần quyền MANAGE_EXTERNAL_STORAGE ("Truy cập tất cả tệp"), người dùng tự bật trong Cài đặt; màn hướng dẫn bật quyền, nếu từ chối thì rơi về trình chọn hệ thống hiện tại (kênh native app.chat/document_picker). Có nút "Duyệt thêm…" mở trình chọn hệ thống để lấy tệp Google Drive/nhà cung cấp khác. Giữ chặn tệp > 200MB (AttachmentRepository.maxGenericFileBytes) — tệp quá cỡ hiển thị mờ/không chọn được. iPhone/web/desktop giữ nguyên trình chọn hiện tại. Chỉ frontend Flutter + native Android (Kotlin), không đổi backend. App phát hành APK tự ký (không qua Google Play)."

## Bối cảnh

Trên iPhone, bấm "Tài liệu" mở trình chọn tệp của iOS: lưới "Gần đây" có ảnh thu nhỏ, tên, ngày, dung lượng, chọn nhiều bằng dấu tích, "Chọn tất cả / Bỏ chọn". Trên Android, app đang mở trình chọn tệp của hệ thống — giao diện tuỳ hãng máy (ColorOS, One UI…), thường phải lục thư mục, khó thấy dung lượng, chọn nhiều không rõ ràng, và trải nghiệm khác hẳn iPhone.

Mục tiêu: người dùng Android bấm "Tài liệu" là thấy ngay các tệp mới nhất trên máy trong một màn quen thuộc, chọn một hoặc nhiều tệp và gửi trong vài chạm — ngang iPhone.

Ràng buộc nền tảng: từ Android 11, app chỉ liệt kê được mọi tệp (PDF, Word, ZIP…) khi người dùng tự bật quyền "Truy cập tất cả tệp" trong Cài đặt. App phát hành bằng APK tự ký nên dùng được quyền này; người không muốn bật vẫn gửi được qua trình chọn hệ thống như hôm nay.

## Clarifications

### Session 2026-09-15

- Q: Máy Android 10 trở xuống (không có trang "Truy cập tất cả tệp") xin quyền thế nào? → A: Dùng hộp thoại xin quyền đọc bộ nhớ của hệ thống ngay trong app, vẫn qua màn giải thích trước; từ chối thì như FR-006 (FR-005).
- Q: Có ghi log chẩn đoán cho màn chọn không? → A: Có, chỉ số lượng tệp quét được, thời gian tới lô đầu, số tệp gửi — không bao giờ ghi tên/đường dẫn tệp (FR-026).
- Q: Mở lại màn chọn nhiều lần có quét lại bộ nhớ từ đầu không? → A: Có quét lại mỗi lần mở (danh sách luôn mới), nhưng ảnh thu nhỏ được giữ cục bộ để lần sau hiện ngay (FR-013).

## User Scenarios & Testing *(mandatory)*

### User Story 1 - Chọn nhanh tệp gần đây và gửi (Priority: P1)

Người dùng Android đã cho phép truy cập tệp, đang ở một cuộc trò chuyện, bấm ⋯ → "Tài liệu". Màn "Gần đây" hiện các tệp trên máy, mới nhất trước, mỗi ô có ảnh thu nhỏ (hoặc icon theo loại tệp), tên, ngày sửa, dung lượng. Người dùng chạm vào hai tệp (hiện dấu tích), nút "Gửi (2)" sáng lên; bấm gửi, màn đóng lại và hai tin tệp xuất hiện trong khung chat theo thứ tự đã chọn.

**Why this priority**: Đây là toàn bộ giá trị của tính năng — thay trình chọn hệ thống khó dùng bằng màn chọn nhanh. Làm riêng phần này đã là một MVP dùng được.

**Independent Test**: Trên máy Android đã bật quyền, chép vài tệp vào thư mục Download, mở màn chọn, chọn 2 tệp, gửi → 2 tin tệp xuất hiện đúng thứ tự, người nhận tải về đúng nội dung.

**Acceptance Scenarios**:

1. **Given** máy có tệp mới trong Download và app đã có quyền, **When** bấm "Tài liệu", **Then** màn chọn mở trong app (không phải trình chọn hệ thống) và tệp mới nhất nằm ở đầu.
2. **Given** màn chọn đang mở, **When** chạm một ô tệp, **Then** ô đó hiện dấu tích và nút gửi hiện "Gửi (1)"; chạm lại thì bỏ tích và số giảm.
3. **Given** chưa chọn tệp nào, **When** nhìn nút gửi, **Then** nút bị vô hiệu hoá.
4. **Given** đã chọn 3 tệp theo thứ tự A, B, C, **When** bấm "Gửi (3)", **Then** màn đóng và 3 tin tệp vào khung chat theo thứ tự A, B, C.
5. **Given** màn chọn đang mở, **When** bấm đóng / nút quay lại của máy, **Then** màn đóng, không gửi gì.

---

### User Story 2 - Bật quyền truy cập tệp hoặc dùng cách cũ (Priority: P1)

Lần đầu bấm "Tài liệu" khi app chưa có quyền truy cập tệp, người dùng thấy màn giải thích ngắn vì sao cần quyền, với hai lựa chọn: "Bật quyền" (mở đúng trang Cài đặt của app) và "Dùng trình chọn của máy". Bật xong quay lại app, màn chọn tệp hiện ngay. Nếu chọn cách của máy, trình chọn hệ thống mở như hôm nay.

**Why this priority**: Không có quyền thì không có màn chọn; nếu luồng xin quyền gây kẹt, người dùng mất luôn khả năng gửi tệp — nên phải ngang hàng P1.

**Independent Test**: Gỡ quyền trong Cài đặt, bấm "Tài liệu" → thấy màn giải thích; thử cả hai nhánh.

**Acceptance Scenarios**:

1. **Given** app chưa có quyền, **When** bấm "Tài liệu", **Then** hiện màn giải thích với "Bật quyền", "Dùng trình chọn của máy" và tuỳ chọn "Không hỏi lại".
2. **Given** màn giải thích đang mở, **When** bấm "Bật quyền", bật quyền trong Cài đặt rồi quay lại app, **Then** màn chọn tệp tự hiện, không phải bấm "Tài liệu" lần nữa.
3. **Given** người dùng quay lại app mà không bật quyền, **When** app nhận thấy vẫn chưa có quyền, **Then** giữ màn giải thích, không báo lỗi.
4. **Given** màn giải thích đang mở, **When** bấm "Dùng trình chọn của máy", **Then** trình chọn hệ thống mở và mọi quy tắc gửi hiện có (chặn quá cỡ, hộp chờ tải) vẫn áp dụng.
5. **Given** người dùng đã chọn "Không hỏi lại", **When** bấm "Tài liệu" các lần sau, **Then** trình chọn hệ thống mở thẳng; nếu sau này tự bật quyền trong Cài đặt thì màn chọn trong app được dùng lại.

---

### User Story 3 - Tệp quá cỡ bị chặn ngay trên màn chọn (Priority: P2)

Tệp lớn hơn giới hạn gửi (200MB) vẫn hiện trong danh sách nhưng mờ đi. Chạm vào thì không được tích mà hiện thông báo "Tệp vượt quá 200MB, không gửi được".

**Why this priority**: Giữ đúng hành vi chặn sớm vừa sửa; không có thì người dùng chọn xong mới bị từ chối. Không chặn MVP vì bước gửi vẫn kiểm lần cuối.

**Independent Test**: Chép một tệp 250MB vào máy, mở màn chọn → ô mờ, chạm hiện thông báo, "Chọn tất cả" không tích tệp đó.

**Acceptance Scenarios**:

1. **Given** có tệp 250MB trên máy, **When** mở màn chọn, **Then** ô tệp đó hiện mờ kèm dung lượng.
2. **Given** ô tệp quá cỡ, **When** chạm vào, **Then** không có dấu tích và hiện thông báo vượt giới hạn.
3. **Given** danh sách có cả tệp quá cỡ, **When** bấm "Chọn tất cả", **Then** chỉ các tệp hợp lệ đang hiển thị được tích.

---

### User Story 4 - Tìm theo tên, chuyển lưới/danh sách, chọn tất cả (Priority: P2)

Người dùng gõ vài chữ vào ô tìm kiếm — danh sách lọc theo tên (không phân biệt hoa thường, bỏ dấu tiếng Việt). Nút chuyển đổi đổi giữa dạng lưới (ảnh thu nhỏ lớn) và dạng danh sách (hàng gọn: icon, tên đầy đủ, ngày, dung lượng). "Chọn tất cả" tích mọi tệp hợp lệ đang hiển thị (theo kết quả lọc), "Bỏ chọn" gỡ hết.

**Why this priority**: Giúp tìm tệp cũ hơn và gửi nhiều tệp; hữu ích nhưng không bắt buộc cho luồng chính.

**Independent Test**: Có 50 tệp, gõ "hop dong" → chỉ còn các tệp tên chứa "Hợp đồng"; chuyển danh sách; "Chọn tất cả" chỉ tích kết quả lọc.

**Acceptance Scenarios**:

1. **Given** danh sách có "Hợp đồng A.pdf" và "Báo giá.xlsx", **When** gõ "hop dong", **Then** chỉ còn "Hợp đồng A.pdf".
2. **Given** tìm không ra tệp nào, **When** nhìn màn, **Then** hiện trạng thái trống "Không tìm thấy tệp" kèm nút "Duyệt thêm…".
3. **Given** đang ở dạng lưới, **When** bấm nút chuyển đổi, **Then** chuyển sang dạng danh sách, lựa chọn đang có được giữ nguyên; lần mở sau nhớ dạng đã chọn.
4. **Given** đã lọc còn 5 tệp hợp lệ, **When** bấm "Chọn tất cả", **Then** 5 tệp đó được tích và nút thành "Gửi (5)"; **When** bấm "Bỏ chọn", **Then** không còn tệp nào được tích.
5. **Given** đã tích tệp X rồi đổi từ khoá khiến X bị ẩn, **When** bấm gửi, **Then** X vẫn được gửi (lựa chọn không mất khi lọc).

---

### User Story 5 - Duyệt thêm từ Google Drive và nguồn khác (Priority: P3)

Tệp cần gửi nằm trên Google Drive hoặc ứng dụng lưu trữ khác, không có trong danh sách máy. Người dùng bấm "Duyệt thêm…" — trình chọn hệ thống mở; chọn tệp ở đó thì gửi như luồng hiện tại.

**Why this priority**: Các nguồn đám mây vẫn dùng được qua trình chọn hệ thống; nút này chỉ là lối tắt để không phải thoát ra.

**Independent Test**: Bấm "Duyệt thêm…", chọn một tệp Drive → tin tệp vào khung chat.

**Acceptance Scenarios**:

1. **Given** màn chọn đang mở, **When** bấm "Duyệt thêm…", **Then** màn chọn trong app đóng và trình chọn hệ thống mở.
2. **Given** trình chọn hệ thống mở từ "Duyệt thêm…", **When** chọn tệp Drive, **Then** gửi với đủ quy tắc hiện có (chặn quá cỡ trước khi tải, hộp chờ tải).

---

### Edge Cases

- Máy có rất nhiều tệp (hàng chục nghìn): màn phải hiện nhóm tệp đầu tiên nhanh và cuộn mượt, không đợi quét xong toàn bộ.
- Máy không có tệp nào (hoặc chỉ có tệp ẩn/hệ thống): hiện trạng thái trống "Chưa có tệp nào" kèm "Duyệt thêm…".
- Tệp bị xoá/đổi tên sau khi danh sách hiện nhưng trước khi gửi: tệp đó báo "Không đọc được tệp", các tệp khác vẫn gửi.
- Thư mục ẩn (tên bắt đầu bằng dấu chấm), thư mục dữ liệu riêng của app khác, thùng rác, bộ nhớ đệm: không liệt kê.
- Ảnh thu nhỏ không tạo được (tệp hỏng, định dạng lạ): dùng icon theo loại tệp, không để ô trống.
- Người dùng thu hồi quyền trong lúc màn đang mở / app chạy nền: lần mở sau quay về màn giải thích, không crash.
- Chọn vượt số lượng tối đa một lần gửi: không cho tích thêm, hiện thông báo giới hạn.
- Xoay màn hình hoặc app bị hệ thống thu hồi khi đang ở Cài đặt: quay lại vẫn vào được màn chọn (lựa chọn cũ có thể mất, không crash).
- Cuộc trò chuyện không cho gửi tệp (vd bị chặn quyền trong nhóm): nút "Tài liệu" vốn không hiện nên màn chọn không mở.
- Thẻ nhớ ngoài (SD): tệp trên thẻ nhớ gắn trong máy được liệt kê như bộ nhớ trong.

## Requirements *(mandatory)*

### Functional Requirements

**Phạm vi & điểm vào**

- **FR-001**: Trên Android, bấm "Tài liệu" trong khung chat (DM, nhóm, My Documents) MUST mở màn chọn tệp trong app khi app có quyền truy cập tất cả tệp.
- **FR-002**: iPhone, web và máy tính MUST giữ nguyên trình chọn tệp hiện tại; không thay đổi hành vi.
- **FR-003**: Các lối gửi tệp khác (kéo thả, dán, chia sẻ từ app khác, ảnh từ thư viện) MUST không bị ảnh hưởng.

**Quyền truy cập**

- **FR-004**: Khi chưa có quyền, bấm "Tài liệu" MUST hiện màn giải thích ngắn gồm lý do cần quyền và các lựa chọn "Bật quyền", "Dùng trình chọn của máy", "Không hỏi lại".
- **FR-005**: "Bật quyền" MUST mở trang Cài đặt cấp quyền truy cập tất cả tệp của chính app (Android 11+) hoặc hộp thoại xin quyền đọc bộ nhớ của hệ thống (Android 10 trở xuống); khi quyền đã được cấp, màn chọn tệp MUST tự hiện.
- **FR-006**: "Dùng trình chọn của máy" MUST mở trình chọn hệ thống hiện có với đủ quy tắc gửi hiện hành.
- **FR-007**: "Không hỏi lại" MUST được nhớ trên thiết bị; khi đã chọn, các lần sau mở thẳng trình chọn hệ thống cho tới khi app có quyền (người dùng tự bật trong Cài đặt).
- **FR-008**: App MUST kiểm tra quyền mỗi lần bấm "Tài liệu" (người dùng có thể thu hồi bất cứ lúc nào).

**Danh sách tệp**

- **FR-009**: Màn MUST có tiêu đề "Gần đây" và liệt kê tệp người dùng trong bộ nhớ dùng chung của máy (gồm thẻ nhớ gắn trong máy), sắp theo ngày sửa mới nhất trước.
- **FR-010**: Danh sách MUST bỏ qua thư mục/tệp ẩn (tên bắt đầu bằng dấu chấm), dữ liệu riêng của ứng dụng, thùng rác và tệp rỗng (0 byte).
- **FR-011**: Mỗi tệp MUST hiển thị tên (rút gọn giữa khi quá dài, giữ phần đuôi), ngày sửa, dung lượng dễ đọc (KB/MB).
- **FR-012**: Tệp ảnh, video và PDF MUST có ảnh thu nhỏ; loại khác (Word, Excel, PowerPoint, ZIP, âm thanh, văn bản, không rõ) MUST có icon riêng theo loại; ảnh thu nhỏ lỗi thì rơi về icon.
- **FR-013**: Mỗi lần mở, màn MUST quét lại để danh sách luôn mới, hiện nhóm tệp đầu tiên mà không đợi quét xong toàn bộ bộ nhớ, và nạp thêm khi cuộn; ảnh thu nhỏ đã tạo MUST được dùng lại ở các lần mở sau.
- **FR-014**: Màn MUST có hai dạng hiển thị lưới và danh sách, chuyển bằng một nút; dạng đã chọn MUST được nhớ trên thiết bị.

**Tìm kiếm**

- **FR-015**: Ô tìm kiếm MUST lọc theo tên tệp, không phân biệt hoa thường và không phân biệt dấu tiếng Việt, cập nhật khi gõ.
- **FR-016**: Không có kết quả MUST hiện trạng thái trống có nút "Duyệt thêm…".

**Chọn & gửi**

- **FR-017**: Chạm một tệp hợp lệ MUST bật/tắt dấu tích; thứ tự tích MUST được ghi nhận.
- **FR-018**: Tối đa 20 tệp mỗi lần gửi; tích quá MUST bị từ chối kèm thông báo giới hạn.
- **FR-019**: "Chọn tất cả" MUST tích mọi tệp hợp lệ đang hiển thị (theo kết quả lọc) cho tới giới hạn FR-018; "Bỏ chọn" MUST gỡ toàn bộ lựa chọn.
- **FR-020**: Lựa chọn MUST giữ nguyên khi đổi từ khoá tìm kiếm hoặc đổi dạng hiển thị.
- **FR-021**: Nút gửi MUST hiện số tệp đã chọn ("Gửi (n)") và bị vô hiệu hoá khi n = 0.
- **FR-022**: Bấm gửi MUST đóng màn và gửi mỗi tệp thành một tin tệp theo thứ tự đã tích, qua đúng đường gửi tệp hiện có (hàng đợi gửi, hiện tiến trình, gửi lại khi lỗi).
- **FR-023**: Tệp không đọc được lúc gửi (đã xoá, đổi tên, mất quyền) MUST báo lỗi riêng cho tệp đó bằng thông báo hiện có và không chặn các tệp còn lại.

**Giới hạn dung lượng**

- **FR-024**: Tệp lớn hơn giới hạn dung lượng gửi hiện hành (200MB) MUST hiển thị mờ, không tích được, và chạm vào MUST hiện thông báo vượt giới hạn hiện có.

**Nguồn khác**

- **FR-025**: Màn MUST có nút "Duyệt thêm…" đóng màn chọn và mở trình chọn hệ thống (để lấy tệp Google Drive và nhà cung cấp khác) với đủ quy tắc gửi hiện hành.

**Quyền riêng tư**

- **FR-026**: App MUST chỉ đọc nội dung các tệp người dùng đã chọn để gửi; việc liệt kê chỉ dùng tên, loại, ngày, dung lượng và ảnh thu nhỏ hiển thị cục bộ. Danh sách tệp MUST không được gửi lên server; log chẩn đoán chỉ được chứa số lượng tệp, thời gian tới lô đầu và số tệp gửi — không có tên hay đường dẫn tệp.

### Key Entities

- **Tệp trên máy**: một tệp trong bộ nhớ dùng chung — tên, loại (suy từ đuôi/nội dung), dung lượng, ngày sửa, vị trí để đọc khi gửi; có thể có ảnh thu nhỏ.
- **Lựa chọn**: tập tệp đã tích kèm thứ tự tích, tồn tại trong phiên mở màn.
- **Tuỳ chọn trên thiết bị**: dạng hiển thị (lưới/danh sách) và cờ "Không hỏi lại" quyền truy cập tệp.

## Success Criteria *(mandatory)*

### Measurable Outcomes

- **SC-001**: Từ lúc bấm "Tài liệu" đến khi thấy tệp đầu tiên dưới 1 giây trên máy tầm trung có tới 10.000 tệp.
- **SC-002**: Gửi một tệp nằm trong 20 tệp mới nhất cần tối đa 3 chạm tính từ nút ⋯ (Tài liệu → chọn tệp → Gửi).
- **SC-003**: Cuộn danh sách 10.000 tệp mượt, không có khựng nhìn thấy được (khung hình rớt dưới 5%).
- **SC-004**: 100% trường hợp chưa có quyền hoặc đã từ chối quyền, người dùng vẫn gửi được tệp qua trình chọn hệ thống.
- **SC-005**: 0 tệp vượt giới hạn dung lượng được đưa vào hàng gửi từ màn chọn.
- **SC-006**: Không có thay đổi hành vi chọn tệp trên iPhone, web, máy tính (kiểm bằng test hiện có vẫn xanh).

## Assumptions

- Người dùng Android đang dùng APK tự ký của dự án (không qua Google Play), nên quyền "Truy cập tất cả tệp" được phép khai báo.
- Máy chạy Android 11 trở lên dùng cơ chế quyền "Truy cập tất cả tệp"; Android 10 trở xuống (app hỗ trợ tới Android 7) dùng hộp thoại quyền đọc bộ nhớ với cùng màn giải thích.
- Giới hạn 20 tệp mỗi lần gửi là mặc định hợp lý (chống lỡ tay "Chọn tất cả" với hàng nghìn tệp); đổi được sau.
- "Gần đây" nghĩa là toàn bộ tệp sắp theo ngày sửa — không lọc theo khoảng thời gian, không chia thư mục trong đợt này.
- Ảnh thu nhỏ chỉ tạo và giữ cục bộ trên máy, dùng lại khi mở màn nhiều lần.
- Tái dùng đường gửi tệp hiện có (hàng đợi gửi của feature 033, giới hạn 200MB, thông báo lỗi) — không đổi backend.

## Ngoài phạm vi

- Duyệt theo thư mục, lọc theo loại tệp, sắp xếp theo tên/dung lượng.
- Xem trước nội dung tệp trước khi gửi.
- Màn chọn trong app cho iPhone, web, máy tính.
- Liệt kê tệp của Google Drive / nhà cung cấp đám mây ngay trong màn (vẫn qua "Duyệt thêm…").
- Thay đổi màn chọn ảnh/video riêng (nút ảnh trong ô soạn).
