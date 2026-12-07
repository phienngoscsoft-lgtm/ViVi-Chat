# Feature Specification: DM Conversations & User Discovery

**Feature Branch**: `002-dm-conversations-ux`

**Created**: 2026-05-16

**Status**: Draft

**Input**: User description: "DM end-to-end UX (002) — Bổ sung phần thiếu của Giai đoạn 1 để người dùng có thể từ login đến trò chuyện mà không cần biết peerId thủ công. Cung cấp endpoint list hội thoại, endpoint tìm user, UI tương ứng, và bộ integration test đầy đủ cho luồng DM."

## Clarifications

### Session 2026-05-16

- Q: Chiến lược khớp tìm kiếm user — prefix vs substring trên `username` / `displayName`? → A: Prefix (case-insensitive) trên `username`; substring (case-insensitive) trên `displayName`. Người Việt thường có display name nhiều từ nên cho phép khớp giữa chuỗi; username là handle duy nhất nên kỳ vọng "starts-with".
- Q: Có cần rate limit cho endpoint tìm user ở spec này không? → A: Không. Chấp nhận rủi ro enumeration nhỏ ở quy mô <10k user; rate limit + CORS production sẽ làm trong đợt hardening Giai đoạn 5 theo roadmap.
- Q: Danh sách hội thoại có tự cập nhật realtime khi tin mới đến trong lúc người dùng đang xem màn list không? → A: Không. List là snapshot khi mount/navigate. Realtime list update (subscribe kênh inbox) là feature UX riêng, để cho Giai đoạn 4.

## User Scenarios & Testing *(mandatory)*

### User Story 1 — Bắt đầu cuộc trò chuyện mới với một thành viên khác (Priority: P1)

Một thành viên vừa đăng nhập (lần đầu hoặc đã có tài khoản) muốn nhắn tin cho một người khác trong hệ thống. Họ không biết "ID nội bộ" của người đó — họ chỉ biết username hoặc tên hiển thị. Họ mở chức năng "Tìm bạn", gõ một phần tên, chọn đúng người từ danh sách kết quả, và mở màn hình chat để gửi tin nhắn đầu tiên.

**Why this priority**: Đây là gateway của toàn bộ trải nghiệm chat. Khi chưa có chức năng này, tính năng chat 1-1 không sử dụng được nếu người dùng không biết ID nội bộ. Đây cũng là MVP độc lập — chỉ cần story này là người dùng đã có thể chat lần đầu thành công.

**Independent Test**: Tạo 2 tài khoản mới (Alice, Bob). Đăng nhập bằng Alice, mở chức năng tìm bạn, gõ "bob", chọn kết quả tương ứng. Mở được màn chat với Bob và gửi tin nhắn "hello" thành công. Sau đó đăng nhập Bob → mở cùng cuộc trò chuyện → thấy tin "hello".

**Acceptance Scenarios**:

1. **Given** Alice đã đăng nhập và Bob tồn tại trong hệ thống với username "bob", **When** Alice gõ "bo" vào ô tìm bạn, **Then** Bob xuất hiện trong danh sách kết quả (username + tên hiển thị); Alice không xuất hiện trong kết quả của chính mình.
2. **Given** Alice nhìn thấy Bob trong kết quả tìm kiếm, **When** Alice nhấn "Chat" hoặc tap vào kết quả, **Then** màn chat 1-1 với Bob được mở; nếu chưa có hội thoại trước đó, list tin nhắn rỗng và hiển thị bình thường.
3. **Given** Alice đang ở màn chat với Bob, **When** Alice gửi tin "hello", **Then** tin nhắn được lưu và Bob (nếu đang online) nhận được tin realtime.
4. **Given** Bob đăng nhập lần đầu sau khi Alice gửi tin, **When** Bob mở chức năng tìm bạn rồi mở chat với Alice, **Then** Bob nhìn thấy tin "hello" Alice đã gửi (từ lịch sử).
5. **Given** Alice đã đăng nhập, **When** Alice gõ chuỗi tìm kiếm rỗng hoặc không gõ gì, **Then** UI không gửi yêu cầu tìm kiếm (hoặc yêu cầu bị từ chối ở phía server) và hiển thị gợi ý/hướng dẫn nhập từ khóa.
6. **Given** Alice gõ một chuỗi không khớp ai trong hệ thống, **When** server xử lý, **Then** UI hiển thị thông điệp "Không tìm thấy ai khớp với '<từ khóa>'" thay vì lỗi kỹ thuật.

---

### User Story 2 — Xem và tiếp tục các cuộc trò chuyện đã có (Priority: P1)

Một thành viên đã từng nhắn tin với một số người khác trước đây. Khi họ đăng nhập lại, màn hình chính phải hiển thị danh sách hội thoại đã có, sắp xếp theo "hoạt động gần nhất", kèm bản xem trước tin nhắn cuối cùng để họ biết nên mở cái nào trước.

**Why this priority**: Đây là trải nghiệm "quay lại app" — tần suất xảy ra cao hơn cả việc tạo cuộc trò chuyện mới. Nếu thiếu story này, mỗi lần đăng nhập người dùng phải đi tìm bạn lại từ đầu, ngay cả với người đã chat hôm qua. Story này độc lập với Story 1: có thể chỉ implement endpoint + UI list (bỏ qua tìm bạn) và vẫn dùng được nếu đã có sẵn dữ liệu hội thoại trong DB.

**Independent Test**: Seed 3 hội thoại trong DB cho user Alice (với Bob, Carol, Dave; thời gian tin nhắn cuối khác nhau). Đăng nhập Alice. Màn danh sách hội thoại hiển thị đủ 3 item, sắp xếp đúng theo thời gian giảm dần, mỗi item cho thấy tên người đối thoại và đoạn xem trước của tin nhắn cuối.

**Acceptance Scenarios**:

1. **Given** Alice đã đăng nhập và có 3 cuộc DM (với Bob lúc 10:00, Carol lúc 12:00, Dave lúc 11:00), **When** Alice mở màn chính, **Then** danh sách hiển thị thứ tự Carol → Dave → Bob (mới → cũ).
2. **Given** mỗi cuộc DM có một tin nhắn cuối, **When** Alice xem danh sách, **Then** mỗi item hiển thị: tên hiển thị của người đối thoại, trích đoạn tin nhắn cuối (cắt tối đa ~80 ký tự ở phía UI), nhãn rõ ai gửi (vd "Bạn: hello" cho tin của chính Alice).
3. **Given** Alice nhấn vào một item trong danh sách, **When** điều hướng hoàn tất, **Then** màn chat 1-1 với đúng người được mở và lịch sử tin nhắn được tải sẵn.
4. **Given** Alice là tài khoản mới chưa có cuộc DM nào, **When** Alice mở màn chính, **Then** danh sách hiển thị trạng thái rỗng với gợi ý hành động (vd "Chưa có cuộc trò chuyện — Tìm bạn để bắt đầu").
5. **Given** Alice gửi một tin nhắn mới cho Bob, **When** Alice quay lại danh sách hội thoại, **Then** cuộc DM với Bob nằm trên cùng với tin xem trước chính là tin Alice vừa gửi.

---

### Edge Cases

- **Self-search**: Người dùng tìm chính tài khoản mình bằng từ khóa chứa username/display name của họ — kết quả phải loại trừ chính họ; nếu kết quả còn lại rỗng thì UI hiển thị thông báo không tìm thấy.
- **Self-DM**: Nếu URL `/chat/:peerId` được mở với `peerId = currentUserId` (vd bookmark cũ, deep link sai), hệ thống phải từ chối và hướng người dùng quay lại danh sách kèm thông báo dễ hiểu.
- **Peer bị xoá / không tồn tại**: Mở chat với một `peerId` không tồn tại (vd hội thoại tham chiếu user đã bị xoá thủ công) phải hiển thị thông báo "Không tìm thấy người dùng" thay vì màn trắng/crash.
- **Trùng tên hiển thị**: Nhiều người dùng có cùng display name "Anh A" — kết quả tìm kiếm phải hiển thị username phụ trợ để phân biệt.
- **Từ khóa rất ngắn / ký tự đặc biệt**: Từ khóa 1 ký tự được phép (để hỗ trợ tên ngắn), nhưng phải có giới hạn kết quả trên server để tránh trả ra cả ngàn record. Ký tự đặc biệt / dấu nháy không được gây 500 hoặc cho phép SQL injection.
- **Hội thoại trùng cặp**: Hệ thống đã đảm bảo mỗi cặp (A, B) chỉ có một cuộc DM — kiểm tra rằng list không hiển thị trùng item cho cùng peer.
- **Idempotency khi gửi tin**: Người dùng nhấn "Gửi" rồi mất mạng, retry — không được tạo 2 tin trùng nếu client gửi cùng `clientMessageId`.
- **Hội thoại rỗng (không có tin nào)**: Tình huống hiếm (vd hội thoại được tạo nhưng tin nhắn bị xoá hết) — list phải bỏ qua các hội thoại không có tin nào.

## Requirements *(mandatory)*

### Functional Requirements

#### Tìm kiếm người dùng (gateway để bắt đầu DM)

- **FR-001**: Hệ thống MUST cung cấp một cách để người dùng đã đăng nhập tìm các tài khoản khác bằng từ khóa khớp username hoặc tên hiển thị.
- **FR-002**: Khớp MUST không phân biệt hoa thường (case-insensitive) và áp dụng KHÁC NHAU theo trường:
  - Trên `username`: khớp **prefix** (vd "an" khớp "anna", "anhtuan", nhưng không khớp "tranan").
  - Trên `displayName`: khớp **substring** (vd "nguyễn" khớp "An Nguyễn", "Hà Nguyễn Văn").
  - Một user được trả về nếu khớp ở ít nhất một trong hai trường. Diacritic Việt được khớp theo chuỗi gốc (không yêu cầu loại bỏ dấu).
- **FR-003**: Kết quả tìm kiếm MUST loại trừ chính người dùng đang gọi yêu cầu.
- **FR-004**: Kết quả tìm kiếm MUST bị giới hạn ở 20 item mỗi yêu cầu để bảo vệ tài nguyên server và trải nghiệm UI; thứ tự sắp xếp theo username tăng dần để cố định, dễ đoán.
- **FR-005**: Hệ thống MUST từ chối yêu cầu tìm kiếm khi từ khóa rỗng, chỉ chứa khoảng trắng, hoặc dài quá 64 ký tự, và trả thông điệp lỗi rõ ràng cho client xử lý.
- **FR-006**: Hệ thống MUST từ chối yêu cầu tìm kiếm khi người gọi chưa đăng nhập, dùng cùng quy ước lỗi 401 với các endpoint còn lại.
- **FR-007**: Hệ thống MUST trả về tối thiểu các trường: `id` nội bộ, `username`, `displayName` cho mỗi kết quả, đủ để UI hiển thị + điều hướng sang màn chat.

#### Danh sách hội thoại của người dùng hiện tại

- **FR-008**: Hệ thống MUST cung cấp một cách để người dùng đã đăng nhập lấy danh sách các cuộc DM mà họ là thành viên.
- **FR-009**: Mỗi item trong danh sách MUST bao gồm: thông tin tối thiểu của người đối thoại (`id`, `username`, `displayName`), trích đoạn tin nhắn cuối (`text`, `ts`, cờ `senderIsMe`), và `conversationId` để điều hướng/refer.
- **FR-010**: Danh sách MUST được sắp xếp theo thời gian tin nhắn cuối, mới nhất ở đầu.
- **FR-011**: Hội thoại không có tin nhắn nào (chưa từng gửi) MUST không xuất hiện trong danh sách — danh sách chỉ phản ánh các cuộc trò chuyện thực sự có nội dung.
- **FR-012**: Trích đoạn tin nhắn cuối MUST có độ dài bị giới hạn ở phía server (vd 200 ký tự) để tránh truyền dữ liệu lớn không cần thiết khi tin gốc dài.
- **FR-013**: Hệ thống MUST từ chối yêu cầu khi người gọi chưa đăng nhập, dùng cùng quy ước lỗi 401 như trên.
- **FR-014**: Hệ thống MUST trả danh sách rỗng (không lỗi) khi người dùng chưa có hội thoại nào.
- **FR-014a**: Danh sách hội thoại MUST được hiểu là "snapshot tại thời điểm gọi API". Khi có tin nhắn mới đến trong lúc người dùng đang xem màn list, hệ thống KHÔNG bắt buộc tự cập nhật preview/thứ tự realtime; client refresh khi user quay lại / pull-to-refresh là đủ.

#### Trải nghiệm phía client

- **FR-015**: Sau khi đăng nhập thành công, người dùng MUST được điều hướng tới một màn hình chính hiển thị danh sách hội thoại của họ.
- **FR-016**: Màn danh sách hội thoại MUST hiển thị tên hiển thị của người đối thoại; nếu trùng tên với người khác trong danh sách, MUST bổ sung username để phân biệt.
- **FR-017**: Màn danh sách hội thoại MUST hiển thị trích đoạn tin nhắn cuối kèm chỉ báo người gửi: nếu là tin của chính người dùng, hiển thị tiền tố "Bạn: ".
- **FR-018**: Màn danh sách hội thoại MUST có một điểm vào rõ ràng (nút / FAB / hành động) dẫn tới chức năng "Tìm bạn".
- **FR-019**: Màn tìm bạn MUST có ô nhập từ khóa và danh sách kết quả; gõ vào ô phải tự cập nhật kết quả với độ trễ chống spam (debounce) để không gửi yêu cầu mỗi phím gõ.
- **FR-020**: Khi người dùng chọn một kết quả tìm kiếm, hệ thống MUST mở màn chat 1-1 với người đó (kể cả khi chưa có hội thoại trước).
- **FR-021**: Khi danh sách hội thoại rỗng, UI MUST hiển thị trạng thái rỗng có hành động ("Tìm bạn để bắt đầu") thay vì khoảng trắng vô nghĩa.
- **FR-022**: Khi tìm kiếm trả kết quả rỗng, UI MUST hiển thị thông báo "không tìm thấy" thay vì để trống và làm người dùng tưởng đang treo.
- **FR-023**: Mọi lỗi mạng / lỗi 4xx, 5xx từ server MUST được dịch sang thông điệp dễ hiểu cho người dùng (không hiện thẳng JSON / stack trace).

#### Bảo vệ luồng & dữ liệu

- **FR-024**: Hệ thống MUST từ chối thao tác "mở chat với chính mình" và trả lỗi rõ ràng để client xử lý.
- **FR-025**: Khi gửi tin nhắn lặp lại với cùng định danh client (vd retry sau mất mạng), hệ thống MUST không lưu trùng tin và trả về cùng kết quả như lần gửi đầu thành công.

#### Chất lượng & bảo trì (đảm bảo không regress)

- **FR-026**: Mọi endpoint phía server thuộc luồng DM (gửi tin nhắn, lấy lịch sử, tìm user, list hội thoại) MUST có ít nhất một integration test tự động cho nhánh thành công và một test cho nhánh từ chối/validation.
- **FR-027**: Tài liệu API của dự án MUST liệt kê hai endpoint mới (tìm user, list hội thoại) với phương thức, đường dẫn, tham số, ví dụ response và mã lỗi.
- **FR-028**: Roadmap của dự án MUST được cập nhật phản ánh phần đã hoàn tất khi feature này merge (đặc biệt mục "lưu lịch sử Postgres" và 2 endpoint mới).

### Key Entities *(include if feature involves data)*

Feature này không định nghĩa thêm bảng mới. Nó tái sử dụng các entity đã có:

- **User**: đại diện một thành viên hệ thống (`id`, `username`, `displayName`, `createdAt`). Là chủ thể của tìm kiếm.
- **Conversation**: đại diện một cuộc DM (`id`, `type=dm`, `dmKey` ổn định theo cặp 2 user, `createdAt`). Quan hệ many-to-many với User qua **ConversationMember**.
- **ConversationMember**: gắn một User vào một Conversation kèm vai trò (`member` cho DM).
- **Message**: tin nhắn thuộc về một Conversation, có người gửi và thời gian tạo; là nguồn cho trích đoạn tin nhắn cuối + thời gian sắp xếp.

## Success Criteria *(mandatory)*

### Measurable Outcomes

- **SC-001**: Một thành viên mới hoàn toàn (vừa tạo tài khoản) có thể đăng nhập, tìm thấy một người trong hệ thống, mở chat và gửi tin đầu tiên trong **dưới 30 giây** thao tác liên tục.
- **SC-002**: Khi đăng nhập, danh sách hội thoại hiện ra **trong vòng 1 giây** đối với người dùng có ≤ 50 cuộc trò chuyện.
- **SC-003**: Trong các phiên thử nghiệm có chủ đích với người không quen sản phẩm, **≥ 90%** người tham gia tìm và mở được cuộc trò chuyện đầu tiên mà không cần hướng dẫn ngoài UI.
- **SC-004**: **100%** đầu vào tìm kiếm hợp lệ (1–64 ký tự, có ít nhất một ký tự không phải khoảng trắng) trả về phản hồi rõ ràng — kết quả hợp lệ hoặc thông báo "không tìm thấy" — không có 500 hay timeout trong điều kiện tải dev/test.
- **SC-005**: **0** trường hợp tin nhắn bị nhân đôi khi client retry với cùng định danh nội bộ trong quá trình kiểm thử idempotency.
- **SC-006**: Tất cả 4 endpoint thuộc luồng DM (send / history / search user / list conversations) có integration test tự động chạy xanh, gồm cả nhánh lỗi 400/401/404; tỉ lệ trượt test do regression trong các vòng CI tiếp theo của giai đoạn 2 ở mức **0**.

## Assumptions

- **Quy mô hiện tại**: Số lượng người dùng trong hệ thống ở giai đoạn này dưới ~10.000 và mỗi người có dưới ~50 cuộc DM. Vì vậy bỏ qua phân trang cho danh sách hội thoại và dùng truy vấn prefix đơn giản cho tìm kiếm thay vì engine full-text. Khi vượt ngưỡng này, cần tách spec mở rộng.
- **Không có khái niệm "bạn bè" / friend request**: Bất kỳ thành viên nào cũng có thể tìm thấy và nhắn cho bất kỳ thành viên khác. Cơ chế kết bạn / block sẽ tách thành feature riêng nếu cần.
- **Không thay đổi mô hình lưu trữ**: Tính năng dựa hoàn toàn vào các bảng đã có (`users`, `conversations`, `conversation_members`, `messages`). Không tạo bảng mới, không migration phá vỡ.
- **Realtime đã hoạt động**: Việc đẩy tin mới qua kênh Centrifugo đã hoạt động ở giai đoạn 1; feature này không sửa cơ chế đó, chỉ dựa vào nó cho yêu cầu "Bob nhận được tin Alice gửi realtime".
- **Authentication**: Mọi endpoint mới đặt sau cùng filter JWT app hiện hữu; không định nghĩa quy ước auth mới.
- **Display name không bắt buộc unique**: Hai user có thể trùng display name; UI bắt buộc bổ sung username để phân biệt (xem FR-016).
- **Ngôn ngữ UI**: Tiếng Việt, theo phần còn lại của ứng dụng.
- **Phạm vi nền tảng**: Web (Flutter chrome) là target chính cho giai đoạn này; các nền tảng khác (iOS/Android) chia sẻ cùng code nhưng không test riêng trong scope này.
- **Rate limit / chống enumeration cho search**: KHÔNG triển khai trong spec này. Endpoint tìm user có thể bị lạm dụng để liệt kê user list ở quy mô lớn — chấp nhận rủi ro này ở quy mô hiện tại (<10k user). Việc thêm rate limit + CORS chuẩn production thuộc Giai đoạn 5 (hardening) theo [roadmap](../../docs-app-chat/roadmap.md).
